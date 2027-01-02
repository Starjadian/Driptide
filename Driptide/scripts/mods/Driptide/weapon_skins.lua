local mod = get_mod("Driptide")

local Items = require("scripts/utilities/items")
local MasterItems = require("scripts/backend/master_items")

-- The skin of a weapon replaces its parts and its materials, nothing else. It's an item made for all the marks of a weapon,
-- the game puts its name in the field "slot_weapon_skin".

local WEAPON_SLOTS = { slot_primary = true, slot_secondary = true }

-- beginning of the id of the items that only exist for a picture
local PICTURE_ID = "Driptide_"

mod.is_weapon_slot = function(self, slot_name)
  return WEAPON_SLOTS[slot_name] == true
end

local function as_table(value)
  return type(value) == "table" and value or {}
end

-- the fields that contain an item can have the item itself, its name or an empty text
local function get_name(item)
  local name = type(item) == "table" and item.name or item

  return type(name) == "string" and name ~= "" and name or nil
end

local function is_skin_for(skin, weapon)
  return skin.item_type == "WEAPON_SKIN" and table.array_contains(as_table(skin.weapon_template_restriction), weapon.weapon_template)
end

-- the skin chosen by the player for a weapon, nil if the weapon keeps its own look
mod.get_weapon_skin = function(self, weapon)
  local skin_name = as_table(mod.current_slots_data.weapon_skins)[weapon.name]
  local skin = skin_name and MasterItems.get_item(skin_name)

  -- it might have been removed from the game
  return skin and is_skin_for(skin, weapon) and skin or nil
end

-- The trinket isn't at the same place with all the skins.
-- skin: the item or its name
local function hang_trinket(weapon, trinket_name, skin)
  Items.add_weapon_trinket_on_preview_item(weapon, trinket_name ~= mod.NO_TRINKET and trinket_name or nil, skin)
end

-- The items are shared with the rest of the game, only the fields set on the copy are different.
-- skin, trinket_name: nil for what the weapon really has
mod.make_skinned_weapon = function(self, weapon, skin, trinket_name)
  local skinned_weapon = table.clone_instance(weapon)

  trinket_name = trinket_name or Items.get_current_equipped_trinket(weapon)

  if skin then
    rawset(skinned_weapon, "slot_weapon_skin", skin.name)
  end

  if trinket_name then
    rawset(skinned_weapon, "attachments", table.clone_instance(as_table(weapon.attachments)))

    hang_trinket(skinned_weapon, trinket_name, skin or weapon.slot_weapon_skin)
  end

  return skinned_weapon
end

-- Item used to make the picture of a weapon, it's done like in the weapon cosmetics menu of the game.
-- skin, trinket_name: nil for what the weapon really has
mod.make_weapon_picture_item = function(self, weapon, skin, trinket_name)
  local picture_item = MasterItems.get_ui_item_instance(weapon)

  picture_item.gear_id = PICTURE_ID .. (weapon.gear_id or weapon.name) .. (skin and skin.name or "") .. (trinket_name or "")

  if skin then
    picture_item.slot_weapon_skin = skin
    picture_item.__gear.masterDataInstance.overrides.slot_weapon_skin = skin.name
  end

  if skin or trinket_name then
    hang_trinket(picture_item, trinket_name or Items.get_current_equipped_trinket(weapon), skin or weapon.slot_weapon_skin)
  end

  return picture_item
end

mod.is_weapon_picture_item = function(self, item)
  return type(item.gear_id) == "string" and string.find(item.gear_id, PICTURE_ID, 1, true) == 1
end

-- The weapons of the player in the menus. The previews made by the game are used to choose a skin or a trinket, they aren't
-- changed.
mod.get_menu_weapon = function(self, item)
  local is_own_weapon = rawget(item, "__gear") and not (rawget(item, "__data") or rawget(item, "__is_preview_item") or rawget(item, "__is_ui_item_preview"))
  local slot_name = as_table(item.slots)[1]

  return is_own_weapon and WEAPON_SLOTS[slot_name] and mod:get_restyled_item(slot_name, item) or item
end

local indexed_items = nil
local weapons_by_template = {}
local skins_by_template = {}

