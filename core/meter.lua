local _, ns = ...
local band = bit.band
local WINDOW = 30
local IDLE_END = 3
local AFFIL_RAID = ns.F.GROUP
local AFFIL_MINE = 0x1
local HOSTILE = ns.F.HOSTILE
local SPELL_DMG = 1
local SWING_DMG = 2
local HEAL = 3
local ENV_DMG = 4
local CURVE_MAX = 64
local TYPE_PLAYER = ns.F.PLAYER
local OWNERS_MAX = 400
local AURA = { SPELL_AURA_APPLIED = true, SPELL_AURA_REFRESH = true, SPELL_AURA_REMOVED = true }
local MISSED = { SWING_MISSED = true, RANGE_MISSED = true, SPELL_MISSED = true, SPELL_PERIODIC_MISSED = true,
                 SPELL_BUILDING_MISSED = true }
local KIND = {
    SWING_DAMAGE = SWING_DMG,
    RANGE_DAMAGE = SPELL_DMG,
    SPELL_DAMAGE = SPELL_DMG,
    SPELL_PERIODIC_DAMAGE = SPELL_DMG,
    SPELL_BUILDING_DAMAGE = SPELL_DMG,
    DAMAGE_SHIELD = SPELL_DMG,
    DAMAGE_SPLIT = SPELL_DMG,
    ENVIRONMENTAL_DAMAGE = ENV_DMG,
    SPELL_HEAL = HEAL,
    SPELL_PERIODIC_HEAL = HEAL,
}
local Meter = { dmg = {}, heal = {}, curve = {}, who = {}, heals = {}, whoAb = {}, healAb = {}, ff = {}, ffAb = {}, ffId = {},
    ffTo = {}, taken = {}, takenAb = {}, takenFrom = {}, whoAll = {}, whoBoss = {}, healTo = {} }
ns.Meter = Meter
local dmg, heal, curve, who, heals = Meter.dmg, Meter.heal, Meter.curve, Meter.who, Meter.heals
local whoAb, healAb = Meter.whoAb, Meter.healAb
local whoAll, whoBoss = Meter.whoAll, Meter.whoBoss
local healTo = Meter.healTo
local hitOn
local taken, takenAb, takenFrom = Meter.taken, Meter.takenAb, Meter.takenFrom
local ff, ffAb, ffId, ffTo = Meter.ff, Meter.ffAb, Meter.ffId, Meter.ffTo
for i = 1, WINDOW do
    dmg[i], heal[i] = 0, 0
end
local slot = 1
local dmgSum, healSum = 0, 0
local span = 0
local acc = 0
local watching = false
local affil = AFFIL_MINE
local inRaid = false
local wants = {}
local split = false
local owners = {}
local ownersN = 0
local U = ns.Units
local RAID_UNITS, RAID_PETS, PARTY_UNITS, PARTY_PETS = U.raid, U.raidPet, U.party, U.partyPet
local shields
local only
local encOf = {}
local encN = 0
local fighting = false
local fightN = 0
local fightAt, fightDur = 0, 0
local fightDmg, fightHeal = 0, 0
local silence = 0
local curveStep, curveTick = 1, 0
local frame = CreateFrame("Frame")
frame:Hide()
local seenAll = 0
local borrowed, borrowBase = false, 0
local counter = CreateFrame("Frame")
local LOG_FIX = { tick = 1, silent = 5, gap = 15, few = 5, each = 0.8, quiet = 0, acc = 0, last = -1,
                  at = -60 }
local function Clear()
    if CombatLogClearEntries then CombatLogClearEntries() end
end
counter:SetScript("OnEvent", function(_, event)
    if event == "COMBAT_LOG_EVENT_UNFILTERED" then
        seenAll = seenAll + 1
        return
    end
    local _, kind = GetInstanceInfo()
    if kind == "raid" or kind == "party" then Clear() end
end)
counter:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
counter:RegisterEvent("PLAYER_ENTERING_WORLD")
local function SeenNow()
    if not borrowed then return seenAll end
    return borrowBase + (ns.Recorder.Counts())
end
function Meter.Borrow(on)
    on = on and true or false
    if on == borrowed then return end
    if on then
        borrowBase = seenAll - (ns.Recorder.Counts())
        counter:UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    else
        seenAll = SeenNow()
        counter:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
    end
    borrowed = on
