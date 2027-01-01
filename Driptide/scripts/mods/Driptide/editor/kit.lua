local mod = get_mod("Driptide")

local UIFonts = require("scripts/managers/ui/ui_fonts")
local UIRenderer = require("scripts/managers/ui/ui_renderer")
local UISoundEvents = require("scripts/settings/ui/ui_sound_events")

-- Draws the controls of the editor. Everything is drawn again every frame, a control is only a function call that
-- returns true when it's clicked.
local Kit = {}

-- colors of the menus of the game: alpha, red, green, blue
local COLORS =
{
  title = { 255, 216, 229, 207 },
  title_selected = { 255, 255, 242, 230 },
  text = { 255, 169, 191, 153 },
  text_dark = { 255, 113, 126, 103 },
  text_disabled = { 255, 78, 86, 72 },
  gold = { 255, 250, 189, 73 },
  warning = { 255, 255, 120, 70 },
  frame = { 255, 60, 78, 57 },
  frame_hover = { 255, 113, 126, 103 },
  background = { 200, 12, 16, 12 },
  background_hover = { 220, 38, 48, 36 },
  background_selected = { 230, 74, 60, 32 },
  black = { 255, 0, 0, 0 },
  shade = { 150, 0, 0, 0 },
  panel = { 215, 8, 11, 8 },
}

Kit.COLORS = COLORS

local FONT = "proxima_nova_bold"

Kit.FONT_TITLE = "machine_medium"

local HORIZONTAL_ALIGNMENTS = { left = Gui.HorizontalAlignLeft, center = Gui.HorizontalAlignCenter, right = Gui.HorizontalAlignRight }
local VERTICAL_ALIGNMENTS = { top = Gui.VerticalAlignTop, center = Gui.VerticalAlignCenter, bottom = Gui.VerticalAlignBottom }

local state =
{
  hovered_id = nil,
  cropped_texts = {},
  split_texts = {},
  text_widths = {},
}

Kit.begin = function(ui_renderer, input_service, enabled)
  state.ui_renderer = ui_renderer
  state.scale = ui_renderer.scale
  state.enabled = enabled
  state.next_hovered_id = nil
  state.tooltip = nil

  local cursor = input_service and input_service:get("cursor")
  local inverse_scale = ui_renderer.inverse_scale

  -- not a position when the input is disabled
  if cursor and Script.type_name(cursor) == "Vector3" then
    state.cursor_x, state.cursor_y = cursor[1] * inverse_scale, cursor[2] * inverse_scale
  else
    state.cursor_x, state.cursor_y = -1, -1
  end

  state.pressed = enabled and input_service:get("left_pressed") or false
  state.held = enabled and input_service:get("left_hold") or false

  -- the texts have to be measured again with the new size
  if state.measured_scale ~= state.scale then
    state.measured_scale = state.scale
    state.cropped_texts = {}
    state.split_texts = {}
    state.text_widths = {}
  end
end

Kit.finish = function()
  if state.next_hovered_id ~= state.hovered_id then
    state.hovered_id = state.next_hovered_id

    if state.hovered_id then
      Managers.ui:play_2d_sound(UISoundEvents.default_mouse_hover)
    end
  end

  state.ui_renderer = nil
end

Kit.cursor = function()
  return state.cursor_x, state.cursor_y
end

Kit.is_hovered = function(x, y, width, height)
  local cursor_x, cursor_y = state.cursor_x, state.cursor_y

  return state.enabled and cursor_x >= x and cursor_x < x + width and cursor_y >= y and cursor_y < y + height or false
end

Kit.is_pressed = function()
  return state.pressed
end

Kit.is_held = function()
  return state.held
end

Kit.play_click = function()
  Managers.ui:play_2d_sound(UISoundEvents.default_click)
end

Kit.rect = function(x, y, width, height, layer, color)
  if width > 0 and height > 0 then
    UIRenderer.draw_rect(state.ui_renderer, Vector3(x, y, layer), Vector2(width, height), color)
  end
end

local rect = Kit.rect

Kit.frame = function(x, y, width, height, layer, color, thickness)
  thickness = thickness or 2

  rect(x, y, width, thickness, layer, color)
  rect(x, y + height - thickness, width, thickness, layer, color)
  rect(x, y + thickness, thickness, height - 2 * thickness, layer, color)
  rect(x + width - thickness, y + thickness, thickness, height - 2 * thickness, layer, color)
end

