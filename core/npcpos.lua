local _, ns = ...
local sqrt = math.sqrt
local max = math.max
local min = math.min
local floor = math.floor
local band = bit.band
local tsort = table.sort
local pairs = pairs
local F_NPC = 0x800
local F_HOSTILE = 0x40
local STEP = 0.5
local WINDOW = 2
local MELEE_MIN = 2
local MIN_HITS = 10
local OUT_YD = 6
local REACH_PAD = 2.5
local R_MIN = 2.5
local R_UP = 6
local R_LO = 0.6
local R_Q = 0.75
local R_STEP = 2
local R_SAMPLES = 3
local EPS = 1e-6
local SPEED = 7
local EASE = 0.6
local HOLD = 20
local WITNESS_HOLD = 3
local ADD_R = 3
local HOME_W = 0.02
local HOME_M = 0.5
local HOME_ITER = 30
local HOME_MIN = 3
local GLIDE = 1.5
local SWING = { SWING_DAMAGE = true, SWING_MISSED = true }
local NpcPos = {}
ns.NpcPos = NpcPos
NpcPos.off = false
NpcPos.WINDOW = WINDOW
NpcPos.EASE = EASE
NpcPos.STEP = STEP
local px, py, qx, qy, sx, sy = {}, {}, {}, {}, {}, {}
function NpcPos.New(scene, c)
    if NpcPos.off then return nil end
    return {
        scene = scene, c = c, byK = c.byK, tracks = c.tracks, ppy = scene.ppy, bosses = c.bosses,
        hitT = {}, hitK = {}, hitN = {}, names = {}, witness = scene.boss, bodies = {}, actI = 0,
        stats = { steps = 0, melee = 0, target = 0, witness = 0, hold = 0, r = 0, rData = 0,
                  addPts = 0, addMoved = 0, addShift = 0, home = 0, pin = 0, gone = 0, ms = 0,
                  holder = 0, switch = 0 },
    }
end
local function Hit(np, guid, name, ts, k, byPlayer)
    local T = np.hitT[guid]
    if not T then
        T = {}
        np.hitT[guid], np.hitK[guid], np.hitN[guid] = T, {}, 0
        np.names[guid] = name
    end
    local n = #T + 1
    T[n] = ts
    np.hitK[guid][n] = k
    if byPlayer then np.hitN[guid] = np.hitN[guid] + 1 end
end
function NpcPos.Feed(np, ts, sub, srcGUID, src, srcFlags, dstGUID, dst, dstFlags)
    if SWING[sub] then
        local ks = src and np.byK[src]
        if ks and dstGUID and dstFlags and band(dstFlags, F_NPC) > 0 and band(dstFlags, F_HOSTILE) > 0 then
            Hit(np, dstGUID, dst, ts, ks, true)
            return
        end
        local kd = dst and np.byK[dst]
        if kd and srcGUID and srcFlags and band(srcFlags, F_NPC) > 0 and band(srcFlags, F_HOSTILE) > 0 then
            Hit(np, srcGUID, src, ts, kd, false)
        end
    end
