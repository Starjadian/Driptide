local mod = get_mod("Driptide")

require("scripts/ui/views/base_view")

local ItemSlotSettings = require("scripts/settings/item/item_slot_settings")
local Items = require("scripts/utilities/items")
local MasterItems = require("scripts/backend/master_items")
local ProfileUtils = require("scripts/utilities/profile_utils")
local TextInputPassTemplates = require("scripts/ui/pass_templates/text_input_pass_templates")
local UISoundEvents = require("scripts/settings/ui/ui_sound_events")
local UIWidget = require("scripts/managers/ui/ui_widget")

local Actions = mod.editor_actions
local Catalog = mod.editor_catalog
local Kit = mod.editor_kit
local Pieces = mod.editor_pieces
local Preview = mod.editor_preview_class

local COLORS = Kit.COLORS
local ORIGINAL = Actions.ORIGINAL
local WHOLE_ITEM = Actions.WHOLE_ITEM

local BODY_PAGE = "body"
local LOOKS_PAGE = "looks"

local SLOT_ORDER =
{
  "slot_gear_head",
  "slot_gear_upperbody",
  "slot_gear_lowerbody",
  "slot_gear_extra_cosmetic",
  "slot_companion_gear_full",
  "slot_primary",
  "slot_secondary",
}

-- size of the elements, the screen is 1080 high (and 1920 wide for the usual screens)
local MARGIN = 60
local CARD_WIDTH, CARD_HEIGHT, CARD_GAP = 384, 84, 8
local ICON_WIDTH = 120
local LIST_TOP = 142
local PANEL_WIDTH, PANEL_TOP, PANEL_BOTTOM = 640, 96, 104
local PADDING = 24

-- the lists of outfits and of skins, the pictures of the weapons are wider
local GEAR_GRID = { columns = 4, icon_width = 92, icon_height = 92, item_height = 144 }
local WEAPON_GRID = { columns = 3, icon_width = 178, icon_height = 89, item_height = 144 }
-- there are only a few skins for the companions, they can be bigger
local COMPANION_GRID = { columns = 3, icon_width = 128, icon_height = 128, item_height = 184 }

local COMPANION_SLOT = "slot_companion_gear_full"
-- what doesn't change with a skin
local COMPANION_HINTS = { companion_dog = "dog_skins_hint", companion_servo_skull = "servo_skull_skins_hint" }

local TABS = { "items", "trinkets", "color", "material", "pattern", "fit" }

-- used instead of a slot for the pictures of the trinkets, they are the same for both weapons
local TRINKETS = "trinkets"

local INPUT_STYLE =
{
  background = { color = { 255, 24, 31, 23 } },
  baseline = { color = { 255, 113, 126, 103 } },
  display_text = { font_size = 20 },
  active_placeholder = { font_size = 18 },
}

local definitions =
{
  scenegraph_definition =
  {
    screen = { scale = "fit", size = { 1920, 1080 }, position = { 0, 0, 0 } },
    canvas = { parent = "screen", horizontal_alignment = "left", vertical_alignment = "top", size = { 0, 0 }, position = { 0, 0, 0 } },
  },
  widget_definitions =
  {
    panel_background = UIWidget.create_definition({
      {
        pass_type = "texture",
        value = "content/ui/materials/backgrounds/terminal_basic",
        style = { scale_to_material = true, color = Color.terminal_grid_background(255, true) },
      },
    }, "canvas", nil, { 100, 100 }),
    panel_top = UIWidget.create_definition({
      {
        pass_type = "texture",
        value = "content/ui/materials/dividers/horizontal_frame_big_upper",
        style = { scale_to_material = true },
      },
    }, "canvas", nil, { 100, 36 }),
    panel_bottom = UIWidget.create_definition({
      {
        pass_type = "texture",
        value = "content/ui/materials/dividers/horizontal_frame_big_lower",
        style = { scale_to_material = true },
      },
    }, "canvas", nil, { 100, 36 }),
    title_line = UIWidget.create_definition({
      {
        pass_type = "texture",
        value = "content/ui/materials/dividers/skull_rendered_left_01",
      },
    }, "canvas", nil, { 344, 36 }),
    search_input = UIWidget.create_definition(TextInputPassTemplates.terminal_input_field, "canvas", {
      input_text = "",
      placeholder_text = "",
    }, { 100, 36 }, INPUT_STYLE),
    name_input = UIWidget.create_definition(TextInputPassTemplates.terminal_input_field, "canvas", {
      input_text = "",
      placeholder_text = "",
      max_length = 32,
    }, { 100, 40 }, INPUT_STYLE),
  },
}

local icon_definition = UIWidget.create_definition({
  {
    pass_type = "texture",
    style_id = "icon",
    value = "content/ui/materials/icons/items/containers/item_container_landscape",
    value_id = "icon",
    style = { material_values = { use_placeholder_texture = 1 }, color = { 255, 255, 255, 255 } },
    visibility_function = function(content)
      return content.use_placeholder_texture == 0
    end,
  },
}, "canvas", nil, { 76, 76 })

local DriptideEditorView = class("DriptideEditorView", "BaseView")

local function T(key, ...)
  return mod:localize("editor_" .. key, ...)
end

DriptideEditorView.init = function(self, settings, context)
  local player = Managers.player:local_player(1)

  self._profile = table.clone_instance(player:profile())
  self._character_name = player:name()
  self._pending_actions = {}
  self._first_rows = {}
  self._icons = {}
  self._search_text = ""
  self._search_words = {}
  self._time = 0
  self._scroll_time = 0

  DriptideEditorView.super.init(self, definitions, settings, context)

  self._pass_draw = false
end

DriptideEditorView.on_enter = function(self)
  DriptideEditorView.super.on_enter(self)

  -- an attachment selected in the old editor would still be shown
  mod.selected_unit_slot = "none"
  mod.selected_extra_attach = ""

  self._preview = Preview:new(self, self._profile)

  Actions.on_changed = function(slots)
    self._preview:refresh(slots)
  end

  mod.on_look_refreshed = function(slot_name)
    self._preview:refresh({ slot_name })
  end

  -- the items that are really equipped, they are listed with the other ones
  self._original_choices = {}
  self._original_trinkets = {}

  for _, slot_name in ipairs(SLOT_ORDER) do
    if self:_is_slot_shown(slot_name) then
      local name = Pieces.get_item_name(self._profile.loadout[slot_name])

      self._original_choices[slot_name] = { id = ORIGINAL, name = name, tag = T("original_name"), search = Catalog.get_search_text(T("original_name") .. " " .. name) }

      if mod:is_weapon_slot(slot_name) then
        self._original_trinkets[slot_name] = self:_make_original_trinket(self._profile.loadout[slot_name])
      end
    end
  end

  local last_page = mod.editor_last_page
  local is_available = last_page == BODY_PAGE or last_page == LOOKS_PAGE or last_page and self:_is_slot_shown(last_page)

  self:_set_page(is_available and last_page or "slot_gear_upperbody")
end

-- what really hangs from a weapon, it can be nothing
DriptideEditorView._make_original_trinket = function(self, weapon)
  local trinket_name = Items.get_current_equipped_trinket(weapon)
  local trinket = trinket_name and MasterItems.get_item(trinket_name)
  local name = trinket and Pieces.get_item_name(trinket) or T("no_trinket")

  return
  {
    id = ORIGINAL,
    item_name = trinket and trinket_name or mod.NO_TRINKET,
    name = name,
    tag = T("original_name"),
    search = Catalog.get_search_text(T("original_name") .. " " .. name),
  }
end

DriptideEditorView._clean_up = function(self)
  Actions.on_changed = nil
  mod.on_look_refreshed = nil

  local preview = self._preview

  self._preview = nil

  self:_unload_icons()

  if preview then
    preview:destroy()
  end
end

DriptideEditorView.on_exit = function(self)
  mod:pcall(self._clean_up, self)

  DriptideEditorView.super.on_exit(self)
end

DriptideEditorView._is_slot_shown = function(self, slot_name)
  return self._profile.loadout[slot_name] ~= nil and mod:is_slot_available(slot_name)
end

-- id: outfit, skin or trinket, ORIGINAL for the item that is really equipped. nil if there's nothing to see.
DriptideEditorView._get_picture_item = function(self, slot_name, id)
  if slot_name == TRINKETS then
    return id ~= mod.NO_TRINKET and MasterItems.get_item(id) or nil
  elseif id == Pieces.EMPTY_OUTFITS[slot_name] then
    return nil
  end

  local item = self._profile.loadout[slot_name]
  local other_item = id ~= ORIGINAL and MasterItems.get_item(id) or nil

  if mod:is_weapon_slot(slot_name) then
    local trinket_id = Actions.get_trinket(slot_name)

    return mod:make_weapon_picture_item(item, other_item, trinket_id ~= ORIGINAL and trinket_id or nil)
  end

  return id == ORIGINAL and item or other_item
end

-- the picture is made by the game, it's shown when it's ready
DriptideEditorView._load_icon = function(self, slot_name, item)
  local widget = UIWidget.init("icon_" .. slot_name .. item.name, icon_definition)

  local function on_loaded(grid_index, rows, columns, render_target)
    local material_values = widget.style.icon.material_values

    material_values.use_placeholder_texture = 0
    material_values.use_render_target = 1
    material_values.rows = rows
    material_values.columns = columns
    material_values.grid_index = type(grid_index) == "number" and grid_index - 1 or nil
    material_values.render_target = render_target
    widget.content.use_placeholder_texture = 0
  end

  local function get_optional(value)
    return value ~= "" and value or nil
  end

  local render_context = slot_name ~= TRINKETS and not mod:is_weapon_slot(slot_name) and
  {
    camera_focus_slot_name = slot_name,
    state_machine = item.state_machine,
    animation_event = item.animation_event,
    companion_state_machine = get_optional(item.companion_state_machine),
    companion_animation_event = get_optional(item.companion_animation_event),
  } or nil

  return { widget = widget, id = Managers.ui:load_item_icon(item, on_loaded, render_context) }
end

DriptideEditorView._unload_icon = function(self, icon)
  -- the texture can't be used anymore once it's unloaded
  UIWidget.set_visible(icon.widget, self._ui_renderer, false)

  icon.widget.content.use_placeholder_texture = 1
  icon.widget.style.icon.material_values.render_target = nil

  if icon.id then
    Managers.ui:unload_item_icon(icon.id)
  end
