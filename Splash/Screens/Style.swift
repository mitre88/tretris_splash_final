import SplashCore
import SwiftUI

enum Palette {
    static let deck = Color(hex: 0x0E3947)
    /// El mismo tono, ya iluminado, que tiene la terraza en la escena.
    static let stageDeck = Color(hex: 0x2F5567)
    static let ink = Color(hex: 0x082B38)
    static let tile = Color(hex: 0xF7FBFA)
    static let tileEdge = Color(hex: 0xA9C7CB)
    static let coral = Color(hex: 0xFF6B4F)
    static let coralEdge = Color(hex: 0xB5351E)
    static let brass = Color(hex: 0xFFC659)
    static let foam = Color(hex: 0xBDEBEE)
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

/// Botón con forma de azulejo: tiene canto y se hunde al apretarlo.
struct TileStyle: ButtonStyle {
    var isProminent = false
    var onPress: ((Bool) -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        configuration.label
            .foregroundStyle(Palette.ink)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(isProminent ? Palette.coral : Palette.tile, in: shape)
            .overlay(shape.strokeBorder(.white.opacity(isProminent ? 0.35 : 0.9), lineWidth: 1.5))
            .offset(y: pressed ? 4 : 0)
            .padding(.bottom, 5)
            .background(alignment: .bottom) {
                shape.fill(isProminent ? Palette.coralEdge : Palette.tileEdge).padding(.top, 5)
            }
            .contentShape(shape)
            .animation(reduceMotion ? nil : .snappy(duration: 0.1), value: pressed)
            .onChange(of: pressed) { _, now in onPress?(now) }
    }
}

struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Palette.ink.opacity(0.95), in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(Palette.foam.opacity(0.28), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
    }
}

/// Tarjeta centrada en su zona. Con letra grande, el contenido se desplaza y nada se corta.
struct StageCard<Content: View>: View {
    let area: CGRect
    @ViewBuilder let content: Content

    var body: some View {
        ViewThatFits(in: .vertical) {
            stack
            ScrollView { stack }.scrollBounceBehavior(.basedOnSize)
        }
        .modifier(CardBackground())
        .frame(maxWidth: 420)
        .frame(width: area.width, height: area.height)
        .offset(x: area.minX, y: area.minY)
        .foregroundStyle(.white)
    }

    private var stack: some View {
        VStack(spacing: 18) { content }.padding(24).frame(maxWidth: .infinity)
    }
}

struct WideButton: View {
    let title: LocalizedStringKey
    let symbol: String
    var isProminent = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.title3.weight(.heavy))
                .fontDesign(.rounded)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.vertical, 14)
        }
        .buttonStyle(TileStyle(isProminent: isProminent))
        .fixedSize(horizontal: false, vertical: true)
    }
}

extension View {
    /// Coloca la vista en un marco calculado por la disposición.
    func placed(in frame: CGRect) -> some View {
        self.frame(width: max(0, frame.width), height: max(0, frame.height)).offset(x: frame.minX, y: frame.minY)
    }
}
