/*
 GameView.swift
 Vista principal del juego de Tetris.
 Contiene el tablero, panel de informacion, controles tactiles y efectos splash.
*/

import SwiftUI

// MARK: - GameView

/// Vista principal del juego que orquesta todos los componentes visuales.
struct GameView: View {

    // MARK: - Environment

    @Environment(GameViewModel.self) private var viewModel

    // MARK: - Estado Local

    /// Offset para el efecto de screen shake.
    @State private var shakeOffset: CGFloat = 0

    // MARK: - Body

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Fondo del juego con gradiente profundo
                gameBackground

                // Layout vertical: paneles + tablero + controles
                VStack(spacing: 8) {
                    // Layout horizontal: info izquierda + tablero + info derecha
                    HStack(spacing: 10) {
                        // Panel izquierdo: hold y nivel
                        leftPanel
                            .frame(width: 76)

                        // Tablero principal con efectos
                        ZStack {
                            boardContainer(geometry: geometry)
                            splashParticlesOverlay(geometry: geometry)
                        }

                        // Panel derecho: siguiente pieza y puntuacion
                        rightPanel
                            .frame(width: 76)
                    }

                    // Controles on-screen en la parte inferior
                    GameControlsView()
                        .padding(.bottom, geometry.safeAreaInsets.bottom + 4)
                }
                .padding(.horizontal, 8)
                .padding(.top, geometry.safeAreaInsets.top + 8)

                // Overlay de pausa
                if viewModel.gameState == .paused {
                    pauseOverlay
                }

