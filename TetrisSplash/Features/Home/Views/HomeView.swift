/*
 HomeView.swift
 Pantalla de inicio de TetrisSplash con animacion de piezas cayendo
 y botones con estilo Liquid Glass nativo de iOS 26.
*/

import SwiftUI

// MARK: - HomeView

/// Pantalla principal de inicio con animacion de presentacion.
struct HomeView: View {

    // MARK: - Environment

    @Environment(GameViewModel.self) private var viewModel

    // MARK: - Estado Local

    /// Control de animacion de entrada de elementos.
    @State private var appeared = false

    /// Piezas decorativas cayendo en el fondo.
    @State private var decorativePieces: [DecorativePiece] = []

    /// Temporizador para el loop de animacion del fondo.
    @State private var animationPhase: Double = 0

    // MARK: - Body

    var body: some View {
        ZStack {
            // Fondo oscuro con gradiente
            homeBackground

            // Piezas decorativas cayendo en el fondo
            decorativeBackground

            // Contenido principal centrado
            VStack(spacing: 0) {
                Spacer()

                // Logo y titulo
                titleSection

                Spacer()

                // Botones de accion
                actionButtons

                // High score
                highScoreSection

                Spacer(minLength: 50)
            }
            .padding(.horizontal, 32)
        }
        .onAppear {
            withAnimation(.spring(response: 0.8, dampingFraction: 0.7).delay(0.1)) {
                appeared = true
            }
            generateDecorativePieces()
            startBackgroundAnimation()
        }
        .ignoresSafeArea()
    }

    // MARK: - Fondo

