-- luajit tests/test_offline.lua   (from the folder of the repository; no game needed)
package.path = "mod/lua/common/?.lua;mod/lua/?.lua;" .. package.path
local P = require("debugHudFredjtPaths")
local n = 0
local function eq(a, b, what) n = n + 1 if a ~= b then error(what .. ": got " .. tostring(a) .. ", wanted " .. tostring(b), 2) end end
-- paths
local secret = {5, 6}
local function f() return secret end
local root = {a = {["x/y"] = 3, [7] = {z = "t"}, ["#odd"] = 1, ["*"] = 2}, f = f, self = nil}
root.self = root
local function get(p) return P.resolve(root, P.compile(p)) end
for _, k in ipairs({"x/y", 7, "#odd", "*", "a%b", "^c"}) do local r, up = P.tok2key(P.key2tok(k)) eq(r, k, "key") eq(up or false, false, "plain") end
eq(get("a/x%2Fy"), 3, "slash") eq(get("a/#7/z"), "t", "number key") eq(get("f/^secret/#2"), 6, "local") eq(get("no/such/thing"), nil, "missing") eq(get("a/#7/z/q"), nil, "inside text")
eq(get(""), root, "root")
-- never runs __index functions
local touched = false
eq(P.step(setmetatable({}, {__index = function() touched = true return 1 end}), "k"), nil, "lazy table") eq(touched, false, "not run")
local c, total = P.children(root.a, "", 300) eq(total, 4, "children")
-- search ends although the table holds itself
local s = P.search({{root, ""}}, "z", 50, 7) while not s:run(3) do end eq(#s.found, 1, "search") eq(s.found[1].path, "/a/#7/z", "found path")
eq(loadstring("return " .. P.pack('a"b\nc\\'))(), 'a"b\nc\\', "text") eq(P.pack(0 / 0), "nil", "nan") eq(P.pack(1 / 0), "nil", "inf") eq(loadstring("return " .. P.pack(-1.5e-9))(), -1.5e-9, "number")
-- history
settings = {getValue = function() end}
local C = require("ge/debugHudFredjt/catalog") C.setSystem(true)
local a, u = C.text(100, "temp") eq(a .. u, "212°F", "temperature") a, u = C.text(-0.001, "share") eq(a, "0", "no minus zero") eq((C.text(nil, "temp")), "--", "nothing")
getMissionFilename = function() return "" end
be = {getPlayerVehicleID = function() return 1 end}
getObjectByID = function() return {queueLuaCommand = function(_, q) LAST = q assert(loadstring(q)) end} end
local D = require("ge/debugHudFredjt/data")
local ch = D.use("v:car/speed") D.use("v:corner/FL/load")
D.update(0.02, 0.02)
local gen = tonumber(LAST:match("subscribe%((%d+)")) 
local order = {} for q in LAST:match("{(.*)}"):gmatch('"([^"]+)"') do order[#order + 1] = q end
local lo, hi = {}, {}
for i = 1, 60 * 400 do
  D.use("v:car/speed") D.use("v:corner/FL/load") D.update(1 / 60, 1 / 60)
  gen = tonumber((LAST:match("subscribe%((%d+)"))) or gen
  local t = {} for k, q in ipairs(order) do t[k] = q == "car/speed" and D.now or 1 end
  D.rx(1, gen, t)
end
for _, r in ipairs({5, 20, 60, 300}) do
  assert(D.columns(ch, r, 200, lo, hi), "columns") local first
  for i = 1, 200 do if lo[i] then first = first or i assert(lo[i] <= hi[i]) local t = D.now - r + r * (i - 0.5) / 200 assert(math.abs((lo[i] + hi[i]) / 2 - t) < math.max(0.2, r / 100), "time " .. r .. " " .. i) end end
  eq(first and first <= 2, true, "filled from the start " .. r) eq(lo[199] ~= false, true, "filled to the end")
end
eq(math.abs(D.at(ch, D.now - 3) - (D.now - 3)) < 0.05, true, "reading at a time")
print(n .. " checks passed")
