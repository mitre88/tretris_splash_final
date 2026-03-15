/*
 TetrisSplashApp.swift
 Punto de entrada principal de TetrisSplash.
 Configura la escena principal y el estado global de la app.
*/

import SwiftUI

/// Punto de entrada principal de la aplicacion TetrisSplash.
@main
struct TetrisSplashApp: App {

    // MARK: - Estado Global

    /// Estado global del juego compartido en toda la app.
    @State private var gameViewModel = GameViewModel()

    // MARK: - Scene

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(gameViewModel)
                // Preferencia de color scheme — soporta dark mode nativo
                .preferredColorScheme(.dark)
        }
    }
}
