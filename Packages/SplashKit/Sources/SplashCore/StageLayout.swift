import CoreGraphics

public enum GameControl: CaseIterable, Sendable {
    case left, right, down, turn, drop, pause
}

public struct StageInsets: Equatable, Sendable {
    public var top, leading, bottom, trailing: CGFloat

    public init(top: CGFloat = 0, leading: CGFloat = 0, bottom: CGFloat = 0, trailing: CGFloat = 0) {
        self.top = top
        self.leading = leading
        self.bottom = bottom
        self.trailing = trailing
    }
}

/// Marcos de todo lo que hay en pantalla durante la partida, calculados solo con el espacio disponible.
/// Los usan la escena 3D y la interfaz, así que siempre coinciden.
public struct StageLayout: Equatable, Sendable {
    public enum Mode: Equatable, Sendable {
        /// Teléfono alto: tablero, carril lateral y controles debajo.
        case tall
        /// Pantalla de proporción baja (Duo cerrado, iPad vertical): el carril lleva también los controles.
        case rail
        /// Pantalla más ancha que alta (Duo abierto, iPad horizontal): un panel por lado.
        case panels
        /// Duo a medio plegar sobre la mesa: tablero arriba y controles abajo.
        case laptop
    }

    public var mode: Mode
    public var size: CGSize
    public var board: CGRect
    public var hold: CGRect
    public var queue: [CGRect]
    public var status: CGRect
    public var controls: [GameControl: CGRect]
    /// Franja que nada importante debe cruzar.
    public var fold: CGRect?

    /// Zona libre de pliegue para los avisos de pausa y fin.
    public private(set) var card: CGRect = .zero
    /// Portada: marco del tablero de exhibición y zona del título y los botones.
    public private(set) var showcase: CGRect = .zero
    public private(set) var menu: CGRect = .zero

    public var cell: CGFloat { board.width / CGFloat(Board.columns) }

    /// - Parameters:
    ///   - division: pliegue activo, cuando el teléfono está a medio abrir.
    ///   - crease: posición del pliegue aunque esté totalmente abierto.
    public init(size: CGSize, insets: StageInsets, division: CGRect? = nil, crease: CGRect? = nil) {
        let safe = CGRect(
            x: insets.leading,
            y: insets.top,
            width: max(1, size.width - insets.leading - insets.trailing),
            height: max(1, size.height - insets.top - insets.bottom)
        )
        self.size = size
        board = .zero
        hold = .zero
        queue = []
        status = .zero
        controls = [:]
        mode = .tall

        if let division, division.width > division.height, division.minY > 0, division.maxY < size.height {
            mode = .laptop
            fold = division
            layOutLaptop(safe, division)
        } else if size.width > size.height * 1.05 {
            mode = .panels
            let line = [division, crease].compactMap { $0 }.first {
                $0.height > $0.width && $0.minX > size.width * 0.3 && $0.maxX < size.width * 0.7
            } ?? CGRect(x: Self.split(safe, size), y: 0, width: 0, height: size.height)
            fold = line
            layOutPanels(safe, line)
        } else if size.height < size.width * 1.65 {
            mode = .rail
            layOutRail(safe)
        } else {
            layOutTall(safe)
        }
        layOutScreens(safe)
    }

    private mutating func layOutScreens(_ safe: CGRect) {
        switch mode {
        case .tall, .rail:
            let zone = Self.roomy(safe, in: size)
            card = zone.insetBy(dx: 16, dy: 12)
            menu = card
            // Plano cercano: se ve la pila completa y la parte alta se pierde detrás del título.
            let bottom = zone.maxY - 225
            let width = min(zone.width * 0.76, (bottom - safe.minY) * 0.78)
            showcase = CGRect(x: zone.midX - width / 2, y: bottom - width * 2, width: width, height: width * 2)
        case .panels:
            let start = (fold?.maxX ?? size.width / 2) + 8
            card = CGRect(x: start, y: safe.minY, width: safe.maxX - start, height: safe.height).insetBy(dx: 12, dy: 12)
            menu = card
            let width = (fold?.minX ?? size.width / 2) - safe.minX
            let height = min(safe.height * 0.86, width * 1.5)
            showcase = CGRect(x: safe.minX + width / 2 - height / 4, y: safe.midY - height / 2, width: height / 2, height: height)
        case .laptop:
            let start = (fold?.maxY ?? size.height / 2) + 8
            card = CGRect(x: safe.minX, y: start, width: safe.width, height: safe.maxY - start).insetBy(dx: 16, dy: 8)
            menu = card
            let height = ((fold?.minY ?? size.height / 2) - safe.minY) * 0.94
            showcase = CGRect(x: safe.midX - height / 4, y: safe.minY + 4, width: height / 2, height: height)
        }
    }

