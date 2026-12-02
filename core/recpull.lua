local _, ns = ...
local band = bit.band
local floor = math.floor
local min = math.min
local max = math.max
local find = string.find
local gsub = string.gsub
local match = string.match
local strsub = string.sub
local format = string.format
local concat = table.concat
local tremove = table.remove
local F_PLAYER = ns.F.PLAYER
local F_BY_PLAYER = ns.F.BY_PLAYER
local F_MINE = 0x1
local NAMES_MAX = 200
local TIP = "ManaCodeRaidHelperOwnerScan"
local MAX_RAID = 40
local MAX_PARTY = 4
local RecPull = {}
ns.RecPull = RecPull
local U = ns.Units
local RAID, RAID_PET, RAID_TARGET = U.raid, U.raidPet, U.raidTarget
local PARTY, PARTY_PET, PARTY_TARGET = U.party, U.partyPet, U.partyTarget
local FIND = { "target", "focus", "mouseover", "targettarget", "focustarget", "pettarget" }
local RAID_TT, PARTY_TT = {}, {}
for i = 1, MAX_RAID do RAID_TT[i] = RAID_TARGET[i] .. "target" end
for i = 1, MAX_PARTY do PARTY_TT[i] = PARTY_TARGET[i] .. "target" end
local elapsed = 0
local dirty = false
local GROUP = { player = true, pet = true }
for i = 1, MAX_RAID do GROUP[RAID[i]], GROUP[RAID_PET[i]] = true, true end
for i = 1, MAX_PARTY do GROUP[PARTY[i]], GROUP[PARTY_PET[i]] = true, true end
local firstAt = nil
local firsts = {}
local nFirst = 0
local collecting = false
local bossAt = nil
local aggro = nil
local pending = nil
local touch = {}
local summoner = {}
local summoned = 0
local summonSpell = {}
local WP_NAMES = {
    [23133] = { "Gnomish Battle Chicken", "Battle Chicken" },
    [23074] = { "Arcanite Dragonling" },
    [23075] = { "Mithril Mechanical Dragonling", "Mithril Dragonling" },
    [23076] = { "Mechanical Dragonling" },
}
local wpNames = {}
local titles
local LOG_MAX = 100
local LOG_SHOW = 25
local summons = 0
local scan
local function Busy(unit, owner)
    if not UnitAffectingCombat(unit) then return false end
    if collecting then
        nFirst = nFirst + 1
        if nFirst <= ns.pullWho.ties then
            local guid, name = UnitGUID(unit), UnitName(unit)
            if guid and name then
                firsts[nFirst] = { guid = guid, name = name, owner = owner and UnitName(owner) or nil }
            else
                nFirst = nFirst - 1
            end
        end
    end
    return true
end
local function AnyBusy()
    local any = false
    local nRaid = GetNumRaidMembers()
    if nRaid > 0 then
        for i = 1, nRaid do
            local a = Busy(RAID[i], nil)
            local b = Busy(RAID_PET[i], RAID[i])
            if a or b then
                any = true
                if not collecting then return true end
            end
        end
        return any
    end
    local a, b = Busy("player", nil), Busy("pet", "player")
    any = a or b
    if any and not collecting then return true end
    for i = 1, GetNumPartyMembers() do
        a, b = Busy(PARTY[i], nil), Busy(PARTY_PET[i], PARTY[i])
        if a or b then
            any = true
            if not collecting then return true end
        end
    end
    return any
end
local function Tick(now)
    if firstAt then
        if not AnyBusy() then
            firstAt, nFirst = nil, 0
            wipe(firsts)
            bossAt, aggro = nil, nil
        end
        return
    end
    nFirst = 0
    wipe(firsts)
    collecting = true
    local any = AnyBusy()
    collecting = false
    if any then firstAt = now end
end
local function PetOwner(guid)
    local nRaid = GetNumRaidMembers()
    if nRaid > 0 then
        for i = 1, nRaid do
            if UnitGUID(RAID_PET[i]) == guid then return UnitName(RAID[i]) end
        end
        return nil
    end
    if UnitGUID("pet") == guid then return UnitName("player") end
    for i = 1, GetNumPartyMembers() do
        if UnitGUID(PARTY_PET[i]) == guid then return UnitName(PARTY[i]) end
    end
    return nil
