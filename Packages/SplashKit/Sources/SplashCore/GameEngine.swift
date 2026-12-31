import Foundation

/// Lo que pasó en la partida, para que el dibujo, el sonido y la vibración reaccionen.
public enum GameEvent: Equatable, Sendable {
    case spawned(FallingPiece)
    case moved(columns: Int)
    case turned(Turn)
    case blocked
    case held(PieceKind)
    /// `impact` va de 0 (posada) a 1 (caída desde lo más alto).
    case locked(FallingPiece, impact: Double, fell: Int)
    case clearing(RowClear)
    case collapsed(rows: [Int])
    case levelUp(Int)
    case over
}

public struct RowClear: Equatable, Sendable {
    public let rows: [Int]
    public let removed: [Cell: PieceKind]
    /// Limpiezas seguidas, contando esta.
    public let combo: Int
    public let points: Int
    public var isBigWave: Bool { rows.count >= 4 }
}

public struct Score: Equatable, Sendable {
    public var points = 0
    public var rows = 0
    public var pieces = 0
    public var combo = 0
    public var bestCombo = 0
    public var bigWaves = 0
    public var level = 1

    public init() {}

    /// Mismos valores base que la versión 1.0, para que el récord guardado siga siendo comparable.
    static func base(rows: Int) -> Int { [0, 100, 300, 500, 800][min(rows, 4)] }
}

/// Reglas completas de la partida. No tiene reloj: avanza solo cuando se llama a `advance(by:)`,
/// así que pausar es dejar de llamarla y ninguna tarea puede quedarse viva.
public struct GameEngine: Sendable {
    public enum Phase: Equatable, Sendable {
        case falling
        case clearing(rows: [Int], remaining: Double)
        /// Tras cuatro filas la siguiente pieza espera a que termine la celebración.
        case celebrating(remaining: Double)
        case over
    }

    public static let queueLength = 5
    static let lockDelay = 0.5
    static let maximumLockResets = 15
    static let clearDuration = 0.42
    public static let celebrationDuration = 0.8

    public private(set) var board: Board
    public private(set) var piece: FallingPiece?
    public private(set) var hold: PieceKind?
    public private(set) var canHold = true
    public private(set) var score = Score()
    public private(set) var phase = Phase.falling
    public var isSoftDropping = false

    private var bag: PieceBag
    private var events: [GameEvent] = []
    private var lastID = 0
    private var fallTimer = 0.0
    private var lockTimer = 0.0
    private var lockResets = 0
    private var lowestRow = Int.max

    public init(
        generator: any RandomNumberGenerator & Sendable = SystemRandomNumberGenerator(),
        board: Board = Board(),
        firstPieces: [PieceKind] = [],
        startLevel: Int = 1
    ) {
        self.board = board
        bag = PieceBag(generator: generator, visible: Self.queueLength + 1, first: firstPieces)
        score.level = max(1, startLevel)
        self.startLevel = max(1, startLevel)
        lastID = board.parts.map(\.id).max() ?? 0
        spawn(bag.next())
    }

    private let startLevel: Int

    public var queue: [PieceKind] { Array(bag.upcoming.prefix(Self.queueLength)) }
    public var isOver: Bool { phase == .over }

    /// Dónde caería la pieza.
    public var landing: FallingPiece? {
        guard var ghost = piece else { return nil }
        while board.fits(ghost.moved(rows: -1)) { ghost = ghost.moved(rows: -1) }
        return ghost
    }

    /// Segundos por fila.
    public static func fallInterval(level: Int) -> Double { max(0.045, 0.9 * pow(0.84, Double(level - 1))) }

    public mutating func drainEvents() -> [GameEvent] {
        defer { events.removeAll(keepingCapacity: true) }
        return events
    }

    // MARK: Tiempo

    public mutating func advance(by seconds: Double) {
        switch phase {
        case .over:
            return
        case .clearing(let rows, let remaining):
            guard remaining <= seconds else {
                phase = .clearing(rows: rows, remaining: remaining - seconds)
                return
            }
            finishClearing(rows)
        case .celebrating(let remaining):
            guard remaining <= seconds else {
                phase = .celebrating(remaining: remaining - seconds)
                return
            }
            phase = .falling
            spawn(bag.next())
        case .falling:
            fall(for: seconds)
        }
    }

    private mutating func fall(for seconds: Double) {
        guard let current = piece else { return }
        if board.fits(current.moved(rows: -1)) {
            lockTimer = 0
            let normal = Self.fallInterval(level: score.level)
            let interval = isSoftDropping ? min(normal, 0.05) : normal
            fallTimer += seconds
            while fallTimer >= interval, let falling = piece, board.fits(falling.moved(rows: -1)) {
                fallTimer -= interval
                piece = falling.moved(rows: -1)
                if isSoftDropping { score.points += 1 }
                noteDescent()
            }
        } else {
            fallTimer = 0
            lockTimer += seconds
            if lockTimer >= Self.lockDelay || lockResets >= Self.maximumLockResets { lock(fell: 0) }
        }
    }

