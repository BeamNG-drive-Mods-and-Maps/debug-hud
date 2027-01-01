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
  -- words (a gear, a mode, yes or no) are kept as the moments they changed
  local ty = type(v)
  if ty == "string" or ty == "boolean" then
    c.word = true
    c.words = c.words or {}
  elseif v ~= nil then c.word = false end
  if c.words then
    local w = c.words
    local s = nil
    if ty == "string" then s = v elseif ty == "boolean" then s = v and "yes" or "no" end
    if #w == 0 and s or #w > 0 and w[#w].s ~= s then
      w[#w + 1] = {t = D.now, s = s}
      if #w > 400 then table.remove(w, 1) end
    end
  end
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
  D.forgetScales()
  for _, c in pairs(D.chan) do
    c.n, c.b0, c.b1, c.min, c.max, c.words = 0, nil, nil, nil, nil, nil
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

---------------------------------------------------------------- how far bars, dials and axes reach
-- A scale starts from the car's own limit, or from a usual range. A value that passes its end moves the end to the next round number,
-- so nothing ever runs off. It steps back only after two minutes in the lower half, and glides instead of jumping.
local log10 = math.log10
local nice = {1, 1.5, 2, 2.5, 3, 4, 5, 6, 8, 10}
local function round(x)
  if x <= 0 then return 0 end
  local p = 10 ^ floor(log10(x) + 1e-9)
  for _, n in ipairs(nice) do if x <= n * p * 1.0001 then return n * p end end
  return 10 * p
end
D.round = round
local scales = {}
function D.forgetScales() scales = {} end
-- it: an item (id, lo, hi, src); a wheel's value shares its scale with the other wheels, so that they can be compared
function D.scale(it, c)
  local path = it.id:sub(3)
  local key = path:gsub("^(%w+)/[^/]+/(.+)$", "%1/*/%2") .. "|" .. tostring(it.q) .. "|" .. tostring(it.unit) .. "|" .. tostring(it.src and it.src.lo) .. "|" .. tostring(it.src and it.src.hi)
  local e = scales[key]
  if not e then e = {} scales[key] = e end
  local u = C.unit(it.q, it.unit)
  local function out(x) return x * u[2] + u[3] end
  local function back(x) return (x - u[3]) / u[2] end
  if e.tick ~= tick then
    e.tick = tick
    local lo, hi, exact = it.lo, it.hi, false
    local l = C.limit[path]
    if l and not (it.src and it.src.hi) then
      local v = D.use("v:" .. l[1]).v
      if type(v) == "number" and v > 0 then
        hi, exact = v, l[2] or false
        if l[3] then lo = -v end
      end
    end
    if it.q == "share" or path == "car/heading" or (it.src and it.src.hi) then exact = true end
    lo, hi = lo or 0, hi or 0
    e.lo0, e.hi0 = exact and out(lo) or (lo < 0 and -round(-out(lo)) or out(lo)), exact and out(hi) or round(out(hi))
    e.top, e.low = e.top or -math.huge, e.low or math.huge
    e.now, e.nowLow = -math.huge, math.huge
  end
  local v = c and c.v
  if type(v) == "number" then
    v = out(v)
    e.now, e.nowLow = max(e.now, v), min(e.nowLow, v)
    -- the highest and lowest of the last one to two minutes
    local m = floor(clock / 60)
    if e.minute ~= m then
      e.prev, e.prevLow = e.minute == m - 1 and e.cur or nil, e.minute == m - 1 and e.curLow or nil
      e.cur, e.curLow, e.minute = nil, nil, m
    end
    e.cur, e.curLow = max(e.cur or v, v), min(e.curLow or v, v)
    local recent, recentLow = max(e.cur, e.prev or e.cur), min(e.curLow, e.prevLow or e.curLow)
    if v > e.top or e.top == -math.huge then e.top = v elseif e.prev and recent < e.top * 0.5 then e.top = recent end
    if v < e.low or e.low == math.huge then e.low = v elseif e.prev and recentLow > e.low * 0.5 and e.low < 0 then e.low = recentLow end
  end
  local hi, lo = e.hi0, e.lo0
  if e.top > hi * 1.0005 and e.top > 0 then hi = round(e.top) end
  if e.low < lo - 1e-9 then lo = e.low < 0 and -round(-e.low) or (e.low > 0 and 0 or e.low) end
  if hi <= lo then hi = lo + 1 end
  e.hi, e.lo = hi, lo
  if not e.sHi then e.sHi, e.sLo = hi, lo end
  if e.eased ~= tick then
    e.eased = tick
    e.sHi, e.sLo = e.sHi + (hi - e.sHi) * 0.15, e.sLo + (lo - e.sLo) * 0.15
    if math.abs(e.sHi - hi) < (hi - lo) * 0.002 then e.sHi = hi end
    if math.abs(e.sLo - lo) < (hi - lo) * 0.002 then e.sLo = lo end
  end
  local sHi, sLo = e.sHi, e.sLo
  -- never behind the value while the end is still gliding
  if type(v) == "number" then sHi, sLo = max(sHi, v), min(sLo, v) end
  return back(sLo), back(sHi), lo, hi -- to draw with; and the round ends, in the unit shown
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
G("message", function() local m = D.messages[#D.messages] return m and (m.text:gsub("\n", " ")) end)
G("messages", function() return #D.messages end)
D.extra = {} -- name -> function; values that the panels work out themselves
for _, n in ipairs({"task", "tasksDone", "tasks", "keyHints"}) do G(n, function() return D.extra[n] and D.extra[n]() end) end
D.times = {order = {}} -- filled by the panel with the acceleration and braking times
local timesGroup = {__get = function(k) return D.times.get and D.times.get(k) end, __list = function() return D.times.order end}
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
local rootOrder = {"game", "times", "environment", "vehicles", "settings", "extensions", "everything"}
D.root = {
  __get = function(k)
    if k == "game" then return gameGroup elseif k == "times" then return timesGroup end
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
  D.forgetScales()
  for _, c in pairs(D.chan) do
    if c.id:sub(1, 1) == "v" then c.v, c.n, c.b0, c.b1, c.min, c.max, c.words, c.word = nil, 0, nil, nil, nil, nil, nil, nil end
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
-- a text of the game in the player's language, with its blanks filled in
local function isKey(s) return s:find("^[%w_]+%.[%w_%.%-]+$") ~= nil end
function D.tr(txt, ctx)
  ctx = type(ctx) == "table" and ctx or {}
  local s = tostring(txt)
  if isKey(s) then
    local ok, r
    if core_locales and core_locales.contextTranslate then ok, r = pcall(core_locales.contextTranslate, s, ctx) elseif _tr then ok, r = pcall(_tr, s, s) end
    if ok and type(r) == "string" and r ~= "" then s = r end
  end
  s = s:gsub("{{%s*:*%s*'?([%w_%.]+)'?[^}]*}}", function(k)
    local x = ctx[k]
    if x == nil then x = isKey(k) and k or "" end
    if type(x) == "table" then return D.tr(x.txt or x[1] or "", x.context) end
    x = tostring(x)
    return isKey(x) and _tr and not tonumber(x) and _tr(x, x) or x
  end)
  return (s:gsub("<br%s*/?>", "\n"):gsub("%[br%]", "\n"):gsub("<[^>]+>", ""))
end
function D.message(txt, ctx, ttl, category, big)
  local s = D.tr(txt, ctx)
  local m = D.messages
  if category ~= "" then
    for i = #m, 1, -1 do if m[i].category == category and m[i].text == s then table.remove(m, i) end end
  end
  m[#m + 1] = {text = s, at = clock, ttl = tonumber(ttl) or 5, category = category, big = big}
  while #m > 100 do table.remove(m, 1) end
end
function D.clearMessages(category)
  for _, m in ipairs(D.messages) do if m.category == category then m.ttl = 0 end end
end
D.buttons = {} -- what the car offers: ignition is always there, the rest comes from its drivetrain and controllers
function D.button(id, key, name, color, ring, click, remove)
  if id ~= vehId then return end
  local b = D.buttons
  for i, x in ipairs(b) do
    if x.key == key then
      if remove then table.remove(b, i) else x.name, x.color, x.ring, x.click = name, color, ring, click end
      return
    end
  end
  if not remove then b[#b + 1] = {key = key, name = name, color = color, ring = ring, click = click} table.sort(b, function(p, q) return p.key < q.key end) end
end
function D.askButtons()
  if D.buttonsFor ~= D.metaN then D.buttonsFor = D.metaN D.buttons = {} D.say(PROBE .. ".buttons()") end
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
