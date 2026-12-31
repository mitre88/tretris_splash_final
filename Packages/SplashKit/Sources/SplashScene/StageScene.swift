import CoreGraphics
import Foundation
import RealityKit
import simd
import SplashCore

/// Encuadre de la escena: dónde cae cada cosa en la pantalla, en puntos.
public struct StageFraming: Equatable, Sendable {
    public var size: CGSize
    public var board: CGRect
    public var hold: CGRect?
    public var queue: [CGRect]
    /// Giro de la cámara alrededor del tablero, en grados. Cero durante la partida.
    public var yaw: Float
    public var pitch: Float

    public init(size: CGSize, board: CGRect, hold: CGRect? = nil, queue: [CGRect] = [], yaw: Float = 0, pitch: Float = 0) {
        self.size = size
        self.board = board
        self.hold = hold
        self.queue = queue
        self.yaw = yaw
        self.pitch = pitch
    }

    public init(_ layout: StageLayout) {
        self.init(size: layout.size, board: layout.board, hold: layout.hold, queue: layout.queue)
    }
}

/// La escena completa: alberca, piezas, bandejas y restos. Consume los eventos del motor y nunca le responde:
/// el tablero manda siempre.
@MainActor
public final class StageScene {
    public let root = Entity()
    public let camera = Entity()
    public var environment: EnvironmentResource { workshop.environment }
    /// Sin sacudidas, sin inclinación y con menos restos.
    public var reducesEffects = false
    /// Contorno del sitio donde caerá la pieza.
    public var showsLanding = true
    /// Se llama cuando una pieza toca fondo de verdad en pantalla, para acompasar sonido y vibración.
    public var onImpact: ((PieceKind, Double) -> Void)?
    public var onShatter: ((RowClear) -> Void)?
    public var bodyCount: Int { debris.activeCount }

    private let workshop: Workshop
    private let world = Entity()
    private let stack = Entity()
    private let debris: DebrisPool
    private var active: PieceNode?
    private var followed: FallingPiece?
    private var parts: [Int: PieceNode] = [:]
    /// Trozos que quedaron al romper filas, mientras el tablero todavía no baja.
    private var cut: [Set<Cell>: PieceNode] = [:]
    private var pendingClear: RowClear?
    private var scheduled: [(time: Double, action: @MainActor () -> Void)] = []
    private var clock = 0.0
    private var impactTime = 0.0

    private let ghost = Entity()
    private let ghostLine = ModelEntity()
    private let ghostFill = ModelEntity()
    private let ghostEdge = ModelEntity()
    private let caustics: ModelEntity
    private var causticsClock = 0.0
    private var causticsDue = 0.0
    private var ripples: [(entity: ModelEntity, age: Float, size: Float)] = []
    private var beams: [ModelEntity] = []
    private var beamAge: Float = 9

    private var slots: [Slot] = []
    private var framing: StageFraming?
    private var view = ViewSprings()
    private var shake = Spring(0, stiffness: 420, damping: 0.32)
    private var sway = Spring(0, stiffness: 120, damping: 0.5)
    private var nod = Spring(0, stiffness: 160, damping: 0.45)

    private struct ViewSprings {
        var scale = Spring(1, stiffness: 70, damping: 1)
        var x = Spring(0, stiffness: 70, damping: 1)
        var y = Spring(0, stiffness: 70, damping: 1)
        var yaw = Spring(0, stiffness: 28, damping: 1)
        var pitch = Spring(0, stiffness: 28, damping: 1)
    }

    /// Bandeja con una pieza en espera. La 0 es HOLD.
    @MainActor
    private final class Slot {
        let root = Entity()
        let dish = ModelEntity()
        let holder = Entity()
        var piece: Entity?
        var kind: PieceKind?
        var x = Spring(0, stiffness: 120, damping: 0.9)
        var y = Spring(0, stiffness: 120, damping: 0.9)
        var grow = Spring(0, stiffness: 160, damping: 0.75)
        var enter = Spring(0, stiffness: 240, damping: 0.62)
        var dishSize = SIMD2<Float>.zero
        var pieceScale: Float = 1
        var phase = Float.random(in: 0...6)
    }

