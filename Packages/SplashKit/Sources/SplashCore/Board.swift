/// Contenido de una casilla ocupada. `partID` identifica el trozo continuo al que pertenece.
public struct Tile: Equatable, Sendable {
    public let kind: PieceKind
    public var partID: Int

    public init(kind: PieceKind, partID: Int) {
        self.kind = kind
        self.partID = partID
    }
}

/// Trozo continuo de una pieza ya fijada.
public struct Part: Equatable, Sendable {
    public let id: Int
    public let kind: PieceKind
    public let cells: [Cell]
}

public struct Board: Equatable, Sendable {
    public static let columns = 10
    public static let visibleRows = 20
    /// Filas ocultas encima, donde nacen las piezas.
    static let totalRows = 24

    private var grid = Array(repeating: Array<Tile?>(repeating: nil, count: columns), count: totalRows)

    public init() {}

    public subscript(_ cell: Cell) -> Tile? {
        guard (0..<Self.columns).contains(cell.column), (0..<Self.totalRows).contains(cell.row) else { return nil }
        return grid[cell.row][cell.column]
    }

    public func isFree(_ cell: Cell) -> Bool {
        (0..<Self.columns).contains(cell.column) && cell.row >= 0
            && (cell.row >= Self.totalRows || grid[cell.row][cell.column] == nil)
    }

    public func fits(_ piece: FallingPiece) -> Bool { piece.cells.allSatisfy(isFree) }

    public var fullRows: [Int] {
        grid.indices.filter { row in grid[row].allSatisfy { $0 != nil } }
    }

    public var occupiedCount: Int { grid.reduce(0) { $0 + $1.count { $0 != nil } } }

    public func height(ofColumn column: Int) -> Int {
        (grid.lastIndex { $0[column] != nil } ?? -1) + 1
    }

    public var parts: [Part] {
        var cells: [Int: (PieceKind, [Cell])] = [:]
        for row in grid.indices {
            for column in 0..<Self.columns {
                guard let tile = grid[row][column] else { continue }
                cells[tile.partID, default: (tile.kind, [])].1.append(Cell(column, row))
            }
        }
        return cells.map { Part(id: $0.key, kind: $0.value.0, cells: $0.value.1) }.sorted { $0.id < $1.id }
    }

    mutating func place(_ piece: FallingPiece) {
        for cell in piece.cells { set(Tile(kind: piece.kind, partID: piece.id), at: cell) }
    }

    public mutating func set(_ tile: Tile?, at cell: Cell) {
        guard (0..<Self.columns).contains(cell.column), (0..<Self.totalRows).contains(cell.row) else { return }
        grid[cell.row][cell.column] = tile
    }

    /// Quita las filas. Lo que quede de cada pieza cortada recibe un identificador propio por trozo.
    mutating func remove(rows: [Int], nextID: () -> Int) {
        let touched = Set(rows.flatMap { grid[$0].compactMap { $0?.partID } })
        for row in rows { grid[row] = Array(repeating: nil, count: Self.columns) }
        for part in parts where touched.contains(part.id) {
            for group in Self.connectedGroups(part.cells) {
                let id = nextID()
                for cell in group { grid[cell.row][cell.column]?.partID = id }
            }
        }
        let removed = Set(rows)
        grid = grid.indices.filter { !removed.contains($0) }.map { grid[$0] }
            + Array(repeating: Array(repeating: nil, count: Self.columns), count: removed.count)
    }

    static func connectedGroups(_ cells: [Cell]) -> [[Cell]] {
        var pending = Set(cells)
        var groups: [[Cell]] = []
        for start in cells where pending.contains(start) {
            var group: [Cell] = []
            var queue = [start]
            pending.remove(start)
            while let cell = queue.popLast() {
                group.append(cell)
                for step in [Cell(1, 0), Cell(-1, 0), Cell(0, 1), Cell(0, -1)] where pending.remove(cell + step) != nil {
                    queue.append(cell + step)
                }
            }
            groups.append(group)
        }
        return groups
    }
}
