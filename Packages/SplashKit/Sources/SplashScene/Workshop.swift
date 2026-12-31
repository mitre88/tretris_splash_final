import CoreGraphics
import Metal
import RealityKit
import simd
import SplashCore

/// Carácter de cada pieza: su forma, su superficie y cómo reacciona a un golpe.
struct PieceStyle {
    var profile: [ProfilePoint]
    var radius: Float
    var concaveRadius: Float
    /// Cuánto se aplasta al caer y cuánto rebota (0 = nada).
    var squash: Float
    var stiffness: Float
    var damping: Float
    /// Los blandos salpican gotas; los duros se rompen en esquirlas.
    var splashes: Bool
    var tint: SIMD3<Float>
}

public extension PieceKind {
    /// Color representativo, para la interfaz y los avisos.
    var tintHex: UInt32 {
        switch self {
        case .bar: 0xFF5A46
        case .block: 0xF6F1E7
        case .tee: 0xE9AE45
        case .stepRight: 0x8C1C68
        case .stepLeft: 0x2450CC
        case .hookLeft: 0x06402E
        case .hookRight: 0x262A33
        }
    }
}

extension PieceKind {
    var style: PieceStyle {
        let tint = Textures.rgb(tintHex)
        switch self {
        case .bar: // Gel: casi un tubo, muy blando.
            return PieceStyle(profile: Self.round(bevel: 0.30, depth: 0.78, crown: 0.05), radius: 0.34, concaveRadius: 0.16, squash: 1.5, stiffness: 260, damping: 0.28, splashes: true, tint: tint)
        case .block: // Terrazo: canto fino y marco tallado.
            return PieceStyle(profile: Self.framed(), radius: 0.10, concaveRadius: 0.08, squash: 0.35, stiffness: 900, damping: 0.6, splashes: false, tint: tint)
        case .tee: // Latón: facetas vivas.
            return PieceStyle(profile: Self.faceted(), radius: 0.09, concaveRadius: 0.06, squash: 0.25, stiffness: 1100, damping: 0.5, splashes: false, tint: tint)
        case .stepRight: // Resina: cojín alto y pulido.
            return PieceStyle(profile: Self.round(bevel: 0.2, depth: 0.72, crown: 0.16), radius: 0.22, concaveRadius: 0.12, squash: 0.7, stiffness: 520, damping: 0.42, splashes: false, tint: tint)
        case .stepLeft: // Cerámica esmaltada.
            return PieceStyle(profile: Self.round(bevel: 0.13, depth: 0.76, crown: 0.07), radius: 0.17, concaveRadius: 0.10, squash: 0.3, stiffness: 900, damping: 0.55, splashes: false, tint: tint)
        case .hookLeft: // Vidrio grueso con el frente hundido como una lente.
            return PieceStyle(profile: Self.lens(), radius: 0.2, concaveRadius: 0.12, squash: 0.35, stiffness: 800, damping: 0.45, splashes: false, tint: tint)
        case .hookRight: // Silicona negra con agarre.
            return PieceStyle(profile: Self.round(bevel: 0.24, depth: 0.74, crown: 0.03), radius: 0.27, concaveRadius: 0.14, squash: 1.2, stiffness: 340, damping: 0.34, splashes: true, tint: tint)
        }
    }

    private static let gap: Float = 0.025

    /// Canto trasero común, para que se vea bien al girar en la portada.
    private static func back(_ bevel: Float) -> [ProfilePoint] {
        [ProfilePoint(gap + bevel, 0), ProfilePoint(gap + bevel * 0.3, bevel * 0.3), ProfilePoint(gap, bevel)]
    }

    private static func round(bevel: Float, depth: Float, crown: Float) -> [ProfilePoint] {
        var points = back(0.09)
        for step in 0...6 {
            let a = Float(step) / 6 * .pi / 2
            points.append(ProfilePoint(gap + bevel * (1 - cos(a)), depth - bevel * (1 - sin(a))))
        }
        for step in 1...4 {
            let t = Float(step) / 4
            points.append(ProfilePoint(gap + bevel + (0.44 - bevel) * t, depth + crown * sin(t * .pi / 2)))
        }
        return points
    }

