import Testing
@testable import SplashCore

private func board(_ filled: [(row: Int, except: Set<Int>)]) -> Board {
    var board = Board()
    for (index, line) in filled.enumerated() {
        for column in 0..<Board.columns where !line.except.contains(column) {
            board.set(Tile(kind: .tee, partID: 1000 + index * 10 + column), at: Cell(column, line.row))
        }
    }
    return board
}

private func engine(_ pieces: [PieceKind], board: Board = Board(), level: Int = 1) -> GameEngine {
    GameEngine(generator: SeededGenerator(seed: 7), board: board, firstPieces: pieces, startLevel: level)
}

/// `#expect` no admite llamadas que modifican la partida dentro de la condición.
private func check(_ condition: Bool, location: SourceLocation = #_sourceLocation) {
    #expect(condition, sourceLocation: location)
}

@Suite("Reglas de la partida")
struct EngineTests {
    @Test("Cada bolsa reparte las siete formas sin repetir")
    func bag() {
        var bag = PieceBag(generator: SeededGenerator(seed: 3), visible: 6)
        for _ in 0..<20 { check(Set((0..<7).map { _ in bag.next() }).count == 7) }
    }

    @Test("La misma semilla da la misma partida")
    func deterministic() {
        #expect(engine([]).queue == engine([]).queue)
        #expect(engine([]).queue.count == 5)
    }

    @Test("Cuatro giros iguales devuelven la pieza a su sitio", arguments: PieceKind.allCases, [Turn.clockwise, .counterclockwise])
    func fullTurn(kind: PieceKind, turn: Turn) throws {
        var game = engine([kind])
        for _ in 0..<5 { game.stepDown() }
        let before = try #require(game.piece)
        for _ in 0..<4 { check(game.turn(turn)) }
        #expect(game.piece == before)
    }

    @Test("Cada forma ocupa cuatro casillas distintas en toda orientación", arguments: PieceKind.allCases)
    func shapes(kind: PieceKind) {
        for turns in 0..<4 {
            let cells = kind.cells(turns: turns)
            #expect(Set(cells).count == 4)
            #expect(cells.allSatisfy { (0..<kind.boxSize).contains($0.column) && (0..<kind.boxSize).contains($0.row) })
        }
    }

    @Test("Gira pegada a la pared en ambos sentidos", arguments: [Turn.clockwise, .counterclockwise], [-1, 1])
    func wallKick(turn: Turn, side: Int) throws {
        var game = engine([.bar])
        for _ in 0..<5 { game.stepDown() }
        check(game.turn(.clockwise))
        while game.move(columns: side) {}
        check(game.turn(turn))
        let piece = try #require(game.piece)
        #expect(game.board.fits(piece))
        #expect(Set(piece.cells.map(\.row)).count == 1)
    }

    @Test("HOLD vacío también gasta el único cambio de la pieza (fallo de la 1.0)")
    func holdOnce() {
        var game = engine([.tee, .bar, .block])
        check(game.swapHold())
        #expect(game.hold == .tee)
        #expect(game.piece?.kind == .bar)
        check(!game.swapHold())
        #expect(game.hold == .tee)
        #expect(game.piece?.kind == .bar)
        game.hardDrop()
        check(game.swapHold())
        #expect(game.hold == .block)
        #expect(game.piece?.kind == .tee)
        check(!game.swapHold())
    }

    @Test("Las filas completas siguen en el tablero hasta que acaba su animación (fallo de la 1.0)")
    func rowsStayWhileClearing() {
        var game = engine([.bar, .tee], board: board([(0, [3, 4, 5, 6])]))
        game.hardDrop()
        #expect(game.phase == .clearing(rows: [0], remaining: GameEngine.clearDuration))
        #expect(game.board.fullRows == [0])
        #expect(game.piece == nil)
        game.advance(by: GameEngine.clearDuration / 2)
        #expect(game.board.fullRows == [0])
        game.advance(by: GameEngine.clearDuration)
        #expect(game.board.occupiedCount == 0)
        #expect(game.piece?.kind == .tee)
    }

    @Test("Durante la limpieza no se aceptan jugadas ni aparece otra pieza")
    func inputWhileClearing() {
        var game = engine([.bar, .tee], board: board([(0, [3, 4, 5, 6])]))
        game.hardDrop()
        let before = game.board
        check(!game.move(columns: 1) && !game.turn(.clockwise) && !game.swapHold() && !game.stepDown())
        game.hardDrop()
        #expect(game.board == before)
        #expect(game.score.pieces == 1)
    }

    @Test("Sin avanzar el tiempo nada cambia: pausar no pierde ni mueve nada")
    func pauseIsExact() {
        var game = engine([.bar, .tee], board: board([(0, [3, 4, 5, 6])]))
        game.hardDrop()
        _ = game.drainEvents()
        let copy = game
        #expect(copy.phase == game.phase)
        #expect(copy.board == game.board)
        game.advance(by: 0)
        #expect(game.phase == copy.phase)
        #expect(game.drainEvents().isEmpty)
    }

