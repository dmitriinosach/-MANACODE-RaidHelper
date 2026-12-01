local _, ns = ...
local Waste = {}
ns.Waste = Waste
local SPLASH_WINDOW = 0.1
local GRACE = 3
local AUTO_SHOT = 75
local VALKYR_GRACE = 4
local NO_GUID = "0x0000000000000000"
local SUBS = { SPELL_AURA_APPLIED = true, SPELL_AURA_REFRESH = true, SPELL_AURA_APPLIED_DOSE = true,
               SPELL_AURA_REMOVED = true }
local CASTS = { SPELL_CAST_START = true, SPELL_CAST_SUCCESS = true }
local nukes
local splashes
local areas
function Waste.Begin(s, fight)
    local st
    for i = 1, s.own do
        local bd = s.badges[i]
        if bd.kind == "waste" then
            st = st or { s = s, from = fight.from, boss = fight.boss, cfgs = {}, tk = {}, watch = {}, armed = false, emp = {}, lost = {},
                         casts = {}, applied = {}, splash = {}, who = {}, raw = {}, subs = SUBS, castSubs = CASTS,
                         good = {}, bad = {}, fdmg = {} }
            local c = { i = i, phase = bd.phase, useful = bd.useful, splash = bd.splashBad == true }
            local names = bd.names or (bd.useful and s.useful and s.useful.def.names) or {}
            for k = 1, #names do
                local key = ns.NpcKeyOf(names[k])
                if key then
                    st.tk[key] = c
                    st.watch[key] = true
                end
            end
            if bd.auras then
                c.auras = {}
                for npc, aura in pairs(bd.auras) do
                    local key = ns.NpcKeyOf(npc)
                    if key then c.auras[key] = ns.SpellKey(aura) end
                end
            end
            st.cfgs[#st.cfgs + 1] = c
            st.raw[i] = {}
            st.bad[i] = {}
        end
    end
    if st and not nukes then
        nukes, splashes, areas = ns.IdSet(ns.wasteNukes), ns.IdSet(ns.wasteSplash), ns.IdSet(ns.wasteArea)
    end
    return st
end
local function Idle(st, c, ts, guid, tkey)
    if c.phase then
        local tr = st.s.track
        if not tr or tr.key ~= c.phase then return false end
    end
    if c.auras and c.auras[tkey] then
        if not st.armed or st.emp[guid] then return false end
        local lost = st.lost[guid]
        if lost and ts - lost < GRACE then return false end
    end
    if c.useful then
        local b = st.s.useful
        local v = b and b.units[guid]
        if not v or not v.capAt then return false end
        local since = v.freeAt
        if v.doneAt and (not since or v.doneAt < since) then since = v.doneAt end
        return since ~= nil and ts - since >= VALKYR_GRACE
    end
    return true
end
local function Empty(st, ts, guid, key)
    local c = key and st.tk[key]
    return c ~= nil and Idle(st, c, ts, guid, key)
end
function Waste.Cast(st, ts, srcGUID, id, dstGUID)
    if not srcGUID or not id then return end
    local bySrc = st.casts[srcGUID]
    if not bySrc then
        bySrc = {}
        st.casts[srcGUID] = bySrc
    end
    local c = bySrc[id]
    if not c then
        c = {}
        bySrc[id] = c
    end
    if dstGUID == NO_GUID then dstGUID = nil end
    if dstGUID or ts ~= c.t then c.t, c.g = ts, dstGUID or false end
end
local function Aimed(st, srcGUID, id, dstGUID)
    local bySrc = st.casts[srcGUID]
    local c = bySrc and bySrc[id]
    if not c then return false end
    return c.g == false or c.g == dstGUID
end
local function Tally(m, who, id)
    local byWho = m[who]
    if not byWho then
        byWho = {}
        m[who] = byWho
    end
    local x = byWho[id]
    if not x then
        x = { n = 0, amt = 0 }
        byWho[id] = x
    end
    return x
end
function Waste.Aura(st, ts, sub, srcGUID, srcName, who, dstGUID, dstKey, sk, id)
    if not dstGUID or not sk then return end
    local c = dstKey and st.tk[dstKey]
    if c and c.auras and c.auras[dstKey] == sk then
        if sub == "SPELL_AURA_REMOVED" then
            st.emp[dstGUID] = nil
            st.lost[dstGUID] = ts
        else
            st.emp[dstGUID] = true
            st.armed = true
        end
        return
    end
    if not who or srcName ~= who or not srcGUID or not id or sub == "SPELL_AURA_REMOVED" or nukes[id] then return end
    local aimed = Aimed(st, srcGUID, id, dstGUID)
    local count = aimed and c and Idle(st, c, ts, dstGUID, dstKey) or false
    if c then
        local bySrc = st.applied[srcGUID]
        if not bySrc then
            bySrc = {}
            st.applied[srcGUID] = bySrc
        end
        local byDst = bySrc[dstGUID]
        if not byDst then
            byDst = {}
            bySrc[dstGUID] = byDst
        end
        byDst[id] = count
    end
    if not aimed or sub == "SPELL_AURA_APPLIED_DOSE" then return end
    local x = count and Tally(st.bad[c.i], who, id) or Tally(st.good, who, id)
    x.n = x.n + 1
end
local function TargetAb(r, tn, key, amt, id)
    local m = r.tab[tn]
    if not m then
        m = {}
        r.tab[tn] = m
    end
    local a = m[key]
    if not a then
        a = { a = 0, n = 0, id = id }
        m[key] = a
    end
    a.a, a.n = a.a + amt, a.n + 1
end
local function Credit(st, who, c, kind, ts, tn, key, amt, id)
    local by = st.raw[c.i]
    local parts = by[who]
    if not parts then
        parts = {}
        by[who] = parts
    end
    local r = parts[kind]
    if not r then
        r = { amount = 0, hits = 0, first = ts, tgt = {}, tab = {} }
        parts[kind] = r
    end
    r.amount = r.amount + amt
    r.hits = r.hits + 1
    if ts < r.first then r.first = ts end
    r.tgt[tn] = (r.tgt[tn] or 0) + amt
    TargetAb(r, tn, key, amt, id)
end
local function TargetName(st, c, guid, key, name)
    local tn = name or "?"
    if c.useful then
        local v = st.s.useful and st.s.useful.units[guid]
        return string.format(ns.T(v and v.done and "sum.k.waste.low" or "sum.k.waste.free"), tn)
    end
    if c.auras and c.auras[key] then return string.format(ns.T("sum.k.waste.off"), tn) end
    return tn
end
local function SplashEnd(st, srcGUID, e)
    if e.ok and e.amt > 0 and e.cfg then
        Credit(st, st.who[srcGUID], e.cfg, "splash", e.t, e.tn, e.key, e.amt, e.id)
    end
    e.ok, e.amt, e.cfg = false, 0, nil
end
function Waste.Hit(st, who, ts, srcGUID, srcName, srcKey, dstGUID, dstKey, dstName, sk, spell, amount, dot, swing, id)
    if not srcGUID or not dstGUID or srcName ~= who or swing or not id then return end
    local c = dstKey and st.tk[dstKey]
    if not dot and id ~= AUTO_SHOT and not areas[id] and not splashes[id] and not Empty(st, ts, dstGUID, dstKey) then
        local m = st.fdmg[who]
        if not m then
            m = {}
            st.fdmg[who] = m
        end
        local x = m[id]
        if not x then
            x = { n = 0, amt = 0 }
            m[id] = x
        end
        x.n, x.amt = x.n + 1, x.amt + amount
    end
    if dot then
        local bySrc = c and st.applied[srcGUID]
        local byDst = bySrc and bySrc[dstGUID]
        if byDst and byDst[id] then
            Credit(st, who, c, "dot", ts, TargetName(st, c, dstGUID, dstKey, dstName),
                ns.SummaryAcc.AbKey(st.s, swing, srcName, who, spell, srcKey), amount, id)
            local x = Tally(st.bad[c.i], who, id)
            x.amt = x.amt + amount
        else
            local m = st.good[who]
            local x = m and m[id]
            if x then x.amt = x.amt + amount end
        end
        return
    end
    if areas[id] then
        if c and c.splash and Idle(st, c, ts, dstGUID, dstKey) then
            Credit(st, who, c, "splash", ts, TargetName(st, c, dstGUID, dstKey, dstName),
                ns.SummaryAcc.AbKey(st.s, swing, srcName, who, spell, srcKey), amount, id)
        end
        return
    end
    if not splashes[id] then return end
    st.who[srcGUID] = who
    local e = st.splash[srcGUID]
    if not e then
        e = { t = ts, ok = false, amt = 0 }
        st.splash[srcGUID] = e
    elseif ts - e.t > SPLASH_WINDOW then
        SplashEnd(st, srcGUID, e)
        e.t = ts
    end
    if not Empty(st, ts, dstGUID, dstKey) then
        e.ok = true
    elseif c.splash then
        e.amt = e.amt + amount
        e.cfg, e.tn, e.id = c, TargetName(st, c, dstGUID, dstKey, dstName), id
        e.key = ns.SummaryAcc.AbKey(st.s, swing, srcName, who, spell, srcKey)
    end
end
local function MergeTab(a, b)
    for tn, m in pairs(b) do
        local to = a[tn]
        if not to then
            to = {}
            a[tn] = to
        end
        for key, r in pairs(m) do
            local x = to[key]
            if not x then
                to[key] = { a = r.a, n = r.n, id = r.id }
            else
                x.a, x.n = x.a + r.a, x.n + r.n
            end
        end
    end
end
local function Counted(p, parts)
    if p.role == "tank" then return nil, nil end
    if ns.IsMelee(p) == true then return parts.splash, nil end
    return parts.dot, parts.splash
end
local function Put(s, block, b, c, who, r, from)
    if not r or r.amount <= 0 then return end
    local first = math.floor((r.first - from) * 10 + 0.5) / 10
    b.n, b.hits, b.amount = 1, b.hits + r.hits, b.amount + r.amount
    if not b.times[1] or first < b.times[1] then b.times[1] = first end
    b.tgt, b.tab = b.tgt or {}, b.tab or {}
    for tn, a in pairs(r.tgt) do b.tgt[tn] = (b.tgt[tn] or 0) + a end
    MergeTab(b.tab, r.tab)
    s.icons[c.i] = s.badges[c.i].id
    if not block then return end
    block.total = block.total + r.amount
    block.by[who] = (block.by[who] or 0) + r.amount
    local sp = block.split[who] or {}
    block.split[who] = sp
    for tn, a in pairs(r.tgt) do sp[tn] = (sp[tn] or 0) + a end
    block.tab = block.tab or {}
    block.tab[who] = block.tab[who] or {}
    MergeTab(block.tab[who], r.tab)
end
local function RaidAvg(st)
    local sum = {}
    for _, m in pairs(st.good) do
        for id, x in pairs(m) do
            local r = sum[id]
            if not r then
                r = { n = 0, amt = 0 }
                sum[id] = r
            end
            r.n, r.amt = r.n + x.n, r.amt + x.amt
        end
    end
    local out = {}
    for id, r in pairs(sum) do
        if r.n > 0 and r.amt > 0 then out[id] = r.amt / r.n end
    end
    return out
end
local FILL_MIN = 3
local function PerGcd(st, who)
    local best, bn = nil, 0
    for id, x in pairs(st.fdmg[who] or {}) do
        if x.n >= FILL_MIN and (x.n > bn or (x.n == bn and best and id < best)) then best, bn = id, x.n end
    end
    if not best then return nil end
    local x = st.fdmg[who][best]
    if x.amt <= 0 then return nil end
    return x.amt / x.n * ((ns.wasteGcd and ns.wasteGcd[best]) or 1)
end
local function GcdOf(st)
    local own, byClass = {}, {}
    for who, p in pairs(st.s.byName) do
        local v = PerGcd(st, who)
        own[who] = v
        if v and p.class then
            local c = byClass[p.class] or { n = 0, sum = 0 }
            byClass[p.class] = c
            c.n, c.sum = c.n + 1, c.sum + v
        end
    end
    return function(who, class)
        if own[who] then return own[who] end
        local c = class and byClass[class]
        return c and c.sum / c.n or nil
    end
end
local function Lost(st, c, who, raid, gcd)
    local lost, casts = 0, 0
    local own = st.good[who]
    for id, x in pairs(st.bad[c.i][who] or {}) do
        local avg = gcd
        if not avg then
            local g = own and own[id]
            avg = (g and g.n > 0 and g.amt > 0) and g.amt / g.n or raid[id] or (x.n > 0 and x.amt / x.n) or 0
        end
        lost, casts = lost + x.n * avg, casts + x.n
    end
    return math.floor(lost + 0.5), casts
end
function Waste.Finish(st)
    for guid, e in pairs(st.splash) do SplashEnd(st, guid, e) end
    local s = st.s
    local block
    for i = 1, #s.blocks do
        if s.blocks[i].def.kind == "waste" then block = s.blocks[i] end
    end
    local raid = RaidAvg(st)
    local gcdOf = GcdOf(st)
    for k = 1, #st.cfgs do
        local c = st.cfgs[k]
        local skip = c.useful and (not s.useful or s.useful.rule ~= "hold")
        for who, parts in pairs(st.raw[c.i]) do
            local p = s.byName[who]
            if p and not skip then
                local a, b = Counted(p, parts)
                local bs = p.badges[c.i]
                Put(s, block, bs, c, who, a, st.from)
                Put(s, block, bs, c, who, b, st.from)
                if bs.n > 0 and p.goodDmg and not c.useful and not ns.Totals.BossOnly(st.boss) then
                    local cut = (a and a.amount or 0) + (b and b.amount or 0)
                    cut = math.min(cut, p.goodDmg)
                    p.goodDmg, s.goodDmg = p.goodDmg - cut, s.goodDmg - cut
                end
                if bs.n > 0 then
                    local lost, casts = 0, 0
                    if a and a == parts.dot then lost, casts = Lost(st, c, who, raid, gcdOf(who, p.class)) end
                    local sp = parts.splash
                    if sp and (a == sp or b == sp) then lost = lost + sp.amount end
                    bs.lost, bs.casts = lost, casts > 0 and casts or nil
                    if block then
                        block.lost = block.lost or {}
                        block.lost[who] = (block.lost[who] or 0) + lost
                        block.casts = block.casts or {}
                        block.casts[who] = (block.casts[who] or 0) + casts
                        block.lostTotal = (block.lostTotal or 0) + lost
                    end
                end
            end
        end
    end
end
function Waste.LostOf(s, p)
    local sum = 0
    for i = 1, s.own or 0 do
        local b = p.badges and p.badges[i]
        if s.badges[i].kind == "waste" and b and b.n > 0 then sum = sum + (b.lost or b.amount) end
    end
    return sum
end
function Waste.Of(s, p)
    local sum, first = 0, nil
    for i = 1, s.own or 0 do
        local bd = s.badges[i]
        local b = p.badges and p.badges[i]
        if bd.kind == "waste" and b and b.n > 0 then
            sum = sum + b.amount
            local t = b.times[1]
            if t and (not first or t < first) then first = t end
        end
    end
    return sum, first
end
