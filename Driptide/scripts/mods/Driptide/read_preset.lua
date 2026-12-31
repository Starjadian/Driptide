-- Read just the table literals written by mod:table_tostring. A preset is data,
-- even though older versions and this release both use a .lua filename.
local escapes = { a = "\a", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t",
  v = "\v", ["\\"] = "\\", ['"'] = '"', ["'"] = "'", ["\n"] = "\n" }

return function(text)
  local pos = 1
  local function peek()
    pos = text:find("%S", pos) or #text + 1
    return text:sub(pos, pos)
  end
  local function consume(c)
    if peek() ~= c then return false end
    pos = pos + 1
    return true
  end
  local function quoted()
    local parts = {}
    repeat
      local i = assert(text:find('["\\]', pos))
      parts[#parts + 1] = text:sub(pos, i - 1)
      pos = i + 1
      if text:sub(i, i) == '"' then return table.concat(parts) end
      local code = text:sub(pos, pos)
      if code:match("%d") then
        local digits = text:match("^%d%d?%d?", pos)
        parts[#parts + 1] = string.char(tonumber(digits))
        pos = pos + #digits
      elseif code == "\r" and text:sub(pos + 1, pos + 1) == "\n" then
        parts[#parts + 1] = "\n"
        pos = pos + 2
      else
        parts[#parts + 1] = assert(escapes[code])
        pos = pos + 1
      end
    until false
  end
  local function atom()
    if consume('"') then return quoted() end
    local word = assert(text:match("^[%w%.%+%-]+", pos))
    pos = pos + #word
    if word == "true" then return true end
    if word == "false" then return false end
    if word == "nil" then return nil end
    return assert(tonumber(word))
  end
  local function read_table(depth)
    assert(depth <= 32 and consume("{"))
    local data, index = {}, 1
    while not consume("}") do
      local key
      if consume("[") then
        key = atom()
        assert((type(key) == "string" or type(key) == "number") and consume("]") and consume("="))
      else
        key, index = index, index + 1
      end
      if peek() == "{" then
        data[key] = read_table(depth + 1)
      else
        data[key] = atom()
      end
      assert(consume(",") or peek() == "}")
    end
    return data
  end
  local result = read_table(1)
  assert(peek() == "")
  return result
end
