import AVFoundation
import SplashCore

/// Sonidos sintetizados al abrir la app: golpes con el timbre de cada material y agua. Ningún archivo de audio.
@MainActor
final class SoundBox {
    enum Sound: Hashable {
        case move, turn, hold, count, level, over, wave
        case land(PieceKind, Double)
        case splash(Int)

        fileprivate var key: String {
            switch self {
            case .land(let kind, _): "land\(kind.rawValue)"
            case .splash(let rows): "splash\(min(max(rows, 1), 3))"
            default: "\(self)"
            }
        }

        fileprivate var volume: Float {
            switch self {
            case .move: 0.16
            case .turn: 0.25
            case .land(_, let strength): Float(0.28 + strength * 0.6)
            case .count: 0.35
            default: 0.75
            }
        }
    }

    private let engine = AVAudioEngine()
    private var voices: [AVAudioPlayerNode] = []
    private var next = 0
    private var buffers: [String: AVAudioPCMBuffer] = [:]
    private nonisolated static let rate = 44_100.0

    func prepare() async {
        guard buffers.isEmpty else { return }
        let samples = await Task.detached(priority: .utility) { SoundRecipes.all(rate: Self.rate) }.value
        guard let format = AVAudioFormat(standardFormatWithSampleRate: Self.rate, channels: 1) else { return }
        for (key, wave) in samples {
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(wave.count)) else { continue }
            buffer.frameLength = AVAudioFrameCount(wave.count)
            wave.withUnsafeBufferPointer { buffer.floatChannelData?[0].update(from: $0.baseAddress!, count: wave.count) }
            buffers[key] = buffer
        }
        // Convive con la música del jugador y respeta el interruptor de silencio.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        for _ in 0..<8 {
            let voice = AVAudioPlayerNode()
            engine.attach(voice)
            engine.connect(voice, to: engine.mainMixerNode, format: format)
            voices.append(voice)
        }
        // El motor de audio arranca con el primer sonido: con el sonido apagado, nunca.
        engine.mainMixerNode.outputVolume = 0.8
    }

    func resume() {
        guard !buffers.isEmpty, !engine.isRunning else { return }
        try? engine.start()
    }

    func stop() { engine.pause() }

    func play(_ sound: Sound) {
        guard let buffer = buffers[sound.key] else { return }
        if !engine.isRunning { resume() }
        guard engine.isRunning else { return }
        let voice = voices[next]
        next = (next + 1) % voices.count
        voice.volume = sound.volume
        voice.scheduleBuffer(buffer, at: nil, options: .interrupts)
        voice.play()
    }
}

