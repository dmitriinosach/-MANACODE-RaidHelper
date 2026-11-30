local _, ns = ...
local floor = math.floor
local max = math.max
local min = math.min
local tonumber = tonumber
local band = bit.band
local F_PLAYER = 0x400
local F_HOSTILE = 0x40
local MERGE = 0.4
local LIFE = 2.5
local LIMIT = 60000
local SMALL = 2000
local TIP = 20
local CAP = 24
local CAST_MAX = 10
local CAST_GUESS = 2
local CAST_LIMIT = 2000
local SPAWN_JOIN = 1
local SPAWN_LIMIT = 400
local FO = { MERGE = MERGE, LIFE = LIFE, TIP = TIP, CAP = CAP, LIMIT = LIMIT, SMALL = SMALL }
ns.ReplayFoes = FO
local DMG = { SWING_DAMAGE = true, SPELL_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true, RANGE_DAMAGE = true }
local HEAL = { SPELL_HEAL = true, SPELL_PERIODIC_HEAL = true }
FO.SUBS = {}
for sub in pairs(DMG) do FO.SUBS[sub] = true end
for sub in pairs(HEAL) do FO.SUBS[sub] = true end
function FO.New(scene)
    local fight = scene.fight
    local adds = {}
    local D = ns.replayData
    for id, icon in pairs(D and D.adds or {}) do
        if icon then adds[ns.NpcKeyOf(id)] = icon end
    end
    return { names = ns.Replay.ByK(scene), from = fight.from,
             hits = {}, name = {}, boss = {}, bossSeen = {}, bosses = ns.Index.BossKeys(fight), dmg = {}, heal = {},
             n = 0, adds = adds, seen = {}, open = {}, gc = {}, nCast = 0, bcF = {}, bcT = {}, bcI = {}, spT = {}, spI = {}, spN = {} }
end
local castTime = {}
function FO.CastTime(id)
    local v = castTime[id]
    if v then return v end
    local ms = tonumber((select(7, GetSpellInfo(id))))
    v = ms and ms > 0 and ms / 1000 or CAST_GUESS
    castTime[id] = v
    return v
end
function FO.Cast(c, ts, sub, srcGUID, sk, id, boss)
    if not (srcGUID and sk) then return end
    local o = c.open[srcGUID]
    if sub == "SPELL_CAST_START" then
        if c.nCast >= CAST_LIMIT then return end
        c.nCast = c.nCast + 1
        local to = ts + FO.CastTime(id or 0)
        local l = c.gc[srcGUID]
        if not l then
            l = { F = {}, T = {}, I = {} }
            c.gc[srcGUID] = l
        end
        local m = #l.F + 1
        l.F[m], l.T[m], l.I[m] = ts, to, id or 0
        local n
        if boss then
            n = #c.bcF + 1
            c.bcF[n], c.bcT[n], c.bcI[n] = ts, to, id or 0
        end
        c.open[srcGUID] = { t = ts, sk = sk, n = n, l = l, m = m }
        return
    end
    if not o or o.sk ~= sk then return end
    c.open[srcGUID] = nil
    if ts > o.t and ts - o.t <= CAST_MAX then
        if o.n then c.bcT[o.n] = ts end
        o.l.T[o.m] = ts
    end
end
function FO.Seen(c, ts, guid, key)
    if not guid or c.seen[guid] then return end
    c.seen[guid] = true
    local T = c.spT
    local n = #T
    if n > 0 and ts - T[n] <= SPAWN_JOIN and c.spI[n] == c.adds[key] then
        c.spN[n] = c.spN[n] + 1
        return
    end
    if n >= SPAWN_LIMIT then return end
    T[n + 1], c.spI[n + 1], c.spN[n + 1] = ts, c.adds[key], 1
