import CoreGraphics
import Foundation
import simd

/// Texturas dibujadas por código. Nada viene de archivos de terceros.
enum Textures {
    struct Pixels {
        let width: Int
        let height: Int
        var data: [SIMD4<Float>]

        init(_ width: Int, _ height: Int, _ shade: (Float, Float) -> SIMD4<Float>) {
            self.width = width
            self.height = height
            data = []
            data.reserveCapacity(width * height)
            for y in 0..<height {
                for x in 0..<width { data.append(shade((Float(x) + 0.5) / Float(width), (Float(y) + 0.5) / Float(height))) }
            }
        }

        func image(linear: Bool = false) -> CGImage {
            var bytes = [UInt8](repeating: 255, count: width * height * 4)
            for (i, p) in data.enumerated() {
                let c = simd_clamp(p, SIMD4(repeating: 0), SIMD4(repeating: 1))
                bytes[i * 4] = UInt8(c.x * c.w * 255 + 0.5)
                bytes[i * 4 + 1] = UInt8(c.y * c.w * 255 + 0.5)
                bytes[i * 4 + 2] = UInt8(c.z * c.w * 255 + 0.5)
                bytes[i * 4 + 3] = UInt8(c.w * 255 + 0.5)
            }
            let space = CGColorSpace(name: linear ? CGColorSpace.linearSRGB : CGColorSpace.sRGB)!
            return CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent
            )!
        }
    }

    // MARK: Ruido repetible y sin costuras

    static func hash(_ x: Int, _ y: Int, _ seed: Int) -> Float {
        var h = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263 &+ seed &* 1_442_695_041)
        h = (h ^ (h >> 13)) &* 1_274_126_177
        return Float((h ^ (h >> 16)) & 0xFFFF) / 65535
    }

    static func noise(_ u: Float, _ v: Float, cells: Int, seed: Int) -> Float {
        let x = u * Float(cells), y = v * Float(cells)
        let xi = Int(floor(x)), yi = Int(floor(y))
        var f = SIMD2(x - floor(x), y - floor(y))
        f = f * f * (3 - 2 * f)
        func at(_ a: Int, _ b: Int) -> Float { hash(((a % cells) + cells) % cells, ((b % cells) + cells) % cells, seed) }
        return simd_mix(simd_mix(at(xi, yi), at(xi + 1, yi), f.x), simd_mix(at(xi, yi + 1), at(xi + 1, yi + 1), f.x), f.y)
    }

    static func cloud(_ u: Float, _ v: Float, cells: Int, seed: Int) -> Float {
        noise(u, v, cells: cells, seed: seed) * 0.55 + noise(u, v, cells: cells * 2, seed: seed + 1) * 0.3
            + noise(u, v, cells: cells * 4, seed: seed + 2) * 0.15
    }

    /// Distancia al punto más cercano y al segundo, con el número de ese punto.
    static func spots(_ u: Float, _ v: Float, cells: Int, seed: Int) -> (near: Float, second: Float, id: Int) {
        let p = SIMD2(u, v) * Float(cells)
        let base = SIMD2(Int(floor(p.x)), Int(floor(p.y)))
        var near: Float = 9, second: Float = 9, id = 0
        for dy in -1...1 {
            for dx in -1...1 {
                let c = SIMD2(base.x + dx, base.y + dy)
                let wrapped = SIMD2(((c.x % cells) + cells) % cells, ((c.y % cells) + cells) % cells)
                let spot = SIMD2(Float(c.x) + hash(wrapped.x, wrapped.y, seed), Float(c.y) + hash(wrapped.x, wrapped.y, seed + 9))
                let d = simd_distance(p, spot)
                if d < near {
                    second = near
                    near = d
                    id = wrapped.x + wrapped.y * cells
                } else if d < second {
                    second = d
                }
            }
        }
        return (near, second, id)
    }

    /// Mapa de relieve a partir de una altura en casillas.
    static func normals(_ size: Int, strength: Float, height: (Float, Float) -> Float) -> CGImage {
        let step = 1 / Float(size)
        return Pixels(size, size) { u, v in
            let dx = (height(u + step, v) - height(u - step, v)) / (2 * step)
            // La imagen crece hacia abajo; la textura, hacia arriba.
            let dy = -(height(u, v + step) - height(u, v - step)) / (2 * step)
            let n = simd_normalize(SIMD3(-dx * strength, -dy * strength, 1))
            return SIMD4(n * 0.5 + 0.5, 1)
        }.image(linear: true)
    }

    static func rgb(_ hex: UInt32) -> SIMD3<Float> {
        SIMD3(Float((hex >> 16) & 255), Float((hex >> 8) & 255), Float(hex & 255)) / 255
    }

    static func color(_ c: SIMD3<Float>, _ a: Float = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(c.x), green: CGFloat(c.y), blue: CGFloat(c.z), alpha: CGFloat(a))
    }

    // MARK: Superficies

    static func terrazzo(_ size: Int) -> CGImage {
        let chips = [0xF26B4E, 0x1F6F78, 0xE0A93B, 0x2B3A55, 0xD98BA3].map { rgb($0) }
        return Pixels(size, size) { u, v in
            var color = rgb(0xF6F1E7) * (0.96 + 0.05 * cloud(u, v, cells: 6, seed: 3))
            for (cells, seed, share) in [(5, 21, Float(0.55)), (9, 47, Float(0.45))] {
                let wobble = (noise(u, v, cells: 24, seed: seed) - 0.5) * 0.18
                let spot = spots(u, v, cells: cells, seed: seed)
                guard hash(spot.id, seed, 5) < share else { continue }
                let radius = 0.2 + 0.18 * hash(spot.id, seed, 6)
                let mask = simd_clamp((radius - spot.near + wobble) * 18, 0, 1)
                color = simd_mix(color, chips[Int(hash(spot.id, seed, 7) * 4.99)], SIMD3(repeating: mask))
            }
            return SIMD4(color, 1)
        }.image()
    }

    static func resin(_ size: Int) -> CGImage {
        Pixels(size, size) { u, v in
            let swirl = cloud(u + 0.12 * noise(u, v, cells: 3, seed: 8), v, cells: 4, seed: 12)
            var color = simd_mix(rgb(0x4B1466), rgb(0xA743B8), SIMD3(repeating: simd_smoothstep(0.3, 0.7, swirl)))
            let fleck = spots(u, v, cells: 11, seed: 71)
            if hash(fleck.id, 2, 3) < 0.4 { color = simd_mix(color, rgb(0xFFD98A), SIMD3(repeating: simd_clamp((0.13 - fleck.near) * 14, 0, 1))) }
            return SIMD4(color, 1)
        }.image()
    }

    static func glaze(_ size: Int) -> CGImage {
        Pixels(size, size) { u, v in
            let pool = cloud(u, v, cells: 5, seed: 31)
            var color = simd_mix(rgb(0x1231A0), rgb(0x2F62E0), SIMD3(repeating: simd_smoothstep(0.25, 0.75, pool)))
            let speck = spots(u, v, cells: 14, seed: 88)
            if hash(speck.id, 1, 4) < 0.3 { color = simd_mix(color, rgb(0x0A1A5A), SIMD3(repeating: simd_clamp((0.12 - speck.near) * 12, 0, 1))) }
            return SIMD4(color, 1)
        }.image()
    }

    static func brushed(_ size: Int) -> (color: CGImage, roughness: CGImage) {
        func streak(_ u: Float, _ v: Float) -> Float {
            0.35 + noise(u, v, cells: 2, seed: 5) * 0.2 + hash(0, Int(v * Float(size)), 17) * 0.25 + noise(0.5, v, cells: size / 4, seed: 19) * 0.2
        }
        let color = Pixels(size, size) { u, v in SIMD4(simd_mix(rgb(0xD98A12), rgb(0xFFC04A), SIMD3(repeating: streak(u, v))), 1) }
        let rough = Pixels(size, size) { u, v in SIMD4(SIMD3(repeating: 0.16 + 0.24 * streak(u, v)), 1) }
        return (color.image(), rough.image(linear: true))
    }

    /// Fondo de la alberca: un azulejo por casilla, con junta clara.
    static func poolColor(columns: Int, rows: Int, tile: Int) -> CGImage {
        let tones = [0x5CC2CE, 0x50B6C6, 0x68CBD3, 0x47ACBF].map { rgb($0) }
        return Pixels(columns * tile, rows * tile) { u, v in
            let x = u * Float(columns), y = v * Float(rows)
            let c = Int(x), r = Int(y)
            let edge = min(min(x - Float(c), Float(c) + 1 - x), min(y - Float(r), Float(r) + 1 - y))
            var color = tones[Int(hash(c, r, 40) * 3.99)] * (0.97 + 0.06 * noise(u, v, cells: 60, seed: 41))
            // Una línea de carril marca el centro, como en una piscina.
            if c == columns / 2 - 1 || c == columns / 2 { color *= 0.965 }
            return SIMD4(simd_mix(rgb(0xD3EFEE), color, SIMD3(repeating: simd_smoothstep(0.018, 0.045, edge))), 1)
        }.image()
    }

    static func poolNormal(columns: Int, rows: Int, tile: Int) -> CGImage {
        // Solo las juntas tienen relieve: la inclinación sale de la distancia al borde de cada azulejo.
        Pixels(columns * tile, rows * tile) { u, v in
            let x = u * Float(columns), y = v * Float(rows)
            func slope(_ t: Float) -> Float {
                let f = t - floor(t)
                return f < 0.06 ? 1 - f / 0.06 : f > 0.94 ? -(f - 0.94) / 0.06 : 0
            }
            let n = simd_normalize(SIMD3(-slope(x) * 0.5, slope(y) * 0.5, 1))
            return SIMD4(n * 0.5 + 0.5, 1)
        }.image(linear: true)
    }

    /// Red de luz que el agua proyecta en el fondo.
    static func caustics(_ size: Int) -> CGImage {
        Pixels(size, size) { u, v in
            let bend = SIMD2(noise(u, v, cells: 6, seed: 61), noise(u, v, cells: 6, seed: 62)) - 0.5
            let spot = spots(u + bend.x * 0.07, v + bend.y * 0.07, cells: 7, seed: 60)
            let line = 1 - simd_smoothstep(0, 0.16, spot.second - spot.near)
            return SIMD4(1, 1, 1, line * 0.42 * (0.45 + 0.55 * noise(u, v, cells: 4, seed: 63)))
        }.image()
    }

    static let deckTone: UInt32 = 0x0A3E50

    static func deck(_ size: Int) -> CGImage {
        Pixels(size, size) { u, v in
            let grain = cloud(u, v, cells: 24, seed: 90)
            var color = rgb(deckTone) * (0.955 + 0.06 * grain)
            let grit = spots(u, v, cells: 40, seed: 91)
            if hash(grit.id, 3, 8) < 0.22 { color = simd_mix(color, rgb(deckTone) * 1.35, SIMD3(repeating: simd_clamp((0.16 - grit.near) * 7, 0, 0.7))) }
            return SIMD4(color, 1)
        }.image()
    }

    /// Disco suave: sombra de contacto o anillo de agua.
    static func softDisc(_ size: Int, ring: Bool) -> CGImage {
        Pixels(size, size) { u, v in
            let d = simd_length(SIMD2(u, v) - 0.5) * 2
            let a = ring
                ? simd_smoothstep(0.62, 0.8, d) * (1 - simd_smoothstep(0.84, 1, d))
                : pow(max(0, 1 - d), 1.6)
            return ring ? SIMD4(1, 1, 1, a) : SIMD4(0.02, 0.12, 0.18, a)
        }.image()
    }

    /// Estudio de fotografía: cielo suave, dos ventanas y una franja oscura que dibuja los bordes.
    static func studio(width: Int, height: Int) -> CGImage {
        var values = [Float](repeating: 1, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let longitude = (Float(x) + 0.5) / Float(width) * 2 - 1
                let latitude = 1 - (Float(y) + 0.5) / Float(height) * 2
                var c = simd_mix(SIMD3<Float>(0.36, 0.40, 0.42), SIMD3(0.62, 0.78, 0.92), SIMD3(repeating: simd_smoothstep(-0.5, 0.9, latitude)))
                func window(_ lon: Float, _ lat: Float, _ w: Float, _ h: Float, _ light: SIMD3<Float>) {
                    let dx = abs(longitude - lon), dy = abs(latitude - lat)
                    let m = (1 - simd_smoothstep(w * 0.85, w, dx)) * (1 - simd_smoothstep(h * 0.85, h, dy))
                    c = simd_mix(c, light, SIMD3(repeating: m))
                }
                for shift: Float in [-2, 0, 2] {
                    window(shift - 0.22, 0.52, 0.13, 0.22, SIMD3(7.5, 7.2, 6.8))
                    window(shift + 0.30, 0.30, 0.05, 0.34, SIMD3(3.4, 3.8, 4.4))
                    window(shift + 0.02, 0.86, 0.30, 0.07, SIMD3(3.2, 3.2, 3.2))
                    window(shift + 0.78, 0.40, 0.12, 0.25, SIMD3(4.5, 4.4, 4.2))
                    window(shift - 0.72, 0.15, 0.06, 0.40, SIMD3(2.4, 2.8, 3.2))
                }
                // Frente a la cámara hay un degradado claro: es lo que reflejan los metales puestos de plano.
                c += SIMD3(0.55, 0.52, 0.48) * exp(-pow((latitude - 0.10) / 0.22, 2))
                c *= 1 - 0.6 * (1 - simd_smoothstep(0, 0.10, abs(latitude + 0.34)))
                let i = (y * width + x) * 4
                values[i] = c.x
                values[i + 1] = c.y
                values[i + 2] = c.z
            }
        }
        let data = values.withUnsafeBufferPointer { Data(buffer: $0) }
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        return CGImage(
            width: width, height: height, bitsPerComponent: 32, bitsPerPixel: 128, bytesPerRow: width * 16,
            space: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!, bitmapInfo: CGBitmapInfo(rawValue: info),
            provider: CGDataProvider(data: data as CFData)!, decode: nil, shouldInterpolate: true, intent: .defaultIntent
        )!
    }
}
