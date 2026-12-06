local _, ns = ...
local ceil = math.ceil
local floor = math.floor
local max = math.max
local min = math.min
local sqrt = math.sqrt
local format = string.format
local CHART_PAD = 4
local LINE_W = 2
local SUB_PX = 8
local SUB_MAX = 6
local DASH, DASH_GAP = 8, 6
local AVG_A = 0.7
local LABEL_MIN = 150
local LUST_SEC = 40
local LUST_LABEL = 60
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local SKULL_SIZE = 12
local LEG_H = 18
local LEG_SW = 12
local OFF_A = 0.25
local TOKEN = {
    { dps = "sem.stat.dps", hps = "sem.stat.hps", good = "sem.pick", busy = "sem.lane.takenMiss", crit = "sem.lane.taken" },
    { dps = "sem.lane.threat", hps = "sem.lane.healed", good = "sem.lane.auras", busy = "sem.phaseDimText",
      crit = "sem.lane.boss" },
}
local xs = {}
local tg = {}
local C = {}
ns.RotationChart = C
C.LEG_H = LEG_H
function C.SeriesToken(s)
    return TOKEN[s.who][s.kind]
end
function C.Token(who)
    return (TOKEN[who] or TOKEN[1]).dps
end
local function T(key)
    return ns.T(key)
end
local function Nice(v)
    if v <= 0 then return 1 end
    local p = 10 ^ floor(math.log10(v))
    local f = v / p
    if f <= 1 then return p end
    if f <= 2 then return 2 * p end
    if f <= 5 then return 5 * p end
    return 10 * p
end
C.Nice = Nice
local function Line(d, ax, ay, bx, by, token)
    local dx, dy = bx - ax, by - ay
    local len = sqrt(dx * dx + dy * dy)
    if len < 0.5 then return end
    local ex, ey = dx / len * LINE_W * 0.5, dy / len * LINE_W * 0.5
    ax, ay, bx, by = ax - ex, ay - ey, bx + ex, by + ey
    dx, dy = bx - ax, by - ay
    len = sqrt(dx * dx + dy * dy)
    local nx, ny = -dy / len * LINE_W * 6, dx / len * LINE_W * 6
    local t = d.Tex("line")
    local chart = d.chart
    local hw, hh = chart:GetWidth() / 2, chart:GetHeight() / 2
    if ns.ReplayDraw.Affine(t, chart, hw, hh, ax - nx / 2 - hw, ay - ny / 2 - (d.plot.top - CHART_PAD) - hh, dx, dy, nx, ny) then
        ns.Kit.Tint(t, token)
    end
end
local function Tangents(list, n)
    for k = 1, n do
        local a = k > 1 and list[k] - list[k - 1] or nil
        local b = k < n and list[k + 1] - list[k] or nil
        if a and b then
            tg[k] = a * b <= 0 and 0 or (a + b) / 2
        else
            tg[k] = a or b or 0
        end
    end
    for k = 1, n - 1 do
        local dv = list[k + 1] - list[k]
        if dv == 0 then
            tg[k], tg[k + 1] = 0, 0
        else
            local a, b = tg[k] / dv, tg[k + 1] / dv
            local s = a * a + b * b
            if s > 9 then
                local f = 3 / sqrt(s)
                tg[k], tg[k + 1] = f * a * dv, f * b * dv
            end
        end
    end
end
local function Curve(d, s, base, high, token)
    local list = s.list
    local n = #list
    if n < 2 then return end
    local span = d.plot.h
    for k = 1, n do xs[k] = d.XOf(s.t0 + (k - 0.5) * s.step) end
    Tangents(list, n)
    local px, py = xs[1], base - span * list[1] / high
    for k = 1, n - 1 do
        local v0, v1 = list[k], list[k + 1]
        local dx = xs[k + 1] - xs[k]
        local sub = max(1, min(SUB_MAX, floor(dx / SUB_PX)))
        for j = 1, sub do
            local t = j / sub
            local v = v1
            if j < sub then
                local t2, t3 = t * t, t * t * t
                v = (2 * t3 - 3 * t2 + 1) * v0 + (t3 - 2 * t2 + t) * tg[k] + (3 * t2 - 2 * t3) * v1 + (t3 - t2) * tg[k + 1]
                v = max(0, min(high, v))
            end
            local x, y = xs[k] + dx * t, base - span * v / high
            Line(d, px, py, x, y, token)
            px, py = x, y
        end
    end
end
local function Legend(d, x, y)
    local names = d.names
    if names then
        for who = 1, 2 do
            local fs = d.Put("GameFontHighlightSmall", x, y + 3, 200, names[who], TOKEN[who].dps)
            x = x + ceil(fs:GetStringWidth() or 60) + 12
        end
        x = x + 6
    end
    for i = 1, #(d.kinds or {}) do
        local k = d.kinds[i]
        local x0 = x
        for who = 1, names and 2 or 1 do
            d.Rect(x, y + 8, LEG_SW, 3, TOKEN[who][k.kind], not k.on and OFF_A or nil)
            x = x + LEG_SW + 2
        end
        local fs = d.Put("GameFontHighlightSmall", x + 2, y + 3, 200, T("rot." .. k.kind), k.on and "text.secondary" or "text.muted")
        x = x + 2 + ceil(fs:GetStringWidth() or 60) + 4
        local kind = k.kind
        d.Spot(x0 - 2, y, x - x0 + 4, LEG_H, { series = kind, tip = function() return d.LegendTip(kind) end })
        x = x + 12
    end
    return x
