![A rail of jackets and armor in the Driptide wardrobe](docs/wardrobe.png)

# Driptide

Driptide is a client-side cosmetics mod for **Warhammer 40,000: Darktide**. Mix outfit pieces, recolor individual areas, change materials, choose weapon and companion skins, and hang trinkets on your weapons. Save different looks for each character.

**[Download Driptide 0.20.1](https://github.com/Starjadian/Driptide/releases/download/v0.20.1/Driptide-0.20.1.zip)** · [Screenshots](#screenshots) · [Release notes](https://github.com/Starjadian/Driptide/releases/tag/v0.20.1) · [Installation and troubleshooting](Driptide/README.txt) · [License](LICENSE)

## What’s new in 0.20.1

Choose **Primary Weapon** or **Secondary Weapon** and open **Trinkets**. The camera zooms in so you can see each trinket up close. Pick one for each weapon, combine it with skins and colors, and keep it in **Saved Looks**.

The expanded catalog includes standalone clothing pieces, unnamed finishes, and compatible NPC and unreleased variants. Search for `npc` or `unreleased` to find tagged items. [Read the full changelog](CHANGELOG.md).

## What other players see

The appearance changes are local. Other players should see your equipped gear. Driptide can display unowned Aquila store, DLC, event and penance appearances when the game has compatible assets. It grants no inventory items, progression or purchases and does not change weapon stats.

Review [Fatshark's modding policy](https://forums.fatsharkgames.com/t/darktide-modding-policy/75407/1) before using this build. Fatshark flags premium unlocks and progression bypasses in the game service. Approval for this mod's local use of unowned appearances has not been confirmed.

## Screenshots

Select any image to see it at full size.

[![Seraphina, a Sister Novitiate in Steel Crucible vestments, beside Driptide’s outfit browser](docs/screenshots/seraphina-outfits.webp)](https://raw.githubusercontent.com/Starjadian/Driptide/main/docs/screenshots/seraphina-outfits.webp)

| Colors | Materials | Patterns |
| :---: | :---: | :---: |
| [![Color palette for Repentia’s Sacrifice with separate controls for boots and trousers](docs/screenshots/seraphina-colors.webp)](https://raw.githubusercontent.com/Starjadian/Driptide/main/docs/screenshots/seraphina-colors.webp) | [![Cloth and leather options for Seraphina’s wimple, shown with a glowing ocular implant](docs/screenshots/seraphina-materials.webp)](https://raw.githubusercontent.com/Starjadian/Driptide/main/docs/screenshots/seraphina-materials.webp) | [![Pattern swatches for the Anointed Novitiate’s Vestments with controls for the torso, gloves and sleeves](docs/screenshots/seraphina-patterns.webp)](https://raw.githubusercontent.com/Starjadian/Driptide/main/docs/screenshots/seraphina-patterns.webp) |

## Install

**Updating from an earlier version?** Close Darktide and back up `%APPDATA%\Fatshark\Darktide\Driptide\`. Replace the old mod in Vortex and deploy, or replace the `mods/Driptide` folder manually. Keep a single `Driptide` entry in your load order.

1. Set up [Darktide Mod Loader](https://www.nexusmods.com/warhammer40kdarktide/mods/19) and [Darktide Mod Framework](https://www.nexusmods.com/warhammer40kdarktide/mods/8). Apply the loader patch.
2. Disable For the Drip and its dependent add-ons. Download the **player ZIP** linked above.
3. Choose one installation method below. If you use Extended Weapon Customization, load it before Driptide.

**Vortex** — Manage Darktide, choose **Mods → Install From File**, select `Driptide-0.20.1.zip`, enable it, deploy and check **Load Order**.

**Manual** — Extract the `Driptide` folder into the game's `mods` folder. Check that `mods/Driptide/Driptide.mod` exists. Add `Driptide` on its own line to `mods/mod_load_order.txt`.

## Open the editor

Load a character in the Mourningstar. Close any menus and type `/driptide` in chat. To set a hotkey, press **Esc → Mod Options → Driptide → Toggle Editor**.

Select **Outfits** to try a complete piece, or **Single Pieces** to swap individual parts. Choose a weapon and open **Skins** or **Trinkets**. The **Trinkets** tab appears when the weapon and skin have an attachment point. Use **Saved Looks → Save Current Look** to keep a favorite.

| Command | Action |
| --- | --- |
| `/driptide` | Open or close the editor |
| `/driptide_save` | Save a new look |
| `/driptide_refresh` | Reapply your current appearance |
| `/driptide_reset` | Restore equipped gear while keeping saved looks |

Looks are stored in `%APPDATA%\Fatshark\Darktide\Driptide\`. Back up this folder before updating. The [included guide](Driptide/README.txt) covers importing your own For the Drip 0.17.0 presets and uninstalling.

## Testing and known issues

The author tested 0.20.1 in Darktide. This build also passed Lua syntax checks and simulated tests for the catalog, weapon trinkets, skins, and saved looks. Vortex installation is unconfirmed. Some variants can look unfinished, some gear combinations can clip, and other weapon mods can interfere with melee skin refreshes.

## Credits

Driptide is an independent fork of [For the Drip by Adspartan](https://github.com/Adspartan/For_the_Drip). The original copyright notice and [MIT license](Driptide/LICENSE) are included. Claude and ChatGPT contributed code to this fork. The banner is an AI-generated illustration. This project is unaffiliated with Fatshark and Games Workshop.
