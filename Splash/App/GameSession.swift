import Foundation
import Observation
import SplashCore
import SplashScene
import SwiftUI

/// Une el motor, la escena, el sonido y la vibración. Un solo reloj, el de la escena, mueve todo:
/// no hay tareas sueltas que puedan seguir vivas al salir de la partida.
@MainActor
@Observable
final class GameSession {
    enum Screen: Equatable { case home, playing, over }

    struct Banner: Equatable, Identifiable {
        let id: Int
        let rows: Int
        let combo: Int
        let points: Int
        let level: Int?
    }

    private(set) var screen = Screen.home
    private(set) var isPaused = false
    /// La app no está al frente: llamada, Centro de control o cambio de app.
    private(set) var isSuspended = false
    /// Número visible de la cuenta regresiva.
    private(set) var countdown: Int?
    private(set) var score = Score()
    private(set) var record = Record.value
    private(set) var isNewRecord = false
    private(set) var banner: Banner?
    private(set) var canHold = true
    private(set) var hold: PieceKind?
    /// Columna de la pieza (desde 1) y altura de la pila, para VoiceOver.
    private(set) var pieceColumn: Int?
    private(set) var stackHeight = 0
    private(set) var scene: StageScene?
    private(set) var loadFailed = false

    let settings = Settings()

    @ObservationIgnored private(set) var engine = GameEngine()
    @ObservationIgnored private var demoPlayer = AutoPlayer(pace: 0.16, huntsBigWaves: true)
    @ObservationIgnored private var countdownLeft = 0.0
    @ObservationIgnored private var bannerLeft = 0.0
    @ObservationIgnored private var bannerID = 0
    @ObservationIgnored private var overDelay: Double?
    @ObservationIgnored private var held: [GameControl: Double] = [:]
    @ObservationIgnored private let sounds = SoundBox()
    @ObservationIgnored private let haptics = Haptics()
    #if DEBUG || MEDICION
    @ObservationIgnored var demo: DemoMode?
    @ObservationIgnored private(set) var loadSeconds = 0.0
    #endif

    static let countdownStep = 0.55

    func load() async {
        guard scene == nil else { return }
        do {
            #if DEBUG || MEDICION
            let began = Date.now
            #endif
            let scene = try await StageScene.load()
            scene.onImpact = { [weak self] kind, strength in self?.felt(kind, strength) }
            scene.onShatter = { [weak self] clear in self?.shattered(clear) }
            self.scene = scene
            #if DEBUG || MEDICION
            loadSeconds = Date.now.timeIntervalSince(began)
            demo = DemoMode()
            if let demo {
                demo.prepare(self)
                return
            }
            #endif
            goHome()
        } catch {
            loadFailed = true
        }
        await sounds.prepare()
    }

    // MARK: Pantallas

    func start() {
        begin(GameEngine())
    }

    func begin(_ engine: GameEngine) {
        saveRecord()
        self.engine = engine
        screen = .playing
        isPaused = false
        countdown = nil
        banner = nil
        isNewRecord = false
        overDelay = nil
        held.removeAll()
        _ = self.engine.drainEvents()
        scene?.reset(to: engine)
        publish()
        feedback { $0.tap() }
    }

    func goHome() {
        saveRecord()
        engine = GameEngine()
        screen = .home
        isPaused = false
        countdown = nil
        banner = nil
        overDelay = nil
        held.removeAll()
        _ = engine.drainEvents()
        scene?.reset(to: engine)
        publish()
    }

    func pause() {
        guard screen == .playing, !isPaused else { return }
        isPaused = true
        countdown = nil
        held.removeAll()
        engine.isSoftDropping = false
        feedback { $0.select() }
    }

    func resume() {
        guard screen == .playing, isPaused else { return }
        isPaused = false
        beginCountdown()
    }

