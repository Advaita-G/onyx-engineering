import Foundation
import Combine

final class AtlasAgenda: ObservableObject {
    enum Filter: String, CaseIterable {
        case open = "Open", late = "Past due", done = "Done"
    }

    @Published private(set) var items: [AtlasItem] = []
    @Published private(set) var finished: Set<String> = []
    @Published private(set) var source = "Sample week"
    @Published private(set) var sample = true
    @Published var filter = Filter.open
    @Published var course: String?
    @Published var day: Date?
    @Published var search = ""
    @Published var now: Date
    @Published var problem: String?
    @Published var loading = false
    private let storage: URL
    var calendar: Calendar { .current }

    init(storage: URL, now: Date = Date()) {
        self.storage = storage
        self.now = now
        showExample()
    }

    func showExample() {
        let start = calendar.startOfDay(for: now)
        let examples = [
            (-1, 17, "Revise the opening paragraph", "English"),
            (0, 16, "Graph the flight of a soccer ball", "Physics"),
            (0, 19, "Read chapter 6 and choose two quotes", "English"),
            (0, 21, "Practice solving systems of equations", "Algebra"),
            (1, 9, "Bring a leaf sample to class", "Biology"),
            (1, 18, "Finish the motion lab graphs", "Physics"),
            (2, 15, "Quiz on linear functions", "Algebra"),
            (2, 17, "Label the parts of a cell", "Biology"),
            (2, 18, "Peer review a short story", "English"),
            (2, 20, "Write a loop to sort scores", "Computer Science"),
            (4, 14, "Submit the lab notebook", "Physics"),
            (5, 17, "Plan the group presentation", "English"),
            (5, 21, "Build a number guessing game", "Computer Science"),
            (6, 18, "Model plant growth", "Biology")
        ]
        items = examples.enumerated().map { i, value in
            let base = calendar.date(byAdding: .day, value: value.0, to: start)!
            return AtlasItem(uid: "example-\(i)", title: value.2, course: value.3,
                             date: calendar.date(bySettingHour: value.1, minute: 0, second: 0, of: base))
        }
        sample = true
        source = "Sample week"
        finished = [items[0].id, items[1].id]
        reset()
    }

    func reset() {
        day = nil
        course = nil
        search = ""
        filter = .open
        problem = nil
    }

    func load(_ text: String) throws {
        let parsed = try AtlasCalendar.parse(text)
        try replace(parsed, source: "Calendar snapshot · " + now.formatted(date: .abbreviated, time: .shortened))
    }

    func replace(_ rows: [AtlasItem], source: String) throws {
        let checks: Set<String>
        if FileManager.default.fileExists(atPath: storage.path) {
            do { checks = try JSONDecoder().decode(Set<String>.self, from: Data(contentsOf: storage)) }
            catch { throw AtlasFailure.progress }
        } else { checks = [] }
        items = rows.sorted(by: AtlasItem.ordered)
        finished = checks
        self.source = source
        sample = false
        reset()
    }

    func toggle(_ item: AtlasItem) throws {
        var updated = finished
        if updated.remove(item.id) == nil { updated.insert(item.id) }
        if !sample {
            try FileManager.default.createDirectory(at: storage.deletingLastPathComponent(),
                withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try JSONEncoder().encode(updated).write(to: storage, options: .atomic)
        }
        finished = updated
    }

    var courses: [String] { Set(items.map(\.course)).sorted() }
    var days: [Date] {
        let first = calendar.startOfDay(for: now)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
    }
    var matching: [AtlasItem] {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return items.filter { row in
            guard course == nil || row.course == course,
                  term.isEmpty || row.title.localizedCaseInsensitiveContains(term) ||
                    row.course.localizedCaseInsensitiveContains(term) else { return false }
            let done = finished.contains(row.id)
            switch filter {
            case .open: return !done
            case .late: return !done && row.overdue(at: now)
            case .done: return done
            }
        }
    }
    var visible: [AtlasItem] {
        guard let day else { return matching }
        return matching.filter { row in row.date.map { calendar.isDate($0, inSameDayAs: day) } ?? false }
    }
}