-- the corners used by the game for its selected buttons
Kit.corners = function(x, y, width, height, layer, color, length)
  length = length or 14

  rect(x, y, length, 2, layer, color)
  rect(x, y, 2, length, layer, color)
  rect(x + width - length, y, length, 2, layer, color)
  rect(x + width - 2, y, 2, length, layer, color)
  rect(x, y + height - 2, length, 2, layer, color)
  rect(x, y + height - length, 2, length, layer, color)
  rect(x + width - length, y + height - 2, length, 2, layer, color)
  rect(x + width - 2, y + height - length, 2, length, layer, color)
end

Kit.text_width = function(text, size, font)
  font = font or FONT

  local id = font .. size .. text
  local width = state.text_widths[id]

  if not width then
    local font_size = UIFonts.scaled_size(size, state.scale)

    width = UIRenderer.text_size(state.ui_renderer, text, font, font_size) / state.scale
    state.text_widths[id] = width
  end

  return width
end

-- number of characters that fit with the ending
local function get_fitting_length(text, ending, size, width, font)
  local shortest, longest = 0, Utf8.string_length(text)

  while shortest < longest do
    local length = math.ceil((shortest + longest) / 2)

    if Kit.text_width(Utf8.sub_string(text, 1, length) .. ending, size, font) <= width then
      shortest = length
    else
      longest = length - 1
    end
  end

  return shortest
end

-- cuts the texts that are too long
Kit.crop = function(text, size, width, font)
  font = font or FONT

  if Kit.text_width(text, size, font) <= width then
    return text
  end

  local id = font .. size .. ":" .. math.floor(width) .. text
  local cropped_text = state.cropped_texts[id]

  if not cropped_text then
    -- the game would use a second line if the end doesn't fit
    local length = get_fitting_length(text, "...", size, width, font)

    cropped_text = length > 0 and Utf8.sub_string(text, 1, length) .. "..." or ""
    state.cropped_texts[id] = cropped_text
  end

  return cropped_text
end

