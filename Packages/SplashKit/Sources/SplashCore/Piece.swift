/// Casilla del tablero. La fila 0 es la del fondo.
public struct Cell: Hashable, Sendable, Codable {
    public var column: Int
    public var row: Int

    public init(_ column: Int, _ row: Int) {
        self.column = column
        self.row = row
    }

    public static func + (a: Cell, b: Cell) -> Cell { Cell(a.column + b.column, a.row + b.row) }
    public static func - (a: Cell, b: Cell) -> Cell { Cell(a.column - b.column, a.row - b.row) }
}

/// Las siete formas de cuatro casillas.
public enum PieceKind: Int, CaseIterable, Sendable, Codable {
    case bar, block, tee, stepRight, stepLeft, hookLeft, hookRight

    /// Lado de la caja en la que gira.
    public var boxSize: Int {
        switch self {
        case .bar: 4
        case .block: 2
        default: 3
        }
    }

    /// Casillas en la orientación inicial, dentro de la caja de giro.
    public var baseCells: [Cell] {
        switch self {
        case .bar: [Cell(0, 2), Cell(1, 2), Cell(2, 2), Cell(3, 2)]
        case .block: [Cell(0, 0), Cell(1, 0), Cell(0, 1), Cell(1, 1)]
        case .tee: [Cell(0, 1), Cell(1, 1), Cell(2, 1), Cell(1, 2)]
        case .stepRight: [Cell(0, 1), Cell(1, 1), Cell(1, 2), Cell(2, 2)]
        case .stepLeft: [Cell(0, 2), Cell(1, 2), Cell(1, 1), Cell(2, 1)]
        case .hookLeft: [Cell(0, 2), Cell(0, 1), Cell(1, 1), Cell(2, 1)]
        case .hookRight: [Cell(2, 2), Cell(0, 1), Cell(1, 1), Cell(2, 1)]
        }
    }

    /// Casillas tras `turns` cuartos de vuelta en sentido horario.
    public func cells(turns: Int) -> [Cell] {
        var cells = baseCells
        for _ in 0..<(((turns % 4) + 4) % 4) {
            cells = cells.map { Cell($0.row, boxSize - 1 - $0.column) }
        }
        return cells
    }
}

public struct FallingPiece: Equatable, Sendable {
    public let id: Int
    public let kind: PieceKind
    /// Esquina inferior izquierda de la caja de giro.
    public var origin: Cell
    /// Cuartos de vuelta en sentido horario, de 0 a 3.
    public var turns: Int

    public var cells: [Cell] { kind.cells(turns: turns).map { $0 + origin } }
    public var lowestRow: Int { cells.map(\.row).min() ?? 0 }

    public func moved(columns: Int = 0, rows: Int = 0) -> FallingPiece {
        var copy = self
        copy.origin = origin + Cell(columns, rows)
        return copy
    }
}

public enum Turn: Int, Sendable {
    case clockwise = 1
    case counterclockwise = -1

    /// Desplazamientos que se prueban al girar junto a una pared u otra pieza.
    func kicks(for kind: PieceKind, from turns: Int) -> [Cell] {
        guard kind != .block else { return [Cell(0, 0)] }
        // La tabla describe el giro horario desde cada orientación. El contrario es su inverso.
        if self == .clockwise { return Self.clockwiseKicks(kind, turns) }
        return Self.clockwiseKicks(kind, (turns + 3) % 4).map { Cell(-$0.column, -$0.row) }
    }

    private static func clockwiseKicks(_ kind: PieceKind, _ turns: Int) -> [Cell] {
        let table: [[(Int, Int)]] = kind == .bar
            ? [
                [(0, 0), (-2, 0), (1, 0), (-2, -1), (1, 2)],
                [(0, 0), (-1, 0), (2, 0), (-1, 2), (2, -1)],
                [(0, 0), (2, 0), (-1, 0), (2, 1), (-1, -2)],
                [(0, 0), (1, 0), (-2, 0), (1, -2), (-2, 1)]
            ]
            : [
                [(0, 0), (-1, 0), (-1, 1), (0, -2), (-1, -2)],
                [(0, 0), (1, 0), (1, -1), (0, 2), (1, 2)],
                [(0, 0), (1, 0), (1, 1), (0, -2), (1, -2)],
                [(0, 0), (-1, 0), (-1, -1), (0, 2), (-1, 2)]
            ]
        return table[turns].map { Cell($0.0, $0.1) }
    }
}
