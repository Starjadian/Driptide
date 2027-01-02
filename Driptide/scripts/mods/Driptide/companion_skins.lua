local mod = get_mod("Driptide")

local MasterItems = require("scripts/backend/master_items")

-- The dog of the Arbitrator and the servo skull of the Skitarius are companions. What they wear is a single item, any other
-- one made for the same companion can be shown instead of it.

local function as_table(value)
  return type(value) == "table" and value or {}
end

local function is_skin_for(skin, companion)
  -- the Purgator and the Medicae Servo-Skull have the same type but no slot, they only have one look
  return type(skin) == "table" and skin.item_type == "COMPANION_GEAR_FULL"
    and type(skin.base_unit) == "string" and skin.base_unit ~= ""
    and skin.base_unit == companion.base_unit
    and table.array_contains(as_table(skin.slots), "slot_companion_gear_full")
end

-- the skin chosen by the player for a companion, nil if it keeps its own look
mod.get_companion_skin = function(self, companion)
  local skin_name = as_table(mod.current_slots_data.companion_skins)[companion.name]
  local skin = skin_name and MasterItems.get_item(skin_name)

  -- it might have been removed from the game
  return skin and is_skin_for(skin, companion) and skin or nil
end

-- The game doesn't know that it has to load the textures of the materials that belong to a single part.
local function add_part_textures(dependencies, attachments)
  for _, attachment in pairs(as_table(attachments)) do
    for _, override_name in pairs(as_table(attachment.material_override_items)) do
      local override = override_name ~= "" and MasterItems.get_item(override_name)

      for texture, _ in pairs(as_table(override and override.resource_dependencies)) do
        if Managers.package:package_is_known(texture) or Application.can_get_resource("package", texture) then
          dependencies[texture] = true
        end
      end
    end

    add_part_textures(dependencies, attachment.children)
  end
end

-- The items are shared with the rest of the game, only the fields set on the copy are different. It keeps the name of the
-- item that is really equipped, the server compares it with its own.
mod.make_skinned_companion = function(self, companion, skin)
  local skinned_companion = table.clone_instance(companion)
  local attachments = table.clone_instance(as_table(skin.attachments))
  local resource_dependencies = table.clone(as_table(skin.resource_dependencies))

  add_part_textures(resource_dependencies, skin.attachments)

  -- the fur, the skin and the coat of the dog have the name of their slot, they stay the ones of the player
  for name, attachment in pairs(as_table(companion.attachments)) do
    if string.find(name, "^slot_") then
      attachments[name] = attachment
    end
  end

  rawset(skinned_companion, "attachments", attachments)
  rawset(skinned_companion, "material_override_items", as_table(skin.material_override_items))
  rawset(skinned_companion, "resource_dependencies", resource_dependencies)
  -- the sounds: paws or metal claws, and the voice of the dog
  rawset(skinned_companion, "profile_properties", as_table(skin.profile_properties))

  return skinned_companion
end

-- Local appearance list only. Match the companion model and slot, regardless
-- of the skin's acquisition source. The editor checks package availability.
mod.get_listed_companion_skins = function(self, companion)
  local skins, seen = {}, {}

  for _, item in pairs(MasterItems.get_cached() or {}) do
    if is_skin_for(item, companion) and mod:is_catalog_item(item) and not seen[item.name] then
      seen[item.name] = true
      skins[#skins + 1] = item
    end
  end

  return skins
end

-- The standard servo skulls have finished textures, there's nothing to paint. The other companions are made like the gear.
mod.can_paint_companion = function(self, item_name)
  return not string.find(item_name, "cryptic_servo_skull_scanning", 1, true)
end

----------------------------------------
-- what the weapons and the companions have in common

-- slots with skins -> where the chosen ones are saved: name of the item that is really equipped -> name of its skin
local SKIN_FIELDS =
{
  slot_primary = "weapon_skins",
  slot_secondary = "weapon_skins",
  slot_companion_gear_full = "companion_skins",
}

mod.has_skins = function(self, slot_name)
  return SKIN_FIELDS[slot_name] ~= nil
end

-- slots_data: the current customization or an older one
mod.get_skin_name = function(self, slots_data, slot_name, item)
  return as_table(slots_data[SKIN_FIELDS[slot_name]])[item.name]
end

-- skin_name: nil for the look of the item
mod.set_skin_name = function(self, slot_name, item, skin_name)
  mod.current_slots_data[SKIN_FIELDS[slot_name]][item.name] = skin_name
end

-- nil for the look of the item, and for the slots that don't have skins
mod.get_skin = function(self, slot_name, item)
  if mod:is_weapon_slot(slot_name) then
    return mod:get_weapon_skin(item)
  elseif mod:has_skins(slot_name) then
    return mod:get_companion_skin(item)
  end
end

-- Copy of an item with the skin and the trinket chosen by the player, nil if it keeps the look that it really has.
-- item: the one of the player, not the one that is shared by all the items with the same name
mod.get_restyled_item = function(self, slot_name, item)
  local skin = mod:get_skin(slot_name, item)

  if mod:is_weapon_slot(slot_name) then
    local trinket_name = mod:get_weapon_trinket(item)

    return (skin or trinket_name) and mod:make_skinned_weapon(item, skin, trinket_name) or nil
  end

  return skin and mod:make_skinned_companion(item, skin) or nil
end

-- true if an item has the same skin and the same trinket in two customizations
mod.is_same_style = function(self, slot_name, item, slots_data, other_slots_data)
  return mod:get_skin_name(slots_data, slot_name, item) == mod:get_skin_name(other_slots_data, slot_name, item) and
    mod:get_trinket_name(slots_data, item) == mod:get_trinket_name(other_slots_data, item)
end

-- back to the skin and the trinket that an item really has
mod.reset_style = function(self, slot_name, item)
  mod:set_skin_name(slot_name, item, nil)
  mod:set_trinket_name(item, nil)
end

mod.make_skinned_item = function(self, item, skin)
  if skin.item_type == "WEAPON_SKIN" then
    return mod:make_skinned_weapon(item, skin)
  end

  return mod:make_skinned_companion(item, skin)
end
