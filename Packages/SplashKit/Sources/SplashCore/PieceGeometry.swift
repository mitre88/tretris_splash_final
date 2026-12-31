import Foundation
import simd

/// Punto del perfil de una pieza: cuánto entra desde el contorno y a qué altura queda.
public struct ProfilePoint: Equatable, Sendable {
    public var inset: Float
    public var z: Float
    /// Corta el sombreado en este punto para dejar una arista viva.
    public var isSharp: Bool

    public init(_ inset: Float, _ z: Float, sharp: Bool = false) {
        self.inset = inset
        self.z = z
        isSharp = sharp
    }
}

public struct Geometry: Sendable {
    public var positions: [SIMD3<Float>] = []
    public var normals: [SIMD3<Float>] = []
    public var uvs: [SIMD2<Float>] = []
    public var indices: [UInt32] = []

    public init() {}
}

/// Construye un sólido continuo y biselado a partir de cualquier grupo de casillas conectadas.
/// Medidas en casillas. Sirve igual para una pieza entera que para el trozo que deja una fila limpiada.
public enum PieceGeometry {
    struct Corner {
        var center: SIMD2<Float>
        var from: SIMD2<Float>
        var to: SIMD2<Float>
        var isConvex: Bool
        var radius: Float
    }

    static func outline(_ cells: [Cell]) -> [(point: SIMD2<Int>, direction: SIMD2<Int>)] {
        let filled = Set(cells)
        var next: [SIMD2<Int>: SIMD2<Int>] = [:]
        for cell in cells {
            let c = cell.column, r = cell.row
            if !filled.contains(Cell(c, r - 1)) { next[SIMD2(c, r)] = SIMD2(c + 1, r) }
            if !filled.contains(Cell(c + 1, r)) { next[SIMD2(c + 1, r)] = SIMD2(c + 1, r + 1) }
            if !filled.contains(Cell(c, r + 1)) { next[SIMD2(c + 1, r + 1)] = SIMD2(c, r + 1) }
            if !filled.contains(Cell(c - 1, r)) { next[SIMD2(c, r + 1)] = SIMD2(c, r) }
        }
        guard let start = next.keys.min(by: { ($0.y, $0.x) < ($1.y, $1.x) }) else { return [] }
        var path: [(SIMD2<Int>, SIMD2<Int>)] = []
        var point = start
        repeat {
            guard let target = next[point] else { return [] }
            path.append((point, target &- point))
            point = target
        } while point != start && path.count <= next.count
        return path
    }

    static func corners(_ cells: [Cell], radius: Float, concaveRadius: Float) -> [Corner] {
        let path = outline(cells)
        return path.indices.compactMap { index in
            let before = path[(index + path.count - 1) % path.count].direction
            let after = path[index].direction
            guard before != after else { return nil }
            let p = SIMD2<Float>(Float(path[index].point.x), Float(path[index].point.y))
            let n1 = SIMD2<Float>(Float(before.y), Float(-before.x))
            let n2 = SIMD2<Float>(Float(after.y), Float(-after.x))
            let convex = before.x * after.y - before.y * after.x > 0
            return Corner(
                center: convex ? p - radius * (n1 + n2) : p + concaveRadius * (n1 + n2),
                from: n1, to: n2, isConvex: convex, radius: convex ? radius : concaveRadius
            )
        }
    }

    /// Contorno paralelo, metido `inset` hacia dentro. Todos los contornos tienen los mismos puntos.
    static func ring(_ corners: [Corner], inset: Float, segments: Int) -> [(point: SIMD2<Float>, normal: SIMD2<Float>)] {
        corners.flatMap { corner in
            (0...segments).map { step in
                let angle = Float(step) / Float(segments) * .pi / 2
                let normal = simd_normalize(corner.from * cos(angle) + corner.to * sin(angle))
                if corner.isConvex {
                    let left = corner.radius - inset
                    let point = left >= 0 ? corner.center + normal * left : corner.center + (corner.from + corner.to) * left
                    return (point, normal)
                }
                return (corner.center - normal * (corner.radius + inset), normal)
            }
        }
    }

