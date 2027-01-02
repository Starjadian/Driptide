local mod = get_mod("Driptide")

local ItemPackage = require("scripts/foundation/managers/package/utilities/item_package")
local MasterItems = require("scripts/backend/master_items")
local Promise = require("scripts/foundation/utilities/promise")
local VisualLoadoutCustomization = require("scripts/extension_systems/visual_loadout/utilities/visual_loadout_customization")

-- The 1.12.0 patch removed the "item_material_overrides" lua files this mod was built on. Every colour, material,
-- pattern and mask is now an item ("content/items/material_overrides/<category>/<name>") and gear refers to them with
-- the "material_override_items" and "mask_*_item" fields.
-- The editor and the presets still use the old names and the old data format, this file translates between the two.

local OVERRIDE_ITEM_PATTERN = "^content/items/material_overrides/(.+)/([^/]+)$"

local indexed_items = nil
local items_by_name = {}
local items_by_category = {}

local function update_index()
  if not (Managers.backend and MasterItems.has_data()) then
    return false
  end

  local items = MasterItems.get_cached()

  -- the game replaces the whole table when it refreshes its items
  if items ~= indexed_items then
    indexed_items = items
    items_by_name = {}
    items_by_category = {}

    for item_name, item in pairs(items) do
      local category, name = string.match(item_name, OVERRIDE_ITEM_PATTERN)

      if category then
        items_by_category[category] = items_by_category[category] or {}
        items_by_category[category][name] = item
        items_by_name[name] = item
        items_by_name[item_name] = item
      end
    end
  end

  return true
end

-- name -> item for all the overrides of a category, nil while the game is still loading its items
mod.get_override_category = function(self, category)
  if update_index() then
    return items_by_category[category] or {}
  end
end

local function to_old_format(item)
  local property_overrides = {}
  local texture_overrides = {}

  for _, data in pairs(item.scalar_material_overrides or {}) do
    property_overrides[data.property_name] = { data.value }
  end

  for _, data in pairs(item.vector2_material_overrides or {}) do
    property_overrides[data.property_name] = { data.value[1], data.value[2] }
  end

  for _, data in pairs(item.vector3_material_overrides or {}) do
    property_overrides[data.property_name] = { data.value[1], data.value[2], data.value[3] }
  end

  for _, data in pairs(item.vector4_material_overrides or {}) do
    -- the order is different too, the game now uses them as Color(value[2], value[3], value[4], value[1])
    property_overrides[data.property_name] = { data.value[2], data.value[3], data.value[4], data.value[1] }
  end

  for _, data in pairs(item.texture_material_overrides or {}) do
    if data.texture ~= "" and data.texture_slot ~= "" then
      texture_overrides[data.texture_slot] = { resource = data.texture }
    end
  end

  return {
    property_overrides = property_overrides,
    texture_overrides = texture_overrides,
  }
end

-- replaces the old "item_material_overrides" file: name (short or full) -> data in the old format
mod.item_material_overrides = setmetatable({}, {
  __index = function(_, name)
    local item = name and update_index() and items_by_name[name]

    return item and to_old_format(item) or nil
  end,
})

-- old format -> override the game can use, it accepts them directly in place of the name of an override item
mod.create_override_item = function(self, material)
  local item = {
    is_Driptide = true,
    scalar_material_overrides = {},
    vector2_material_overrides = {},
    vector3_material_overrides = {},
    vector4_material_overrides = {},
    texture_material_overrides = {},
  }

  for property_name, value in pairs(material.property_overrides or {}) do
    if type(value) == "number" then
      table.insert(item.scalar_material_overrides, { property_name = property_name, value = value })
    elseif #value == 1 then
      table.insert(item.scalar_material_overrides, { property_name = property_name, value = value[1] })
    elseif #value == 2 then
      table.insert(item.vector2_material_overrides, { property_name = property_name, value = value })
    elseif #value == 3 then
      table.insert(item.vector3_material_overrides, { property_name = property_name, value = value })
    elseif #value == 4 then
      table.insert(item.vector4_material_overrides, {
        property_name = property_name,
        value = { value[4], value[1], value[2], value[3] },
      })
    end
  end

  for texture_slot, data in pairs(material.texture_overrides or {}) do
    table.insert(item.texture_material_overrides, { texture_slot = texture_slot, texture = data.resource })
  end

  return item
