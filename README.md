# DockStack

Des groupes d'apps dans le Dock de macOS. Chaque groupe, un « dock », a sa propre icône dans le Dock. Un clic ouvre une carte flottante avec ses apps, sans rien lancer : une seule app DockStack tourne pour tous les docks.

<p align="center"><img src="docs/dockstack.svg" alt="Illustration : un dock DockStack ouvert au-dessus du Dock macOS" width="720"></p>

## Fonctionnalités

- **Plusieurs docks, une seule app** : chaque dock est une icône distincte dans le Dock, avec son logo (symbole coloré ou mosaïque des 4 premières apps).
- **Ouverture instantanée** : un clic envoie un petit fichier `.dockstack` à DockStack, déjà lancé. Aucun chargement.
- **Carte épurée** : une rangée d'apps au-dessus de l'icône, avec un fond verre qui suit les réglages d'accessibilité (transparence réduite, contraste élevé, mouvement réduit).
- **Dock en bas, à gauche ou à droite**, et compatible avec le masquage automatique : le Dock reste affiché tant que la carte est ouverte, puis les deux partent ensemble.
- **Fermeture naturelle** : le curseur quitte la carte (0,1 s par défaut), un clic ailleurs, un changement d'app, ou Échap.
- **Ajout d'apps** : glisser une app du Dock ou du Finder sur la carte, ou passer par les réglages.

## Installation

### Depuis le DMG

1. Télécharge `DockStack-1.0.0.dmg` depuis la page [Releases](https://github.com/merletlouis1-png/DockStack/releases).
2. Ouvre-le et glisse DockStack dans Applications.
3. L'app n'est pas notarisée par Apple : au premier lancement, fais un clic droit sur DockStack puis **Ouvrir**.

### Depuis les sources

Prérequis : macOS 14 ou plus récent, Xcode 16 ou plus récent.

```bash
git clone https://github.com/merletlouis1-png/DockStack.git
cd DockStack
xcodebuild -project DockStack.xcodeproj -scheme DockStack -configuration Release build
```

Copie ensuite `DockStack.app` (dans le dossier de build de Xcode) dans `~/Applications` et lance-la.

DockStack tourne en arrière-plan : une icône dans la barre de menus (en haut à droite) donne accès à « Gérer les docks… », « Réglages… » et « Quitter ». Il n'apparaît pas dans le Dock, seuls tes docks y figurent.

## Premier lancement

DockStack demande deux autorisations :

| Autorisation | Pourquoi |
|---|---|
| **Accessibilité** | Retrouver la position de l'icône cliquée dans le Dock, pour ancrer la carte dessus. Sans elle, la carte suit le curseur. |
| **Contrôle de System Events** | Suspendre le masquage automatique du Dock pendant qu'une carte est ouverte, puis le remettre. Inutile si ton Dock ne se masque pas. |

L'app n'est pas dans le bac à sable : lire le Dock par l'Accessibilité y est impossible.

## Utilisation

1. Ouvre **Gérer les docks…** (menu DockStack) pour créer un dock, choisir son nom, son logo et sa couleur.
2. Ajoute des apps : glisse-les sur la carte ouverte, ou utilise la liste d'apps du dock dans les réglages.
3. Clique sur l'icône du dock dans le Dock pour ouvrir sa carte, puis sur une app pour la lancer.

Les réglages permettent aussi de changer la taille des icônes, d'afficher les noms et d'ajuster le délai de masquage (0,1 à 3 s).

## Comment ça marche

Pour chaque dock, DockStack écrit un fichier `<nom>.dockstack` dans `~/Library/Application Support/DockStack/Docks/`, lui donne le logo du dock comme icône et l'épingle dans les apps du Dock. DockStack est déclaré comme l'app qui ouvre ce type de fichier : un clic sur la tuile arrive donc dans l'app déjà lancée. Le Dock n'est redémarré que lorsqu'un dock est créé, renommé ou change de logo.

Plus de détails dans [DOCKSTACK.md](DOCKSTACK.md).

## Limites connues

- Les apps lancées depuis un dock apparaissent comme n'importe quelle app ouverte dans le Dock : macOS ne permet pas de les cacher proprement.
- Le Dock ne peut pas être élargi en direct pour dérouler les apps à côté de l'icône : il faut le redémarrer, ce qui n'est pas fluide. La carte flottante est donc la solution retenue.
- L'identifiant `com.example.DockStack` est provisoire.

## Contribuer, signaler un bug

Tu veux améliorer DockStack, proposer une idée ou corriger quelque chose ? Je suis tout ouïe.

- **Un bug** : ouvre une [issue](https://github.com/merletlouis1-png/DockStack/issues/new) avec ta version de macOS, la position de ton Dock (bas, gauche, droite), son masquage automatique (oui ou non) et les étapes pour reproduire.
- **Une idée ou une amélioration** : ouvre une issue pour qu'on en parle, ou propose directement une pull request.
- **Une question** : les issues sont aussi là pour ça.

## Licence

[PolyForm Noncommercial 1.0.0](LICENSE). Tu peux utiliser, lire, modifier et partager le code pour un usage personnel, d'étude, de recherche ou associatif. **Reprendre le code pour le revendre ou en tirer un profit commercial est interdit.** Pour un autre usage, ouvre une issue.

Ce n'est donc pas une licence « open source » au sens strict : le code est consultable et réutilisable, mais pas pour un usage commercial.

## Code vibe codé

DockStack a été **entièrement vibe codé** : écrit avec une IA, par itérations et essais sur un vrai Dock, sans relecture par un développeur expérimenté. Il peut contenir des erreurs, des morceaux inutiles ou des choix discutables. Le logiciel est fourni tel quel, sans garantie (voir la licence). Les retours, les corrections et les revues de code sont les bienvenus.
