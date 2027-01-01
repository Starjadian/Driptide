local mod = get_mod("Driptide")

local MasterItems = require("scripts/backend/master_items")

local GEAR_SLOTS = table.set({ "slot_gear_head", "slot_gear_upperbody", "slot_gear_lowerbody", "slot_gear_extra_cosmetic" })

local function as_table(value)
  return type(value) == "table" and value or {}
end

-- Keep inventory membership separate from the editor's local appearance catalog.
mod.owned_item_names = nil

-- All appearance lists use this classification. Unnamed entries may
-- describe standard weapon marks, but in apparel slots they are usually subparts.
mod.get_catalog_kind = function(self, item)
  if type(item.name) ~= "string" or item.name == "" or string.contains_any(item.name, "empty_", "preview_", "mannequin") then
    return nil
  end

  local rotation = false

  for _, flag in pairs(as_table(item.feature_flags)) do
    if type(flag) == "string" then
      if string.find(string.lower(flag), "unreleased", 1, true) then
        return nil
      end

      rotation = rotation or string.find(flag, "^ROTATION") ~= nil
    end
  end

  if rotation or (type(item.source) == "string" and item.source ~= "" and item.source ~= "none") then
    return "sourced"
  end

  if type(item.display_name) == "string" and item.display_name ~= "" and Managers.localization:exists(item.display_name) then
    return "named"
  end

  return "anonymous"
end

-- Class labels affect ordering, not the local wardrobe. The editor still
-- matches the character's breed, wearable pieces, animations and packages.
local function is_apparel(item)
  for _, slot in pairs(as_table(item.slots)) do
    if GEAR_SLOTS[slot] then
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
    local items, owned_item_names = {}, {}
    for _, item in ipairs(gear) do
      if item.name and not owned_item_names[item.name] then
        owned_item_names[item.name] = true
        items[#items + 1] = item
      end
    end
    mod.owned_item_names = owned_item_names

    -- Only append cosmetic definitions to the editor's separate list.
    for _, item in pairs(MasterItems.get_cached() or {}) do
      if type(item) == "table" and is_apparel(item) and not owned_item_names[item.name] then
        local kind = mod:get_catalog_kind(item)
        if kind == "sourced" or kind == "named" then
          items[#items + 1] = item
        end
      end
    end
    return items
  end)
end
