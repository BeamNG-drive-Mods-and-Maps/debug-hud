-- Live values and their history. A value is read only while something on screen asks for it.
local D = {}
local P = require("debugHudFredjtPaths")
local C = require("ge/debugHudFredjt/catalog")
local floor, max, min = math.floor, math.max, math.min

D.now = 0          -- seconds of game time; stands still while paused, and so do the graphs
D.chan = {}        -- id -> value with history
D.meta = {corner = {}, wheels = {}, powertrain = {}, tanks = {}, controllers = {}, curve = {}}
D.metaN = 0
D.rate = 0         -- seconds between readings, 0 = every frame
D.messages = {}
local tick, gen = 0, 0
local vehId, active, activeG, lastRx, lastAsk, lastPoke, needSend = nil, {}, {}, 0, 0, 0, true
local clock = 0

local RAW, FINE, STEP = 2048, 6000, 0.1 -- readings kept as they are; then lowest and highest of each tenth of a second for ten minutes

local function new(id)
  return {id = id, v = nil, n = 0, t = {}, r = {}, lo = {}, hi = {}, b0 = nil, used = tick}
end
function D.use(id)
  local c = D.chan[id]
  if not c then c = new(id) D.chan[id] = c needSend = true end
  if not c.on then needSend = true end
  c.used = tick
  return c
end

local function push(c, v)
  c.v = v
  c.at = D.now
  if v == true then v = 1 elseif v == false then v = 0 end
  if type(v) ~= "number" then return end
  local n, now = c.n, D.now
  if n > 0 and c.t[(n - 1) % RAW] == now then n = n - 1 end
  c.t[n % RAW], c.r[n % RAW] = now, v
  c.n = n + 1
  if not c.min or v < c.min then c.min = v end
  if not c.max or v > c.max then c.max = v end
  local b = floor(now / STEP)
  local i = b % FINE
  if c.b1 == b then
    if v < c.lo[i] then c.lo[i] = v end
    if v > c.hi[i] then c.hi[i] = v end
  else
    if not c.b0 then c.b0 = b end
    if c.b1 then for k = max(c.b1 + 1, b - FINE + 1), b - 1 do c.lo[k % FINE], c.hi[k % FINE] = false, false end end
    c.b1 = b
    c.lo[i], c.hi[i] = v, v
    if b - c.b0 >= FINE then c.b0 = b - FINE + 1 end
  end
end

function D.clearHistory()
  for _, c in pairs(D.chan) do
    c.n, c.b0, c.b1, c.min, c.max = 0, nil, nil, nil, nil
  end
end
function D.resetPeaks() for _, c in pairs(D.chan) do c.min, c.max = nil, nil end end

-- lowest and highest value in each of n columns of the last "range" seconds. Returns the first column that has anything.
function D.columns(c, range, n, lo, hi)
  for i = 1, n do lo[i], hi[i] = false, false end
  local t1 = D.now
  local w = range / n
  -- columns stand still on the time axis, so that the curve doesn't flicker as it moves
  local c1 = floor(t1 / w)
  local c0 = c1 - n
  local oldestRaw = c.n > 0 and c.t[max(0, c.n - RAW) % RAW] or nil
  if oldestRaw and (oldestRaw <= t1 - range or c.n <= RAW) then
    for k = c.n - 1, max(0, c.n - RAW), -1 do
      local i = floor(c.t[k % RAW] / w) - c0
      if i < 1 then
        if i < 0 then break end
      elseif i <= n then
        local v = c.r[k % RAW]
        local l = lo[i]
        if not l then lo[i], hi[i] = v, v else
          if v < l then lo[i] = v end
          if v > hi[i] then hi[i] = v end
        end
      end
    end
  elseif c.b1 then
    for b = max(c.b0, floor((t1 - range) / STEP)), c.b1 do
      local l = c.lo[b % FINE]
      if l then
        local i = floor((b + 0.5) * STEP / w) - c0
        if i >= 1 and i <= n then
          local h = c.hi[b % FINE]
          if not lo[i] then lo[i], hi[i] = l, h else
            if l < lo[i] then lo[i] = l end
            if h > hi[i] then hi[i] = h end
          end
        end
      end
    end
  end
  -- fill short gaps between readings with a straight line
  local gap = max(2, math.ceil(0.5 / w))
  local last
  for i = 1, n do
    if lo[i] then
      if last and i - last > 1 and i - last <= gap then
        local a, b = (lo[last] + hi[last]) / 2, (lo[i] + hi[i]) / 2
        for k = last + 1, i - 1 do
          local v = a + (b - a) * (k - last) / (i - last)
          lo[k], hi[k] = v, v
        end
      end
      last = i
    end
  end
  return last ~= nil