end
local function CountFighting()
    local n, unit = GetNumRaidMembers(), "raid"
    if n == 0 then n, unit = GetNumPartyMembers(), "party" end
    local c = 0
    for i = 1, n do
        if UnitAffectingCombat(unit .. i) then c = c + 1 end
    end
    if unit == "party" and UnitAffectingCombat("player") then c = c + 1 end
    return c
end
local function GroupFighting()
    if UnitAffectingCombat("player") then return true end
    local n, unit = GetNumRaidMembers(), "raid"
    if n == 0 then n, unit = GetNumPartyMembers(), "party" end
    for i = 1, n do
        if UnitAffectingCombat(unit .. i) then return true end
    end
    return false
end
counter:SetScript("OnUpdate", function(_, elapsed)
    local F = LOG_FIX
    F.acc = F.acc + elapsed
    if F.acc < F.tick then return end
    local dt = F.acc
    F.acc = 0
    local grouped = GetNumRaidMembers() > 0 or GetNumPartyMembers() > 0
    local seen = SeenNow()
    local delta = seen - F.last
    F.last = seen
    local starved = false
    if grouped and GroupFighting() then
        local fighting = CountFighting()
        starved = delta <= 0 or (fighting >= F.few and delta < fighting * F.each * dt)
    end
    if not starved then
        F.quiet = 0
        return
    end
    F.quiet = F.quiet + dt
    local now = GetTime()
    if F.quiet < F.silent or now - F.at < F.gap then return end
    F.quiet, F.at = 0, now
    Clear()
end)
function Meter.Seen()
    return SeenNow()
end
function Meter.Window()
    return WINDOW
end
function Meter.Slot()
    return slot
end
function Meter.InRaid()
    return inRaid
end
function Meter.Fighting()
    return fighting
end
function Meter.FightN()
    return fightN
end
function Meter.FightTime()
    return fighting and (GetTime() - fightAt) or fightDur
end
function Meter.CurveStep()
    return curveStep
end
function Meter.Rates()
    local dur = Meter.FightTime()
    if dur < 1 then dur = 1 end
    return fightDmg / dur, fightHeal / dur
end
function Meter.WindowRates()
    if span <= 0 then return 0, 0 end
    return dmgSum / span, healSum / span
end
function Meter.Active()
    return span > 0
end
function Meter.IsWatching()
    return watching
end
local function Amount(v)
    if type(v) == "number" then return v end
    return tonumber(v) or 0
end
local function ClearCurve()
    for i = #curve, 1, -1 do curve[i] = nil end
    curveStep, curveTick = 1, 0
end
local function Own(guid, name)
    if not guid or not name or owners[guid] == name then return end
    if not owners[guid] then
        ownersN = ownersN + 1
        if ownersN > OWNERS_MAX then
            wipe(owners)
            ownersN = 1
        end
    end
    owners[guid] = name
end
local apart = nil
local function Apart()
    if apart then return apart end
    apart = {}
    for key in pairs(ns.vehicles or {}) do apart[ns.NpcKeyOf(key)] = true end
    for _, def in pairs(ns.summaries or {}) do
        local blocks = def.blocks or {}
        for i = 1, #blocks do
            if blocks[i].kind == "abom" and blocks[i].npc then apart[ns.NpcKeyOf(blocks[i].npc)] = true end
        end
    end
    return apart
end
local function ScanPets()
    local n = GetNumRaidMembers()
    if n > 0 then
        for i = 1, n do Own(UnitGUID(RAID_PETS[i]), UnitName(RAID_UNITS[i])) end
        return
    end
    Own(UnitGUID("pet"), UnitName("player"))
    for i = 1, GetNumPartyMembers() do Own(UnitGUID(PARTY_PETS[i]), UnitName(PARTY_UNITS[i])) end
end
local function WipeParts()
    wipe(whoAb)
    wipe(healTo)
    wipe(whoAll)
    wipe(whoBoss)
    wipe(healAb)
    wipe(taken)
    wipe(takenAb)
    wipe(takenFrom)
    wipe(ff)
    wipe(ffAb)
    wipe(ffId)
    wipe(ffTo)
end
local function FightStart()
    fighting = true
    fightN = fightN + 1
    fightAt = GetTime()
    fightDmg, fightHeal = 0, 0
    only, encN = nil, 0
    wipe(encOf)
    ClearCurve()
    if split then
        wipe(who)
        wipe(heals)
        WipeParts()
        ScanPets()
    end
