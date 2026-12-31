import RealityKit
import SplashCore
import SplashScene
import SwiftUI

/// Una sola escena 3D vive debajo de todas las pantallas, así que ir del inicio a la partida o abrir el
/// teléfono mueve la cámara en lugar de cambiar de vista.
struct RootView: View {
    @Environment(GameSession.self) private var session

    var body: some View {
        GeometryReader { proxy in
            let layout = StageLayout(
                size: proxy.fullSize, insets: proxy.stageInsets, division: proxy.fold(active: true), crease: proxy.fold(active: false)
            )
            ZStack(alignment: .topLeading) {
                Palette.deck
                if let scene = session.scene {
                    StageView(scene: scene, session: session)
                        .accessibilityHidden(true)
                    screens(layout)
                        .transition(.opacity)
                } else {
                    LoadingView(failed: session.loadFailed)
                }
            }
            .frame(width: layout.size.width, height: layout.size.height)
            .onChange(of: StageRequest(layout: layout, screen: session.screen, isReady: session.scene != nil), initial: true) { old, new in
                frame(new, isFirst: !old.isReady || old == new)
                if old.isReady, new.isReady, old.screen == new.screen, old.layout != new.layout { session.stageChanged() }
            }
            .ignoresSafeArea()
        }
        .statusBarHidden(session.screen == .playing)
        .persistentSystemOverlays(session.screen == .playing ? .hidden : .automatic)
    }

    @ViewBuilder
    private func screens(_ layout: StageLayout) -> some View {
        ZStack(alignment: .topLeading) {
            switch session.screen {
            case .home:
                HomeView(area: layout.menu, isWide: layout.mode == .panels || layout.mode == .laptop)
                    .transition(.opacity)
            case .playing:
                GameView(layout: layout)
                    .transition(.opacity)
                if session.isPaused {
                    PauseView(area: layout.card)
                        .transition(.scale(scale: 0.94).combined(with: .opacity))
                }
            case .over:
                OverView(area: layout.card)
                    .transition(.scale(scale: 0.94).combined(with: .opacity))
            }
        }
        .animation(.smooth(duration: 0.35), value: session.screen)
        .animation(.snappy(duration: 0.25), value: session.isPaused)
    }

    private func frame(_ request: StageRequest, isFirst: Bool) {
        guard let scene = session.scene else { return }
        var framing = StageFraming(request.layout)
        if request.screen == .home {
            framing = StageFraming(size: request.layout.size, board: request.layout.showcase, yaw: -26, pitch: -16)
        }
        scene.apply(framing, animated: !isFirst)
    }
}

private struct StageRequest: Equatable {
    var layout: StageLayout
    var screen: GameSession.Screen
    var isReady: Bool
}

/// Puente con RealityKit. El reloj de la escena es el de la partida.
private struct StageView: View {
    let scene: StageScene
    let session: GameSession
    @State private var subscription: EventSubscription?

    var body: some View {
        RealityView { content in
            content.camera = .virtual
            content.environment = .skybox(scene.environment)
            content.renderingEffects.motionBlur = .disabled
            content.renderingEffects.depthOfField = .disabled
            content.renderingEffects.cameraGrain = .disabled
            content.renderingEffects.antialiasing = .multisample4X
            content.add(scene.root)
            content.cameraTarget = nil
            subscription = content.subscribe(to: SceneEvents.Update.self) { event in
                MainActor.assumeIsolated { session.tick(event.deltaTime) }
            }
        }
    }
}

private extension GeometryProxy {
    var fullSize: CGSize {
        CGSize(
            width: size.width + safeAreaInsets.leading + safeAreaInsets.trailing,
            height: size.height + safeAreaInsets.top + safeAreaInsets.bottom
        )
    }

    var stageInsets: StageInsets {
        StageInsets(top: safeAreaInsets.top, leading: safeAreaInsets.leading, bottom: safeAreaInsets.bottom, trailing: safeAreaInsets.trailing)
    }

    /// Marco del pliegue en coordenadas de la pantalla completa. Solo existe en el iPhone Duo.
    func fold(active: Bool) -> CGRect? {
        guard #available(iOS 27.1, *) else { return nil }
        let regions = reservedRegions(kind: .division, options: active ? [] : .includeInactive, layoutDirectionBehavior: .fixed)
        guard let region = regions.first(where: { !active || $0.isActive }) else { return nil }
        return region.frame.offsetBy(dx: safeAreaInsets.leading, dy: safeAreaInsets.top)
    }
}

private struct LoadingView: View {
    let failed: Bool

    var body: some View {
        Group {
            if failed {
                Text("The 3D scene could not be prepared. Close the app and open it again.")
                    .multilineTextAlignment(.center)
                    .padding(32)
            } else {
                ProgressView().controlSize(.large)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
