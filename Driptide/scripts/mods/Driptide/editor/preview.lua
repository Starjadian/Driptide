local mod = get_mod("Driptide")

local Breeds = require("scripts/settings/breed/breeds")
local ItemSlotSettings = require("scripts/settings/item/item_slot_settings")
local Items = require("scripts/utilities/items")
local MasterItems = require("scripts/backend/master_items")
local ProfileUtils = require("scripts/utilities/profile_utils")
local UIProfileSpawner = require("scripts/managers/ui/ui_profile_spawner")
local UIWorldSpawner = require("scripts/managers/ui/ui_world_spawner")
local WardrobeSettings = require("scripts/ui/views/inventory_cosmetics_view/inventory_cosmetics_view_settings")

-- The character shown in the middle of the editor. It's in the same room as the one of the cosmetics menu of the game,
-- which has a camera for each slot. The hooks of the mod customize it like the other characters of the menus.
local Preview = class("DriptidePreview")

local WORLD_NAME = "Driptide_editor_world"
local VIEWPORT_NAME = "Driptide_editor_viewport"

-- The room has to be painted before the controls of the editor, they are on the layer 20 like the ones of the other menus.
-- It's the value of the inventory of the game. The one of the cosmetics menu (35) would hide everything.
local WORLD_LAYER = 2

local COMPANION_SLOT = "slot_companion_gear_full"

-- The trinkets are small, the camera goes close to them. Meters: height of what can be seen, and how far they have to move before
-- the camera follows them (the character breathes).
local CLOSE_UP_HEIGHT, CLOSE_UP_TOLERANCE = 0.5, 0.04

-- node of the weapons, where the game attaches a trinket
local TRINKET_NODE = "ap_trinket"

-- What is going to be painted blinks between a bright and a dark color, one of them is always different from its own color.
-- The first color of each list that's in the files of the game is used.
local HIGHLIGHT_COLORS =
{
  { "content/textures/colors/debug_yellow_01", "content/textures/colors/1_colour_white_01" },
  { "content/textures/colors/1_colour_black_03", "content/textures/colors/1_colour_black_01" },
}
-- seconds: nothing happens when the cursor only goes over a button
local HIGHLIGHT_DELAY, HIGHLIGHT_STEP = 0.15, 0.3

-- Some body parts have to be made again to have the look of the new gear. It's done after the gear, the masks of the
-- previous one would be used otherwise.
local BODY_SLOTS =
{
  slot_gear_upperbody = { "slot_body_torso", "slot_body_arms" },
  slot_gear_lowerbody = { "slot_body_legs" },
}

-- texture that can be used now, nil while it's being loaded
local function get_highlight_texture(step)
  for _, texture in ipairs(HIGHLIGHT_COLORS[step]) do
    if mod:load_package(texture) then
      return mod:is_package_loaded(texture) and texture or nil
    end
  end
end

-- Something that isn't essential doesn't work: the editor can still be used, the first error of each kind is in the log.
-- Returns what the function returns, false if it failed.
local function try(self, message, func, ...)
  local success, result = pcall(func, self, ...)

  if success then
    return result
  end

  if not self._failures[message] then
    self._failures[message] = true

    mod:info("%s: %s", message, tostring(result))
  end

  return false
end