end
local function UnitHp(name)
    local top = UnitHealthMax(name)
    if not top or top <= 0 then return nil, nil end
    return UnitHealth(name), top
end
local function HealTo(name, dst, n)
    if not (name and dst) then return end
    local t = healTo[name]
    if not t then
        t = {}
        healTo[name] = t
    end
    t[dst] = (t[dst] or 0) + n
end
local function Absorbed(src, id, n)
    heal[slot] = heal[slot] + n
    healSum = healSum + n
    if not fighting then FightStart() end
    fightHeal = fightHeal + n
    silence = 0
    if span == 0 then span = 1 end
    if not split then return end
    heals[src] = (heals[src] or 0) + n
    HealTo(src, hitOn, n)
    local m = healAb[src]
    if not m then
        m = {}
        healAb[src] = m
    end
    local key = ns.Absorbs.Name(shields, id)
    local r = m[key]
    if not r then
        r = { id = id, a = 0, n = 0, c = 0 }
        m[key] = r
    end
    r.a = r.a + n
    r.n = r.n + 1
end
local function UnitCls(name)
    local _, cls = UnitClass(name)
    return cls or ns.Encounters.ClassOf(name)
end
local function NewShields()
    shields = ns.Absorbs and ns.Absorbs.New() or nil
    if shields then shields.hp, shields.class, shields.credit = UnitHp, UnitCls, Absorbed end
end
local function Member(name, flags)
    return name ~= nil and flags ~= nil and band(flags, TYPE_PLAYER) ~= 0 and band(flags, affil) ~= 0
end
local function Shields(ts, sub, srcGUID, srcName, srcFlags, dstName, dstFlags, kind, a1, a2, a3, a4, a5, a6, a7, a9)
    if not shields or not Member(dstName, dstFlags) then return AURA[sub] or MISSED[sub] or false end
    local A = ns.Absorbs
    if AURA[sub] then
        local id = tonumber(a1)
        if not A.Known(id) or not srcFlags then return true end
        local caster = band(srcFlags, TYPE_PLAYER) ~= 0 and band(srcFlags, affil) ~= 0 and srcName or owners[srcGUID]
        if caster then A.Aura(shields, ts, sub == "SPELL_AURA_REMOVED", caster, dstName, id, type(a2) == "string" and a2 or nil) end
        return true
    end
    if MISSED[sub] then
        local swing = sub == "SWING_MISSED"
        if (swing and a1 or a4) == "ABSORB" then
            hitOn = dstName
            A.Hit(shields, ts, dstName, swing and 1 or tonumber(a3) or 1, 0, Amount(swing and a2 or a5))
        end
        return true
    end
    if kind == HEAL then
        if srcName then A.Heal(shields, ts, srcName, dstName, Amount(a4)) end
        return false
    end
    local absorbed = Amount(kind == SWING_DMG and a6 or kind == ENV_DMG and a7 or a9)
    if absorbed > 0 then
        local school = kind == SWING_DMG and 1 or tonumber(kind == ENV_DMG and a4 or a3) or 1
        hitOn = dstName
        A.Hit(shields, ts, dstName, school, Amount(kind == SWING_DMG and a1 or kind == ENV_DMG and a2 or a4), absorbed)
    end
    return false
end
local function Mate(name, flags)
    if band(flags, affil) ~= 0 then return true end
    if inRaid then return UnitInRaid(name) ~= nil end
    return UnitInParty(name) ~= nil
end
local function Friendly(srcName, dstName, kind, a1, a2, a4, a5)
    local swing = kind == SWING_DMG
    local over = Amount(swing and a2 or a5)
    local n = Amount(swing and a1 or a4) - (over > 0 and over or 0)
    if n <= 0 then return end
    local label = swing and ns.T("tl.swing") or tostring(a2 or a1)
    ff[srcName] = (ff[srcName] or 0) + n
    local ab = ffAb[srcName]
    if not ab then
        ab = {}
        ffAb[srcName] = ab
    end
    ab[label] = (ab[label] or 0) + n
    if ffId[label] == nil then ffId[label] = not swing and tonumber(a1) or false end
    local to = ffTo[srcName]
    if not to then
        to = {}
        ffTo[srcName] = to
    end
    to[dstName] = (to[dstName] or 0) + n
