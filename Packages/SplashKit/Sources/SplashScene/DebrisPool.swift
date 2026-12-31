import RealityKit
import simd
import SplashCore

/// Esquirlas con cuerpo rígido y gotas. Todo se crea una vez y se reutiliza: el número de cuerpos
/// nunca pasa del cupo, por muchas filas que se limpien.
@MainActor
final class DebrisPool {
    static let shardLimit = 90
    static let dropLimit = 60

    let root = Entity()
    private let workshop: Workshop
    private var shards: [Shard] = []
    private var drops: [Drop] = []
    private var nextShard = 0
    private var nextDrop = 0
    private var columns: [ModelEntity] = []
    private var columnShapes: [Int: ShapeResource] = [:]
    private var heights = Array(repeating: 0, count: Board.columns)
    private(set) var activeCount = 0

    private struct Shard {
        let entity: ModelEntity
        var life: Float = 0
    }

    private struct Drop {
        let entity: ModelEntity
        var life: Float = 0
        var velocity = SIMD3<Float>.zero
        var size: Float = 1
    }

    init(workshop: Workshop) {
        self.workshop = workshop
        let u = Workshop.unit
        var simulation = PhysicsSimulationComponent()
        // Se inclina un poco hacia el fondo para que los trozos rocen el tablero al caer.
        simulation.gravity = SIMD3(0, -7.5, -1.4)
        root.components.set(simulation)

        let stone = PhysicsMaterialResource.generate(staticFriction: 0.5, dynamicFriction: 0.4, restitution: 0.45)
        func wall(_ size: SIMD3<Float>, at position: SIMD3<Float>) {
            let entity = Entity()
            entity.position = position * u
            let shape = ShapeResource.generateBox(size: size * u)
            entity.components.set(CollisionComponent(shapes: [shape], filter: .init(group: Self.world, mask: Self.debris)))
            entity.components.set(PhysicsBodyComponent(shapes: [shape], mass: 0, material: stone, mode: .static))
            root.addChild(entity)
        }
        wall(SIMD3(60, 80, 2), at: SIMD3(0, 0, -1))
        for side: Float in [-1, 1] {
            wall(SIMD3(20, 80, 0.6), at: SIMD3(side * 15.1, 0, 0.3))
            wall(SIMD3(12, 20, 0.6), at: SIMD3(0, side * 20.1, 0.3))
        }
        for column in 0..<Board.columns {
            let entity = ModelEntity()
            entity.position.x = (Float(column) - 4.5) * u
            entity.components.set(PhysicsBodyComponent(shapes: [], mass: 0, material: stone, mode: .static))
            entity.isEnabled = false
            root.addChild(entity)
            columns.append(entity)
        }
        for index in 0..<Self.shardLimit {
            let entity = ModelEntity(mesh: workshop.shards[index % workshop.shards.count], materials: [workshop.water])
            entity.components.set(CollisionComponent(shapes: [Self.shardShape], filter: .init(group: Self.debris, mask: Self.world.union(Self.debris))))
            var body = PhysicsBodyComponent(shapes: [Self.shardShape], mass: 0.02, material: Self.bouncy, mode: .dynamic)
            body.linearDamping = 0.1
            body.angularDamping = 0.2
            entity.components.set(body)
            entity.isEnabled = false
            root.addChild(entity)
            shards.append(Shard(entity: entity))
        }
        for _ in 0..<Self.dropLimit {
            let entity = ModelEntity(mesh: workshop.drop, materials: [workshop.water])
            entity.isEnabled = false
            root.addChild(entity)
            drops.append(Drop(entity: entity))
        }
    }

    private static let world = CollisionGroup(rawValue: 1 << 1)
    private static let debris = CollisionGroup(rawValue: 1 << 2)
    private static let bouncy = PhysicsMaterialResource.generate(staticFriction: 0.4, dynamicFriction: 0.3, restitution: 0.55)
    private static let shardShape = ShapeResource.generateBox(size: SIMD3(repeating: Workshop.unit * 0.36))

    /// La pila es un obstáculo para los trozos que caen.
    func shapeStack(_ board: Board) {
        for column in 0..<Board.columns {
            let height = min(Board.visibleRows, board.height(ofColumn: column))
            guard height != heights[column] else { continue }
            heights[column] = height
            let entity = columns[column]
            entity.isEnabled = height > 0
            guard height > 0 else { continue }
            let shape = columnShapes[height] ?? ShapeResource.generateBox(size: SIMD3(1, Float(height), 0.8) * Workshop.unit)
            columnShapes[height] = shape
            entity.position = SIMD3((Float(column) - 4.5), Float(height) / 2 - 10, 0.4) * Workshop.unit
            entity.components.set(CollisionComponent(shapes: [shape], filter: .init(group: Self.world, mask: Self.debris)))
            entity.components[PhysicsBodyComponent.self]?.massProperties = .default
        }
    }

