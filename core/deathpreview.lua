local _, ns = ...
local floor = math.floor
local ceil = math.ceil
local max = math.max
local min = math.min
local find = string.find
local band = bit.band
local BEFORE = 8
local AFTER = 1
local SPOT_BEFORE = 4
local SPOT_AFTER = 4
local BIN = 0.5
local LOOK = 15
local SUM_SPAN = 5
local AURA_ROWS = 3
local CAST_GAP = 3
local CAST_MAX = 16
local OWN_MAX = 24
local BIG_MAX = 3
local DEATH_BACK = 1
local DEATH_AHEAD = 8
local KILL_SLACK = 0.3
local HP_BACK = 3
local KILL_WINDOW = ns.Deaths.KILL_WINDOW
local LOG_MAX = 12
local LOG_MERGE = 0.5
local LOG_FULL = 0.9
local LOG_HP_LAG = 0.25
local LOG_SAME = 0.05
local LOG_LEAD = 2
local LOCK_SLACK = 1
local HP_STEP = 0.01
local HP_SKEW = 0.3
local F_PLAYER = ns.F.PLAYER
local TRAIL_STEP = 0.25
local TRAIL_MIN_YD = 0.1
local ADD_HOLD = 4
local NEAR_YD = 20
local BOSS_NEAR_YD = 35
local FRAME_MIN_YD = 15
local FRAME_PAD_YD = 4
local FRAME_PASSES = 3
local SCENE_KEY = {}
local ENEMY_CASTS = { SPELL_CAST_START = true, SPELL_CAST_SUCCESS = true }
local PREVIEW_KINDS = { skull = true, death = true, killer = true, hit = true, aura = true, ticks = true,
                        stack = true, chased = true, blast = true, emote = true }
local DP = {}
ns.DeathPreview = DP
DP.BEFORE, DP.AFTER, DP.BIN, DP.AURA_ROWS = BEFORE, AFTER, BIN, AURA_ROWS
DP.LOG_MAX = LOG_MAX
function DP.Wants(kind)
    return kind ~= nil and PREVIEW_KINDS[kind] == true
end
local cache = setmetatable({}, { __mode = "k" })
local warmKeys = setmetatable({}, { __mode = "k" })
local warmed = setmetatable({}, { __mode = "k" })
local hasPos = setmetatable({}, { __mode = "k" })
local warming = setmetatable({}, { __mode = "k" })
local sceneFight = nil
local sceneReady = nil
local KEEP = 2
local WARM_WAIT = 30
local order = {}
local function Drop(fight)
    cache[fight], warmed[fight], hasPos[fight], warming[fight] = nil, nil, nil, nil
    local key = warmKeys[fight]
    if key then ns.Jobs.Cancel(key) end
    warmKeys[fight] = nil
end
local function Touch(fight)
    if order[1] == fight then return end
    for i = 2, #order do
        if order[i] == fight then
            table.remove(order, i)
            break
        end
    end
    table.insert(order, 1, fight)
    while #order > KEEP do Drop(table.remove(order)) end
end
local function New(who, at, death)
    local before = death and ns.Tune("preview") or SPOT_BEFORE
    local after = death and AFTER or SPOT_AFTER
    local n = ceil((before + after) / BIN)
    local pv = { who = who, at = at, death = death, before = before, after = after,
                 from = at - before, to = at + after, bin = BIN, n = n,
                 dmg = {}, abs = {}, heal = {}, over = {}, hpT = {}, hpV = {}, hpMax = 0,
                 bigT = {}, bigV = {}, bigId = {}, bigLabel = {}, kbV = 0, kbOver = 0,
                 auraId = {}, auraLabel = {}, auraMax = {}, auraCover = {}, auraLive = {}, auraSrc = {}, rows = {}, extra = 0,
                 spanAura = {}, spanFrom = {}, spanTo = {}, spanStack = {},
                 castT = {}, castId = {}, castLabel = {}, castSrc = {}, ownT = {},
                 defT = {}, defId = {}, defLabel = {},
                 dmgSum = 0, healSum = 0, lines = 0, ms = 0,
                 raw = { n = 0, t = {}, kind = {}, id = {}, label = {}, v = {}, src = {} },
                 logT = {}, logEnd = {}, logKind = {}, logId = {}, logLabel = {}, logV = {}, logN = {}, logSrc = {},
                 logHp = {}, logKill = {}, logFirst = 1, earlyDmg = 0, earlyHeal = 0 }
    if death then
        pv.sumFrom, pv.sumTo, pv.sumSpan = at - SUM_SPAN, at, SUM_SPAN
    else
        pv.sumFrom, pv.sumTo, pv.sumSpan = pv.from, pv.to, before + after
    end
    for b = 1, n do
        pv.dmg[b], pv.abs[b], pv.heal[b], pv.over[b] = 0, 0, 0, 0
    end
    return pv
