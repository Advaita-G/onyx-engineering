import SwiftUI

@main struct OnyxAtlas: App {
    @StateObject private var agenda = AtlasAgenda(storage: FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Onyx/Atlas/checkoffs.json"))

    var body: some Scene {
        Window("Onyx · Atlas", id: "agenda") {
            AtlasView(agenda: agenda).preferredColorScheme(.dark)
        }.defaultSize(width: 970, height: 690).windowResizability(.contentMinSize)
    }
}