    private static func framed() -> [ProfilePoint] {
        back(0.06) + [
            ProfilePoint(gap, 0.70), ProfilePoint(gap + 0.018, 0.732), ProfilePoint(gap + 0.05, 0.75),
            ProfilePoint(0.17, 0.75, sharp: true), ProfilePoint(0.195, 0.69), ProfilePoint(0.225, 0.69),
            ProfilePoint(0.25, 0.75, sharp: true), ProfilePoint(0.40, 0.75)
        ]
    }

    private static func faceted() -> [ProfilePoint] {
        back(0.05) + [
            ProfilePoint(gap, 0.58, sharp: true), ProfilePoint(0.14, 0.71, sharp: true),
            ProfilePoint(0.21, 0.71, sharp: true), ProfilePoint(0.30, 0.80, sharp: true), ProfilePoint(0.42, 0.80)
        ]
    }

    private static func lens() -> [ProfilePoint] {
        back(0.09) + [
            ProfilePoint(gap, 0.62), ProfilePoint(gap + 0.03, 0.72), ProfilePoint(0.12, 0.78), ProfilePoint(0.19, 0.775),
            ProfilePoint(0.26, 0.72), ProfilePoint(0.34, 0.68), ProfilePoint(0.44, 0.665)
        ]
    }
}

/// Imágenes ya dibujadas, listas para subir a la GPU. Se calculan fuera del hilo principal.
struct TextureSet: Sendable {
    let terrazzo, resin, glaze, brass, brassRoughness: CGImage
    let softNormal, dotNormal, waveNormal: CGImage
    let pool, poolNormal, caustics, deck, disc, ring, studio: CGImage

    static func render() async -> TextureSet {
        async let terrazzo = Textures.terrazzo(256)
        async let resin = Textures.resin(256)
        async let glaze = Textures.glaze(256)
        async let brushed = Textures.brushed(256)
        async let soft = Textures.normals(128, strength: 0.05) { u, v in Textures.cloud(u, v, cells: 6, seed: 51) }
        async let dots = Textures.normals(256, strength: 0.35) { u, v in
            let p = SIMD2(u * 8 - floor(u * 8), v * 8 - floor(v * 8)) - 0.5
            return -0.03 * (1 - simd_smoothstep(0.16, 0.32, simd_length(p)))
        }
        async let wave = Textures.normals(128, strength: 0.10) { u, v in Textures.noise(u, v, cells: 4, seed: 52) }
        async let pool = Textures.poolColor(columns: 10, rows: 20, tile: 48)
        async let poolNormal = Textures.poolNormal(columns: 10, rows: 20, tile: 28)
        async let caustics = Textures.caustics(256)
        async let deck = Textures.deck(256)
        async let disc = Textures.softDisc(64, ring: false)
        async let ring = Textures.softDisc(128, ring: true)
        async let studio = Textures.studio(width: 512, height: 256)
        let brass = await brushed
        return await TextureSet(
            terrazzo: terrazzo, resin: resin, glaze: glaze, brass: brass.color, brassRoughness: brass.roughness,
            softNormal: soft, dotNormal: dots, waveNormal: wave, pool: pool, poolNormal: poolNormal,
            caustics: caustics, deck: deck, disc: disc, ring: ring, studio: studio
        )
    }
}


/// Fabrica y guarda mallas y materiales. Cada forma se construye una sola vez.
@MainActor
final class Workshop {
    /// Metros por casilla: la escena tiene el tamaño de un juguete de mesa y su gravedad se siente natural.
    static let unit: Float = 0.05

    private struct ShapeKey: Hashable {
        let kind: PieceKind
        let cells: [Cell]
        let use: Int
    }

    private var meshes: [ShapeKey: MeshResource] = [:]
    private let shells: [PieceKind: any Material]
    private let cores: [PieceKind: any Material]
    let pool, deck, dish, water, rim: any Material
    private(set) var caustics: UnlitMaterial
    let shadow, ripple, ghostLine, ghostEdge, flash: any Material
    let environment: EnvironmentResource
    let shards: [MeshResource]
    let drop: MeshResource

