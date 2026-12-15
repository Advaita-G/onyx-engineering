import Foundation

@main struct AtlasTests {
    static func main() throws {
        let sample = try String(contentsOfFile: "Examples/Sample.ics", encoding: .utf8)
        let events = try AtlasCalendar.parse(sample)
        precondition(events.count == 2 && events[0].title == "Lab report, part one")
        precondition(events[0].date == ISO8601DateFormatter().date(from: "2027-04-12T23:30:00Z"))
        precondition(events[1].allDay && events[1].title.hasSuffix("short story"))
        let utc = sample.replacingOccurrences(of: ";TZID=America/Los_Angeles:20270412T163000", with: ":20270412T233000Z")
        let same = try AtlasCalendar.parse(utc)
        precondition(same[0].date == events[0].date)
        for bad in ["", "login", String(sample.dropLast(20)), sample.replacingOccurrences(of: "20270413", with: "20270230"),
                    sample.replacingOccurrences(of: "America/Los_Angeles", with: "Invalid/Zone"),
                    sample.replacingOccurrences(of: "END:VEVENT", with: "RRULE:FREQ=DAILY\nEND:VEVENT")] {
            do { _ = try AtlasCalendar.parse(bad); fatalError("Bad data accepted") }
            catch is AtlasFailure {}
        }
        let cancelled = try AtlasCalendar.parse(sample.replacingOccurrences(of: "UID:demo-essay", with: "UID:demo-essay\nSTATUS:CANCELLED"))
        precondition(cancelled.count == 1)
        let duplicate = try AtlasCalendar.parse(sample.replacingOccurrences(of: "demo-essay", with: "demo-report"))
        precondition(duplicate.count == 1)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let storage = dir.appendingPathComponent("progress")
        let plan = AtlasAgenda(storage: storage)
        try plan.load(sample)
        plan.search = "BIO"
        precondition(plan.visible.count == 1)
        try plan.toggle(events[0])
        precondition(plan.visible.isEmpty && plan.finished.count == 1)
        let restored = AtlasAgenda(storage: storage)
        try restored.load(utc)
        precondition(restored.visible.count == 1 && restored.finished.contains(events[0].id))
        restored.course = "English"
        precondition(restored.visible.count == 1)
        do { try restored.load("bad"); fatalError() } catch is AtlasFailure {}
        precondition(restored.visible.count == 1)
        let raw = try String(contentsOf: storage, encoding: .utf8)
        precondition(!raw.contains("demo-report") && !raw.contains("Biology"))
        restored.filter = .done
        restored.course = nil
        precondition(restored.visible.first?.title == "Lab report, part one")
        try restored.toggle(events[0])
        precondition(restored.finished.isEmpty)
        let calendar = Calendar.current
        let midnight = calendar.startOfDay(for: events[1].date!)
        precondition(!events[1].overdue(at: midnight.addingTimeInterval(8630)))
        precondition(events[1].overdue(at: calendar.date(byAdding: .day, value: 1, to: midnight)!))
        let withAlarm = sample.replacingOccurrences(of: "END:VEVENT", with: "BEGIN:VALARM\nSUMMARY:Ignore me\nEND:VALARM\nURL:file:///invalid\nEND:VEVENT")
        let alarm = try AtlasCalendar.parse(withAlarm.replacingOccurrences(of: "\n", with: "\r\n"))
        precondition(alarm.map(\.title) == events.map(\.title))
        restored.now = midnight
        restored.filter = .late
        precondition(restored.visible.allSatisfy { $0.overdue(at: midnight) })
        restored.reset()
        restored.day = midnight
        precondition(restored.visible.contains { $0.id == events[1].id })
        let previous = restored.items.map(\.id)
        try Data("corrupt".utf8).write(to: storage)
        do { try restored.load(sample); fatalError("Corrupt progress was silently reset") }
        catch AtlasFailure.progress {}
        precondition(restored.items.map(\.id) == previous)
        let untouched = try String(contentsOf: storage, encoding: .utf8)
        precondition(untouched == "corrupt")
        print("Atlas tests passed")
    }
}
