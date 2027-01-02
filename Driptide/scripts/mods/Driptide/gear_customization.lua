local mod = get_mod("Driptide")

local MasterItems = require("scripts/backend/master_items")
local ProfileUtils = require("scripts/utilities/profile_utils")

local EMPTY_UNIT = "content/characters/empty_item/empty_item"
local EMPTY_BACKPACK = "content/items/characters/player/human/backpacks/empty_backpack"
local HUMAN_GEAR_RIG = "content/characters/player/human/third_person/base_gear_rig"
local OGRYN_GEAR_RIG = "content/characters/player/ogryn/third_person/base_gear_rig"

-- name in the mod -> field used by the game and category of the masks
local MASKS =
{
  slot_gear_head =
  {
    mask_face = { field = "mask_face_item", category = "player_face_mask" },
    mask_hair = { field = "mask_hair_item", category = "player_hair_headgear_mask" },
    mask_facial_hair = { field = "mask_facial_hair_item", category = "player_hair_headgear_mask" },
  },
  slot_gear_upperbody =
  {
    mask_torso = { field = "mask_torso_item", category = "player_base_body_mask" },
    mask_arms = { field = "mask_arms_item", category = "player_base_body_mask" },
  },
  slot_gear_lowerbody =
  {
    mask_legs = { field = "mask_legs_item", category = "player_base_body_mask" },
  },
}

-- name in the mod -> body slot hidden by the gear
local HIDDEN_SLOTS =
{
  slot_gear_head =
  {
    hide_hair = "slot_body_hair",
    hide_beard = "slot_body_face_hair",
  },
  slot_gear_upperbody =
  {
    hide_body = "slot_body_torso",
    hide_arms = "slot_body_arms",
  },
  slot_gear_lowerbody =
  {
    hide_legs = "slot_body_legs",
  },
}

-- body slot -> gear slot that can hide it
mod.body_slots =
{
  slot_body_torso = "slot_gear_upperbody",
  slot_body_arms = "slot_gear_upperbody",
  slot_body_legs = "slot_gear_lowerbody",
}

local function as_table(value)
  return type(value) == "table" and value or {}
end

local function get_gear_data(item)
  local gear_customization_data = mod.current_slots_data.gear_customization_data

  return item and gear_customization_data and gear_customization_data[item.name]
end

mod.remove_custom_attachment = function(self, item_name, attachment_name, attach_item_name)
  local item_customization = mod.current_slots_data.gear_customization_data[item_name]

  if item_customization and item_customization.attachments and item_customization.attachments[attach_item_name] then
    local id = tonumber(string.split(attachment_name, "_")[2]) or 0
    local attachments = {}

    for item, data in pairs(item_customization.attachments) do
      local i = tonumber(string.split(data.name, "_")[2]) or 0

      if i > id then
        data.name = "attachment_"..(i-1)
      end

      if i ~= id then
        attachments[item] = table.clone(data)
      end
    end

    item_customization.attachments = attachments


    return true
  end

  return false
end

-- the game also hides the beard and eyebrows when one of the attachments has to
local function has_attachment_with(item, field)
  for _, attachment in pairs(as_table(item.attachments)) do
    local attachment_item = attachment.item

    if type(attachment_item) == "string" then
      attachment_item = MasterItems.get_item(attachment_item)
    end

    if attachment_item and (attachment_item[field] or has_attachment_with(attachment_item, field)) then
      return true
    end
  end

  return false
end

-- customization that matches the original look of an item
mod.get_default_gear_data = function(self, slot_name, item)
  local data = {}
  local hide_slots = as_table(item.hide_slots)

  for name, mask in pairs(MASKS[slot_name] or {}) do
    data[name] = mod:shorten_item_name(item[mask.field] or "")
  end

  for name, hidden_slot in pairs(HIDDEN_SLOTS[slot_name] or {}) do
    data[name] = table.array_contains(hide_slots, hidden_slot)
  end

  if slot_name == "slot_gear_head" then
    data.hide_beard = data.hide_beard or item.hide_beard or has_attachment_with(item, "hide_beard")
    data.hide_eyebrows = item.hide_eyebrows or has_attachment_with(item, "hide_eyebrows")
  end

  return data
