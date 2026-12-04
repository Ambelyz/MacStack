/// How an accessibility-related preference combines with the Mac's own setting.
enum FollowMode: String, CaseIterable {
    case system, always
}

/// Whether Liquid Glass transparency follows the Mac's tint or uses our own value.
enum GlassMode: String, CaseIterable {
    case auto, custom
}
