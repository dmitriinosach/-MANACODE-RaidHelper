local _, ns = ...
local format = string.format
local floor = math.floor
local max = math.max
local min = math.min
local STATUS_PERIOD = 0.5
local STILL = { after = 0.5, step = 0.1 }
local FOCUS_DIM = 0.4
local FOCUS_DIM_STRONG = 0.22
local HUGE = 1e9
local START = -HUGE
local Iso = { dev = false }
ns.ReplayIso = Iso
local Replay = ns.Replay
local RD = ns.ReplayDraw
local Size = ns.ReplaySize
local Tour = ns.ReplayTour
local IsoCam = ns.ReplayIsoCam
local IsoFigs = ns.ReplayIsoFigs
local IsoBuild = ns.ReplayIsoBuild
local START_ANGLE, START_TILT, START_PERSP = IsoCam.START_ANGLE, IsoCam.START_TILT, IsoCam.START_PERSP
local SCENE = IsoBuild.SCENE
local dim = IsoBuild.dim
local ui = {}
local run = {
    t = 0, playing = false, speed = 1, camDirty = true, fitZoom = 1,
    focusA = {}, quiet = {}, roles = {}, focusHeal = false,
    figScale = 1, deathShown = -1,
    marksDirty = true, stripUsed = 0,
    tilt3 = START_TILT, persp3 = START_PERSP, flat = false, loading = false,
    msSum = 0, msN = 0, msMax = 0, acc = 0, shown = 0, levelBase = 0,
    lastClock = -1, hover = nil, figCount = 0, hasTex = false, gapKind = "", gapSince = -1, gapLevel = -1,
    fadeA = 0, snapScene = false,
}
local cam = { angle = START_ANGLE, tilt = START_TILT, persp = START_PERSP, zoom = 1, lift = 0, r = 1, a = 0,
              cx = 0, cy = 0, w = dim.viewW, h = dim.viewH, c = 1, s = 0 }
local figs, afigs, order, strips, dots = IsoFigs.figs, IsoFigs.afigs, IsoFigs.order, IsoFigs.strips, IsoFigs.dots
local Bar = ns.ReplayBar
local ViewMenu = ns.ReplayViewMenu
local LayersView = ns.ReplayLayersView
local Follow = ns.ReplayFollow
local Figs = ns.ReplayFigs
local Geo = ns.ReplayGeo
local Sky = ns.ReplaySky
local Realm = ns.ReplayRealmView
local Soul = ns.ReplaySoulView
local NewFigure, ConfigFigure, HideFigure = IsoFigs.NewFigure, IsoFigs.ConfigFigure, IsoFigs.HideFigure
local PlaceFigures, PlaceFloor, PlaceDeaths = IsoFigs.PlaceFigures, IsoFigs.PlaceFloor, IsoFigs.PlaceDeaths
local UseFloor = IsoFigs.UseFloor
local ApplyCamera, UpdateCamUi, Saved = IsoCam.ApplyCamera, IsoCam.UpdateCamUi, IsoCam.Saved
local SaveCamera, Reframe, ResetCamera = IsoCam.SaveCamera, IsoCam.Reframe, IsoCam.ResetCamera
local Hover, Drag = IsoCam.Hover, IsoCam.Drag
local Around, Relayout, Build = IsoBuild.Around, IsoBuild.Relayout, IsoBuild.Build
local picked
local Clamp = RD.Clamp
local function MinSec(sec)
    sec = max(0, floor(sec))
    return floor(sec / 60), sec % 60
end
local UpdatePlay = Bar.UpdatePlay
local function UpdateGap()
    local scene = run.scene
    local kind, since, level = Replay.GapAt(scene, run.t)
    if kind == run.gapKind and since == run.gapSince and level == run.gapLevel then return end
    run.gapKind, run.gapSince, run.gapLevel = kind, since, level
    if not kind then
        ui.gap:Hide()
        return
    end
    local text
    if kind == "lost" then
        text = format(ns.T("iso.gap.lost"), MinSec(since - scene.pull))
    else
        local note = ns.Encounters.FloorNote(scene.fight.boss, level)
        text = note and ns.T("map.note." .. note) or format(ns.T("iso.gap.away"), level)
    end
    ui.gap:SetText(text)
    ui.gap:Show()
