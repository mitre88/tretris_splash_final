// Herramienta de Mac: dibuja la escena real fuera de pantalla para revisarla sin simulador.
// Uso: scene-shot <partida|limpieza|inicio|icono> <ancho> <alto> <salida.png>
import AppKit
import CoreGraphics
import Metal
import RealityKit
import SplashCore
import SplashScene
import UniformTypeIdentifiers

@MainActor
struct Camera {
    let renderer: RealityRenderer
    let texture: MTLTexture
    let device: MTLDevice

    init(scene: StageScene, width: Int, height: Int) throws {
        device = MTLCreateSystemDefaultDevice()!
        renderer = try RealityRenderer()
        renderer.entities.append(scene.root)
        renderer.activeCamera = scene.camera
        renderer.lighting.resource = scene.environment
        renderer.cameraSettings.isToneMappingEnabled = true
        renderer.cameraSettings.colorBackground = .color(CGColor(gray: 0, alpha: 1))
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm_srgb, width: width, height: height, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .shared
        texture = device.makeTexture(descriptor: d)!
    }

    func frame(_ dt: Double) async throws {
        let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture))
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            do {
                try renderer.updateAndRender(deltaTime: dt, cameraOutput: output, onComplete: { _ in done.resume() })
            } catch { done.resume(throwing: error) }
        }
    }

    func save(_ path: String) throws {
        let w = texture.width, h = texture.height
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        texture.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        let info = CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        let image = CGImage(
            width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: info), provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil,
            shouldInterpolate: false, intent: .defaultIntent
        )!
        let file = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(file, image, nil)
        guard CGImageDestinationFinalize(file) else { fatalError("no se pudo guardar \(path)") }
    }
}

let arguments = CommandLine.arguments
guard arguments.count >= 5, let width = Double(arguments[2]), let height = Double(arguments[3]) else {
    fatalError("uso: scene-shot <partida|limpieza|inicio|icono> <ancho> <alto> <salida.png>")
}
let mode = arguments[1], path = arguments[4]

let scene = try await StageScene.load()
let layout = StageLayout(size: CGSize(width: width, height: height), insets: StageInsets(top: height > width * 1.6 ? 62 : 10, bottom: 20))
var framing = StageFraming(layout)
if mode == "inicio" { framing = StageFraming(size: layout.size, board: layout.board, yaw: -24, pitch: -14) }
scene.apply(framing, animated: false)

if mode == "icono" {
    // Las piezas de verdad, en primer plano, saliendo del agua.
    var board = Board()
    let placed: [(PieceKind, Int, Int, Int)] = [
        (.stepLeft, 1, 2, 0), (.hookRight, 3, 4, 0), (.bar, 1, 0, 0), (.stepRight, 1, 5, 2), (.tee, 1, 5, 0)
    ]
    for (id, (kind, turns, column, row)) in placed.enumerated() {
        for cell in kind.cells(turns: turns) { board.set(Tile(kind: kind, partID: id + 1), at: cell + Cell(column, row)) }
    }
    scene.showsLanding = false
    scene.reset(to: GameEngine(generator: SeededGenerator(seed: 1), board: board))
    let cell = width / 6.5
    scene.apply(
        StageFraming(size: CGSize(width: width, height: height), board: CGRect(x: width / 2 - cell * 4.95, y: height / 2 + cell * 2.45 - cell * 20, width: cell * 10, height: cell * 20), yaw: -17, pitch: 15),
        animated: false
    )
    let camera = try Camera(scene: scene, width: Int(width), height: Int(height))
    for frame in 0..<40 {
        if frame == 22 {
            scene.splash(at: SIMD3(-1.6, -5.6, 0.9), count: 26, energy: 1.25)
            scene.splash(at: SIMD3(0.6, -6.4, 0.9), count: 26, energy: 1.15)
        }
        scene.update(1.0 / 60)
        try await camera.frame(1.0 / 60)
    }
    try camera.save(path)
    exit(0)
}

if mode == "muestra" {
    // Una pieza de cada tipo sobre el agua, para medir contraste.
    var board = Board()
    for (index, kind) in PieceKind.allCases.enumerated() {
        for cell in kind.baseCells { board.set(Tile(kind: kind, partID: index + 1), at: cell + Cell(index % 2 == 0 ? 0 : 5, (index / 2) * 4)) }
    }
    let engine = GameEngine(generator: SeededGenerator(seed: 1), board: board)
    scene.reset(to: engine)
    let camera = try Camera(scene: scene, width: Int(width * 2), height: Int(height * 2))
    for _ in 0..<50 {
        scene.update(1.0 / 60)
        try await camera.frame(1.0 / 60)
    }
    try camera.save(path)
    let b = layout.board
    print("TABLERO \(b.minX * 2) \(b.minY * 2) \(b.width * 2 / 10)")
    exit(0)
}

var engine = GameEngine(generator: SeededGenerator(seed: 11))
var player = AutoPlayer(pace: 0.05, huntsBigWaves: true)
let step = 1.0 / 60
var frames = 0
var shotAt: Int?
scene.reset(to: engine)
_ = engine.drainEvents()
let camera = try Camera(scene: scene, width: Int(width * 2), height: Int(height * 2))
let started = Date()
while frames < 6000, !engine.isOver {
    player.play(&engine, for: step)
    engine.advance(by: step)
    let events = engine.drainEvents()
    scene.handle(events, engine: engine)
    scene.update(step)
    for case .clearing(let clear) in events where mode == "limpieza" && clear.isBigWave && shotAt == nil { shotAt = frames + 20 }
    if mode != "limpieza", engine.score.pieces >= 26, engine.phase == .falling, shotAt == nil { shotAt = frames + 9 }
    // Solo la limpieza necesita la física corriendo cuadro a cuadro.
    if shotAt != nil || frames < 3 { try await camera.frame(step) }
    if let shotAt, frames >= shotAt { break }
    frames += 1
}
try camera.save(path)
print("cuadros \(frames), piezas \(engine.score.pieces), filas \(engine.score.rows), cuerpos \(scene.bodyCount), coincide \(scene.matches(engine)), \(Date().timeIntervalSince(started)) s")
exit(0)