end
local function EncOf(guid)
    if not guid then return false end
    local enc = encOf[guid]
    if enc ~= nil then return enc end
    local key = ns.NpcKey(guid)
    enc = key and ns.bosses and ns.bosses[key] or false
    if encN >= OWNERS_MAX then
        wipe(encOf)
        encN = 0
    end
    encOf[guid], encN = enc, encN + 1
    if enc and not only and ns.Totals.BossOnly(enc) then only = enc end
    return enc
end
local function Credit(srcGUID, srcName, srcFlags, n, into, abInto, key, id)
    local pet = band(srcFlags, TYPE_PLAYER) == 0
    local name = srcName
    if pet then name = owners[srcGUID] end
    if not name then return end
    into[name] = (into[name] or 0) + n
    local m = abInto[name]
    if not m then
        m = {}
        abInto[name] = m
    end
    if pet then key = srcName or "?" end
    local r = m[key]
    if not r then
        r = { id = id, a = 0, n = 0, c = 0, pet = pet or nil }
        m[key] = r
    end
    r.a = r.a + n
    r.n = r.n + 1
end
local function Took(dstName, srcName, kind, a1, a2, a3, a4, a5)
    local amount, over, key, id
    if kind == SWING_DMG then
        amount, over, key, id = a1, a2, ns.Totals.MELEE_KEY, ns.Totals.MELEE
    elseif kind == ENV_DMG then
        amount, over, key = a2, a3, ns.EnvName(a1)
    else
        amount, over, key, id = a4, a5, tostring(a2 or a1), tonumber(a1)
    end
    over = Amount(over)
    local n = Amount(amount) - (over > 0 and over or 0)
    if n <= 0 then return end
    taken[dstName] = (taken[dstName] or 0) + n
    local m = takenAb[dstName]
    if not m then
        m = {}
        takenAb[dstName] = m
    end
    local r = m[key]
    if not r then
        r = { id = id, a = 0, n = 0, c = 0 }
        m[key] = r
    end
    r.a = r.a + n
    r.n = r.n + 1
    local from = takenFrom[dstName]
    if not from then
        from = {}
        takenFrom[dstName] = from
    end
    local src = srcName or key
    from[src] = (from[src] or 0) + n
end
local function StepCurve()
    curveTick = curveTick + 1
    if curveTick < curveStep then return end
    curveTick = 0
    local dur = GetTime() - fightAt
    if dur < 1 then dur = 1 end
    local n = #curve + 1
    curve[n] = fightDmg / dur
    if n < CURVE_MAX then return end
    local half = CURVE_MAX / 2
    for i = 1, half do curve[i] = curve[i * 2] end
    for i = half + 1, n do curve[i] = nil end
    curveStep = curveStep * 2