/// Recetas de cada sonido como muestras de -1 a 1.
enum SoundRecipes {
    static func all(rate: Double) -> [String: [Float]] {
        var sounds: [String: [Float]] = [:]
        func strike(_ seconds: Double, _ partials: [(Double, Double, Double)], thud: Double, noise: Double) -> [Float] {
            var filtered = 0.0
            var generator = SeededGenerator(seed: 5)
            return render(seconds, rate) { t in
                var v = partials.reduce(0) { $0 + sin(2 * .pi * $1.0 * t) * $1.1 * exp(-t * $1.2) }
                v += sin(2 * .pi * (62 + 55 * exp(-t * 40)) * t) * thud * exp(-t * 24)
                filtered += (Double.random(in: -1...1, using: &generator) - filtered) * 0.35
                return v + filtered * noise * exp(-t * 90)
            }
        }
        sounds["land\(PieceKind.bar.rawValue)"] = strike(0.28, [(170, 0.35, 18), (255, 0.16, 26)], thud: 0.7, noise: 0.25)
        sounds["land\(PieceKind.block.rawValue)"] = strike(0.22, [(420, 0.18, 45), (980, 0.10, 70)], thud: 0.8, noise: 0.9)
        sounds["land\(PieceKind.tee.rawValue)"] = strike(0.9, [(740, 0.20, 7), (1_185, 0.14, 9), (1_960, 0.10, 12), (3_100, 0.05, 18)], thud: 0.5, noise: 0.4)
        sounds["land\(PieceKind.stepRight.rawValue)"] = strike(0.3, [(330, 0.26, 24), (690, 0.12, 34)], thud: 0.7, noise: 0.4)
        sounds["land\(PieceKind.stepLeft.rawValue)"] = strike(0.45, [(1_240, 0.18, 20), (2_170, 0.12, 26), (3_350, 0.06, 34)], thud: 0.55, noise: 0.6)
        sounds["land\(PieceKind.hookLeft.rawValue)"] = strike(0.8, [(1_720, 0.17, 10), (2_890, 0.12, 13), (4_600, 0.06, 18)], thud: 0.4, noise: 0.35)
        sounds["land\(PieceKind.hookRight.rawValue)"] = strike(0.2, [(140, 0.30, 26)], thud: 0.75, noise: 0.15)

        sounds["move"] = strike(0.05, [(900, 0.3, 120)], thud: 0.1, noise: 0.5)
        sounds["turn"] = render(0.09, rate) { t in sin(2 * .pi * (520 + 2_400 * t) * t) * 0.4 * exp(-t * 45) }
        sounds["hold"] = render(0.16, rate) { t in sin(2 * .pi * (680 - 1_300 * t) * t) * 0.4 * exp(-t * 26) }
        sounds["count"] = render(0.14, rate) { t in sin(2 * .pi * 880 * t) * 0.4 * exp(-t * 30) }
        sounds["level"] = chord([523.25, 659.25, 783.99, 1_046.5], gap: 0.07, seconds: 0.75, rate: rate)
        sounds["over"] = chord([392, 329.63, 261.63, 196], gap: 0.16, seconds: 1.3, rate: rate)
        for rows in 1...3 { sounds["splash\(rows)"] = water(seconds: 0.45 + Double(rows) * 0.13, depth: Double(rows) * 0.22, rate: rate) }
        let wave = water(seconds: 1.7, depth: 1, rate: rate)
        let bells = chord([523.25, 783.99, 1_046.5, 1_567.98], gap: 0.09, seconds: 1.7, rate: rate)
        sounds["wave"] = zip(wave, bells).map { max(-1, min(1, $0 * 0.75 + $1 * 0.5)) }
        return sounds
    }

    private static func render(_ seconds: Double, _ rate: Double, _ shape: (Double) -> Double) -> [Float] {
        let count = Int(seconds * rate)
        return (0..<count).map { index in
            let t = Double(index) / rate
            // Entrada y salida suaves, sin chasquidos.
            let edge = min(1, t / 0.0015) * min(1, (seconds - t) / 0.012)
            return Float(max(-1, min(1, shape(t) * edge)))
        }
    }

    private static func chord(_ notes: [Double], gap: Double, seconds: Double, rate: Double) -> [Float] {
        render(seconds, rate) { t in
            notes.enumerated().reduce(0) { sum, note in
                let local = t - Double(note.offset) * gap
                guard local > 0 else { return sum }
                return sum + (sin(2 * .pi * note.element * local) + 0.3 * sin(4 * .pi * note.element * local)) * 0.2 * exp(-local * 5)
            }
        }
    }

    /// Ruido filtrado que se abre y se cierra, con burbujas encima.
    private static func water(seconds: Double, depth: Double, rate: Double) -> [Float] {
        var low = 0.0, band = 0.0
        var generator = SeededGenerator(seed: 21)
        let bubbles = (0..<Int(7 + 14 * depth)).map { _ in
            (Double.random(in: 0.02...(seconds * 0.7), using: &generator), Double.random(in: 420...1_500, using: &generator))
        }
        return render(seconds, rate) { t in
            let white = Double.random(in: -1...1, using: &generator)
            let cutoff = 0.05 + 0.32 * exp(-t * 5 / seconds)
            low += (white - low) * cutoff
            band += (low - band) * 0.02
            var v = (low - band) * (0.9 + 0.5 * depth) * min(1, t / 0.012) * exp(-t * 3.6 / seconds)
            for (start, pitch) in bubbles where t > start && t < start + 0.07 {
                let local = t - start
                v += sin(2 * .pi * (pitch + 5_000 * local) * local) * 0.10 * exp(-local * 55)
            }
            return v
        }
    }
}