end
local function Find(guid)
    for i = 1, #FIND do
        if UnitGUID(FIND[i]) == guid then return FIND[i] end
    end
    local nRaid = GetNumRaidMembers()
    if nRaid > 0 then
        for i = 1, nRaid do
            if UnitGUID(RAID_TARGET[i]) == guid then return RAID_TARGET[i] end
            if UnitGUID(RAID_TT[i]) == guid then return RAID_TT[i] end
        end
        return nil
    end
    for i = 1, GetNumPartyMembers() do
        if UnitGUID(PARTY_TARGET[i]) == guid then return PARTY_TARGET[i] end
        if UnitGUID(PARTY_TT[i]) == guid then return PARTY_TT[i] end
    end
    return nil
end
local function NameIn(text)
    local best, bestLen, stemOf, stems = nil, 0, nil, 0
    local nRaid = GetNumRaidMembers()
    local n = nRaid > 0 and nRaid or GetNumPartyMembers() + 1
    for i = 1, n do
        local unit = nRaid > 0 and RAID[i] or (i == 1 and "player" or PARTY[i - 1])
        local name = UnitName(unit)
        if name then
            if #name > bestLen and find(text, name, 1, true) then
                best, bestLen = name, #name
            elseif not best then
                local stem = gsub(name, "[%z\1-\127\192-\247][\128-\191]*$", "")
                if #stem >= 6 and find(text, stem, 1, true) then
                    stemOf, stems = name, stems + 1
                end
            end
        end
    end
    if best then return best end
    return stems == 1 and stemOf or nil
end
local function InGroup(name)
    return name == UnitName("player") or UnitInRaid(name) ~= nil or UnitInParty(name) == 1