    public static func load() async throws -> StageScene {
        let textures = await Task.detached(priority: .userInitiated) { await TextureSet.render() }.value
        return try StageScene(workshop: Workshop(textures))
    }

    private init(workshop: Workshop) throws {
        self.workshop = workshop
        debris = DebrisPool(workshop: workshop)
        let u = Workshop.unit

        root.addChild(world)
        root.addChild(camera)
        camera.components.set(PerspectiveCameraComponent(near: 0.05, far: 20, fieldOfViewInDegrees: 30))

        let hole = SIMD2<Float>(10.16, 20.16)
        let ground = PieceGeometry.roundedRectangle(
            width: hole.x, height: hole.y, radius: 0.35, profile: [ProfilePoint(-45, 0.42), ProfilePoint(-0.36, 0.42)], capped: false
        )
        world.addChild(ModelEntity(mesh: try Workshop.mesh(ground, name: "borde", textureScale: 1 / 7), materials: [workshop.deck]))
        let coping = PieceGeometry.roundedRectangle(
            width: hole.x, height: hole.y, radius: 0.35,
            profile: [
                ProfilePoint(-0.40, 0.38), ProfilePoint(-0.39, 0.54), ProfilePoint(-0.36, 0.61), ProfilePoint(-0.29, 0.65),
                ProfilePoint(-0.20, 0.66), ProfilePoint(-0.10, 0.65), ProfilePoint(-0.03, 0.60), ProfilePoint(0, 0.52), ProfilePoint(0, 0)
            ],
            capped: false
        )
        world.addChild(ModelEntity(mesh: try Workshop.mesh(coping, name: "brocal"), materials: [workshop.rim]))

        let floor = ModelEntity(mesh: .generatePlane(width: 10 * u, height: 20 * u), materials: [workshop.pool])
        world.addChild(floor)
        let bed = ModelEntity(mesh: .generatePlane(width: hole.x * u, height: hole.y * u), materials: [workshop.dish])
        bed.position.z = -0.01 * u
        world.addChild(bed)
        caustics = ModelEntity(mesh: .generatePlane(width: 10 * u, height: 20 * u), materials: [workshop.caustics])
        caustics.position.z = 0.03 * u
        world.addChild(caustics)

        world.addChild(stack)
        world.addChild(debris.root)
        ghost.addChild(ghostLine)
        ghost.addChild(ghostFill)
        ghost.addChild(ghostEdge)
        ghostLine.position.z = 0.03 * u
        ghostEdge.position.z = -0.02 * u
        ghost.position.z = 0.14 * u
        ghost.isEnabled = false
        world.addChild(ghost)

        for _ in 0..<4 {
            let ring = ModelEntity(mesh: .generatePlane(width: u, height: u), materials: [workshop.ripple])
            ring.isEnabled = false
            world.addChild(ring)
            ripples.append((ring, 9, 1))
        }
        for _ in 0..<4 {
            let beam = ModelEntity(mesh: .generateBox(size: SIMD3(10, 0.94, 0.5) * u, cornerRadius: 0.2 * u), materials: [workshop.flash])
            beam.isEnabled = false
            world.addChild(beam)
            beams.append(beam)
        }
        for _ in 0...GameEngine.queueLength {
            let slot = Slot()
            slot.dish.model = ModelComponent(mesh: .generatePlane(width: u, height: u), materials: [workshop.dish])
            slot.root.addChild(slot.dish)
            slot.root.addChild(slot.holder)
            slot.root.isEnabled = false
            root.addChild(slot.root)
            slots.append(slot)
        }

        let sun = Entity()
        var light = DirectionalLightComponent(color: .white, intensity: 2100)
        light.isRealWorldProxy = false
        sun.components.set(light)
        var shadow = DirectionalLightComponent.Shadow()
        shadow.shadowProjection = .automatic(maximumDistance: 6)
        shadow.depthBias = 1.2
        sun.components.set(shadow)
        sun.look(at: .zero, from: SIMD3(-0.55, 0.95, 1.5), relativeTo: nil)
        root.addChild(sun)
    }

    // MARK: Encuadre

