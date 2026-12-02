local _, ns = ...
local KEEP = 8
local TAIL = 5
local DMG_TAIL = 9
local ENV = "ENVIRONMENTAL_DAMAGE"
local SHIELD_LEAD = 60
local EDGE = 0.001
local AURA = { SPELL_AURA_APPLIED = true, SPELL_AURA_REFRESH = true, SPELL_AURA_REMOVED = true }
local F_PLAYER, F_HOSTILE = ns.F.PLAYER, ns.F.HOSTILE
local band = bit.band
local SubKind = ns.SubKind
local TAKEN = {
    SWING_DAMAGE = true, RANGE_DAMAGE = true, SPELL_DAMAGE = true, SPELL_PERIODIC_DAMAGE = true,
    SPELL_BUILDING_DAMAGE = true, DAMAGE_SHIELD = true, DAMAGE_SPLIT = true, ENVIRONMENTAL_DAMAGE = true,
}
local SKIP_IDS = { 6940, 64205, 70445, 71477, 71483 }
local skip
local Incoming = {}
ns.Incoming = Incoming
local cache = {}
local order = {}
local keys = {}
function Incoming.Skip(sub, spellId)
    if sub == "DAMAGE_SPLIT" then return true end
    if sub == "SWING_DAMAGE" or sub == ENV then return false end
    if not skip then skip = ns.SpellSet(SKIP_IDS) end
    local key = ns.SpellKey(spellId)
    return key ~= nil and skip[key] == true
end
local function Empty()
    return { ff = { total = 0, by = {}, ab = {}, id = {}, to = {} }, taken = { total = 0, by = {}, ab = {}, from = {} },
             healed = { total = 0, by = {}, to = {} } }