end
function DP.BinOf(pv, ts)
    local b = ceil((ts - pv.from) / pv.bin - 1e-6)
    if b < 1 then return 1 end
    if b > pv.n then return pv.n end
    return b
end
local function Big(pv, ts, amount, id, label)
    local list = pv.bigV
    local slot = #list + 1
    if slot > BIG_MAX then
        if amount <= list[BIG_MAX] then return end
        slot = BIG_MAX
    end
    while slot > 1 and list[slot - 1] < amount do
        pv.bigT[slot], pv.bigV[slot] = pv.bigT[slot - 1], list[slot - 1]
        pv.bigId[slot], pv.bigLabel[slot] = pv.bigId[slot - 1], pv.bigLabel[slot - 1]
        slot = slot - 1
    end
    pv.bigT[slot], pv.bigV[slot], pv.bigId[slot], pv.bigLabel[slot] = ts, amount, id or false, label
end
local function AuraRow(pv, open, key, id, label, src)
    local row = open[key]
    if row then return row end
    row = #pv.auraLabel + 1
    pv.auraId[row], pv.auraLabel[row], pv.auraMax[row], pv.auraCover[row] = id or false, label, 0, 0
    pv.auraLive[row] = false
    pv.auraSrc[row] = src or ""
    open[key] = row
    return row
end
local function OpenSpan(pv, live, row, ts, stack)
    local k = #pv.spanAura + 1
    pv.spanAura[k], pv.spanFrom[k], pv.spanTo[k], pv.spanStack[k] = row, max(ts, pv.from), pv.to, stack
    live[row] = k
    if stack > pv.auraMax[row] then pv.auraMax[row] = stack end
end
local function CloseSpan(pv, live, row, ts)
    local k = live[row]
    if not k then return end
    pv.spanTo[k] = min(max(ts, pv.from), pv.to)
    live[row] = nil
end
local function IsAuraSub(sub)
    return sub == "SPELL_AURA_APPLIED" or sub == "SPELL_AURA_REFRESH" or sub == "SPELL_AURA_REMOVED"
        or sub == "SPELL_AURA_APPLIED_DOSE" or sub == "SPELL_AURA_REMOVED_DOSE"
end
local function FromEnemy(fight, who, srcName, srcFlags, id)
    if srcName == who then
        return not (id and ((ns.lockouts or {})[id] or (ns.debuffNoise or {})[id]))
    end
    if srcName == nil then return true end
    if fight.players[srcName] then return false end
    return srcFlags == nil or band(srcFlags, F_PLAYER) == 0
end
local function Lockout(pv, st, ts, sub, id, name)
    if sub == "SPELL_AURA_REMOVED" then
        if ts < pv.at - LOCK_SLACK then
            st.locks[id] = false
        elseif st.locks[id] == nil then
            st.locks[id] = tostring(name or id)
        end
    elseif ts <= pv.at then
        st.locks[id] = tostring(name or id)
    end
