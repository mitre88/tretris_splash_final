/*
 ContentView.swift
 Vista raiz que gestiona la navegacion entre pantallas del juego.
 Muestra Home, Game o GameOver segun el estado del ViewModel.
*/

import SwiftUI

/// Vista raiz que enruta entre las pantallas principales de TetrisSplash.
struct ContentView: View {

    // MARK: - Environment

    @Environment(GameViewModel.self) private var gameViewModel

    // MARK: - Body

    var body: some View {
        ZStack {
            // Fondo oscuro global con gradiente profundo
            backgroundGradient

            // Enrutamiento entre pantallas segun estado del juego
            Group {
                switch gameViewModel.gameState {
                case .home:
                    HomeView()
                        .transition(.asymmetric(
                            insertion: .opacity.combined(with: .scale(scale: 0.95)),
                            removal: .opacity
                        ))

                case .playing, .paused:
                    GameView()
                        .transition(.asymmetric(
                            insertion: .move(edge: .bottom).combined(with: .opacity),
                            removal: .opacity
                        ))

                case .gameOver:
                    GameOverView()
                        .transition(.asymmetric(
                            insertion: .scale(scale: 0.8).combined(with: .opacity),
                            removal: .opacity
                        ))
                }
            }
            .animation(.spring(response: 0.5, dampingFraction: 0.8), value: gameViewModel.gameState)
        }
        .ignoresSafeArea()
    }

    // MARK: - Subviews Privadas

    /// Fondo global oscuro con gradiente de profundidad.
    private var backgroundGradient: some View {
        LinearGradient(
            colors: [
                Color(red: 0.04, green: 0.04, blue: 0.12),
                Color(red: 0.02, green: 0.02, blue: 0.08)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}

#Preview {
    ContentView()
        .environment(GameViewModel())
}
