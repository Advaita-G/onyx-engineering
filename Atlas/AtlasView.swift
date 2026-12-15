import SwiftUI
import UniformTypeIdentifiers

private let mint = Color(red: 0.30, green: 0.88, blue: 0.72)
private let canvas = Color(red: 0.078, green: 0.085, blue: 0.10)
private let secondaryInk = Color(white: 0.73)
private func face(_ size: CGFloat, _ bold: Bool = false) -> Font {
    .custom(bold ? "AvenirNext-DemiBold" : "AvenirNext-Medium", size: size)
}

private struct Press: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.63 : 1).contentShape(Rectangle())
    }
}

struct AtlasView: View {
    @ObservedObject var agenda: AtlasAgenda
    var cachedWeek: (() -> Void)?
    @FocusState private var searching: Bool
    private var cal: Calendar { agenda.calendar }
    private var counts: [Date: Int] {
        Dictionary(grouping: agenda.matching.compactMap(\.date), by: { cal.startOfDay(for: $0) }).mapValues(\.count)
    }
    private var courseNames: [String] { agenda.courses }

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 222).background(Color.white.opacity(0.035))
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                header.padding(.top, 24)
                week.padding(.vertical, 18)
                if let problem = agenda.problem {
                    HStack {
                        Image(systemName: "exclamationmark.triangle")
                        Text(problem).fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button("Dismiss") { agenda.problem = nil }
                    }.foregroundStyle(Color.orange).padding(.bottom, 12)
                }
                Divider()
                list
                Divider()
                HStack {
                    Image(systemName: "lock")
                    Text("Checkoffs stay on this Mac. Nothing is submitted to Schoology.")
                }.font(face(12)).foregroundStyle(secondaryInk).padding(.vertical, 13)
            }.padding(.horizontal, 25)
        }
        .frame(minWidth: 780, minHeight: 545)
        .background(canvas).foregroundStyle(.white).tint(mint).font(face(14))
        .environment(\.colorScheme, .dark)
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { agenda.now = $0 }
    }

    private var sidebar: some View {
        let courses = courseNames
        let open = agenda.items.filter { !agenda.finished.contains($0.id) }
        let byCourse = Dictionary(grouping: open, by: \.course)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 11) {
                Image(systemName: "globe.americas.fill").font(.system(size: 29)).foregroundStyle(mint)
                VStack(alignment: .leading, spacing: 0) {
                    Text("Atlas").font(face(23, true))
                    Text("ONYX").tracking(2.3).font(face(10, true)).foregroundStyle(secondaryInk)
                }
            }.padding(.leading, 8).padding(.bottom, 21)
            ForEach(AtlasAgenda.Filter.allCases, id: \.self) { filter in
                let active = agenda.filter == filter
                let number = filter == .done ? agenda.items.count - open.count :
                    filter == .late ? open.filter { $0.overdue(at: agenda.now) }.count : open.count
                Button {
                    agenda.filter = filter
                    agenda.day = nil
                    agenda.course = nil
                    agenda.search = ""
                } label: {
                    HStack {
                        Image(systemName: filter == .open ? "tray" : filter == .late ? "clock" : "checkmark.circle")
                            .frame(width: 19)
                        Text(filter.rawValue)
                        Spacer()
                        Text("\(number)").monospacedDigit()
                    }.padding(.horizontal, 11).frame(height: 35)
                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(active ? 0.10 : 0)))
                        .foregroundStyle(active ? mint : .white)
                }.buttonStyle(Press())
            }
            Divider().padding(.vertical, 12)
            Text("Courses").font(face(13, true)).foregroundStyle(secondaryInk).padding(.leading, 10)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(courses, id: \.self) { course in
                        Button {
                            agenda.course = agenda.course == course ? nil : course
                        } label: {
                            HStack {
                                Image(systemName: agenda.course == course ? "checkmark.circle.fill" : "book.closed")
                                    .frame(width: 18)
                                Text(course).lineLimit(2).multilineTextAlignment(.leading)
                                Spacer(minLength: 3)
                                if agenda.filter == .open { Text("\(byCourse[course]?.count ?? 0)").foregroundStyle(secondaryInk) }
                            }.foregroundStyle(agenda.course == course ? mint : .white)
                                .padding(.horizontal, 10).padding(.vertical, 7).frame(maxWidth: .infinity)
                        }.buttonStyle(Press()).help(course)
                    }
                }
            }
            if !agenda.sample {
                Button("Return to sample") { agenda.showExample() }.disabled(agenda.loading)
            }
            if let cachedWeek {
                Button(agenda.loading ? "Reading cache…" : "Load Schoology week", action: cachedWeek)
                    .disabled(agenda.loading)
            }
            Button(action: chooseFile) {
                Label("Import calendar", systemImage: "square.and.arrow.down")
                    .font(face(14, true)).foregroundStyle(canvas).frame(maxWidth: .infinity, minHeight: 37)
                    .background(mint, in: RoundedRectangle(cornerRadius: 9))
            }.buttonStyle(Press()).keyboardShortcut("o").disabled(agenda.loading)
            Text("Schoology .ics file").font(face(12)).foregroundStyle(secondaryInk).frame(maxWidth: .infinity)
        }.padding(.horizontal, 14).padding(.top, 25).padding(.bottom, 16)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(agenda.filter == .open ? "Agenda" : agenda.filter.rawValue).font(face(29, true))
                Spacer()
                HStack(spacing: 7) {
                    Button { searching = true } label: { Image(systemName: "magnifyingglass") }
                        .buttonStyle(Press()).keyboardShortcut("f").accessibilityLabel("Search assignments")
                    TextField("Search assignments", text: $agenda.search).textFieldStyle(.plain).focused($searching)
                    if !agenda.search.isEmpty {
                        Button { agenda.search = "" } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(Press()).accessibilityLabel("Clear search")
                    }
                }.foregroundStyle(secondaryInk).padding(9).frame(width: 207)
                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
            }
            HStack {
                Text(agenda.source).foregroundStyle(secondaryInk).lineLimit(2).help(agenda.source)
                Spacer()
                if agenda.course != nil || agenda.day != nil || !agenda.search.isEmpty {
                    Button("Clear filters") { agenda.course = nil; agenda.day = nil; agenda.search = "" }
                        .buttonStyle(Press()).foregroundStyle(mint)
                }
            }.font(face(13))
        }
    }

    private var week: some View {
        let totals = counts
        let days = agenda.days
        let peak = max(1, days.map { totals[$0] ?? 0 }.max() ?? 1)
        return HStack(spacing: 7) {
            ForEach(days, id: \.self) { date in
                let count = totals[date] ?? 0
                let selected = agenda.day == date
                let today = date == days.first
                Button {
                    agenda.day = selected ? nil : date
                } label: {
                    VStack(spacing: 7) {
                        Text(date.formatted(.dateTime.weekday(.abbreviated))).font(face(12, true))
                        Text(date.formatted(.dateTime.day())).font(face(20, true))
                        HStack(alignment: .bottom, spacing: 6) {
                            RoundedRectangle(cornerRadius: 3).fill(selected ? canvas : mint.opacity(today ? 1 : 0.72))
                                .frame(width: 9, height: count > 0 ? 28 * CGFloat(count) / CGFloat(peak) : 1)
                            Text("\(count)").font(face(12, true))
                        }.frame(height: 29, alignment: .bottom)
                    }.frame(maxWidth: .infinity).padding(.vertical, 10)
                        .foregroundStyle(selected ? canvas : today ? mint : Color.white)
                        .background(selected ? mint : Color.white.opacity(today ? 0.105 : 0.044), in: RoundedRectangle(cornerRadius: 10))
                }.buttonStyle(Press()).accessibilityLabel("\(date.formatted(date: .complete, time: .omitted)), \(count) items")
                    .help("Filter by \(date.formatted(date: .abbreviated, time: .omitted))")
            }
        }
    }

    private func heading(_ date: Date?) -> String {
        guard let date else { return "No date" }
        if cal.isDate(date, inSameDayAs: agenda.now) { return "Today" }
        if let tomorrow = cal.date(byAdding: .day, value: 1, to: agenda.now),
           cal.isDate(date, inSameDayAs: tomorrow) { return "Tomorrow" }
        return date.formatted(.dateTime.weekday(.wide).month().day().year())
    }

    private var list: some View {
        let rows = agenda.visible
        let groups = Dictionary(grouping: rows) { $0.date.map { cal.startOfDay(for: $0) } ?? .distantFuture }
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if rows.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "tray").font(.system(size: 29)).foregroundStyle(mint)
                        Text(agenda.items.isEmpty ? "No items in this snapshot" : "No matching assignments").font(face(18, true))
                        if !agenda.items.isEmpty { Button("Show all open items") { agenda.reset() } }
                    }.frame(maxWidth: .infinity).padding(.top, 46)
                }
                ForEach(groups.keys.sorted(), id: \.self) { date in
                    let entries = groups[date] ?? []
                    HStack {
                        Text(heading(entries.first?.date)).font(face(17, true))
                        Text("\(entries.count) " + (entries.count == 1 ? "item" : "items")).font(face(13)).foregroundStyle(secondaryInk)
                    }.padding(.top, 17).padding(.bottom, 5)
                    ForEach(entries) { item in
                        row(item)
                        Divider()
                    }
                }
            }
        }
    }

    private func row(_ item: AtlasItem) -> some View {
        let done = agenda.finished.contains(item.id)
        let late = !done && item.overdue(at: agenda.now)
        return HStack(spacing: 13) {
            Button {
                do { try agenda.toggle(item) }
                catch { agenda.problem = "Couldn’t save this checkoff. Try again." }
            } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: 19))
                    .foregroundStyle(done ? mint : secondaryInk).frame(width: 26, height: 32)
            }.buttonStyle(Press()).accessibilityLabel((done ? "Reopen " : "Check off ") + item.title)
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).font(face(15, true)).strikethrough(done).fixedSize(horizontal: false, vertical: true)
                Text(item.course).font(face(13)).foregroundStyle(secondaryInk).lineLimit(2).help(item.course)
            }
            Spacer(minLength: 5)
            if let date = item.date {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(item.allDay ? "All day" : date.formatted(date: .omitted, time: .shortened))
                    if late { Text("Past due").font(face(12, true)) }
                }.foregroundStyle(late ? .orange : secondaryInk).fixedSize()
            }
        }.padding(.vertical, 10)
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "ics") ?? .calendarEvent]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        agenda.loading = true
        Task {
            defer { agenda.loading = false }
            do {
                let rows = try await Task.detached(priority: .userInitiated) {
                    let input = try FileHandle(forReadingFrom: url)
                    defer { try? input.close() }
                    let data = try input.read(upToCount: AtlasCalendar.byteLimit + 1) ?? Data()
                    guard data.count <= AtlasCalendar.byteLimit else { throw AtlasFailure.tooLarge }
                    guard let text = String(data: data, encoding: .utf8) else { throw AtlasFailure.invalid }
                    return try AtlasCalendar.parse(text)
                }.value
                try agenda.replace(rows, source: "Calendar snapshot · " + Date().formatted(date: .abbreviated, time: .shortened))
            } catch { agenda.problem = (error as? AtlasFailure)?.errorDescription ?? "Couldn’t open that file." }
        }
    }
}