    func shatter(_ kind: PieceKind, at cell: Cell, pieces: Int, energy: Float) {
        let u = Workshop.unit
        for _ in 0..<pieces {
            let index = nextShard
            nextShard = (nextShard + 1) % shards.count
            let entity = shards[index].entity
            entity.isEnabled = false
            entity.model?.materials = [workshop.shell(kind)]
            entity.position = SIMD3(
                Float(cell.column) - 4.5 + .random(in: -0.25...0.25),
                Float(cell.row) - 9.5 + .random(in: -0.25...0.25),
                .random(in: 0.35...0.8)
            ) * u
            entity.orientation = simd_quatf(angle: .random(in: 0...6), axis: simd_normalize(SIMD3(.random(in: 0.1...1), .random(in: 0...1), .random(in: 0...1))))
            entity.scale = SIMD3(repeating: .random(in: 0.75...1.25))
            let spread = (Float(cell.column) - 4.5) * 0.11
            entity.components.set(PhysicsMotionComponent(
                linearVelocity: SIMD3(spread + .random(in: -0.35...0.35), .random(in: 0.15...1.15), .random(in: 0.35...1.25)) * energy,
                angularVelocity: SIMD3(.random(in: -14...14), .random(in: -14...14), .random(in: -14...14))
            ))
            entity.isEnabled = true
            shards[index].life = .random(in: 1.1...1.7)
        }
    }

    func splash(at point: SIMD3<Float>, count: Int, energy: Float, kind: PieceKind? = nil) {
        for _ in 0..<count {
            let index = nextDrop
            nextDrop = (nextDrop + 1) % drops.count
            drops[index].entity.model?.materials = [kind.map { workshop.shell($0) } ?? workshop.water]
            drops[index].entity.position = point * Workshop.unit
            drops[index].entity.isEnabled = true
            drops[index].size = .random(in: 0.35...1.1)
            drops[index].life = .random(in: 0.45...0.85)
            drops[index].velocity = SIMD3(.random(in: -0.8...0.8), .random(in: 0.3...1.5), .random(in: 0.2...0.9)) * energy
        }
    }

    func freeze() {
        for shard in shards where shard.life > 0 { shard.entity.components[PhysicsBodyComponent.self]?.mode = .static }
    }

    func clear() {
        for shard in shards where shard.entity.components[PhysicsBodyComponent.self]?.mode == .static {
            shard.entity.components[PhysicsBodyComponent.self]?.mode = .dynamic
        }
        for index in shards.indices { retireShard(index) }
        for index in drops.indices {
            drops[index].life = 0
            drops[index].entity.isEnabled = false
        }
    }

    private func retireShard(_ index: Int) {
        shards[index].life = 0
        shards[index].entity.isEnabled = false
    }

    func update(_ dt: Float) {
        activeCount = 0
        for index in shards.indices where shards[index].life > 0 {
            shards[index].life -= dt
            // Fuera de la alberca duran un instante: no deben tapar la cola.
            if abs(shards[index].entity.position.x) > 5.5 * Workshop.unit { shards[index].life = min(shards[index].life, 0.3) }
            if shards[index].life <= 0 {
                retireShard(index)
            } else {
                activeCount += 1
                if shards[index].life < 0.25 { shards[index].entity.scale = SIMD3(repeating: max(0.02, shards[index].life / 0.25)) }
            }
        }
        for index in drops.indices where drops[index].life > 0 {
            drops[index].life -= dt
            if abs(drops[index].entity.position.x) > 5.5 * Workshop.unit { drops[index].life = min(drops[index].life, 0.25) }
            guard drops[index].life > 0 else {
                drops[index].entity.isEnabled = false
                continue
            }
            activeCount += 1
            drops[index].velocity.y -= 7.5 * dt
            var position = drops[index].entity.position + drops[index].velocity * dt
            if position.z < 0.05 * Workshop.unit {
                position.z = 0.05 * Workshop.unit
                drops[index].velocity.z *= -0.3
            }
            drops[index].entity.position = position
            // La gota se alarga en el sentido en que cae.
            let stretch = 1 + min(0.8, abs(drops[index].velocity.y) * 0.4)
            let size = drops[index].size * min(1, drops[index].life / 0.2)
            drops[index].entity.scale = SIMD3(size, size * stretch, size)
        }
    }
}