Preview.init = function(self, view, profile)
  self._view = view
  self._profile = profile
  self._events = {}
  self._slot_cameras = {}
  self._changed_slots = {}
  -- the ones that still have the colors of the highlight
  self._restored_slots = {}
  self._failures = {}
  self._shift = 0
  self._rotation = 0
  self._turning_time = 0
  self._zoom = 0
  self._focused_slot = nil

  local archetype = profile.archetype
  local body_size = Breeds[archetype.breed or "human"].body_size

  -- the level sends its units when it's spawned
  self:_register_event(string.format("event_register_%s_cosmetics_preview_default_camera", body_size), function(camera_unit)
    self._default_camera = camera_unit

    self._world_spawner:create_viewport(camera_unit, VIEWPORT_NAME, WardrobeSettings.viewport_type, WardrobeSettings.viewport_layer, WardrobeSettings.shading_environment)
  end)

  self:_register_event("event_register_cosmetics_preview_character_spawn_point", function(unit)
    self._spawn_point = unit
  end)

  for slot_name, slot in pairs(ItemSlotSettings) do
    if slot_name == COMPANION_SLOT then
      self:_register_event(string.format("event_register_%s_%s_cosmetics_preview_item_camera", archetype.name, slot_name), function(camera_unit)
        self._slot_cameras[slot_name] = camera_unit
      end)
    elseif slot.slot_type == "gear" then
      self:_register_event(string.format("event_register_%s_%s_cosmetics_preview_item_camera", body_size, slot_name), function(camera_unit)
        self._slot_cameras[slot_name] = camera_unit
      end)
    end
  end

  self._world_spawner = UIWorldSpawner:new(WORLD_NAME, WORLD_LAYER, WardrobeSettings.timer_name, view.view_name)

  self._world_spawner:spawn_level(WardrobeSettings.level_name)

  -- ready when they are needed
  for step = 1, #HIGHLIGHT_COLORS do
    get_highlight_texture(step)
  end
end

Preview._register_event = function(self, event_name, func)
  self[event_name] = function(_, ...)
    func(...)
  end

  self._events[event_name] = true

  Managers.event:register(self, event_name, event_name)
end

Preview.destroy = function(self)
  for event_name, _ in pairs(self._events) do
    Managers.event:unregister(self, event_name)
  end

  self._events = {}

  if self._profile_spawner then
    self._profile_spawner:destroy()

    self._profile_spawner = nil
  end

  if self._world_spawner then
    self._world_spawner:destroy()

    self._world_spawner = nil
  end
end

Preview.is_spawned = function(self)
  return self._profile_spawner ~= nil and self._profile_spawner:spawned()
end

Preview._spawn_character = function(self)
  if self._profile_spawner then
    self._profile_spawner:destroy()
  end

  local world_spawner = self._world_spawner
  local profile_spawner = UIProfileSpawner:new("DriptideEditor", world_spawner:world(), world_spawner:camera(), world_spawner:unit_spawner())

  self._profile_spawner = profile_spawner

  -- the character is turned by dragging anywhere around it, not only when the cursor is on it
  profile_spawner:disable_rotation_input(true)

  local profile = self._profile
  local archetype = profile.archetype
  local position = Unit.world_position(self._spawn_point, 1)
  local rotation = Unit.world_rotation(self._spawn_point, 1)
  local state_machine, animation_event = self:_get_animation()
  local _, companion_breed_name = ProfileUtils.has_companion(profile)
  local companion_breed = companion_breed_name and Breeds[companion_breed_name]

  local companion_data =
  {
    ignore = false,
    position = position,
    rotation = rotation,
    state_machine = companion_breed and companion_breed.inventory_state_machine,
    animation_event = companion_breed and "idle_cosmetics",
  }

  profile_spawner:spawn_profile(profile, position, rotation, nil, state_machine, animation_event, nil, nil, nil, nil, nil, nil, companion_data)

  -- only one of them is shown at the same time
  self._is_companion_shown = self._focused_slot == COMPANION_SLOT

  if archetype.companion_breed then
    if self._is_companion_shown then
      profile_spawner:toggle_character(false)
    else
      profile_spawner:toggle_companion(false)
    end
  end

  profile_spawner:set_character_rotation(self._rotation, true)
  self:_update_wielded_slot()
end

-- the weapons are shown in the hands of the character
Preview._get_animation = function(self)
  local archetype = self._profile.archetype
  local slot_name = self._focused_slot

  if mod:is_weapon_slot(slot_name) then
    local item = self._profile.loadout[slot_name]

    return archetype.inventory_state_machine, item and item.inventory_animation_event or "inventory_idle_default"
  end

  return archetype.character_appearance_state_machine, "character_cosmetics_idle"
end

