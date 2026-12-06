local _, ns = ...
local format = string.format
local floor = math.floor
local ceil = math.ceil
local max = math.max
local tsort = table.sort
local STEP_MIN = 5
local POINTS_MAX = 120
local LUST = { [2825] = true, [32182] = true }
local PRE_MAX = 15
local PRE_PAD = 1
local SUMMON_LIFE = { [34433] = 15, [49206] = 30, [42650] = 40, [51533] = 45, [55342] = 30, [33831] = 30 }
local STATIC = 0.95
local SUB_MAX = 4
local SUB_MAX_ID = 8
local MISS_MIN = 1
local TICK_EARLY, TICK_TAIL, TICK_SAME = 0.05, 0.3, 0.2
local CHAN_TICKS = {
    [15407] = 3, [48156] = 3,
    [48045] = 5, [53023] = 5,
    [1120] = 5, [47855] = 5,
    [689] = 5, [47857] = 5,
    [5143] = 5, [42846] = 5,
    [10] = 8, [42940] = 8,
    [16914] = 10, [48467] = 10,
    [5740] = 4, [47820] = 4,
    [1510] = 6, [58434] = 6,
    [1949] = 15, [47823] = 15,
}
local chanByName = nil
local BOOST_IDS = {
    10060, 57933, 49016, 54646,
    29166, 64904,
    23060,
    48090,
    70867,
    70873,
    65724, 65748,
    63711, 65134, 62807,
}
local boosts = nil
local function Boost(id)
    if not boosts then
        boosts = {}
        for i = 1, #BOOST_IDS do
            local x = BOOST_IDS[i]
            boosts[x] = true
            if ns.SpellKey then boosts[ns.SpellKey(x) or x] = true end
        end
    end
    return boosts[id] == true or (ns.SpellKey ~= nil and boosts[ns.SpellKey(id) or 0] == true)
end
local CURVE_PTS = 120
local SMOOTH_MIN = 5
local Rot = {}
ns.Rotation = Rot
function Rot.Player(s, who)
    for i = 1, #(s and s.players or {}) do
        if s.players[i].name == who then return s.players[i] end
    end
    return nil
end
local function ByAmount(a, b)
    if a.a ~= b.a then return a.a > b.a end
    if (a.n or 0) ~= (b.n or 0) then return (a.n or 0) > (b.n or 0) end
    if (a.src or "") ~= (b.src or "") then return (a.src or "") < (b.src or "") end
    return a.label < b.label
end
function Rot.Step(dur)
    return max(STEP_MIN, ceil(dur / POINTS_MAX))
end
function Rot.Curve(sec, dur, step)
    local out = {}
    local n = max(1, ceil(dur / step))
    for k = 1, n do
        local sum = 0
        local s0 = (k - 1) * step
        for i = s0 + 1, s0 + step do sum = sum + ((sec and sec[i]) or 0) end
        local span = k == n and max(1, dur - s0) or step
        out[k] = sum / span
    end
    return out