                // Label de Tetris!
                if viewModel.showTetrisLabel {
                    tetrisLabel
                }
            }
            // Efecto de screen shake
            .offset(x: shakeOffset)
            .onChange(of: viewModel.isShaking) { _, isShaking in
                if isShaking {
                    performShakeAnimation()
                }
            }
        }
        .ignoresSafeArea(edges: .top)
        .gesture(gameGestures)
    }

    // MARK: - Fondo

    private var gameBackground: some View {
        ZStack {
            Color(red: 0.04, green: 0.04, blue: 0.12)

            // Efecto de resplandor ambiental
            RadialGradient(
                colors: [
                    Color.purple.opacity(0.15),
                    Color.clear
                ],
                center: .center,
                startRadius: 0,
                endRadius: 300
            )
        }
        .ignoresSafeArea()
    }

    // MARK: - Contenedor del Tablero

    private func boardContainer(geometry: GeometryProxy) -> some View {
        VStack(spacing: 0) {
            // Barra superior con boton de pausa
            topBar

            // Tablero de juego
            BoardView()
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(0.3),
                                    Color.white.opacity(0.05)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
                .shadow(color: Color.purple.opacity(0.3), radius: 20)
        }
    }

    // MARK: - Barra Superior

    private var topBar: some View {
        HStack {
            // Puntuacion central
            VStack(spacing: 2) {
                Text("SCORE")
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(.secondary)

                Text("\(viewModel.stats.score)")
                    .font(.system(.title2, design: .rounded, weight: .black))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.3), value: viewModel.stats.score)
            }
            .frame(maxWidth: .infinity)

            // Boton de pausa — Liquid Glass
            Button(action: { viewModel.togglePause() }) {
                Image(systemName: "pause.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(.ultraThinMaterial, in: Circle())
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 8)
    }

    // MARK: - Panel Izquierdo (Hold)

    private var leftPanel: some View {
        VStack(spacing: 12) {
            // Hold piece — boton tapeable
            Button(action: { viewModel.holdCurrentPiece() }) {
                VStack(spacing: 4) {
                    Text("HOLD")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(.secondary)

                    PiecePreviewView(piece: viewModel.heldPiece, size: 68)
                }
            }
            .buttonStyle(.plain)

            // Nivel
            VStack(spacing: 4) {
                Text("NIVEL")
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(.secondary)

                Text("\(viewModel.stats.level)")
                    .font(.system(.title, design: .rounded, weight: .black))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.cyan, .purple],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.3), value: viewModel.stats.level)
            }

            // Lineas
            VStack(spacing: 4) {
                Text("LINEAS")
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(.secondary)

                Text("\(viewModel.stats.lines)")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                    .animation(.spring(response: 0.3), value: viewModel.stats.lines)
            }

            Spacer()
        }
        .padding(.top, 50)
    }

    // MARK: - Panel Derecho (Next + Combo)

    private var rightPanel: some View {
        VStack(spacing: 12) {
            // Next piece
            VStack(spacing: 4) {
                Text("NEXT")
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(.secondary)

                PiecePreviewView(piece: viewModel.nextPiece, size: 68)
            }

            // Combo
            if viewModel.stats.comboCount > 1 {
                VStack(spacing: 2) {
                    Text("COMBO")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(.orange)

                    Text("x\(viewModel.stats.comboCount)")
                        .font(.system(.title2, design: .rounded, weight: .black))
                        .foregroundStyle(
                            LinearGradient(
                                colors: [.orange, .red],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .transition(.scale.combined(with: .opacity))
                }
                .animation(.spring(response: 0.3, dampingFraction: 0.5), value: viewModel.stats.comboCount)
            }

            Spacer()
        }
        .padding(.top, 50)
    }

    // MARK: - Overlay de Particulas Splash

    private func splashParticlesOverlay(geometry: GeometryProxy) -> some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                // Renderizar cada particula activa con Canvas de alto rendimiento
                for particle in viewModel.splashParticles {
                    let opacity = particle.currentOpacity
                    guard opacity > 0 else { continue }

                    context.opacity = opacity

                    // Transformacion de rotacion
                    let transform = CGAffineTransform(translationX: particle.position.x, y: particle.position.y)
                        .rotated(by: particle.rotation * .pi / 180)

                    // Dibujar particula como circulo o cuadrado segun tamaño
                    let rect = CGRect(
                        x: -particle.size / 2,
                        y: -particle.size / 2,
                        width: particle.size,
                        height: particle.size
                    )

                    var path: Path
                    if particle.size > 7 {
                        path = Path(roundedRect: rect, cornerRadius: 2)
                    } else {
                        path = Path(ellipseIn: rect)
                    }

                    context.transform = transform
                    context.fill(path, with: .color(particle.color))
                }
            }
        }
        .allowsHitTesting(false)  // Las particulas no bloquean gestos
        .ignoresSafeArea()
    }

    // MARK: - Overlay de Pausa

    private var pauseOverlay: some View {
        ZStack {
            Color.black.opacity(0.7)
                .ignoresSafeArea()

            VStack(spacing: 24) {
                Text("PAUSA")
                    .font(.system(.largeTitle, design: .rounded, weight: .black))
                    .foregroundStyle(.white)

                // Reanudar
                Button(action: { viewModel.togglePause() }) {
                    Label("Reanudar", systemImage: "play.fill")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 32)
                        .padding(.vertical, 14)
                        .background(
                            LinearGradient(
                                colors: [.cyan, .blue],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            in: RoundedRectangle(cornerRadius: 14)
                        )
                }
                .buttonStyle(.plain)

                // Salir
                Button(action: { viewModel.returnToHome() }) {
                    Text("Menu Principal")
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(32)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24))
        }
        .transition(.opacity)
    }

    // MARK: - Label Tetris

    private var tetrisLabel: some View {
        VStack {
            Text("TETRIS!")
                .font(.system(size: 48, weight: .black, design: .rounded))
                .foregroundStyle(
                    LinearGradient(
                        colors: [.yellow, .orange, .red],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .shadow(color: .orange.opacity(0.8), radius: 20)
                .transition(.asymmetric(
                    insertion: .scale(scale: 0.5).combined(with: .opacity),
                    removal: .scale(scale: 1.3).combined(with: .opacity)
                ))
                .animation(.spring(response: 0.4, dampingFraction: 0.6), value: viewModel.showTetrisLabel)

            Spacer()
        }
        .padding(.top, 100)
        .allowsHitTesting(false)
    }

    // MARK: - Gestos Tactiles

    private var gameGestures: some Gesture {
        // Combinar swipe horizontal, vertical y tap
        SimultaneousGesture(
            SimultaneousGesture(
                swipeHorizontalGesture,
                swipeVerticalGesture
            ),
            tapGesture
        )
    }

    /// Gesto de swipe horizontal para mover la pieza.
    private var swipeHorizontalGesture: some Gesture {
        DragGesture(minimumDistance: 20)
            .onChanged { value in
                guard viewModel.gameState == .playing else { return }
                let threshold: CGFloat = 34 // Ancho aproximado de una celda

                if value.translation.width < -threshold {
                    viewModel.moveLeft()
                } else if value.translation.width > threshold {
                    viewModel.moveRight()
                }
            }
    }

    /// Gesto de swipe vertical para soft/hard drop.
    private var swipeVerticalGesture: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { value in
                guard viewModel.gameState == .playing else { return }

                let velocity = value.predictedEndTranslation.height
                if velocity > 200 {
                    // Swipe rapido hacia abajo = hard drop
                    viewModel.hardDrop()
                } else if value.translation.height > 30 {
                    // Swipe suave hacia abajo = soft drop
                    viewModel.softDrop()
                }
            }
    }

    /// Tap para rotar la pieza.
    private var tapGesture: some Gesture {
        TapGesture()
            .onEnded { viewModel.rotate() }
    }

    // MARK: - Animacion de Screen Shake

    /// Anima el efecto de screen shake con rebotes rapidos.
    private func performShakeAnimation() {
        let shakeSequence: [CGFloat] = [0, -8, 8, -6, 6, -4, 4, -2, 2, 0]
        let duration = 0.05

        for (index, offset) in shakeSequence.enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + duration * Double(index)) {
                withAnimation(.linear(duration: duration)) {
                    shakeOffset = offset
                }
            }
        }
    }
}

#Preview {
    GameView()
        .environment({
            let vm = GameViewModel()
            vm.startGame()
            return vm
        }())
}