Preview._update_wielded_slot = function(self)
  local slot_name = self._focused_slot

  self._profile_spawner:wield_slot(mod:is_weapon_slot(slot_name) and self._profile.loadout[slot_name] and slot_name or "slot_unarmed")
end

-- the weapons and the whole character are shown from the default camera, it's still possible to get closer
Preview._get_default_zoom = function(self)
  return (self._is_close_up or self._slot_cameras[self._focused_slot]) and 1 or 0
end

-- slot_name: nil to see the whole character
Preview.focus_slot = function(self, slot_name)
  local was_weapon = mod:is_weapon_slot(self._focused_slot)

  if self._focused_slot == slot_name then
    return
  end

  self._focused_slot = slot_name
  self._zoom = self:_get_default_zoom()
  -- the backpacks can only be seen from behind
  self._rotation = slot_name == "slot_gear_extra_cosmetic" and math.pi or 0

  if self._profile_spawner then
    if (slot_name == COMPANION_SLOT) ~= self._is_companion_shown then
      self:_spawn_character()
    elseif was_weapon or mod:is_weapon_slot(slot_name) then
      local state_machine, animation_event = self:_get_animation()

      self:_update_wielded_slot()
      self._profile_spawner:assign_state_machine(state_machine, animation_event)
    end

    self._profile_spawner:set_character_rotation(self._rotation)
  end

  self:_update_camera(0.4)
end

-- Where a trinket hangs from the weapon that is shown, or where it would. nil while the weapon isn't there yet.
local function get_trinket_position(self)
  local spawn_data = self._profile_spawner and self._profile_spawner._character_spawn_data
  local slot = spawn_data and mod:is_weapon_slot(self._focused_slot) and spawn_data.slots[self._focused_slot]

  if not (slot and slot.equipped and Unit.alive(slot.unit_3p)) then
    return nil
  end

  local position, empty_position, node_position = nil, nil, nil

  for unit, item_name in pairs(slot.item_name_by_unit_3p or {}) do
    local item = Unit.alive(unit) and MasterItems.get_item(item_name)

    if item and item.item_type == "WEAPON_TRINKET" then
      if Items.is_real_trinket(item_name) then
        position = Unit.world_position(unit, 1)
      elseif string.find(item_name, "empty_trinket", 1, true) then
        empty_position = Unit.world_position(unit, 1)
      end
    elseif item and Unit.has_node(unit, TRINKET_NODE) then
      node_position = Unit.world_position(unit, Unit.node(unit, TRINKET_NODE))
    end
  end

  -- the trinkets are under the place they hang from
  return (position or empty_position or node_position or Unit.world_position(slot.unit_3p, 1)) - Vector3(0, 0, 0.04)
end

-- Moves the camera sideways, the character is then in the middle of the free space and not behind the panel.
-- Returns the movement from the start position of the camera.
local function get_shifted_offset(self, camera_unit, zoom)
  local world_spawner = self._world_spawner
  -- where the camera is going to be
  local start_position = Vector3.from_array(world_spawner:boxed_camera_start_position())
  local start_rotation = world_spawner:boxed_camera_start_rotation():unbox()
  local offset = (Unit.world_position(camera_unit, 1) - start_position) * zoom
  local rotation = Quaternion.lerp(start_rotation, Unit.world_rotation(camera_unit, 1), zoom)
  local right = Vector3.normalize(Vector3.flat(Quaternion.right(rotation)))
  local forward = Vector3.normalize(Vector3.flat(Quaternion.forward(rotation)))
  local start_fov = math.rad(world_spawner._start_camera_fov)
  local camera = Unit.camera(camera_unit, "camera")
  local fov = start_fov + ((camera and Camera.vertical_fov(camera) or start_fov) - start_fov) * zoom
  -- what it's going to see
  local to_character = Unit.world_position(self._spawn_point, 1) - (start_position + offset)
  local visible_width = 2 * Vector3.dot(to_character, forward) * math.tan(fov / 2) * RESOLUTION_LOOKUP.width / RESOLUTION_LOOKUP.height

  return offset + right * (Vector3.dot(to_character, right) + visible_width * self._shift)
end

