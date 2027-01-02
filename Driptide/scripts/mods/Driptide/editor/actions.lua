local mod = get_mod("Driptide")

local MasterItems = require("scripts/backend/master_items")

local Catalog = mod.editor_catalog
local Fit = mod.editor_fit
local Pieces = mod.editor_pieces

-- What the editor does to the look of the character. Every change can be undone.
local Actions = {}

local MAX_UNDO_COUNT = 40

local WHOLE_ITEM = "whole_item"

Actions.WHOLE_ITEM = WHOLE_ITEM

local undo_stack, redo_stack = {}, {}

-- the last element chosen for each group, only used to recognize the ones that look the same
local chosen_names = {}

-- Every outfit and every skin has its own colors, fit.. They are kept while the editor is open, going back to something
-- that was worn before also brings them back: slot -> id of what was worn -> data
local kept_looks = {}

-- called with the list of the slots that changed
Actions.on_changed = nil

local cached_values = {}
local cached_data = nil

local function clear_cache()
  cached_values = {}
  cached_data = mod.current_slots_data
end

-- the editor asks for the same values every frame, they only change with the data
local function cached(func)
  return function(a, b, c)
    if cached_data ~= mod.current_slots_data then
      clear_cache()
    end

    local values = cached_values[func]

    if not values then
      values = {}
      cached_values[func] = values
    end

    local id = (a or "") .. "|" .. (b or "") .. "|" .. (c or "")
    local value = values[id]

    if not value then
      value = { func(a, b, c) }
      values[id] = value
    end

    return value[1]
  end
end

local GEAR_SLOTS = { "slot_gear_head", "slot_gear_upperbody", "slot_gear_lowerbody", "slot_gear_extra_cosmetic" }
local SKIN_SLOTS = { "slot_companion_gear_full", "slot_primary", "slot_secondary" }

local ORIGINAL = "original"

Actions.ORIGINAL = ORIGINAL

local function get_data()
  return mod.current_slots_data
end

-- the original item of a slot, without any customization
Actions.get_item = cached(function(slot_name)
  local profile = mod:get_current_profile()
  local item = mod:get_slot_item(slot_name) or profile and profile.loadout[slot_name]

  return item and item.name and MasterItems.get_item(item.name)
end)

local function get_snapshot()
  return { data = table.clone(get_data()), character_id = mod:persistent_table("data").character_id }
end

