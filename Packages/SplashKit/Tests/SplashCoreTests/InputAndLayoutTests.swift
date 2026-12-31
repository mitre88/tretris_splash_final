import CoreGraphics
import Testing
@testable import SplashCore

@Suite("Gestos")
struct DragTests {
    @Test("Arrastrar mueve una columna por ancho de casilla, no por evento (fallo de la 1.0)")
    func oneColumnPerCell() {
        var tracker = DragTracker(cell: 30)
        var moves = 0
        for x in 0...95 { moves += tracker.changed(CGSize(width: Double(x), height: 2)).count }
        #expect(moves == 3)
        let trackerActions = tracker.changed(CGSize(width: 31, height: 2))
        #expect(trackerActions == [.move(columns: -1), .move(columns: -1)])
    }

    @Test("Un toque gira según el lado; un arrastre no gira")
    func tap() {
        let still = DragTracker(cell: 30)
        #expect(still.ended(translation: .zero, velocity: .zero, location: 0.8) == .turn(.clockwise))
        #expect(still.ended(translation: .zero, velocity: .zero, location: 0.2) == .turn(.counterclockwise))
        var dragged = DragTracker(cell: 30)
        _ = dragged.changed(CGSize(width: 40, height: 0))
        #expect(dragged.ended(translation: CGSize(width: 40, height: 0), velocity: .zero, location: 0.8) == nil)
    }

    @Test("Un gesto cancelado no contamina el siguiente")
    func cancelled() {
        var tracker = DragTracker(cell: 30)
        tracker.touch(from: CGPoint(x: 10, y: 10))
        #expect(!tracker.changed(CGSize(width: 95, height: 0)).isEmpty)
        // El sistema lo cancela: no llega el final. Empieza otro en otro punto.
        tracker.touch(from: CGPoint(x: 200, y: 80))
        #expect(tracker.ended(translation: .zero, velocity: .zero, location: 0.8) == .turn(.clockwise))
        let actions = tracker.changed(CGSize(width: 31, height: 0))
        #expect(actions == [.move(columns: 1)])
        // Seguir el mismo gesto no lo reinicia.
        tracker.touch(from: CGPoint(x: 200, y: 80))
        let more = tracker.changed(CGSize(width: 32, height: 0))
        #expect(more.isEmpty)
    }

    @Test("Hacia abajo baja; el golpe rápido suelta; hacia arriba guarda")
    func vertical() {
        var tracker = DragTracker(cell: 30)
        let trackerActions = tracker.changed(CGSize(width: 0, height: 65))
        #expect(trackerActions == [.stepDown, .stepDown])
        #expect(tracker.ended(translation: CGSize(width: 0, height: 65), velocity: CGSize(width: 0, height: 100), location: 0.5) == nil)
        #expect(tracker.ended(translation: CGSize(width: 0, height: 90), velocity: CGSize(width: 0, height: 1500), location: 0.5) == .hardDrop)
        var up = DragTracker(cell: 30)
        let upActions = up.changed(CGSize(width: 0, height: -60))
        #expect(upActions.isEmpty)
        #expect(up.ended(translation: CGSize(width: 0, height: -60), velocity: CGSize(width: 0, height: -900), location: 0.5) == .hold)
    }
}

@Suite("Disposición")
struct LayoutTests {
    struct Screen: CustomTestStringConvertible, Sendable {
        let testDescription: String
        let mode: StageLayout.Mode
        let layout: StageLayout

        init(_ name: String, _ width: CGFloat, _ height: CGFloat, _ mode: StageLayout.Mode, insets: StageInsets = StageInsets(), division: CGRect? = nil) {
            testDescription = name
            self.mode = mode
            layout = StageLayout(size: CGSize(width: width, height: height), insets: insets, division: division)
        }
    }

