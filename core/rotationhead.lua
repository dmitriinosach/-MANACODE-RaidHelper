local _, ns = ...
local floor = math.floor
local max = math.max
local min = math.min
local tsort = table.sort
local D = {}
ns.RotationHeadData = D
local busyOf = setmetatable({}, { __mode = "k" })
local function ByAmount(a, b)
    if (a.rest or false) ~= (b.rest or false) then return not a.rest end
    if a.a ~= b.a then return a.a > b.a end
    return a.label < b.label
end
local function Good(x)
    local Totals = ns.Totals
    if Totals and Totals.Good then return Totals.Good(x) end
    return x.goodDmg or x.dmg or 0
end
D.Good = Good
function D.Targets(fight, p, heal)
    local rows, total = {}, 0
    local map = p and (heal and p.healTo or p.dmgTo)
    if not map then return rows, 0 end
    local Totals = ns.Totals
    local restKey, nKey = Totals and Totals.TO_REST or "#rest", Totals and Totals.TO_N or "#n"
    local boss = fight and ns.EncName and ns.EncName(fight.boss) or nil
    for name, a in pairs(map) do
        if name ~= nKey and a > 0 then
            total = total + a
            if name == restKey then
                rows[#rows + 1] = { label = "", a = a, rest = true, n = map[nKey] or 0 }
            else
                rows[#rows + 1] = { label = name, a = a, boss = not heal and name == boss or nil }
            end
        end
    end
    tsort(rows, ByAmount)
    return rows, total
end
function D.Crit(p, data, heal)
    local n, c, miss = 0, 0, nil
    if not heal and data and data.dealt and next(data.dealt) then
        miss = 0
        for _, r in pairs(data.dealt) do
            n = n + (r.dn or 0) + (r.tn or 0)
            c = c + (r.dc or 0) + (r.tc or 0)
            miss = miss + (r.miss or 0)
        end
    else
        for key, r in pairs(p and (heal and p.healBy or p.dmgBy) or {}) do
            if key ~= "#rest" then
                n = n + (r.n or 0)
                c = c + (r.c or 0)
            end
        end
    end
    if n <= 0 then return nil end
    return { n = n, c = c, miss = miss }
end
function D.Rank(p, s)
    if not p or not s then return nil end
    local heal = p.role == "heal"
    local mine = heal and (p.heal or 0) or Good(p)
    local place, of, top = 1, 0, mine
    for i = 1, #s.players do
        local q = s.players[i]
        if (q.role == "heal") == heal then
            local v = heal and (q.heal or 0) or Good(q)
            of = of + 1
            if v > mine then place = place + 1 end
            if v > top then top = v end
        end
    end
    if of == 0 then return nil end
    return { place = place, of = of, v = mine, top = top }
end
function D.Gear(s, who)
    if not (s and s.gear and ns.GearLvl) then return nil end
    local g = ns.GearLvl.Parse(s.gear)[who]
    return g and g.min and g.min > 0 and g.min or nil
end
local function DiedIn(deaths, a, b)
    for i = 1, #(deaths or {}) do
        if deaths[i] >= a - 1 and deaths[i] <= b then return true end
    end
    return false
end
function D.Busy(fight, data, class, deaths, n)
    local CG = ns.CastGcd
    if not (data and data.casts and CG and CG.Plan) then return nil end
    local old = busyOf[data]
    if old and #old.cols == n then return old end
    local from, to = fight.from, fight.to
    local dur = max(1, to - from)
    local on = CG.Plan(data.casts, data.cuts, class, data.auras).on
    if #on == 0 then return nil end
    local out = { busy = 0, cols = {}, span = dur / n }
    for k = 1, n do out.cols[k] = 0 end
    local function Take(a, b)
        out.busy = out.busy + (b - a)
        local k0, k1 = floor((a - from) / out.span) + 1, min(n, floor((b - from) / out.span) + 1)
        for k = max(1, k0), k1 do
            local c0 = from + (k - 1) * out.span
            out.cols[k] = out.cols[k] + max(0, min(b, c0 + out.span) - max(a, c0)) / out.span
        end
    end
    local function Gap(a, b)
        if b - a > (out.gap or 0) and not DiedIn(deaths, a, b) then out.gap, out.gapAt = b - a, a - from end
    end
    local ca, cb
    local last = from
    for i = 1, #on do
        local slot = on[i]
        local a, b = max(from, slot.at), min(to, slot.at + max(slot.gcd, slot.dur))
        if b > a then
            if cb and a <= cb then
                if b > cb then cb = b end
            else
                if cb then
                    Take(ca, cb)
                    last = cb
                end
                Gap(last, a)
                ca, cb = a, b
            end
        end
    end
    if cb then
        Take(ca, cb)
        Gap(cb, to)
    end
    for k = 1, n do out.cols[k] = min(1, out.cols[k]) end
    busyOf[data] = out
    return out
end
