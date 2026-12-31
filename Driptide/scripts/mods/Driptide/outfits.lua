local mod = get_mod("Driptide")

local Archetypes = require("scripts/settings/archetype/archetypes")
local DLCUtils = require("scripts/utilities/dlc_utils")
local MasterItems = require("scripts/backend/master_items")
local Promise = require("scripts/foundation/utilities/promise")

local GEAR_SLOTS = table.set({ "slot_gear_head", "slot_gear_upperbody", "slot_gear_lowerbody", "slot_gear_extra_cosmetic" })

local function as_table(value)
  return type(value) == "table" and value or {}
end

-- Keep inventory membership separate from the editor's local appearance catalog.
mod.owned_item_names = nil

-- Both the apparel and weapon lists use this classification. Unnamed entries may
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

local available_archetypes = nil

-- Keep the class availability checks for class-specific outfits.
local function fetch_available_archetypes()
  if available_archetypes then
    return Promise.resolved(available_archetypes)
  end

  local archetypes = {}
  local promises = {}
  local has_failed = false

  for name, archetype in pairs(Archetypes) do
    promises[#promises + 1] = DLCUtils.is_archetype_available(archetype):next(function(result)
      archetypes[name] = result.available == true
    end, function()
      archetypes[name] = false
      has_failed = true
    end)
  end

  if #promises == 0 then
    return Promise.resolved(archetypes)
  end

  return Promise.all(unpack(promises)):next(function()
    available_archetypes = not has_failed and archetypes or nil

    return archetypes
  end)
end

local function has_available_archetype(item, archetypes)
  local names = as_table(item.archetypes)

  for _, name in pairs(names) do
    if archetypes[name] ~= false then
      return true
    end
  end

  return next(names) == nil
end

-- list of items: the gear of the player first
mod.fetch_listed_gear = function(self)
  local owned_gear_promise = mod:fetch_all_gear():catch(function(error)
    mod:warning("Failed to fetch the gear: %s", type(error) == "table" and error.message or error)

    return {}
  end)

  return Promise.all(owned_gear_promise, fetch_available_archetypes()):next(function(results)
    local items, archetypes = results[1], results[2]
    local profile = mod:get_current_profile()
    local owned_item_names = {}

    for _, item in ipairs(items) do
      if item.name then
        owned_item_names[item.name] = true
      end
    end

    mod.owned_item_names = owned_item_names

    if profile and profile.archetype and profile.archetype.name then
      archetypes[profile.archetype.name] = true
    end

    -- The returned list belongs to the editor. Never add catalog entries to owned_item_names.
    for _, item in pairs(MasterItems.get_cached() or {}) do
      if type(item) == "table" and GEAR_SLOTS[as_table(item.slots)[1]] and not owned_item_names[item.name] then
        local kind = mod:get_catalog_kind(item)

        if (kind == "sourced" or kind == "named") and has_available_archetype(item, archetypes) then
          items[#items + 1] = item
        end
      end
    end

    return items
  end)
end