end

DriptideEditorView._unload_icons = function(self)
  local icons = self._icons

  self._icons = {}

  for _, icon in pairs(icons) do
    if icon then
      self:_unload_icon(icon)
    end
  end
end

-- picture of an item, only the ones that can be seen are loaded
DriptideEditorView._draw_icon = function(self, slot_name, id, x, y, width, height, layer)
  local icon_id = slot_name .. " " .. id

  -- the pictures of the weapons show their trinket
  if mod:is_weapon_slot(slot_name) then
    icon_id = icon_id .. " " .. Actions.get_trinket(slot_name)
  end

  local icon = self._icons[icon_id]

  -- Some internal variants have a usable model but no working thumbnail.
  -- Keep the text selectable and avoid retrying failed icons every frame.
  if icon == false then
    return
  end

  if not icon then
    if self._time - self._scroll_time < 0.15 then
      return
    end

    local ok, item = pcall(self._get_picture_item, self, slot_name, id)

    if ok and item then
      ok, icon = pcall(self._load_icon, self, slot_name, item)
    end

    if not ok or not icon then
      self._icons[icon_id] = false

      return
    end

    self._icons[icon_id] = icon
  end

  icon.last_time = self._time

  local offset, size = icon.widget.offset, icon.widget.content.size

  offset[1], offset[2], offset[3] = x, y, layer
  size[1], size[2] = width, height

  UIWidget.draw(icon.widget, self._ui_renderer)
end

DriptideEditorView._unload_old_icons = function(self)
  for icon_id, icon in pairs(self._icons) do
    if icon and self._time - icon.last_time > 1 then
      self._icons[icon_id] = nil

      self:_unload_icon(icon)
    end
  end
end

