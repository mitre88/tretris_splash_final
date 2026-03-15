/*
 GameViewModel.swift
 ViewModel principal del juego de Tetris.
 Orquesta la logica del juego, temporizadores, efectos y puntuacion.
 Usa @Observable con @MainActor para actualizaciones seguras en el hilo principal.
*/

import SwiftUI
import Combine

// MARK: - GameViewModel

/// ViewModel central que gestiona todo el estado del juego de Tetris.
@Observable
@MainActor
final class GameViewModel {

    // MARK: - Estado del Juego

    /// Estado actual de la maquina de estados del juego.
    private(set) var gameState: GameState = .home

    /// Tablero de juego con la cuadricula de celdas.
    private(set) var board: TetrisBoard = TetrisBoard()

    /// Pieza cayendo actualmente.
    private(set) var currentPiece: Tetromino?

    /// Siguiente pieza a aparecer (preview).
    private(set) var nextPiece: Tetromino = GameViewModel.randomTetromino()

    /// Pieza guardada en hold (puede ser nil si no hay hold activo).
    private(set) var heldPiece: Tetromino?

    /// Pieza fantasma que muestra donde caera la pieza actual.
    private(set) var ghostPiece: Tetromino?

    /// Estadisticas actuales de la partida.
    private(set) var stats: GameStats = GameStats()

    /// High score guardado en UserDefaults.
    private(set) var highScore: Int = UserDefaults.standard.integer(forKey: "tetris_high_score")

    // MARK: - Efectos Visuales

    /// Particulas activas para el efecto splash.
    private(set) var splashParticles: [SplashParticle] = []

    /// Indica si se debe aplicar screen shake.
    private(set) var isShaking: Bool = false

    /// Filas que se estan eliminando (para animar su destruccion).
    private(set) var clearingRows: Set<Int> = []

    /// Indica si se completo un Tetris (4 lineas).
    private(set) var showTetrisLabel: Bool = false

    // MARK: - Control de Hold

    /// Indica si ya se uso el hold en la pieza actual (solo 1 hold por pieza).
    private var holdUsed: Bool = false

    // MARK: - Temporizador

    /// Tarea de caida automatica de la pieza.
    private var fallTask: Task<Void, Never>?

    /// Tarea de actualizacion de particulas.
    private var particleTask: Task<Void, Never>?

    // MARK: - Inicializacion

    init() {
        // Precargar high score al iniciar
        highScore = UserDefaults.standard.integer(forKey: "tetris_high_score")
    }

    // MARK: - Control del Juego

    /// Inicia una nueva partida desde cero.
    func startGame() {
        // Resetear todo el estado
        board.reset()
        stats = GameStats()
        heldPiece = nil
        holdUsed = false
        splashParticles = []
        clearingRows = []
        showTetrisLabel = false

        // Generar primera pieza y siguiente
        nextPiece = GameViewModel.randomTetromino()
        spawnNewPiece()

        gameState = .playing
        startFallTimer()
        startParticleEngine()

        HapticsManager.shared.impact(.medium)
    }

    /// Pausa o reanuda el juego.
    func togglePause() {
        switch gameState {
        case .playing:
            gameState = .paused
            stopFallTimer()
            HapticsManager.shared.selection()
        case .paused:
            gameState = .playing
            startFallTimer()
            HapticsManager.shared.selection()
        default:
            break
        }
    }

    /// Regresa al menu principal.
    func returnToHome() {
        stopFallTimer()
        stopParticleEngine()
        gameState = .home
    }

    // MARK: - Controles de Pieza

    /// Mueve la pieza a la izquierda.
    func moveLeft() {
        guard gameState == .playing, let piece = currentPiece else { return }
        if let moved = board.moveLeft(piece) {
            currentPiece = moved
            updateGhostPiece()
            HapticsManager.shared.impact(.light)
        }
    }

    /// Mueve la pieza a la derecha.
    func moveRight() {
        guard gameState == .playing, let piece = currentPiece else { return }
        if let moved = board.moveRight(piece) {
            currentPiece = moved
            updateGhostPiece()
            HapticsManager.shared.impact(.light)
        }
    }

    /// Mueve la pieza hacia abajo un paso (soft drop).
    func softDrop() {
        guard gameState == .playing else { return }
        performFallStep()
    }

    /// Baja la pieza al fondo instantaneamente (hard drop).
    func hardDrop() {
        guard gameState == .playing, let piece = currentPiece else { return }
        let dropped = board.hardDropPosition(piece)
        currentPiece = dropped
        HapticsManager.shared.impact(.rigid)
        lockPiece()
    }

    /// Rota la pieza en sentido horario.
    func rotate() {
        guard gameState == .playing, let piece = currentPiece else { return }
        if let rotated = board.rotateClockwise(piece) {
            currentPiece = rotated
            updateGhostPiece()
            HapticsManager.shared.impact(.light)
        }
    }

