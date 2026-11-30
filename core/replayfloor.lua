local _, ns = ...
local floor = math.floor
local ceil = math.ceil
local max = math.max
local min = math.min
local TILE = 256
local TILE_COLS = 4
local ROW_TRY = { 8, 12, 18, 27, 40, 60 }
local ROWS = 64
local K_STEP = 0.06
local ERR = 2
local SUB_MAX = 6
local Z_MIN = 0.15
local Floor = {}
ns.ReplayFloor = Floor
local Replay = ns.Replay
local fc, fs, fx, fy, ox, oy = 1, 0, 0, 0, 0, 0
local rowY, rowK0, rowKN = {}, {}, {}
local cutT, cutN = {}, {}
local function Pic(x, y)
    local u, v = x - ox, y - oy
    return ox + fc * u - fs * v + fx, oy + fs * u + fc * v + fy
end
local function Unpic(x, y)
    local u, v = x - ox - fx, y - oy - fy
    local det = fc * fc + fs * fs
    return ox + (fc * u + fs * v) / det, oy + (fc * v - fs * u) / det
end
local function DepthAt(cam, sy)
    local v = sy / cam.zoom + cam.lift
    return v / (cam.tilt + cam.a * v)
end
local function ScreenY(cam, ry)
    return (ry * cam.tilt / (1 - cam.a * ry) - cam.lift) * cam.zoom
end
local function At(cam, x, ry, k)
    local rx = x / (cam.zoom * k)
    return Pic(cam.cx + rx * cam.c + ry * cam.s, cam.cy - rx * cam.s + ry * cam.c)
end
local function Clip(a, d, lo, hi, t0, t1)
    if d == 0 then
        if a < lo or a > hi then return 1, 0 end
        return t0, t1
    end
    local ta, tb = (lo - a) / d, (hi - a) / d
    if ta > tb then ta, tb = tb, ta end
    return max(t0, ta), min(t1, tb)
end
local function Cuts(cam, ym, at, w, h)
    local rm = DepthAt(cam, ym)
    local km = 1 / (1 - cam.a * rm)
    local hw = cam.w / 2
    local ax, ay = At(cam, -hw, rm, km)
    local bx, by = At(cam, hw, rm, km)
    local dx, dy = bx - ax, by - ay
    local t0, t1 = Clip(ax, dx, 0, w, 0, 1)
    t0, t1 = Clip(ay, dy, 0, h, t0, t1)
    if t1 <= t0 then return 0 end
    local n = 1
    cutT[at + 1] = t0
    for g = 1, TILE_COLS - 1 do
        local t = dx ~= 0 and (g * TILE - ax) / dx or -1
        if t > t0 and t < t1 then n = n + 1 cutT[at + n] = t end
    end
    for g = 1, 2 do
        local t = dy ~= 0 and (g * TILE - ay) / dy or -1
        if t > t0 and t < t1 then n = n + 1 cutT[at + n] = t end
    end
    n = n + 1
    cutT[at + n] = t1
    for i = at + 2, at + n - 1 do
        local v, j = cutT[i], i - 1
        while j > at + 1 and cutT[j] > v do
            cutT[j + 1] = cutT[j]
            j = j - 1
        end
        cutT[j + 1] = v
    end
    return n
end
local function Plan(cam, top, bottom, rowPx, w, h)
    local a = cam.a
    local rows, pieces, at, ya = 0, 0, 0, top
    while ya < bottom and rows < ROWS do
        rows = rows + 1
        local yb = bottom
        if rows < ROWS then
            yb = min(bottom, ya + rowPx)
            if a > 0 then
                local ra = DepthAt(cam, ya)
                yb = min(yb, floor(ScreenY(cam, ra + (1 - a * ra) * K_STEP / a)))
            end
            if yb <= ya then yb = ya + 1 end
        end
        local n = Cuts(cam, (ya + yb) / 2, at, w, h)
        rowY[rows], rowK0[rows], rowKN[rows] = ya, at, n
        if n > 1 then
            pieces = pieces + n - 1
            at = at + n
        end
        ya = yb
    end
    rowY[rows + 1] = ya
    return rows, pieces
end
local function Slot(out, i)
    local p = out[i]
    if not p then
        p = {}
        out[i] = p
    end
    return p