    init(_ set: TextureSet) throws {
        func texture(_ image: CGImage, _ semantic: TextureResource.Semantic, mips: Bool = true) throws -> MaterialParameters.Texture {
            let resource = try TextureResource(image: image, options: .init(semantic: semantic, mipmapsMode: mips ? .allocateAndGenerateAll : .none))
            let sampler = MTLSamplerDescriptor()
            sampler.sAddressMode = .repeat
            sampler.tAddressMode = .repeat
            sampler.minFilter = .linear
            sampler.magFilter = .linear
            sampler.mipFilter = .linear
            sampler.maxAnisotropy = 4
            return MaterialParameters.Texture(resource, sampler: .init(sampler))
        }
        func color(_ c: SIMD3<Float>) -> PlatformColor { platformColor(Textures.color(c)) }
        func pbr(
            _ tint: SIMD3<Float>, map: MaterialParameters.Texture? = nil, roughness: Float, metallic: Float = 0,
            clearcoat: Float = 0, normal: MaterialParameters.Texture? = nil
        ) -> PhysicallyBasedMaterial {
            var m = PhysicallyBasedMaterial()
            m.baseColor = .init(tint: color(tint), texture: map)
            m.roughness = .init(floatLiteral: roughness)
            m.metallic = .init(floatLiteral: metallic)
            m.clearcoat = .init(floatLiteral: clearcoat)
            m.clearcoatRoughness = .init(floatLiteral: 0.04)
            if let normal { m.normal = .init(texture: normal) }
            return m
        }
        let white = SIMD3<Float>(repeating: 1)
        let soft = try texture(set.softNormal, .normal), wave = try texture(set.waveNormal, .normal)

        var gel = pbr(PieceKind.bar.style.tint, roughness: 0.18, clearcoat: 1, normal: wave)
        gel.blending = .transparent(opacity: 0.80)
        gel.emissiveColor = .init(color: color(SIMD3(1, 0.16, 0.08)))
        gel.emissiveIntensity = 0.12
        var resin = pbr(white, map: try texture(set.resin, .color), roughness: 0.12, clearcoat: 1)
        resin.emissiveColor = .init(color: color(SIMD3(0.45, 0.04, 0.28)))
        resin.emissiveIntensity = 0.10
        var brass = pbr(white, map: try texture(set.brass, .color), roughness: 1, metallic: 1)
        brass.roughness = .init(scale: 1, texture: try texture(set.brassRoughness, .raw))
        var glass = pbr(SIMD3(0.01, 0.17, 0.12), roughness: 0.03, clearcoat: 1)
        glass.blending = .transparent(opacity: 0.88)
        let silicone = pbr(PieceKind.hookRight.style.tint, roughness: 0.55, clearcoat: 0.15, normal: try texture(set.dotNormal, .normal))
        shells = [
            .bar: gel,
            .block: pbr(white, map: try texture(set.terrazzo, .color), roughness: 0.34, clearcoat: 0.35, normal: soft),
            .tee: brass,
            .stepRight: resin,
            .stepLeft: pbr(white, map: try texture(set.glaze, .color), roughness: 0.2, clearcoat: 1, normal: wave),
            .hookLeft: glass,
            .hookRight: silicone
        ]
        // El núcleo claro dentro del vidrio oscuro la separa del agua a cualquier distancia.
        var glow = pbr(SIMD3(0.66, 1, 0.30), roughness: 0.4)
        glow.emissiveColor = .init(color: color(SIMD3(0.55, 1, 0.25)))
        glow.emissiveIntensity = 0.55
        cores = [
            .bar: pbr(SIMD3(1, 0.52, 0.30), roughness: 0.5),
            .hookLeft: glow
        ]

        pool = pbr(white, map: try texture(set.pool, .color), roughness: 0.22, clearcoat: 0.6, normal: try texture(set.poolNormal, .normal))
        deck = pbr(white, map: try texture(set.deck, .color), roughness: 0.78)
        rim = pbr(SIMD3(0.98, 0.97, 0.95), roughness: 0.3, clearcoat: 0.5)
        dish = pbr(SIMD3(0.80, 0.93, 0.94), roughness: 0.35, clearcoat: 0.5)
        var water = pbr(SIMD3(0.62, 0.90, 0.96), roughness: 0.02, clearcoat: 1)
        water.blending = .transparent(opacity: 0.62)
        self.water = water

        func unlit(_ image: CGImage, _ tint: SIMD3<Float> = SIMD3(repeating: 1), alpha: Float = 1) throws -> UnlitMaterial {
            var m = UnlitMaterial(applyPostProcessToneMap: false)
            m.color = .init(tint: color(tint), texture: try texture(image, .color))
            m.blending = .transparent(opacity: .init(floatLiteral: alpha))
            // Los velos de luz y agua se enciman: si escribieran profundidad se recortarían entre sí.
            m.writesDepth = false
            return m
        }
        caustics = try unlit(set.caustics)
        shadow = try unlit(set.disc)
        ripple = try unlit(set.ring)
        var line = UnlitMaterial(applyPostProcessToneMap: false)
        line.color = .init(tint: .white)
        line.blending = .transparent(opacity: 1.0)
        ghostLine = line
        var edge = UnlitMaterial(applyPostProcessToneMap: false)
        edge.color = .init(tint: color(SIMD3(0.02, 0.14, 0.20)))
        edge.blending = .transparent(opacity: 0.75)
        ghostEdge = edge
        var flash = UnlitMaterial(applyPostProcessToneMap: false)
        flash.color = .init(tint: .white)
        self.flash = flash

        environment = try EnvironmentResource(equirectangular: set.studio)
        shards = try (0..<5).map { try Self.mesh(Self.shard(seed: $0), name: "esquirla \($0)") }
        drop = MeshResource.generateSphere(radius: Self.unit * 0.16)
    }

