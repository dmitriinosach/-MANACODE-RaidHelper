local ADDON, ns = ...
local ROOM_PATH = "Interface\\AddOns\\" .. ADDON .. "\\art\\rooms\\"
local FLOOR_PATH = "Interface\\AddOns\\" .. ADDON .. "\\art\\floors\\"
local FLOORS = {
    IcecrownCitadel = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true, [8] = true },
    Ulduar = { [1] = true, [2] = true, [3] = true, [4] = true, [5] = true },
    TheArgentColiseum = { [1] = true, [2] = true },
    TheRubySanctum = { [0] = true },
}
local Ext = { VERSION = 4, errors = 0 }
ns.ReplayExt = Ext
ManaCodeRaidHelperReplay = Ext
local defs = {}
local buttons = {}
local broken = {}
local shared
function Ext.Bind(s)
    shared = s
end
local function Build()
    if not shared or not shared.ui.navGroup then return false end
    local made = false
    for i = 1, #defs do
        local d = defs[i]
        if not buttons[d.id] then
            local b = shared.make(shared.ui.navGroup, d.icon, d.tip, d.tipClick)
            b.sep = shared.ui.navGroup:CreateTexture(nil, "ARTWORK")
            b.sep:SetWidth(b:GetWidth())
            b.sep:SetHeight(1)
            ns.Kit.Paint(b.sep, "surface.edge")
            b.onClick = function()
                if not broken[d.id] then d.click() end
            end
            buttons[d.id] = b
            made = true
        end
    end
    return made
end
function Ext.Buttons()
    Build()
    local out = {}
    for i = 1, #defs do
        local b = buttons[defs[i].id]
        if b then out[#out + 1] = b end
    end
    return out
end
function Ext.Register(def)
    if type(def) ~= "table" or type(def.id) ~= "string" or type(def.icon) ~= "string" or type(def.tip) ~= "string"
        or type(def.click) ~= "function" then
        return false
    end
    for i = 1, #defs do
        if defs[i].id == def.id then
            defs[i] = def
            return true
        end
    end
    defs[#defs + 1] = def
    if Build() and shared then shared.layout() end
    return true
end
function Ext.SetOn(id, on)
    local b = buttons[id]
    if b and b.SetActive then b:SetActive(on) end
end
function Ext.View()
    return shared and shared.ui.view or nil
end
function Ext.NavGroup()
    return shared and shared.ui.navGroup or nil
end
function Ext.Level()
    local run = shared and shared.run
    return run and run.levelBase and (run.levelBase + 2 * 42 + 3) or 1
end
function Ext.Scene()
    local scene = shared and shared.run.scene
    if not scene or not scene.area then return nil, nil end
    return scene.area, scene.floor or 0
end
local function Room()
    local scene = shared and shared.run.scene
    return scene and scene.room or nil
end
function Ext.ToScreen(x, y)
    if not shared or not shared.run.scene then return nil, nil end
    local room = Room()
    if room then x, y = ns.Replay.FixPoint(room, x, y) end
    local sx, sy, k = ns.Replay.Project(shared.cam, x, y)
    if k <= 0 then return nil, nil end
    return sx, sy
end
function Ext.ToCanvas(sx, sy)
    if not shared or not shared.run.scene then return nil, nil end
    local x, y, k = ns.Replay.Unproject(shared.cam, sx, sy)
    if k <= 0 then return nil, nil end
    local room = Room()
    if room then
        local c, s, dx, dy = ns.Replay.FixMatrix(room)
        local det = c * c + s * s
        if det > 0 then
            local u, v = x - room.cx - dx, y - room.cy - dy
            x, y = room.cx + (c * u + s * v) / det, room.cy + (c * v - s * u) / det
        end
    end
    return x, y
end
function Ext.Stamp()
    local c = shared and shared.cam
    if not c then return "" end
    return string.format("%.4f|%.4f|%.3f|%.3f|%.5f|%.2f|%.2f|%d|%d", c.angle or 0, c.tilt or 0, c.cx or 0, c.cy or 0,
        c.zoom or 0, c.lift or 0, c.persp or 0, c.w or 0, c.h or 0)
end
function Ext.Wheel(delta)
    local view = Ext.View()
    if view then ns.ReplayIsoCam.Wheel(view, delta) end
end
function Ext.Down(button)
    local view = Ext.View()
    if view then ns.ReplayIsoCam.ViewDown(view, button) end
end
function Ext.Up(button)
    local view = Ext.View()
    if view then ns.ReplayIsoCam.ViewUp(view, button) end
end
function Ext.Place()
    for i = 1, #defs do
        local d = defs[i]
        if d.place and not broken[d.id] then
            local ok = pcall(d.place, Ext)
            if not ok then
                broken[d.id] = true
                Ext.errors = Ext.errors + 1
            end
        end
    end
end
function Ext.Hide()
    for i = 1, #defs do
        local d = defs[i]
        if d.hide and not broken[d.id] then pcall(d.hide) end
    end
end
local stages = {}
function Ext.RoomState(id)
    local room = type(id) == "string" and ns.Replay.ROOMS[id] or nil
    if not room or not room.pack then return nil, nil end
    if ns.roomLive[room.tex] then return "on", nil end
    if ns.RoomPacks.Missing(room) then return "missing", ns.RoomPacks.Hint(room) end
    return "on", nil
end
function Ext.Stage(frame)
    if type(frame) ~= "table" or not frame.CreateTexture then return nil end
    local s = stages[frame]
    if not s then
        s = ns.ReplayStage.New(frame)
        stages[frame] = s
    end
    return s
end
function Ext.Flat(id)
    local room = type(id) == "string" and ns.Replay.ROOMS[id] or nil
    if not room then return nil end
    local coords = {}
    local half = ns.Replay.FlatCoords(room, coords)
    return { path = ROOM_PATH .. room.tex, cx = room.cx, cy = room.cy, half = half, coords = coords }
end
function Ext.Floor(area, floor)
    local list = type(area) == "string" and FLOORS[area] or nil
    floor = tonumber(floor)
    if not list or not floor or not list[floor] then return nil end
    return FLOOR_PATH .. area .. "\\" .. floor .. "_"
end
