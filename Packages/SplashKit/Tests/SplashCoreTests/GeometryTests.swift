import simd
import Testing
@testable import SplashCore

@Suite("Mallas de las piezas")
struct GeometryTests {
    static let profile = [ProfilePoint(0.03, 0), ProfilePoint(0.02, 0.6), ProfilePoint(0.12, 0.75, sharp: true), ProfilePoint(0.4, 0.8)]

    /// Todos los trozos continuos que una limpieza puede dejar.
    static let shapes: [[Cell]] = PieceKind.allCases.flatMap { kind -> [[Cell]] in
        let cells = kind.baseCells
        return (1..<16).flatMap { mask in
            Board.connectedGroups(cells.indices.filter { mask & (1 << $0) != 0 }.map { cells[$0] })
        }
    }

    @Test("Cada trozo da un sólido cerrado, sin huecos y con las caras hacia fuera")
    func watertight() {
        for cells in Self.shapes {
            let mesh = PieceGeometry.solid(cells: cells, profile: Self.profile, radius: 0.16, concaveRadius: 0.1)
            #expect(!mesh.indices.isEmpty)
            #expect(mesh.positions.count == mesh.normals.count && mesh.positions.count == mesh.uvs.count)
            var volume: Float = 0
            var disagreements = 0
            for t in stride(from: 0, to: mesh.indices.count, by: 3) {
                let i = (0..<3).map { Int(mesh.indices[t + $0]) }
                let (a, b, c) = (mesh.positions[i[0]], mesh.positions[i[1]], mesh.positions[i[2]])
                let face = simd_cross(b - a, c - a)
                volume += simd_dot(a, simd_cross(b, c)) / 6
                if simd_length(face) > 1e-6, simd_dot(face, mesh.normals[i[0]] + mesh.normals[i[1]] + mesh.normals[i[2]]) < 0 { disagreements += 1 }
            }
            #expect(disagreements == 0)
            // Con el volumen positivo y cercano al de las casillas, no falta ninguna cara grande.
            let expected = Float(cells.count) * 0.75
            #expect(volume > expected * 0.75 && volume < expected * 1.05, "\(cells) \(volume)")
        }
    }

    /// El rincón interior lleva un chaflán que entra apenas en la casilla vecina, donde la otra pieza
    /// tiene la esquina redondeada.
    @Test("La pieza no se sale de sus casillas")
    func staysInside() {
        let slack: Float = 0.1 * 0.415
        for cells in Self.shapes {
            let mesh = PieceGeometry.solid(cells: cells, profile: Self.profile, radius: 0.16, concaveRadius: 0.1)
            for p in mesh.positions {
                #expect(cells.contains { p.x >= Float($0.column) - slack && p.x <= Float($0.column) + 1 + slack && p.y >= Float($0.row) - slack && p.y <= Float($0.row) + 1 + slack })
            }
        }
    }
}
