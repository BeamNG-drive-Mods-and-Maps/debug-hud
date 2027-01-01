-- What values are called, what they measure, and how they are written.
local C = {}

-- quantity -> units. Shown number = value * mul + add. The first unit is metric, the second American.
C.units = {
  temp = {{"°C", 1, 0}, {"°F", 1.8, 32}, {"K", 1, 273.15}},
  speed = {{"km/h", 3.6, 0}, {"mph", 2.2369363, 0}, {"m/s", 1, 0}, {"ft/s", 3.2808399, 0}},
  pressure = {{"kPa", 0.001, 0}, {"psi", 0.000145037738, 0}, {"bar", 1e-5, 0}},
  torque = {{"Nm", 1, 0}, {"lb-ft", 0.73756215, 0}},
  power = {{"kW", 0.001, 0}, {"hp", 0.00134102209, 0}, {"PS", 0.00135962162, 0}},
  force = {{"N", 1, 0}, {"lbf", 0.22480894, 0}, {"kN", 0.001, 0}},
  mass = {{"kg", 1, 0}, {"lb", 2.20462262, 0}},
  length = {{"m", 1, 0}, {"ft", 3.2808399, 0}, {"mm", 1000, 0}, {"in", 39.3700787, 0}},
  short = {{"mm", 1000, 0}, {"in", 39.3700787, 0}, {"cm", 100, 0}},
  distance = {{"km", 0.001, 0}, {"mi", 0.000621371192, 0}, {"m", 1, 0}, {"ft", 3.2808399, 0}},
  volume = {{"L", 1000, 0}, {"gal", 264.172052, 0}},
  rate = {{"rpm", 9.54929659, 0}, {"rpm", 9.54929659, 0}, {"rad/s", 1, 0}},
  rpm = {{"rpm", 1, 0}, {"rpm", 1, 0}},
  angle = {{"°", 1, 0}, {"°", 1, 0}},
  angleRate = {{"°/s", 1, 0}, {"°/s", 1, 0}},
  share = {{"%", 100, 0}, {"%", 100, 0}},
  g = {{"g", 1, 0}, {"g", 1, 0}},
  energy = {{"kJ", 0.001, 0}, {"ft-lb", 0.73756215, 0}, {"kWh", 2.77777778e-7, 0}, {"J", 1, 0}},
  time = {{"s", 1, 0}, {"s", 1, 0}, {"ms", 1000, 0}},
  ms = {{"ms", 1, 0}, {"ms", 1, 0}},
  flow = {{"g/s", 1000, 0}, {"oz/s", 35.2739619, 0}},
  count = {{"", 1, 0}, {"", 1, 0}},
  none = {{"", 1, 0}, {"", 1, 0}}
}
C.quantityNames = {
  {"none", "Plain number"}, {"temp", "Temperature (from °C)"}, {"speed", "Speed (from m/s)"}, {"pressure", "Pressure (from Pa)"}, {"torque", "Torque (from Nm)"},
  {"power", "Power (from W)"}, {"force", "Force (from N)"}, {"mass", "Mass (from kg)"}, {"length", "Length (from m)"}, {"short", "Small length (from m)"},
  {"distance", "Distance (from m)"}, {"volume", "Volume (from m³)"}, {"rate", "Turning speed (from rad/s)"}, {"rpm", "rpm"}, {"angle", "Angle (degrees)"},
  {"angleRate", "Turn rate (°/s)"}, {"share", "Percent (from 0 to 1)"}, {"g", "g-force"}, {"energy", "Energy (from J)"}, {"time", "Time (from s)"}, {"ms", "Milliseconds"}, {"flow", "Flow (from kg/s)"}
}
C.quantityLabel = {}
for _, q in ipairs(C.quantityNames) do C.quantityLabel[q[1]] = q[2] end

C.pref = {} -- quantity -> index of the unit to use
function C.setSystem(us)
  for q in pairs(C.units) do C.pref[q] = us and 2 or 1 end