end

-- The items are shared with the rest of the game and are rebuilt from the original data when their fields are read,
-- only the fields set on the clone are different.
local function clone_item(item)
  local clone = table.clone_instance(item)

  rawset(clone, "attachments", table.clone_instance(as_table(item.attachments)))

  return clone
end

-- the last override has priority
local function add_override(overrides, override)
  local result = {}

  for _, original_override in ipairs(as_table(overrides)) do
    result[#result + 1] = original_override
  end

  result[#result + 1] = override

  return result
end

local function get_slot_override(slot_name)
  local slot_data = mod.current_slots_data[slot_name]

  if slot_data and next(slot_data) then
    return mod:create_override_item(mod:custom_preset_slot_to_material(slot_data))
  end
end

-- everything that was changed on an attachment
mod.get_attachment_material = function(self, attachment_data)
  local material = mod:merge_materials(attachment_data.material_overrides)

  -- only used by the presets imported from the old text files
  if attachment_data.material_data then
    material = table.merge_recursive(mod:custom_preset_slot_to_material(attachment_data.material_data), material)
  end

  -- the areas that have their own color
  for texture_slot, texture in pairs(attachment_data.area_colors or {}) do
    material.texture_overrides[texture_slot] = { resource = texture }
  end

  return material
end

local function get_attachment_override(attachment_data)
  if attachment_data.is_visible == false then
    return nil
  end

  local material = mod:get_attachment_material(attachment_data)

  if next(material.property_overrides) or next(material.texture_overrides) then
    return mod:create_override_item(material)
  end
end

local function make_material_only_item(slot_name, item)
  local override = get_slot_override(slot_name)

  if not override then
    return item
  end

  local custom_item = table.clone_instance(item)

  rawset(custom_item, "material_override_items", add_override(item.material_override_items, override))

  return custom_item
end

-- something that had to be loaded is ready
local function refresh_look(slot_name)
  mod:refresh_slot(slot_name)

  -- the character of the editor
  if mod.on_look_refreshed then
    mod.on_look_refreshed(slot_name)
  end
end

-- Item with the skin and the trinket chosen by the player. Until they are loaded the item keeps its own look, the game can't use
-- something that isn't in memory.
-- is_loaded_later: the game loads everything that the returned item needs before using it
local function get_restyled_item(slot_name, item, is_loaded_later)
  local restyled_item = mod:get_restyled_item(slot_name, item)

  if not restyled_item then
    return item
  end

  if is_loaded_later or mod:is_item_loaded(restyled_item) then
    return restyled_item
  end

  mod:load_item_packages(restyled_item, function()
    refresh_look(slot_name)
  end)

  return item
end

-- true if the item has its own unit, the others are only a skeleton for their attachments
mod.has_main_unit = function(self, item)
  local base_unit = item.base_unit or ""

  return type(base_unit) == "string" and base_unit ~= "" and base_unit ~= EMPTY_UNIT and not string.find(base_unit, "base_gear_rig", 1, true)
end

-- Master items may reference a part by ID or by the item itself. Use the
-- same ID for catalog entries, their materials and the saved attachment.
mod.get_attachment_item_name = function(self, attachment)
  local part = as_table(attachment).item
  local name = type(part) == "table" and part.name or part

  return type(name) == "string" and name ~= "" and name or nil
end

local function get_gear_rig()
  return mod:get_current_breed() == "ogryn" and OGRYN_GEAR_RIG or HUMAN_GEAR_RIG
end

-- Materials that an attachment has in the outfit it comes from. They aren't in the attachment itself, without them it
-- doesn't have the colors of the outfit.
mod.get_source_materials = function(self, source_name, item_name)
  local source = source_name and MasterItems.get_item(source_name)
  local material_override_items = {}

  if source then
    for _, attachment in pairs(as_table(source.attachments)) do
      if mod:get_attachment_item_name(attachment) == item_name then
        table.append(material_override_items, as_table(attachment.material_override_items))

        break
      end
    end

    -- the ones of the whole outfit are applied last, the outfits with a single unit already have them
    if source_name ~= item_name then
      table.append(material_override_items, as_table(source.material_override_items))
    end
  end

  return material_override_items
end

-- true if an attachment and its materials can be used, the look is refreshed later if they have to be loaded
local function is_attachment_loaded(slot_name, item, material_override_items)
  local all_materials = {}

  table.append(all_materials, as_table(item.material_override_items))
  table.append(all_materials, material_override_items)

  local loaded_item = setmetatable({ material_override_items = all_materials }, { __index = item })

  if mod:is_item_loaded(loaded_item) then
    return true
  end

  mod:load_item_packages(loaded_item, function()
    refresh_look(slot_name)
  end)

  return false
end

-- the same thing for the units that don't belong to an item
local function is_unit_loaded(slot_name, unit_name)
  if not mod:load_package(unit_name) then
    return false
  end

  return is_attachment_loaded(slot_name, { resource_dependencies = { [unit_name] = true } }, {})
end

-- The game can't spawn an attachment that isn't loaded, it's added when it's ready. Returns true if it was added.
local function add_extra_attachment(slot_name, attachments, attachment_name, item_name, source_name)
  local item = MasterItems.get_item(item_name)

  -- might have been removed from the game
  if not (item and mod:load_package(item.base_unit)) then
    return false
  end

  local material_override_items = mod:get_source_materials(source_name, item_name)

  if not is_attachment_loaded(slot_name, item, material_override_items) then
    return false
  end

  local attachment_item = table.clone(item)

  -- the game would think that the attachment is the item equipped in the slot
  attachment_item.slots = {}

  attachments[attachment_name] =
  {
    ["children"] = {},
    ["material_override_items"] = material_override_items,
    ["item"] = attachment_item,
  }

  return true
end

local function get_preview_attachment(slot_name)
  if mod.selected_unit_slot == slot_name and mod.selected_extra_attach ~= "" and mod:get("preview_attachments") then
    return mod.selected_extra_attach
  end
end

local function has_gear_attachments(item)
  for attachment_name, attachment in pairs(item.attachments) do
    if attachment.item ~= "" and not string.find(attachment_name, "^slot_") then
      return true
    end
  end

  return false
end

local function set_base_unit(slot_name, custom_item, base_unit)
  if not is_unit_loaded(slot_name, base_unit) then
    return false
  end

  local resource_dependencies = table.clone(as_table(custom_item.resource_dependencies))

  resource_dependencies[base_unit] = true

  rawset(custom_item, "base_unit", base_unit)
  rawset(custom_item, "breed_base_unit", {})
  rawset(custom_item, "resource_dependencies", resource_dependencies)

  return true
end

-- the materials of an item are also applied to its attachments, these ones are only applied to its own unit
local function make_main_unit_overrides(material_override_items)
  local overrides = {}

  for _, override in ipairs(material_override_items) do
    if type(override) == "table" then
      override = table.clone(override)
    elseif override ~= "" then
      override = mod:create_override_item(mod:merge_materials({ override }))
    else
      override = nil
    end

    if override then
      override.skip_children = true
      overrides[#overrides + 1] = override
    end
  end

  return overrides
end

-- the item becomes one of its attachments, the other ones are attached to it
local function replace_main_unit(custom_item, attachment_name)
  local attachments = custom_item.attachments
  local attachment = attachments[attachment_name]
  local new_item = attachment.item
  local material_override_items = {}

  table.append(material_override_items, as_table(new_item.material_override_items))
  table.append(material_override_items, as_table(attachment.material_override_items))

  attachments[attachment_name] = nil

  local has_other_attachments = has_gear_attachments(custom_item)

  for name, new_attachment in pairs(as_table(new_item.attachments)) do
    if new_attachment.item and new_attachment.item ~= "" then
      new_attachment = table.clone_instance(new_attachment)

      if has_other_attachments then
        local overrides = {}

        table.append(overrides, as_table(new_attachment.material_override_items))
        table.append(overrides, material_override_items)

        new_attachment.material_override_items = overrides
      end

      attachments[attachments[name] and name .. "_main" or name] = new_attachment
    end
  end

  -- they already have their own materials
  if has_other_attachments then
    material_override_items = make_main_unit_overrides(material_override_items)
  end

  rawset(custom_item, "base_unit", new_item.base_unit)
  rawset(custom_item, "breed_base_unit", as_table(new_item.breed_base_unit))
  rawset(custom_item, "attach_node", new_item.attach_node)
  rawset(custom_item, "resource_dependencies", table.clone(as_table(new_item.resource_dependencies)))
  rawset(custom_item, "material_override_items", material_override_items)
  rawset(custom_item, "is_fallback_item", false)
end

-- nothing can be attached to the backpacks when they aren't visible, the first attachment has to replace them
local function get_first_attachment_name(attachments)
  local first_name = nil

  for attachment_name, attachment in pairs(attachments) do
    if type(attachment.item) == "table" and (not first_name or attachment_name < first_name) then
      first_name = attachment_name
    end
  end

  return first_name
end

-- main_attachment_name: attachment that replaces the main unit, nil if it's only hidden
local function hide_main_unit(slot_name, custom_item, main_attachment_name)
  local attachments = custom_item.attachments

  if slot_name == "slot_gear_extra_cosmetic" and not main_attachment_name then
    main_attachment_name = attachments.attachment_preview and "attachment_preview" or get_first_attachment_name(attachments)
  end

  if main_attachment_name then
    local master_item = MasterItems.get_item(attachments[main_attachment_name].item.name)
    local attachment_count = 0

    for attachment_name, attachment in pairs(attachments) do
      if attachment.item ~= "" and not string.find(attachment_name, "^slot_") then
        attachment_count = attachment_count + 1
      end
    end

    -- the outfits made of several parts have a skeleton
    if slot_name == "slot_gear_extra_cosmetic" or attachment_count == 1 and table.array_contains(as_table(master_item.slots), slot_name) then
      replace_main_unit(custom_item, main_attachment_name)

      return
    end
  end

  if custom_item.name ~= EMPTY_BACKPACK and set_base_unit(slot_name, custom_item, has_gear_attachments(custom_item) and get_gear_rig() or EMPTY_UNIT) then
    rawset(custom_item, "material_override_items", {})
  end
end

local function customize_attachments(slot_name, item, custom_item, gear_data)
  local attachments = custom_item.attachments
  local slot_override = get_slot_override(slot_name)
  local preview_attachment = get_preview_attachment(slot_name)
  local attachments_data = gear_data and gear_data.attachments or {}
  local attachment_overrides = {}
  local item_overrides = as_table(item.material_override_items)
  -- the attachments that stay visible because the ones that replace them aren't loaded yet
  local is_replacement_missing = {}
  local main_attachment_name = nil
  local has_sources = false

  for item_name, attachment_data in pairs(attachments_data) do
    if attachment_data.is_extra and attachment_data.is_visible ~= false then
      local is_added = add_extra_attachment(slot_name, attachments, attachment_data.name, item_name, attachment_data.source)

      if attachment_data.replaces and not is_added then
        is_replacement_missing[attachment_data.replaces] = true
      elseif attachment_data.replaces == item.name then
        main_attachment_name = attachment_data.name
      end
    end

    attachment_overrides[item_name] = get_attachment_override(attachment_data)
    has_sources = has_sources or attachment_data.source ~= nil
  end

  if preview_attachment then
    add_extra_attachment(slot_name, attachments, "attachment_preview", preview_attachment)
  end

  local function is_hidden(item_name)
    local attachment_data = attachments_data[item_name]

    return attachment_data ~= nil and attachment_data.is_visible == false and not is_replacement_missing[item_name]
  end

  local is_main_unit_hidden = item.name == EMPTY_BACKPACK or is_hidden(item.name)
  -- the attachments don't all have the same materials
  local has_custom_attachments = is_main_unit_hidden or has_sources or next(attachment_overrides) ~= nil

  for attachment_name, attachment in pairs(attachments) do
    -- the skin color, tattoos and decals of the player are attached to the gear with the name of their slot
    if not string.find(attachment_name, "^slot_") then
      local item_name = mod:get_attachment_item_name(attachment)
      local attachment_data = attachments_data[item_name]
      local source_name = attachment_data and attachment_data.source

      if is_hidden(item_name) then
        attachments[attachment_name] = nil
      elseif has_custom_attachments then
        -- the game applies the materials of the whole item last, replacing the ones of the attachments
        local overrides = {}
        local source_materials = source_name and mod:get_source_materials(source_name, item_name)

        -- the same attachment with the colors of another outfit
        if source_materials and not attachment_data.is_extra and is_attachment_loaded(slot_name, MasterItems.get_item(item_name), source_materials) then
          table.append(overrides, source_materials)
        else
          table.append(overrides, as_table(attachment.material_override_items))
        end

        -- the ones that come from another outfit don't have the materials of this one
        if not source_name then
          table.append(overrides, item_overrides)
        end

        overrides[#overrides + 1] = slot_override
        overrides[#overrides + 1] = attachment_overrides[item_name]

        attachment.material_override_items = overrides
      end
    end
  end

  if is_main_unit_hidden then
    hide_main_unit(slot_name, custom_item, main_attachment_name)
  elseif has_custom_attachments then
    -- the attachments already have everything, only the main unit is left
    local main_data = attachments_data[item.name]
    local main_materials = {}

    table.append(main_materials, item_overrides)

    -- it can also have the colors of another outfit
    if main_data and main_data.source then
      local source_materials = mod:get_source_materials(main_data.source, item.name)

      if is_attachment_loaded(slot_name, item, source_materials) then
        table.append(main_materials, source_materials)
      end
    end

    local material = mod:merge_materials(main_materials)

    table.merge_recursive(material, mod:custom_preset_slot_to_material(mod.current_slots_data[slot_name]))

    local main_unit_overrides = { mod:create_override_item(material), attachment_overrides[item.name] }

    for _, override in ipairs(main_unit_overrides) do
      override.skip_children = true
    end

    rawset(custom_item, "material_override_items", main_unit_overrides)
  elseif slot_override then
    rawset(custom_item, "material_override_items", add_override(item_overrides, slot_override))
  end
end

-- The outfit that is worn instead of an item: the one its main unit comes from, or the one all of its visible parts come
-- from. nil if there's something left of the original.
local function get_worn_outfit(item, gear_data)
  local attachments_data = gear_data.attachments or {}
  local source_name = nil

  for _, attachment_data in pairs(attachments_data) do
    if attachment_data.is_extra and attachment_data.replaces == item.name and attachment_data.is_visible ~= false then
      return attachment_data.source and MasterItems.get_item(attachment_data.source)
    end
  end

  -- returns false if it comes from another outfit than the previous ones
  local function check(attachment_data)
    if attachment_data and attachment_data.is_visible == false then
      return true
    end

    source_name = source_name or attachment_data and attachment_data.source

    return attachment_data ~= nil and attachment_data.source ~= nil and attachment_data.source == source_name
  end

  if mod:has_main_unit(item) and not check(attachments_data[item.name]) then
    return nil
  end

  for _, attachment in pairs(as_table(item.attachments)) do
    local attachment_name = mod:get_attachment_item_name(attachment)

    -- a few of them don't exist anymore
    if attachment_name and MasterItems.get_item(attachment_name) and not check(attachments_data[attachment_name]) then
      return nil
    end
  end

  for _, attachment_data in pairs(attachments_data) do
    if attachment_data.is_extra and not check(attachment_data) then
      return nil
    end
  end

  return source_name and MasterItems.get_item(source_name)
end

-- Returns the outfit that hides the body, and a function that returns true if one of its settings was changed.
local function get_fit(slot_name, item, gear_data)
  local outfit = get_worn_outfit(item, gear_data) or item
  local default_data = mod:get_default_gear_data(slot_name, outfit)

  return outfit, function(name)
    return gear_data[name] ~= nil and gear_data[name] ~= default_data[name]
  end
end

-- only changes what's different from the original item
local function customize_masks(slot_name, item, custom_item, gear_data)
  local outfit, is_changed = get_fit(slot_name, item, gear_data)

  if outfit ~= item then
    for _, mask in pairs(MASKS[slot_name] or {}) do
      rawset(custom_item, mask.field, outfit[mask.field] or "")
    end

    if slot_name == "slot_gear_head" then
      rawset(custom_item, "mask_hair_override", as_table(outfit.mask_hair_override))
      rawset(custom_item, "mask_face_accessory_item", outfit.mask_face_accessory_item or "")
      rawset(custom_item, "deform_mesh_source", outfit.deform_mesh_source or custom_item.deform_mesh_source)
      rawset(custom_item, "stabilize_neck", outfit.stabilize_neck or 0)
      rawset(custom_item, "hide_eyebrows", outfit.hide_eyebrows or false)
      rawset(custom_item, "hide_beard", outfit.hide_beard or false)
    end
  end

  for name, mask in pairs(MASKS[slot_name] or {}) do
    if is_changed(name) then
      rawset(custom_item, mask.field, mod:get_mask_item(mask.category, gear_data[name]))
    end
  end

  if is_changed("mask_hair") then
    -- some head gears replace the mask of specific hair styles
    rawset(custom_item, "mask_hair_override", {})
  end

  local hide_slots = {}

  for _, hidden_slot in ipairs(as_table(outfit.hide_slots)) do
    hide_slots[#hide_slots + 1] = hidden_slot
  end

  for name, hidden_slot in pairs(HIDDEN_SLOTS[slot_name] or {}) do
    if is_changed(name) then
      local index = table.index_of(hide_slots, hidden_slot)

      if gear_data[name] and index == -1 then
        hide_slots[#hide_slots + 1] = hidden_slot
      elseif not gear_data[name] and index ~= -1 then
        table.remove(hide_slots, index)
      end
    end
  end

  rawset(custom_item, "hide_slots", hide_slots)

  if is_changed("hide_eyebrows") then
    rawset(custom_item, "hide_eyebrows", gear_data.hide_eyebrows)
  end

  if is_changed("hide_beard") then
    rawset(custom_item, "hide_beard", gear_data.hide_beard)
  end
end

local function make_custom_gear(slot_name, item)
  local body_data = as_table(mod.current_slots_data.body_customization_data)

  if (slot_name == "slot_gear_upperbody" and body_data.shirtless) or (slot_name == "slot_gear_lowerbody" and body_data.pantless) then
    local custom_item = clone_item(item)

    rawset(custom_item, "attachments", {})
    rawset(custom_item, "hide_slots", {})

    for _, mask in pairs(MASKS[slot_name]) do
      rawset(custom_item, mask.field, "")
    end

    -- some of the gear has no attachments, the main unit is the visible one
    if mod:has_main_unit(item) then
      set_base_unit(slot_name, custom_item, EMPTY_UNIT)
    end

    return custom_item
  end

  local gear_data = get_gear_data(item)

  if not (gear_data or get_preview_attachment(slot_name) or next(mod.current_slots_data[slot_name] or {})) then
    return item
  end

  local custom_item = clone_item(item)

  customize_attachments(slot_name, item, custom_item, gear_data)

  if gear_data then
    customize_masks(slot_name, item, custom_item, gear_data)
  end

  -- attachments need a skeleton
  if slot_name == "slot_gear_head" and custom_item.base_unit == EMPTY_UNIT and has_gear_attachments(custom_item) then
    set_base_unit(slot_name, custom_item, get_gear_rig())
  end

  return custom_item
end

-- the game doesn't load the hair and beard when the head gear hides them
local function get_hidden_face_attachments(loadout)
  local face_item = mod:get_body_items(loadout).slot_body_face

  if not face_item then
    return {}
  end

  if mod:is_item_loaded(face_item) then
    return as_table(face_item.attachments)
  end

  mod:load_item_packages(face_item, function()
    refresh_look("slot_gear_head")
  end)

  return {}
end

-- the head gear, hair and beard are attached to the face
local function make_custom_face(item, loadout)
  local head_gear_attachment = as_table(item.attachments).slot_gear_head
  local head_gear = head_gear_attachment and head_gear_attachment.item

  if type(head_gear) ~= "table" then
    head_gear = nil
  end

  local custom_head_gear = head_gear and make_custom_gear("slot_gear_head", head_gear)
  local body_data = as_table(mod.current_slots_data.body_customization_data)
  local hair_color = body_data.use_custom_hair_color and mod:get_hair_color_material(body_data.custom_hair_color)

  if custom_head_gear == head_gear and not hair_color then
    return item
  end

  local custom_item = clone_item(item)
  local attachments = custom_item.attachments

  if custom_head_gear ~= head_gear then
    attachments.slot_gear_head.item = custom_head_gear

    local gear_data = get_gear_data(head_gear)

    if gear_data then
      local _, is_changed = get_fit("slot_gear_head", head_gear, gear_data)
      local hide_slots, custom_hide_slots = as_table(head_gear.hide_slots), as_table(custom_head_gear.hide_slots)

      for _, body_slot in ipairs(custom_hide_slots) do
        if not table.array_contains(hide_slots, body_slot) then
          attachments[body_slot] = nil
        end
      end

      for _, body_slot in ipairs(hide_slots) do
        if not table.array_contains(custom_hide_slots, body_slot) and not attachments[body_slot] then
          attachments[body_slot] = get_hidden_face_attachments(loadout)[body_slot]
        end
      end

      -- the game copies them from the head gear and its attachments to the face
      for _, field in ipairs({ "hide_eyebrows", "hide_beard" }) do
        local is_hidden = custom_head_gear[field] or not is_changed(field) and has_attachment_with(custom_head_gear, field) or false

        if is_hidden ~= (custom_item[field] or false) then
          rawset(custom_item, field, is_hidden)
        end
      end

      for _, field in ipairs({ "mask_face_item", "mask_face_accessory_item", "mask_hair_item", "mask_hair_override", "mask_facial_hair_item", "stabilize_neck" }) do
        if custom_head_gear[field] ~= head_gear[field] then
          rawset(custom_item, field, custom_head_gear[field])
        end
      end
    end
  end

  if hair_color then
    rawset(custom_item, "material_override_items", add_override(item.material_override_items, mod:create_override_item(hair_color)))
  end

  return custom_item
end

-- returns a customized copy of the item, or the item itself if there's nothing to change
mod.make_custom_item = function(self, slot_name, item, loadout, is_loaded_later)
  if not item then
    return nil
  end

  if slot_name == "slot_body_face" then
    return make_custom_face(item, loadout)
  elseif mod.material_only_slots[slot_name] then
    return make_material_only_item(slot_name, get_restyled_item(slot_name, item, is_loaded_later))
  elseif table.array_contains(mod.customizable_slots, slot_name) then
    return make_custom_gear(slot_name, item)
  end

  return item
end

-- an error in the customization shouldn't crash the game, use the original item instead
mod.get_custom_item = function(self, slot_name, item, loadout, is_loaded_later)
  local success, custom_item = mod:pcall(mod.make_custom_item, mod, slot_name, item, loadout, is_loaded_later)

  return success and custom_item or item
end

-- items of the body, assembled by the game as if there was no gear to hide them
mod.get_body_items = function(self, loadout)
  local body_loadout = {}

  for slot_name, item in pairs(loadout) do
    if string.find(slot_name, "^slot_body_") then
      body_loadout[slot_name] = item
    end
  end

  return ProfileUtils.generate_visual_loadout(body_loadout)
end

-- true if the body part has to be visible because of the customization
mod.is_body_slot_shown = function(self, body_slot_name, gear_item)
  local gear_slot_name = mod.body_slots[body_slot_name]
  local body_data = as_table(mod.current_slots_data.body_customization_data)

  if (gear_slot_name == "slot_gear_upperbody" and body_data.shirtless) or (gear_slot_name == "slot_gear_lowerbody" and body_data.pantless) then
    return true
  end

  local gear_data = get_gear_data(gear_item)

  for name, hidden_slot in pairs(HIDDEN_SLOTS[gear_slot_name]) do
    if hidden_slot == body_slot_name then
      return gear_data ~= nil and gear_data[name] == false
    end
  end

  return false
end

-- customizes the items used by the menus, returns the body slots that were added
mod.customize_visual_loadout = function(self, visual_loadout, loadout, is_loaded_later)
  local custom_items = {}
  local added_slots = {}

  for slot_name, item in pairs(visual_loadout) do
    custom_items[slot_name] = mod:get_custom_item(slot_name, item, loadout, is_loaded_later)
  end

  for slot_name, item in pairs(custom_items) do
    visual_loadout[slot_name] = item
  end

  for body_slot_name, gear_slot_name in pairs(mod.body_slots) do
    if not visual_loadout[body_slot_name] and mod:is_body_slot_shown(body_slot_name, loadout[gear_slot_name]) then
      visual_loadout[body_slot_name] = mod:get_body_items(loadout)[body_slot_name]
      added_slots[body_slot_name] = visual_loadout[body_slot_name] ~= nil or nil
    end
  end

  return added_slots
end

mod.gear_custom_from_str = function(self, data_str)
  local data = { attachments = {} }

  local t = mod:split_str(data_str, "###")

  for i=1,#t do
    local vt = mod:split_str(t[i], "|")

    local size = table.size(vt)
    -- attachments
    if size > 1 then
      local att_data = {}
      local item = string.split(vt[1], ";")[2]

      att_data.is_visible = string.split(vt[2], ";")[2] == "true"
      att_data.customize = string.split(vt[3], ";")[2] == "true"
      att_data.name = string.split(vt[4], ";")[2]
      att_data.is_extra = string.split(vt[6] or "is_extra;false", ";")[2] == "true"

      if att_data.is_extra then
        mod:load_item_packages(MasterItems.get_item(item))
      end

      att_data.material_data = mod:custom_material_from_str(vt[5])

      data.attachments[item] = att_data
    elseif table.size(vt) == 1 then
      local vt2 = string.split(vt[1], ";")
      local key = vt2[1]
      local value = vt2[2]

      if key and value then
        if string.match(key, "hide_") then
          data[key] = value == "true"
        else
          data[key] = value
        end
      end
    end
  end

  return data
end


-- todo: load custom changes from loadout afterwards
mod.load_slot_data = function(self, slot_name)
  local item = mod:get_slot_item(slot_name)
  local master_item = item and MasterItems.get_item(item.name)

  if not master_item then
    return
  end

  local gear_customization_data = mod.current_slots_data.gear_customization_data
  local data = mod:get_default_gear_data(slot_name, master_item)

  -- don't override existing gear data
  if gear_customization_data[item.name] then
    table.add_missing(gear_customization_data[item.name], data)

    return
  end

  data.custom_attachment_mats = false
  data.item = item.name
  data.slot = slot_name
  data.attachments = {}

  for attach_name, attach_data in pairs(as_table(master_item.attachments)) do
    local itm = mod:get_attachment_item_name(attach_data)

    if itm then
      data.attachments[itm] = {}
      data.attachments[itm].is_visible = true
      data.attachments[itm].customize = true
      data.attachments[itm].name = attach_name
      data.attachments[itm].material_overrides = {}
    end
  end

  gear_customization_data[item.name] = data
end

mod.make_extra_attach_data = function(self, attach_item_name, item)
  return
  {
    ["is_visible"] = true,
    ["is_extra"] = true,
    ["customize"] = true,
    ["name"] = "attachment_"..(mod:get_highest_attachment_id(item)+1).."_"..mod:shorten_item_name(attach_item_name),
    ["material_overrides"] = {},
  }
end

mod.reset_selected_attachment = function(self)
  mod.selected_extra_attach = ""

  if mod.selected_unit_slot ~= "none" then
    mod:refresh_slot(mod.selected_unit_slot)
  end
end

mod.preview_attachment = function(self, item_name)
  mod.selected_extra_attach = item_name or ""

  if mod:get("preview_attachments") then
    mod:refresh_slot(mod.selected_unit_slot)
  end
end
