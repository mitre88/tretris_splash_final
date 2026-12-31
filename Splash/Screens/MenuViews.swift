import SplashCore
import SwiftUI

struct HomeView: View {
    let area: CGRect
    let isWide: Bool
    let screen: CGSize
    @Environment(GameSession.self) private var session
    @State private var showsSettings = false

    var body: some View {
        VStack(spacing: 16) {
            Text(verbatim: AppName.visible)
                .font(.system(size: 54, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: Palette.ink.opacity(0.55), radius: 10, y: 4)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .accessibilityAddTraits(.isHeader)
            if !isWide { Spacer(minLength: 0) }
            if session.record > 0 {
                Text("Best \(session.record.formatted())")
                    .font(.system(.title3, design: .rounded, weight: .heavy))
                    .monospacedDigit()
                    .foregroundStyle(Palette.brass)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Palette.ink.opacity(0.85), in: Capsule())
                    .accessibilityIdentifier("record")
            }
            VStack(spacing: 12) {
                WideButton(title: "Play", symbol: "play.fill", isProminent: true) { session.start() }
                    .accessibilityIdentifier("play")
                WideButton(title: "Settings", symbol: "slider.horizontal.3") { showsSettings = true }
                    .accessibilityIdentifier("settings")
            }
            .frame(maxWidth: 360)
        }
        .padding(.vertical, 12)
        .frame(width: area.width, height: area.height)
        .offset(x: area.minX, y: area.minY)
        .background(alignment: .topLeading) {
            if !isWide {
                // El tablero de exhibición sale de la sombra, detrás del título.
                LinearGradient(
                    stops: [.init(color: Palette.stageDeck, location: 0.55), .init(color: Palette.stageDeck.opacity(0), location: 1)],
                    startPoint: .top, endPoint: .bottom
                )
                .frame(width: screen.width, height: area.minY + 150)
                .allowsHitTesting(false)
            }
        }
        .sheet(isPresented: $showsSettings) { SettingsView() }
    }
}

struct PauseView: View {
    let area: CGRect
    @Environment(GameSession.self) private var session

    var body: some View {
        StageCard(area: area) {
            Text("Paused").font(.system(.largeTitle, design: .rounded, weight: .black)).accessibilityAddTraits(.isHeader)
            SettingsToggles()
            WideButton(title: "Resume", symbol: "play.fill", isProminent: true) { session.resume() }
                .accessibilityIdentifier("resume")
            WideButton(title: "Restart", symbol: "arrow.counterclockwise") { session.start() }
            WideButton(title: "Home", symbol: "house.fill") { session.goHome() }
                .accessibilityIdentifier("home")
        }
    }
}

struct OverView: View {
    let area: CGRect
    @Environment(GameSession.self) private var session

    var body: some View {
        StageCard(area: area) {
            Text(session.isNewRecord ? "New best!" : "Game over")
                .font(.system(.title, design: .rounded, weight: .black))
                .foregroundStyle(session.isNewRecord ? Palette.brass : .white)
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(session.score.points, format: .number)
                .font(.system(size: 60, weight: .black, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .accessibilityIdentifier("final-score")
            Grid(horizontalSpacing: 18, verticalSpacing: 8) {
                row("Level", session.score.level)
                row("Rows", session.score.rows)
                row("Tidal waves", session.score.bigWaves)
                row("Best combo", session.score.bestCombo)
                row("Best", session.record)
            }
            .font(.system(.body, design: .rounded, weight: .bold))
            WideButton(title: "Play again", symbol: "arrow.counterclockwise", isProminent: true) { session.start() }
                .accessibilityIdentifier("again")
            WideButton(title: "Home", symbol: "house.fill") { session.goHome() }
        }
    }

    private func row(_ title: LocalizedStringKey, _ value: Int) -> some View {
        GridRow {
            Text(title).foregroundStyle(Palette.foam).gridColumnAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            Text(value, format: .number).monospacedDigit().gridColumnAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

struct SettingsToggles: View {
    @Environment(GameSession.self) private var session

    var body: some View {
        @Bindable var settings = session.settings
        VStack(spacing: 12) {
            Toggle("Sound", systemImage: "speaker.wave.2.fill", isOn: $settings.sound)
            Toggle("Vibration", systemImage: "iphone.radiowaves.left.and.right", isOn: $settings.haptics)
            Toggle("Reduced effects", systemImage: "sparkles", isOn: $settings.reducedEffects)
        }
        .font(.system(.body, design: .rounded, weight: .semibold))
        .tint(Palette.coral)
    }
}

private struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    SettingsToggles()
                    VStack(alignment: .leading, spacing: 10) {
                        Text("How to play").font(.system(.title3, design: .rounded, weight: .heavy)).accessibilityAddTraits(.isHeader)
                        Label("Drag sideways to move the piece", systemImage: "arrow.left.and.right")
                        Label("Tap the right or left side to rotate", systemImage: "arrow.clockwise")
                        Label("Drag down to lower it, flick to drop it", systemImage: "arrow.down.to.line")
                        Label("Swipe up to hold it", systemImage: "tray.and.arrow.down.fill")
                    }
                    .font(.system(.body, design: .rounded))
                    .foregroundStyle(Palette.foam)
                }
                .padding(24)
            }
            .background(Palette.ink)
            .foregroundStyle(.white)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .preferredColorScheme(.dark)
        .presentationDetents([.medium, .large])
    }
}
