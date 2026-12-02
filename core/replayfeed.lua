local _, ns = ...
local format = string.format
local band = bit.band
local tsort = table.sort
local concat = table.concat
local F_PLAYER = 0x400
local F_HOSTILE = 0x40
local RAW_LIMIT = 6000
local ROW_LIMIT = 2500
local MERGE = 1
local SAME = 3
local HERO_GAP = 10
local DEATH_NEAR = 1.5
local NAMES_MAX = 4
local FC = {}
ns.ReplayFeedCore = FC
local function Fill(set, list)
    if not list then return end
    if #list > 0 then
        for i = 1, #list do set[ns.SpellKey(list[i]) or list[i]] = true end
    else
        for k, v in pairs(list) do
            if v then set[ns.SpellKey(k) or k] = true end
        end
    end
end
local function Keyed(map)
    local out = {}
    for k, v in pairs(map or {}) do out[ns.SpellKey(k) or k] = v end
    return out
end
local function Ids(set, trig)
    if not trig then return end
    for k = 2, #trig do set[trig[k]] = true end
end
local function PhaseIds(boss)
    local set = {}
    local def = ns.bossPhases and ns.bossPhases[boss]
    if not def then return set end
    for j = 2, #(def.steps or {}) do
        local on = def.steps[j].on or {}
        for k = 1, #on do Ids(set, on[k]) end
    end
    for _, w in pairs(def.waves or {}) do Ids(set, w.on) end
    return set
end
local function KeyDispels(boss)
    local set = {}
    local FD = ns.replayFeed
    local b = FD.bosses[boss]
    Fill(set, b and b.dispels)
    local def = ns.summaries and ns.summaries[boss]
    for i = 1, def and def.blocks and #def.blocks or 0 do
        local bl = def.blocks[i]
        if bl.kind == "dispels" and bl.spell then set[ns.SpellKey(bl.spell)] = true end
        if bl.kind == "removed" then Fill(set, bl.spells) end
    end
    return set
end
function FC.New(fight)
    local FD = ns.replayFeed
    local D = ns.replayData
    local boss = fight.boss
    local b = FD.bosses[boss] or {}
    local casts, auras, defs, selfRez = {}, {}, {}, {}
    Fill(casts, D and D.feed and D.feed[boss])
    Fill(casts, b.casts)
    Fill(auras, b.auras)
    for i = 1, D and #D.states or 0 do
        local st = D.states[i]
        if st.feed and st.imp then auras[ns.SpellKey(st.name)] = true end
    end
    for id, d in pairs(ns.defensives or {}) do
        if not d.item then defs[ns.SpellKey(id)] = true end
    end
    local acts = ns.actions
    Fill(selfRez, acts and acts.selfRez)
    local aim = nil
    local pools = D and D.pools and D.pools[boss]
    for i = 1, pools and #pools or 0 do
        if pools[i].aim then
            aim = aim or {}
            aim[ns.SpellKey(pools[i].spell)] = pools[i].aim
        end
    end
    local db = ns.GetDB()
    return {
        fight = fight, from = fight.from, to = fight.to, players = fight.players or {},
        bosses = ns.Index.BossKeys(fight), pets = ns.Store and ns.Store.Pets and ns.Store.Pets(fight) or db and db.pets or {}, owners = {},
        casts = casts, auras = auras, hits = Keyed(b.hits), keyDisp = KeyDispels(boss), skipIds = PhaseIds(boss),
        help = Keyed(FD.help), quiet = Keyed(FD.quiet), hero = Keyed(FD.hero), taunts = Keyed(FD.taunts), pre = Keyed(FD.pre), defs = defs, selfRez = selfRez,
        stone = acts and ns.SpellKey(acts.stone), stoneId = acts and acts.stoneId,
        valkyr = D ~= nil and D.valkyr ~= nil and D.valkyr.boss == boss,
        veh = {}, dead = {}, stoneT = {}, last = {}, heroAt = -1e9, auraIds = {}, helpIds = {},
        aim = aim, aimAt = {}, btT = {}, btN = {},
        r = { n = 0, t = {}, kind = {}, icon = {}, imp = {}, key = {}, head = {}, obj = {}, who = {}, text = {},
              tip = {}, lane = {}, to = {}, target = {} },
    }
