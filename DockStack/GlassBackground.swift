import SwiftUI

/// Liquid Glass on macOS 26+, material fallback before; solid under Reduce Transparency.
/// Follows the Mac's glass tint and contrast settings through `GlassPreferences`.
struct GlassBackground<S: InsettableShape>: ViewModifier {
    let shape: S
    /// The big container also gets a luminous edge, specular and shadow; small capsules do not.
    var container = false

    @Environment(GlassPreferences.self) private var prefs
    @Environment(\.colorScheme) private var colorScheme

    @ViewBuilder
    func body(content: Content) -> some View {
        let style = prefs.style
        if style.solid {
            solid(content.background(Color(nsColor: .windowBackgroundColor), in: shape))
        } else if #available(macOS 26.0, *) {
            let glass: Glass = style.clear ? .clear : .regular
            // Light mode reads better with a dark neutral tint than a white one.
            let tint = colorScheme == .dark ? Color.white.opacity(style.tintOpacity) : Color.black.opacity(style.tintOpacity * 0.5)
            lit(content.background(shape.fill(Color.black.opacity(style.denseFill))).clipShape(shape)
                .glassEffect(container ? glass.tint(tint) : glass, in: shape), style)
        } else if container {
            lit(content.background(Self.material(style.material), in: shape)
                .background(shape.fill(Color.black.opacity(style.denseFill))).clipShape(shape), style)
        } else {
            content.background(.regularMaterial, in: shape)
        }
    }

    private static func material(_ m: GlassStyle.Material) -> Material {
        switch m {
        case .ultraThin: .ultraThinMaterial
        case .thin: .thinMaterial
        case .regular: .regularMaterial
        }
    }

    // Unchanged Reduce Transparency look: flat hairline and the original shadow.
    @ViewBuilder
    private func solid(_ view: some View) -> some View {
        if container {
            view.clipShape(shape)
                .overlay(shape.stroke(Color.white.opacity(0.25), lineWidth: 0.5))
                .shadow(color: Color.black.opacity(0.25), radius: 20, y: 10)
        } else {
            view
        }
    }

    // Luminous edge, faint top specular and a soft shadow (reach ~30pt, inside the 64pt inset).
    @ViewBuilder
    private func lit(_ view: some View, _ style: GlassStyle) -> some View {
        if container {
            let b = style.edgeBoost
            view
                .overlay {
                    shape.fill(LinearGradient(colors: [Color.white.opacity(0.12), .clear],
                                              startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.4)))
                        .blendMode(.plusLighter)
                        .allowsHitTesting(false)
                }
                .overlay {
                    shape.strokeBorder(LinearGradient(stops: [.init(color: Color.white.opacity(min(0.65 * b, 1)), location: 0),
                                                              .init(color: Color.white.opacity(min(0.08 * b, 1)), location: 0.5),
                                                              .init(color: Color.white.opacity(min(0.30 * b, 1)), location: 1)],
                                                      startPoint: .topLeading, endPoint: .bottomTrailing),
                                       lineWidth: style.edgeWidth)
                        .allowsHitTesting(false)
                }
                .shadow(color: Color.black.opacity(0.22), radius: 20, y: 10)
        } else {
            view
        }
    }
}