local function update_index()
  if indexed_items == MasterItems.get_cached() then
    return
  end

  indexed_items = MasterItems.get_cached()
  weapons_by_template = {}
  skins_by_template = {}

  for item_name, item in pairs(indexed_items or {}) do
    if mod:is_catalog_item(item) and item.item_type == "WEAPON_SKIN" then
      local added = {}

      for _, template_name in pairs(as_table(item.weapon_template_restriction)) do
        if type(template_name) == "string" and template_name ~= "" and not added[template_name] then
          added[template_name] = true
          skins_by_template[template_name] = skins_by_template[template_name] or {}
          table.insert(skins_by_template[template_name], item)
        end
      end
    elseif mod:is_catalog_item(item) and Items.is_weapon(item.item_type) and mod:shorten_item_name(item_name) == item.weapon_template then
      -- the unfinished weapons and the ones of the bots have other names
      weapons_by_template[item.weapon_template] = item
    end
  end

  for _, skins in pairs(skins_by_template) do
    table.sort(skins, function(a, b)
      return a.name < b.name
    end)
  end
end

local function join_names(items)
  local names = {}

  for _, item in ipairs(as_table(items)) do
    names[#names + 1] = tostring(get_name(item))
  end

  return table.concat(names, ",")
end

local function add_parts(parts, path, attachments, skin_attachments)
  for name, attachment in pairs(as_table(attachments)) do
    local skin_attachment = as_table(as_table(skin_attachments)[name])

    -- the charms aren't part of the look
    if not string.find(name, "trinket", 1, true) then
      local part_name = get_name(skin_attachment.item) or get_name(attachment.item)

      if part_name then
        -- A skin can keep the same mesh and change only a part's finish.
        local finishes = join_names(skin_attachment.material_override_items)
        local defaults = join_names(attachment.material_override_items)

        parts[#parts + 1] = path .. name .. "=" .. part_name .. "," .. (finishes ~= "" and finishes or defaults)
      end

      add_parts(parts, path .. name .. "/", attachment.children, skin_attachment.children)
    end
  end
end

-- the same text for the weapons that look the same
local function get_look(weapon, skin)
  local parts = {}

  add_parts(parts, "", weapon.attachments, skin and skin.attachments)
  table.sort(parts)

  for _, item in ipairs({ weapon, skin }) do
    parts[#parts + 1] = join_names(item.material_override_items)
  end

  return table.concat(parts, ";")
end

-- Some of the skins are the normal look of one of the marks, anyone can have it by using this mark. Returns the mark.
local function get_mark_with_look(skin)
  local template_names = as_table(skin.weapon_template_restriction)

  for _, template_name in ipairs(template_names) do
    local weapon = weapons_by_template[template_name]
    local look = weapon and get_look(weapon, skin)

    for _, mark_name in ipairs(template_names) do
      local mark = weapons_by_template[mark_name]

      if look and mark and get_look(mark, {}) == look then
        return mark
      end
    end
  end
end

-- Matching a default mark is useful for the label only. Never discard a
-- finish just because it has no label or shares the same parts as a mark.
local function get_standard_mark(skin)
  if type(skin.source) == "string" and skin.source ~= "" and skin.source ~= "none" then
    return nil
  end

  if type(skin.display_name) == "string" and skin.display_name ~= "" and Managers.localization:exists(skin.display_name) then
    return nil
  end

  for _, flag in pairs(as_table(skin.feature_flags)) do
    if type(flag) == "string" and string.find(flag, "^ROTATION") then
      return nil
    end
  end

  return get_mark_with_look(skin)
end

mod.get_listed_skins = function(self, weapon)
  update_index()

  local own_skin_name = get_name(weapon.slot_weapon_skin)
  local listed_skins, seen = {}, {}

  for _, skin in ipairs(skins_by_template[weapon.weapon_template] or {}) do
    -- The currently equipped skin already has its own Original entry.
    if skin.name ~= own_skin_name and not seen[skin.name] then
      seen[skin.name] = true
      local ok, mark = pcall(get_standard_mark, skin)

      listed_skins[#listed_skins + 1] = { skin = skin, mark = ok and mark or nil }
    end
  end

  return listed_skins
end
