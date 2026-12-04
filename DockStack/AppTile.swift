import AppKit
import SwiftUI

struct AppTile: View {
    let id: String
    let name: String
    /// The app bundle to show its icon; nil for a web shortcut, which shows a globe.
    let appURL: URL?
    let index: Int
    let isPresented: Bool
    let iconSize: CGFloat
    let showName: Bool
    let highlightRadius: CGFloat
    let onHover: (Bool) -> Void
    let onLaunch: () -> Void
    let menu: AnyView

    @Environment(GlassPreferences.self) private var glass
    @State private var icon = NSImage()
    @State private var hovering = false
    @State private var bounce = 0

    var body: some View {
        let tile = FloatingPanel.tileSize(iconSize: iconSize, showNames: showName)
        Button(action: tap) {
            VStack(spacing: 4) {
                Group {
                    if appURL == nil {
                        Image(systemName: "globe").resizable().scaledToFit().foregroundStyle(.secondary).padding(iconSize * 0.08)
                    } else {
                        Image(nsImage: icon).resizable().interpolation(.high)
                    }
                }
                .frame(width: iconSize, height: iconSize)
                if showName {
                    Text(name)
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(width: tile.width, height: tile.height)
        }
        .buttonStyle(TileButtonStyle(hovering: hovering, radius: highlightRadius))
        // Same bounce as the website demo: up 14 pt, back with a slight squash, over 0.5 s.
        .keyframeAnimator(initialValue: Bounce(), trigger: bounce) { view, v in
            view.offset(y: v.y).scaleEffect(v.scale)
        } keyframes: { _ in
            KeyframeTrack(\.y) {
                CubicKeyframe(-14, duration: 0.2)
                CubicKeyframe(0, duration: 0.15)
                CubicKeyframe(0, duration: 0.15)
            }
            KeyframeTrack(\.scale) {
                CubicKeyframe(1, duration: 0.2)
                CubicKeyframe(0.96, duration: 0.15)
                CubicKeyframe(1, duration: 0.15)
            }
        }
        .background(GeometryReader { geo in
            Color.clear.preference(key: TileFrameKey.self, value: [id: geo.frame(in: .named("bar"))])
        })
        .onHover { hovering = $0; onHover($0) }
        // orderOut sends no mouse-exit, so hover would otherwise stick across openings.
        .onChange(of: isPresented) { if !isPresented { hovering = false } }
        .modifier(TileMaterialize(index: index, isPresented: isPresented))
        .onAppear { loadIcon() }
        .onChange(of: iconSize) { loadIcon() }
        .contextMenu { menu }
        .accessibilityLabel(name)
        .accessibilityHint(appURL == nil ? "Ouvre le site" : "Ouvre l'app")
    }

    private struct Bounce { var y: CGFloat = 0; var scale: CGFloat = 1 }

    private func tap() {
        guard !glass.reduceMotion else { onLaunch(); return }
        bounce += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) { onLaunch() }
    }

    private func loadIcon() {
        guard let appURL else { return }
        let image = NSWorkspace.shared.icon(forFile: appURL.path)
        // Target point size lets AppKit pick the sharpest representation instead of upscaling a small one.
        image.size = NSSize(width: iconSize, height: iconSize)
        icon = image
    }
}
