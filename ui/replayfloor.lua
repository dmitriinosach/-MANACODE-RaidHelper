local _, ns = ...
local FloorView = {}
ns.ReplayFloorView = FloorView
local Replay = ns.Replay
local RD = ns.ReplayDraw
local st = { used = 0 }
local pool = {}
local poolFile = {}
local pieces = {}
function FloorView.On()
    return RD.Saved().floorAll ~= false
end
function FloorView.Hide()
    for i = 1, st.used do pool[i]:Hide() end
    st.used = 0
end
function FloorView.Build(frame)
    st.frame = frame
    for i = 1, Replay.STRIPS do
        local tex = frame:CreateTexture(nil, "ARTWORK")
        tex:Hide()
        pool[i] = tex
    end
end
function FloorView.Use(scene)
    st.scene = scene
    local ext = ns.ReplayExt
    st.base = FloorView.On() and scene and ext and ext.Floor(scene.area, scene.floor) or nil
    if not st.base then FloorView.Hide() end
end
function FloorView.Bind(run)
    st.run = run
end
function FloorView.SetOn(on)
    RD.Saved().floorAll = on and true or false
    FloorView.Use(st.scene)
    if st.run then st.run.camDirty = true end
end
function FloorView.Place(cam, room, fixed)
    local base, frame = st.base, st.frame
    if not (base and frame) then return end
    local sky = not fixed and room and room.sky and ns.replaySky and ns.replaySky[room.sky] and true or false
    if st.sky ~= sky then
        st.sky = sky
        for i = 1, #pool do pool[i]:SetBlendMode(sky and "ADD" or "BLEND") end
    end
    local used = ns.ReplayFloor.Pieces(cam, room, fixed, Replay.STRIPS, pieces)
    for i = 1, used do
        local p, tex = pieces[i], pool[i]
        local file = base .. p.tile
        if poolFile[i] ~= file then
            tex:SetTexture(file)
            poolFile[i] = file
        end
        tex:SetPoint("TOPLEFT", frame, "CENTER", p.l, -p.t)
        tex:SetWidth(p.w)
        tex:SetHeight(p.h)
        tex:SetTexCoord(p[1], p[2], p[3], p[4], p[5], p[6], p[7], p[8])
        tex:Show()
    end
    for i = used + 1, st.used do pool[i]:Hide() end
    st.used = used
end
function FloorView.Probe()
    return st.base, st.used, pool, pieces, st.sky == true
end
