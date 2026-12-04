# DockStack — fiche projet

*Mise à jour : 4 décembre 2026*

## Ce que c'est

Une app macOS (Swift, SwiftUI + AppKit) qui ajoute des groupes d'apps, les « docks », au Dock système. Chaque dock a sa propre icône dans le Dock. Un clic ouvre une carte flottante au-dessus de l'icône avec les apps du groupe ; un clic sur une app la lance et ferme la carte.

Code : `~/DockStack` (pas de dépôt git). Build Release dans `build/`, app installée dans `~/Applications/DockStack.app`. Sandbox désactivée (obligatoire pour lire le Dock via l'Accessibilité).

## Comment ça marche

| Brique | Fichiers | Rôle |
|---|---|---|
| Icônes dans le Dock | `DockTileSync` | Écrit un fichier `<nom>.dockstack` par dock dans `~/Library/Application Support/DockStack/Docks/<id>/` (contenu : l'id du dock), lui met le logo du dock comme icône personnalisée et l'épingle dans `persistent-apps`. Redémarre le Dock seulement quand les tuiles ou les logos changent. |
| Ouverture sans lancement | `Info.plist`, `AppDelegate` | DockStack est l'app par défaut du type `com.example.DockStack.dockfile` (extension `.dockstack`). Un clic sur la tuile envoie le fichier à l'app déjà lancée, qui ouvre la carte : un seul processus pour tous les docks, aucun chargement. |
| Position de l'icône | `DockAnchor`, `DockMetrics`, `DockPosition` | Retrouve l'icône via l'Accessibilité (budget 300 ms), repli sur la souris sans accès. Dock en bas, à gauche ou à droite. |
| Panneau flottant | `FloatingPanel`, `PanelController`, `PanelState` | `NSPanel` sans bordure, états `hidden / opening / shown / closing`, animation ressort. |
| Contenu | `StackView`, `FolderCard`, `AppTile` | La carte est une simple rangée d'apps. Pas de titre, de + ni d'engrenage. Ajout d'apps : glisser depuis le Dock sur la carte, ou depuis les réglages. |
| Dock toujours visible | `DockAutohide` | Si le Dock est en masquage automatique, il est suspendu à l'ouverture de la carte (via System Events, sans redémarrage) et remis à la fermeture : Dock et carte partent ensemble. Rétabli au lancement après un plantage. |
| Fermeture | `CursorHideDecider`, `PanelController` | Ferme 0,1 s après que le curseur a quitté la carte et la bande du Dock, au clic ailleurs, ou au changement d'app. |
| Données | `AppStore`, `StackLayout`, `StackStorage` | Une app n'apparaît qu'une fois ; noms de 1 à 40 caractères. |
| Réglages | `SettingsStore`, `SettingsView`, `ManagerView`, `DockEditor` | Taille des icônes, noms, délai de masquage (0,1 à 3 s), logo, couleur, apps par dock, renommage. |

## Décisions prises

- Le déroulé des apps *dans* le Dock principal est abandonné : macOS ne permet pas d'élargir le Dock en direct (redémarrage obligatoire, flash). Le code des essais est dans le scratchpad de la session, pas dans le projet.
- Une icône par dock avec un seul processus : possible uniquement via des fichiers épinglés (document), pas via des copies d'app.
- Masquer les apps ouvertes depuis un dock : non fait, pas de moyen propre côté macOS. À reprendre si besoin (piste : `hide()` après lancement).

## À vérifier à l'usage

- L'autorisation « contrôler System Events » doit être acceptée une fois, sinon le Dock se masque encore sous la carte.
- Les tuiles-fichiers sont épinglées dans la partie apps du Dock ; leur position dépend de l'ordre existant.
- Code mort : `instanceDockID` et le mode « copie d'app » dans `AppDelegate`/`PanelController`, ainsi que `FolderBand` et `bandSize` s'ils sont encore présents.

## Pistes ouvertes

- Initialiser git et pousser sur le compte GitHub prévu (`merletlouis1-png`).
- Remplacer l'identifiant `com.example.DockStack` avant toute distribution.
