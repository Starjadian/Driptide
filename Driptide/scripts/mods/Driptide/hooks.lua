local mod = get_mod("Driptide")

local FixedFrame = require("scripts/utilities/fixed_frame")
local ItemPackage = require("scripts/foundation/managers/package/utilities/item_package")

local function is_local_player(player)
  return player ~= nil and player == Managers.player:local_player_safe(1)
end

local function is_current_character(profile)
  return profile ~= nil and profile.character_id ~= nil and profile.character_id == mod:persistent_table("data").character_id
end

-- shows the body parts that the gear normally hides
local function equip_shown_body_slots(func, extension, gear_slot_name)
  local equipment = extension._equipment

  for body_slot_name, slot_name in pairs(mod.body_slots) do
    local function should_equip()
      return not equipment[body_slot_name].item and mod:is_body_slot_shown(body_slot_name, equipment[gear_slot_name].item)
    end

    if slot_name == gear_slot_name and should_equip() then
      local body_item = mod:get_body_items(extension._player:profile().loadout)[body_slot_name]

      mod:load_item_packages(body_item, function()
        -- the player or the gear might have changed in the meantime
        if mod:get_visual_loadout_extension() == extension and should_equip() then
          func(extension, body_item, body_slot_name, FixedFrame.get_latest_fixed_time(), nil, false)
        end
      end)
    end
  end
end

mod:hook(CLASS.PlayerUnitVisualLoadoutExtension, "_equip_item_to_slot", function (func, self, item, slot_name, ...)
  -- the server can equip an item before the profile of the player has it, it tries again with the next correction
  if not item then
    return
  end

  -- the bots and other players also use this class when hosting (solo play for example)
  if not is_local_player(self._player) then
    return func(self, item, slot_name, ...)
  end

  local profile = self._player:profile()

  self._equipment_component._is_player = true
  self._Driptide_character_id = profile.character_id

  func(self, mod:get_custom_item(slot_name, item, profile.loadout), slot_name, ...)

  if slot_name == "slot_gear_upperbody" or slot_name == "slot_gear_lowerbody" then
    mod:pcall(equip_shown_body_slots, func, self, slot_name)
  end
end)

