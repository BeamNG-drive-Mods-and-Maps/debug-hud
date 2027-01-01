-- luajit tests/test_panels.lua : draws every layout, panel, menu and setting against a stand-in for the game, and checks what reaches the drawing calls.
package.path = "mod/lua/common/?.lua;mod/lua/?.lua;" .. package.path
W, H1 = tonumber(arg and arg[1]), tonumber(arg and arg[2])
local function num(x, what) if type(x) ~= "number" or x ~= x or x == 1 / 0 or x == -1 / 0 then error(what .. " is " .. tostring(x), 3) end end
local function vec(x, y) num(x, "x") num(y, "y") return {x = x, y = y} end
local calls, wins, press, combos = 0, 0, nil, false
local im = setmetatable({}, {__index = function(t, k)
  if k:find("Flags_") or k:find("^Cond_") or k:find("^Key_") or k:find("^Col_") then return 1 end
  error("no stand-in for im." .. k, 2)
end})
im.ImVec2, im.ImVec4 = vec, function(a, b, c, d) num(a, "r") num(b, "g") num(c, "b") num(d, "a") return {x = a, y = b, z = c, w = d} end
im.GetColorU322 = function(c) assert(c.x) return 1 end
im.FloatPtr = function(x) num(x, "float") return {[0] = x} end
im.BoolPtr = function(x) assert(type(x) == "boolean", "BoolPtr needs yes or no") return {[0] = x} end
im.ArrayChar = function(_, s) assert(s == nil or type(s) == "string") return {s = s or ""} end
ffi = {string = function(b) return b.s end}
local mouse = vec(150, 400)
im.GetMousePos = function() return mouse end
im.CalcTextSize = function(s) assert(type(s) == "string") return vec(#s * 9, 19) end
im.GetFontSize = function() return 19 end
im.GetIO = function() return {} end
im.GetMainViewport = function() return {WorkPos = vec(0, 0), WorkSize = vec(W or 1920, H1 or 1110)} end
local dl0 = {PathStroke = function() calls = calls + 1 end, PathClear = function() end, PathLineTo = function(_, p) calls = calls + 1 num(p.x, "x") num(p.y, "y") end}
im.GetWindowDrawList = function() return dl0 end
local size = vec(400, 300)
im.SetNextWindowSize = function(s) size = s end
im.GetContentRegionAvail = function() return vec(size.x - 16, size.y - 16) end
im.GetCursorScreenPos, im.GetWindowPos, im.GetWindowSize = function() return vec(8, 8) end, function() return vec(0, 0) end, function() return size end
im.GetWindowWidth, im.GetScrollY = function() return size.x end, function() return 0 end
im.Begin = function(n, p) wins = wins + 1 assert(type(n) == "string") assert(p == nil or type(p) == "table") return true end
im.End = function() wins = wins - 1 assert(wins >= 0) end
local kids = 0
im.BeginChild1, im.EndChild = function() kids = kids + 1 return true end, function() kids = kids - 1 end
local yes, no, nop_ = function() return true end, function() return false end, function() end
local frameN = 0 im.GetFrameCount = function() return frameN end im.IsItemActive, im.IsMouseDragging, im.SetKeyboardFocusHere = no, no, nop_
im.IsItemActivated, im.IsItemDeactivated = no or function() return false end, function() return false end
for _, k in ipairs({"SetNextWindowPos", "SetNextWindowBgAlpha", "SetWindowFontScale", "SetCursorScreenPos", "Dummy", "SameLine", "SetNextItemWidth", "PushItemWidth", "PopItemWidth", "Separator", "PushID1", "PopID", "TreePop", "EndCombo", "EndPopup", "OpenPopup", "CloseCurrentPopup", "BeginDisabled", "EndDisabled", "PushStyleColor2", "PopStyleColor", "EndTabBar", "EndTabItem", "PushTextWrapPos", "PopTextWrapPos", "tooltip"}) do im[k] = nop_ end
for _, k in ipairs({"TextUnformatted", "SeparatorText"}) do im[k] = function(s) assert(type(s) == "string", "text is " .. type(s)) end end
im.IsWindowHovered, im.IsItemVisible, im.TreeNodeEx1, im.BeginTabBar, im.BeginPopup = yes, yes, yes, yes, no
im.IsMouseClicked, im.IsMouseDown, im.IsKeyPressed, im.IsAnyItemActive, im.IsItemDeactivatedAfterEdit = no, no, no, no, no
local tabN = 1
local tabs = {"Common", "Everything in the vehicle", "Everything in the game"}
im.BeginTabItem = function(n) return n == tabs[tabN] end
local pressed = {}
local function button(l) assert(type(l) == "string") if press and l:find(press, 1, true) then pressed[l] = true return true end return false end
im.Button, im.SmallButton, im.ColorButton = button, button, button
im.Checkbox, im.SliderFloat = function(l, p) assert(type(p[0]) == "boolean") return false end, function(l, p, a, b) num(p[0], l) num(a, l) num(b, l) return combos end
im.InputText, im.InputTextWithHint = function(l, b) assert(b.s) return false end, no
im.BeginCombo = function(l, v) assert(type(l) == "string" and type(v) == "string") return true end
im.Selectable1 = function(l, on) assert(type(l) == "string", "choice is " .. type(l)) assert(type(on) ~= "nil" or true) return press and l == press or false end
for _, k in ipairs({"AddText1", "AddRectFilled", "AddRect", "AddLine", "AddCircleFilled", "AddCircle", "AddTriangleFilled", "AddPolyline", "PathArcTo", "PathStroke", "PushClipRect", "PopClipRect"}) do
  im["ImDrawList_" .. k] = function(dl, ...) calls = calls + 1 assert(dl == dl0)
    for i = 1, select("#", ...) do local a = select(i, ...) if type(a) == "number" then num(a, k) end end
    if k == "AddText1" then assert(type((select(3, ...))) == "string", "text") end
  end
end
ui_imgui = im
nop = nop_
function deepcopy(t) if type(t) ~= "table" then return t end local r = {} for k, x in pairs(t) do r[k] = deepcopy(x) end return r end
function shallowcopy(t) local r = {} for k, x in pairs(t) do r[k] = x end return r end
settings = {getValue = function() return nil end, getValuesCopy = function() return {a = 1, b = {c = "x"}} end}
local files = {}
FS = {findFiles = function() local r = {} for k in pairs(files) do if k:find("/layouts/") then r[#r + 1] = k end end return r end, fileExists = function(_, f) return files[f] ~= nil end, removeFile = function(_, f) files[f] = nil end}
function jsonWriteFile(f, t) files[f] = deepcopy(t) end
function jsonReadFile(f) return deepcopy(files[f]) end
function log(l, _, s) error("logged: " .. tostring(s), 2) end
guihooks = {trigger = nop_, message = nop_}
local mapCalls, mapHidden = 0, 0
ui_apps_minimap_minimap = {setDrawTransform = function(...) mapCalls = mapCalls + 1 for i = 1, 4 do local a = select(i, ...) num(a, "map") assert(a >= 0 and a <= 1) end end, hide = function() mapHidden = mapHidden + 1 end}
function getMissionFilename() return "/levels/x/main.level.json" end
local LAST, sent = nil, {}
local V0 = {queueLuaCommand = function(_, q) assert(loadstring(q)) sent[#sent + 1] = q if q:find("subscribe") then LAST = q end end, getJBeamFilename = function() return "x" end}
be = {getPlayerVehicleID = function() return 1 end, getObjectCount = function() return 1 end}
function getObjectByID() return V0 end
function getPlayerVehicle() return V0 end
VariableRegistry = {get = function() return "60" end}
simTimeAuthority = {get = function() return 1 end, getPause = function() return false end}
core_environment = setmetatable({}, {__index = function() return function() return 1 end end})
core_camera = {getActiveCamName = function() return "orbit" end, getFovDeg = function() return 60 end}
map = {objects = {[1] = {name = "a"}, [2] = {name = "b"}}, getMap = function() return {nodes = {n1 = {}}} end}
extensions = {}
tableFindKey = nop_

debugHudFredjt = require("ge/extensions/debugHudFredjt")
local H = debugHudFredjt
H.onExtensionLoaded()
local dbg = H.debug()
local function frame(val, n)
  for _ = 1, n or 3 do
    frameN = frameN + 1
    H.onUpdate(1 / 60, 1 / 60)
    assert(wins == 0 and kids == 0, "window left open")
    if LAST then
      local g, list = LAST:match("subscribe%((%d+),[^,]+,{(.*)}%)")
      local t, i = {}, 0
      for q in list:gmatch('"([^"]+)"') do i = i + 1 t[i] = val(q, i) end
      H.rx(1, tonumber(g), t)
    end
  end
end
local k = 0
local kinds = {
  normal = function(q) k = k + 1 if q:find("Mode") or q:find("gear$") or q:find("Flag") then return "x" end return math.sin(k / 50) * 100 end,
  nothing = function() return nil end,
  flat = function() return 0 end,
  driving = function(q) return ({["car/rpm"] = 6700, ["car/redline"] = 6800, ["car/limiter"] = 6800, ["car/revScale"] = 6800, ["car/engineKind"] = "combustion", ["car/gear"] = 3, ["car/damageList"] = "body.FL=0.05;engine.radiatorLeak=1;wheels.tireFL=1;wheels.brakeOverHeatRR=0.5;powertrain.wheelaxleFR=1;engine.coolantOverheating=1"})[q] or 0.5 end,
  electric = function(q) return ({["car/engineKind"] = "electric", ["car/maxPower"] = 150000, ["car/enginePower"] = -20000, ["car/gear"] = "D", ["car/batteryShare"] = 0.05})[q] end,
  words = function(q, i) if i % 3 == 0 then return true elseif i % 3 == 1 then return "text" end return 1e9 end
}
local metas = {
  {corner = {"FL", "FR", "RL", "RR"}, wheels = {"FL"}, powertrain = {"mainEngine", "gearbox"}, tanks = {"mainTank"}, controllers = {}, curve = {{0, 0, 0}, {1000, 100, 9000}, {6000, 80, 50000}}},
  {corner = {}, wheels = {}, powertrain = {}, tanks = {}, controllers = {}, curve = {}},
  {corner = {"a", "b", "c", "d", "e", "f", "g", "h"}, wheels = {}, powertrain = {"m1", "m2"}, tanks = {}, controllers = {}, curve = {{0, 0, 0}}}
}
-- sliders: a click types, a drag slides
do
  local V, f = dbg.V or require("ge/debugHudFredjt/view"), {[0] = 50}
  local down, drag, active, act, to, text = false, false, false, false, nil, nil
  local keep = {im.SliderFloat, im.InputText, im.IsMouseDown, im.IsMouseDragging, im.IsItemActive, im.IsItemActivated, im.IsItemDeactivatedAfterEdit}
  local ended = false
  im.SliderFloat = function(_, p) text = nil if to then p[0] = to return true end return false end
  im.InputText = function(_, b) text = b return false end
  im.IsMouseDown, im.IsMouseDragging, im.IsItemActive, im.IsItemActivated, im.IsItemDeactivatedAfterEdit = function() return down end, function() return drag end, function() return active end, function() return act end, function() return ended end
  local function step() frameN = frameN + 1 return V.slider("t", "T", f, 5, 155, "%.0f", 0, 1000) end
  local function click() down, act, to = true, true, 90 local c, d = step() assert(not c and not d and f[0] == 50, "a press must not move it") act = false step() down, to, ended = false, nil, true c, d = step() ended = false assert(not c and not d and f[0] == 50) step() assert(text, "no text box") active = true step() end
  local function enter(s) if s then text.s = s end active = false local c, d = step() step() assert(not text, "text box still open") return c, d end
  for _, q in ipairs({{"42.5", 42.5}, {"1,5", 1.5}, {"2000", 1000}, {"-3", 0}, {" 60 mph", 60}}) do f[0] = 50 click() local c, d = enter(q[1]) assert(c and d and f[0] == q[2], q[1] .. " gave " .. f[0]) end
  for _, s in ipairs({"", "abc", "nan", "inf", "1.2.3", "50"}) do f[0] = 50 click() assert(not enter(s) and f[0] == 50, s) end
  f[0] = 50 down, act, to = true, true, 51 step() act, drag, to = false, true, 90 assert(step() and f[0] == 90, "a drag must move it") to, down, ended = nil, false, true local c, d = step() assert(d) ended, drag = false, false step() assert(not text, "a drag must not open the text box")
  f[0] = 50 click() frameN = frameN + 5 step() assert(not text, "left open after its window closed")
  im.SliderFloat, im.InputText, im.IsMouseDown, im.IsMouseDragging, im.IsItemActive, im.IsItemActivated, im.IsItemDeactivatedAfterEdit = unpack(keep)
end
H.toggle()
local n = 0
local presets = require("ge/debugHudFredjt/presets")
for _, m in ipairs(metas) do
  H.meta(1, m)
  for _, p in ipairs(presets) do
    for _, f in pairs(kinds) do dbg.D.clearHistory() H.setLayout(p.name) combos = false frame(f, 40) n = n + 1 end
  end
end
H.meta(1, metas[1])
-- every panel's settings, every kind, while arranging
H.toggleEdit()
im.IsMouseClicked = function(b) return b == 1 end
for _, p in ipairs(presets) do H.setLayout(p.name)
  for i = 1, #dbg.K.kinds do
    for _, q in ipairs(H.debug().layout.panels) do q.kind = dbg.K.kinds[i][1] q.items = q.items or {} end
    mouse = vec(30 + i * 30, 200) frame(kinds.normal, 4) n = n + 1
  end
end
im.IsMouseClicked = no
H.debug().K.hover = nil
-- "Shows as": every panel in every general style shows all of its values; a special style is only there on its own panel
do
  local K, seen, old = dbg.K, {}, im.ImDrawList_AddText1
  im.ImDrawList_AddText1 = function(dl, at, c, str) seen[#seen + 1] = str return old(dl, at, c, str) end
  H.toggleEdit()
  local want = {cluster = 1, map = 1, damage = 1, controls = 1, toasts = 2, tasks = 1, keys = 1, curve = 1, timers = 1, messages = 2, ai = 1}
  local done = 0
  for _, preset in ipairs(presets) do
    H.setLayout(preset.name)
    local all = H.debug().layout.panels
    for i = #all, 1, -1 do all[i].title = "T" end
    local keepAll = {} for i, p in ipairs(all) do keepAll[i] = p end
    for _, p in ipairs(keepAll) do
      for i = #all, 1, -1 do all[i] = nil end all[1] = p
      local first = p.kind
      local styles = K.stylesOf(p)
      assert(#styles == 7 + (K.hasItems[first] and 0 or want[first]), first .. " has " .. #styles .. " styles")
      for _, feed in ipairs({"normal", "words", "nothing"}) do
        for _, st in ipairs(styles) do
          K.become(p, st[1]) seen = {} frame(kinds[feed], 4)
          if K.hasItems[st[1]] then
            local t = "\n" .. table.concat(seen, "\n")
            assert(#p.items > 0 and not t:find("Nothing to show") and not t:find("has none of"), first .. " as " .. st[1] .. " is empty")
            for _, it in ipairs(p.items) do local label = it.label or dbg.C.describe(it.id).label
              assert(t:lower():find(label:sub(1, 3):lower(), 1, true) or #p.items == 1 and it.id:find("*", 1, true) and t:find("FL", 1, true), first .. " as " .. st[1] .. " does not show " .. label .. " (" .. feed .. ")") end
          end
          done = done + 1
        end
      end
      K.become(p, first) assert(p.kind == first)
      assert(#K.stylesOf(p) == #styles)
    end
  end
  im.ImDrawList_AddText1 = old
  H.toggleEdit() for f in pairs(files) do if f:find("/layouts/") then files[f] = nil end end
  print(done .. " panels in every style they offer")
end
-- buttons of the settings and the bar
for _, b in ipairs({"Add a value", "Remove value", "Move up", "Copy this panel", "Remove this panel", "Clear graphs", "Settings", "New layout", "Copy layout", "Cancel", "Undo my changes"}) do
  H.setLayout("Driving") for f in pairs(files) do if f:find("Engine") then files[f] = nil end end H.setLayout("Engine") im.IsMouseClicked = function(x) return x == 1 end frame(kinds.normal, 1) im.IsMouseClicked = no press = b frame(kinds.normal, 1) press = nil frame(kinds.normal, 2) n = n + 1
  local hit = false for l in pairs(pressed) do if l:find(b, 1, true) then hit = true end end assert(hit, "never saw the button " .. b)
end
-- the browser
H.toggleEdit() H.setLayout("Driving") H.find() tabN = 1 frame(kinds.normal, 5)
tabN = 1 press = "Add##v:car/rpm" local before = #H.debug().layout.panels frame(kinds.normal, 1) press = nil assert(#H.debug().layout.panels == before + 1, "value not added") frame(kinds.normal, 3)
tabN = 2 frame(kinds.normal, 40)
local req = tonumber(sent[#sent]:match("children%((%d+)")) or tonumber(table.concat(sent, "\n"):match(".*children%((%d+)"))
H.browsed(1, req, 3, {{"electrics", "t", 20}, {"a", "n", 3}, {"b", "o", "cdata"}, {"c", "s"}, {"f", "f", 2}}) frame(kinds.normal, 2)
tabN = 3 frame(kinds.normal, 40) press = "Open##1" frame(kinds.normal, 1) press = nil frame(kinds.normal, 3)
-- messages, switching, saving
H.setLayout("Driving") frame(function(q) return q == "car/damageList" and "drivingDynamics.systemStateDegraded=1" or nil end, 3) assert(not dbg.Drive.damageShown(), "driver aids are not damage")
H.button(1, "a", "Diff", "#FF8800", nil, "x()", false) H.button(1, "b", "ui.some.key", nil, 0.5, "y()", false) H.button(1, "a", nil, nil, nil, nil, true) frame(kinds.driving, 3)
guihooks.trigger("Message", {msg = {txt = "Hello {{who}}", context = {who = "you"}}, ttl = 5, category = "c"}) guihooks.message("old style", 3, "d") guihooks.trigger("toastrMsg", {title = "T", msg = "M"})
guihooks.trigger("ScenarioFlashMessage", {{"GO!", 2, "", true}}) guihooks.trigger("SetTasklistHeader", {label = "Do it"}) guihooks.trigger("SetTasklistTask", {id = 1, label = "First", done = true}) guihooks.trigger("setActionsForLegend", {actions = {{action = "x", control = "ctrl-r", label = "Reload"}}})
frame(kinds.driving, 3) assert(dbg.Drive.toastsShown() and dbg.Drive.tasksShown() and dbg.Drive.keysShown() and dbg.Drive.damageShown()) assert(dbg.D.messages[1].text == "Hello you", dbg.D.messages[1].text) assert(mapCalls > 0)
guihooks.trigger("Message", {category = "c", clear = true}) guihooks.trigger("ClearTasklist") frame(kinds.normal, 2) assert(not dbg.Drive.tasksShown())
do local h0 = mapHidden H.setLayout("Engine") frame(kinds.normal, 2) assert(mapHidden > h0, "map left behind") end dbg.D.messages = {}
H.message("plain {{name}} text", {name = "FL"}, 5, "x") H.setLayout("Testing") frame(kinds.normal, 3) assert(dbg.D.messages[1].text == "plain FL text")
H.onVehicleSpawned(1) H.onVehicleSwitched() H.onVehicleDestroyed(1) frame(kinds.normal, 5)
for i = 1, 8 do H.nextLayout() frame(kinds.normal, 2) end
ui_router = {getCurrent = function() return {request = {name = "pause"}} end} local c0 = calls frame(kinds.normal, 5) assert(calls == c0, "drawn over a menu") ui_router = {getCurrent = function() return {request = {name = "play"}} end} frame(kinds.normal, 2) assert(calls > c0, "not drawn while driving")
H.toggle() frame(kinds.normal, 2) H.onExtensionUnloaded()
print(n .. " screens drawn, " .. calls .. " drawing calls checked")
