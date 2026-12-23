import SwiftUI

@main struct NoteApp: App {
    @State private var model = NoteModel()
    @Environment(\.scenePhase) private var phase
    private let prefs = Prefs.shared

    var body: some Scene {
        WindowGroup {
            NoteView(model: model)
                .preferredColorScheme(prefs.theme.scheme)
                .onOpenURL { url in Task { await model.open([url]) } }
                .onChange(of: phase) {
                    if phase == .active { Task { await model.reloadChangedFiles() } } else { model.saveSession() }
                }
        }
    }
}
