#if DEBUG || MEDICION
import Foundation
import QuartzCore
import SplashCore
import SplashScene

/// Escenas repetibles para revisar y medir. No existe en la compilación que se envía.
/// Uso: `-escena partida|limpieza|fin|auto [-semilla N] [-segundos N]`
@MainActor
final class DemoMode {
    private enum Scenario: String { case partida, limpieza, fin, auto }

    private let scenario: Scenario
    private let seed: UInt64
    private let seconds: Double
    private var player: AutoPlayer
    private(set) var isFrozen = false
    private var freezeIn: Double?
    private var meter = Meter()
    private var elapsed = 0.0

    init?() {
        let defaults = UserDefaults.standard
        guard let scenario = Scenario(rawValue: defaults.string(forKey: "escena") ?? "") else { return nil }
        self.scenario = scenario
        seed = UInt64(max(1, defaults.integer(forKey: "semilla")))
        seconds = defaults.double(forKey: "segundos") > 0 ? defaults.double(forKey: "segundos") : 60
        player = AutoPlayer(pace: scenario == .auto ? 0.07 : 0.03, huntsBigWaves: true)
    }

    func prepare(_ session: GameSession) {
        var engine = GameEngine(generator: SeededGenerator(seed: seed))
        if scenario != .auto {
            // Avanza en silencio hasta una partida con piezas de todo tipo.
            var fast = AutoPlayer(pace: 0.01, huntsBigWaves: scenario == .limpieza)
            let goal = scenario == .limpieza ? 12 : 33
            while engine.score.pieces < goal || engine.phase != .falling || (scenario == .partida && Self.height(engine) < 9) {
                if engine.score.pieces == 6, engine.hold == nil { engine.swapHold() }
                fast.play(&engine, for: 1 / 60)
                engine.advance(by: 1 / 60)
                if engine.isOver || engine.score.pieces > 400 { break }
            }
        }
        session.begin(engine)
        if scenario == .partida { freezeIn = 1.4 }
    }

    private static func height(_ engine: GameEngine) -> Int {
        (0..<Board.columns).map { engine.board.height(ofColumn: $0) }.max() ?? 0
    }

    func tick(_ session: GameSession, scene: StageScene, delta: Double) {
        elapsed += delta
        switch scenario {
        case .partida:
            break
        case .limpieza, .auto:
            session.autoplay(&player, delta: min(delta, 0.05))
            if scenario == .limpieza, freezeIn == nil, session.banner?.rows == 4 { freezeIn = 0.42 }
        case .fin:
            session.pileUp()
        }
        if let left = freezeIn {
            freezeIn = left - delta
            if left <= 0, !isFrozen {
                isFrozen = true
                scene.freeze()
            }
        }
    }

    /// Después de que la escena consumió el fotograma. `cost` es lo que tardó nuestro código.
    func finishFrame(_ session: GameSession, scene: StageScene, cost: Double) {
        guard scenario == .auto else { return }
        meter.record(cost, session: session, scene: scene, finished: elapsed >= seconds)
    }
}

/// Fotogramas tardíos y memoria durante una partida automática.
@MainActor
private struct Meter {
    private var deltas: [Double] = []
    private var costs: [Double] = []
    private var last: CFTimeInterval?
    private var peak = 0.0
    private var start = 0.0
    private var maximumBodies = 0
    private var mismatches = 0
    private var isDone = false

    mutating func record(_ cost: Double, session: GameSession, scene: StageScene, finished: Bool) {
        guard !isDone else { return }
        let now = CACurrentMediaTime()
        if let last { deltas.append(now - last) }
        last = now
        costs.append(cost)
        maximumBodies = max(maximumBodies, scene.bodyCount)
        if !scene.matches(session.engine) { mismatches += 1 }
        if deltas.count % 30 == 1 {
            let memory = Self.footprint()
            peak = max(peak, memory)
            if start == 0 { start = memory }
        }
        guard finished else { return }
        isDone = true
        let sorted = deltas.sorted()
        let total = deltas.reduce(0, +)
        let work = costs.sorted()
        func percentile(_ p: Double) -> Double { sorted[min(sorted.count - 1, Int(Double(sorted.count) * p))] * 1000 }
        let report: [String: Any] = [
            "segundos": total, "fotogramas": deltas.count, "fps": Double(deltas.count) / total,
            "p50_ms": percentile(0.5), "p95_ms": percentile(0.95), "p99_ms": percentile(0.99), "maximo_ms": percentile(1),
            "tardios_25ms": deltas.count { $0 > 0.025 }, "tardios_50ms": deltas.count { $0 > 0.05 },
            "codigo_p50_ms": work[work.count / 2] * 1000, "codigo_p99_ms": work[Int(Double(work.count) * 0.99)] * 1000,
            "codigo_maximo_ms": (work.last ?? 0) * 1000, "carga_escena_ms": session.loadSeconds * 1000,
            "memoria_inicio_MB": start, "memoria_pico_MB": peak, "memoria_final_MB": Self.footprint(),
            "cuerpos_maximo": maximumBodies, "desajustes_tablero": mismatches,
            "piezas": session.engine.score.pieces, "filas": session.engine.score.rows, "cuatro_filas": session.engine.score.bigWaves
        ]
        if let data = try? JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys]) {
            try? data.write(to: URL.documentsDirectory.appending(path: "medicion.json"))
        }
    }

    private static func footprint() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return result == KERN_SUCCESS ? Double(info.phys_footprint) / 1_048_576 : 0
    }
}
#endif