end
local function Row(fc, ts, kind, icon, imp, key, head, obj, who, text, tip, lane, to, target)
    local r = fc.r
    if r.n >= RAW_LIMIT then return end
    local n = r.n + 1
    r.n = n
    r.t[n], r.kind[n], r.icon[n], r.imp[n] = ts - fc.from, kind, icon or 0, imp and true or false
    r.key[n], r.head[n], r.obj[n], r.who[n] = key, head, obj, who
    r.text[n], r.tip[n], r.lane[n], r.to[n] = text, tip or text, lane or who, to or false
    r.target[n] = target
end
function FC.Add(fc, ts, kind, icon, imp, who, text)
    Row(fc, ts, kind, icon, imp, false, text, false, who, text)
end
local function Fresh(fc, key, ts, gap)
    local last = fc.last[key]
    fc.last[key] = ts
    return not last or ts - last >= gap
end
local function WithClass(name)
    local cls = ns.Encounters.ClassOf(name)
    if not cls then return name end
    return format(ns.T("rep.f.class"), name, ns.T("cls." .. cls))
end
local function Actor(fc, srcGUID, src, srcFlags)
    if src and fc.players[src] then return src end
    if not srcGUID then return nil end
    local owner = fc.owners[srcGUID] or fc.pets[srcGUID]
    if owner and fc.players[owner] then return owner end
    return nil
end
local function Enemy(srcFlags)
    return srcFlags ~= nil and band(srcFlags, F_HOSTILE) > 0 and band(srcFlags, F_PLAYER) == 0
end
local function BossCast(fc, ts, dst, spell, id)
    local n = tonumber(id)
    if n and fc.skipIds[n] then return end
    if not Fresh(fc, "c" .. spell, ts, SAME) then return end
    local on = dst and fc.players[dst] and dst or false
    local text = on and format(ns.T("rep.f.cast"), spell, on) or spell
    Row(fc, ts, "boss", n, true, "b|" .. spell, spell, false, on, text)
end
local function AimFlush(fc, guid, on)
    local cast = fc.aimAt[guid]
    if not cast then return end
    fc.aimAt[guid] = nil
    BossCast(fc, cast.t, on, cast.spell, cast.id)
end
local function AimCast(fc, ts, guid, spell, id, win)
    AimFlush(fc, guid, nil)
    fc.aimAt[guid] = { t = ts, spell = spell, id = id, win = win }
    local bt = fc.btT[guid]
    if bt and ts - bt <= -win[1] and fc.btN[guid] then AimFlush(fc, guid, fc.btN[guid]) end
end
local function AimTarget(fc, ts, guid, dst)
    if not guid then return end
    local on = dst and fc.players[dst] and dst or false
    fc.btT[guid], fc.btN[guid] = ts, on
    local cast = fc.aimAt[guid]
    if not cast then return end
    if ts - cast.t > cast.win[2] then
        AimFlush(fc, guid, nil)
    elseif on then
        AimFlush(fc, guid, on)
    end
end
local function BossAura(fc, ts, dst, spell, id)
    local c = fc.last["c" .. spell]
    if c and ts - c < SAME then return end
    if not Fresh(fc, "a" .. spell .. dst, ts, SAME) then return end
    local n = tonumber(id)
    if n then fc.auraIds[n] = true end
    Row(fc, ts, "boss", n, true, "b|" .. spell, spell, false, dst, format(ns.T("rep.f.on"), spell, dst))
end
local function BossHit(fc, ts, spell, id, gap)
    if not Fresh(fc, "h" .. spell, ts, gap) then return end
    Row(fc, ts, "boss", tonumber(id), true, "b|" .. spell, spell, false, false, spell)
end
local function Help(fc, ts, who, dst, spell, id)
    local to = dst and dst ~= who and fc.players[dst] and dst or nil
    if not Fresh(fc, "p" .. spell .. who .. (to or ""), ts, SAME) then return end
    local text, tip
    if to then
        text = format(ns.T("rep.f.given"), spell, to, who)
        tip = format(ns.T("rep.f.given"), spell, to, WithClass(who))
    else
        text = format(ns.T("rep.f.on"), spell, who)
        tip = format(ns.T("rep.f.on"), spell, WithClass(who))
    end
    Row(fc, ts, "help", tonumber(id), false, "p|" .. spell .. "|" .. who, spell, false, to or who, text, tip, who,
        nil, dst and fc.players[dst] and dst or false)