    @Test("Cuatro filas a la vez: puntos, marca y evento")
    func bigWave() throws {
        var game = engine([.bar], board: board((0..<4).map { ($0, [9]) }))
        check(game.turn(.clockwise))
        while game.move(columns: 1) {}
        _ = game.drainEvents()
        game.hardDrop()
        let clear = try #require(game.drainEvents().compactMap { if case .clearing(let clear) = $0 { clear } else { nil } }.first)
        #expect(clear.isBigWave)
        #expect(clear.rows == [0, 1, 2, 3])
        #expect(clear.removed.count == 40)
        #expect(clear.points == 800)
        #expect(game.score.bigWaves == 1)
        // La siguiente pieza espera mientras el aviso está sobre el tablero.
        game.advance(by: GameEngine.clearDuration)
        #expect(game.phase == .celebrating(remaining: GameEngine.celebrationDuration) && game.piece == nil)
        check(!game.move(columns: 1) && !game.swapHold())
        game.advance(by: GameEngine.celebrationDuration)
        #expect(game.phase == .falling && game.piece != nil)
    }

    @Test("Limpiar en piezas seguidas suma combo y fallar lo corta")
    func combo() {
        var game = engine([.bar, .bar, .bar], board: board([(0, [3, 4, 5, 6]), (1, [3, 4, 5, 6])]))
        // Dos barras llenan una fila cada una.
        game.hardDrop()
        #expect(game.score.combo == 1)
        game.advance(by: 1)
        game.hardDrop()
        #expect(game.score.combo == 2)
        game.advance(by: 1)
        game.hardDrop()
        #expect(game.score.combo == 0)
        #expect(game.score.bestCombo == 2)
    }

    @Test("Diez filas suben de nivel y la caída se acelera")
    func levels() {
        #expect(GameEngine.fallInterval(level: 2) < GameEngine.fallInterval(level: 1))
        #expect(GameEngine.fallInterval(level: 40) >= 0.045)
        var game = engine([], level: 1)
        var player = AutoPlayer(pace: 0.001)
        var levelEvents: [Int] = []
        for _ in 0..<60_000 where !game.isOver && game.score.level < 4 {
            player.play(&game, for: 1 / 60)
            game.advance(by: 1 / 60)
            for case .levelUp(let level) in game.drainEvents() { levelEvents.append(level) }
        }
        #expect(game.score.rows >= 30)
        #expect(levelEvents == [2, 3, 4])
    }

    @Test("La pieza apoyada espera antes de fijarse y mover la reinicia un número limitado de veces")
    func lockDelay() {
        var game = engine([.block, .bar])
        while game.stepDown() {}
        game.advance(by: 0.4)
        #expect(game.piece?.kind == .block)
        game.move(columns: 1)
        game.advance(by: 0.4)
        #expect(game.piece?.kind == .block)
        var tries = 0
        while game.piece?.kind == .block, tries < 100 {
            game.move(columns: tries.isMultiple(of: 2) ? 1 : -1)
            game.advance(by: 0.3)
            tries += 1
        }
        #expect(tries < 20)
        #expect(game.score.pieces == 1)
    }

    @Test("El golpe es más fuerte cuanto más alto se suelta")
    func impact() {
        func strength(stepsBefore: Int) -> Double {
            var game = engine([.block])
            for _ in 0..<stepsBefore { game.stepDown() }
            game.hardDrop()
            for case .locked(_, let impact, _) in game.drainEvents() { return impact }
            return -1
        }
        #expect(strength(stepsBefore: 0) > strength(stepsBefore: 12))
        #expect(strength(stepsBefore: 18) < 0.3)
    }

    @Test("Una pieza cortada queda en trozos continuos con identificador propio")
    func splitParts() {
        // Barra vertical cruzando la fila 1, que se limpia.
        var game = engine([.bar, .bar], board: board([(1, [0])]))
        check(game.turn(.counterclockwise))
        while game.move(columns: -1) {}
        game.hardDrop()
        game.advance(by: 1)
        let bars = game.board.parts.filter { $0.kind == .bar }
        #expect(bars.map(\.cells.count).sorted() == [1, 2])
        #expect(Set(bars.map(\.id)).count == 2)
        #expect(game.board.occupiedCount == 3)
    }

    @Test("Sin sitio para nacer termina la partida y deja de aceptar jugadas")
    func gameOver() {
        var game = engine([.block, .block], board: board((0..<20).map { ($0, [$0 % 2]) }))
        #expect(game.isOver)
        #expect(game.drainEvents().contains(.over))
        game.advance(by: 5)
        game.hardDrop()
        #expect(game.score.pieces == 0)
    }

    @Test("Una partida automática larga mantiene el tablero coherente")
    func longGame() {
        for seed in 1...6 {
            var game = GameEngine(generator: SeededGenerator(seed: UInt64(seed)))
            var player = AutoPlayer(pace: 0.02, huntsBigWaves: seed.isMultiple(of: 2))
            for _ in 0..<12_000 where !game.isOver {
                player.play(&game, for: 1 / 60)
                game.advance(by: 1 / 60)
                if let piece = game.piece { #expect(game.board.fits(piece)) }
                _ = game.drainEvents()
            }
            #expect(game.score.pieces > 100, "semilla \(seed): \(game.score) fin \(game.isOver)")
            // Las filas en animación ya cuentan en el marcador pero siguen en el tablero.
            let settled = game.score.rows - game.phase.pendingRows
            #expect(game.score.pieces * 4 - settled * 10 == game.board.occupiedCount)
            for part in game.board.parts { #expect(Board.connectedGroups(part.cells).count == 1) }
        }
    }
}

private extension GameEngine.Phase {
    var pendingRows: Int { if case .clearing(let rows, _) = self { rows.count } else { 0 } }
}