    /// `profile` va del borde trasero al centro del frente.
    public static func solid(
        cells: [Cell], profile: [ProfilePoint], radius: Float, concaveRadius: Float, segments: Int = 5
    ) -> Geometry {
        let corners = corners(cells, radius: radius, concaveRadius: concaveRadius)
        guard corners.count >= 4, profile.count >= 2 else { return Geometry() }
        var mesh = Geometry()

        // Cada arista viva repite el anillo con la normal de cada lado.
        var rings: [(ProfilePoint, SIMD2<Float>)] = []
        for index in profile.indices {
            let before = index > 0 ? Self.normal(profile[index - 1], profile[index]) : nil
            let after = index < profile.count - 1 ? Self.normal(profile[index], profile[index + 1]) : nil
            if profile[index].isSharp, let before, let after {
                rings.append((profile[index], before))
                rings.append((profile[index], after))
            } else {
                rings.append((profile[index], simd_normalize((before ?? after!) + (after ?? before!))))
            }
        }

        var count = 0
        for (index, (point, slope)) in rings.enumerated() {
            let loop = ring(corners, inset: point.inset, segments: segments)
            count = loop.count
            for (xy, normal) in loop {
                mesh.positions.append(SIMD3(xy, point.z))
                mesh.normals.append(simd_normalize(SIMD3(normal * slope.x, slope.y)))
                // De frente se proyecta plana; por los costados sigue bajando sin estirarse.
                mesh.uvs.append(xy + normal * (profile.last!.z - point.z))
            }
            // Dos anillos repetidos en una arista viva no forman cara.
            guard index > 0, rings[index - 1].0 != point else { continue }
            let low = UInt32((index - 1) * count), high = UInt32(index * count)
            for i in 0..<count {
                let a = UInt32(i), b = UInt32((i + 1) % count)
                mesh.indices += [low + a, low + b, high + b, low + a, high + b, high + a]
            }
        }
        addCap(to: &mesh, ring: ring(corners, inset: profile.last!.inset, segments: segments).map(\.point), z: profile.last!.z, front: true)
        addCap(to: &mesh, ring: ring(corners, inset: profile.first!.inset, segments: segments).map(\.point), z: profile.first!.z, front: false)
        return mesh
    }

    /// Cinta plana entre dos contornos, para marcar dónde caerá la pieza.
    public static func band(cells: [Cell], outer: Float, inner: Float, radius: Float, concaveRadius: Float) -> Geometry {
        let corners = corners(cells, radius: radius, concaveRadius: concaveRadius)
        var mesh = Geometry()
        let a = ring(corners, inset: outer, segments: 5), b = ring(corners, inset: inner, segments: 5)
        for (point, _) in a + b {
            mesh.positions.append(SIMD3(point, 0))
            mesh.normals.append(SIMD3(0, 0, 1))
            mesh.uvs.append(point)
        }
        let count = UInt32(a.count)
        for i in 0..<count {
            let j = (i + 1) % count
            mesh.indices += [i, j, count + j, i, count + j, count + i]
        }
        return mesh
    }

    public static func plate(cells: [Cell], inset: Float, radius: Float, concaveRadius: Float) -> Geometry {
        var mesh = Geometry()
        let corners = corners(cells, radius: radius, concaveRadius: concaveRadius)
        addCap(to: &mesh, ring: ring(corners, inset: inset, segments: 5).map(\.point), z: 0, front: true)
        return mesh
    }

