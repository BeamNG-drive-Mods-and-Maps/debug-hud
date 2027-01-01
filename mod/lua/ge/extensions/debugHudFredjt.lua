-- Debug HUD: one customizable HUD with graphs and live values, drawn the way the World Editor draws its panels.
-- Author: Trent Tanchin. MIT license.
local M = {}
M.dependencies = {"ui_imgui"}

for _, n in ipairs({"catalog", "data", "view", "drive", "panels", "browser", "presets"}) do package.loaded["ge/debugHudFredjt/" .. n] = nil end
package.loaded["debugHudFredjtPaths"] = nil
local im = ui_imgui
local C = require("ge/debugHudFredjt/catalog")
local D = require("ge/debugHudFredjt/data")
local V = require("ge/debugHudFredjt/view")
local K = require("ge/debugHudFredjt/panels")
local Drive = require("ge/debugHudFredjt/drive")
local B = require("ge/debugHudFredjt/browser")
local presets = require("ge/debugHudFredjt/presets")
local max, min, floor, abs = math.max, math.min, math.floor, math.abs

local DIR = "/settings/debugHudFredjt/"
local CONFIG, LAYOUTS = DIR .. "config.json", DIR .. "layouts/"
local cfg = {visible = false, layout = "Driving", textScale = 1, opacity = 0.85, rate = 0, units = "game", unitOf = {}, hideApps = true}
local layout                 -- the one on screen: {name=, panels={}}
local names = {}             -- all layout names, ready-made ones first
local edit = false
local place = {}             -- panel -> true: put its window where the layout says
local dirtyAt                -- when something changed that has to be saved
local view = {x = 0, y = 0, w = 1920, h = 1080}
local setup                  -- panel whose settings are open
local settingsOpen = im.BoolPtr(false)
local appsHidden = false
local nameBuf, nameFor
local shot                   -- time of the last change of the view size
local lastError