end
local function SortCols(T, cols)
    local n = #T
    local sorted = true
    for i = 2, n do
        if T[i] < T[i - 1] then
            sorted = false
            break
        end
    end
    if sorted then return end
    local order = {}
    for i = 1, n do order[i] = i end
    tsort(order, function(a, b)
        if T[a] ~= T[b] then return T[a] < T[b] end
        return a < b
    end)
    cols[#cols + 1] = T
    for c = 1, #cols do
        local src, copy = cols[c], {}
        for i = 1, n do copy[i] = src[order[i]] end
        for i = 1, n do src[i] = copy[i] end
    end
end
local function Order(np)
    for guid, T in pairs(np.hitT) do SortCols(T, { np.hitK[guid] }) end
end
local function NewSweep(T, K)
    return { T = T, K = K, hi = 0, last = {} }
end
local function Gather(np, sw, t)
    local T, K, last = sw.T, sw.K, sw.last
    local n, hi = #T, sw.hi
    while hi < n and T[hi + 1] <= t + WINDOW do
        hi = hi + 1
        last[K[hi]] = T[hi]
    end
    sw.hi = hi
    local m = 0
    local tracks = np.tracks
    local PosAtTime = ns.Replay.PosAtTime
    for k, lt in pairs(last) do
        if lt < t - WINDOW then
            last[k] = nil
        else
            local x, y = PosAtTime(tracks[k], t)
            if x >= 0 then
                m = m + 1
                px[m], py[m] = x, y
            end
        end
    end
    return m
end
local function Sort(list, n)
    for i = 2, n do
        local v = list[i]
        local j = i - 1
        while j >= 1 and list[j] > v do
            list[j + 1] = list[j]
            j = j - 1
        end
        list[j + 1] = v
    end
end
local function Inliers(m, lim)
    for i = 1, m do sx[i], sy[i] = px[i], py[i] end
    Sort(sx, m)
    Sort(sy, m)
    local h = floor((m + 1) / 2)
    local mx, my = sx[h], sy[h]
    local q = 0
    for i = 1, m do
        local dx, dy = px[i] - mx, py[i] - my
        if dx * dx + dy * dy <= lim * lim then
            q = q + 1
            qx[q], qy[q] = px[i], py[i]
        end
    end
    return q, mx, my
end
local function Circum(i, j, k)
    local ax, ay, bx, by, cx, cy = qx[i], qy[i], qx[j], qy[j], qx[k], qy[k]
    local d = 2 * (ax * (by - cy) + bx * (cy - ay) + cx * (ay - by))
    if d > -EPS and d < EPS then return nil, 0, 0 end
    local a2, b2, c2 = ax * ax + ay * ay, bx * bx + by * by, cx * cx + cy * cy
    local x = (a2 * (by - cy) + b2 * (cy - ay) + c2 * (ay - by)) / d
    local y = (a2 * (cx - bx) + b2 * (ax - cx) + c2 * (bx - ax)) / d
    return x, y, (ax - x) * (ax - x) + (ay - y) * (ay - y)
end
local function Out(i, x, y, r2)
    local dx, dy = qx[i] - x, qy[i] - y
    return dx * dx + dy * dy > r2 * (1 + EPS) + EPS
end
local function Enclose(q)
    local x, y, r2 = qx[1], qy[1], 0
    for i = 2, q do
        if Out(i, x, y, r2) then
            x, y, r2 = qx[i], qy[i], 0
            for j = 1, i - 1 do
                if Out(j, x, y, r2) then
                    x, y = (qx[i] + qx[j]) / 2, (qy[i] + qy[j]) / 2
                    r2 = ((qx[i] - x) * (qx[i] - x) + (qy[i] - y) * (qy[i] - y))
                    for k = 1, j - 1 do
                        if Out(k, x, y, r2) then
                            local cx, cy, c2 = Circum(i, j, k)
                            if cx then x, y, r2 = cx, cy, c2 end
                        end
                    end
                end
            end
        end
    end
    return x, y
end
local function MeleeFit(m, lim, far, tx, ty)
    local q, mx, my = Inliers(m, lim)
    if q < MELEE_MIN then return -1, -1, 0 end
    if tx >= 0 then
        local dx, dy = tx - mx, ty - my
        if dx * dx + dy * dy <= far * far then
            q = q + 1
            qx[q], qy[q] = tx, ty
        end
    end
    local x, y = Enclose(q)
    return x, y, q
end
local function MeleeMean(m, lim)
    local q = Inliers(m, lim)
    if q < MELEE_MIN then return -1, -1, 0 end
    local cx, cy = 0, 0
    for i = 1, q do cx, cy = cx + qx[i], cy + qy[i] end
    return cx / q, cy / q, q
end
local function HomeFit(xs, ys, m, tx, ty, R, hx, hy)
    local n = m
    if tx >= 0 then
        n = n + 1
        xs[n], ys[n] = tx, ty
    end
    local x, y = hx, hy
    for _ = 1, HOME_ITER do
        local sx0, sy0, w = hx * HOME_W, hy * HOME_W, HOME_W
        for i = 1, n do
            local dx, dy = x - xs[i], y - ys[i]
            local d = sqrt(dx * dx + dy * dy)
            if d > R then
                sx0 = sx0 + (xs[i] + dx / d * R) * HOME_M
                sy0 = sy0 + (ys[i] + dy / d * R) * HOME_M
                w = w + HOME_M
            end
        end
        local nx, ny = sx0 / w, sy0 / w
        local dx, dy = nx - x, ny - y
        x, y = nx, ny
        if dx * dx + dy * dy < EPS then break end
    end
    return x, y
end
local function EstimateR(np, T, K, rData)
    local ppy = np.ppy
    local c = np.c
    local sw = NewSweep(T, K)
    local lim = (rData + R_UP + OUT_YD) * ppy
    local spans = {}
    local t = c.from
    while t <= c.to do
        ns.Jobs.Step(2)
        local m = Gather(np, sw, t)
        if m >= 3 then
            local q = Inliers(m, lim)
            if q >= 3 then
                local far = 0
                for i = 1, q - 1 do
                    for j = i + 1, q do
                        local dx, dy = qx[i] - qx[j], qy[i] - qy[j]
                        local d = dx * dx + dy * dy
                        if d > far then far = d end
                    end
                end
                spans[#spans + 1] = sqrt(far) / 2 / ppy
            end
        end
        t = t + R_STEP
    end
    if #spans < R_SAMPLES then return rData end
    tsort(spans)
    local v = spans[max(1, min(#spans, floor(#spans * R_Q + 0.5)))]
    return max(max(R_MIN, R_LO * rData), min(v, rData + R_UP))
end
local function Primary(np, worlds, w)
    local best, bestN = nil, MIN_HITS - 1
    for guid, n in pairs(np.hitN) do
        local key = ns.NpcKey(guid)
        if key and np.bosses[key] and n > bestN and (not worlds or worlds[ns.NpcEntry(guid) or 0] == w) then
            best, bestN = guid, n
        end
    end
    return best
end
local function RaidMean(c, t)
    local sx0, sy0, n = 0, 0, 0
    local tracks = c.tracks
    local PosAtTime = ns.Replay.PosAtTime
    for k = 1, #tracks do
        local x, y = PosAtTime(tracks[k], t)
        if x >= 0 then sx0, sy0, n = sx0 + x, sy0 + y, n + 1 end
    end
    if n == 0 then return -1, -1 end
    return sx0 / n, sy0 / n
end
local function AtTarget(np, t, tx, ty)
    local old, c = np.witness, np.c
    local mx, my = -1, -1
    if old then mx, my = ns.Replay.PosHold(old, t, WITNESS_HOLD) end
    if tx >= 0 then
        if mx < 0 then mx, my = RaidMean(c, t) end
        local cx, cy = tx, ty
        if mx >= 0 then
            local dx, dy = mx - tx, my - ty
            local d = sqrt(dx * dx + dy * dy)
            if d > 0.01 then
                local off = min(c.L.hitbox * np.ppy, d * 0.5)
                cx, cy = tx + dx / d * off, ty + dy / d * off
            end
        end
        return cx, cy, "target"
    end
    if mx >= 0 then return mx, my, "witness" end
    return -1, -1, nil
end
local function PlaceAdds(np)
    local st, ppy = np.stats, np.ppy
    local lim = (ADD_R + OUT_YD) * ppy
    for guid, add in pairs(np.c.addBy) do
        local T = np.hitT[guid]
        if add.n > 0 and T then
            local sw = NewSweep(T, np.hitK[guid])
            for i = 1, add.n do
                ns.Jobs.Step(2)
                local x, y = add.x[i], add.y[i]
                if x >= 0 then
                    st.addPts = st.addPts + 1
                    local m = Gather(np, sw, add.t[i])
                    local cx, cy = -1, -1
                    if m >= MELEE_MIN then cx, cy = MeleeMean(m, lim) end
                    if cx >= 0 then
                        local dx, dy = (cx - x) / ppy, (cy - y) / ppy
                        st.addMoved = st.addMoved + 1
                        st.addShift = st.addShift + sqrt(dx * dx + dy * dy)
                        add.x[i], add.y[i] = cx, cy
                    end
                end
            end
        end
    end
end
local function Settle(tr, soft, hard, stepMax)
    local ease = NpcPos.EASE
    if ease >= 1 then return end
    local X, Y, T = tr.x, tr.y, tr.t
    for i = tr.n - 1, 1, -1 do
        if X[i] >= 0 and X[i + 1] >= 0 and T[i + 1] - T[i] <= STEP * 1.5 and not hard[i] and not hard[i + 1] then
            local bx, by = X[i + 1], Y[i + 1]
            if soft[i] then
                X[i] = bx + (X[i] - bx) * ease
                Y[i] = by + (Y[i] - by) * ease
            end
            local dx, dy = X[i] - bx, Y[i] - by
            local d = sqrt(dx * dx + dy * dy)
            if d > stepMax then X[i], Y[i] = bx + dx / d * stepMax, by + dy / d * stepMax end
        end
    end
    for i = 2, tr.n do
        if X[i] >= 0 and X[i - 1] >= 0 and T[i] - T[i - 1] <= STEP * 1.5 and not hard[i] then
            local ax, ay = X[i - 1], Y[i - 1]
            local dx, dy = X[i] - ax, Y[i] - ay
            local d = sqrt(dx * dx + dy * dy)
            if d > stepMax then X[i], Y[i] = ax + dx / d * stepMax, ay + dy / d * stepMax end
        end
    end
end
local function Body(np, guid)
    local b = np.bodies[guid]
    if b then return b end
    local ppy = np.ppy
    local rData = np.c.L.hitbox + REACH_PAD
    local T, K = np.hitT[guid], np.hitK[guid]
    local rYd = T and EstimateR(np, T, K, rData) or rData
    b = { rYd = rYd, rData = rData, lim = (rYd + OUT_YD) * ppy, sw = T and NewSweep(T, K),
          reachPx = (rYd + 1) * ppy }
    np.bodies[guid] = b
    return b
end
local function ActiveAt(np, t, primary)
    local T = np.c.actT
    if not T then return primary end
    local i = np.actI
    while i < #T and T[i + 1] <= t do i = i + 1 end
    np.actI = i
    if i > 0 then return np.c.actG[i] end
    return primary
end
local function Walk(np, guid, HolderAt, name, pin)
    local c, st, ppy = np.c, np.stats, np.ppy
    np.actI = 0
    local rDef = c.L.hitbox + REACH_PAD
    local useHolder = ns.ReplayLayers.HasHolders(c)
    local stepMax = SPEED * ppy * STEP
    local tr = ns.Replay.NewTrack(name)
    tr.fx, tr.fy, tr.hk, tr.src, tr.gl = {}, {}, {}, {}, {}
    local soft, hard = {}, {}
    local ax, ay, at = nil, 0, -1e9
    local lastX, lastY, lastT = nil, 0, 0
    local gx, gy, gt = nil, 0, 0
    local wasPin, cur = false, guid
    local home = c.home
    local Fixed = ns.ReplayLayers.Fixed
    local PosAtTime = ns.Replay.PosAtTime
    local t = c.from
    while t <= c.to do
        ns.Jobs.Step(4)
        st.steps = st.steps + 1
        local near = ax ~= nil and t - at <= STEP * 1.5
        local body = pin and guid or ActiveAt(np, t, guid)
        if body ~= cur then
            if cur and near then
                gx, gy, gt = ax, ay, t
                st.switch = st.switch + 1
            end
            cur = body
        end
        local b = body and Body(np, body)
        local k, hsrc = 0, nil
        if useHolder then k, hsrc = HolderAt(c, body, t) end
        local tx, ty = -1, -1
        if k > 0 then tx, ty = PosAtTime(c.tracks[k], t) end
        local m = b and b.sw and Gather(np, b.sw, t) or 0
        local rYd = b and b.rYd or rDef
        local fixed, fixX, fixY, fixFrom = Fixed(c, t, near and ax or nil, ay)
        if fixed == "gone" then
            st.gone = st.gone + 1
            ax, lastX, gx, wasPin = nil, nil, nil, false
            if tr.n > 0 and tr.x[tr.n] >= 0 then
                ns.Replay.Push(tr, max(fixFrom, tr.t[tr.n]), -1, -1, 1, 0)
                tr.fx[tr.n], tr.fy[tr.n], tr.hk[tr.n], tr.src[tr.n] = 0, 1, 0, "gone"
            end
        else
            local cx, cy, src = -1, -1, nil
            if fixed == "pin" then
                cx, cy, src = fixX, fixY, "pin"
                wasPin, gx = true, nil
            else
                if wasPin and near then gx, gy, gt = ax, ay, t end
                wasPin = false
                if home and m >= HOME_MIN then
                    cx, cy = HomeFit(qx, qy, Inliers(m, b.lim), tx, ty, b.reachPx, home.x, home.y)
                    src = "melee"
                    st.home = st.home + 1
                elseif home and lastX then
                    cx, cy, src = lastX, lastY, "hold"
                    st.home = st.home + 1
                elseif home then
                    cx, cy = HomeFit(px, py, 0, tx, ty, (rYd + 1) * ppy, home.x, home.y)
                    src = "target"
                    st.home = st.home + 1
                elseif m >= MELEE_MIN then
                    cx, cy = MeleeFit(m, b.lim, b.lim + rYd * ppy, tx, ty)
                    if cx >= 0 then src = "melee" end
                end
                if not src then
                    cx, cy, src = AtTarget(np, t, tx, ty)
                    if src == "target" and hsrc ~= "target" then src = "holder" end
                end
                if not src and lastX and t - lastT <= HOLD then cx, cy, src = lastX, lastY, "hold" end
            end
            if src then
                st[src] = st[src] + 1
                if src ~= "hold" and src ~= "pin" then lastX, lastY, lastT = cx, cy, t end
                local glide = gx ~= nil and t - gt < GLIDE
                local free = near and fixed ~= "pin"
                local eased = free and not glide and src == "melee"
                if glide then
                    local q = min(1, (t - gt + STEP) / GLIDE)
                    cx, cy = gx + (cx - gx) * q, gy + (cy - gy) * q
                elseif free then
                    gx = nil
                    if eased then
                        cx, cy = ax + (cx - ax) * NpcPos.EASE, ay + (cy - ay) * NpcPos.EASE
                    end
                    local dx, dy = cx - ax, cy - ay
                    local d = sqrt(dx * dx + dy * dy)
                    if d > stepMax then cx, cy = ax + dx / d * stepMax, ay + dy / d * stepMax end
                end
                ax, ay, at = cx, cy, t
                local fx, fy = tr.fx[tr.n] or 0, tr.fy[tr.n] or 1
                if tx >= 0 then
                    local dx, dy = tx - cx, ty - cy
                    local d = sqrt(dx * dx + dy * dy)
                    if d > 0.01 then fx, fy = dx / d, dy / d end
                end
                ns.Replay.Push(tr, t, cx, cy, 1, 0)
                tr.fx[tr.n], tr.fy[tr.n], tr.hk[tr.n], tr.src[tr.n] = fx, fy, k, src
                tr.gl[tr.n] = glide or nil
                if fixed == "pin" or glide then
                    hard[tr.n] = true
                elseif eased then
                    soft[tr.n] = true
                end
            elseif tr.n > 0 and tr.x[tr.n] >= 0 then
                ns.Replay.Push(tr, t, -1, -1, 1, 0)
                tr.fx[tr.n], tr.fy[tr.n], tr.hk[tr.n], tr.src[tr.n] = 0, 1, 0, false
            end
        end
        t = t + STEP
    end
    Settle(tr, soft, hard, stepMax)
    return tr
end
local function NameOf(np, guid)
    return np.names[guid] or ns.NpcName(ns.NpcEntry(guid))
end
local function Council(np, main)
    local seen, list = {}, {}
    local actG = np.c.actG
    for i = 0, #actG do
        local g = i == 0 and main or actG[i]
        local key = g and ns.NpcKey(g)
        if key and np.bosses[key] and not seen[g] then
            seen[g] = true
            list[#list + 1] = g
        end
    end
    for g in pairs(np.hitT) do
        local key = ns.NpcKey(g)
        if key and np.bosses[key] and not seen[g] then
            seen[g] = true
            list[#list + 1] = g
        end
    end
    local hitN = np.hitN
    tsort(list, function(a, b)
        if (a == main) ~= (b == main) then return a == main end
        local na, nb = hitN[a] or 0, hitN[b] or 0
        if na ~= nb then return na > nb end
        return a < b
    end)
    return list
end
function NpcPos.Place(np, HolderAt, worlds)
    local p0 = debugprofilestop()
    Order(np)
    local c, scene, st = np.c, np.scene, np.stats
    local guid = worlds and Primary(np, worlds, 1) or Primary(np)
    np.second, np.others = nil, nil
    local council = not worlds and c.actT and c.actT[1] and Council(np, guid) or nil
    if council and #council < 2 then council = nil end
    if council then guid = council[1] end
    st.guid = guid
    if not guid and not (c.fixed and c.fixed.n > 0) and not (c.actT and c.actT[1]) then
        PlaceAdds(np)
        st.ms = debugprofilestop() - p0
        scene.npcPos = np
        return false
    end
    local L = c.L
    np.bodies = {}
    local rDef = L.hitbox + REACH_PAD
    st.r, st.rData = rDef, rDef
    if guid then st.r = Body(np, guid).rYd end
    if council then scene.bossName = NameOf(np, guid) end
    local tr = Walk(np, guid, HolderAt, scene.bossName or ns.EncName(scene.fight.boss), council ~= nil)
    if tr.n > 0 then
        scene.boss = tr
        scene.bossName = scene.bossName or ns.EncName(scene.fight.boss)
        L.bossMoved = true
    end
    local other = guid and worlds and Primary(np, worlds, 2)
    if other and other ~= guid then
        local witness = np.witness
        np.witness = nil
        local tr2 = Walk(np, other, HolderAt, np.names[other] or scene.bossName or "")
        np.witness = witness
        if tr2.n > 0 then np.second = { guid = other, tr = tr2, world = worlds[ns.NpcEntry(other) or 0] } end
    end
    if council then
        local witness = np.witness
        np.witness = nil
        np.others = {}
        for i = 2, #council do
            local g = council[i]
            local tri = Walk(np, g, HolderAt, NameOf(np, g), true)
            if tri.n > 0 then np.others[#np.others + 1] = { guid = g, tr = tri } end
        end
        np.witness = witness
    end
    PlaceAdds(np)
    st.ms = debugprofilestop() - p0
    scene.npcPos = np
    return true
end
function NpcPos.Points(np, guid, t)
    local T = np.hitT[guid]
    if not T then return 0, {}, {} end
    local m = Gather(np, NewSweep(T, np.hitK[guid]), t)
    local xs, ys = {}, {}
    for i = 1, m do xs[i], ys[i] = px[i], py[i] end
    return m, xs, ys
end