    func shell(_ kind: PieceKind) -> any Material { shells[kind]! }

    func ghostFill(_ kind: PieceKind) -> any Material {
        var m = UnlitMaterial(applyPostProcessToneMap: false)
        m.color = .init(tint: platformColor(Textures.color(kind.style.tint)))
        m.blending = .transparent(opacity: 0.45)
        return m
    }

    func moveCaustics(to offset: SIMD2<Float>) -> UnlitMaterial {
        caustics.textureCoordinateTransform = .init(offset: offset)
        return caustics
    }

    /// Modelo listo para usar, con el origen en la casilla (0, 0) de `cells`.
    func model(_ kind: PieceKind, cells: [Cell]) -> Entity {
        let entity = ModelEntity(mesh: mesh(kind, cells, use: 0), materials: [shell(kind)])
        if let core = cores[kind] {
            entity.addChild(ModelEntity(mesh: mesh(kind, cells, use: 1), materials: [core]))
        }
        return entity
    }

    func ghost(_ kind: PieceKind, cells: [Cell]) -> (line: MeshResource, fill: MeshResource, edge: MeshResource) {
        (mesh(kind, cells, use: 2), mesh(kind, cells, use: 3), mesh(kind, cells, use: 4))
    }

    private func mesh(_ kind: PieceKind, _ cells: [Cell], use: Int) -> MeshResource {
        let cells = cells.sorted { ($0.row, $0.column) < ($1.row, $1.column) }
        let key = ShapeKey(kind: kind, cells: cells, use: use)
        if let mesh = meshes[key] { return mesh }
        let style = kind.style
        let geometry: Geometry
        switch use {
        case 0:
            geometry = PieceGeometry.solid(cells: cells, profile: style.profile, radius: style.radius, concaveRadius: style.concaveRadius)
        case 1:
            let core = [ProfilePoint(0.36, 0.16), ProfilePoint(0.30, 0.24), ProfilePoint(0.30, 0.36), ProfilePoint(0.36, 0.46), ProfilePoint(0.42, 0.49)]
            geometry = PieceGeometry.solid(cells: cells, profile: core, radius: 0.40, concaveRadius: 0.05)
        case 2:
            geometry = PieceGeometry.band(cells: cells, outer: 0.05, inner: 0.16, radius: 0.18, concaveRadius: 0.12)
        case 4:
            geometry = PieceGeometry.band(cells: cells, outer: 0, inner: 0.21, radius: 0.2, concaveRadius: 0.10)
        default:
            geometry = PieceGeometry.plate(cells: cells, inset: 0.16, radius: 0.18, concaveRadius: 0.12)
        }
        let mesh = (try? Self.mesh(geometry, name: "\(kind) \(use)")) ?? MeshResource.generateBox(size: Self.unit * 0.9)
        meshes[key] = mesh
        return mesh
    }

