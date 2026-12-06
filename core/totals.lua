local _, ns = ...
local band = bit.band
local max = math.max
local floor = math.floor
local format = string.format
local GLYPH = "|T%s:14:14:0:0:64:64:5:59:5:59|t "
local F_PLAYER = ns.F.PLAYER
local IDLE = 10
local MELEE = 6603
local MELEE_KEY = "#melee"
local TO_KEEP = 8
local Totals = {}
ns.Totals = Totals
Totals.MELEE = MELEE
Totals.MELEE_KEY = MELEE_KEY
Totals.TO_REST = "#rest"
Totals.TO_N = "#n"
function Totals.AbilityLine(out, id, name, amount, total)
    local icon = id and ns.Effects and ns.Effects.IconById(id)
    out[#out + 1] = { kind = "sub", left = (icon and format(GLYPH, icon) or "") .. name, v = amount,
                      right = format(ns.T("sum.ab.share"), ns.Short(amount), floor(amount * 100 / max(1, total) + 0.5)) }
end
function Totals.Begin(byName, owners, pets, fight)
    return { m = ns.Absorbs.New(), byName = byName, owners = owners, pets = pets,
             from = fight.from, to = fight.to, last = fight.from, idle = 0, gaps = {},
             bite = fight.boss == ns.ENC.lanathel and { on = {}, snap = {} } or nil }
end
local BITE = { [70867] = true, [71473] = true, [71532] = true, [71533] = true }
local BITE_OWN = { [70879] = true, [71525] = true, [71530] = true, [71531] = true }
local function BiteAura(b, sub, srcName, dstName, dstGUID, id)
    if not id then return end
    if BITE[id] or BITE_OWN[id] then
        if sub == "SPELL_AURA_REMOVED" then
            b.on[dstName] = nil
        elseif sub == "SPELL_AURA_APPLIED" or sub == "SPELL_AURA_REFRESH" then
            b.on[dstName] = BITE[id] or nil
        end
        return
    end
    if not srcName or not dstGUID or (sub ~= "SPELL_AURA_APPLIED" and sub ~= "SPELL_AURA_REFRESH") then return end
    if not b.on[srcName] and not next(b.snap) then return end
    local key = srcName .. "|" .. dstGUID .. "|" .. id
    if b.on[srcName] then
        b.snap[key] = true
    elseif b.snap[key] then
        b.snap[key] = nil
    end
end
function Totals.Bitten(t, who, srcName, dstGUID, id, periodic, cut)
    local b = t.bite
    if not b or srcName ~= who then return cut end
    if periodic then
        if not (dstGUID and id and next(b.snap) and b.snap[who .. "|" .. dstGUID .. "|" .. id]) then return cut end
    elseif not b.on[who] then
        return cut
    end
    return floor(cut / 2)
end
local function Caster(t, guid, name, flags)
    if name and t.byName[name] and flags and band(flags, F_PLAYER) > 0 then return name end
    local owner = guid and (t.owners[guid] or t.pets[guid])
    if owner and t.byName[owner] then return owner end
    return nil
end
function Totals.Aura(t, ts, sub, srcGUID, srcName, srcFlags, dstName, id, spell, dstGUID)
    if t.bite then BiteAura(t.bite, sub, srcName, dstName, dstGUID, tonumber(id)) end
    if sub ~= "SPELL_AURA_APPLIED" and sub ~= "SPELL_AURA_REFRESH" and sub ~= "SPELL_AURA_REMOVED" then return end
    if not dstName or not t.byName[dstName] then return end
    local sid = tonumber(id)
    if not ns.Absorbs.Known(sid) then return end
    local caster = Caster(t, srcGUID, srcName, srcFlags)
    if not caster then return end
    ns.Absorbs.Aura(t.m, ts, sub == "SPELL_AURA_REMOVED", caster, dstName, sid, type(spell) == "string" and spell or nil)
end
function Totals.Absorbed(t, ts, dstName, school, amount, absorbed)
    if absorbed > 0 then ns.Absorbs.Hit(t.m, ts, dstName, tonumber(school) or 1, amount, absorbed) end
end
function Totals.Healed(t, ts, srcName, dstName, amount)
    if srcName then ns.Absorbs.Heal(t.m, ts, srcName, dstName, tonumber(amount) or 0) end
