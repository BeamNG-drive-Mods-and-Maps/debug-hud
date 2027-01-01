-- What a driver needs: instrument cluster, damage, map, buttons, messages, tasks and key hints. The same things the game's own freeroam HUD shows.
local M = {}
local im = ui_imgui
local C = require("ge/debugHudFredjt/catalog")
local D = require("ge/debugHudFredjt/data")
local V = require("ge/debugHudFredjt/view")
local floor, ceil, max, min, abs, pi, cos, sin = math.floor, math.ceil, math.max, math.min, math.abs, math.pi, math.cos, math.sin

local A0, A1 = pi * 0.75, pi * 2.25
local function arc(dl, cx, cy, r, t, f, g, hex, a)
  f, g = max(0, min(1, f)), max(0, min(1, g))
  if g - f < 0.001 then return end
  im.ImDrawList_PathArcTo(dl, V.vec(cx, cy), r - t / 2, A0 + (A1 - A0) * f, A0 + (A1 - A0) * g, max(3, ceil((g - f) * 48)))
  im.ImDrawList_PathStroke(dl, V.color(hex, a), 0, t)
end
local function center(dl, x, y, s, hex, size) V.text(dl, x - V.width(s, size) / 2, y - size * 0.6, s, hex, size) end
local function num(id) local v = D.use(id).v return type(v) == "number" and v or nil end
local function on(id) local v = D.use(id).v return v == true or (type(v) == "number" and v > 0.5) end
local function blink(hz) return (D.clock() * hz) % 1 < 0.5 end

---------------------------------------------------------------- warning lights
local function pill(dl, x, y, w, h, text, lit, hex)
  if lit then
    V.rect(dl, x, y, w, h, hex, 1, 4)
    center(dl, x + w / 2, y + h / 2, text, (hex == V.crit or hex == "#257de0") and "#ffffff" or "#0b0b0b", h * 0.66)
  else
    V.box(dl, x, y, w, h, V.axis, 0.7, 4, 1)
    center(dl, x + w / 2, y + h / 2, text, "#7c7c7c", h * 0.66)
  end
end
local function arrow(dl, x, y, w, h, dir, lit)
  local col = V.color(lit and V.good or V.axis, lit and 1 or 0.7)
  local tip, back = dir < 0 and x or x + w, dir < 0 and x + w or x
  local mid = (tip + back) / 2
  im.ImDrawList_AddTriangleFilled(dl, V.vec(tip, y + h / 2), V.vec(mid, y), V.vec(mid, y + h), col)
  im.ImDrawList_AddRectFilled(dl, V.vec(min(mid, back), y + h * 0.3), V.vec(max(mid, back), y + h * 0.7), col, 0)
end

local function bar(dl, x, y, w, label, f, text, hex)
  -- one slim gauge with its name and value
  local s = V.size
  V.text(dl, x, y, label, V.ink2, s * 0.9)
  V.text(dl, x + w - V.width(text, s * 0.9), y, text, hex or V.ink, s * 0.9)
  V.rect(dl, x, y + s * 1.15, w, 5, V.grid, 1, 2)
  if f then V.rect(dl, x, y + s * 1.15, max(2, w * max(0, min(1, f))), 5, hex or V.series[1], 1, 2) end
end

