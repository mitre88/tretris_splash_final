import SplashCore
import SwiftUI

/// Todo lo que rodea al tablero. Las piezas, incluidas las que esperan, las dibuja la escena.
struct GameView: View {
    let layout: StageLayout
    @Environment(GameSession.self) private var session
    @FocusState private var hasKeyboard: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            BoardTouchArea(cell: layout.cell).placed(in: layout.board)
            StatusView(isCompact: layout.mode == .tall, isNarrow: layout.status.width < 150).placed(in: layout.status)
            HoldSlot().placed(in: layout.hold)
            ForEach(Array(layout.queue.enumerated()), id: \.offset) { index, frame in
                if index == 0 { SlotCaption(text: "Next").placed(in: frame) }
            }
            .accessibilityHidden(true)
            ForEach(GameControl.allCases, id: \.self) { control in
                if let frame = layout.controls[control] { ControlButton(control: control).placed(in: frame) }
            }
            BannerView().placed(in: layout.board).allowsHitTesting(false)
            CountdownView().placed(in: layout.board).allowsHitTesting(false)
        }
        .animation(.smooth(duration: 0.4), value: layout)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .focusable()
        .focusEffectDisabled()
        .focused($hasKeyboard)
        .onAppear { hasKeyboard = true }
        .onKeyPress(phases: [.down, .repeat], action: key)
    }

    private func key(_ press: KeyPress) -> KeyPress.Result {
        switch press.key {
        case .leftArrow: session.perform(.move(columns: -1))
        case .rightArrow: session.perform(.move(columns: 1))
        case .downArrow: session.perform(.stepDown)
        case .upArrow, "x": session.perform(.turn(.clockwise))
        case "z": session.perform(.turn(.counterclockwise))
        case .space where press.phase == .down: session.perform(.hardDrop)
        case "c": session.perform(.hold)
        case .escape, "p": session.isPaused ? session.resume() : session.pause()
        default: return .ignored
        }
        return .handled
    }
}

/// Solo el tablero recibe gestos: los botones quedan fuera de esta zona.
private struct BoardTouchArea: View {
    let cell: CGFloat
    @Environment(GameSession.self) private var session
    @State private var tracker: DragTracker?

    var body: some View {
        GeometryReader { proxy in
            Color.clear
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            var current = tracker ?? DragTracker(cell: cell)
                            current.touch(from: value.startLocation)
                            for action in current.changed(value.translation) { session.perform(action) }
                            tracker = current
                        }
                        .onEnded { value in
                            var current = tracker ?? DragTracker(cell: cell)
                            current.touch(from: value.startLocation)
                            tracker = nil
                            if let action = current.ended(
                                translation: value.translation, velocity: value.velocity, location: value.startLocation.x / max(proxy.size.width, 1)
                            ) { session.perform(action) }
                        }
                )
        }
        .accessibilityElement()
        .accessibilityLabel("Board")
        .accessibilityValue(session.boardSummary)
        .accessibilityIdentifier("board")
        .accessibilityAdjustableAction { direction in
            session.perform(.move(columns: direction == .increment ? 1 : -1))
        }
        .accessibilityAction(named: "Rotate") { session.perform(.turn(.clockwise)) }
        .accessibilityAction(named: "Drop") { session.perform(.hardDrop) }
        .accessibilityAction(named: "Hold") { session.perform(.hold) }
    }
}

private struct ControlButton: View {
    let control: GameControl
    @Environment(GameSession.self) private var session
    @State private var wasPressed = false

    var body: some View {
        Button {
            // Con el dedo ya se jugó al apretar. Esto atiende a VoiceOver y al Control por botón.
            if wasPressed { wasPressed = false } else { session.press(control); session.release(control) }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: control == .pause ? 19 : 27, weight: .heavy))
        }
        .buttonStyle(TileStyle(isProminent: control == .drop) { pressed in
            if pressed {
                wasPressed = true
                session.press(control)
            } else {
                session.release(control)
            }
        })
        .accessibilityLabel(label)
        .accessibilityIdentifier("control-\(control)")
    }

    private var symbol: String {
        switch control {
        case .left: "arrow.left"
        case .right: "arrow.right"
        case .down: "arrow.down"
        case .turn: "arrow.clockwise"
        case .drop: "arrow.down.to.line"
        case .pause: "pause.fill"
        }
    }

    private var label: LocalizedStringKey {
        switch control {
        case .left: "Left"
        case .right: "Right"
        case .down: "Down"
        case .turn: "Rotate"
        case .drop: "Drop"
        case .pause: "Pause"
        }
    }
}

