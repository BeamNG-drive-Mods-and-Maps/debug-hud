-- "Find a value": everything that can be read, from the vehicle and from the game. Reading only.
local B = {}
local im = ui_imgui
local C = require("ge/debugHudFredjt/catalog")
local D = require("ge/debugHudFredjt/data")
local V = require("ge/debugHudFredjt/view")
local P = require("debugHudFredjtPaths")

B.open = im.BoolPtr(false)
B.add = nil      -- function(id, where)
B.targets = nil  -- function() -> list of {key, name}
local tab = 1
local text = im.ArrayChar(128, "")
local path = {v = "", g = ""}
local rows, total, req, asked, waiting = {}, 0, 0, -9, false
local found, looking, looked, searched
local gameSearch
local target = "graph"
local lastText, typedAt = "", 0
local common

local function str() return ffi.string(text) end
local function clearText() text = im.ArrayChar(128, "") lastText = "" end
local function tell() found, looking, gameSearch = nil, false, nil D.say("debugHudFredjtProbe.stopSearch()") end

local function ask(scope)
  req = req + 1
  asked = D.clock()
  if scope == "v" then
    D.say(string.format("debugHudFredjtProbe.children(%d,%q,%q,300)", req, path.v, found and "" or str()))
  else
    local cur = D.root
    if path.g ~= "" then cur = P.resolve(D.root, P.compile(path.g)) end
    if cur ~= nil then
      local l, n = P.children(cur, str(), 300)
      rows, total = {}, n
      for i, e in ipairs(l) do rows[i] = {e.tok, e.k, e.d} end
    else rows, total = {}, 0 end
    if path.g == "" then
      local o = {game = 1, environment = 2, vehicles = 3, settings = 4, extensions = 5, everything = 6}
      table.sort(rows, function(a, b) return (o[a[1]] or 9) < (o[b[1]] or 9) end)
    end
  end
