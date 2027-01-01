local mod = get_mod("Driptide")

local Palette = mod:io_dofile("Driptide/scripts/mods/Driptide/editor/palette")
local AREAS_BY_CODE = mod:io_dofile("Driptide/scripts/mods/Driptide/editor/areas")

-- Everything that can be chosen in the editor, with readable names and sorted in groups. Only one element of a group is
-- used at the same time. Elements added by an update of the game are listed too, even if they can't be recognized.
local Catalog =
{
  -- group -> list of entries: name, label, search and what's needed to draw them
  entries = {},
  -- group -> name of the element -> entry
  by_name = {},
}

-- properties and textures of each group, the ones that aren't listed belong to the group "other"
local GROUP_KEYS =
{
  color = { "color_gradient", "mat1_gradient", "mat2_gradient" },
  fabric = { "mat1_bc", "mat1_bca", "mat1_nm", "mat1_orm", "mat2_bc", "mat2_bca", "mat2_nm", "mat2_orm" },
  metal = { "oxid1_gradient", "oxid2_gradient", "oxid_mat1_bc", "oxid_mat1_bca", "oxid_mat1_nm", "oxid_mat1_orm", "oxid_mat2_bc", "oxid_mat2_bca", "oxid_mat2_nm", "oxid_mat2_orm" },
  pattern = { "coat_pattern" },
  pattern_trim = { "mat1_pattern", "mat2_pattern" },
  dirt = { "dirt" },
  dirt_color = { "dirt_color" },
  scratches = { "chip_dirt" },
  rust = { "oxid_level", "edge_chipping" },
  emblem = { "bc_blend" },
  emblem_paint = { "coated_decal_opacity" },
  emblem_metal = { "oxidized_decal_opacity" },
  emblem_color = { "decal_hsv_tint" },
}

Catalog.GROUP_KEYS = GROUP_KEYS

-- the areas of the gear that have their own color. key: the texture used by the game, code: in the file areas.lua
Catalog.AREAS =
{
  { key = "mat1_gradient", code = "1", is_cloth = true },
  { key = "mat2_gradient", code = "2", is_cloth = true },
  { key = "color_gradient", code = "a" },
}

local area_codes = nil

-- true if a unit has a visible area
Catalog.has_area = function(unit_name, area)
  if not area_codes then
    area_codes = {}

    for codes, names in pairs(AREAS_BY_CODE) do
      for name in string.gmatch(names, "%S+") do
        area_codes[name] = codes
      end
    end
  end

  -- a few of the units have the same name, their folder is listed too
  local codes = area_codes[mod:shorten_item_name(unit_name)] or area_codes[string.match(unit_name, "([^/]+/[^/]+)/[^/]+$")]

  return not codes or string.find(codes, area.code, 1, true) ~= nil
end

-- when several elements are used the next ones have priority: the wear is chosen separately from the materials
Catalog.GROUP_ORDER = { "other", "fabric", "metal", "color", "pattern", "pattern_trim", "dirt", "dirt_color", "scratches", "rust", "emblem", "emblem_paint", "emblem_metal", "emblem_color" }

-- the groups made of a few steps, beginning of the names of their elements
local STEPS =
{
  { group = "dirt", prefix = "outfit_dirt_" },
  { group = "dirt_color", prefix = "dirt_color_", is_color = true },
  { group = "scratches", prefix = "coated_wear_" },
  { group = "rust", prefix = "oxidized_wear_" },
  { group = "emblem", prefix = "decal_blend_" },
  { group = "emblem_paint", prefix = "coated_decal_blend_" },
  { group = "emblem_metal", prefix = "oxidized_decal_blend_" },
  { group = "emblem_color", prefix = "decal_tint_", is_color = true },
}

Catalog.STEPS = STEPS

Catalog.FAMILIES = { "black", "grey", "white", "brown", "tan", "red", "orange", "yellow", "green", "blue", "purple" }

