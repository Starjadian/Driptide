local mod = get_mod("Driptide")

local MasterItems = require("scripts/backend/master_items")

--------------------
-- slot_weapon_skin

mod.color_materials = {}
mod.pattern_materials = {}
mod.gear_materials = {}
mod.decal_materials = {}

mod.all_slots =
{
  "slot_gear_head",
  "slot_gear_upperbody",
  "slot_gear_lowerbody",
  "slot_gear_extra_cosmetic",
  "slot_primary",
  "slot_secondary",
  "slot_companion_gear_full"
}

-- those don't have the extra options of the other slots, the whole item uses the same materials
mod.material_only_slots =
{
  slot_primary = true,
  slot_secondary = true,
  slot_companion_gear_full = true,
}

mod.customizable_slots =
{
  "none",
  "slot_gear_head",
  "slot_gear_upperbody",
  "slot_gear_lowerbody",
  "slot_gear_extra_cosmetic",
}

mod.face_masks = {}
mod.human_hair_masks = {}
mod.human_face_hair_masks = {}
mod.ogryn_hair_masks = {}
mod.ogryn_face_hair_masks = {}

mod.masks_per_slots = {}
mod.available_colors = {}
mod.available_colors_textures = {}

local decal_table =
{
  decal_atlas_o_brawler_lugger_01 = "content/textures/gear_decals/decal_atlas_o_brawler_lugger_01",
  decal_atlas_cadia_01 = "content/textures/gear_decals/decal_atlas_cadia_01",
  decal_atlas_ogryn_01 = "content/textures/gear_decals/decal_atlas_ogryn_01",
  decal_atlas_psyker_02 = "content/textures/gear_decals/decal_atlas_psyker_02",
  decal_atlas_npc_01 = "content/textures/gear_decals/decal_atlas_npc_01",
  decal_atlas_zealot_01 = "content/textures/gear_decals/decal_atlas_zealot_01",
  decal_atlas_v_leader_grunt_01 = "content/textures/gear_decals/decal_atlas_v_leader_grunt_01",
  decal_atlas_christmas_01 = "content/textures/gear_decals/decal_atlas_christmas_01",
  decal_atlas_death_korps_of_krieg_01 = "content/textures/gear_decals/decal_atlas_death_korps_of_krieg_01",
  decal_atlas_veteran_01 = "content/textures/gear_decals/decal_atlas_veteran_01",
  decal_atlas_zola = "content/textures/gear_decals/decal_atlas_zola",
  decal_atlas_veteran_02 = "content/textures/gear_decals/decal_atlas_veteran_02",
  decal_atlas_d7 = "content/textures/gear_decals/decal_atlas_d7",
  decal_atlas_psyker_01 = "content/textures/gear_decals/decal_atlas_psyker_01",
  decal_atlas_special_events_01 = "content/textures/gear_decals/decal_atlas_special_events_01",
  decal_atlas_hive_scum_01 = "content/textures/gear_decals/decal_atlas_hive_scum_01",
  decal_atlas_steel_legion_01 = "content/textures/gear_decals/decal_atlas_steel_legion_01",
  decal_atlas_skulls_edition = "content/textures/gear_decals/decal_atlas_skulls_edition",
  decal_atlas_holidays_01 = "content/textures/gear_decals/decal_atlas_holidays_01",
  decal_atlas_z_preacher_maniac_01 = "content/textures/gear_decals/decal_atlas_z_preacher_maniac_01",
  decal_atlas_moebian_01 = "content/textures/gear_decals/decal_atlas_moebian_01",
  decal_atlas_ogryn_02 = "content/textures/gear_decals/decal_atlas_ogryn_02",
  decal_atlas_holidays_02 = "content/textures/gear_decals/decal_atlas_holidays_02",
  decal_atlas_p_biomancer_protector_01 = "content/textures/gear_decals/decal_atlas_p_biomancer_protector_01"
}
local decal_material_types =
{
  false,
  "coated",
  "oxidized"
}