end
function Totals.Act(t, ts, sub)
    if sub == "SPELL_PERIODIC_DAMAGE" then return end
    t.seen = true
    local gap = ts - t.last
    if gap > IDLE then
        t.idle = t.idle + gap
        local g = t.gaps
        g[#g + 1] = t.last - t.from
        g[#g + 1] = ts - t.from
    end
    if ts > t.last then t.last = ts end
end
local function Row(list, key, id)
    local r = list[key]
    if not r then
        r = { id = id, a = 0, n = 0, c = 0 }
        list[key] = r
    end
    return r
end
function Totals.Damage(p, pet, srcName, swing, id, spell, amount, crit)
    local r
    if pet then
        r = Row(p.petBy, srcName or "?", swing and MELEE or tonumber(id))
        if r.id == MELEE and not swing then r.id = tonumber(id) end
    elseif swing then
        r = Row(p.dmgBy, MELEE_KEY, MELEE)
    else
        r = Row(p.dmgBy, type(spell) == "string" and spell or tostring(id), tonumber(id))
    end
    r.a = r.a + amount
    r.n = r.n + 1
    if crit then r.c = r.c + 1 end
end
function Totals.Heal(p, id, spell, amount, crit)
    local r = Row(p.healBy, type(spell) == "string" and spell or tostring(id), tonumber(id))
    if amount > 0 then r.a = r.a + amount end
    r.n = r.n + 1
    if crit then r.c = r.c + 1 end
end
local function TopTo(map)
    local list = {}
    for name, a in pairs(map) do
        if a > 0 then list[#list + 1] = name end
    end
    if #list <= TO_KEEP then return map end
    table.sort(list, function(x, y)
        if map[x] ~= map[y] then return map[x] > map[y] end
        return x < y
    end)
    local out = { [Totals.TO_REST] = 0, [Totals.TO_N] = #list - TO_KEEP }
    for i = 1, #list do
        local name = list[i]
        if i <= TO_KEEP then
            out[name] = map[name]
        else
            out[Totals.TO_REST] = out[Totals.TO_REST] + map[name]
        end
    end
    return out
end
function Totals.Finish(t, s)
    local m = t.m
    for src, amount in pairs(m.by) do
        local p = t.byName[src]
        if p then
            p.absorb = p.absorb + amount
            p.heal = p.heal + amount
            for dst, a in pairs(p.healTo and m.to[src] or {}) do p.healTo[dst] = (p.healTo[dst] or 0) + a end
            for id, c in pairs(m.spells[src] or {}) do
                local r = Row(p.healBy, ns.Absorbs.Name(m, id), id)
                r.a = r.a + c.a
                r.n = r.n + c.n
            end
        end
    end
    local tail = t.to - t.last
    local idle = t.idle
    if not t.seen then
        idle, tail = 0, 0
    end
    if tail > IDLE then
        idle = idle + tail
        t.gaps[#t.gaps + 1] = t.last - t.from
        t.gaps[#t.gaps + 1] = t.to - t.from
    end
    for i = 1, #s.players do
        local p = s.players[i]
        p.dmgTo, p.healTo = p.dmgTo and TopTo(p.dmgTo), p.healTo and TopTo(p.healTo)
    end
    s.idle = t.gaps
    s.combat = max(1, (t.to - t.from) - idle)
end
function Totals.Time(s)
    return s.dur
end
function Totals.Active(s)
    return s.combat or s.dur
end
function Totals.BossOnly(enc)
    return enc ~= nil and ns.dpsModel ~= nil and ns.dpsModel[enc] == "boss"
end
function Totals.Good(x)
    return x.goodDmg or x.dmg or 0
end
function Totals.Dps(x, s)
    return Totals.Good(x) / max(1, Totals.Time(s))
end
function Totals.Hps(x, s)
    return (x.heal or 0) / max(1, Totals.Time(s))
end
function Totals.Skada(x, s, heal)
    return ((heal and x.heal or x.dmg) or 0) / max(1, Totals.Active(s))
end
function Totals.Waste(s)
    local b = s.useful
    local cut = b and b.cutBy
    if not cut then return end
    b.cutBy = nil
    if b.normal then return end
    for i = 1, #s.players do
        local p = s.players[i]
        local waste = (cut[p.name] or 0) - (b.by[p.name] or 0)
        if waste > 0 then p.goodDmg = max(0, p.goodDmg - waste) end
    end
end