end
local function CastsBy(casts, cuts, from, dur, cutItem)
    local by = {}
    local function Take(it, cut)
        local t = (it.start or it.t or 0) - from
        if it.kind == "cast" and it.label and t >= -PRE_MAX and t <= dur then
            local e = by[it.label]
            if not e then
                e = { label = it.label, id = tonumber(it.id), t = {}, items = {}, n = 0 }
                by[it.label] = e
            end
            e.items[#e.items + 1] = it
            if cut then cutItem[it] = true else e.n = e.n + 1 end
        end
    end
    for i = 1, #(casts or {}) do Take(casts[i], false) end
    for i = 1, #(cuts or {}) do Take(cuts[i], true) end
    for _, e in pairs(by) do
        tsort(e.items, function(a, b)
            local ta, tb = a.start or a.t, b.start or b.t
            if ta ~= tb then return ta < tb end
            return a.t < b.t
        end)
        for k = 1, #e.items do e.t[k] = (e.items[k].start or e.items[k].t) - from end
    end
    return by
end
local function DealtSum(d)
    return d.da + d.ta
end
local function Lanes(m, p, data, from)
    local lanes, index = {}, {}
    local function Lane(key, label, id)
        local l = index[key]
        if not l then
            l = { key = key, label = label, id = id, casts = {}, items = {}, n = 0, a = 0, share = 0 }
            index[key] = l
            lanes[#lanes + 1] = l
        end
        if not l.id and id then l.id = id end
        return l
    end
    local by = m.heal_role and (p and p.healBy) or (p and p.dmgBy)
    for key, r in pairs(by or {}) do
        if key ~= "#rest" and r.a > 0 then
            local l = Lane(key, key == ns.Totals.MELEE_KEY and ns.T("sum.ab.melee") or key, r.id)
            l.a, l.ab = r.a, r
        end
    end
    local dealt = data and data.dealt
    for key, d in pairs(dealt or {}) do
        if not m.heal_role then
            local l = index[key]
            if not l and DealtSum(d) > 0 and not p then
                l = Lane(key, d.swing and ns.T("sum.ab.melee") or key, d.id)
                l.a = DealtSum(d)
            end
            if l then l.d = d end
        end
    end
    if not m.heal_role and p then
        for name, r in pairs(p.petBy or {}) do
            if r.a > 0 then
                local key = "@" .. name
                local l = Lane(key, format(ns.T("sum.ab.petof"), name), nil)
                l.a, l.pet = l.a + r.a, name
            end
        end
    end
    local first = 0
    m.cutItem = {}
    for label, e in pairs(CastsBy(data and data.casts, data and data.cuts, from, m.dur, m.cutItem)) do
        local l = Lane(label, label, e.id)
        l.casts, l.items, l.n = e.t, e.items, e.n
        if e.t[1] and e.t[1] < first then first = e.t[1] end
        local c = e.id and ((ns.consumeCast and ns.consumeCast[e.id]) or (ns.consumeGen and ns.consumeGen[e.id]))
        if c and l.a == 0 then
            l.label = ns.ConsumableName(c.id, e.id, c.item)
            l.item = c.id
        end
    end
    local sum = 0
    for i = 1, #lanes do sum = sum + lanes[i].a end
    for i = 1, #lanes do lanes[i].share = sum > 0 and lanes[i].a / sum or 0 end
    tsort(lanes, ByAmount)
    m.lanes = lanes
    m.pre = first < 0 and math.min(PRE_MAX, ceil(-first + PRE_PAD)) or 0
end
local function Group(list, heal)
    local rows, index = {}, {}
    for i = 1, #(list or {}) do
        local it = list[i]
        local key = tostring(it.src or "") .. "\001" .. tostring(it.label)
        local r = index[key]
        if not r then
            r = { label = tostring(it.label), id = tonumber(it.id), src = it.src, a = 0, n = 0, over = 0, top = 0,
                  absorbed = 0, miss = 0 }
            index[key] = r
            rows[#rows + 1] = r
        end
        local amount = it.amount or 0
        if heal then
            local eff = max(0, amount - (it.over or 0))
            r.a, r.over, r.n = r.a + eff, r.over + (it.over or 0), r.n + 1
        elseif it.miss then
            r.miss = r.miss + 1
            r.absorbed = r.absorbed + (it.absorbed or 0)
        else
            r.a, r.n = r.a + amount, r.n + 1
            r.absorbed = r.absorbed + (it.absorbed or 0)
            if amount > r.top then r.top = amount end
        end
    end
    local out = {}
    for i = 1, #rows do
        if rows[i].a > 0 or (rows[i].miss or 0) > 0 or (rows[i].absorbed or 0) > 0 then out[#out + 1] = rows[i] end
    end
    tsort(out, ByAmount)
    return out
end
local function HealDone(p)
    local rows = {}
    for key, r in pairs(p and p.healBy or {}) do
        if key ~= "#rest" and r.a > 0 then
            rows[#rows + 1] = { label = key, id = r.id, a = r.a, n = r.n, crit = r.c }
        end
    end
    tsort(rows, ByAmount)
    return rows
end
local function Cons(p)
    local by, out = {}, {}
    for i = 1, #(p and p.cons or {}) do
        local c = p.cons[i]
        local key = tostring(c.id or c.spell or c.item)
        local e = by[key]
        if not e then
            e = { name = ns.ConsumableName and ns.ConsumableName(c.id, c.spell, c.item) or c.item or "?",
                  id = c.id, spell = c.spell, item = c.item, t = {} }
            by[key] = e
            out[#out + 1] = e
        end
        e.t[#e.t + 1] = c.t
    end
    for i = 1, #out do tsort(out[i].t) end
    tsort(out, function(a, b)
        if a.t[1] ~= b.t[1] then return a.t[1] < b.t[1] end
        return a.name < b.name
    end)
    return out
end
local function Merge(list)
    tsort(list, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        return a[2] < b[2]
    end)
    local out = {}
    for i = 1, #list do
        local s, last = list[i], out[#out]
        if last and s[1] <= last[2] then
            if s[2] > last[2] then last[2] = s[2] end
        else
            out[#out + 1] = { s[1], s[2] }
        end
    end
    return out
end
local function Add(list, a, b, lo, hi)
    a, b = max(lo, a), math.min(hi, b)
    if b > a then list[#list + 1] = { a, b } end
end
local function Up(spans)
    local s = 0
    for i = 1, #spans do s = s + spans[i][2] - spans[i][1] end
    return s
end
local function KeyOf(mode, name, guid)
    if mode == "id" then return guid or name or "?" end
    return name or "?"
end
local function Fill(l, dots, from, hi)
    local lo = -PRE_MAX
    local list = {}
    local life = l.id and SUMMON_LIFE[l.id]
    for k = 1, #l.items do
        local it = l.items[k]
        local a = (it.start or it.t) - from
        if it.chan and it.to then
            Add(list, a, it.to - from, lo, hi)
        elseif it.start then
            Add(list, a, it.t - from, lo, hi)
        end
        if life then Add(list, it.t - from, it.t - from + life, lo, hi) end
    end
    for k = 1, #dots do Add(list, dots[k].t - from, (dots[k].to or dots[k].t) - from, lo, hi) end
    return list
end
local function Numbered(keys, nameOf, first)
    local by, out = {}, {}
    for i = 1, #keys do
        local name = nameOf[keys[i]] or "?"
        by[name] = by[name] or {}
        by[name][#by[name] + 1] = keys[i]
    end
    for name, list in pairs(by) do
        tsort(list, function(a, b)
            if first[a] ~= first[b] then return first[a] < first[b] end
            return a < b
        end)
        for i = 1, #list do out[list[i]] = #list > 1 and format("%s %d", name, i) or name end
    end
    return out
end
local function Split(m, l, dots, hits, dealtTo, from, mode)
    local rowOf = {}
    if mode == "one" or l.proc or l.pet or #dots == 0 or #l.items == 0 then return nil, rowOf end
    local up, boss, cast, nameOf, first = {}, {}, {}, {}, {}
    for k = 1, #dots do
        local d = dots[k]
        local key = KeyOf(mode, d.dst, d.dstId)
        up[key] = (up[key] or 0) + max(0, math.min(m.dur, (d.to or d.t) - from) - max(-PRE_MAX, d.t - from))
        nameOf[key] = d.dst or "?"
        if not first[key] or d.t < first[key] then first[key] = d.t end
        if d.dstBoss then boss[key] = true end
    end
    for k = 1, #l.items do
        local it = l.items[k]
        local key = it.dst and KeyOf(mode, it.dst, it.dstId)
        if key and up[key] then cast[key] = true end
        if key and it.dstBoss then boss[key] = true end
    end
    local keys = {}
    for key in pairs(cast) do keys[#keys + 1] = key end
    if #keys < 2 then return nil, rowOf end
    tsort(keys, function(a, b)
        if (boss[a] or false) ~= (boss[b] or false) then return boss[a] == true end
        if up[a] ~= up[b] then return up[a] > up[b] end
        return a < b
    end)
    local label = mode == "id" and Numbered(keys, nameOf, first) or nameOf
    l.target, l.targetBoss = label[keys[1]], boss[keys[1]] or nil
    local cap = mode == "id" and SUB_MAX_ID or SUB_MAX
    local subs = {}
    for k = 2, #keys do
        local key = keys[k]
        local n = math.min(#subs + 1, cap)
        local s = subs[n]
        if not s then
            s = { key = l.key .. ">" .. key, label = label[key], id = l.id, item = l.item, sub = true, casts = {},
                  items = {}, dots = {}, n = 0, a = 0, share = 0, count = 0 }
            subs[n] = s
        elseif n == cap then
            s.key, s.rest = l.key .. ">#rest", true
        end
        s.count = s.count + 1
        rowOf[key] = s
    end
    if hits then
        for i = 1, #hits do
            local s = rowOf[KeyOf(mode, hits[i].d, hits[i].g)]
            if s then s.a = s.a + hits[i].a end
        end
    elseif mode == "name" then
        for name, s in pairs(rowOf) do
            local r = dealtTo and dealtTo[name] and dealtTo[name][l.key]
            if r then s.a = s.a + r.a end
        end
    end
    local items, casts = {}, {}
    for k = 1, #l.items do
        local it = l.items[k]
        local s = it.dst and rowOf[KeyOf(mode, it.dst, it.dstId)]
        if s then
            s.items[#s.items + 1] = it
            s.casts[#s.casts + 1] = l.casts[k]
            if not m.cutItem[it] then s.n = s.n + 1 end
        else
            items[#items + 1] = it
            casts[#casts + 1] = l.casts[k]
        end
    end
    for k = 1, #dots do
        local s = rowOf[KeyOf(mode, dots[k].dst, dots[k].dstId)]
        if s then s.dots[#s.dots + 1] = dots[k] end
    end
    l.items, l.casts = items, casts
    for j = 1, #subs do
        local s = subs[j]
        s.share = l.a > 0 and s.a / l.a or 0
        if s.rest then s.label = format(ns.T("rot.sub.more"), s.count) end
        s.title = format("%s: %s", l.label, s.label)
    end
    return subs, rowOf
end
local function Ticks(spans, hits, from, keep)
    local out, j = {}, 1
    for i = 1, #(hits or {}) do
        local h = hits[i]
        local t = h.t - from
        while spans[j] and spans[j][2] + TICK_TAIL < t do j = j + 1 end
        local s = spans[j]
        if not s then break end
        if t >= s[1] - TICK_EARLY and keep(h) then out[#out + 1] = { t = t, a = h.a, c = h.c, d = h.d } end
    end
    return out
end
local function Spans(m, data, from, mode)
    local lo, hi = -PRE_MAX, m.dur
    local mine, applied, used = {}, {}, {}
    for i = 1, #(data and data.auras or {}) do
        local a = data.auras[i]
        if a.kind == "buff" and a.src == m.who then
            mine[a.label] = mine[a.label] or {}
            mine[a.label][#mine[a.label] + 1] = a
        end
    end
    for i = 1, #(data and data.applied or {}) do
        local a = data.applied[i]
        applied[a.label] = applied[a.label] or {}
        applied[a.label][#applied[a.label] + 1] = a
    end
    local spellHits = data and data.spellHits or {}
    for i = 1, #m.lanes do
        local l = m.lanes[i]
        local dots, hits = applied[l.key] or {}, spellHits[l.key]
        local subs, rowOf = Split(m, l, dots, hits, data and data.dealtTo, from, mode)
        local main = {}
        for k = 1, #dots do
            if not rowOf[KeyOf(mode, dots[k].dst, dots[k].dstId)] then main[#main + 1] = dots[k] end
        end
        local list = Fill(l, main, from, hi)
        local own = mine[l.key]
        if own and #l.items > 0 then
            used[l.key] = true
            for k = 1, #own do Add(list, own[k].t - from, (own[k].to or own[k].t) - from, lo, hi) end
        end
        l.spans = Merge(list)
        l.up = Up(l.spans)
        l.ticks = Ticks(l.spans, hits, from, function(h) return rowOf[KeyOf(mode, h.d, h.g)] == nil end)
        for k = 1, #(subs or {}) do
            local s = subs[k]
            s.spans = Merge(Fill(s, s.dots, from, hi))
            s.dots = nil
            s.up = Up(s.spans)
            s.ticks = Ticks(s.spans, hits, from, function(h) return rowOf[KeyOf(mode, h.d, h.g)] == s end)
        end
        l.subs = subs
    end
    return used
end
function Rot.ChanTicks(id, label)
    local n = CHAN_TICKS[tonumber(id) or 0]
    if n then return n end
    if not chanByName then
        chanByName = {}
        for k, v in pairs(CHAN_TICKS) do
            local name = GetSpellInfo and GetSpellInfo(k)
            if name then chanByName[name] = v end
        end
    end
    return chanByName[label or ""]
end
function Rot.ChanDone(m, it)
    local hits = m.hits and m.hits[it.label] or {}
    local a, b = it.t - TICK_EARLY, (it.to or it.t) + TICK_TAIL
    local done, last = 0, nil
    for i = 1, #hits do
        local t = hits[i].t
        if t > b then break end
        if t >= a and (not last or t - last > TICK_SAME) then
            done = done + 1
            last = t
        end
    end
    return done, Rot.ChanTicks(it.id, it.label)
end
local function Procs(m, data, from, used)
    local lo, hi = -PRE_MAX, m.dur
    local by, list = {}, {}
    for i = 1, #(data and data.auras or {}) do
        local a = data.auras[i]
        local id = tonumber(a.id) or 0
        local boost = LUST[id] or Boost(id)
        local mine = a.src == m.who and a.kind == "buff" and ns.recProcs ~= nil and ns.recProcs[id] ~= nil
        if (boost or mine) and not (used[a.label] and a.src == m.who)
            and (a.to or a.t) - from > lo and a.t - from < hi then
            local e = by[a.label]
            if not e then
                e = { key = "fx:" .. a.label, label = a.label, id = tonumber(a.id), casts = {}, items = {}, n = 0, a = 0,
                      share = 0, spans = {}, proc = true, src = a.src }
                by[a.label] = e
                list[#list + 1] = e
            end
            Add(e.spans, a.t - from, (a.to or a.t) - from, lo, hi)
            e.casts[#e.casts + 1] = max(lo, a.t - from)
        end
    end
    local out = {}
    for i = 1, #list do
        local e = list[i]
        e.spans = Merge(e.spans)
        tsort(e.casts)
        e.n, e.up = #e.casts, Up(e.spans)
        e.share = e.up / max(1, m.dur)
        if not (e.n <= 1 and e.share >= STATIC) then out[#out + 1] = e end
    end
    tsort(out, function(a, b)
        if a.up ~= b.up then return a.up > b.up end
        return a.label < b.label
    end)
    m.procs = out
end
local function Own(m, data, from)
    local out = {}
    m.own = out
    local defs, snap = ns.ownBuffs, data and data.snap
    if not (defs and snap and next(snap)) then return end
    local groups = {}
    for i = 1, #(defs.all or {}) do groups[#groups + 1] = defs.all[i] end
    for i = 1, #(m.class and defs[m.class] or {}) do groups[#groups + 1] = defs[m.class][i] end
    local dur = m.dur
    for g = 1, #groups do
        local def = groups[g]
        local known, had, names = false, false, {}
        for k = 1, #def do
            if snap[def[k]] ~= nil then known = true end
            if snap[def[k]] then had = true end
            names[ns.SpellName(def[k])] = def[k]
        end
        if known and (not def.tree or def.tree == m.tree) then
            local spans, casts, id = {}, {}, nil
            for i = 1, #(data.auras or {}) do
                local a = data.auras[i]
                if names[a.label] and a.kind == "buff" and (a.src == m.who or a.snap) then
                    Add(spans, a.snap and 0 or a.t - from, (a.to or a.t) - from, 0, dur)
                    if not a.snap and a.t - from > 0 then casts[#casts + 1] = a.t - from end
                    id = id or tonumber(a.id)
                end
            end
            spans = Merge(spans)
            local miss, at = {}, 0
            for i = 1, #spans do
                if spans[i][1] - at >= MISS_MIN then Add(miss, at, spans[i][1], 0, dur) end
                at = max(at, spans[i][2])
            end
            if dur - at >= MISS_MIN then Add(miss, at, dur, 0, dur) end
            id = id or def[1]
            local up = Up(spans)
            tsort(casts)
            out[#out + 1] = { key = "own:" .. ns.SpellName(def[1]), label = ns.SpellName(id), id = id, casts = casts, items = {}, n = #casts,
                              a = 0, share = up / max(1, dur), up = up, spans = spans, miss = miss, proc = true, own = true,
                              pull = had }
        end
    end
end
function Rot.Avg(sec, t, w, dur)
    if not sec then return 0 end
    local a, b = t - w / 2, t + w / 2
    local s = 0
    for i = max(1, floor(a) + 1), math.min(ceil(dur), ceil(b)) do
        local x0, x1 = max(a, i - 1), math.min(b, i)
        if x1 > x0 then s = s + (sec[i] or 0) * (x1 - x0) end
    end
    return s / w
end
function Rot.Smooth(total)
    return max(SMOOTH_MIN, 2 * ceil(total / CURVE_PTS))
end
function Rot.Window(sec, t0, len, dur, w)
    local step = max(1, ceil(len / CURVE_PTS))
    local k0 = ceil(t0 / step)
    local k1 = max(k0 + 1, floor((t0 + len) / step))
    local list = {}
    for k = k0, k1 do list[#list + 1] = Rot.Avg(sec, k * step, w, dur) end
    return list, k0 * step - step / 2, step
end
function Rot.Peak(sec, lo, dur, w)
    local peak = 0
    for t = ceil(lo), floor(dur) do peak = max(peak, Rot.Avg(sec, t, w, dur)) end
    return peak
end
function Rot.BusySec(data, class, from, dur)
    local CG = ns.CastGcd
    if not (data and data.casts and CG and CG.Plan) then return nil end
    local on = CG.Plan(data.casts, data.cuts, class, data.auras).on
    if #on == 0 then return nil end
    local out = {}
    local function Take(a, b)
        a, b = max(0, a - from), math.min(dur, b - from)
        for k = floor(a) + 1, ceil(b) do
            local x = math.min(b, k) - max(a, k - 1)
            if x > 0 then out[k] = math.min(1, (out[k] or 0) + x) end
        end
    end
    local ca, cb
    for i = 1, #on do
        local slot = on[i]
        local a, b = slot.at, slot.at + max(slot.gcd, slot.dur)
        if cb and a <= cb then
            if b > cb then cb = b end
        else
            if cb then Take(ca, cb) end
            ca, cb = a, b
        end
    end
    if cb then Take(ca, cb) end
    return out
end
function Rot.Ratio(part, all, t0, len, dur, w)
    local a, from, step = Rot.Window(part, t0, len, dur, w)
    local b = Rot.Window(all, t0, len, dur, w)
    for k = 1, #a do a[k] = b[k] * w >= 1 and 100 * a[k] / b[k] or 0 end
    return a, from, step
end
local function Lust(data, from)
    local out = {}
    for i = 1, #(data and data.auras or {}) do
        local a = data.auras[i]
        if LUST[tonumber(a.id) or 0] then out[#out + 1] = a.t - from end
    end
    tsort(out)
    return out
end
function Rot.Model(fight, who, data, s, mode)
    local p = Rot.Player(s, who)
    local dur = max(1, (fight.to or 0) - (fight.from or 0))
    local info = fight.players and fight.players[who]
    local m = {
        who = who, class = (p and p.class) or (type(info) == "table" and info.class) or nil,
        role = p and p.role, tree = p and p.treeBy and not p.treeClash and p.tree or nil,
        dur = dur, deaths = p and p.deaths or #(data and data.deaths or {}),
        dmg = p and p.dmg or (data and data.dmgDone) or 0,
        heal = p and p.heal or (data and data.healDone) or 0,
        raw = data ~= nil, p = p, hits = data and data.spellHits,
    }
    m.heal_role = m.role == "heal"
    m.step = Rot.Step(dur)
    m.dps = Rot.Curve(data and data.dmgSec, dur, m.step)
    m.hps = Rot.Curve(data and data.healSec, dur, m.step)
    m.cons = Cons(p)
    m.lust = Lust(data, fight.from)
    m.busySec = Rot.BusySec(data, m.class, fight.from, dur)
    Lanes(m, p, data, fight.from)
    Procs(m, data, fight.from, Spans(m, data, fight.from, mode or "name"))
    Own(m, data, fight.from)
    m.healDone = HealDone(p)
    m.healIn = Group(data and data.healed, true)
    m.taken = Group(data and data.taken, false)
    return m
end
function Rot.At(m, t)
    local k = max(1, math.min(#m.dps, floor(t / m.step) + 1))
    return k, m.dps[k] or 0, m.hps[k] or 0
end