end
local function Feed(map, k, ts, a, id, kind)
    local l = map[k]
    if not l then
        l = { T = {}, A = {}, P = {}, W = {}, I = {}, M = {}, IP = {}, MP = {}, MW = {}, i = 1 }
        map[k] = l
    end
    local n = #l.T
    if not (n > 0 and ts - l.T[n] <= MERGE) then
        n = n + 1
        l.T[n], l.A[n], l.P[n], l.W[n], l.I[n], l.M[n], l.IP[n], l.MP[n], l.MW[n] = ts, 0, 0, 0, 0, 0, 0, 0, 0
    end
    l.A[n] = l.A[n] + a
    if kind == 1 then
        l.P[n] = l.P[n] + a
        if a > l.MP[n] then l.IP[n], l.MP[n] = id, a end
    elseif kind == 2 then
        l.W[n] = l.W[n] + a
        if a > l.MW[n] then l.MW[n] = a end
    elseif a > l.M[n] then
        l.I[n], l.M[n] = id, a
    end
end
function FO.Event(c, ts, sub, src, dstGUID, dst, dstFlags, a1, a4, a5, dstKey)
    if HEAL[sub] then
        local k = dst and c.names[dst]
        if not k then return end
        local a = (tonumber(a4) or 0) - (tonumber(a5) or 0)
        if a > 0 then Feed(c.heal, k, ts, a, tonumber(a1) or 0, sub == "SPELL_PERIODIC_HEAL" and 1 or 0) end
        return
    end
    local swing = sub == "SWING_DAMAGE"
    local a = tonumber(swing and a1 or a4) or 0
    if a <= 0 then return end
    local k = dst and c.names[dst]
    if k then
        Feed(c.dmg, k, ts, a, swing and 0 or (tonumber(a1) or 0), swing and 2 or sub == "SPELL_PERIODIC_DAMAGE" and 1 or 0)
        return
    end
    if not dstGUID or c.n >= LIMIT or not dstFlags or band(dstFlags, F_HOSTILE) == 0
        or band(dstFlags, F_PLAYER) > 0 then
        return
    end
    local l = c.hits[dstGUID]
    if not l then
        l = { T = {}, A = {}, I = {}, S = {}, i = 1 }
        c.hits[dstGUID] = l
        if dst then c.name[dstGUID] = dst end
        if dstKey and c.bosses[dstKey] and not c.bossSeen[dstGUID] then
            c.bossSeen[dstGUID] = true
            c.boss[#c.boss + 1] = dstGUID
        end
    end
    local n = #l.T + 1
    l.T[n], l.A[n], l.I[n], l.S[n] = ts, a, swing and 0 or (tonumber(a1) or 0), src or false
    c.n = c.n + 1
end
function FO.Done(c, L)
    local out = { hits = c.hits, name = c.name, boss = c.boss, dmg = c.dmg, heal = c.heal, from = c.from,
                  n = c.n, gc = c.gc, bcF = c.bcF, bcT = c.bcT, bcI = c.bcI, spT = c.spT, spI = c.spI, spN = c.spN }
    L.foes = out
    return out
end
function FO.Feed(D, k, heal, t, cap, outT, outA, outI, flt)
    local l = D and (heal and D.heal or D.dmg)[k]
    local i = l and FO.Seek(l, t) or 0
    local n = 0
    local dot, white, small = flt and flt.dot, flt and flt.white, flt and flt.small or 0
    while i > 0 and n < cap and t - l.T[i] < LIFE do
        local a = l.A[i]
        if dot then a = a - l.P[i] end
        if white then a = a - l.W[i] end
        if a > 0.5 and a >= small then
            n = n + 1
            outT[n], outA[n] = l.T[i], a
            if outI then
                local id, top = l.I[i], l.M[i]
                if not dot and l.MP[i] > top then id, top = l.IP[i], l.MP[i] end
                if not white and l.MW[i] > top then id = 0 end
                outI[n] = id
            end
        end
        i = i - 1
    end
    return n
end
function FO.CastIn(F, T, t)
    if not F or #F == 0 or t < F[1] then return 0 end
    local lo, hi = 1, #F
    while lo < hi do
        local mid = floor((lo + hi + 1) / 2)
        if F[mid] <= t then lo = mid else hi = mid - 1 end
    end
    for i = lo, max(1, lo - 8), -1 do
        if T[i] > t then return i end
    end
    return 0
end
function FO.CastAt(D, t)
    return D and FO.CastIn(D.bcF, D.bcT, t) or 0
end
function FO.CastingAt(D, t)
    return FO.CastAt(D, t) > 0
end
function FO.HpByHits(D, guid, t)
    local l = D and guid and D.hits[guid]
    if not l or #l.A == 0 then return nil end
    local C = l.C
    if not C then
        C = {}
        local s = 0
        for i = 1, #l.A do
            s = s + l.A[i]
            C[i] = s
        end
        l.C = C
    end
    local total = C[#C]
    if total <= 0 then return nil end
    local i = FO.Seek(l, t)
    return max(0, 1 - (i > 0 and C[i] or 0) / total)
end
function FO.Seek(l, t)
    local T = l.T
    local n = #T
    if n == 0 or t < T[1] then return 0 end
    local i = l.i
    if i < 1 or i > n then i = 1 end
    if T[i] <= t and (i == n or T[i + 1] > t) then return i end
    if i < n and T[i + 1] <= t and (i + 1 == n or T[i + 2] > t) then
        l.i = i + 1
        return i + 1
    end
    local lo, hi = 1, n
    while lo < hi do
        local mid = floor((lo + hi + 1) / 2)
        if T[mid] <= t then lo = mid else hi = mid - 1 end
    end
    l.i = lo
    return lo
end
function FO.Recent(D, guids, ng, t, cap, outL, outI, top)
    local n, key = 0, 0
    if not D then return 0, 0 end
    for g = 1, ng do
        local l = D.hits[guids[g]]
        local i = l and FO.Seek(l, t) or 0
        top[g] = i
        key = key + i
    end
    while n < cap do
        local best, bestT = nil, nil
        for g = 1, ng do
            local i = top[g]
            if i > 0 then
                local tt = D.hits[guids[g]].T[i]
                if not bestT or tt > bestT then best, bestT = g, tt end
            end
        end
        if not best then break end
        n = n + 1
        outL[n], outI[n] = D.hits[guids[best]], top[best]
        top[best] = top[best] - 1
    end
    for m = n + 1, #outL do outL[m], outI[m] = nil, nil end
    return n, key
end
function FO.List()
    return { kind = {}, ref = {}, hp = {}, n = 0, more = 0 }
end
local function Put(out, kind, ref, hp)
    if out.n >= CAP then
        out.more = out.more + 1
        return
    end
    local n = out.n + 1
    out.n = n
    out.kind[n], out.ref[n], out.hp[n] = kind, ref, hp or false
end
function FO.Live(scene, t, out)
    out.n, out.more = 0, 0
    local L = scene.layers
    if not L then return 0 end
    local Layers = ns.ReplayLayers
    local bodies = L.bossBodies
    if bodies then
        for i = 1, #bodies do
            local b = bodies[i]
            local hp = Layers.BodyHp(b, t)
            if hp and hp > 0 then Put(out, "body", b, hp) end
        end
    else
        local s = scene.bossState
        if s and s.vis and not s.dead and not (L.bossDied and t >= L.bossDied) then
            Put(out, "boss", s, s.hpOk and s.hp or nil)
        end
    end
    local adds = L.adds
    for i = 1, #adds do
        local a = adds[i]
        if a.from <= t and (a.to or 0) > t and not a.boss then
            local hp = Layers.AddHp(a, t)
            if not hp or hp > 0 then Put(out, "add", a, hp and min(1, hp) or nil) end
        end
    end
    local tombs = L.tombs
    for i = 1, tombs and #tombs or 0 do
        local tb = tombs[i]
        if tb.from <= t and tb.to > t then Put(out, "tomb", tb, select(2, ns.ReplayTomb.Hp(tb, t))) end
    end
    for i = out.n + 1, #out.ref do out.kind[i], out.ref[i], out.hp[i] = nil, nil, nil end
    return out.n
end
