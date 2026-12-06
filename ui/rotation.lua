local ADDON, ns = ...
local format = string.format
local floor = math.floor
local ceil = math.ceil
local max = math.max
local min = math.min
local abs = math.abs
local Kit = ns.Kit
local LEVEL = 40
local PAD = 8
local IN = 10
local GAP = 10
local NAMEW = 122
local AMTW = 84
local CNTW = 34
local TRACK_IN = 10
local BAR_H = 4
local CHART_H = 160
local LANEH = 20
local ICON = 16
local CAST = 14
local CAST_GAP = 4
local ROWH = 16
local TAB_ROWS = 20
local HALF_ROWS = 8
local TAKEN_ROWS = 10
local HOVER_PX = 7
local DOTS = 10
local LINES = { "dps", "hps", "good", "busy", "crit" }
local LINE_ON = { dps = true, hps = true }
local DOT = 8
local TAG_H = 16
local TAG_PAD = 5
local TAG_GAP = 8
local CAST_TARGETS = 8
local STRIPE = 3
local ZOOMS = { "all", "180", "60" }
local MODES = { "one", "name", "id" }
local MODE_DEF = "name"
local TICK_W, TICK_GAP, TICK_PX = 2, 3, 3
local SPAN_MIN = 0.5
local TARGET_W = 64
local MISS_A = 0.45
local OWN_GAPS = 5
local SIDE = { "sem.stat.dps", "progress.fill" }
local ZOOM_DEF = "180"
local PAN = 0.25
local ZOOM_STEP = 0.75
local MIN_LEN = 10
local SPAN_A = 0.35
local PROC_TOKEN = "progress.fill"
local ART = "Interface\\AddOns\\" .. ADDON .. "\\art\\replay\\"
local LINE_TEX = ART .. "line"
local DOT_TEX = ART .. "disc128"
local MELEE_ICON = "Interface\\Icons\\INV_Sword_04"
local PET_ICON = "Interface\\Icons\\Ability_Hunter_BeastCall"
local NO_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local TABS = { "casts", "healdone", "healin", "taken" }
local RV = {}
ns.RotationView = RV
local host, page, content, ink, note, head, tabs, zoom, targets, hl
local anchor
local dots, tags = {}, {}
local series = {}
local peaks = setmetatable({}, { __mode = "k" })
local fight
local who
local data
local sum
local model
local want = 0
local other
local otherData
local otherModel
local otherLoading = false
local tab = "casts"
local drag
local block = { top = 0, bottom = -1 }
local pool = { small = {}, head = {}, tex = {}, line = {}, fill = {}, icon = {}, card = {}, mark = {} }
local used = { small = 0, head = 0, tex = 0, line = 0, fill = 0, icon = 0, card = 0, mark = 0 }
local spots = {}
local plot = { x0 = 0, x1 = 1, top = 0, h = 1 }
local win = { tx0 = 0, tx1 = 1, x0 = 0, x1 = 1, t0 = 0, len = 1, lo = 0, total = 1 }
local hoverKey
local tipKey
local cursor
local chart
local function T(key)
    return ns.T(key)
end
local Short = ns.Short
local function Clock(sec)
    return ns.Clock(max(0, sec))
end
local function SClock(sec)
    if sec < -0.5 then return "-" .. ns.Clock(-sec) end
    return ns.Clock(max(0, sec))
end
local function UI()
    return ns.GetDB().settings.ui
end
local function Take(kind, make)
    local n = used[kind] + 1
    used[kind] = n
    local o = pool[kind][n]
    if not o then
        o = make()
        pool[kind][n] = o
    end
    o:Show()
    return o
end
local function Release()
    for kind, list in pairs(pool) do
        for i = 1, #list do list[i]:Hide() end
        used[kind] = 0
    end
    for i = #spots, 1, -1 do spots[i] = nil end
    if ns.RotationTables then ns.RotationTables.HideAll() end
    if tabs then tabs:Hide() end
    if zoom then zoom:Hide() end
    if targets then targets:Hide() end
    if hl then hl:Hide() end
    for i = 1, #dots do dots[i]:Hide() end
    for i = 1, #tags do
        tags[i].bg:Hide()
        tags[i].fs:Hide()
    end
end
local function Put(font, x, y, w, text, token, right, justify)
    local fs = Take(font == "GameFontNormal" and "head" or "small", function()
        local s = Kit.Str(ink, font)
        s:SetWordWrap(false)
        return s
    end)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
    fs:SetWidth(max(1, w))
    fs:SetHeight(ROWH)
    fs:SetJustifyH(justify or (right and "RIGHT" or "LEFT"))
    fs:SetText(text)
    Kit.Text(fs, token or "text.bright")
    return fs
end
local function Tex(kind)
    return Take(kind, function()
        local layer = kind == "card" and "BACKGROUND" or (kind == "tex" and "BORDER" or "ARTWORK")
        if kind == "icon" then layer = "OVERLAY" end
        local t = ink:CreateTexture(nil, layer)
        if kind == "line" then t:SetTexture(LINE_TEX) end
        return t
    end)
end
local function Rect(x, y, w, h, token, a, kind)
    local t = Tex(kind or "tex")
    t:SetTexture(nil)
    t:SetTexCoord(0, 1, 0, 1)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
    t:SetWidth(max(1, w))
    t:SetHeight(max(1, h))
    Kit.Paint(t, token, a)
    return t
end
local function Icon(x, y, size, path)
    local t = Tex("icon")
    t:SetTexture(path or NO_ICON)
    t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
    t:SetWidth(size)
    t:SetHeight(size)
    return t
end
local function Card(y, w, h)
    local x, cw = PAD, w - PAD * 2
    h = max(3, h)
    local function Piece(px, py, pw, ph, token)
        local t = Tex("card")
        t:SetTexture(nil)
        Kit.Paint(t, token)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", content, "TOPLEFT", px, -py)
        t:SetWidth(max(1, pw))
        t:SetHeight(max(1, ph))
    end
    Piece(x + STRIPE, y + 1, cw - STRIPE - 1, h - 2, "badge.bg")
    Piece(x, y, STRIPE, h, "badge.detail")
    Piece(x + STRIPE, y, cw - STRIPE, 1, "badge.edge")
    Piece(x + STRIPE, y + h - 1, cw - STRIPE, 1, "badge.edge")
    Piece(x + cw - 1, y + 1, 1, h - 2, "badge.edge")
end
local function LaneIcon(lane)
    if lane.pet then return PET_ICON end
    if lane.key == ns.Totals.MELEE_KEY then return MELEE_ICON end
    if lane.item and GetItemIcon then return GetItemIcon(lane.item) or NO_ICON end
    return lane.id and ns.SpellIcon(lane.id) or NO_ICON
