/// Generador pequeño y repetible (SplitMix64) para pruebas y demostraciones.
public struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Reparte las siete formas barajadas antes de repetir ninguna.
struct PieceBag: Sendable {
    private var generator: any RandomNumberGenerator & Sendable
    private(set) var upcoming: [PieceKind] = []
    private let visible: Int

    init(generator: any RandomNumberGenerator & Sendable, visible: Int, first: [PieceKind] = []) {
        self.generator = generator
        self.visible = visible
        upcoming = first
        refill()
    }

    mutating func next() -> PieceKind {
        let kind = upcoming.removeFirst()
        refill()
        return kind
    }

    private mutating func refill() {
        while upcoming.count < visible { upcoming += PieceKind.allCases.shuffled(using: &generator) }
    }
}