---------------------------------------------------------------- files
local function builtin(name) for _, p in ipairs(presets) do if p.name == name then return p end end end
local function fileOf(name) return LAYOUTS .. name:gsub("[^%w%-_ ]", "_") .. ".json" end
local function listLayouts()
  names = {}
  local seen = {}
  for _, p in ipairs(presets) do names[#names + 1] = p.name seen[p.name] = true end
  local own = {}
  for _, f in ipairs(FS:findFiles(LAYOUTS, "*.json", 0, false, false)) do
    local j = jsonReadFile(f)
    if j and j.name and not seen[j.name] then own[#own + 1] = j.name seen[j.name] = true end
  end
  table.sort(own)
  for _, n in ipairs(own) do names[#names + 1] = n end
end
local function saveConfig() jsonWriteFile(CONFIG, cfg, true) end
local function saveLayout()
  dirtyAt = nil
  if layout then jsonWriteFile(fileOf(layout.name), layout, true) end
end
local function changed() dirtyAt = D.clock() end
local nextId = 0
local function newId() nextId = nextId + 1 return string.format("%x%x", os.time() % 0xffffff, nextId + math.random(0, 0xfff) * 256) end

local function loadLayout(name)
  if dirtyAt then saveLayout() end
  local j = FS:fileExists(fileOf(name)) and jsonReadFile(fileOf(name)) or nil
  if not (j and type(j.panels) == "table") then
    local b = builtin(name) or presets[1]
    j = {name = b.name, panels = deepcopy(b.panels)}
  end
  for _, p in ipairs(j.panels) do p.id = p.id or newId() place[p.id] = true end
  layout = j
  setup = nil
  cfg.layout = j.name
  K.axes = {}
  K.forgetColumns()
  D.refresh()
  saveConfig()
end

local function units()
  if cfg.units == "us" then C.setSystem(true) elseif cfg.units == "metric" then C.setSystem(false) else C.fromGame() end
  for q, u in pairs(cfg.unitOf) do
    for i, x in ipairs(C.units[q] or {}) do if x[1] == u then C.pref[q] = i end end
  end
end

---------------------------------------------------------------- changing the layout
local function addPanel(t)
  t.id = newId()
  t.w, t.h = t.w or 0.225, t.h or 0.25
  -- a free spot: side columns first, then the middle
  local function free(x, y)
    for _, p in ipairs(layout.panels) do
      if x < p.x + p.w - 0.01 and p.x < x + t.w - 0.01 and y < p.y + p.h - 0.01 and p.y < y + t.h - 0.01 then return false end
    end
    return true
  end
  for _, x in ipairs({0, 1 - t.w, 0.225, 0.55, 0.387}) do
    for y = (x > 0 and x + t.w < 0.999) and 0.05 or 0, 1 - t.h + 0.001, 0.05 do -- the bar is at the top in the middle
      if not t.x and free(x, y) then t.x, t.y = x, y end
    end
  end
  if not t.x then t.x, t.y = 0.5 - t.w / 2, 0.06 + (#layout.panels % 8) * 0.03 end
  layout.panels[#layout.panels + 1] = t
  place[t.id] = true
  changed()
  return t
end
local function removePanel(p)
  for i, q in ipairs(layout.panels) do if q == p then table.remove(layout.panels, i) break end end
  if setup == p then setup = nil end
  changed()
end
local function addItem(id, where)
  local i = C.describe(id)
  for _, p in ipairs(layout.panels) do
    if p.id == where then
      p.items = p.items or {}
      p.items[#p.items + 1] = {id = id}
      K.touch(p)
      changed()
      return
    end
  end
  local who = i.who and not id:find("*", 1, true) and i.who .. " " or ""
  local kind = where == "gauge" and "gauge" or where == "tiles" and "tiles" or where == "values" and "values" or where == "wheels" and "wheels" or "graph"
  addPanel({kind = kind, title = who .. i.label, h = kind == "values" and 0.1 or kind == "tiles" and 0.1 or 0.22, w = kind == "gauge" and 0.13 or nil, items = {{id = id}}})
end
B.add = addItem
B.targets = function()
  local l = {{"graph", "A new graph"}, {"tiles", "A new big number"}, {"values", "A new list of numbers"}, {"gauge", "A new dial"}}
  for _, p in ipairs(layout and layout.panels or {}) do
    if K.hasItems[p.kind] then l[#l + 1] = {p.id, "Panel: " .. (p.title or K.kindName[p.kind])} end
  end
  return l
end

---------------------------------------------------------------- settings of one panel
local function combo(label, list, cur, fn)
  local n = tostring(cur)
  for _, q in ipairs(list) do if q[1] == cur then n = q[2] end end
  if im.BeginCombo(label, n) then
    for _, q in ipairs(list) do if im.Selectable1(q[2], q[1] == cur) then fn(q[1]) end end
    im.EndCombo()
  end
end
local editBuf = {}
local function inputText(label, key, value, fn)
  local b = editBuf[key]
  if not b then b = im.ArrayChar(128, value or "") editBuf[key] = b end
  if im.InputText(label, b, 128) then fn(ffi.string(b)) end
end
local function number(label, key, value, fn)
  -- a number that may be left empty
  inputText(label, key, value and string.format("%g", value) or "", function(s) fn(tonumber(s)) end)
end
local depth = 0 -- windows opened and not yet closed
local function begin(...) depth = depth + 1 return im.Begin(...) end
local function finish() depth = depth - 1 im.End() end
local function trace(e) return debug.traceback(tostring(e), 2) end -- where it happened, for the log
local function report(e)
  lastError = "Something in the Debug HUD failed; the game's log has the details"
  if M.loggedError ~= e then M.loggedError = e log("E", "debugHud", tostring(e)) end
end
local function panelSetup(p)
  local s = V.size
  im.SetNextWindowSize(V.vec(s * 30, s * 34), im.Cond_FirstUseEver)
  im.SetNextWindowPos(V.vec(view.x + view.w * 0.36, view.y + view.h * 0.15), im.Cond_FirstUseEver)
  local o = im.BoolPtr(true)
  im.SetNextWindowBgAlpha(0.96)
  if begin("Panel settings###dbgHudSetup", o, im.WindowFlags_NoDocking) then
    V.newWindow()
    im.PushItemWidth(s * 14)
    inputText("Title", p.id .. "title", p.title, function(x) p.title = x changed() end)
    combo("Shows as", K.stylesOf(p), p.kind, function(k) K.become(p, k) editBuf = {} changed() end)
    local f = im.FloatPtr(p.text or 1)
    if V.slider(p.id .. "text", "Text size", f, 0.6, 2.5, "%.2f") then p.text = f[0] changed() end
    f[0] = p.opacity or cfg.opacity
    if V.slider(p.id .. "opacity", "Background", f, 0, 1, "%.2f") then p.opacity = f[0] changed() end
    if p.kind == "graph" or p.kind == "xy" then
      combo(p.kind == "graph" and "Time shown" or "Trail", {{2, "2 seconds"}, {5, "5 seconds"}, {10, "10 seconds"}, {20, "20 seconds"}, {30, "30 seconds"}, {60, "1 minute"}, {120, "2 minutes"}, {300, "5 minutes"}, {600, "10 minutes"}}, p.range or (p.kind == "graph" and 30 or 5), function(x) p.range = x changed() end)
    end
    if p.kind == "graph" then
      combo("Scale", {{"usual", "Usual range, grows when needed"}, {"fit", "Fit to what is on show"}, {"fixed", "Fixed (set below for each value)"}}, p.axis or "usual", function(x) p.axis = x K.axes = {} changed() end)
      combo("Line", {{1, "Thin"}, {2, "Normal"}, {3, "Thick"}, {4, "Very thick"}}, p.thick or 2, function(x) p.thick = x changed() end)
    end
    if p.kind == "xy" then
      local l = {{"speed", "Speed of the car"}}
      for _, it in ipairs(p.items or {}) do if it.id ~= "v:car/speed" then l[#l + 1] = {it.id, it.label or C.describe(it.id).label} end end
      local a = K.across(p)
      combo("Runs across", l, a and a.id ~= "v:car/speed" and a.id or "speed", function(x) p.across = x changed() end)
    end
    if p.kind == "values" or p.kind == "tiles" or p.kind == "gauge" or p.kind == "wheels" then
      combo("Columns", {{0, "Automatic"}, {1, "1"}, {2, "2"}, {3, "3"}, {4, "4"}}, p.columns or 0, function(x) p.columns = x > 0 and x or nil changed() end)
    end
    if p.kind == "values" then
      local b = im.BoolPtr(p.peaks or false)
      if im.Checkbox("Lowest and highest so far", b) then p.peaks = b[0] changed() end
      b[0] = p.bars ~= false
      if im.Checkbox("Bars", b) then p.bars = b[0] changed() end
      b[0] = p.ranges ~= false
      if im.Checkbox("Write how far each bar reaches", b) then p.ranges = b[0] changed() end
    end
    if Drive.when[p.kind] then
      local b = im.BoolPtr(p.always or false)
      if im.Checkbox("Show it even when there is nothing to report", b) then p.always = b[0] or nil changed() end
    end
    im.PopItemWidth()
    if K.hasItems[p.kind] then
      im.SeparatorText("Values")
      if im.Button("Add a value") then B.show(p.id) end
      local del, up
      for i, it in ipairs(p.items or {}) do
        local d = C.describe(it.id)
        local key = p.id .. i .. it.id
        im.PushID1(key)
        if im.TreeNodeEx1((d.who and not it.id:find("*", 1, true) and d.who .. " " or "") .. (it.label or d.label) .. "###item", 0) then
          V.say((it.id:sub(3)), V.ink2)
          im.PushItemWidth(s * 12)
          inputText("Name", key .. "l", it.label or d.label, function(x) it.label = x ~= "" and x ~= d.label and x or nil K.touch(p) changed() end)
          combo("Measures", C.quantityNames, it.q or d.q, function(x) it.q, it.unit = x, nil K.touch(p) K.axes = {} changed() end)
          local ul = {{0, "As in the HUD settings (" .. C.unit(it.q or d.q)[1] .. ")"}}
          for n, u in ipairs(C.units[it.q or d.q] or {}) do if u[1] ~= "" and not (n == 2 and u[1] == C.units[it.q or d.q][1][1]) then ul[#ul + 1] = {n, u[1]} end end
          combo("Unit", ul, it.unit or 0, function(x) it.unit = x > 0 and x or nil K.touch(p) K.axes = {} changed() end)
          combo("Decimals", {{-1, "Automatic"}, {0, "0"}, {1, "1"}, {2, "2"}, {3, "3"}, {4, "4"}}, it.dec or -1, function(x) it.dec = x >= 0 and x or nil K.touch(p) changed() end)
          local u = C.unit(it.q or d.q, it.unit)
          local function lim(label, f2)
            local cur = it[f2] == nil and d[f2] or it[f2]
            number(label .. (u[1] ~= "" and " (" .. u[1] .. ")" or ""), key .. f2 .. u[1], cur and cur * u[2] + u[3], function(x) it[f2] = x and (x - u[3]) / u[2] or nil K.touch(p) K.axes = {} changed() end)
          end
          lim("Scale from", "lo")
          lim("Scale to", "hi")
          lim("Yellow from", "warn")
          lim("Red from", "crit")
          im.PopItemWidth()
          im.TextUnformatted("Color")
          for n, c in ipairs(V.series) do
            im.SameLine()
            if im.ColorButton("##c" .. n, V.vec4(c), 0, V.vec(s * 1.2, s * 1.2)) then it.color = c K.touch(p) changed() end
          end
          if i > 1 then if im.Button("Move up") then up = i end im.SameLine() end
          if im.Button("Remove value") then del = i end
          im.TreePop()
        end
        im.PopID()
      end
      if del then table.remove(p.items, del) editBuf = {} K.touch(p) changed() end
      if up then p.items[up], p.items[up - 1] = p.items[up - 1], p.items[up] editBuf = {} K.touch(p) changed() end
    end
    im.Separator()
    if im.Button("Copy this panel") then
      local q = deepcopy(p)
      q.x, q.y = nil, nil
      setup = addPanel(q)
    end
    im.SameLine()
    if im.Button("Remove this panel") then removePanel(p) end
  end
  finish()
  if not o[0] then setup = nil editBuf = {} end
end

---------------------------------------------------------------- settings of the HUD
local function hudSettings()
  local s = V.size
  im.SetNextWindowSize(V.vec(s * 28, s * 32), im.Cond_FirstUseEver)
  im.SetNextWindowPos(V.vec(view.x + view.w * 0.36, view.y + view.h * 0.15), im.Cond_FirstUseEver)
  im.SetNextWindowBgAlpha(0.96)
  if begin("HUD settings###dbgHudSettings", settingsOpen, im.WindowFlags_NoDocking) then
    V.newWindow()
    im.PushItemWidth(s * 13)
    local f = im.FloatPtr(cfg.textScale)
    local moved, done = V.slider("hudtextScale", "Text size", f, 0.6, 2.5, "%.2f")
    if moved then cfg.textScale = f[0] end
    if done then saveConfig() end
    f[0] = cfg.opacity
    moved, done = V.slider("hudopacity", "Background", f, 0, 1, "%.2f")
    if moved then cfg.opacity = f[0] end
    if done then saveConfig() end
    combo("Readings", {{0, "Every frame"}, {1 / 30, "30 a second"}, {0.1, "10 a second"}}, cfg.rate, function(x) cfg.rate = x D.rate = x D.refresh() saveConfig() end)
    local b = im.BoolPtr(cfg.hideApps)
    if im.Checkbox("Hide the game's own UI apps while this HUD is on", b) then cfg.hideApps = b[0] saveConfig() end
    im.SeparatorText("Units")
    combo("All units", {{"game", "As in the game's options"}, {"us", "American"}, {"metric", "Metric"}}, cfg.units, function(x) cfg.units = x cfg.unitOf = {} units() K.axes = {} saveConfig() end)
    for _, q in ipairs(C.quantityNames) do
      local l, seen = {}, {}
      for _, u in ipairs(C.units[q[1]]) do if not seen[u[1]] then seen[u[1]] = true l[#l + 1] = {u[1], u[1]} end end
      if #l > 1 then combo((q[2]:gsub(" %(.*", "")), l, C.unit(q[1])[1], function(x) cfg.unitOf[q[1]] = x units() K.axes = {} saveConfig() end) end
    end
    im.PopItemWidth()
    im.SeparatorText("Keys")
    V.say("Ctrl+H shows or hides the HUD. Ctrl+J arranges or locks the panels. These and a key for the next layout can be set in the game under Options, Controls: look for \"Debug HUD\".", V.ink2, true)
  end
  finish()
end

---------------------------------------------------------------- bar at the top
local function bar()
  local s = V.size
  im.SetNextWindowPos(V.vec(view.x + view.w / 2, view.y + 2), im.Cond_Always, V.vec(0.5, 0))
  im.SetNextWindowBgAlpha(edit and 0.95 or 0.6)
  local fl = im.WindowFlags_NoTitleBar + im.WindowFlags_NoResize + im.WindowFlags_NoMove + im.WindowFlags_AlwaysAutoResize + im.WindowFlags_NoDocking + im.WindowFlags_NoSavedSettings + im.WindowFlags_NoFocusOnAppearing + im.WindowFlags_NoNav
  if begin("##dbgHudBar", nil, fl) then
    V.newWindow()
    if not cfg.visible then
      if im.SmallButton("Debug HUD") then M.toggle() end
      im.tooltip("Show the Debug HUD (Ctrl+H)")
    else
      im.SetNextItemWidth(s * 11)
      if im.BeginCombo("##layout", layout.name) then
        for _, n in ipairs(names) do if im.Selectable1(n, n == layout.name) then loadLayout(n) end end
        im.EndCombo()
      end
      im.SameLine()
      if im.Button("Find a value") then B.open[0] = not B.open[0] end
      im.SameLine()
      if im.Button(edit and "Done" or "Arrange") then M.toggleEdit() end
      im.SameLine()
      if im.Button("Clear graphs") then D.clearHistory() K.forgetColumns() K.axes = {} K.timers.reset() end
      im.SameLine()
      if im.Button("Settings") then settingsOpen[0] = not settingsOpen[0] end
      im.SameLine()
      if im.Button("Hide") then M.toggle() end
      im.SameLine()
      V.say("Hold Ctrl or Alt for keys", V.ink2)
      if edit then
        if im.Button("Add a panel") then im.OpenPopup("##add") end
        if im.BeginPopup("##add") then
          for _, k in ipairs(K.kinds) do
            if im.Selectable1(k[2]) then
              local p = addPanel({kind = k[1], title = k[2], items = k[1] == "wheels" and {{id = "v:corner/*/brakeSurfaceTemp"}} or {}})
              if K.hasItems[k[1]] then setup = p editBuf = {} end
            end
          end
          im.EndPopup()
        end
        im.SameLine()
        if im.Button("New layout") then nameBuf, nameFor = im.ArrayChar(64, ""), "new" end
        im.SameLine()
        if im.Button("Copy layout") then nameBuf, nameFor = im.ArrayChar(64, layout.name .. " 2"), "copy" end
        im.SameLine()
        if builtin(layout.name) then
          if im.Button("Undo my changes to this layout") then
            dirtyAt = nil
            if FS:fileExists(fileOf(layout.name)) then FS:removeFile(fileOf(layout.name)) end
            loadLayout(layout.name)
          end
        elseif im.Button("Delete this layout") then im.OpenPopup("##del") end
        if im.BeginPopup("##del") then
          im.TextUnformatted("Delete \"" .. layout.name .. "\" for good?")
          if im.Button("Delete it") then
            dirtyAt = nil
            FS:removeFile(fileOf(layout.name))
            loadLayout("Driving")
            listLayouts()
            im.CloseCurrentPopup()
          end
          im.SameLine()
          if im.Button("Keep it") then im.CloseCurrentPopup() end
          im.EndPopup()
        end
        if nameFor then
          im.SetNextItemWidth(s * 14)
          im.InputTextWithHint("##name", "Name of the layout", nameBuf, 64)
          im.SameLine()
          local n = ffi.string(nameBuf):gsub("^%s+", ""):gsub("%s+$", "")
          local taken = n == ""
          for _, x in ipairs(names) do if fileOf(x):lower() == fileOf(n):lower() then taken = true end end
          im.BeginDisabled(taken)
          if im.Button("Make it") then
            if dirtyAt then saveLayout() end
            local t = {name = n, panels = nameFor == "copy" and deepcopy(layout.panels) or {}}
            for _, p in ipairs(t.panels) do p.id = newId() end
            jsonWriteFile(fileOf(n), t, true)
            listLayouts()
            loadLayout(n)
            nameFor = nil
          end
          im.EndDisabled()
          im.SameLine()
          if im.Button("Cancel") then nameFor = nil end
        end
        im.TextUnformatted("Drag a title to move, an edge to resize. Right-click a panel for its settings.")
      end
      if lastError then V.say(lastError, V.warn) end
    end
  end
  finish()
end

---------------------------------------------------------------- panels as windows
local locked = im.WindowFlags_NoTitleBar + im.WindowFlags_NoResize + im.WindowFlags_NoMove + im.WindowFlags_NoScrollbar + im.WindowFlags_NoSavedSettings + im.WindowFlags_NoFocusOnAppearing + im.WindowFlags_NoNav + im.WindowFlags_NoDocking + im.WindowFlags_NoCollapse + im.WindowFlags_NoBringToFrontOnFocus
local free = im.WindowFlags_NoScrollbar + im.WindowFlags_NoSavedSettings + im.WindowFlags_NoFocusOnAppearing + im.WindowFlags_NoNav + im.WindowFlags_NoDocking + im.WindowFlags_NoCollapse
local content = {} -- panel id -> height of what was drawn, for scrolling
local function snap(a, size, lines, room)
  -- edges of the screen and of other panels attract
  for _, l in ipairs(lines) do
    if abs(a - l) < 7 then return l end
    if abs(a + size - l) < 7 then return l - size end
  end
  return a
end
local function panel(p)
  local when = Drive.when[p.kind]
  if when and p.always ~= true and not edit and not when() then return end
  local px, py, pw, ph = view.x + p.x * view.w, view.y + p.y * view.h, p.w * view.w, p.h * view.h
  if place[p.id] or not edit then
    im.SetNextWindowPos(V.vec(floor(px + 0.5), floor(py + 0.5)), im.Cond_Always)
    im.SetNextWindowSize(V.vec(floor(pw + 0.5) - 2, floor(ph + 0.5) - 2), im.Cond_Always)
    place[p.id] = nil
  end
  im.SetNextWindowBgAlpha(p.opacity or cfg.opacity)
  V.size = V.base * (p.text or 1)
  local o = im.BoolPtr(true)
  local title = (p.title and p.title ~= "" and p.title or K.kindName[p.kind] or "Panel")
  local bare = p.title == ""
  local vis = begin(title .. "###dbgHudP" .. p.id, edit and o or nil, edit and free or locked)
  if vis then
    V.newWindow()
    local dl = im.GetWindowDrawList()
    p.hovered = nil
    if im.IsWindowHovered(im.HoveredFlags_ChildWindows) then
      K.hover = p.id
      if edit and im.IsMouseClicked(1) then setup = p editBuf = {} end
    end
    local c = im.GetCursorScreenPos()
    local a = im.GetContentRegionAvail()
    local x, y, w, h = c.x, c.y, a.x, a.y
    if not edit and not bare then
      V.text(dl, x, y - 2, V.fit(title, V.size * 1.05, w), V.ink, V.size * 1.05)
      y, h = y + V.size * 1.35, h - V.size * 1.35
      im.SetCursorScreenPos(V.vec(x, y))
      im.Dummy(V.vec(1, 1))
    end
    if w > 20 and h > 10 then
      local hov = K.hover == p.id and im.IsWindowHovered()
      local q = p
      q.hovered = hov or nil
      local ok, r = xpcall(K.draw[p.kind] or K.values, trace, q, dl, x, y, w, h)
      q.hovered = nil
      if not ok then
        report(r)
      elseif type(r) == "number" and r > h + 2 then
        -- longer than the panel: make it known, so that the window scrolls with the wheel
        im.SetCursorScreenPos(V.vec(x, y + r))
        im.Dummy(V.vec(1, 1))
      end
    end
    if edit then
      local wp, ws = im.GetWindowPos(), im.GetWindowSize()
      if not im.IsMouseDown(0) then
        if p.moving then
          -- let go: snap, then remember
          p.moving = nil
          local xs, ys = {view.x, view.x + view.w}, {view.y, view.y + view.h}
          for _, r in ipairs(layout.panels) do
            if r ~= p then
              xs[#xs + 1], xs[#xs + 2] = view.x + r.x * view.w, view.x + (r.x + r.w) * view.w
              ys[#ys + 1], ys[#ys + 2] = view.y + r.y * view.h, view.y + (r.y + r.h) * view.h
            end
          end
          local w2, h2 = ws.x + 2, ws.y + 2
          local x2 = max(view.x - w2 + 60, min(view.x + view.w - 60, snap(wp.x, w2, xs)))
          local y2 = max(view.y, min(view.y + view.h - 40, snap(wp.y, h2, ys)))
          p.x, p.y, p.w, p.h = (x2 - view.x) / view.w, (y2 - view.y) / view.h, w2 / view.w, h2 / view.h
          place[p.id] = true
          changed()
        end
      elseif abs(wp.x - px) > 1.5 or abs(wp.y - py) > 1.5 or abs(ws.x + 2 - pw) > 1.5 or abs(ws.y + 2 - ph) > 1.5 then p.moving = true end
    end
  end
  if vis then V.setSize(V.base) end -- the title is written in the size that was set last
  finish()
  if edit and not o[0] then removePanel(p) end
end

---------------------------------------------------------------- what the rest of the game calls
function M.toggle()
  cfg.visible = not cfg.visible
  if not cfg.visible then
    if dirtyAt then saveLayout() end
    edit, setup = false, nil
    D.quiet()
    Drive.unlisten()
    Drive.afterPanels()
  end
  saveConfig()
end
function M.toggleEdit()
  if not cfg.visible then M.toggle() end
  edit = not edit
  for _, p in ipairs(layout.panels) do place[p.id] = true end
  if not edit then setup = nil nameFor = nil if dirtyAt then saveLayout() end end
end
function M.nextLayout()
  if not cfg.visible then return M.toggle() end
  local k = 1
  for i, n in ipairs(names) do if n == layout.name then k = i % #names + 1 end end
  loadLayout(names[k])
end
function M.setLayout(n) loadLayout(n) end
function M.find(t) B.show(t) end

M.rx, M.meta = D.rx, D.gotMeta
function M.browsed(id, r, n, l) if id == D.vehicle() then B.browsed(r, n, l) end end
function M.found(id, r, n, done, l) if id == D.vehicle() then B.found(r, n, done, l) end end
M.message = D.message
M.button = D.button

local appsAt = 0
local function apps()
  -- hide the game's own UI apps while the HUD is on, and bring them back afterward; nothing is saved in the game
  local want = cfg.visible and cfg.hideApps and getMissionFilename() ~= ""
  -- sent again each second while hidden: the game shows them again after a level change, a reload of its interface or the world editor
  if want ~= appsHidden or want and D.clock() - appsAt > 1 then
    appsHidden, appsAt = want, D.clock()
    guihooks.trigger("ShowApps", not want)
  end
end

local timer = hptimer and hptimer() or nil
local hud = 0
-- the page the game's interface is on; core_input_bindings.isMenuActive can stay on while driving
local function inMenu()
  local c = ui_router and ui_router.getCurrent and ui_router.getCurrent()
  local n = c and c.request and c.request.name
  if not n or n == "play" then return false end
  return not (ui_menuManager and ui_menuManager.getGameplayRoute and ui_menuManager.getGameplayRoute() == n)
end
local function frame(dtReal, dtSim)
  if not layout or getMissionFilename() == "" then return end
  if editor and editor.active then return end
  apps()
  if inMenu() then
    -- out of the way while one of the game's menus is open; the graphs go on
    if cfg.visible then
      for _, q in ipairs(layout.panels) do for _, it in ipairs(K.items(q)) do D.use(it.id) end end
      D.update(dtReal, dtSim)
    end
    Drive.afterPanels()
    return
  end
  if timer then timer:stopAndReset() end
  local vp = im.GetMainViewport()
  local p, s = vp.WorkPos, vp.WorkSize
  if view.x ~= p.x or view.y ~= p.y or view.w ~= s.x or view.h ~= s.y then
    view = {x = p.x, y = p.y, w = s.x, h = s.y}
    for _, q in ipairs(layout.panels) do place[q.id] = true end
  end
  -- text grows with the screen: 18 pixels on a window 1110 high
  V.base = floor(18 * cfg.textScale * max(0.7, s.y / 1110) + 0.5)
  V.size = V.base
  V.font = max(6, im.GetFontSize())
  if cfg.visible then
    Drive.listen()
    D.update(dtReal, dtSim)
    local c = D.chan["v:car/speed"]
    if c and c.on then K.timers.step(c) end
    V.screen = view
    for _, q in ipairs(shallowcopy(layout.panels)) do panel(q) end
    Drive.afterPanels()
    V.size = V.base
    if B.open[0] then
      im.SetNextWindowSize(V.vec(V.size * 40, V.size * 36), im.Cond_FirstUseEver)
      im.SetNextWindowPos(V.vec(view.x + view.w * 0.3, view.y + view.h * 0.12), im.Cond_FirstUseEver)
      im.SetNextWindowBgAlpha(0.96)
  if begin("Find a value###dbgHudFind", B.open, im.WindowFlags_NoDocking) then
        V.newWindow()
        local ok, r = pcall(B.draw)
        if not ok then report(r) end
      end
      finish()
    end
    if setup then panelSetup(setup) end
    if settingsOpen[0] then hudSettings() end
    if dirtyAt and D.clock() - dirtyAt > 1.5 then saveLayout() end
  end
  bar()
  if timer then
    hud = hud + (timer:stopAndReset() - hud) * 0.05
    D.hudMs = hud
  end
end

local failures = 0
-- an error that got out of here would stop every extension of the game that comes after this one
local function onUpdate(dtReal, dtSim)
  depth = 0
  im.PushStyleColor2(im.Col_TextDisabled, V.vec4(V.ink2)) -- the game's own is red
  local ok, e = pcall(frame, dtReal, dtSim)
  im.PopStyleColor()
  if ok then failures = max(0, failures - 0.02) return end
  while depth > 0 do finish() end
  report(e)
  failures = failures + 1
  if failures > 60 and cfg.visible then failures = 0 log("E", "debugHud", "too many errors, hiding the HUD") M.toggle() end
end

local function gone() if B.open[0] then B.forget() end end
M.onUpdate = onUpdate
M.onVehicleSwitched = function() gone() end
M.onVehicleSpawned = function(id) D.again(id) end
M.onVehicleDestroyed = function(id) if id == D.vehicle() then D.setVehicle(nil) gone() end end
M.onSettingsChanged = function() if cfg.units == "game" then units() end end
M.onClientEndMission = function() D.quiet() end
M.onExtensionLoaded = function()
  local j = jsonReadFile(CONFIG)
  if type(j) == "table" then for k, x in pairs(j) do cfg[k] = x end end
  cfg.unitOf = cfg.unitOf or {}
  D.rate = cfg.rate or 0
  units()
  listLayouts()
  loadLayout(cfg.layout)
end
M.onExtensionUnloaded = function()
  if dirtyAt then saveLayout() end
  D.quiet()
  Drive.unlisten()
  Drive.afterPanels()
  if appsHidden then guihooks.trigger("ShowApps", true) end
end
M.onSerialize = function() M.onExtensionUnloaded() return {} end
M.onDeserialized = nop
-- for tests
M.debug = function() return {cfg = cfg, layout = layout, D = D, V = V, K = K, B = B, Drive = Drive, C = C, im = im} end
return M
