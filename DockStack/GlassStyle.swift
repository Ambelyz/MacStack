import CoreGraphics

/// Mapping of the Mac's glass/accessibility settings to our look; pure so it can be tested.
struct GlassStyle: Equatable {
    enum Material { case ultraThin, thin, regular }

    var solid: Bool
    var clear: Bool
    var tintOpacity: Double
    var edgeWidth: CGFloat
    var edgeBoost: Double
    var denseFill: Double
    var material: Material

    static func make(tintAmount: Double, reduceTransparency: Bool, increaseContrast: Bool) -> GlassStyle {
        let amount = min(max(tintAmount, 0), 1)
        return GlassStyle(
            solid: reduceTransparency,
            clear: amount < 0.25,
            tintOpacity: 0.02 + 0.20 * amount,
            edgeWidth: increaseContrast ? 1.25 : 1,
            edgeBoost: increaseContrast ? 1.4 : 1,
            denseFill: increaseContrast ? 0.18 : 0,
            material: amount < 0.33 ? .ultraThin : (amount < 0.66 ? .thin : .regular))
    }

    /// Our own settings override the tint, and can only add to (never remove) the system accessibility flags.
    static func resolve(systemTint: Double, customTint: Double?, systemReduceTransparency: Bool, forceReduceTransparency: Bool,
                        systemIncreaseContrast: Bool, forceIncreaseContrast: Bool) -> GlassStyle {
        make(tintAmount: customTint ?? systemTint,
             reduceTransparency: systemReduceTransparency || forceReduceTransparency,
             increaseContrast: systemIncreaseContrast || forceIncreaseContrast)
    }
}
