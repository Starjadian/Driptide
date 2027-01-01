local mod = get_mod("Driptide")

local PlayerUnitVisualLoadout = require("scripts/extension_systems/visual_loadout/utilities/player_unit_visual_loadout")
local FixedFrame = require("scripts/utilities/fixed_frame")
local Promise = require("scripts/foundation/utilities/promise")
local MasterItems = require("scripts/backend/master_items")
local ItemPackage = require("scripts/foundation/managers/package/utilities/item_package")

mod.current_slots_data = {}
mod.character_presets = {}
mod.presets = {}
mod.presets_info =
{
  max_preset_id = 0,
  presets = {},
  character_presets = {}
}

mod.reset_visual_loadout = function()
  mod:reset_editor_nav_combos()

  mod.selected_unit_slot = "none"
  mod.selected_preset = "none"
  mod.selected_preset_name = ""
  mod.new_preset_name = ""

  mod:set_slots_data(mod:default_slot_data())
end

-- material in the format used by the presets
mod.apply_custom_material_override = function(unit, material)
  if material and next(material) then
    mod.apply_material_override(unit, mod:custom_preset_slot_to_material(material))
  end
end

mod.apply_material_override = function(unit, material_override_data)
  if material_override_data then
    mod:apply_override_item(unit, mod:create_override_item(material_override_data))
  end
end

mod.refresh_drip = function()
  mod:load_current_character_loadout()
  mod:refresh_all_gear_slots()
end

mod.get_slot_item = function(self, slot_name)
  local visual_loadout_extension = mod:get_visual_loadout_extension()

  if visual_loadout_extension then
    if slot_name == "slot_gear_head" then
      -- head gear is a face attachment
      local face_item = visual_loadout_extension._equipment.slot_body_face.item
      local attachment = face_item and face_item.attachments and face_item.attachments.slot_gear_head
      local head_gear = attachment and attachment.item

      if type(head_gear) == "table" and head_gear.name then
        return head_gear
      end
    end

    return visual_loadout_extension._equipment[slot_name].item
  end

  -- the player is dead or isn't spawned yet
  local profile = mod:get_current_profile()

  return profile and profile.loadout[slot_name]
end