end
function B.browsed(r, n, l) if r == req then rows, total = l, n end end
function B.found(r, n, done, l)
  if r ~= req or not found then return end
  looked = n
  for _, e in ipairs(l) do found[#found + 1] = e end
  if done then looking = false end
end
local function search(scope)
  found, looking, looked, searched = {}, true, 0, str()
  req = req + 1
  if scope == "v" then D.say(string.format("debugHudFredjtProbe.search(%d,%q,%q)", req, path.v, searched)) else
    local starts = {}
    if path.g == "" then
      for _, k in ipairs({"game", "environment", "vehicles", "settings"}) do
        local o = P.step(D.root, k)
        if o ~= nil then starts[#starts + 1] = {o, "/" .. k} end
      end
    else
      local o = P.resolve(D.root, P.compile(path.g))
      if o ~= nil then starts[1] = {o, "/" .. path.g} end
    end
    gameSearch = P.search(starts, searched, 300, 7)
    gameSearch.sent = 0
  end
end

local about = {
  car = "The whole car, in plain names", corner = "Each wheel, in plain names", electrics = "All signals in the car", powertrain = "Engine, gearbox, shafts", wheels = "Each wheel, all the game's own fields",
  tanks = "Fuel tanks and batteries", controllers = "The car's controllers", inputs = "Pedals and steering", steering = "Steering and force feedback", sensors = "g-force sensors", body = "Position, speed, size",
  nodes = "Every node", beams = "Every beam", damage = "Damage and broken parts", fire = "Fire", ai = "AI driver", graphs = "Values that scripts send to the game's own graph", jbeam = "The car as its files describe it",
  extensions = "Loaded extensions", everything = "Everything in Lua", game = "Frame rate, map, camera", environment = "Weather and time", vehicles = "All vehicles on the map", settings = "The game's settings"
}

local function addButton(id, key)
  if im.SmallButton("Add##" .. key) then B.add(id, target) end
end
local function valueText(id, k, d)
  if k == "t" then return d and (d .. " inside") or "open" end
  if k == "f" then return "function, " .. tostring(d or 0) .. " inside" end
  if k == "o" then return tostring(d) end
  if d == nil then return "no value" end
  local i = C.describe(id)
  local a, u = C.text(d, i.q)
  return u ~= "" and a .. " " .. u or a
end

local function commonTab()
  if not common then
    common = {}
    for p, i in pairs(C.info) do
      local game = p:find("^game/")
      local root, rest = p:match("^(%w+)/(.+)$")
      common[#common + 1] = {id = game and "g:" .. p or root == "corner" and "v:corner/*/" .. rest or "v:" .. p, label = i.label, group = root == "car" and "Car" or root == "corner" and "Each wheel" or "Game", q = i.q}
    end
    local o = {Car = 1, ["Each wheel"] = 2, Game = 3}
    table.sort(common, function(a, b) if a.group ~= b.group then return o[a.group] < o[b.group] end return a.label < b.label end)
  end
  local f = str():lower()
  if im.BeginChild1("##common", V.vec(0, 0), false) then
    local group
    for _, e in ipairs(common) do
      if f == "" or e.label:lower():find(f, 1, true) or e.id:lower():find(f, 1, true) then
        if e.group ~= group then
          group = e.group
          im.SeparatorText(group == "Each wheel" and "Each wheel (adds all wheels)" or group)
        end
        addButton(e.id, e.id)
        im.SameLine()
        im.TextUnformatted(e.label)
        if im.IsItemVisible() then
          local ids = D.expand(e.id) or {e.id}
          local s = {}
          for i, id in ipairs(ids) do
            local a, u = C.text(D.use(id).v, e.q)
            s[#s + 1] = (i == #ids and u ~= "") and a .. " " .. u or a
          end
          im.SameLine(im.GetWindowWidth() * 0.55)
          V.say(table.concat(s, "  "), V.ink2)
        end
      end
    end
  end
  im.EndChild()
end

local function treeTab(scope)
  local p = path[scope]
  -- where we are; every step can be pressed
  if im.SmallButton(scope == "v" and "Vehicle" or "Game") then path[scope] = "" clearText() tell() ask(scope) end
  local so = ""
  for t in p:gmatch("[^/]+") do
    so = so == "" and t or so .. "/" .. t
    im.SameLine()
    if im.SmallButton(C.words(t) .. "##" .. so) then path[scope] = so clearText() tell() ask(scope) end
  end
  local s = str()
  if s ~= "" then
    -- at the very top a name alone finds little, so look deeper without being asked
    if p == "" and #s >= 3 and not found and D.clock() - typedAt > 0.6 then search(scope) end
    if im.Button("Search everything inside for \"" .. s .. "\"") then search(scope) end
  end
  if found then
    im.SameLine()
    if im.Button("Back to the list") then tell() ask(scope) end
    im.TextUnformatted(string.format("%d found for \"%s\"%s", #found, searched, looking and string.format(", still looking (%d values so far)", looked or 0) or ""))
  elseif D.clock() - asked > 0.4 then ask(scope) end
  if im.BeginChild1("##tree", V.vec(0, 0), false) then
    local wide = im.GetWindowWidth()
    if found then
      for i, e in ipairs(found) do
        local id = scope .. ":" .. e[1]
        addButton(id, i)
        im.SameLine()
        V.say(V.fit(valueText(id, e[2], e[3]), V.size, V.size * 6), V.ink)
        im.SameLine(V.size * 9.5)
        V.say((e[1]:gsub("/", " / ")), V.ink2)
      end
    else
      for i, e in ipairs(rows) do
        local full = p == "" and e[1] or p .. "/" .. e[1]
        local id = scope .. ":" .. full
        if e[2] == "t" or e[2] == "f" and (e[3] or 0) > 0 then
          if im.SmallButton("Open##" .. i) then path[scope] = full clearText() tell() ask(scope) break end
        elseif e[2] == "n" or e[2] == "b" or e[2] == "s" then addButton(id, i)
        else V.say("  -  ", V.ink2) end
        im.SameLine(V.size * 4)
        im.TextUnformatted(e[1])
        im.SameLine(wide * 0.5)
        V.say(p == "" and about[e[1]] or valueText(id, e[2], e[3]), V.ink2)
      end
      if total > #rows then V.say(string.format("Showing %d of %d. Type part of a name above to narrow it down.", #rows, total), V.ink2, true) end
      if total == 0 then V.say(s ~= "" and "Nothing here has that in its name. The button above looks deeper." or "Nothing here.", V.ink2, true) end
    end
  end
  im.EndChild()
end

function B.draw()
  if gameSearch then
    local done = gameSearch:run(2500)
    if found then
      for i = gameSearch.sent + 1, #gameSearch.found do
        local e = gameSearch.found[i]
        found[#found + 1] = {e.path:sub(2), e.k, e.d}
      end
      gameSearch.sent, looked = #gameSearch.found, gameSearch.looked
    end
    if done then gameSearch, looking = nil, false end
  end
  local list = B.targets()
  local name
  for _, t in ipairs(list) do if t[1] == target then name = t[2] end end
  if not name then target, name = list[1][1], list[1][2] end
  im.TextUnformatted("Add to")
  im.SameLine()
  im.SetNextItemWidth(im.GetContentRegionAvail().x)
  if im.BeginCombo("##target", name) then
    for _, t in ipairs(list) do if im.Selectable1(t[2] .. "##" .. t[1], t[1] == target) then target = t[1] end end
    im.EndCombo()
  end
  im.SetNextItemWidth(im.GetContentRegionAvail().x)
  im.InputTextWithHint("##find", "Type part of a name", text, 128)
  local s = str()
  if s ~= lastText then
    lastText = s
    typedAt = D.clock()
    if found then tell() end
    asked = -9
  end
  if im.BeginTabBar("##tabs") then
    local names = {"Common", "Everything in the vehicle", "Everything in the game"}
    for i, n in ipairs(names) do
      if im.BeginTabItem(n) then
        if tab ~= i then tab = i tell() rows, total, asked = {}, 0, -9 end
        if i == 1 then commonTab() else treeTab(i == 2 and "v" or "g") end
        im.EndTabItem()
      end
    end
    im.EndTabBar()
  end
end
function B.show(key) B.open[0] = true if key then target = key end end
function B.forget() rows, total, asked = {}, 0, -9 tell() path.v = "" end
return B