    /// Coloca la cámara para que el tablero caiga justo en su marco. Sin `animated`, salta.
    public func apply(_ new: StageFraming, animated: Bool) {
        guard new != framing, new.size.width > 1, new.board.width > 1 else { return }
        let isFirst = framing == nil
        framing = new
        let meters = Workshop.unit / Float(new.board.width / 10)
        view.scale.target = meters
        view.x.target = Float(new.size.width / 2 - new.board.midX) * meters
        view.y.target = Float(new.board.midY - new.size.height / 2) * meters
        view.yaw.target = new.yaw * .pi / 180
        view.pitch.target = new.pitch * .pi / 180

        for (index, slot) in slots.enumerated() {
            let frame = index == 0 ? new.hold : (index <= new.queue.count ? new.queue[index - 1] : nil)
            guard let frame else {
                slot.grow.target = 0
                continue
            }
            let isNew = slot.grow.target == 0
            slot.grow.target = 1
            slot.x.target = Float(frame.midX - new.board.midX) * meters
            slot.y.target = Float(new.board.midY - frame.midY) * meters
            if isNew || isFirst || !animated {
                slot.x.snap(to: slot.x.target)
                slot.y.snap(to: slot.y.target)
            }
            slot.root.isEnabled = true
            let size = SIMD2(Float(frame.width), Float(frame.height)) * meters
            if simd_distance(size, slot.dishSize) > 0.0005 {
                slot.dishSize = size
                slot.dish.model?.mesh = dishMesh(size)
            }
            slot.pieceScale = min(size.x / (4.7 * Workshop.unit), size.y / (3.1 * Workshop.unit), 1.35)
        }
        if isFirst || !animated {
            view.scale.snap(to: view.scale.target)
            view.x.snap(to: view.x.target)
            view.y.snap(to: view.y.target)
            view.yaw.snap(to: view.yaw.target)
            view.pitch.snap(to: view.pitch.target)
            for slot in slots { slot.grow.snap(to: slot.grow.target) }
        }
        placeCamera()
    }

    private func dishMesh(_ size: SIMD2<Float>) -> MeshResource {
        let cells = size / Workshop.unit
        let r = min(0.55, min(cells.x, cells.y) * 0.2)
        let geometry = PieceGeometry.roundedRectangle(
            width: cells.x, height: cells.y, radius: r,
            profile: [
                ProfilePoint(0, 0.40), ProfilePoint(0.02, 0.54), ProfilePoint(0.07, 0.60), ProfilePoint(0.13, 0.60),
                ProfilePoint(0.19, 0.55), ProfilePoint(0.26, 0.50), ProfilePoint(0.32, 0.49)
            ],
            capped: true
        )
        return (try? Workshop.mesh(geometry, name: "bandeja")) ?? .generatePlane(width: size.x, height: size.y)
    }

    private func placeCamera() {
        guard let framing else { return }
        let meters = view.scale.value
        let width = Float(framing.size.width) * meters, height = Float(framing.size.height) * meters
        // El ángulo se reparte por el lado más largo: abrir el Duo no deforma las piezas de los extremos.
        let distance = max(width, height) / 2 / tan(14 * .pi / 180)
        let plane = 0.45 * Workshop.unit
        let target = SIMD3(view.x.value, view.y.value, plane)
        let spin = simd_quatf(angle: view.yaw.value + (reducesEffects ? 0 : sway.value * 0.010), axis: SIMD3(0, 1, 0))
            * simd_quatf(angle: view.pitch.value + (reducesEffects ? 0 : nod.value * 0.010), axis: SIMD3(1, 0, 0))
        camera.orientation = spin
        camera.position = target + spin.act(SIMD3(0, 0, distance))
        var lens = PerspectiveCameraComponent(near: distance * 0.3, far: distance * 3, fieldOfViewInDegrees: 2 * atan(height / 2 / distance) * 180 / .pi)
        lens.fieldOfViewOrientation = .vertical
        camera.components.set(lens)
    }

    // MARK: Partida