end
local function Main(d)
    local kind = d.model.heal_role and "hps" or "dps"
    local alt
    for i = 1, #d.series do
        local s = d.series[i]
        if s.who == 1 and not s.pct then
            if s.kind == kind then return s end
            alt = alt or s
        end
    end
    return alt
end
local function Marks(d, s, top, base, high, left, ly)
    local plot, list = d.plot, s.list
    local n = #list
    local sum, peak, at = 0, 0, 1
    for k = 1, n do
        sum = sum + list[k]
        if list[k] > peak then peak, at = list[k], k end
    end
    if n < 2 or peak <= 0 then return end
    local token = TOKEN[1][s.kind]
    local avg = sum / n
    local ay = floor(base - (base - top) * avg / high)
    local x = plot.x0
    while x < plot.x1 do
        d.Rect(x, ay, min(DASH, plot.x1 - x), 1, token, AVG_A)
        x = x + DASH + DASH_GAP
    end
    if plot.x1 - left < LABEL_MIN then return end
    local t = s.t0 + (at - 0.5) * s.step
    local clock = t < 0 and "-" .. ns.Clock(-t) or ns.Clock(t)
    local fs = d.Put("GameFontHighlightSmall", left, ly + 3, plot.x1 - left, format(T("roth.chart.sum"),
        ns.Short(avg), ns.Short(peak), clock), "text.secondary", true)
    if (fs:GetStringWidth() or 0) > plot.x1 - left then fs:SetText("") end
end
local function Events(d, top, base)
    local w0, w1 = d.win.t0, d.win.t0 + d.win.len
    for i = 1, #d.lust do
        local t = d.lust[i]
        local ta, tb = max(w0, t), min(w1, t + LUST_SEC)
        if tb > ta then
            local a, b = d.XOf(ta), d.XOf(tb)
            if t >= w0 then d.Rect(a, top, 1, base - top, "sem.phase") end
            if b - a > 2 then d.Rect(a + 1, top, b - a - 1, base - top, "sem.phaseDim") end
            if b - a >= LUST_LABEL then
                d.Put("GameFontHighlightSmall", a + 4, base - d.ROWH - 1, b - a - 6, T("rot.lust"), "sem.phaseText")
            end
        end
    end
    for i = 1, #d.deaths do
        local t = d.deaths[i]
        if t >= w0 and t <= w1 then
            local x = d.XOf(t)
            d.Rect(x, top + SKULL_SIZE, 2, base - top - SKULL_SIZE, "sem.death")
            local skull = d.Tex("fill")
            skull:SetTexture(SKULL)
            skull:SetTexCoord(0, 1, 0, 1)
            skull:ClearAllPoints()
            skull:SetPoint("TOPLEFT", d.content, "TOPLEFT", x + 1 - SKULL_SIZE / 2, -top)
            skull:SetWidth(SKULL_SIZE)
            skull:SetHeight(SKULL_SIZE)
        end
    end
end
function C.Plot(d, top, h)
    local plot = d.plot
    local ly = top
    top, h = top + LEG_H, h - LEG_H
    local base = top + h
    plot.top, plot.h, plot.base = top, h, base
    local chart = d.chart
    chart:ClearAllPoints()
    chart:SetPoint("TOPLEFT", d.content, "TOPLEFT", 0, -(top - CHART_PAD))
    chart:SetWidth(d.w)
    chart:SetHeight(h + CHART_PAD + 1)
    local peak = max(1, d.peak or 0)
    for i = 1, #d.series do
        local list = d.series[i].list
        if not d.series[i].pct then
            for k = 1, #list do peak = max(peak, list[k]) end
        end
    end
    local stepV = Nice(peak / 3)
    local high = ceil(peak / stepV) * stepV
    plot.high = high
    for v = stepV, high, stepV do
        local yy = base - h * v / high
        d.Rect(plot.x0, yy, plot.x1 - plot.x0, 1, "surface.grid")
        d.Put("GameFontHighlightSmall", plot.x1 - 64, yy + 1, 60, ns.Short(v), "text.muted", true)
    end
    for i = 1, #(d.ticks or {}) do d.Rect(d.XOf(d.ticks[i]), top, 1, h, "surface.line") end
    d.Rect(plot.x0, base, plot.x1 - plot.x0, 1, "surface.edge")
    Events(d, top, base)
    local main = Main(d)
    for i = #d.series, 1, -1 do
        local s = d.series[i]
        Curve(d, s, base, s.pct and 100 or high, TOKEN[s.who][s.kind])
    end
    local left = Legend(d, plot.x0, ly)
    if main then Marks(d, main, top, base, high, left, ly) end
    d.Spot(plot.x0, top, plot.x1 - plot.x0, h, { chart = true })
    if d.note then
        d.Put("GameFontHighlightSmall", plot.x0, top + h / 2 - d.ROWH / 2, plot.x1 - plot.x0, d.note,
            "text.secondary", nil, "CENTER")
    end
end
function C.At(s, t)
    local list = s.list
    local n = #list
    if n == 0 then return 0 end
    local u = (t - s.t0) / s.step + 0.5
    if u <= 1 then return list[1] end
    if u >= n then return list[n] end
    Tangents(list, n)
    local k = floor(u)
    local x = u - k
    local x2, x3 = x * x, x * x * x
    local v = (2 * x3 - 3 * x2 + 1) * list[k] + (x3 - 2 * x2 + x) * tg[k] + (3 * x2 - 2 * x3) * list[k + 1] + (x3 - x2) * tg[k + 1]
    return max(0, v)
end