mod.save_material_override_to_selected_slot = function(self, material_name)
  local item = mod:get_slot_item(mod.selected_unit_slot)

  if item and not mod.current_slots_data.gear_customization_data[item.name] then
    mod:load_slot_data(mod.selected_unit_slot)
  end

  local data = item and mod.current_slots_data.gear_customization_data[item.name]

  if data then
    if data.custom_attachment_mats then
      for _, attach_data in pairs(data.attachments) do
        if attach_data.is_visible and attach_data.customize then
          -- the last material has priority over the other ones
          local material_overrides = {}

          for _, name in ipairs(attach_data.material_overrides or {}) do
            if name ~= material_name then
              material_overrides[#material_overrides + 1] = name
            end
          end

          material_overrides[#material_overrides + 1] = material_name
          attach_data.material_overrides = material_overrides

          -- the colors of its areas would hide a new color
          if table.array_contains(mod.color_materials, material_name) then
            attach_data.area_colors = nil
          end
        end
      end
    else
      local material = mod.item_material_overrides[material_name]

      if material then
        mod.save_material_override_to_slot(mod.selected_unit_slot, material)
      end
    end

    mod:refresh_slot(mod.selected_unit_slot)
  end
end

mod.get_slot_units = function(self, slot_name)
  local units = {}
  local visual_loadout_extension = mod:get_visual_loadout_extension()

  if not visual_loadout_extension then
    return units
  end

  local face_attachments = visual_loadout_extension._equipment.slot_body_face.attachment_id_lookup_3p

  if slot_name == "slot_gear_head" and face_attachments and face_attachments.slot_gear_head then
    -- head gear is a face attachment for most of the classes
    units[1] = face_attachments.slot_gear_head
  else
    local slot = visual_loadout_extension._equipment[slot_name]
    local unit_1p, unit_3p = visual_loadout_extension:unit_and_attachments_from_slot(slot_name)

    units[#units + 1] = unit_1p
    units[#units + 1] = unit_3p
    -- dummy are from the weapon customization mod, to display the weapons on the back of players
    units[#units + 1] = slot.dummy
    units[#units + 1] = slot.dummy1
    units[#units + 1] = slot.dummy2
  end

  return units
end

mod.apply_mat_to_slot = function(slot_name, material_name)
  if slot_name == mod.selected_unit_slot then
    mod:save_material_override_to_selected_slot(material_name)
  else
    local material = mod.item_material_overrides[material_name]

    if material then
      mod.save_material_override_to_slot(slot_name, material)

      for _, unit in ipairs(mod:get_slot_units(slot_name)) do
        mod.apply_material_override(unit, material)
      end
    end
  end
end

mod.apply_customization_to_back_weapons = function(self, unit, slot_name)
  if unit and ScriptUnit.has_extension(unit, "visible_equipment_system") then
    local visible_equipment_extension = ScriptUnit.extension(unit, "visible_equipment_system")

    if visible_equipment_extension.equipment then
      local slot = visible_equipment_extension.equipment[slot_name]

      if slot and visible_equipment_extension.dummy_units[slot] then
        local dummies = visible_equipment_extension.dummy_units[slot]

        mod.apply_custom_material_override(dummies.base, mod.current_slots_data[slot_name])
        mod.apply_custom_material_override(dummies.dummy1, mod.current_slots_data[slot_name])
        mod.apply_custom_material_override(dummies.dummy2, mod.current_slots_data[slot_name])

        return true
      end
    end
  end

  return false
end

local body_slot_masks =
{
  slot_body_torso = "mask_torso_item",
  slot_body_arms = "mask_arms_item",
  slot_body_legs = "mask_legs_item",
}

-- some masks have properties that the other ones don't replace, use new body parts when the mask changes
local function renew_masked_body_slots(visual_loadout_extension, gear_slot_name, previous_gear_item)
  local equipment = visual_loadout_extension._equipment
  local gear_item = equipment[gear_slot_name].item

  for body_slot_name, slot_name in pairs(mod.body_slots) do
    local body_item = equipment[body_slot_name].item
    local mask_field = body_slot_masks[body_slot_name]

    if slot_name == gear_slot_name and body_item and (previous_gear_item[mask_field] or "") ~= (gear_item[mask_field] or "") then
      visual_loadout_extension:_unequip_item_from_slot(body_slot_name, false, FixedFrame.get_latest_fixed_frame(), false)
      visual_loadout_extension:_equip_item_to_slot(body_item, body_slot_name, FixedFrame.get_latest_fixed_time(), nil, false)
    end
  end
end

-- The outline of the dog is only applied to what it wears when it appears.
local function renew_companion_outline(companion_unit)
  if not (companion_unit and Managers.state.extension:has_system("outline_system") and ScriptUnit.has_extension(companion_unit, "outline_system")) then
    return
  end

  local outline_system = Managers.state.extension:system("outline_system")

  if outline_system:has_outline(companion_unit, "owned_companion") then
    outline_system:remove_outline(companion_unit, "owned_companion")
    outline_system:add_outline(companion_unit, "owned_companion")
  end
end

-- The player can still have the body of the previous character after changing it, its gear must not be replaced by the
-- gear of the new one.
local function is_equipped(visual_loadout_extension, slot_name, item)
  local equipped_item = visual_loadout_extension._equipment[slot_name].item
  local character_id = visual_loadout_extension._player:profile().character_id

  return equipped_item ~= nil and equipped_item.name == item.name and visual_loadout_extension._Driptide_character_id == character_id
end

-- Only the units of a weapon are replaced. Equipping it like the game does would also refill its ammo and interrupt what
-- the player is doing.
local function replace_weapon_units(visual_loadout_extension, item, slot_name)
  local weapon_extension = visual_loadout_extension._weapon_extension
  local weapon = weapon_extension._weapons[slot_name] or {}
  local slot = visual_loadout_extension._equipment[slot_name]
  local equipped_t = slot.equipped_t
  local is_wielded = visual_loadout_extension._locally_wielded_slot == slot_name

  if is_wielded then
    visual_loadout_extension:_unwield_slot(slot_name)
  end

  -- the part of the game that isn't about the look doesn't know that something happens
  visual_loadout_extension._weapon_extension =
  {
    on_wieldable_slot_unequipped = function() end,
    on_wieldable_slot_equipped = function(_, _, _, unit_1p, fx_sources)
      weapon.weapon_unit = unit_1p
      weapon.fx_sources = fx_sources
    end,
  }

  -- like when the server corrects something, the network isn't used
  local function equip_again()
    if visual_loadout_extension._fx_sources[slot_name] then
      visual_loadout_extension:_unequip_item_from_slot(slot_name, true, FixedFrame.get_latest_fixed_frame(), false)
    elseif slot.equipped then
      -- something failed before the weapon was completely equipped, there are only a few units to remove
      visual_loadout_extension._equipment_component:unequip_item(slot)
    end

    visual_loadout_extension:_equip_item_to_slot(item, slot_name, FixedFrame.get_latest_fixed_time(), nil, true)
  end

  local success, message = pcall(equip_again)

  -- the player can't stay without a weapon, its own look always works
  if not success then
    mod.current_slots_data.weapon_skins[item.name] = nil
    mod:save_current_loadout()

    pcall(equip_again)
  end

  visual_loadout_extension._weapon_extension = weapon_extension
  slot.equipped_t = equipped_t

  if is_wielded and slot.equipped then
    visual_loadout_extension:_wield_slot(slot_name)
  end

  if not success then
    error(message, 0)
  end

  if Managers.state.extension:has_system("outline_system") then
    Managers.state.extension:system("outline_system"):trigger_outline_update(visual_loadout_extension._unit)
  end
end

local refreshing_slots = {}

-- equips the original item again, the customization is applied by the hooks when the game equips it
mod.refresh_slot = function(self, slot_name)
  local visual_loadout_extension = mod:get_visual_loadout_extension()

  if not visual_loadout_extension then
    return
  end

  -- temp fix: refreshing the melee weapon with weapon customization can cause a crash
  if slot_name == "slot_primary" and mod.weapon_customization then
    return
  end

  local visual_loadout = visual_loadout_extension._player:profile().visual_loadout

  -- head gear is a face attachment for most of the classes
  if slot_name == "slot_gear_head" and not visual_loadout[slot_name] then
    slot_name = "slot_body_face"
  end

  -- the pending refresh will use the latest changes
  if refreshing_slots[slot_name] == visual_loadout_extension then
    return
  end

  local item = visual_loadout[slot_name]

  if item and is_equipped(visual_loadout_extension, slot_name, item) then
    local is_weapon = mod:is_weapon_slot(slot_name)
    local skin = mod:get_skin(slot_name, item)

    local promise = mod:load_item_packages(skin and mod:make_skinned_item(item, skin) or item, function()
      refreshing_slots[slot_name] = nil

      -- the player might have been removed in the meantime
      if mod:get_visual_loadout_extension() == visual_loadout_extension then
        local latest_item = visual_loadout_extension._player:profile().visual_loadout[slot_name]

        if latest_item == item and is_equipped(visual_loadout_extension, slot_name, item) then
          if is_weapon then
            replace_weapon_units(visual_loadout_extension, item, slot_name)

            return
          end

          local previous_item = visual_loadout_extension._equipment[slot_name].item

          PlayerUnitVisualLoadout.equip_item_to_slot(visual_loadout_extension._unit, item, slot_name, nil, FixedFrame.get_latest_fixed_time())
          renew_masked_body_slots(visual_loadout_extension, slot_name, previous_item)

          if slot_name == "slot_companion_gear_full" then
            renew_companion_outline(visual_loadout_extension._equipment[slot_name].unit_3p)
          end
        end
      end
    end)

    refreshing_slots[slot_name] = promise and visual_loadout_extension or nil
  end
end

mod.refresh_all_gear_slots = function()
  mod:refresh_slot("slot_body_face")
  mod:refresh_slot("slot_gear_head")
  mod:refresh_slot("slot_gear_upperbody")
  mod:refresh_slot("slot_gear_lowerbody")
  mod:refresh_slot("slot_gear_extra_cosmetic")

  if mod:is_slot_available("slot_companion_gear_full") then
    mod:refresh_slot("slot_companion_gear_full")
  end

  local player = Managers.player:local_player_safe(1)

  if player then
    mod:apply_customization_to_back_weapons(player.player_unit, "slot_primary")
    mod:apply_customization_to_back_weapons(player.player_unit, "slot_secondary")
  end
end

-- replaces the whole customization
mod.set_slots_data = function(self, data)
  local previous_data = mod.current_slots_data

  mod.current_slots_data = mod:validate_slots_data(table.clone(data))
  mod:save_current_loadout()
  mod:refresh_all_gear_slots()

  -- the companion was already refreshed with the gear
  for _, slot_name in ipairs({ "slot_primary", "slot_secondary" }) do
    local item = mod:get_slot_item(slot_name)
    local has_new_skin = item and mod:get_skin_name(previous_data, slot_name, item) ~= mod:get_skin_name(mod.current_slots_data, slot_name, item)

    if has_new_skin or next(previous_data[slot_name] or {}) or next(mod.current_slots_data[slot_name]) then
      mod:refresh_slot(slot_name)
    end
  end
end

mod.reset_slot = function(self, slot_name)
  mod:reset_editor_nav_combos()

  local was_customized = next(mod.current_slots_data[slot_name] or {}) ~= nil

  mod.current_slots_data[slot_name] = {}

  local gear_customization_data = mod.current_slots_data.gear_customization_data

  for item_name, custom_data in pairs(gear_customization_data) do
    if custom_data.slot == slot_name then
      gear_customization_data[item_name] = nil
      was_customized = true
    end
  end

  local item = mod:has_skins(slot_name) and mod:get_slot_item(slot_name)

  if item and mod:get_skin_name(mod.current_slots_data, slot_name, item) then
    mod:set_skin_name(slot_name, item, nil)
    was_customized = true
  end

  if was_customized then
    mod:refresh_slot(slot_name)
  end

  mod:save_current_loadout()
end

mod:command("driptide", "Open or close the Driptide editor", function()
  mod.toggle_ui()
end)

mod:command("driptide_save", "Save the current gear customization preset", function()
  mod:save_current_look()
end)

mod:command("driptide_refresh", "Re-apply the current preset to your gear", function()
  mod:refresh_drip()
end)

mod:command("driptide_reset", "Remove all customization from your gear", function()
  mod:reset_visual_loadout()
end)

mod.weapon_customization = nil

mod.on_all_mods_loaded = function()
  mod:setup_output_folder()

  if not mod:persistent_table("data").head_gear_name then
    mod:persistent_table("data").head_gear_name = ""
  end

  mod.weapon_customization = get_mod("weapon_customization")

  if mod:get("preview_attachments") == nil then
    mod:set("preview_attachments", true)
  end

  if mod:get("apply_masks_on_change") == nil then
    mod:set("apply_masks_on_change", true)
  end

  mod:reset_editor_nav_combos()
  mod.current_version = "0.19.1"
  mod:parse_changelogs()

  -- wait for the game to load its items
  Promise.until_value_is_true(function()
    return mod:update_material_lists()
  end):next(function()
    mod:load_presets_v2()

    for _, character_id in ipairs(table.keys(mod.presets_info.character_presets)) do
      mod:load_character_loadout(character_id, false)
    end

    mod:refresh_drip()
  end):catch(function(error)
    mod:error("Failed to load the presets: %s", type(error) == "table" and error.message or error)
  end)
end

mod._loaded_packages = {}

-- loads a package and keeps it loaded, returns false if it's not in the game files
mod.load_package = function(self, package_name)
  if (not package_name) or package_name == "" then
    return false
  end

  if not mod._loaded_packages[package_name] then
    if not (Managers.package:package_is_known(package_name) or Application.can_get_resource("package", package_name)) then
      return false
    end

    mod._loaded_packages[package_name] = Managers.package:load(package_name, "Driptide", nil, true)
  end

  return true
end

-- requests the package if needed
mod.is_package_loaded = function(self, package_name)
  return mod:load_package(package_name) and Managers.package:has_loaded(package_name)
end

-- some of the resources used by the items (icons) don't have their own package
local function load_item_packages(item)
  local packages = {}

  for package_name, _ in pairs(ItemPackage.compile_item_instance_dependencies(item, MasterItems.get_cached(), nil, nil)) do
    if mod:load_package(package_name) then
      packages[package_name] = true
    end
  end

  return packages
end

local function are_packages_loaded(packages)
  for package_name, _ in pairs(packages) do
    if not Managers.package:has_loaded(package_name) then
      return false
    end
  end

  return true
end

-- also makes sure that the packages can't be unloaded by the game while the mod uses them
mod.is_item_loaded = function(self, item)
  return are_packages_loaded(load_item_packages(item))
end

mod.load_item_packages = function(self, item, callback)
  if not item then
    return
  end

  local packages = load_item_packages(item)
  local promise = Promise.until_value_is_true(function()
    return are_packages_loaded(packages)
  end)

  if callback then
    -- promises hide the errors of their callbacks
    return promise:next(function()
      mod:pcall(callback)
    end)
  else
    return promise
  end
end

mod.attachment_per_slot_per_breed = nil
mod.attachments_per_breed = nil
-- names of the gear: breed -> slot -> list
mod.gear_per_slot_per_breed = nil
mod.is_fetching_attachments = false

-- only owned gear
mod.fetch_all_gear = function()
  return Managers.data_service.gear:fetch_gear():next(function (gear_list)
    local items = {}

    for gear_id, gear in pairs(gear_list) do
      items[#items+1] = MasterItems.get_item_instance(gear, gear_id)
    end

    return items
  end)
end

mod.fetch_avaiable_attachment_per_slot_per_breed = function()
  mod.is_fetching_attachments = true

  mod:fetch_listed_gear():next(function(items)
    local data = {}
    local gear_names = {}
    local already_checked = {}
    local already_added = {}

    for k, item in pairs(items) do
      local name = item.name

      if not already_checked[name] then
        already_checked[name] = true

        for i, breed in pairs(item.breeds or {}) do
          if not data[breed] then
            data[breed] = {}
            gear_names[breed] = {}
            already_added[breed] = {}
          end

          for j, slot in pairs(item.slots or {}) do
            local actual_slot = slot

            if slot == "slot_body_face" then
              actual_slot = "slot_gear_head"
            end
            if slot == "slot_gear_arms" or slot == "slot_gear_gloves" or slot == "slot_body_torso" or slot == "slot_body_arms" or slot == "slot_gear_torso" then
              actual_slot = "slot_gear_upperbody"
            end
            if slot == "slot_gear_legs" or slot == "slot_gear_shoes" then
              actual_slot = "slot_gear_lowerbody"
            end

            if not data[breed][actual_slot] then
              data[breed][actual_slot] = {}
              gear_names[breed][actual_slot] = {}
              already_added[breed][actual_slot] = {}
            end

            table.insert(gear_names[breed][actual_slot], name)

            local t = data[breed][actual_slot]
            local t_add = already_added[breed][actual_slot]

            local no_item_attachments = true

            if item.attachments and table.size(item.attachments) > 0 then
              for n, attachment in pairs(item.attachments or {}) do
                local att_name = ""

                if attachment.item and type(attachment.item) == "string" then
                  att_name = attachment.item
                elseif attachment.item and attachment.item.name then
                  att_name = attachment.item.name
                end

                if att_name and att_name ~= "" then
                  no_item_attachments = false

                  if not t_add[att_name] then
                    t[#t + 1] = att_name
                    t_add[att_name] = true
                  end
                end
              end
            end

            -- full items causes issues as they can't be used as attachments
            if (not t_add[item.name]) and no_item_attachments then
              -- those don't have any sub attachments but are still causing issues
              if (not string.contains_any(item.name, "empty_", "preview_")) then
                t[#t + 1] = item.name
                t_add[item.name] = true
              end
            end
          end
        end
      end
    end

    for breed, breed_data in pairs(data) do
      for slot, slot_data in pairs(breed_data) do
        table.sort(data[breed][slot], function(a, b) return a:lower() < b:lower() end)
      end
    end

    mod.attachment_per_slot_per_breed = table.clone(data)
    mod.gear_per_slot_per_breed = gear_names
    mod.is_fetching_attachments = false
  end):catch(function(error)
    -- tries again the next time the editor is opened
    mod.is_fetching_attachments = false
    mod:warning("Failed to fetch the gear: %s", type(error) == "table" and error.message or error)
  end)
end


mod:io_dofile("Driptide/scripts/mods/Driptide/file_io")
mod:io_dofile("Driptide/scripts/mods/Driptide/utils")
mod:io_dofile("Driptide/scripts/mods/Driptide/material_overrides")
mod:io_dofile("Driptide/scripts/mods/Driptide/hooks")
mod:io_dofile("Driptide/scripts/mods/Driptide/data")
mod:io_dofile("Driptide/scripts/mods/Driptide/outfits")
mod:io_dofile("Driptide/scripts/mods/Driptide/weapon_skins")
mod:io_dofile("Driptide/scripts/mods/Driptide/companion_skins")
mod:io_dofile("Driptide/scripts/mods/Driptide/drip_editor")
mod:io_dofile("Driptide/scripts/mods/Driptide/drip_editor_utils")
mod:io_dofile("Driptide/scripts/mods/Driptide/gear_customization")
mod:io_dofile("Driptide/scripts/mods/Driptide/presets")
mod:io_dofile("Driptide/scripts/mods/Driptide/release/changelogs_ui")
mod:io_dofile("Driptide/scripts/mods/Driptide/editor/editor")

mod.current_slots_data = mod:default_slot_data()