end
local function Status()
    if not (ns.Prof.on or Iso.dev) then
        ui.status:SetText("")
        return
    end
    local n = max(1, run.msN)
    local st = LayersView.stats
    ui.status:SetText(format(ns.T("iso.status"), run.msSum / n, run.msMax, run.shown, GetFramerate(), run.speed) .. " "
        .. format(ns.T("iso.status.layers"), st.badges, st.pools, st.cones, st.blasts, st.adds))
    run.msSum, run.msN, run.msMax = 0, 0, 0
end
local SwapScene
local UpdateFightNav
local function WantScene()
    local base = run.base
    local alt = base and base.alt
    if not alt then return base end
    if run.pin then return run.pin == "alt" and alt or base end
    if run.focus and Follow.On() then return Replay.InsideOne(base, run.focus, run.t) and alt or base end
    return Replay.AltAt(base, run.t) and alt or base
end
local function StepScene(elapsed)
    local want = WantScene()
    if want and want ~= run.scene then
        if run.snapScene then
            SwapScene(want)
        else
            run.fadeA = min(1, run.fadeA + elapsed / SCENE.fade)
            if run.fadeA >= 1 then SwapScene(want) end
        end
    elseif run.fadeA > 0 then
        run.fadeA = max(0, run.fadeA - elapsed / SCENE.fade)
    end
    run.snapScene = false
    if run.fadeA > 0 then
        ui.fade:SetAlpha(run.fadeA)
        if not ui.fade:IsShown() then ui.fade:Show() end
        return true
    end
    if ui.fade:IsShown() then ui.fade:Hide() end
    return want ~= run.scene
