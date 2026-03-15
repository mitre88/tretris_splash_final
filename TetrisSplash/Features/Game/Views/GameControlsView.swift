/*
 GameControlsView.swift
 Controles tactiles on-screen para el juego de Tetris.
 Botones de movimiento izquierda/derecha, rotacion, soft drop, hard drop y hold.
 Usa Liquid Glass nativo de iOS 26 para los controles.
*/

import SwiftUI

// MARK: - GameControlsView

/// Barra de controles on-screen ubicada en la parte inferior del juego.
struct GameControlsView: View {

    // MARK: - Environment

    @Environment(GameViewModel.self) private var viewModel

    // MARK: - Body

    var body: some View {
        HStack(spacing: 16) {
            // Grupo izquierdo: mover izquierda
            controlButton(
                icon: "arrow.left",
                color: .blue,
                action: { viewModel.moveLeft() }
            )
            .frame(maxWidth: .infinity)

            // Grupo central: rotar y hard drop
            VStack(spacing: 10) {
                // Rotar
                controlButton(
                    icon: "arrow.clockwise",
                    color: .purple,
                    size: 52,
                    action: { viewModel.rotate() }
                )

                // Hard Drop
                controlButton(
                    icon: "arrow.down.to.line.compact",
                    color: .orange,
                    size: 44,
                    action: { viewModel.hardDrop() }
                )
            }
            .frame(maxWidth: .infinity)

            // Grupo derecho: mover derecha
            controlButton(
                icon: "arrow.right",
                color: .blue,
                action: { viewModel.moveRight() }
            )
            .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(Color.white.opacity(0.15), lineWidth: 1)
        )
    }

    // MARK: - Boton de Control

    /// Crea un boton de control con icono SF Symbol y efecto Liquid Glass.
    private func controlButton(
        icon: String,
        color: Color,
        size: CGFloat = 50,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.4, weight: .bold))
                .foregroundStyle(color)
                .frame(width: size, height: size)
                .background(
                    Circle()
                        .fill(color.opacity(0.15))
                        .overlay(
                            Circle()
                                .stroke(color.opacity(0.3), lineWidth: 1)
                        )
                )
        }
        .buttonStyle(ControlButtonStyle())
    }
}

// MARK: - ControlButtonStyle

/// Estilo de boton para controles del juego con animacion de presion.
struct ControlButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.88 : 1.0)
            .opacity(configuration.isPressed ? 0.75 : 1.0)
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

#Preview {
    GameControlsView()
        .environment(GameViewModel())
        .padding()
        .background(Color.black)
}