    private mutating func noteDescent() {
        guard let row = piece?.lowestRow, row < lowestRow else { return }
        lowestRow = row
        lockResets = 0
        lockTimer = 0
    }

    // MARK: Jugadas

    @discardableResult
    public mutating func move(columns: Int) -> Bool {
        guard phase == .falling, let current = piece else { return false }
        let moved = current.moved(columns: columns)
        guard board.fits(moved) else {
            events.append(.blocked)
            return false
        }
        piece = moved
        resetLock()
        events.append(.moved(columns: columns))
        return true
    }

    @discardableResult
    public mutating func turn(_ turn: Turn) -> Bool {
        guard phase == .falling, let current = piece else { return false }
        for kick in turn.kicks(for: current.kind, from: current.turns) {
            var turned = current.moved(columns: kick.column, rows: kick.row)
            turned.turns = ((current.turns + turn.rawValue) % 4 + 4) % 4
            guard board.fits(turned) else { continue }
            piece = turned
            resetLock()
            events.append(.turned(turn))
            return true
        }
        events.append(.blocked)
        return false
    }

    /// Baja una fila por gesto del jugador.
    @discardableResult
    public mutating func stepDown() -> Bool {
        guard phase == .falling, let current = piece, board.fits(current.moved(rows: -1)) else { return false }
        piece = current.moved(rows: -1)
        fallTimer = 0
        score.points += 1
        noteDescent()
        return true
    }

    public mutating func hardDrop() {
        guard phase == .falling, let current = piece, let target = landing else { return }
        let fell = current.origin.row - target.origin.row
        piece = target
        score.points += 2 * fell
        lock(fell: fell)
    }

    @discardableResult
    public mutating func swapHold() -> Bool {
        guard phase == .falling, canHold, let current = piece else { return false }
        let previous = hold
        hold = current.kind
        spawn(previous ?? bag.next())
        // Se marca después de generar: al vaciar HOLD también cuenta como el cambio de esta pieza.
        canHold = false
        events.append(.held(current.kind))
        return true
    }

    private mutating func resetLock() {
        guard let current = piece, lockTimer > 0 || !board.fits(current.moved(rows: -1)) else { return }
        lockResets += 1
        if lockResets < Self.maximumLockResets { lockTimer = 0 }
    }

    // MARK: Fijar, limpiar y generar

    private mutating func lock(fell: Int) {
        guard let current = piece else { return }
        board.place(current)
        piece = nil
        isSoftDropping = false
        score.pieces += 1
        events.append(.locked(current, impact: fell > 0 ? min(1, 0.35 + Double(fell) / 24) : 0.18, fell: fell))

        let rows = board.fullRows
        guard !rows.isEmpty else {
            score.combo = 0
            if current.cells.allSatisfy({ $0.row >= Board.visibleRows }) { finish() } else { spawn(bag.next()) }
            return
        }
        score.combo += 1
        score.bestCombo = max(score.bestCombo, score.combo)
        let points = (Score.base(rows: rows.count) + 50 * (score.combo - 1)) * score.level
        score.points += points
        score.rows += rows.count
        if rows.count >= 4 { score.bigWaves += 1 }
        var removed: [Cell: PieceKind] = [:]
        for row in rows {
            for column in 0..<Board.columns { removed[Cell(column, row)] = board[Cell(column, row)]?.kind }
        }
        events.append(.clearing(RowClear(rows: rows, removed: removed, combo: score.combo, points: points)))
        // Las filas siguen en el tablero hasta que termina su animación.
        phase = .clearing(rows: rows, remaining: Self.clearDuration)
    }

    private mutating func finishClearing(_ rows: [Int]) {
        var id = lastID
        board.remove(rows: rows) {
            id += 1
            return id
        }
        lastID = id
        events.append(.collapsed(rows: rows))
        let level = max(startLevel, score.rows / 10 + 1)
        if level > score.level {
            score.level = level
            events.append(.levelUp(level))
        }
        if rows.count >= 4 {
            phase = .celebrating(remaining: Self.celebrationDuration)
        } else {
            phase = .falling
            spawn(bag.next())
        }
    }

    private mutating func spawn(_ kind: PieceKind) {
        lastID += 1
        let column = (Board.columns - kind.boxSize) / 2
        // Nace completa a la vista, pegada al borde superior.
        let highest = kind.baseCells.map(\.row).max() ?? 0
        let fresh = FallingPiece(id: lastID, kind: kind, origin: Cell(column, Board.visibleRows - 1 - highest), turns: 0)
        canHold = true
        fallTimer = 0
        lockTimer = 0
        lockResets = 0
        lowestRow = fresh.lowestRow
        guard board.fits(fresh) else {
            finish()
            return
        }
        piece = fresh
        events.append(.spawned(fresh))
    }

    private mutating func finish() {
        piece = nil
        phase = .over
        events.append(.over)
    }
}