-- Splits a long text in several lines. The last one is cut if it's still too long, is_cropped is then true.
Kit.split = function(text, size, width, max_lines, font)
  font = font or FONT

  local id = font .. size .. ":" .. math.floor(width) .. ":" .. max_lines .. text
  local lines = state.split_texts[id]

  if not lines then
    local rest = text

    lines = {}

    while #lines < max_lines - 1 and Kit.text_width(rest, size, font) > width do
      local line = Utf8.sub_string(rest, 1, math.max(get_fitting_length(rest, "", size, width, font), 1))

      -- only between two words, except for the languages without spaces
      if not string.find(rest, "^%s", #line + 1) then
        line = string.match(line, "^(.*%S)%s") or line
      end

      lines[#lines + 1] = string.match(line, "^(.-)%s*$")
      rest = string.match(rest, "^%s*(.-)$", #line + 1)
    end

    local last_line = Kit.crop(rest, size, width, font)

    lines[#lines + 1] = last_line
    lines.is_cropped = last_line ~= rest
    state.split_texts[id] = lines
  end

  return lines
end

local text_options = {}

-- options: color, align, vertical_align, font, wrap
Kit.text = function(text, x, y, width, height, layer, size, options)
  options = options or {}

  if text == "" then
    return
  end

  if not options.wrap then
    text = Kit.crop(text, size, width, options.font)

    -- the size of the text is rounded by the game, a bit more space keeps it on a single line
    if options.align ~= "right" then
      width = width + 6
    end

    if options.align == "center" then
      x = x - 3
    end
  end

  text_options.horizontal_alignment = HORIZONTAL_ALIGNMENTS[options.align or "left"]
  text_options.vertical_alignment = VERTICAL_ALIGNMENTS[options.vertical_align or "center"]
  text_options.shadow = true

  UIRenderer.draw_text(state.ui_renderer, text, UIFonts.scaled_size(size, state.scale), options.font or FONT, Vector3(x, y, layer), Vector2(width, height), options.color or COLORS.text, text_options)
end

-- an area that can be clicked, returns: clicked, hovered
Kit.area = function(id, x, y, width, height, disabled)
  local hovered = not disabled and Kit.is_hovered(x, y, width, height)

  if hovered then
    state.next_hovered_id = id

    if state.pressed then
      -- a click can't be used by two controls
      state.pressed = false

      Kit.play_click()

      return true, true
    end
  end

  return false, hovered
end

-- options: selected, disabled, size, align, color, layer, tooltip, quiet (no background until it's hovered), indent (free
-- space on the left of the text)
Kit.button = function(id, text, x, y, width, height, options)
  options = options or {}

  local layer = options.layer or 5
  local clicked, hovered = Kit.area(id, x, y, width, height, options.disabled)
  local selected = options.selected
  local text_color = options.disabled and COLORS.text_disabled or (selected or hovered) and COLORS.title_selected or options.color or COLORS.title

  if not options.quiet or selected or hovered then
    rect(x, y, width, height, layer, selected and COLORS.background_selected or hovered and COLORS.background_hover or COLORS.background)
    Kit.frame(x, y, width, height, layer + 1, selected and COLORS.gold or hovered and COLORS.frame_hover or COLORS.frame, selected and 2 or 1)
  end

  local padding = options.align == "left" and 14 or 6
  local indent = options.indent or 0

  Kit.text(text, x + padding + indent, y, width - 2 * padding - indent, height, layer + 2, options.size or 20, { align = options.align or "center", color = text_color })

  if hovered and options.tooltip then
    Kit.tooltip(options.tooltip)
  end

  return clicked, hovered
end

-- a box that can be ticked, with its text
Kit.checkbox = function(id, text, value, x, y, width, height, options)
  options = options or {}

  local layer = options.layer or 5
  local clicked, hovered = Kit.area(id, x, y, width, height, options.disabled)
  local box = math.min(26, height - 8)
  local box_y = y + (height - box) / 2
  local color = options.disabled and COLORS.text_disabled or hovered and COLORS.title_selected or value and COLORS.title or COLORS.text

  if hovered then
    rect(x, y, width, height, layer, COLORS.background_hover)
  end

  rect(x + 8, box_y, box, box, layer + 1, COLORS.black)
  Kit.frame(x + 8, box_y, box, box, layer + 2, hovered and COLORS.frame_hover or COLORS.frame, 2)

  if value then
    rect(x + 8 + 6, box_y + 6, box - 12, box - 12, layer + 3, options.disabled and COLORS.text_disabled or COLORS.gold)
  end

  Kit.text(text, x + box + 20, y, width - box - 26, height, layer + 2, options.size or 20, { color = color })

  if hovered and options.tooltip then
    Kit.tooltip(options.tooltip)
  end

  return clicked, hovered
end

-- shown next to the cursor at the end of the frame, above everything else
Kit.tooltip = function(title, text)
  state.tooltip = { title = title, text = text }
end

Kit.draw_tooltip = function(screen_width, screen_height)
  local tooltip = state.tooltip

  if not tooltip then
    return
  end

  local layer = 40
  local max_width, line_height = 440, 25
  local lines = Kit.split(tooltip.title, 19, max_width, 3)
  local text_width = tooltip.text and Kit.text_width(tooltip.text, 17) or 0

  for _, line in ipairs(lines) do
    text_width = math.max(text_width, Kit.text_width(line, 19))
  end

  local width = math.min(text_width, max_width) + 30
  local height = #lines * line_height + (tooltip.text and 38 or 14)
  local x = math.min(state.cursor_x + 24, screen_width - width - 10)
  local y = state.cursor_y + 20

  -- above the cursor when there's not enough space under it
  if y + height > screen_height - 10 then
    y = state.cursor_y - height - 14
  end

  rect(x, y, width, height, layer, { 245, 10, 13, 10 })
  Kit.frame(x, y, width, height, layer + 1, COLORS.frame_hover, 1)

  for i, line in ipairs(lines) do
    Kit.text(line, x + 14, y + 7 + (i - 1) * line_height, width - 28, line_height, layer + 2, 19, { color = COLORS.title_selected })
  end

  if tooltip.text then
    Kit.text(tooltip.text, x + 14, y + 7 + #lines * line_height, width - 28, 24, layer + 2, 17, { color = COLORS.text })
  end
end

-- a list that is too long for its area: first visible row, changed with the wheel or by dragging the bar
Kit.scrollbar = function(id, x, y, height, first_row, visible_rows, row_count, layer)
  layer = layer or 5

  local last_first_row = math.max(row_count - visible_rows, 0)

  if last_first_row == 0 then
    return 0
  end

  local thumb_height = math.max(height * visible_rows / row_count, 36)
  local range = height - thumb_height
  local hovered = Kit.is_hovered(x - 6, y, 20, height)

  if hovered and state.pressed then
    state.pressed = false
    state.dragged_scrollbar = id
  elseif not state.held and state.dragged_scrollbar == id then
    state.dragged_scrollbar = nil
  end

  local dragged = state.dragged_scrollbar == id

  if dragged then
    local fraction = math.clamp((state.cursor_y - y - thumb_height / 2) / range, 0, 1)

    first_row = math.floor(fraction * last_first_row + 0.5)
  end

  first_row = math.clamp(first_row, 0, last_first_row)

  rect(x, y, 8, height, layer, COLORS.shade)
  rect(x, y + range * first_row / last_first_row, 8, thumb_height, layer + 1, (hovered or dragged) and COLORS.gold or COLORS.frame_hover)

  return first_row
end

mod.editor_kit = Kit

return Kit