end

local function is_custom_override(item)
  return type(item) == "table" and item.is_Driptide == true
end

-- masks that only exist in this mod
mod.custom_masks = {
  mask_feet = mod:create_override_item({
    property_overrides = {
      mask_top_bottom = {
        0.2,
        0
      }
    }
  }),
  mask_legs_keep_feet = mod:create_override_item({
    property_overrides = {
      mask_top_bottom = {
        0,
        0.8
      }
    }
  }),
}

-- value for the "mask_*_item" fields, empty for the default mask
mod.get_mask_item = function(self, category, name)
  if mod.custom_masks[name] then
    return mod.custom_masks[name]
  end

  local masks = mod:get_override_category(category)
  local item = masks and masks[name]

  return item and item.name or ""
end

-- false if one of the textures isn't in the game files
mod.is_override_available = function(self, item)
  for _, data in pairs(item.texture_material_overrides or {}) do
    if data.texture ~= "" and not (Managers.package:package_is_known(data.texture) or Application.can_get_resource("package", data.texture)) then
      return false
    end
  end

  return true
end

-- Textures have to be loaded before they can be used. The ones that aren't loaded yet are set as soon as they are.
local pending_textures = {}
local waiting_for_texture = {}

local function set_pending_textures(texture)
  for unit, texture_slots in pairs(pending_textures) do
    if Unit.alive(unit) then
      for texture_slot, data in pairs(texture_slots) do
        if data.texture == texture then
          texture_slots[texture_slot] = nil

          Unit.set_texture_for_materials(unit, texture_slot, texture, data.include_children)
        end
      end

      if next(texture_slots) == nil then
        pending_textures[unit] = nil
      end
    else
      pending_textures[unit] = nil
    end
  end
end

local function set_texture(unit, texture_slot, texture, include_children)
  -- only the last texture requested for a slot matters
  if pending_textures[unit] then
    pending_textures[unit][texture_slot] = nil
  end

  if mod:is_package_loaded(texture) then
    Unit.set_texture_for_materials(unit, texture_slot, texture, include_children)
  elseif mod._loaded_packages[texture] then
    pending_textures[unit] = pending_textures[unit] or {}
    pending_textures[unit][texture_slot] = { texture = texture, include_children = include_children }

    if not waiting_for_texture[texture] then
      waiting_for_texture[texture] = true

      Promise.until_value_is_true(function()
        return mod:is_package_loaded(texture)
      end):next(function()
        waiting_for_texture[texture] = nil

        mod:pcall(set_pending_textures, texture)
      end)
    end
  end
end

-- same as what the game does with its own overrides, but safe to use with textures that aren't loaded
mod.apply_override_item = function(self, unit, item)
  if (not unit) or (not Unit.alive(unit)) then
    return
  end

  local include_children = not item.skip_children

  for _, data in pairs(item.scalar_material_overrides) do
    Unit.set_scalar_for_materials(unit, data.property_name, data.value, include_children)
  end

  for _, data in pairs(item.vector2_material_overrides) do
    Unit.set_vector2_for_materials(unit, data.property_name, Vector2(data.value[1], data.value[2]), include_children)
  end

  for _, data in pairs(item.vector3_material_overrides) do
    Unit.set_vector3_for_materials(unit, data.property_name, Vector3(data.value[1], data.value[2], data.value[3]), include_children)
  end

  for _, data in pairs(item.vector4_material_overrides) do
    Unit.set_vector4_for_materials(unit, data.property_name, Color(data.value[2], data.value[3], data.value[4], data.value[1]), include_children)
  end

  for _, data in pairs(item.texture_material_overrides) do
    set_texture(unit, data.texture_slot, data.texture, include_children)
  end
end

mod:hook(VisualLoadoutCustomization, "apply_material_override_item", function(func, unit, parent_unit, apply_to_parent, override_item, ...)
  if is_custom_override(override_item) then
    mod:apply_override_item(apply_to_parent and parent_unit or unit, override_item)
  else
    return func(unit, parent_unit, apply_to_parent, override_item, ...)
  end
end)

-- the game looks for the packages of the overrides by name, the mod already takes care of its own
mod:hook(ItemPackage, "_add_item_dependencies", function(func, item_name, ...)
  if not is_custom_override(item_name) then
    return func(item_name, ...)
  end
end)