local function push(stack, snapshot)
  stack[#stack + 1] = snapshot

  if #stack > MAX_UNDO_COUNT then
    table.remove(stack, 1)
  end
end

local function is_equal(a, b)
  if type(a) ~= "table" or type(b) ~= "table" then
    return a == b
  end

  for key, value in pairs(a) do
    if not is_equal(value, b[key]) then
      return false
    end
  end

  for key, _ in pairs(b) do
    if a[key] == nil then
      return false
    end
  end

  return true
end

-- slots that don't have the same look with the other data
local function get_changed_slots(data, other_data)
  local is_changed = {}

  for _, slot_name in ipairs(mod.all_slots) do
    is_changed[slot_name] = not is_equal(data[slot_name] or {}, other_data[slot_name] or {})
  end

  for _, slot_name in ipairs(GEAR_SLOTS) do
    local item = Actions.get_item(slot_name)
    local item_name = item and item.name

    if item_name and not is_equal(data.gear_customization_data[item_name], other_data.gear_customization_data[item_name]) then
      is_changed[slot_name] = true
    end
  end

  for _, slot_name in ipairs(SKIN_SLOTS) do
    local item = Actions.get_item(slot_name)

    if item and not mod:is_same_style(slot_name, item, data, other_data) then
      is_changed[slot_name] = true
    end
  end

  if not is_equal(data.body_customization_data, other_data.body_customization_data) then
    is_changed.slot_gear_head = true
    is_changed.slot_gear_upperbody = true
    is_changed.slot_gear_lowerbody = true
  end

  local slots = {}

  for _, slot_name in ipairs(mod.all_slots) do
    if is_changed[slot_name] then
      slots[#slots + 1] = slot_name
    end
  end

  return slots
end

-- true if something has to go back to its original look
local function has_removed_values(previous_slot_data, slot_data)
  for data_type, values in pairs(previous_slot_data or {}) do
    if type(values) == "table" then
      for key, _ in pairs(values) do
        if not (slot_data and slot_data[data_type]) or slot_data[data_type][key] == nil then
          return true
        end
      end
    end
  end

  return false
end

local function has_new_style(slot_name, previous_data)
  local item = Actions.get_item(slot_name)

  return item ~= nil and not mod:is_same_style(slot_name, item, get_data(), previous_data)
end

local function refresh_character(slot_name, previous_data)
  local slot_data = get_data()[slot_name]

  if mod.material_only_slots[slot_name] and not has_new_style(slot_name, previous_data) and not has_removed_values(previous_data[slot_name], slot_data) then
    -- the item doesn't have to be equipped again
    for _, unit in ipairs(mod:get_slot_units(slot_name)) do
      mod.apply_custom_material_override(unit, slot_data)
    end
  else
    mod:refresh_slot(slot_name)
  end

  local player = Managers.player:local_player_safe(1)

  if player and (slot_name == "slot_primary" or slot_name == "slot_secondary") then
    mod:apply_customization_to_back_weapons(player.player_unit, slot_name)
  end
end

local function apply(previous_data)
  clear_cache()

  local slots = get_changed_slots(get_data(), previous_data)

  mod:save_current_loadout()

  for _, slot_name in ipairs(slots) do
    refresh_character(slot_name, previous_data)
  end

  if Actions.on_changed then
    Actions.on_changed(slots)
  end
end

-- func: modifies the data
local function change(func)
  local snapshot = get_snapshot()

  func()
  clear_cache()

  if not is_equal(snapshot.data, get_data()) then
    push(undo_stack, snapshot)

    redo_stack = {}

    apply(snapshot.data)
  end
end

Actions.clear_history = function()
  clear_cache()

  undo_stack, redo_stack = {}, {}
  chosen_names = {}
  kept_looks = {}
end

local function restore(from, to)
  local snapshot = from[#from]

  if not snapshot then
    return
  end

  -- the character was changed in the meantime
  if snapshot.character_id ~= mod:persistent_table("data").character_id then
    Actions.clear_history()

    return
  end

  from[#from] = nil

  local previous = get_snapshot()

  push(to, previous)

  mod.current_slots_data = mod:validate_slots_data(snapshot.data)

  apply(previous.data)
end

Actions.undo = function()
  restore(undo_stack, redo_stack)
end

Actions.redo = function()
  restore(redo_stack, undo_stack)
end

Actions.can_undo = function()
  return #undo_stack > 0
end

Actions.can_redo = function()
  return #redo_stack > 0
end

local function get_gear_data(slot_name)
  local item = Actions.get_item(slot_name)

  return item and get_data().gear_customization_data[item.name]
end

Actions.get_gear_data = get_gear_data

-- the data of the gear only exists once it has been customized
local function make_gear_data(slot_name)
  mod:load_slot_data(slot_name)

  return get_gear_data(slot_name)
end

-- Parts of the item of a slot, sorted:
-- item_name, label
-- original_name: part of the item that it replaces, it's the same one if it wasn't swapped. nil for the added parts
-- is_swapped, is_extra (added by the player), source (name of the outfit it comes from, if it's another one)
Actions.get_parts = cached(function(slot_name)
  local item = Actions.get_item(slot_name)
  local parts = {}

  if not item or mod.material_only_slots[slot_name] then
    return parts
  end

  local gear_data = get_data().gear_customization_data[item.name]
  local attachments_data = gear_data and gear_data.attachments or {}
  local new_names = {}
  local is_replacement = {}

  for item_name, attachment_data in pairs(attachments_data) do
    local replaced_data = attachment_data.is_extra and attachment_data.replaces and attachments_data[attachment_data.replaces]

    if replaced_data and replaced_data.is_visible == false then
      new_names[attachment_data.replaces] = item_name
      is_replacement[item_name] = true
    end
  end

  for _, piece in ipairs(Pieces.get_outfit_pieces(item)) do
    local item_name = new_names[piece.item_name] or piece.item_name
    local source = attachments_data[item_name] and attachments_data[item_name].source

    parts[#parts + 1] =
    {
      item_name = item_name,
      original_name = piece.item_name,
      label = piece.label,
      folder = piece.folder,
      is_swapped = item_name ~= piece.item_name or source ~= nil,
      source = source,
    }
  end

  local extra_parts = {}

  for item_name, attachment_data in pairs(attachments_data) do
    if attachment_data.is_extra and not is_replacement[item_name] then
      extra_parts[#extra_parts + 1] = { item_name = item_name, label = Pieces.get_label(item_name, attachment_data.source), is_extra = true, source = attachment_data.source }
    end
  end

  table.sort(extra_parts, function(a, b)
    return a.item_name < b.item_name
  end)

  table.append(parts, extra_parts)

  -- "Extra 1", "Extra 2"..
  local counts, indexes = {}, {}

  for _, part in ipairs(parts) do
    counts[part.label] = (counts[part.label] or 0) + 1
  end

  for _, part in ipairs(parts) do
    local label = part.label

    if counts[label] > 1 then
      indexes[label] = (indexes[label] or 0) + 1
      part.label = label .. " " .. indexes[label]
    end
  end

  return parts
end)

-- original_name: name of a part of the item
Actions.get_part = function(slot_name, original_name)
  for _, part in ipairs(Actions.get_parts(slot_name)) do
    if part.original_name == original_name then
      return part
    end
  end
end

local function get_part_data(slot_name, part_name)
  local gear_data = get_gear_data(slot_name)

  return gear_data and gear_data.attachments and gear_data.attachments[part_name]
end

-- the unit of the item isn't an attachment, it only has data when it's hidden, replaced or painted
local function make_part_data(slot_name, part_name)
  local gear_data = make_gear_data(slot_name)

  if not gear_data then
    return nil
  end

  local attachments_data = gear_data.attachments

  if not attachments_data[part_name] and part_name == Actions.get_item(slot_name).name then
    attachments_data[part_name] = { is_visible = true, customize = true, name = Pieces.MAIN_UNIT, material_overrides = {} }
  end

  return attachments_data[part_name], gear_data
end

-- everything that was changed on the item, or on one of its parts
Actions.get_material = cached(function(slot_name, part_name)
  if part_name == WHOLE_ITEM then
    return mod:custom_preset_slot_to_material(get_data()[slot_name])
  end

  return mod:get_attachment_material(get_part_data(slot_name, part_name) or {})
end)

-- the element used by the item or one of its parts, nil if it has its original look
Actions.get_used = cached(function(slot_name, part_name, group)
  local material = Actions.get_material(slot_name, part_name)

  if next(material.texture_overrides) or next(material.property_overrides) then
    return Catalog.find_used(group, material, chosen_names[group])
  end
end)

local function has_keys(material, group)
  for _, key in ipairs(Catalog.GROUP_KEYS[group] or {}) do
    if material.texture_overrides[key] or material.property_overrides[key] ~= nil then
      return true
    end
  end

  return false
end

-- true even if the element isn't recognized (made by an older version, or by hand)
Actions.is_changed = function(slot_name, part_name, group)
  return has_keys(Actions.get_material(slot_name, part_name), group)
end

local SLOT_DATA_TYPES = { "number", "scalar", "scalar2", "scalar3", "scalar4", "textures" }

local function remove_group_from_slot(slot_name, group)
  local slot_data = get_data()[slot_name]

  if not slot_data then
    return
  end

  for _, data_type in ipairs(SLOT_DATA_TYPES) do
    if slot_data[data_type] then
      for _, key in ipairs(Catalog.GROUP_KEYS[group] or {}) do
        slot_data[data_type][key] = nil
      end

      -- an empty slot isn't customized
      if next(slot_data[data_type]) == nil then
        slot_data[data_type] = nil
      end
    end
  end
end

local GROUP_INDEX = {}

for i, group in ipairs(Catalog.GROUP_ORDER) do
  GROUP_INDEX[group] = i
end

local function set_part_element(part_data, group, name)
  local names = {}

  for _, other_name in ipairs(part_data.material_overrides or {}) do
    if Catalog.get_group(other_name) ~= group then
      names[#names + 1] = other_name
    end
  end

  names[#names + 1] = name

  -- the last ones have priority
  local positions = {}

  for i, other_name in ipairs(names) do
    positions[other_name] = i
  end

  table.sort(names, function(a, b)
    local a_index, b_index = GROUP_INDEX[Catalog.get_group(a)], GROUP_INDEX[Catalog.get_group(b)]

    if a_index ~= b_index then
      return a_index < b_index
    end

    return positions[a] < positions[b]
  end)

  part_data.material_overrides = names

  if group == "color" then
    part_data.area_colors = nil
  end

  -- only used by the presets imported from the old text files
  local material_data = part_data.material_data

  if material_data then
    for _, data_type in ipairs(SLOT_DATA_TYPES) do
      for _, key in ipairs(material_data[data_type] and Catalog.GROUP_KEYS[group] or {}) do
        material_data[data_type][key] = nil
      end
    end
  end
end

-- the materials also have some wear, keep the one that was chosen
local WEAR_GROUPS = { fabric = "dirt", metal = "rust" }

-- name: nil to go back to the original look
Actions.set_element = function(slot_name, part_name, group, name)
  change(function()
    local wear_group = name and WEAR_GROUPS[group]
    local wear = wear_group and Actions.get_used(slot_name, part_name, wear_group)

    if name then
      chosen_names[group] = name
    end

    if part_name == WHOLE_ITEM then
      remove_group_from_slot(slot_name, group)

      if name then
        mod.save_material_override_to_slot(slot_name, mod.item_material_overrides[name])
      end

      if wear then
        remove_group_from_slot(slot_name, wear_group)
        mod.save_material_override_to_slot(slot_name, mod.item_material_overrides[wear.name])
      end
    else
      local part_data = make_part_data(slot_name, part_name)

      if part_data then
        set_part_element(part_data, group, name)

        if wear then
          set_part_element(part_data, wear_group, wear.name)
        end
      end
    end
  end)
end

-- groups: list of the groups to change back to the original look
Actions.clear_elements = function(slot_name, part_name, groups)
  change(function()
    for _, group in ipairs(groups) do
      if part_name == WHOLE_ITEM then
        remove_group_from_slot(slot_name, group)
      else
        local part_data = get_part_data(slot_name, part_name)

        if part_data then
          set_part_element(part_data, group, nil)
        end
      end
    end
  end)
end

-- true if one of the units of an item has the area
local function has_area(item, area, is_only_unit)
  if item.base_unit and item.base_unit ~= "" and Catalog.has_area(item.base_unit, area) then
    return true
  end

  for _, attachment in pairs(not is_only_unit and type(item.attachments) == "table" and item.attachments or {}) do
    local attached_item = type(attachment.item) == "string" and attachment.item ~= "" and MasterItems.get_item(attachment.item)

    if attached_item and has_area(attached_item, area) then
      return true
    end
  end

  return false
end

-- The areas (Catalog.AREAS) that can be seen on a part, or on all the parts together for the whole item. The weapons and
-- companions don't have any: their paint is the only thing that has a color.
Actions.get_areas = cached(function(slot_name, part_name)
  local areas = {}
  local item = Actions.get_item(slot_name)

  for _, area in ipairs(Catalog.AREAS) do
    for _, part in ipairs(Actions.get_parts(slot_name)) do
      local is_included = part_name == WHOLE_ITEM and Actions.is_part_visible(slot_name, part.item_name) or part_name == part.item_name
      local part_item = is_included and MasterItems.get_item(part.item_name)

      if part_item and has_area(part_item, area, part.item_name == item.name) then
        areas[#areas + 1] = area

        break
      end
    end
  end

  return areas
end)

-- texture that the player has chosen for an area, nil if it has its original color
Actions.get_area_color = cached(function(slot_name, part_name, area_key)
  local texture = Actions.get_material(slot_name, part_name).texture_overrides[area_key]

  return texture and texture.resource
end)

-- Names of the items (name -> true) that change when a part is painted, with everything that's attached to them.
-- area_key: nil for all the areas
Actions.get_painted_items = cached(function(slot_name, part_name, area_key)
  local item = Actions.get_item(slot_name)
  local names = {}

  local function add(item_name, is_only_unit)
    local painted_item = not names[item_name] and MasterItems.get_item(item_name)

    if not painted_item then
      return
    end

    names[item_name] = true

    for _, attachment in pairs(not is_only_unit and type(painted_item.attachments) == "table" and painted_item.attachments or {}) do
      if type(attachment.item) == "string" and attachment.item ~= "" then
        add(attachment.item)
      end
    end
  end

  for _, part in ipairs(Actions.get_parts(slot_name)) do
    -- the parts with their own color keep it when the whole item is painted
    local is_painted = part_name == part.item_name or
      part_name == WHOLE_ITEM and Actions.is_part_visible(slot_name, part.item_name) and not (area_key and Actions.get_area_color(slot_name, part.item_name, area_key))

    if is_painted then
      add(part.item_name, part.item_name == item.name)

      -- the main unit of the item was replaced, but it still has the name of the item
      if part.original_name == item.name then
        names[item.name] = true
      end
    end
  end

  return names
end)

-- Paints a single area, the other ones keep their color. texture: nil to go back to the original one
Actions.set_area_color = function(slot_name, part_name, area_key, texture)
  change(function()
    if part_name == WHOLE_ITEM then
      local data = get_data()
      local slot_data = data[slot_name] or {}
      local textures = slot_data.textures or {}

      textures[area_key] = texture

      -- an empty slot isn't customized
      slot_data.textures = next(textures) and textures or nil
      data[slot_name] = slot_data

      return
    end

    local part_data = make_part_data(slot_name, part_name)

    if part_data then
      local texture_overrides = mod:get_attachment_material(part_data).texture_overrides
      local area_colors = {}

      -- the part can have a color for all of its areas
      for _, key in ipairs(Catalog.GROUP_KEYS.color) do
        area_colors[key] = texture_overrides[key] and texture_overrides[key].resource
      end

      area_colors[area_key] = texture

      set_part_element(part_data, "color", nil)

      part_data.area_colors = next(area_colors) and area_colors or nil
    end
  end)
end

Actions.is_part_painted = function(slot_name, part_name)
  local part_data = get_part_data(slot_name, part_name)

  return part_data ~= nil and
    (#(part_data.material_overrides or {}) > 0 or next(part_data.area_colors or {}) ~= nil or next(part_data.material_data or {}) ~= nil)
end

Actions.is_part_visible = function(slot_name, part_name)
  local part_data = get_part_data(slot_name, part_name)

  return not part_data or part_data.is_visible ~= false
end

-- the body can be visible under the new parts
local function update_fit(slot_name, gear_data)
  Fit.update(slot_name, Actions.get_item(slot_name), gear_data)
end

Actions.toggle_part = function(slot_name, part_name)
  change(function()
    local part_data, gear_data = make_part_data(slot_name, part_name)

    if part_data then
      part_data.is_visible = part_data.is_visible == false

      update_fit(slot_name, gear_data)
    end
  end)
end

Actions.has_extra_part = function(slot_name, part_name)
  local part_data = get_part_data(slot_name, part_name)

  return part_data ~= nil and part_data.is_extra == true
end

local function add_piece(slot_name, gear_data, item_name, source, replaced_name)
  local part_data = mod:make_extra_attach_data(item_name, Actions.get_item(slot_name))

  part_data.source = source
  part_data.replaces = replaced_name

  gear_data.attachments[item_name] = part_data
end

-- adds a part of another outfit
Actions.add_part = function(slot_name, part_name, source)
  change(function()
    local gear_data = make_gear_data(slot_name)
    local part_data = gear_data and gear_data.attachments[part_name]

    -- the parts of the item can't be there twice
    if gear_data and (not part_data or part_data.is_extra) then
      add_piece(slot_name, gear_data, part_name, source)
      update_fit(slot_name, gear_data)
    end
  end)
end

Actions.remove_part = function(slot_name, part_name)
  change(function()
    local gear_data = make_gear_data(slot_name)

    if gear_data and Actions.has_extra_part(slot_name, part_name) then
      gear_data.attachments[part_name] = nil

      update_fit(slot_name, gear_data)
    end
  end)
end

-- Wears a part of another outfit instead of one of the parts of the item.
-- item_name, source: the new part and the name of its outfit, nil to go back to the original one
Actions.swap_part = function(slot_name, original_name, item_name, source)
  change(function()
    local part = Actions.get_part(slot_name, original_name)
    local part_data, gear_data = make_part_data(slot_name, original_name)

    if not (part and part_data) then
      return
    end

    if part.item_name ~= original_name then
      gear_data.attachments[part.item_name] = nil
    end

    part_data.is_visible = true
    part_data.source = nil

    if item_name == original_name then
      -- the same part with other colors
      part_data.source = source
    elseif item_name then
      part_data.is_visible = false

      add_piece(slot_name, gear_data, item_name, source, original_name)
    end

    update_fit(slot_name, gear_data)
  end)
end

-- Replaces the parts of an item that isn't customized by the ones of an outfit.
local function wear_outfit(slot_name, outfit)
  local item = Actions.get_item(slot_name)
  local gear_data = make_gear_data(slot_name)

  if not gear_data then
    return
  end

  local new_pieces = {}

  for _, piece in ipairs(Pieces.get_wearable_pieces(outfit)) do
    new_pieces[#new_pieces + 1] = piece
  end

  -- returns the first new piece accepted by the function, a piece is only used once
  local function take_piece(is_accepted)
    for i, piece in ipairs(new_pieces) do
      if is_accepted(piece) then
        return table.remove(new_pieces, i)
      end
    end
  end

  local pieces = Pieces.get_outfit_pieces(item)
  local is_done = {}

  -- the same part with other colors
  for _, piece in ipairs(pieces) do
    if take_piece(function(new_piece) return new_piece.item_name == piece.item_name end) then
      make_part_data(slot_name, piece.item_name).source = outfit.name
      is_done[piece.item_name] = true
    end
  end

  for _, piece in ipairs(pieces) do
    if not is_done[piece.item_name] then
      local new_piece = take_piece(function(new_piece) return new_piece.folder == piece.folder end)

      make_part_data(slot_name, piece.item_name).is_visible = false

      if new_piece then
        add_piece(slot_name, gear_data, new_piece.item_name, outfit.name, piece.item_name)
      end
    end
  end

  for _, new_piece in ipairs(new_pieces) do
    add_piece(slot_name, gear_data, new_piece.item_name, outfit.name)
  end

  update_fit(slot_name, gear_data)
end

-- Wears a whole outfit, or uses a skin for a weapon or for the companion.
-- id: name of the outfit or of the skin, ORIGINAL to go back to the item that is really equipped
Actions.wear = function(slot_name, id)
  local item = Actions.get_item(slot_name)
  local worn_id = Actions.get_worn(slot_name)

  if not item or id == worn_id then
    return
  end

  change(function()
    local data = get_data()
    local slot_looks = kept_looks[slot_name] or {}

    kept_looks[slot_name] = slot_looks

    -- nothing is kept when the pieces of several outfits are mixed, it can still be undone
    if worn_id then
      slot_looks[worn_id] = table.clone({ slot_data = data[slot_name], gear_data = get_gear_data(slot_name) })
    end

    local look = table.clone(slot_looks[id] or {})

    data[slot_name] = look.slot_data or {}

    if mod:has_skins(slot_name) then
      mod:set_skin_name(slot_name, item, id ~= ORIGINAL and id or nil)

      return
    end

    data.gear_customization_data[item.name] = look.gear_data

    if id ~= ORIGINAL and not look.gear_data then
      wear_outfit(slot_name, MasterItems.get_item(id))
    end
  end)
end

-- What is worn in a slot: the id used by Actions.wear, nil if it's a mix of several outfits.
Actions.get_worn = cached(function(slot_name)
  if mod:has_skins(slot_name) then
    local item = Actions.get_item(slot_name)
    local skin = item and mod:get_skin(slot_name, item)

    return skin and skin.name or ORIGINAL
  end

  local source, count, is_original = nil, 0, true

  for _, part in ipairs(Actions.get_parts(slot_name)) do
    local is_visible = Actions.is_part_visible(slot_name, part.item_name)

    is_original = is_original and is_visible and not part.is_swapped and not part.is_extra

    if is_visible then
      count = count + 1

      if count > 1 and part.source ~= source then
        return nil
      end

      source = part.source
    end
  end

  if is_original then
    return ORIGINAL
  elseif count == 0 then
    return Pieces.EMPTY_OUTFITS[slot_name]
  end

  local outfit = source and MasterItems.get_item(source)

  return outfit and #Pieces.get_wearable_pieces(outfit) == count and source or nil
end)

-- the weapon of the player, with the trinket that it really has
local function get_own_weapon(slot_name)
  local profile = mod:is_weapon_slot(slot_name) and mod:get_current_profile()

  return profile and profile.loadout[slot_name] or nil
end

Actions.can_have_trinket = cached(function(slot_name)
  local weapon = get_own_weapon(slot_name)

  return weapon ~= nil and mod:can_have_trinket(weapon)
end)

-- what hangs from a weapon: the id used by Actions.set_trinket
Actions.get_trinket = cached(function(slot_name)
  local weapon = get_own_weapon(slot_name)

  return weapon and mod:get_weapon_trinket(weapon) or ORIGINAL
end)

-- id: name of the trinket, mod.NO_TRINKET to remove it, ORIGINAL to go back to the one that the weapon really has
Actions.set_trinket = function(slot_name, id)
  local weapon = get_own_weapon(slot_name)

  if weapon then
    change(function()
      mod:set_trinket_name(weapon, id ~= ORIGINAL and id or nil)
    end)
  end
end

-- mask_*, hide_*: the value of the original item is used until it's changed
Actions.get_fit = cached(function(slot_name, field)
  local gear_data = get_gear_data(slot_name)

  if gear_data and gear_data[field] ~= nil then
    return gear_data[field]
  end

  local item = Actions.get_item(slot_name)

  return item and mod:get_default_gear_data(slot_name, item)[field]
end)

Actions.set_fit = function(slot_name, field, value)
  change(function()
    local gear_data = make_gear_data(slot_name)

    if gear_data then
      gear_data[field] = value

      -- it's not changed anymore when a part is swapped
      gear_data.manual_fit = gear_data.manual_fit or {}
      gear_data.manual_fit[field] = true
    end
  end)
end

local function get_body_data()
  local data = get_data()

  if type(data.body_customization_data) ~= "table" then
    data.body_customization_data = {}
  end

  return data.body_customization_data
end

Actions.get_body = function(field)
  return get_body_data()[field]
end

Actions.toggle_body = function(field)
  change(function()
    local body_data = get_body_data()

    body_data[field] = not body_data[field]
  end)
end

-- name: nil for the original color
Actions.set_hair_color = function(name)
  change(function()
    local body_data = get_body_data()

    body_data.use_custom_hair_color = name ~= nil
    body_data.custom_hair_color = name or ""
  end)
end

Actions.get_hair_color = function()
  local body_data = get_body_data()

  return body_data.use_custom_hair_color and body_data.custom_hair_color or nil
end

local function is_gear_data_changed(slot_name, item, gear_data)
  for name, value in pairs(mod:get_default_gear_data(slot_name, item)) do
    if gear_data[name] ~= nil and gear_data[name] ~= value then
      return true
    end
  end

  for item_name, part_data in pairs(gear_data.attachments or {}) do
    if part_data.is_extra or part_data.source or part_data.is_visible == false or Actions.is_part_painted(slot_name, item_name) then
      return true
    end
  end

  return false
end

Actions.is_slot_changed = cached(function(slot_name)
  if next(get_data()[slot_name] or {}) then
    return true
  end

  if mod:has_skins(slot_name) and (Actions.get_worn(slot_name) ~= ORIGINAL or Actions.get_trinket(slot_name) ~= ORIGINAL) then
    return true
  end

  local item = Actions.get_item(slot_name)
  local gear_data = item and get_data().gear_customization_data[item.name]

  return gear_data ~= nil and not mod.material_only_slots[slot_name] and is_gear_data_changed(slot_name, item, gear_data)
end)

Actions.is_body_changed = function()
  local body_data = get_body_data()

  return (body_data.shirtless or body_data.pantless or Actions.get_hair_color() ~= nil) == true
end

Actions.is_anything_changed = function()
  for _, slot_name in ipairs(mod.all_slots) do
    if mod:is_slot_available(slot_name) and Actions.is_slot_changed(slot_name) then
      return true
    end
  end

  return Actions.is_body_changed()
end

Actions.reset_slot = function(slot_name)
  change(function()
    local data = get_data()
    local item = Actions.get_item(slot_name)

    data[slot_name] = {}
    kept_looks[slot_name] = nil

    if item then
      data.gear_customization_data[item.name] = nil
    end

    if item and mod:has_skins(slot_name) then
      mod:reset_style(slot_name, item)
    end
  end)
end

Actions.reset_body = function()
  change(function()
    get_data().body_customization_data = {}
  end)
end

Actions.reset_everything = function()
  change(function()
    kept_looks = {}
    mod.current_slots_data = mod:default_slot_data()
  end)
end

-- saved looks: id, name, sorted by name
Actions.get_looks = cached(function()
  local looks = {}

  for id, name in pairs(mod.presets_info.presets) do
    if name and mod.presets[id] then
      looks[#looks + 1] = { id = id, name = tostring(name) }
    end
  end

  table.sort(looks, function(a, b)
    local a_name, b_name = string.lower(a.name), string.lower(b.name)

    if a_name ~= b_name then
      return a_name < b_name
    end

    return a.id < b.id
  end)

  return looks
end)

Actions.load_look = function(id)
  local look = mod.presets[id]

  if look then
    mod:load_preset_packages(look)

    change(function()
      kept_looks = {}
      mod.current_slots_data = mod:validate_slots_data(table.clone(look))
    end)
  end
end

local function select_look(id)
  clear_cache()

  mod.selected_preset = id
  mod.selected_preset_name = mod.presets_info.presets[id]
end

Actions.save_look = function(name)
  clear_cache()

  return mod:save_look(name)
end

Actions.overwrite_look = function(id)
  select_look(id)
  mod:override_selected_preset()
end

Actions.rename_look = function(id, name)
  select_look(id)

  mod.new_preset_name = name

  mod:rename_selected_preset()
end

Actions.delete_look = function(id)
  select_look(id)
  mod:deleted_selected_preset()
end

mod.editor_actions = Actions

return Actions
