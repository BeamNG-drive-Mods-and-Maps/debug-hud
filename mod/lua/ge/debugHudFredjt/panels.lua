-- The panels: what each kind draws inside its window.
local M = {}
local im = ui_imgui
local C = require("ge/debugHudFredjt/catalog")
local D = require("ge/debugHudFredjt/data")
local V = require("ge/debugHudFredjt/view")
local floor, ceil, max, min, abs, pi, cos, sin = math.floor, math.ceil, math.max, math.min, math.abs, math.pi, math.cos, math.sin

---------------------------------------------------------------- items
-- The general styles (graph to xy below) take any values: numbers, words, one for the car or one for each wheel or part.
-- An item is one value a panel shows: {id=, label=, unit=, q=, color=, dec=, lo=, hi=, warn=, crit=}; "*" in the id stands for every wheel or device.
local lists = setmetatable({}, {__mode = "k"})
function M.touch(p) lists[p] = nil end
function M.items(p)
  local l = lists[p]
  if l and l.n == D.metaN then return l end
  l = {n = D.metaN}
  local used = 0
  local many = 0
  for _, it in ipairs(p.items or {}) do if it.id:find("*", 1, true) then many = many + 1 end end
  for _, it in ipairs(p.items or {}) do
    local ids = D.expand(it.id)
    for k, id in ipairs(ids or {it.id}) do
      local i = C.describe(id)
      used = used + 1
      local label = it.label or i.label
      if i.who then label = (ids and many == 1 and #(p.items) == 1) and i.who or (i.who .. " " .. label:sub(1, 1):lower() .. label:sub(2)) end
      l[#l + 1] = {
        id = id, src = it, tail = id:sub(3):gsub("^(%w+)/[^/]+/(.+)$", i.who and "%1/*/%2" or "%0"), label = label, short = it.label or i.label, who = i.who, q = it.q or i.q, unit = it.unit, dec = it.dec,
        color = (not ids or k == 1) and it.color or V.series[(used - 1) % 8 + 1],
        lo = it.lo or i.lo, hi = it.hi or i.hi, warn = it.warn or i.warn, crit = it.crit or i.crit
      }
    end
  end
  lists[p] = l
  return l
end
-- the same values by what they belong to: {who =, root =, items =} for each wheel or part, and one without "who" for the car's own
local function groups(l)
  if l.groups then return l.groups end
  local r, by = {}, {}
  for _, it in ipairs(l) do
    local root = it.who and it.id:match("^%w:([^/]+)") or ""
    local key = root .. "|" .. (it.who or "")
    local g = by[key]
    if not g then g = {who = it.who, root = root, items = {}} by[key] = g r[#r + 1] = g end
    g.items[#g.items + 1] = it
  end
  l.groups = r
  return r
end
local function nothing(p, dl, x, y)
  local t = "Nothing to show yet. Add a value from the panel's settings."
  if D.metaN == 0 then t = "Waiting for a vehicle" elseif #(p.items or {}) > 0 then t = "This vehicle has none of these values" end
  V.text(dl, x, y, t, V.ink2)
end
local function text(it, v) return C.text(v, it.q, it.unit, it.dec) end
M.text = text
local function shown(it, v) local u = C.unit(it.q, it.unit) return v * u[2] + u[3] end
M.shown = shown

---------------------------------------------------------------- graph
local lo, hi = {}, {}
local cols = {} -- item -> its columns, worked out at most 30 times a second
local function columns(p, it, c, range, n)
  local k = p.id .. it.id
  local e = cols[k]
  if not e then e = {lo = {}, hi = {}} cols[k] = e end
  if e.n ~= n or e.range ~= range or D.now - e.at >= 0.03 or D.now < e.at then
    e.any = D.columns(c, range, n, e.lo, e.hi)
    e.n, e.range, e.at = n, range, D.now
  end
  return e
end
function M.forgetColumns() cols = {} end

local function lanes(l)
  local r, by = {}, {}
  for _, it in ipairs(l) do
    local u = C.unit(it.q, it.unit)
    local key = (u[1] == "" and it.q or u[1])
    local g = by[key]
    if not g then g = {unit = u[1], items = {}, key = key} by[key] = g r[#r + 1] = g end
    g.items[#g.items + 1] = it
  end
  -- many parts with several values each: a lane for each value, with its name once above the parts
  local out = {}
  for _, g in ipairs(r) do
    local subs, bySrc = {}, {}
    for _, it in ipairs(g.items) do
      local q = bySrc[it.src]
      if not q then q = {unit = g.unit, items = {}, key = g.key .. it.src.id, title = it.who and it.short} bySrc[it.src] = q subs[#subs + 1] = q end
      q.items[#q.items + 1] = it
    end
    if #g.items > 8 and #subs > 1 and #g.items > #subs then for _, q in ipairs(subs) do out[#out + 1] = q end else out[#out + 1] = g end
  end
  return out
end

local function nameIn(it, title) return title and it.who or it.label end
local function legendFit(w, l, title)
  local s, cw = V.size, 0
  for _, it in ipairs(l) do cw = max(cw, V.width(nameIn(it, title), s) + V.width(C.unit(it.q, it.unit)[1], s)) end
  cw = min(w, cw + s * 4.6)
  local per = max(1, min(#l, floor(w / cw)))
  while per > 1 and #l <= 8 and #l % per ~= 0 do per = per - 1 end -- full rows
  return per
end
local function legend(dl, x, y, w, l, hoverT, title)
  -- a colored line, the name, and the value now (or under the pointer), as many to a row as fit
  local s = V.size
  local per = legendFit(w, l, title)
  local cw = w / per
  local head = 0
  if title then V.text(dl, x, y, title, V.ink) head = s * 1.25 end
  for i, it in ipairs(l) do
    local cx, cy = x + ((i - 1) % per) * cw, y + head + floor((i - 1) / per) * s * 1.25
    local c = D.chan[it.id]
    local v = c and c.v
    if hoverT and c then v = D.at(c, hoverT) end
    local a, u = text(it, v)
    local val = u ~= "" and (a .. " " .. u) or a
    V.rect(dl, cx, cy + s * 0.5, s * 0.8, 3, it.color)
    local vw = V.width(val, s)
    V.text(dl, cx + s, cy, V.fit(nameIn(it, title), s, cw - s * 1.8 - vw), V.ink2)
    V.text(dl, cx + cw - vw - s * 0.5, cy, val, V.state(v, it.warn, it.crit) or V.ink)
  end
  return head + ceil(#l / per) * s * 1.25
end

-- words over time: a strip that changes where the word changed
local function strip(dl, x, y, w, h, it, range, hoverT)
  local s = V.size
  local c = D.chan[it.id]
  local l = c.words or {}
  local t0 = D.now - range
  local now = c.v
  V.rect(dl, x, y, w, h, "#000000", 0.28)
  for i = #l, 1, -1 do
    local a, b = l[i].t, l[i + 1] and l[i + 1].t or D.now
    if b < t0 then break end
    if hoverT and hoverT >= a and hoverT <= b then now = l[i].s end
    if l[i].s and b > a then
      local xa, xb = x + max(0, (a - t0) / range) * w, x + (b - t0) / range * w
      V.rect(dl, xa, y, max(1, xb - xa - 1), h, it.color, l[i].s == "no" and 0.12 or 0.45)
      if xb - xa > s * 1.2 then V.text(dl, xa + 4, y + (h - s) / 2 - 1, V.fit(l[i].s, s * 0.9, xb - xa - 8), V.ink, s * 0.9) end
    end
  end
  return now
end
function M.graph(p, dl, x, y, w, h)
  local all = M.items(p)
  local s = V.size
  if #all == 0 then return nothing(p, dl, x, y) end
  local l, wordy = {}, {}
  for _, it in ipairs(all) do
    if D.use(it.id).word then wordy[#wordy + 1] = it else l[#l + 1] = it end
  end
  local range = p.range or 30
  local ls = lanes(l)
  local whole = h
  local mx, my
  local mp = im.GetMousePos()
  if p.hovered then mx, my = mp.x, mp.y end
  local small = s * 0.85
  local tH = small * 1.25
  -- lanes share the panel; when they would get too flat to read, the panel scrolls
  local wordH = s * 2.7
  local least = s * 4
  for _, g in ipairs(ls) do least = max(least, ceil(#g.items / legendFit(w, g.items, g.title)) * s * 1.25 + (g.title and s * 1.25 or 0) + s * 3) end
  h = max(h, tH + #wordy * wordH + #ls * least)
  local laneH = (h - tH - #wordy * wordH) / max(1, #ls)
  local axisW = s * 2.6
  local gx, gw = x + axisW, max(20, w - axisW - 2)
  local hoverT = mx and mx >= gx and mx <= gx + gw and my >= y and my <= y + h and D.now - range * (1 - (mx - gx) / gw) or nil
  local n = max(20, min(400, floor(gw / 3)))
  for li, g in ipairs(ls) do
    local ly = y + (li - 1) * laneH
    local used = legend(dl, x, ly, w, g.items, hoverT, g.title)
    local py, ph = ly + used + 3, laneH - used - 7
    if ph > 12 then
      -- the range of the axis, in the unit shown
      local a, b
      for _, it in ipairs(g.items) do
        local e = columns(p, it, D.chan[it.id], range, n)
        if e.any then
          for i = 1, n do
            if e.lo[i] then
              if not a or e.lo[i] < a then a = e.lo[i] end
              if not b or e.hi[i] > b then b = e.hi[i] end
            end
          end
        end
      end
      local first = g.items[1]
      local fixed = p.axis == "fixed"
      if fixed or p.axis ~= "fit" then
        -- "usual": start from the usual range, and grow when the value leaves it
        local ul, uh
        for _, it in ipairs(g.items) do
          local l1, h1 = it.lo, it.hi
          if l1 and h1 and not fixed then
            -- the car's own limit where it has one
            local lim = C.limit[it.id:sub(3)]
            local v1 = lim and not it.src.hi and D.use("v:" .. lim[1]).v
            if type(v1) == "number" and v1 > 0 then h1 = v1 if lim[3] then l1 = -v1 end end
          end
          if l1 and (not ul or l1 < ul) then ul = l1 end
          if h1 and (not uh or h1 > uh) then uh = h1 end
        end
        if ul and uh then
          if fixed or not a then a, b = ul, uh else a, b = min(a, ul), max(b, uh) end
        end
      end
      if not a then a, b = 0, 1 end
      a, b = shown(first, a), shown(first, b)
      if b - a < 1e-6 then local m = max(abs(a) * 0.05, 0.5) a, b = a - m, b + m elseif not fixed then local m = (b - a) * 0.04 a, b = a - m, b + m end
      -- the axis moves calmly, not with every sample
      local key = p.id .. g.key
      M.axes = M.axes or {}
      local ax = M.axes[key]
      if not ax or fixed then ax = {a, b} M.axes[key] = ax else
        local k = (a < ax[1] or b > ax[2]) and 1 or 0.06
        ax[1] = (a < ax[1]) and a or ax[1] + (a - ax[1]) * k * (a < ax[1] and 1 or 0.5)
        ax[2] = (b > ax[2]) and b or ax[2] + (b - ax[2]) * 0.03
      end
      a, b = ax[1], ax[2]
      local sy = ph / (b - a)
      local bottom = py + ph
      V.rect(dl, gx, py, gw, ph, "#000000", 0.28)
      local tk, step = V.ticks(a, b, max(2, floor(ph / (small * 2))))
      for _, t in ipairs(tk) do
        local ty = bottom - (t - a) * sy
        V.line(dl, gx, ty, gx + gw, ty, t == 0 and V.axis or V.grid)
        local str = V.tickText(t, step)
        V.text(dl, gx - V.width(str, small) - 5, min(max(ty - small * 0.55, py - 2), bottom - small * 0.9), str, V.ink2, small)
      end
      local per = range >= 120 and 60 or 1
      local tt, ts = V.ticks(0, range / per, max(2, floor(gw / (small * 5))))
      for _, t in ipairs(tt) do
        t = t * per
        local tx = gx + gw * (1 - t / range)
        if t > 0 and t < range then V.line(dl, tx, py, tx, bottom, V.grid) end
        if li == #ls and tx > gx + small * 1.5 then
          local str = t == 0 and "now" or (range >= 120 and string.format("-%g min", t / 60) or string.format("-%g s", t))
          V.text(dl, min(tx - V.width(str, small) / 2, gx + gw - V.width(str, small)), bottom + 2, str, V.ink2, small)
        end
      end
      im.ImDrawList_PushClipRect(dl, V.vec(gx, py), V.vec(gx + gw, bottom), true)
      for _, it in ipairs(g.items) do
        local e = cols[p.id .. it.id]
        if e and e.any then
          local u = C.unit(it.q, it.unit)
          local m, o = u[2] * sy, (u[3] - a) * sy
          V.curve(dl, gx, gw, n, e.lo, e.hi, function(v) return bottom - v * m - o end, it.color, p.thick or 2)
        end
      end
      if hoverT then V.line(dl, mx, py, mx, bottom, V.ink, 0.7) end
      im.ImDrawList_PopClipRect(dl)
      if hoverT and li == 1 then
        local str = string.format("%.1f s ago", D.now - hoverT)
        V.text(dl, min(mx + 5, gx + gw - V.width(str, small)), py + 2, str, V.ink, small)
      end
    end
  end
  for i, it in ipairs(wordy) do
    local ly = y + #ls * laneH + (i - 1) * wordH
    local v = strip(dl, gx, ly + s * 1.25, gw, s * 1.15, it, range, hoverT)
    local a = V.fit((text(it, v)), s, w * 0.6)
    V.rect(dl, x, ly + s * 0.5, s * 0.8, 3, it.color)
    V.text(dl, x + s, ly, V.fit(it.label, s, w - s * 2 - V.width(a, s)), V.ink2)
    V.text(dl, x + w - V.width(a, s) - s * 0.5, ly, a, V.ink)
  end
  if #ls == 0 then
    for _, t in ipairs({0, 0.5, 1}) do
      local str = t == 1 and "now" or string.format("-%g s", range * (1 - t))
      V.text(dl, gx + (gw - V.width(str, small)) * t, y + #wordy * wordH, str, V.ink2, small)
    end
  end
  if h > whole then return h end
end

---------------------------------------------------------------- list of numbers
-- a value that is only looked at, such as a weight, has no range and no bar
local function ranged(it) return it.hi ~= nil and it.lo ~= nil end
function M.values(p, dl, x, y, w, h)
  local l = M.items(p)
  local s = V.size
  if #l == 0 then return nothing(p, dl, x, y) end
  local row = s * 1.4
  local nc = p.columns or 1
  local cw = w / nc
  local rows = ceil(#l / nc)
  local cy0 = y
  for i, it in ipairs(l) do
    local c = D.use(it.id)
    local cx, cy = x + floor((i - 1) / max(1, rows)) * cw, cy0 + ((i - 1) % rows) * row
    local a, u = text(it, c.v)
    local hot = V.state(c.v, it.warn, it.crit)
    local right = cx + cw - (nc > 1 and s * 0.8 or 0)
    local uw = V.width("lb-ft", s * 0.85) + 4
    local range
    if p.bars ~= false then
      if type(c.v) == "number" and ranged(it) then
        local lo1, hi1, a1, b1 = D.scale(it, c)
        local f = (c.v - lo1) / (hi1 - lo1)
        range = p.ranges ~= false and it.q ~= "share" and (V.tickText(a1, 1) .. " to " .. V.tickText(b1, b1 < 10 and 0.1 or 1)) or nil
        local bw = right - cx
        V.rect(dl, cx, cy + row - 4, bw, 2, V.grid)
        local z = lo1 < 0 and min(1, -lo1 / (hi1 - lo1)) or 0
        V.rect(dl, cx + bw * min(z, f), cy + row - 4, max(1, bw * abs(f - z)), 2, hot or V.series[1])
      end
    end
    if type(c.v) == "string" then a = V.fit(a, s, max(s * 4, (right - cx) * 0.65)) end
    local peak = ""
    if p.peaks and c.max and type(c.v) == "number" then
      peak = (text(it, c.min)) .. " to " .. (text(it, c.max))
      V.text(dl, right - uw - s * 4 - V.width(peak, s * 0.85), cy + s * 0.1, peak, V.ink2, s * 0.85)
    end
    V.text(dl, right - uw + 4, cy + s * 0.12, u, V.ink2, s * 0.85)
    local room = right - uw - cx - V.width(a, s) - s * 0.5 - (peak ~= "" and V.width(peak, s * 0.85) + s * 2 or 0)
    local name = V.fit(it.label, s, room)
    V.text(dl, cx, cy, name, V.ink2)
    if range and V.width(name, s) + V.width(range, s * 0.75) + s < room then V.text(dl, cx + V.width(name, s) + s * 0.6, cy + s * 0.2, range, "#8a8a8a", s * 0.75) end
    if u == "" then V.text(dl, right - V.width(a, s), cy, a, hot or V.ink) else V.text(dl, right - uw - V.width(a, s), cy, a, hot or V.ink) end
  end
  return rows * row
end

---------------------------------------------------------------- big numbers
function M.tiles(p, dl, x, y, w, h)
  local l = M.items(p)
  if #l == 0 then return nothing(p, dl, x, y) end
  local s = V.size
  local nc = p.columns or max(1, min(#l, floor(w / (s * 6.5))))
  local nr = ceil(#l / nc)
  local cw, ch = w / nc, max(h / nr, s * 2.6)
  local big = max(s, min(ch - s * 1.25, cw / 3.3))
  for i, it in ipairs(l) do
    local c = D.use(it.id)
    local cx, cy = x + ((i - 1) % nc) * cw, y + floor((i - 1) / nc) * ch
    local a, u = text(it, c.v)
    local hot = V.state(c.v, it.warn, it.crit)
    V.text(dl, cx, cy, V.fit(it.label, s * 0.9, cw - 6), V.ink2, s * 0.9)
    local sz = big
    local need = V.width(a, sz) + (u ~= "" and V.width(u, s) + 5 or 0)
    if need > cw - 8 then sz = sz * max(0.4, (cw - 8 - (u ~= "" and V.width(u, s) + 5 or 0)) / V.width(a, sz)) end
    a = V.fit(a, sz, cw - 6)
    V.text(dl, cx, cy + s * 1.05, a, hot or V.ink, sz)
    if u ~= "" then V.text(dl, cx + V.width(a, sz) + 5, cy + s * 1.05 + sz - s * 1.1, u, V.ink2, s) end
  end
  return nr * ch
end

---------------------------------------------------------------- dials
function M.gauge(p, dl, x, y, w, h)
  local l = M.items(p)
  local s = V.size
  if #l == 0 then return nothing(p, dl, x, y) end
  local nc, best = p.columns or 1, 0
  for k = 1, p.columns and 0 or #l do
    local r = min(w / k, h / ceil(#l / k))
    if r > best then best, nc = r, k end
  end
  -- too many for the room: dials of a readable size, and the panel scrolls
  local least = s * 5.5
  if not p.columns and best < least then nc = max(1, min(#l, floor(w / least))) end
  local nr = ceil(#l / nc)
  local cw = w / nc
  local ch = max(h / nr, min(least, cw))
  for i, it in ipairs(l) do
    local c = D.use(it.id)
    local cx, cy = x + ((i - 1) % nc + 0.5) * cw, y + floor((i - 1) / nc) * ch + ch * 0.54
    local r = min(cw, ch - s * 0.6) * 0.44
    local lo0, hi0 = D.scale(it, c)
    local a0, a1 = pi * 0.75, pi * 2.25
    local t = max(4, r * 0.11)
    local function arc(f, g, hex)
      if g <= f then return end
      im.ImDrawList_PathArcTo(dl, V.vec(cx, cy), r - t / 2, a0 + (a1 - a0) * f, a0 + (a1 - a0) * g, 40)
      im.ImDrawList_PathStroke(dl, V.color(hex), 0, t)
    end
    arc(0, 1, V.grid)
    local hot = V.state(c.v, it.warn, it.crit)
    if type(c.v) == "number" then
      local z = lo0 < 0 and -lo0 / (hi0 - lo0) or 0
      local f = (c.v - lo0) / (hi0 - lo0)
      arc(min(z, f), max(z, f), hot or it.color)
    end
    local small = max(9, r * 0.17)
    local u = C.unit(it.q, it.unit)
    local tk, step = {}, 1
    if not c.word and (c.v ~= nil or it.hi) then tk, step = V.ticks(lo0 * u[2] + u[3], hi0 * u[2] + u[3], r > 60 and 6 or 3) end
    for _, q in ipairs(tk) do
      local f = ((q - u[3]) / u[2] - lo0) / (hi0 - lo0)
      local an = a0 + (a1 - a0) * f
      local str = V.tickText(q, step)
      local rr = r - t - small * 0.9
      V.text(dl, cx + cos(an) * rr - V.width(str, small) / 2, cy + sin(an) * rr - small / 2, str, V.ink2, small)
    end
    local str, unit = text(it, c.v)
    local sz = r * 0.46
    if c.word then sz = max(s * 0.8, min(sz, sz * 1.5 * r / max(1, V.width(str, sz)))) str = V.fit(str, sz, 1.6 * r) end
    V.text(dl, cx - V.width(str, sz) / 2, cy - sz * 0.5, str, hot or V.ink, sz)
    local un = max(10, r * 0.2)
    V.text(dl, cx - V.width(unit, un) / 2, cy + sz * 0.45, unit, V.ink2, un)
    local nm = V.fit(it.label, s * 0.9, cw - 4)
    V.text(dl, cx - V.width(nm, s * 0.9) / 2, cy + r * 0.78, nm, V.ink2, s * 0.9)
  end
  return nr * ch
end

---------------------------------------------------------------- one tile for each wheel, placed as on the car
local heat = {{0, "#1757ac"}, {0.35, "#0aac23"}, {0.62, "#d28e05"}, {1, "#dc3c3d"}}
local function heatColor(it, v)
  if type(v) ~= "number" then return V.tile end
  if it.crit and v >= it.crit then return V.crit elseif it.warn and v >= it.warn then return "#9a6a00" end
  return V.tile
end
function M.wheels(p, dl, x, y, w, h)
  local l = M.items(p)
  local s = V.size
  if #l == 0 then return nothing(p, dl, x, y) end
  -- a tile for each wheel or part; the car's own values get a tile each
  local tiles = l.tiles
  if not tiles then
    tiles = {most = 1}
    for _, g in ipairs(groups(l)) do
      if g.who then tiles[#tiles + 1] = g tiles.most = max(tiles.most, #g.items) else
        for _, it in ipairs(g.items) do tiles[#tiles + 1] = {items = {it}} end
      end
    end
    l.tiles = tiles
  end
  local n = #tiles
  local per = min(n, p.columns or 2)
  local nr = ceil(n / per)
  local gap = 4
  local cw = (w - gap * (per - 1)) / per
  local ch = max((h - gap * (nr - 1)) / nr, s * 0.9 + (tiles.most - 1) * s * 1.2 + 6)
  for i, g in ipairs(tiles) do
    local cx, cy = x + ((i - 1) % per) * (cw + gap), y + floor((i - 1) / per) * (ch + gap)
    local first
    for k, it in ipairs(g.items) do
      local c = D.use(it.id)
      local a, u = text(it, c.v)
      if k == 1 then
        V.rect(dl, cx, cy, cw, ch, heatColor(it, c.v), 1, 4)
        local hs = max(s, min(ch - (#g.items - 1) * s * 1.2 - s * 0.5, cw / 3.6, s * 2.6))
        local nm = g.who and V.fit(g.who, s, cw * 0.5) or ""
        V.text(dl, cx + 6, cy + 3, nm, V.ink, s)
        local nw = g.who and V.width(nm, s) + 6 or 0
        -- the value leaves room for its name
        local under = #g.items == 1 and ch >= s * 2.5 -- a tile with one value has it below the name when it is high enough
        local most = cw - 18 - V.width(u, s) - (under and 0 or nw + s * 3)
        if under then hs = min(hs, ch - s * 1.4) end
        if V.width(a, hs) > most then
          hs = max(s * 0.9, hs * most / V.width(a, hs))
          if c.word then a = V.fit(a, hs, most) end
        end
        local room = cw - 18 - nw - (under and 0 or V.width(a, hs) + V.width(u, s))
        local vy = under and cy + s * 1.15 or cy
        V.text(dl, cx + 6 + nw, cy + 3 + s * 0.1, V.fit(it.short, s * 0.85, room), V.ink, s * 0.85, 0.8)
        V.text(dl, cx + cw - 8 - V.width(u, s * 0.9) - V.width(a, hs) - 4, vy + 1, a, V.ink, hs)
        V.text(dl, cx + cw - 6 - V.width(u, s * 0.9), vy + 1 + (hs - s) * 0.8, u, V.ink, s * 0.9)
        first = cy + hs + 4
      else
        local yy = first + (k - 2) * s * 1.2
        local val = V.fit(u ~= "" and a .. " " .. u or a, s * 0.95, cw * 0.6)
        local vw = V.width(val, s * 0.95)
        V.text(dl, cx + 6, yy, V.fit(it.short, s * 0.95, cw - vw - 18), V.ink, s * 0.95)
        V.text(dl, cx + cw - 6 - vw, yy, val, V.ink, s * 0.95)
      end
    end
  end
  return nr * (ch + gap) - gap
end

---------------------------------------------------------------- table: a row for each wheel or part and a column for each value; the car's own values with their lowest and highest
-- {root =, rows = {{who =, [tail] = item}}, cols = {item}} for each kind of part
local function sections(l)
  if l.sections then return l.sections end
  local r, by = {}, {}
  for _, g in ipairs(groups(l)) do
    local t = by[g.root]
    if not t then t = {root = g.root, rows = {}, cols = {}, has = {}} by[g.root] = t r[#r + 1] = t end
    if g.root == "" then t.rows = g.items else
      local row = {who = g.who}
      for _, it in ipairs(g.items) do
        row[it.tail] = it
        if not t.has[it.tail] then t.has[it.tail] = true t.cols[#t.cols + 1] = it end
      end
      t.rows[#t.rows + 1] = row
    end
  end
  l.sections = r
  return r
end
function M.table(p, dl, x, y, w, h)
  local l = M.items(p)
  if #l == 0 then return nothing(p, dl, x, y) end
  local s = V.size * 0.95
  local row = s * 1.35
  local yy = y
  for _, t in ipairs(sections(l)) do
    if t.root == "" then
      local cw = min(s * 5, w * 0.2)
      for k, n in ipairs({"Lowest", "Highest", "Now"}) do V.text(dl, x + w - (3 - k) * cw - 4 - V.width(n, s * 0.9), yy, n, V.ink2, s * 0.9) end
      yy = yy + row
      V.line(dl, x, yy - 3, x + w, yy - 3, V.axis)
      for _, it in ipairs(t.rows) do
        local c = D.use(it.id)
        local a, u = text(it, c.v)
        local name = it.label
        if c.word then
          a = V.fit(a, s, w * 0.6)
          V.text(dl, x, yy, V.fit(name, s, w - V.width(a, s) - s), V.ink, s)
        else
          name = V.fit(name .. (u ~= "" and ", " .. u or ""), s, w - 3 * cw - 4)
          V.text(dl, x, yy, name, V.ink, s)
          for k, q in ipairs({c.min or false, c.max or false}) do
            local b = q and V.fit((text(it, q)), s, cw - 4) or "--"
            V.text(dl, x + w - (3 - k) * cw - 4 - V.width(b, s), yy, b, V.ink2, s)
          end
          a = V.fit(a, s, cw - 4)
        end
        V.text(dl, x + w - 4 - V.width(a, s), yy, a, V.state(c.v, it.warn, it.crit) or V.ink, s)
        yy = yy + row
      end
      yy = yy + s * 0.6
    else
      local nw = 0
      for _, q in ipairs(t.rows) do nw = max(nw, V.width(q.who, s)) end
      nw = min(w * 0.4, nw + s)
      -- more columns than fit go into another block below
      local per = max(1, min(#t.cols, floor((w - nw) / (s * 3.6))))
      for from = 1, #t.cols, per do
        local cw = (w - nw) / min(per, #t.cols - from + 1)
        for k = from, min(#t.cols, from + per - 1) do
          local it = t.cols[k]
          local right = x + nw + (k - from + 1) * cw - 4
          local str = V.fit(it.short, s * 0.9, cw - 6)
          local u = C.unit(it.q, it.unit)[1]
          V.text(dl, right - V.width(str, s * 0.9), yy, str, V.ink2, s * 0.9)
          V.text(dl, right - V.width(u, s * 0.85), yy + s, u, V.ink2, s * 0.85)
        end
        yy = yy + row * 1.6
        V.line(dl, x, yy - 3, x + w, yy - 3, V.axis)
        for _, q in ipairs(t.rows) do
          V.text(dl, x, yy, V.fit(q.who, s, nw - 4), V.ink, s)
          for k = from, min(#t.cols, from + per - 1) do
            local it = q[t.cols[k].tail]
            local c = it and D.use(it.id)
            local a = c and c.v ~= nil and V.fit((text(it, c.v)), s, cw - 4) or "-"
            V.text(dl, x + nw + (k - from + 1) * cw - 4 - V.width(a, s), yy, a, c and V.state(c.v, it.warn, it.crit) or V.ink, s)
          end
          yy = yy + row
        end
        yy = yy + s * 0.6
      end
    end
  end
  return yy - s * 0.6 - y
end

---------------------------------------------------------------- one value against another, with a trail (g-forces, for one)
-- One value runs across; each of the others gets a plot with it. Values of the wheels or parts are paired up: front left with front left.
local speedItem = {kind = "xy", id = "speed", items = {{id = "v:car/speed"}}}
local rpmItem = {kind = "xy", id = "rpm", items = {{id = "v:car/rpm"}}}
function M.across(p) -- the source item that runs across, or nil for the car's speed
  if p.across == "speed" then return nil end
  for _, it in ipairs(p.items or {}) do if it.id == p.across then return it end end
  if #(p.items or {}) < 2 then return nil end
  for _, it in ipairs(p.items) do
    local c = D.chan[(D.expand(it.id) or {it.id})[1]]
    if c and c.n > 0 and not c.word then return it end -- one that has numbers
  end
end
local function keyRows(pairs_, w) -- rows that the names under a plot take
  local s = V.size
  local small, rows, qx = s * 0.85, 1, 0
  for _, q in ipairs(pairs_) do
    local qw = V.width(q.who, small) + s * 1.4
    if qx > 0 and qx + qw > w then rows, qx = rows + 1, 0 end
    q.row, q.x = rows, qx
    qx = qx + qw
  end
  return rows
end
local function plot(p, dl, x, y, w, h, pairs_, share)
  local s = V.size
  local a1, b1 = pairs_[1][1], pairs_[1][2]
  local many = #pairs_ > 1
  local sz = max(20, min(w, h - s * (many and 2.6 + keyRows(pairs_, w) * 1.1 or 2.6)))
  local cx, cy, r = x + w / 2, y + s * 1.3 + sz / 2, sz / 2 - 2
  local al, ah, bl, bh
  for _, q in ipairs(pairs_) do
    al, ah = D.scale(q[1], D.use(q[1].id))
    bl, bh = D.scale(q[2], D.use(q[2].id))
  end
  al, ah, bl, bh = shown(a1, al), shown(a1, ah), shown(b1, bl), shown(b1, bh)
  if a1.q == b1.q and al < 0 and bl < 0 then
    -- the same measure both ways: one scale for both, with zero in the middle
    local m = max(-al, ah, -bl, bh)
    al, ah, bl, bh = -m, m, -m, m
  end
  local function px(v) return cx + ((v - al) / (ah - al) * 2 - 1) * r end
  local function py(v) return cy - ((v - bl) / (bh - bl) * 2 - 1) * r end
  V.rect(dl, cx - r, cy - r, 2 * r, 2 * r, "#000000", 0.28)
  local small = s * 0.85
  local ta, sa = V.ticks(al, ah, 4)
  for i, t in ipairs(ta) do
    V.line(dl, px(t), cy - r, px(t), cy + r, t == 0 and V.axis or V.grid)
    local str = V.tickText(t, sa)
    if i > 1 and px(t) + V.width(str, small) / 2 < cx + r then V.text(dl, px(t) - V.width(str, small) / 2, cy + r - small * 1.1, str, V.ink2, small) end
  end
  local tb, st = V.ticks(bl, bh, 4)
  for _, t in ipairs(tb) do
    V.line(dl, cx - r, py(t), cx + r, py(t), t == 0 and V.axis or V.grid)
    V.text(dl, cx - r + 3, max(py(t) - small, cy - r), V.tickText(t, st), V.ink2, small)
  end
  if a1.q == "g" and b1.q == "g" then
    for _, q in ipairs(ah > 3 and {1, 2, 3} or ah > 1.6 and {1, 1.5} or {0.5, 1}) do im.ImDrawList_AddCircle(dl, V.vec(cx, cy), q / (ah - al) * 2 * r, V.color(V.axis), 48, 1) end
  end
  local trail = p.range or 5
  local stepN = max(2, ceil(share / 2))
  im.ImDrawList_PushClipRect(dl, V.vec(cx - r, cy - r), V.vec(cx + r, cy + r), true)
  for e, q in ipairs(pairs_) do
    local a, b = q[1], q[2]
    local ca, cb = D.use(a.id), D.use(b.id)
    local hex = many and V.series[(e - 1) % 8 + 1] or V.series[1]
    local lastX, lastY
    local j, oldest = cb.n - 1, max(0, cb.n - 2048)
    for k = ca.n - 1, max(0, ca.n - 601, ca.n - 2048), -stepN do
      local i = k % 2048
      local age = D.now - ca.t[i]
      if age > trail then break end
      -- the reading of the other value at the same moment
      while j > oldest and cb.t[j % 2048] > ca.t[i] + 1e-4 do j = j - 1 end
      if j < oldest or abs(cb.t[j % 2048] - ca.t[i]) > 0.5 then break end
      local qx, qy = px(shown(a, ca.r[i])), py(shown(b, cb.r[j % 2048]))
      if lastX and (abs(qx - lastX) + abs(qy - lastY) > 1) then
        V.line(dl, lastX, lastY, qx, qy, hex, floor((1 - age / trail) * 8) / 8, 2)
        lastX, lastY = qx, qy
      elseif not lastX then lastX, lastY = qx, qy end
    end
    if type(ca.v) == "number" and type(cb.v) == "number" then V.dot(dl, px(shown(a, ca.v)), py(shown(b, cb.v)), max(5, s * 0.35), many and hex or V.ink) end
  end
  im.ImDrawList_PopClipRect(dl)
  local function name(it)
    if many then local u = C.unit(it.q, it.unit)[1] return it.short .. (u ~= "" and ", " .. u or "") end
    local v, u = text(it, D.use(it.id).v)
    return it.label .. " " .. v .. " " .. u
  end
  local function put(str, yy) str = V.fit(str, s * 0.95, w) V.text(dl, cx - V.width(str, s * 0.95) / 2, yy, str, V.ink, s * 0.95) end
  put(name(b1), y)
  put(name(a1), cy + r + 3)
  if many then
    -- which color is which
    local ky = cy + r + s * 1.3
    for e, q in ipairs(pairs_) do
      local yy = ky + (q.row - 1) * s * 1.1
      V.rect(dl, x + q.x, yy + small * 0.4, s * 0.6, 3, V.series[(e - 1) % 8 + 1])
      V.text(dl, x + q.x + s * 0.8, yy, V.fit(q.who, small, w - s), V.ink2, small)
    end
  end
end
function M.xy(p, dl, x, y, w, h)
  local l = M.items(p)
  local s = V.size
  if #l == 0 then return nothing(p, dl, x, y) end
  for _, it in ipairs(l) do D.use(it.id) end
  local src = M.across(p)
  local others = false
  for _, it in ipairs(l) do if it.src ~= src and not D.use(it.id).word then others = true end end
  if not others then src = nil end -- nothing to set it against but the speed
  local base, baseOf = {}, {}
  for _, it in ipairs(l) do if it.src == src then base[#base + 1] = it if it.who then baseOf[it.who] = it end end end
  if not src then base = M.items(speedItem) end
  if #base == 0 then base = M.items(speedItem) end
  local only, count = nil, 0
  for _, it in ipairs(l) do if not D.use(it.id).word then only, count = it, count + 1 end end
  if base[1].id == "v:car/speed" and count == 1 and only.id == base[1].id then base = M.items(rpmItem) src = nil end -- speed alone goes with engine speed
  -- the others, one plot for each of the panel's values
  local plots, by, words_ = {}, {}, {}
  for _, it in ipairs(l) do
    if D.use(it.id).word then words_[#words_ + 1] = it
    elseif it.src ~= src and it.id ~= base[1].id then
      local g = by[it.src]
      if not g then g = {} by[it.src] = g plots[#plots + 1] = g end
      if it.who and baseOf[it.who] then g[#g + 1] = {baseOf[it.who], it, who = it.who}
      elseif not it.who and base[1].who then for _, b in ipairs(base) do g[#g + 1] = {b, it, who = b.who} end
      else g[#g + 1] = {base[1], it, who = it.who or ""} end
    end
  end
  local n = #plots
  local foot = #words_ * s * 1.3
  local total = foot
  if n > 0 then
    local nc, best = 1, 0
    for k = 1, n do
      local r = min(w / k, (h - foot) / ceil(n / k) - s * 2.6)
      if r > best then best, nc = r, k end
    end
    local least = s * 6.5
    if best < least then nc = max(1, min(n, floor(w / least))) end
    local nr = ceil(n / nc)
    local cw = w / nc
    local keys = 0
    for _, g in ipairs(plots) do if #g > 1 then keys = max(keys, keyRows(g, cw - 4)) end end
    local ch = max((h - foot) / nr, (n > 1 or keys > 1) and min(least, cw) + s * (2.6 + keys * 1.1) or 0)
    local lines = 0
    for _, g in ipairs(plots) do lines = lines + #g end
    for i, g in ipairs(plots) do plot(p, dl, x + ((i - 1) % nc) * cw + 2, y + floor((i - 1) / nc) * ch, cw - 4, ch, g, lines) end
    total = nr * ch + foot
  end
  for i, it in ipairs(words_) do
    local a = V.fit((text(it, D.use(it.id).v)), s, w * 0.6)
    local yy = y + total - foot + (i - 1) * s * 1.3
    V.text(dl, x, yy, V.fit(it.label, s, w - V.width(a, s) - s), V.ink2)
    V.text(dl, x + w - V.width(a, s), yy, a, V.ink)
  end
  return total
end

---------------------------------------------------------------- torque and power over engine speed
function M.curve(p, dl, x, y, w, h)
  local cv = D.meta.curve or {}
  local s = V.size
  if #cv == 0 then V.text(dl, x, y, "This engine has no torque curve", V.ink2) return end
  local rpm, tq, pw = D.use("v:car/rpm"), D.use("v:car/engineOutputTorque"), D.use("v:car/enginePower")
  local small = s * 0.85
  local maxR = max(1, cv[#cv][1], type(rpm.max) == "number" and rpm.max or 0)
  local rows = {{2, "torque", "Torque", V.series[1], tq}, {3, "power", "Power", V.series[2], pw}}
  local lh = (h - small * 1.3) / 2
  for i, q in ipairs(rows) do
    local u = C.unit(q[2])
    local top = 0
    for _, c in ipairs(cv) do top = max(top, c[q[1]] * u[2]) end
    local lv = type(q[5].v) == "number" and q[5].v * u[2] or 0
    M.curveTop = M.curveTop or {}
    local mem = M.curveTop[i]
    if not mem or mem.n ~= D.metaN then mem = {n = D.metaN, v = 0} M.curveTop[i] = mem end
    mem.v = max(mem.v, lv)
    top = top * 1.08
    if mem.v > top then top = D.round(mem.v) end
    local ly = y + (i - 1) * lh
    V.rect(dl, x, ly + s * 0.5, s * 0.8, 3, q[4])
    local best, at = 0, 0
    for _, c in ipairs(cv) do if c[q[1]] > best then best, at = c[q[1]], c[1] end end
    V.text(dl, x + s, ly, string.format("%s: %.0f %s now, curve peaks at %.0f %s, %d rpm", q[3], (type(q[5].v) == "number" and q[5].v or 0) * u[2], u[1], best * u[2], u[1], at), V.ink, small)
    local py, ph = ly + s * 1.35, lh - s * 1.6
    local gx, gw = x + s * 2.4, w - s * 2.4 - 2
    if ph > 10 and top > 0 then
      V.rect(dl, gx, py, gw, ph, "#000000", 0.28)
      local tk, step = V.ticks(0, top, max(1, floor(ph / (small * 2))))
      for _, t in ipairs(tk) do
        local ty = py + ph * (1 - t / top)
        V.line(dl, gx, ty, gx + gw, ty, V.grid)
        local str = V.tickText(t, step)
        V.text(dl, gx - V.width(str, small) - 4, max(py - 2, ty - small * 0.6), str, V.ink2, small)
      end
      if i == 2 then
        local tr, rs = V.ticks(0, maxR, max(2, floor(gw / (small * 4))))
        for _, t in ipairs(tr) do
          local str = V.tickText(t, rs)
          V.text(dl, min(gx + gw * t / maxR - V.width(str, small) / 2, gx + gw - V.width(str, small)), py + ph + 2, str, V.ink2, small)
        end
      end
      local lx, lyy
      for _, c in ipairs(cv) do
        local qx, qy = gx + gw * c[1] / maxR, py + ph * (1 - max(0, c[q[1]]) * u[2] / top)
        if lx then V.line(dl, lx, lyy, qx, qy, q[4], 1, 2) end
        lx, lyy = qx, qy
      end
      if type(rpm.v) == "number" and type(q[5].v) == "number" then
        local rx = gx + gw * min(1, max(0, rpm.v / maxR))
        V.line(dl, rx, py, rx, py + ph, V.ink, 0.4)
        V.dot(dl, rx, py + ph * (1 - max(0, min(1, q[5].v * u[2] / top))), max(4, s * 0.3), V.ink)
      end
    end
  end
end

---------------------------------------------------------------- messages
function M.messages(p, dl, x, y, w, h)
  local s = V.size
  local m = D.messages
  if #m == 0 then V.text(dl, x, y, "No messages yet", V.ink2) return end
  local yy = y
  for i = #m, 1, -1 do
    if yy + s > y + h then break end
    local age = D.clock() - m[i].at
    local t = age < 60 and string.format("%d s", age) or string.format("%d min", age / 60)
    V.text(dl, x, yy, t, V.ink2, s * 0.85)
    V.text(dl, x + s * 3.2, yy, V.fit((m[i].text:gsub("\n", " ")), s, w - s * 3.2), age < 5 and V.ink or V.ink2)
    yy = yy + s * 1.3
  end
end

---------------------------------------------------------------- acceleration and braking times
local T = {runs = {}, best = {}}
M.timers = T
local function timerDefs() local t = C.times[C.pref.speed == 2 and 2 or 1] return t.up, t.far, t.down end
local every = {up = {}, far = {}, down = {}} -- both systems run, so that either can be shown
for _, t in ipairs(C.times) do for k, l in pairs(t) do for _, q in ipairs(l) do table.insert(every[k], q) end end end
local nameOf = {}
for _, k in ipairs({"up", "far", "down"}) do for _, q in ipairs(every[k]) do local id = C.timeId(q[1]) nameOf[id] = q[1] table.insert(D.times.order, id) end end
function D.times.get(id)
  D.use("v:car/speed")
  local r = T.runs[nameOf[id]]
  return r and (r[3] or r[1])
end
function T.reset() T.runs, T.best, T.dist, T.start, T.brake = {}, {}, nil, nil, {} end
T.brake = {}
function T.step(c)
  local v = c.v
  if type(v) ~= "number" or c.at == T.last then return end
  local t0, v0 = T.last or c.at, T.lastV or v
  local dt = c.at - t0
  T.last, T.lastV = c.at, v
  if dt <= 0 or dt > 0.5 then T.start = nil T.brake = {} return end
  local up, far, down = every.up, every.far, every.down
  -- a start: leaving standstill
  if v < 0.15 then T.ready = true T.start = nil elseif T.ready and v0 < 0.15 or (T.ready and not T.start) then
    T.start, T.dist, T.ready = t0, 0, false
    T.runs = {}
  end
  if T.start then
    local d0 = T.dist
    T.dist = T.dist + (v + v0) / 2 * dt
    for _, q in ipairs(up) do
      if not T.runs[q[1]] and v >= q[2] then
        local f = v > v0 and (q[2] - v0) / (v - v0) or 1
        T.runs[q[1]] = {t0 + dt * max(0, min(1, f)) - T.start}
      end
    end
    for _, q in ipairs(far) do
      if not T.runs[q[1]] and T.dist >= q[2] then
        local f = (q[2] - d0) / max(1e-6, T.dist - d0)
        T.runs[q[1]] = {t0 + dt * f - T.start, v0 + (v - v0) * f}
      end
    end
  end
  for _, q in ipairs(down) do
    local b = T.brake[q[1]]
    if v0 >= q[2] and v < q[2] then
      local f = (v0 - q[2]) / max(1e-6, v0 - v)
      b = {t = c.at - dt * (1 - f), d = (v + q[2]) / 2 * dt * (1 - f)}
      T.brake[q[1]] = b
    elseif b and not b.done then
      if v >= q[2] then T.brake[q[1]] = nil else
        b.d = b.d + (v + v0) / 2 * dt
        if v < 0.15 then b.done = true T.runs[q[1]] = {c.at - b.t, nil, b.d} end
      end
    end
  end
  for k, r in pairs(T.runs) do
    local o = T.best[k]
    if not o or (r[3] or r[1]) < (o[3] or o[1]) then T.best[k] = r end
  end
end
function M.timersPanel(p, dl, x, y, w, h)
  local s = V.size
  D.use("v:car/speed")
  D.use("v:car/brake")
  local up, far, down = timerDefs()
  local row = s * 1.35
  local c1, c2 = x + w * 0.66, x + w
  V.text(dl, c1 - V.width("last", s * 0.85), y, "last", V.ink2, s * 0.85)
  V.text(dl, c2 - V.width("best", s * 0.85), y, "best", V.ink2, s * 0.85)
  local yy = y + s * 1.1
  local function show(r)
    if not r then return "--" end
    if r[3] then local u = C.unit("length") return string.format("%.0f %s", r[3] * u[2], u[1]) end
    return string.format("%.2f s", r[1])
  end
  for _, g in ipairs({up, far, down}) do
    for _, q in ipairs(g) do
      V.text(dl, x, yy, q[1], V.ink2)
      local a, b = show(T.runs[q[1]]), show(T.best[q[1]])
      V.text(dl, c1 - V.width(a), yy, a, V.ink)
      V.text(dl, c2 - V.width(b), yy, b, V.ink)
      yy = yy + row
    end
  end
  V.setSize(s)
  im.SetCursorScreenPos(V.vec(x, yy + 2))
  if im.SmallButton("Clear##timers") then T.reset() end
  return yy + s * 1.6 - y
end

---------------------------------------------------------------- AI driver
local aiModes = {{"disabled", "Off (I drive)"}, {"traffic", "Traffic"}, {"random", "Random"}, {"span", "Cover all roads"}, {"manual", "To a waypoint"}, {"chase", "Chase"}, {"follow", "Follow"}, {"flee", "Flee"}, {"stop", "Stop"}}
local speedModes = {{"off", "As fast as it can"}, {"set", "Hold this speed"}, {"limit", "Up to this speed"}, {"legal", "Speed limits"}}
local carsModes = {{"auto", "Automatic"}, {"on", "Yes"}, {"off", "No"}}
local drawModes = {{"off", "Nothing"}, {"target", "Target"}, {"speeds", "Speeds"}, {"trajectory", "Planned path"}, {"route", "Route"}}
-- the ranges of the sliders are those of the game's own AI app
local risk = im.FloatPtr(0.3)
local rough = im.FloatPtr(0)
local speed = im.FloatPtr(60)
local filter = im.ArrayChar(128, "")
local nodes, nodesFor
local function pick(label, list, cur, fn)
  local name = tostring(cur or "?")
  for _, m in ipairs(list) do if m[1] == cur then name = m[2] end end
  im.SetNextItemWidth(im.GetContentRegionAvail().x - V.width(label) - 10)
  if im.BeginCombo(label, name) then
    for _, m in ipairs(list) do if im.Selectable1(m[2], m[1] == cur) then fn(m[1]) end end
    im.EndCombo()
  end
end
function M.ai(p)
  V.setSize(V.size)
  local mode, lane, avoid = D.use("v:car/aiMode").v, D.use("v:ai/driveInLaneFlag").v, D.use("v:ai/extAvoidCars").v
  local sm, agg, rs = D.use("v:ai/speedMode").v, D.use("v:ai/extAggression").v, D.use("v:ai/routeSpeed").v
  local target = D.use("v:ai/manualTargetName").v
  if not im.IsAnyItemActive() then
    if type(agg) == "number" then risk[0] = agg end
    local cut = D.use("v:ai/cutOffDrivability").v
    if type(cut) == "number" then rough[0] = cut end
  end
  local w = im.GetContentRegionAvail().x
  local off = mode == "disabled" or mode == nil
  if off then
    if im.Button("Start AI", V.vec(w, V.size * 1.9)) then D.command(string.format("ai.setState({mode=%q})", p.lastMode or "random")) end
  else
    im.PushStyleColor2(im.Col_Button, V.vec4("#a82e2f"))
    if im.Button("Stop AI, give me the car", V.vec(w, V.size * 1.9)) then D.command("ai.setState({mode='disabled'})") end
    im.PopStyleColor()
  end
  pick("Mode", aiModes, mode, function(m) if m ~= "disabled" then p.lastMode = m end D.command(string.format("ai.setState({mode=%q})", m)) end)
  if mode == "span" then
    im.SetNextItemWidth(w - V.width("Least drivability") - 10)
    if V.slider("airough", "Least drivability", rough, 0, 0.9, "%.2f") then D.command(string.format("ai.setCutOffDrivability(%g)", rough[0])) end
  end
  if mode == "manual" or mode == "flee" then
    im.SetNextItemWidth(w - V.width("Waypoint") - 10)
    if im.BeginCombo("Waypoint", tostring(target or "pick one")) then
      im.InputText("Search", filter)
      local lvl = getMissionFilename()
      if nodesFor ~= lvl then
        nodes, nodesFor = {}, lvl
        local mp = map.getMap()
        for k in pairs(mp and mp.nodes or {}) do nodes[#nodes + 1] = k end
        table.sort(nodes)
      end
      local f, shownN = ffi.string(filter):lower(), 0
      for _, n in ipairs(nodes) do
        if f == "" or n:lower():find(f, 1, true) then
          shownN = shownN + 1
          if shownN > 200 then im.TextUnformatted("Type to see more") break end
          if im.Selectable1(n, n == target) then D.command(string.format("ai.setTarget(%q)", n)) end
        end
      end
      im.EndCombo()
    end
  end
  if mode == "chase" or mode == "follow" or mode == "flee" then
    local list = {}
    for id, o in pairs(map.objects or {}) do if id ~= D.vehicle() then list[#list + 1] = {id, (o.name or "Vehicle") .. " " .. id} end end
    if #list == 0 then V.say("There is no other vehicle to " .. mode .. ".", V.ink2, true) else
      pick("Target", list, D.use("v:ai/targetObjectID").v, function(m) D.command("ai.setTargetObjectID(" .. m .. ")") end)
    end
  end
  pick("Speed", speedModes, sm or "off", function(m)
    local u = C.unit("speed")
    if m == "set" or m == "limit" then D.command(string.format("ai.setSpeed(%g)", speed[0] / u[2])) end
    D.command(string.format("ai.setSpeedMode(%q)", m))
  end)
  if sm == "set" or sm == "limit" then
    local u = C.unit("speed")
    if type(rs) == "number" and not im.IsAnyItemActive() then speed[0] = rs * u[2] end
    im.SetNextItemWidth(w - V.width(u[1]) - 10)
    if V.slider("aispeed", u[1] .. "##aispeed", speed, 0, u[1] == "km/h" and 250 or 155, "%.0f", 0, 1000) then D.command(string.format("ai.setSpeed(%g)", speed[0] / u[2])) end
  end
  im.SetNextItemWidth(w - V.width("Aggression") - 10)
  if V.slider("airisk", "Aggression", risk, 0.2, 2, "%.2f") then D.command(string.format("ai.setAggression(%g)", risk[0])) end
  pick("Avoid cars", carsModes, avoid or "auto", function(m) D.command(string.format("ai.setAvoidCars(%q)", m)) end)
  pick("Draw", drawModes, D.use("v:ai/debugMode").v or "off", function(m) D.command(string.format("ai.setVehicleDebugMode({debugMode=%q})", m)) end)
  local b = im.BoolPtr(lane == "on")
  if im.Checkbox("Stay in lane", b) then D.command(string.format("ai.driveInLane(%q)", b[0] and "on" or "off")) end
  im.SameLine()
  b[0] = map.drawNavGraphState == "on"
  if im.Checkbox("Draw road network", b) then map.toggleDrawNavGraph() end
end

-- The general styles are there for every panel, and show whatever values it holds.
M.general = {
  {"graph", "Graph", M.graph}, {"values", "List of numbers", M.values}, {"tiles", "Big numbers", M.tiles}, {"gauge", "Dials", M.gauge},
  {"wheels", "Tile for each wheel or part", M.wheels}, {"table", "Table", M.table}, {"xy", "One value against another", M.xy}
}
-- The special ones draw one thing only, and are offered only on panels made for it. "values": what such a panel holds in a general style.
local Drive = require("ge/debugHudFredjt/drive")
M.special = {
  {"curve", "Torque and power curve", M.curve, values = {"car/rpm", "car/engineOutputTorque", "car/enginePower"}},
  {"timers", "Acceleration and braking times", M.timersPanel, values = function()
    local r = {}
    for _, l in ipairs({timerDefs()}) do for _, q in ipairs(l) do r[#r + 1] = "g:times/" .. C.timeId(q[1]) end end
    return r
  end},
  {"messages", "Game messages", M.messages, values = {"g:game/message", "g:game/messages"}, also = "toasts"},
  {"ai", "AI driver", M.ai, values = {"car/aiMode", "ai/speedMode", "car/aiTargetSpeed", "car/speed", "ai/extAggression", "ai/extAvoidCars", "ai/driveInLaneFlag"}}
}
local held = {
  cluster = {"car/wheelSpeed", "car/rpm", "car/gear", "car/fuelShare", "car/coolantGauge", "car/boost", "car/enginePower", "car/throttle", "car/brake", "car/parkingBrake"},
  map = {"car/heading", "car/altitude", "car/speed", "car/odometer", "g:game/level"},
  damage = {"car/damage", "car/brokenBeams", "car/deformedBeams", "car/coolantLeak", "car/oilLeak", "car/headGasketBlown", "car/pistonRingsDamaged", "car/rodBearingsDamaged", "corner/*/deflated", "corner/*/broken"},
  controls = {"electrics/ignitionLevel", "electrics/engineRunning", "car/gear", "car/parkingBrake", "car/lockup"},
  toasts = {"g:game/message", "g:game/messages"},
  tasks = {"g:game/task", "g:game/tasksDone", "g:game/tasks"},
  keys = {"g:game/keyHints"}
}
for i, k in ipairs(Drive.kinds) do k.values = held[k[1]] k.also = k[1] == "toasts" and "messages" or nil table.insert(M.special, i, k) end
M.kinds, M.draw, M.kindName, M.hasItems = {}, {}, {}, {}
local specialOf = {}
for _, k in ipairs(M.special) do M.kinds[#M.kinds + 1] = k specialOf[k[1]] = k end
for i, k in ipairs(M.general) do table.insert(M.kinds, #Drive.kinds + i, k) M.hasItems[k[1]] = true end
for _, k in ipairs(M.kinds) do M.draw[k[1]] = k[3] M.kindName[k[1]] = k[2] end
-- what a panel was made for, if that is something special
function M.home(p) return specialOf[p.kind] and p.kind or specialOf[p.home] and p.home or nil end
function M.stylesOf(p)
  local r = {}
  local home = M.home(p)
  if home then
    r[1] = specialOf[home]
    r[2] = specialOf[specialOf[home].also]
  end
  for _, k in ipairs(M.general) do r[#r + 1] = k end
  return r
end
function M.become(p, kind)
  p.home = M.home(p)
  if M.hasItems[kind] and p.home and #(p.items or {}) == 0 then
    local v = specialOf[p.home].values
    p.items = {}
    for _, id in ipairs(type(v) == "function" and v() or v) do p.items[#p.items + 1] = {id = id:find("^g:") and id or "v:" .. id} end
  end
  -- how many columns suit it differs from style to style, so each remembers its own
  p.columnsIn = p.columnsIn or {}
  p.columnsIn[p.kind] = p.columns or 0
  local n = p.columnsIn[kind]
  p.columns = n and n > 0 and n or nil
  p.kind = kind
  M.touch(p)
end
return M