    private var homeBackground: some View {
        ZStack {
            // Gradiente oscuro base
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.04, blue: 0.15),
                    Color(red: 0.02, green: 0.02, blue: 0.10)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            // Resplandor central ambiental
            RadialGradient(
                colors: [
                    Color.purple.opacity(0.2),
                    Color.blue.opacity(0.1),
                    Color.clear
                ],
                center: .center,
                startRadius: 50,
                endRadius: 350
            )
        }
        .ignoresSafeArea()
    }

    // MARK: - Piezas Decorativas de Fondo

    private var decorativeBackground: some View {
        GeometryReader { geometry in
            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    let now = timeline.date.timeIntervalSinceReferenceDate
                    let cellSize: CGFloat = 28

                    for piece in decorativePieces {
                        // Calcular posicion actual segun el tiempo
                        let elapsed = now - piece.startTime
                        let cycleTime = piece.duration
                        let progress = elapsed.truncatingRemainder(dividingBy: cycleTime) / cycleTime
                        let y = -50 + progress * (size.height + 100)
                        let x = piece.xPosition

                        // Opacidad segun posicion
                        let fadeIn = min(1.0, progress * 5)
                        let fadeOut = max(0.0, 1.0 - (progress - 0.8) * 5)
                        let opacity = min(fadeIn, fadeOut) * 0.3

                        context.opacity = opacity

                        // Dibujar celdas de la pieza
                        for cell in piece.cells {
                            let cellX = x + CGFloat(cell.column) * cellSize
                            let cellY = y + CGFloat(cell.row) * cellSize

                            let rect = CGRect(x: cellX, y: cellY, width: cellSize - 2, height: cellSize - 2)
                            let path = Path(roundedRect: rect, cornerRadius: 4)

                            let fillColor = piece.color
                            context.fill(path, with: .color(fillColor.opacity(1.0)))
                        }
                    }
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    // MARK: - Seccion de Titulo

    private var titleSection: some View {
        VStack(spacing: 16) {
            // Icono animado
            ZStack {
                // Resplandor del icono
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.cyan.opacity(0.4), Color.clear],
                            center: .center,
                            startRadius: 20,
                            endRadius: 70
                        )
                    )
                    .frame(width: 140, height: 140)
                    .scaleEffect(appeared ? 1.0 : 0.3)
                    .opacity(appeared ? 1.0 : 0.0)

                // Bloques decorativos del icono
                VStack(spacing: 3) {
                    HStack(spacing: 3) {
                        blockIcon(color: .cyan)
                        blockIcon(color: .cyan)
                        blockIcon(color: .cyan)
                        blockIcon(color: .cyan)
                    }
                    HStack(spacing: 3) {
                        blockIcon(color: .clear)
                        blockIcon(color: .purple)
                        blockIcon(color: .clear)
                        blockIcon(color: .clear)
                    }
                    HStack(spacing: 3) {
                        blockIcon(color: .purple)
                        blockIcon(color: .purple)
                        blockIcon(color: .purple)
                        blockIcon(color: .clear)
                    }
                }
                .scaleEffect(appeared ? 1.0 : 0.3)
                .opacity(appeared ? 1.0 : 0.0)
            }
            .animation(.spring(response: 0.7, dampingFraction: 0.6).delay(0.2), value: appeared)

            // Titulo principal
            VStack(spacing: 4) {
                Text("TETRIS")
                    .font(.system(size: 56, weight: .black, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.cyan, .white, .purple],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .shadow(color: .cyan.opacity(0.5), radius: 20)

                Text("SPLASH")
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.purple, .pink],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .tracking(8)
            }
            .offset(y: appeared ? 0 : 30)
            .opacity(appeared ? 1.0 : 0.0)
            .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.3), value: appeared)

            // Subtitulo
            Text("El Tetris mas moderno del universo")
                .font(.system(.subheadline, design: .rounded, weight: .medium))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .offset(y: appeared ? 0 : 20)
                .opacity(appeared ? 1.0 : 0.0)
                .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.4), value: appeared)
        }
    }

    /// Bloque pequeño para el icono decorativo del titulo.
    private func blockIcon(color: Color) -> some View {
        RoundedRectangle(cornerRadius: 5)
            .fill(color.opacity(color == .clear ? 0 : 1))
            .overlay(
                color == .clear ? nil :
                RoundedRectangle(cornerRadius: 5)
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.4), Color.clear],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .frame(width: 22, height: 22)
            .shadow(color: color.opacity(0.6), radius: 4)
    }

    // MARK: - Botones de Accion

    private var actionButtons: some View {
        VStack(spacing: 14) {
            // Boton principal Jugar — estilo prominente
            Button(action: {
                HapticsManager.shared.impact(.medium)
                viewModel.startGame()
            }) {
                HStack(spacing: 12) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 20, weight: .bold))
                    Text("JUGAR")
                        .font(.system(.title2, design: .rounded, weight: .black))
                        .tracking(2)
                }
                .foregroundStyle(.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
                .background(
                    LinearGradient(
                        colors: [.cyan, Color(red: 0.0, green: 0.8, blue: 1.0)],
                        startPoint: .leading,
                        endPoint: .trailing
                    ),
                    in: RoundedRectangle(cornerRadius: 16)
                )
                .shadow(color: .cyan.opacity(0.4), radius: 20, y: 8)
            }
            .buttonStyle(.plain)
            .offset(y: appeared ? 0 : 40)
            .opacity(appeared ? 1.0 : 0.0)
            .animation(.spring(response: 0.6, dampingFraction: 0.7).delay(0.5), value: appeared)
        }
        .padding(.bottom, 24)
    }

    // MARK: - High Score

    private var highScoreSection: some View {
        VStack(spacing: 6) {
            if viewModel.highScore > 0 {
                HStack(spacing: 8) {
                    Image(systemName: "trophy.fill")
                        .foregroundStyle(.yellow)
                        .font(.system(size: 14))

                    Text("MEJOR PUNTUACION")
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(.secondary)

                    Text("\(viewModel.highScore)")
                        .font(.system(.callout, design: .rounded, weight: .black))
                        .foregroundStyle(.yellow)
                        .contentTransition(.numericText())
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                .offset(y: appeared ? 0 : 20)
                .opacity(appeared ? 1.0 : 0.0)
                .animation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.7), value: appeared)
            }
        }
    }

    // MARK: - Generacion de Piezas Decorativas

    /// Genera piezas de Tetris aleatorias para el fondo animado.
    private func generateDecorativePieces() {
        let screenWidth = UIScreen.main.bounds.width
        let cellSize: CGFloat = 28
        let columnCount = Int(screenWidth / cellSize) + 1

        decorativePieces = (0..<12).map { index in
            let type = TetrominoType.allCases.randomElement()!
            let tetromino = Tetromino(type: type)
            let col = Int.random(in: 0..<columnCount)
            let x = CGFloat(col) * cellSize - CGFloat(Int.random(in: 0..<4)) * cellSize

            return DecorativePiece(
                cells: tetromino.absoluteCells,
                color: type.color,
                xPosition: x,
                duration: Double.random(in: 6.0..<14.0),
                startTime: Date().timeIntervalSinceReferenceDate - Double.random(in: 0..<10)
            )
        }
    }

    /// Inicia el loop de animacion del fondo.
    private func startBackgroundAnimation() {
        // El fondo se anima via TimelineView — no necesita timer adicional
    }
}

// MARK: - Modelo de Pieza Decorativa

/// Pieza decorativa del fondo de la pantalla de inicio.
struct DecorativePiece: Identifiable {
    let id = UUID()
    let cells: [BoardPosition]
    let color: Color
    let xPosition: CGFloat
    let duration: Double
    let startTime: TimeInterval
}

#Preview {
    HomeView()
        .environment(GameViewModel())
}