    // MARK: Modos

    private mutating func layOutTall(_ safe: CGRect) {
        let gap: CGFloat = 10
        let side: CGFloat = 12
        let statusHeight: CGFloat = 54
        let controlHeight = min(76, safe.height * 0.1)
        let railWidth = max(60, min(110, safe.width * 0.17))
        let room = safe.height - statusHeight - controlHeight - gap * 2
        let cell = Self.cell(width: safe.width - side * 2 - gap - railWidth, height: room)
        let rim = Self.rim(cell)
        let group = cell * 10 + rim * 2 + gap + railWidth
        let x = safe.midX - group / 2 + rim
        let top = safe.minY + statusHeight + gap + rim + max(0, room - rim * 2 - cell * 20) / 2

        board = CGRect(x: x, y: top, width: cell * 10, height: cell * 20)
        let edge = x - rim + group
        status = CGRect(x: x - rim + 4, y: safe.minY, width: group - 60, height: statusHeight)
        controls[.pause] = CGRect(x: edge - 46, y: safe.minY + (statusHeight - 46) / 2, width: 46, height: 46)
        let rail = CGRect(x: board.maxX + rim + gap, y: top, width: railWidth, height: board.height)
        stackSlots(in: rail, gap: 8)
        let bar = CGRect(x: 12, y: safe.maxY - controlHeight, width: safe.width - 24, height: controlHeight)
        placeRow([.left, .right, .down, .turn, .drop], in: bar, gap: 8)
    }

    /// En el Duo cerrado la cámara y el estado ocupan una columna a la derecha. Debajo de la cámara esa
    /// columna queda libre durante la partida y ahí caben la cola y los botones.
    private static func roomy(_ safe: CGRect, in size: CGSize) -> CGRect {
        guard size.width - safe.maxX > 40 else { return safe }
        let top = max(safe.minY, 78)
        return CGRect(x: safe.minX, y: top, width: size.width - safe.minX - 4, height: safe.maxY - top)
    }

    private mutating func layOutRail(_ safe: CGRect) {
        let margin: CGFloat = max(10, safe.width * 0.02)
        let area = safe.insetBy(dx: margin, dy: 6)
        let below = Self.roomy(safe, in: size)
        let right = max(area.maxX, below.maxX - 10)
        let width = right - area.minX
        let minimumRail: CGFloat = max(120, min(280, width * 0.31))
        let cell = Self.cell(width: width - margin - minimumRail, height: area.height)
        let rim = Self.rim(cell)
        let railWidth = min(max(minimumRail, width - margin - rim * 2 - cell * 10), minimumRail * 1.15)
        let group = cell * 10 + rim * 2 + margin + railWidth
        let x = area.minX + (width - group) / 2 + rim
        let top = area.midY - cell * 10
        board = CGRect(x: x, y: top, width: cell * 10, height: cell * 20)

        let railTop = below == safe ? top : max(top, below.minY)
        let rail = CGRect(x: board.maxX + rim + margin, y: railTop, width: railWidth, height: board.maxY - railTop)
        let gap: CGFloat = 8
        let button = min(96, (railWidth - gap) / 2, rail.height * 0.135)
        let controlsHeight = button * 3 + gap * 2
        let statusHeight = min(150, max(78, rail.height * 0.13))
        controls[.pause] = CGRect(x: rail.maxX - 44, y: rail.minY, width: 44, height: 44)
        status = CGRect(x: rail.minX, y: rail.minY, width: railWidth - 44 - 12, height: statusHeight)
        pairedSlots(
            in: CGRect(
                x: rail.minX, y: status.maxY + gap, width: railWidth,
                height: rail.height - statusHeight - controlsHeight - gap * 3
            ),
            gap: gap
        )
        let base = rail.maxY - controlsHeight
        let column = (railWidth - gap) / 2
        // El pulgar derecho llega primero a girar y soltar.
        controls[.left] = CGRect(x: rail.minX, y: base, width: column, height: button)
        controls[.right] = CGRect(x: rail.minX + column + gap, y: base, width: column, height: button)
        controls[.down] = CGRect(x: rail.minX, y: base + button + gap, width: column, height: button)
        controls[.turn] = CGRect(x: rail.minX + column + gap, y: base + button + gap, width: column, height: button)
        controls[.drop] = CGRect(x: rail.minX, y: base + (button + gap) * 2, width: railWidth, height: button)
    }

