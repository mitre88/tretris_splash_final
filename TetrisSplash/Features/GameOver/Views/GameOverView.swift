/*
 GameOverView.swift
 Pantalla de Game Over con estadisticas de la partida,
 high score y opciones para reiniciar o volver al menu.
*/

import SwiftUI

// MARK: - GameOverView

/// Pantalla de fin de juego con estadisticas detalladas.
struct GameOverView: View {

    // MARK: - Environment

    @Environment(GameViewModel.self) private var viewModel

    // MARK: - Estado Local

    /// Control de animacion de entrada.
    @State private var appeared = false

    /// Indica si se mostro un nuevo record.
    @State private var showNewRecord = false

    // MARK: - Body

    var body: some View {
        ZStack {
            // Fondo oscuro semitransparente
            gameOverBackground

            // Contenido centrado
            VStack(spacing: 0) {
                Spacer()

                // Titulo Game Over
                titleSection

                Spacer(minLength: 20)

                // Tarjeta de estadisticas
                statsCard

                Spacer(minLength: 24)

                // Botones de accion
                actionButtons

                Spacer(minLength: 40)
            }
            .padding(.horizontal, 24)

            // Badge de nuevo record
            if showNewRecord {
                newRecordBadge
            }
        }
        .ignoresSafeArea()
        .onAppear {
            // Verificar nuevo record
            showNewRecord = viewModel.stats.score >= viewModel.highScore && viewModel.stats.score > 0

            // Animacion de entrada escalonada
            withAnimation(.spring(response: 0.7, dampingFraction: 0.7).delay(0.1)) {
                appeared = true
            }

            // Haptico de game over
            HapticsManager.shared.error()
        }
    }

    // MARK: - Fondo

    private var gameOverBackground: some View {
        ZStack {
            Color.black.opacity(0.85)

            RadialGradient(
                colors: [
                    Color.red.opacity(0.15),
                    Color.clear
                ],
                center: .center,
                startRadius: 50,
                endRadius: 400
            )
        }
        .ignoresSafeArea()
    }

    // MARK: - Titulo