end
local function Spot(x, y, w, h, hit)
    hit.x0, hit.x1, hit.y0, hit.y1 = x, x + w, y, y + h
    spots[#spots + 1] = hit
end
local function Width()
    return max(480, floor((page.view:GetWidth() or 600) - 8))
end
local function LX(t)
    return win.x0 + (win.x1 - win.x0) * (t - win.t0) / win.len
end
local function TimeAt(x)
    return win.t0 + (x - win.x0) / max(1, win.x1 - win.x0) * win.len
end
local function Zoom()
    local z = UI().rotZoom
    if z == "all" or z == "180" or z == "60" then return z end
    return ZOOM_DEF
end
local function Fit()
    local dur = model and model.dur or 1
    win.lo = -max(model and model.pre or 0, otherModel and otherModel.pre or 0)
    win.total = dur - win.lo
    local z = Zoom()
    local len = win.custom or (z == "all" and win.total or tonumber(z))
    win.len = max(1, min(win.total, len))
    win.t0 = max(win.lo, min(win.t0, dur - win.len))
end
local function HeadTools()
    return { Put = Put, Rect = Rect, Icon = Icon, Card = Card, Spot = Spot, Clock = Clock, PAD = PAD, IN = IN, GAP = GAP,
             ROWH = ROWH, ICON = ICON, model = model, sum = sum, fight = fight, data = data }
end
local function Side(x, y, w, h)
    local H = ns.RotationHead
    if H and H.Side then
        H.Side(HeadTools(), x, y, w, h)
        return
    end
    local name = Put("GameFontNormal", x, y, w, model.who)
    Kit.ClassText(name, model.class)
end
local function DrawHead(y, w)
    local H = ns.RotationHead
    if not (H and H.Draw) then return y end
    return H.Draw(HeadTools(), y, w)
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
local function Ticks()
    local step = Nice(win.len / max(2, floor((win.x1 - win.x0) / 80)))
    local out = {}
    local t = ceil(win.t0 / step) * step
    while t <= win.t0 + win.len + 0.01 do
        out[#out + 1] = t
        t = t + step
    end
    return out
end
local function PeakOf(d, m, w)
    local c = peaks[d]
    if not (c and c.w == w and c.lo == win.lo) then
        c = { w = w, lo = win.lo, dps = ns.Rotation.Peak(d.dmgSec, win.lo, m.dur, w),
              hps = ns.Rotation.Peak(d.healSec, win.lo, m.dur, w) }
        peaks[d] = c
    end
    return c.dps, c.hps
end
local function LineOn(kind)
    local v = (UI().rotLines or {})[kind]
    if v == nil then return LINE_ON[kind] == true end
    return v == true
end
local function CritSec(m, d)
    if m.heal_role and next(d.hHitSec or {}) then return d.hCritSec, d.hHitSec end
    if next(d.hitSec or {}) then return d.critSec, d.hitSec end
    return d.hCritSec, d.hHitSec
end
local function Series()
    local out, peak, has = {}, 0, {}
    local w = ns.Rotation.Smooth(win.total)
    local R = ns.Rotation
    local function Put1(who2, m, kind, list, from, step, pct)
        has[kind] = true
        if LineOn(kind) then
            out[#out + 1] = { who = who2, kind = kind, name = m.who, list = list, t0 = from, step = step, pct = pct }
        end
    end
    local function Add(m, who2, d)
        if not (m and m.raw and d) then return end
        local pd, ph = PeakOf(d, m, w)
        if pd > 0 or ph <= 0 then
            local list, from, step = R.Window(d.dmgSec, win.t0, win.len, m.dur, w)
            Put1(who2, m, "dps", list, from, step)
            peak = max(peak, pd)
        end
        if ph > 0 then
            local list, from, step = R.Window(d.healSec, win.t0, win.len, m.dur, w)
            Put1(who2, m, "hps", list, from, step)
            peak = max(peak, ph)
        end
        if pd > 0 and d.goodSec then
            local list, from, step = R.Window(d.goodSec, win.t0, win.len, m.dur, w)
            Put1(who2, m, "good", list, from, step)
        end
        if m.busySec then
            local list, from, step = R.Window(m.busySec, win.t0, win.len, m.dur, w)
            for k = 1, #list do list[k] = list[k] * 100 end
            Put1(who2, m, "busy", list, from, step, true)
        end
        local crits, hits = CritSec(m, d)
        if hits and next(hits) then
            local list, from, step = R.Ratio(crits, hits, win.t0, win.len, m.dur, w)
            Put1(who2, m, "crit", list, from, step, true)
        end
    end
    Add(model, 1, data)
    Add(otherModel, 2, otherData)
    local kinds = {}
    for i = 1, #LINES do
        if has[LINES[i]] then kinds[#kinds + 1] = { kind = LINES[i], on = LineOn(LINES[i]) } end
    end
    series = out
    return out, peak, kinds
end
local function LegendTip(kind)
    local w = ns.Rotation.Smooth(win.total)
    local key = kind
    if kind == "crit" and model and model.heal_role then key = "hcrit" end
    return {
        { kind = "head", left = T("rot." .. kind) },
        { kind = "text", left = format(T("rot.line." .. key), w) },
        { kind = "foot", key = "lmb", left = T(LineOn(kind) and "rot.line.on" or "rot.line.off") },
    }
end
local function DrawPlot(top, w, ticks)
    local C = ns.RotationChart
    local lh = C and C.LEG_H or 0
    Rect(win.tx0, top + lh, win.tx1 - win.tx0, CHART_H - lh, "surface.panel")
    if not (C and C.Plot) then return end
    local m = model
    local deaths = {}
    for i = 1, #(data and data.deaths or {}) do deaths[i] = data.deaths[i] - fight.from end
    local note = not m.raw and T(data == nil and fight and ns.Store.Bare(fight) and "rot.raw.none" or "rot.loading") or nil
    local list, peak, kinds = Series()
    local names = otherModel and otherModel.raw and { m.who, otherModel.who } or nil
    C.Plot({ Put = Put, Rect = Rect, Tex = Tex, Spot = Spot, XOf = LX, w = w, ticks = ticks, ROWH = ROWH,
             content = content, chart = chart, plot = plot, model = m, series = list, peak = peak, win = win, lust = m.lust,
             deaths = deaths, note = note, kinds = kinds, names = names, LegendTip = LegendTip }, top, CHART_H)
end
local function Pct(n, of)
    if of <= 0 then return "—" end
    return format("%d%%", floor(n * 100 / of + 0.5))
end
local function Row(out, left, right, mid, tone)
    out[#out + 1] = { kind = "row", left = left, right = right, mid = mid, tone = tone }
end
local function LaneName(l, owner)
    local name = l.title or l.label
    return owner and format("%s (%s)", name, owner) or name
end
local function LaneTip(l, owner)
    local m = owner and otherModel or model
    local dur = max(1, m.dur)
    local out = { { kind = "head", left = LaneName(l, owner), right = l.n > 0 and format("x%d", l.n) or nil } }
    if l.own then
        Row(out, T("rot.t.up"), Clock(l.up or 0), Pct(l.up or 0, dur))
        Row(out, T(l.pull and "rot.own.pull" or "rot.own.nopull"), nil, nil, not l.pull and "bad" or nil)
        local miss = l.miss or {}
        for i = 1, min(#miss, OWN_GAPS) do
            local g = miss[i]
            local till = g[2] >= dur - 0.5 and T("rot.own.end") or SClock(g[2])
            Row(out, T("rot.own.gap"), Clock(g[2] - g[1]), format(T("rot.own.span"), SClock(g[1]), till), "bad")
        end
        if #miss > OWN_GAPS then
            out[#out + 1] = { kind = "sub", left = format(T("rot.own.more"), #miss - OWN_GAPS), tone = "dim" }
        end
        return out
    end
    if l.proc then
        Row(out, T("rot.t.up"), Clock(l.up or 0), Pct(l.up or 0, dur))
        if l.n > 0 then Row(out, T("rot.t.avg"), Clock((l.up or 0) / l.n)) end
        if l.src then Row(out, T("rot.t.src"), l.src) end
        return out
    end
    if l.target then Row(out, T("rot.t.main"), l.target) end
    if l.a > 0 then
        Row(out, T(m.heal_role and "rot.t.heal" or "rot.t.dmg"), Short(l.a), Pct(l.share, 1))
        Row(out, T("rot.t.rate"), Short(l.a / dur))
        if l.n > 0 then Row(out, T("rot.t.each"), Short(l.a / l.n)) end
    end
    local d = l.d
    if d and d.dn > 0 then
        Row(out, T("rot.t.direct"), Short(d.da), format(T("rot.t.hitfmt"), d.dn, Short(d.da / d.dn), Pct(d.dc, d.dn)))
    end
    if d and d.tn > 0 then
        Row(out, T("rot.t.ticks"), Short(d.ta), format(T("rot.t.hitfmt"), d.tn, Short(d.ta / d.tn), Pct(d.tc, d.tn)))
    end
    if d and d.miss > 0 then Row(out, T("rot.t.miss"), tostring(d.miss), nil, "bad") end
    if not d and l.ab and l.ab.n > 0 then
        Row(out, T("rot.t.hits"), tostring(l.ab.n), format(T("rot.t.crit"), Pct(l.ab.c or 0, l.ab.n)))
    end
    if (l.up or 0) > 0 then Row(out, T("rot.t.span"), Clock(l.up), Pct(l.up, dur)) end
    if l.pet then out[#out + 1] = { kind = "sub", left = T("rot.s.pet"), tone = "dim" } end
    return out
end
local function CastTip(l, k, owner)
    local t = l.casts[k]
    local out = { { kind = "head", left = LaneName(l, owner), right = SClock(t) } }
    for i = 1, #(l.spans or {}) do
        local s = l.spans[i]
        if t >= s[1] - 0.5 and t < s[2] and s[2] - s[1] >= SPAN_MIN then
            Row(out, T(l.proc and "rot.t.up" or "rot.t.long"), Clock(s[2] - s[1]))
            break
        end
    end
    local m = owner and otherModel or model
    local it = l.items and l.items[k]
    local why = it and it.cut and ns.TimelineGcd and ns.TimelineGcd.CutWhy(it)
    if not why and it and m and m.cutItem and m.cutItem[it] then why = T("tl.cast.cut.stop") end
    if why then out[#out + 1] = { kind = "sub", left = why, tone = "bad" } end
    if it and it.chan and m and ns.Rotation.ChanDone then
        local done, need = ns.Rotation.ChanDone(m, it)
        Row(out, T("rot.t.chan"), need and format(T("rot.t.of"), done, need) or tostring(done), nil,
            need and done < need and "bad" or nil)
    end
    local res = it and it.res
    local TC = ns.TimelineCast
    if not (res and TC and TC.Target and #res.list > 0) then
        if it and not l.proc then out[#out + 1] = { kind = "sub", left = T("rot.t.none"), tone = "dim" } end
        return out
    end
    local sum = 0
    for i = 1, #res.list do
        local tg = res.list[i]
        sum = sum + (tg.dmg > 0 and tg.dmg or max(0, tg.heal - tg.over))
        if i <= CAST_TARGETS then
            local right, mid, extra, tone = TC.Target(tg)
            Row(out, tg.name or "?", right or "—", mid, tone)
            if extra then out[#out + 1] = { kind = "sub", left = extra, tone = "dim" } end
        end
    end
    if #res.list > CAST_TARGETS then
        out[#out + 1] = { kind = "sub", left = format(T("tl.cast.more"), #res.list - CAST_TARGETS), tone = "dim" }
    end
    if #res.list > 1 and sum > 0 then Row(out, T("rot.t.total"), Short(sum), format(T("rot.t.targets"), #res.list)) end
    return out
end
local function TickTip(l, k, owner)
    local tk = l.ticks[k]
    local out = { { kind = "head", left = LaneName(l, owner), right = SClock(tk.t) } }
    Row(out, tk.d or "?", Short(tk.a), tk.c and T("tl.cast.t.crit") or nil)
    return out
end
local function Ruler(y, ticks)
    for i = 1, #ticks do
        local t = ticks[i]
        Put("GameFontHighlightSmall", LX(t) - 30, y, 60, SClock(t), t == 0 and win.lo < 0 and "text.title" or "text.muted",
            nil, "CENTER")
    end
    Spot(win.tx0, y, win.tx1 - win.tx0, ROWH + BAR_H + 3, { ruler = true })
end
local function Bar(y)
    if win.len >= win.total then return end
    local span = win.x1 - win.x0
    Rect(win.x0, y, span, BAR_H, "progress.track")
    local a = win.x0 + span * (win.t0 - win.lo) / win.total
    Rect(a, y, max(6, span * win.len / win.total), BAR_H, "progress.fill")
    Spot(win.x0, y - 2, span, BAR_H + 4, { bar = true })
end
local function Stub(l)
    return { key = l.key, label = l.label, id = l.id, item = l.item, pet = l.pet, proc = l.proc, casts = {}, items = {},
             spans = {}, n = 0, a = 0, share = 0, up = 0 }
end
local function LaneRows(mine, theirs)
    local out, b = {}, otherModel
    local function Subs(l, zebra, who, owner, class)
        for k = 1, #(l.subs or {}) do
            out[#out + 1] = { l = l.subs[k], zebra = zebra, sub = true, who = who, owner = owner, class = class }
        end
    end
    if not (b and theirs) then
        for i = 1, #mine do
            out[#out + 1] = { l = mine[i], zebra = i % 2 == 0 }
            Subs(mine[i], i % 2 == 0)
        end
        return out
    end
    local byKey, seen, n = {}, {}, 0
    for i = 1, #theirs do byKey[theirs[i].key] = theirs[i] end
    local function Pair(la, lb)
        n = n + 1
        out[#out + 1] = { l = la, who = 1, zebra = n % 2 == 0 }
        out[#out + 1] = { l = lb, who = 2, zebra = n % 2 == 0, owner = b.who, class = b.class }
        Subs(la, n % 2 == 0, 1)
        Subs(lb, n % 2 == 0, 2, b.who, b.class)
    end
    for i = 1, #mine do
        seen[mine[i].key] = true
        Pair(mine[i], byKey[mine[i].key] or Stub(mine[i]))
    end
    for i = 1, #theirs do
        if not seen[theirs[i].key] then Pair(Stub(theirs[i]), theirs[i]) end
    end
    return out
end
local function RowToken(r)
    if r.l.proc then return PROC_TOKEN end
    local C = ns.RotationChart
    local who2 = r.who or 1
    return (C and C.Token and C.Token(who2)) or SIDE[who2]
end
local function Bad(m, it)
    if not it then return false end
    if it.cut or (m and m.cutItem and m.cutItem[it]) then return true end
    local res = it.res
    for i = 1, #(res and res.list or {}) do
        local tg = res.list[i]
        if (not it.dst or tg.name == it.dst) and tg.dmg == 0 and tg.heal == 0 and tg.miss then return true end
    end
    return false
end
local function Ring(x, y)
    Rect(x - 1, y - 1, CAST + 2, 1, "sem.death", 1, "mark")
    Rect(x - 1, y + CAST, CAST + 2, 1, "sem.death", 1, "mark")
    Rect(x - 1, y, 1, CAST, "sem.death", 1, "mark")
    Rect(x + CAST, y, 1, CAST, "sem.death", 1, "mark")
end
local function DrawRow(r, y, x0, right)
    local l = r.l
    local nameX = x0 + ICON + 4
    local amtX = nameX + NAMEW
    local cntX = amtX + AMTW + 6
    if r.zebra then Rect(x0, y, right - x0, LANEH, "surface.zebra") end
    local token = RowToken(r)
    if r.who then Rect(x0 - 5, y + 2, 2, LANEH - 4, token) end
    if r.sub then
        local cx = x0 + floor(ICON / 2)
        Rect(cx, y, 1, floor(LANEH / 2), "surface.line")
        Rect(cx, y + floor(LANEH / 2), nameX - cx - 3, 1, "surface.line")
        Put("GameFontHighlightSmall", nameX, y + 2, NAMEW - 4, l.label, "text.secondary")
    elseif r.owner then
        local fs = Put("GameFontHighlightSmall", nameX + 8, y + 2, NAMEW - 12, r.owner)
        Kit.ClassText(fs, r.class)
    else
        Icon(x0, y + 2, ICON, LaneIcon(l))
        local nameW = NAMEW - 4
        if l.target then
            local fs = Put("GameFontHighlightSmall", nameX + nameW - TARGET_W, y + 2, TARGET_W,
                l.targetBoss and T("rot.sub.boss") or l.target, "text.muted", true)
            nameW = nameW - min(TARGET_W, ceil(fs:GetStringWidth() or TARGET_W)) - 6
        end
        Put("GameFontHighlightSmall", nameX, y + 2, nameW, l.label)
    end
    local amount
    if l.proc then
        amount = l.up and l.up > 0 and Pct(l.share, 1) or "—"
    else
        amount = l.a > 0 and format("%s  %d%%", Short(l.a), floor(l.share * 100 + 0.5)) or "—"
    end
    local lit = (l.proc and (l.up or 0) > 0) or l.a > 0
    local amtTok = lit and "text.bright" or "text.muted"
    if l.own and #(l.miss or {}) > 0 then amtTok = "sem.death" end
    Put("GameFontHighlightSmall", amtX, y + 2, AMTW, amount, amtTok, true)
    Put("GameFontHighlightSmall", cntX, y + 2, CNTW, l.n > 0 and format("x%d", l.n) or "—", "text.secondary")
    Rect(win.tx0, y + 3, win.tx1 - win.tx0, LANEH - 6, "surface.panel")
    local t0, t1 = win.t0, win.t0 + win.len
    for k = 1, #(l.spans or {}) do
        local a, b = max(t0, l.spans[k][1]), min(t1, l.spans[k][2])
        if b > a then Rect(LX(a), y + 4, max(2, LX(b) - LX(a)), LANEH - 8, token, SPAN_A) end
    end
    for k = 1, #(l.miss or {}) do
        local a, b = max(t0, l.miss[k][1]), min(t1, l.miss[k][2])
        if b > a then Rect(LX(a), y + 4, max(2, LX(b) - LX(a)), LANEH - 8, "sem.death", MISS_A) end
    end
    local tickLast = -100
    for k = 1, #(l.ticks or {}) do
        local tk = l.ticks[k]
        if tk.t >= t0 and tk.t <= t1 then
            local x = LX(tk.t) - floor(TICK_W / 2)
            if x - tickLast >= TICK_GAP then
                Rect(x, y + 4, TICK_W, LANEH - 8, tk.c and "sem.pick" or "text.bright", tk.c and 1 or 0.75, "mark")
                tickLast = x
            end
        end
    end
    local m = r.owner and otherModel or model
    local icon, last, lastBad = LaneIcon(l), -100, true
    local iy = y + (LANEH - CAST) / 2
    for k = 1, #l.casts do
        local t = l.casts[k]
        if t >= t0 - 0.5 and t <= t1 then
            local x = max(win.tx0, LX(t) - CAST / 2)
            local bad = Bad(m, l.items[k])
            if x - last >= CAST_GAP then
                Icon(x, iy, CAST, icon)
                if bad then Ring(x, iy) end
                last, lastBad = x, bad
            elseif bad and not lastBad then
                Ring(last, iy)
                lastBad = true
            end
        end
    end
    Spot(x0, y, right - x0, LANEH, { lane = l, owner = r.owner })
end
local function DrawBlock(y0, w)
    local m = model
    local x0, right = PAD + IN, w - PAD - IN
    local amtX = x0 + ICON + 4 + NAMEW
    local top = y0 + IN
    local ticks = Ticks()
    Side(x0, top, win.tx0 - x0 - 10, CHART_H)
    DrawPlot(top, w, ticks)
    local y = top + CHART_H + 8
    Put("GameFontNormal", x0, y, 220, T(m.heal_role and "rot.casts.heal" or "rot.casts"), "text.title")
    local cells = {}
    for i = 1, #ZOOMS do cells[i] = { key = ZOOMS[i], label = T("rot.zoom." .. ZOOMS[i]) } end
    zoom:SetCells(cells, win.custom and "" or Zoom())
    local zw = zoom:Measure(400)
    zoom:Place(zw)
    zoom:ClearAllPoints()
    zoom:SetPoint("TOPRIGHT", content, "TOPLEFT", right, -(y - 2))
    zoom:SetFrameLevel(content:GetFrameLevel() + 6)
    zoom:Show()
    y = y + ROWH + 4
    local rulerTop = y
    if m.raw then
        local cells = {}
        for i = 1, #MODES do
            cells[i] = { key = MODES[i], label = T("rot.mode." .. MODES[i]), tip = T("rot.mode." .. MODES[i] .. ".tip") }
        end
        targets:SetCells(cells, UI().rotTargets or MODE_DEF)
        targets:Place(targets:Measure(amtX + AMTW - x0))
        targets:ClearAllPoints()
        targets:SetPoint("TOPLEFT", content, "TOPLEFT", x0, -(y - 1))
        targets:SetFrameLevel(content:GetFrameLevel() + 6)
        targets:Show()
    else
        Put("GameFontHighlightSmall", amtX, y, AMTW, T(m.heal_role and "rot.col.heal" or "rot.col.dmg"), "text.muted", true)
    end
    if m.raw then
        Bar(y + ROWH + 1)
        Ruler(y, ticks)
    end
    y = y + ROWH + BAR_H + 3
    Rect(x0, y, right - x0, 1, "surface.grid")
    y = y + 3
    local lanesTop = y
    local rows = LaneRows(m.lanes, otherModel and otherModel.lanes)
    for i = 1, #rows do
        DrawRow(rows[i], y, x0, right)
        y = y + LANEH
    end
    if #m.lanes == 0 then
        Put("GameFontHighlightSmall", x0, y, w, T("rot.empty"), "text.muted")
        y = y + ROWH
    end
    local sections = {
        { rows = LaneRows(m.procs or {}, otherModel and otherModel.procs), title = "rot.procs" },
        { rows = LaneRows(m.own or {}, otherModel and otherModel.own), title = "rot.own" },
    }
    for s = 1, #sections do
        local rows2 = sections[s].rows
        if #rows2 > 0 then
            y = y + 6
            Put("GameFontHighlightSmall", x0, y, NAMEW + AMTW, T(sections[s].title), "text.title")
            Rect(win.tx0, y + ROWH / 2, win.tx1 - win.tx0, 1, "surface.grid")
            y = y + ROWH + 2
            for i = 1, #rows2 do
                DrawRow(rows2[i], y, x0, right)
                y = y + LANEH
            end
        end
    end
    for i = 1, #ticks do Rect(LX(ticks[i]), lanesTop, 1, y - lanesTop, "surface.line") end
    if win.t0 < 0 then
        local px = LX(0)
        if px <= win.tx1 then
            local pt = plot.top or top
            Rect(win.tx0, pt, px - win.tx0, (plot.base or top + CHART_H) - pt, "surface.alt")
            Rect(win.tx0, rulerTop, px - win.tx0, y - rulerTop, "surface.alt")
            Rect(px, pt, 1, y - pt, "progress.fill", 0.7)
        end
    end
    block.top, block.bottom = plot.top or top, y
    Card(y0, w, y - y0 + 6)
    return y + 6 + GAP
end
local function Ctx()
    local base = fight and ns.ChatReport and ns.ChatReport.FightCtx(fight, sum) or ""
    return base ~= "" and format("%s, %s", base, who or "") or (who or "")
end
local function Wheel(delta)
    return page:Wheel(delta)
end
local function DrawTables(y, w)
    local m = model
    local RT = ns.RotationTables
    if not RT then return y end
    local full = w - PAD * 2
    local done, inc = RT.Has(m, "healdone"), RT.Has(m, "healin")
    if done and inc then
        local half = floor((full - GAP) / 2)
        local h1 = RT.Place(content, "healdone", m, PAD, y, half, HALF_ROWS, Wheel, Ctx)
        local h2 = RT.Place(content, "healin", m, PAD + half + GAP, y, half, HALF_ROWS, Wheel, Ctx)
        y = y + max(h1, h2) + GAP
    elseif done or inc then
        y = y + RT.Place(content, done and "healdone" or "healin", m, PAD, y, full, HALF_ROWS, Wheel, Ctx) + GAP
    end
    if RT.Has(m, "taken") then
        y = y + RT.Place(content, "taken", m, PAD, y, full, TAKEN_ROWS, Wheel, Ctx) + GAP
    end
    return y
end
local function DrawTabs(y)
    local cells = {}
    for i = 1, #TABS do
        local key = TABS[i]
        if key == "casts" or (ns.RotationTables and ns.RotationTables.Has(model, key)) then
            cells[#cells + 1] = { key = key, label = T(key == "casts" and "rot.tab.casts" or "rot." .. key) }
        end
    end
    local ok = false
    for i = 1, #cells do ok = ok or cells[i].key == tab end
    if not ok then tab = "casts" end
    tabs:SetCells(cells, tab)
    for i = 1, tabs.n do tabs.cells[i]:SetHeight(Kit.Space.tool - 6) end
    tabs:Place(tabs:Measure(600))
    tabs:ClearAllPoints()
    tabs:SetPoint("TOPLEFT", content, "TOPLEFT", PAD, -y)
    tabs:SetFrameLevel(content:GetFrameLevel() + 6)
    tabs:Show()
    return y + Kit.Space.tool + GAP
end
local function Draw()
    if not host or not host:IsShown() then return end
    Release()
    hoverKey = nil
    ns.Tip.Hide()
    if cursor then cursor:Hide() end
    block.top, block.bottom = 0, -1
    tipKey = nil
    series = {}
    if not (fight and who and model) then
        note:SetText(T("rot.loading"))
        note:Show()
        return
    end
    note:Hide()
    local w = Width()
    content:SetWidth(w)
    content:SetHeight(4000)
    win.tx0 = PAD + IN + ICON + 4 + NAMEW + AMTW + 6 + CNTW
    win.tx1 = w - PAD - IN
    win.x0, win.x1 = win.tx0 + TRACK_IN, win.tx1 - TRACK_IN
    plot.x0, plot.x1 = win.x0, win.x1
    Fit()
    local split = UI().rotTabs == true and ns.RotationTables ~= nil
    local y = PAD
    if split then y = DrawTabs(y) end
    if not split or tab == "casts" then
        y = DrawBlock(y, w)
        y = DrawHead(y, w)
    end
    if not split then
        y = DrawTables(y, w)
    elseif tab ~= "casts" then
        y = y + ns.RotationTables.Place(content, tab, model, PAD, y, w - PAD * 2, TAB_ROWS, Wheel, Ctx) + GAP
    end
    content:SetHeight(max(1, y))
    page:Laid()
    page:Rescroll()
end
local function Mode()
    return UI().rotTargets or MODE_DEF
end
local function Active()
    return other ~= nil and other ~= who and fight ~= nil and fight.players ~= nil and fight.players[other] ~= nil
end
local function LoadOther()
    if not Active() then
        otherData, otherModel = nil, nil
        return
    end
    if otherData or otherLoading then return end
    if ns.Store.Bare(fight) then
        otherModel = ns.Rotation.Model(fight, other, nil, sum, Mode())
        return
    end
    if not data then return end
    otherLoading = true
    local f, name = fight, other
    ns.Encounters.Timeline(f, name, function(d)
        if fight ~= f or other ~= name then return end
        otherLoading = false
        otherData = d
        otherModel = d and ns.Rotation.Model(f, name, d, sum, Mode()) or nil
        Draw()
    end)
end
local function Rebuild()
    if not (fight and who) then
        model = nil
    else
        model = ns.Rotation.Model(fight, who, data, sum, Mode())
    end
    otherModel = Active() and otherData and ns.Rotation.Model(fight, other, otherData, sum, Mode()) or nil
    LoadOther()
    Draw()
end
local function CastAt(l, x)
    local best, bd
    for k = 1, #l.casts do
        local t = l.casts[k]
        if t >= win.t0 - 0.5 and t <= win.t0 + win.len then
            local d = abs(LX(t) - x)
            if d <= HOVER_PX and (not bd or d < bd) then best, bd = k, d end
        end
    end
    return best
end
local function TickAt(l, x)
    local best, bd
    for k = 1, #(l.ticks or {}) do
        local t = l.ticks[k].t
        if t >= win.t0 and t <= win.t0 + win.len then
            local d = abs(LX(t) - x)
            if d <= TICK_PX and (not bd or d < bd) then best, bd = k, d end
        end
    end
    return best
end
local function SpotAt(x, y)
    for i = 1, #spots do
        local s = spots[i]
        if x >= s.x0 and x < s.x1 and y >= s.y0 and y < s.y1 then return s end
    end
    return nil
end
local function OnScale(x, y)
    return model ~= nil and x >= win.tx0 and x <= win.tx1 and y >= block.top and y < block.bottom
end
local function Shift(t0)
    if not model then return end
    t0 = max(win.lo, min(model.dur - win.len, t0))
    if abs(t0 - win.t0) < 0.05 then return end
    win.t0 = t0
    Draw()
end
local function Center(t)
    if not model or win.len >= win.total then return end
    Shift(t - win.len / 2)
end
local function BarTime(x)
    return win.lo + (x - win.x0) / max(1, win.x1 - win.x0) * win.total
end
local function ZoomAt(x, delta)
    local tc = TimeAt(x)
    local len = max(MIN_LEN, min(win.total, win.len * (delta > 0 and ZOOM_STEP or 1 / ZOOM_STEP)))
    if abs(len - win.len) < 0.5 then return end
    win.custom = len
    win.len = len
    win.t0 = tc - (x - win.x0) / max(1, win.x1 - win.x0) * len
    Fit()
    Draw()
end
local function ShowTip(x, y, w, h, lines, icon)
    anchor:ClearAllPoints()
    anchor:SetPoint("TOPLEFT", content, "TOPLEFT", x, -y)
    anchor:SetWidth(max(1, w))
    anchor:SetHeight(max(1, h))
    ns.Tip.ShowRight(anchor, lines, icon)
end
local function HideMarks()
    for i = 1, #dots do dots[i]:Hide() end
    for i = 1, #tags do
        tags[i].bg:Hide()
        tags[i].fs:Hide()
    end
end
local function Tag(i, text, x, y, center, cw)
    local tg = tags[i]
    tg.fs:SetText(text)
    local w = cw or ceil(tg.fs:GetStringWidth() or 60) + TAG_PAD * 2
    local tx = x + TAG_GAP
    if center then
        tx = max(win.tx0, min(win.tx1 - w, x - w / 2))
    elseif tx + w > win.tx1 then
        tx = x - TAG_GAP - w
    end
    tg.bg:ClearAllPoints()
    tg.bg:SetPoint("TOPLEFT", content, "TOPLEFT", tx, -y)
    tg.bg:SetWidth(w)
    tg.bg:SetHeight(TAG_H)
    tg.bg:Show()
    tg.fs:ClearAllPoints()
    tg.fs:SetPoint("TOPLEFT", content, "TOPLEFT", tx + TAG_PAD, -(y + 1))
    tg.fs:Show()
    return w
end
local function Marks(t, x)
    HideMarks()
    local C = ns.RotationChart
    if not (C and C.At and plot.high and plot.high > 0) then return end
    local vals = {}
    local pair = false
    for i = 1, #series do pair = pair or series[i].who == 2 end
    for i = 1, min(#series, #dots) do
        local s = series[i]
        local v = C.At(s, t)
        local high = s.pct and 100 or plot.high
        local y = plot.base - plot.h * min(v, high) / high
        local dot = dots[i]
        dot:ClearAllPoints()
        dot:SetPoint("CENTER", content, "TOPLEFT", x, -y)
        Kit.Tint(dot, C.SeriesToken(s))
        dot:Show()
        local label = T("rot." .. s.kind)
        if pair then label = format("%s %s", s.name, label) end
        local num = s.pct and format("%d%%", floor(min(100, v) + 0.5)) or Short(v)
        vals[#vals + 1] = { y = y, i = i, text = format("%s%s %s|r", Kit.Hex(C.SeriesToken(s)), label, num) }
    end
    table.sort(vals, function(a, b)
        if a.y ~= b.y then return a.y < b.y end
        return a.i < b.i
    end)
    local n = min(#vals, #tags - 1)
    local lo, hi = plot.top + 1, plot.base - TAG_H - 1
    for i = 1, n do
        local v = vals[i]
        v.top = max(lo, v.y - TAG_H / 2)
        if i > 1 then v.top = max(v.top, vals[i - 1].top + TAG_H) end
    end
    for i = n, 1, -1 do
        local cap = i < n and vals[i + 1].top - TAG_H or hi
        if vals[i].top > cap then vals[i].top = max(lo, cap) end
    end
    for i = 2, n do vals[i].top = max(vals[i].top, vals[i - 1].top + TAG_H) end
    local i = 1
    while i <= n do
        local j, cw = i, 0
        while j < n and vals[j + 1].top - vals[j].top <= TAG_H do j = j + 1 end
        for k = i, j do
            tags[k].fs:SetText(vals[k].text)
            cw = max(cw, ceil(tags[k].fs:GetStringWidth() or 60) + TAG_PAD * 2)
        end
        for k = i, j do Tag(k, vals[k].text, x, vals[k].top, nil, cw) end
        i = j + 1
    end
    Tag(#tags, Kit.Hex("sem.cursorText") .. SClock(t) .. "|r", x, plot.base + 2, true)
end
local function Hover(x, y)
    local hit = SpotAt(x, y)
    local key
    if OnScale(x, y) and model.raw then
        key = floor(x)
        cursor:ClearAllPoints()
        cursor:SetPoint("TOPLEFT", content, "TOPLEFT", floor(x), -block.top)
        cursor:SetHeight(block.bottom - block.top)
        cursor:Show()
        if key ~= hoverKey then Marks(TimeAt(x), x) end
    else
        cursor:Hide()
        HideMarks()
    end
    hoverKey = key
    local tk, k, tick
    if hit and hit.lane then
        hl:ClearAllPoints()
        hl:SetPoint("TOPLEFT", content, "TOPLEFT", hit.x0, -hit.y0)
        hl:SetWidth(hit.x1 - hit.x0)
        hl:SetHeight(hit.y1 - hit.y0)
        hl:Show()
        k = x >= win.x0 - HOVER_PX and CastAt(hit.lane, x) or nil
        if k or x < win.tx0 then
            tk = hit.lane.key .. "#" .. tostring(k) .. tostring(hit.owner)
        else
            tick = TickAt(hit.lane, x)
            if tick then tk = hit.lane.key .. "#t" .. tick .. tostring(hit.owner) end
        end
    else
        hl:Hide()
        tk = hit and hit.tip and hit or nil
    end
    if tk == tipKey then return end
    tipKey = tk
    if not tk then
        ns.Tip.Hide()
        return
    end
    if hit.lane then
        local l = hit.lane
        if k then
            ShowTip(LX(l.casts[k]) - CAST / 2, hit.y0, CAST, hit.y1 - hit.y0, CastTip(l, k, hit.owner), LaneIcon(l))
        elseif tick then
            ShowTip(LX(l.ticks[tick].t) - TICK_PX, hit.y0, TICK_PX * 2, hit.y1 - hit.y0, TickTip(l, tick, hit.owner),
                LaneIcon(l))
        else
            ShowTip(hit.x0, hit.y0, win.tx0 - hit.x0, hit.y1 - hit.y0, LaneTip(l, hit.owner), LaneIcon(l))
        end
        return
    end
    local lines = hit.tip
    if type(lines) == "function" then lines = lines() end
    if lines then
        ShowTip(x, hit.y0, 1, hit.y1 - hit.y0, lines, hit.icon)
    else
        ns.Tip.Hide()
    end
end
local function Mouse()
    local s = content:GetEffectiveScale()
    local cx, cy = GetCursorPosition()
    return cx / s - content:GetLeft(), content:GetTop() - cy / s
end
local function OnUpdate()
    if drag then
        if IsMouseButtonDown and not IsMouseButtonDown("LeftButton") then
            drag = nil
        elseif drag.bar then
            Center(BarTime((Mouse())))
        else
            local x = Mouse()
            Shift(drag.t0 - (x - drag.x) / max(1, win.x1 - win.x0) * win.len)
        end
    end
    if not (host:IsMouseOver() and content:IsMouseOver()) then
        if hoverKey or tipKey or hl:IsShown() then
            hoverKey, tipKey = nil, nil
            cursor:Hide()
            hl:Hide()
            HideMarks()
            ns.Tip.Hide()
        end
        return
    end
    Hover(Mouse())
end
local function OnMouseDown(_, button)
    if button ~= "LeftButton" or not model then return end
    local x, y = Mouse()
    local hit = SpotAt(x, y)
    if hit and hit.series then
        local lines = UI().rotLines or {}
        lines[hit.series] = not LineOn(hit.series)
        UI().rotLines = lines
        Draw()
        return
    end
    if hit and hit.bar then
        drag = { bar = true }
        Center(BarTime(x))
    elseif OnScale(x, y) then
        drag = { x = x, t0 = win.t0 }
    end
end
local function OnWheel(_, delta)
    local x, y = Mouse()
    local hit = SpotAt(x, y)
    if model and hit and hit.bar then
        Shift(win.t0 - delta * win.len * PAN)
        return
    end
    if OnScale(x, y) or (hit and hit.ruler) then
        ZoomAt(max(win.x0, min(win.x1, x)), delta)
        return
    end
    page:Wheel(delta)
end
function RV.Attach(frame, clip, margin, headH)
    host = CreateFrame("Frame", nil, frame)
    host.sized = true
    host:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -margin, -headH)
    host:SetPoint("BOTTOMLEFT", clip, "BOTTOMLEFT", 0, 0)
    host:SetFrameLevel(clip:GetFrameLevel() + LEVEL)
    host:EnableMouse(true)
    local bg = host:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    Kit.Paint(bg, "surface.bg")
    page = Kit.ScrollPage(host, { fill = true, bar = "edge", relayout = Draw, prof = "ui.rot" })
    page.scroll:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    page.scroll:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT", -8, 0)
    content = page.content
    ink = CreateFrame("Frame", nil, content)
    ink:SetAllPoints(content)
    ink:SetFrameLevel(content:GetFrameLevel() + 3)
    chart = CreateFrame("Frame", nil, content)
    chart:SetWidth(1)
    chart:SetHeight(1)
    hl = ink:CreateTexture(nil, "BORDER")
    Kit.Paint(hl, "surface.hover")
    hl:Hide()
    cursor = ink:CreateTexture(nil, "OVERLAY")
    Kit.Paint(cursor, "sem.cursor")
    cursor:SetWidth(1)
    cursor:Hide()
    anchor = CreateFrame("Frame", nil, content)
    anchor:SetWidth(1)
    anchor:SetHeight(1)
    for i = 1, DOTS do
        local dot = ink:CreateTexture(nil, "OVERLAY")
        dot:SetTexture(DOT_TEX)
        dot:SetWidth(DOT)
        dot:SetHeight(DOT)
        dot:Hide()
        dots[i] = dot
    end
    for i = 1, DOTS + 1 do
        local bg = ink:CreateTexture(nil, "OVERLAY")
        Kit.Paint(bg, "tip.bg")
        bg:Hide()
        local fs = Kit.Str(ink, "GameFontHighlightSmall")
        fs:SetWordWrap(false)
        fs:SetJustifyH("LEFT")
        Kit.Text(fs, "text.bright")
        fs:Hide()
        tags[i] = { bg = bg, fs = fs }
    end
    tabs = Kit.Segments(content, function(key)
        tab = key
        page:ScrollTo(0)
        Draw()
    end)
    tabs:Hide()
    zoom = Kit.Switch(content, function(key)
        UI().rotZoom = key ~= ZOOM_DEF and key or nil
        win.custom = nil
        Draw()
    end)
    zoom:Hide()
    targets = Kit.Segments(content, function(key)
        UI().rotTargets = key ~= MODE_DEF and key or nil
        Rebuild()
    end)
    targets:Hide()
    note = Kit.Str(host, "GameFontHighlight")
    note:SetPoint("CENTER", host, "CENTER", 0, 0)
    Kit.Text(note, "text.secondary")
    note:Hide()
    host:SetScript("OnUpdate", ns.Prof.Wrap("ui.rot", OnUpdate))
    content:EnableMouse(true)
    content:EnableMouseWheel(true)
    content:SetScript("OnMouseDown", OnMouseDown)
    content:SetScript("OnMouseUp", function() drag = nil end)
    content:SetScript("OnMouseWheel", OnWheel)
    host:SetScript("OnHide", function()
        hoverKey = nil
        drag = nil
        ns.Tip.Hide()
        if head then head:Hide() end
    end)
    host:Hide()
end
local function CompareOptions()
    local list = {}
    local mine = who and ns.Encounters.ClassOf(who)
    for name in pairs(fight and fight.players or {}) do
        if name ~= who then list[#list + 1] = { name = name, class = ns.Encounters.ClassOf(name) } end
    end
    table.sort(list, function(a, b)
        local sa, sb = a.class == mine, b.class == mine
        if sa ~= sb then return sa end
        return a.name < b.name
    end)
    local out = { { key = "", label = T("rot.cmp.none") } }
    for i = 1, #list do
        local c = list[i].class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[list[i].class]
        out[#out + 1] = { key = list[i].name, label = list[i].name, color = c and { c.r, c.g, c.b } or nil }
    end
    return out
end
function RV.Head(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(Kit.Space.tool)
    local c = Kit.Check(f)
    c:SetPoint("LEFT", f, "LEFT", 0, 0)
    c.label:SetText(T("rot.tabs"))
    c.tip = T("rot.tabs.tip")
    c.tipTitle = false
    c.onToggle = function(on)
        UI().rotTabs = on or nil
        tab = "casts"
        if page then page:ScrollTo(0) end
        Draw()
    end
    f.check = c
    local cap = Kit.Str(f, "GameFontHighlightSmall")
    Kit.Text(cap, "text.secondary")
    cap:SetText(T("rot.cmp"))
    local sel = Kit.Select(f)
    sel:SetWidth(150)
    sel:SetHeight(Kit.Space.tool)
    sel.tip = T("rot.cmp.tip")
    sel.tipTitle = false
    sel.onPick = function(key)
        other = key ~= "" and key or nil
        otherData, otherModel, otherLoading = nil, nil, false
        if fight and who then Rebuild() end
        if f.Fit then f.Fit() end
    end
    f.cmp = sel
    local clear = Kit.CloseButton(f, function() sel.onPick("") end)
    clear:SetWidth(Kit.Space.tool)
    clear:SetHeight(Kit.Space.tool)
    clear.tipTitle = T("rot.cmp.clear")
    f.clear = clear
    f.Fit = function()
        c:SetChecked(UI().rotTabs == true)
        local cw = c:GetWidth() + 4 + ceil(c.label:GetStringWidth() or 60)
        cap:ClearAllPoints()
        cap:SetPoint("LEFT", f, "LEFT", cw + 18, 0)
        sel:ClearAllPoints()
        sel:SetPoint("LEFT", cap, "RIGHT", 6, 0)
        sel:SetOptions(CompareOptions(), Active() and other or "")
        clear:ClearAllPoints()
        clear:SetPoint("LEFT", sel, "RIGHT", 4, 0)
        if Active() then clear:Show() else clear:Hide() end
        f:SetWidth(cw + 18 + ceil(cap:GetStringWidth() or 60) + 6 + 150 + 4 + Kit.Space.tool)
    end
    f.Fit()
    head = f
    f:Hide()
    return f
end
Kit.OnFont(function()
    if head then head.Fit() end
    if host and host:IsShown() then Draw() end
end)
Kit.OnTheme(function()
    if host and host:IsShown() then Draw() end
end)
function RV.Show(f, name, d)
    if not host or not f or not name then return end
    local same = fight == f and who == name
    fight, who, data = f, name, d
    if not same then
        sum, model = nil, nil
        otherData, otherModel, otherLoading = nil, nil, false
        win.t0 = -math.huge
        win.custom = nil
        page:ScrollTo(0)
    end
    want = want + 1
    local ticket = want
    host:Show()
    if head then
        head.Fit()
        head:Show()
    end
    Rebuild()
    if sum then return end
    ns.Summary.Of(f, function(s)
        if ticket ~= want or fight ~= f or who ~= name then return end
        sum = s
        Rebuild()
    end)
end
function RV.SetData(f, name, d)
    if fight ~= f or who ~= name then return end
    data = d
    Rebuild()
end
function RV.Hide()
    if not host or not host:IsShown() then return end
    host:Hide()
    Release()
end
function RV.Frame()
    return host
end
function RV.IsShown()
    return host ~= nil and host:IsShown() and true or false
end
function RV.Model()
    return model
end
function RV.Tab(key)
    tab = key
    Draw()
end
function RV.Window()
    return win.t0, win.len
end
RV.Redraw = Draw