    /// HOLD y la siguiente arriba, más altas; las otras cuatro debajo, de dos en dos.
    private mutating func pairedSlots(in area: CGRect, gap: CGFloat) {
        let width = (area.width - gap) / 2
        let small = min(width * 0.86, (area.height - gap * 2) * 0.29)
        let tall = min(width * 1.1, area.height - gap * 2 - small * 2)
        let top = area.minY + max(0, area.height - tall - small * 2 - gap * 2) / 2
        func frame(_ column: Int, _ y: CGFloat, _ height: CGFloat) -> CGRect {
            CGRect(x: area.minX + CGFloat(column) * (width + gap), y: y, width: width, height: height)
        }
        hold = frame(0, top, tall)
        let second = top + tall + gap, third = second + small + gap
        queue = [frame(1, top, tall), frame(0, second, small), frame(1, second, small), frame(0, third, small), frame(1, third, small)]
    }

    /// Sin pliegue, la división cede lo que el tablero necesite para usar todo el alto.
    private static func split(_ safe: CGRect, _ size: CGSize) -> CGFloat {
        let safe = lowered(safe)
        let board = cell(width: .infinity, height: safe.height - 12) * (CGFloat(Board.columns) + 0.84) + 8
        let needed = safe.minX + board + panelButton(safe) + 56
        return min(max(size.width / 2, needed), size.width * 0.62)
    }

    private static func lowered(_ safe: CGRect) -> CGRect {
        let top = max(safe.minY, 18)
        return CGRect(x: safe.minX, y: top, width: safe.width, height: safe.maxY - top)
    }

    private static func panelButton(_ safe: CGRect) -> CGFloat { min(96, max(56, safe.height * 0.125)) }

    private mutating func layOutPanels(_ safe: CGRect, _ line: CGRect) {
        let margin: CGFloat = 16
        let clearance: CGFloat = 8
        // Aire arriba aunque la pantalla no reserve margen.
        let safe = Self.lowered(safe)
        let left = CGRect(x: safe.minX, y: safe.minY, width: line.minX - clearance - safe.minX, height: safe.height)
            .insetBy(dx: margin, dy: 6)
        let right = CGRect(x: line.maxX + clearance, y: safe.minY, width: safe.maxX - line.maxX - clearance, height: safe.height)
            .insetBy(dx: margin, dy: 6)

        let button = Self.panelButton(safe)
        let cell = Self.cell(width: left.width - button - margin, height: left.height)
        let rim = Self.rim(cell)
        board = CGRect(x: left.maxX - rim - cell * 10, y: left.midY - cell * 10, width: cell * 10, height: cell * 20)
        // Lo que sobra a la izquierda se reparte, sin acercar el tablero al pliegue.
        let spare = max(0, left.width - button - margin - rim * 2 - cell * 10)
        board.origin.x -= spare / 3

        let gap: CGFloat = 12
        let thumb = left.maxY - button
        controls[.left] = CGRect(x: left.minX, y: thumb - (button + gap) * 1.0, width: button, height: button)
        controls[.right] = CGRect(x: left.minX, y: thumb, width: button, height: button)
        controls[.turn] = CGRect(x: right.maxX - button * 1.25, y: thumb - button - gap, width: button * 1.25, height: button)
        controls[.drop] = CGRect(x: right.maxX - button * 1.25, y: thumb, width: button * 1.25, height: button)
        controls[.down] = CGRect(x: right.maxX - button * 2.25 - gap, y: thumb, width: button, height: button)
        controls[.pause] = CGRect(x: right.maxX - 48, y: right.minY, width: 48, height: 48)

        let statusHeight = min(150, max(72, right.height * 0.2))
        status = CGRect(x: right.minX, y: right.minY, width: right.width - 60, height: statusHeight)
        let slots = CGRect(
            x: right.minX, y: status.maxY + gap, width: right.width,
            height: controls[.turn]!.minY - status.maxY - gap * 2
        )
        wideSlots(in: slots, gap: gap)
    }

