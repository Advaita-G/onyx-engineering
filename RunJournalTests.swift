import Foundation

@main struct RunJournalTests {
    static func check(_ condition: Bool, _ note: String) { assert(condition, note) }
    static func main() throws {
        // Simulate losing the process on either side of the same file operation.
        if CommandLine.arguments.count == 4, CommandLine.arguments[1] == "--interrupt" {
            let dir = URL(fileURLWithPath: CommandLine.arguments[2])
            let log = RunJournal(directory: dir)
            try log.begin(label: "Write receipt", tier: "act", idempotence: .nonIdempotent)
            if CommandLine.arguments[3] == "after" {
                try Data("once".utf8).write(to: dir.appendingPathComponent("receipt"))
            }
            _exit(23)
        }
        let root = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("OnyxJournal-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        var clock = Date(timeIntervalSince1970: 1_000_000)
        let journal = RunJournal(directory: root, now: { clock })

        check(try journal.entries().isEmpty && (try journal.recoverUnfinished()).isEmpty, "empty journal")
        let a = try journal.begin(label: "Create folder Taxes\nand move files", tier: "act", idempotence: .nonIdempotent, precondition: "Finder")
        let b = try journal.begin(label: "Read screen", tier: "observe", idempotence: .readOnly)
        try journal.finish(b, as: .done)
        check(try journal.entries().first(where: { $0.id == a })?.label == "Create folder Taxes and move files", "label is one line")
        check(!String(decoding: try Data(contentsOf: root.appendingPathComponent("journal.aesgcm")), as: UTF8.self).contains("Taxes"), "file is encrypted")

        // A fresh reader finds the open step and reports it unknown, exactly once, never as done.
        let afterCrash = RunJournal(directory: root, now: { clock })
        let recovered = try afterCrash.recoverUnfinished()
        check(recovered.count == 1 && recovered[0].id == a && recovered[0].state == .unknown && recovered[0].idempotence == .nonIdempotent, "open step recovered as unknown")
        check(try afterCrash.recoverUnfinished().isEmpty, "reported once")
        check(try afterCrash.entries().first(where: { $0.id == b })?.state == .done, "closed step stays done")

        // Resume only when fresh and the precondition still holds.
        check(journal.canResume(recovered[0], currentPrecondition: "Finder") && !journal.canResume(recovered[0], currentPrecondition: "Safari"), "precondition revalidated")
        clock = clock.addingTimeInterval(RunJournal.ttl + 5)
        check(!journal.canResume(recovered[0], currentPrecondition: "Finder"), "expired checkpoint cannot resume")
        check(try journal.entries().isEmpty, "expired entries purged on read")

        for stage in ["before", "after"] {
            let dir = root.appendingPathComponent(stage)
            let child = Process()
            child.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
            child.arguments = ["--interrupt", dir.path, stage]
            try child.run()
            child.waitUntilExit()
            check(child.terminationStatus == 23, "child reached interruption point")
            let reader = RunJournal(directory: dir)
            let steps = try reader.recoverUnfinished()
            check(steps.count == 1 && steps[0].state == .unknown, "interrupted outcome is unknown")
            check(try RunJournal(directory: dir).recoverUnfinished().isEmpty, "second restart is quiet")
            let exists = FileManager.default.fileExists(atPath: dir.appendingPathComponent("receipt").path)
            check(exists == (stage == "after"), "recovery leaves the file alone")
            print("Exit \(stage) write: file \(exists ? "present" : "absent"), outcome unknown, second recovery empty")
        }

        // Bounds.
        clock = Date(timeIntervalSince1970: 2_000_000)
        let pending = try journal.begin(label: "Still running", tier: "act", idempotence: .nonIdempotent)
        for index in 0..<(RunJournal.maxEntries + 10) { try journal.finish(try journal.begin(label: "step \(index)", tier: "act", idempotence: .idempotent), as: .done) }
        check(try journal.entries().count == RunJournal.maxEntries, "bounded")
        check(try journal.recoverUnfinished().map(\.id) == [pending], "rotation must retain unfinished actions")
        let full = RunJournal(directory: root.appendingPathComponent("full"))
        for _ in 0..<RunJournal.maxEntries {
            try full.begin(label: "Pending", tier: "act", idempotence: .nonIdempotent)
        }
        do {
            try full.begin(label: "Overflow", tier: "act", idempotence: .nonIdempotent)
            assertionFailure("start must fail when all slots are active")
        } catch RunJournalError.full {
            check(try full.recoverUnfinished().count == RunJournal.maxEntries, "all pending actions survived")
        }

        // Existing encrypted history must never trigger creation of a replacement key.
        let key = root.appendingPathComponent("journal.key")
        let original = try Data(contentsOf: key)
        try FileManager.default.removeItem(at: key)
        do { _ = try journal.entries(); assertionFailure("missing key accepted") } catch {}
        check(!FileManager.default.fileExists(atPath: key.path), "missing key was replaced")
        let damaged = Data([0x01])
        try damaged.write(to: key)
        do { _ = try journal.entries(); assertionFailure("damaged key accepted") } catch {}
        check(try Data(contentsOf: key) == damaged, "damaged key was overwritten")
        try original.write(to: key)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: key.path)
        check(try journal.entries().count == RunJournal.maxEntries, "restored key reads original journal")

        // Corruption is an error, not a silent reset.
        try Data("garbage".utf8).write(to: root.appendingPathComponent("journal.aesgcm"))
        var threw = false
        do { _ = try journal.entries() } catch { threw = true }
        check(threw, "corrupt journal is reported")
        try journal.eraseAll()
        check(try journal.entries().isEmpty, "erase")
        let perms = try FileManager.default.attributesOfItem(atPath: root.appendingPathComponent("journal.key").path)[.posixPermissions] as? Int
        check(perms == 0o600, "key file is 0600")
        print("RunJournalTests: PASS (intent before step, one-line labels, encrypted, crash recovery marks unknown once, precondition + TTL resume rules, bounded, corruption reported, erase, key 0600)")
    }
}
