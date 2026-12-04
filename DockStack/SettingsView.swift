import AppKit
import ServiceManagement
import SwiftUI
import os

private let log = Logger(subsystem: Bundle.main.bundleIdentifier ?? "DockStack", category: "settings")

/// The settings window (Cmd-,): appearance, accessibility, behavior, about. Changes apply instantly.
struct SettingsView: View {
    @Bindable var settings: SettingsStore
    let glass: GlassPreferences

    private enum Page: String, CaseIterable, Identifiable {
        case appearance = "Apparence", accessibility = "Accessibilité", behavior = "Comportement", about = "À propos"
        var id: Self { self }
    }
    @State private var page = Page.appearance

    // A segmented picker, not TabView: in a plain NSWindow the system collapses TabView's tabs into a hidden toolbar overflow.
    var body: some View {
        VStack(spacing: 0) {
            Picker("Section", selection: $page) {
                ForEach(Page.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding([.horizontal, .top], 16)
            .padding(.bottom, 8)
            switch page {
            case .appearance: AppearanceTab(settings: settings, glass: glass)
            case .accessibility: AccessibilityTab(settings: settings)
            case .behavior: BehaviorTab(settings: settings)
            case .about: AboutTab()
            }
        }
        .frame(width: 540, height: 480)
    }
}

private struct AppearanceTab: View {
    @Bindable var settings: SettingsStore
    let glass: GlassPreferences

    var body: some View {
        Form {
            Section("Liquid Glass") {
                Picker("Transparence", selection: $settings.glassMode) {
                    Text("Automatique (réglage du Mac)").tag(GlassMode.auto)
                    Text("Personnalisée").tag(GlassMode.custom)
                }
                .pickerStyle(.segmented)
                if settings.glassMode == .custom {
                    VStack(alignment: .leading, spacing: 4) {
                        Slider(value: $settings.glassTint, in: 0...1) {
                            Text("Transparence personnalisée")
                        } minimumValueLabel: {
                            Text("Transparent")
                        } maximumValueLabel: {
                            Text("Teinté")
                        }
                    }
                } else {
                    LabeledContent("Valeur du Mac", value: "\(Int((glass.systemTint * 100).rounded())) %")
                }
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(.clear)
                    .frame(height: 64)
                    .modifier(GlassBackground(shape: RoundedRectangle(cornerRadius: 22, style: .continuous), container: true))
                    .accessibilityHidden(true)
            }
            Section("Icônes") {
                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent("Taille des icônes", value: "\(Int(settings.iconSize)) pt")
                    Slider(value: $settings.iconSize, in: SettingsStore.sizeRange, step: 8) { Text("Taille des icônes") }
                        .labelsHidden()
                }
                Button("Réinitialiser (taille du Dock)") { settings.resetIconSize() }
                Toggle("Afficher le nom des apps", isOn: $settings.showNames)
                Toggle("Infobulle du nom au survol", isOn: $settings.showTooltips)
            }
        }
        .formStyle(.grouped)
    }
}

private struct AccessibilityTab: View {
    @Bindable var settings: SettingsStore
    @State private var trusted = AccessibilityPrompt.isTrusted
    @State private var note: String?

    var body: some View {
        Form {
            Section("Affichage") {
                followPicker("Réduire les animations", $settings.reduceMotion)
                followPicker("Contraste renforcé", $settings.increaseContrast)
                followPicker("Réduire la transparence", $settings.reduceTransparency)
                Text("« Toujours » s'ajoute au réglage du Mac, il ne le remplace pas.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("VoiceOver") {
                Text("Chaque tuile, dock et bouton est annoncé par son nom. La barre se parcourt au clavier et le nom des apps s'annonce même sans infobulle.")
                    .foregroundStyle(.secondary)
            }
            Section("Autorisation d'accessibilité") {
                HStack(spacing: 8) {
                    Circle().fill(trusted ? Color.green : Color.orange).frame(width: 8, height: 8).accessibilityHidden(true)
                    Text(trusted ? "Autorisée" : "Non autorisée")
                    Spacer()
                    if !trusted { Button("Autoriser l'accessibilité", action: openSettings) }
                }
                Text("Cette autorisation sert uniquement à ancrer le panneau exactement sur l'icône du Dock. Sans elle, DockStack se place sous le curseur.")
                    .font(.caption).foregroundStyle(.secondary)
                if let note { Text(note).font(.caption).foregroundStyle(.orange) }
            }
        }
        .formStyle(.grouped)
        .onAppear { trusted = AccessibilityPrompt.isTrusted }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            trusted = AccessibilityPrompt.isTrusted
        }
    }

    private func followPicker(_ title: String, _ binding: Binding<FollowMode>) -> some View {
        Picker(title, selection: binding) {
            Text("Suivre le Mac").tag(FollowMode.system)
            Text("Toujours").tag(FollowMode.always)
        }
        .pickerStyle(.segmented)
    }

    private func openSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"),
              NSWorkspace.shared.open(url) else {
            log.error("Could not open Accessibility settings")
            note = "Ouvrez Réglages Système > Confidentialité > Accessibilité"
            return
        }
    }
}

private struct BehaviorTab: View {
    @Bindable var settings: SettingsStore
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?

    var body: some View {
        Form {
            Section("Fermeture") {
                VStack(alignment: .leading, spacing: 4) {
                    LabeledContent("Délai avant masquage", value: String(format: "%.1f s", settings.hideDelayOverride ?? DockMetrics.minHideDelay))
                    Slider(value: delayBinding, in: SettingsStore.delayRange, step: 0.1) { Text("Délai avant masquage") }
                        .labelsHidden()
                    if settings.hideDelayOverride != nil {
                        Button("Revenir à l'automatique") { settings.hideDelayOverride = nil }
                    }
                }
                Text("Le panneau se masque quand le curseur quitte la carte.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Démarrage") {
                Toggle("Ouvrir le panneau au lancement", isOn: $settings.openOnLaunch)
                Toggle("Lancer DockStack à l'ouverture de session", isOn: loginBinding)
                if loginStatus == .requiresApproval {
                    HStack {
                        Text("À autoriser dans Réglages Système > Éléments de connexion.")
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        Button("Ouvrir les réglages") { SMAppService.openSystemSettingsLoginItems() }
                    }
                }
                if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
        .onAppear { loginStatus = SMAppService.mainApp.status }
    }

    // Moving the slider stores an override; the displayed start value is the lower bound until then.
    private var delayBinding: Binding<Double> {
        Binding(get: { settings.hideDelayOverride ?? SettingsStore.delayRange.lowerBound },
                set: { settings.hideDelayOverride = $0 })
    }

    private var loginBinding: Binding<Bool> {
        Binding(get: { loginStatus == .enabled || loginStatus == .requiresApproval },
                set: { setLogin($0) })
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            loginError = nil
        } catch {
            log.error("Login item change failed: \(error.localizedDescription, privacy: .public)")
            loginError = "Impossible de modifier l'ouverture de session : \(error.localizedDescription)"
        }
        loginStatus = SMAppService.mainApp.status
    }
}

private struct AboutTab: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 64, height: 64).accessibilityHidden(true)
            Text("DockStack").font(.title.bold())
            Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—")")
                .foregroundStyle(.secondary)
            Text("Un second Dock : une barre de vos apps et de vos docks, en Liquid Glass.")
                .multilineTextAlignment(.center)
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }
}
