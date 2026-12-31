import SwiftUI

@main
struct SplashApp: App {
    @State private var session = GameSession()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(session)
                .preferredColorScheme(.dark)
                .task { await session.load() }
                .onChange(of: scenePhase) { _, phase in
                    // Solo salir de la app pausa. Plegar el Duo no pasa por segundo plano.
                    if phase == .background { session.enterBackground() }
                    if phase == .active { session.becomeActive() }
                }
        }
    }
}
