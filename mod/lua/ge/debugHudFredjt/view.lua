-- Drawing: text, colors, and the parts that panels are made of.
local V = {}
local im = ui_imgui
local C = require("ge/debugHudFredjt/catalog")
local D = require("ge/debugHudFredjt/data")
local floor, ceil, max, min, abs, log10 = math.floor, math.ceil, math.max, math.min, math.abs, math.log10

V.textScale = 1.15 -- the person's setting; each panel can multiply it
V.size = 16        -- pixels of normal text in the panel being drawn

local function rgb(hex, a)
  local r, g, b = tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16)
  return im.GetColorU322(im.ImVec4(r / 255, g / 255, b / 255, a or 1))
end
local cache = {}
function V.color(hex, a)
  local k = a and (hex .. a) or hex
  local c = cache[k]
  if not c then c = rgb(hex, a) cache[k] = c end
  return c
end
function V.vec4(hex, a)
  return im.ImVec4(tonumber(hex:sub(2, 3), 16) / 255, tonumber(hex:sub(4, 5), 16) / 255, tonumber(hex:sub(6, 7), 16) / 255, a or 1)
end
-- eight colors in a fixed order, picked to stay apart also for color-blind eyes on a dark ground
V.series = {"#338ced", "#e76624", "#00a888", "#d28e05", "#e24d8b", "#0aac23", "#9887ef", "#eb6263"}
V.ink, V.ink2, V.grid, V.axis, V.ground, V.tile = "#efefef", "#b4b4b4", "#383838", "#5a5a5a", "#141414", "#242424"
V.good, V.warn, V.crit = "#0aac23", "#fbb315", "#dc3c3d"

local vec = im.ImVec2
V.vec = vec
-- Text at any size. The game's binding for fonts is broken (GetFont fails), so the size is set on the window instead.
V.font = 19 -- pixels of the font at scale 1
local sizeNow
function V.setSize(px)
  if px ~= sizeNow then
    im.SetWindowFontScale(px / V.font)
    sizeNow = px
  end
end
function V.newWindow() sizeNow = nil V.setSize(V.size) end
function V.text(dl, x, y, str, hex, size, alpha)
  V.setSize(size or V.size)
  im.ImDrawList_AddText1(dl, vec(floor(x), floor(y)), V.color(hex or V.ink, alpha), str)
end
-- text as it is, for the windows: TextColored, TextWrapped and TextDisabled of the library read "%" as a code
function V.say(str, hex, wrap)
  im.PushStyleColor2(im.Col_Text, V.vec4(hex or V.ink))
  if wrap then im.PushTextWrapPos(0) end
  im.TextUnformatted(str)
  if wrap then im.PopTextWrapPos() end
  im.PopStyleColor()
end
local widths, widthsN = {}, 0
function V.width(str, size)
  local w = widths[str]
  if not w then
    if widthsN > 4000 then widths, widthsN = {}, 0 end
    w = im.CalcTextSize(str).x / im.GetFontSize()
    widths[str] = w
    widthsN = widthsN + 1
  end
  return w * (size or V.size)
end
function V.fit(str, size, room)
  if V.width(str, size) <= room then return str end
  local n = #str
  while n > 1 do
    n = n - 1
    while n > 1 and str:byte(n + 1) and str:byte(n + 1) >= 128 and str:byte(n + 1) < 192 do n = n - 1 end
    if V.width(str:sub(1, n), size) + V.width("..", size) <= room then return str:sub(1, n) .. ".." end
  end
  return ""
end
function V.rect(dl, x, y, w, h, hex, a, round) im.ImDrawList_AddRectFilled(dl, vec(x, y), vec(x + w, y + h), V.color(hex, a), round or 0) end
function V.box(dl, x, y, w, h, hex, a, round, t) im.ImDrawList_AddRect(dl, vec(x, y), vec(x + w, y + h), V.color(hex, a), round or 0, 0, t or 1) end
function V.line(dl, x1, y1, x2, y2, hex, a, t) im.ImDrawList_AddLine(dl, vec(x1, y1), vec(x2, y2), V.color(hex, a), t or 1) end
function V.dot(dl, x, y, r, hex, a) im.ImDrawList_AddCircleFilled(dl, vec(x, y), r, V.color(hex, a), 16) end

function V.state(v, warn, crit)
  if type(v) ~= "number" then return nil end
  if crit and v >= crit then return V.crit end
  if warn and v >= warn then return V.warn end
end

-- round steps for an axis
function V.ticks(lo, hi, want)
  local span = hi - lo
  if span <= 0 then return {lo}, 1 end
  local raw = span / max(1, want)
  local p = 10 ^ floor(log10(raw))
  local m = raw / p
  local step = (m <= 1 and 1 or m <= 2 and 2 or m <= 5 and 5 or 10) * p
  local t = {}
  for k = ceil(lo / step - 1e-6), floor(hi / step + 1e-6) do t[#t + 1] = k * step end
  return t, step
end
function V.tickText(x, step)
  if abs(x) >= 1e6 then return string.format("%gM", x / 1e6) end
  if abs(x) >= 1e5 then return string.format("%gk", x / 1e3) end
  if abs(x) < step * 1e-6 then return "0" end
  local d = -floor(log10(step) + 1e-6)
  if d <= 0 then d = 0 end -- also turns "-0" into 0
  return string.format("%." .. min(d, 6) .. "f", x)
end

-- one curve, from the lowest and highest value of each column
local pt = vec(0, 0)
function V.curve(dl, x, w, n, lo, hi, toY, hex, thick)
  local dx, k = w / n, 0
  local col = V.color(hex)
  local function flush()
    if k >= 2 then dl:PathStroke(col, 0, thick) else dl:PathClear() end
    k = 0
  end
  local prev
  for i = 1, n do
    local l = lo[i]
    if l then
      local h = hi[i]
      local px = x + (i - 0.5) * dx
      local function put(v, side)
        k = k + 1
        pt.x, pt.y = px + (side or 0), toY(v)
        dl:PathLineTo(pt)
      end
      -- a steady slope is one point a column; only real ups and downs inside a column are drawn as such
      local a, b = lo[i - 1], lo[i + 1]
      local slope = a and b and abs(hi[i + 1] + b - hi[i - 1] - a) / 2 or a and abs(l + h - a - hi[i - 1]) or b and abs(hi[i + 1] + b - l - h) or 0
      if h - l <= slope * 1.5 or abs(toY(h) - toY(l)) < 1.5 then put((l + h) / 2) prev = (l + h) / 2
      elseif prev and abs(prev - l) > abs(prev - h) then put(h, -dx / 4) put(l, dx / 4) prev = l
      else put(l, -dx / 4) put(h, dx / 4) prev = h end
    elseif k > 0 then flush() prev = nil end
  end
  flush()
end

return V
