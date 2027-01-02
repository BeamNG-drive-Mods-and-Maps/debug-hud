-- Vehicle side of the Debug HUD. Loaded only while the HUD shows something from this vehicle, and reads only what is on show.
-- It never changes the vehicle.
local M = {}
local P = require("debugHudFredjtPaths")
local abs, deg, acos, sqrt, max, min = math.abs, math.deg, math.acos, math.sqrt, math.max, math.min
local concat, fmt = table.concat, string.format

local subs, subN, gen, every, sinceSend = {}, 0, 0, 0, 0
local frame, simTime = 0, 0
local search
local graphVals = {}

-- values that are worked out once a frame, however many panels show them
local cache, cacheAt = {}, {}
local function once(name, fn)
  if cacheAt[name] ~= frame then cacheAt[name] = frame cache[name] = fn() end
  return cache[name]
end

---------------------------------------------------------------- whole car
local function engine()
  return once("engine", function()
    local e = powertrain.getDevice("mainEngine")
    if e and not e.deviceCategories.engine then e = nil end
    if e then return e end
    local best
    for _, d in pairs(powertrain.getDevices()) do
      if d.deviceCategories and d.deviceCategories.engine and (not best or (d.maxPower or 0) > (best.maxPower or 0) or ((d.maxPower or 0) == (best.maxPower or 0) and d.name < best.name)) then best = d end
    end
    return best
  end)
end
local function engines(field, mul)
  local s, any = 0, false
  for _, d in pairs(powertrain.getDevices()) do
    if d.deviceCategories and d.deviceCategories.engine and type(d[field]) == "number" then
      s = s + d[field] * (mul and (d[mul] or 0) or 1)
      any = true
    end
  end
  return any and s or nil
end
-- Some cars run their own radiator fan instead of the game's. They correct the heat data on its way to the game's engine debug app, by standing in front of gui.send.
-- The game's own table misses that, so it is handed to gui.send as the game does, and the corrected copy is taken from the waiting list before anything is sent.
local waiting
local function findWaiting()
  if waiting == nil then
    waiting = false
    for i = 1, 20 do
      local n, v = debug.getupvalue(gui.queueStream, i)
      if not n then break end
      if n == "cache" and type(v) == "table" then waiting = v end
    end
  end
  return waiting
end
local function corrected(raw)
  if not gui or not gui.queueStream or gui.send == gui.queueStream or not findWaiting() then return raw end -- nobody in between
  local name = "engineThermalData"
  local before, sending = waiting[name], gui.updateStreams
  waiting[name], gui.updateStreams = nil, true
  local ok = pcall(gui.send, name, raw)
  local got = waiting[name]
  waiting[name], gui.updateStreams = before, sending
  return ok and type(got) == "table" and got or raw
end
local function thermals()
  local e = engine()
  local t = e and e.thermals
  if type(t) ~= "table" then return nil end
  local d = t.debugData and t.debugData.engineThermalData
  if not d or d.engineBlockTemperature == nil then return nil end -- heat is switched off on this engine
  return t, d
end
local function therm(k)
  return function()
    local _, d = thermals()
    local h = d and once("heatData", function() return corrected(d) end)
    return h and h[k]
  end
end
local function byCat(cat)
  return once("cat" .. cat, function()
    local best
    for _, d in pairs(powertrain.getDevices()) do
      if d.deviceCategories and d.deviceCategories[cat] and (not best or d.name < best.name) then best = d end
    end
    return best
  end)
end
local function byType(ty)
  return once("type" .. ty, function()
    for _, d in pairs(powertrain.getDevices()) do if d.type == ty then return d end end
  end)
end
local function ev(k) return function() return electrics.values[k] end end
local function turbo(k)
  return function()
    local e = engine()
    local t = e and e.turbocharger
    if not (t and t.isExisting) then return nil end
    return electrics.values[k]
  end
end
local function forced()
  local e = engine()
  return e and ((e.turbocharger and e.turbocharger.isExisting) or (e.supercharger and e.supercharger.isExisting))
end
local function stats()
  -- counting all beams is slow, so twice a second at most
  local s = cache.stats
  if not s or simTime - (cacheAt.statsT or -9) > 0.5 or simTime < (cacheAt.statsT or 0) then
    s = obj:calcBeamStats()
    cache.stats, cacheAt.statsT = s, simTime
  end
  return s
