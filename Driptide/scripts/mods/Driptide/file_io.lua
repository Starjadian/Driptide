local mod = get_mod("Driptide")
local dmf = get_mod("DMF")

local _io = dmf:persistent_table("_io")
_io.initialized = _io.initialized or false
if not _io.initialized then
  _io = dmf.deepcopy(Mods.lua.io)
end

local _os = dmf:persistent_table("_os")
_os.initialized = _os.initialized or false
if not _os.initialized then
  _os = dmf.deepcopy(Mods.lua.os)
end

-- The directory is passed as one quoted argument to the Windows mkdir command.
mod.valid_directory = function(path)
  return type(path) == "string" and not path:find('["%%!%c]')
end

mod.setup_output_folder = function()
  local settings_folder = mod:get("output_folder")

  if mod.valid_directory(settings_folder) and settings_folder ~= "" then
    mod:persistent_table("data").directory = settings_folder
  else
    mod:persistent_table("data").directory = _os.getenv('APPDATA').."/Fatshark/Darktide/Driptide/"
  end

  mod:create_output_directory()
end

mod.create_output_directory = function()
  if not mod.valid_directory(mod:persistent_table("data").directory) then
    mod:echo("Driptide could not create the preset directory. Check the folder name.")
    return
  end
  _os.execute("mkdir " .. "\"" .. mod:persistent_table("data").directory .. "\" 2>nul")
end

mod.append_to_file = function(line, filename)
  if not line or not filename then
    return
  end

  local file = assert(_io.open(mod:persistent_table("data").directory .. filename .. ".txt", "a"))

  file:write(line.."\n")
  file:close()
end

mod.dump_table_keys_to_file = function(table, filename, append)
  if not table or not filename then
    return
  end

  local mode = "w+"

  if append then
    mode = "a"
  end

  local file = assert(_io.open(mod:persistent_table("data").directory .. filename .. ".txt", mode))

  for key,_  in pairs(table) do
    file:write(key.."\n")
  end

  file:close()
end

mod.dump_table_values_to_file = function(table, filename, append)
  if not table or not filename then
    return
  end

  local mode = "w+"

  if append then
    mode = "a"
  end

  local file = assert(_io.open(mod:persistent_table("data").directory .. filename .. ".txt", mode))

  for k,v  in pairs(table) do
    file:write(v.."\n")
  end

  file:close()
end

mod.dump_table_to_file = function(self, t, depth, filename, append)
  if not table or not filename then
    return
  end

  local mode = "w+"

  if append then
    mode = "a"
  end

  local file = assert(_io.open(mod:persistent_table("data").directory .. filename .. ".lua", mode))

  file:write(mod:table_tostring(t, depth).."\n")

  file:close()
end

local function is_filename(name)
  return type(name) == "string" and name:match("^[%w_%-%.]+$") and not name:find("..", 1, true)
end

mod.file_exist = function(file)
  if not is_filename(file) then return false end
  local f = _io.open(mod:persistent_table("data").directory..file, "r")

  if f then
    _io.close(f)
    return true
  end

  return false
end

mod.read_all_lines = function(file)
  return _io.lines(mod:persistent_table("data").directory..file)
end


mod.save_table_to_file = function(data, filename)
  if not is_filename(filename) then return "Invalid preset filename" end
  local file,err =_io.open(mod:persistent_table("data").directory..filename..".lua", "wb")

  if err then
    mod:echo("Failed to save file: '"..filename.."' error: "..err)
    return err
  end

  file:write(mod:table_tostring(data, 10))
  file:close()
end

local read_preset = mod:io_dofile("Driptide/scripts/mods/Driptide/read_preset")

mod.load_lua_file = function(filename)
  if not is_filename(filename) then return end
  local f = _io.open(mod:persistent_table("data").directory..filename..".lua", "rb")
  if not f then return end
  local content = f:read("*a")
  f:close()
  local ok, data = pcall(read_preset, content)
  if ok and type(data) == "table" then
    return data
  end
  mod:echo("Driptide could not read preset file '"..filename.."'.")
end
