-- The ready-made layouts. Places are shares of the screen, so they fit every resolution; the middle stays free for the road.
local L = 0.225 -- width of a side column
local R = 1 - L
local function at(x, y, w, h, t) t.x, t.y, t.w, t.h = x, y, w, h return t end
local function g(...) local r = {} for _, s in ipairs({...}) do r[#r + 1] = type(s) == "table" and s or {id = s:find("^g:") and s or "v:" .. s} end return r end

local dash = function() return {kind = "tiles", title = "Car", columns = 3, items = g("car/speed", "car/rpm", "car/gear")} end
local heatGraph = function() return {kind = "graph", title = "Engine heat", range = 120, axis = "fit", items = g("car/coolantTemp", "car/oilTemp", "car/blockTemp", "car/cylinderWallTemp")} end
local heatList = function() return {kind = "values", title = "Engine", items = g("car/coolantTemp", "car/coolantGauge", "car/oilTemp", "car/blockTemp", "car/cylinderWallTemp", "car/exhaustTemp", "car/thermostatOpen", "car/radiatorAirSpeed", "car/engineLoad")} end
local brakes = function() return {kind = "wheels", title = "Brakes", items = g("corner/*/brakeSurfaceTemp", "corner/*/brakeCoreTemp", "corner/*/brakeEfficiency", "corner/*/brakeTorque")} end
local tires = function() return {kind = "wheels", title = "Tires", items = g("corner/*/tireTemp", "corner/*/tirePressure", "corner/*/load", "corner/*/slip")} end
local gs = function() return {kind = "xy", title = "g-forces", range = 5, items = g("car/accelLatSmooth", "car/accelLongSmooth")} end
local ai = function() return {kind = "ai", title = "AI driver"} end
local timers = function() return {kind = "timers", title = "Times"} end

return {
  -- everything the game's own freeroam HUD shows, and the values for testing around it
  {name = "Driving", panels = {
    at(0, 0, L, 0.225, heatGraph()),
    at(0, 0.225, L, 0.255, heatList()),
    at(0, 0.48, L, 0.21, {kind = "graph", title = "Torque and boost", range = 20, items = g("car/engineOutputTorque", "car/boost")}),
    at(0, 0.69, L, 0.31, {kind = "map", title = "Map", opacity = 0.5}),
    at(R, 0, L, 0.205, {kind = "wheels", title = "Brakes", items = g("corner/*/brakeSurfaceTemp", "corner/*/brakeCoreTemp", "corner/*/brakeEfficiency")}),
    at(R, 0.205, L, 0.205, {kind = "wheels", title = "Tires", items = g("corner/*/tireTemp", "corner/*/tirePressure", "corner/*/load")}),
    at(R, 0.41, L, 0.17, ai()),
    at(R, 0.58, L, 0.42, {kind = "cluster", title = ""}),
    at(0.225, 0.79, 0.15, 0.21, {kind = "controls", title = "Ignition and drivetrain"}),
    at(0.625, 0.75, 0.15, 0.25, gs()),
    at(0.225, 0.56, 0.15, 0.23, {kind = "damage", title = "Damage"}),
    at(0.3, 0.045, 0.4, 0.17, {kind = "toasts", title = "", opacity = 0}),
    at(0.225, 0.045, 0.15, 0.25, {kind = "tasks", title = "Tasks"}),
    at(0.625, 0.045, 0.15, 0.3, {kind = "keys", title = "Keys"})
  }},
  {name = "Engine", panels = {
    at(0, 0, L, 0.12, dash()),
    at(0, 0.12, L, 0.36, heatGraph()),
    at(0, 0.48, L, 0.265, heatList()),
    at(0, 0.745, L, 0.255, {kind = "values", title = "Fluids and damage", items = g("car/coolantMass", "car/coolantLeak", "car/oilMass", "car/oilLeak", "car/oilLubrication", "car/headGasketBlown", "car/pistonRingsDamaged", "car/rodBearingsDamaged", "car/fuelVolume")}),
    at(R, 0, L, 0.34, {kind = "curve", title = "Torque and power"}),
    at(R, 0.34, L, 0.36, {kind = "graph", title = "Engine speed and load", range = 20, items = g("car/rpm", "car/engineLoad", "car/engineThrottle")}),
    at(R, 0.7, L, 0.3, {kind = "graph", title = "Boost", range = 20, items = g("car/boost", "car/turboRpm")})
  }},
  {name = "Brakes and tires", panels = {
    at(0, 0, L, 0.235, brakes()),
    at(0, 0.235, L, 0.265, {kind = "graph", title = "Brake surface", range = 60, axis = "fit", items = g("corner/*/brakeSurfaceTemp")}),
    at(0, 0.5, L, 0.25, {kind = "graph", title = "Brake torque", range = 20, items = g("corner/*/brakeTorque")}),
    at(0, 0.75, L, 0.25, {kind = "graph", title = "Pedals", range = 20, axis = "fixed", items = g("car/brake", "car/throttle")}),
    at(R, 0, L, 0.235, tires()),
    at(R, 0.235, L, 0.265, {kind = "graph", title = "Tire temperature", range = 60, axis = "fit", items = g("corner/*/tireTemp")}),
    at(R, 0.5, L, 0.25, {kind = "graph", title = "Slip", range = 20, items = g("corner/*/slip")}),
    at(R, 0.75, L, 0.25, {kind = "graph", title = "Wheel speed", range = 20, items = g("corner/*/speed")})
  }},
  {name = "Suspension", panels = {
    at(0, 0, L, 0.235, {kind = "wheels", title = "Wheel alignment", items = g("corner/*/camber", "corner/*/toe", "corner/*/travel", "corner/*/load")}),
    at(0, 0.235, L, 0.27, {kind = "graph", title = "Suspension travel", range = 10, items = g("corner/*/travel")}),
    at(0, 0.505, L, 0.245, {kind = "graph", title = "Camber", range = 10, items = g("corner/*/camber")}),
    at(0, 0.75, L, 0.25, {kind = "graph", title = "Toe", range = 10, items = g("corner/*/toe")}),
    at(R, 0, L, 0.27, {kind = "graph", title = "Load on each wheel", range = 10, items = g("corner/*/load")}),
    at(R, 0.27, L, 0.2, {kind = "values", title = "Weight", items = g("car/weight", "car/frontShare", "car/leftShare", "car/weightOnWheels", "car/pitch", "car/roll")}),
    at(R, 0.47, L, 0.28, gs()),
    at(R, 0.75, L, 0.25, {kind = "graph", title = "Pitch and roll", range = 10, items = g("car/pitch", "car/roll")})
  }},
  {name = "Drivetrain", panels = {
    at(0, 0, L, 0.12, dash()),
    at(0, 0.12, L, 0.4, {kind = "table", title = "Drivetrain parts", rows = "powertrain", items = g({id = "v:powertrain/*/inputAV", label = "Speed in"}, {id = "v:powertrain/*/outputAV1", label = "Speed out"}, {id = "v:powertrain/*/outputTorque1", label = "Torque"})}),
    at(0, 0.52, L, 0.22, {kind = "values", title = "Gearbox and clutch", items = g("car/gear", "car/gearRatio", "car/clutch", "car/clutchSlip", "car/clutchTemp", "car/clutchEfficiency", "car/lockup")}),
    at(0, 0.74, L, 0.26, {kind = "graph", title = "Clutch", range = 20, items = g("car/clutchSlip", "car/clutchTemp")}),
    at(R, 0, L, 0.27, {kind = "graph", title = "Drive torque at each wheel", range = 20, items = g("corner/*/driveTorque")}),
    at(R, 0.27, L, 0.25, {kind = "graph", title = "Wheel speed", range = 20, items = g("corner/*/speed")}),
    at(R, 0.52, L, 0.25, {kind = "graph", title = "Power", range = 20, items = g("car/enginePower", "car/wheelPower")}),
    at(R, 0.77, L, 0.23, {kind = "graph", title = "Engine speed", range = 20, items = g("car/rpm")})
  }},
  {name = "Testing", panels = {
    at(0, 0, L, 0.12, dash()),
    at(0, 0.12, L, 0.26, ai()),
    at(0, 0.38, L, 0.29, timers()),
    at(0, 0.67, L, 0.33, {kind = "graph", title = "Speed and g-force", range = 30, items = g("car/speed", "car/accelLongSmooth")}),
    at(R, 0, L, 0.2, {kind = "values", title = "Damage", items = g("car/damage", "car/brokenBeams", "car/deformedBeams", "car/beamCount", "car/nodeCount")}),
    at(R, 0.2, L, 0.2, {kind = "values", title = "Steering feel", items = g("car/steering", "car/ffbAtWheel", "car/ffbAtDriver", "car/ffbLimit", "car/yawRate", "car/slipAngle")}),
    at(R, 0.4, L, 0.2, {kind = "values", title = "Frame rate", items = g("g:game/fps", "g:game/frameMs", "g:game/cpuMs", "g:game/gpuMs", "g:game/hudMs", "g:game/simSpeed")}),
    at(R, 0.6, L, 0.2, {kind = "graph", title = "Frame time", range = 30, axis = "fit", items = g("g:game/frameMs")}),
    at(R, 0.8, L, 0.2, {kind = "messages", title = "Messages"})
  }}
}