end
local function MatchFormat(fmt, text)
    local pre, post = match(fmt, "^(.-)%%s(.*)$")
    if not pre then return nil end
    if #text > #pre + #post and strsub(text, 1, #pre) == pre and (post == "" or strsub(text, -#post) == post) then
        return strsub(text, #pre + 1, #text - #post)
    end
    return nil
end
local function WpOwner(text)
    if not titles then
        titles = {}
        for i = 1, 12 do
            local fmt = _G["UNITNAME_SUMMON_TITLE" .. i]
            if type(fmt) == "string" then titles[#titles + 1] = fmt end
        end
    end
    for i = 1, #titles do
        local o = MatchFormat(titles[i], text)
        if o and InGroup(o) then return o end
    end
    local o = match(text, "^(.-)'s [%a ]+$")
    if o and InGroup(o) then return o end
    local inner = match(text, "^<([^>]+)>$")
    o = inner and (match(inner, "^(.-)'s%s+") or match(inner, "^(.-) —"))
    if o and InGroup(o) then return o end
    return nil
end
local function TipOwner(guid)
    local unit = Find(guid)
    if not unit or UnitIsPlayer(unit) then return nil, nil end
    scan = scan or CreateFrame("GameTooltip", TIP, nil, "GameTooltipTemplate")
    scan:SetOwner(UIParent, "ANCHOR_NONE")
    scan:ClearLines()
    scan:SetUnit(unit)
    local owner, how
    for i = 2, min(4, scan:NumLines() or 0) do
        local fs = _G[TIP .. "TextLeft" .. i]
        local text = fs and fs:GetText()
        if text and text ~= "" then
            owner, how = NameIn(text), "tip"
            if not owner then owner, how = WpOwner(text), "wp.tip" end
        end
        if owner then break end
    end
    scan:Hide()
    if not owner then return nil, nil end
    return owner, how
end
function RecPull.Owner(guid, name, flags)
    local db = ns.GetDB()
    local pets = db.pets
    local own = db.live and db.live.pets
    local o = pets[guid]
    if o then
        if own and own[guid] == nil then own[guid] = o end
        return o
    end
    local how
    o = PetOwner(guid)
    if o then
        how = "group"
    elseif flags and band(flags, F_MINE) > 0 then
        o, how = UnitName("player"), "mine"
    else
        o, how = TipOwner(guid)
    end
    if not o and name then
        if summoner[name] then
            o, how = summoner[name], "name"
        elseif wpNames[name] then
            o, how = wpNames[name], "wp.name"
        end
    end
    if not o then return nil end
    pets[guid] = o
    if db.live then
        own = own or {}
        db.live.pets = own
        own[guid] = o
    end
    RecPull.Log(guid, name, o, how)
    return o
end
function RecPull.Trinket(srcName, spellId)
    local names = WP_NAMES[spellId]
    if not names then return end
    for i = 1, #names do wpNames[names[i]] = srcName end
    local own = GetSpellInfo(spellId)
    if own then wpNames[own] = srcName end
end
function RecPull.Log(guid, name, owner, how)
    if how == "summon" then
        summons = summons + 1
        return
    end
    local db = ns.GetDB()
    local log = type(db.petLog) == "table" and db.petLog or {}
    db.petLog = log
    log[#log + 1] = { t = time(), guid = guid, name = name, owner = owner, how = how }
    while #log > LOG_MAX do tremove(log, 1) end
end
function RecPull.LogText()
    local log = ns.GetDB().petLog
    local lines = { format(ns.T("pet.log.head"), summons) }
    local n = type(log) == "table" and #log or 0
    if n == 0 then lines[2] = ns.T("pet.log.none") end
    for i = n, max(1, n - LOG_SHOW + 1), -1 do
        local e = log[i]
        lines[#lines + 1] = format("%s  %s %s → %s - %s", ns.Date(e.t or 0, "dayTime"), tostring(e.name or "?"),
            strsub(tostring(e.guid or ""), -6), tostring(e.owner), ns.T("pet.how." .. tostring(e.how)))
    end
    return concat(lines, "\n")
end
function RecPull.ClearLog()
    ns.GetDB().petLog = nil
end
local function Engage(now)
    if aggro or (bossAt and now - bossAt > ns.pullWho.aim) then return end
    local S = ns.UnitScan.Get()
    for i = 1, S.n do
        local unit = S.unit[i]
        if S.boss[i] and S.near[i] and S.Valid(i) and UnitAffectingCombat(unit) then
            bossAt = bossAt or now
            local of = unit .. "target"
            local guid, name = UnitGUID(of), UnitName(of)
            if guid and name then
                aggro = { guid = guid, name = name,
                          owner = not UnitIsPlayer(of) and RecPull.Owner(guid, name) or nil }
                return
            end
        end
    end
end
function RecPull.Summon(srcName, dstName, spellId)
    if not dstName then return end
    if not summoner[dstName] then
        summoned = summoned + 1
        if summoned > NAMES_MAX then
            wipe(summoner)
            wipe(summonSpell)
            summoned = 1
        end
    end
    summoner[dstName] = srcName
    summonSpell[dstName] = tonumber(spellId) or summonSpell[dstName]
end
function RecPull.Touch(srcGUID, srcName, srcFlags, spell)
    if not srcName or not srcFlags or band(srcFlags, F_BY_PLAYER) == 0 then return end
    local person = srcName
    if band(srcFlags, F_PLAYER) == 0 then person = srcGUID and ns.GetDB().pets[srcGUID] end
    if not person then return end
    local tc = touch[person]
    if not tc then
        tc = {}
        touch[person] = tc
    end
    tc.t, tc.spell = GetTime(), type(spell) == "string" and spell or nil
end
function RecPull.Pull(sub, srcGUID, srcName, srcFlags, spell, boss)
    if pending then return end
    local now = GetTime()
    if not firstAt then Tick(now) end
    if firstAt then Engage(now) end
    local hit
    if srcName and find(sub, "_DAMAGE", 1, true) then
        local pet = srcFlags ~= nil and band(srcFlags, F_PLAYER) == 0
        hit = { t = now, src = srcName, pet = pet, spell = (not find(sub, "SWING", 1, true)) and type(spell) == "string"
            and spell or nil, owner = pet and srcGUID and RecPull.Owner(srcGUID, srcName, srcFlags) or nil }
    end
    pending = { at = now, hit = hit, boss = boss }
end
function RecPull.Strike(sub, dstGUID, dstName, dstFlags, boss)
    if pending then return end
    local now = GetTime()
    if not firstAt then Tick(now) end
    if firstAt then Engage(now) end
    if dstGUID and dstName and (not aggro or find(sub, "SWING", 1, true)) then
        local pet = dstFlags ~= nil and band(dstFlags, F_PLAYER) == 0
        aggro = { guid = dstGUID, name = dstName, owner = pet and RecPull.Owner(dstGUID, dstName, dstFlags) or nil }
        bossAt = bossAt or now
    end
    pending = { at = now, boss = boss }
end
local function Flush(now)
    local p = pending
    pending = nil
    local d = ns.pullWho
    local list = {}
    if aggro and now - bossAt <= d.window + d.delay then
        local age = floor((now - bossAt) * 10 + 0.5) / 10
        ns.Store.Append(ns.Recorder.Now(), ns.PullWho.SUB, aggro.guid, aggro.name, 0, nil, aggro.owner, 0, age)
        list[1] = { t = bossAt, src = aggro.name, owner = aggro.owner }
    elseif firstAt and now - firstAt <= d.window + d.delay and nFirst <= d.ties then
        local age = floor((now - firstAt) * 10 + 0.5) / 10
        local ts = ns.Recorder.Now()
        for i = 1, nFirst do
            local f = firsts[i]
            ns.Store.Append(ts, ns.PullWho.SUB, f.guid, f.name, 0, nil, f.owner, 0, age)
            list[i] = { t = firstAt, src = f.name, owner = f.owner }
        end
    end
    if p.boss and ns.PullToast and RecPull.Notify() then
        local pull = ns.PullWho.Decide(p.hit, list, touch)
        if pull then ns.PullToast.Show(RecPull.Message(pull)) end
    end
    wipe(touch)
    bossAt, aggro = nil, nil
end
function RecPull.Notify()
    return ns.GetDB().settings.notePull ~= false
end
function RecPull.SetNotify(on)
    if on then ns.GetDB().settings.notePull = nil else ns.GetDB().settings.notePull = false end
end
local ICON_MELEE = "Interface\\Icons\\INV_Sword_04"
local ICON_BODY = "Interface\\Icons\\Ability_Warrior_Charge"
local PULL_SPELLS = { 31935, 57755, 49576, 45477, 56222, 62124, 355, 100, 20252, 23922, 6343, 20243, 6572, 78, 3018,
    5019, 2764, 6795, 16857, 770, 8921, 5176, 2912, 33878, 6807, 34477, 75, 3044, 56641, 1978, 1130, 116, 133, 30455,
    44614, 686, 172, 348, 8092, 589, 585, 403, 8050, 1752, 57934, 47541, 45462, 49184, 53595, 53600, 26573, 879, 2649,
    16827, 17253, 3716, 31707, 47468 }
local pullIcons
local function SpellIcon(pull)
    local icon = pull.sid and ns.SpellIcon(pull.sid)
    if icon then return icon end
    icon = select(3, GetSpellInfo(pull.spell))
    if icon then return icon end
    if not pullIcons then
        pullIcons = {}
        for i = 1, #PULL_SPELLS do
            local name, _, tex = GetSpellInfo(PULL_SPELLS[i])
            if name and tex then pullIcons[name] = tex end
        end
    end
    return pullIcons[pull.spell]
end
function RecPull.Message(pull)
    local W = ns.PullWho
    local how = W.How(pull)
    local who = pull.src
    if pull.owner then
        who, how = pull.owner, format(ns.T("sum.pull.line"), pull.src, how)
    elseif pull.pet then
        who = W.Who(pull)
    end
    local icon = pull.pet and (ns.SpellIcon(summonSpell[pull.src]) or select(3, GetSpellInfo(pull.src))
        or select(10, GetItemInfo(pull.src))) or nil
    if icon then
    elseif pull.body then
        icon = ICON_BODY
    elseif pull.spell then
        icon = SpellIcon(pull)
    else
        icon = ICON_MELEE
    end
    local m = { icon = icon, who = who, class = ns.Encounters.ClassOf(who), how = how }
    local by, sec, ends = ns.PullTimer.AtPull()
    if by then
        local early = ends - pull.t
        if early > ns.pullTimer.early then
            m.timer = format(ns.T("pull.timer"), sec, by)
            m.early = format(ns.T("sum.pull.early"), ns.Fixed(early))
        else
            m.timer = format(ns.T("sum.pull.timer"), sec, by)
        end
    end
    return m
end
function RecPull.Step(dt)
    local now = GetTime()
    if pending then
        if not firstAt then Tick(now) end
        if firstAt then Engage(now) end
        if now - pending.at >= ns.pullWho.delay then Flush(now) end
        return
    end
    local live = ns.Store.Live()
    if live and live.pull then return end
    elapsed = elapsed + dt
    if not dirty and elapsed < ns.pullWho.period then return end
    elapsed, dirty = 0, false
    Tick(now)
    if firstAt then Engage(now) end
end
local flags = CreateFrame("Frame")
flags:RegisterEvent("UNIT_FLAGS")
flags:RegisterEvent("PLAYER_REGEN_DISABLED")
flags:SetScript("OnEvent", function(_, ev, unit)
    if ev == "PLAYER_REGEN_DISABLED" or GROUP[unit] then dirty = true end
end)
function RecPull.Forget()
    pending = nil
    wipe(touch)
    bossAt, aggro = nil, nil
end
