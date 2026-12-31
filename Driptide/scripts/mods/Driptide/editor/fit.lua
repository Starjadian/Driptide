local mod = get_mod("Driptide")

local MasterItems = require("scripts/backend/master_items")

local Pieces = mod.editor_pieces

-- The outfits hide what's under them: the arms aren't there at all when they are covered by sleeves and gloves. When a
-- piece is replaced the body has to be shown or hidden like it is in the outfit the new piece comes from, there would be
-- holes otherwise.
local Fit = {}

-- position of the wrists and ankles on a limb: 0 is the shoulder or the hips, 1 the end of the fingers or of the feet
local LIMB_END = 0.8

local LIMBS =
{
  slot_gear_upperbody = { hide = "hide_arms", mask = "mask_arms", body_slot = "slot_body_arms", upper = "gear_arms", lower = "gear_hands", has_torso = true },
  slot_gear_lowerbody = { hide = "hide_legs", mask = "mask_legs", body_slot = "slot_body_legs", upper = "gear_legs", lower = "gear_feet" },
}

-- what's covered by the pieces of the head gears
local HAIR_LABELS = table.set({ "Head", "Helmet", "Hood", "Beret" })
local FACE_LABELS = table.set({ "Mask", "Rebreather", "Gas Mask", "Bandana", "Scarf" })

-- visible part of a limb with a mask, and false if the left and the right ones are different
local function get_mask_range(name)
  local masks = mod:get_override_category("player_base_body_mask")
  local mask = mod.custom_masks[name] or masks and masks[name]
  local first, last, is_symmetrical = 0, 1, true

  for _, data in pairs(mask and mask.vector2_material_overrides or {}) do
    if data.property_name == "mask_top_bottom" then
      first, last = data.value[2], 1 - data.value[1]
    elseif data.property_name == "assymetry_right_left_body_mask" then
      is_symmetrical = false
    end
  end

  return first, last, is_symmetrical
end

-- the mask that shows this part of a limb: holes are worse than something that's visible under the clothes
local function find_mask(body_slot, first, last)
  if first < 0.02 and last > 0.98 then
    return ""
  end

  local best_name, best_cost = "", math.huge

  for _, name in ipairs(mod.masks_per_slots[body_slot] or {}) do
    local mask_first, mask_last, is_symmetrical = get_mask_range(name)

    if is_symmetrical then
      local shown = math.max(math.min(last, mask_last) - math.max(first, mask_first), 0)
      local missing = last - first - shown
      local extra = mask_last - mask_first - shown
      local cost = missing * 3 + extra

      if cost < best_cost - 0.001 then
        best_name, best_cost = name, cost
      end
    end
  end

  return best_name
end