local function shift_camera(self, camera_unit, time)
  local offset = get_shifted_offset(self, camera_unit, self._zoom)

  self._world_spawner:set_target_camera_offset(offset.x, offset.y, offset.z, time, math.easeCubic)
end

-- The same direction as the one of the default camera, but right in front of the trinket. Returns true if there's something to see.
local function move_to_trinket(self, camera_unit, time, ease)
  local position = get_trinket_position(self)

  self._followed_position = position and Vector3Box(position)

  if not position then
    return false
  end

  local world_spawner = self._world_spawner
  local zoom = self._zoom
  local start_position = Vector3.from_array(world_spawner:boxed_camera_start_position())
  local start_rotation = world_spawner:boxed_camera_start_rotation():unbox()
  local start_offset = get_shifted_offset(self, camera_unit, 0)
  local forward = Vector3.normalize(position - start_position)
  local rotation = Quaternion.look(forward, Vector3.up())

  -- the same rotation has two values, the camera would turn the long way with the other one
  if Quaternion.dot(start_rotation, rotation) < 0 then
    local x, y, z, w = Quaternion.to_elements(rotation)

    rotation = Quaternion.from_elements(-x, -y, -z, -w)
  end

  local distance = CLOSE_UP_HEIGHT / 2 / math.tan(math.rad(world_spawner._start_camera_fov) / 2)
  local visible_width = CLOSE_UP_HEIGHT * RESOLUTION_LOOKUP.width / RESOLUTION_LOOKUP.height
  local close_offset = position - forward * distance + Quaternion.right(rotation) * (visible_width * self._shift) - start_position
  local offset = start_offset + (close_offset - start_offset) * zoom

  world_spawner:set_target_camera_offset(offset.x, offset.y, offset.z, time, ease)
  world_spawner:set_target_camera_rotation(Quaternion.lerp(start_rotation, rotation, zoom), time, ease)
  world_spawner:reset_target_camera_fov(time, ease)

  return true
end

-- fraction of the width of the screen
Preview.set_shift = function(self, shift)
  if math.abs(shift - self._shift) > 0.001 then
    self._shift = shift

    self:_update_camera(0)
  end
end

-- is_following: the target moves all the time
Preview._update_camera = function(self, time, is_following)
  if self._default_camera and self._spawn_point and self._slot_cameras.slot_gear_upperbody then
    -- never the default one: it's the camera that moves
    local camera_unit = self._slot_cameras[self._focused_slot] or self._slot_cameras.slot_gear_upperbody

    local ease = not is_following and math.easeCubic or nil

    if not (self._is_close_up and try(self, "The camera can't show the trinket", move_to_trinket, camera_unit, time, ease)) then
      self._world_spawner:interpolate_to_camera(camera_unit, self._zoom, time, math.easeCubic)

      try(self, "The camera can't be moved", shift_camera, camera_unit, time)
    end
  end
end

-- is_close_up: true to see what hangs from the weapon
Preview.set_close_up = function(self, is_close_up)
  if is_close_up ~= (self._is_close_up or false) then
    self._is_close_up = is_close_up
    self._zoom = self:_get_default_zoom()

    self:_update_camera(0.4)
  end
end

-- the weapon can be replaced, and it moves with the character
local function follow_trinket(self, dt)
  local position = get_trinket_position(self)
  local followed_position = self._followed_position

  self._turning_time = math.max(self._turning_time - dt, 0)

  if position and (self._turning_time > 0 or not followed_position or Vector3.length(position - followed_position:unbox()) > CLOSE_UP_TOLERANCE) then
    self:_update_camera(0.12, true)
  end
end

Preview.zoom = function(self, amount)
  local zoom = math.clamp(self._zoom + amount, 0, 1)

  if zoom ~= self._zoom then
    self._zoom = zoom

    self:_update_camera(0.15)
  end
end

Preview.rotate = function(self, amount)
  self._rotation = self._rotation + amount
  self._turning_time = 0.5

  if self._profile_spawner then
    self._profile_spawner:set_character_rotation(self._rotation)
  end
end