private struct HoldSlot: View {
    @Environment(GameSession.self) private var session

    var body: some View {
        Button { session.perform(.hold) } label: {
            SlotCaption(text: "Hold").contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Hold")
        .accessibilityValue(session.hold == nil ? Text("Empty") : Text("Occupied"))
        .accessibilityIdentifier("hold")
    }
}

private struct SlotCaption: View {
    let text: LocalizedStringKey

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .heavy, design: .rounded))
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.92)
            .padding(.horizontal, 4)
            .padding(.bottom, 7)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}

private struct StatusView: View {
    let isCompact: Bool
    let isNarrow: Bool
    @Environment(GameSession.self) private var session
    @ScaledMetric(relativeTo: .subheadline) private var scaledNote = 15
    private var noteSize: CGFloat { max(13, scaledNote) }

    var body: some View {
        VStack(alignment: .leading, spacing: isCompact ? 0 : 4) {
            Text(session.score.points, format: .number)
                .font(.system(isCompact ? .title : .largeTitle, design: .rounded, weight: .black))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText(value: Double(session.score.points)))
                .animation(.snappy, value: session.score.points)
                .accessibilityLabel("Score")
                .accessibilityValue(Text(session.score.points, format: .number))
                .accessibilityIdentifier("score")
            // Los avisos cortos van aquí, fuera del tablero.
            ZStack(alignment: .leading) {
                if let banner = session.banner, banner.rows < 4 {
                    notice(banner).foregroundStyle(Palette.brass).id(banner.id).transition(.push(from: .bottom).combined(with: .opacity))
                } else {
                    let line = isNarrow ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: 10))
                    line {
                        Text("Level \(session.score.level)")
                        Text("\(session.score.rows) rows")
                    }
                    .foregroundStyle(Palette.foam)
                    .transition(.opacity)
                }
            }
            .font(.system(size: noteSize, weight: .bold, design: .rounded))
            .lineLimit(isNarrow ? 2 : 1)
            // Nunca por debajo de 11 puntos.
            .minimumScaleFactor(11 / noteSize)
            .animation(.snappy(duration: 0.25), value: session.banner)
            if !isCompact, !isNarrow, session.record > 0 {
                Text("Best \(session.record.formatted())")
                    .font(.system(size: noteSize, weight: .bold, design: .rounded))
                    .minimumScaleFactor(11 / noteSize)
                    .foregroundStyle(Palette.brass)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isCompact ? .leading : .topLeading)
    }

    private func notice(_ banner: GameSession.Banner) -> Text {
        if let level = banner.level { return Text("Level \(level)!") }
        let points = banner.points.formatted()
        if banner.combo > 1 { return Text("Combo ×\(banner.combo) +\(points)") }
        switch banner.rows {
        case 1: return Text("Splash! +\(points)")
        case 2: return Text("Double! +\(points)")
        default: return Text("Triple! +\(points)")
        }
    }
}

/// Solo las cuatro filas ocupan el tablero, y mientras tanto la siguiente pieza espera.
private struct BannerView: View {
    @Environment(GameSession.self) private var session

    var body: some View {
        ZStack {
            if let banner = session.banner, banner.rows >= 4 {
                VStack(spacing: 2) {
                    Text("Tidal wave!")
                        .font(.system(size: 44, weight: .black, design: .rounded))
                        .foregroundStyle(Palette.brass)
                    if banner.combo > 1 { Text("Combo ×\(banner.combo)") }
                    Text(verbatim: "+\(banner.points.formatted())").monospacedDigit()
                }
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(Palette.ink.opacity(0.82), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                .padding(8)
                .id(banner.id)
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.bouncy(duration: 0.3), value: session.banner)
        .accessibilityHidden(true)
    }
}

private struct CountdownView: View {
    @Environment(GameSession.self) private var session

    var body: some View {
        ZStack {
            if let number = session.countdown {
                Text(number, format: .number)
                    .font(.system(size: 96, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 150, height: 150)
                    .background(Palette.ink.opacity(0.85), in: Circle())
                    .id(number)
                    .transition(.scale(scale: 1.4).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.snappy(duration: 0.2), value: session.countdown)
        .accessibilityHidden(session.countdown == nil)
        .accessibilityIdentifier("countdown")
    }
}