    /// Rectángulo redondeado con el mismo tipo de perfil. Si `hole`, el perfil rodea un hueco.
    public static func roundedRectangle(
        width: Float, height: Float, radius: Float, profile: [ProfilePoint], capped: Bool, segments: Int = 8
    ) -> Geometry {
        let half = SIMD2(width, height) / 2 - radius
        let directions: [(SIMD2<Float>, SIMD2<Float>, SIMD2<Float>)] = [
            (SIMD2(1, -1), SIMD2(0, -1), SIMD2(1, 0)), (SIMD2(1, 1), SIMD2(1, 0), SIMD2(0, 1)),
            (SIMD2(-1, 1), SIMD2(0, 1), SIMD2(-1, 0)), (SIMD2(-1, -1), SIMD2(-1, 0), SIMD2(0, -1))
        ]
        let corners = directions.map {
            Corner(center: half * $0.0, from: $0.1, to: $0.2, isConvex: true, radius: radius)
        }
        var mesh = Geometry()
        var previous: UInt32 = 0
        for (index, point) in profile.enumerated() {
            let before = index > 0 ? Self.normal(profile[index - 1], point) : Self.normal(point, profile[index + 1])
            let after = index < profile.count - 1 ? Self.normal(point, profile[index + 1]) : before
            let slope = simd_normalize(before + after)
            let start = UInt32(mesh.positions.count)
            let loop = ring(corners, inset: point.inset, segments: segments)
            for (xy, normal) in loop {
                mesh.positions.append(SIMD3(xy, point.z))
                mesh.normals.append(simd_normalize(SIMD3(normal * slope.x, slope.y)))
                mesh.uvs.append(xy + normal * -point.z)
            }
            if index > 0 {
                let count = UInt32(loop.count)
                for i in 0..<count {
                    let j = (i + 1) % count
                    mesh.indices += [previous + i, previous + j, start + j, previous + i, start + j, start + i]
                }
            }
            previous = start
        }
        if capped {
            addCap(to: &mesh, ring: ring(corners, inset: profile.last!.inset, segments: segments).map(\.point), z: profile.last!.z, front: true)
        }
        return mesh
    }

    /// Normal del tramo en (hacia fuera, hacia el frente).
    private static func normal(_ a: ProfilePoint, _ b: ProfilePoint) -> SIMD2<Float> {
        let d = SIMD2(b.z - a.z, b.inset - a.inset)
        let length = simd_length(d)
        return length > 1e-6 ? d / length : SIMD2(0, 1)
    }

    private static func addCap(to mesh: inout Geometry, ring: [SIMD2<Float>], z: Float, front: Bool) {
        var loop: [SIMD2<Float>] = []
        for point in ring where loop.last.map({ simd_distance($0, point) > 1e-4 }) ?? true { loop.append(point) }
        if let first = loop.first, let last = loop.last, simd_distance(first, last) <= 1e-4 { loop.removeLast() }
        let base = UInt32(mesh.positions.count)
        for point in loop {
            mesh.positions.append(SIMD3(point, z))
            mesh.normals.append(SIMD3(0, 0, front ? 1 : -1))
            mesh.uvs.append(point)
        }
        for (a, b, c) in triangulate(loop) {
            mesh.indices += front ? [base + a, base + b, base + c] : [base + a, base + c, base + b]
        }
    }

    /// Recorte de orejas para un polígono simple en sentido antihorario.
    static func triangulate(_ points: [SIMD2<Float>]) -> [(UInt32, UInt32, UInt32)] {
        func cross(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>) -> Float {
            (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
        }
        var rest = Array(points.indices)
        var triangles: [(UInt32, UInt32, UInt32)] = []
        while rest.count > 3 {
            var best: (index: Int, quality: Float)?
            for i in rest.indices {
                let a = points[rest[(i + rest.count - 1) % rest.count]], b = points[rest[i]], c = points[rest[(i + 1) % rest.count]]
                let area = cross(a, b, c)
                guard area > 1e-7 else { continue }
                let blocked = rest.contains { j in
                    let p = points[j]
                    guard p != a, p != b, p != c else { return false }
                    return cross(a, b, p) >= 0 && cross(b, c, p) >= 0 && cross(c, a, p) >= 0
                }
                guard !blocked else { continue }
                let quality = area / max(simd_distance_squared(a, c), 1e-9)
                if best == nil || quality > best!.quality { best = (i, quality) }
            }
            // Solo quedan puntos alineados.
            guard let ear = best?.index else { break }
            triangles.append((
                UInt32(rest[(ear + rest.count - 1) % rest.count]), UInt32(rest[ear]), UInt32(rest[(ear + 1) % rest.count])
            ))
            rest.remove(at: ear)
        }
        if rest.count == 3 { triangles.append((UInt32(rest[0]), UInt32(rest[1]), UInt32(rest[2]))) }
        return triangles
    }
}
