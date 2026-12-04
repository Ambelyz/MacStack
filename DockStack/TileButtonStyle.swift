import SwiftUI

// isPressed gives feedback on pointer-down, before the click completes.
// Hover is only a slight zoom: no highlight bubble behind the icon.
struct TileButtonStyle: ButtonStyle {
    let hovering: Bool
    /// Hit-test shape, concentric with the container: its radius minus its padding.
    let radius: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .scaleEffect(configuration.isPressed ? 0.94 : (hovering ? 1.08 : 1))
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: hovering)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