end
local function Taunt(fc, ts, who, dst, spell, id)
    if not Fresh(fc, "t" .. spell .. who .. (dst or ""), ts, SAME) then return end
    local text, tip
    if dst and dst ~= who then
        text = format(ns.T("rep.f.given"), spell, dst, who)
        tip = format(ns.T("rep.f.given"), spell, dst, WithClass(who))
    else
        dst = nil
        text = format(ns.T("rep.f.on"), spell, who)
        tip = format(ns.T("rep.f.on"), spell, WithClass(who))
    end
    Row(fc, ts, "taunt", tonumber(id), false, "t|" .. spell .. "|" .. who, spell, false, who, text, tip, who, dst, dst or false)
end
local function Defensive(fc, ts, who, dst, spell, id)
    local to = dst and dst ~= who and fc.players[dst] and dst or nil
    local on = to or who
    if not Fresh(fc, "d" .. spell .. on, ts, SAME) then return end
    local text, tip
    if to then
        text = format(ns.T("rep.f.given"), spell, to, who)
        tip = format(ns.T("rep.f.given"), spell, to, WithClass(who))
    else
        text = format(ns.T("rep.f.on"), spell, who)
        tip = format(ns.T("rep.f.on"), spell, WithClass(who))
    end
    Row(fc, ts, "def", tonumber(id), false, "d|" .. spell, spell, false, on, text, tip, who,
        nil, dst and fc.players[dst] and dst or false)
end
local function Hero(fc, ts, who, spell, id)
    if ts - fc.heroAt < HERO_GAP then return end
    fc.heroAt = ts
    Row(fc, ts, "hero", tonumber(id), true, false, spell, false, who, format(ns.T("rep.f.on"), spell, who),
        format(ns.T("rep.f.on"), spell, WithClass(who)), who, nil, false)
end
local function Rez(fc, ts, dst, by, spell, id)
    fc.dead[dst] = nil
    local text, tip
    if by == dst then
        text = format(ns.T("rep.f.rez.self"), dst, spell or "?")
        tip = format(ns.T("rep.f.rez.self"), WithClass(dst), spell or "?")
    else
        text = format(ns.T("rep.f.rez"), dst, by)
        tip = spell and format(ns.T("rep.f.rez.tip"), dst, WithClass(by), spell) or text
    end
    Row(fc, ts, "death", tonumber(id), true, false, ns.T("rep.f.rez.head"), false, dst, text, tip)
end
local function Dispel(fc, ts, sub, who, dst, dstFlags, a1, a2, a4, a5)
    local what = type(a5) == "string" and a5 or nil
    if not what then return end
    local on = dst or "?"
    local text = format(ns.T("rep.f.dispel"), what, on, who)
    local tip = format(ns.T("rep.f.dispel.tip"), what, on, WithClass(who), tostring(a2))
    if sub == "SPELL_STOLEN" then tip = tip .. "\n" .. ns.T("rep.f.stolen") end
    local icon = tonumber(a4) or tonumber(a1)
    Row(fc, ts, "dispel", icon, fc.keyDisp[ns.SpellKey(a4) or 0] == true, "x|" .. what, ns.T("rep.f.dispel.head"),
        what, on, text, tip, who, nil, dst or false)
end
local function Kick(fc, ts, who, dst, a1, a2, a5)
    local what = type(a5) == "string" and a5 or "?"
    local text = format(ns.T("rep.f.kick"), what, who)
    local tip = format(ns.T("rep.f.kick.tip"), what, dst or "?", WithClass(who), tostring(a2))
    Row(fc, ts, "kick", tonumber(a1), false, "k|" .. what, ns.T("rep.f.kick.head"), what, who, text, tip)
end
local function OwnCast(fc, ts, who, a1, a2, sk)
    local d = fc.dead[who]
    if d then
        if sk and fc.selfRez[sk] then
            Rez(fc, ts, who, who, a2, a1)
        elseif fc.stoneT[who] and math.abs(fc.stoneT[who] - d) <= DEATH_NEAR then
            Rez(fc, ts, who, who, ns.SpellName(fc.stoneId), a1)
        end
    end