    /// Deja la escena idéntica al motor, sin animaciones pendientes.
    public func reset(to engine: GameEngine) {
        isFrozen = false
        scheduled.removeAll()
        pendingClear = nil
        active?.root.removeFromParent()
        active = nil
        followed = nil
        for node in parts.values { node.root.removeFromParent() }
        for node in cut.values { node.root.removeFromParent() }
        parts.removeAll()
        cut.removeAll()
        debris.clear()
        beamAge = 9
        for beam in beams { beam.isEnabled = false }
        ghost.isEnabled = false
        for part in engine.board.parts { addPart(part) }
        debris.shapeStack(engine.board)
        if let piece = engine.piece { spawn(piece, fromQueue: true) }
        refreshSlots(engine)
        updateGhost(engine)
    }

    public func handle(_ events: [GameEvent], engine: GameEngine) {
        for event in events {
            switch event {
            case .spawned(let piece):
                spawn(piece, fromQueue: true)
                refreshSlots(engine)
            case .held(let kind):
                // Al cambiar, la pieza nueva sale de HOLD si ya había una guardada.
                refreshSlots(engine)
                if !reducesEffects { slots[0].enter.velocity = 6 }
                _ = kind
            case .moved(let columns):
                active?.lean.velocity -= Float(columns) * (reducesEffects ? 0 : 1.7)
                sway.velocity += Float(columns) * 1.4
            case .turned(let turn):
                active?.squash.velocity += reducesEffects ? 0 : 1.2
                sway.velocity -= Float(turn.rawValue) * 0.8
            case .blocked:
                active?.x.velocity += reducesEffects ? 0 : 3
                active?.isAwake = true
            case .locked(let piece, let impact, let fell):
                lock(piece, impact: impact, fell: fell)
            case .clearing(let clear):
                beginClear(clear, board: engine.board)
            case .collapsed(let rows):
                collapse(rows, board: engine.board)
            case .levelUp:
                nod.velocity += 6
            case .over:
                nod.velocity -= 8
            }
        }
        follow(engine)
    }

    /// Lleva la pieza que cae a donde dice el motor. Se llama en cada fotograma: la gravedad la mueve sin
    /// que haya ningún otro suceso.
    public func follow(_ engine: GameEngine) {
        guard let piece = engine.piece else {
            if ghost.isEnabled { ghost.isEnabled = false }
            return
        }
        guard piece != followed else { return }
        followed = piece
        active?.follow(piece)
        updateGhost(engine)
    }

    /// Altura a la que se ve la pieza que cae, en casillas desde el fondo.
    public var drawnPieceHeight: Float? { active.map { $0.root.position.y / Workshop.unit + 10 } }

    private func spawn(_ piece: FallingPiece, fromQueue: Bool) {
        // Con HOLD la pieza anterior sale de la escena sin fijarse.
        active?.root.removeFromParent()
        let node = PieceNode(piece: piece, workshop: workshop)
        let source = slots.first { $0.kind == piece.kind && $0 !== slots[0] } ?? slots[1]
        if fromQueue, source.root.isEnabled, source.grow.value > 0.5, !reducesEffects {
            // Viaja desde su bandeja hasta la boca del tablero, cruzando el pliegue si hace falta.
            node.x.value = source.x.value / Workshop.unit + 5
            node.y.value = source.y.value / Workshop.unit + 10
            node.x.stiffness = 520
            node.x.damping = 1
            node.y.stiffness = 520
            node.lift.value = 1.6
            node.scale.value = source.pieceScale
        } else {
            node.scale.value = 0.6
        }
        stack.addChild(node.root)
        active = node
        followed = nil
    }

    private func updateGhost(_ engine: GameEngine) {
        guard showsLanding, let landing = engine.landing, let piece = engine.piece, landing.origin.row < piece.origin.row else {
            ghost.isEnabled = false
            return
        }
        let base = landing.origin
        let shape = workshop.ghost(landing.kind, cells: landing.cells.map { $0 - base })
        if ghostLine.model?.mesh !== shape.line {
            ghostLine.model = ModelComponent(mesh: shape.line, materials: [workshop.ghostLine])
            ghostEdge.model = ModelComponent(mesh: shape.edge, materials: [workshop.ghostEdge])
            ghostFill.model = ModelComponent(mesh: shape.fill, materials: [workshop.ghostFill(landing.kind)])
        }
        ghost.position.x = Float(base.column - 5) * Workshop.unit
        ghost.position.y = Float(base.row - 10) * Workshop.unit
        ghost.isEnabled = true
    }