end
local function Materialize(pv, st)
    if st.started then return end
    st.started = true
    local keys = {}
    for key in pairs(st.pre) do keys[#keys + 1] = key end
    table.sort(keys, function(a, b) return st.pre[a].n < st.pre[b].n end)
    for i = 1, #keys do
        local key = keys[i]
        local a = st.pre[key]
        local row = AuraRow(pv, st.open, key, a.id, a.label, a.src)
        OpenSpan(pv, st.live, row, pv.from, a.stack)
    end
end
local function Aura(pv, st, ts, sub, src, a1, a2, a5)
    local key = tostring(a2 or a1)
    local id = tonumber(a1)
    if ts < pv.from then
        local cur = st.pre[key]
        if sub == "SPELL_AURA_REMOVED" then
            st.pre[key] = nil
        elseif not cur then
            st.preN = (st.preN or 0) + 1
            st.pre[key] = { id = id, label = key, src = src, stack = tonumber(a5) or 1, n = st.preN }
        elseif sub ~= "SPELL_AURA_REFRESH" and sub ~= "SPELL_AURA_APPLIED" then
            cur.stack = tonumber(a5) or cur.stack
        end
        return
    end
    Materialize(pv, st)
    local row = AuraRow(pv, st.open, key, id, key, src)
    local k = st.live[row]
    if sub == "SPELL_AURA_REMOVED" then
        if not k then OpenSpan(pv, st.live, row, pv.from, 1) end
        CloseSpan(pv, st.live, row, ts)
    elseif sub == "SPELL_AURA_APPLIED_DOSE" or sub == "SPELL_AURA_REMOVED_DOSE" then
        CloseSpan(pv, st.live, row, ts)
        OpenSpan(pv, st.live, row, k and ts or pv.from, tonumber(a5) or 1)
    elseif not k then
        OpenSpan(pv, st.live, row, ts, 1)
    end
end
local function EnemyCast(pv, st, ts, id, label, src)
    local last = st.seen[label]
    if last and ts - last < CAST_GAP then return end
    st.seen[label] = ts
    local k = #pv.castT + 1
    if k > CAST_MAX then return end
    pv.castT[k], pv.castId[k], pv.castLabel[k], pv.castSrc[k] = ts, id or false, label, src or ""
end
local function Raw(pv, ts, kind, id, label, v, src)
    local r = pv.raw
    local n = r.n + 1
    r.n = n
    r.t[n], r.kind[n], r.id[n], r.label[n], r.v[n], r.src[n] = ts, kind, id or false, label, v, src or false
end
local function Hit(pv, ts, sub, swing, srcName, srcPlayer, a1, a2, a3, a4, a5, a6, a7, a9)
    local amount, over, absorbed, id, label
    if sub == "ENVIRONMENTAL_DAMAGE" then
        amount, over, absorbed, label = tonumber(a2) or 0, tonumber(a3) or 0, tonumber(a7) or 0, ns.EnvName(a1)
    elseif swing then
        amount, over, absorbed, label = tonumber(a1) or 0, tonumber(a2) or 0, tonumber(a6) or 0, ns.T("tl.swing")
    else
        amount, over, absorbed = tonumber(a4) or 0, tonumber(a5) or 0, tonumber(a9) or 0
        id, label = tonumber(a1), tostring(a2 or a1)
    end
    if over < 0 then over = 0 end
    local b = DP.BinOf(pv, ts)
    pv.dmg[b] = pv.dmg[b] + amount
    pv.abs[b] = pv.abs[b] + absorbed
    if ts <= pv.sumTo and ts > pv.sumFrom then
        local net = amount - over + absorbed
        pv.dmgSum = pv.dmgSum + net
    end
    if amount > 0 then
        Big(pv, ts, amount, id, label)
        Raw(pv, ts, "d", id, label, amount, srcPlayer and srcName or nil)
    end
    if pv.death and ts <= pv.at + KILL_SLACK and (over > 0 or pv.kbOver == 0) then
        pv.kbT, pv.kbV, pv.kbOver, pv.kbId, pv.kbLabel, pv.kbSrc = ts, amount, over, id, label, srcName
    end
end
local function Soaked(pv, ts, amount)
    if amount <= 0 then return end
    local b = DP.BinOf(pv, ts)
    pv.abs[b] = pv.abs[b] + amount
    if ts <= pv.sumTo and ts > pv.sumFrom then pv.dmgSum = pv.dmgSum + amount end
end
local function Healed(pv, ts, srcName, a1, a2, a4, a5)
    local amount = tonumber(a4) or 0
    local over = tonumber(a5) or 0
    local eff = max(0, amount - over)
    if eff > 0 then
        local self = srcName == nil or srcName == pv.who
        Raw(pv, ts, "h", tonumber(a1), self and tostring(a2 or a1) or srcName, eff, not self and srcName or nil)
    end
    local b = DP.BinOf(pv, ts)
    pv.heal[b] = pv.heal[b] + eff
    pv.over[b] = pv.over[b] + min(amount, over)
    if ts <= pv.sumTo and ts > pv.sumFrom then pv.healSum = pv.healSum + eff end
end
local function ScanMine(fight, idx, pv, st)
    local who = pv.who
    local mine = idx.who[who] or {}
    local defensives = ns.defensives or {}
    local i = ns.Index.Seek(idx, mine, pv.from - LOOK - 1)
    while mine[i] do
        ns.Jobs.Step()
        local ts, sub, _, srcName, srcFlags, _, dstName, _, a1, a2, a3, a4, a5, a6, a7, _, a9
            = ns.Index.Read(idx, mine, i, 9)
        i = i + 1
        if ts and ts > pv.to then break end
        if ts and sub then
            pv.lines = pv.lines + 1
            if dstName == who and IsAuraSub(sub) then
                local id = tonumber(a1)
                if a4 == "DEBUFF" and FromEnemy(fight, who, srcName, srcFlags, id) then
                    Aura(pv, st, ts, sub, srcName, a1, a2, a5)
                elseif id and (ns.lockouts or {})[id] then
                    Lockout(pv, st, ts, sub, id, a2)
                end
            elseif ts >= pv.from then
                Materialize(pv, st)
                local swing = find(sub, "SWING", 1, true) ~= nil
                if dstName == who and find(sub, "_DAMAGE", 1, true) then
                    local player = srcName ~= who and srcFlags ~= nil and band(srcFlags, F_PLAYER) > 0
                    Hit(pv, ts, sub, swing, srcName, player, a1, a2, a3, a4, a5, a6, a7, a9)
                elseif dstName == who and find(sub, "_MISSED", 1, true) then
                    if (swing and a1 or a4) == "ABSORB" then Soaked(pv, ts, tonumber(swing and a2 or a5) or 0) end
                elseif dstName == who and find(sub, "_HEAL", 1, true) then
                    Healed(pv, ts, srcName, a1, a2, a4, a5)
                elseif srcName == who and sub == "SPELL_CAST_SUCCESS" then
                    local id = tonumber(a1)
                    if id and defensives[id] then
                        local k = #pv.defT + 1
                        pv.defT[k], pv.defId[k], pv.defLabel[k] = ts, id, tostring(a2 or a1)
                        Raw(pv, ts, "def", id, pv.defLabel[k], 0)
                    elseif #pv.ownT < OWN_MAX then
                        pv.ownT[#pv.ownT + 1] = ts
                    end
                elseif ENEMY_CASTS[sub] and srcName ~= who and srcFlags and band(srcFlags, F_PLAYER) == 0
                    and not fight.players[srcName or ""] then
                    EnemyCast(pv, st, ts, tonumber(a1), tostring(a2 or a1), srcName)
                end
            end
        end
    end
    Materialize(pv, st)
end
local function ScanCommon(idx, pv, st)
    local common = idx.common
    local i = ns.Index.Seek(idx, common, pv.from)
    while common[i] do
        ns.Jobs.Step()
        local ts, sub, _, srcName, _, _, _, _, a1, a2 = ns.Index.Read(idx, common, i, 2)
        i = i + 1
        if ts and ts > pv.to then break end
        if ts and ENEMY_CASTS[sub] then
            pv.lines = pv.lines + 1
            EnemyCast(pv, st, ts, tonumber(a1), tostring(a2 or a1), srcName)
        end
    end
end
local function PutHp(pv, st, ts, hpNow, hpMax)
    pv.lines = pv.lines + 1
    local pct = hpNow / hpMax
    pv.hpMax = hpMax
    local k = #pv.hpT
    if ts <= pv.from and k > 0 then
        pv.hpT[k], pv.hpV[k] = pv.from, pct
        st.last = pct
    elseif k == 0 or math.abs(pct - st.last) >= HP_STEP or (pct == 0) ~= (st.last == 0) then
        pv.hpT[k + 1], pv.hpV[k + 1] = max(ts, pv.from), pct
        st.last = pct
    end
end
local function ScanHp(idx, pv)
    local st = { last = -1 }
    local from = pv.from - HP_BACK
    local held, any = nil, false
    for _, seg in ipairs(idx.segs) do
        for ts, hpNow, hpMax in ns.Decode.Hp(seg, pv.who, from, pv.to) do
            ns.Jobs.Step()
            if ts > pv.to then break end
            if hpMax > 0 then
                if ts < from then
                    held = held or {}
                    held[1], held[2] = hpNow, hpMax
                else
                    if held and not any then PutHp(pv, st, from, held[1], held[2]) end
                    any = true
                    PutHp(pv, st, ts, hpNow, hpMax)
                end
            end
        end
    end
    if held and not any then PutHp(pv, st, from, held[1], held[2]) end
end
local function HpMarks(pv)
    local n = #pv.hpT
    if n == 0 then return end
    pv.hpStart = pv.hpV[1]
    local hit = pv.kbT and pv.at - pv.kbT <= KILL_WINDOW and pv.kbT or pv.at
    local cut = pv.death and hit - HP_SKEW or pv.at
    for k = 1, n do
        if pv.hpT[k] <= cut and (not pv.death or pv.hpV[k] > 0) then pv.hpAt = pv.hpV[k] end
    end
    if not pv.hpAt then pv.hpAt = pv.hpV[1] end
end
DP.HpMarks = HpMarks
local function TrackOf(scene, who)
    local tracks = scene.tracks
    for k = 1, #tracks do
        if tracks[k].name == who then return k end
    end
    return 0
end
local function Trail(m, tr, from, to)
    local R = ns.Replay
    local near = TRAIL_MIN_YD * m.ppy
    local n = 0
    local t = from
    while t <= to + 1e-6 do
        local x, y = R.PosAtTime(tr, t)
        if x >= 0 then
            if n > 0 and math.abs(m.trX[n] - x) < near and math.abs(m.trY[n] - y) < near then
                m.trT[n] = t
            else
                n = n + 1
                m.trX[n], m.trY[n], m.trT[n] = x, y, t
            end
        end
        t = t + TRAIL_STEP
    end
end
local function Around(m, scene, k, t)
    local R = ns.Replay
    R.Sample(scene, t)
    local states = scene.states
    for j = 1, #states do
        local st = states[j]
        if st.vis then
            if j == k then
                m.endX, m.endY, m.endDead = st.x, st.y, st.dead
            else
                local n = #m.nbX + 1
                m.nbX[n], m.nbY[n], m.nbDead[n], m.nbStale[n] = st.x, st.y, st.dead, st.stale
            end
        end
    end
    local boss = scene.bossState
    if boss.vis then m.bossX, m.bossY, m.bossName = boss.x, boss.y, scene.bossName or ns.EncName(scene.fight.boss) end
    local adds = scene.layers and scene.layers.adds or {}
    for i = 1, #adds do
        local a = adds[i]
        if a.from <= t and (a.to or t) > t then
            local x, y
            if a.chaseK and a.chaseTo and t < a.chaseTo then
                x, y = R.PosAtTime(scene.tracks[a.chaseK], t)
            else
                x, y = R.PosHold(a, t, ADD_HOLD)
            end
            if x >= 0 then m.addX[#m.addX + 1], m.addY[#m.addY + 1] = x, y end
        end
    end
end
local function Reach(m, cx, cy, px, py)
    local far = 0
    for i = 1, #px do
        local dx, dy = px[i] - cx, py[i] - cy
        local d = math.sqrt(dx * dx + dy * dy)
        if d > far then far = d end
    end
    return far + FRAME_PAD_YD * m.ppy
end
local function Near(m, px, py, x, y, fx, fy, lim)
    local dx, dy = x - fx, y - fy
    if dx * dx + dy * dy <= lim * lim then px[#px + 1], py[#py + 1] = x, y end
end
local function Frame(m)
    local ppy = m.ppy
    local fx, fy = m.endX, m.endY
    if not fx and #m.trX > 0 then fx, fy = m.trX[#m.trX], m.trY[#m.trY] end
    if not fx then
        m.cx, m.cy, m.half = m.dcx, m.dcy, m.dr
        return
    end
    local px, py = { fx }, { fy }
    for i = 1, #m.trX do px[#px + 1], py[#py + 1] = m.trX[i], m.trY[i] end
    for i = 1, #m.nbX do Near(m, px, py, m.nbX[i], m.nbY[i], fx, fy, NEAR_YD * ppy) end
    for i = 1, #m.addX do Near(m, px, py, m.addX[i], m.addY[i], fx, fy, NEAR_YD * ppy) end
    if m.bossX then Near(m, px, py, m.bossX, m.bossY, fx, fy, BOSS_NEAR_YD * ppy) end
    local l, r, t, b = fx, fx, fy, fy
    for i = 1, #px do
        l, r, t, b = min(l, px[i]), max(r, px[i]), min(t, py[i]), max(b, py[i])
    end
    local cx, cy = (l + r) / 2, (t + b) / 2
    local half = max(FRAME_MIN_YD * ppy, Reach(m, cx, cy, px, py))
    local ox, oy = fx - m.dcx, fy - m.dcy
    local inside = ox * ox + oy * oy <= m.dr * m.dr
    for _ = 1, FRAME_PASSES do
        if not inside then break end
        if half >= m.dr then
            cx, cy, half = m.dcx, m.dcy, m.dr
            break
        end
        local dx, dy = cx - m.dcx, cy - m.dcy
        local d = math.sqrt(dx * dx + dy * dy)
        local lim = m.dr - half
        if d <= lim then break end
        cx, cy = m.dcx + dx / d * lim, m.dcy + dy / d * lim
        half = max(half, Reach(m, cx, cy, px, py))
    end
    m.cx, m.cy, m.half = cx, cy, half
end
local function FillMap(fight, pv, scene)
    local p0 = debugprofilestop()
    local m = { level = 0, ppy = 1, dcx = 0, dcy = 0, dr = 1, cx = 0, cy = 0, half = 1,
                trX = {}, trY = {}, trT = {}, nbX = {}, nbY = {}, nbDead = {}, nbStale = {},
                addX = {}, addY = {}, endDead = false, tracks = 0, ms = 0 }
    pv.map = m
    if not scene then
        m.none = true
        m.ms = debugprofilestop() - p0
        return
    end
    m.room, m.level, m.ppy, m.tracks = scene.room, scene.floor, scene.ppy, #scene.tracks
    if m.room then
        m.dcx, m.dcy, m.dr = m.room.cx, m.room.cy, m.room.r
    else
        m.dcx, m.dcy, m.dr = scene.cx, scene.cy, scene.r
        m.gx, m.gy = scene.gx, scene.gy
    end
    local k = TrackOf(scene, pv.who)
    if k > 0 then Trail(m, scene.tracks[k], pv.from, pv.death and pv.at or pv.to) end
    Around(m, scene, k, pv.at)
    local kind, since, level = ns.Replay.GapAt(scene, pv.at)
    if kind == "away" then
        m.note = ns.Encounters.FloorNote(fight.boss, level)
        m.away = level
    elseif kind == "lost" then
        m.lost = since - fight.from
    end
    Frame(m)
    m.ms = debugprofilestop() - p0
end
function DP.Scene(fight, onDone, urgent)
    if sceneFight == fight and sceneReady ~= nil then return onDone(sceneReady) end
    if sceneFight ~= fight then
        ns.Jobs.Cancel(SCENE_KEY)
        sceneFight, sceneReady = fight, nil
    end
    ns.Index.Get(fight, function(idx)
        if sceneFight ~= fight then return end
        if not idx then
            sceneReady = false
            return onDone(false)
        end
        ns.Jobs.Run(SCENE_KEY, function()
            local frames = ns.Encounters.PosWindow(fight, idx, fight.from, fight.to)
            if #frames == 0 then return false end
            local scene = ns.Replay.Build(fight, frames)
            if ns.ReplayLayers then ns.ReplayLayers.Build(scene) end
            return scene
        end, function(scene)
            if sceneFight == fight then sceneReady = scene or false end
            onDone(scene or false)
        end, "prev.map", urgent)
    end, urgent)
end
function DP.Map(fight, pv, onDone)
    if pv.map then return onDone(pv) end
    DP.Scene(fight, function(scene)
        if not pv.map then FillMap(fight, pv, scene) end
        onDone(pv)
    end, true)
end
function DP.HasMap(fight)
    if sceneFight == fight and sceneReady ~= nil then return sceneReady ~= false end
    if hasPos[fight] then return true end
    if ns.Store.Bare(fight) then return false end
    local segs = ns.Encounters.Segs(fight)
    for k = 1, #segs do
        local s = segs[k]
        if next(s.pos or {}) or next(ns.RecCodec.LiveBufs(s, "pos") or {}) then
            Touch(fight)
            hasPos[fight] = true
            return true
        end
    end
    return false
end
local function HpAfter(pv, t)
    local best = false
    for k = 1, #pv.hpT do
        if pv.hpT[k] <= t then best = pv.hpV[k] else break end
    end
    return best
end
local function Log(pv)
    local r = pv.raw
    pv.raw = nil
    local from, to = pv.sumFrom, pv.sumTo
    if pv.death then
        from, to = pv.from, pv.kbT or (pv.at + KILL_SLACK)
        for k = #pv.hpT, 1, -1 do
            if pv.hpT[k] <= pv.at and pv.hpV[k] >= LOG_FULL then
                from = max(from, pv.hpT[k] - LOG_LEAD)
                break
            end
        end
    end
    local n = 0
    for k = 1, r.n do
        local ts, kind, label, src = r.t[k], r.kind[k], r.label[k], r.src[k]
        if ts >= from and ts <= to then
            if n > 0 and kind ~= "def" and pv.logKind[n] == kind and pv.logLabel[n] == label and pv.logSrc[n] == src
                and ts - pv.logT[n] <= LOG_MERGE and not pv.logKill[n] then
                pv.logN[n], pv.logV[n], pv.logEnd[n] = pv.logN[n] + 1, pv.logV[n] + r.v[k], ts
            else
                n = n + 1
                pv.logT[n], pv.logEnd[n], pv.logKind[n], pv.logId[n], pv.logLabel[n] = ts, ts, kind, r.id[k], label
                pv.logV[n], pv.logN[n], pv.logSrc[n], pv.logKill[n] = r.v[k], 1, src, false
            end
            if kind == "d" and pv.kbT == ts and pv.kbLabel == label then pv.logKill[n] = true end
        end
    end
    for k = 1, n do
        local t = pv.logEnd[k] + LOG_HP_LAG
        local q = k + 1
        while q <= n and pv.logT[q] <= pv.logEnd[k] + LOG_SAME do q = q + 1 end
        if q <= n and pv.logT[q] - LOG_SAME < t then t = max(pv.logEnd[k] + LOG_SAME, pv.logT[q] - LOG_SAME) end
        pv.logHp[k] = not pv.logKill[k] and HpAfter(pv, t)
    end
    if n > LOG_MAX then
        pv.logFirst = n - LOG_MAX + 2
        for k = 1, pv.logFirst - 1 do
            if pv.logKind[k] == "d" then pv.earlyDmg = pv.earlyDmg + pv.logV[k]
            elseif pv.logKind[k] == "h" then pv.earlyHeal = pv.earlyHeal + pv.logV[k] end
        end
    end
end
local function PickRows(pv)
    local cover = pv.auraCover
    for k = 1, #pv.spanAura do
        local row = pv.spanAura[k]
        cover[row] = cover[row] + (pv.spanTo[k] - pv.spanFrom[k])
        if pv.spanFrom[k] <= pv.at and pv.spanTo[k] >= pv.at - pv.bin then pv.auraLive[row] = true end
    end
    local order = {}
    for row = 1, #pv.auraLabel do
        if cover[row] > 0 then order[#order + 1] = row end
    end
    table.sort(order, function(a, b)
        if pv.auraLive[a] ~= pv.auraLive[b] then return pv.auraLive[a] end
        if pv.auraMax[a] ~= pv.auraMax[b] then return pv.auraMax[a] > pv.auraMax[b] end
        return cover[a] > cover[b]
    end)
    for k = 1, min(AURA_ROWS, #order) do pv.rows[k] = order[k] end
    pv.extra = max(0, #order - AURA_ROWS)
end
local function SortCasts(pv)
    local n = #pv.castT
    local order = {}
    for k = 1, n do order[k] = k end
    table.sort(order, function(a, b) return pv.castT[a] < pv.castT[b] end)
    local t, id, label, src = {}, {}, {}, {}
    for k = 1, n do
        local o = order[k]
        t[k], id[k], label[k], src[k] = pv.castT[o], pv.castId[o], pv.castLabel[o], pv.castSrc[o]
    end
    pv.castT, pv.castId, pv.castLabel, pv.castSrc = t, id, label, src
end
function DP.Build(fight, idx, who, at, death)
    local p0 = debugprofilestop()
    local pv = New(who, at, death)
    local st = { pre = {}, open = {}, live = {}, seen = {}, started = false, locks = {} }
    ScanMine(fight, idx, pv, st)
    ScanCommon(idx, pv, st)
    ScanHp(idx, pv)
    HpMarks(pv)
    PickRows(pv)
    SortCasts(pv)
    for id, label in pairs(st.locks) do
        if label then pv.lockId, pv.lockLabel = id, label end
    end
    if pv.kbT and pv.at - pv.kbT > KILL_WINDOW then pv.kbT = nil end
    Log(pv)
    pv.ms = debugprofilestop() - p0
    return pv
end
local function KeyOf(who, at)
    return who .. "@" .. floor(at * 10 + 0.5)
end
function DP.Anchor(fight, who, at)
    local s = ns.Summary and ns.Summary.Peek(fight)
    local p = s and s.byName and s.byName[who]
    local best
    for k = 1, #(p and p.deathInfo or {}) do
        local t = p.deathInfo[k].t
        if t >= at - DEATH_BACK and t <= at + DEATH_AHEAD and (not best or t < best) then best = t end
    end
    if best then return best, true end
    return at, false
end
function DP.Peek(fight, who, at)
    local list = cache[fight]
    return list and list[KeyOf(who, at)] or nil
end
local function Keep(fight, pv)
    Touch(fight)
    local list = cache[fight]
    if not list then
        list = {}
        cache[fight] = list
    end
    list[KeyOf(pv.who, pv.at)] = pv
end
function DP.Request(fight, who, at, death, onDone)
    local ready = DP.Peek(fight, who, at)
    if ready then return onDone(ready) end
    ns.Index.Get(fight, function(idx)
        if not idx then return onDone(nil) end
        ns.Jobs.Run("prev:" .. KeyOf(who, at), function()
            local pv = DP.Peek(fight, who, at) or DP.Build(fight, idx, who, at, death)
            Keep(fight, pv)
            return pv
        end, onDone, "prev.data", true)
        DP.Warm(fight)
    end, true)
end
function DP.Warm(fight)
    if warmed[fight] or (warming[fight] and GetTime() - warming[fight] < WARM_WAIT) or ns.Store.Bare(fight) or not ns.Index.Peek(fight) then return end
    local key = warmKeys[fight]
    if key and ns.Jobs.Busy(key) then return end
    Touch(fight)
    if not key then
        key = {}
        warmKeys[fight] = key
    end
    warming[fight] = GetTime()
    ns.Summary.Of(fight, function(s)
        ns.Index.Get(fight, function(idx)
            if not idx or warmKeys[fight] ~= key then
                warming[fight] = nil
                return
            end
            ns.Jobs.Run(key, function()
                for i = 1, #s.players do
                    local p = s.players[i]
                    for d = 1, #p.deathInfo do
                        local t = p.deathInfo[d].t
                        if not DP.Peek(fight, p.name, t) then Keep(fight, DP.Build(fight, idx, p.name, t, true)) end
                    end
                end
                warmed[fight] = true
            end, function()
                warming[fight] = nil
                DP.Scene(fight, function() end)
            end, "prev.data")
        end)
    end)
end
function DP.Reset(keep)
    for i = #order, 1, -1 do
        if not (keep and keep[order[i]]) then Drop(table.remove(order, i)) end
    end
    for _, t in ipairs({ cache, warmed, hasPos, warming, warmKeys }) do
        for f in pairs(t) do
            if not (keep and keep[f]) then t[f] = nil end
        end
    end
    if not (keep and sceneFight and keep[sceneFight]) then
        ns.Jobs.Cancel(SCENE_KEY)
        sceneFight, sceneReady = nil, nil
    end
end
function DP.Held()
    local n = 0
    for _ in pairs(cache) do n = n + 1 end
    return n
end