-- color of the button of each family
Catalog.FAMILY_COLORS =
{
  black = { 255, 26, 26, 28 },
  grey = { 255, 118, 118, 118 },
  white = { 255, 232, 232, 228 },
  brown = { 255, 94, 62, 38 },
  tan = { 255, 206, 178, 132 },
  red = { 255, 148, 24, 24 },
  orange = { 255, 222, 122, 34 },
  yellow = { 255, 230, 202, 74 },
  green = { 255, 78, 112, 54 },
  blue = { 255, 64, 104, 152 },
  purple = { 255, 118, 62, 128 },
}

local UNKNOWN_BANDS = { { color = { 255, 70, 70, 70 }, from = 0, to = 1 } }

local function read_color(text, index)
  return { 255, tonumber(text:sub(index, index + 1), 16), tonumber(text:sub(index + 2, index + 3), 16), tonumber(text:sub(index + 4, index + 5), 16) }
end

local parsed_bands = {}

-- the colors of a texture from its left to its right side, nil if it isn't known
Catalog.get_bands = function(texture)
  local name = texture and mod:shorten_item_name(texture)
  local text = name and Palette.colors[name]

  if not text then
    return nil
  end

  if not parsed_bands[name] then
    local bands = {}
    local from = 0

    for i = 1, #text, 8 do
      local to = tonumber(text:sub(i + 6, i + 7), 16) / 64

      bands[#bands + 1] = { color = read_color(text, i), from = from, to = to }
      from = to
    end

    parsed_bands[name] = bands
  end

  return parsed_bands[name]
end

Catalog.get_band_color = function(bands, position)
  for _, band in ipairs(bands) do
    if position <= band.to then
      return band.color
    end
  end

  return bands[#bands].color
end

local pattern_shapes = {}
local PATTERN_SIZE = 16

-- The 16x16 preview of a pattern as a list of rectangles: x, y, width, height, position of their color in the color
-- texture. The first one covers everything.
Catalog.get_pattern_shapes = function(texture)
  local name = texture and mod:shorten_item_name(texture)
  local text = name and Palette.patterns[name]

  if not text then
    return nil
  end

  if pattern_shapes[name] then
    return pattern_shapes[name]
  end

  local values, counts, used = {}, {}, {}

  for i = 1, #text do
    local value = tonumber(text:sub(i, i))

    values[i] = value
    counts[value] = (counts[value] or 0) + 1
  end

  local base = values[1]

  for value, count in pairs(counts) do
    if count > counts[base] then
      base = value
    end
  end

  local function is_free(x, y, value)
    local index = y * PATTERN_SIZE + x + 1

    return x < PATTERN_SIZE and y < PATTERN_SIZE and not used[index] and values[index] == value
  end

  local shapes = { { 0, 0, PATTERN_SIZE, PATTERN_SIZE, base / 7 } }

  for y = 0, PATTERN_SIZE - 1 do
    for x = 0, PATTERN_SIZE - 1 do
      local value = values[y * PATTERN_SIZE + x + 1]

      if value ~= base and is_free(x, y, value) then
        local width, height = 1, 1

        while is_free(x + width, y, value) do
          width = width + 1
        end

        local can_grow = true

        while can_grow do
          for i = 0, width - 1 do
            can_grow = can_grow and is_free(x + i, y + height, value)
          end

          height = can_grow and height + 1 or height
        end

        for j = 0, height - 1 do
          for i = 0, width - 1 do
            used[(y + j) * PATTERN_SIZE + x + i + 1] = true
          end
        end

        shapes[#shapes + 1] = { x, y, width, height, value / 7 }
      end
    end
  end

  pattern_shapes[name] = shapes

  return shapes
end

local function get_material_color(texture)
  local text = texture and Palette.materials[mod:shorten_item_name(texture)]

  return text and read_color(text, 1)
end

local function get_family(color)
  local red, green, blue = color[2] / 255, color[3] / 255, color[4] / 255
  local value = math.max(red, green, blue)
  local range = value - math.min(red, green, blue)
  local saturation = value > 0 and range / value or 0

  if value < 0.17 or (saturation < 0.14 and value < 0.24) then
    return "black"
  elseif saturation < 0.14 then
    return value < 0.78 and "grey" or "white"
  end

  local hue

  if value == red then
    hue = 60 * ((green - blue) / range % 6)
  elseif value == green then
    hue = 60 * ((blue - red) / range + 2)
  else
    hue = 60 * ((red - green) / range + 4)
  end

  if hue < 14 or hue >= 340 then
    return saturation > 0.36 and "red" or value < 0.5 and "brown" or "tan"
  elseif hue < 45 then
    if saturation > 0.62 and value > 0.55 then
      return "orange"
    end

    return value < 0.56 and "brown" or "tan"
  elseif hue < 68 then
    return saturation > 0.45 and value > 0.5 and "yellow" or value > 0.62 and "tan" or saturation < 0.24 and "grey" or "green"
  elseif hue < 172 then
    return saturation < 0.17 and "grey" or "green"
  elseif hue < 255 then
    return saturation < 0.17 and "grey" or "blue"
  end

  return "purple"
end

local FAMILY_INDEX = {}

for i, family in ipairs(Catalog.FAMILIES) do
  FAMILY_INDEX[family] = i
end

local function get_brightness(color)
  return color[2] * 0.3 + color[3] * 0.59 + color[4] * 0.11
end

-- the families of the tones that can really be seen, and a value to sort the colors
local function set_families(entry)
  local sizes = {}
  local main_family, main_size, brightness, total = nil, 0, 0, 0

  for _, bands in ipairs(entry.tones) do
    for _, band in ipairs(bands) do
      local family = get_family(band.color)
      local size = band.to - band.from

      sizes[family] = (sizes[family] or 0) + size
      brightness = brightness + get_brightness(band.color) * size
      total = total + size
    end
  end

  entry.families = {}

  for i, family in ipairs(Catalog.FAMILIES) do
    local size = sizes[family] or 0

    if size >= total * 0.12 then
      entry.families[family] = true
    end

    if size > main_size + 0.01 then
      main_family, main_size = i, size
    end
  end

  entry.sort_value = entry.is_unknown and math.huge or main_family * 1000 + brightness / total
end

-- "acid_dogs_01" -> "Acid Dogs 01"
Catalog.get_readable_name = function(name)
  local text = string.gsub(string.gsub(name, "^hmn_", ""), "_", " ")

  return (string.gsub(text, "%f[%w](%a)", string.upper))
end

local get_readable_name = Catalog.get_readable_name

-- the quotes, hyphens and underscores of the names don't have to be typed to find them
Catalog.get_search_text = function(text)
  text = string.gsub(string.lower(text), "[\"'`]", "")
  text = string.gsub(text, "\226\128[\152-\157]", "")

  return (string.gsub(text, "[%-_/()]", " "))
end

-- names used by the game for its materials, the longest ones have to be first
local MATERIALS =
{
  { "leather_coarse", "Coarse Leather" }, { "leather_course", "Coarse Leather" }, { "leather_damaged", "Damaged Leather" },
  { "leather_tintable", "Dyed Leather" }, { "leather_tint", "Dyed Leather" }, { "leather", "Leather" },
  { "linen_worn", "Worn Linen" }, { "linen", "Linen" }, { "cotton", "Cotton" }, { "denim", "Denim" }, { "burlap", "Burlap" },
  { "wool", "Wool" }, { "plastic_hard", "Plastic" }, { "vostroyan_brass", "Vostroyan Brass" },
  { "vostroyan_gold", "Vostroyan Gold" }, { "vostroyan_silver", "Vostroyan Silver" },
  { "steel_paint_01_red", "Red Paint" }, { "steel_paint_01_white", "White Paint" }, { "steel_paint_02_white", "White Paint 2" },
  { "steel_paint_black", "Black Paint" }, { "steel_paint_blue", "Blue Paint" }, { "steel_paint_forest", "Green Paint" },
  { "steel_paint_white", "White Paint" }, { "steel_paint_yellow", "Yellow Paint" }, { "paint_white", "White Paint" },
  { "paint_yellow", "Yellow Paint" }, { "gemstone", "Gemstone" }, { "nylon", "Nylon" }, { "brass", "Brass" },
  { "gold", "Gold" }, { "iron", "Iron" }, { "silver", "Silver" }, { "steel", "Steel" }, { "red", "Red Paint" }, { "black", "Black Paint" },
}

-- "leather_05_pattern_01_wool_01" -> "Leather 5 Patterned + Wool 1"
local function get_material_label(name)
  local parts = {}
  local rest = name

  while rest ~= "" do
    local found = false

    for _, material in ipairs(MATERIALS) do
      local key = material[1]

      if rest == key or rest:sub(1, #key + 1) == key .. "_" then
        local label = material[2]

        rest = rest:sub(#key + 2)

        local number, after_number = rest:match("^(%d+)_?(.*)$")

        if number then
          label = label .. " " .. tonumber(number)
          rest = after_number
        end

        local after_pattern = rest:match("^pattern_%d+_?(.*)$")

        if after_pattern then
          label = label .. " Patterned"
          rest = after_pattern
        end

        parts[#parts + 1] = label
        found = true

        break
      end
    end

    if not found then
      local word, after_word = rest:match("^([^_]+)_?(.*)$")

      parts[#parts + 1] = get_readable_name(word or rest)
      rest = after_word or ""
    end
  end

  return table.concat(parts, " + ")
end

-- what the element changes, only the values that belong to its group
local function get_values(group, material)
  local values = {}

  for _, key in ipairs(GROUP_KEYS[group] or {}) do
    local texture = material and material.texture_overrides[key]
    local property = material and material.property_overrides[key]

    if texture then
      values[#values + 1] = { key = key, texture = texture.resource }
    elseif property then
      values[#values + 1] = { key = key, property = property }
    end
  end

  return values
end

local function add_entry(group, entry)
  -- the other ones are only textures
  local is_material = group ~= "hair" and group ~= "single_color"

  entry.values = get_values(group, is_material and mod.item_material_overrides[entry.name] or nil)
  Catalog.entries[group][#Catalog.entries[group] + 1] = entry
  Catalog.by_name[group][entry.name] = entry
  entry.group = group
  entry.search = Catalog.get_search_text(entry.label .. " " .. entry.name)
end

local function get_texture(material, ...)
  for _, slot in ipairs({ ... }) do
    local data = material.texture_overrides[slot]

    if data then
      return data.resource
    end
  end
end

local function make_tones(entry, textures)
  entry.tones = {}

  for i, texture in ipairs(textures) do
    entry.tones[i] = Catalog.get_bands(texture)

    if not entry.tones[i] then
      entry.tones[i] = UNKNOWN_BANDS
      entry.is_unknown = true
    end
  end

  if #entry.tones == 0 then
    entry.tones[1] = UNKNOWN_BANDS
    entry.is_unknown = true
  end

  set_families(entry)
end

local function add_colors()
  for _, name in ipairs(mod.color_materials) do
    local material = mod.item_material_overrides[name]
    local tone_count, color_name = string.match(name, "^color_(%d)_colou?r_(.+)$")
    local label = get_readable_name(color_name or string.gsub(name, "^color_", ""))
    local entry = { name = name, label = label, tone_count = tonumber(tone_count) }

    make_tones(entry, { get_texture(material, "color_gradient"), get_texture(material, "mat1_gradient"), get_texture(material, "mat2_gradient") })

    -- the plain colors are the first ones
    entry.sort_value = entry.sort_value + (entry.tone_count == 1 and 0 or 100000)

    add_entry("color", entry)
  end

  table.sort(Catalog.entries.color, function(a, b)
    if a.sort_value ~= b.sort_value then
      return a.sort_value < b.sort_value
    end

    return a.name < b.name
  end)
end

-- every color texture on its own, to paint a single area
local function add_single_colors()
  for _, color in ipairs(Catalog.entries.color) do
    for _, value in ipairs(color.values) do
      local name = value.texture and mod:shorten_item_name(value.texture)

      if name and not Catalog.by_name.single_color[name] then
        local label = string.gsub(name, "^%d_colou?r_", "")

        label = string.gsub(label, "^[a-z]-_?color_", "")

        local entry = { name = name, label = get_readable_name(label), texture = value.texture }

        make_tones(entry, { value.texture })

        entry.sort_value = entry.sort_value + (#entry.tones[1] == 1 and 0 or 100000)

        add_entry("single_color", entry)
      end
    end
  end

  table.sort(Catalog.entries.single_color, function(a, b)
    if a.sort_value ~= b.sort_value then
      return a.sort_value < b.sort_value
    end

    return a.name < b.name
  end)
end

-- texture: nil for the original color
Catalog.get_single_color = function(texture)
  return texture and Catalog.by_name.single_color[mod:shorten_item_name(texture)]
end

local function add_hair_colors()
  for _, name in ipairs(mod.available_colors) do
    local label = string.gsub(name, "^%d_colou?r_", "")

    label = string.gsub(label, "^hair_color_", "")

    local entry = { name = name, label = get_readable_name(label) }

    make_tones(entry, { mod.available_colors_textures[name] })

    -- the colors made for the hair are the first ones
    entry.is_hair_color = string.find(name, "^hair_") ~= nil
    entry.sort_value = entry.sort_value + (entry.is_hair_color and 0 or 100000)

    add_entry("hair", entry)
  end

  table.sort(Catalog.entries.hair, function(a, b)
    if a.sort_value ~= b.sort_value then
      return a.sort_value < b.sort_value
    end

    return a.name < b.name
  end)
end

-- the versions of a material that only have more wear are the same entry, the wear has its own steps
local function add_worn_material(group, name, base_name, material)
  local id = base_name
  local entry = Catalog.by_name[group][id]

  if entry then
    Catalog.by_name[group][name] = entry

    return
  end

  local label = get_material_label((string.gsub(base_name, "_inv$", "")))

  entry = { name = name, label = string.find(base_name, "_inv$") and label .. " (swapped)" or label }

  if group == "fabric" then
    entry.colors = { get_material_color(get_texture(material, "mat1_bc", "mat1_bca")), get_material_color(get_texture(material, "mat2_bc", "mat2_bca")) }
  else
    entry.colors = { get_material_color(get_texture(material, "oxid_mat1_bc", "oxid_mat1_bca")), get_material_color(get_texture(material, "oxid_mat2_bc", "oxid_mat2_bca")) }
  end

  add_entry(group, entry)
  Catalog.by_name[group][id] = entry
end

local function get_step_group(name)
  for _, step in ipairs(STEPS) do
    if string.starts_with(name, step.prefix) then
      return step
    end
  end
end

local function add_materials()
  for _, name in ipairs(mod.gear_materials) do
    local material = mod.item_material_overrides[name]
    local group, base_name, wear = string.match(name, "^(fabric)_(.+)_wear_(.+)$")

    if not group then
      group, base_name, wear = string.match(name, "^(oxidized_metal)_(.+)_wear_(.+)$")
    end

    local step = get_step_group(name)

    if group then
      if string.find(wear, "_inv$") then
        base_name = base_name .. "_inv"
      end

      add_worn_material(group == "fabric" and "fabric" or "metal", name, base_name, material)
    elseif step then
      local level = string.sub(name, #step.prefix + 1)
      local entry = { name = name, label = get_readable_name(level) }
      local property = material.property_overrides[GROUP_KEYS[step.group][1]]

      if step.group == "dirt_color" and property and #property == 3 then
        entry.color = { 255, property[1] * 255, property[2] * 255, property[3] * 255 }
      elseif step.group == "emblem_color" and property and #property == 3 then
        entry.color = { 255, Color.hsv_to_rgb(property[1] * 360, property[2], property[3]) }
      end

      add_entry(step.group, entry)
    else
      add_entry("other", { name = name, label = get_readable_name(name) })
    end
  end

  for _, group in ipairs({ "fabric", "metal" }) do
    table.sort(Catalog.entries[group], function(a, b)
      if a.label ~= b.label then
        return a.label < b.label
      end

      return a.name < b.name
    end)
  end

  -- "clean" goes before the numbers
  table.sort(Catalog.entries.scratches, function(a, b)
    local is_a_clean, is_b_clean = string.find(a.name, "_clean$") ~= nil, string.find(b.name, "_clean$") ~= nil

    if is_a_clean ~= is_b_clean then
      return is_a_clean
    end

    return a.name < b.name
  end)
end

local PATTERN_LABELS =
{
  default = "Default",
  empty = "Plain",
  empty_01 = "Plain (Material 1)",
  empty_02 = "Plain (Material 2)",
  weapon_empty = "Plain",
  hestia = "Hestia",
  preview = "Preview",
}

local function add_patterns()
  for _, name in ipairs(mod.pattern_materials) do
    local material = mod.item_material_overrides[name]
    local coat_texture = get_texture(material, "coat_pattern")
    local texture = coat_texture or get_texture(material, "mat1_pattern", "mat2_pattern")
    local short_name = string.gsub(string.gsub(name, "^pattern_camo_", ""), "_inv$", "")
    local label = PATTERN_LABELS[short_name] or string.find(short_name, "^%d") and "Pattern " .. string.gsub(short_name, "_", " ") or get_readable_name(short_name)
    local entry = { name = name, label = label, texture = texture, shapes = Catalog.get_pattern_shapes(texture), is_plain = string.find(short_name, "empty") ~= nil }

    add_entry(coat_texture and "pattern" or "pattern_trim", entry)
  end

  for _, group in ipairs({ "pattern", "pattern_trim" }) do
    table.sort(Catalog.entries[group], function(a, b)
      if a.is_plain ~= b.is_plain then
        return a.is_plain
      end

      return a.name < b.name
    end)
  end
end

local listed_materials = nil

-- false while the game is still loading its items
Catalog.update = function()
  if not mod:update_material_lists() then
    return false
  end

  if listed_materials ~= mod.color_materials then
    for _, group in ipairs(Catalog.GROUP_ORDER) do
      Catalog.entries[group] = {}
      Catalog.by_name[group] = {}
    end

    for _, group in ipairs({ "single_color", "hair" }) do
      Catalog.entries[group] = {}
      Catalog.by_name[group] = {}
    end

    add_colors()
    add_single_colors()
    add_hair_colors()
    add_materials()
    add_patterns()

    listed_materials = mod.color_materials
  end

  return true
end

-- group of an element, by its name
Catalog.get_group = function(name)
  for _, group in ipairs(Catalog.GROUP_ORDER) do
    if Catalog.by_name[group] and Catalog.by_name[group][name] then
      return group
    end
  end

  return "other"
end

local function is_same_value(a, b)
  if type(a) == "table" and type(b) == "table" then
    if #a ~= #b then
      return false
    end

    for i = 1, #a do
      if math.abs(a[i] - b[i]) > 0.0001 then
        return false
      end
    end

    return true
  end

  -- both formats are used for the properties with a single value
  a = type(a) == "table" and a[1] or a
  b = type(b) == "table" and b[1] or b

  return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= 0.0001
end

-- number of values of the element that are used by the material, 0 if one of them is different
local function count_used_values(entry, material)
  for _, value in ipairs(entry.values) do
    if value.texture then
      local used_texture = material.texture_overrides[value.key]

      if not used_texture or used_texture.resource ~= value.texture then
        return 0
      end
    elseif not is_same_value(material.property_overrides[value.key], value.property) then
      return 0
    end
  end

  return #entry.values
end

-- The element of a group that a material was made with, nil if there is none. Some of them are the same with another
-- name, the preferred one is the last one that was chosen.
Catalog.find_used = function(group, material, preferred_name)
  local preferred_entry = preferred_name and Catalog.by_name[group] and Catalog.by_name[group][preferred_name]

  if preferred_entry and count_used_values(preferred_entry, material) > 0 then
    return preferred_entry
  end

  local used_entry, used_count = nil, 0

  for _, entry in ipairs(Catalog.entries[group] or {}) do
    local count = count_used_values(entry, material)

    if count > used_count then
      used_entry, used_count = entry, count
    end
  end

  return used_entry
end

-- names of the parts of the gear: words found in the names of the items, or the folder they are in
local PART_WORDS =
{
  { "decal", "Emblem" }, { "shoulderpad", "Shoulder Pad" }, { "shoulder", "Shoulder" }, { "pauldron", "Pauldron" }, { "goggles", "Goggles" },
  { "rebreather", "Rebreather" }, { "gasmask", "Gas Mask" }, { "bandana", "Bandana" }, { "scarf", "Scarf" }, { "beret", "Beret" }, { "helmet", "Helmet" },
  { "hood", "Hood" }, { "mask", "Mask" }, { "headset", "Headset" }, { "bioniceye", "Bionic Eye" }, { "implant", "Implant" }, { "cape", "Cape" }, { "cloak", "Cloak" },
  { "belt", "Belt" }, { "pouch", "Pouches" }, { "holster", "Holster" }, { "knee", "Knee Pads" }, { "jacket", "Jacket" }, { "coat", "Coat" }, { "vest", "Vest" },
  { "gloves", "Gloves" }, { "boots", "Boots" }, { "shoes", "Boots" }, { "pants", "Trousers" }, { "chain", "Chains" }, { "backpack", "Backpack" }, { "cherub", "Cherub" },
}

local PART_FOLDERS =
{
  gear_head = "Head", gear_torso = "Torso", gear_arms = "Sleeves", gear_hands = "Gloves", gear_legs = "Trousers", gear_feet = "Boots",
  gear_attachments = "Extra", backpacks = "Backpack", backpacks_attachments = "Backpack", face_implants = "Implant",
  gear_upperbody = "Torso", gear_lowerbody = "Trousers",
}

Catalog.get_part_label = function(item_name)
  local folder, name = string.match(item_name, "([^/]+)/([^/]+)$")

  if not name then
    return get_readable_name(item_name)
  end

  local folder_label = PART_FOLDERS[folder]

  -- the folder is enough for the clothes
  if folder_label and folder ~= "gear_head" and folder ~= "gear_attachments" and not string.find(name, "decal") then
    return folder_label
  end

  for _, word in ipairs(PART_WORDS) do
    if string.find(name, word[1], 1, true) then
      return word[2]
    end
  end

  return folder_label or "Extra"
end

-- "mask_torso_keep_collar_02" -> "Keep Collar 02"
Catalog.get_mask_label = function(name)
  if name == "" or name == "mask_default" or name == "mask_face_none" or name == "hair_no_mask" or name == "facial_hair_no_mask" then
    return "Everything"
  end

  local label = name

  for _, prefix in ipairs({ "mask_torso_", "mask_arms_", "mask_legs_", "mask_face_", "ogryn_facial_hair_mask_", "ogryn_facial_hair_", "ogryn_hair_mask_", "ogryn_hair_", "facial_hair_mask_", "facial_hair_", "hair_mask_", "hair_", "mask_" }) do
    if string.starts_with(label, prefix) and #label > #prefix then
      label = string.sub(label, #prefix + 1)

      break
    end
  end

  return get_readable_name(label)
end

mod.editor_catalog = Catalog

return Catalog
