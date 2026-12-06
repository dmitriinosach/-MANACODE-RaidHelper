local _, ns = ...
local format = string.format
local ceil = math.ceil
local floor = math.floor
local max = math.max
local min = math.min
local concat = table.concat
local SMALL = "GameFontHighlightSmall"
local BIG = "GameFontNormal"
local NO_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local CLASS_ICONS = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
local LUST_ICON = 2825
local CLASS_SIZE = 20
local SIDE_HEAD = 40
local CELL_MIN, CELL_MAX = 30, 36
local CELL_GAP = 12
local CELL_BAR = 2
local CELL_ROWS = 4
local VAL_W = 52
local BUSY_COLS = 12
local COL_MIN = 340
local COL_GAP = 28
local ROW_H = 18
local BAR_H = 8
local TG_NAME, TG_AMT, TG_PCT = 170, 56, 40
local STRIP_H = 8
local CON_TIMES = 4
local H = {}
ns.RotationHead = H
local function T(key)
    return ns.T(key)
end
local function Pct(v, of)
    if of <= 0 then return 0 end
    return floor(v * 100 / of + 0.5)
end
local function Row(out, left, right, mid, tone)
    out[#out + 1] = { kind = "row", left = left, right = right, mid = mid, tone = tone }
end
local function PlayerTip(d)
    local p, s = d.model.p, d.sum
    if not (p and s and ns.BadgeTips and ns.BadgeTips.Player) then return nil end
    return function()
        local out = ns.BadgeTips.Player(p, s)
        for i = #out, 1, -1 do
            if out[i].kind == "foot" then table.remove(out, i) end
        end
        return out
    end
end
local function Bar(d, x, y, w, h, frac, token)
    local fw = floor(w * max(0, min(1, frac)) + 0.5)
    if fw >= 1 then d.Rect(x, y, fw, h, token) end
    if w - fw >= 1 then d.Rect(x + fw, y, w - fw, h, "progress.track") end
end
local function Clocks(d, list, n)
    local out = {}
    for k = 1, min(n, #list) do out[k] = d.Clock(list[k]) end
    return concat(out, ", ")
end
local function DeathTimes(d)
    local p, out = d.model.p, {}
    local from = d.fight and d.fight.from or 0
    for i = 1, #(p and p.deathAt or {}) do out[i] = p.deathAt[i] - from end
    return out
end
local function Title(d, x, y, w)
    local m = d.model
    local Data = ns.RotationHeadData
    local coords = m.class and CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[m.class]
    local nx = x
    if coords then
        local icon = d.Icon(x, y, CLASS_SIZE, CLASS_ICONS)
        icon:SetTexCoord(coords[1], coords[2], coords[3], coords[4])
        nx = x + CLASS_SIZE + 6
    end
    local name = d.Put(BIG, nx, y + 2, x + w - nx, m.who)
    ns.Kit.ClassText(name, m.class)
    local bits = {}
    if m.tree and m.class then bits[#bits + 1] = T("spec." .. m.class .. "." .. m.tree) end
    if m.role then bits[#bits + 1] = T("sum.tt.role." .. m.role) end
    local gear = Data and Data.Gear(d.sum, m.who)
    if gear then bits[#bits + 1] = format(T("roth.gear"), gear) end
    if #bits > 0 then d.Put(SMALL, x, y + CLASS_SIZE + 2, w, concat(bits, ", "), "text.secondary") end
end
local function ActCell(list, d)
    local Data = ns.RotationHeadData
    local m = d.model
    local p = m.p
    local busy = Data and d.fight and Data.Busy(d.fight, d.data, m.class, p and p.deathAt, BUSY_COLS)
    if not busy then return end
    local basis = max(1, p and p.eff or m.dur)
    local idle = max(0, basis - busy.busy)
    local function tip()
        local out = { { kind = "head", left = T("roth.act"), right = format(T("roth.pct"), min(100, Pct(busy.busy, basis))) } }
        Row(out, T("roth.t.busy"), format(T("roth.t.of"), d.Clock(busy.busy), d.Clock(basis)))
        Row(out, T("roth.t.idle"), d.Clock(idle))
        if busy.gap then Row(out, T("roth.t.gap"), format(T("roth.t.gapat"), d.Clock(busy.gap), d.Clock(busy.gapAt or 0))) end
        return out
    end
    list[#list + 1] = { cap = T("roth.act"), val = format(T("roth.pct"), min(100, Pct(busy.busy, basis))),
        note = format(T("roth.act.idle"), d.Clock(idle)), frac = busy.busy / basis, token = "sem.lane.casts", tip = tip }
end
local function DeathCell(list, d)
    local deaths = DeathTimes(d)
    local n = d.model.deaths or 0
    local cell = { cap = T("sum.tt.deaths"), val = tostring(n), tone = n > 0 and "text.bad" or "text.good" }
    if n > 0 and #deaths > 0 then
        cell.note = Clocks(d, deaths, 2)
        cell.tip = function()
            local out = { { kind = "head", left = T("sum.tt.deaths"), right = tostring(n) } }
            for i = 1, #deaths do Row(out, format(T("roth.at"), T("roth.death"), tostring(i)), d.Clock(deaths[i])) end
            return out
        end
    end
    list[#list + 1] = cell
end
local function RateCell(list, d, heal, rank)
    local m, s = d.model, d.sum
    local p = m.p
    local dur = max(1, s and s.dur or m.dur)
    local v = heal and m.heal or (p and (p.goodDmg or p.dmg) or m.dmg)
    if v <= 0 and not rank then return end
    list[#list + 1] = { cap = T(heal and "rot.hps" or "rot.dps"), val = ns.Short(v / dur),
        note = rank and rank.of > 1 and format(T("roth.rank"), rank.place, rank.of) or nil,
        frac = rank and rank.top > 0 and v / rank.top or nil, token = heal and "sem.stat.hps" or "sem.stat.dps",
        tip = PlayerTip(d) }
end
local function SumCell(list, d, heal)
    local m, s = d.model, d.sum
    local p = m.p
    local v = heal and m.heal or m.dmg
    local all = s and (heal and s.heal or s.dmg) or 0
    local to = p and (heal and p.healTo or p.dmgTo)
    local tip
    if to and next(to) then
        tip = function()
            local list = {}
            for name, a in pairs(to) do
                if type(a) == "number" and a > 0 and name ~= ns.Totals.TO_N then list[#list + 1] = { name = name, a = a } end
            end
            table.sort(list, function(x, y)
                if x.a ~= y.a then return x.a > y.a end
                return x.name < y.name
            end)
            local out = { { kind = "head", left = T(heal and "sum.tt.heal" or "sum.tt.dmg"), right = ns.Short(v) } }
            for i = 1, #list do
                local r = list[i]
                local label = r.name == ns.Totals.TO_REST and format(T(heal and "roth.ht.more" or "roth.tg.more"), to[ns.Totals.TO_N] or 0) or r.name
                Row(out, label, ns.Short(r.a), format(T("roth.pct"), Pct(r.a, max(1, v))))
            end
            return out
        end
    end
    list[#list + 1] = { cap = T(heal and "sum.tt.heal" or "sum.tt.dmg"), val = ns.Short(v, 1),
        note = all > 0 and format(T("roth.share"), Pct(v, all)) or nil, frac = all > 0 and v / all or nil,
        token = heal and "sem.heal" or "sem.dmg", tip = tip }
end
local function GoodCell(list, d)
    local m = d.model
    local p = m.p
    if not (p and p.goodDmg and m.dmg > 0) then return end
    local waste = ns.Waste and ns.Waste.Of and ns.Waste.Of(d.sum, p) or 0
    list[#list + 1] = { cap = T("sum.tt.good"), val = ns.Short(p.goodDmg, 1),
        note = waste > 0 and format(T("roth.waste"), Pct(waste, m.dmg)) or format(T("roth.pct"), Pct(p.goodDmg, m.dmg)),
        noteTone = waste > 0 and "text.bad" or nil, frac = p.goodDmg / m.dmg, token = "badge.green", tip = PlayerTip(d) }
end
local function CritCell(list, d)
    local Data = ns.RotationHeadData
    local crit = Data and Data.Crit(d.model.p, d.data, d.model.heal_role)
    if not crit then return end
    local function tip()
        local out = { { kind = "head", left = T("roth.crit"), right = format(T("roth.pct"), Pct(crit.c, crit.n)) } }
        local lanes = d.model.lanes
        for i = 1, #lanes do
            local l = lanes[i]
            local n, c = 0, 0
            if l.d then
                n, c = l.d.dn + l.d.tn, l.d.dc + l.d.tc
            elseif l.ab then
                n, c = l.ab.n or 0, l.ab.c or 0
            end
            if n > 0 then Row(out, l.label, format(T("roth.pct"), Pct(c, n)), format(T("roth.crit.of"), c, n)) end
        end
        if (crit.miss or 0) > 0 then Row(out, T("rot.t.miss"), tostring(crit.miss), nil, "bad") end
        return out
    end
    list[#list + 1] = { cap = T("roth.crit"), val = format(T("roth.pct"), Pct(crit.c, crit.n)),
        note = format(T("roth.crit.of"), crit.c, crit.n), frac = crit.c / crit.n, token = "sem.stat.extra",
        tip = tip }
end
local function CountCell(list, cap, n)
    if (n or 0) > 0 then list[#list + 1] = { cap = cap, val = tostring(n) } end
end
local function Cells(d)
    local Data = ns.RotationHeadData
    local m = d.model
    local p = m.p
    local heal = m.heal_role
    local list = {}
    RateCell(list, d, heal, Data and Data.Rank(p, d.sum) or nil)
    SumCell(list, d, heal)
    if not heal then GoodCell(list, d) end
    CritCell(list, d)
    ActCell(list, d)
    DeathCell(list, d)
    CountCell(list, T("sum.tt.kicks"), p and p.interrupts)
    CountCell(list, T("roth.disp"), p and p.dispels)
    RateCell(list, d, not heal, nil)
    return list
end
function H.Side(d, x, y, w, h)
    Title(d, x, y, w)
    local list = Cells(d)
    local rows = max(1, min(CELL_ROWS, floor((h - SIDE_HEAD) / CELL_MIN)))
    local pitch = max(CELL_MIN, min(CELL_MAX, floor((h - SIDE_HEAD) / rows)))
    local cw = floor((w - CELL_GAP) / 2)
    for i = 1, min(#list, rows * 2) do
        local c = list[i]
        local cx = x + ((i - 1) % 2) * (cw + CELL_GAP)
        local cy = y + SIDE_HEAD + floor((i - 1) / 2) * pitch
        d.Put(SMALL, cx, cy, cw, c.cap, "text.muted")
        d.Put(BIG, cx, cy + 13, VAL_W, c.val, c.tone or "text.bright")
        if c.note then d.Put(SMALL, cx + VAL_W, cy + 14, cw - VAL_W, c.note, c.noteTone or "text.secondary", true) end
        if c.frac then Bar(d, cx, cy + pitch - CELL_BAR - 2, cw, CELL_BAR, c.frac, c.token or "progress.fill") end
        if c.tip then d.Spot(cx, cy, cw, pitch - 1, { tip = c.tip }) end
    end
end
local function TargetTip(d, r, label, total, dur)
    local heal = d.model.heal_role
    local class = heal and not r.rest and ns.Encounters and ns.Encounters.ClassOf and ns.Encounters.ClassOf(r.label) or nil
    local by = d.data and (heal and d.data.healTo or d.data.dealtTo)
    local ab = not r.rest and by and by[r.label] or nil
    local out
    if ab and ns.BadgeTips and ns.BadgeTips.Live then
        out = ns.BadgeTips.Live(label, class, T(heal and "sum.tt.heal" or "sum.tt.dmg"), r.a, dur, ab, heal)
    else
        out = { { kind = "head", left = label, class = class } }
        Row(out, T(heal and "sum.tt.heal" or "sum.tt.dmg"), ns.Short(r.a), ns.Short(r.a / dur))
    end
    table.insert(out, 3, { kind = "sub", left = format(T(heal and "roth.ht.of" or "roth.tg.of"), Pct(r.a, total)), tone = "dim" })
    return out
end
local function DrawTargets(d, x, y, w, rows, total)
    local heal = d.model.heal_role
    d.Put(SMALL, x, y, w, T(heal and "roth.ht" or "roth.tg"), "text.title")
    y = y + d.ROWH + 4
    local nameW = min(TG_NAME, floor(w * 0.36))
    local barX = x + nameW + 8
    local barW = max(20, w - nameW - 8 - TG_AMT - TG_PCT - 8)
    local top = 1
    for i = 1, #rows do top = max(top, rows[i].a) end
    local dur = max(1, d.sum and d.sum.dur or d.model.dur)
    for i = 1, #rows do
        local r = rows[i]
        local label = r.label
        if r.rest then label = format(T(heal and "roth.ht.more" or "roth.tg.more"), r.n or 0) end
        local token = r.rest and "badge.muted" or (heal and "sem.stat.hps" or (r.boss and "sem.lane.boss" or "sem.stat.dps"))
        local name = d.Put(SMALL, x, y + 1, nameW, label, r.rest and "text.muted" or "text.primary")
        if heal and not r.rest and ns.Encounters and ns.Encounters.ClassOf then
            local class = ns.Encounters.ClassOf(r.label)
            if class then ns.Kit.ClassText(name, class) end
        end
        local fw = max(2, floor(barW * r.a / top + 0.5))
        d.Rect(barX, y + (ROW_H - BAR_H) / 2, fw, BAR_H, token)
        d.Put(SMALL, barX + barW + 4, y + 1, TG_AMT, ns.Short(r.a), "text.bright", true)
        d.Put(SMALL, barX + barW + 4 + TG_AMT, y + 1, TG_PCT, format(T("roth.pct"), Pct(r.a, total)), "text.muted", true)
        d.Spot(x, y, w, ROW_H, { tip = function() return TargetTip(d, r, label, total, dur) end })
        y = y + ROW_H
    end
    return y
end
local function DrawTime(d, x, y, w)
    local m, f = d.model, d.fight
    local p = m.p
    local dur = max(1, d.sum and d.sum.dur or m.dur)
    d.Put(SMALL, x, y, w, T("roth.time"), "text.title")
    d.Put(SMALL, x, y, w, format(T(f and f.killed and "roth.time.kill" or "roth.time.wipe"), d.Clock(dur)),
        "text.secondary", true)
    y = y + d.ROWH + 4
    if not (p and p.eff) then return y end
    local lost = p.lost or {}
    local parts = { { p.eff, "badge.green", "roth.time.eff" }, { lost.dead, "sem.death", "sum.tt.lost.dead" },
                    { lost.veh, "badge.yellow", "sum.tt.lost.veh" }, { lost.mc, "sem.stat.extra", "sum.tt.lost.mc" } }
    local all = 0
    for i = 1, #parts do all = all + (parts[i][1] or 0) end
    all = max(all, dur)
    local px, lx = x, x
    for i = 1, #parts do
        local v = parts[i][1] or 0
        if v > 0 then
            local pw = min(x + w - px, max(1, floor(w * v / all + 0.5)))
            if pw >= 1 then d.Rect(px, y, pw, STRIP_H, parts[i][2]) end
            px = px + pw
            d.Rect(lx, y + STRIP_H + 8, 8, 8, parts[i][2])
            local fs = d.Put(SMALL, lx + 12, y + STRIP_H + 4, max(40, x + w - lx - 12), format(T(parts[i][3]), d.Clock(v)),
                "text.secondary")
            lx = lx + 12 + ceil(fs:GetStringWidth() or 80) + 14
        end
    end
    if x + w - px >= 1 then d.Rect(px, y, x + w - px, STRIP_H, "progress.track") end
    return y + STRIP_H + 4 + d.ROWH + 6
end
local function DrawCons(d, x0, y, w)
    local m = d.model
    local items = {}
    for i = 1, #m.cons do
        local c = m.cons[i]
        local times = {}
        for k = 1, min(CON_TIMES, #c.t) do times[k] = ns.Clock(c.t[k], true) end
        items[#items + 1] = { icon = (c.id and GetItemIcon and GetItemIcon(c.id)) or (c.spell and ns.SpellIcon(c.spell)) or NO_ICON,
                              text = format("%s x%d  %s", c.name, #c.t, concat(times, ", ")) }
    end
    if #m.lust > 0 then
        items[#items + 1] = { icon = ns.SpellIcon(LUST_ICON), text = T("rot.lust") .. "  " .. Clocks(d, m.lust, #m.lust) }
    end
    if #items == 0 then items[1] = { text = T("rot.cons.none") } end
    local x = x0
    for i = 1, #items do
        local it = items[i]
        local lead = it.icon and d.ICON + 2 or 0
        local guess = lead + #it.text * 4 + 16
        if x > x0 and x + guess > x0 + w then x, y = x0, y + d.ROWH + 4 end
        if it.icon then d.Icon(x, y, d.ICON - 2, it.icon) end
        local fs = d.Put(SMALL, x + lead, y, max(40, x0 + w - x - lead), it.text, "text.secondary")
        x = x + lead + ceil(fs:GetStringWidth() or guess) + 16
    end
    return y + d.ROWH
end
function H.Draw(d, y, w)
    local Data = ns.RotationHeadData
    local m = d.model
    local top = y
    local x = d.PAD + d.IN
    local inner = w - x * 2
    local rows, total = {}, 0
    if Data then rows, total = Data.Targets(d.fight, m.p, m.heal_role) end
    local two = #rows > 0 and inner >= COL_MIN * 2 + COL_GAP
    local lw = two and floor((inner - COL_GAP) / 2) or inner
    local rw = two and inner - lw - COL_GAP or inner
    y = y + d.IN
    local yl, rx, yr = y, x, y
    if #rows > 0 then
        yl = DrawTargets(d, x, y, lw, rows, total)
        if two then rx = x + lw + COL_GAP else yr = yl + 8 end
    end
    yr = DrawTime(d, rx, yr, rw)
    yr = DrawCons(d, rx, yr, rw)
    local bottom = max(yl, yr)
    d.Card(top, w, bottom - top + d.IN)
    return bottom + d.IN + d.GAP
end
