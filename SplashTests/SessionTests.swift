import Foundation
import SplashCore
import Testing
@testable import TetrisSplash

/// La sesión completa, con la escena 3D de verdad y su reloj movido a mano.
@Suite("Sesión de juego", .serialized)
@MainActor
struct SessionTests {
    private func session(_ engine: GameEngine) async throws -> GameSession {
        let session = GameSession()
        await session.load()
        try #require(session.scene != nil)
        session.begin(engine)
        return session
    }

    private func run(_ session: GameSession, _ seconds: Double) {
        for _ in 0..<Int(seconds * 60) { session.tick(1 / 60) }
    }

    /// Fila casi llena: soltar la barra la completa.
    private var aboutToClear: GameEngine {
        var board = Board()
        for column in 0..<Board.columns where !(3...6).contains(column) {
            board.set(Tile(kind: .tee, partID: 900 + column), at: Cell(column, 0))
        }
        return GameEngine(generator: SeededGenerator(seed: 4), board: board, firstPieces: [.bar, .block])
    }

    @Test("Cambiar de pantalla a mitad de partida la conserva exacta y pausa con cuenta regresiva")
    func foldingKeepsTheGame() async throws {
        let session = try await session(GameEngine(generator: SeededGenerator(seed: 9)))
        session.perform(.move(columns: 1))
        session.perform(.hardDrop)
        session.perform(.hold)
        run(session, 0.5)
        let before = session.engine
        session.stageChanged()
        #expect(session.countdown == 3)
        run(session, GameSession.countdownStep * 3 - 0.1)
        session.perform(.hardDrop)
        #expect(session.engine.board == before.board)
        #expect(session.engine.piece == before.piece)
        #expect(session.engine.queue == before.queue)
        #expect(session.engine.hold == before.hold)
        #expect(session.engine.score == before.score)
        run(session, 0.3)
        #expect(session.countdown == nil)
        session.perform(.hardDrop)
        #expect(session.engine.score.pieces == before.score.pieces + 1)
    }

    @Test("Pasar a segundo plano pausa y volver no reanuda solo (fallo de la 1.0)")
    func backgroundPauses() async throws {
        let session = try await session(GameEngine(generator: SeededGenerator(seed: 9)))
        session.enterBackground()
        #expect(session.isPaused)
        session.becomeActive()
        let before = session.engine.piece
        run(session, 3)
        session.perform(.move(columns: 1))
        #expect(session.isPaused)
        #expect(session.engine.piece == before)
        session.resume()
        #expect(!session.isPaused && session.countdown == 3)
    }

    @Test("Salir durante la limpieza no deja nada vivo que genere otra pieza (fallo de la 1.0)")
    func leavingWhileClearing() async throws {
        let session = try await session(aboutToClear)
        session.perform(.hardDrop)
        guard case .clearing = session.engine.phase else {
            Issue.record("La fila no entró en limpieza")
            return
        }
        session.goHome()
        #expect(session.screen == .home)
        session.start()
        #expect(session.engine.score.pieces == 0 && session.engine.board.occupiedCount == 0)
        let piece = session.engine.piece
        run(session, 0.6)
        #expect(session.engine.score.pieces == 0)
        #expect(session.engine.piece?.id == piece?.id)
        #expect(session.banner == nil)
    }

    @Test("Lo dibujado coincide con el tablero durante una partida larga")
    func sceneMatchesBoard() async throws {
        let session = try await session(GameEngine(generator: SeededGenerator(seed: 2)))
        var player = AutoPlayer(pace: 0.02, huntsBigWaves: true)
        var mismatches = 0
        for _ in 0..<4_000 where session.screen == .playing {
            session.autoplay(&player, delta: 1 / 60)
            session.tick(1 / 60)
            if session.scene?.matches(session.engine) == false { mismatches += 1 }
        }
        #expect(mismatches == 0)
        #expect(session.engine.score.rows > 20)
        #expect((session.scene?.bodyCount ?? 0) <= 150)
    }

    @Test("Un botón apretado repite; soltarlo o pausar lo detiene")
    func heldButton() async throws {
        let session = try await session(GameEngine(generator: SeededGenerator(seed: 9), firstPieces: [.block]))
        let start = try #require(session.engine.piece?.origin.column)
        session.press(.right)
        #expect(session.engine.piece?.origin.column == start + 1)
        run(session, 0.3)
        let moved = try #require(session.engine.piece?.origin.column)
        #expect(moved > start + 1)
        session.release(.right)
        run(session, 0.3)
        #expect(session.engine.piece?.origin.column == moved)
    }