    private func lock(_ piece: FallingPiece, impact: Double, fell: Int) {
        guard let node = active else { return }
        active = nil
        parts[piece.id] = node
        let distance = max(0, node.y.value - (Float(piece.origin.row) + Float(piece.kind.boxSize) / 2))
        let duration = fell > 0 ? min(0.12, 0.035 + Double(distance) * 0.0045) : 0.001
        impactTime = clock + duration
        node.x.stiffness = 2600
        node.plunge(to: piece, duration: Float(duration)) { [weak self, weak node] in
            guard let self, let node else { return }
            land(piece, node: node, strength: Float(impact))
        }
    }

    private func land(_ piece: FallingPiece, node: PieceNode, strength: Float) {
        onImpact?(piece.kind, Double(strength))
        let force = reducesEffects ? strength * 0.35 : strength
        node.kick(force * 1.15)
        let middle = SIMD2(
            piece.cells.reduce(0) { $0 + Float($1.column) + 0.5 } / 4, piece.cells.reduce(0) { $0 + Float($1.row) + 0.5 } / 4
        )
        // El golpe baja por la pila y se apaga con la distancia.
        for (id, other) in parts where id != piece.id {
            let away = other.cells.map { simd_distance(SIMD2(Float($0.column) + 0.5, Float($0.row) + 0.5), middle) }.min() ?? 99
            guard away < 7 else { continue }
            let push = force * exp(-away * 0.42)
            if push > 0.03 { other.kick(push, after: away * 0.014) }
        }
        guard !reducesEffects else { return }
        shake.velocity -= strength * 5
        nod.velocity -= strength * 3
        sway.velocity += (middle.x - 5) * strength * 0.8
        let bottom = Float(piece.lowestRow)
        ripple(at: SIMD2(middle.x, bottom + 0.3), size: 2.5 + 5 * strength)
        if strength > 0.4 {
            for cell in piece.cells where cell.row == piece.lowestRow {
                debris.splash(at: SIMD3(Float(cell.column) - 4.5, bottom - 9.9, 0.75), count: strength > 0.8 ? 3 : 2, energy: 0.55 + strength * 0.5)
            }
        }
    }

    private func ripple(at point: SIMD2<Float>, size: Float) {
        guard let index = ripples.indices.max(by: { ripples[$0].age < ripples[$1].age }) else { return }
        ripples[index].age = 0
        ripples[index].size = size
        ripples[index].entity.position = SIMD3(point.x - 5, point.y - 10, 0.055 + Float(index) * 0.01) * Workshop.unit
        ripples[index].entity.isEnabled = true
    }

    private func after(_ delay: Double, _ action: @escaping @MainActor () -> Void) {
        scheduled.append((clock + delay, action))
    }

    private func beginClear(_ clear: RowClear, board: Board) {
        pendingClear = clear
        let wait = max(0, impactTime - clock)
        after(wait) { [weak self] in
            guard let self else { return }
            beamAge = 0
            for (index, beam) in beams.enumerated() {
                beam.isEnabled = index < clear.rows.count
                if index < clear.rows.count { beam.position = SIMD3(0, Float(clear.rows[index]) - 9.5, 0.55) * Workshop.unit }
            }
        }
        after(wait + 0.09) { [weak self] in self?.shatter(clear, board: board) }
    }

    private func shatter(_ clear: RowClear, board: Board) {
        guard pendingClear != nil else { return }
        pendingClear = nil
        onShatter?(clear)
        let rows = Set(clear.rows)
        for (id, node) in parts where node.cells.contains(where: { rows.contains($0.row) }) {
            node.root.removeFromParent()
            parts[id] = nil
            let rest = node.cells.filter { !rows.contains($0.row) }
            for group in Self.groups(rest) {
                let piece = PieceNode(kind: node.kind, cells: group, workshop: workshop)
                stack.addChild(piece.root)
                if !reducesEffects { piece.kick(0.35) }
                cut[Set(group)] = piece
            }
        }
        let count = clear.rows.count
        let energy: Float = [0.75, 0.85, 1.0, 1.35][min(count, 4) - 1]
        for (cell, kind) in clear.removed {
            if reducesEffects {
                if (cell.column + cell.row).isMultiple(of: 2) { debris.shatter(kind, at: cell, pieces: 1, energy: 0.5) }
                continue
            }
            debris.shatter(kind, at: cell, pieces: clear.isBigWave ? 2 : (count == 1 ? 3 : 2), energy: energy)
            if kind.style.splashes || clear.isBigWave {
                debris.splash(at: SIMD3(Float(cell.column) - 4.5, Float(cell.row) - 9.5, 0.8), count: 1, energy: energy, kind: kind.style.splashes ? kind : nil)
            }
        }
        guard !reducesEffects else { return }
        shake.velocity += Float(count) * 2.2
        nod.velocity += Float(count) * 2.5
        for row in clear.rows { ripple(at: SIMD2(5, Float(row) + 0.5), size: clear.isBigWave ? 13 : 9) }
    }

