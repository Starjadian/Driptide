local mod = get_mod("Driptide")

local Items = require("scripts/utilities/items")
local MasterItems = require("scripts/backend/master_items")

-- The trinkets hang from the weapons. They are items of their own, any of them fits on any weapon that has a place for one.

-- saved instead of a name when nothing has to hang from the weapon
local NO_TRINKET = "none"

mod.NO_TRINKET = NO_TRINKET

local function as_table(value)
  return type(value) == "table" and value or {}
end

local function is_trinket(item)
  return mod:is_catalog_item(item) and item.item_type == "WEAPON_TRINKET" and Items.is_real_trinket(item)
end

-- slots_data: the current customization or an older one
mod.get_trinket_name = function(self, slots_data, weapon)
  return as_table(slots_data.weapon_trinkets)[weapon.name]
end

-- trinket_name: nil for the one that the weapon really has
mod.set_trinket_name = function(self, weapon, trinket_name)
  mod.current_slots_data.weapon_trinkets[weapon.name] = trinket_name
end

-- The trinket chosen by the player for a weapon: its name, NO_TRINKET if there shouldn't be one, nil if the weapon keeps what it
-- really has.
-- weapon: item of the player, not the one that is shared by all the weapons with the same name
mod.get_weapon_trinket = function(self, weapon)
  local trinket_name = mod:get_trinket_name(mod.current_slots_data, weapon)
  local own_trinket_name = Items.get_current_equipped_trinket(weapon)

  if trinket_name == nil or trinket_name == own_trinket_name then
    return nil
  elseif trinket_name == NO_TRINKET then
    return own_trinket_name and NO_TRINKET or nil
  end

  -- it might have been removed from the game
  return is_trinket(MasterItems.get_item(trinket_name)) and trinket_name or nil
end

-- false for the few weapons that don't have a place for a trinket, it can also depend on the skin
mod.can_have_trinket = function(self, weapon)
  local skin = mod:get_weapon_skin(weapon)

  return Items.get_trinket_attach_point(skin and mod:make_skinned_weapon(weapon, skin) or weapon) ~= nil
end

-- All sources are eligible for local styling. The editor checks the model
-- package. Keep different trinkets that share a display name.
mod.get_listed_trinkets = function(self)
  local trinkets, seen = {}, {}

  for _, item in pairs(MasterItems.get_cached() or {}) do
    if is_trinket(item) and not seen[item.name] then
      seen[item.name] = true
      trinkets[#trinkets + 1] = item
    end
  end

  return trinkets
end
