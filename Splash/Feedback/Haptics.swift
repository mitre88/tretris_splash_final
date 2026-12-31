import UIKit

@MainActor
final class Haptics {
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let selection = UISelectionFeedbackGenerator()
    private let notice = UINotificationFeedbackGenerator()

    func select() { selection.selectionChanged() }
    func tap() { light.impactOccurred(intensity: 0.7) }
    /// La fuerza sigue a la altura de la caída.
    func land(_ strength: Double) {
        if strength > 0.55 { heavy.impactOccurred(intensity: strength) } else { rigid.impactOccurred(intensity: 0.35 + strength * 0.6) }
    }
    func shatter(rows: Int) {
        if rows >= 4 { notice.notificationOccurred(.success) }
        heavy.impactOccurred(intensity: min(1, 0.55 + Double(rows) * 0.12))
    }
    func fail() { notice.notificationOccurred(.error) }
}
