local _, ns = ...
local format = string.format
local floor = math.floor
local ceil = math.ceil
local max = math.max
local min = math.min
local tsort = table.sort
local SIDE = ns.FightList and ns.FightList.WIDTH or 240
local K = {}
K.EFFW = 272
local MARGIN = 6
K.GAP = 6
K.ROW = 15
K.RULER = 34
K.RULERGAP = 2
K.HEADH = 36
K.FOOTH = 8
K.SIDETOP = 34
K.SIDEBOT = 12
K.FXTOP = 34
K.FXBOT = 22
K.MINROWS = 5
K.GUTTERMIN = 120
K.GUTTERMAX = 240
K.GUTTERSHARE = 0.2
K.PLOTMIN = 220
K.MARKW = 52
K.MARKGAP = 8
K.ICONMIN = 10
K.ICONMAX = 20
K.SWING_SPELL = 6603
K.SWING_ICON = "Interface\\Icons\\INV_Sword_04"
K.ICONSHARE = 0.6
K.FXROW = 18
K.INDENT = 11
K.FXPAD = 3
K.FXBAR = K.FXROW - K.FXPAD * 2
K.MISSH = 5
K.THEAD = 14
K.TOPPAD = 6
K.NAMEX = 3
K.SKULLSZ = 16
K.ZEROBAR = 2
K.CFGICON = 16
K.BARGAP = 4
K.GLUEPX = 2
K.LANEMAX = 600
K.CANVASMAX = 1500
local TRACKS = {
    { key = "boss",   min = 24, want = 68, color = "sem.lane.boss" },
    { key = "casts",  min = 22, want = 38, color = "sem.lane.casts" },
    { key = "auras",  rows = "auras",  color = "sem.lane.auras" },
    { key = "healed", rows = "healed", color = "sem.lane.healed" },
    { key = "taken",  rows = "taken",  color = "sem.lane.taken" },
    { key = "hp",     min = 34, want = 80, color = "sem.lane.hp" },
    { key = "threat", min = 24, want = 48, color = "sem.lane.threat" },
}
for i = 1, #TRACKS do
    TRACKS[i].min0, TRACKS[i].want0 = TRACKS[i].min, TRACKS[i].want
end
local TL = {}
ns.Timeline = TL
local Rows, Tracks, Cursor = ns.TimelineRows, ns.TimelineTracks, ns.TimelineCursor
local Kit = ns.Kit
local function Refit()
    local m = Rows.Measure()
    K.RULER, K.FXROW, K.FXBAR, K.THEAD = m.ruler, m.row, m.bar, m.head
    K.GUTTERMIN, K.GUTTERMAX = floor(120 * m.k + 0.5), floor(240 * m.k + 0.5)
    K.MARKW = floor(52 * m.k + 0.5)
    SIDE = floor((ns.FightList and ns.FightList.WIDTH or 240) * m.wk + 0.5)
    K.EFFW = floor(272 * m.wk + 0.5)
    for i = 1, #TRACKS do
        local t = TRACKS[i]
        if t.min0 then t.min, t.want = t.min0 + m.g, t.want0 + m.g end
    end
end
local frame, canvas, ruler, overlay, statusText, titleText, bareNote, noneNote
local toolBar
local fxOpen = false
local onTimeline = false
local viewHead
local SyncView, ApplyMode
local RowsOf, RowPlan
local detailAnchor
local lastBounds
local auraBar
local gutter, nameW = K.GUTTERMIN, K.GUTTERMIN - 6
local blockPool, barPool = {}, {}
local usedBlocks, usedBars = 0, 0
local fight, player, data
local lead, tail = 0, 0
local SelectPlayer
local parked = false
local function SetTitle(text)
    titleText:SetText(text)
    if ns.FightList and ns.FightList.FitTitle then ns.FightList.FitTitle() end
end
local viewFrom, viewTo = 0, 1
local dragging, dragX, dragFrom, dragY, dragScroll
local auraRows = {}
local hitRows, healRows = {}, {}
local trackScroll, trackTotal = 0, 0
local panelMissing = false
local catHeads = {}
local foldTracks, foldCats
local dropMode = false
local function Folds()
    if not foldTracks then
        local ui = ns.GetDB().settings.ui
        if type(ui.trackFold) ~= "table" then ui.trackFold = {} end
        if type(ui.fxFold) ~= "table" then ui.fxFold = {} end
        foldTracks, foldCats = ui.trackFold, ui.fxFold
    end
    return foldTracks, foldCats
end
local function TrackFolded(key)
    local tracks = Folds()
    return tracks[key] == true