end
local function fuel()
  return once("fuel", function()
    local l, cap, e, ecap = 0, 0, 0, 0
    for _, s in pairs(energyStorage.getStorages()) do
      if s.type == "fuelTank" then
        cap = cap + (s.capacity or 0)
        local de = (s.fuelLiquidDensity or 0) * (s.energyDensity or 0)
        if de > 0 then l = l + (s.storedEnergy or 0) / de end
      elseif s.type == "electricBattery" then
        e, ecap = e + (s.storedEnergy or 0), ecap + (s.energyCapacity or 0)
      end
    end
    return {l = l, cap = cap, e = e, ecap = ecap}
  end)
end
local function load4()
  return once("load4", function()
    local f, r, l, t = 0, 0, 0, 0
    local lo, hi = math.huge, -math.huge
    local pos = {}
    local fwd, left = obj:getDirectionVector(), obj:getDirectionVectorRight()
    for _, w in pairs(wheels.wheels) do
      local p = obj:getNodePosition(w.node1)
      local y, x = p:dot(fwd), -p:dot(left)
      pos[#pos + 1] = {y, x, w.downForce or 0}
      lo, hi = min(lo, y), max(hi, y)
    end
    local mid = (lo + hi) / 2
    for _, q in ipairs(pos) do
      t = t + q[3]
      if q[1] > mid then f = f + q[3] end
      if q[2] > 0 then l = l + q[3] end
    end
    return {total = t, front = t > 50 and f / t or nil, left = t > 50 and l / t or nil}
  end)
end
local function vel() return once("vel", function() return obj:getVelocity() end) end
local function rpy() return once("rpy", function() local a, b, c = obj:getRollPitchYaw() return {a, b, c} end) end

local car = {}
local carOrder = {}
local function C(name, fn) car[name] = fn carOrder[#carOrder + 1] = name end
C("speed", function() return vel():length() end)
C("wheelSpeed", ev("wheelspeed"))
C("airSpeed", ev("airspeed"))
C("rpm", ev("rpm"))
C("maxRpm", ev("maxrpm"))
C("idleRpm", ev("idlerpm"))
C("gear", function() local g = electrics.values.gear if g == 0 or g == "0" then return "N" end if g == -1 or g == "-1" then return "R" end return g end)
C("gearIndex", ev("gearIndex"))
C("throttle", ev("throttle"))
C("brake", ev("brake"))
C("clutch", ev("clutch"))
C("parkingBrake", ev("parkingbrake"))
-- to the right is plus for steering, cornering, yaw rate and roll; the game has the first two the other way around
C("steering", function() local s = electrics.values.steering return type(s) == "number" and -s or s end)
C("steeringInput", ev("steering_input"))
C("accelLong", function() return -sensors.gy / max(abs(powertrain.currentGravity), 0.1) end)
C("accelLat", function() return -sensors.gx / max(abs(powertrain.currentGravity), 0.1) end)
C("accelVert", function() return -sensors.gz / max(abs(powertrain.currentGravity), 0.1) end)
C("accelLongSmooth", function() return -sensors.gy2 / max(abs(powertrain.currentGravity), 0.1) end)
C("accelLatSmooth", function() return -sensors.gx2 / max(abs(powertrain.currentGravity), 0.1) end)
C("pitch", function() return deg(rpy()[2]) end)
C("roll", function() return deg(rpy()[1]) end)
C("heading", function() local d = obj:getDirectionVector() return deg(math.atan2(d.x, d.y)) % 360 end)
C("yawRate", function() return deg(obj:getYawAngularVelocity()) end)
C("slipAngle", function()
  local v0 = vel()
  if v0:length() < 2 then return 0 end
  return deg(math.atan2(v0:dot(obj:getDirectionVectorRight()), v0:dot(obj:getDirectionVector())))
end)
C("altitude", function() return obj:getPosition().z end)
C("weight", function() return stats().total_weight end)
C("weightOnWheels", function() return load4().total end)
C("frontShare", function() return load4().front end)
C("leftShare", function() return load4().left end)

C("engineTorque", function() return engines("combustionTorque") or engines("outputTorque1") end)
C("engineOutputTorque", function() return engines("outputTorque1") end)
C("enginePower", function() return engines("outputTorque1", "outputAV1") end)
C("engineLoad", function() local e = engine() return e and e.instantEngineLoad end)
C("engineThrottle", function() local e = engine() return e and e.throttle end)
C("engineMaxTorque", function() local e = engine() return e and e.maxTorque end)
C("wheelTorque", function() return wheels.wheelTorque end)
C("wheelPower", function() return wheels.wheelPower end)
C("revLimiter", function() local e = engine() return e and (e.revLimiterActive or e.isTempRevLimiterActive) end)

-- where the red zone starts: the engine's own top speed, or its limiter when that comes first
local function limiter() local e = engine() return e and e.hasRevLimiter and type(e.revLimiterRPM) == "number" and e.revLimiterRPM or nil end
C("limiter", limiter)
C("redline", function()
  local e = engine()
  if not e or not e.maxRPM or e.type ~= "combustionEngine" then return nil end
  local j = v.data[e.name]
  local m = type(j) == "table" and tonumber(j.maxRPM) or e.maxRPM
  return min(m, limiter() or m)
end)
C("revScale", function() local e = engine() return e and max(e.maxRPM or 0, limiter() or 0) end)
C("engineKind", function()
  local e = engine()
  return e and (e.type == "combustionEngine" and "combustion" or e.type == "electricMotor" and "electric" or e.type) or nil
end)
C("maxPower", function()
  local n = 0
  for _, d in pairs(powertrain.getDevices()) do if d.deviceCategories and d.deviceCategories.engine then n = n + (d.maxPower or 0) end end
  return n > 0 and n * 735.49875 or nil
end)
-- everything the damage tracker holds, as "group.part=amount" in one text
C("damageList", function()
  local d = P.resolve(damageTracker, P.compile("getDamage/^damageData"))
  if type(d) ~= "table" then return nil end
  local r = {}
  for g, t in pairs(d) do
    if type(t) == "table" then
      for k, x in pairs(t) do
        if x == true then x = 1 end
        if type(x) == "number" and x > 0.001 then r[#r + 1] = fmt("%s.%s=%.2g", g, k, x) end
      end
    end
  end
  table.sort(r)
  return concat(r, ";")
end)

-- the car's own limits, for the ends of bars and dials
C("steeringLock", function() local i = v.data.input return i and tonumber(i.steeringWheelLock) end)
C("boostMax", function() local e = engine() if e and ((e.turbocharger and e.turbocharger.isExisting) or (e.supercharger and e.supercharger.isExisting)) then return (electrics.values.boostMax or 0) * 6894.757 end end)
C("fuelCapacity", function()
  local c = 0
  for _, t in pairs(energyStorage.getStorages()) do if t.type == "fuelTank" then c = c + (t.capacity or 0) end end
  return c > 0 and c / 1000 or nil
end)
local function full(kind)
  return function()
    local t = thermals()
    local m = t and P.resolve(t, P.compile("updateGFX/^updateCoolingGFXMethod/^fluidReservoirs/" .. kind .. "/initialMass"))
    return type(m) == "number" and m > 0 and m or nil
  end
end
C("coolantFull", full("coolant"))
C("oilFull", full("oil"))
C("coolantTemp", function() local t = thermals() return t and t.coolantTemperature end)
C("coolantGauge", ev("watertemp"))
C("oilTemp", function() local t = thermals() return t and t.oilTemperature end)
C("blockTemp", function() local t = thermals() return t and t.engineBlockTemperature end)
C("cylinderWallTemp", function() local t = thermals() return t and t.cylinderWallTemperature end)
C("exhaustTemp", function() local t = thermals() return t and t.exhaustTemperature end)
C("thermostatOpen", therm("thermostatStatus"))
C("radiatorAirSpeed", therm("radiatorAirSpeed"))
C("fanOn", therm("fanActive"))
C("coolantMass", therm("coolantMass"))
C("coolantLeak", therm("coolantLeakRateOverall"))
C("oilMass", therm("oilMass"))
C("oilLeak", therm("oilLeakRateOverall"))
C("oilLubrication", therm("oilLubricationCoef"))
C("headGasketBlown", therm("headGasketBlown"))
C("pistonRingsDamaged", therm("pistonRingsDamaged"))
C("rodBearingsDamaged", therm("connectingRodBearingsDamaged"))
C("blockMelted", therm("engineBlockMelted"))

C("boost", function() if forced() then return (electrics.values.boost or 0) * 6894.757 end end)
C("turboRpm", turbo("turboRPM"))
C("wastegate", function()
  local e = engine()
  local t = e and e.turbocharger
  if t and t.isExisting then return P.resolve(t, P.compile("updateGFX/^wastegateFactor")) end
end)
C("superchargerBoost", function() local e = engine() if e and e.supercharger and e.supercharger.isExisting then return (electrics.values.superchargerBoost or 0) * 6894.757 end end)
C("nitrousTorque", function() local e = engine() if e and e.nitrousOxideInjection and e.nitrousOxideInjection.isExisting then return e.nitrousOxideTorque end end)

C("clutchTemp", function() local c = byType("frictionClutch") return c and c.clutchTemperature end)
C("clutchEfficiency", function() local c = byType("frictionClutch") return c and c.thermalEfficiency end)
C("clutchSlip", function()
  local c = byType("frictionClutch") or byType("torqueConverter")
  return c and c.inputAV and c.outputAV1 and c.inputAV - c.outputAV1
end)
C("lockup", ev("lockupClutchRatio"))
C("gearRatio", function() local g = byCat("gearbox") return g and g.gearRatio end)
C("fuelVolume", function() local f = fuel() if f.cap > 0 then return f.l / 1000 end end)
C("fuelShare", function() local f = fuel() if f.cap > 0 then return f.l / f.cap end end)
C("batteryEnergy", function() local f = fuel() if f.ecap > 0 then return f.e end end)
C("batteryShare", function() local f = fuel() if f.ecap > 0 then return f.e / f.ecap end end)
C("odometer", ev("odometer"))

C("ffbAtWheel", function() return hydros.forceAtWheelNorm end)
C("ffbAtDriver", function() return hydros.forceAtDriverNorm end)
C("ffbLimit", function() return hydros.curForceLimitNorm end)
C("damage", function() return beamstate.damage end)
C("brokenBeams", function() return stats().beams_broken end)
C("deformedBeams", function() return stats().beams_deformed end)
C("beamCount", function() return stats().beam_count end)
C("nodeCount", function() return stats().node_count end)
C("airTemp", function() return obj:getEnvTemperature() - 273.15 end)
C("airPressure", function() return obj:getEnvPressure() end)
C("aiMode", function() return ai.mode end)
C("aiTargetSpeed", function() return ai.routeSpeed end)

---------------------------------------------------------------- each wheel
local function wheelByName(n)
  local m = cache.wheelMap
  if not m or cacheAt.wheelSrc ~= wheels.wheelRotators then
    m = {}
    for _, w in pairs(wheels.wheelRotators) do m[w.name] = w end
    cache.wheelMap, cacheAt.wheelSrc = m, wheels.wheelRotators
  end
  return m[n]
end
local function wheelNames()
  local r = {}
  for _, w in pairs(wheels.wheelRotators) do r[#r + 1] = w.name end
  -- front to back, left before right, whatever the car calls them
  local key = {}
  for _, n in ipairs(r) do
    local w = wheelByName(n)
    local p = v.data.nodes[w.node1] and v.data.nodes[w.node1].pos
    key[n] = p and (math.floor(p.y * 2 + 0.5) * 1000 - p.x) or 0
  end
  table.sort(r, function(a, b) if key[a] == key[b] then return a < b end return key[a] < key[b] end)
  return r
end
local function ground()
  return once("ground", function()
    local up, n = vec3(0, 0, 0), 0
    for i = 0, wheels.wheelRotatorCount - 1 do
      local w = wheels.wheelRotators[i]
      local id = w and w.lastTreadContactNode
      if id then up:setAdd(mapmgr.surfaceNormalBelow(obj:getNodePosition(id) + obj:getPosition(), 0.1)) n = n + 1 end
    end
    if n == 0 or up:length() < 0.1 then up = obj:getDirectionVectorUp() else up:normalize() end
    return {up = up, right = obj:getDirectionVector():cross(up)}
  end)
end
local function aligned(w) return v.data.wheels and v.data.wheels[w.wheelID] and w.node1 and w.node2 end
local function angle(c) if c ~= c then return nil end return deg(acos(max(-1, min(1, c)))) end
local function tireWear(w)
  local e = rawget(_G, "progressiveTireWear")
  if not e or not e.getTrackedTires then return nil end
  for _, t in pairs(e.getTrackedTires()) do if t.key == w.name or t.name == w.name or t.wd == w then return t end end
end
local function pressureGroup(w) return w.pressureGroup and v.data.pressureGroups and v.data.pressureGroups[w.pressureGroup] end
local function height(w)
  local a, b = obj:getNodePosition(w.node1), obj:getNodePosition(w.node2)
  local up = obj:getDirectionVectorUp()
  return (a:dot(up) + b:dot(up)) / 2
end
local heightZero = {}
local corner, cornerOrder = {}, {}
local function W(name, fn) corner[name] = fn cornerOrder[#cornerOrder + 1] = name end
W("speed", function(w) return (w.angularVelocity or 0) * (w.wheelDir or 1) * (w.radius or 0) end)
W("rpm", function(w) return (w.angularVelocity or 0) * (w.wheelDir or 1) * 9.549297 end)
W("slip", function(w) return w.lastSlip end)
W("sideSlip", function(w) return w.lastSideSlip end)
W("slipEnergy", function(w) return w.slipEnergy end)
W("load", function(w) return w.downForce end)
W("driveTorque", function(w) return (w.propulsionTorque or 0) * (w.wheelDir or 1) end)
W("brakeTorque", function(w) return w.brakingTorque end)
W("brakeSurfaceTemp", function(w) return w.enableBrakeThermals and w.brakeSurfaceTemperature or nil end)
W("brakeCoreTemp", function(w) return w.enableBrakeThermals and w.brakeCoreTemperature or nil end)
W("brakeEfficiency", function(w) return w.enableBrakeThermals and w.brakeThermalEfficiency or nil end)
W("padGlazing", function(w) return w.enableBrakeThermals and w.padGlazingFactor or nil end)
W("brakeMolten", function(w) return w.enableBrakeThermals and w.isBrakeMolten or nil end)
W("tirePressure", function(w) local g = pressureGroup(w) if g then return obj:getGroupPressure(g) - obj:getEnvPressure() end end)
-- a tire wear mod works out real tire heat; the game alone warms tires only by fire
W("tireTemp", function(w) local t = tireWear(w) if t and t.treadC then return t.treadC end return obj:getWheelAvgTemperature(w.wheelID) - 273.15 end)
W("tireCoreTemp", function(w) local t = tireWear(w) if t and t.coreC then return t.coreC end return obj:getWheelCoreTemperature(w.wheelID) - 273.15 end)
W("camber", function(w)
  if not aligned(w) then return nil end
  local g = ground()
  local a = angle(obj:nodeVecPlanarCos(w.node2, w.node1, g.up, g.right))
  return a and 90 - a
end)
W("toe", function(w)
  if not aligned(w) then return nil end
  local f = obj:getDirectionVector()
  local a = angle(obj:nodeVecPlanarCos(w.node1, w.node2, obj:getDirectionVectorRight(), f))
  if not a then return nil end
  local s = obj:nodeVecCos(w.node1, w.node2, f) >= 0 and 1 or -1
  return (a > 90 and 180 - a or a) * s
end)
W("travel", function(w)
  local z = heightZero[w.name]
  if not z then
    local n, r = v.data.nodes, v.data.refNodes and v.data.refNodes[0] and v.data.refNodes[0].ref
    if not (r and n[r] and n[w.node1] and n[w.node2]) then return nil end
    z = (n[w.node1].pos.z + n[w.node2].pos.z) / 2 - n[r].pos.z
    heightZero[w.name] = z
  end
  return height(w) - z
end)
W("contactDepth", function(w) return w.contactDepth end)
W("surface", function(w) return w.contactMaterialID1 end)
W("radius", function(w) return w.dynamicRadius or w.radius end)
W("deflated", function(w) return w.isTireDeflated or false end)
W("broken", function(w) return w.isBroken or false end)
W("tireGrip", function(w) local t = tireWear(w) return t and t.grip end)
W("tireWear", function(w) local t = tireWear(w) return t and t.wear end)

local function group(defs, order, arg)
  return {
    __get = function(k)
      local f = defs[k]
      if not f then return nil end
      local ok, r = pcall(f, arg)
      if ok then return r end
      M.lastError = r
      return nil
    end,
    __list = function() return order end
  }
end
local carGroup = group(car, carOrder)
local cornerGroups = {}
local cornerRoot = {
  __get = function(n)
    local w = wheelByName(n)
    if not w then return nil end
    local g = cornerGroups[n]
    if not g or g.w ~= w then g = {w = w, g = group(corner, cornerOrder, w)} cornerGroups[n] = g end
    return g.g
  end,
  __list = wheelNames
}

---------------------------------------------------------------- nodes, beams, body
local nodeDefs, nodeOrder = {}, {}
local function N(name, fn) nodeDefs[name] = fn nodeOrder[#nodeOrder + 1] = name end
N("speed", function(c) return obj:getNodeVelocityVector(c):length() end)
N("force", function(c) return obj:getNodeForceVector(c):length() end)
N("mass", function(c) return obj:getNodeMass(c) end)
N("temperature", function(c) return obj:getNodeTemperature(c) end)
N("position", function(c) return obj:getNodePosition(c) end)
N("velocity", function(c) return obj:getNodeVelocityVector(c) end)
N("forceVector", function(c) return obj:getNodeForceVector(c) end)
N("jbeam", function(c) return v.data.nodes[c] end)
local nodeIds
local function nodeMap()
  if not nodeIds then
    nodeIds = {}
    for c, n in pairs(v.data.nodes or {}) do nodeIds[type(n.name) == "string" and n.name or ("node " .. c)] = c end
  end
  return nodeIds
end
local function keys(t) local r = {} for k in pairs(t) do r[#r + 1] = k end return r end
local nodesRoot = {
  __get = function(k) local c = nodeMap()[k] return c and group(nodeDefs, nodeOrder, c) end,
  __list = function() return keys(nodeMap()) end
}
local beamDefs, beamOrder = {}, {}
local function B(name, fn) beamDefs[name] = fn beamOrder[#beamOrder + 1] = name end
B("force", function(c) return obj:getBeamStress(c) end)
B("length", function(c) return obj:getBeamLength(c) end)
B("restLength", function(c) return obj:getBeamRestLength(c) end)
B("broken", function(c) return obj:beamIsBroken(c) end)
B("jbeam", function(c) return v.data.beams[c] end)
local beamIds
local function beamMap()
  if not beamIds then
    beamIds = {}
    local n = v.data.nodes or {}
    for c, b in pairs(v.data.beams or {}) do
      local a, z = n[b.id1], n[b.id2]
      beamIds[fmt("%s-%s (%d)", a and a.name or b.id1, z and z.name or b.id2, c)] = c
    end
  end
  return beamIds
end
local beamsRoot = {
  __get = function(k) local c = beamMap()[k] return c and group(beamDefs, beamOrder, c) end,
  __list = function() return keys(beamMap()) end
}
local bodyDefs, bodyOrder = {}, {}
local function O(name, fn) bodyDefs[name] = fn bodyOrder[#bodyOrder + 1] = name end
O("position", function() return obj:getPosition() end)
O("velocity", function() return obj:getVelocity() end)
O("direction", function() return obj:getDirectionVector() end)
O("up", function() return obj:getDirectionVectorUp() end)
O("groundSpeed", function() return obj:getGroundSpeed() end)
O("frontAirflowSpeed", function() return obj:getFrontAirflowSpeed() end)
O("airDensityRelative", function() return obj:getRelativeAirDensity() end)
O("gravity", function() return obj:getGravity() end)
O("dissipatedEnergy", function() return obj:getDissipatedEnergy() end)
O("initialWidth", function() return obj:getInitialWidth() end)
O("initialLength", function() return obj:getInitialLength() end)
O("initialHeight", function() return obj:getInitialHeight() end)
O("triangles", function() return obj:getTriangleCount() end)
O("beamStats", function() return stats() end)

---------------------------------------------------------------- where every path starts
local function named(list)
  return {
    __get = function(k) return list()[k] end,
    __list = function() return keys(list()) end
  }
end
local wheelsRaw = {__get = wheelByName, __list = wheelNames}
local rootOrder = {"car", "corner", "electrics", "powertrain", "wheels", "tanks", "controllers", "inputs", "steering", "sensors", "body", "nodes", "beams", "damage", "fire", "ai", "graphs", "jbeam", "extensions", "everything"}
local roots = {
  car = carGroup,
  corner = cornerRoot,
  powertrain = named(function() return powertrain.getDevices() end),
  tanks = named(function() return energyStorage.getStorages() end),
  controllers = named(function() return controller.getAllControllers() end),
  wheels = wheelsRaw,
  nodes = nodesRoot,
  beams = beamsRoot,
  body = group(bodyDefs, bodyOrder),
  graphs = graphVals
}
local late = {
  electrics = function() return electrics.values end,
  inputs = function() return input.state end,
  steering = function() return hydros end,
  sensors = function() return sensors end,
  damage = function() return beamstate end,
  fire = function() return fire end,
  ai = function() return ai end,
  jbeam = function() return v.data end,
  extensions = function() return extensions end,
  everything = function() return _G end
}
local root = {
  __get = function(k)
    local r = roots[k]
    if r ~= nil then return r end
    local f = late[k]
    return f and f()
  end,
  __list = function() return rootOrder end
}

---------------------------------------------------------------- sending
local id = obj:getId()
local function ge(s) obj:queueGameEngineLua(s) end
local buf = {}
local function sample()
  for i = 1, subN do
    local ok, r = pcall(P.resolve, root, subs[i])
    buf[i] = ok and P.pack(P.leaf(r)) or "nil"
  end
  for i = subN + 1, #buf do buf[i] = nil end
  ge(fmt("if debugHudFredjt then debugHudFredjt.rx(%d,%d,{%s}) end", id, gen, concat(buf, ",")))
end

local function meta()
  local function q(t)
    local r = {}
    for i, n in ipairs(t) do r[i] = fmt("%q", P.key2tok(n)) end
    return "{" .. concat(r, ",") .. "}"
  end
  local pt = {}
  for _, d in ipairs(powertrain.getOrderedDevices()) do pt[#pt + 1] = d.name end
  local tanks, ctl = keys(energyStorage.getStorages()), keys(controller.getAllControllers())
  table.sort(tanks)
  table.sort(ctl)
  local c = {}
  local e = engine()
  local t = e and e.torqueData
  local curves = ""
  if t and t.curves then
    local top
    for _, k in pairs(t.curves) do if not top or (k.priority or 0) > (top.priority or 0) then top = k end end
    if top and top.torque then
      local lim = math.floor(e.maxRPM or 0)
      for r = 0, lim, max(50, math.floor(lim / 80)) do
        local q0 = top.torque[r + 1]
        if q0 then c[#c + 1] = fmt("{%d,%.5g,%.5g}", r, q0, q0 * r / 9.549297) end
      end
      curves = concat(c, ",")
    end
  end
  ge(fmt("if debugHudFredjt then debugHudFredjt.meta(%d,{corner=%s,wheels=%s,powertrain=%s,tanks=%s,controllers=%s,curve={%s}}) end",
    id, q(wheelNames()), q(wheelNames()), q(pt), q(tanks), q(ctl), curves))
end

function M.subscribe(g, seconds, list)
  gen, every, subN = g, seconds or 0, #list
  for i = 1, subN do subs[i] = P.compile(list[i]) end
  for i = subN + 1, #subs do subs[i] = nil end
  frame = frame + 1
  sample()
end
M.meta = meta
-- while the game is paused the vehicle sends nothing by itself
function M.poke() frame = frame + 1 sample() end

local function startAt(path)
  if path == "" then return root end
  return P.resolve(root, P.compile(path))
end
function M.children(req, path, filter, limit)
  local cur = startAt(path)
  local list, total = {}, 0
  if cur ~= nil then list, total = P.children(cur, filter, limit or 300) end
  if path == "" then table.sort(list, function(a, b) return (tableFindKey(rootOrder, a.tok) or 99) < (tableFindKey(rootOrder, b.tok) or 99) end) end
  local r = {}
  for i, e in ipairs(list) do r[i] = fmt("{%q,%q,%s}", e.tok, e.k, P.pack(e.d)) end
  ge(fmt("if debugHudFredjt then debugHudFredjt.browsed(%d,%d,%d,{%s}) end", id, req, total, concat(r, ",")))
end

local function sendFound(done)
  local r = {}
  for i = search.sent + 1, #search.s.found do
    local e = search.s.found[i]
    r[#r + 1] = fmt("{%q,%q,%s}", e.path:sub(2), e.k, P.pack(e.d))
  end
  search.sent = #search.s.found
  if #r > 0 or done then
    ge(fmt("if debugHudFredjt then debugHudFredjt.found(%d,%d,%d,%s,{%s}) end", id, search.req, search.s.looked, done and "true" or "false", concat(r, ",")))
  end
end
local deep = {jbeam = true, everything = true, extensions = true, nodes = true, beams = true}
function M.search(req, path, text)
  local starts = {}
  if path == "" then
    for _, k in ipairs(rootOrder) do if not deep[k] then starts[#starts + 1] = {root.__get(k), "/" .. k} end end
  else
    local s = startAt(path)
    if s ~= nil then starts[1] = {s, "/" .. path} end
  end
  search = {req = req, sent = 0, s = P.search(starts, text, 300, 7)}
end
function M.buttons() if extensions.ui_simplePowertrainControl then extensions.ui_simplePowertrainControl.updateButtons() end end
function M.stopSearch() search = nil end
function M.searchStep()
  if not search then return end
  local ok, done = pcall(search.s.run, search.s, 2500)
  sendFound(done or not ok)
  if done or not ok then search = nil end
end

---------------------------------------------------------------- game messages and script graphs, which the game's own apps would show
local wrapped
local function wrap()
  if wrapped or not guihooks then return end
  wrapped = {message = guihooks.message, seated = guihooks.messageForSeatedPlayers, trigger = guihooks.trigger, draw = streams and streams.drawGraph}
  local function pass(msg, ttl, category)
    if not playerInfo.firstPlayerSeated then return end
    if type(msg) == "table" and msg.msg ~= nil then
      local m = msg
      msg, ttl, category = m.msg, m.ttl or ttl, m.category or category
      if type(msg) ~= "table" and m.context then msg = {txt = msg, context = m.context} end
    end
    local txt = type(msg) == "table" and (msg.txt or dumps(msg)) or tostring(msg)
    local ctx = type(msg) == "table" and type(msg.context) == "table" and msg.context or {}
    local c = {}
    for k, x in pairs(ctx) do
      if type(k) == "string" and (type(x) == "string" or type(x) == "number") then c[#c + 1] = fmt("[%q]=%s", k, P.pack(x)) end
    end
    ge(fmt("if debugHudFredjt then debugHudFredjt.message(%q,{%s},%s,%q) end", tostring(txt), concat(c, ","), P.pack(tonumber(ttl) or 5), tostring(category or "")))
  end
  -- the ignition and drivetrain buttons that the car offers to the game's own HUD
  wrapped.t = function(name, d, ...)
    if name == "ChangePowerTrainButtons" and type(d) == "table" and playerInfo.firstPlayerSeated then
      pcall(function()
        ge(fmt("if debugHudFredjt then debugHudFredjt.button(%d,%s,%s,%s,%s,%s,%s) end", id, P.pack(tostring(d.id)), P.pack(d.tooltip), P.pack(d.color), P.pack(tonumber(d.ringValue)), P.pack(d.onClick), P.pack(d.remove and true or false)))
      end)
    end
    if name == "Message" and type(d) == "table" and d.msg ~= nil then pcall(pass, d) end
    return wrapped.trigger(name, d, ...)
  end
  guihooks.trigger = wrapped.t
  wrapped.m = function(...) pcall(pass, ...) return wrapped.message(...) end
  wrapped.s = function(...) pcall(pass, ...) return wrapped.seated(...) end
  guihooks.message, guihooks.messageForSeatedPlayers = wrapped.m, wrapped.s
  if wrapped.draw then
    wrapped.d = function(k, val)
      graphVals[tostring(k)] = type(val) == "table" and val.value or val
      return wrapped.draw(k, val)
    end
    streams.drawGraph = wrapped.d
  end
end
local function unwrap()
  if not wrapped then return end
  if guihooks.message == wrapped.m then guihooks.message = wrapped.message end
  if guihooks.messageForSeatedPlayers == wrapped.s then guihooks.messageForSeatedPlayers = wrapped.seated end
  if guihooks.trigger == wrapped.t then guihooks.trigger = wrapped.trigger end
  if wrapped.d and streams.drawGraph == wrapped.d then streams.drawGraph = wrapped.draw end
  wrapped = nil
end

local function updateGFX(dt)
  frame = frame + 1
  simTime = simTime + dt
  if search then M.searchStep() end
  if subN == 0 then return end
  sinceSend = sinceSend + dt
  if sinceSend + 0.002 < every then return end
  sinceSend = 0
  sample()
end
M.updateGFX = updateGFX

local function onReset()
  cacheAt, cache = {}, {}
  meta()
end
M.onReset = onReset
M.onExtensionLoaded = function() wrap() meta() end
M.onExtensionUnloaded = unwrap
M.onSerialize = function() return {} end
M.root = root
return M
