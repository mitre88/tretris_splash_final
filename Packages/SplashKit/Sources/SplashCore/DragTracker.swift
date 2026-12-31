import CoreGraphics

/// Traduce un gesto sobre el tablero en jugadas: una columna por cada ancho de casilla recorrido.
public struct DragTracker: Sendable {
    public enum Action: Equatable, Sendable {
        case move(columns: Int)
        case stepDown
        case turn(Turn)
        case hardDrop
        case hold
    }

    private enum Axis { case horizontal, vertical }

    private let cell: CGFloat
    private var start: CGPoint?
    private var axis: Axis?
    private var columns = 0
    private var rows = 0

    public init(cell: CGFloat) { self.cell = max(cell, 1) }

    /// Cada gesto se reconoce por dónde empezó. Si el sistema canceló el anterior sin avisar, se olvida.
    public mutating func touch(from point: CGPoint) {
        guard point != start else { return }
        self = DragTracker(cell: cell)
        start = point
    }

    private var slop: CGFloat { min(12, cell * 0.45) }

    public mutating func changed(_ translation: CGSize) -> [Action] {
        if axis == nil {
            guard max(abs(translation.width), abs(translation.height)) >= slop else { return [] }
            axis = abs(translation.width) >= abs(translation.height) ? .horizontal : .vertical
        }
        if axis == .horizontal {
            let target = Int((translation.width / cell).rounded(.towardZero))
            guard target != columns else { return [] }
            defer { columns = target }
            let step = target > columns ? 1 : -1
            return Array(repeating: .move(columns: step), count: abs(target - columns))
        }
        let target = max(0, Int((translation.height / cell).rounded(.towardZero)))
        guard target > rows else { return [] }
        defer { rows = target }
        return Array(repeating: .stepDown, count: target - rows)
    }

    /// `location` va de 0 (borde izquierdo del tablero) a 1 (derecho). `velocity` en puntos por segundo.
    public func ended(translation: CGSize, velocity: CGSize, location: CGFloat) -> Action? {
        guard let axis else { return .turn(location < 0.5 ? .counterclockwise : .clockwise) }
        guard axis == .vertical, abs(velocity.height) > abs(velocity.width) else { return nil }
        if velocity.height > 700 { return .hardDrop }
        if velocity.height < -500, translation.height < -cell { return .hold }
        return nil
    }
}
