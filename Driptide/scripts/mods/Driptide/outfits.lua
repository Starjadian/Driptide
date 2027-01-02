local mod = get_mod("Driptide")

local MasterItems = require("scripts/backend/master_items")

local GEAR_SLOTS = table.set({ "slot_gear_head", "slot_gear_upperbody", "slot_gear_lowerbody", "slot_gear_extra_cosmetic" })

-- Standalone parts can also exist without a complete outfit that references them.
mod.gear_part_slots = {
  slot_gear_arms = "slot_gear_upperbody",
  slot_gear_gloves = "slot_gear_upperbody",
  slot_gear_torso = "slot_gear_upperbody",
  slot_gear_legs = "slot_gear_lowerbody",
  slot_gear_shoes = "slot_gear_lowerbody",
}

-- The internal name is the ID used by MasterItems and saved looks. Display
-- names, acquisition sources and release flags do not determine eligibility.
mod.is_catalog_item = function(self, item)
  return type(item) == "table" and type(item.name) == "string" and item.name ~= ""
end

local function is_apparel(item)
  for _, slot in pairs(type(item.slots) == "table" and item.slots or {}) do
    if GEAR_SLOTS[slot] or mod.gear_part_slots[slot] then
      return true
    end
  end

  return false
end

mod.fetch_listed_gear = function(self)
  return mod:fetch_all_gear():catch(function(error)
    mod:warning("Failed to fetch the gear: %s", type(error) == "table" and error.message or error)
    return {}
  end):next(function(gear)
    local items, seen = {}, {}

    -- Preserve the inventory instances used by the old editor. Build a
    -- separate local list even when the inventory request failed.
    for _, item in ipairs(gear) do
      if mod:is_catalog_item(item) and not seen[item.name] then
        seen[item.name] = true
        items[#items + 1] = item
      end
    end

    for _, item in pairs(MasterItems.get_cached() or {}) do
      if mod:is_catalog_item(item) and not seen[item.name] and is_apparel(item) then
        seen[item.name] = true
        items[#items + 1] = item
      end
    end

    return items
  end)
end