end
local function Tick(self, elapsed)
    if not run.scene then return end
    local busy = StepScene(elapsed)
    local scene, base = run.scene, run.base
    local p0 = debugprofilestop()
    if run.playing then
        local was = run.t
        run.t = run.t + elapsed * run.speed
        local folds = scene.layers and scene.layers.folds
        if folds and #folds > 0 then
            run.t = scene.pull + ns.ReplayMarks.Skip(folds, was - scene.pull, run.t - scene.pull)
        end
        if run.t >= scene.to then
            run.t = scene.to
            run.playing = false
            UpdatePlay()
        end
    end
    Bar.Step()
    if run.drag then Drag() end
    local turned, snapped = Geo.Step(cam, elapsed)
    if snapped then
        run.tilt3, run.persp3, run.flat = cam.tilt, 0, false
        Reframe()
        SaveCamera()
    elseif turned then
        run.camDirty = true
    end
    local still = not run.playing and not run.drag and not snapped and not run.camDirty and not busy
        and not run.marksDirty and run.t == run.stillT
        and not IsMouseButtonDown("LeftButton") and not IsMouseButtonDown("RightButton")
    run.stillT = run.t
    if still then
        run.stillFor = (run.stillFor or 0) + elapsed
        if run.stillFor > STILL.after then
            run.stillAcc = (run.stillAcc or 0) + elapsed
            if run.stillAcc < STILL.step then
                Hover()
                return
            end
            elapsed, run.stillAcc = run.stillAcc, 0
        end
    else
        run.stillFor, run.stillAcc = 0, 0
    end
    Follow.Step(elapsed)
    if Geo.Time(scene, run.t) and not run.camDirty and not run.flat then PlaceFloor() end
    if run.camDirty then ApplyCamera() end
    Sky.Place(cam, scene, run.t, Geo.Shown())
    Replay.Sample(scene, run.t)
    if scene ~= base then Replay.Sample(base, run.t) end
    Realm.Sample(scene, run.t, figs)
    Soul.Sample(base, run.t)
    if scene ~= base then Soul.Fill(scene, run.t) end
    LayersView.Place(scene, cam, run.t, figs)
    Realm.Place(scene, cam, run.t)
    ns.ReplaySwarmView.Place(scene, cam, run.t)
    ns.ReplayOozeView.Place(scene, cam, run.t)
    ns.ReplayClassView.Place(scene, cam, run.t)
    ns.ReplaySpreadView.Place(scene, cam, run.t)
    ns.ReplayCueView.Place(scene, cam, run.t)
    ns.ReplayArrowsView.Place(scene, cam, run.t)
    if ns.ReplayExt then ns.ReplayExt.Place() end
    Soul.Place(base, scene, run.t)
    if ns.ReplayModeView then ns.ReplayModeView.Alpha(scene, run.t, run.focusA) end
    PlaceFigures(elapsed)
    ns.ReplayUnitsView.Place(scene, run.t, figs, #scene.tracks, cam.zoom / max(1e-6, run.fitZoom), cam, afigs)
    local TV = ns.ReplayThreatView
    TV.Place(figs[#scene.tracks + 1], TV.Selected() and LayersView.ThreatRow(scene, run.t) or nil)
    if ns.ReplayRaidView then ns.ReplayRaidView.Place(run.t) end
    if ns.ReplayFoesView then ns.ReplayFoesView.Place(scene, run.t, figs) end
    if ns.ReplayModeView then ns.ReplayModeView.Place(scene, figs) end
    ns.ReplayFeed.Update(run.t - scene.pull)
    PlaceDeaths()
    run.marksDirty = false
    Bar.UpdateScrub()
    UpdateGap()
    Hover()
    Follow.Place(elapsed)
    local ms = debugprofilestop() - p0
    run.msSum = run.msSum + ms
    run.msN = run.msN + 1
    if ms > run.msMax then run.msMax = ms end
    if ns.Prof.on then ns.Prof.Add("iso.frame", ms, run.shown) end
    run.acc = run.acc + elapsed
    if run.acc >= STATUS_PERIOD then
        run.acc = 0
        Status()
    end
end
local function ApplyFocus()
    local scene = run.scene
    local A, Q = run.focusA, run.quiet
    for k = 1, #A do A[k] = nil end
    for k in pairs(Q) do Q[k] = nil end
    local strong = Saved().strong ~= false
    if ns.ReplayModeView then ns.ReplayModeView.Focus(run.focus) end
    if scene and run.focus and not (ns.ReplayModeView and ns.ReplayModeView.Active()) then
        for k = 1, #scene.tracks do
            local name = scene.tracks[k].name
            local role = run.roles[name]
            local keep = name == run.focus or role == "tank" or (run.focusHeal and role == "heal")
            A[k] = keep and 1 or strong and FOCUS_DIM_STRONG or FOCUS_DIM
            if strong and not keep then Q[k] = true end
        end
    end
    ns.ReplayUnitsView.SetQuiet(Q)
    for k = 1, run.figCount do figs[k].alpha = nil end
    LayersView.Focus(run.focus)
    ns.ReplayUnitsView.Focus(run.focus)
    if ns.ReplayRaidView then ns.ReplayRaidView.Focus(run.focus) end
    ns.ReplayArrowsView.Focus(run.focus)
    IsoBuild.ShowFocus(run.focus)
    if Bar.Focus(run.focus) then IsoBuild.Refit() end
    Follow.Apply()
end
local function SetFocus(name)
    local scene = run.scene
    if name and scene and not scene.fight.players[name] then name = nil end
    run.focus = name
    ApplyFocus()
end
local RolesLate
local function FindRoles(scene, s)
    local roles = run.roles
    for name in pairs(roles) do roles[name] = nil end
    s = s or ns.Summary and ns.Summary.Peek(scene.fight)
    if not s and ns.Summary and not InCombatLockdown() then
        local fight = scene.fight
        ns.Summary.Of(fight, function(sum) RolesLate(fight, sum) end)
    end
    if s and s.byName then
        for name, p in pairs(s.byName) do
            if p.role == "tank" or p.role == "heal" then roles[name] = p.role end
        end
    end
    local L = scene.layers
    if L and next(roles) == nil then
        for name in pairs(L.tanks) do roles[name] = "tank" end
    end
end
RolesLate = function(fight, s)
    local base = run.base
    if not (base and base.fight == fight and s) then return end
    FindRoles(base, s)
    for k = 1, #base.tracks do ConfigFigure(figs[k], base.tracks[k], base) end
    ns.ReplayClassView.Use(run.scene, run.roles)
    if ns.ReplayRaidView then ns.ReplayRaidView.Use(base, run.roles) end
    if ns.ReplayModeView then ns.ReplayModeView.Use(base, run.roles) end
    Bar.Use(base)
    IsoBuild.Refit()
    run.marksDirty = true
    ApplyFocus()
end
local function SetHeal(on)
    run.focusHeal = on and true or false
    Saved().focusHeal = run.focusHeal
    ApplyFocus()
end
local function SetStrong(on)
    Saved().strong = (not on) and false or nil
    ApplyFocus()
end
local function ApplySeek()
    local scene = run.scene
    if not scene or not run.seek then return end
    run.t = Clamp(scene.pull + run.seek, scene.from, scene.to)
    run.seek = nil
    run.snapScene = true
    run.playing = run.t < scene.to
    run.marksDirty = true
    UpdatePlay()
end
local function Resume()
    local scene = run.scene
    if run.t >= scene.to then run.t = scene.from end
    run.playing = true
    run.marksDirty = true
    UpdatePlay()
end
local function UpdateSceneBtn()
    local b = ui.nav and ui.nav.scene
    if not b then return end
    local base = run.base
    local was = b:IsShown()
    if not (base and base.alt) then
        b:Hide()
        if was then IsoBuild.LayoutNav() end
        return
    end
    local onBase = run.scene == base
    b.label = ns.T(onBase and "iso.scene.base" or "iso.scene.alt")
    b.icon:SetTexture(onBase and IsoBuild.ICONS.throne or IsoBuild.ICONS.soul)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.tip = format(ns.T(run.pin and "iso.tip.scene.pin" or "iso.tip.scene.auto"), b.label)
    b.tipClick = ns.T(run.pin and "iso.tip.scene.pin.act" or "iso.tip.scene.auto.act")
    b:SetActive(run.pin ~= nil)
    b:Show()
    if not was then IsoBuild.LayoutNav() end
end
local function StepFight(step)
    local f = run.fight and ns.FightTree and ns.FightTree.Near(run.fight, step)
    if f then Iso.Open(f, nil, run.focus) end
end
UpdateFightNav = function()
    if not (ui.prevBtn and ui.nextBtn) then return end
    local Tree = ns.FightTree
    local prev = run.fight and Tree and Tree.Near(run.fight, -1)
    local nxt = run.fight and Tree and Tree.Near(run.fight, 1)
    if prev then ui.prevBtn:Enable() else ui.prevBtn:Disable() end
    if nxt then ui.nextBtn:Enable() else ui.nextBtn:Disable() end
    local alone = not (prev or nxt)
    if alone == not ui.prevBtn:IsShown() then return end
    if alone then
        ui.prevBtn:Hide()
        ui.nextBtn:Hide()
    else
        ui.prevBtn:Show()
        ui.nextBtn:Show()
    end
    ns.ReplaySize.Place()
end
SwapScene = function(sc)
    run.scene = sc
    run.deathShown = -1
    run.gapKind, run.gapSince, run.gapLevel = "", -1, -1
    LayersView.Use(sc)
    ns.ReplayClassView.Use(sc, run.roles)
    ns.ReplaySpreadView.Use(sc)
    ns.ReplayCueView.Use(sc)
    ns.ReplayArrowsView.Use(sc)
    ns.ReplayUnitsView.Use(sc)
    if ns.ReplayFoesView then ns.ReplayFoesView.Use(sc) end
    ConfigFigure(figs[#sc.tracks + 1], nil, sc)
    UseFloor(sc.room)
    ResetCamera(false)
    Follow.Apply()
    run.marksDirty = true
    UpdateSceneBtn()
end
local function UseScene(scene)
    Replay.Prep(scene)
    run.scene, run.base, run.fadeA = scene, scene, 0
    ui.fade:Hide()
    run.t = scene.from
    run.playing = false
    run.deathShown, run.lastClock = -1, -1
    run.gapKind, run.gapSince, run.gapLevel = "", -1, -1
    Figs.Bind(figs, ui.view)
    FindRoles(scene)
    LayersView.Use(scene)
    Realm.Use(scene)
    ns.ReplaySwarmView.Use(scene)
    ns.ReplayOozeView.Use(scene)
    ns.ReplayClassView.Use(scene, run.roles)
    ns.ReplaySpreadView.Use(scene)
    ns.ReplayCueView.Use(scene)
    ns.ReplayArrowsView.Use(scene)
    ns.ReplayThreatView.Select(false)
    ns.ReplayUnitsView.Use(scene)
    if ns.ReplayRaidView then ns.ReplayRaidView.Use(scene, run.roles) end
    if ns.ReplayFoesView then ns.ReplayFoesView.Use(scene) end
    Soul.Use(scene)
    run.feedHas = ns.ReplayFeed.Use(scene.layers)
    if ns.ReplayModeView then ns.ReplayModeView.Use(scene, run.roles) end
    ns.ReplayNoPatchView.Use(scene)
    Relayout()
    local n = #scene.tracks
    for k = #figs + 1, n + 1 do figs[k] = NewFigure(ui.view) end
    for k = 1, #figs do HideFigure(figs[k]) end
    for k = 1, n do ConfigFigure(figs[k], scene.tracks[k], scene) end
    ConfigFigure(figs[n + 1], nil, scene)
    run.figCount = n + 1
    for k = 1, n + 1 do order[k] = k end
    for k = n + 2, #order do order[k] = nil end
    UseFloor(scene.room)
    ResetCamera(false)
    Bar.Use(scene)
    IsoBuild.Refit()
    UpdatePlay()
    ApplySeek()
    SetFocus(run.want)
    local want = WantScene()
    if want and want ~= run.scene then SwapScene(want) end
    run.snapScene = false
    UpdateSceneBtn()
    Tour.Auto()
end
local shared = { ui = ui, run = run, cam = cam, dim = dim, figs = figs, Iso = Iso, Tick = Tick, SetFocus = SetFocus,
                 SetHeal = SetHeal, SetStrong = SetStrong, UpdateSceneBtn = UpdateSceneBtn, PlaceFloor = PlaceFloor, StepFight = StepFight }
IsoCam.Bind(shared)
IsoFigs.Bind(shared)
IsoBuild.Bind(shared)
local function SelectedFight()
    local f = ns.SummaryView and ns.SummaryView.Fight and ns.SummaryView.Fight() or picked
    if f then return f, false end
    if not ns.Encounters.Ready() then return nil, false end
    local all = ns.Encounters.Fights()
    local best
    for i = 1, #all do
        if Replay.HasRoom(all[i].boss) and (not best or all[i].from > best.from) then best = all[i] end
    end
    return best, true
end
local function DropViews()
    for k = 1, #figs do HideFigure(figs[k]) end
    for k = 1, #afigs do HideFigure(afigs[k]) end
    run.orderN = nil
    for k = 1, #strips do strips[k]:Hide() end
    run.stripUsed = 0
    for k = 1, #dots do dots[k]:Hide() end
    ns.ReplayFloorView.Use(nil)
    Geo.Use(nil)
    LayersView.Use(nil)
    Realm.Use(nil)
    ns.ReplaySwarmView.Use(nil)
    ns.ReplayOozeView.Use(nil)
    ns.ReplayClassView.Use(nil)
    ns.ReplayUnitsView.Use(nil)
    if ns.ReplayRaidView then ns.ReplayRaidView.Use(nil) end
    if ns.ReplayFoesView then ns.ReplayFoesView.Use(nil) end
    ns.ReplaySpreadView.Use(nil)
    ns.ReplayCueView.Use(nil)
    ns.ReplayArrowsView.Use(nil)
    if ns.ReplayExt then ns.ReplayExt.Hide() end
    Soul.Use(nil)
    ns.ReplayFeed.Use(nil)
    if ns.ReplayModeView then ns.ReplayModeView.Use(nil) end
    Bar.Use(nil)
end
local function Release()
    if not (run.fight or run.base or run.loading) then return end
    Replay.Cancel()
    run.loading, run.fight = false, nil
    run.scene, run.base, run.pin, run.fadeA = nil, nil, nil, 0
    if not ui.frame then return end
    ui.fade:Hide()
    DropViews()
    ns.ReplayNoPatchView.Use(nil)
    if ns.ReplayBarsView then ns.ReplayBarsView.Drop() end
    UpdateSceneBtn()
end
shared.Release = Release
local function LoadFight(fight)
    run.fight = fight
    run.scene, run.base, run.pin, run.fadeA = nil, nil, nil, 0
    ui.fade:Hide()
    UpdateSceneBtn()
    run.loading = true
    DropViews()
    ns.ReplaySize.SetTitle(Bar.Head(fight))
    UpdateFightNav()
    ui.hint:SetText(ns.T("iso.loading"))
    ui.hint:Show()
    ui.gap:Hide()
    ns.ReplayNoPatchView.Use(nil)
    ui.status:SetText("")
    Replay.Load(fight, function(scene)
        if run.fight ~= fight then return end
        run.loading = false
        if not ui.frame:IsShown() then return end
        if not scene or #scene.tracks == 0 then
            ui.hint:SetText(ns.T(ns.Store.Bare(fight) and "rec.bare" or "iso.nodata"))
            ui.hint:Show()
            return
        end
        UseScene(scene)
    end)
end
function Iso.Show()
    local fight, auto = SelectedFight()
    if not fight then
        ns.Print(ns.T("iso.nofight"))
        return
    end
    if not ui.frame then Build() end
    run.want = run.focus
    ui.frame:Show()
    if run.fight ~= fight or not run.scene then
        run.seek = START
        LoadFight(fight)
    else
        run.seek = nil
        Resume()
        Tour.Auto()
    end
end
function Iso.Open(fight, t, who)
    if not fight then return end
    if not ui.frame then Build() end
    run.seek = tonumber(t) and max(0, tonumber(t)) or START
    run.want = who
    ui.frame:Show()
    if run.fight ~= fight or (not run.scene and not run.loading) then
        LoadFight(fight)
    elseif run.scene then
        ApplySeek()
        SetFocus(who)
        UpdateFightNav()
        Tour.Auto()
    end
end
function Iso.IsShown()
    return ui.frame ~= nil and ui.frame:IsShown() and true or false
end
function Iso.Wake()
    run.stillFor, run.stillAcc = 0, 0
end
function Iso.Hide()
    if ui.frame then ui.frame:Hide() end
    Release()
end
function Iso.Release()
    if ui.frame and (ui.frame:IsShown() or ns.ReplaySize.IsFolded()) then return false end
    Release()
    return true
end
function Iso.Focus(name)
    SetFocus(name)
end
function Iso.Scene()
    return run.base
end
function Iso.Shown()
    return run.scene
end
function Iso.Now()
    return run.t, run.playing, run.speed
end
function Iso.Title(fight)
    return Bar.Title(fight)
end
function Iso.Toggle()
    if ui.frame and ui.frame:IsShown() then Iso.Hide() else Iso.Show() end
end
function Iso.SetPlaying(on)
    if not run.scene then return end
    run.playing = on and true or false
    UpdatePlay()
end
function Iso.SetGeo(on, quiet)
    Geo.on = on and true or false
    Saved().geo = Geo.on
    if run.scene then
        if Geo.on then
            Geo.Snap(cam, cam.angle, 0, 0)
        else
            Geo.Cancel()
            run.persp3 = START_PERSP
            Reframe()
        end
    end
    UpdateCamUi()
    if not quiet then ns.Print(ns.T(Geo.on and "iso.geo.on" or "iso.geo.off")) end
end
function Iso.BarsFrame()
    if not ui.frame then Build() end
    return ui.bars
end
function Iso.ViewFrame()
    if not ui.frame then Build() end
    return ui.view
end
function Iso.Layout()
    if not ui.frame then Build() end
    local aw, ah = Around()
    return { w = aw + dim.viewW, h = ah + dim.viewH, viewW = dim.viewW, viewH = dim.viewH, sideH = dim.sideH,
             barsH = dim.barsH, nav = ui.navRects, navBtns = ui.nav, camW = cam.w, camH = cam.h, fitZoom = run.fitZoom,
             figScale = run.figScale, size = Size.Probe(), tour = Tour.Probe(), feedRows = ns.ReplayFeed.Stats().rows,
             bar = Bar.Probe(), menu = ViewMenu.Probe(), notice = ns.ReplayNoPatchView.Probe(), narrow = run.narrow, zoom = cam.zoom,
             tilt = run.tilt3, flat = run.flat, speed = run.speed, heal = run.focusHeal, angle = cam.angle,
             scene = run.scene and (run.scene == run.base and "base" or "alt") or nil, pin = run.pin, fade = run.fadeA,
             camR = cam.r, camCx = cam.cx, camCy = cam.cy, cam = cam, gap = run.gapKind or nil,
             title = ui.title:GetText(), titleFs = ui.title, prevBtn = ui.prevBtn, nextBtn = ui.nextBtn, focusX = ui.focusX,
             focusText = ui.focus, navW = IsoBuild.NAV_W, fight = run.fight, loading = run.loading, side = ui.side, view = ui.view,
             box = IsoBuild.Box(), page = ui.page, rule = ui.rule, navGroup = ui.navGroup }
end
if ns.MapView and ns.MapView.SetFight then
    hooksecurefunc(ns.MapView, "SetFight", function(f) picked = f end)
end
