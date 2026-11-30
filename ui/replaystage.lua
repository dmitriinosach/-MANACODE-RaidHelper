local _, ns = ...
local max = math.max
local min = math.min
local pi = math.pi
local START_ANGLE = pi / 4
local START_TILT = 0.55
local TILT_MIN, TILT_MAX = 0.2, 1
local LK_WINTER = { 1000, 3000 }
local LK_QUAKE = { 2000, 4000 }
local PHASES = { { key = "p1", t = 500 }, { key = "t1", t = 1990 }, { key = "p2", t = 2990 }, { key = "t2", t = 3990 },
                 { key = "p3", t = 4990 } }
local Stage = {}
Stage.__index = Stage
local Stages = { PHASES = PHASES }
ns.ReplayStage = Stages
local Replay = ns.Replay
function Stages.New(frame)
    local live = ns.ReplayLiveNew()
    live.Build(frame, frame:GetFrameLevel() + live.COL_MAX + 1)
    local cam = { angle = START_ANGLE, tilt = START_TILT, persp = 0, zoom = 1, lift = 0, r = 1, a = 0, cx = 0, cy = 0,
                  w = 1, h = 1, c = 1, s = 0 }
    return setmetatable({ frame = frame, live = live, cam = cam, ppy = 1 }, Stage)
end
local function PhaseScene(room)
    local def = room and ns.ReplayPlatform and ns.ReplayPlatform.Def(room.boss)
    if not def or Replay.ROOMS[def.room] ~= room then return nil end
    return { fight = { boss = room.boss }, layers = { pfQuake = LK_QUAKE, pfWinter = LK_WINTER } }
end
function Stage:Use(id)
    local room = Replay.ROOMS[id]
    if room and room == self.room then return true end
    self.live.Release()
    self.room, self.phase, self.scene = nil, nil, nil
    if not room or not ns.RoomPacks.Load(room) or not self.live.Use(room) then return false end
    self.room = room
    self.ppy = Replay.PixelsPerYard(Replay.AreaOf(room), room.floor)
    self.scene = PhaseScene(room)
    if self.scene then self:Phase("p1") end
    return true
end
function Stage:Room()
    if not self.room then return nil end
    for id, r in pairs(Replay.ROOMS) do
        if r == self.room then return id end
    end
    return nil
end
function Stage:Phases()
    if not self.scene then return nil end
    local out = {}
    for i = 1, #PHASES do out[i] = PHASES[i].key end
    return out
end
function Stage:Phase(key)
    if not self.scene then return false end
    for i = 1, #PHASES do
        if PHASES[i].key == key then
            self.phase = key
            self.live.Time(self.scene, PHASES[i].t)
            return true
        end
    end
    return false
end
function Stage:Look(cx, cy, zoom, w, h)
    local cam = self.cam
    if self.room then cx, cy = Replay.FixPoint(self.room, cx, cy) end
    cam.cx, cam.cy, cam.zoom, cam.w, cam.h = cx, cy, zoom, w, h
end
function Stage:Turn(da, dt)
    local cam = self.cam
    cam.angle = (cam.angle + da) % (2 * pi)
    cam.tilt = max(TILT_MIN, min(TILT_MAX, cam.tilt + dt))
end
function Stage:Angle()
    return self.cam.angle, self.cam.tilt
end
function Stage:SetAngle(angle, tilt)
    self.cam.angle = angle % (2 * pi)
    self.cam.tilt = max(TILT_MIN, min(TILT_MAX, tilt))
end
function Stage:Draw()
    if not self.room then return false end
    Replay.Aim(self.cam)
    return self.live.Place(self.cam, self.room, self.ppy)
end
function Stage:Hide()
    self.live.HideAll()
end
function Stage:Release()
    self.live.Release()
    self.room, self.phase, self.scene = nil, nil, nil
end
function Stage:ToScreen(x, y)
    Replay.Aim(self.cam)
    if self.room then x, y = Replay.FixPoint(self.room, x, y) end
    local sx, sy, k = Replay.Project(self.cam, x, y)
    if k <= 0 then return nil, nil end
    return sx, sy
end
function Stage:ToCanvas(sx, sy)
    local room = self.room
    Replay.Aim(self.cam)
    local x, y, k = Replay.Unproject(self.cam, sx, sy)
    if k <= 0 then return nil, nil end
    if not room then return x, y end
    local c, s, dx, dy = Replay.FixMatrix(room)
    local det = c * c + s * s
    if det > 0 then
        local u, v = x - room.cx - dx, y - room.cy - dy
        x, y = room.cx + (c * u + s * v) / det, room.cy + (c * v - s * u) / det
    end
    return x, y
end
