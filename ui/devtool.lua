local _, ns = ...
local format = string.format
local concat = table.concat
local floor = math.floor
local max = math.max
local min = math.min
local T = ns.T
local Kit = ns.Kit
local W = 440
local ROW = 26
local CAP = 24
local OUT_ROWS = 10
local OUT_LINE = 14
local CUSTOM_BTN = 130
local View = { btn = {} }
ns.DevTool = View
local frame
local recText
local outText
local outBar
local edit
local lines = {}
local offset = 0
local function Render()
    if not frame then return end
    offset = max(0, min(offset, #lines - OUT_ROWS))
    local last = min(#lines, offset + OUT_ROWS)
    outText:SetText(last > offset and concat(lines, "\n", offset + 1, last) or T("dev.out.empty"))
    outBar:SetState(offset, OUT_ROWS, max(OUT_ROWS, #lines))
end
local function Out(list, chat)
    lines = list
    offset = 0
    Render()
    if chat then
        for i = 1, #list do ns.Print(list[i]) end
    end
end
local function RecState()
    if not recText then return end
    local R = ns.Recorder
    local on = R and R.IsOn() and not R.IsPaused() and R.InZone()
    recText:SetText(T(on and "dev.rec.on" or "dev.rec.off"))
    Kit.Text(recText, on and "text.good" or "text.muted")
end
local function Mark()
    local ok, msg = ns.DevMarks.Write(edit:GetText())
    ns.Print(msg)
    Out({ msg })
    if ok then edit:SetValue("") end
    RecState()
end
local function RaidOnMap()
    local n, on = GetNumRaidMembers() or 0, 0
    for i = 1, n do
        local px, py = GetPlayerMapPosition("raid" .. i)
        if (px or 0) > 0 or (py or 0) > 0 then on = on + 1 end
    end
    return on, n
end
local function Map()
    local level = GetCurrentMapDungeonLevel() or 0
    local levels = GetNumDungeonMapLevels() or 0
    local good = ns.Recorder and ns.Recorder.MapLevel and ns.Recorder.MapLevel()
    local out = { format(T("dev.map.zone"), GetRealZoneText() or "?", tostring(GetMapInfo() or "?"), level, levels,
        good and tostring(good) or T("dev.no")) }
    local x, y = GetPlayerMapPosition("player")
    out[2] = format(T("dev.map.me"), x or 0, y or 0)
    local on, n = RaidOnMap()
    out[3] = format(T("dev.map.raid"), on, n)
    if WorldMapFrame and WorldMapFrame:IsShown() then out[4] = T("dev.map.world") end
    Out(out, true)
end
local function LangMissing(out)
    local miss = ns.langMissing or {}
    if #miss == 0 then
        out[#out + 1] = T("dev.lang.ok")
        return
    end
    out[#out + 1] = format(T("dev.lang.miss"), #miss)
    for i = 1, #miss do out[#out + 1] = "  " .. miss[i] end
end
local function Auto()
    if ns.AutoRec then ns.AutoRec.DevState() end
    local out = { T("dev.out.chat") }
    LangMissing(out)
    Out(out)
end
local function Lock()
    if ns.Raid and ns.Raid.DevLock then ns.Raid.DevLock() end
    Out({ T("dev.out.chat") })
end
local function Cpu()
    local C = ns.CpuMeter
    if not C then return end
    local out = C.Set(not C.Wanted())
    out[#out + 1] = C.State()
    Out(out, true)
end
local function CpuLast()
    if ns.CpuMeter then Out(ns.CpuMeter.Report(), true) end
end
local function LagLabel()
    return T(ns.LagFind and ns.LagFind.Running() and "dev.chk.lag.stop" or "dev.chk.lag")
end
local function LagRelabel()
    local b = View.btn.lag
    if b then
        b:SetText(LagLabel())
        b.tipTitle = LagLabel()
    end
end
local function Lag()
    local LF = ns.LagFind
    if not LF then return end
    if LF.Running() then
        LF.Stop()
    else
        LF.Start(function(lines)
            Out(lines, true)
            LagRelabel()
        end)
        local prof = ns.CpuMeter and ns.CpuMeter.Profiled()
        Out({ format(T("dev.lag.out.on"), LF.DUR), T(prof and "dev.lag.out.prof" or "lag.noprof") })
    end
    LagRelabel()
end
local function SpecLabel()
    return format(T("dev.chk.spec"), T(ns.RecFilter.spec and "dev.dummy.on" or "dev.dummy.off"))
end
local function Spec()
    local on = not ns.RecFilter.spec
    ns.Recorder.SetSpec(on)
    local b = View.btn.spec
    if b then
        b:SetText(SpecLabel())
        b.tipTitle = SpecLabel()
    end
    Out({ T(on and "dev.spec.out.on" or "dev.spec.out.off") }, true)
    RecState()
end
local function KitLabel()
    return format(T("dev.chk.kit"), T(Kit.DevPainted() and "dev.dummy.on" or "dev.dummy.off"))
end
local function KitPaint()
    local n = Kit.DevPaint(not Kit.DevPainted())
    local b = View.btn.kit
    if b then
        b:SetText(KitLabel())
        b.tipTitle = KitLabel()
    end
    Out({ Kit.DevPainted() and format(T("dev.kit.out.on"), n) or T("dev.kit.out.off") })
end
local function RawLabel()
    return format(T("dev.chk.raw"), T(ns.GetDB().settings.keepRaw and "dev.dummy.on" or "dev.dummy.off"))
end
local function KeepRaw()
    local on = not ns.GetDB().settings.keepRaw
    if ns.Store then ns.Store.SetKeepRaw(on) else ns.GetDB().settings.keepRaw = on or nil end
    local b = View.btn.raw
    if b then
        b:SetText(RawLabel())
        b.tipTitle = RawLabel()
    end
    Out({ T(on and "dev.raw.out.on" or "dev.raw.out.off") })
end
local function Relabel(key, text)
    local b = View.btn[key]
    if b then
        b:SetText(text)
        b.tipTitle = text
    end
end
local BG_MIN = 2
local BG_HITCH = 0.1
local BG_GC_KB = 1024
local BG_KEEP = 80
local bg = { on = false, t0 = 0, mem = 0, last = {}, lines = {} }
local bgFrame
local function Sec(v)
    return ns.Dec(format("%.1f", v))
end
local function BgLine(kind, text)
    local now = GetTime()
    local prev = bg.last[kind]
    bg.last[kind] = now
    local line = format(T("dev.bg.line"), Sec(now - bg.t0), text)
    if prev then line = line .. format(T("dev.bg.gap"), Sec(now - prev)) end
    ns.Print(line)
    local list = bg.lines
    list[#list + 1] = line
    if #list > BG_KEEP then table.remove(list, 1) end
    if lines == list then
        offset = #list
        Render()
    end
end
local function Caller()
    local s = debugstack and debugstack(3, 8, 0) or ""
    local name = s:match("AddOns[\\/]([^\\/]+)[\\/]")
    if name then return name end
    return s:find("FrameXML", 1, true) and "Blizzard" or "?"
end
local function OnInspect(unit)
    if not bg.on then return end
    BgLine("inspect", format(T("dev.bg.inspect"), (unit and UnitName(unit)) or tostring(unit), Caller()))
end
local function OnSlow(key, ms)
    BgLine(key, format(T("dev.bg.slow"), key, Sec(ms)))
end
local function BgStep(_, elapsed)
    local mem = collectgarbage("count")
    if elapsed >= BG_HITCH then
        local gc = bg.mem - mem > BG_GC_KB
        BgLine("hitch", format(T(gc and "dev.bg.hitch.gc" or "dev.bg.hitch"), floor(elapsed * 1000 + 0.5)))
    end
    bg.mem = mem
end
local function BgEvent()
    BgLine("ready", T("dev.bg.ready"))
end
local function BgLabel()
    return format(T("dev.chk.bglog"), T(bg.on and "dev.dummy.on" or "dev.dummy.off"))
end
local function BgLog()
    bg.on = not bg.on
    if not bgFrame then
        bgFrame = CreateFrame("Frame")
        bgFrame:Hide()
        bgFrame:SetScript("OnUpdate", BgStep)
        bgFrame:SetScript("OnEvent", BgEvent)
    end
    if bg.on then
        bg.t0, bg.mem, bg.last, bg.lines = GetTime(), collectgarbage("count"), {}, { T("dev.bg.out.on") }
        ns.Prof.log = { min = BG_MIN, fn = OnSlow }
        bgFrame:RegisterEvent("INSPECT_TALENT_READY")
        bgFrame:Show()
        Out(bg.lines)
    else
        ns.Prof.log = nil
        bgFrame:UnregisterEvent("INSPECT_TALENT_READY")
        bgFrame:Hide()
        Out({ T("dev.bg.out.off") })
    end
    ns.Print(T(bg.on and "dev.bg.out.on" or "dev.bg.out.off"))
    Relabel("bglog", BgLabel())
end
if type(hooksecurefunc) == "function" and type(NotifyInspect) == "function" then
    hooksecurefunc("NotifyInspect", OnInspect)
end
local function InspLabel()
    local paused = ns.Specs and ns.Specs.paused
    return format(T("dev.chk.insp"), T(paused and "dev.dummy.off" or "dev.dummy.on"))
end
local function Insp()
    local S = ns.Specs
    if not S then return end
    S.Pause(not S.paused)
    Relabel("insp", InspLabel())
    Out({ T(S.paused and "dev.insp.out.off" or "dev.insp.out.on") }, true)
end
local function OnBtn(self)
    self.run(self.arg)
end
local function Btn(parent, text, tip, run, arg)
    local b = Kit.Button(parent)
    b:SetHeight(Kit.Space.ctl)
    b:SetText(text)
    b.tipTitle = text
    b.tip = tip
    b.run, b.arg = run, arg
    b.onClick = OnBtn
    return b
end
local function Put(b, x, y, w)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", frame, "TOPLEFT", x, y)
    b:SetWidth(w)
end
local SMALL = "GameFontHighlightSmall"
local parts = { caps = {}, checks = {} }
local function Group(text)
    local cap = Kit.Caption(frame, text, 100)
    parts.caps[#parts.caps + 1] = cap
end
local function DragStop(self)
    self:StopMovingOrSizing()
    local point, _, _, x, y = self:GetPoint()
    local ui = ns.GetDB().settings.ui
    ui.devPoint, ui.devX, ui.devY = point, x, y
end
local function Wheel(_, delta)
    offset = offset - delta
    Render()
end
local function BarScroll(v)
    offset = v
    Render()
end
local CHECKS = {
    { "map", Map }, { "auto", Auto }, { "lock", Lock }, { "cpu", Cpu },
    { "cpulast", CpuLast }, { "spec", Spec }, { "lag", Lag }, { "bglog", BgLog }, { "insp", Insp },
    { "cpulive", function() if ns.CpuLiveView then ns.CpuLiveView.Toggle() end end },
    { "ver", function() if ns.VerToast then ns.VerToast.Demo() end end },
    { "kit", KitPaint }, { "raw", KeepRaw },
    { "epkill", function() Out(ns.RaidEP.DevKill(), true) end },
    { "epmember", function() Out(ns.RaidEP.DevMember(), true) end },
    { "epgroup", function() Out(ns.RaidEP.DevGroup(), true) end },
    { "epzone", function() Out(ns.RaidEP.DevZone(), true) end },
}
local function BuildParts()
    parts.title = Kit.Str(frame, "GameFontNormal")
    parts.title:SetText(T("dev.title"))
    Kit.Title(parts.title)
    parts.close = Kit.CloseButton(frame, View.Hide)
    parts.close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, -5)
    Group(T("dev.g.marks"))
    recText = Kit.Str(frame, SMALL)
    recText:SetJustifyH("LEFT")
    edit = Kit.Edit(frame)
    edit:SetMaxLetters(60)
    edit.tipTitle = T("dev.mark.custom")
    edit.tip = T("dev.mark.edit.tip")
    parts.custom = Btn(frame, T("dev.mark.custom"), T("dev.mark.custom.tip"), Mark)
    View.btn.custom = parts.custom
    View.edit = edit
    Group(T("dev.g.checks"))
    for i = 1, #CHECKS do
        local key = CHECKS[i][1]
        local text = key == "spec" and SpecLabel() or key == "lag" and LagLabel() or key == "kit" and KitLabel()
            or key == "raw" and RawLabel() or key == "bglog" and BgLabel() or key == "insp" and InspLabel()
            or T("dev.chk." .. key)
        local b = Btn(frame, text, T("dev.chk." .. key .. ".tip"), CHECKS[i][2])
        parts.checks[i] = b
        View.btn[key] = b
    end
    Group(T("dev.g.out"))
    local box = CreateFrame("Frame", nil, frame)
    box:EnableMouseWheel(true)
    box:SetScript("OnMouseWheel", Wheel)
    outText = Kit.Str(box, SMALL)
    outText:SetPoint("TOPLEFT", box, "TOPLEFT", 0, 0)
    outText:SetJustifyH("LEFT")
    outText:SetJustifyV("TOP")
    outText:SetNonSpaceWrap(true)
    Kit.Text(outText, "text.secondary")
    outBar = Kit.ScrollBar(box, OUT_ROWS * OUT_LINE)
    outBar:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, 0)
    outBar.onScroll = BarScroll
    parts.box = box
end
local function Layout()
    local pad, gap = Kit.Space.pad, Kit.Space.row
    local k = Kit.FontScale(SMALL, true)
    local w = floor(W * k + 0.5)
    local row, cap = Kit.GrowH(ROW, SMALL), Kit.GrowH(CAP, "GameFontNormal")
    local line = Kit.GrowH(OUT_LINE, SMALL)
    local custom = floor(CUSTOM_BTN * k + 0.5)
    local inner = w - pad * 2
    frame:SetWidth(w)
    parts.title:ClearAllPoints()
    parts.title:SetPoint("TOPLEFT", frame, "TOPLEFT", pad, -12)
    local y = -Kit.GrowH(36, "GameFontNormal")
    local function Caption(i)
        local c = parts.caps[i]
        Kit.CaptionWidth(c, inner)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", frame, "TOPLEFT", pad, y)
        y = y - cap
    end
    Caption(1)
    recText:ClearAllPoints()
    recText:SetPoint("TOPLEFT", frame, "TOPLEFT", pad, y)
    recText:SetWidth(inner)
    y = y - Kit.GrowH(18, SMALL)
    edit:ClearAllPoints()
    edit:SetPoint("TOPLEFT", frame, "TOPLEFT", pad, y)
    edit:SetWidth(inner - custom - gap)
    Put(parts.custom, pad + inner - custom, y, custom)
    y = y - row - 4
    Caption(2)
    local half = floor((inner - gap) / 2)
    local n = #parts.checks
    for i = 1, n do
        local alone = i == n and n % 2 == 1
        Put(parts.checks[i], pad + ((i - 1) % 2) * (half + gap), y - floor((i - 1) / 2) * row, alone and inner or half)
    end
    y = y - floor((#parts.checks + 1) / 2) * row - 4
    Caption(3)
    local h = OUT_ROWS * line
    parts.box:ClearAllPoints()
    parts.box:SetPoint("TOPLEFT", frame, "TOPLEFT", pad, y)
    parts.box:SetWidth(inner)
    parts.box:SetHeight(h)
    outText:SetWidth(inner - 12)
    outText:SetHeight(h)
    outBar:SetHeight(h)
    y = y - h - pad
    frame:SetHeight(-y)
end
local function Build()
    frame = CreateFrame("Frame", "HTP_FailWatchDevTool", UIParent)
    frame:SetWidth(W)
    frame:SetFrameStrata("HIGH")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetClampedToScreen(true)
    frame.sized = true
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", DragStop)
    frame:SetScript("OnShow", RecState)
    local ui = ns.GetDB().settings.ui
    frame:SetPoint(ui.devPoint or "CENTER", UIParent, ui.devPoint or "CENTER", ui.devX or 0, ui.devY or 0)
    tinsert(UISpecialFrames, "HTP_FailWatchDevTool")
    BuildParts()
    Layout()
    Kit.Window(frame)
    Render()
    RecState()
    frame:Hide()
end
Kit.OnFont(function()
    if frame then
        Layout()
        Render()
    end
end)
function View.Show()
    if not frame then Build() end
    frame:Show()
    RecState()
end
function View.Hide()
    if frame then frame:Hide() end
end
function View.Toggle()
    if frame and frame:IsShown() then View.Hide() else View.Show() end
end
function View.IsShown()
    return frame ~= nil and frame:IsShown() and true or false
end
function View.Lines()
    return lines
end