end
function D.at(c, t)
  -- the reading nearest to a time
  for k = c.n - 1, max(0, c.n - RAW), -1 do
    if c.t[k % RAW] <= t then return c.r[k % RAW] end
  end
  if c.b1 then
    local b = floor(t / STEP)
    if c.b0 and b >= c.b0 and b <= c.b1 and c.lo[b % FINE] then return (c.lo[b % FINE] + c.hi[b % FINE]) / 2 end
  end
end

-- "v:corner/*/load" -> one id for each wheel
local expanded, expandedN = {}, -1
function D.expand(id)
  if not id:find("*", 1, true) then return nil end
  if expandedN ~= D.metaN then expanded, expandedN = {}, D.metaN end
  local e = expanded[id]
  if e then return e end
  e = {}
  local root = id:match("^v:([^/]+)/%*")
  for _, n in ipairs(root and D.meta[root] or {}) do e[#e + 1] = (id:gsub("%*", function() return n end)) end
  expanded[id] = e
  return e
end

---------------------------------------------------------------- the game's own values
local function console(n) local x = tonumber(VariableRegistry.get("$" .. n, -1)) return x ~= -1 and x or nil end
local game, gameOrder = {}, {}
local function G(name, fn) game[name] = fn gameOrder[#gameOrder + 1] = name end
G("fps", function() return console("fps::instantaneous") end)
G("fpsAverage", function() return console("fps::avg") end)
G("frameMs", function() local f = console("fps::instantaneous") return f and f > 0 and 1000 / f or nil end)
G("cpuMs", function() return console("fps::cpuTime") end)
G("gpuMs", function() local t = console("fps::gpuTime") return t and t >= 0 and t or nil end)
G("hudMs", function() return D.hudMs end)
G("simSpeed", function() return simTimeAuthority.get() end)
G("paused", function() return simTimeAuthority.getPause() end)
G("level", function() return (getMissionFilename():match("levels/([^/]+)")) end)
G("vehicle", function() local v0 = getPlayerVehicle(0) return v0 and v0:getJBeamFilename() end)
G("vehicles", function() return be:getObjectCount() end)
G("luaMemory", function() return collectgarbage("count") end)
G("camera", function() return core_camera and core_camera.getActiveCamName(0) end)
G("fov", function() return core_camera and core_camera.getFovDeg() end)
G("timeOfDay", function() local t = core_environment.getTimeOfDay() return t and t.time end)
G("temperature", function() local t = core_environment.getTemperatureK() return t and t - 273.15 end)
G("wind", function() return core_environment.getWindSpeed() end)
G("gravity", function() return core_environment.getGravity() end)
G("fog", function() return core_environment.getFogDensity() end)
local gameGroup = {
  __get = function(k) local f = game[k] if f then local ok, r = pcall(f) return ok and r or nil end end,
  __list = function() return gameOrder end
}
local copy, copyAt
local late = {
  environment = function() return core_environment and core_environment.getState and core_environment.getState() end,
  vehicles = function() return map and map.objects end,
  settings = function()
    if not copy or clock - copyAt > 1 then copy, copyAt = settings.getValuesCopy(), clock end
    return copy
  end,
  extensions = function() return extensions end,
  everything = function() return _G end
}
local rootOrder = {"game", "environment", "vehicles", "settings", "extensions", "everything"}
D.root = {
  __get = function(k)
    if k == "game" then return gameGroup end
    local f = late[k]
    if f then local ok, r = pcall(f) return ok and r or nil end
  end,
  __list = function() return rootOrder end
}

---------------------------------------------------------------- talking to the vehicle
local PROBE = "debugHudFredjtProbe"
local function veh() return vehId and getObjectByID(vehId) end
local function say(s)
  local o = veh()
  if o then o:queueLuaCommand("if not " .. PROBE .. " then extensions.load('" .. PROBE .. "') end if " .. PROBE .. " then " .. s .. " end") end
end
D.say = say
function D.command(s) local o = veh() if o then o:queueLuaCommand(s) end end
local function leave(id)
  local o = id and getObjectByID(id)
  if o then o:queueLuaCommand("if " .. PROBE .. " then extensions.unload('" .. PROBE .. "') end") end
end
local function forget()
  for _, c in pairs(D.chan) do
    if c.id:sub(1, 1) == "v" then c.v, c.n, c.b0, c.b1, c.min, c.max = nil, 0, nil, nil, nil, nil end
  end
end
function D.setVehicle(id)
  if id == -1 then id = nil end
  if id == vehId then return end
  leave(vehId)
  vehId = id
  forget()
  needSend = true
end
function D.vehicle() return vehId end
-- the vehicle's Lua was started again (reload, new parts): it knows nothing of us any more
function D.again(id) if id == vehId then forget() needSend = true end end
function D.quiet() leave(vehId) vehId = nil active, activeG = {}, {} for _, c in pairs(D.chan) do c.on = false end end

local function quote(s) return string.format("%q", s) end
local function send()
  local a, g, q = {}, {}, {}
  for id, c in pairs(D.chan) do
    if tick - c.used < 90 then
      c.on = true
      if id:sub(1, 1) == "v" then a[#a + 1] = c else
        g[#g + 1] = c
        c.path = P.compile(id:sub(3))
      end
    else
      c.on = false
      if tick - c.used > 20000 then D.chan[id] = nil end
    end
  end
  active, activeG = a, g
  gen = gen + 1
  for i, c in ipairs(a) do q[i] = quote(c.id:sub(3)) end
  if vehId then say(string.format("%s.subscribe(%d,%g,{%s})", PROBE, gen, D.rate, table.concat(q, ","))) end
  needSend = false
  lastAsk = clock
end
function D.refresh() needSend = true end

function D.rx(id, g, t)
  if id ~= vehId or g ~= gen then return end
  lastRx = clock
  for i = 1, #active do push(active[i], t[i]) end
end
function D.gotMeta(id, m)
  if id ~= vehId then return end
  D.meta = m
  D.metaN = D.metaN + 1
end
function D.message(txt, ctx, ttl, category)
  local s = txt
  if txt:find("^[%w_]+%.[%w_%.]+$") and _tr then
    local ok, r = pcall(_tr, txt, txt)
    if ok and type(r) == "string" then s = r end
  end
  s = s:gsub("{{%s*:*%s*([%w_]+)[^}]*}}", function(k) return ctx[k] ~= nil and tostring(ctx[k]) or k end):gsub("<[^>]+>", "")
  local m = D.messages
  if category ~= "" then
    for i = #m, 1, -1 do if m[i].category == category and m[i].text == s then table.remove(m, i) end end
  end
  m[#m + 1] = {text = s, at = clock, game = D.now, category = category}
  while #m > 100 do table.remove(m, 1) end
end
function D.clock() return clock end

local sinceG, lastCheck = 0, 0
function D.update(dtReal, dtSim)
  tick = tick + 1
  clock = clock + dtReal
  D.now = D.now + dtSim
  local p = be:getPlayerVehicleID(0)
  if p == -1 then p = nil end
  if p ~= vehId then D.setVehicle(p) end
  if clock - lastCheck > 0.5 then
    lastCheck = clock
    for _, c in pairs(D.chan) do
      if c.on and tick - c.used >= 90 then needSend = true break end
    end
  end
  if needSend then send() end
  if dtSim > 0 then
    -- nothing heard although the game runs: the vehicle's Lua was replaced, ask again
    if vehId and #active > 0 and clock - lastRx > 1 + D.rate and clock - lastAsk > 1 then send() say(PROBE .. ".meta()") end
  elseif vehId and clock - lastPoke > 0.25 then
    lastPoke = clock
    say(PROBE .. ".poke()")
  end
  sinceG = sinceG + dtReal
  if sinceG + 0.002 >= D.rate then
    sinceG = 0
    for i = 1, #activeG do
      local c = activeG[i]
      local ok, r = pcall(P.resolve, D.root, c.path)
      push(c, ok and P.leaf(r) or nil)
    end
  end
end

return D
