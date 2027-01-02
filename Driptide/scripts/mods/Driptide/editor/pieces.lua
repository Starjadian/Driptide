local mod = get_mod("Driptide")

local Archetypes = require("scripts/settings/archetype/archetypes")
local ItemPackage = require("scripts/foundation/managers/package/utilities/item_package")
local ItemSourceSettings = require("scripts/settings/item/item_source_settings")
local Items = require("scripts/utilities/items")
local MasterItems = require("scripts/backend/master_items")

local Catalog = mod.editor_catalog

-- The outfits are made of several pieces: torso, sleeves, gloves.. A piece can be used with another outfit.
local Pieces = {}

local MAIN_UNIT = "main_unit"

Pieces.MAIN_UNIT = MAIN_UNIT

-- the items used by the game when nothing is worn in a slot
Pieces.EMPTY_OUTFITS =
{
  slot_gear_head = "content/items/characters/player/human/gear_head/empty_headgear",
  slot_gear_extra_cosmetic = "content/items/characters/player/human/backpacks/empty_backpack",
}

local function as_table(value)
  return type(value) == "table" and value or {}
end

Pieces.get_item_name = function(item)
  -- other mods can change this function
  local success, name = pcall(Items.display_name, item)

  name = success and type(name) == "string" and name or nil

  if name then
    -- a few names have spaces around them, and other mods can add colors
    name = string.match(string.gsub(name, "{#.-}", ""), "^%s*(.-)%s*$")
  end

  -- some of the items don't have a name in the game, the characters above 127 are the ones of the other alphabets
  if name and string.find(name, "[%w\128-\255]") and not string.find(name, "^<unlocalized") then
    return name
  end

  return Catalog.get_readable_name(mod:shorten_item_name(item.name))
end

-- how an item can be obtained, nil if the game doesn't say it
Pieces.get_source_label = function(item)
  local settings = item.source and rawget(ItemSourceSettings, item.source)

  if type(settings) ~= "table" or type(settings.display_name) ~= "string" or settings.display_name == "" then
    return nil
  end

  -- some of the texts also have a place for the name of the penance or of the event
  local ok, label = pcall(Localize, settings.display_name, true, { achievement_label = "", live_event_label = "" })

  if not ok or type(label) ~= "string" or string.find(label, "^<unlocalized") then
    return nil
  end

  return string.match(string.gsub(label, "{.-}", ""), "^%s*(.-)%s*$")
end

