import AppKit
import SwiftUI

/// Detail pane for one dock: preview, name, logo, color and apps. Every change applies instantly.
struct DockEditor: View {
    let store: AppStore
    let dock: ResolvedFolder
    @Binding var focusName: Bool

    @State private var name = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 16) {
                    DockLogo(folder: dock, size: 72)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Nom").font(.headline)
                        TextField("Nom du dock", text: $name)
                            .focused($nameFocused)
                            .onChange(of: name) { store.updateDock(dock.id, name: name) }
                            .accessibilityLabel("Nom du dock")
                    }
                }
                GroupBox("Logo") {
                    VStack(alignment: .leading, spacing: 12) {
                        Picker("Style du logo", selection: Binding(
                            get: { dock.logoMode },
                            set: { store.updateDock(dock.id, logoMode: $0) }
                        )) {
                            Text("Logo").tag(DockLogoMode.symbol)
                            Text("Icônes des apps").tag(DockLogoMode.appIcons)
                        }
                        .pickerStyle(.segmented)

                        if dock.logoMode == .symbol {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 8)], spacing: 8) {
                                ForEach(DockStyle.availableSymbols, id: \.self) { symbol in symbolButton(symbol) }
                            }
                        } else {
                            Text("Les quatre premières apps composent le logo du dock.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(8)
                }
                if dock.logoMode == .symbol {
                    GroupBox("Couleur du logo") {
                        HStack(spacing: 8) {
                            ForEach(DockStyle.presetColors, id: \.self) { hex in swatch(hex) }
                            ColorPicker("Personnalisée", selection: colorBinding, supportsOpacity: false)
                                .labelsHidden()
                                .accessibilityLabel("Couleur personnalisée")
                        }
                        .padding(8)
                    }
                }
                GroupBox("Apps et raccourcis") {
                    DockAppsList(store: store, apps: dock.apps, dock: dock.id, links: dock.shortcuts).padding(8)
                }
            }
            .padding(20)
        }
        .onAppear {
            name = dock.name
            guard focusName else { return }
            focusName = false
            nameFocused = true
            // Select the default name so typing replaces it.
            DispatchQueue.main.async { NSApp.sendAction(#selector(NSResponder.selectAll(_:)), to: nil, from: nil) }
        }
    }

    private var colorBinding: Binding<Color> {
        Binding(get: { DockStyle.color(dock.colorHex) },
                set: { store.updateDock(dock.id, colorHex: DockStyle.hex(from: $0)) })
    }

    private func symbolButton(_ symbol: String) -> some View {
        let selected = symbol == dock.symbol
        return Button { store.updateDock(dock.id, symbol: symbol) } label: {
            Image(systemName: symbol)
                .font(.title3)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 8).fill(selected ? Color.accentColor.opacity(0.2) : .clear))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected ? Color.accentColor : .clear, lineWidth: 2))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(symbol.replacingOccurrences(of: ".", with: " "))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func swatch(_ hex: String) -> some View {
        let selected = hex == dock.colorHex.uppercased()
        return Button { store.updateDock(dock.id, colorHex: hex) } label: {
            Circle().fill(DockStyle.color(hex))
                .frame(width: 22, height: 22)
                .overlay(Circle().stroke(Color.primary.opacity(0.25), lineWidth: 1))
                .overlay(Circle().stroke(selected ? Color.accentColor : .clear, lineWidth: 3).padding(-4))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Couleur \(hex)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