-- the server doesn't know about the body parts shown by the mod and would remove them
mod:hook(CLASS.PlayerUnitVisualLoadoutExtension, "server_correction_occurred", function(func, self, ...)
  local kept_slots = {}

  if is_local_player(self._player) then
    for body_slot_name, gear_slot_name in pairs(mod.body_slots) do
      local slot = self._equipment[body_slot_name]
      local is_unequipped_on_server = self._inventory_component[body_slot_name] == self.UNEQUIPPED_SLOT

      if slot.equipped and is_unequipped_on_server and mod:is_body_slot_shown(body_slot_name, self._equipment[gear_slot_name].item) then
        slot.equipped = false
        kept_slots[#kept_slots + 1] = slot
      end
    end
  end

  func(self, ...)

  for _, slot in ipairs(kept_slots) do
    slot.equipped = true
  end
end)


mod:hook(CLASS.MispredictPackageHandler, "destroy", function(func, self)
  for fixed_frame, items in pairs(self._pending_unloads) do
    for i = 1, #items do
      local item = items[i]

      if item then
        self:_unload_item_packages(item)
      end
    end
  end

  self._pending_unloads = nil
  self._loaded_packages = nil
end)

mod:hook(CLASS.MispredictPackageHandler, "item_unequipped", function(func, self,  item, fixed_frame)
  if item then
    func(self, item, fixed_frame or FixedFrame.get_latest_fixed_frame() or 1)
  end
end)

mod:hook(CLASS.MispredictPackageHandler, "_unload_item_packages", function(func, self, item)
  if not item then
    return
  end

  local mission = self._mission
  local dependencies = ItemPackage.compile_item_instance_dependencies(item, self._item_definitions, nil, mission)

  for package_name, _ in pairs(dependencies) do
    local loaded_packages = self._loaded_packages[package_name]

    if loaded_packages then
      local load_id = table.remove(loaded_packages, #loaded_packages)

      Managers.package:release(load_id)

      if table.is_empty(loaded_packages) then
        self._loaded_packages[package_name] = nil
      end
    end
  end
end)

mod:hook_safe(CLASS.PlayerUnitVisualLoadoutExtension, "wield_slot", function (self, slot_name)
  mod:apply_customization_to_back_weapons(self._unit, slot_name)
end)

-- weapon shown by the menus: inventory, forge..
mod:hook(CLASS.UIWeaponSpawner, "start_presentation", function(func, self, item, ...)
  local success, menu_item = mod:pcall(mod.get_menu_weapon, mod, item)

  return func(self, success and menu_item or item, ...)
end)

-- weapon preview miniature
mod:hook_safe(CLASS.UIWeaponSpawner, "_spawn_weapon", function(self, item, ...)
  -- the pictures of the editor show the skins without the colors of the player
  if mod:is_weapon_picture_item(item) then
    return
  end

  local type = item.item_type

  if type == "WEAPON_RANGED" then
    mod.apply_custom_material_override(self._weapon_spawn_data.link_unit, mod.current_slots_data.slot_secondary)
  elseif type == "WEAPON_MELEE" then
    mod.apply_custom_material_override(self._weapon_spawn_data.link_unit, mod.current_slots_data.slot_primary)
  end
end)



local function update_current_character()
  local player = Managers.player:local_player_safe(1)
  local character_id = player and player:character_id()

  -- the presets can't be loaded before the folder is known, they will be when all the mods are loaded
  if character_id and character_id ~= mod:persistent_table("data").character_id and mod:persistent_table("data").directory then
    mod:persistent_table("data").character_id = character_id
    mod:load_current_character_loadout()
    mod:reset_editor_nav_combos()
  end
end

mod:hook_safe(CLASS.PlayerManager, "add_player", function (self, player_class, channel_id, peer_id, local_player_id, profile, slot, account_id, ...)
  update_current_character()
end)

-- some mods can change the character without going back to the main menu
mod:hook_safe(CLASS.HumanPlayer, "set_profile", function (self, profile)
  update_current_character()
end)

mod:hook_safe(CLASS.StateMainMenu, "event_request_select_new_profile", function (self, profile)
  if profile.character_id then
    mod:persistent_table("data").character_id = profile.character_id
    mod:load_character_loadout(profile.character_id, true)
  end
end)

-- loadout of the character being spawned by a menu, only set for the current character
local customized_loadout = nil

mod:hook(CLASS.UIProfileSpawner, "_spawn_character_profile", function(func, self, profile, ...)
  if is_current_character(profile) then
    mod:persistent_table("data").breed = profile.archetype.breed
    mod:persistent_table("data").gender = profile.gender

    customized_loadout = profile.loadout
  end

  func(self, profile, ...)

  customized_loadout = nil
end)

mod:hook_require("scripts/utilities/profile_utils", function(instance)
  mod:hook(instance, "generate_visual_loadout", function(func, loadout, ...)
    local visual_loadout = func(loadout, ...)

    if loadout == customized_loadout then
      mod:pcall(mod.customize_visual_loadout, mod, visual_loadout, loadout)
    end

    return visual_loadout
  end)
end)

-- used when an item is changed while the character is already visible in a menu
mod:hook(CLASS.UIProfileSpawner, "_change_slot_items", function (func, self, changed_items, loadout, visual_loadout, ...)
  local spawn_data = self._loading_profile_data or self._character_spawn_data

  if spawn_data and is_current_character(spawn_data.profile) then
    -- the game loads the new items before it shows them
    local success, added_slots = mod:pcall(mod.customize_visual_loadout, mod, visual_loadout, loadout, true)

    for body_slot_name, _ in pairs(success and added_slots or {}) do
      if changed_items[mod.body_slots[body_slot_name]] and changed_items[body_slot_name] == nil then
        changed_items[body_slot_name] = loadout[body_slot_name]
      end
    end
  end

  return func(self, changed_items, loadout, visual_loadout, ...)
end)


mod:hook_safe(CLASS.LevelLoader, "_level_load_done_callback", function(self, item_definitions, ...)
  if self._level_name then
    mod:persistent_table("data").level_name = self._level_name
  end
end)

mod.on_game_state_changed = function(status, state_name)
  if state_name == "StateMainMenu" then
    if status == "enter" then
      mod:persistent_table("data").outside_main_screen = false
    else
      mod:persistent_table("data").outside_main_screen = true
    end
  end
end


mod:hook_safe(CLASS.CosmeticsVendorView, "on_enter", function(self)
  -- todo: allow preview when equipped on character
  mod:hook_disable(CLASS.UIWeaponSpawner, "_spawn_weapon")
  mod:hook_disable(CLASS.UIProfileSpawner, "_change_slot_items")

  mod:hook_disable(CLASS.UIProfileSpawner, "_spawn_character_profile")
end)

mod:hook_safe(CLASS.CosmeticsVendorView, "on_exit", function(self)
  mod:hook_enable(CLASS.UIWeaponSpawner, "_spawn_weapon")
  mod:hook_enable(CLASS.UIProfileSpawner, "_change_slot_items")

  mod:hook_enable(CLASS.UIProfileSpawner, "_spawn_character_profile")
end)

mod:hook_safe(CLASS.StoreItemDetailView, "on_enter", function(self)
  -- todo: allow preview when equipped on character
  mod:hook_disable(CLASS.UIWeaponSpawner, "_spawn_weapon")
  mod:hook_disable(CLASS.UIProfileSpawner, "_change_slot_items")

  mod:hook_disable(CLASS.UIProfileSpawner, "_spawn_character_profile")
end)

mod:hook_safe(CLASS.StoreItemDetailView, "on_exit", function(self)
  mod:hook_enable(CLASS.UIWeaponSpawner, "_spawn_weapon")
  mod:hook_enable(CLASS.UIProfileSpawner, "_change_slot_items")

  mod:hook_enable(CLASS.UIProfileSpawner, "_spawn_character_profile")
end)

mod:hook_safe(CLASS.StoreView, "on_enter", function(self)
  -- todo: allow preview when equipped on character
  mod:hook_disable(CLASS.UIWeaponSpawner, "_spawn_weapon")
  mod:hook_disable(CLASS.UIProfileSpawner, "_change_slot_items")

  mod:hook_disable(CLASS.UIProfileSpawner, "_spawn_character_profile")
end)

mod:hook_safe(CLASS.StoreView, "on_exit", function(self)
  mod:hook_enable(CLASS.UIWeaponSpawner, "_spawn_weapon")
  mod:hook_enable(CLASS.UIProfileSpawner, "_change_slot_items")

  mod:hook_enable(CLASS.UIProfileSpawner, "_spawn_character_profile")
end)
