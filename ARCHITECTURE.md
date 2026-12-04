# MacStack — architecture notes

*Updated December 4, 2026*

## What it is

A macOS app (Swift, SwiftUI + AppKit) that adds groups of apps, the *docks*, to the system Dock. Each dock has its own icon in the Dock. A click opens a floating card above the icon with the group's apps; a click on an app launches it and closes the card.

The app runs in the background (menu bar item, no Dock icon). The sandbox is disabled: reading the Dock through Accessibility is impossible inside it.

## How it works

| Piece | Files | Role |
|---|---|---|
| Dock icons | `DockTileSync` | Writes one `<name>.dockstack` file per dock in `~/Library/Application Support/DockStack/Docks/<id>/` (content: the dock id), sets the dock's logo as the file's custom icon, and pins it in the Dock's `persistent-apps`. Restarts the Dock only when tiles or logos change. |
| Opening without launching | `Info.plist`, `AppDelegate` | The app is the default handler for the `com.example.DockStack.dockfile` type (`.dockstack` extension). A click on the tile sends the file to the running app, which opens the card: one process for all docks, no loading. |
| Icon position | `DockAnchor`, `DockMetrics`, `DockPosition` | Finds the clicked dock's tile through Accessibility (300 ms budget), by file path then by title. Falls back to the cursor without access, and to the tile's position along the Dock when the Dock is hidden. Dock at the bottom, left or right. |
| Floating panel | `FloatingPanel`, `PanelController`, `PanelState` | Borderless `NSPanel`, states `hidden / opening / shown / closing`, spring animation. Opening another dock while one is shown re-anchors first, then swaps content and position together. |
| Content | `StackView`, `FolderCard`, `AppTile` | The card is a single row of apps. Apps are added by dropping them on the card or from the settings. |
| Dock stays visible | `DockAutohide` | If the Dock auto-hides, it is suspended when a card opens (through System Events, no restart) and restored when it closes, so Dock and card leave together. Restored at launch after a crash. |
| Dismissal | `CursorHideDecider`, `PanelController` | Closes 0.1 s after the cursor leaves the card and the Dock band, on a click elsewhere, or when another app is activated. |
| Data | `AppStore`, `StackLayout`, `StackStorage` | An app appears only once; names are 1 to 40 characters. |
| Settings | `SettingsStore`, `SettingsView`, `ManagerView`, `DockEditor` | Icon size, names, hide delay (0.1 to 3 s), logo, color, apps per dock, renaming, launch at login. |

## Decisions

- Unrolling apps *inside* the main Dock was dropped: macOS cannot widen the Dock live (a restart is required, with a flash).
- One icon per dock with a single process is only possible through pinned document files, not through app copies.
- Hiding apps launched from a dock was not done: macOS has no clean way to do it. A possible lead: `hide()` after launch.

## To keep in mind

- The "control System Events" permission must be accepted once, otherwise the Dock still hides under the card.
- Accessibility trust is tied to the exact binary. Every ad hoc signed rebuild loses it and must be re-granted.
- The bundle identifier `com.example.DockStack` is a placeholder to replace before any distribution; renaming it would reset existing settings.

## Open leads

- Replace the placeholder bundle identifier and migrate the data folder.
- Translate the app interface (currently French).