    /// La pantalla cambió de forma: la partida espera quieta mientras todo se acomoda.
    func stageChanged() {
        guard screen == .playing, !isPaused, overDelay == nil else { return }
        #if DEBUG || MEDICION
        if demo?.isFrozen == true { return }
        #endif
        held.removeAll()
        engine.isSoftDropping = false
        // Al redimensionar una ventana llegan muchos cambios seguidos: la cuenta empieza una sola vez.
        if countdown == nil { beginCountdown() }
    }

    private func beginCountdown() {
        countdownLeft = Self.countdownStep * 3
        countdown = 3
        play(.count)
    }

    func enterBackground() {
        pause()
        sounds.stop()
        saveRecord()
    }

    /// Mientras algo tapa la app, la partida no avanza.
    func resignActive() {
        isSuspended = true
        held.removeAll()
        engine.isSoftDropping = false
    }

    func becomeActive() {
        if settings.sound { sounds.resume() }
        guard isSuspended else { return }
        isSuspended = false
        if screen == .playing, !isPaused, overDelay == nil { beginCountdown() }
    }

    // MARK: Jugadas

    private var acceptsInput: Bool { screen == .playing && !isPaused && !isSuspended && countdown == nil }

    func perform(_ action: DragTracker.Action) {
        guard acceptsInput else { return }
        switch action {
        case .move(let columns): engine.move(columns: columns)
        case .stepDown: engine.stepDown()
        case .turn(let turn): engine.turn(turn)
        case .hardDrop: engine.hardDrop()
        case .hold: engine.swapHold()
        }
        consumeEvents()
    }

    /// Botón apretado. Izquierda, derecha y abajo se repiten mientras siga apretado.
    func press(_ control: GameControl) {
        switch control {
        case .pause:
            pause()
            return
        case .left: perform(.move(columns: -1))
        case .right: perform(.move(columns: 1))
        case .turn: perform(.turn(.clockwise))
        case .drop: perform(.hardDrop)
        case .down: perform(.stepDown)
        }
        if acceptsInput, [.left, .right, .down].contains(control) { held[control] = 0.19 }
    }

    func release(_ control: GameControl) { held[control] = nil }

    // MARK: Reloj

    /// Lo llama la escena en cada fotograma.
    func tick(_ delta: Double) {
        guard let scene else { return }
        let dt = min(delta, 0.05)
        #if DEBUG || MEDICION
        let began = ContinuousClock.now
        defer { demo?.finishFrame(self, scene: scene, cost: (ContinuousClock.now - began) / .seconds(1)) }
        #endif
        scene.reducesEffects = settings.reducedEffects || UIAccessibility.isReduceMotionEnabled
        #if DEBUG || MEDICION
        if let demo {
            demo.tick(self, scene: scene, delta: delta)
            if demo.isFrozen {
                scene.update(dt)
                return
            }
        }
        #endif
        switch screen {
        case _ where isSuspended:
            break
        case .home:
            demoPlayer.play(&engine, for: dt)
            engine.advance(by: dt)
            if engine.isOver || engine.score.pieces > 220 {
                engine = GameEngine()
                scene.reset(to: engine)
            }
        case .playing where !isPaused:
            if countdown != nil {
                advanceCountdown(dt)
            } else {
                repeatHeld(dt)
                engine.advance(by: dt)
            }
        default:
            break
        }
        consumeEvents()
        scene.update(dt)
        if banner != nil {
            bannerLeft -= dt
            if bannerLeft <= 0 { banner = nil }
        }
        if let left = overDelay {
            overDelay = left - dt
            if left - dt <= 0 {
                overDelay = nil
                screen = .over
            }
        }
    }

    private func advanceCountdown(_ dt: Double) {
        countdownLeft -= dt
        let number = Int((countdownLeft / Self.countdownStep).rounded(.up))
        if number <= 0 {
            countdown = nil
        } else if number != countdown {
            countdown = number
            play(.count)
        }
    }

