local _, ns = ...
local band = bit.band
local find = string.find
local F_BY_PLAYER = ns.F.BY_PLAYER
local F_GROUP = ns.F.GROUP
local DROP = {
    SPELL_ENERGIZE = true, SPELL_PERIODIC_ENERGIZE = true,
    SPELL_CAST_FAILED = true, SPELL_EXTRA_ATTACKS = true,
    SPELL_DRAIN = true, SPELL_LEECH = true, SPELL_PERIODIC_DRAIN = true, SPELL_PERIODIC_LEECH = true,
    ENCHANT_REMOVED = true, UNIT_DESTROYED = true,
    SPELL_AURA_BROKEN = true, SPELL_AURA_BROKEN_SPELL = true, SPELL_DISPEL_FAILED = true,
    SPELL_DURABILITY_DAMAGE = true, SPELL_DURABILITY_DAMAGE_ALL = true,
}
local ENERGIZE = { SPELL_ENERGIZE = true, SPELL_PERIODIC_ENERGIZE = true }
local AURAS = {
    SPELL_AURA_APPLIED = true, SPELL_AURA_REMOVED = true, SPELL_AURA_REFRESH = true,
    SPELL_AURA_APPLIED_DOSE = true, SPELL_AURA_REMOVED_DOSE = true,
}
local Filter = {}
ns.RecFilter = Filter
Filter.spec = false
Filter.DROP = DROP
local keepPower = nil
local powerNpcs = nil
local function KeepPower()
    if keepPower then return keepPower end
    keepPower = {}
    for _, def in pairs(ns.summaries or {}) do
        for _, bd in ipairs(def.badges or {}) do
            if bd.kind == "ticks" and bd.id then keepPower[bd.id] = true end
        end
    end
    return keepPower
end
local function PowerNpcs()
    if powerNpcs then return powerNpcs end
    powerNpcs = {}
    for _, def in pairs(ns.summaries or {}) do
        for _, bd in ipairs(def.blocks or {}) do
            if bd.power and bd.npc then powerNpcs[ns.NpcKeyOf(bd.npc)] = true end
        end
    end
    return powerNpcs
end
local function IsBoss(guid, name, auto)
    local key = ns.NpcKey(guid)
    if key == nil or ns.trashBosses[key] then return false end
    return ns.bosses[key] ~= nil or (auto ~= nil and name ~= nil and auto[name] == true) or ns.Encounters.IsDummy(key)
end
function Filter.All()
    local db = ns.GetDB and ns.GetDB()
    return db ~= nil and db.settings ~= nil and db.settings.recAll == true
end
function Filter.Keep(sub, srcGUID, srcName, dstGUID, dstName, spellId, auraType, auto, all)
    if all then return true end
    if DROP[sub] then
        if spellId ~= nil and KeepPower()[spellId] then return true end
        if ENERGIZE[sub] and dstGUID ~= nil and PowerNpcs()[ns.NpcKey(dstGUID) or 0] then return true end
        return IsBoss(srcGUID, srcName, auto) or IsBoss(dstGUID, dstName, auto)
    end
    if AURAS[sub] and auraType == "BUFF" and srcGUID ~= nil and srcGUID == dstGUID
        and ns.recProcs[spellId] ~= nil then
        return sub == "SPELL_AURA_APPLIED" or sub == "SPELL_AURA_REMOVED"
    end
    return true
end
function Filter.Pulls(sub, srcFlags, dstGUID, dstName, auto)
    if not IsBoss(dstGUID, dstName, auto) or srcFlags == nil or band(srcFlags, F_BY_PLAYER) == 0
        or (band(srcFlags, F_GROUP) == 0 and not Filter.spec) then
        return false
    end
    return find(sub, "_DAMAGE", 1, true) ~= nil or find(sub, "_HEAL", 1, true) ~= nil
end
function Filter.Strikes(sub, srcGUID, srcName, dstFlags, auto)
    if dstFlags == nil or band(dstFlags, F_BY_PLAYER) == 0 or (band(dstFlags, F_GROUP) == 0 and not Filter.spec)
        or not IsBoss(srcGUID, srcName, auto) then
        return false
    end
    return sub == "SWING_DAMAGE" or sub == "SWING_MISSED"
end
function Filter.BossOn(enc)
    if enc == nil then return true end
    local db = ns.GetDB and ns.GetDB()
    local own = db and db.settings and db.settings.recBoss
    if type(own) == "table" and own[enc] ~= nil then return own[enc] == true end
    return not (ns.recBossOff and ns.recBossOff[enc])
end
function Filter.SetBoss(enc, on)
    local st = ns.GetDB().settings
    if type(st.recBoss) ~= "table" then st.recBoss = {} end
    local def = not (ns.recBossOff and ns.recBossOff[enc])
    if on == def then st.recBoss[enc] = nil else st.recBoss[enc] = on end
    if next(st.recBoss) == nil then st.recBoss = nil end
end