end
-- the units the person has chosen in the game's own options
function C.fromGame()
  local function s(k) return settings.getValue(k) end
  C.setSystem(s("uiUnitLength") == "imperial")
  local t = {c = 1, f = 2, k = 3}
  C.pref.temp = t[s("uiUnitTemperature")] or C.pref.temp
  C.pref.mass = s("uiUnitWeight") == "kg" and 1 or 2
  C.pref.torque = s("uiUnitTorque") == "metric" and 1 or 2
  C.pref.power = ({kw = 1, bhp = 2, hp = 3})[s("uiUnitPower")] or C.pref.power
  C.pref.volume = s("uiUnitVolume") == "l" and 1 or 2
  C.pref.pressure = ({bar = 3, psi = 2, kPa = 1})[s("uiUnitPressure")] or C.pref.pressure
  C.pref.energy = s("uiUnitEnergy") == "metric" and 1 or 2
end

function C.unit(q, own)
  local u = C.units[q] or C.units.none
  return u[own or C.pref[q] or 1] or u[1]
end

-- id without its "v:" or "g:" -> name, quantity, usual range, and where it becomes a warning and a danger (in base units)
local function I(label, q, lo, hi, warn, crit) return {label = label, q = q, lo = lo, hi = hi, warn = warn, crit = crit} end
C.info = {
  ["car/speed"] = I("Speed", "speed", 0, 54),
  ["car/wheelSpeed"] = I("Speedometer", "speed", 0, 54),
  ["car/airSpeed"] = I("Air speed", "speed", 0, 54),
  ["car/rpm"] = I("Engine speed", "rpm", 0, 7000),
  ["car/maxRpm"] = I("Redline", "rpm"),
  ["car/idleRpm"] = I("Idle speed", "rpm"),
  ["car/gear"] = I("Gear", "none"),
  ["car/gearIndex"] = I("Gear number", "count", -1, 7),
  ["car/throttle"] = I("Throttle pedal", "share", 0, 1),
  ["car/brake"] = I("Brake pedal", "share", 0, 1),
  ["car/clutch"] = I("Clutch pedal", "share", 0, 1),
  ["car/parkingBrake"] = I("Parking brake", "share", 0, 1),
  ["car/steering"] = I("Steering wheel (right +)", "angle", -540, 540),
  ["car/steeringInput"] = I("Steering input (game's sign)", "share", -1, 1),
  ["car/accelLong"] = I("Accelerating / braking", "g", -1.2, 1.2),
  ["car/accelLat"] = I("Cornering (right +)", "g", -1.2, 1.2),
  ["car/accelVert"] = I("Vertical", "g", -1, 3),
  ["car/accelLongSmooth"] = I("Accelerating / braking, smooth", "g", -1.2, 1.2),
  ["car/accelLatSmooth"] = I("Cornering (right +), smooth", "g", -1.2, 1.2),
  ["car/pitch"] = I("Pitch (nose up +)", "angle", -10, 10),
  ["car/roll"] = I("Roll (right side down +)", "angle", -10, 10),
  ["car/heading"] = I("Heading", "angle", 0, 360),
  ["car/yawRate"] = I("Yaw rate (right +)", "angleRate", -60, 60),
  ["car/slipAngle"] = I("Body slip angle", "angle", -20, 20),
  ["car/altitude"] = I("Altitude", "length"),
  ["car/weight"] = I("Weight", "mass"),
  ["car/weightOnWheels"] = I("Load on all wheels", "force"),
  ["car/frontShare"] = I("Load on front axle", "share", 0, 1),
  ["car/leftShare"] = I("Load on left side", "share", 0, 1),
  ["car/engineTorque"] = I("Combustion torque", "torque", -50, 300),
  ["car/engineOutputTorque"] = I("Engine output torque", "torque", -50, 300),
  ["car/enginePower"] = I("Engine power", "power", 0, 150000),
  ["car/engineLoad"] = I("Engine load", "share", 0, 1),
  ["car/engineThrottle"] = I("Throttle at engine", "share", 0, 1),
  ["car/engineMaxTorque"] = I("Peak torque of this engine", "torque"),
  ["car/wheelTorque"] = I("Torque at wheels", "torque", 0, 3000),
  ["car/wheelPower"] = I("Power at wheels", "power", 0, 150000),
  ["car/revLimiter"] = I("Rev limiter cutting", "none"),
  ["car/steeringLock"] = I("Steering lock", "angle"),
  ["car/boostMax"] = I("Highest boost of this engine", "pressure"),
  ["car/fuelCapacity"] = I("Fuel tank size", "volume"),
  ["car/coolantFull"] = I("Coolant when full", "mass"),
  ["car/oilFull"] = I("Oil when full", "mass"),
  ["car/redline"] = I("Start of the red zone", "rpm"),
  ["car/limiter"] = I("Rev limiter", "rpm"),
  ["car/revScale"] = I("Highest engine speed", "rpm"),
  ["car/engineKind"] = I("Kind of engine", "none"),
  ["car/maxPower"] = I("Peak power of this car", "power"),
  ["car/damageList"] = I("Damaged parts", "none"),
  ["car/coolantTemp"] = I("Coolant (true)", "temp", 0, 130, 108, 118),
  ["car/coolantGauge"] = I("Coolant gauge in dash", "temp", 0, 130),
  ["car/oilTemp"] = I("Oil", "temp", 0, 150, 130, 145),
  ["car/blockTemp"] = I("Engine block", "temp", 0, 150, 125, 140),
  ["car/cylinderWallTemp"] = I("Cylinder walls", "temp", 0, 250, 180, 220),
  ["car/exhaustTemp"] = I("Exhaust", "temp", 0, 900),
  ["car/thermostatOpen"] = I("Thermostat open", "share", 0, 1),
  ["car/radiatorAirSpeed"] = I("Air through radiator", "speed", 0, 40),
  ["car/fanOn"] = I("Radiator fan (game's own)", "none"),
  ["car/coolantMass"] = I("Coolant in engine", "mass", 0, 10),
  ["car/coolantLeak"] = I("Coolant leak", "flow"),
  ["car/oilMass"] = I("Oil in engine", "mass", 0, 8),
  ["car/oilLeak"] = I("Oil leak", "flow"),
  ["car/oilLubrication"] = I("Oil lubrication", "share", 0, 1),
  ["car/headGasketBlown"] = I("Head gasket blown", "none"),
  ["car/pistonRingsDamaged"] = I("Piston rings damaged", "none"),
  ["car/rodBearingsDamaged"] = I("Rod bearings damaged", "none"),
  ["car/blockMelted"] = I("Engine block melted", "none"),
  ["car/boost"] = I("Boost", "pressure", -100000, 200000),
  ["car/turboRpm"] = I("Turbo speed", "rpm", 0, 200000),
  ["car/wastegate"] = I("Wastegate closed", "share", 0, 1),
  ["car/superchargerBoost"] = I("Supercharger boost", "pressure", 0, 150000),
  ["car/nitrousTorque"] = I("Nitrous torque", "torque"),
  ["car/clutchTemp"] = I("Clutch", "temp", 0, 400, 250, 350),
  ["car/clutchEfficiency"] = I("Clutch grip", "share", 0, 1),
  ["car/clutchSlip"] = I("Clutch or converter slip", "rate", 0, 400),
  ["car/lockup"] = I("Converter lockup", "share", 0, 1),
  ["car/gearRatio"] = I("Gear ratio", "none", -4, 4),
  ["car/fuelVolume"] = I("Fuel", "volume", 0, 0.08),
  ["car/fuelShare"] = I("Fuel left", "share", 0, 1),
  ["car/batteryEnergy"] = I("Battery energy", "energy"),
  ["car/batteryShare"] = I("Battery charge", "share", 0, 1),
  ["car/odometer"] = I("Odometer", "distance"),
  ["car/ffbAtWheel"] = I("Force feedback at wheel", "share", -1, 1),
  ["car/ffbAtDriver"] = I("Force feedback at driver", "share", -1, 1),
  ["car/ffbLimit"] = I("Force feedback limit", "share", 0, 1),
  ["car/damage"] = I("Damage", "count"),
  ["car/brokenBeams"] = I("Broken beams", "count"),
  ["car/deformedBeams"] = I("Bent beams", "count"),
  ["car/beamCount"] = I("Beams", "count"),
  ["car/nodeCount"] = I("Nodes", "count"),
  ["car/airTemp"] = I("Outside air", "temp", -10, 45),
  ["car/airPressure"] = I("Outside air pressure", "pressure"),
  ["car/aiMode"] = I("AI mode", "none"),
  ["car/aiTargetSpeed"] = I("AI route speed", "speed"),
  ["corner/speed"] = I("Wheel speed", "speed", 0, 54),
  ["corner/rpm"] = I("Wheel speed", "rpm", 0, 1500),
  ["corner/slip"] = I("Slip", "speed", 0, 10),
  ["corner/sideSlip"] = I("Side slip", "speed", -10, 10),
  ["corner/slipEnergy"] = I("Slip energy", "none"),
  ["corner/load"] = I("Load", "force", 0, 8000),
  ["corner/driveTorque"] = I("Drive torque", "torque", -500, 1500),
  ["corner/brakeTorque"] = I("Brake torque", "torque", 0, 2500),
  ["corner/brakeSurfaceTemp"] = I("Brake surface", "temp", 0, 800, 450, 650),
  ["corner/brakeCoreTemp"] = I("Brake core", "temp", 0, 800, 400, 600),
  ["corner/brakeEfficiency"] = I("Brake effectiveness", "share", 0, 1.1),
  ["corner/padGlazing"] = I("Pad glazing", "share", 0, 1, 0.1, 0.5),
  ["corner/brakeMolten"] = I("Brake melted", "none"),
  ["corner/tirePressure"] = I("Tire pressure", "pressure", 0, 300000),
  ["corner/tireTemp"] = I("Tire tread", "temp", 0, 120, 100, 120),
  ["corner/tireCoreTemp"] = I("Tire core", "temp", 0, 120, 100, 120),
  ["corner/camber"] = I("Camber", "angle", -5, 5),
  ["corner/toe"] = I("Toe", "angle", -5, 5),
  ["corner/travel"] = I("Suspension travel", "short", -0.1, 0.1),
  ["corner/contactDepth"] = I("Depth in ground", "short"),
  ["corner/surface"] = I("Ground type number", "count"),
  ["corner/radius"] = I("Rolling radius", "short"),
  ["corner/deflated"] = I("Tire flat", "none"),
  ["corner/broken"] = I("Wheel broken", "none"),
  ["corner/tireGrip"] = I("Tire grip (tire wear mod)", "share", 0, 1.1),
  ["corner/tireWear"] = I("Tire wear (tire wear mod)", "share", 0, 1, 0.6, 0.85),
  ["game/fps"] = I("Frame rate", "count", 0, 165),
  ["game/fpsAverage"] = I("Frame rate, average", "count", 0, 165),
  ["game/frameMs"] = I("Frame time", "ms", 0, 40),
  ["game/cpuMs"] = I("Processor time per frame", "ms", 0, 40),
  ["game/gpuMs"] = I("Graphics time per frame", "ms", 0, 40),
  ["game/hudMs"] = I("Time this HUD takes per frame", "ms", 0, 3),
  ["game/simSpeed"] = I("Game speed", "share", 0, 1),
  ["game/paused"] = I("Paused", "none"),
  ["game/level"] = I("Map", "none"),
  ["game/vehicle"] = I("Vehicle", "none"),
  ["game/vehicles"] = I("Vehicles", "count"),
  ["game/luaMemory"] = I("Lua memory (KB)", "count"),
  ["game/camera"] = I("Camera", "none"),
  ["game/fov"] = I("Camera field of view", "angle", 0, 120),
  ["game/timeOfDay"] = I("Time of day", "share", 0, 1),
  ["game/temperature"] = I("Weather temperature", "temp"),
  ["game/wind"] = I("Wind", "speed"),
  ["game/gravity"] = I("Gravity", "none"),
  ["game/fog"] = I("Fog density", "none"),
  ["game/message"] = I("Latest message", "none"),
  ["game/messages"] = I("Messages so far", "count"),
  ["game/task"] = I("Task", "none"),
  ["game/tasksDone"] = I("Tasks done", "count"),
  ["game/tasks"] = I("Tasks in all", "count"),
  ["game/keyHints"] = I("Keys", "none"),
  ["ai/speedMode"] = I("AI speed mode", "none"),
  ["ai/extAggression"] = I("AI aggression", "none", 0, 2),
  ["ai/extAvoidCars"] = I("AI avoids cars", "none"),
  ["ai/driveInLaneFlag"] = I("AI stays in lane", "none"),
  ["electrics/ignitionLevel"] = I("Ignition (0 off, 2 on)", "count", 0, 3),
  ["electrics/engineRunning"] = I("Engine running", "count", 0, 1)
}
-- acceleration and braking: {name, speed to reach or leave, distance}, in American and metric
local mph, kmh = 0.44704, 1 / 3.6
C.times = {
  {up = {{"0-50 km/h", 50 * kmh}, {"0-100 km/h", 100 * kmh}, {"0-200 km/h", 200 * kmh}}, far = {{"200 m", 200}, {"400 m", 400}}, down = {{"100-0 km/h", 100 * kmh}, {"50-0 km/h", 50 * kmh}}},
  {up = {{"0-30 mph", 30 * mph}, {"0-60 mph", 60 * mph}, {"0-100 mph", 100 * mph}}, far = {{"1/8 mile", 201.168}, {"1/4 mile", 402.336}}, down = {{"60-0 mph", 60 * mph}, {"30-0 mph", 30 * mph}}}
}
function C.timeId(name) return (name:gsub("[^%w]+", "_")) end
for _, t in ipairs(C.times) do
  for k, l in pairs(t) do for _, q in ipairs(l) do C.info["times/" .. C.timeId(q[1])] = I(q[1] .. (k == "down" and " braking" or ""), k == "down" and "length" or "time") end end