end
local function OnCast(fc, ts, sub, srcGUID, src, srcFlags, dstGUID, dst, a1, a2, sk)
    if type(a2) ~= "string" or not sk then return end
    if Enemy(srcFlags) or fc.bosses[ns.NpcKey(srcGUID) or 0] then
        local win = fc.aim and fc.aim[sk]
        if win and srcGUID and fc.casts[sk] then
            if sub == "SPELL_CAST_START" then AimCast(fc, ts, srcGUID, a2, a1, win) end
        elseif fc.casts[sk] then
            BossCast(fc, ts, dst, a2, a1)
        end
        return
    end
    local who = Actor(fc, srcGUID, src, srcFlags)
    if not who then return end
    if sub == "SPELL_SUMMON" then
        if dstGUID then fc.owners[dstGUID] = who end
        return
    end
    if sub ~= "SPELL_CAST_SUCCESS" then return end
    OwnCast(fc, ts, who, a1, a2, sk)
    if fc.quiet[sk] then return end
    if fc.taunts[sk] then
        if who == src then Taunt(fc, ts, who, dst, a2, a1) end
        return
    end
    local help = fc.help[sk]
    if help then
        fc.helpIds[sk] = fc.helpIds[sk] or tonumber(a1)
        Help(fc, ts, who, dst, a2, a1)
    elseif fc.hero[sk] then
        Hero(fc, ts, who, a2, a1)
    elseif fc.defs[sk] then
        Defensive(fc, ts, who, dst, a2, a1)
    end
end
local function OnApplied(fc, ts, srcGUID, src, srcFlags, dst, a1, a2, sk)
    if type(a2) ~= "string" or not sk or not dst or not fc.players[dst] then return end
    if fc.auras[sk] and (not src or Enemy(srcFlags) or fc.bosses[ns.NpcKey(srcGUID) or 0]) then
        BossAura(fc, ts, dst, a2, a1)
        return
    end
    local who = Actor(fc, srcGUID, src, srcFlags)
    if not who or fc.quiet[sk] then return end
    local cast = fc.helpIds[sk]
    local procs = ns.replayFeed.procs
    if fc.help[sk] == true and who ~= dst and (not cast or cast == tonumber(a1)) and not (procs and procs[tonumber(a1) or 0]) then
        Help(fc, ts, who, dst, a2, a1)
    elseif fc.defs[sk] and who == dst then
        Defensive(fc, ts, who, nil, a2, a1)
    end
end
local function OnVehicle(fc, ts, src, on)
    if not fc.valkyr or not src or not fc.players[src] then return end
    if on and not fc.veh[src] then
        Row(fc, ts, "boss", ns.replayData.valkyr.icon, true, "v|", ns.T("rep.f.valkyr.head"), false, src,
            format(ns.T("rep.f.valkyr"), src))
    end
    fc.veh[src] = on or nil
end
function FC.Pre(fc, ts, sub, srcGUID, src, srcFlags, dstGUID, dst, a1, a2, sk)
    if sub ~= "SPELL_CAST_SUCCESS" or ts < fc.from - ns.replayFeed.preWin then return end
    if not sk then sk = ns.SpellOf(sub, a1) end
    if sk and fc.pre[sk] then OnCast(fc, ts, sub, srcGUID, src, srcFlags, dstGUID, dst, a1, a2, sk) end
end
function FC.Event(fc, ts, sub, srcGUID, src, srcFlags, dstGUID, dst, dstFlags, a1, a2, a4, a5, sk)
    if sk == nil then
        sk = ns.SpellOf(sub, a1)
    elseif not sk then
        sk = nil
    end
    if sub == "SPELL_AURA_APPLIED" then
        OnApplied(fc, ts, srcGUID, src, srcFlags, dst, a1, a2, sk)
    elseif sub == "SPELL_CAST_SUCCESS" or sub == "SPELL_CAST_START" or sub == "SPELL_SUMMON" then
        OnCast(fc, ts, sub, srcGUID, src, srcFlags, dstGUID, dst, a1, a2, sk)
    elseif sub == "SPELL_DAMAGE" then
        if sk and fc.hits[sk] and a2 and dst and fc.players[dst] and (Enemy(srcFlags) or not src) then
            BossHit(fc, ts, a2, a1, fc.hits[sk])
        end
    elseif sub == "SPELL_DISPEL" or sub == "SPELL_STOLEN" then
        local who = Actor(fc, srcGUID, src, srcFlags)
        if who then Dispel(fc, ts, sub, who, dst, dstFlags, a1, a2, a4, a5) end
    elseif sub == "SPELL_INTERRUPT" then
        local who = Actor(fc, srcGUID, src, srcFlags)
        if who then Kick(fc, ts, who, dst, a1, a2, a5) end
    elseif sub == "UNIT_DIED" then
        if dst and fc.players[dst] then
            fc.dead[dst] = ts
            fc.veh[dst] = nil
            Row(fc, ts, "death", "death", true, "death", ns.T("rep.f.death.head"), false, dst,
                format(ns.T("rep.f.death"), dst))
        end
    elseif sub == "SPELL_RESURRECT" then
        if dst and fc.dead[dst] and ts <= fc.to then Rez(fc, ts, dst, src or "?", a2, a1) end
    elseif sub == "SPELL_AURA_REMOVED" then
        if sk and sk == fc.stone and dst and fc.players[dst] then fc.stoneT[dst] = ts end
    elseif sub == "FW_BTGT" then
        if fc.aim then AimTarget(fc, ts, srcGUID, dst) end
    elseif sub == "FW_VEH" then
        OnVehicle(fc, ts, src, tonumber(a1) == 1)
    elseif sub == "FW_MARK" and ns.DevMarks then
        local line = ns.DevMarks.Line(a1, a2)
        Row(fc, ts, "phase", "phase", true, false, line, false, false, line,
            src and format(ns.T("dev.mark.by"), line, src) or line)
    end
