import SwiftUI

/// Per-tile blur-in cascade, derived from the single `isPresented` bool.
struct TileMaterialize: ViewModifier {
    let index: Int
    let isPresented: Bool

    @Environment(GlassPreferences.self) private var glass

    func body(content: Content) -> some View {
        let reduceMotion = glass.reduceMotion
        let hidden = !isPresented && !reduceMotion
        content
            .blur(radius: hidden ? 10 : 0, opaque: false)
            .scaleEffect(hidden ? 0.9 : 1)
            .opacity(reduceMotion || isPresented ? 1 : 0)
            // Cascade only when opening; closing must not be delayed past the controller's completion.
            .animation(isPresented ? .spring(response: 0.32, dampingFraction: 0.8).delay(min(Double(index) * 0.025, 0.2))
                                   : .spring(response: 0.32, dampingFraction: 0.8), value: isPresented)
    }
}