end
local function Corner(cam, p, slot, x, ry, k, L, T)
    local px, py = At(cam, x, ry, k)
    p[slot] = min(1, max(0, (px - L) / TILE))
    p[slot + 1] = min(1, max(0, (py - T) / TILE))
end
function Floor.Pieces(cam, room, fixed, budget, out)
    if cam.zoom <= 0 or cam.tilt <= 0 or cam.w <= 0 or cam.h <= 0 then return 0 end
    fc, fs, fx, fy, ox, oy = 1, 0, 0, 0, 0, 0
    if fixed and room then
        fc, fs, fx, fy = Replay.FixMatrix(room)
        ox, oy = room.cx, room.cy
        if fc * fc + fs * fs <= 0 then fc, fs, fx, fy = 1, 0, 0, 0 end
    end
    local w, h = Replay.AREA_W, Replay.AREA_H
    local far, near = 1e9, -1e9
    for i = 0, 3 do
        local x, y = Unpic(i % 2 * w, floor(i / 2) * h)
        local ry = (x - cam.cx) * cam.s + (y - cam.cy) * cam.c
        far, near = min(far, ry), max(near, ry)
    end
    local a = cam.a
    if a > 0 then near = min(near, (1 - Z_MIN) / a) end
    if near <= far then return 0 end
    local hh = cam.h / 2
    local top = max(ceil(ScreenY(cam, far)), -hh)
    local bottom = min(floor(ScreenY(cam, near)), hh)
    if bottom - top < 1 then return 0 end
    local rows, pieces
    for i = 1, #ROW_TRY do
        rows, pieces = Plan(cam, top, bottom, ROW_TRY[i], w, h)
        if pieces <= budget then break end
    end
    if pieces > budget then return 0 end
    local hw, span = cam.w / 2, cam.w
    local want = 0
    for r = 1, rows do
        local n = rowKN[r]
        if n > 1 then
            local ka = 1 / (1 - a * DepthAt(cam, rowY[r]))
            local kb = 1 / (1 - a * DepthAt(cam, rowY[r + 1]))
            local q = (kb - ka) / ((ka + kb) * ERR)
            for j = rowK0[r] + 1, rowK0[r] + n - 1 do
                local sub = min(SUB_MAX, max(1, ceil((cutT[j + 1] - cutT[j]) * span * q)))
                cutN[j] = sub
                want = want + sub - 1
            end
        end
    end
    local fit = 1
    if want > 0 and pieces + want > budget then fit = (budget - pieces) / want end
    local used = 0
    for r = 1, rows do
        local n = rowKN[r]
        local ya, yb = rowY[r], rowY[r + 1]
        if n > 1 and yb > ya then
            local ra, rb = DepthAt(cam, ya), DepthAt(cam, yb)
            local ka, kb = 1 / (1 - a * ra), 1 / (1 - a * rb)
            local rm = DepthAt(cam, (ya + yb) / 2)
            local km = 1 / (1 - a * rm)
            for j = rowK0[r] + 1, rowK0[r] + n - 1 do
                local x0 = floor(-hw + cutT[j] * span + 0.5)
                local x1 = floor(-hw + cutT[j + 1] * span + 0.5)
                if x1 > x0 then
                    local mx, my = At(cam, (x0 + x1) / 2, rm, km)
                    local col = min(TILE_COLS - 1, max(0, floor(mx / TILE)))
                    local row = min(2, max(0, floor(my / TILE)))
                    local L, T = col * TILE, row * TILE
                    local sub = 1 + floor((cutN[j] - 1) * fit)
                    local xa = x0
                    for s = 1, sub do
                        local xb = s == sub and x1 or floor(x0 + (x1 - x0) * s / sub + 0.5)
                        if xb > xa and used < budget then
                            used = used + 1
                            local p = Slot(out, used)
                            p.l, p.t, p.w, p.h, p.tile = xa, ya, xb - xa, yb - ya, row * TILE_COLS + col + 1
                            Corner(cam, p, 1, xa, ra, ka, L, T)
                            Corner(cam, p, 3, xa, rb, kb, L, T)
                            Corner(cam, p, 5, xb, ra, ka, L, T)
                            Corner(cam, p, 7, xb, rb, kb, L, T)
                            xa = xb
                        end
                    end
                end
            end
        end
    end
    return used
end
Floor.TILE = TILE
