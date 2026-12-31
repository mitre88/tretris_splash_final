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
            } ?? CGRect(x: size.width / 2, y: 0, width: 0, height: size.height)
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
            card = safe.insetBy(dx: 16, dy: 12)
            menu = card
            let height = min(safe.height * 0.62, safe.width * 1.25)
            showcase = CGRect(x: safe.midX - height / 4, y: safe.minY + safe.height * 0.47 - height / 2, width: height / 2, height: height)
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
        let gap: CGFloat = 20
        let side: CGFloat = 20
        let statusHeight: CGFloat = 54
        let controlHeight = min(76, safe.height * 0.1)
        let railWidth = max(60, min(110, safe.width * 0.17))
        let room = safe.height - statusHeight - controlHeight - gap * 3
        let cell = Self.cell(width: safe.width - side * 2 - gap - railWidth, height: room)
        let group = cell * 10 + gap + railWidth
        let x = safe.midX - group / 2
        let top = safe.minY + statusHeight + gap + max(0, room - cell * 20) / 2

        board = CGRect(x: x, y: top, width: cell * 10, height: cell * 20)
        status = CGRect(x: x, y: safe.minY, width: group - 52, height: statusHeight)
        controls[.pause] = CGRect(x: x + group - 46, y: safe.minY + (statusHeight - 46) / 2, width: 46, height: 46)
        let rail = CGRect(x: board.maxX + gap, y: top, width: railWidth, height: board.height)
        stackSlots(in: rail, columns: 1, gap: 8)
        let bar = CGRect(x: 12, y: safe.maxY - controlHeight, width: safe.width - 24, height: controlHeight)
        placeRow([.left, .right, .down, .turn, .drop], in: bar, gap: 8)
    }

    private mutating func layOutRail(_ safe: CGRect) {
        let margin: CGFloat = max(16, safe.width * 0.025)
        let area = safe.insetBy(dx: margin, dy: min(margin, 14))
        let minimumRail: CGFloat = max(120, min(280, safe.width * 0.32))
        let cell = Self.cell(width: area.width - margin - minimumRail, height: area.height)
        let railWidth = min(max(minimumRail, area.width - margin - cell * 10), minimumRail * 1.15)
        let group = cell * 10 + margin + railWidth
        let x = area.midX - group / 2
        let top = area.midY - cell * 10
        board = CGRect(x: x, y: top, width: cell * 10, height: cell * 20)

        let rail = CGRect(x: board.maxX + margin, y: top, width: railWidth, height: board.height)
        let gap: CGFloat = 8
        let button = min(96, (railWidth - gap) / 2)
        let controlsHeight = button * 3 + gap * 2
        let statusHeight = min(150, max(96, rail.height * 0.17))
        controls[.pause] = CGRect(x: rail.maxX - 44, y: rail.minY, width: 44, height: 44)
        status = CGRect(x: rail.minX, y: rail.minY, width: railWidth, height: statusHeight)
        let slots = CGRect(
            x: rail.minX, y: status.maxY + gap, width: railWidth,
            height: rail.height - statusHeight - controlsHeight - gap * 3
        )
        stackSlots(in: slots, columns: 2, gap: gap)
        let base = rail.maxY - controlsHeight
        let left = rail.midX - gap / 2 - button
        let right = rail.midX + gap / 2
        // El pulgar derecho llega primero a girar y soltar.
        controls[.left] = CGRect(x: left, y: base, width: button, height: button)
        controls[.right] = CGRect(x: right, y: base, width: button, height: button)
        controls[.down] = CGRect(x: left, y: base + button + gap, width: button, height: button)
        controls[.turn] = CGRect(x: right, y: base + button + gap, width: button, height: button)
        controls[.drop] = CGRect(x: left, y: base + (button + gap) * 2, width: button * 2 + gap, height: button)
    }

    private mutating func layOutPanels(_ safe: CGRect, _ line: CGRect) {
        let margin: CGFloat = 16
        let clearance: CGFloat = 8
        let left = CGRect(x: safe.minX, y: safe.minY, width: line.minX - clearance - safe.minX, height: safe.height)
            .insetBy(dx: margin, dy: 13)
        let right = CGRect(x: line.maxX + clearance, y: safe.minY, width: safe.maxX - line.maxX - clearance, height: safe.height)
            .insetBy(dx: margin, dy: 13)

        let button = min(96, max(56, min(safe.height * 0.125, left.width * 0.2)))
        let cell = Self.cell(width: left.width - button - margin, height: left.height)
        board = CGRect(x: left.maxX - cell * 10, y: left.midY - cell * 10, width: cell * 10, height: cell * 20)
        // Lo que sobra a la izquierda se reparte, sin acercar el tablero al pliegue.
        let spare = max(0, left.width - button - margin - cell * 10)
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
            .insetBy(dx: margin, dy: 4)
        let bottom = CGRect(x: safe.minX, y: division.maxY + 8, width: safe.width, height: safe.maxY - division.maxY - 8)
            .insetBy(dx: margin, dy: 8)
        let cell = Self.cell(width: top.width * 0.5, height: top.height)
        board = CGRect(x: top.midX - cell * 5, y: top.midY - cell * 10, width: cell * 10, height: cell * 20)

        let sideWidth = (top.width - board.width) / 2 - margin
        let holdSide = min(sideWidth * 0.75, 110)
        hold = CGRect(x: board.minX - margin - holdSide, y: board.minY, width: holdSide, height: holdSide)
        let slotHeight = min(76, (board.height - 32) / 5)
        let slotWidth = min(sideWidth, 110)
        queue = (0..<GameEngine.queueLength).map {
            CGRect(x: board.maxX + margin, y: board.minY + CGFloat($0) * (slotHeight + 8), width: slotWidth, height: slotHeight)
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
        max(8, min(width / CGFloat(Board.columns), height / CGFloat(Board.visibleRows)))
    }

    /// HOLD primero y la cola después, repartidos en columnas.
    private mutating func stackSlots(in area: CGRect, columns: Int, gap: CGFloat) {
        let count = GameEngine.queueLength + 1
        let rows = (count + columns - 1) / columns
        let width = (area.width - gap * CGFloat(columns - 1)) / CGFloat(columns)
        let height = min(width * 1.15, (area.height - gap * CGFloat(rows - 1)) / CGFloat(rows))
        let spread = rows > 1 ? min(gap * 2, (area.height - height * CGFloat(rows)) / CGFloat(rows - 1)) : 0
        let frames = (0..<count).map { index in
            CGRect(
                x: area.minX + CGFloat(index % columns) * (width + gap),
                y: area.minY + CGFloat(index / columns) * (height + spread),
                width: width, height: height
            )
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