-- the pieces that can be seen, with their outfit
local function get_worn_pieces(item, gear_data)
  local worn_pieces = {}

  for _, piece in ipairs(Pieces.get_outfit_pieces(item)) do
    local data = gear_data.attachments[piece.item_name]

    if not data or data.is_visible ~= false then
      -- it can also have the colors of another outfit
      worn_pieces[#worn_pieces + 1] = { piece = piece, outfit = data and data.source and MasterItems.get_item(data.source) or item }
    end
  end

  for item_name, data in pairs(gear_data.attachments) do
    local outfit = data.is_extra and data.is_visible ~= false and data.source and MasterItems.get_item(data.source)

    for _, piece in ipairs(outfit and Pieces.get_outfit_pieces(outfit) or {}) do
      -- the unit of an outfit comes with all of its pieces
      if piece.item_name == item_name or item_name == outfit.name then
        worn_pieces[#worn_pieces + 1] = { piece = piece, outfit = outfit }
      end
    end
  end

  -- the new ones have priority
  table.sort(worn_pieces, function(a, b)
    if a.outfit ~= b.outfit then
      if a.outfit == item or b.outfit == item then
        return b.outfit == item
      end

      return a.outfit.name < b.outfit.name
    end

    return a.piece.item_name < b.piece.item_name
  end)

  return worn_pieces
end

-- Outfits of the pieces accepted by a function, without duplicates. The second value is true if there's only one and all
-- of these pieces are worn.
local function get_outfits(worn_pieces, is_accepted)
  local outfits, count = {}, 0

  for _, worn in ipairs(worn_pieces) do
    if is_accepted(worn.piece, worn.outfit) then
      if not table.array_contains(outfits, worn.outfit) then
        outfits[#outfits + 1] = worn.outfit
      end

      count = count + 1
    end
  end

  if #outfits ~= 1 then
    return outfits, false
  end

  for _, piece in ipairs(Pieces.get_outfit_pieces(outfits[1])) do
    if is_accepted(piece, outfits[1]) then
      count = count - 1
    end
  end

  return outfits, count == 0
end

-- visible part of a limb in an outfit, nil if it's completely hidden
local function get_visible_range(fit, limb)
  if fit[limb.hide] then
    return nil
  end

  local first, last, is_symmetrical = get_mask_range(fit[limb.mask])

  if is_symmetrical then
    return first, last
  end

  -- one of them can be completely visible
  return 0, 1
end

local function has_piece(outfit, folder)
  for _, piece in ipairs(Pieces.get_outfit_pieces(outfit)) do
    if piece.is_main or piece.folder == folder then
      return true
    end
  end

  return false
end

-- a few outfits don't have a torso, one of their other pieces is used for it
local function is_torso(piece, outfit)
  if piece.is_main or piece.folder == "gear_torso" then
    return true
  elseif has_piece(outfit, "gear_torso") then
    return false
  end

  return piece.folder == "gear_attachments" or not has_piece(outfit, "gear_attachments")
end

local function set_limb_fit(fit, slot_name, item, worn_pieces, get_fit)
  local limb = LIMBS[slot_name]

  if not limb then
    return
  end

  -- the sleeves are often a part of the torso
  local function is_upper(piece, outfit)
    return piece.is_main or piece.folder == limb.upper or limb.has_torso and not has_piece(outfit, limb.upper) and is_torso(piece, outfit)
  end

  local function is_lower(piece)
    return piece.is_main or piece.folder == limb.lower
  end

  local outfits, is_complete = get_outfits(worn_pieces, function(piece, outfit)
    return is_upper(piece, outfit) or is_lower(piece)
  end)

  if is_complete then
    fit[limb.hide], fit[limb.mask] = get_fit(outfits[1])[limb.hide], get_fit(outfits[1])[limb.mask]

    return
  end

  local first, last = 0, 1
  local fingers = nil

  -- end of the sleeves
  for _, outfit in ipairs((get_outfits(worn_pieces, is_upper))) do
    local covered = get_visible_range(get_fit(outfit), limb) or 1

    -- the rest was covered by the gloves
    if has_piece(outfit, limb.lower) then
      covered = math.min(covered, LIMB_END)
    end

    first = math.max(first, covered)
  end

  -- start of the gloves, or end of the ones without fingers
  for _, outfit in ipairs((get_outfits(worn_pieces, is_lower))) do
    local visible_first, visible_last = get_visible_range(get_fit(outfit), limb)

    if not visible_first then
      last = math.min(last, LIMB_END + 0.05)
    elseif visible_last < 1 then
      last = math.min(last, visible_last)
    elseif visible_first > LIMB_END then
      fingers = math.max(fingers or 0, visible_first)
    end
  end

  if fingers and last == 1 and first > LIMB_END - 0.1 then
    first = fingers
  end

  fit[limb.hide] = last - first < 0.06
  fit[limb.mask] = fit[limb.hide] and "" or find_mask(limb.body_slot, first, last)
end

-- a part of the body that is covered by a few pieces
local function set_covered_fit(fit, fields, item, worn_pieces, is_accepted, get_fit)
  local outfits = get_outfits(worn_pieces, is_accepted)

  if #outfits == 0 then
    local is_covered_by_item = false

    for _, piece in ipairs(Pieces.get_outfit_pieces(item)) do
      is_covered_by_item = is_covered_by_item or is_accepted(piece, item)
    end

    -- the pieces that covered it were removed
    if is_covered_by_item then
      for _, field in ipairs(fields) do
        fit[field] = not string.find(field, "^hide_") and ""
      end
    end

    return
  end

  for _, field in ipairs(fields) do
    local value = get_fit(outfits[1])[field]

    for i = 2, #outfits do
      local other_value = get_fit(outfits[i])[field]

      if not value or value == "" then
        value = other_value
      end
    end

    fit[field] = value
  end
end

-- how the body has to be hidden with the pieces that are worn, same fields as "get_default_gear_data"
Fit.get = function(slot_name, item, gear_data)
  local worn_pieces = get_worn_pieces(item, gear_data)
  local fits = {}

  local function get_fit(outfit)
    fits[outfit.name] = fits[outfit.name] or mod:get_default_gear_data(slot_name, outfit)

    return fits[outfit.name]
  end

  local fit = table.clone(get_fit(item))

  if slot_name == "slot_gear_head" then
    local function has_label(outfit, labels)
      for _, piece in ipairs(Pieces.get_outfit_pieces(outfit)) do
        if labels[piece.label] then
          return true
        end
      end

      return false
    end

    -- the helmets also cover the face when there's nothing else for it
    local function get_filter(labels)
      return function(piece, outfit)
        return labels[piece.label] or not has_label(outfit, labels)
      end
    end

    set_covered_fit(fit, { "hide_hair", "mask_hair" }, item, worn_pieces, get_filter(HAIR_LABELS), get_fit)
    set_covered_fit(fit, { "hide_beard", "hide_eyebrows", "mask_face", "mask_facial_hair" }, item, worn_pieces, get_filter(FACE_LABELS), get_fit)
  elseif slot_name == "slot_gear_upperbody" then
    set_covered_fit(fit, { "hide_body", "mask_torso" }, item, worn_pieces, is_torso, get_fit)
  end

  set_limb_fit(fit, slot_name, item, worn_pieces, get_fit)

  return fit
end

-- changes the fit after the pieces, what the player has chosen is never replaced
Fit.update = function(slot_name, item, gear_data)
  local default_fit = mod:get_default_gear_data(slot_name, item)
  local previous_fit = gear_data.automatic_fit or default_fit
  local manual_fit = gear_data.manual_fit or {}
  local fit = Fit.get(slot_name, item, gear_data)
  local is_default = true

  for field, value in pairs(fit) do
    local current_value = gear_data[field]

    if not manual_fit[field] and (current_value == nil or current_value == default_fit[field] or current_value == previous_fit[field]) then
      gear_data[field] = value
    end

    is_default = is_default and value == default_fit[field]
  end

  gear_data.automatic_fit = not is_default and fit or nil
end

mod.editor_fit = Fit

return Fit