    /// Guarda la pieza actual en hold o intercambia con la guardada.
    func holdCurrentPiece() {
        guard gameState == .playing,
              let piece = currentPiece,
              !holdUsed else { return }

        holdUsed = true
        HapticsManager.shared.selection()

        if let held = heldPiece {
            // Intercambiar pieza actual con la guardada
            heldPiece = Tetromino(type: piece.type)
            currentPiece = Tetromino(type: held.type, startColumn: 3)
            updateGhostPiece()
        } else {
            // Guardar pieza actual y sacar la siguiente
            heldPiece = Tetromino(type: piece.type)
            spawnNewPiece()
        }
    }

    // MARK: - Logica Interna

    /// Realiza un paso de caida — si no puede bajar, fija la pieza.
    private func performFallStep() {
        guard let piece = currentPiece else { return }

        if let moved = board.moveDown(piece) {
            currentPiece = moved
        } else {
            lockPiece()
        }
    }

    /// Fija la pieza actual en el tablero y procesa el resultado.
    private func lockPiece() {
        guard let piece = currentPiece else { return }

        stats.piecesPlaced += 1

        // Colocar pieza en el tablero
        let result = board.placePiece(piece)
        currentPiece = nil

        // Verificar game over ANTES de procesar lineas
        if board.isGameOver() {
            triggerGameOver()
            return
        }

        // Procesar lineas completadas
        if result.linesCount > 0 {
            processClearedLines(result: result)
        } else {
            // Vibrar suavemente al colocar pieza sin limpiar lineas
            HapticsManager.shared.impact(.light)
            spawnNewPiece()
        }
    }

    /// Procesa las lineas completadas con efectos y puntuacion.
    private func processClearedLines(result: LineClearResult) {
        // Marcar filas para animacion de destruccion
        clearingRows = Set(result.clearedRows)

        // Actualizar estadisticas (incluye puntuacion y nivel)
        stats.update(with: result)

        // Efectos segun numero de lineas
        triggerLineClearEffects(result: result)

        // Actualizar high score si es necesario
        if stats.score > highScore {
            highScore = stats.score
            UserDefaults.standard.set(highScore, forKey: "tetris_high_score")
        }

        // Esperar animacion de destruccion antes de spawn
        Task {
            // Delay para ver la animacion de destruccion de lineas
            try? await Task.sleep(for: .milliseconds(350))
            await MainActor.run {
                clearingRows = []
                spawnNewPiece()
            }
        }
    }

    /// Dispara efectos visuales y hapticos al limpiar lineas.
    private func triggerLineClearEffects(result: LineClearResult) {
        if result.isTetris {
            // Tetris: efectos maximos
            HapticsManager.shared.notification(.success)
            triggerScreenShake()
            generateSplashParticles(intensity: 1.0, rows: result.clearedRows)
            showTetrisLabel = true
            Task {
                try? await Task.sleep(for: .seconds(2))
                await MainActor.run { showTetrisLabel = false }
            }
        } else if result.linesCount >= 3 {
            // Triple: efectos altos
            HapticsManager.shared.notification(.success)
            triggerScreenShake()
            generateSplashParticles(intensity: 0.75, rows: result.clearedRows)
        } else if result.linesCount == 2 {
            // Doble: efectos medios
            HapticsManager.shared.impact(.heavy)
            generateSplashParticles(intensity: 0.5, rows: result.clearedRows)
        } else {
            // Simple: efectos basicos
            HapticsManager.shared.impact(.medium)
            generateSplashParticles(intensity: 0.25, rows: result.clearedRows)
        }
    }

    /// Aparece una nueva pieza en la parte superior del tablero.
    private func spawnNewPiece() {
        holdUsed = false

        // La siguiente pieza se convierte en la actual
        let newPiece = Tetromino(type: nextPiece.type, startColumn: 3)

        // Verificar si puede aparecer — si no, game over
        if !board.isValidPosition(newPiece) {
            // Intentar con posicion elevada
            var elevated = newPiece
            elevated.position.row = -2
            if !board.isValidPosition(elevated) {
                triggerGameOver()
                return
            }
        }

        currentPiece = newPiece
        nextPiece = GameViewModel.randomTetromino()
        updateGhostPiece()

        // Reiniciar temporizador con velocidad del nivel actual
        restartFallTimer()
    }

    /// Actualiza la posicion de la pieza fantasma.
    private func updateGhostPiece() {
        guard let piece = currentPiece else {
            ghostPiece = nil
            return
        }
        ghostPiece = board.hardDropPosition(piece)
    }

    // MARK: - Game Over

