/// Jugador automático. Anima la pantalla de inicio y permite medir una partida larga sin manos.
public struct AutoPlayer: Sendable {
    private var plan: (id: Int, turns: Int, column: Int)?
    private var wait = 0.0
    /// Segundos entre jugadas.
    public var pace: Double
    /// Prefiere guardar un pozo para limpiar cuatro filas a la vez.
    public var huntsBigWaves: Bool

    public init(pace: Double = 0.09, huntsBigWaves: Bool = false) {
        self.pace = pace
        self.huntsBigWaves = huntsBigWaves
    }

    public mutating func play(_ engine: inout GameEngine, for seconds: Double) {
        guard let piece = engine.piece, engine.phase == .falling else { return }
        if plan?.id != piece.id {
            plan = Self.bestPlan(for: piece, on: engine.board, huntsBigWaves: huntsBigWaves)
            wait = pace * 2
        }
        wait -= seconds
        guard wait <= 0, let plan else { return }
        wait = pace
        if piece.turns != plan.turns {
            if !engine.turn((plan.turns - piece.turns + 4) % 4 == 3 ? .counterclockwise : .clockwise) { engine.hardDrop() }
        } else if piece.origin.column != plan.column {
            if !engine.move(columns: plan.column > piece.origin.column ? 1 : -1) { engine.hardDrop() }
        } else {
            engine.hardDrop()
        }
    }

    static func bestPlan(for piece: FallingPiece, on board: Board, huntsBigWaves: Bool) -> (id: Int, turns: Int, column: Int) {
        // Se decide una vez por pieza: así todas las opciones se comparan con la misma regla.
        let tallest = (0..<Board.columns).map { board.height(ofColumn: $0) }.max() ?? 0
        let hunts = huntsBigWaves && tallest < 10
        var best = (id: piece.id, turns: 0, column: piece.origin.column)
        var bestCost = Double.infinity
        for turns in 0..<(piece.kind == .block ? 1 : 4) {
            for column in -2..<Board.columns {
                var candidate = piece
                candidate.turns = turns
                candidate.origin.column = column
                guard board.fits(candidate) else { continue }
                while board.fits(candidate.moved(rows: -1)) { candidate = candidate.moved(rows: -1) }
                var after = board
                after.place(candidate)
                let cost = cost(of: after, huntsBigWaves: hunts)
                if cost < bestCost {
                    bestCost = cost
                    best = (piece.id, turns, column)
                }
            }
        }
        return best
    }

    private static func cost(of board: Board, huntsBigWaves: Bool) -> Double {
        // Se juzga el tablero que queda después de limpiar.
        let full = board.fullRows
        let cleared = full.count
        var board = board
        if cleared > 0 { board.remove(rows: full) { 0 } }
        let heights = (0..<Board.columns).map { board.height(ofColumn: $0) }
        var holes = 0
        for (column, height) in heights.enumerated() {
            for row in 0..<height where board[Cell(column, row)] == nil { holes += 1 }
        }
        let used = huntsBigWaves ? Array(heights.dropLast()) : heights
        let bumps = zip(used, used.dropFirst()).reduce(0) { $0 + abs($1.0 - $1.1) }
        var cost = Double(heights.reduce(0, +)) * 0.51 + Double(holes) * 4 + Double(bumps) * 0.35
        if huntsBigWaves {
            cost += cleared == 4 ? -60 : Double(cleared) * 5
            cost += Double(heights[Board.columns - 1]) * 3
        } else {
            cost -= Double(cleared) * 4
        }
        return cost
    }
}