end
frame:SetScript("OnEvent", ns.Prof.Wrap("hot.log", function(_, event, ts, sub, srcGUID, srcName, srcFlags, dstGUID, dstName,
                                                         dstFlags, a1, a2, a3, a4, a5, a6, a7, _, a9)
    if event == "UNIT_PET" then
        ScanPets()
        return
    end
    local kind = KIND[sub]
    if (kind or AURA[sub] or MISSED[sub]) and dstFlags
        and Shields(ts, sub, srcGUID, srcName, srcFlags, dstName, dstFlags, kind, a1, a2, a3, a4, a5, a6, a7, a9) then
        return
    end
    if not kind then
        if split and sub == "SPELL_SUMMON" and srcFlags and band(srcFlags, affil) ~= 0
            and band(srcFlags, TYPE_PLAYER) ~= 0 then
            Own(dstGUID, srcName)
        end
        return
    end
    if not dstFlags then return end
    if kind ~= HEAL and split and dstName and band(dstFlags, TYPE_PLAYER) ~= 0 and band(dstFlags, affil) ~= 0 then
        Took(dstName, srcName, kind, a1, a2, a3, a4, a5)
    end
    if kind == ENV_DMG or not srcFlags then return end
    if kind ~= HEAL and split and srcName and dstName and srcName ~= dstName and band(dstFlags, TYPE_PLAYER) ~= 0
        and band(srcFlags, TYPE_PLAYER) ~= 0 and band(dstFlags, affil) ~= 0 and Mate(srcName, srcFlags) then
        local In = ns.Incoming
        if not (In and In.Skip(sub, a1)) then Friendly(srcName, dstName, kind, a1, a2, a4, a5) end
        return
    end
    if band(srcFlags, affil) == 0 then return end
    local n
    if kind == HEAL then
        if band(dstFlags, affil) == 0 then return end
        n = Amount(a4) - Amount(a5)
        if n <= 0 then return end
        heal[slot] = heal[slot] + n
        healSum = healSum + n
        if not fighting then FightStart() end
        fightHeal = fightHeal + n
        if split then
            Credit(srcGUID, srcName, srcFlags, n, heals, healAb, tostring(a2 or a1), tonumber(a1))
            HealTo(band(srcFlags, TYPE_PLAYER) == 0 and owners[srcGUID] or srcName, dstName, n)
        end
    else
        if band(dstFlags, AFFIL_RAID) ~= 0 then return end
        if band(dstFlags, HOSTILE) == 0 then
            local key = ns.NpcKey(dstGUID)
            if not (key and ns.dummies and ns.dummies[key]) then return end
        end
        if band(srcFlags, TYPE_PLAYER) == 0 then
            local key = ns.NpcKey(srcGUID)
            if key and Apart()[key] then return end
        end
        local raw = Amount(kind == SWING_DMG and a1 or a4)
        local over = Amount(kind == SWING_DMG and a2 or a5)
        n = raw - (over > 0 and over or 0)
        if n <= 0 then return end
        if not fighting then FightStart() end
        local enc = EncOf(dstGUID)
        if split then
            local name = band(srcFlags, TYPE_PLAYER) ~= 0 and srcName or owners[srcGUID]
            if name then
                whoAll[name] = (whoAll[name] or 0) + raw
                if enc then whoBoss[name] = (whoBoss[name] or 0) + raw end
            end
        end
        if only and enc ~= only then
            silence = 0
            return
        end
        dmg[slot] = dmg[slot] + n
        dmgSum = dmgSum + n
        fightDmg = fightDmg + n
        if split then
            local swing = kind == SWING_DMG
            Credit(srcGUID, srcName, srcFlags, n, who, whoAb, swing and ns.Totals.MELEE_KEY or tostring(a2 or a1),
                swing and ns.Totals.MELEE or tonumber(a1))
        end
    end
    silence = 0
    if span == 0 then span = 1 end
end))
local function Advance()
    slot = slot % WINDOW + 1
    dmgSum = dmgSum - dmg[slot]
    healSum = healSum - heal[slot]
    dmg[slot], heal[slot] = 0, 0
    if dmgSum < 0 then dmgSum = 0 end
    if healSum < 0 then healSum = 0 end
    if span > 0 then
        if dmgSum == 0 and healSum == 0 then
            span = 0
        elseif span < WINDOW then
            span = span + 1
        end
    end
    inRaid = GetNumRaidMembers() > 0
    affil = inRaid and AFFIL_RAID or AFFIL_MINE
    if fighting then
        StepCurve()
        silence = silence + 1
        if silence >= IDLE_END and not GroupFighting() then
            fighting = false
            fightDur = GetTime() - fightAt
        end
    end
end
frame:SetScript("OnUpdate", ns.Prof.Wrap("hot.panel", function(_, elapsed)
    acc = acc + elapsed
    if acc < 1 then return end
    acc = acc - 1
    if acc >= 1 then acc = 0 end
    Advance()
end))
function Meter.Reset()
    NewShields()
    for i = 1, WINDOW do
        dmg[i], heal[i] = 0, 0
    end
    slot, dmgSum, healSum, span, acc = 1, 0, 0, 0, 0
    fighting, fightAt, fightDur, fightDmg, fightHeal, silence = false, 0, 0, 0, 0, 0
    ClearCurve()
    wipe(who)
    wipe(heals)
    WipeParts()
    inRaid = GetNumRaidMembers() > 0
    affil = inRaid and AFFIL_RAID or AFFIL_MINE
end
function Meter.Want(key, on)
    wants[key] = on and true or nil
    on = next(wants) ~= nil
    if on == watching then return end
    watching = on
    if on then
        Meter.Reset()
        frame:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
        frame:Show()
    else
        frame:UnregisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
        frame:Hide()
    end
end
function Meter.Watch(on)
    Meter.Want("panel", on)
end
function Meter.Split(on)
    on = on and true or false
    if on == split then return end
    split = on
    if on then
        ScanPets()
        frame:RegisterEvent("UNIT_PET")
    else
        frame:UnregisterEvent("UNIT_PET")
        wipe(who)
        wipe(heals)
        WipeParts()
        wipe(owners)
        ownersN = 0
    end
end
