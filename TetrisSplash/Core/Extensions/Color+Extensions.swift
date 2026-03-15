/*
 Color+Extensions.swift
 Extensiones de Color para la paleta de TetrisSplash.
 Incluye colores del tema y utilidades de manipulacion de color.
*/

import SwiftUI

// MARK: - Paleta del Tema

extension Color {

    // MARK: - Colores del Tema TetrisSplash

    /// Fondo principal oscuro del juego.
    static let gameBackground = Color(red: 0.04, green: 0.04, blue: 0.12)

    /// Fondo secundario del tablero.
    static let boardBackground = Color(red: 0.06, green: 0.06, blue: 0.14)

    /// Acento principal cian.
    static let gameAccent = Color(red: 0.0, green: 0.85, blue: 1.0)

    /// Acento purpura para efectos.
    static let gamePurple = Color(red: 0.75, green: 0.2, blue: 1.0)

    // MARK: - Inicializador Hexadecimal

    /// Inicializa un color desde un string hexadecimal (#RRGGBB o RRGGBB).
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }

    // MARK: - Ajuste de Brillo

    /// Ajusta el brillo de un color por un factor (positivo = mas claro, negativo = mas oscuro).
    func adjustBrightness(by factor: Double) -> Color {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return Color(
            hue: Double(h),
            saturation: Double(s),
            brightness: min(1.0, max(0.0, Double(b) + factor)),
            opacity: Double(a)
        )
    }
}
