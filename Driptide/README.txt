DRIPTIDE   /   0.20.1 BETA
A local wardrobe, weapon, trinket and companion skin editor for
Warhammer 40,000: Darktide
-----------------------------------------------------------------------

GET STARTED
In the Mourningstar, close other menus and type /driptide in chat.
For a hotkey, go to Mod Options > Driptide > Toggle Editor and bind a key.
The editor has no default key. Drag the preview to turn and scroll to zoom.

Select an outfit slot on the left. Browse Outfits or open Single Pieces to
mix compatible parts. For weapons, pick Primary Weapon or Secondary Weapon
and open Skins or Trinkets. With an Arbitrator or a Skitarius, pick Companion
to change the look of the dog or of the Servo-Skull.

Colors paints a whole item, one of its pieces, or a single area of a piece,
like the shirt under a coat. Point at a piece or an area and it lights up on
your character. Only the areas that the game can color are listed.

Name a favorite under Saved Looks > Save Current Look.
Use Wear to bring it back. Reset Everything keeps your saved looks.

WHAT CHANGES
Driptide changes your appearance on your client. Other players should see
your regular equipment. Your inventory, penances, class access and weapon
stats stay the same. This download contains scripts and metadata only.

The editor lists compatible outfits, pieces, weapon skins, trinkets and
companion skins from all sources, including the Aquila store, DLC, events
and penances. You can also browse unnamed, NPC and unreleased variants
that the game has on disk. Some may look unfinished or share a model.

Search by name or source. Try "npc" or "unreleased" to find items with
those tags. Single Pieces starts on Any Kind. Choose Same Kind to narrow
the list. The editor also lists available debug colors, materials, patterns
and masks.

Outfits still need to fit the character's body. Skins must match the
weapon or companion model. The Trinkets tab needs an attachment point on
the selected weapon and skin. Missing resources can limit what appears.

This is an unofficial beta. Public use of unowned premium appearances has
not been cleared by Fatshark. Review the modding policy before using it.
https://forums.fatsharkgames.com/t/darktide-modding-policy/75407/1

REQUIREMENTS
Install these first, following the current instructions on each page.
Darktide Mod Loader (DML)
https://www.nexusmods.com/warhammer40kdarktide/mods/19
Darktide Mod Framework (DMF)
https://www.nexusmods.com/warhammer40kdarktide/mods/8

Close Darktide before changing mods. Disable For the Drip and its add-ons
before installing. Driptide runs independently of the original mod.

INSTALL WITH VORTEX
1. In Games, manage Darktide. Make sure the Darktide extension is enabled.
2. In Mods, choose Install From File and select Driptide-0.20.1.zip, or use
   Mod Manager Download on the Driptide page if available.
3. Enable the mod and click Deploy Mods. Check that Driptide is enabled
   under Load Order. If using Extended Weapon Customization, load it first.
4. Check that the mod loader patch has been applied. After a Darktide update,
   reapply the patch with the loader or the Vortex dashboard tool.

INSTALL MANUALLY
1. Extract the Driptide folder directly into your game's mods folder.
   The entry file should be Darktide\mods\Driptide\Driptide.mod.
2. Add the following on its own line to mods\mod_load_order.txt, keeping
   other entries intact and placing it after weapon_customization if present.

Driptide

3. Save the file and start the game with the loader patched.

CHAT COMMANDS
/driptide          Open or close the editor
/driptide_save     Save your current look as a new preset
/driptide_refresh  Reapply the current character's appearance
/driptide_reset    Restore the equipped appearance and keep saved looks

SAVED LOOKS
The current appearance is tracked per character. Named looks can be used
on other characters where the pieces fit. The default Windows folder is
%APPDATA%\Fatshark\Darktide\Driptide\

To bring over your own 0.17.0 presets, close the game and back up the old
folder first. Copy presets_info.lua and all preset_*.lua files together
from %APPDATA%\Fatshark\Darktide\for_the_drip\ into an empty Driptide
folder at the location above. Create the folder if needed. If you changed
your old preset directory, copy from that location instead. Do not merge
two existing sets or replace a folder with unsaved changes. Keep the backup.
Driptide reads saved table data only. Hand-written Lua scripts are unsupported.

TROUBLESHOOTING
- No editor? Close the other menus, load a character and wait for game
  items to finish loading. Check the patch and load order first. You can
  switch to Use the old editor in Mod Options for basic troubleshooting.
- Missing item? Check the selected slot, character, weapon and search text.
  Unavailable game resources and incompatible skins may be filtered out.
- Clipping? Adjust Fit or Body & Hair, then try another combination.
- Stuck weapon appearance? Try /driptide_refresh. Test again with other
  weapon or appearance mods disabled, especially Extended Weapon Customization.
- Support requests belong on the Driptide page. Include game and mod versions,
  character class, item name, steps, and a short log excerpt with personal
  information removed. Avoid posting complete logs or account details.

UPDATE OR REMOVE
Close the game and back up presets. Use Vortex to replace or remove Driptide
and deploy the change. For a manual update, replace the Driptide mod folder.
For a manual uninstall, remove the folder and its Driptide load-order line.
Saved looks stay in AppData. Only delete them if you want to lose those looks.
There is no in-game updater.

CREDITS
Driptide is an independent fork of For the Drip by Adspartan.
https://github.com/Adspartan/For_the_Drip
Copyright (c) 2024 Adspartan. See the included MIT LICENSE.
Claude and ChatGPT contributed code to this fork. ChatGPT also prepared
release materials. This project is unaffiliated with Fatshark or Games Workshop.