end

-- where the car itself says how far a value can go: the value that holds it, and whether it is the end for sure
C.limit = {
  ["car/rpm"] = {"car/revScale"}, ["car/steering"] = {"car/steeringLock", true, true}, ["car/boost"] = {"car/boostMax"}, ["car/superchargerBoost"] = {"car/boostMax"},
  ["car/engineTorque"] = {"car/engineMaxTorque"}, ["car/engineOutputTorque"] = {"car/engineMaxTorque"}, ["car/enginePower"] = {"car/maxPower"}, ["car/wheelPower"] = {"car/maxPower"},
  ["car/fuelVolume"] = {"car/fuelCapacity", true}, ["car/coolantMass"] = {"car/coolantFull", true}, ["car/oilMass"] = {"car/oilFull", true}
}

local function words(s)
  s = s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
  s = s:gsub("^[#^]", ""):gsub("[_%.]+", " "):gsub("(%l)(%u)", "%1 %2"):gsub("(%u)(%u%l)", "%1 %2")
  s = s:gsub("%f[%w](%u)(%l+)", function(a, b) return a:lower() .. b end)
  return (s:gsub("^%l", string.upper))
end
C.words = words

-- a guess at what an unknown value measures, from its name; the person can change it
local guesses = {
  {"temperature", "temp"}, {"temp$", "temp"}, {"torque", "torque"}, {"av%d?$", "rate"}, {"angularvelocity", "rate"}, {"rpm", "rpm"},
  {"pressure", "pressure"}, {"mass$", "mass"}, {"weight$", "mass"}, {"energy", "energy"}, {"ratio$", "none"}
}
local function guess(name)
  local n = name:lower()
  if n:find("coef") or n:find("threshold") or n:find("smooth") then return "none" end
  for _, g in ipairs(guesses) do if n:find(g[1]) then return g[2] end end
  return "none"
