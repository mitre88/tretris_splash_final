import RealityKit
import simd
import SplashCore

/// Una pieza o un trozo en la escena. La posición exacta la dicta el tablero; los resortes solo
/// deciden cómo llega ahí.
@MainActor
final class PieceNode {
    let root = Entity()
    let kind: PieceKind
    private(set) var cells: [Cell]
    private let turner = Entity()
    /// Distancia del centro de giro a la base, en casillas.
    private var foot: Float

    var x: Spring
    var y: Spring
    var lift = Spring(0, stiffness: 500, damping: 1)
    var scale = Spring(1, stiffness: 600, damping: 0.8)
    var angle = Spring(0, stiffness: 620, damping: 0.6)
    var lean = Spring(0, stiffness: 260, damping: 0.42)
    var squash: Spring
    var isAwake = true

    /// Caída acelerada hasta el sitio donde ya quedó fijada.
    private var plunge: (from: Float, elapsed: Float, duration: Float, done: () -> Void)?
    private var kicks: [(delay: Float, strength: Float)] = []

    /// Pieza entera que cae, girando alrededor del centro de su caja.
    init(piece: FallingPiece, workshop: Workshop) {
        kind = piece.kind
        cells = piece.cells
        let half = Float(kind.boxSize) / 2
        let center = Self.center(of: piece)
        x = Spring(center.x, stiffness: 1500, damping: 0.9)
        y = Spring(center.y, stiffness: 900, damping: 1)
        squash = Spring(0, stiffness: kind.style.stiffness, damping: kind.style.damping)
        foot = center.y - Float(piece.lowestRow)
        let model = workshop.model(kind, cells: kind.baseCells)
        model.position = SIMD3(-half, -half, 0) * Workshop.unit
        turner.addChild(model)
        root.addChild(turner)
        angle.snap(to: Self.angle(piece.turns))
        write()
    }

    /// Trozo suelto o pieza en su bandeja.
    init(kind: PieceKind, cells: [Cell], workshop: Workshop) {
        self.kind = kind
        self.cells = cells
        let columns = cells.map(\.column), rows = cells.map(\.row)
        let low = Cell(columns.min()!, rows.min()!), high = Cell(columns.max()! + 1, rows.max()! + 1)
        let half = SIMD2(Float(high.column - low.column), Float(high.row - low.row)) / 2
        x = Spring(Float(low.column) + half.x, stiffness: 400, damping: 0.8)
        y = Spring(Float(low.row) + half.y, stiffness: 420, damping: 0.62)
        squash = Spring(0, stiffness: kind.style.stiffness, damping: kind.style.damping)
        foot = half.y
        let model = workshop.model(kind, cells: cells.map { $0 - low })
        model.position = SIMD3(-half.x, -half.y, 0) * Workshop.unit
        turner.addChild(model)
        root.addChild(turner)
        write()
    }

    private static func center(of piece: FallingPiece) -> SIMD2<Float> {
        SIMD2(Float(piece.origin.column), Float(piece.origin.row)) + Float(piece.kind.boxSize) / 2
    }

    private static func angle(_ turns: Int) -> Float { -Float(turns) * .pi / 2 }

    func follow(_ piece: FallingPiece) {
        let center = Self.center(of: piece)
        cells = piece.cells
        x.target = center.x
        if plunge == nil { y.target = center.y }
        foot = center.y - Float(piece.lowestRow)
        // Gira por el camino corto.
        var goal = Self.angle(piece.turns)
        while goal - angle.target > .pi { goal -= 2 * .pi }
        while goal - angle.target < -.pi { goal += 2 * .pi }
        angle.target = goal
        isAwake = true
    }

    func plunge(to piece: FallingPiece, duration: Float, done: @escaping () -> Void) {
        follow(piece)
        let goal = Self.center(of: piece).y
        y.target = goal
        y.stiffness = 420
        y.damping = 0.7
        plunge = (y.value, 0, max(duration, 0.001), done)
    }

    /// El tablero bajó filas debajo de este trozo.
    func drop(to newCells: [Cell]) {
        let rows = (newCells.map(\.row).min() ?? 0) - (cells.map(\.row).min() ?? 0)
        cells = newCells
        y.target += Float(rows)
        isAwake = true
    }

    /// Golpe que llega tras `delay`, transmitido por la pila.
    func kick(_ strength: Float, after delay: Float = 0) {
        kicks.append((delay, strength))
        isAwake = true
    }

    func update(_ dt: Float) {
        guard isAwake else { return }
        for index in kicks.indices.reversed() {
            kicks[index].delay -= dt
            guard kicks[index].delay <= 0 else { continue }
            squash.velocity += kicks[index].strength * kind.style.squash * 9
            y.velocity -= kicks[index].strength * 1.6
            kicks.remove(at: index)
        }
        if var fall = plunge {
            fall.elapsed += dt
            let t = min(1, fall.elapsed / fall.duration)
            y.value = fall.from + (y.target - fall.from) * t * t
            // Se estira al caer; el golpe la aplasta.
            squash.value = -0.10 * t * kind.style.squash
            plunge = fall
            if t >= 1 {
                plunge = nil
                y.velocity = 0
                fall.done()
            }
        } else {
            y.advance(dt)
        }
        x.advance(dt)
        lift.advance(dt)
        scale.advance(dt)
        angle.advance(dt)
        lean.advance(dt)
        if plunge == nil { squash.advance(dt) }
        write()
        isAwake = !(plunge == nil && kicks.isEmpty && x.isResting && y.isResting && lift.isResting && scale.isResting
            && angle.isResting && lean.isResting && squash.isResting)
    }

    private func write() {
        let press = simd_clamp(squash.value, -0.22, 0.34)
        let tall = 1 - press, wide = 1 + press * 0.42
        // Se aplasta contra su base, no contra su centro.
        let base = y.value - foot * (1 - tall) * scale.value
        root.position = SIMD3(x.value - 5, base - 10, lift.value) * Workshop.unit
        root.scale = SIMD3(wide, tall, wide) * scale.value
        root.orientation = simd_quatf(angle: lean.value, axis: SIMD3(0, 0, 1))
        turner.orientation = simd_quatf(angle: angle.value, axis: SIMD3(0, 0, 1))
    }
}