end
local function Phases(fc, res)
    if not res then return end
    local def = ns.bossPhases and ns.bossPhases[fc.fight.boss]
    for k = 2, #res.spans do
        local label = ns.T(res.spans[k].label)
        Row(fc, fc.from + res.spans[k].from, "phase", "phase", true, false, label, false, false, label)
    end
    for kind, times in pairs(res.waves) do
        local w = def and def.waves and def.waves[kind]
        local label = w and ns.T(w.label) or kind
        local ids = {}
        Ids(ids, w and w.on)
        for id in pairs(ids) do
            if fc.auraIds[id] then times = {} end
        end
        for i = 1, #times do
            Row(fc, fc.from + times[i], "phase", "wave", true, false, label, false, false,
                format(ns.T("rep.f.wave"), label, i))
        end
    end
end
local function Names(names)
    if #names <= NAMES_MAX then return concat(names, ", ") end
    local out = {}
    for i = 1, NAMES_MAX do out[i] = names[i] end
    return format(ns.T("rep.f.more"), concat(out, ", "), #names - NAMES_MAX)
end
local function AddUse(L, g, r, i)
    local target = r.target[i]
    if target == nil then return end
    local action = L.fdAction[g]
    if not action then
        action = { spell = r.obj[i] or r.head[i], uses = {} }
        L.fdAction[g] = action
    end
    local uses = action.uses
    uses[#uses + 1] = { by = r.lane[i], target = target, t = r.t[i] }
end
local function Merge(L, r, order)
    local open, cnt, names, seen, tips, heads, objs = {}, {}, {}, {}, {}, {}, {}
    local n = 0
    for o = 1, #order do
        local i = order[o]
        local key = r.key[i]
        local g = key and open[key]
        if g and r.t[i] - L.fdT[g] <= MERGE then
            AddUse(L, g, r, i)
            cnt[g] = cnt[g] + 1
            local who = r.who[i]
            if who and not seen[g][who] then
                seen[g][who] = true
                names[g][#names[g] + 1] = who
            end
            local to = r.to[i]
            if to and not seen[g][to] then
                seen[g][to] = true
                names[g][#names[g] + 1] = to
            end
            tips[g][#tips[g] + 1] = r.tip[i]
            if r.imp[i] then L.fdImp[g] = true end
        elseif n < ROW_LIMIT then
            n = n + 1
            L.fdT[n], L.fdIcon[n], L.fdText[n], L.fdImp[n], L.fdKind[n] = r.t[i], r.icon[i], r.text[i], r.imp[i],
                r.kind[i]
            L.fdWho[n] = r.who[i] or false
            L.fdLane[n] = r.lane[i] or false
            AddUse(L, n, r, i)
            cnt[n], names[n], seen[n], tips[n] = 1, {}, {}, { r.tip[i] }
            local who = r.who[i]
            if who then
                seen[n][who] = true
                names[n][1] = who
            end
            local to = r.to[i]
            if to and not seen[n][to] then
                seen[n][to] = true
                names[n][#names[n] + 1] = to
            end
            if key then open[key] = n end
            heads[n], objs[n] = r.head[i], r.obj[i]
        end
    end
    for g = 1, n do
        if cnt[g] > 1 then
            local head, obj = heads[g], objs[g]
            if obj then
                L.fdText[g] = format(ns.T("rep.f.many"), head, cnt[g], obj)
            else
                L.fdText[g] = format(ns.T("rep.f.on"), head, Names(names[g]))
            end
            L.fdTip[g] = concat(tips[g], "\n")
        else
            L.fdTip[g] = tips[g][1]
        end
        if #names[g] > 1 then L.fdAll[g] = names[g] end
    end
    L.nf = n
end
local kept = setmetatable({}, { __mode = "k" })
local KEEP = 2
local keptOrder = {}
local function Put(fight, f)
    kept[fight] = f
    if keptOrder[1] == fight then return end
    for i = 2, #keptOrder do
        if keptOrder[i] == fight then
            table.remove(keptOrder, i)
            break
        end
    end
    table.insert(keptOrder, 1, fight)
    while #keptOrder > KEEP do kept[table.remove(keptOrder)] = nil end
end
function FC.Pack(L)
    return { lang = ns.lang, n = L.nf or 0, t = L.fdT, icon = L.fdIcon, text = L.fdText, tip = L.fdTip, imp = L.fdImp,
             kind = L.fdKind, who = L.fdWho, all = L.fdAll or {}, by = L.fdLane or {}, action = L.fdAction }
end
function FC.Peek(fight)
    local f = kept[fight]
    if f and f.lang == ns.lang then return f end
    local s = ns.Summary and ns.Summary.Peek(fight)
    f = s and s.feed
    if f and f.lang == ns.lang then
        Put(fight, f)
        return f
    end
    return nil
end
function FC.Keep(fight, f)
    Put(fight, f)
end
function FC.Reset(keep)
    for f in pairs(kept) do
        if not (keep and keep[f]) then kept[f] = nil end
    end
    for i = #keptOrder, 1, -1 do
        if not kept[keptOrder[i]] then table.remove(keptOrder, i) end
    end
end
function FC.Held()
    local n = 0
    for _ in pairs(kept) do n = n + 1 end
    return n
end
function FC.Reuse(L, f, res)
    local rows = {}
    for i = 1, f.n do rows[i] = { t = f.t[i], i = i } end
    for k = 2, res and #res.spans or 0 do
        local sp = res.spans[k]
        if sp.key == "gone" then rows[#rows + 1] = { t = sp.from, label = ns.T(sp.label) } end
    end
    tsort(rows, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        return (a.i or 1e9) < (b.i or 1e9)
    end)
    L.fdT, L.fdIcon, L.fdText, L.fdImp, L.fdKind, L.fdTip = {}, {}, {}, {}, {}, {}
    L.fdWho, L.fdAll, L.fdLane, L.fdAction = {}, {}, {}, {}
    for n = 1, #rows do
        local r = rows[n]
        local i = r.i
        if i then
            L.fdT[n], L.fdIcon[n], L.fdText[n], L.fdImp[n], L.fdKind[n] = f.t[i], f.icon[i], f.text[i], f.imp[i], f.kind[i]
            L.fdTip[n], L.fdWho[n], L.fdLane[n] = f.tip[i], f.who[i] or false, f.by[i] or f.who[i] or false
            if f.all[i] then L.fdAll[n] = f.all[i] end
            if f.action then L.fdAction[n] = f.action[i] end
        else
            L.fdT[n], L.fdIcon[n], L.fdText[n], L.fdImp[n], L.fdKind[n] = r.t, "phase", r.label, true, "phase"
            L.fdTip[n], L.fdWho[n], L.fdLane[n] = r.label, false, false
        end
    end
    L.nf = #rows
    L.feedRaw = f.n
end
function FC.Done(fc, L, res)
    for guid in pairs(fc.aimAt) do AimFlush(fc, guid, nil) end
    Phases(fc, res)
    local r = fc.r
    local order = {}
    local death = ns.T("rep.f.death.head")
    for i = 1, r.n do
        local who = r.who[i]
        if (r.kind[i] == "def" or r.kind[i] == "help") and who and L.tanks[who] then r.imp[i] = true end
        local feigned = r.head[i] == death and who and ns.Encounters.ClassOf(who) == "HUNTER"
            and not ns.Encounters.RealDeath(fc.fight, who, fc.from + r.t[i])
        local selfDef = r.kind[i] == "def" and not L.tanks[r.lane[i] or ""]
        if not (feigned or selfDef) then order[#order + 1] = i end
    end
    local T = r.t
    tsort(order, function(a, b)
        if T[a] ~= T[b] then return T[a] < T[b] end
        return a < b
    end)
    L.fdT, L.fdIcon, L.fdText, L.fdImp, L.fdKind, L.fdTip = {}, {}, {}, {}, {}, {}
    L.fdWho, L.fdAll, L.fdLane, L.fdAction = {}, {}, {}, {}
    Merge(L, r, order)
    L.feedRaw = r.n
end
