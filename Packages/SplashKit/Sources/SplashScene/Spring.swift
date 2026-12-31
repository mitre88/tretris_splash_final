import Foundation

/// Resorte amortiguado. Todo lo que se mueve en la escena usa este, no animaciones con tiempo fijo,
/// así que un cambio a mitad de camino no produce saltos.
struct Spring {
    var value: Float
    var target: Float
    var velocity: Float = 0
    var stiffness: Float
    /// 1 llega sin rebote; menos de 1 rebota.
    var damping: Float

    init(_ value: Float = 0, stiffness: Float = 200, damping: Float = 1) {
        self.value = value
        target = value
        self.stiffness = stiffness
        self.damping = damping
    }

    var isResting: Bool { abs(value - target) < 0.0004 && abs(velocity) < 0.004 }

    /// Solución exacta del oscilador: estable con cualquier paso de tiempo.
    mutating func advance(_ dt: Float) {
        guard !isResting else {
            value = target
            velocity = 0
            return
        }
        let w = sqrt(stiffness)
        let x = value - target
        if damping >= 1 {
            let c = velocity + w * x
            let e = exp(-w * dt)
            value = target + (x + c * dt) * e
            velocity = (velocity - w * c * dt) * e
        } else {
            let wd = w * sqrt(1 - damping * damping)
            let e = exp(-damping * w * dt)
            let b = (velocity + damping * w * x) / wd
            let c = cos(wd * dt), s = sin(wd * dt)
            value = target + e * (x * c + b * s)
            velocity = e * (velocity * c - (x * wd + damping * w * b) * s)
        }
    }

    mutating func snap(to newValue: Float) {
        value = newValue
        target = newValue
        velocity = 0
    }
}
