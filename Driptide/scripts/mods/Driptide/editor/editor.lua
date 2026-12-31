local mod = get_mod("Driptide")

-- Opens and closes the editor. The old one (drip_editor.lua) is still there: it can be chosen in the options of the mod
-- and it's used if something goes wrong with this one.
local VIEW_NAME = "Driptide_editor"
local FOLDER = "Driptide/scripts/mods/Driptide/editor/"
local VIEW_PATH = FOLDER .. "editor_view"

mod:io_dofile(FOLDER .. "kit")
mod:io_dofile(FOLDER .. "catalog")
mod:io_dofile(FOLDER .. "pieces")
mod:io_dofile(FOLDER .. "fit")
mod:io_dofile(FOLDER .. "actions")
mod:io_dofile(FOLDER .. "preview")

mod:add_require_path(VIEW_PATH)

mod:register_view({
  view_name = VIEW_NAME,
  view_settings =
  {
    init_view_function = function()
      return true
    end,
    class = "DriptideEditorView",
    path = VIEW_PATH,
    display_name = "mod_name",
    -- the room of the cosmetics menu of the game, with everything it needs
    package =
    {
      "packages/ui/views/inventory_cosmetics_view/inventory_cosmetics_view",
      "packages/ui/views/inventory_view/inventory_view",
    },
    levels =
    {
      "content/levels/ui/cosmetics_preview/cosmetics_preview",
    },
    disable_game_world = true,
    state_bound = true,
    use_transition_ui = true,
    load_always = false,
    load_in_hub = false,
    enter_sound_events =
    {
      "wwise/events/ui/play_ui_enter_short",
    },
    exit_sound_events =
    {
      "wwise/events/ui/play_ui_back_short",
    },
    wwise_states =
    {
      options = "ingame_menu",
    },
  },
  view_transitions = {},
  view_options =
  {
    close_all = false,
    close_previous = false,
  },
})

-- seconds
local GEAR_COOLDOWN = 60

local has_failed = false
local open_old_editor = false
local fetched_gear_time = 0

local function is_open()
  return Managers.ui ~= nil and Managers.ui:view_active(VIEW_NAME)
end

-- the error is already in the log
mod.on_editor_failed = function()
  has_failed = true
  open_old_editor = true

  mod:error("The editor had a problem, the old one will be used until the game is restarted. The details are in the log.")
end

-- called every frame
mod.update_editor = function(self)
  if not open_old_editor then
    return
  end

  if is_open() then
    if not Managers.ui:is_view_closing(VIEW_NAME) then
      Managers.ui:close_view(VIEW_NAME, true)
    end
  else
    open_old_editor = false

    mod:toggle_old_editor()
  end
end

-- nil if the editor can be opened
local function get_problem()
  local profile = mod:get_current_profile()

  if not (Managers.ui and profile and profile.loadout) then
    return "editor_no_character"
  elseif not mod.editor_catalog.update() then
    return "editor_loading_items"
  elseif Managers.ui:has_active_view() then
    return "editor_close_menu"
  end
end

local function open()
  local problem = get_problem()

  if problem then
    mod:echo(mod:localize(problem))

    return
  end

  mod.editor_actions.clear_history()

  local t = Managers.time:time("main")

  -- the player can have new gear since the last time
  if not mod.is_fetching_attachments and (not mod.attachment_per_slot_per_breed or t - fetched_gear_time > GEAR_COOLDOWN) then
    fetched_gear_time = t

    mod:fetch_avaiable_attachment_per_slot_per_breed()
  end

  -- an error while the file is read would crash the game when the view is opened
  local is_loaded = mod:pcall(require, VIEW_PATH)

  if is_loaded then
    Managers.ui:open_view(VIEW_NAME, nil, nil, nil, nil, {})
  else
    mod.on_editor_failed()
  end
end

mod.toggle_ui = function()
  if is_open() then
    local view = Managers.ui:view_instance(VIEW_NAME)

    -- the key can also be a letter
    if not Managers.ui:is_view_closing(VIEW_NAME) and not (view and view.is_writing and view:is_writing()) then
      Managers.ui:close_view(VIEW_NAME)
    end
  elseif has_failed or mod:get("use_old_editor") or mod:is_old_editor_open() then
    mod:toggle_old_editor()
  else
    open()
  end
end
