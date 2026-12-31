![A rail of jackets and armor in the Driptide wardrobe](docs/wardrobe.png)

# Driptide

A client-side wardrobe and weapon skin editor for **Warhammer 40,000: Darktide**. Mix individual outfit pieces, change colors and materials, try compatible weapon skins, and save looks for each character.

**[Download Driptide 0.17.1](https://github.com/Starjadian/Driptide/releases/download/v0.17.1/Driptide-0.17.1.zip)** · [Screenshots](#screenshots) · [Release notes](https://github.com/Starjadian/Driptide/releases/tag/v0.17.1) · [Installation and troubleshooting](Driptide/README.txt) · [License](LICENSE)

## What other players see

The appearance changes are local. Other players should see your equipped gear. Driptide can display unowned Aquila store, DLC, event and penance appearances when the game has compatible assets. It grants no inventory items, progression or purchases and does not change weapon stats.

Review [Fatshark's modding policy](https://forums.fatsharkgames.com/t/darktide-modding-policy/75407/1) before using this build. Fatshark flags premium unlocks and progression bypasses in the game service. Approval for this mod's local use of unowned appearances has not been confirmed.

## Screenshots

These shots show the earlier **For the Drip** title. The current editor is called **Driptide**. Select any image to see it at full size.

[![Ophelia, a Psyker in a black and gold Acolyte’s Greatcoat, beside the upper body outfit browser](docs/screenshots/outfits.webp)](https://raw.githubusercontent.com/Starjadian/Driptide/main/docs/screenshots/outfits.webp)

| Materials | Colors |
| :---: | :---: |
| [![Ophelia’s gold skull mask beside the headgear material options for cloth, leather and metal](docs/screenshots/materials.webp)](https://raw.githubusercontent.com/Starjadian/Driptide/main/docs/screenshots/materials.webp) | [![Color palette for the Acolyte’s Breeches, with separate controls for trousers and boots](docs/screenshots/colors.webp)](https://raw.githubusercontent.com/Starjadian/Driptide/main/docs/screenshots/colors.webp) |
| **Patterns** | **Weapon skins** |
| [![Pattern swatches for the Acolyte’s Greatcoat, with separate controls for the torso, sleeves, belt and gloves](docs/screenshots/patterns.webp)](https://raw.githubusercontent.com/Starjadian/Driptide/main/docs/screenshots/patterns.webp) | [![Blaze Force Sword skins with the Interrogator’s Force Sword selected](docs/screenshots/weapon-skins.webp)](https://raw.githubusercontent.com/Starjadian/Driptide/main/docs/screenshots/weapon-skins.webp) |

## Install

1. Set up [Darktide Mod Loader](https://www.nexusmods.com/warhammer40kdarktide/mods/19) and [Darktide Mod Framework](https://www.nexusmods.com/warhammer40kdarktide/mods/8). Apply the loader patch.
2. Disable For the Drip and its dependent add-ons. Download the **player ZIP** linked above.
3. Choose one installation method below. If you use Extended Weapon Customization, load it before Driptide.

**Vortex** — Manage Darktide, choose **Mods → Install From File**, select `Driptide-0.17.1.zip`, enable it, deploy and check **Load Order**.

**Manual** — Extract the `Driptide` folder into the game's `mods` folder. Check that `mods/Driptide/Driptide.mod` exists. Add `Driptide` on its own line to `mods/mod_load_order.txt`.

## Open the editor

Load a character in the Mourningstar. Close any menus and type `/driptide` in chat. To set a hotkey, press **Esc → Mod Options → Driptide → Toggle Editor**.

Select **Outfits** to try a complete piece, or **Single Pieces** to swap individual parts. Choose a weapon and open **Skins** to browse compatible finishes. Use **Saved Looks → Save Current Look** to keep a favorite.

| Command | Action |
| --- | --- |
| `/driptide` | Open or close the editor |
| `/driptide_save` | Save a new look |
| `/driptide_refresh` | Reapply your current appearance |
| `/driptide_reset` | Restore equipped gear while keeping saved looks |

Looks are stored in `%APPDATA%\Fatshark\Darktide\Driptide\`. Back up this folder before updating. The [included guide](Driptide/README.txt) covers importing your own For the Drip 0.17.0 presets and uninstalling.

## Testing and known issues

Lua syntax, simulated module loading, outfit and weapon skin changes, and preset round trips passed local checks. The author tested this build in Darktide. Vortex installation is still unverified. Some gear combinations can clip, and other weapon mods can interfere with melee skin refreshes.

## Credits

Driptide is an independent fork of [For the Drip by Adspartan](https://github.com/Adspartan/For_the_Drip). The original copyright notice and [MIT license](Driptide/LICENSE) are included. Claude and ChatGPT contributed code to this fork. The banner is an AI-generated illustration. This project is unaffiliated with Fatshark and Games Workshop.