    /// Dispara el estado de fin de juego con efectos.
    private func triggerGameOver() {
        stopFallTimer()
        currentPiece = nil
        ghostPiece = nil
        HapticsManager.shared.notification(.error)
        gameState = .gameOver
    }

    // MARK: - Temporizadores

    /// Inicia el temporizador de caida automatica.
    private func startFallTimer() {
        stopFallTimer()
        let interval = GameLevel(level: stats.level).fallInterval

        fallTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled else { break }
                await MainActor.run {
                    guard self.gameState == .playing else { return }
                    self.performFallStep()
                }
            }
        }
    }

    /// Reinicia el temporizador con la velocidad del nivel actual.
    private func restartFallTimer() {
        startFallTimer()
    }

    /// Detiene el temporizador de caida.
    private func stopFallTimer() {
        fallTask?.cancel()
        fallTask = nil
    }

    // MARK: - Motor de Particulas

    /// Inicia el loop de actualizacion de particulas.
    private func startParticleEngine() {
        particleTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(16)) // ~60 FPS
                guard !Task.isCancelled else { break }
                await MainActor.run {
                    self.updateParticles()
                }
            }
        }
    }

    /// Detiene el motor de particulas.
    private func stopParticleEngine() {
        particleTask?.cancel()
        particleTask = nil
    }

    /// Actualiza la posicion y estado de todas las particulas activas.
    private func updateParticles() {
        guard !splashParticles.isEmpty else { return }

        let deltaTime = 0.016 // 16ms por frame
        let gravity = 150.0  // Pixeles por segundo^2

        splashParticles = splashParticles.compactMap { particle in
            var p = particle
            p.age += deltaTime
            guard !p.isDead else { return nil }

            // Aplicar gravedad y velocidad
            p.position.x += p.velocity.x * deltaTime
            p.position.y += p.velocity.y * deltaTime
            p.velocity.y += gravity * deltaTime  // Gravedad hacia abajo

            // Friccion ligera
            p.velocity.x *= 0.99

            // Actualizar rotacion
            p.rotation += p.rotationSpeed * deltaTime

            return p
        }
    }

    // MARK: - Generacion de Particulas

    /// Genera particulas explosivas en las posiciones de las filas eliminadas.
    private func generateSplashParticles(intensity: Double, rows: [Int]) {
        let particlesPerRow = Int(80 * intensity)
        let cellSize: CGFloat = 34 // Tamaño aproximado de celda

        var newParticles: [SplashParticle] = []

        for row in rows {
            for _ in 0..<particlesPerRow {
                // Posicion aleatoria dentro de la fila
                let col = Double.random(in: 0..<Double(BoardConstants.columns))
                let x = col * Double(cellSize) + Double(cellSize) / 2
                let y = Double(row) * Double(cellSize) + Double(cellSize) / 2

                // Velocidad explosiva en todas direcciones
                let angle = Double.random(in: 0..<(.pi * 2))
                let speed = Double.random(in: 100..<(500 * intensity))
                let vx = cos(angle) * speed
                let vy = sin(angle) * speed - 200  // Impulso hacia arriba

                // Color aleatorio de la paleta del juego
                let colors: [Color] = [
                    Color(red: 0.0, green: 0.85, blue: 1.0),
                    Color(red: 1.0, green: 0.85, blue: 0.0),
                    Color(red: 0.75, green: 0.2, blue: 1.0),
                    Color(red: 0.2, green: 1.0, blue: 0.4),
                    Color(red: 1.0, green: 0.2, blue: 0.3),
                    Color(red: 0.1, green: 0.4, blue: 1.0),
                    Color(red: 1.0, green: 0.5, blue: 0.0),
                    Color.white
                ]

                let particle = SplashParticle(
                    position: CGPoint(x: x, y: y),
                    velocity: CGPoint(x: vx, y: vy),
                    color: colors.randomElement()!,
                    size: CGFloat.random(in: 3..<12),
                    opacity: 1.0,
                    rotation: Double.random(in: 0..<360),
                    rotationSpeed: Double.random(in: -720..<720),
                    lifetime: Double.random(in: 0.6..<1.5)
                )
                newParticles.append(particle)
            }
        }

        splashParticles.append(contentsOf: newParticles)

        // Limitar numero maximo de particulas activas para rendimiento
        if splashParticles.count > 400 {
            splashParticles = Array(splashParticles.suffix(400))
        }
    }

    // MARK: - Screen Shake

    /// Dispara el efecto de screen shake.
    private func triggerScreenShake() {
        isShaking = true
        Task {
            try? await Task.sleep(for: .milliseconds(500))
            await MainActor.run { self.isShaking = false }
        }
    }

    // MARK: - Utilidades Estaticas

    /// Genera un Tetromino aleatorio.
    static func randomTetromino() -> Tetromino {
        let type = TetrominoType.allCases.randomElement()!
        return Tetromino(type: type)
    }
}
