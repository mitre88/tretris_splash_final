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
                    // Salir de la app pausa. Si solo queda tapada, la partida se congela y vuelve con cuenta.
                    switch phase {
                    case .active: session.becomeActive()
                    case .background: session.enterBackground()
                    default: session.resignActive()
                    }
                }
        }
    }
}