-- ... = filters
mod.filter_masks = function(self, input, default_mask, ...)
  local masks = {}

  for k,v in pairs(input) do
    if (not string.match(k, "debug")) and k ~= default_mask and string.starts_with_any(k, ...) then
      table.insert(masks, k)
    end
  end

  table.sort(masks)
  table.insert(masks, 1, default_mask)

  return masks
end

-- names of the overrides of a category, without the ones the game doesn't have the textures of
local function get_names(category)
  local names = {}

  for name, item in pairs(mod:get_override_category(category)) do
    if (not string.match(name, "debug")) and mod:is_override_available(item) then
      names[#names + 1] = name
    end
  end

  table.sort(names)

  return names
end

local function add_available_colors(category)
  for _, item in pairs(mod:get_override_category(category)) do
    if mod:is_override_available(item) then
      for _, data in pairs(item.texture_material_overrides) do
        local index = mod:shorten_item_name(data.texture)

        if index ~= "" and not mod.available_colors_textures[index] then
          table.insert(mod.available_colors, index)
          mod.available_colors_textures[index] = data.texture
        end
      end
    end
  end
end

local listed_items = nil

-- Fills the lists used by the editor with everything that's in the game, new colors, materials, patterns and masks are
-- added automatically. Returns false while the game is still loading its items.
mod.update_material_lists = function(self)
  if not mod:get_override_category("gear_colors") then
    return false
  end

  if listed_items == MasterItems.get_cached() then
    return true
  end

  listed_items = MasterItems.get_cached()

  mod.color_materials = get_names("gear_colors")
  mod.gear_materials = get_names("gear_materials")
  mod.pattern_materials = get_names("gear_patterns")
  mod.decal_materials = get_names("player_gear_decals")

  local body_masks = {}

  for name, item in pairs(mod:get_override_category("player_base_body_mask")) do
    body_masks[name] = item
  end

  for name, item in pairs(mod.custom_masks) do
    body_masks[name] = item
  end

  mod.masks_per_slots["slot_body_torso"] = mod:filter_masks(body_masks, "mask_default", "mask_torso_")
  mod.masks_per_slots["slot_body_arms"] = mod:filter_masks(body_masks, "mask_default", "mask_arms_", "mask_hands", "mask_upperarms", "mask_half_upperarms")
  mod.masks_per_slots["slot_body_legs"] = mod:filter_masks(body_masks, "mask_default", "mask_legs", "mask_feet", "mask_left_lower_leg")

  local face_masks = {}

  for name, item in pairs(mod:get_override_category("player_face_mask")) do
    -- those are for the accessories attached to the face, they don't use the same field
    if not string.starts_with(name, "mask_accessory_") then
      face_masks[name] = item
    end
  end

  mod.face_masks = mod:filter_masks(face_masks, "mask_face_none", "mask_")

  local hair_masks = mod:get_override_category("player_hair_headgear_mask")

  mod.human_hair_masks = mod:filter_masks(hair_masks, "hair_no_mask", "hair_")
  mod.ogryn_hair_masks = mod:filter_masks(hair_masks, "hair_no_mask", "ogryn_hair_")
  mod.human_face_hair_masks = mod:filter_masks(hair_masks, "facial_hair_no_mask", "facial_hair_")
  mod.ogryn_face_hair_masks = mod:filter_masks(hair_masks, "facial_hair_no_mask", "ogryn_facial_hair_")

  mod.available_colors = {}
  mod.available_colors_textures = {}

  add_available_colors("gear_colors")
  add_available_colors("player_hair_colors")

  table.sort(mod.available_colors)

  mod:reset_editor_nav_combos()

  return true
end

-- material used to change the color of the hair, nil if the color doesn't exist
mod.get_hair_color_material = function(self, color)
  local texture = color and mod.available_colors_textures[color]

  if not texture then
    return nil
  end

  -- the colors made for the hair have more than a texture
  for name, _ in pairs(mod:get_override_category("player_hair_colors") or {}) do
    local material = mod.item_material_overrides[name]
    local hair_color_gradient = material.texture_overrides.hair_color_gradient

    if hair_color_gradient and hair_color_gradient.resource == texture then
      return material
    end
  end

  return
  {
    texture_overrides =
    {
      hair_color_gradient = { resource = texture }
    }
  }
end
