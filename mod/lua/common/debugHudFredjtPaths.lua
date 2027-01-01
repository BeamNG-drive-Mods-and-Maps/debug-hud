-- Reads any live value by a text path, in the vehicle's Lua and in the game's. Reading only: nothing here writes to, or calls, what it finds.
-- A path is a list of steps divided by "/": a text key as it is, "#3" for the number key 3, "^name" for a local variable a function holds on to.
local P = {}
local type, rawget, getmetatable, tostring, tonumber = type, rawget, getmetatable, tostring, tonumber
local getupvalue, getinfo = debug.getupvalue, debug.getinfo

local function escByte(c) return string.format("%%%02X", c:byte()) end
function P.key2tok(k)
  if type(k) == "number" then return "#" .. tostring(k) end
  if type(k) == "boolean" then return "#" .. tostring(k) end
  local s = tostring(k):gsub("[%%/]", escByte)
  if s:find("^[#^*]") then s = escByte(s:sub(1, 1)) .. s:sub(2) end
  return s
end
function P.tok2key(t)
  local c = t:sub(1, 1)
  if c == "#" then
    local r = t:sub(2)
    if r == "true" then return true elseif r == "false" then return false end
    return tonumber(r)
  end
  if c == "^" then return t:sub(2), true end
  return (t:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

local compiled = setmetatable({}, {__mode = "v"})
function P.compile(path)
  local c = compiled[path]
  if c then return c end
  c = {keys = {}, up = {}, n = 0}
  for t in path:gmatch("[^/]+") do
    local k, up = P.tok2key(t)
    c.n = c.n + 1
    c.keys[c.n] = k
    c.up[c.n] = up or false
  end
  compiled[path] = c
  return c
end

local upIndex = setmetatable({}, {__mode = "k"}) -- function -> name -> number of the local, so that it is searched for once
local function upvalue(f, name)
  local m = upIndex[f]
  if not m then
    m = {}
    upIndex[f] = m
    local i = getinfo(f, "S")
    if i and i.what ~= "C" then
      for n = 1, 250 do
        local nm = getupvalue(f, n)
        if not nm then break end
        if m[nm] == nil then m[nm] = n end
      end
    end
  end
  local i = m[name]
  if not i then return nil end
  local _, val = getupvalue(f, i)
  return val
end

local function field(o, k) return o[k] end
local vecKeys = {x = true, y = true, z = true, w = true}

function P.step(cur, k, up)
  local t = type(cur)
  if up then
    if t == "function" then return upvalue(cur, k) end
    return nil
  end
  if k == nil then return nil end
  if t == "table" then
    local g = rawget(cur, "__get")
    if g then return g(k) end
    local r = rawget(cur, k)
    if r == nil then
      local mt = getmetatable(cur)
      local ix = type(mt) == "table" and rawget(mt, "__index")
      if type(ix) == "table" then r = rawget(ix, k) end
    end
    return r
  end
  if (t == "cdata" or t == "userdata") and vecKeys[k] then
    local ok, r = pcall(field, cur, k)
    if ok and type(r) == "number" then return r end
  end
  return nil
end

function P.resolve(root, c)
  local cur = root
  for i = 1, c.n do
    cur = P.step(cur, c.keys[i], c.up[i])
    if cur == nil then return nil end
  end
  return cur
end

local function num(v) return v == v and v ~= math.huge and v ~= -math.huge end
P.finite = num

-- what may be shown for a value: numbers, yes/no and text as they are, everything else as a short description
function P.leaf(v)
  local t = type(v)
  if t == "number" then if num(v) then return v end return nil end
  if t == "boolean" then return v end
  if t == "string" then return #v > 1500 and v:sub(1, 1500) .. "..." or v end
  return nil
end

local function count(t)
  if rawget(t, "__get") then return nil end
  local n = 0
  for _ in next, t do
    n = n + 1
    if n >= 9999 then break end
  end
  return n
end

local function isVec(v)
  local ok, x = pcall(field, v, "x")
  return ok and type(x) == "number"
end

-- kind: n number, b yes/no, s text, t table (can be opened), f function (can be opened when it holds locals), o other
function P.describe(v)
  local t = type(v)
  if t == "number" then return "n", num(v) and v or nil end
  if t == "boolean" then return "b", v end
  if t == "string" then return "s", #v > 160 and v:sub(1, 160) .. "..." or v end
  if t == "table" then return "t", count(v) end
  if t == "function" then
    local i = getinfo(v, "Su")
    return "f", (i and i.what ~= "C") and i.nups or 0
  end
  if (t == "cdata" or t == "userdata") and isVec(v) then return "t", 3 end
  return "o", t
end

local function tokLess(a, b)
  if a.num and b.num then return a.num < b.num end
  if a.num or b.num then return a.num ~= nil end
  local x, y = a.tok:lower(), b.tok:lower()
  if x == y then return a.tok < b.tok end
  return x < y
end

-- calls fn(token, value, numberKey) for everything directly inside
function P.each(cur, fn)
  local t = type(cur)
  if t == "table" then
    local l = rawget(cur, "__list")
    if l then
      for _, k in ipairs(l()) do fn(P.key2tok(k), P.step(cur, k), type(k) == "number" and k or nil) end
      return
    end
    for k, v in next, cur do
      local tk = type(k)
      if tk == "string" or tk == "number" or tk == "boolean" then fn(P.key2tok(k), v, tk == "number" and k or nil) end
    end
  elseif t == "function" then
    local i = getinfo(cur, "S")
    if i and i.what ~= "C" then
      for n = 1, 250 do
        local nm, v = getupvalue(cur, n)
        if not nm then break end
        if nm ~= "" then fn("^" .. nm, v) end
      end
    end
  elseif t == "cdata" or t == "userdata" then
    for _, k in ipairs({"x", "y", "z", "w"}) do
      local v = P.step(cur, k)
      if v ~= nil then fn(k, v) end
    end
  end
end

function P.children(cur, filter, limit)
  local out = {}
  filter = filter and filter ~= "" and filter:lower() or nil
  P.each(cur, function(tok, v, nk)
    if filter and not tok:lower():find(filter, 1, true) then return end
    out[#out + 1] = {tok = tok, num = nk, v = v}
  end)
  table.sort(out, tokLess)
  local total = #out
  for i = total, limit + 1, -1 do out[i] = nil end
  for i = 1, #out do
    local e = out[i]
    e.k, e.d = P.describe(e.v)
    e.v, e.num = nil, nil
  end
  return out, total
end

-- A search that does a little at a time: call s:run(steps) until it returns true. Results are appended to s.found.
function P.search(starts, text, maxFound, maxDepth)
  local words = {}
  for w in text:lower():gmatch("%S+") do words[#words + 1] = w end
  local q, head, tail, seen = {}, 1, 0, {}
  for _, s in ipairs(starts) do tail = tail + 1 q[tail] = {s[1], s[2], 0} end
  local S = {found = {}, looked = 0}
  function S:run(steps)
    while steps > 0 do
      local it = q[head]
      if not it then return true end
      q[head] = nil
      head = head + 1
      local cur, path, depth = it[1], it[2], it[3]
      P.each(cur, function(tok, v)
        steps = steps - 1
        self.looked = self.looked + 1
        if #self.found >= maxFound then return end
        local p = path .. "/" .. tok
        local k, d = P.describe(v)
        if k == "n" or k == "b" or k == "s" then
          local low, hit = p:lower(), true
          for i = 1, #words do
            if not low:find(words[i], 1, true) then hit = false break end
          end
          if hit then self.found[#self.found + 1] = {path = p, k = k, d = d} end
        elseif (k == "t" or (k == "f" and d and d > 0)) and depth < maxDepth and not seen[v] then
          seen[v] = true
          tail = tail + 1
          q[tail] = {v, p, depth + 1}
        end
      end)
      if #self.found >= maxFound then self.full = true return true end
      if self.looked > 400000 then self.full = true return true end
    end
    return false
  end
  return S
end

-- packs plain values, in order, as Lua source
local fmt = string.format
function P.pack(v)
  local t = type(v)
  if t == "number" then
    if not num(v) then return "nil" end
    return fmt("%.7g", v)
  end
  if t == "boolean" then return v and "true" or "false" end
  if t == "string" then return fmt("%q", v):gsub("\\\n", "\\n"):gsub("[%z\r]", " ") .. "" end
  return "nil"
end

return P
