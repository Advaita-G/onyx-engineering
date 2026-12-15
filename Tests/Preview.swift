import SwiftUI

/// Render synthetic data into an offscreen window. The window stays transparent, offscreen and outside the app switcher.
@main struct Preview {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        app.finishLaunching()
        let directory = URL(fileURLWithPath: CommandLine.arguments[1])
        let clock = Calendar.current.date(from: DateComponents(year: 2027, month: 4, day: 12, hour: 14))!
        let agenda = AtlasAgenda(storage: directory.appendingPathComponent("test-progress"), now: clock)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 970, height: 690),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: .darkAqua)
        let host = NSHostingView(rootView: AtlasView(agenda: agenda))
        window.contentView = host
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.ignoresCycle, .transient]
        window.setFrameOrigin(NSPoint(x: -90000, y: -90000))
        window.order(.below, relativeTo: 0)
        defer { window.orderOut(nil) }
        func capture(_ name: String) throws {
            RunLoop.main.run(until: Date().addingTimeInterval(0.25))
            host.layoutSubtreeIfNeeded()
            let bounds = host.bounds
            let image = host.bitmapImageRepForCachingDisplay(in: bounds)!
            host.cacheDisplay(in: bounds, to: image)
            let png = image.representation(using: .png, properties: [:])!
            try png.write(to: directory.appendingPathComponent(name + ".png"))
            print(name, bounds.size)
        }
        try capture("atlas")
        // Deliver local events only to this test window. Nothing goes to the system input queue.
        func click(_ x: CGFloat, _ y: CGFloat) {
            let point = NSPoint(x: x, y: host.bounds.height - y)
            for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                    timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
                    eventNumber: 0, clickCount: 1, pressure: 1)!
                window.sendEvent(event)
                RunLoop.main.run(until: Date().addingTimeInterval(0.04))
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
        }
        click(499, 161)
        precondition(agenda.day == agenda.days[2] && agenda.visible.count == 4)
        click(84, 301)
        precondition(agenda.day == agenda.days[2] && agenda.course == "Algebra" && agenda.visible.count == 1)
        click(496, 160)
        precondition(agenda.day == nil && agenda.visible.count == 2)
        click(84, 301)
        click(259, 308)
        precondition(agenda.finished.count == 3)
        click(86, 199)
        precondition(agenda.filter == .done && agenda.visible.count == 3)
        click(259, 308)
        precondition(agenda.finished.count == 2)
        click(64, 119)
        precondition(agenda.filter == .open)
        click(84, 301)
        precondition(agenda.course == "Algebra" && agenda.visible.count == 2)
        print("Day, checkoff, reopen and course controls passed")
        agenda.showExample()
        window.setContentSize(NSSize(width: 780, height: 545))
        agenda.day = agenda.days[2]
        try capture("day")
        agenda.search = "unlikely"
        try capture("empty")
        agenda.reset()
        agenda.filter = .done
        try capture("done")
        try agenda.replace([AtlasItem(uid: "long", title: String(repeating: "A long assignment with punctuation, ", count: 5), course: "Environmental science and climate policy, Honors", date: nil)], source: "Synthetic stress test")
        agenda.problem = AtlasFailure.invalid.localizedDescription
        try capture("long")
    }
}