end

local devField = {inputAV = "Input speed", outputAV1 = "Output speed", outputAV2 = "Output speed 2", outputTorque1 = "Output torque", outputTorque2 = "Output torque 2", mode = "Mode", gearRatio = "Ratio", type = "Type", isBroken = "Broken"}

local known = {}
-- everything known about an id. "who" is the wheel, device or tank it belongs to, if any.
function C.describe(id)
  local k = known[id]
  if k then return k end
  local path = id:sub(3)
  local i, who = C.info[path], nil
  if not i then
    local a, b, c = path:match("^(corner)/([^/]+)/([^/]+)$")
    if a then who, i = b, C.info["corner/" .. c] end
  end
  if not i then
    local root, w, rest = path:match("^([^/]+)/([^/]+)/(.+)$")
    local last = path:match("([^/]+)$") or path
    i = {label = devField[last] or words(last), q = guess(last), raw = true}
    if root == "powertrain" or root == "tanks" or root == "wheels" or root == "controllers" or root == "nodes" or root == "beams" then
      who = w
      i.label = devField[rest] or words(rest:gsub("/", " "))
    else
      local parent = path:match("([^/]+)/[^/]+$")
      if #last <= 2 and parent then i.label = words(parent) .. " " .. words(last) end
    end
  end
  k = {label = i.label, q = i.q, lo = i.lo, hi = i.hi, warn = i.warn, crit = i.crit, who = who and who ~= "*" and words(who) or nil, raw = i.raw}
  if k.who and path:find("^corner/") then k.who = who end
  known[id] = k
  return k