    private func repeatHeld(_ dt: Double) {
        for (control, left) in held {
            var wait = left - dt
            while wait <= 0 {
                switch control {
                case .left: engine.move(columns: -1)
                case .right: engine.move(columns: 1)
                default: engine.stepDown()
                }
                wait += control == .down ? 0.04 : 0.055
            }
            held[control] = wait
        }
    }

    // MARK: Reacciones

    func consumeEvents() {
        let events = engine.drainEvents()
        guard !events.isEmpty else {
            scene?.follow(engine)
            publish()
            return
        }
        scene?.handle(events, engine: engine)
        if screen != .home {
            for event in events { react(to: event) }
        }
        publish()
    }

    private func react(to event: GameEvent) {
        switch event {
        case .moved:
            play(.move)
            feedback { $0.select() }
        case .turned:
            play(.turn)
            feedback { $0.tap() }
        case .held:
            play(.hold)
            feedback { $0.tap() }
        case .clearing(let clear):
            bannerID += 1
            banner = Banner(id: bannerID, rows: clear.rows.count, combo: clear.combo, points: clear.points, level: nil)
            bannerLeft = clear.isBigWave ? GameEngine.celebrationDuration + 0.3 : 1.1
            announce(clear)
        case .levelUp(let level):
            bannerID += 1
            banner = Banner(id: bannerID, rows: 0, combo: 0, points: 0, level: level)
            bannerLeft = 1.2
            play(.level)
        case .over:
            play(.over)
            feedback { $0.fail() }
            isNewRecord = engine.score.points > 0 && engine.score.points > record
            saveRecord()
            overDelay = 0.9
        case .blocked, .spawned, .locked, .collapsed:
            break
        }
    }

    private func felt(_ kind: PieceKind, _ strength: Double) {
        guard screen != .home else { return }
        play(.land(kind, strength))
        feedback { $0.land(strength) }
    }

    private func shattered(_ clear: RowClear) {
        guard screen != .home else { return }
        play(clear.isBigWave ? .wave : .splash(clear.rows.count))
        feedback { $0.shatter(rows: clear.rows.count) }
    }

    private func announce(_ clear: RowClear) {
        guard UIAccessibility.isVoiceOverRunning else { return }
        AccessibilityNotification.Announcement(String(localized: "\(clear.rows.count) rows cleared")).post()
    }

    /// Solo escribe lo que cambió, para no redibujar la interfaz en cada fotograma.
    private func publish() {
        if score != engine.score { score = engine.score }
        if hold != engine.hold { hold = engine.hold }
        if canHold != engine.canHold { canHold = engine.canHold }
        let column = engine.piece?.cells.map(\.column).min().map { $0 + 1 }
        if pieceColumn != column { pieceColumn = column }
        let height = (0..<Board.columns).map { engine.board.height(ofColumn: $0) }.max() ?? 0
        if stackHeight != height { stackHeight = height }
    }

    private func saveRecord() {
        guard screen == .playing, engine.score.points > record else { return }
        record = engine.score.points
        #if DEBUG || MEDICION
        // Una demostración no toca el récord guardado.
        guard demo == nil else { return }
        #endif
        Record.value = record
    }

    func play(_ sound: SoundBox.Sound) {
        if settings.sound { sounds.play(sound) }
    }

    private func feedback(_ action: (Haptics) -> Void) {
        if settings.haptics { action(haptics) }
    }

    #if DEBUG || MEDICION
    func autoplay(_ player: inout AutoPlayer, delta: Double) {
        guard acceptsInput else { return }
        player.play(&engine, for: delta)
    }

    /// Amontona piezas hasta terminar la partida.
    func pileUp() {
        guard acceptsInput, !engine.isOver, engine.phase == .falling else { return }
        engine.hardDrop()
    }
    #endif

    /// Resumen del tablero para VoiceOver.
    var boardSummary: String {
        guard let pieceColumn else { return String(localized: "Stack height \(stackHeight)") }
        return String(localized: "Piece at column \(pieceColumn). Stack height \(stackHeight)")
    }
}
