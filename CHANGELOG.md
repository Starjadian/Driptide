# Driptide changelog

## [0.20.1](https://github.com/Starjadian/Driptide/releases/tag/v0.20.1)

Changes since [0.19.1](https://github.com/Starjadian/Driptide/releases/tag/v0.19.1), the previous GitHub release.

### Weapon trinkets

- Choose **Primary Weapon** or **Secondary Weapon**, then open **Trinkets**. Pick a trinket or select **No Trinket** to remove one.
- The camera zooms in automatically. Drag to rotate the weapon or scroll out to see your whole character.
- Browse trinkets from penances, events, Hestia’s Blessings, the Aquila store, DLC, and more. Search by name or source.
- Each weapon remembers its trinket. Trinkets work with skins and colors, and **Saved Looks** keeps your choices.

### Expanded catalog

- Browse compatible outfits, individual pieces, weapon skins, trinkets, and companion skins from every source.
- Search for `npc` or `unreleased` to find variants with those tags. Items without a display name use a readable version of their file name.
- **Single Pieces** now opens on **Any Kind** and includes standalone pieces such as gloves and boots. Choose **Same Kind** to narrow the list.
- The editor now includes available debug colors, materials, patterns, and masks.
- You can still select an item if its thumbnail fails to load.

The **Trinkets** tab appears when the weapon and its skin support a trinket. Some variants may look unfinished or share a model. Appearance changes stay on your client and leave your inventory and weapon stats unchanged.

[Compare the two versions](https://github.com/Starjadian/Driptide/compare/v0.19.1...v0.20.1)

## [0.19.1](https://github.com/Starjadian/Driptide/releases/tag/v0.19.1)

Changes since [0.17.1](https://github.com/Starjadian/Driptide/releases/tag/v0.17.1), the previous GitHub release.

### Colors and customization

- Paint individual areas of a piece, such as the shirt under a coat, the trim on a uniform, or the armor plates. About 600 pieces across all classes support more than one color area.
- Open **Colors** and select a piece. The **Area** row appears when the piece has multiple paintable areas. Choose **Cloth 1**, **Cloth 2**, or **Armor** where available. **All** is selected by default and paints the whole piece.
- Hover over a piece or area to see it flash on your character before applying a color.
- **Saved Looks** remembers your area colors. **Single Pieces** shows the available color variants of each piece.
- Straps, pouches, and bare metal without a color setting keep their original finish.

### Companion skins

- Open **Companion → Skins** to customize the Arbites Cyber-Mastiff or Skitarii Servo-Skull. Compatible skins include standard, penance, premium, and Deluxe Edition appearances.
- The Cyber-Mastiff keeps its fur. Purgator and Medicae Servo-Skulls keep their original appearance.
- The editor hides **Colors**, **Materials**, and **Patterns** for Servo-Skulls that cannot be recolored.

### Outfits and weapon skins

- Browse compatible outfits from other classes that share your character’s body type.
- Named weapon finishes remain selectable even when they share a model with a standard weapon variant.

### Fixes

- Fixed a potential crash when a menu displayed a character before a saved weapon skin finished loading.
- Fixed the Cyber-Mastiff’s outline disappearing after changing its appearance during a mission.

[Compare the two versions](https://github.com/Starjadian/Driptide/compare/v0.17.1...v0.19.1)