    private mutating func layOutLaptop(_ safe: CGRect, _ division: CGRect) {
        let margin: CGFloat = 12
        let top = CGRect(x: safe.minX, y: safe.minY, width: safe.width, height: division.minY - 8 - safe.minY)
            .insetBy(dx: margin, dy: 6)
        let bottom = CGRect(x: safe.minX, y: division.maxY + 8, width: safe.width, height: safe.maxY - division.maxY - 8)
            .insetBy(dx: margin, dy: 8)
        let cell = Self.cell(width: top.width * 0.5, height: top.height)
        board = CGRect(x: top.midX - cell * 5, y: top.midY - cell * 10, width: cell * 10, height: cell * 20)

        let sideWidth = (top.width - board.width) / 2 - margin - Self.rim(cell)
        let holdSide = min(sideWidth * 0.75, 110)
        hold = CGRect(x: board.minX - margin - Self.rim(cell) - holdSide, y: board.minY, width: holdSide, height: holdSide)
        let slotHeight = min(76, (board.height - 32) / 5)
        let slotWidth = min(sideWidth, 110)
        queue = (0..<GameEngine.queueLength).map {
            CGRect(x: board.maxX + margin + Self.rim(cell), y: board.minY + CGFloat($0) * (slotHeight + 8), width: slotWidth, height: slotHeight)
        }

        let gap: CGFloat = 14
        let statusHeight = min(110, bottom.height * 0.28)
        status = CGRect(x: bottom.minX, y: bottom.minY, width: bottom.width - 60, height: statusHeight)
        controls[.pause] = CGRect(x: bottom.maxX - 48, y: bottom.minY, width: 48, height: 48)
        let button = min(124, (bottom.width - gap * 5) / 5, bottom.height - statusHeight - gap)
        let y = status.maxY + gap + max(0, bottom.maxY - status.maxY - gap - button) / 2
        controls[.left] = CGRect(x: bottom.minX, y: y, width: button, height: button)
        controls[.right] = CGRect(x: bottom.minX + button + gap, y: y, width: button, height: button)
        controls[.down] = CGRect(x: bottom.midX - button / 2, y: y, width: button, height: button)
        controls[.turn] = CGRect(x: bottom.maxX - button * 2 - gap, y: y, width: button, height: button)
        controls[.drop] = CGRect(x: bottom.maxX - button, y: y, width: button, height: button)
    }

    // MARK: Piezas comunes

    private static func cell(width: CGFloat, height: CGFloat) -> CGFloat {
        // El brocal ocupa sitio por los cuatro lados.
        max(8, min((width - 8) / (CGFloat(Board.columns) + 0.84), (height - 8) / (CGFloat(Board.visibleRows) + 0.84)))
    }

    /// Ancho del brocal en pantalla, con el poco que la perspectiva lo agranda.
    static func rim(_ cell: CGFloat) -> CGFloat { cell * 0.42 + 4 }

    /// HOLD primero y la cola después, en una columna.
    private mutating func stackSlots(in area: CGRect, gap: CGFloat) {
        let count = GameEngine.queueLength + 1
        let height = min(area.width * 1.15, (area.height - gap * CGFloat(count - 1)) / CGFloat(count))
        let spread = min(gap * 2, (area.height - height * CGFloat(count)) / CGFloat(count - 1))
        let frames = (0..<count).map {
            CGRect(x: area.minX, y: area.minY + CGFloat($0) * (height + spread), width: area.width, height: height)
        }
        hold = frames[0]
        queue = Array(frames.dropFirst())
    }

    /// HOLD y la siguiente grandes; las otras cuatro, en una fila debajo.
    private mutating func wideSlots(in area: CGRect, gap: CGFloat) {
        if area.height < 150 {
            let count = CGFloat(GameEngine.queueLength + 1)
            let width = (area.width - gap * (count - 1)) / count
            let height = min(area.height, width * 1.1)
            let frames = (0...GameEngine.queueLength).map {
                CGRect(x: area.minX + CGFloat($0) * (width + gap), y: area.midY - height / 2, width: width, height: height)
            }
            hold = frames[0]
            queue = Array(frames.dropFirst())
            return
        }
        let small = min((area.width - gap * 3) / 4, (area.height - gap) * 0.42)
        let big = min((area.width - gap) / 2, area.height - gap - small)
        let bigHeight = min(big, 190)
        let bigWidth = (area.width - gap) / 2
        let top = area.minY + max(0, area.height - bigHeight - gap - small) / 2
        hold = CGRect(x: area.minX, y: top, width: bigWidth, height: bigHeight)
        let smallWidth = (area.width - gap * 3) / 4
        queue = [CGRect(x: area.minX + bigWidth + gap, y: top, width: bigWidth, height: bigHeight)]
            + (0..<4).map {
                CGRect(x: area.minX + CGFloat($0) * (smallWidth + gap), y: top + bigHeight + gap, width: smallWidth, height: small)
            }
    }

    private mutating func placeRow(_ row: [GameControl], in area: CGRect, gap: CGFloat) {
        let width = (area.width - gap * CGFloat(row.count - 1)) / CGFloat(row.count)
        for (index, control) in row.enumerated() {
            controls[control] = CGRect(x: area.minX + CGFloat(index) * (width + gap), y: area.minY, width: width, height: area.height)
        }
    }
}