end
local function Keep(fight, out)
    if not cache[fight] then
        order[#order + 1] = fight
        if #order > KEEP then cache[table.remove(order, 1)] = nil end
    end
    cache[fight] = out
end
local function Sub(map, key)
    local t = map[key]
    if not t then
        t = {}
        map[key] = t
    end
    return t
end
local function Friendly(ff, src, dst, label, id, n)
    ff.total = ff.total + n
    ff.by[src] = (ff.by[src] or 0) + n
    local ab = Sub(ff.ab, src)
    ab[label] = (ab[label] or 0) + n
    if ff.id[label] == nil then ff.id[label] = id end
    local to = Sub(ff.to, src)
    to[dst] = (to[dst] or 0) + n
end
local function Took(tk, dst, key, id, from, n)
    tk.total = tk.total + n
    tk.by[dst] = (tk.by[dst] or 0) + n
    local ab = Sub(tk.ab, dst)
    local r = ab[key]
    if not r then
        r = { id = id, a = 0, n = 0, c = 0 }
        ab[key] = r
    end
    r.a = r.a + n
    r.n = r.n + 1
    local by = Sub(tk.from, dst)
    by[from] = (by[from] or 0) + n
end
local function Healed(hd, who, dst, n)
    if not (who and dst) or n <= 0 then return end
    hd.total = hd.total + n
    hd.by[who] = (hd.by[who] or 0) + n
    local to = Sub(hd.to, who)
    to[dst] = (to[dst] or 0) + n
end
local function Caster(players, owners, pets, guid, name, flags)
    if name and players[name] and flags and band(flags, F_PLAYER) > 0 then return name end
    local owner = guid and (owners[guid] or pets[guid])
    if owner and players[owner] then return owner end
    return nil
end
local function Hurt(tk, ff, players, sub, src, dst, a1, a2, a3, a4, a5)
    local MELEE_KEY, MELEE = ns.Totals.MELEE_KEY, ns.Totals.MELEE
    local amount, over, key, id
    if sub == "SWING_DAMAGE" then
        amount, over, key, id = a1, a2, MELEE_KEY, MELEE
    elseif sub == ENV then
        amount, over, key = a2, a3, ns.EnvName(a1)
    else
        amount, over, key, id = a4, a5, tostring(a2 or a1), tonumber(a1)
    end
    over = tonumber(over) or 0
    local n = (tonumber(amount) or 0) - (over > 0 and over or 0)
    if n <= 0 then return end
    Took(tk, dst, key, id, src or key, n)
    if src and src ~= dst and players[src] and not Incoming.Skip(sub, a1) then
        local swing = sub == "SWING_DAMAGE"
        Friendly(ff, src, dst, swing and ns.T("tl.swing") or key, not swing and id or false, n)
    end
end
local function Scan(fight)
    local out = Empty()
    local ff, tk, hd = out.ff, out.taken, out.healed
    local players = fight.players or {}
    local segs = ns.Encounters.Segs(fight) or {}
    local pets = ns.Store.Pets(fight) or {}
    local owners = {}
    local Absorbs, Decode = ns.Absorbs, ns.Store.Decode
    local m = Absorbs.New()
    local hitOn
    m.credit = function(src, _, n) Healed(hd, src, hitOn, n) end
    local lo = fight.from - EDGE
    ns.Jobs.Label("job.incoming")
    for o = 1, #segs do
        local seg = segs[o]
        for s, at, _, ts, sub, src, dst, srcGUID, dstGUID in ns.Store.Heads(seg, fight.from - SHIELD_LEAD, fight.to) do
            ns.Jobs.Step()
            local K = SubKind[sub]
            local onP = dst ~= nil and players[dst] ~= nil
            if sub == "SPELL_SUMMON" and src and players[src] and dstGUID then owners[dstGUID] = src end
            if onP and AURA[sub] then
                local _, _, _, _, srcFlags, _, _, _, a1, a2 = Decode(seg, s, at, 2)
                local id = tonumber(a1)
                local caster = Absorbs.Known(id) and Caster(players, owners, pets, srcGUID, src, srcFlags)
                if caster then
                    Absorbs.Aura(m, ts, sub == "SPELL_AURA_REMOVED", caster, dst, id, type(a2) == "string" and a2 or nil)
                end
            elseif ts >= lo and onP and K.dmg then
                local _, _, _, _, _, _, _, _, a1, a2, a3, a4, a5, a6, a7, _, a9 = Decode(seg, s, at, DMG_TAIL)
                local swing, env = K.swing, K.env
                local absorbed = tonumber(swing and a6 or env and a7 or a9) or 0
                if absorbed > 0 then
                    hitOn = dst
                    Absorbs.Hit(m, ts, dst, tonumber(swing and 1 or env and a4 or a3) or 1,
                        tonumber(swing and a1 or env and a2 or a4) or 0, absorbed)
                end
                if TAKEN[sub] then Hurt(tk, ff, players, sub, src, dst, a1, a2, a3, a4, a5) end
            elseif ts >= lo and onP and K.miss then
                local _, _, _, _, _, _, _, _, a1, a2, a3, a4, a5 = Decode(seg, s, at, TAIL)
                if (K.swing and a1 or a4) == "ABSORB" then
                    hitOn = dst
                    Absorbs.Hit(m, ts, dst, tonumber(K.swing and 1 or a3) or 1, 0, tonumber(K.swing and a2 or a5) or 0)
                end
            elseif ts >= lo and dst and K.heal then
                local _, _, _, _, srcFlags, _, _, dstFlags, _, _, _, a4, a5 = Decode(seg, s, at, TAIL)
                if onP and src then Absorbs.Heal(m, ts, src, dst, tonumber(a4) or 0) end
                local who = ns.WhoOf(srcFlags, srcGUID, src, owners, pets)
                if who and players[who] and dstFlags and band(dstFlags, F_HOSTILE) == 0 then
                    Healed(hd, who, dst, (tonumber(a4) or 0) - (tonumber(a5) or 0))
                end
            end
        end
    end
    return out
end
function Incoming.Peek(fight)
    return cache[fight]
end
function Incoming.Of(fight, onDone)
    local got = cache[fight]
    if got then return got end
    if ns.Store.Bare(fight) then
        got = Empty()
        got.bare = true
        Keep(fight, got)
        return got
    end
    local key = keys[fight]
    if key and ns.Jobs.Busy(key) then return nil end
    if not key then
        key = {}
        keys[fight] = key
    end
    ns.Jobs.Run(key, function()
        Keep(fight, Scan(fight))
    end, function()
        keys[fight] = nil
        if onDone then onDone() end
    end, "incoming")
    return nil
end
function Incoming.Busy(fight)
    local key = keys[fight]
    return key ~= nil and ns.Jobs.Busy(key)
end
function Incoming.Reset(keep)
    local n = 0
    for i = 1, #order do
        local f = order[i]
        if keep and keep[f] then
            n = n + 1
            order[n] = f
        else
            cache[f] = nil
        end
    end
    for i = #order, n + 1, -1 do order[i] = nil end
end