-- slots: list of the slots that have a new look
Preview.refresh = function(self, slots)
  for _, slot_name in ipairs(slots) do
    self._changed_slots[slot_name] = true
  end
end

Preview._update_changed_slots = function(self)
  local profile_spawner = self._profile_spawner
  local spawn_data = profile_spawner and profile_spawner._character_spawn_data

  if not (next(self._changed_slots) or next(self._restored_slots)) or not spawn_data or profile_spawner:loading() then
    return
  end

  -- The game can use the oldest look if a slot changes again while its items are being loaded. The latest look is used
  -- when it's done.
  if next(profile_spawner._single_item_profile_loader._slots_loading_data) then
    return
  end

  local loadout = spawn_data.profile.loadout
  local changed_items = {}
  local next_slots = {}

  for slot_name, _ in pairs(self._changed_slots) do
    local is_shown = (slot_name == COMPANION_SLOT) == self._is_companion_shown

    if is_shown and loadout[slot_name] then
      changed_items[slot_name] = loadout[slot_name]

      for _, body_slot_name in ipairs(BODY_SLOTS[slot_name] or {}) do
        next_slots[body_slot_name] = true
      end
    end
  end

  -- their look didn't change, the body can stay the same
  for slot_name, _ in pairs(self._restored_slots) do
    if not self._is_companion_shown then
      changed_items[slot_name] = loadout[slot_name]
    end
  end

  self._changed_slots = next_slots
  self._restored_slots = {}

  if next(changed_items) then
    profile_spawner:_change_slot_items(changed_items, loadout, ProfileUtils.generate_visual_loadout(loadout), spawn_data.equipped_items)
  end
end

-- Shows what is going to be painted. highlight: nil when there's nothing to show, or a table with
-- id, slot_name, item_names (name -> true), texture_slots (list)
Preview.set_highlight = function(self, highlight)
  local previous = self._highlight

  if (highlight and highlight.id) == (previous and previous.id) then
    return
  end

  -- the units don't know which colors they had, they are made again
  if previous and previous.step then
    self._restored_slots[previous.slot_name] = true
  end

  self._highlight = highlight
end

local function update_highlight(self, dt)
  local highlight = self._highlight

  if not highlight then
    return
  end

  highlight.time = (highlight.time or 0) + dt

  -- the units with the latest look have to be there first
  if highlight.time < HIGHLIGHT_DELAY or next(self._changed_slots) or next(self._restored_slots) or not self:is_spawned() then
    return
  end

  local step = math.floor((highlight.time - HIGHLIGHT_DELAY) / HIGHLIGHT_STEP) % #HIGHLIGHT_COLORS + 1
  local texture = step ~= highlight.step and get_highlight_texture(step)

  if not texture then
    return
  end

  local slots = self._profile_spawner._character_spawn_data.slots
  local slot = slots[highlight.slot_name]

  -- head gear is a face attachment for most of the classes
  if highlight.slot_name == "slot_gear_head" and not (slot and slot.equipped) then
    slot = slots.slot_body_face
  end

  highlight.step = step

  for unit, item_name in pairs(slot and slot.item_name_by_unit_3p or {}) do
    if highlight.item_names[item_name] and Unit.alive(unit) then
      for _, texture_slot in ipairs(highlight.texture_slots) do
        Unit.set_texture_for_materials(unit, texture_slot, texture, false)
      end
    end
  end
end

Preview.update = function(self, dt, t, input_service)
  -- the level can need a few frames to send its units
  if not self._profile_spawner and self._spawn_point and self._default_camera then
    self._zoom = self:_get_default_zoom()

    self:_spawn_character()
    self:_update_camera(0)
  end

  if self._profile_spawner then
    self:_update_changed_slots()
    self._profile_spawner:update(dt, t, input_service)

    try(self, "The painted parts can't be shown", update_highlight, dt)

    if self._is_close_up then
      try(self, "The trinket can't be followed", follow_trinket, dt)
    end
  end

  self._world_spawner:update(dt, t)
end

mod.editor_preview_class = Preview

return Preview