    @Test("La gravedad y «Bajar» se ven: la pieza dibujada desciende sin tocar la pantalla")
    func gravityIsDrawn() async throws {
        let session = try await session(GameEngine(generator: SeededGenerator(seed: 9)))
        run(session, 0.8)
        var heights = [try #require(session.scene?.drawnPieceHeight)]
        let first = try #require(session.engine.piece)
        for _ in 0..<6 {
            run(session, 1.8)
            #expect(session.engine.piece?.id == first.id)
            heights.append(try #require(session.scene?.drawnPieceHeight))
            #expect(session.scene?.matches(session.engine) == true)
        }
        for (before, after) in zip(heights, heights.dropFirst()) { #expect(before - after > 1.5, "\(heights)") }
        session.press(.down)
        run(session, 0.5)
        session.release(.down)
        run(session, 0.2)
        #expect(try #require(session.scene?.drawnPieceHeight) < heights.last! - 1)
    }

    @Test("Irse al inicio o empezar de nuevo no pierde el récord superado", arguments: [true, false])
    func leavingKeepsRecord(goesHome: Bool) async throws {
        let defaults = UserDefaults.standard
        let saved = defaults.integer(forKey: "tetris_high_score")
        defer { defaults.set(saved, forKey: "tetris_high_score") }
        defaults.set(5, forKey: "tetris_high_score")
        let session = try await session(aboutToClear)
        session.perform(.hardDrop)
        run(session, 1)
        let points = session.engine.score.points
        #expect(points >= 100)
        session.pause()
        if goesHome { session.goHome() } else { session.start() }
        #expect(defaults.integer(forKey: "tetris_high_score") == points)
        #expect(session.record == points)
    }

    @Test("Con la app tapada la partida se congela y vuelve con cuenta regresiva")
    func inactiveFreezes() async throws {
        let session = try await session(GameEngine(generator: SeededGenerator(seed: 9)))
        run(session, 1)
        let before = session.engine
        session.resignActive()
        run(session, 3)
        session.perform(.hardDrop)
        #expect(session.engine.piece == before.piece && session.engine.board == before.board)
        #expect(!session.isPaused)
        session.becomeActive()
        #expect(session.countdown == 3)
        run(session, GameSession.countdownStep * 3 + 0.1)
        session.perform(.hardDrop)
        #expect(session.engine.score.pieces == 1)
    }

    @Test("Muchos cambios de tamaño seguidos no alargan la cuenta")
    func resizingKeepsCountdown() async throws {
        let session = try await session(GameEngine(generator: SeededGenerator(seed: 9)))
        for _ in 0..<20 {
            session.stageChanged()
            run(session, 0.05)
        }
        #expect(session.countdown != 3)
    }

    @Test("Al terminar con récord, la pantalla de fin y lo guardado muestran esos puntos")
    func newRecordOnGameOver() async throws {
        let defaults = UserDefaults.standard
        let saved = defaults.integer(forKey: "tetris_high_score")
        defer { defaults.set(saved, forKey: "tetris_high_score") }
        defaults.set(0, forKey: "tetris_high_score")
        let session = try await session(GameEngine(generator: SeededGenerator(seed: 3)))
        for _ in 0..<60 where !session.engine.isOver {
            session.perform(.hardDrop)
            run(session, 1.4)
        }
        run(session, 1.5)
        #expect(session.screen == .over)
        #expect(session.isNewRecord)
        #expect(session.score.points > 0)
        #expect(session.record == session.score.points)
        #expect(defaults.integer(forKey: "tetris_high_score") == session.score.points)
        // La siguiente partida, peor, ya no es récord.
        session.start()
        #expect(!session.isNewRecord)
        #expect(session.record == defaults.integer(forKey: "tetris_high_score"))
    }

    @Test("El récord usa la clave de la 1.0 y solo sube")
    func recordKey() async throws {
        let defaults = UserDefaults.standard
        let saved = defaults.integer(forKey: "tetris_high_score")
        defer { defaults.set(saved, forKey: "tetris_high_score") }
        defaults.set(10, forKey: "tetris_high_score")
        let session = try await session(aboutToClear)
        #expect(session.record == 10)
        session.perform(.hardDrop)
        run(session, 1)
        session.enterBackground()
        #expect(defaults.integer(forKey: "tetris_high_score") == session.engine.score.points)
        #expect(session.engine.score.points >= 100)
        defaults.set(999_999, forKey: "tetris_high_score")
        let second = try await self.session(aboutToClear)
        second.perform(.hardDrop)
        run(second, 1)
        second.enterBackground()
        #expect(defaults.integer(forKey: "tetris_high_score") == 999_999)
    }
}