end
local BlockOn = {}
function BlockOn.Enter(self)
    if not self.tip then return end
    local top, bottom = canvas:GetParent():GetTop(), self:GetBottom()
    if top and bottom and bottom > top then return end
    local icon = self.spellId and ns.Effects.IconById(self.spellId)
    local lines = { { self.tip, "tip.body" } }
    if self.tip2 then lines[#lines + 1] = { self.tip2, "tip.title", true } end
    if self.glue then lines[#lines + 1] = { self.glue, "tip.title", true } end
    if self.tip3 then lines[#lines + 1] = { self.tip3 } end
    if self.tip4 then lines[#lines + 1] = { self.tip4 } end
    if self.tip5 then lines[#lines + 1] = { self.tip5, "tip.dim", true } end
    if self.cast and ns.TimelineCast then ns.TimelineCast.Tip(lines, self.cast, player) end
    if self.act then lines[#lines + 1] = { kind = "foot", key = "lmb", left = self.act } end
    if self.jumpTo and fight and fight.players[self.jumpTo] then
        lines[#lines + 1] = { kind = "foot", key = "lmb", left = format(ns.T("tl.jump"), self.jumpTo) }
    end
    lines[#lines + 1] = ns.ReplayLink.Line(fight, self.at, player)
    ns.Tip.Show(self, lines, icon)
end
function BlockOn.Leave()
    ns.Tip.Hide()
end
function BlockOn.Down()
    if ns.FxDrag then ns.FxDrag.Clear() end
end
function BlockOn.DragStart(self)
    if not self.dragId or not ns.FxDrag then return end
    ns.Tip.Hide()
    ns.FxDrag.Start(self.dragId, self.dragName, self.dragIcon)
end
function BlockOn.DragStop()
    if ns.FxDrag then ns.FxDrag.Stop() end
end
function BlockOn.Up(self)
    if ns.FxDrag and ns.FxDrag.Busy() or ns.ReplayLink.Shift(fight, self.at, player) then return end
    if self.onClick then
        ns.Tip.Hide()
        self.onClick(self)
        return
    end
    if self.jumpTo and fight and fight.players[self.jumpTo] then
        ns.Tip.Hide()
        if ns.TimelineLinks then ns.TimelineLinks.Focus(self.jumpTo, self.at, true) else SelectPlayer(self.jumpTo) end
    end
end
local function GetBlock()
    usedBlocks = usedBlocks + 1
    local b = blockPool[usedBlocks]
    if not b then
        b = CreateFrame("Frame", nil, canvas)
        b.tex = b:CreateTexture(nil, "ARTWORK")
        b.tex:SetAllPoints()
        b.icon = b:CreateTexture(nil, "OVERLAY")
        b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icon:SetPoint("LEFT", 0, 0)
        b.icon:Hide()
        b.reset = true
        b.label = Kit.Str(b, "GameFontHighlightSmall")
        b.label:SetPoint("LEFT", 3, 0)
        b.label:SetJustifyH("LEFT")
        b:EnableMouse(true)
        b:SetScript("OnEnter", BlockOn.Enter)
        b:SetScript("OnLeave", BlockOn.Leave)
        b:SetScript("OnMouseDown", BlockOn.Down)
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnDragStart", BlockOn.DragStart)
        b:SetScript("OnDragStop", BlockOn.DragStop)
        b:SetScript("OnMouseUp", BlockOn.Up)
        blockPool[usedBlocks] = b
    end
    b.onClick = nil
    b.foldKey = nil
    b.cat = nil
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.tip3, b.at = nil, nil
    b.tip4 = nil
    b.tip5 = nil
    b.glue, b.n = nil, nil
    b.act = nil
    b.cast = nil
    b.wide = nil
    if b.castLabel then
        b.label:SetPoint("LEFT", 3, 0)
        b.castLabel = nil
    end
    ns.Kit.Tone(b.label, "text.bright")
    b.icon:SetDesaturated(false)
    b.dragId = nil
    b.dragName = nil
    b.dragIcon = nil
    b:Show()
    return b
end
local function GetBar()
    usedBars = usedBars + 1
    local t = barPool[usedBars]
    if not t then
        t = canvas:CreateTexture(nil, "ARTWORK")
        barPool[usedBars] = t
    end
    t:Show()
    return t
end
local function Culprit(it)
    if ns.TimelineLinks then return ns.TimelineLinks.Culprit(it, player) end
    return it.src ~= player and it.src or nil
end
local function ReleaseAll()
    for i = 1, usedBlocks do blockPool[i]:Hide() end
    for i = 1, usedBars do barPool[i]:Hide() end
    usedBlocks, usedBars = 0, 0
    catHeads = {}
    if ns.TimelineBrief then ns.TimelineBrief.Hide() end
end
local function PlotWidth()
    return canvas:GetWidth() - gutter
end
local function XOf(t)
    return gutter + (t - viewFrom) / (viewTo - viewFrom) * PlotWidth()
end
local function Band(y, h)
    return y >= 0 and (y + h) <= canvas:GetHeight() + 1
end
local function Clock(sec)
    return ns.Clock(sec, true)
end
local FitText = ns.FitText or function(fs, text) fs:SetText(text) end
function RowsOf(kind)
    if kind == "auras" then return auraRows end
    if kind == "healed" then return healRows end
    return hitRows
end
local function GroupRowH(set, key)
    local h = set["grp:" .. key]
    return type(h) == "number" and max(K.FXROW, h) or K.FXROW
end
local heads = {}
function RowPlan(rows, key)
    local ui = ns.GetDB().settings.ui
    local set = type(ui.trackH) == "table" and ui.trackH or {}
    local off, hs, groups = rows.off or {}, rows.hs or {}, rows.groups or {}
    local y, grp, ng = 0, nil, 0
    for k in pairs(heads) do heads[k] = nil end
    for slot = 1, #rows do
        local row = rows[slot]
        local depth = row.depth or 0
        off[slot] = y
        if row.head then
            hs[slot] = K.FXROW
            grp = nil
            for k in pairs(heads) do if k >= depth then heads[k] = nil end end
            heads[depth] = row.cat or key
        else
            local gkey = key
            for k = depth - 1, 0, -1 do
                if heads[k] then
                    gkey = heads[k]
                    break
                end
            end
            if not grp or grp.key ~= gkey then
                ng = ng + 1
                grp = groups[ng] or {}
                groups[ng] = grp
                grp.key, grp.n, grp.h, grp.top, grp.bottom = gkey, 0, GroupRowH(set, gkey), y, nil
            end
            grp.n = grp.n + 1
            hs[slot] = grp.h
        end
        y = y + hs[slot]
        if grp and not row.head then grp.bottom = y end
    end
    for k = #rows + 1, #off do off[k], hs[k] = nil, nil end
    for k = ng + 1, #groups do groups[k] = nil end
    rows.off, rows.hs, rows.groups, rows.total = off, hs, groups, y
end
local function GlowBand(y)
    if not lastBounds then return false end
    local by, bh = nil, nil
    for i = 1, #lastBounds do
        local bd = lastBounds[i]
        if y >= bd.y and y < bd.y + bd.h then
            local rowsTop = TRACKS[i].rows and (bd.y + K.FXPAD) or bd.y
            by, bh = bd.y, bd.h
            local rows = TRACKS[i].rows and RowsOf(TRACKS[i].rows)
            if rows and rows.off and not TrackFolded(TRACKS[i].key) and y >= rowsTop then
                for slot = 1, #rows do
                    local top = rowsTop + rows.off[slot]
                    if y < top + rows.hs[slot] then
                        by, bh = top, rows.hs[slot] - 1
                        break
                    end
                end
            end
            break
        end
    end
    if by and Band(by, bh) then return by, bh end
    return nil
end
local function TrackWant(track)
    local ui = ns.GetDB().settings.ui
    local set = type(ui.trackH) == "table" and ui.trackH[track.key]
    if type(set) == "number" then return max(track.min, set), true end
    return track.want or track.min, false
end
local function TrackBounds()
    local view = max(1, canvas:GetHeight() - K.TOPPAD)
    local want, used = {}, 0
    local shared = {}
    for i = 1, #TRACKS do
        local track = TRACKS[i]
        if TrackFolded(track.key) then
            want[i] = K.THEAD
            used = used + K.THEAD
        elseif track.rows then
            local rows = RowsOf(track.rows)
            RowPlan(rows, track.key)
            want[i] = K.THEAD + ((#rows > 0) and (rows.total + K.FXPAD * 2) or K.FXROW)
            used = used + want[i]
        else
            want[i] = K.THEAD + track.min
            used = used + K.THEAD
            shared[#shared + 1] = i
        end
    end
    local left = view - used
    for j = 1, #shared do
        local i = shared[j]
        local hh, set = TrackWant(TRACKS[i])
        if not set and hh > left then hh = max(TRACKS[i].min, left) end
        want[i] = K.THEAD + hh
        left = left - hh
    end
    local total = 0
    for i = 1, #TRACKS do
        total = total + want[i]
    end
    trackScroll = max(0, min(trackScroll, max(0, total - view)))
    total = total + K.TOPPAD
    local out = {}
    local y = K.TOPPAD - trackScroll
    for i = 1, #TRACKS do
        local hd = min(K.THEAD, want[i])
        out[i] = { hy = y, full = want[i], y = y + hd, h = want[i] - hd }
        y = y + want[i]
    end
    return out, total
end
local function DrawGrid(bounds)
    for i = 1, #TRACKS do
        if not Band(bounds[i].hy, bounds[i].full) then
        elseif i % 2 == 0 then
            local bg = GetBar()
            ns.Kit.Shade(bg, "surface.zebra")
            bg:ClearAllPoints()
            bg:SetPoint("TOPLEFT", canvas, "TOPLEFT", gutter, -bounds[i].hy)
            bg:SetWidth(PlotWidth())
            bg:SetHeight(bounds[i].full)
        end
        if bounds[i].hy >= 0 and bounds[i].hy <= canvas:GetHeight() then
            local sep = GetBar()
            ns.Kit.Shade(sep, "surface.grid")
            sep:ClearAllPoints()
            sep:SetPoint("TOPLEFT", canvas, "TOPLEFT", 0, -bounds[i].hy)
            sep:SetWidth(canvas:GetWidth())
            sep:SetHeight(1)
        end
    end
    local edge = GetBar()
    ns.Kit.Shade(edge, "surface.edge")
    edge:ClearAllPoints()
    edge:SetPoint("TOPLEFT", canvas, "TOPLEFT", gutter - 1, 0)
    edge:SetWidth(1)
    edge:SetHeight(canvas:GetHeight())
end
local rulerPool = {}
local function DrawRuler()
    for i = 1, #rulerPool do rulerPool[i]:Hide() end
    local used = 0
    local span = viewTo - viewFrom
    local steps = { 1, 2, 5, 10, 15, 30, 60, 120, 300, 600 }
    local slots = max(4, floor(PlotWidth() / (K.MARKW + K.MARKGAP)))
    local step = steps[#steps]
    for i = 1, #steps do
        if span / steps[i] <= slots then step = steps[i] break end
    end
    local t = floor((viewFrom - fight.from) / step) * step + fight.from
    while t <= viewTo do
        if t >= viewFrom then
            local x = XOf(t)
            local line = GetBar()
            ns.Kit.Shade(line, "surface.line")
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", canvas, "TOPLEFT", x, 0)
            line:SetWidth(1)
            line:SetHeight(canvas:GetHeight())
            used = used + 1
            local mark = rulerPool[used]
            if not mark then
                mark = Kit.Str(ruler, "GameFontHighlightSmall")
                ns.Kit.Text(mark, "text.bright")
                mark:SetJustifyH("LEFT")
                rulerPool[used] = mark
            end
            mark:ClearAllPoints()
            mark:SetText(Clock(t - fight.from))
            if x + 5 + mark:GetStringWidth() > ruler:GetWidth() then
                mark:SetPoint("BOTTOMRIGHT", ruler, "BOTTOMLEFT", x - 3, 3)
            else
                mark:SetPoint("BOTTOMLEFT", ruler, "BOTTOMLEFT", x + 5, 3)
            end
            mark:Show()
        end
        t = t + step
    end
end
local function BuildAuraRows()
    local _, cats = Folds()
    auraRows = Rows.Aura(data, cats, dropMode, Rows.Glued())
end
local function BuildAmountRows()
    local _, cats = Folds()
    hitRows, healRows = Rows.Amount(data, cats, dropMode, Rows.Glued())
end
local function DrawPoints(items, bound, color, own)
    if not items then return end
    if own and ns.TimelineGcd
        and ns.TimelineGcd.Draw(data, bound, color, GetBlock, GetBar, XOf, viewFrom, viewTo) then return end
    local TC = own and ns.TimelineCast or nil
    local lastX, shown = -100, 0
    local top = bound.y + 3
    local hh = bound.h - 6
    local iconSize = min(hh, max(K.ICONMIN, min(K.ICONMAX, floor(hh * K.ICONSHARE))))
    for i = 1, #items do
        local it = items[i]
        if it.t >= viewFrom and it.t <= viewTo then
            local x = XOf(it.t)
            if x - lastX >= K.GLUEPX and shown < 150 and usedBlocks < K.CANVASMAX then
                shown = shown + 1
                local roomy = (x - lastX) >= iconSize + 2
                local icon = roomy and it.id and ns.Effects.IconById(it.id) or nil
                local b = GetBlock()
                if icon then
                    b:SetWidth(iconSize)
                    b:SetHeight(iconSize)
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", canvas, "TOPLEFT", x, -(top + (hh - iconSize) / 2))
                    ns.Kit.Shade(b.tex, "surface.clear")
                    b.icon:SetWidth(iconSize)
                    b.icon:SetHeight(iconSize)
                    b.icon:Show()
                    b.icon:SetTexture(icon)
                    lastX = x + iconSize
                else
                    b:SetWidth(3)
                    b:SetHeight(hh)
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", canvas, "TOPLEFT", x, -top)
                    ns.Kit.Shade(b.tex, color, 0.95)
                    b.icon:Hide()
                    lastX = x
                end
                b.label:SetText("")
                b.tip, b.at = it.label, it.t
                b.jumpTo = nil
                b.spellId = tonumber(it.id)
                if TC then
                    b.cast = it
                    local nx = items[i + 1] and min(XOf(items[i + 1].t), canvas:GetWidth()) or canvas:GetWidth()
                    lastX = lastX + TC.Label(b, it, max(3, lastX - x), nx - x - iconSize - 2)
                end
                b.tip2 = format("%s%s", Clock(it.t - fight.from),
                    it.amount and it.amount > 0
                        and format("  |  %s: %d", it.src or "", it.amount) or "")
                b.tip3 = TC and ns.TimelineGcd and ns.TimelineGcd.CutWhy(it) or nil
            end
        end
    end
    local cuts = TC and ns.TimelineGcd and data and data.cuts
    for i = 1, cuts and #cuts or 0 do
        local it = cuts[i]
        if it.t >= viewFrom and it.t <= viewTo then
            local b = GetBlock()
            b:SetWidth(2)
            b:SetHeight(hh)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", canvas, "TOPLEFT", XOf(it.t), -top)
            ns.Kit.Shade(b.tex, "sem.castCut", 0.95)
            b.icon:Hide()
            b.label:SetText("")
            b.tip, b.at, b.jumpTo, b.cast = it.label, it.t, nil, nil
            b.spellId = tonumber(it.id)
            b.tip2 = Clock(it.t - fight.from)
            b.tip3 = ns.TimelineGcd.CutWhy(it)
        end
    end
end
local function FoldCat(head)
    if not head.cat then return end
    local _, cats = Folds()
    cats[head.cat] = not cats[head.cat] or nil
    ns.Timeline.Redraw()
end
local function DrawHead(row, y, indent)
    local head = GetBlock()
    head:SetWidth(max(nameW, canvas:GetWidth() - indent - 2))
    head:SetHeight(K.FXBAR)
    head:ClearAllPoints()
    head:SetPoint("TOPLEFT", canvas, "TOPLEFT", indent, -(y + K.FXPAD))
    if row.sub then
        ns.Kit.Shade(head.tex, "surface.head")
        ns.Kit.Tone(head.label, "surface.headText")
    else
        ns.Kit.Shade(head.tex, "surface.headOn")
        ns.Kit.Tone(head.label, "surface.headOnText")
    end
    head.icon:Hide()
    head.label:SetPoint("LEFT", 4, 0)
    head.label:SetWidth(max(nameW, canvas:GetWidth() - indent - 10))
    head.label:SetText(row.folded
        and format(ns.T("tl.fx.folded"), Tracks.FoldMark(row.label, true), row.count)
        or Tracks.FoldMark(row.label, false))
    head.tip = row.label
    head.jumpTo = nil
    head.spellId = nil
    head.cat = row.cat
    head.onClick = FoldCat
    return head
end
local function GlueAura(b, a)
    local to = a.to or a.t
    b.n = (b.n or 1) + 1
    local x1 = XOf(min(to, viewTo))
    if x1 > b.x1 then
        b.x1 = x1
        b:SetWidth(max(3, x1 - b.x0))
    end
    if to > b.t1 then b.t1 = to end
    if Culprit(a) ~= b.jumpTo then b.jumpTo = nil end
    b.tip2 = format(ns.T("tl.span.fmt"), Clock(b.at - fight.from), Clock(b.t1 - fight.from), ns.Fixed(b.t1 - b.at), "")
    b.glue = format(ns.T("tl.glue.fx"), b.n)
end
local function AmountShape(b, it, x, y, bar, peak, color, off)
    b:ClearAllPoints()
    if it.miss then
        b:SetHeight(K.MISSH)
        b:SetPoint("TOPLEFT", canvas, "TOPLEFT", x, -(y + K.FXPAD))
        ns.Kit.Shade(b.tex, "sem.lane.takenMiss", off and 0.30 or 0.95)
    else
        local hh = max(2, (it.amount / peak) ^ 0.5 * bar)
        b:SetHeight(hh)
        b:SetPoint("TOPLEFT", canvas, "TOPLEFT", x, -(y + K.FXPAD + bar - hh))
        ns.Kit.Shade(b.tex, color, off and 0.30 or 0.95)
    end
end
local function GlueAmount(b, it, y, bar, peak, color, off)
    b.n = b.n + 1
    if not it.miss then
        b.sum = b.sum + it.amount
        if it.amount > b.big then
            b.big = it.amount
            AmountShape(b, it, b.x0, y, bar, peak, color, off)
        end
    end
    if Culprit(it) ~= b.jumpTo then b.jumpTo = nil end
    b.glue = format(ns.T("tl.glue.amt"), b.n, ns.Num(b.sum))
end
local function DrawAuras(bound)
    if TrackFolded("auras") then return end
    local top = bound.y + K.FXPAD
    local cnt = 0
    for slot = 1, #auraRows do
        local row = auraRows[slot]
        if not row then break end
        local y = top + auraRows.off[slot]
        local rowH = auraRows.hs[slot]
        local bar = rowH - K.FXPAD * 2
        local indent = K.NAMEX + (row.depth or 0) * K.INDENT
        if not Band(y, rowH) then
        elseif row.info then
            local head = DrawHead(row, y, indent)
            head.label:SetText(row.label)
            head.tip, head.act = row.label, ns.T("tl.fx.allTip")
            head.cat = nil
            head.onClick = TL.ToggleShowAll
        elseif row.head then
            local head = DrawHead(row, y, indent)
            head.tip2 = row.sub and ns.T("tl.fx.hide") or ns.T("tl.fx.fold")
            head.jumpTo = nil
            head.spellId = nil
            head.cat = row.cat
            head.onClick = FoldCat
            catHeads[#catHeads + 1] = { frame = head, tex = head.tex,
                                        cat = row.cat, sub = row.sub }
        else
        local wide = max(24, nameW - indent + K.NAMEX)
        local gut = GetBlock()
        gut:SetWidth(wide)
        gut:SetHeight(bar)
        gut:ClearAllPoints()
        gut:SetPoint("TOPLEFT", canvas, "TOPLEFT", indent, -(y + K.FXPAD))
        ns.Kit.Shade(gut.tex, "surface.alt")
        gut.tip = row.label
        gut.jumpTo = nil
        gut.spellId = tonumber(row.id)
        gut.tip2 = format(ns.T("tl.fx.count"), #row.items)
        gut.tip3 = ns.T("tl.fx.move")
        if row.parts then
            local list = {}
            for pid, n in pairs(row.parts) do
                list[#list + 1] = format("%s (%d) — %d", ns.Effects.Name(pid), pid, n)
            end
            tsort(list)
            gut.tip3 = format(ns.T("tl.fx.parts"), table.concat(list, ", "))
        end
        catHeads[#catHeads + 1] = { frame = gut, tex = gut.tex,
                                    cat = "row:" .. row.id, row = true }
        local icon = ns.Effects.IconById(row.id)
        if icon then
            gut.icon:SetWidth(K.FXBAR)
            gut.icon:SetHeight(K.FXBAR)
            gut.icon:SetTexture(icon)
            gut.icon:Show()
            gut.label:SetPoint("LEFT", K.FXBAR + 2, 0)
        else
            gut.icon:Hide()
            gut.label:SetPoint("LEFT", 3, 0)
        end
        gut.dragId = row.id
        gut.dragName = row.label
        gut.dragIcon = icon
        local shown = ns.Effects.Tracked(row.id)
        if shown then
            ns.Kit.Tone(gut.label, "surface.label")
        else
            ns.Kit.Tone(gut.label, "surface.labelOff")
            gut.icon:SetDesaturated(true)
        end
        FitText(gut.label, row.label, wide - 6 - (icon and K.FXBAR or 0))
        local alpha = shown and 0.92 or 0.30
        local last = nil
        for i = 1, #row.items do
            local a = row.items[i]
            local to = a.to or a.t
            if to >= viewFrom and a.t <= viewTo then
                local x0 = XOf(max(a.t, viewFrom))
                local x1 = XOf(min(to, viewTo))
                if last and x0 - last.x0 < K.GLUEPX then
                    GlueAura(last, a)
                elseif cnt >= K.LANEMAX or usedBlocks >= K.CANVASMAX then
                    break
                else
                    cnt = cnt + 1
                    local b = GetBlock()
                    b.x0, b.x1, b.t1 = x0, x1, to
                    last = b
                    b:SetWidth(max(3, x1 - x0))
                    b:SetHeight(bar)
                    b:ClearAllPoints()
                    b:SetPoint("TOPLEFT", canvas, "TOPLEFT", x0, -(y + K.FXPAD))
                    if a.kind == "debuff" then
                        ns.Kit.Shade(b.tex, "sem.dmg", alpha)
                    else
                        ns.Kit.Shade(b.tex, "sem.heal", alpha)
                    end
                    b.icon:Hide()
                    b.label:SetText("")
                    b.tip, b.at = a.label, a.t
                    b.spellId = tonumber(a.id)
                    b.jumpTo = Culprit(a)
                    b.tip2 = format(ns.T("tl.span.fmt"), Clock(a.t - fight.from),
                        Clock(to - fight.from), ns.Fixed(to - a.t),
                        a.src and ("  |  " .. a.src) or "")
                end
            end
        end
        end
    end
end
local function DrawAmountRows(rows, bound, color, heal)
    if #rows == 0 then return end
    local cnt = 0
    for slot = 1, #rows do
        local row = rows[slot]
        local y = bound.y + K.FXPAD + rows.off[slot]
        local rowH = rows.hs[slot]
        local bar = rowH - K.FXPAD * 2
        local indent = K.NAMEX + (row.depth or 0) * K.INDENT
        if row.head then
            if Band(y, rowH) then
                local head = DrawHead(row, y, indent)
                head.tip2 = row.sub and ns.T("tl.fx.hide") or ns.T("tl.fx.fold")
                catHeads[#catHeads + 1] = { frame = head, tex = head.tex,
                                            cat = row.cat, sub = row.sub }
            end
        elseif Band(y, rowH) then
        local gut = GetBlock()
        gut:SetWidth(max(24, nameW - indent + K.NAMEX))
        gut:SetHeight(bar)
        gut:ClearAllPoints()
        gut:SetPoint("TOPLEFT", canvas, "TOPLEFT", indent, -(y + K.FXPAD))
        ns.Kit.Shade(gut.tex, "surface.alt")
        gut.tip = row.label
        gut.spellId = tonumber(row.id)
        gut.jumpTo = nil
        gut.tip2 = Rows.Total(row, heal)
        gut.tip3 = ns.T("tl.row.bind")
        if row.id then
            catHeads[#catHeads + 1] = { frame = gut, tex = gut.tex,
                                        cat = "row:" .. row.id, row = true }
            gut.dragId = row.id
            gut.dragName = row.label
        end
        if row.off then
            ns.Kit.Tone(gut.label, "surface.labelOff")
        end
        local icon = row.swing and (ns.Effects.IconById(K.SWING_SPELL) or K.SWING_ICON)
            or ns.Effects.IconById(row.id)
        if icon then
            gut.icon:SetWidth(K.FXBAR)
            gut.icon:SetHeight(K.FXBAR)
            gut.icon:SetTexture(icon)
            gut.icon:SetDesaturated(row.off)
            gut.icon:Show()
            gut.dragIcon = icon
            gut.label:SetPoint("LEFT", K.FXBAR + 2, 0)
        else
            gut.icon:Hide()
            gut.label:SetPoint("LEFT", 3, 0)
        end
        FitText(gut.label, row.label,
            max(24, nameW - indent + K.NAMEX) - 6 - (icon and K.FXBAR or 0))
        if row.spans then
            local band, bx0, bx1 = nil, -100, 0
            for i = 1, #row.spans do
                local a = row.spans[i]
                local to = a.to or a.t
                if to >= viewFrom and a.t <= viewTo then
                    local x0 = XOf(max(a.t, viewFrom))
                    local x1 = XOf(min(to, viewTo))
                    if band and x0 - bx0 < K.GLUEPX then
                        if x1 > bx1 then
                            bx1 = x1
                            band:SetWidth(max(2, bx1 - bx0))
                        end
                    else
                        band, bx0, bx1 = GetBar(), x0, x1
                        ns.Kit.Shade(band, color, 0.22)
                        band:ClearAllPoints()
                        band:SetPoint("TOPLEFT", canvas, "TOPLEFT", x0, -(y + K.FXPAD))
                        band:SetWidth(max(2, x1 - x0))
                        band:SetHeight(bar)
                    end
                end
            end
        end
        local peak = 1
        for i = 1, #row.items do
            if row.items[i].amount > peak then peak = row.items[i].amount end
        end
        local lastX, last = -100, nil
        for i = 1, #row.items do
            local it = row.items[i]
            if it.t >= viewFrom and it.t <= viewTo then
                local x = XOf(it.t)
                if x - lastX < K.GLUEPX then
                    if last then GlueAmount(last, it, y, bar, peak, color, row.off) end
                elseif cnt >= K.LANEMAX or usedBlocks >= K.CANVASMAX then
                    break
                else
                    cnt = cnt + 1
                    local b = GetBlock()
                    b:SetWidth(3)
                    AmountShape(b, it, x, y, bar, peak, color, row.off)
                    b.x0, b.n = x, 1
                    b.sum, b.big = it.miss and 0 or it.amount, it.miss and -1 or it.amount
                    last = b
                    b.icon:Hide()
                    b.label:SetText("")
                    b.tip, b.at = it.label, it.t
                    b.spellId = it.swing and K.SWING_SPELL or tonumber(it.id)
                    b.jumpTo = Culprit(it)
                    local extra = ""
                    if (it.over or 0) > 0 then
                        extra = format(heal and ns.T("tl.tip.overheal") or ns.T("tl.tip.overkill"),
                            it.over)
                    end
                    if (it.absorbed or 0) > 0 and not it.miss then
                        extra = extra .. format(ns.T("tl.tip.absorbed"), it.absorbed)
                    end
                    b.tip2 = format(heal and ns.T("tl.tip.gotheal") or ns.T("tl.tip.gothit"),
                        it.src or "?", player or "?", it.miss and Rows.MissText(it) or ns.Num(it.amount), extra)
                    if it.mc then
                        b.tip3 = format(ns.T("tl.tip.mc"), it.src or "?")
                    end
                    if it.victim then
                        b.tip3 = format(ns.T("tl.tip.chaser"), it.victim, ns.Fixed(it.chaseFor or 0))
                        b.tip4 = format(ns.T("tl.tip.splash"), it.chaseN or 0,
                            ns.Plural(it.chaseN or 0, ns.T("tl.w.splash")), ns.Num(it.chaseSum or 0))
                    end
                    b.tip5 = format(ns.T("tl.tip.when"), Clock(it.t - fight.from), Rows.Total(row, heal))
                    lastX = x
                end
            end
        end
        end
    end
end
local function HpBar(x0, x1, pct, top, hh)
    local t = GetBar()
    if pct <= 0 then
        ns.Kit.Shade(t, "sem.death")
        t:SetHeight(K.ZEROBAR)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", canvas, "TOPLEFT", x0, -(top + hh - K.ZEROBAR))
    else
        local barH = max(1, pct * hh)
        if pct < 0.35 then
            ns.Kit.Shade(t, "sem.hpLow")
        else
            ns.Kit.Shade(t, "sem.hpOk")
        end
        t:SetHeight(barH)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", canvas, "TOPLEFT", x0, -(top + hh - barH))
    end
    t:SetWidth(max(1, x1 - x0))
end
local function DrawHp(bound)
    local hp = data.hp
    if not hp or #hp == 0 then return end
    local top = bound.y + 4
    local hh = bound.h - 8
    local rx0, rx1, rp, col = nil, nil, nil, nil
    for i = 1, #hp do
        local s = hp[i]
        local nextT = hp[i + 1] and hp[i + 1].t or viewTo
        if nextT >= viewFrom and s.t <= viewTo then
            local x0 = XOf(max(s.t, viewFrom))
            local x1 = XOf(min(nextT, viewTo))
            if rx0 and floor(x0) == col then
                if s.pct < rp then rp = s.pct end
                if x1 > col + 1 then
                    HpBar(rx0, col + 1, rp, top, hh)
                    rx0, rx1, rp, col = col + 1, x1, s.pct, col + 1
                elseif x1 > rx1 then
                    rx1 = x1
                end
            else
                if rx0 then HpBar(rx0, rx1, rp, top, hh) end
                rx0, rx1, rp, col = x0, x1, s.pct, floor(x0)
            end
        end
    end
    if rx0 then HpBar(rx0, rx1, rp, top, hh) end
end
local deathPool = {}
local skullPool = {}
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local markPool = {}
local headPool = {}
local hitPool = {}
local taken = {}
local LABELGAP = 6
local HITW = 10
local function MarkTip(self)
    Kit.TipShow(self)
end
local function Free(left, right)
    if left < 0 or right > ruler:GetWidth() then return false end
    for i = 1, #taken, 2 do
        if left < taken[i + 1] + LABELGAP and right + LABELGAP > taken[i] then return false end
    end
    taken[#taken + 1], taken[#taken + 2] = left, right
    return true
end
local function MarkHit(n, m)
    local h = hitPool[n]
    if not h then
        h = CreateFrame("Frame", nil, ruler)
        h:SetWidth(HITW)
        h:EnableMouse(true)
        h:SetScript("OnEnter", MarkTip)
        h:SetScript("OnLeave", Kit.TipHide)
        hitPool[n] = h
    end
    h:SetHeight(K.RULER)
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", ruler, "TOPLEFT", XOf(m.t) - HITW / 2, 0)
    h.tipTitle, h.tip = m.label, Clock(m.t - fight.from)
    h:Show()
    return h
end
local function PullLabel(pull)
    if not pull or not pull.src then return ns.T("tl.pull") end
    return ns.PullWho.Text(pull)
end
local function DrawPhases()
    for i = 1, #markPool do markPool[i]:Hide() end
    if not fight then return end
    for i = 1, #headPool do headPool[i]:Hide() end
    for i = 1, #hitPool do hitPool[i]:Hide() end
    for i = #taken, 1, -1 do taken[i] = nil end
    local sum = ns.Summary and ns.Summary.Peek(fight)
    local pull = (sum and sum.pull) or (data and data.pull)
    local marks = { { t = fight.from, label = PullLabel(pull), head = true },
                    { t = fight.to, label = ns.T("tl.end"), head = true, right = true } }
    local phase = data and data.phases and ns.Phases.Marks(fight, data.phases)
    for i = 1, phase and #phase or 0 do marks[#marks + 1] = phase[i] end
    local own = data and data.marks
    for i = 1, own and #own or 0 do
        marks[#marks + 1] = { t = own[i].t, label = own[i].label }
    end
    local used, labels = 0, 0
    for pass = 1, 2 do
        for j = 1, #marks do
            local m = marks[pass == 1 and (#marks + 1 - j) or j]
            if (pass == 1) == (m.head == true) and m.t >= viewFrom and m.t <= viewTo and m.label then
                used = used + 1
                local b = markPool[used]
                if not b then
                    b = CreateFrame("Frame", nil, overlay)
                    b.line = b:CreateTexture(nil, "OVERLAY")
                    b.line:SetPoint("TOPLEFT", 0, 0)
                    b.line:SetWidth(1)
                    markPool[used] = b
                end
                b:SetWidth(1)
                b:SetHeight(canvas:GetHeight())
                b:ClearAllPoints()
                b:SetPoint("TOPLEFT", overlay, "TOPLEFT", XOf(m.t), 0)
                ns.Kit.Shade(b.line, m.dim and "sem.phaseDim" or "sem.phase")
                b.line:SetHeight(canvas:GetHeight())
                b:Show()
                MarkHit(used, m)
                labels = labels + 1
                local h = headPool[labels]
                if not h then
                    h = Kit.Str(ruler, "GameFontHighlightSmall")
                    h:SetJustifyH("LEFT")
                    h:SetWordWrap(false)
                    headPool[labels] = h
                end
                h:SetWidth(0)
                h:SetText(m.label)
                local x, w = XOf(m.t), h:GetStringWidth()
                local left = m.right and (x - 3 - w) or (x + 3)
                if m.head and not m.right then
                    local room = ruler:GetWidth() - left
                    for k = 1, #taken, 2 do
                        if taken[k] > left then room = min(room, taken[k] - LABELGAP - left) end
                    end
                    if w > room and room >= K.MARKW then
                        w = room
                        h:SetWidth(w)
                    end
                end
                h:ClearAllPoints()
                if Free(left, left + w) then
                    h:SetPoint("TOPLEFT", ruler, "TOPLEFT", left, -1)
                    ns.Kit.Tone(h, m.head and "sem.phaseHead" or (m.dim and "sem.phaseDimText" or "sem.phaseText"))
                    h:Show()
                else
                    h:Hide()
                end
            end
        end
    end
end
local function DrawDeaths()
    for i = 1, #deathPool do deathPool[i]:Hide() end
    for i = 1, #skullPool do skullPool[i]:Hide() end
    if not data.deaths then return end
    local used = 0
    for i = 1, #data.deaths do
        local t = data.deaths[i]
        if t >= viewFrom and t <= viewTo then
            used = used + 1
            local x = XOf(t)
            local line = deathPool[used]
            if not line then
                line = overlay:CreateTexture(nil, "OVERLAY")
                deathPool[used] = line
            end
            ns.Kit.Shade(line, "sem.deathLine")
            line:ClearAllPoints()
            line:SetPoint("TOPLEFT", overlay, "TOPLEFT", x, 0)
            line:SetWidth(1)
            line:SetHeight(canvas:GetHeight())
            line:Show()
            local skull = skullPool[used]
            if not skull then
                skull = overlay:CreateTexture(nil, "OVERLAY")
                skull:SetTexture(SKULL)
                skull:SetWidth(K.SKULLSZ)
                skull:SetHeight(K.SKULLSZ)
                skullPool[used] = skull
            end
            skull:ClearAllPoints()
            skull:SetPoint("TOP", overlay, "TOPLEFT", x, -1)
            skull:Show()
        end
    end
end
local function SyncBar(total)
    if not auraBar then return end
    auraBar:SetHeight(canvas:GetHeight())
    auraBar:ClearAllPoints()
    auraBar:SetPoint("TOPLEFT", canvas:GetParent(), "TOPRIGHT", K.BARGAP, 0)
    auraBar:SetState(trackScroll, canvas:GetHeight(), total)
    if total > canvas:GetHeight() then auraBar:Show() else auraBar:Hide() end
end
local function Status()
    if not data then
        local bare = fight and ns.Store.Bare(fight)
        statusText:SetText(ns.T(bare and "rec.bare" or "tl.pickplayer"))
        if bare then bareNote:Show() else bareNote:Hide() end
        return false
    end
    bareNote:Hide()
    local span = max(1, fight.to - fight.from)
    statusText:SetText(format(ns.T("tl.window"),
        Clock(viewFrom - fight.from), Clock(viewTo - fight.from), ns.Fixed(viewTo - viewFrom),
        floor((data.dmgDone or 0) / span), floor((data.healDone or 0) / span)))
    return true
end
local spots = {}
local function HandleSpots(bounds)
    local n = 0
    for i = 1, #TRACKS do
        local track, bd = TRACKS[i], bounds[i]
        if TrackFolded(track.key) then
        elseif not track.rows then
            n = n + 1
            local s = spots[n] or {}
            spots[n] = s
            s.key, s.min, s.h0, s.per = track.key, track.min, bd.h, nil
            s.top, s.bottom = bd.y, bd.hy + bd.full
        else
            local groups = RowsOf(track.rows).groups or {}
            for j = 1, #groups do
                local g = groups[j]
                n = n + 1
                local s = spots[n] or {}
                spots[n] = s
                s.key, s.min, s.h0, s.per = "grp:" .. g.key, g.n * K.FXROW, g.n * g.h, g.n
                s.top, s.bottom = bd.y + K.FXPAD + g.top, bd.y + K.FXPAD + g.bottom
            end
        end
    end
    for i = n + 1, #spots do spots[i] = nil end
    return spots
end
local function DrawBrief()
    Tracks.HideHandles()
    lastBounds = nil
    local total, scroll = ns.TimelineBrief.Draw({
        canvas = canvas, overlay = overlay, GetBlock = GetBlock, GetBar = GetBar, XOf = XOf,
        DrawPoints = DrawPoints, FitText = FitText, Clock = Clock, redraw = TL.Redraw,
        fight = fight, player = player, data = data, from = viewFrom, to = viewTo,
        gutter = gutter, nameW = nameW, scroll = trackScroll,
    })
    trackScroll, trackTotal = scroll, total
    SyncBar(total)
    DrawRuler()
    if ns.TimelineLinks then ns.TimelineLinks.Paint() end
    DrawPhases()
    if not Status() then return end
    DrawDeaths()
end
local function NoneNote()
    local db = ns.GetDB()
    local none = not fight and #db.segments == 0 and not db.live
    if none then noneNote:Show() else noneNote:Hide() end
end
local function RedrawNow()
    Cursor.Reset()
    NoneNote()
    if not player and ns.SummaryView and ns.SummaryView.IsShown() then return end
    if ns.ThreatView and ns.ThreatView.IsShown() then return end
    if ns.RotationView and ns.RotationView.IsShown() then return end
    local p0 = ns.Prof.on and debugprofilestop()
    ReleaseAll()
    Tracks.HideHeads()
    if not fight then
        Tracks.HideHandles()
        return
    end
    if ns.TimelineBrief and ns.TimelineBrief.On() then
        DrawBrief()
        if p0 then ns.Prof.Add("tl.draw", debugprofilestop() - p0, usedBlocks + usedBars) end
        return
    end
    local bounds, total = TrackBounds()
    trackTotal = total
    lastBounds = bounds
    SyncBar(total)
    DrawGrid(bounds)
    Tracks.PlaceHandles(HandleSpots(bounds), gutter)
    DrawRuler()
    if ns.TimelineLinks then ns.TimelineLinks.Paint() end
    Tracks.PlaceHeads(bounds, gutter, catHeads)
    DrawAuras(bounds[3])
    if not Status() then return end
    if not TrackFolded("boss") then
        DrawPoints(data.boss, bounds[1], TRACKS[1].color)
    end
    if not TrackFolded("casts") then
        DrawPoints(data.casts, bounds[2], TRACKS[2].color, true)
    end
    if not TrackFolded("healed") then
        DrawAmountRows(healRows, bounds[4], TRACKS[4].color, true)
    end
    if not TrackFolded("taken") then
        DrawAmountRows(hitRows, bounds[5], TRACKS[5].color, false)
    end
    if not TrackFolded("hp") then
        DrawHp(bounds[6])
    end
    if ns.TimelineThreat then
        ns.TimelineThreat.Draw(bounds[7], TrackFolded("threat"), fight, player, GetBlock, GetBar, XOf, viewFrom, viewTo)
    end
    DrawPhases()
    DrawDeaths()
    if p0 then ns.Prof.Add("tl.draw", debugprofilestop() - p0, usedBlocks + usedBars) end
end
local Redraw = ns.Prof.Wrap("ui.tl", RedrawNow)
local function FoldTrack(key)
    local tracks = Folds()
    tracks[key] = not tracks[key] or nil
    Redraw()
end
local cur = { tracks = TRACKS, Folded = TrackFolded, XOf = XOf, Glow = GlowBand,
              Bounds = function() return lastBounds end }
local function CursorCtx()
    cur.canvas, cur.overlay = canvas, overlay
    cur.fight, cur.player, cur.data, cur.auraRows = fight, player, data, auraRows
    cur.from, cur.to, cur.scroll, cur.gutter = viewFrom, viewTo, trackScroll, gutter
    return cur
end
local function SetOnTimeline(on)
    local enter = on and not onTimeline
    onTimeline = on
    if enter and fxOpen then
        fxOpen = false
        if ns.EffectPanel then ns.EffectPanel.SetShown(false) end
        TL.Layout()
    end
    if ns.EffectPanel then ns.EffectPanel.SetTimeline(on) end
    if ns.MapView then ns.MapView.SetTimeline(on) end
end
function SelectPlayer(name, keep)
    parked = false
    if ns.ThreatView then ns.ThreatView.Hide() end
    if ns.SummaryView then ns.SummaryView.Hide() end
    if ns.MapView then ns.MapView.SetPlayer(fight, name) end
    player, data = name, nil
    hitRows, healRows = {}, {}
    if ns.EffectPanel then ns.EffectPanel.SetSource(fight, name, nil) end
    BuildAuraRows()
    SetTitle(format("%s — %s", ns.EncName(fight.boss), name))
    TL.RefreshLists()
    ApplyMode()
    if ns.Store.Bare(fight) then return end
    if TL.Mode() ~= "rot" then statusText:SetText(ns.T("tl.loading")) end
    local want = fight
    ns.Encounters.Timeline(fight, name, function(d)
        if not d or fight ~= want or player ~= name or parked then return end
        local p1 = ns.Prof.on and debugprofilestop()
        data = d
        if ns.RotationView and ns.RotationView.IsShown() then ns.RotationView.SetData(fight, name, d) end
        if ns.EffectPanel then ns.EffectPanel.SetSource(fight, name, d) end
        if not keep and ns.TimelineBrief and ns.TimelineBrief.On() then
            local f0, f1 = ns.TimelineBrief.Window(d, lead, tail)
            if f0 then viewFrom, viewTo = f0, f1 end
        end
        BuildAuraRows()
        BuildAmountRows()
        if p1 then ns.Prof.Add("tl.rows", debugprofilestop() - p1, #auraRows + #hitRows + #healRows) end
        Redraw()
    end)
end
local function SelectFight(f)
    fight = f
    lead = ns.Encounters.Lead(f)
    tail = ns.Encounters.Tail(f)
    viewFrom, viewTo = lead, tail
    player, data, parked = nil, nil, false
    hitRows, healRows = {}, {}
    if ns.TimelineGcd and ns.TimelineGcd.Release then ns.TimelineGcd.Release() end
    if ns.RotationView then ns.RotationView.Hide() end
    SetOnTimeline(false)
    SyncView()
    BuildAuraRows()
    SetTitle(ns.FightList and ns.FightList.Title(f) or ns.EncName(f.boss))
    if ns.MapView then ns.MapView.SetFight(f) end
    if ns.RaidSummaryView then ns.RaidSummaryView.Hide() end
    if ns.ThreatView then ns.ThreatView.Hide() end
    TL.RefreshLists()
    if ns.SummaryView then
        ReleaseAll()
        ruler:Hide()
        canvas:GetParent():Hide()
        statusText:SetText("")
        ns.SummaryView.Show(f)
    else
        Redraw()
    end
end
function TL.RefreshLists()
    if ns.FightList then ns.FightList.Refresh(fight, player) end
end
local function BuildFrame(host)
    frame = host
    frame.sized = true
    titleText = Kit.Str(frame, "GameFontNormal")
    ns.Kit.Text(titleText, "text.title")
    titleText:SetPoint("TOPLEFT", MARGIN, -12)
    titleText:SetText(ns.T("tl.title"))
    statusText = Kit.Str(frame, "GameFontHighlightSmall")
    ns.Kit.Text(statusText, "text.bright")
    statusText:SetPoint("LEFT", titleText, "RIGHT", 16, 0)
    statusText:SetJustifyH("LEFT")
    statusText:SetHeight(14)
    if ns.FightList then ns.FightList.Attach(frame, MARGIN, K.SIDETOP, titleText, statusText) end
    if ns.JobBar then ns.JobBar.Attach(frame, statusText) end
end
local function BuildCanvas()
    ruler = CreateFrame("Frame", nil, frame)
    ruler:SetPoint("TOPLEFT", MARGIN + SIDE, -K.HEADH)
    ruler:SetHeight(K.RULER)
    local clip = CreateFrame("ScrollFrame", nil, frame)
    clip:SetPoint("TOPLEFT", ruler, "BOTTOMLEFT", 0, -K.RULERGAP)
    canvas = CreateFrame("Frame", nil, clip)
    clip:SetScrollChild(canvas)
    canvas:EnableMouse(true)
    canvas:EnableMouseWheel(true)
    local cbg = canvas:CreateTexture(nil, "BACKGROUND")
    cbg:SetAllPoints()
    ns.Kit.Paint(cbg, "surface.bg")
    bareNote = CreateFrame("Frame", nil, clip)
    bareNote:SetAllPoints(clip)
    bareNote:SetFrameLevel(canvas:GetFrameLevel() + 20)
    local noteHead = Kit.Str(bareNote, "GameFontNormalLarge")
    noteHead:SetPoint("BOTTOM", bareNote, "CENTER", 0, 4)
    noteHead:SetText(ns.T("tl.bare.head"))
    ns.Kit.Text(noteHead, "text.title")
    local noteBody = Kit.Str(bareNote, "GameFontHighlight")
    noteBody:SetPoint("TOP", bareNote, "CENTER", 0, -4)
    noteBody:SetWidth(520)
    noteBody:SetText(ns.T("tl.bare.body"))
    ns.Kit.Text(noteBody, "text.secondary")
    bareNote:Hide()
    noneNote = CreateFrame("Frame", nil, clip)
    noneNote:SetAllPoints(clip)
    noneNote:SetFrameLevel(canvas:GetFrameLevel() + 20)
    local noneHead = Kit.Str(noneNote, "GameFontNormalLarge")
    noneHead:SetPoint("BOTTOM", noneNote, "CENTER", 0, 4)
    noneHead:SetText(ns.T("tl.none.head"))
    ns.Kit.Text(noneHead, "text.title")
    local noneBody = Kit.Str(noneNote, "GameFontHighlight")
    noneBody:SetPoint("TOP", noneNote, "CENTER", 0, -4)
    noneBody:SetWidth(520)
    noneBody:SetText(ns.T("tl.none.body"))
    ns.Kit.Text(noneBody, "text.secondary")
    noneNote:Hide()
    if ns.SummaryView then
        local host = CreateFrame("Frame", nil, frame)
        host:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -MARGIN, -K.HEADH)
        host:SetPoint("BOTTOMLEFT", clip, "BOTTOMLEFT", 0, 0)
        host:SetFrameLevel(clip:GetFrameLevel() + 40)
        ns.SummaryView.Attach(host)
        if ns.RaidSummaryView then
            local raidHost = CreateFrame("Frame", nil, frame)
            raidHost:SetAllPoints(host)
            raidHost:SetFrameLevel(host:GetFrameLevel() + 1)
            ns.RaidSummaryView.Attach(raidHost)
        end
    end
    if ns.ThreatView then ns.ThreatView.Attach(frame, clip, MARGIN, K.HEADH) end
    if ns.RotationView then ns.RotationView.Attach(frame, clip, MARGIN, K.HEADH) end
    overlay = CreateFrame("Frame", nil, canvas)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(canvas:GetFrameLevel() + 20)
    if ns.MakeScrollBar then
        auraBar = ns.MakeScrollBar(ruler, K.MINROWS * K.ROW)
        auraBar:SetFrameLevel(canvas:GetParent():GetFrameLevel() + 30)
        auraBar.onScroll = function(offset)
            trackScroll = offset
            Redraw()
        end
    end
    Cursor.Build(canvas, overlay, #TRACKS, ruler)
    detailAnchor = CreateFrame("Frame", nil, frame)
    detailAnchor:SetHeight(1)
    detailAnchor:SetPoint("BOTTOMLEFT", canvas, "BOTTOMLEFT", 0, 0)
    Tracks.Build(canvas, TRACKS, TrackFolded, FoldTrack)
    canvas:SetScript("OnMouseWheel", function(self, delta)
        if not fight then return end
        local mx = GetCursorPosition() / self:GetEffectiveScale() - self:GetLeft()
        if IsShiftKeyDown() or mx < gutter then
            trackScroll = trackScroll - delta * 40
            Redraw()
            return
        end
        local left = self:GetLeft() + gutter
        local cx = (GetCursorPosition() / self:GetEffectiveScale() - left) / PlotWidth()
        cx = max(0, min(1, cx))
        local span = viewTo - viewFrom
        local anchor = viewFrom + span * cx
        local newSpan = max(1, min(tail - lead, span * (delta > 0 and 0.75 or 1.3333)))
        viewFrom = anchor - newSpan * cx
        viewTo = viewFrom + newSpan
        if viewFrom < lead then viewFrom = lead viewTo = viewFrom + newSpan end
        if viewTo > tail then viewTo = tail viewFrom = viewTo - newSpan end
        Redraw()
    end)
    canvas:SetScript("OnMouseDown", function(self)
        if not fight then return end
        dragging = true
        local cx, cy = GetCursorPosition()
        dragX = cx / self:GetEffectiveScale()
        dragY = cy / self:GetEffectiveScale()
        dragFrom = viewFrom
        dragScroll = trackScroll
    end)
    canvas:SetScript("OnMouseUp", function() dragging = false end)
    canvas:SetScript("OnUpdate", ns.Prof.Wrap("ui.tl", function(self)
        local held, changed = Tracks.Drag(self)
        if held then
            if changed then Redraw() end
            return
        end
        if not fight then return end
        local cursor, cy = GetCursorPosition()
        cursor, cy = cursor / self:GetEffectiveScale(), cy / self:GetEffectiveScale()
        if ns.MapView then ns.MapView.Track(cursor, cy, self:GetLeft() + gutter, self:IsMouseOver()) end
        if dragging then
            local span = viewTo - viewFrom
            local shift = (dragX - cursor) / PlotWidth() * span
            local nf = max(lead, min(tail - span, dragFrom + shift))
            local _, cy = GetCursorPosition()
            local ny = max(0, floor(dragScroll + cy / self:GetEffectiveScale() - dragY))
            if nf ~= viewFrom or ny ~= trackScroll then
                viewFrom = nf
                viewTo = nf + span
                trackScroll = ny
                Redraw()
            end
        end
        Cursor.Hover(self, CursorCtx(), cursor)
    end))
end
function SyncView()
    if not viewHead then return end
    viewHead.seg:Select(TL.Mode())
    if player then viewHead:Show() else viewHead:Hide() end
end
function ApplyMode()
    local rot = TL.Mode() == "rot"
    if rot then
        SetOnTimeline(false)
        ReleaseAll()
        Tracks.HideHeads()
        Tracks.HideHandles()
        ruler:Hide()
        canvas:GetParent():Hide()
        bareNote:Hide()
        statusText:SetText("")
        ns.RotationView.Show(fight, player, data)
    else
        if ns.RotationView then ns.RotationView.Hide() end
        SetOnTimeline(true)
        ruler:Show()
        canvas:GetParent():Show()
        Redraw()
    end
    SyncView()
end
function TL.Mode()
    local m = ns.TimelineBrief and ns.TimelineBrief.Mode() or "full"
    if m == "rot" and not ns.RotationView then return "full" end
    if m == "brief" and not ns.TimelineBrief then return "full" end
    return m
end
function TL.ViewHead(host)
    local f = CreateFrame("Frame", nil, host)
    f:SetHeight(Kit.Space.tool)
    local back = Kit.ToolButton(f)
    back:SetLabel(ns.T("tl.btn.sum"))
    back.tipTitle = ns.T("tl.btn.sum.tip")
    back.onClick = function()
        if fight then SelectFight(fight) end
    end
    back:SetPoint("LEFT", f, "LEFT", 0, 0)
    local label = Kit.Str(f, "GameFontHighlightSmall")
    Kit.Text(label, "text.secondary")
    label:SetPoint("LEFT", back, "RIGHT", 12, 0)
    label:SetText(ns.T("tl.view"))
    local seg = Kit.Switch(f, function(key) TL.SetMode(key) end)
    local cells = {}
    for _, key in ipairs({ "full", "brief", "rot" }) do
        cells[#cells + 1] = { key = key, label = ns.T("tl.view." .. key), tip = ns.T("tl.view." .. key .. ".tip") }
    end
    seg:SetCells(cells, TL.Mode())
    f.seg, f.label = seg, label
    f.Fit = function()
        local w = seg:Measure(400)
        seg:Place(w)
        seg:ClearAllPoints()
        seg:SetPoint("LEFT", label, "RIGHT", 6, 0)
        f:SetWidth(back:GetWidth() + 12 + ceil(label:GetStringWidth() or 0) + 6 + w)
    end
    f.Fit()
    viewHead = f
    f:Hide()
    return f
end
local function BuildTools()
    if ns.Kit.ToolBar then
        local Kit = ns.Kit
        toolBar = Kit.ToolBar(frame, "RIGHT", frame, "TOPRIGHT", -MARGIN, -19)
        local gear = ns.SumHide and ns.SumHide.HeadFrame()
        if gear then toolBar:Add(gear) end
        if ns.DiscordView and ns.DiscordView.Dock then ns.DiscordView.Dock(toolBar) end
        statusText:SetPoint("RIGHT", toolBar.tail, "LEFT", 0, 0)
        local cfg = toolBar:Add(Kit.ToolButton(frame, "HTP_FailWatchTimelineCfg", Kit.GEAR_TEX))
        if cfg.icon then
            cfg.icon:SetWidth(K.CFGICON)
            cfg.icon:SetHeight(K.CFGICON)
        end
        cfg.tipTitle = ns.T("tl.cfg")
        cfg.onClick = function(self) TL.ConfigMenu(self) end
        SyncView()
        if ns.EffectPanel then ns.EffectPanel.BindTools(cfg) end
    end
    if ns.MapView and ns.FightList and ns.FightList.PlayerArea then
        ns.MapView.SetHost(frame, ns.FightList.PlayerArea(), ns.FightList.Cover)
    end
    if ns.FxDrag then
        ns.FxDrag.SetTargets(TL.DropTargets)
        ns.FxDrag.SetHighlight(TL.HighlightDrop)
        ns.FxDrag.SetPhase(TL.SetDropMode)
    end
    BuildAuraRows()
    if ns.EffectPanel and ns.MakeRowButton then
        local fx = ns.EffectPanel.Attach(frame, K.EFFW)
        fx:SetPoint("TOPRIGHT", -MARGIN, -K.FXTOP)
        ns.EffectPanel.SetShown(fxOpen)
    else
        panelMissing = true
        ns.Print(format(ns.T("tl.nofx"),
            not ns.EffectPanel and "ui/effects.lua" or "ui/widgets.lua"))
    end
end
function TL.Attach(host)
    Refit()
    BuildFrame(host)
    BuildCanvas()
    BuildTools()
    TL.Layout()
end
Kit.OnFont(function()
    if viewHead then viewHead.Fit() end
    if frame then TL.Layout() end
end)
function TL.Redraw()
    BuildAuraRows()
    BuildAmountRows()
    Redraw()
end
function TL.DropTargets()
    return catHeads
end
function TL.SetDropMode(on)
    dropMode = on
end
function TL.HighlightDrop(cat)
    for i = 1, #catHeads do
        local target = catHeads[i]
        local tex = target.tex or target.frame.tex
        if target.cat == cat then
            ns.Kit.Paint(tex, "surface.dropOn")
        elseif target.row then
            ns.Kit.Paint(tex, "surface.dropRow")
        elseif target.sub then
            ns.Kit.Paint(tex, "surface.dropSub")
        else
            ns.Kit.Paint(tex, "surface.drop")
        end
    end
end
function TL.ToolBar()
    return toolBar
end
function TL.TogglePanel()
    if not (ns.EffectPanel and ns.MakeRowButton) then
        ns.Print(format(ns.T("tl.nofx"),
            not ns.EffectPanel and "ui/effects.lua" or "ui/widgets.lua"))
        return
    end
    fxOpen = not fxOpen
    ns.EffectPanel.SetShown(fxOpen)
    TL.Layout()
end
function TL.PanelOpen()
    return fxOpen
end
function TL.SetMode(mode)
    local brief = ns.TimelineBrief
    if not brief or TL.Mode() == mode then
        SyncView()
        return
    end
    brief.SetMode(mode)
    trackScroll = 0
    if fight then
        viewFrom, viewTo = lead, tail
        if brief.On() and data then
            local f0, f1 = brief.Window(data, lead, tail)
            if f0 and f1 then viewFrom, viewTo = f0, f1 end
        end
    end
    if fight and player then
        BuildAuraRows()
        BuildAmountRows()
        ApplyMode()
    else
        SyncView()
    end
end
function TL.SetBrief(on)
    TL.SetMode(on and "brief" or "full")
end
function TL.ToggleShowAll()
    Rows.SetShowAll(not Rows.ShowAll())
    if player then SelectPlayer(player) end
end
function TL.ToggleGlue()
    local ui = ns.GetDB().settings.ui
    ui.glue = not Rows.Glued()
    if player then SelectPlayer(player) end
end
function TL.ConfigMenu(anchor)
    local map = ns.MapView
    Kit.Menu({
        { text = ns.T("tl.cfg.glue"), checked = Rows.Glued(), func = TL.ToggleGlue },
        { text = ns.T("tl.cfg.all"), checked = Rows.ShowAll(), func = TL.ToggleShowAll },
        { text = ns.T("tl.cfg.map"), checked = map and map.IsOn() or false, disabled = not map,
          func = function()
              map.Toggle()
              if fight then map.SetFight(fight) end
          end },
        { text = ns.T("tl.cfg.fx"), checked = fxOpen, func = TL.TogglePanel },
    }, anchor)
end
local function FitHead()
    local m = Rows.Metrics()
    local line = ceil(Kit.FontSize("GameFontNormal", true) * 1.2)
    titleText:ClearAllPoints()
    titleText:SetPoint("TOPLEFT", MARGIN, -max(3, floor(19.5 - line / 2 + 0.5)))
    statusText:SetHeight(m.line + 2)
    ruler:SetHeight(K.RULER)
    ruler:ClearAllPoints()
    ruler:SetPoint("TOPLEFT", MARGIN + SIDE, -K.HEADH)
end
function TL.Layout()
    if not frame then return end
    local p0 = ns.Prof.on and debugprofilestop()
    Refit()
    FitHead()
    local w, h = frame:GetWidth(), frame:GetHeight()
    local shown = ns.EffectPanel and not panelMissing and fxOpen
    local reserve = shown and (K.EFFW + K.GAP) or 0
    local plot = max(K.GUTTERMIN + K.PLOTMIN, w - MARGIN * 2 - SIDE - reserve)
    gutter = max(K.GUTTERMIN, min(K.GUTTERMAX, floor(plot * K.GUTTERSHARE)))
    nameW = gutter - 6
    local lanes = plot - (auraBar and (auraBar:GetWidth() + K.BARGAP) or 0)
    ruler:SetWidth(lanes)
    canvas:SetWidth(lanes)
    canvas:SetHeight(max(K.THEAD * #TRACKS, h - K.HEADH - K.RULER - K.RULERGAP - K.FOOTH))
    canvas:GetParent():SetWidth(canvas:GetWidth())
    canvas:GetParent():SetHeight(canvas:GetHeight())
    detailAnchor:SetWidth(plot)
    if ns.FightList then ns.FightList.Layout(h - K.SIDETOP - K.SIDEBOT) end
    if shown then
        local p1 = ns.Prof.on and debugprofilestop()
        ns.EffectPanel.Layout(h - K.FXTOP - K.FXBOT, K.EFFW)
        if p1 then ns.Prof.Add("fx.layout", debugprofilestop() - p1) end
    end
    TL.RefreshLists()
    if ns.RaidSummaryView and ns.RaidSummaryView.IsShown() then
        ns.RaidSummaryView.Relayout()
    elseif ns.SummaryView and ns.SummaryView.IsShown() then
        ns.SummaryView.Relayout()
    else
        Redraw()
    end
    if p0 then ns.Prof.Add("tl.layout", debugprofilestop() - p0) end
end
function TL.Closed()
    if not frame then return end
    parked = player ~= nil
    data = nil
    hitRows, healRows = {}, {}
    ReleaseAll()
    BuildAuraRows()
    cur.data, cur.auraRows = nil, auraRows
    if ns.TimelineGcd and ns.TimelineGcd.Release then ns.TimelineGcd.Release() end
    if ns.MapView and ns.MapView.Release then ns.MapView.Release() end
end
function TL.Opened()
    if not frame then return end
    if parked then
        parked = false
        if fight and player and fight.players[player] then SelectPlayer(player, true) end
    end
    if fight and ns.MapView then ns.MapView.SetFight(fight) end
    if ns.Encounters.Ready() then
        TL.RefreshLists()
        if ns.RaidSummaryView then ns.RaidSummaryView.Land(fight) end
        if ns.Digest then ns.Digest.Refresh() end
        return
    end
    statusText:SetText(ns.T("tl.scanning"))
    ns.Encounters.Scan(function()
        statusText:SetText("")
        if not frame:IsVisible() then return end
        TL.RefreshLists()
        if ns.RaidSummaryView then ns.RaidSummaryView.Land(fight) end
        if ns.Digest then ns.Digest.Refresh() end
    end)
end
function TL.ShowRaid(raid)
    if not frame or not raid or raid.party or not ns.RaidSummaryView then return end
    fight, player, data = nil, nil, nil
    noneNote:Hide()
    if ns.ThreatView then ns.ThreatView.Hide() end
    if ns.SummaryView then ns.SummaryView.Hide() end
    if ns.RotationView then ns.RotationView.Hide() end
    SetOnTimeline(false)
    SyncView()
    ReleaseAll()
    ruler:Hide()
    canvas:GetParent():Hide()
    statusText:SetText("")
    SetTitle(ns.RaidSummaryView.Title(raid))
    ns.RaidSummaryView.Show(raid)
    TL.RefreshLists()
end
function TL.SelectPlayer(name)
    if fight and fight.players[name] then SelectPlayer(name) end
end
function TL.View()
    return fight, player, viewFrom, viewTo, lead, tail
end
function TL.SetView(from, to)
    if not fight or to <= from then return end
    viewFrom, viewTo = from, to
    Redraw()
end
function TL.XOf(t)
    return XOf(t)
end
function TL.Overlay()
    return overlay
end
function TL.ShowFight(f)
    if frame and f then SelectFight(f) end
end
function TL.PickFight(f)
    if not (frame and f) then return end
    local keep = player
    if keep and f == fight then keep = nil end
    SelectFight(f)
    if keep and f.players and f.players[keep] then SelectPlayer(keep) end
end
local threatBack
function TL.ShowThreat(f)
    if not (frame and f and ns.ThreatView) then return end
    if fight ~= f then SelectFight(f) end
    if not ns.ThreatView.IsShown() then threatBack = player end
    player, data = nil, nil
    hitRows, healRows = {}, {}
    if ns.SummaryView then ns.SummaryView.Hide() end
    if ns.RaidSummaryView then ns.RaidSummaryView.Hide() end
    if ns.RotationView then ns.RotationView.Hide() end
    SetOnTimeline(false)
    SyncView()
    ReleaseAll()
    ruler:Hide()
    canvas:GetParent():Hide()
    statusText:SetText("")
    SetTitle(format(ns.T("thr.view.title"), ns.EncName(f.boss)))
    ns.ThreatView.Show(f)
    TL.RefreshLists()
end
function TL.LeaveThreat()
    if not fight then return end
    local back = threatBack
    threatBack = nil
    if back and fight.players[back] then SelectPlayer(back) else SelectFight(fight) end
end
for _, key in ipairs({ "ShowRaid", "ShowFight", "SelectPlayer", "ShowThreat", "LeaveThreat" }) do
    local fn = TL[key]
    TL[key] = function(...)
        if ns.ShellNav then return ns.ShellNav.Run(fn, ...) end
        return fn(...)
    end
end