    private static func groups(_ cells: [Cell]) -> [[Cell]] {
        var rest = Set(cells), result: [[Cell]] = []
        while let first = rest.first {
            var queue = [first], group: [Cell] = []
            rest.remove(first)
            while let cell = queue.popLast() {
                group.append(cell)
                for step in [Cell(1, 0), Cell(-1, 0), Cell(0, 1), Cell(0, -1)] where rest.remove(cell + step) != nil { queue.append(cell + step) }
            }
            result.append(group)
        }
        return result
    }

    private func collapse(_ rows: [Int], board: Board) {
        // Si el dibujo venía atrasado, se rompe ahora: el tablero no espera.
        if let clear = pendingClear { shatter(clear, board: board) }
        let kept = (0..<64).filter { !rows.contains($0) }
        var alive: [Int: PieceNode] = [:]
        for part in board.parts {
            let before = part.cells.map { Cell($0.column, kept[$0.row]) }
            let node = parts.removeValue(forKey: part.id) ?? cut.removeValue(forKey: Set(before))
            if let node, Set(node.cells) == Set(before) {
                if before != part.cells { node.drop(to: part.cells) }
                alive[part.id] = node
            } else {
                node?.root.removeFromParent()
                let fresh = PieceNode(kind: part.kind, cells: part.cells, workshop: workshop)
                stack.addChild(fresh.root)
                alive[part.id] = fresh
            }
        }
        for node in parts.values { node.root.removeFromParent() }
        for node in cut.values { node.root.removeFromParent() }
        cut.removeAll()
        parts = alive
        debris.shapeStack(board)
        if !reducesEffects { shake.velocity -= Float(rows.count) * 1.8 }
    }

    private func addPart(_ part: Part) {
        let node = PieceNode(kind: part.kind, cells: part.cells, workshop: workshop)
        stack.addChild(node.root)
        parts[part.id] = node
    }

    private func refreshSlots(_ engine: GameEngine) {
        let kinds: [PieceKind?] = [engine.hold] + engine.queue.map { $0 }
        for (index, slot) in slots.enumerated() where slot.kind != kinds[index] {
            slot.kind = kinds[index]
            slot.piece?.removeFromParent()
            slot.piece = nil
            guard let kind = kinds[index] else { continue }
            let cells = kind.baseCells
            let columns = cells.map(\.column), rows = cells.map(\.row)
            let low = Cell(columns.min()!, rows.min()!)
            let half = SIMD3(Float(columns.max()! - low.column + 1), Float(rows.max()! - low.row + 1), 0.76) / 2
            let model = workshop.model(kind, cells: cells.map { $0 - low })
            model.position = -half * Workshop.unit
            slot.holder.addChild(model)
            slot.piece = model
            slot.enter.snap(to: 1)
            if !reducesEffects { slot.enter.value = 0.55 }
        }
        // HOLD se apaga cuando ya se usó en esta pieza.
        slots[0].holder.components.set(OpacityComponent(opacity: engine.canHold ? 1 : 0.45))
    }

    /// Salpicadura suelta, en casillas desde el centro del tablero.
    public func splash(at point: SIMD3<Float>, count: Int, energy: Float) { debris.splash(at: point, count: count, energy: energy) }