end

local floor, abs, fmt = math.floor, math.abs, string.format
function C.number(x, dec)
  if dec then return fmt("%." .. dec .. "f", x) end
  local a = abs(x)
  if x == floor(x) and a < 1e7 then return fmt("%.0f", x) end
  if a >= 1e7 then return fmt("%.3g", x) end
  if a >= 99.95 then return fmt("%.0f", x) end
  if a >= 9.995 then return fmt("%.1f", x) end
  if a >= 0.01 then return fmt("%.2f", x) end
  if a == 0 then return "0" end
  return fmt("%.2g", x)
end
-- decimals that suit a quantity, so that numbers don't change width while they move
local fixed = {temp = 0, speed = 0, rpm = 0, rate = 0, share = 0, torque = 0, power = 0, force = 0, mass = 0, g = 2, angle = 1, angleRate = 1, pressure = 1, count = 0, ms = 1, volume = 1}
function C.text(v, q, own, dec)
  if v == nil then return "--", "" end
  if v == true then return "yes", "" elseif v == false then return "no", "" end
  if type(v) ~= "number" then return tostring(v), "" end
  local u = C.unit(q, own)
  local d = dec or fixed[q]
  if u[1] == "kPa" then d = dec or 0 elseif u[1] == "kN" or u[1] == "bar" or u[1] == "in" or u[1] == "gal" or u[1] == "m/s" then d = dec or 2 elseif u[1] == "mm" then d = dec or 0 end
  if q == "mass" and abs(v) < 50 then d = dec or 1 end
  local s = C.number(v * u[2] + u[3], d)
  if s:find("^%-0%.?0*$") then s = s:sub(2) end
  return s, u[1]
end

return C