    private var titleSection: some View {
        VStack(spacing: 8) {
            // Icono de calavera o X
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 60))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.red, .orange],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .shadow(color: .red.opacity(0.5), radius: 20)
                .scaleEffect(appeared ? 1.0 : 0.3)
                .opacity(appeared ? 1.0 : 0.0)
                .animation(.spring(response: 0.6, dampingFraction: 0.5).delay(0.1), value: appeared)

            Text("GAME OVER")
                .font(.system(size: 44, weight: .black, design: .rounded))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.red, .orange, .red],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .shadow(color: .red.opacity(0.4), radius: 15)
                .offset(y: appeared ? 0 : 30)
                .opacity(appeared ? 1.0 : 0.0)
                .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.2), value: appeared)
        }
    }

    // MARK: - Tarjeta de Estadisticas

    private var statsCard: some View {
        VStack(spacing: 0) {
            // Encabezado de puntuacion principal
            VStack(spacing: 4) {
                Text("PUNTUACION FINAL")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(.secondary)

                Text("\(viewModel.stats.score)")
                    .font(.system(size: 52, weight: .black, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.white, .cyan],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .contentTransition(.numericText())
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)

            Divider()
                .background(Color.white.opacity(0.1))

            // Grid de estadisticas secundarias
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 0) {
                statItem(
                    title: "LINEAS",
                    value: "\(viewModel.stats.lines)",
                    icon: "line.3.horizontal",
                    color: .green
                )

                statItem(
                    title: "NIVEL",
                    value: "\(viewModel.stats.level)",
                    icon: "arrow.up.circle.fill",
                    color: .purple
                )

                Divider()
                    .background(Color.white.opacity(0.1))

                Divider()
                    .background(Color.white.opacity(0.1))

                statItem(
                    title: "MAX COMBO",
                    value: "x\(viewModel.stats.maxCombo)",
                    icon: "flame.fill",
                    color: .orange
                )

                statItem(
                    title: "PIEZAS",
                    value: "\(viewModel.stats.piecesPlaced)",
                    icon: "square.grid.2x2.fill",
                    color: .blue
                )

                if viewModel.stats.tetrisCount > 0 {
                    Divider()
                        .background(Color.white.opacity(0.1))

                    Divider()
                        .background(Color.white.opacity(0.1))

                    statItem(
                        title: "TETRIS",
                        value: "\(viewModel.stats.tetrisCount)x",
                        icon: "sparkles",
                        color: .yellow
                    )

                    statItem(
                        title: "MEJOR",
                        value: "\(viewModel.highScore)",
                        icon: "trophy.fill",
                        color: .yellow
                    )
                }
            }
            .padding(.bottom, 8)
        }
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 20))
        .overlay(
            RoundedRectangle(cornerRadius: 20)
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.2), Color.white.opacity(0.05)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .offset(y: appeared ? 0 : 50)
        .opacity(appeared ? 1.0 : 0.0)
        .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.35), value: appeared)
    }

    /// Item individual de estadistica en la grid.
    private func statItem(title: String, value: String, icon: String, color: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 18))
                .foregroundStyle(color)

            Text(value)
                .font(.system(.title2, design: .rounded, weight: .black))
                .foregroundStyle(.white)

            Text(title)
                .font(.system(.caption2, design: .rounded, weight: .bold))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
    }

    // MARK: - Botones

    private var actionButtons: some View {
        VStack(spacing: 12) {
            // Reiniciar — accion primaria
            Button(action: {
                HapticsManager.shared.impact(.medium)
                viewModel.startGame()
            }) {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 18, weight: .bold))
                    Text("JUGAR DE NUEVO")
                        .font(.system(.headline, design: .rounded, weight: .black))
                        .tracking(1)
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .background(
                    LinearGradient(
                        colors: [.green, Color(red: 0.1, green: 0.9, blue: 0.5)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    in: RoundedRectangle(cornerRadius: 14)
                )
                .shadow(color: .green.opacity(0.4), radius: 16, y: 6)
            }
            .buttonStyle(.plain)

            // Menu principal — accion secundaria
            Button(action: {
                HapticsManager.shared.selection()
                viewModel.returnToHome()
            }) {
                HStack(spacing: 8) {
                    Image(systemName: "house.fill")
                        .font(.system(size: 15))
                    Text("Menu Principal")
                        .font(.system(.callout, design: .rounded, weight: .semibold))
                }
                .foregroundStyle(.white.opacity(0.7))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
        }
        .offset(y: appeared ? 0 : 30)
        .opacity(appeared ? 1.0 : 0.0)
        .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.5), value: appeared)
    }

    // MARK: - Badge Nuevo Record

    private var newRecordBadge: some View {
        VStack {
            HStack(spacing: 8) {
                Image(systemName: "crown.fill")
                    .foregroundStyle(.yellow)

                Text("NUEVO RECORD!")
                    .font(.system(.callout, design: .rounded, weight: .black))
                    .foregroundStyle(.yellow)

                Image(systemName: "crown.fill")
                    .foregroundStyle(.yellow)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.yellow.opacity(0.15))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.yellow.opacity(0.5), lineWidth: 1)
                    )
            )
            .shadow(color: .yellow.opacity(0.3), radius: 15)
            .transition(.asymmetric(
                insertion: .scale(scale: 0.5).combined(with: .opacity),
                removal: .opacity
            ))

            Spacer()
        }
        .padding(.top, 60)
        .animation(.spring(response: 0.5, dampingFraction: 0.6).delay(0.8), value: showNewRecord)
    }
}

#Preview {
    GameOverView()
        .environment({
            let vm = GameViewModel()
            return vm
        }())
}
