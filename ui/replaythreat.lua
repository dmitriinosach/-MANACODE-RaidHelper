local _, ns = ...
local floor = math.floor
local max = math.max
local min = math.min
local format = string.format
local WHITE = "Interface\\Buttons\\WHITE8X8"
local ROWS = 5
local PAD = 4
local GAP = 2
local SIDE = 8
local NAME_W = 82
local PCT_W = 34
local WARN = 80
local HOT = 90
local V = { stats = { rows = 0, holder = nil, shown = false } }
ns.ReplayThreatView = V
local Kit = ns.Kit
local st = { names = {}, pcts = {}, on = false, row = nil, sel = false }
local function Str(parent, justify)
    local fs = Kit.Str(parent, "GameFontHighlightSmall")
    fs:SetJustifyH(justify)
    fs:SetWordWrap(false)
    return fs
end
function V.Build(view)
    local box = CreateFrame("Frame", nil, view)
    box:SetFrameLevel(view:GetFrameLevel() + 60)
    box:Hide()
    st.box = box
    st.bg = box:CreateTexture(nil, "BACKGROUND")
    st.bg:SetTexture(WHITE)
    st.bg:SetAllPoints(box)
    Kit.Tint(st.bg, "sem.rep.thrBg")
    st.title = Str(box, "LEFT")
    st.title:SetText(ns.T("iso.thr.title"))
    Kit.Text(st.title, "text.secondary")
    st.pull = Str(box, "LEFT")
    Kit.Text(st.pull, "sem.rep.thrHot")
    st.pull:Hide()
    for i = 1, ROWS do
        st.names[i] = Str(box, "LEFT")
        st.pcts[i] = Str(box, "RIGHT")
    end
end
function V.Selected()
    return st.sel
end
function V.Select(on, add)
    st.sel = on and true or false
    st.add = st.sel and add or nil
    st.addTitle = st.add and format(ns.T("iso.thr.mob"), st.add.name or "?") or nil
    st.row = nil
    if not st.sel and st.box then
        st.box:Hide()
        st.on = false
    end
end
function V.Add()
    return st.add
end
function V.PullAt(mob, t)
    local sp = mob and mob.pulls and ns.Threat.SpanAt(mob, t)
    if not (sp and sp.pull) then return nil end
    for i = 1, #mob.pulls do
        local p = mob.pulls[i]
        if p.t == sp.from then return p end
    end
    return nil
end
function V.PullText(p)
    return format(ns.T("iso.thr.pull"), ns.ReplayWho.Name(p.prev), ns.ReplayWho.Name(p.who))
end
function V.PctTone(scaled, held)
    return held and "sem.rep.aggro" or scaled >= HOT and "sem.rep.thrHot" or scaled >= WARN and "sem.rep.thrWarn"
        or "sem.rep.castText"
end
local function Metrics()
    local k = max(1, Kit.FontScale("GameFontHighlightSmall", true))
    local h = max(12, floor(Kit.FontSize("GameFontHighlightSmall", true) * 1.25 + 0.5))
    return h, floor(NAME_W * k + 0.5), floor(PCT_W * k + 0.5)
end
local function Fill(r, pull, title)
    local h, nw, pw = Metrics()
    local top = r.top or {}
    local n = 0
    for i = 1, min(ROWS, #top) do
        local e = top[i]
        n = n + 1
        local name = st.names[n]
        local held = e.name == r.who
        name:SetText((held and ns.T("iso.thr.holds") .. " " or "") .. ns.ReplayWho.Name(e.name))
        local pct = st.pcts[n]
        pct:SetText(format("%d%%", floor(e.scaled + 0.5)))
        Kit.Text(pct, V.PctTone(e.scaled, held))
    end
    local y = -PAD
    st.title:SetText(title)
    st.title:SetWidth(nw + pw + GAP)
    st.title:ClearAllPoints()
    st.title:SetPoint("TOPLEFT", st.box, "TOPLEFT", PAD, y)
    y = y - h
    if pull then
        st.pull:SetText(V.PullText(pull))
        st.pull:ClearAllPoints()
        st.pull:SetPoint("TOPLEFT", st.box, "TOPLEFT", PAD, y)
        st.pull:SetWidth(nw + pw + GAP)
        st.pull:Show()
        y = y - h
    else
        st.pull:Hide()
    end
    for i = 1, ROWS do
        local on = i <= n
        local a, b = st.names[i], st.pcts[i]
        if on then
            a:ClearAllPoints()
            a:SetPoint("TOPLEFT", st.box, "TOPLEFT", PAD, y)
            a:SetWidth(nw)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", st.box, "TOPLEFT", PAD + nw + GAP, y)
            b:SetWidth(pw)
            y = y - h
            a:Show()
            b:Show()
        else
            a:Hide()
            b:Hide()
        end
    end
    st.box:SetWidth(PAD * 2 + nw + pw + GAP)
    st.box:SetHeight(-y + PAD - GAP)
    return n
end
function V.Place(fig, row, pull, title)
    local box = st.box
    if not box then return end
    local show = st.sel and fig ~= nil and fig.shown and row ~= nil and row.top ~= nil and #row.top > 0
    if not show then
        if st.on then
            box:Hide()
            st.on = false
        end
        V.stats.shown, V.stats.rows, V.stats.pull = false, 0, nil
        return
    end
    if st.row ~= row or st.pullP ~= pull then
        st.row, st.pullP = row, pull
        V.stats.rows = Fill(row, pull, title or ns.T("iso.thr.title"))
        V.stats.holder = row.who
        V.stats.pull = pull and (pull.prev .. ">" .. pull.who) or nil
        V.stats.title = title
    end
    box:ClearAllPoints()
    box:SetPoint("LEFT", fig, "CENTER", floor((fig.uw or fig.w or 0) / 2 + SIDE + 0.5), floor((fig.hy or 0) + 0.5))
    if not st.on then
        box:Show()
        st.on = true
    end
    V.stats.shown = true
end
function V.Frame(scene, t, bossFig)
    if not st.sel then return V.Place(nil, nil) end
    local LV = ns.ReplayLayersView
    local a = st.add
    if not a then
        local row, mob = LV.ThreatRow(scene, t)
        return V.Place(bossFig, row, V.PullAt(mob, t))
    end
    local row, mob = LV.MobRow(scene, t, a.guid)
    V.Place(ns.ReplayIsoFigs.AddFig(a), row, V.PullAt(mob, t), st.addTitle)
end