-- Keep the raw source searchable even if no localized label exists.
local function source_keywords(item)
  local words = { type(item.source) == "string" and item.source or "" }

  for _, flag in pairs(as_table(item.feature_flags)) do
    if type(flag) == "string" then
      words[#words + 1] = string.find(flag, "^ROTATION") and "store " .. flag or flag
    end
  end

  for _, class in pairs(as_table(item.archetypes)) do
    if type(class) == "string" then
      words[#words + 1] = class
    end
  end

  return table.concat(words, " ")
end

Pieces.get_outfit_name = function(item_name)
  local outfit = MasterItems.get_item(item_name)

  return outfit and Pieces.get_item_name(outfit) or Catalog.get_readable_name(mod:shorten_item_name(item_name))
end

-- the torso of a few outfits is in the folder of the small attachments
local function set_missing_torso(pieces)
  for _, piece in ipairs(pieces) do
    if piece.is_main or piece.folder == "gear_torso" then
      return
    end
  end

  for _, piece in ipairs(pieces) do
    local item = piece.folder == "gear_attachments" and MasterItems.get_item(piece.item_name)

    if item and string.find(item.base_unit or "", "torso", 1, true) then
      piece.folder = "gear_torso"
      piece.label = "Torso"

      return
    end
  end
end

local pieces_by_outfit = {}
local listed_items = nil

-- Pieces of an outfit, sorted: item_name, name (of the attachment), folder, label, is_main (it's the unit of the item)
Pieces.get_outfit_pieces = function(item)
  if listed_items ~= MasterItems.get_cached() then
    listed_items = MasterItems.get_cached()
    pieces_by_outfit = {}
  end

  local pieces = pieces_by_outfit[item.name]

  if pieces then
    return pieces
  end

  pieces = {}

  local function add_piece(item_name, name)
    pieces[#pieces + 1] =
    {
      item_name = item_name,
      name = name,
      folder = string.match(item_name, "([^/]+)/[^/]+$") or "",
      label = Catalog.get_part_label(item_name),
      is_main = name == MAIN_UNIT,
    }
  end

  if mod:has_main_unit(item) then
    add_piece(item.name, MAIN_UNIT)
  end

  for name, attachment in pairs(as_table(item.attachments)) do
    -- a few of them don't exist anymore
    local part_name = mod:get_attachment_item_name(attachment)

    if part_name and MasterItems.get_item(part_name) then
      add_piece(part_name, name)
    end
  end

  set_missing_torso(pieces)

  table.sort(pieces, function(a, b)
    if a.is_main ~= b.is_main then
      return a.is_main
    end

    -- attachment_2 is before attachment_10
    local a_id, b_id = tonumber(string.match(a.name, "%d+")) or 0, tonumber(string.match(b.name, "%d+")) or 0

    if a_id ~= b_id then
      return a_id < b_id
    end

    return a.item_name < b.item_name
  end)

  pieces_by_outfit[item.name] = pieces

  return pieces
end

-- source_name: name of the outfit, if it's known
Pieces.get_label = function(item_name, source_name)
  local outfit = source_name and MasterItems.get_item(source_name)

  for _, piece in ipairs(outfit and Pieces.get_outfit_pieces(outfit) or {}) do
    if piece.item_name == item_name then
      return piece.label
    end
  end

  return Catalog.get_part_label(item_name)
end

-- the same for all the pieces that look the same
Pieces.get_id = function(item_name, source_name)
  local id = item_name

  for _, override in ipairs(mod:get_source_materials(source_name, item_name)) do
    if override ~= "" then
      id = id .. "|" .. override
    end
  end

  return id
end

-- pieces needed to wear an outfit, its own unit comes with everything that's attached to it
Pieces.get_wearable_pieces = function(outfit)
  local pieces = Pieces.get_outfit_pieces(outfit)

  return pieces[1] and pieces[1].is_main and { pieces[1] } or pieces
end

-- name of the class that can wear an outfit, nil if there are several
local function get_class_name(outfit)
  local names = as_table(outfit.archetypes)
  local archetype = #names == 1 and rawget(Archetypes, names[1])

  return archetype and archetype.archetype_name and Localize(archetype.archetype_name)
end

local function is_usable(outfit, slot_name)
  -- Empty slots have their own choice. Models requiring a different rig
  -- cannot be attached with the character's normal animations.
  return mod:is_catalog_item(outfit) and outfit.name ~= Pieces.EMPTY_OUTFITS[slot_name]
    and next(as_table(outfit.breed_base_unit)) == nil
end

-- false if the item isn't in the files of the game
local function is_available(item_name)
  local item = MasterItems.get_item(item_name)
  local base_unit = item and item.base_unit

  return type(base_unit) == "string" and base_unit ~= "" and (Managers.package:package_is_known(base_unit) or Application.can_get_resource("package", base_unit))
end

local listed_gear, listed_choices = nil, {}

-- the lists are only made again when the gear changes, nil while it's being loaded
local function get_list(key, make)
  if listed_gear ~= mod.gear_per_slot_per_breed then
    listed_gear = mod.gear_per_slot_per_breed
    listed_choices = {}
  end

  if listed_gear and not listed_choices[key] then
    listed_choices[key] = make(listed_gear)
  end

  return listed_choices[key]
end

local function sort_choices(choices)
  table.sort(choices, function(a, b)
    if a.is_empty ~= b.is_empty then
      return a.is_empty == true
    end

    -- the outfits of the class of the character are the first ones
    if a.is_own_class ~= b.is_own_class then
      return a.is_own_class
    elseif a.name ~= b.name then
      return a.name < b.name
    elseif a.label ~= b.label then
      return a.label < b.label
    end

    return a.id < b.id
  end)

  return choices
end

-- usable outfits of a slot: name of the item, item, readable name, name of the class
local function get_outfits(gear, slot_name, breed, include_parts)
  local outfits, parts = {}, {}

  for _, item_name in ipairs(gear[breed] and gear[breed][slot_name] or {}) do
    local outfit = MasterItems.get_item(item_name)

    if is_usable(outfit, slot_name) then
      local full = table.array_contains(as_table(outfit.slots), slot_name)

      if full or include_parts then
        local list = full and outfits or parts

        list[#list + 1] = { item_name = item_name, item = outfit, name = Pieces.get_item_name(outfit), class_name = get_class_name(outfit) }
      end
    end
  end

  -- Prefer the complete outfit's name and picture when it also supplies
  -- an identical loose part. Loose parts never replace an entire outfit.
  table.append(outfits, parts)

  return outfits
end

-- the texts that aren't empty on a single line
local function join(...)
  local texts = {}

  for i = 1, select("#", ...) do
    local text = select(i, ...)

    if text and text ~= "" then
      texts[#texts + 1] = text
    end
  end

  return table.concat(texts, "  ·  ")
end

-- outfit: item_name, item, name, class_name (nil if several classes can wear it)
local function make_choice(outfit, archetype_name, id, item_name, label)
  local archetypes = as_table(outfit.item.archetypes)
  local is_own_class = next(archetypes) == nil or table.array_contains(archetypes, archetype_name)
  local source_label = Pieces.get_source_label(outfit.item)

  return
  {
    id = id,
    item_name = item_name,
    source = outfit.item_name,
    label = label,
    title = join(label, outfit.class_name),
    name = outfit.name,
    description = join(outfit.class_name, source_label),
    tag = not is_own_class and outfit.class_name or nil,
    search = Catalog.get_search_text(table.concat({ label, outfit.name, outfit.class_name or "", source_label or "", source_keywords(outfit.item), mod:shorten_item_name(outfit.item_name) }, " ")),
    is_own_class = is_own_class,
  }
end

-- Pieces that can be used in a slot, sorted: id, item_name, source (name of the outfit), folder, label, title, name, search
Pieces.get_choices = function(slot_name, breed, archetype_name)
  return get_list("pieces " .. slot_name .. breed .. archetype_name, function(gear)
    local choices = {}
    local is_listed = {}

    for _, outfit in ipairs(get_outfits(gear, slot_name, breed, true)) do
      local pieces = Pieces.get_outfit_pieces(outfit.item)

      for _, piece in ipairs(pieces) do
        local id = Pieces.get_id(piece.item_name, outfit.item_name)

        -- the unit of an outfit can't be used without its other pieces
        if not is_listed[id] and not (piece.is_main and #pieces > 1) and is_available(piece.item_name) then
          is_listed[id] = true

          local choice = make_choice(outfit, archetype_name, id, piece.item_name, piece.label)

          choice.folder = piece.folder
          choices[#choices + 1] = choice
        end
      end
    end

    return sort_choices(choices)
  end)
end

-- The same with complete outfits, their id is the name of the item. The tag is only there for the ones of another class.
Pieces.get_outfits = function(slot_name, breed, archetype_name)
  return get_list("outfits " .. slot_name .. breed .. archetype_name, function(gear)
    local choices = {}
    local empty_name = Pieces.EMPTY_OUTFITS[slot_name]
    local empty_item = empty_name and MasterItems.get_item(empty_name)

    if empty_item then
      local choice = make_choice({ item_name = empty_name, item = empty_item, name = Pieces.get_item_name(empty_item) }, archetype_name, empty_name, nil, "")

      choice.is_empty = true
      choices[1] = choice
    end

    for _, outfit in ipairs(get_outfits(gear, slot_name, breed)) do
      local pieces = Pieces.get_wearable_pieces(outfit.item)
      local is_complete = #pieces > 0

      for _, piece in ipairs(pieces) do
        is_complete = is_complete and is_available(piece.item_name)
      end

      if is_complete then
        choices[#choices + 1] = make_choice(outfit, archetype_name, outfit.item_name, nil, "")
      end
    end

    return sort_choices(choices)
  end)
end

local function get_packages(item)
  return ItemPackage.compile_item_instance_dependencies(item, MasterItems.get_cached(), nil, nil)
end

-- false if something that a skin adds to an item isn't in the files of the game
local function is_skin_available(item, skin, own_packages)
  for package_name, _ in pairs(get_packages(mod:make_skinned_item(item, skin))) do
    if not (own_packages[package_name] or Managers.package:package_is_known(package_name) or Application.can_get_resource("package", package_name)) then
      return false
    end
  end

  return true
end

local function mark_label(mark)
  return Items.weapon_lore_pattern_name(mark) .. " " .. Items.weapon_lore_mark_name(mark)
end

-- The same with the skins of a weapon, their id is the name of the skin.
-- weapon: item of the player, not the one that is shared by all the weapons with the same name
Pieces.get_skins = function(weapon)
  local own_skin = weapon.slot_weapon_skin
  if type(own_skin) == "table" then
    own_skin = own_skin.name
  end

  return get_list("skins " .. weapon.name .. " " .. (own_skin or ""), function()
    local choices = {}
    local own_packages = get_packages(weapon)

    for _, listed in ipairs(mod:get_listed_skins(weapon)) do
      local skin, mark = listed.skin, listed.mark

      -- A missing dependency on one variant should not hide the entire list.
      local ok, available = pcall(is_skin_available, weapon, skin, own_packages)

      if ok and available then
        local full_name = Pieces.get_item_name(skin)
        -- "Infantry Autogun (Fire Wastes Camo)": all the skins of the list are for the same weapon
        local name = string.match(full_name, "%(([^()]+)%)$") or full_name
        local source_label = Pieces.get_source_label(skin)

        if mark then
          local named, label = pcall(mark_label, mark)

          if named then
            name = label
            source_label = mod:localize("editor_standard_look")
          else
            mark = nil
          end
        end

        choices[#choices + 1] =
        {
          id = skin.name,
          name = name,
          description = source_label,
          tag = mark and source_label or nil,
          search = Catalog.get_search_text(table.concat({ name, full_name, source_label or "", source_keywords(skin), mod:shorten_item_name(skin.name) }, " ")),
          is_standard = mark ~= nil,
        }
      end
    end

    -- the staffs share their skins, there's one with the same name for each of them
    local counts = {}

    for _, choice in ipairs(choices) do
      counts[choice.name] = (counts[choice.name] or 0) + 1
    end

    for _, choice in ipairs(choices) do
      if counts[choice.name] > 1 then
        local skin = MasterItems.get_item(choice.id)
        local preview = skin and skin.preview_item
        local model = type(preview) == "string" and preview ~= "" and MasterItems.get_item(preview)

        choice.tag = mod:shorten_item_name(choice.id)

        if model then
          local ok, family = pcall(Items.weapon_lore_family_name, model)

          if ok and type(family) == "string" and family ~= "" then
            choice.tag = family
          end
        end

        choice.search = choice.search .. " " .. Catalog.get_search_text(choice.tag)
      end
    end

    table.sort(choices, function(a, b)
      if a.is_standard ~= b.is_standard then
        return a.is_standard
      elseif a.name ~= b.name then
        return a.name < b.name
      end

      return a.id < b.id
    end)

    return choices
  end)
end

-- The trinkets, their id is the name of the item. The list is the same for all the weapons.
Pieces.get_trinkets = function()
  return get_list("trinkets", function()
    local choices = {}

    for _, trinket in ipairs(mod:get_listed_trinkets()) do
      if is_available(trinket.name) then
        local name = Pieces.get_item_name(trinket)
        local source_label = Pieces.get_source_label(trinket)

        choices[#choices + 1] =
        {
          id = trinket.name,
          name = name,
          description = source_label,
          search = Catalog.get_search_text(table.concat({ name, source_label or "", source_keywords(trinket), mod:shorten_item_name(trinket.name) }, " ")),
        }
      end
    end

    table.sort(choices, function(a, b)
      if a.name ~= b.name then
        return a.name < b.name
      end

      return a.id < b.id
    end)

    return choices
  end)
end

-- The same with the skins of a companion: the dog of the Arbitrator, the servo skull of the Skitarius.
-- companion: item of the player
Pieces.get_companion_skins = function(companion)
  return get_list("companion " .. companion.name, function()
    local choices = {}
    local own_packages = get_packages(companion)

    for _, skin in ipairs(mod:get_listed_companion_skins(companion)) do
      local ok, available = pcall(is_skin_available, companion, skin, own_packages)

      if ok and available then
        local name = Pieces.get_item_name(skin)
        local source_label = Pieces.get_source_label(skin)

        choices[#choices + 1] =
        {
          id = skin.name,
          name = name,
          description = source_label,
          search = Catalog.get_search_text(table.concat({ name, source_label or "", source_keywords(skin), mod:shorten_item_name(skin.name) }, " ")),
        }
      end
    end

    table.sort(choices, function(a, b)
      if a.name ~= b.name then
        return a.name < b.name
      end

      return a.id < b.id
    end)

    return choices
  end)
end

mod.editor_pieces = Pieces

return Pieces