    /// Comprueba que lo dibujado coincide con el tablero. Solo lo usan las pruebas y la medición.
    public func matches(_ engine: GameEngine) -> Bool {
        // Durante la limpieza el dibujo ya rompió las filas que el motor todavía guarda.
        guard engine.phase == .falling, pendingClear == nil, cut.isEmpty else { return true }
        if let piece = engine.piece, Set(active?.cells ?? []) != Set(piece.cells) { return false }
        let drawn = Dictionary(uniqueKeysWithValues: parts.map { ($0.key, Set($0.value.cells)) })
        return drawn == Dictionary(uniqueKeysWithValues: engine.board.parts.map { ($0.id, Set($0.cells)) })
    }

    /// Detiene los cuerpos en el aire para poder fotografiarlos.
    /// La cámara y las bandejas siguen acomodándose a la pantalla.
    public func freeze() {
        isFrozen = true
        debris.freeze()
    }

    private var isFrozen = false

    // MARK: Cada fotograma

    public func update(_ seconds: Double) {
        let dt = Float(seconds)
        updateSlots(dt)
        guard !isFrozen else {
            updateView(dt)
            return
        }
        clock += seconds
        while let index = scheduled.firstIndex(where: { $0.time <= clock }) { scheduled.remove(at: index).action() }

        active?.update(dt)
        for node in parts.values { node.update(dt) }
        for node in cut.values { node.update(dt) }
        debris.update(dt)

        shake.advance(dt)
        sway.advance(dt)
        nod.advance(dt)
        stack.position.y = reducesEffects ? 0 : simd_clamp(shake.value, -0.4, 0.4) * 0.35 * Workshop.unit

        updateView(dt)

        for index in ripples.indices where ripples[index].age < 0.6 {
            ripples[index].age += dt
            let t = min(1, ripples[index].age / 0.6)
            ripples[index].entity.scale = SIMD3(repeating: ripples[index].size * (0.25 + 0.75 * sqrt(t)))
            ripples[index].entity.components.set(OpacityComponent(opacity: (1 - t) * 0.4))
            if t >= 1 { ripples[index].entity.isEnabled = false }
        }
        if beamAge < 0.16 {
            beamAge += dt
            let open = min(1, beamAge / 0.07)
            for beam in beams where beam.isEnabled {
                beam.scale = SIMD3(open, 1 - max(0, beamAge - 0.09) / 0.07 * 0.95, 1)
                if beamAge >= 0.16 { beam.isEnabled = false }
            }
        }
        if !reducesEffects {
            causticsClock += seconds
            causticsDue -= seconds
            // La luz del agua es lenta: basta refrescarla 20 veces por segundo.
            if causticsDue <= 0 {
                causticsDue = 0.05
                let t = Float(causticsClock)
                caustics.model?.materials = [workshop.moveCaustics(to: SIMD2(t * 0.012 + 0.02 * sin(t * 0.5), t * 0.008 + 0.02 * cos(t * 0.37)))]
            }
        }
    }

    private func updateView(_ dt: Float) {
        view.scale.advance(dt)
        view.x.advance(dt)
        view.y.advance(dt)
        view.yaw.advance(dt)
        view.pitch.advance(dt)
        placeCamera()
    }

    private func updateSlots(_ dt: Float) {
        for slot in slots where slot.root.isEnabled {
            slot.x.advance(dt)
            slot.y.advance(dt)
            slot.grow.advance(dt)
            slot.enter.advance(dt)
            slot.root.position = SIMD3(slot.x.value, slot.y.value, 0)
            slot.root.scale = SIMD3(repeating: max(0.001, slot.grow.value))
            if slot.grow.target == 0, slot.grow.isResting { slot.root.isEnabled = false }
            slot.phase += reducesEffects ? 0 : dt
            slot.holder.position = SIMD3(0, 0, 0.62 * Workshop.unit + 0.38 * Workshop.unit * slot.pieceScale)
            slot.holder.scale = SIMD3(repeating: slot.pieceScale * max(0.05, slot.enter.value))
            slot.holder.orientation = simd_quatf(angle: 0.30 + 0.16 * sin(slot.phase * 0.9), axis: SIMD3(0, 1, 0))
                * simd_quatf(angle: -0.30 + 0.05 * sin(slot.phase * 0.7), axis: SIMD3(1, 0, 0))
        }
    }
}
