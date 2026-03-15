/*
 HapticsManager.swift
 Gestor centralizado de retroalimentacion haptica.
 Patron singleton para acceso global uniforme en toda la app.
*/

import UIKit

// MARK: - HapticsManager

/// Gestor singleton de hapticos para TetrisSplash.
/// Centraliza todos los efectos de retroalimentacion tactil del juego.
@MainActor
final class HapticsManager {

    // MARK: - Singleton

    static let shared = HapticsManager()
    private init() {}

    // MARK: - Generadores

    /// Genera un impacto fisico (colision de pieza, movimiento).
    func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .medium) {
        let generator = UIImpactFeedbackGenerator(style: style)
        generator.prepare()
        generator.impactOccurred()
    }

    /// Genera notificacion haptica (exito al limpiar lineas, error en game over).
    func notification(_ type: UINotificationFeedbackGenerator.FeedbackType) {
        let generator = UINotificationFeedbackGenerator()
        generator.prepare()
        generator.notificationOccurred(type)
    }

    /// Genera haptico de seleccion (cambio de tab, hold de pieza).
    func selection() {
        UISelectionFeedbackGenerator().selectionChanged()
    }

    // MARK: - Combinaciones para el Juego

    /// Haptico al completar lineas con exito.
    func success() { notification(.success) }

    /// Haptico de error / game over.
    func error() { notification(.error) }

    /// Tap ligero para movimientos de pieza.
    func tap() { impact(.light) }

    /// Tap fuerte para hard drop.
    func heavyTap() { impact(.rigid) }

    /// Patron de hapticos para Tetris (4 lineas): serie rapida de impactos.
    func tetrisPattern() {
        Task {
            for _ in 0..<4 {
                await MainActor.run { impact(.heavy) }
                try? await Task.sleep(for: .milliseconds(80))
            }
        }
    }
}