    static let screens = [
        Screen("iPhone SE", 375, 667, .tall, insets: StageInsets(top: 20)),
        Screen("iPhone 17 Pro Max", 440, 956, .tall, insets: StageInsets(top: 62, bottom: 34)),
        Screen("iPhone horizontal", 956, 440, .panels, insets: StageInsets(leading: 62, bottom: 21, trailing: 62)),
        Screen("Duo cerrado", 466, 678, .rail, insets: StageInsets(top: 0, bottom: 20, trailing: 84)),
        Screen("Duo cerrado horizontal", 678, 466, .panels, insets: StageInsets(leading: 84, bottom: 34)),
        Screen("Duo abierto", 951, 669, .panels, insets: StageInsets(top: 24, bottom: 20)),
        Screen("Duo como libro", 951, 669, .panels, insets: StageInsets(top: 24, bottom: 20), division: CGRect(x: 455, y: 0, width: 41, height: 669)),
        Screen("Duo portátil", 669, 951, .laptop, insets: StageInsets(top: 24, bottom: 20), division: CGRect(x: 0, y: 455, width: 669, height: 41)),
        Screen("iPad vertical", 1032, 1376, .rail, insets: StageInsets(top: 32, bottom: 20)),
        Screen("iPad horizontal", 1376, 1032, .panels, insets: StageInsets(top: 32, bottom: 20)),
        Screen("iPad en ventana angosta", 375, 1000, .tall, insets: StageInsets(top: 32, bottom: 20))
    ]

    @Test("Todo cabe, nada se encima y nada cruza el pliegue", arguments: screens)
    func fits(screen: Screen) {
        let layout = screen.layout
        #expect(layout.mode == screen.mode)
        let bounds = CGRect(origin: .zero, size: layout.size).insetBy(dx: -0.5, dy: -0.5)
        var frames: [(String, CGRect)] = [("tablero", layout.board), ("hold", layout.hold)]
        frames += layout.queue.enumerated().map { ("cola \($0.offset)", $0.element) }
        frames += layout.controls.map { ("\($0.key)", $0.value) }
        #expect(layout.queue.count == 5)
        #expect(layout.controls.count == GameControl.allCases.count)
        for (index, (name, frame)) in frames.enumerated() {
            #expect(frame.width > 0 && frame.height > 0, "\(name)")
            #expect(bounds.contains(frame), "\(name) sale de la pantalla: \(frame)")
            if let fold = layout.fold {
                let overlap = fold.insetBy(dx: fold.width == 0 ? -1 : 0, dy: 0).intersection(frame)
                #expect(overlap.isNull || overlap.width * overlap.height < 0.01, "\(name) cruza el pliegue")
            }
            for (other, rival) in frames.dropFirst(index + 1) {
                let overlap = frame.intersection(rival)
                #expect(overlap.isNull || overlap.width * overlap.height < 0.5, "\(name) se encima con \(other)")
            }
        }
        // El tablero con su brocal deja aire por todos lados, igual a izquierda que a derecha del conjunto.
        let framed = layout.board.insetBy(dx: -StageLayout.rim(layout.cell), dy: -StageLayout.rim(layout.cell))
        #expect(framed.minX >= 8 && framed.minY >= 4 && framed.maxY <= layout.size.height - 4, "\(framed)")
        if layout.mode == .panels { #expect(framed.minY >= 20 && layout.status.minY >= 20 && layout.controls[.pause]!.minY >= 20) }
        #expect(layout.status.maxX <= layout.controls[.pause]!.minX - 8)
        if layout.mode == .tall { #expect(abs(framed.minX - (layout.size.width - layout.hold.maxX)) < 1) }
        for frame in frames.dropFirst().map(\.1) { #expect(framed.intersection(frame).width <= 0.5 || framed.intersection(frame).isNull) }
        for (control, frame) in layout.controls { #expect(min(frame.width, frame.height) >= 44, "\(control)") }
        #expect(min(layout.hold.width, layout.hold.height) >= 40)
        #expect(layout.status.intersection(layout.board).isNull)
        #expect(layout.showcase.minX >= 0 && layout.showcase.maxX <= layout.size.width && layout.showcase.maxY < layout.menu.maxY)
        for zone in [layout.card, layout.menu] {
            #expect(bounds.contains(zone))
            if let fold = layout.fold { #expect(zone.intersection(fold).isNull || zone.intersection(fold).width * zone.intersection(fold).height < 0.01) }
        }
        #expect(abs(layout.board.height - layout.board.width * 2) < 0.01)
    }

    @Test("Al abrir el Duo el tablero crece")
    func duoGrows() throws {
        let closed = try #require(Self.screens.first { $0.testDescription == "Duo cerrado" }).layout
        let open = try #require(Self.screens.first { $0.testDescription == "Duo abierto" }).layout
        #expect(open.cell > closed.cell)
        let sideways = try #require(Self.screens.first { $0.testDescription == "Duo cerrado horizontal" }).layout
        #expect(sideways.cell > 17)
    }
}
