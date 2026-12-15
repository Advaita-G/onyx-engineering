import Foundation
import CryptoKit

struct AtlasItem: Identifiable {
    let id: String
    let title: String
    let course: String
    let date: Date?
    let allDay: Bool

    init(uid: String, title: String, course: String, date: Date?, allDay: Bool = false) {
        id = Data(SHA256.hash(data: Data(uid.utf8))).base64EncodedString()
        self.title = title
        self.course = course
        self.date = date
        self.allDay = allDay
    }

    func overdue(at now: Date) -> Bool {
        guard let date else { return false }
        return date < (allDay ? Calendar.current.startOfDay(for: now) : now)
    }
}

enum AtlasFailure: String, LocalizedError {
    case invalid = "Couldn’t read that calendar. Choose a complete Schoology .ics export."
    case recurring = "Repeated events aren’t supported. Export individual deadlines instead."
    case tooLarge = "Choose a calendar under 5 MB with at most 5,000 events."
    case empty = "No active events found. Check the calendar export."
    case dates = "An event has an invalid date or an unsupported time zone."
    case progress = "Couldn’t read saved checkoffs. Your file hasn’t been changed."
    var errorDescription: String? { rawValue }
}

/// A deliberate subset of iCalendar. Never interpret descriptions, attachments, alarms or URLs.
enum AtlasCalendar {
    static let byteLimit = 5_000_000
    private struct Field {
        let value: String
        let parameters: [String]
    }

    private static func date(_ field: Field) throws -> (Date, Bool) {
        let utc = field.value.hasSuffix("Z")
        let text = utc ? String(field.value.dropLast()) : field.value
        let allDay = text.count == 8
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.isLenient = false
        formatter.dateFormat = allDay ? "yyyyMMdd" : "yyyyMMdd'T'HHmmss"
        formatter.timeZone = utc ? TimeZone(secondsFromGMT: 0) : .current
        if let param = field.parameters.first(where: { $0.uppercased().hasPrefix("TZID=") }) {
            guard !utc, let zone = TimeZone(identifier: String(param.dropFirst(5)).trimmingCharacters(in: CharacterSet(charactersIn: "\""))) else { throw AtlasFailure.dates }
            if !allDay { formatter.timeZone = zone }
        }
        guard !(allDay && utc), let result = formatter.date(from: text),
              formatter.string(from: result) == text else { throw AtlasFailure.dates }
        return (result, allDay)
    }

    private static func unescape(_ text: String) -> String {
        var output = "", escaped = false
        for character in text {
            if escaped {
                output.append(character == "n" || character == "N" ? " " : character)
                escaped = false
            } else if character == "\\" { escaped = true }
            else { output.append(character) }
        }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func parse(_ raw: String) throws -> [AtlasItem] {
        guard raw.utf8.count <= byteLimit else { throw AtlasFailure.tooLarge }
        let lines = raw.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\n ", with: "").replacingOccurrences(of: "\n\t", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{FEFF}")))
            .split(separator: "\n")
        guard lines.first == "BEGIN:VCALENDAR", lines.last == "END:VCALENDAR" else { throw AtlasFailure.invalid }
        var stack = [String](), fields = [String: Field](), byID = [String: AtlasItem]()
        var count = 0
        for line in lines.dropFirst().dropLast() {
            guard let colon = line.firstIndex(of: ":") else { throw AtlasFailure.invalid }
            let parts = line[..<colon].split(separator: ";").map(String.init)
            guard let name = parts.first?.uppercased() else { throw AtlasFailure.invalid }
            let value = String(line[line.index(after: colon)...])
            if name == "BEGIN" {
                guard value != "VCALENDAR", value != "VEVENT" || stack.isEmpty else { throw AtlasFailure.invalid }
                stack.append(value)
                if value == "VEVENT" {
                    fields.removeAll()
                    count += 1
                    guard count <= 5_000 else { throw AtlasFailure.tooLarge }
                }
            } else if name == "END" {
                guard stack.popLast() == value else { throw AtlasFailure.invalid }
                guard value == "VEVENT" else { continue }
                guard let uid = fields["UID"]?.value, !uid.isEmpty else { throw AtlasFailure.invalid }
                if fields["STATUS"]?.value.uppercased() == "CANCELLED" {
                    byID.removeValue(forKey: uid)
                    continue
                }
                guard let start = fields["DUE"] ?? fields["DTSTART"],
                      let title = fields["SUMMARY"].map({ unescape($0.value) }), !title.isEmpty else { throw AtlasFailure.invalid }
                let (when, allDay) = try date(start)
                let course = unescape(fields["CATEGORIES"]?.value ?? fields["LOCATION"]?.value ?? "")
                byID[uid] = AtlasItem(uid: "ics:" + uid, title: title, course: course.isEmpty ? "Schoology" : course, date: when, allDay: allDay)
            } else if stack == ["VEVENT"] {
                if ["RRULE", "RDATE", "RECURRENCE-ID", "EXDATE"].contains(name) { throw AtlasFailure.recurring }
                fields[name] = Field(value: value, parameters: Array(parts.dropFirst()))
            }
        }
        guard stack.isEmpty else { throw AtlasFailure.invalid }
        guard !byID.isEmpty else { throw AtlasFailure.empty }
        return byID.values.sorted(by: AtlasItem.ordered)
    }
}

extension AtlasItem {
    static func ordered(_ a: Self, _ b: Self) -> Bool {
        let left = a.date ?? .distantFuture, right = b.date ?? .distantFuture
        if left != right { return left < right }
        return a.title == b.title ? a.id < b.id : a.title < b.title
    }
}