---------------------------------------------------------------- instrument cluster
function M.cluster(p, dl, x, y, w, h)
  local s = V.size
  local rpm, red, lim, top = num("v:car/rpm"), num("v:car/redline"), num("v:car/limiter"), num("v:car/revScale")
  local kind, shifts = D.use("v:car/engineKind").v, D.use("v:car/driverShifts").v == true
  local power, maxPower = num("v:car/enginePower"), num("v:car/maxPower")
  local speed, gear = D.use("v:car/wheelSpeed").v or D.use("v:car/speed").v, D.use("v:car/gear").v
  D.use("v:car/speed")
  local lampH = floor(s * 1.35)
  local below = lampH * 2 + 6 + s * 1.75 + 8
  local shiftH = floor(s * 1.1)
  local ly = y + shiftH + 5
  local r = max(40, min(w / 2, (h - below - shiftH - 5) / 1.72))
  local cx, cy = x + w / 2, ly + r
  local t = max(6, r * 0.13)
  local tach = kind == "combustion" and red and top and top > 0
  local hot

  if tach then
    -- room above the limiter, and more when the engine has been pushed past it, as by a shift to the wrong gear
    top = max(top, D.use("v:car/rpm").max or 0)
    local full = ceil((top + 300) / 1000) * 1000
    local f = (rpm or 0) / full
    hot = rpm and rpm >= red
    -- shift lights: dark until four fifths of the red line, all lit at the shift point
    local point = red * 0.97
    local n, from = 12, red * 0.8
    local gap = 3
    local sw = (w - gap * (n - 1)) / n
    local flash = rpm and rpm >= point
    for i = 1, n do
      local lit = rpm and rpm >= from + (point - from) * (i - 1) / (n - 1)
      local hex = i <= 5 and V.good or i <= 9 and V.warn or V.crit
      if flash then hex = V.crit if not blink(8) then lit = false end end
      V.rect(dl, x + (i - 1) * (sw + gap), y, sw, shiftH, lit and hex or V.grid, lit and 1 or 0.8, 2)
    end
    arc(dl, cx, cy, r, t, 0, 1, V.grid)
    arc(dl, cx, cy, r, t, red / full, 1, V.crit, 0.55)
    arc(dl, cx, cy, r, t, 0, f, hot and V.crit or rpm and rpm > from and V.warn or V.series[1])
    if lim then
      local a = A0 + (A1 - A0) * min(1, lim / full)
      V.line(dl, cx + cos(a) * (r + 2), cy + sin(a) * (r + 2), cx + cos(a) * (r - t * 1.7), cy + sin(a) * (r - t * 1.7), "#ffffff", 1, 3)
    end
    local step = full > 12000 and select(2, V.ticks(0, full, 8)) or full < 4000 and 500 or 1000
    local ns = max(11, r * 0.13)
    for v = 0, full, step do
      local a = A0 + (A1 - A0) * v / full
      local q = r - t
      V.line(dl, cx + cos(a) * q, cy + sin(a) * q, cx + cos(a) * (q - r * 0.05), cy + sin(a) * (q - r * 0.05), v >= red and V.crit or V.ink, 1, 2)
      center(dl, cx + cos(a) * (q - r * 0.15), cy + sin(a) * (q - r * 0.15), string.format("%g", v / 1000), v >= red and "#ff7a7a" or V.ink, ns)
    end
    local a = A0 + (A1 - A0) * max(0, min(1, f))
    V.line(dl, cx + cos(a) * r * 0.5, cy + sin(a) * r * 0.5, cx + cos(a) * (r + 1), cy + sin(a) * (r + 1), "#ffffff", 1, max(3, r * 0.022))
    center(dl, cx, cy + r * 0.6, string.format("%.0f rpm", rpm or 0), hot and "#ff7a7a" or V.ink2, max(s * 0.9, r * 0.11))
  elseif maxPower and maxPower > 0 then
    -- no tachometer to speak of: power, with charging to the left of zero
    local u = C.unit("power")
    local pc = D.use("v:car/enginePower")
    local lo, hi = min(-maxPower * 0.5, pc.min or 0), max(maxPower, pc.max or 0)
    local function f(v) return (v - lo) / (hi - lo) end
    arc(dl, cx, cy, r, t, 0, 1, V.grid)
    local v = power or 0
    if v >= 0 then arc(dl, cx, cy, r, t, f(0), f(v), V.series[1]) else arc(dl, cx, cy, r, t, f(v), f(0), V.good) end
    local tk = V.ticks(lo * u[2], hi * u[2], 6)
    for _, q in ipairs(tk) do
      local a = A0 + (A1 - A0) * f(q / u[2])
      center(dl, cx + cos(a) * (r - t - r * 0.13), cy + sin(a) * (r - t - r * 0.13), string.format("%.0f", q), V.ink, max(11, r * 0.11))
    end
    local str, un = C.text(v, "power")
    center(dl, cx, cy + r * 0.66, (v < -500 and "charging " or "power ") .. str .. " " .. un, V.ink2, max(s * 0.9, r * 0.11))
  end

  -- gear and speed in the middle
  local g = gear == nil and "" or type(gear) == "number" and string.format("%d", gear) or tostring(gear)
  local sp, unit = C.text(speed, "speed")
  center(dl, cx, cy - r * 0.27, g, hot and "#ff7a7a" or V.ink, r * 0.42)
  center(dl, cx, cy + r * 0.12, sp, V.ink, r * 0.5)
  center(dl, cx, cy + r * 0.38, unit, V.ink2, r * 0.14)
  if tach and shifts and rpm and rpm >= red * 0.97 then
    -- over the rpm figure, so that gear and speed stay readable
    local tw, ty = r * 1.05, cy + r * 0.6
    V.rect(dl, cx - tw / 2, ty - r * 0.12, tw, r * 0.24, blink(8) and V.crit or "#5a1414", 1, 6)
    center(dl, cx, ty, "SHIFT UP", "#ffffff", r * 0.18)
  end
  local aw, ah = s * 1.7, s * 1.5
  arrow(dl, x + 2, ly + 2, aw, ah, -1, on("v:electrics/signal_L"))
  arrow(dl, x + w - aw - 2, ly + 2, aw, ah, 1, on("v:electrics/signal_R"))

  -- two rows of lights
  local yy = ly + r * 1.72 + 4
  local low, high = on("v:electrics/lowbeam"), on("v:electrics/highbeam")
  local fuelF, bat = num("v:car/fuelShare"), num("v:car/batteryShare")
  local left = fuelF or bat
  local temp = num("v:car/coolantTemp") or num("v:car/coolantGauge")
  local lamps = {
    {low and not high and "LOW" or "LOW", low and not high, V.good}, {"HIGH", high, "#257de0"}, {"FOG", on("v:electrics/fog"), V.good}, {"PARK", on("v:electrics/parkingbrake"), V.crit}, {"ABS", on("v:electrics/absActive") and blink(6), V.warn},
    {"ESC", (on("v:electrics/escActive") or on("v:electrics/tcsActive")) and blink(6), V.warn}, {"ENGINE", on("v:electrics/checkengine"), V.warn}, {"OIL", on("v:electrics/oil"), V.crit}, {"HOT", temp and temp >= 115 and kind == "combustion", V.crit}, {fuelF and "FUEL" or "CHARGE", left and left < 0.1, V.warn}
  }
  local gap = 4
  local lw = (w - gap * 4) / 5
  for i, l in ipairs(lamps) do
    pill(dl, x + ((i - 1) % 5) * (lw + gap), yy + floor((i - 1) / 5) * (lampH + 4), lw, lampH, l[1], l[2], l[3])
  end
  yy = yy + 2 * (lampH + 4) + 4
  local bars = {}
  if left then
    local txt = string.format("%.0f %%", left * 100)
    bars[#bars + 1] = {fuelF and "Fuel" or "Battery", left, txt, left < 0.1 and V.warn or nil}
  end
  if temp and kind == "combustion" then
    local a, u = C.text(temp, "temp")
    local lo1, hi1 = D.scale({id = "v:car/coolantTemp", q = "temp", lo = 0, hi = 130}, {v = temp})
    bars[#bars + 1] = {"Coolant", (temp - lo1) / (hi1 - lo1), a .. " " .. u, temp >= 115 and V.crit or temp >= 108 and V.warn or nil}
  end
  local boost = num("v:car/boost")
  if boost then
    local a, u = C.text(boost, "pressure")
    bars[#bars + 1] = {"Boost", max(0, boost) / select(2, D.scale({id = "v:car/boost", q = "pressure", lo = 0, hi = 100000}, {v = max(0, boost)})), a .. " " .. u}
  end
  local bw = (w - 10 * (#bars - 1)) / max(1, #bars)
  for i, b in ipairs(bars) do bar(dl, x + (i - 1) * (bw + 10), yy, bw, b[1], b[2], b[3], b[4]) end
end

---------------------------------------------------------------- damage, on a car seen from above
local names = {
  ["engine.starvedOfOil"] = "No oil pressure", ["engine.coolantOverheating"] = "Coolant too hot", ["engine.oilOverheating"] = "Oil too hot", ["engine.pistonRingsDamaged"] = "Piston rings damaged", ["engine.rodBearingsDamaged"] = "Rod bearings damaged",
  ["engine.headGasketDamaged"] = "Head gasket blown", ["engine.turbochargerHot"] = "Turbo too hot", ["engine.engineIsHydrolocking"] = "Water in engine", ["engine.engineHydrolocked"] = "Engine hydrolocked", ["engine.engineReducedTorque"] = "Engine power reduced",
  ["engine.mildOverrevDamage"] = "Over-revved", ["engine.catastrophicOverrevDamage"] = "Destroyed by over-revving", ["engine.overRevDanger"] = "Revs too high", ["engine.overTorqueDanger"] = "Too much torque", ["engine.catastrophicOverTorqueDamage"] = "Destroyed by torque",
  ["engine.engineDisabled"] = "Engine dead", ["engine.blockMelted"] = "Engine block melted", ["engine.cylinderWallsMelted"] = "Cylinders melted", ["engine.engineLockedUp"] = "Engine seized", ["engine.radiatorLeak"] = "Radiator leaking", ["engine.oilpanLeak"] = "Oil pan leaking", ["engine.oilRadiatorLeak"] = "Oil cooler leaking",
  ["engine.inductionSystemDamaged"] = "Turbo or blower damaged", ["engine.impactDamage"] = "Engine hit", ["gearbox.synchroWear"] = "Grinding gears", ["energyStorage.mainTank"] = "Fuel tank leaking", ["powertrain.mainEngine"] = "Engine broken"
}
local soft = {starvedOfOil = true, coolantOverheating = true, oilOverheating = true, synchroWear = true, overRevDanger = true, overTorqueDanger = true, engineReducedTorque = true, mildOverrevDamage = true, turbochargerHot = true, engineIsHydrolocking = true, oilpanLeak = true, inductionSystemDamaged = true}
local function describe(k)
  if names[k] then return names[k] end
  local g, q = k:match("^(%w+)%.(.+)$")
  if g == "wheels" then
    for _, a in ipairs({{"^brakeOverHeat(.+)", "brake overheated"}, {"^tire(.+)", "tire flat"}, {"^brake(.+)", "brake broken"}}) do
      local n = q:match(a[1])
      if n then return n .. " " .. a[2] end
    end
    return q .. " wheel broken"
  end
  local n = q:match("^wheelaxle(.+)")
  if n then return n .. " axle broken" end
  if g == "powertrain" or g == "energyStorage" then return C.words(q) .. " broken" end
  return C.words(q)
end
local parsed, parsedFrom = {}, nil
local function damage()
  local t = D.use("v:car/damageList").v
  if t ~= parsedFrom then
    parsed, parsedFrom = {}, t
    for k, x in tostring(t or ""):gmatch("([^=;]+)=([^;]+)") do
      if not k:find("^drivingDynamics%.") then parsed[k] = tonumber(x) end -- the state of driver aids, not damage
    end
  end
  return parsed
end
function M.damageShown() return next(damage()) ~= nil end
function M.damage(p, dl, x, y, w, h)
  local d = damage()
  local s = V.size
  local list = {}
  for k in pairs(d) do if not k:find("^body%.") then list[#list + 1] = k end end
  table.sort(list)
  local carW = min(w * 0.42, h * 0.5)
  local carH = carW * 2
  if carH > h then carH, carW = h, h / 2 end
  local cx, cy = x + carW / 2, y + h / 2
  local function zone(zx, zy, zw, zh, hex, a)
    local px, py = cx + zx * carW, cy + zy * carH
    V.rect(dl, px, py, zw * carW, zh * carH, hex or V.grid, a or 1, 3)
  end
  local function state(...)
    local worst
    for _, k in ipairs({...}) do
      if d[k] then
        if not soft[k:match("%.(.+)$")] and not k:find("OverHeat") then return V.crit end
        worst = V.warn
      end
    end
    return worst
  end
  for _, q in ipairs({{"FL", -0.34, -0.5}, {"FR", 0.01, -0.5}, {"ML", -0.34, -0.16}, {"MR", 0.01, -0.16}, {"RL", -0.34, 0.18}, {"RR", 0.01, 0.18}}) do
    local a = d["body." .. q[1]]
    zone(q[2], q[3], 0.33, 0.32, a and (a > 0.08 and V.crit or a > 0.02 and "#e76624" or V.warn) or nil, a and min(1, 0.45 + a * 4) or 0.9)
  end
  for _, q in ipairs({{"FL", -0.5, -0.38}, {"FR", 0.38, -0.38}, {"RL", -0.5, 0.2}, {"RR", 0.38, 0.2}}) do
    local n = q[1]
    zone(q[2], q[3], 0.12, 0.18, state("wheels." .. n, "wheels.tire" .. n, "wheels.brake" .. n, "wheels.brakeOverHeat" .. n, "powertrain.wheelaxle" .. n) or "#6a6a6a")
  end
  local eng
  for k in pairs(d) do if k:find("^engine%.") and k ~= "engine.radiatorLeak" or k == "gearbox.synchroWear" or k == "powertrain.mainEngine" then eng = eng == V.crit and eng or state(k) end end
  zone(-0.15, -0.4, 0.3, 0.16, eng or "#6a6a6a")
  zone(-0.24, -0.475, 0.48, 0.03, state("engine.radiatorLeak") or "#6a6a6a")
  zone(-0.025, -0.2, 0.05, 0.38, state("powertrain.driveshaft", "powertrain.driveshaft_F") or "#6a6a6a")
  zone(-0.17, 0.26, 0.34, 0.1, state("energyStorage.mainTank") or "#6a6a6a")
  local lx = x + carW + s
  local yy = y
  for i, k in ipairs(list) do
    if yy + s * 1.2 > y + h + 2 then break end
    local more = #list - i
    if more > 0 and yy + s * 2.5 > y + h then V.text(dl, lx, yy, "and " .. (more + 1) .. " more", V.ink2, s * 0.9) break end
    V.rect(dl, lx, yy + s * 0.3, s * 0.5, s * 0.5, state(k) or V.warn, 1, 2)
    V.text(dl, lx + s * 0.8, yy, V.fit(describe(k), s * 0.9, x + w - lx - s * 0.8), V.ink, s * 0.9)
    yy = yy + s * 1.25
  end
  if #list == 0 then V.text(dl, lx, y, next(d) and "Body damage only" or "No damage", V.ink2, s * 0.9) end
end

---------------------------------------------------------------- map: the game's own, placed inside the panel
local mapUsed, mapShown = false, false
function M.map(p, dl, x, y, w, h)
  local s = V.size
  if not ui_apps_minimap_minimap then
    if not M.mapTried then M.mapTried = true extensions.load("ui_apps_minimap_minimap") end
    V.text(dl, x, y, "The game's map is not available", V.ink2)
    return
  end
  local where
  local rp = core_groundMarkers and core_groundMarkers.routePlanner
  local goal = rp and rp.path and rp.path[1] and rp.path[1].distToTarget
  if type(goal) == "number" and goal > 0 then
    local q = goal > 800 and "distance" or "length"
    local a, u = C.text(goal, q, nil, q == "distance" and 1 or 0)
    where = a .. " " .. u .. " to go"
    V.text(dl, x + w - V.width(where, s), y - s * 1.35, where, V.ink, s)
  end
  local v = V.screen
  if p.opening then return end
  mapUsed = true
  mapShown = true
  ui_apps_minimap_minimap.setDrawTransform(max(0, min(1, (x - v.x) / v.w)), max(0, min(1, (y - v.y) / v.h)), max(0, min(1, w / v.w)), max(0, min(1, h / v.h)))
end
-- called once a frame after all panels: nobody asked for the map, so take it away
function M.afterPanels()
  if mapShown and not mapUsed then
    mapShown = false
    if ui_apps_minimap_minimap then ui_apps_minimap_minimap.hide() end
  end
  mapUsed = false
end

---------------------------------------------------------------- ignition and drivetrain buttons
function M.controls(p)
  D.askButtons()
  V.setSize(V.size)
  local s = V.size
  local w = im.GetContentRegionAvail().x
  local level, running = num("v:electrics/ignitionLevel") or 0, on("v:electrics/engineRunning")
  local kind = D.use("v:car/engineKind").v
  local hint = {[0] = "Off", [1] = "Accessories", [2] = running and "Running" or "On", [3] = "Starting"}
  if kind then
    im.PushStyleColor2(im.Col_Button, V.vec4(level >= 2 and "#1f6b2c" or level == 1 and "#7a5c10" or "#3a3a3a"))
    im.Button("Ignition: " .. (hint[level] or "?") .. "###ign", V.vec(w, s * 1.8))
    im.PopStyleColor()
    -- held like a key, as on the game's own button
    if im.IsItemActivated() then D.command("electrics.toggleIgnitionLevelOnDown()") end
    if im.IsItemDeactivated() then D.command("electrics.toggleIgnitionLevelOnUp()") end
  end
  local per = 2
  local bw = (w - 6) / per
  for i, b in ipairs(D.buttons) do
    if i % per == 0 then im.SameLine(0, 6) end
    local label = b.name or b.key
    if _tr and tostring(label):find("^[%w_]+%.[%w_%.]+$") then label = _tr(label, label) end
    label = V.fit(tostring(label), s, bw - 8)
    local hex = type(b.color) == "string" and b.color:match("^#%x%x%x%x%x%x") or "#3a3a3a"
    if hex:lower() == "#343434" then hex = "#3a3a3a" end
    local r, g, bl = tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16)
    local dark = (r * 0.3 + g * 0.6 + bl * 0.1) > 140
    im.PushStyleColor2(im.Col_Button, V.vec4(hex))
    im.PushStyleColor2(im.Col_Text, V.vec4(dark and "#0b0b0b" or "#ffffff"))
    if im.Button(label .. "###b" .. b.key, V.vec(bw, s * 1.6)) and b.click then D.command(b.click) end
    im.PopStyleColor()
    im.PopStyleColor()
  end
end

---------------------------------------------------------------- messages that come and go
local function fresh()
  local seen, l = {}, {}
  for i = #D.messages, 1, -1 do
    local m = D.messages[i]
    local age = D.clock() - m.at
    if age > 30 then break end
    if age < max(m.ttl, 1) and not (m.category ~= "" and seen[m.category]) then l[#l + 1] = m end
    if m.category ~= "" then seen[m.category] = true end
    if #l >= 5 then break end
  end
  return l
end
function M.toastsShown() return #fresh() > 0 end
function M.toasts(p, dl, x, y, w, h)
  local s = V.size
  local yy = y
  for _, m in ipairs(fresh()) do
    local size = m.big and s * 1.9 or s * 1.1
    for line in (m.text .. "\n"):gmatch("([^\n]*)\n") do
      -- long lines are broken between words
      local rest = line
      while rest ~= "" do
        local cut = rest
        while V.width(cut, size) > w - s and cut:find("%s%S*$") do cut = cut:gsub("%s+%S*$", "") end
        rest = rest:sub(#cut + 1):gsub("^%s+", "")
        cut = V.fit(cut, size, w - s)
        if yy + size * 1.3 > y + h then return end
        local tw = V.width(cut, size)
        V.rect(dl, x + (w - tw) / 2 - s * 0.5, yy, tw + s, size * 1.35, "#0b0b0b", 0.8, 4)
        V.text(dl, x + (w - tw) / 2, yy + size * 0.06, cut, V.ink, size)
        yy = yy + size * 1.4
      end
    end
    yy = yy + 4
  end
end

---------------------------------------------------------------- tasks of missions and activities
M.tasks = {list = {}}
local T = M.tasks
function M.tasksShown() return T.header ~= nil or #T.list > 0 end
function M.taskPanel(p, dl, x, y, w, h)
  local s = V.size
  local yy = y
  if T.header then V.text(dl, x, yy, V.fit(T.header, s * 1.1, w), V.ink, s * 1.1) yy = yy + s * 1.5 end
  for _, t in ipairs(T.list) do
    if yy + s > y + h then break end
    local hex = t.fail and V.crit or t.done and V.good or V.axis
    V.rect(dl, x, yy + s * 0.25, s * 0.6, s * 0.6, hex, 1, 2)
    V.text(dl, x + s, yy, V.fit(t.label, s, w - s), t.done and V.ink2 or V.ink, s)
    yy = yy + s * 1.3
  end
end

---------------------------------------------------------------- key hints while Ctrl, Alt or Shift is held, and the car's own keys
M.keys = {}
function M.keysShown() return #M.keys > 0 end
function M.keyPanel(p, dl, x, y, w, h)
  local s = V.size
  local yy = y
  for _, k in ipairs(M.keys) do
    if yy + s * 1.2 > y + h then break end
    local kw = V.width(k.key, s * 0.85) + s * 0.6
    V.rect(dl, x, yy, kw, s * 1.15, V.grid, 1, 3)
    V.text(dl, x + s * 0.3, yy + s * 0.08, k.key, V.ink, s * 0.85)
    V.text(dl, x + kw + s * 0.4, yy, V.fit(k.label, s * 0.95, w - kw - s * 0.5), V.ink, s * 0.95)
    yy = yy + s * 1.35
  end
end

---------------------------------------------------------------- what the game tells its own HUD
local function words(t, ctx)
  if type(t) == "table" then ctx = t.context or ctx t = t.txt or t.msg end
  if t == nil then return nil end
  return tostring(t), type(ctx) == "table" and ctx or {}
end
local function tr(t, ctx)
  local s, c = words(t, ctx)
  if not s then return nil end
  if s:find("^[%w_]+%.[%w_%.]+$") and _tr then
    local ok, r = pcall(_tr, s, s)
    if ok and type(r) == "string" then s = r end
  end
  return (s:gsub("{{%s*:*%s*([%w_]+)[^}]*}}", function(k) return c[k] ~= nil and tostring(c[k]) or k end):gsub("<[^>]+>", ""))
end
local on_ = {}
function on_.Message(d)
  if type(d) ~= "table" then return end
  local cat = tostring(d.category or "")
  local s, c = words(d.msg, d.context)
  if d.clear or not s or s == "" then return D.clearMessages(cat) end
  D.message(s, c, d.ttl, cat)
end
function on_.toastrMsg(d)
  if type(d) ~= "table" then return end
  local a, b = tr(d.title, d.context), tr(d.msg, d.context)
  if type(d.title) ~= "string" then a = nil end
  D.message((a and a ~= "" and b and a .. ": " .. b) or b or a or "", {}, 5, tostring(d.label or ""))
end
local function flash(d)
  if type(d) ~= "table" then return end
  for _, q in ipairs(d[1] and type(d[1]) == "table" and d or {d}) do
    local m, ttl = q[1] or q.msg, q[2] or q.ttl
    if type(m) == "string" or type(m) == "table" then D.message(tr(m) or "", {}, math.max(1, tonumber(ttl) or 2), "flash", q[4] ~= false and q.big ~= false) end
  end
end
on_.ScenarioFlashMessage = flash
on_.TopCenterAppsFlashMessage = flash
function on_.ScenarioFlashMessageClear() D.clearMessages("flash") end
on_.ScenarioFlashMessageReset = on_.ScenarioFlashMessageClear
function on_.SetTasklistHeader(d) T.header = type(d) == "table" and tr(d.label) or nil end
function on_.SetTasklistTask(d)
  if type(d) ~= "table" then return end
  local id = tostring(d.id or d.label)
  local t
  for _, q in ipairs(T.list) do if q.id == id then t = q end end
  if d.clear then return on_.DiscardTasklistItem(id) end
  if not t then t = {id = id} T.list[#T.list + 1] = t end
  t.label, t.done, t.fail = tr(d.label) or id, d.done and true or false, d.fail and true or false
end
function on_.DiscardTasklistItem(id) for i, q in ipairs(T.list) do if q.id == tostring(id) then table.remove(T.list, i) return end end end
function on_.ClearTasklist() T.header, T.list = nil, {} end
function on_.setActionsForLegend(d)
  local l = {}
  for _, a in ipairs(type(d) == "table" and d.actions or {}) do
    local key = a.control or type(a.bindings) == "table" and type(a.bindings[1]) == "table" and a.bindings[1].control
    if not key and a.action and core_input_bindings then key = core_input_bindings.getControlForAction(a.action) end
    local label = tr(a.label or a.title or a.name) or nil
    if not label and a.action and core_input_actions then
      local q = core_input_actions.getActiveActions()[a.action]
      label = q and tr(q.title)
    end
    if type(key) == "string" and key ~= "" then l[#l + 1] = {key = key:upper():gsub("[%-]", " "), label = label or C.words(tostring(a.action or ""))} end
  end
  M.keys = l
end
local old
function M.listen()
  if old then return end
  old = {trigger = guihooks.trigger, message = guihooks.message}
  old.t = function(name, ...)
    local f = on_[name]
    if f then pcall(f, ...) end
    return old.trigger(name, ...)
  end
  old.m = function(msg, ttl, category, ...)
    pcall(on_.Message, {msg = msg, ttl = ttl, category = category})
    return old.message(msg, ttl, category, ...)
  end
  guihooks.trigger, guihooks.message = old.t, old.m
end
function M.unlisten()
  if not old then return end
  if guihooks.trigger == old.t then guihooks.trigger = old.trigger end
  if guihooks.message == old.m then guihooks.message = old.message end
  old = nil
end
M.handlers = on_ -- for tests

M.kinds = {
  {"cluster", "Tachometer, speed and lights", M.cluster}, {"map", "Map", M.map}, {"damage", "Damage", M.damage}, {"controls", "Ignition and drivetrain buttons", M.controls},
  {"toasts", "Messages that come and go", M.toasts}, {"tasks", "Tasks", M.taskPanel}, {"keys", "Key hints", M.keyPanel}
}
-- panels that are only there when they have something to say, unless the person is arranging
M.when = {damage = M.damageShown, toasts = M.toastsShown, tasks = M.tasksShown, keys = M.keysShown}
return M