-- the changes are only done between two frames
DriptideEditorView._do = function(self, action)
  self._pending_actions[#self._pending_actions + 1] = action
end

DriptideEditorView._set_page = function(self, page)
  if self._page == page then
    return
  end

  self._page = page
  self._deleted_look = nil

  self:_set_part(WHOLE_ITEM)

  mod.editor_last_page = page

  local is_slot = page ~= BODY_PAGE and page ~= LOOKS_PAGE

  -- the same tab as before if this slot has it, without forgetting the one that was chosen
  local chosen_tab = self._chosen_tab

  if is_slot then
    self:_set_tab(self:_is_tab_available(chosen_tab) and chosen_tab or "items")
  else
    self:_set_tab(nil)
  end

  self._chosen_tab = chosen_tab

  self._preview:focus_slot(is_slot and page or page == BODY_PAGE and "slot_gear_head" or nil)
end

-- what is painted: the whole item or one of its parts
DriptideEditorView._set_part = function(self, part)
  if self._part ~= part then
    self._part = part
    self._area = nil
  end
end

-- "parts" isn't in the list of the tabs, it's opened from the list of outfits
DriptideEditorView._set_tab = function(self, tab)
  self._tab = tab
  self._area = nil
  self._chosen_tab = tab ~= "parts" and tab or "items"
  self._piece_choice = nil

  self:_stop_writing()
  self:_set_search("")
end

DriptideEditorView._is_tab_available = function(self, tab)
  local slot_name = self._page

  if tab == "fit" then
    return slot_name == "slot_gear_upperbody" or slot_name == "slot_gear_lowerbody" or slot_name == "slot_gear_head" and self:_has_face()
  end

  if tab == "color" or tab == "material" or tab == "pattern" then
    return slot_name ~= COMPANION_SLOT or mod:can_paint_companion(self:_get_worn_item_name(slot_name))
  end

  if tab == "trinkets" then
    return mod:is_weapon_slot(slot_name) and Actions.can_have_trinket(slot_name)
  end

  return tab == "items"
end

-- name of the item that can be seen, the original one when it's a mix of several outfits
DriptideEditorView._get_worn_item_name = function(self, slot_name)
  local worn_id = Actions.get_worn(slot_name)

  return worn_id and worn_id ~= ORIGINAL and worn_id or self._profile.loadout[slot_name].name
end

-- the helmets of some classes replace the whole head, there is no hair or face to change
DriptideEditorView._has_face = function(self)
  local visual_loadout = self._profile.visual_loadout

  return not (visual_loadout and visual_loadout.slot_gear_head) and self._profile.loadout.slot_body_hair ~= nil
end

------------------
-- text fields

DriptideEditorView._get_written_input = function(self)
  for _, name in ipairs({ "search_input", "name_input" }) do
    local widget = self._widgets_by_name[name]

    if widget.content.is_writing then
      return widget
    end
  end
end

DriptideEditorView.is_writing = function(self)
  return self._entered and self:_get_written_input() ~= nil or false
end

DriptideEditorView._stop_writing = function(self)
  local widget = self:_get_written_input()

  if widget then
    local content = widget.content

    -- the text is moved there when everything is selected
    if (not content.input_text or content.input_text == "") and content.selected_text then
      content.input_text = content.selected_text
    end

    content.selected_text = nil
    content._selection_start = nil
    content._selection_end = nil
    content.is_writing = false
  end
end

DriptideEditorView._set_input_text = function(self, name, text)
  local content = self._widgets_by_name[name].content

  content.input_text = text
  content.caret_position = Utf8.string_length(text) + 1
  content.force_caret_update = true
end

DriptideEditorView._set_search = function(self, text)
  self:_set_input_text("search_input", text)
  self:_on_search_changed(text)
end

DriptideEditorView._on_search_changed = function(self, text)
  self._search_text = text
  self._search_words = {}
  self._first_rows = {}

  for word in string.gmatch(Catalog.get_search_text(text), "%S+") do
    table.insert(self._search_words, word)
  end
end

DriptideEditorView._draw_input = function(self, name, x, y, width, placeholder_text)
  local widget = self._widgets_by_name[name]

  widget.offset[1], widget.offset[2], widget.offset[3] = x, y, 6
  widget.content.size[1] = width
  widget.content.placeholder_text = placeholder_text

  UIWidget.draw(widget, self._ui_renderer)
end

DriptideEditorView._draw_search = function(self, x, y, width)
  self:_draw_input("search_input", x, y, width, T("search"))
end

-- the words can be typed in any order
DriptideEditorView._is_found = function(self, search)
  for _, word in ipairs(self._search_words) do
    if not string.find(search, word, 1, true) then
      return false
    end
  end

  return true
end

------------------
-- update

DriptideEditorView.update = function(self, dt, t, input_service)
  if self._entered then
    local actions = self._pending_actions

    self._pending_actions = {}

    for _, action in ipairs(actions) do
      action()
    end

    local search_text = self._widgets_by_name.search_input.content.input_text or ""

    if search_text ~= self._search_text then
      self:_on_search_changed(search_text)
    end

    self._time = t

    self:_unload_old_icons()
    self._preview:update(dt, t, input_service)
  end

  return DriptideEditorView.super.update(self, dt, t, input_service)
end

DriptideEditorView._handle_input = function(self, input_service)
  local written_input = self:_get_written_input()

  if written_input then
    local is_clicked_elsewhere = input_service:get("left_pressed") and not written_input.content.hotspot.is_hover

    if input_service:get("back") or is_clicked_elsewhere then
      self:_stop_writing()
    elseif input_service:get("confirm_pressed") then
      self:_stop_writing()

      if written_input == self._widgets_by_name.name_input then
        self:_save_look()
      end
    end

    return
  end

  if input_service:get("back") then
    self:close()
  end
end

DriptideEditorView.close = function(self)
  Managers.ui:close_view(self.view_name)
end

------------------
-- drawing

DriptideEditorView._draw_widgets = function(self, dt, t, input_service, ui_renderer, render_settings)
  if not (self._entered and self._preview) then
    return
  end

  -- only set by the widgets of the game, but it's needed to draw a text
  render_settings.material_flags = render_settings.material_flags or 0

  self._ui_renderer = ui_renderer
  self._width = RESOLUTION_LOOKUP.width * ui_renderer.inverse_scale
  self._height = RESOLUTION_LOOKUP.height * ui_renderer.inverse_scale
  self._panel_x = self._width - MARGIN - PANEL_WIDTH
  self._panel_height = self._height - PANEL_TOP - PANEL_BOTTOM
  self._content_x = self._panel_x + PADDING
  self._content_width = PANEL_WIDTH - 2 * PADDING
  self._content_bottom = PANEL_TOP + self._panel_height - 26

  Kit.begin(ui_renderer, input_service, not input_service:is_null_service())

  self._highlight = nil

  self:_draw_title()
  self:_draw_slot_list()
  self:_draw_panel()
  self:_draw_buttons()
  self:_draw_room(input_service)

  self._preview:set_highlight(self._highlight)
  self._preview:set_close_up(self._tab == "trinkets")

  Kit.draw_tooltip(self._width, self._height)
  Kit.finish()
end

DriptideEditorView._draw_static_widget = function(self, name, x, y, width, height, layer)
  local widget = self._widgets_by_name[name]

  widget.offset[1], widget.offset[2], widget.offset[3] = x, y, layer
  widget.content.size[1], widget.content.size[2] = width, height

  UIWidget.draw(widget, self._ui_renderer)
end

DriptideEditorView._draw_title = function(self)
  Kit.text("DRIPTIDE", MARGIN, 14, 420, 48, 5, 42, { font = Kit.FONT_TITLE, color = COLORS.title_selected })

  self:_draw_static_widget("title_line", MARGIN - 6, 60, 344, 36, 4)

  Kit.text(self._character_name .. "  ·  " .. ProfileUtils.character_archetype_title(self._profile, true), MARGIN, 97, 360, 26, 6, 19, { color = COLORS.text })
end

local function draw_bands(bands, x, y, width, height, layer)
  for _, band in ipairs(bands) do
    Kit.rect(x + width * band.from, y, width * (band.to - band.from), height, layer, band.color)
  end
end

local function is_same_bands(a, b)
  return a == b or #a == #b and #a == 1 and a[1].color[2] == b[1].color[2] and a[1].color[3] == b[1].color[3] and a[1].color[4] == b[1].color[4]
end

-- the main color is bigger, with the colors of the two materials under it
local function draw_tones(entry, x, y, width, height, layer)
  local tones = entry.tones
  local main, first, second = tones[1], tones[2], tones[3]

  if not first or (is_same_bands(main, first) and is_same_bands(main, second or main)) then
    draw_bands(main, x, y, width, height, layer)

    return
  end

  local main_height = math.floor(height * 0.5)
  local other_height = (height - main_height) / 2

  draw_bands(main, x, y, width, main_height, layer)
  draw_bands(first, x, y + main_height, width, other_height, layer)
  draw_bands(second or first, x, y + main_height + other_height, width, other_height, layer)
end

-- what draw_tones needs to show the color of an item or of a part: the element that was chosen, or the colors of its areas.
-- nil if it wasn't painted
local function get_color_sample(slot_name, part)
  local used_color = Actions.get_used(slot_name, part, "color")

  if used_color then
    return used_color
  end

  local tones = {}

  for _, area in ipairs(Catalog.AREAS) do
    local color = Catalog.get_single_color(Actions.get_area_color(slot_name, part, area.key))

    tones[#tones + 1] = color and color.tones[1]
  end

  return #tones > 0 and { tones = tones } or nil
end

local function get_slot_label(slot_name)
  return Localize(ItemSlotSettings[slot_name].display_name)
end

DriptideEditorView._draw_card = function(self, id, y, height, is_changed)
  local x = MARGIN
  local clicked, hovered = Kit.area(id, x, y, CARD_WIDTH, height)
  local is_selected = self._page == id

  Kit.rect(x, y, CARD_WIDTH, height, 2, is_selected and COLORS.background_selected or hovered and COLORS.background_hover or COLORS.background)
  Kit.frame(x, y, CARD_WIDTH, height, 3, is_selected and COLORS.gold or hovered and COLORS.frame_hover or COLORS.frame, 1)

  if is_selected then
    Kit.corners(x - 3, y - 3, CARD_WIDTH + 6, height + 6, 4, COLORS.gold)
  end

  if is_changed then
    Kit.rect(x, y, 4, height, 5, COLORS.gold)
  end

  if clicked then
    self:_do(function()
      self:_set_page(id)
    end)
  end

  return is_selected or hovered, hovered
end

-- the skin of a weapon doesn't change its name
DriptideEditorView._get_worn_name = function(self, slot_name)
  local worn_id = Actions.get_worn(slot_name)

  if not worn_id then
    return T("mixed_pieces")
  elseif worn_id == ORIGINAL or mod:is_weapon_slot(slot_name) then
    return self._original_choices[slot_name].name
  end

  return Pieces.get_outfit_name(worn_id)
end

DriptideEditorView._draw_slot_list = function(self)
  local y = LIST_TOP

  for _, slot_name in ipairs(SLOT_ORDER) do
    if self:_is_slot_shown(slot_name) then
      local is_changed = Actions.is_slot_changed(slot_name)
      local is_bright, is_hovered = self:_draw_card(slot_name, y, CARD_HEIGHT, is_changed)
      local is_weapon = mod:is_weapon_slot(slot_name)
      local icon_width, icon_height = is_weapon and 112 or 76, is_weapon and 56 or 76
      local text_x = MARGIN + ICON_WIDTH
      local text_width = CARD_WIDTH - ICON_WIDTH - 10
      local label_width = is_changed and text_width - 88 or text_width

      self:_draw_icon(slot_name, Actions.get_worn(slot_name) or ORIGINAL, MARGIN + 4 + (ICON_WIDTH - 8 - icon_width) / 2, y + (CARD_HEIGHT - icon_height) / 2, icon_width, icon_height, 4)

      Kit.text(get_slot_label(slot_name), text_x, y + 9, label_width, 20, 5, 15, { color = COLORS.text_dark })

      local name = self:_get_worn_name(slot_name)
      local lines = Kit.split(name, 17, text_width, 2)

      for i, line in ipairs(lines) do
        Kit.text(line, text_x, y + 10 + 21 * i, text_width, 22, 5, 17, { color = is_bright and COLORS.title_selected or COLORS.title })
      end

      if is_hovered and lines.is_cropped then
        Kit.tooltip(name)
      end

      if is_changed then
        local sample = get_color_sample(slot_name, WHOLE_ITEM)

        Kit.text(T("customized"), text_x + text_width - 86, y + 9, 86, 20, 5, 14, { align = "right", color = COLORS.gold })

        -- in the corner of the icon
        if sample then
          Kit.rect(text_x - 40, y + CARD_HEIGHT - 34, 28, 28, 6, COLORS.black)
          draw_tones(sample, text_x - 38, y + CARD_HEIGHT - 32, 24, 24, 7)
        end
      end

      y = y + CARD_HEIGHT + CARD_GAP
    end
  end

  y = y + 10

  for _, page in ipairs({ BODY_PAGE, LOOKS_PAGE }) do
    local is_changed = page == BODY_PAGE and Actions.is_body_changed()
    local is_bright = self:_draw_card(page, y, 56, is_changed)

    Kit.text(T(page), MARGIN + 20, y, 210, 56, 5, 20, { color = is_bright and COLORS.title_selected or COLORS.title })

    if page == LOOKS_PAGE then
      Kit.text(tostring(#Actions.get_looks()), MARGIN + 230, y, CARD_WIDTH - 250, 56, 5, 18, { align = "right", color = COLORS.text_dark })
    elseif is_changed then
      Kit.text(T("customized"), MARGIN + 210, y, CARD_WIDTH - 226, 56, 5, 15, { align = "right", color = COLORS.gold })
    end

    y = y + 56 + CARD_GAP
  end

  -- keeps the texts readable in front of the room
  Kit.rect(MARGIN - 14, LIST_TOP - 14, CARD_WIDTH + 28, y - LIST_TOP + 20, 1, { 120, 0, 0, 0 })
end

DriptideEditorView._draw_buttons = function(self)
  local y = self._height - 82
  local x = self._panel_x
  local gap = 10

  local function button(id, text, width, options, action)
    if Kit.button(id, text, x, y, width, 46, options) then
      self:_do(action)
    end

    x = x + width + gap
  end

  button("undo", T("undo"), 116, { disabled = not Actions.can_undo() }, Actions.undo)
  button("redo", T("redo"), 116, { disabled = not Actions.can_redo() }, Actions.redo)
  button("reset_everything", T("reset_everything"), 218, { disabled = not Actions.is_anything_changed(), tooltip = T("reset_everything_tooltip") }, Actions.reset_everything)
  button("close", T("close"), 160, { color = COLORS.gold }, function()
    self:close()
  end)
end

-- the character between the list and the panel
DriptideEditorView._draw_room = function(self, input_service)
  local x = MARGIN + CARD_WIDTH + 30
  local width = self._panel_x - 30 - x
  local cursor_x = Kit.cursor()

  self._preview:set_shift(0.5 - (x + width / 2) / self._width)

  if not self._preview:is_spawned() then
    Kit.text(T("loading"), x, self._height / 2 - 20, width, 40, 5, 26, { align = "center", color = COLORS.title })
  end

  Kit.text(T("room_hint"), x, self._height - 72, width, 28, 5, 18, { align = "center", color = COLORS.text })

  if Kit.is_hovered(x, 0, width, self._height) then
    if Kit.is_pressed() then
      self._turned_from_x = cursor_x
    end

    local scroll_axis = input_service:get("scroll_axis")
    local scroll = scroll_axis and scroll_axis[2] or 0

    if scroll ~= 0 then
      self._preview:zoom(scroll > 0 and 0.2 or -0.2)
    end
  end

  if self._turned_from_x then
    if Kit.is_held() then
      self._preview:rotate((self._turned_from_x - cursor_x) * 0.008)

      self._turned_from_x = cursor_x
    else
      self._turned_from_x = nil
    end
  end
end

-- first visible row of a list, changed with the wheel when the cursor is on it
DriptideEditorView._scroll = function(self, id, x, y, width, height, visible_rows, row_count)
  local first_row = self._first_rows[id] or 0

  if Kit.is_hovered(x, y, width, height) then
    local scroll_axis = self._ui_renderer.input_service:get("scroll_axis")
    local scroll = scroll_axis and scroll_axis[2] or 0

    if scroll ~= 0 then
      first_row = first_row + (scroll > 0 and -1 or 1)
    end
  end

  first_row = Kit.scrollbar(id, x + width - 8, y, height, first_row, visible_rows, row_count)

  if first_row ~= self._first_rows[id] then
    self._scroll_time = self._time
  end

  self._first_rows[id] = first_row

  return first_row
end

DriptideEditorView._draw_panel = function(self)
  local x, y, height = self._panel_x, PANEL_TOP, self._panel_height

  self:_draw_static_widget("panel_background", x, y, PANEL_WIDTH, height, 1)
  Kit.rect(x + 6, y + 6, PANEL_WIDTH - 12, height - 12, 0, COLORS.panel)
  self:_draw_static_widget("panel_top", x - 9, y - 18, PANEL_WIDTH + 18, 36, 8)
  self:_draw_static_widget("panel_bottom", x - 9, y + height - 18, PANEL_WIDTH + 18, 36, 8)

  if self._page == BODY_PAGE then
    self:_draw_body_page()
  elseif self._page == LOOKS_PAGE then
    self:_draw_looks_page()
  else
    self:_draw_slot_page()
  end
end

DriptideEditorView._draw_panel_title = function(self, title, subtitle, reset_action)
  local x, y, width = self._content_x, PANEL_TOP, self._content_width
  local title_width = width - 130

  Kit.text(title, x, y + 22, title_width, 22, 5, 17, { color = COLORS.text_dark })

  if Kit.text_width(subtitle, 28) <= title_width then
    Kit.text(subtitle, x, y + 46, title_width, 36, 5, 28, { color = COLORS.title_selected })
  else
    for i, line in ipairs(Kit.split(subtitle, 21, title_width, 2)) do
      Kit.text(line, x, y + 20 + 24 * i, title_width, 24, 5, 21, { color = COLORS.title_selected })
    end
  end

  if reset_action and Kit.button("reset", T("reset"), x + width - 116, y + 40, 116, 36, { size = 18, tooltip = T("reset_tooltip") }) then
    self:_do(reset_action)
  end
end

-- buttons on a single line: { id, text }, returns the one that was clicked
local function draw_choices(choices, selected_id, x, y, width, height, size)
  local gap = 6
  local text_width = 0
  local clicked_id = nil

  for _, choice in ipairs(choices) do
    text_width = text_width + Kit.text_width(choice[2], size)
  end

  -- the long texts have more space
  local padding = (width - gap * (#choices - 1) - text_width) / #choices

  for _, choice in ipairs(choices) do
    local button_width = Kit.text_width(choice[2], size) + padding

    if Kit.button(choice[1], choice[2], x, y, button_width, height, { selected = choice[1] == selected_id, size = size }) then
      clicked_id = choice[1]
    end

    x = x + button_width + gap
  end

  return clicked_id
end

DriptideEditorView._draw_slot_page = function(self)
  local slot_name = self._page
  local reset_action = Actions.is_slot_changed(slot_name) and function()
    self:_set_part(WHOLE_ITEM)

    Actions.reset_slot(slot_name)
  end

  self:_draw_panel_title(get_slot_label(slot_name), self:_get_worn_name(slot_name), reset_action)

  local tabs = {}

  for _, tab in ipairs(TABS) do
    if self:_is_tab_available(tab) then
      tabs[#tabs + 1] = { tab, T(tab == "items" and mod:has_skins(slot_name) and "tab_skins" or "tab_" .. tab) }
    end
  end

  local y = PANEL_TOP + 96

  if #tabs > 1 then
    local clicked_tab = draw_choices(tabs, self._tab == "parts" and "items" or self._tab, self._content_x, y, self._content_width, 42, 19)

    if clicked_tab then
      self:_do(function()
        self:_set_tab(clicked_tab)
      end)
    end

    y = y + 56
  end

  -- undo can bring back an item that doesn't have the tab
  if self._tab ~= "parts" and not self:_is_tab_available(self._tab) then
    self:_do(function()
      self:_set_tab("items")
    end)
  elseif self._tab == "items" then
    self:_draw_items_tab(slot_name, y)
  elseif self._tab == "trinkets" then
    self:_draw_trinkets_tab(slot_name, y)
  elseif self._tab == "parts" then
    self:_draw_parts_tab(slot_name, y)
  elseif self._tab == "fit" then
    self:_draw_fit_tab(slot_name, y)
  else
    y = self:_draw_part_choice(slot_name, y)

    if self._tab == "color" then
      self:_draw_color_tab(slot_name, self:_draw_area_choice(slot_name, y))
    elseif self._tab == "material" then
      self:_draw_material_tab(slot_name, y)
    else
      self:_draw_pattern_tab(slot_name, y)
    end
  end
end

-- A title and its buttons, on several lines if they need more space. Returns the position under them.
-- choices: id, label, tooltip, is_marked, color (shown next to the label)
-- get_highlight: returns what lights up on the character when the cursor is on a button
DriptideEditorView._draw_choice_row = function(self, id, title, choices, selected_id, y, on_click, get_highlight)
  local left = self._content_x + 62
  local right = self._content_x + self._content_width
  local x, height, gap = left, 30, 6

  Kit.text(title, self._content_x, y, 62, height, 5, 18, { color = COLORS.text_dark })

  for _, choice in ipairs(choices) do
    local mark_width = choice.is_marked and 14 or 0
    local indent = choice.color and 20 or 0
    local width = math.min(Kit.text_width(choice.label, 17) + 26 + indent + mark_width, 220)

    if x + width > right then
      x = left
      y = y + height + gap
    end

    local options = { selected = choice.id == selected_id, size = 17, tooltip = choice.tooltip, indent = indent }
    local clicked, hovered = Kit.button(id .. "_" .. choice.id, choice.label, x, y, width - mark_width, height, options)

    if clicked then
      self:_do(function()
        on_click(choice.id)
      end)
    end

    if hovered then
      self._highlight = get_highlight(choice.id)
    end

    if choice.is_marked then
      Kit.rect(x + width - 12, y + height / 2 - 4, 8, 8, 6, COLORS.gold)
    end

    if choice.color then
      draw_bands(choice.color, x + 9, y + height / 2 - 7, 14, 14, 7)
      Kit.frame(x + 8, y + height / 2 - 8, 16, 16, 8, COLORS.text, 1)
    end

    x = x + width + gap
  end

  return y + height + 14
end

local function make_highlight(slot_name, part, area_key)
  return
  {
    id = slot_name .. "|" .. part .. "|" .. (area_key or ""),
    slot_name = slot_name,
    item_names = Actions.get_painted_items(slot_name, part, area_key),
    texture_slots = area_key and { area_key } or Catalog.GROUP_KEYS.color,
  }
end

-- the whole item or only one of its parts, returns the position under it
DriptideEditorView._draw_part_choice = function(self, slot_name, y)
  local parts = Actions.get_parts(slot_name)

  -- the item is a single piece
  if #parts < 2 then
    self:_set_part(WHOLE_ITEM)

    return y
  end

  local choices = { { id = WHOLE_ITEM, label = T("whole_item"), tooltip = T("whole_item_tooltip") } }
  local is_listed = self._part == WHOLE_ITEM

  for _, part in ipairs(parts) do
    local name = part.item_name

    if Actions.is_part_visible(slot_name, name) then
      choices[#choices + 1] =
      {
        id = name,
        label = part.label,
        -- the part has its own look
        is_marked = Actions.is_part_painted(slot_name, name),
      }

      is_listed = is_listed or self._part == name
    end
  end

  if not is_listed then
    self:_set_part(WHOLE_ITEM)
  end

  return self:_draw_choice_row("part", T("paint"), choices, self._part, y, function(id)
    self:_set_part(id)
  end, function(id)
    return id ~= WHOLE_ITEM and make_highlight(slot_name, id) or nil
  end)
end

local ALL_AREAS = "all"

-- Only one of the areas that have their own color, like the shirt under a coat. Returns the position under it.
DriptideEditorView._draw_area_choice = function(self, slot_name, y)
  local part = self._part
  local areas = Actions.get_areas(slot_name, part)

  if #areas < 2 then
    self._area = nil

    return y
  end

  local choices = { { id = ALL_AREAS, label = T("all_areas") } }
  local has_two_cloths = areas[2].is_cloth
  local is_listed = false

  for _, area in ipairs(areas) do
    local key = area.key
    local color = Catalog.get_single_color(Actions.get_area_color(slot_name, part, key))
    local label = not area.is_cloth and "area_armor" or has_two_cloths and "area_cloth_" .. area.code or "area_cloth"

    choices[#choices + 1] =
    {
      id = key,
      label = T(label),
      tooltip = T("area_tooltip"),
      color = color and color.tones[1],
    }

    is_listed = is_listed or self._area == key
  end

  if not is_listed then
    self._area = nil
  end

  return self:_draw_choice_row("area", T("area"), choices, self._area or ALL_AREAS, y, function(id)
    self._area = id ~= ALL_AREAS and id or nil
  end, function(id)
    return id ~= ALL_AREAS and make_highlight(slot_name, part, id) or nil
  end)
end

-- button to go back to the original look
DriptideEditorView._draw_original_button = function(self, is_changed, x, y, on_click)
  if Kit.button("original", T("original"), x, y, 160, 36, { selected = not is_changed, size = 17, tooltip = T("original_tooltip") }) and is_changed then
    self:_do(on_click)
  end
end

-- the same thing for a list of groups
DriptideEditorView._draw_original_groups_button = function(self, slot_name, part, groups, x, y)
  local is_changed = false

  for _, group in ipairs(groups) do
    is_changed = is_changed or Actions.is_changed(slot_name, part, group)
  end

  self:_draw_original_button(is_changed, x, y, function()
    Actions.clear_elements(slot_name, part, groups)
  end)
end

-- returns the position under it
DriptideEditorView._draw_families = function(self, field, y)
  local x = self._content_x
  local size, gap = 41, 5

  if Kit.button("family_all", T("all_colors"), x, y, 48, 32, { selected = self[field] == nil, size = 16 }) then
    self:_do(function()
      self[field] = nil
      self._first_rows = {}
    end)
  end

  x = x + 48 + gap

  for _, family in ipairs(Catalog.FAMILIES) do
    local clicked, hovered = Kit.area("family_" .. family, x, y, size, 32)
    local is_selected = self[field] == family

    Kit.rect(x, y, size, 32, 5, Catalog.FAMILY_COLORS[family])
    Kit.frame(x, y, size, 32, 6, is_selected and COLORS.gold or hovered and COLORS.title or COLORS.frame, is_selected and 3 or 1)

    if hovered then
      Kit.tooltip(T("family_" .. family))
    end

    if clicked then
      self:_do(function()
        self[field] = not is_selected and family or nil
        self._first_rows = {}
      end)
    end

    x = x + size + gap
  end

  return y + 44
end

DriptideEditorView._get_found_colors = function(self, group, family)
  local colors = {}

  for _, entry in ipairs(Catalog.entries[group]) do
    if (not family or entry.families[family]) and self:_is_found(entry.search) then
      colors[#colors + 1] = entry
    end
  end

  return colors
end

DriptideEditorView._draw_swatches = function(self, id, entries, used_name, y, bottom, on_click)
  local x, width = self._content_x, self._content_width
  local columns, gap = 8, 8
  local cell_width = (width - 18 - gap * (columns - 1)) / columns
  local cell_height = 52
  local visible_rows = math.max(math.floor((bottom - y + gap) / (cell_height + gap)), 1)
  local row_count = math.ceil(#entries / columns)
  local first_row = self:_scroll(id, x, y, width, visible_rows * (cell_height + gap) - gap, visible_rows, row_count)

  if #entries == 0 then
    Kit.text(T("nothing_found"), x, y + 20, width, 40, 5, 20, { align = "center" })
  end

  for i = first_row * columns + 1, math.min((first_row + visible_rows) * columns, #entries) do
    local entry = entries[i]
    local index = i - first_row * columns - 1
    local cell_x = x + index % columns * (cell_width + gap)
    local cell_y = y + math.floor(index / columns) * (cell_height + gap)
    local clicked, hovered = Kit.area(id .. entry.name, cell_x, cell_y, cell_width, cell_height)
    local is_used = entry.name == used_name

    draw_tones(entry, cell_x, cell_y, cell_width, cell_height, 5)
    Kit.frame(cell_x, cell_y, cell_width, cell_height, 6, is_used and COLORS.gold or hovered and COLORS.title_selected or COLORS.black, (is_used or hovered) and 3 or 1)

    if is_used then
      Kit.corners(cell_x - 3, cell_y - 3, cell_width + 6, cell_height + 6, 7, COLORS.title_selected, 12)
    end

    if hovered then
      Kit.tooltip(entry.label, entry.is_unknown and T("unknown_color") or nil)
    end

    if clicked then
      self:_do(function()
        on_click(entry)
      end)
    end
  end
end

DriptideEditorView._draw_color_tab = function(self, slot_name, y)
  local x, width = self._content_x, self._content_width
  local part, area = self._part, self._area
  local used_color, is_changed

  if area then
    local texture = Actions.get_area_color(slot_name, part, area)

    used_color = Catalog.get_single_color(texture)
    is_changed = texture ~= nil
  else
    used_color = Actions.get_used(slot_name, part, "color")
    is_changed = Actions.is_changed(slot_name, part, "color")
  end

  y = self:_draw_families("_family", y)

  local colors = self:_get_found_colors(area and "single_color" or "color", self._family)

  self:_draw_search(x, y, 280)
  Kit.text(T("color_count", #colors), x + 292, y, 130, 36, 5, 17, { color = COLORS.text_dark })

  self:_draw_original_button(is_changed, x + width - 160, y, function()
    if area then
      Actions.set_area_color(slot_name, part, area, nil)
    else
      Actions.clear_elements(slot_name, part, { "color" })
    end
  end)

  y = y + 48

  self:_draw_swatches(area and "area_colors" or "colors", colors, used_color and used_color.name, y, self._content_bottom - 34, function(entry)
    if area then
      Actions.set_area_color(slot_name, part, area, entry.texture)
    else
      Actions.set_element(slot_name, part, "color", entry.name)
    end
  end)

  Kit.text(T("current") .. " " .. (used_color and used_color.label or is_changed and T("custom") or T("original_name")), x, self._content_bottom - 26, width, 26, 5, 18, { color = COLORS.text })
end

DriptideEditorView._draw_material_list = function(self, slot_name, group, y, bottom)
  local x, width = self._content_x, self._content_width
  local part = self._part
  local used_entry = Actions.get_used(slot_name, part, group)
  local entries = {}

  for _, entry in ipairs(Catalog.entries[group]) do
    if self:_is_found(entry.search) then
      entries[#entries + 1] = entry
    end
  end

  -- added by an update of the game
  if group == "fabric" then
    for _, entry in ipairs(Catalog.entries.other) do
      if self:_is_found(entry.search) then
        entries[#entries + 1] = entry
      end
    end
  end

  self:_draw_search(x, y, 280)
  self:_draw_original_groups_button(slot_name, part, { group, group == "fabric" and "dirt" or "rust" }, x + width - 160, y)

  y = y + 48

  local columns, gap, cell_height = 2, 6, 42
  local cell_width = (width - 18 - gap) / columns
  local visible_rows = math.max(math.floor((bottom - y + gap) / (cell_height + gap)), 1)
  local first_row = self:_scroll(group, x, y, width, visible_rows * (cell_height + gap) - gap, visible_rows, math.ceil(#entries / columns))

  if #entries == 0 then
    Kit.text(T("nothing_found"), x, y + 20, width, 40, 5, 20, { align = "center" })
  end

  for i = first_row * columns + 1, math.min((first_row + visible_rows) * columns, #entries) do
    local entry = entries[i]
    local index = i - first_row * columns - 1
    local cell_x = x + index % columns * (cell_width + gap)
    local cell_y = y + math.floor(index / columns) * (cell_height + gap)
    local is_used = entry == used_entry
    local text_x = 12

    if Kit.button(group .. entry.name, "", cell_x, cell_y, cell_width, cell_height, { selected = is_used }) then
      self:_do(function()
        Actions.set_element(slot_name, part, entry.group, entry.name)
      end)
    end

    for j = 1, 2 do
      local color = entry.colors and entry.colors[j]

      if color then
        Kit.rect(cell_x + text_x, cell_y + 9, 20, cell_height - 18, 7, color)
        Kit.frame(cell_x + text_x, cell_y + 9, 20, cell_height - 18, 8, COLORS.black, 1)

        text_x = text_x + 24
      end
    end

    Kit.text(entry.label, cell_x + text_x + 6, cell_y, cell_width - text_x - 12, cell_height, 7, 17, { color = is_used and COLORS.title_selected or COLORS.title })
  end
end

-- a line with the steps of a group (dirt, rust..)
DriptideEditorView._draw_steps = function(self, slot_name, step, y)
  local x, width = self._content_x, self._content_width
  local part, group = self._part, step.group
  local entries = Catalog.entries[group]
  local used_entry = Actions.get_used(slot_name, part, group)
  local is_changed = Actions.is_changed(slot_name, part, group)
  local label_width, button_width, gap = 200, 100, 4
  local steps_width = width - label_width - button_width - 12
  local step_width = math.min((steps_width - gap * (#entries - 1)) / math.max(#entries, 1), 44)
  local used_index, hovered_index = 0, 0

  Kit.text(T("step_" .. group), x, y, label_width - 8, 34, 5, 18, { color = COLORS.title })

  for i, entry in ipairs(entries) do
    if entry == used_entry then
      used_index = i
    end

    if Kit.is_hovered(x + label_width + (i - 1) * (step_width + gap), y + 3, step_width, 28) then
      hovered_index = i
    end
  end

  for i, entry in ipairs(entries) do
    local step_x = x + label_width + (i - 1) * (step_width + gap)
    local clicked, hovered = Kit.area(group .. entry.name, step_x, y + 3, step_width, 28)
    local color = entry.color or i <= used_index and COLORS.gold or i <= hovered_index and COLORS.frame_hover or COLORS.background

    Kit.rect(step_x, y + 3, step_width, 28, 5, color)
    Kit.frame(step_x, y + 3, step_width, 28, 6, (hovered or entry.color and i == used_index) and COLORS.title_selected or COLORS.frame, entry.color and i == used_index and 3 or 1)

    if hovered and not entry.color then
      Kit.tooltip(string.format("%s  %d / %d", T("step_" .. group), i, #entries))
    end

    if clicked then
      self:_do(function()
        Actions.set_element(slot_name, part, group, entry.name)
      end)
    end
  end

  if Kit.button("original_" .. group, T("original_short"), x + width - button_width, y + 2, button_width, 30, { selected = not is_changed, size = 15 }) and is_changed then
    self:_do(function()
      Actions.clear_elements(slot_name, part, { group })
    end)
  end
end

local function get_step(group)
  for _, step in ipairs(Catalog.STEPS) do
    if step.group == group then
      return step
    end
  end
end

DriptideEditorView._draw_material_tab = function(self, slot_name, y)
  local x, width = self._content_x, self._content_width
  local tab = self._material_tab or "fabric"
  local clicked_tab = draw_choices({ { "fabric", T("fabric") }, { "metal", T("metal") }, { "wear", T("wear") } }, tab, x, y, width, 36, 18)

  if clicked_tab then
    self:_do(function()
      self._material_tab = clicked_tab

      self:_stop_writing()
      self:_set_search("")
    end)
  end

  y = y + 50

  if tab == "wear" then
    for _, step in ipairs(Catalog.STEPS) do
      if #Catalog.entries[step.group] > 0 then
        self:_draw_steps(slot_name, step, y)

        y = y + 50
      end
    end

    Kit.text(T("wear_hint"), x, y + 10, width, 60, 5, 17, { wrap = true, vertical_align = "top", color = COLORS.text_dark })
  else
    self:_draw_material_list(slot_name, tab, y, self._content_bottom - 52)
    self:_draw_steps(slot_name, get_step(tab == "fabric" and "dirt" or "rust"), self._content_bottom - 36)
  end
end

local NEUTRAL_BANDS =
{
  { color = { 255, 58, 60, 58 }, from = 0, to = 0.3 },
  { color = { 255, 96, 100, 96 }, from = 0.3, to = 0.55 },
  { color = { 255, 140, 146, 140 }, from = 0.55, to = 0.8 },
  { color = { 255, 196, 202, 196 }, from = 0.8, to = 1 },
}

-- colors that the patterns will have on the item
DriptideEditorView._get_pattern_bands = function(self, slot_name, part, group)
  local index = group == "pattern" and 1 or 2
  local used_color = Actions.get_used(slot_name, part, "color") or Actions.get_used(slot_name, WHOLE_ITEM, "color")

  if not used_color then
    local item = Actions.get_item(slot_name)

    -- the original color of the item
    for _, name in pairs(item and type(item.material_override_items) == "table" and item.material_override_items or {}) do
      used_color = used_color or type(name) == "string" and Catalog.by_name.color[mod:shorten_item_name(name)]
    end
  end

  local bands = used_color and (used_color.tones[index] or used_color.tones[1])

  -- the pattern can't be seen with a single color
  return bands and #bands > 1 and bands or NEUTRAL_BANDS
end

DriptideEditorView._draw_pattern_tab = function(self, slot_name, y)
  local x, width = self._content_x, self._content_width
  local part = self._part
  local group = self._pattern_group or "pattern"
  local clicked_group = draw_choices({ { "pattern", T("pattern_main") }, { "pattern_trim", T("pattern_trim") } }, group, x, y, width, 36, 18)

  if clicked_group then
    self:_do(function()
      self._pattern_group = clicked_group
      self._first_rows = {}
    end)
  end

  y = y + 48

  local used_entry = Actions.get_used(slot_name, part, group)

  Kit.text(T("pattern_hint"), x, y, width - 172, 36, 5, 16, { color = COLORS.text_dark })
  self:_draw_original_groups_button(slot_name, part, { group }, x + width - 160, y)

  y = y + 48

  local entries = Catalog.entries[group]
  local bands = self:_get_pattern_bands(slot_name, part, group)
  local columns, gap = 5, 10
  local cell_width = (width - 18 - gap * (columns - 1)) / columns
  local cell_height = 96
  local bottom = self._content_bottom - 34
  local visible_rows = math.max(math.floor((bottom - y + gap) / (cell_height + gap)), 1)
  local first_row = self:_scroll(group, x, y, width, visible_rows * (cell_height + gap) - gap, visible_rows, math.ceil(#entries / columns))

  for i = first_row * columns + 1, math.min((first_row + visible_rows) * columns, #entries) do
    local entry = entries[i]
    local index = i - first_row * columns - 1
    local cell_x = x + index % columns * (cell_width + gap)
    local cell_y = y + math.floor(index / columns) * (cell_height + gap)
    local clicked, hovered = Kit.area(group .. entry.name, cell_x, cell_y, cell_width, cell_height)
    local is_used = entry == used_entry

    if entry.shapes then
      local pixel_width, pixel_height = cell_width / 16, cell_height / 16

      for j, shape in ipairs(entry.shapes) do
        Kit.rect(cell_x + shape[1] * pixel_width, cell_y + shape[2] * pixel_height, shape[3] * pixel_width, shape[4] * pixel_height, j == 1 and 4 or 5, Catalog.get_band_color(bands, shape[5]))
      end
    else
      Kit.rect(cell_x, cell_y, cell_width, cell_height, 4, entry.is_plain and Catalog.get_band_color(bands, 0.5) or COLORS.background)
      Kit.text(entry.label, cell_x + 6, cell_y, cell_width - 12, cell_height, 7, 16, { align = "center", wrap = true, color = COLORS.title_selected })
    end

    Kit.frame(cell_x, cell_y, cell_width, cell_height, 6, is_used and COLORS.gold or hovered and COLORS.title_selected or COLORS.black, (is_used or hovered) and 3 or 1)

    if hovered then
      Kit.tooltip(entry.label)
    end

    if clicked then
      self:_do(function()
        Actions.set_element(slot_name, part, group, entry.name)
      end)
    end
  end

  Kit.text(T("current") .. " " .. (used_entry and used_entry.label or Actions.is_changed(slot_name, part, group) and T("custom") or T("original_name")), x, self._content_bottom - 26, width, 26, 5, 18, { color = COLORS.text })
end

-- the outfits of a slot or the skins of a weapon or companion, nil while they are being loaded
DriptideEditorView._get_item_choices = function(self, slot_name)
  if mod:is_weapon_slot(slot_name) then
    return Pieces.get_skins(self._profile.loadout[slot_name])
  elseif slot_name == COMPANION_SLOT then
    return Pieces.get_companion_skins(self._profile.loadout[slot_name])
  end

  local archetype = self._profile.archetype

  return Pieces.get_outfits(slot_name, archetype.breed, archetype.name)
end

-- an outfit, a skin or a trinket: its picture and its name
-- icon_slot: slot used for the pictures
DriptideEditorView._draw_item = function(self, icon_slot, choice, x, y, width, height, grid, is_worn)
  local clicked, hovered = Kit.area("item_" .. choice.id, x, y, width, height)
  local lines = Kit.split(choice.name, 14, width - 10, 3)
  local line_height = 16
  local name_y = y + height - 2 - (3 + #lines) / 2 * line_height

  Kit.rect(x, y, width, height, 4, is_worn and COLORS.background_selected or hovered and COLORS.background_hover or COLORS.background)
  Kit.frame(x, y, width, height, 5, is_worn and COLORS.gold or hovered and COLORS.title or COLORS.frame, (is_worn or hovered) and 2 or 1)

  if is_worn then
    Kit.corners(x - 3, y - 3, width + 6, height + 6, 6, COLORS.gold)
  end

  self:_draw_icon(icon_slot, choice.item_name or choice.id, x + (width - grid.icon_width) / 2, y + 3, grid.icon_width, grid.icon_height, 6)

  -- on the picture
  local text = is_worn and T("worn") or choice.tag

  if text then
    Kit.text(text, x + 6, y + 4, width - 12, 16, 8, 13, { color = is_worn and COLORS.gold or COLORS.text })
  end

  for i, line in ipairs(lines) do
    Kit.text(line, x + 5, name_y + (i - 1) * line_height, width - 10, line_height, 7, 14, { align = "center", color = (is_worn or hovered) and COLORS.title_selected or COLORS.title })
  end

  if hovered then
    Kit.tooltip(choice.name, choice.description ~= "" and choice.description or nil)
  end

  return clicked
end

DriptideEditorView._get_items_hint = function(self, slot_name)
  if mod:is_weapon_slot(slot_name) then
    return T("skins_hint")
  end

  return T(slot_name == COMPANION_SLOT and COMPANION_HINTS[self._profile.archetype.companion_breed] or "outfits_hint")
end

-- A list with pictures, a click is enough to wear something.
-- list:
--   choices: nil while they are being loaded
--   first_choices: shown before the other ones
--   original_name: the choice with this id isn't shown, it's the same as the original one
--   worn_id: the choice that is worn
--   wear: called with the id of the choice that was clicked
--   icon_slot, grid, sound, count_key, hint
--   has_pieces: with the button that opens the list of the pieces
DriptideEditorView._draw_list = function(self, y, list)
  local x, width = self._content_x, self._content_width

  if not list.choices then
    Kit.text(T(mod.is_fetching_attachments and "loading_list" or "loading_list_failed"), x, y + 20, width, 60, 5, 20, { align = "center", wrap = true })

    return
  end

  local worn_id = list.worn_id
  local choices, worn_index = {}, 0

  local function add_choice(choice)
    if self:_is_found(choice.search) then
      choices[#choices + 1] = choice
      worn_index = choice.id == worn_id and #choices or worn_index
    end
  end

  for _, choice in ipairs(list.first_choices) do
    add_choice(choice)
  end

  for _, choice in ipairs(list.choices) do
    if choice.id ~= list.original_name then
      add_choice(choice)
    end
  end

  self:_draw_search(x, y, width - 140)
  Kit.text(T(list.count_key, #choices), x + width - 130, y, 130, 36, 5, 17, { align = "right", color = COLORS.text_dark })

  y = y + 48

  if #choices == 0 then
    Kit.text(T("nothing_found"), x, y + 20, width, 60, 5, 20, { align = "center" })
  end

  local grid = list.grid
  local columns, gap = grid.columns, 8
  local cell_width, cell_height = (width - 18 - gap * (columns - 1)) / columns, grid.item_height
  local bottom = self._content_bottom - 52
  local visible_rows = math.max(math.floor((bottom - y + gap) / (cell_height + gap)), 1)

  -- the list is opened where the worn item is
  if not self._first_rows.items then
    self._first_rows.items = self._search_text == "" and math.max(math.ceil(worn_index / columns) - 2, 0) or 0
  end

  local first_row = self:_scroll("items", x, y, width, visible_rows * (cell_height + gap) - gap, visible_rows, math.ceil(#choices / columns))

  local function wear(choice)
    self:_do(function()
      self:_set_part(WHOLE_ITEM)

      list.wear(choice.id)
      self:_play_sound(list.sound)
    end)
  end

  for i = first_row * columns + 1, math.min((first_row + visible_rows) * columns, #choices) do
    local choice = choices[i]
    local index = i - first_row * columns - 1
    local cell_x = x + index % columns * (cell_width + gap)
    local cell_y = y + math.floor(index / columns) * (cell_height + gap)
    local is_worn = choice.id == worn_id

    if self:_draw_item(list.icon_slot, choice, cell_x, cell_y, cell_width, cell_height, grid, is_worn) and not is_worn then
      wear(choice)
    end
  end

  y = self._content_bottom - 42

  -- goes through the list one by one
  local function step(direction)
    local index = worn_index + direction

    if index < 1 then
      index = #choices
    elseif index > #choices then
      index = 1
    end

    local row = math.floor((index - 1) / columns)

    self._first_rows.items = math.clamp(first_row, row - visible_rows + 1, row)

    wear(choices[index])
  end

  if Kit.button("previous_item", "<", x, y, 60, 42, { disabled = #choices < 2, tooltip = T("previous_piece_tooltip") }) then
    step(-1)
  end

  if Kit.button("next_item", ">", x + 68, y, 60, 42, { disabled = #choices < 2, tooltip = T("next_piece_tooltip") }) then
    step(1)
  end

  local hint_width = width - 144

  if list.has_pieces then
    hint_width = hint_width - 156

    if Kit.button("single_pieces", T("single_pieces"), x + width - 142, y + 4, 142, 34, { size = 16, tooltip = T("single_pieces_tooltip") }) then
      self:_do(function()
        self:_set_tab("parts")
      end)
    end
  end

  Kit.text(list.hint, x + 144, y, hint_width, 42, 5, 15, { wrap = true, color = COLORS.text_dark })
end

-- everything that can be worn in a slot
DriptideEditorView._draw_items_tab = function(self, slot_name, y)
  local is_weapon, has_skins = mod:is_weapon_slot(slot_name), mod:has_skins(slot_name)

  self:_draw_list(y,
  {
    choices = self:_get_item_choices(slot_name),
    first_choices = { self._original_choices[slot_name] },
    original_name = self._profile.loadout[slot_name].name,
    worn_id = Actions.get_worn(slot_name),
    icon_slot = slot_name,
    grid = is_weapon and WEAPON_GRID or slot_name == COMPANION_SLOT and COMPANION_GRID or GEAR_GRID,
    sound = is_weapon and UISoundEvents.weapons_skin_confirm or UISoundEvents.apparel_equip,
    count_key = has_skins and "skin_count" or "outfit_count",
    hint = self:_get_items_hint(slot_name),
    has_pieces = not has_skins,
    wear = function(id)
      Actions.wear(slot_name, id)
    end,
  })
end

-- everything that can hang from a weapon
DriptideEditorView._draw_trinkets_tab = function(self, slot_name, y)
  local original_trinket = self._original_trinkets[slot_name]
  local first_choices = { original_trinket }

  if original_trinket.item_name ~= mod.NO_TRINKET then
    first_choices[2] = { id = mod.NO_TRINKET, name = T("no_trinket"), search = Catalog.get_search_text(T("no_trinket")) }
  end

  self:_draw_list(y,
  {
    choices = Pieces.get_trinkets(),
    first_choices = first_choices,
    original_name = original_trinket.item_name,
    worn_id = Actions.get_trinket(slot_name),
    icon_slot = TRINKETS,
    grid = GEAR_GRID,
    sound = UISoundEvents.weapons_skin_confirm,
    count_key = "trinket_count",
    hint = T("trinkets_hint"),
    wear = function(id)
      Actions.set_trinket(slot_name, id)
    end,
  })
end

-- original_name: part of the item that will be replaced, nil to add a new one
DriptideEditorView._choose_piece = function(self, original_name)
  self._piece_choice = { original_name = original_name, show_all = true }

  self:_stop_writing()
  self:_set_search("")
end

DriptideEditorView._draw_parts_tab = function(self, slot_name, y)
  if self._piece_choice then
    self:_draw_piece_choice(slot_name, y)

    return
  end

  local x, width = self._content_x, self._content_width
  local parts = Actions.get_parts(slot_name)

  if Kit.button("back_to_items", T("back"), x, y, 110, 36, { size = 18 }) then
    self:_do(function()
      self:_set_tab("items")
    end)
  end

  Kit.text(T("single_pieces"), x + 128, y, width - 128, 36, 5, 22, { color = COLORS.title_selected })
  Kit.text(T(#parts > 0 and "parts_hint" or "no_parts"), x, y + 42, width, 26, 5, 17, { color = COLORS.text_dark })

  y = y + 76

  local row_height, gap = 58, 6
  local bottom = self._content_bottom - 58
  local visible_rows = math.max(math.floor((bottom - y + gap) / (row_height + gap)), 1)
  local first_row = self:_scroll("parts", x, y, width, visible_rows * (row_height + gap) - gap, visible_rows, #parts)
  local row_width = width - 18

  for i = first_row + 1, math.min(first_row + visible_rows, #parts) do
    local part = parts[i]
    local name = part.item_name
    local is_visible = Actions.is_part_visible(slot_name, name)
    local row_y = y + (i - first_row - 1) * (row_height + gap)
    local right = x + row_width - 10

    Kit.rect(x, row_y, row_width, row_height, 4, COLORS.background)
    Kit.frame(x, row_y, row_width, row_height, 5, part.source and COLORS.gold or COLORS.frame, 1)

    -- from right to left
    local function button(id, text, button_width, options, action)
      options.size, options.layer = 17, 6
      right = right - button_width

      if Kit.button(id .. "_" .. name, text, right, row_y + 10, button_width, row_height - 20, options) then
        self:_do(action)
      end

      right = right - 6
    end

    button("paint", T("paint_part"), 78, { disabled = not is_visible }, function()
      self:_set_part(name)
      self:_set_tab("color")
    end)

    if part.is_extra then
      button("remove", T("remove"), 90, {}, function()
        Actions.remove_part(slot_name, name)
      end)
    else
      button("swap", T("swap"), 78, { color = COLORS.gold, tooltip = T("swap_tooltip") }, function()
        self:_choose_piece(part.original_name)
      end)

      if part.is_swapped then
        button("unswap", T("original_short"), 90, {}, function()
          Actions.swap_part(slot_name, part.original_name)
        end)
      end
    end

    if Actions.is_part_painted(slot_name, name) then
      local sample = get_color_sample(slot_name, name)

      if sample then
        right = right - 22

        draw_tones(sample, right, row_y + 18, 22, row_height - 36, 6)
      end
    end

    local text_width = right - x - 6

    local tooltip = is_visible and T("hide_part") or T("show_part")
    local clicked, hovered = Kit.checkbox("show_" .. name, part.label, is_visible, x + 2, row_y + 2, text_width, part.source and 32 or row_height - 4, { layer = 6, tooltip = tooltip })

    if clicked then
      self:_do(function()
        Actions.toggle_part(slot_name, name)
      end)
    end

    if part.source then
      local outfit_name = Pieces.get_outfit_name(part.source)

      Kit.text(outfit_name, x + 46, row_y + 32, text_width - 44, 20, 7, 14, { color = COLORS.text })

      if hovered or Kit.is_hovered(x + 46, row_y + 32, text_width - 44, 20) then
        Kit.tooltip(outfit_name, hovered and tooltip or nil)
      end
    end
  end

  if Kit.button("add_part", T("add_part"), x, self._content_bottom - 44, width, 44, { size = 19, tooltip = T("add_part_tooltip") }) then
    self:_do(function()
      self:_choose_piece(nil)
    end)
  end
end

-- a piece of another outfit, with the picture and the name of the outfit
DriptideEditorView._draw_piece = function(self, slot_name, piece, x, y, width, height, selected_text)
  local clicked, hovered = Kit.area("piece_" .. piece.id, x, y, width, height)
  local text_x = x + height + 8
  local text_width = width - height - 18
  local lines = Kit.split(piece.name, 17, text_width, 2)

  Kit.rect(x, y, width, height, 4, selected_text and COLORS.background_selected or hovered and COLORS.background_hover or COLORS.background)
  Kit.frame(x, y, width, height, 5, selected_text and COLORS.gold or hovered and COLORS.frame_hover or COLORS.frame, selected_text and 2 or 1)

  self:_draw_icon(slot_name, piece.source, x + 6, y + 4, height - 8, height - 8, 6)

  Kit.text(piece.title, text_x, y + 5, text_width - 80, 18, 7, 14, { color = COLORS.text_dark })

  if selected_text then
    Kit.text(selected_text, text_x + text_width - 80, y + 5, 80, 18, 7, 14, { align = "right", color = COLORS.gold })
  end

  for i, line in ipairs(lines) do
    Kit.text(line, text_x, y + 4 + 20 * i, text_width, 22, 7, 17, { color = (selected_text or hovered) and COLORS.title_selected or COLORS.title })
  end

  if hovered and lines.is_cropped then
    Kit.tooltip(piece.name)
  end

  return clicked
end

-- the pieces of the other outfits: to replace a part of the item, or to add one
DriptideEditorView._draw_piece_choice = function(self, slot_name, y)
  local x, width = self._content_x, self._content_width
  local piece_choice = self._piece_choice
  local original_name = piece_choice.original_name
  local part = original_name and Actions.get_part(slot_name, original_name)
  local is_adding = not part

  if Kit.button("back_to_parts", T("back"), x, y, 110, 36, { size = 18 }) then
    self:_do(function()
      self._piece_choice = nil

      self:_stop_writing()
      self:_set_search("")
    end)
  end

  Kit.text(is_adding and T("add_title") or T("swap_title", part.label), x + 128, y, width - 128, 36, 5, 22, { color = COLORS.title_selected })

  y = y + 48

  local archetype = self._profile.archetype
  local all_pieces = Pieces.get_choices(slot_name, archetype.breed, archetype.name)

  if not all_pieces then
    Kit.text(T(mod.is_fetching_attachments and "loading_list" or "loading_list_failed"), x, y + 20, width, 60, 5, 20, { align = "center", wrap = true })

    return
  end

  local item_name = Actions.get_item(slot_name).name
  local original_id = part and Pieces.get_id(original_name, item_name)
  local is_original = part ~= nil and not part.is_swapped
  local worn_id = part and part.is_swapped and Pieces.get_id(part.item_name, part.source)
  local is_used, added_ids = {}, {}

  -- a part can only be there once, the ones that were added can be removed from here
  for _, other_part in ipairs(Actions.get_parts(slot_name)) do
    if is_adding and other_part.is_extra then
      added_ids[Pieces.get_id(other_part.item_name, other_part.source)] = true
    elseif is_adding or other_part.original_name ~= original_name then
      is_used[other_part.item_name] = true
      is_used[other_part.original_name or other_part.item_name] = true
    end
  end

  local pieces = {}
  local worn_index = 0
  local other_count = 0

  for _, piece in ipairs(all_pieces) do
    if piece.id ~= original_id and not is_used[piece.item_name] then
      -- the head gears can be replaced by any other one
      local is_same = not part or slot_name == "slot_gear_head" or piece.folder == part.folder

      other_count = other_count + (is_same and 0 or 1)

      if (is_same or piece_choice.show_all) and self:_is_found(piece.search) then
        pieces[#pieces + 1] = piece
        worn_index = piece.id == worn_id and #pieces or worn_index
      end
    end
  end

  if other_count > 0 then
    local choices = { { "same_pieces", T("same_pieces") }, { "all_pieces", T("all_pieces") } }
    local clicked_id = draw_choices(choices, piece_choice.show_all and "all_pieces" or "same_pieces", x, y, width, 36, 18)

    if clicked_id then
      self:_do(function()
        piece_choice.show_all = clicked_id == "all_pieces"
        self._first_rows = {}
      end)
    end

    y = y + 46
  end

  -- piece: nil for the original
  local function choose(piece)
    if part then
      Actions.swap_part(slot_name, original_name, piece and piece.item_name, piece and piece.source)
    else
      Actions[added_ids[piece.id] and "remove_part" or "add_part"](slot_name, piece.item_name, piece.source)
    end
  end

  self:_draw_search(x, y, 280)
  Kit.text(T("piece_count", #pieces), x + 292, y, 130, 36, 5, 17, { color = COLORS.text_dark })

  if not is_adding and Kit.button("original", T("original"), x + width - 160, y, 160, 36, { selected = is_original, size = 17, tooltip = T("original_piece_tooltip") }) and not is_original then
    self:_do(choose)
  end

  y = y + 48

  if #pieces == 0 then
    Kit.text(T(self._search_text ~= "" and "nothing_found" or "no_new_parts"), x, y + 20, width, 60, 5, 20, { align = "center", wrap = true })
  end

  local row_height, gap = 68, 6
  local bottom = self._content_bottom - 52
  local visible_rows = math.max(math.floor((bottom - y + gap) / (row_height + gap)), 1)
  local first_row = self:_scroll("pieces", x, y, width, visible_rows * (row_height + gap) - gap, visible_rows, #pieces)

  for i = first_row + 1, math.min(first_row + visible_rows, #pieces) do
    local piece = pieces[i]
    local is_worn = piece.id == worn_id
    local selected_text = is_worn and T("worn") or added_ids[piece.id] and T("added") or nil

    if self:_draw_piece(slot_name, piece, x, y + (i - first_row - 1) * (row_height + gap), width - 18, row_height, selected_text) and not is_worn then
      self:_do(function()
        choose(piece)
      end)
    end
  end

  y = self._content_bottom - 42

  if is_adding then
    Kit.text(T("add_hint"), x, y, width, 42, 5, 16, { wrap = true, color = COLORS.text_dark })

    return
  end

  -- goes through the pieces one by one, the first one is the original
  local function step(direction)
    local index = (worn_index + direction) % (#pieces + 1)

    self:_do(function()
      choose(pieces[index])

      self._first_rows.pieces = math.max(math.min(self._first_rows.pieces or 0, index - 1), index - visible_rows, 0)
    end)
  end

  if Kit.button("previous_piece", "<", x, y, 60, 42, { disabled = #pieces == 0, tooltip = T("previous_piece_tooltip") }) then
    step(-1)
  end

  if Kit.button("next_piece", ">", x + 68, y, 60, 42, { disabled = #pieces == 0, tooltip = T("next_piece_tooltip") }) then
    step(1)
  end

  Kit.text(T("swap_hint"), x + 144, y, width - 144, 42, 5, 16, { wrap = true, color = COLORS.text_dark })
end

-- options of each slot: { field, text }, the ticked ones show something
local SHOWN_FIELDS =
{
  slot_gear_head = { { "hide_hair", "show_hair" }, { "hide_beard", "show_beard" }, { "hide_eyebrows", "show_eyebrows" } },
  slot_gear_upperbody = { { "hide_body", "show_torso" }, { "hide_arms", "show_arms" } },
  slot_gear_lowerbody = { { "hide_legs", "show_legs" } },
}

local MASK_FIELDS =
{
  slot_gear_head = { "mask_face", "mask_hair", "mask_facial_hair" },
  slot_gear_upperbody = { "mask_torso", "mask_arms" },
  slot_gear_lowerbody = { "mask_legs" },
}

DriptideEditorView._get_masks = function(self, field)
  local is_ogryn = self._profile.archetype.breed == "ogryn"

  if field == "mask_torso" then
    return mod.masks_per_slots.slot_body_torso
  elseif field == "mask_arms" then
    return mod.masks_per_slots.slot_body_arms
  elseif field == "mask_legs" then
    return mod.masks_per_slots.slot_body_legs
  elseif field == "mask_face" then
    return mod.face_masks
  elseif field == "mask_hair" then
    return is_ogryn and mod.ogryn_hair_masks or mod.human_hair_masks
  end

  return is_ogryn and mod.ogryn_face_hair_masks or mod.human_face_hair_masks
end

DriptideEditorView._draw_fit_tab = function(self, slot_name, y)
  local x, width = self._content_x, self._content_width

  Kit.text(T("fit_hint"), x, y, width, 46, 5, 17, { wrap = true, vertical_align = "top", color = COLORS.text_dark })

  y = y + 56

  for _, shown in ipairs(SHOWN_FIELDS[slot_name]) do
    local field = shown[1]
    local is_shown = not Actions.get_fit(slot_name, field)

    Kit.rect(x, y, width, 44, 4, COLORS.background)

    if Kit.checkbox(field, T(shown[2]), is_shown, x, y, width, 44, { layer = 5 }) then
      self:_do(function()
        Actions.set_fit(slot_name, field, is_shown)
      end)
    end

    y = y + 50
  end

  y = y + 16

  for _, field in ipairs(MASK_FIELDS[slot_name]) do
    local masks = self:_get_masks(field) or {}
    local mask = Actions.get_fit(slot_name, field) or ""
    local index = table.index_of(masks, mask)

    -- the original items without a mask have an empty name
    if index == -1 then
      index = mask == "" and 1 or 0
    end

    Kit.text(T(field), x, y, width, 26, 5, 18, { color = COLORS.title })

    y = y + 30

    local function choose(step)
      local new_index = (index + step - 1) % #masks + 1

      if index == 0 then
        new_index = step > 0 and 1 or #masks
      end

      self:_do(function()
        Actions.set_fit(slot_name, field, masks[new_index])
      end)
    end

    Kit.rect(x + 56, y, width - 112, 42, 4, COLORS.background)
    Kit.frame(x + 56, y, width - 112, 42, 5, COLORS.frame, 1)
    Kit.text(Catalog.get_mask_label(mask), x + 66, y, width - 220, 42, 6, 19, { color = COLORS.title_selected })
    Kit.text(string.format("%d / %d", index, #masks), x + width - 156, y, 90, 42, 6, 16, { align = "right", color = COLORS.text_dark })

    if #masks > 0 and Kit.is_hovered(x, y, width, 42) then
      local scroll_axis = self._ui_renderer.input_service:get("scroll_axis")
      local scroll = scroll_axis and scroll_axis[2] or 0

      if scroll ~= 0 then
        choose(scroll > 0 and -1 or 1)
      end
    end

    if Kit.button("previous_" .. field, "<", x, y, 48, 42, { disabled = #masks == 0 }) then
      choose(-1)
    end

    if Kit.button("next_" .. field, ">", x + width - 48, y, 48, 42, { disabled = #masks == 0 }) then
      choose(1)
    end

    y = y + 60
  end
end

DriptideEditorView._draw_body_page = function(self)
  local x, width = self._content_x, self._content_width
  local y = PANEL_TOP + 100

  self:_draw_panel_title(self._character_name, T("body"), Actions.is_body_changed() and Actions.reset_body or nil)

  for i, option in ipairs({ { "shirtless", T("shirtless") }, { "pantless", T("pantless") } }) do
    local option_width = (width - 10) / 2
    local option_x = x + (i - 1) * (option_width + 10)

    Kit.rect(option_x, y, option_width, 46, 4, COLORS.background)
    Kit.frame(option_x, y, option_width, 46, 5, COLORS.frame, 1)

    if Kit.checkbox(option[1], option[2], Actions.get_body(option[1]) == true, option_x, y, option_width, 46, { layer = 6 }) then
      self:_do(function()
        Actions.toggle_body(option[1])
      end)
    end
  end

  y = y + 70

  if not self:_has_face() then
    Kit.text(T("no_hair"), x, y + 10, width, 40, 5, 18, { color = COLORS.text_dark })

    return
  end

  local used_name = Actions.get_hair_color()
  local used_entry = used_name and Catalog.by_name.hair[used_name]

  Kit.text(T("hair_color"), x, y, width, 28, 5, 20, { color = COLORS.title })

  y = self:_draw_families("_hair_family", y + 38)

  local colors = self:_get_found_colors("hair", self._hair_family)

  self:_draw_search(x, y, 280)
  Kit.text(T("color_count", #colors), x + 292, y, 130, 36, 5, 17, { color = COLORS.text_dark })

  if Kit.button("original_hair", T("original"), x + width - 160, y, 160, 36, { selected = used_name == nil, size = 17 }) and used_name then
    self:_do(function()
      Actions.set_hair_color(nil)
    end)
  end

  y = y + 48

  self:_draw_swatches("hair", colors, used_name, y, self._content_bottom - 34, function(entry)
    Actions.set_hair_color(entry.name)
  end)

  Kit.text(T("current") .. " " .. (used_entry and used_entry.label or used_name or T("original_name")), x, self._content_bottom - 26, width, 26, 5, 18, { color = COLORS.text })
end

-- a new look, or the new name of the one that is being renamed
DriptideEditorView._save_look = function(self)
  local content = self._widgets_by_name.name_input.content
  local name = string.gsub(content.input_text or "", "^%s*(.-)%s*$", "%1")
  local renamed_look = self._renamed_look

  self._renamed_look = nil

  self:_set_input_text("name_input", "")

  if renamed_look then
    if name ~= "" then
      Actions.rename_look(renamed_look, name)
    end
  else
    Actions.save_look(name)
    self:_play_sound(UISoundEvents.apparel_equip)
  end
end

DriptideEditorView._draw_looks_page = function(self)
  local x, width = self._content_x, self._content_width
  local y = PANEL_TOP + 100

  self:_draw_panel_title(self._character_name, T("looks"))
  self:_draw_input("name_input", x, y, width - 226, T(self._renamed_look and "new_name" or "look_name"))

  if Kit.button("save_look", T(self._renamed_look and "look_rename" or "save_look"), x + width - 214, y - 1, 214, 42, { size = 18, color = COLORS.gold }) then
    self:_do(function()
      self:_stop_writing()
      self:_save_look()
    end)
  end

  y = y + 60

  local looks = Actions.get_looks()

  if #looks == 0 then
    Kit.text(T("no_looks"), x, y + 20, width, 60, 5, 19, { wrap = true, align = "center" })

    return
  end

  local row_height, gap = 84, 8
  local visible_rows = math.max(math.floor((self._content_bottom - y + gap) / (row_height + gap)), 1)
  local first_row = self:_scroll("looks", x, y, width, visible_rows * (row_height + gap) - gap, visible_rows, #looks)
  local row_width = width - 18

  for i = first_row + 1, math.min(first_row + visible_rows, #looks) do
    local look = looks[i]
    local row_y = y + (i - first_row - 1) * (row_height + gap)
    local is_renamed = self._renamed_look == look.id

    Kit.rect(x, row_y, row_width, row_height, 4, is_renamed and COLORS.background_selected or COLORS.background)
    Kit.frame(x, row_y, row_width, row_height, 5, is_renamed and COLORS.gold or COLORS.frame, 1)
    Kit.text(look.name, x + 14, row_y + 4, row_width - 28, 34, 6, 21, { color = COLORS.title_selected })

    local buttons =
    {
      { "wear", COLORS.gold },
      { "update" },
      { "rename" },
      { "delete" },
    }

    local button_x = x + 10
    local button_width = (row_width - 20 - 3 * 8) / 4

    for _, button in ipairs(buttons) do
      local action = button[1]
      local is_confirmed = action == "delete" and self._deleted_look == look.id
      local options = { size = 16, layer = 6, color = is_confirmed and COLORS.warning or button[2], tooltip = T("look_" .. action .. "_tooltip") }

      if Kit.button(action .. look.id, T(is_confirmed and "look_delete_confirm" or "look_" .. action), button_x, row_y + 42, button_width, 34, options) then
        self:_do(function()
          self._deleted_look = nil

          if action == "wear" then
            Actions.load_look(look.id)
          elseif action == "update" then
            Actions.overwrite_look(look.id)
          elseif action == "rename" then
            self._renamed_look = not is_renamed and look.id or nil

            self:_set_input_text("name_input", self._renamed_look and look.name or "")

            self._widgets_by_name.name_input.content.is_writing = self._renamed_look ~= nil
          elseif is_confirmed then
            self._renamed_look = nil

            Actions.delete_look(look.id)
          else
            self._deleted_look = look.id
          end
        end)
      end

      button_x = button_x + button_width + 8
    end
  end
end

-- An error in the editor can't crash the game: it's closed and the old one is used instead.
local function protect(method_name, ...)
  local method = DriptideEditorView[method_name]
  local default_values = { ... }

  local function check(self, success, ...)
    if success then
      return ...
    end

    self._has_failed = true

    mod.on_editor_failed()

    return unpack(default_values)
  end

  DriptideEditorView[method_name] = function(self, ...)
    if self._has_failed then
      return unpack(default_values)
    end

    return check(self, mod:pcall(method, self, ...))
  end
end

protect("_on_view_requirements_complete")
protect("on_enter")
protect("update", false, false)
protect("_draw_widgets")

return DriptideEditorView