    static func mesh(_ geometry: Geometry, name: String, textureScale: Float = 1) throws -> MeshResource {
        var descriptor = MeshDescriptor(name: name)
        descriptor.positions = MeshBuffer(geometry.positions.map { $0 * unit })
        descriptor.normals = MeshBuffer(geometry.normals)
        descriptor.textureCoordinates = MeshBuffer(geometry.uvs.map { $0 * textureScale })
        // La textura se proyecta de frente: su eje horizontal es siempre el eje x de la pieza.
        let tangents = geometry.normals.map { n -> SIMD3<Float> in
            let t = SIMD3<Float>(1, 0, 0) - n * n.x
            return simd_length(t) > 0.01 ? simd_normalize(t) : SIMD3(0, 0, -1)
        }
        descriptor.tangents = MeshBuffer(tangents)
        descriptor.bitangents = MeshBuffer(zip(geometry.normals, tangents).map { simd_cross($0, $1) })
        descriptor.primitives = .triangles(geometry.indices)
        return try MeshResource.generate(from: [descriptor])
    }

    /// Esquirla: un cubo recortado por planos, con caras planas.
    private static func shard(seed: Int) -> Geometry {
        typealias P = SIMD3<Float>
        let h: Float = 0.26
        var faces: [[P]] = [
            [P(-h, -h, h), P(h, -h, h), P(h, h, h), P(-h, h, h)], [P(h, -h, -h), P(-h, -h, -h), P(-h, h, -h), P(h, h, -h)],
            [P(h, -h, h), P(h, -h, -h), P(h, h, -h), P(h, h, h)], [P(-h, -h, -h), P(-h, -h, h), P(-h, h, h), P(-h, h, -h)],
            [P(-h, h, h), P(h, h, h), P(h, h, -h), P(-h, h, -h)], [P(-h, -h, -h), P(h, -h, -h), P(h, -h, h), P(-h, -h, h)]
        ]
        for cut in 0..<5 {
            func r(_ k: Int) -> Float { Textures.hash(seed, cut * 4 + k, 77) * 2 - 1 }
            let n = simd_normalize(P(r(0), r(1), r(2)) + P(0.01, 0, 0))
            let d = h * (0.55 + 0.45 * Textures.hash(seed, cut, 78))
            var kept: [[P]] = []
            var rim: [P] = []
            for face in faces {
                var out: [P] = []
                for i in face.indices {
                    let a = face[i], b = face[(i + 1) % face.count]
                    let da = simd_dot(a, n) - d, db = simd_dot(b, n) - d
                    if da <= 0 { out.append(a) }
                    if (da < 0) != (db < 0), da != db {
                        let p = a + (b - a) * (da / (da - db))
                        out.append(p)
                        rim.append(p)
                    }
                }
                if out.count >= 3 { kept.append(out) }
            }
            if rim.count >= 3 {
                let center = rim.reduce(P.zero, +) / Float(rim.count)
                let u = simd_normalize(simd_cross(n, abs(n.y) < 0.9 ? P(0, 1, 0) : P(1, 0, 0))), v = simd_cross(n, u)
                let sorted = rim.sorted { atan2(simd_dot($0 - center, v), simd_dot($0 - center, u)) < atan2(simd_dot($1 - center, v), simd_dot($1 - center, u)) }
                kept.append(sorted.enumerated().filter { $0.offset == 0 || simd_distance($0.element, sorted[$0.offset - 1]) > 1e-4 }.map(\.element))
            }
            faces = kept
        }
        var mesh = Geometry()
        for face in faces where face.count >= 3 {
            let normal = simd_normalize(simd_cross(face[1] - face[0], face[2] - face[0]))
            guard normal.x.isFinite else { continue }
            let base = UInt32(mesh.positions.count)
            for p in face {
                mesh.positions.append(p)
                mesh.normals.append(normal)
                mesh.uvs.append(SIMD2(p.x + p.z, p.y))
            }
            for i in 1..<(face.count - 1) { mesh.indices += [base, base + UInt32(i), base + UInt32(i + 1)] }
        }
        return mesh
    }
}
