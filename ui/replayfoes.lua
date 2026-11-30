local _, ns = ...
local floor = math.floor
local ceil = math.ceil
local max = math.max
local min = math.min
local format = string.format
local WHITE = "Interface\\Buttons\\WHITE8X8"
local CELL_W = 132
local AURA = 3
local EDGE = 1
local INNER = 2
local GAP = 3
local MARGIN = 6
local BAR_MIN = 9
local MAX_CELLS = 16
local CAST_GAP = 2
local THR_ROWS = 3
local THR_PCT_W = 34
local FEED_LINES = 4
local FEED_GAP = 4
local FEED_RISE = 14
local FEED_ICON_GAP = 1
local MELEE_ICON = 6603
local FEED_PT = 3
local MODS = { always = true, alt = true, ctrl = true, shift = true }
local MOD_DEFAULT = "alt"
local st = { cells = {}, cap = 0, used = 0, flows = {}, t = 0, h = 0, tipOn = false }
local V = {}
ns.ReplayFoesView = V
local Kit = ns.Kit
local FO = ns.ReplayFoes
local m = { w = CELL_W, h = 30, nick = 12, bar = BAR_MIN, aura = 12, icon = 26 }
local live = FO.List()
local recL, recI, recTop = {}, {}, {}
local guids = {}
local auraIds, ccOut = {}, {}
local function Saved()
    local settings = ns.GetDB().settings
    if type(settings.iso) ~= "table" then settings.iso = {} end
    local s = settings.iso.foes
    if type(s) ~= "table" then
        s = {}
        settings.iso.foes = s
    end
    return s
end
function V.Opt(key)
    return Saved()[key] ~= false
end
local Layout
local HideFlow
function V.Mod()
    local v = Saved().mod
    return MODS[v or ""] and v or MOD_DEFAULT
end
function V.SetMod(v)
    Saved().mod = (MODS[v] and v ~= MOD_DEFAULT) and v or nil
end
function V.InfoOn()
    local v = V.Mod()
    if v == "always" then return true end
    if v == "alt" then return IsAltKeyDown() and true or false end
    if v == "ctrl" then return IsControlKeyDown() and true or false end
    return IsShiftKeyDown() and true or false
end
local SKIP = { dot = "noDot", white = "noWhite", small = "noSmall" }
local flt = { dot = false, white = false, small = 0 }
function V.Skip(key)
    return SKIP[key] ~= nil and Saved()[SKIP[key]] == true
end
function V.SetSkip(key, on)
    if not SKIP[key] then return end
    Saved()[SKIP[key]] = on and true or nil
    if ns.ReplayIso.Wake then ns.ReplayIso.Wake() end
end
function V.Filter()
    local s = Saved()
    flt.dot, flt.white, flt.small = s.noDot == true, s.noWhite == true, s.noSmall == true and FO.SMALL or 0
    return flt
end
function V.SetOpt(key, on)
    if on then Saved()[key] = nil else Saved()[key] = false end
    if key == "bar" then Layout() end
    if key == "flow" and not on then
        for i = 1, #st.flows do HideFlow(st.flows[i]) end
    end
    for i = 1, #st.cells do st.cells[i].key, st.cells[i].thRow = nil, false end
    if ns.ReplayIso.Wake then ns.ReplayIso.Wake() end
end
local function Metrics()
    local pt = Kit.FontSize("GameFontHighlightSmall", true)
    local wk = Kit.Grow().wk
    m.nick = ceil(pt + 2)
    m.bar = max(BAR_MIN, ceil(pt))
    m.h = EDGE * 2 + INNER * 3 + m.nick + m.bar
    m.icon = m.h - (EDGE + INNER) * 2
    m.aura = max(8, m.nick)
    m.w = ceil(CELL_W * max(1, wk))
    m.cast = m.bar
end
local function PlaceCell(cell)
    cell:SetWidth(m.w)
    cell:SetHeight(m.h)
    local x = EDGE + INNER
    cell.icon:ClearAllPoints()
    cell.icon:SetPoint("TOPLEFT", cell, "TOPLEFT", x, -x)
    cell.icon:SetWidth(m.icon)
    cell.icon:SetHeight(m.icon)
    local bx = x + m.icon + INNER
    local bw = m.w - bx - x
    cell.nick:ClearAllPoints()
    cell.nick:SetPoint("TOPLEFT", cell, "TOPLEFT", bx, -x)
    cell.nick:SetHeight(m.nick)
    cell.barBg:ClearAllPoints()
    cell.barBg:SetPoint("BOTTOMLEFT", cell, "BOTTOMLEFT", bx, x)
    cell.barBg:SetWidth(bw)
    cell.barBg:SetHeight(m.bar)
    cell.bar:ClearAllPoints()
    cell.bar:SetPoint("BOTTOMLEFT", cell, "BOTTOMLEFT", bx, x)
    cell.bar:SetHeight(m.bar)
    cell.pct:ClearAllPoints()
    cell.pct:SetPoint("CENTER", cell.barBg, "CENTER", 0, 0)
    for i = 1, AURA do
        local a = cell.auras[i]
        a:SetWidth(m.aura)
        a:SetHeight(m.aura)
        a:ClearAllPoints()
        a:SetPoint("TOPRIGHT", cell, "TOPRIGHT", -(x + (i - 1) * (m.aura + 1)), -x)
    end
    cell.barW = bw
    cell.hpQ, cell.key, cell.nAura = nil, nil, nil
    local cy = -(m.h + CAST_GAP)
    cell.cbIcon:ClearAllPoints()
    cell.cbIcon:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, cy)
    cell.cbIcon:SetWidth(m.cast)
    cell.cbIcon:SetHeight(m.cast)
    cell.cbBg:ClearAllPoints()
    cell.cbBg:SetPoint("TOPLEFT", cell, "TOPLEFT", m.cast + 1, cy)
    cell.cbBg:SetWidth(m.w - m.cast - 1)
    cell.cbBg:SetHeight(m.cast)
    cell.cbFill:ClearAllPoints()
    cell.cbFill:SetPoint("TOPLEFT", cell.cbBg, "TOPLEFT", 0, 0)
    cell.cbFill:SetHeight(m.cast)
    cell.cbName:ClearAllPoints()
    cell.cbName:SetPoint("LEFT", cell.cbBg, "LEFT", 2, 0)
    cell.cbName:SetWidth(m.w - m.cast - 1 - 30)
    cell.cbTime:ClearAllPoints()
    cell.cbTime:SetPoint("RIGHT", cell.cbBg, "RIGHT", -2, 0)
    cell.cbW = m.w - m.cast - 1
    cell.cbId, cell.cbQ, cell.cbT = nil, nil, nil
    local ty = cy - m.cast - CAST_GAP
    local pw = ceil(THR_PCT_W * max(1, Kit.Grow().wk))
    cell.thBg:ClearAllPoints()
    cell.thBg:SetPoint("TOPLEFT", cell, "TOPLEFT", 0, ty)
    cell.thBg:SetWidth(m.w)
    for i = 1, THR_ROWS do
        local y = ty - 1 - (i - 1) * m.nick
        local a, b = cell.thN[i], cell.thP[i]
        a:ClearAllPoints()
        a:SetPoint("TOPLEFT", cell, "TOPLEFT", INNER, y)
        a:SetWidth(m.w - pw - INNER * 3)
        a:SetHeight(m.nick)
        b:ClearAllPoints()
        b:SetPoint("TOPRIGHT", cell, "TOPRIGHT", -INNER, y)
        b:SetWidth(pw)
        b:SetHeight(m.nick)
    end
    cell.thRow = false
end
local CellEnter
local function NewCell(parent)
    local c = CreateFrame("Button", nil, parent)
    c.edge = c:CreateTexture(nil, "BACKGROUND")
    c.edge:SetAllPoints(c)
    Kit.Paint(c.edge, "sem.rep.raidEdge")
    c.well = c:CreateTexture(nil, "BORDER")
    c.well:SetPoint("TOPLEFT", c, "TOPLEFT", EDGE, -EDGE)
    c.well:SetPoint("BOTTOMRIGHT", c, "BOTTOMRIGHT", -EDGE, EDGE)
    Kit.Paint(c.well, "sem.rep.raidBg")
    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.nick = Kit.Str(c, "GameFontHighlightSmall")
    c.nick:SetJustifyH("LEFT")
    c.nick:SetJustifyV("TOP")
    c.nick:SetWordWrap(false)
    Kit.Text(c.nick, "sem.rep.raidText")
    c.barBg = c:CreateTexture(nil, "ARTWORK")
    Kit.Paint(c.barBg, "sem.rep.manaBg")
    c.bar = c:CreateTexture(nil, "OVERLAY")
    c.bar:SetTexture(WHITE)
    Kit.Tint(c.bar, "sem.rep.foeHp")
    c.pct = Kit.Str(c, "GameFontHighlightSmall")
    Kit.Text(c.pct, "sem.rep.pct")
    c.cbBg = c:CreateTexture(nil, "BORDER")
    c.cbBg:SetTexture(WHITE)
    Kit.Tint(c.cbBg, "sem.rep.castBg")
    c.cbFill = c:CreateTexture(nil, "ARTWORK")
    c.cbFill:SetTexture(WHITE)
    Kit.Tint(c.cbFill, "sem.rep.cast", 0.75)
    c.cbIcon = c:CreateTexture(nil, "ARTWORK")
    c.cbName = Kit.Str(c, "GameFontHighlightSmall")
    c.cbName:SetJustifyH("LEFT")
    c.cbName:SetWordWrap(false)
    Kit.Text(c.cbName, "sem.rep.castText")
    c.cbTime = Kit.Str(c, "GameFontHighlightSmall")
    Kit.Text(c.cbTime, "sem.rep.castText")
    for _, r in ipairs({ c.cbBg, c.cbFill, c.cbIcon, c.cbName, c.cbTime }) do r:Hide() end
    c.thBg = c:CreateTexture(nil, "BORDER")
    c.thBg:SetTexture(WHITE)
    Kit.Tint(c.thBg, "sem.rep.thrBg")
    c.thBg:Hide()
    c.thN, c.thP = {}, {}
    for i = 1, THR_ROWS do
        local a = Kit.Str(c, "GameFontHighlightSmall")
        a:SetJustifyH("LEFT")
        a:SetWordWrap(false)
        a:Hide()
        local b = Kit.Str(c, "GameFontHighlightSmall")
        b:SetJustifyH("RIGHT")
        b:Hide()
        c.thN[i], c.thP[i] = a, b
    end
    c.auras, c.ids = {}, {}
    for i = 1, AURA do
        local a = c:CreateTexture(nil, "OVERLAY")
        a:Hide()
        c.auras[i] = a
        c.ids[i] = false
    end
    c:EnableMouse(true)
    c:SetScript("OnClick", function(self)
        if not self.kind or self.kind == "tomb" then return end
        local F, TV = ns.ReplayFollow, ns.ReplayThreatView
        if F.IsFoe(self.ref) then
            F.ClearFoe()
            TV.Select(false)
            return
        end
        TV.Select(true, F.PickFoe(self.kind, self.ref, self.nick:GetText() or "?"))
    end)
    c:SetScript("OnEnter", function(self) CellEnter(self) end)
    c:SetScript("OnLeave", function(self)
        if st.hover == self then st.hover = nil end
        st.tipOn = false
        Kit.Tip.Hide()
    end)
    c:Hide()
    return c
end
function V.Height()
    return st.h
end
local function SetHeight(h)
    if st.h == h then return end
    st.h = h
    local IB = ns.ReplayIsoBuild
    if IB and IB.ShowFocus then IB.ShowFocus(ns.ReplayFollow.Label()) end
end
Layout = function()
    local strip = st.strip
    if not strip then return end
    Metrics()
    local view = st.view
    local on = V.Opt("bar") and st.scene ~= nil
    if not on then
        strip:Hide()
        SetHeight(0)
        return
    end
    local room = (view:GetWidth() or 0) - ns.ReplayIsoBuild.NAV_W - MARGIN * 2
    local cap = max(1, min(MAX_CELLS, floor((room + GAP) / (m.w + GAP))))
    for i = #st.cells + 1, cap do st.cells[i] = NewCell(strip) end
    st.cap = cap
    for i = 1, #st.cells do
        local c = st.cells[i]
        PlaceCell(c)
        c:ClearAllPoints()
        c:SetPoint("TOPLEFT", strip, "TOPLEFT", (i - 1) * (m.w + GAP), 0)
        c.ref, c.kind = nil, nil
        c:Hide()
    end
    st.used = 0
    strip:ClearAllPoints()
    strip:SetPoint("TOPLEFT", view, "TOPLEFT", MARGIN, -MARGIN)
    strip:SetWidth(max(1, room))
    strip:SetHeight(m.h)
    strip:Show()
    if ns.ReplayIso.Wake then ns.ReplayIso.Wake() end
end
V.Layout = Layout
local function Face(cell, kind, ref)
    local tex = cell.icon
    local icon
    if kind == "tomb" then
        icon = select(2, ns.ReplayTombView.Cell(st.scene, ref)) or ns.replayData.addDefault
    elseif kind == "add" then
        icon = ref.icon
    else
        icon = kind == "body" and ref.npc and ns.npcPortraits and ns.npcPortraits[ref.npc] or nil
        if not icon then
            local face = ns.ReplayFigs.Face(st.scene.fight.boss)
            if face then
                tex:SetTexture(face)
                tex:SetTexCoord(0, 1, 0, 1)
                return
            end
            Kit.Icon.Mark(tex, ns.replayFeed.glyphs.boss.mark)
            return
        end
    end
    if type(icon) == "number" then
        Kit.Icon.Spell(tex, icon)
    else
        tex:SetTexture(icon)
        tex:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    end
end
local function NameOf(kind, ref)
    if kind == "add" then return ref.name or "?" end
    local scene = st.scene
    if kind == "tomb" then return (ns.ReplayTombView.Cell(scene, ref)) end
    local D = st.D
    local n = kind == "body" and D and D.name[ref.guid]
    return n or scene.bossName or ns.EncName(scene.fight.boss)
end
local function Bind(cell, kind, ref)
    cell.kind, cell.ref = kind, ref
    Face(cell, kind, ref)
    cell.nick:SetText(NameOf(kind, ref))
    cell.hpQ, cell.key = nil, nil
    if not cell:IsShown() then cell:Show() end
end
local function SetHp(cell, hp, est)
    local q = hp and floor(hp * 100 + 0.5) or false
    if q == cell.hpQ and (est or false) == (cell.hpEst or false) then return end
    cell.hpQ, cell.hpEst = q, est or false
    if not q then
        cell.bar:Hide()
        cell.pct:SetText("?")
        return
    end
    if q <= 0 then
        cell.bar:Hide()
    else
        cell.bar:SetWidth(max(1, cell.barW * q / 100))
        cell.bar:Show()
    end
    cell.pct:SetText((est and "~" or "") .. q .. "%")
end
local function AurasOf(kind, ref, t)
    local Layers = ns.ReplayLayers
    local n = 0
    if kind == "add" then
        local deb = Layers.AddDebuff(ref, t)
        if deb then
            n = 1
            auraIds[1] = deb
        end
        Layers.AddCc(ref, t, ccOut)
        local list = ns.replayData.addCcList
        for j = 1, 3 do
            local i = ccOut[j]
            if i and n < AURA then
                n = n + 1
                auraIds[n] = list[ref.ccS[i]].icon
            end
        end
    elseif kind ~= "tomb" and Layers.Rage(st.scene.layers, t) then
        local rage = ns.replayData.rage
        if rage and rage[1] then
            n = 1
            auraIds[1] = rage[1]
        end
    end
    return n
end
local function SetAuras(cell, kind, ref, t)
    local n = AurasOf(kind, ref, t)
    for i = 1, AURA do
        local id = i <= n and auraIds[i] or false
        if id ~= cell.ids[i] then
            cell.ids[i] = id
            local a = cell.auras[i]
            if id then
                Kit.Icon.Spell(a, id)
                a:Show()
            else
                a:Hide()
            end
        end
    end
    if n ~= cell.nAura then
        cell.nAura = n
        cell.nick:SetWidth(max(4, cell.barW - n * (m.aura + 1)))
    end
end
local function GuidsOf(D, kind, ref)
    local n = 0
    if kind == "add" or kind == "body" or kind == "tomb" then
        if ref and ref.guid then
            n = 1
            guids[1] = ref.guid
        end
    elseif D then
        local B = D.boss
        for i = 1, #B do guids[i] = B[i] end
        n = #B
    end
    for i = n + 1, #guids do guids[i] = nil end
    return n
end
function V.HitLines(scene, kind, ref, t, lines)
    local D = scene and scene.layers and scene.layers.foes
    if not D or not V.Opt("hits") then return 0 end
    local ng = GuidsOf(D, kind, ref)
    local n, key = FO.Recent(D, guids, ng, t, FO.TIP, recL, recI, recTop)
    if n == 0 then
        lines[#lines + 1] = { kind = "text", left = ns.T("rep.foe.nohits"), tone = "dim" }
        return key
    end
    lines[#lines + 1] = { kind = "sub", left = format(ns.T("rep.foe.hits"), n), tone = "dim" }
    local byK = ns.Replay.ByK(scene)
    local Short = ns.Short
    for i = 1, n do
        local l, j = recL[i], recI[i]
        local who = l.S[j]
        local k = who and byK[who]
        local id = l.I[j]
        local spell
        if id == 0 then
            spell = ns.T("rep.mode.melee")
        else
            local icon = ns.SpellIcon(id)
            spell = (icon and ("|T" .. icon .. ":0|t ") or "") .. (ns.SpellName(id) or tostring(id))
        end
        lines[#lines + 1] = { kind = "row", left = who or "?", class = k and scene.tracks[k].class or nil, mid = spell,
                              right = Short(l.A[j]) }
    end
    return key
end
local function ThreatOf(scene, kind, ref, t)
    local LV = ns.ReplayLayersView
    if not (kind and LV.ThreatRow) then return nil end
    if kind == "add" then return LV.MobRow(scene, t, ref and ref.guid) end
    return LV.ThreatRow(scene, t, kind == "body" and ref and ref.guid or nil)
end
local function ShowTip(cell, key)
    local scene, kind, ref = st.scene, cell.kind, cell.ref
    if not (scene and kind) then return end
    local t = st.t
    if kind == "tomb" then
        cell.key = key or ns.ReplayTombView.Key(ref, t) * 101 + (cell.hpQ or 0)
        st.tipOn = true
        Kit.Tip.Show(cell, ns.ReplayTombView.Lines(scene, ref, t))
        return
    end
    local lines = { { kind = "head", left = cell.nick:GetText() or "", right = cell.hpQ and (cell.hpQ .. "%") or nil } }
    if kind == "add" and ns.ReplayCcView.CcRows then ns.ReplayCcView.CcRows(scene, ref, t, lines) end
    local k = V.HitLines(scene, kind, ref, t, lines)
    local r, mob = ThreatOf(scene, kind, ref, t)
    if r and r.top and #r.top > 0 then
        lines[#lines + 1] = { kind = "text", left = kind == "add" and format(ns.T("iso.thr.mob"), ref.name or "?")
            or ns.T("iso.thr.title") }
        local p = ns.ReplayThreatView.PullAt(mob, t)
        if p then lines[#lines + 1] = { kind = "text", left = ns.ReplayThreatView.PullText(p), tone = "warn" } end
        for i = 1, min(5, #r.top) do
            local e = r.top[i]
            lines[#lines + 1] = { kind = "row", left = (e.name == r.who and ns.T("iso.thr.holds") .. " " or "")
                .. ns.ReplayWho.Name(e.name), right = format("%d%%", floor(e.scaled + 0.5)) }
        end
    end
    cell.key = key or k
    st.tipOn = true
    Kit.Tip.Show(cell, lines)
end
local TipKey
CellEnter = function(cell)
    st.hover = cell
    if V.InfoOn() then ShowTip(cell, TipKey(cell, st.t)) end
end
TipKey = function(cell, t)
    if cell.kind == "tomb" then return ns.ReplayTombView.Key(cell.ref, t) * 101 + (cell.hpQ or 0) end
    local key = 0
    local D = st.D
    if D and V.Opt("hits") then
        local ng = GuidsOf(D, cell.kind, cell.ref)
        for g = 1, ng do
            local l = D.hits[guids[g]]
            if l then key = key + FO.Seek(l, t) end
        end
    end
    local ref = cell.ref
    if cell.kind == "add" and ref.ccS then
        local S, F, T = ref.ccS, ref.ccF, ref.ccT
        for i = 1, #S do
            if F[i] <= t and T[i] > t then key = key * 31 % 1000003 + i end
        end
    end
    local r = ThreatOf(st.scene, cell.kind, cell.ref, t)
    if r then key = key + floor((r.t or 0) * 10) end
    return key * 101 + (cell.hpQ or 0)
end
local function ShowCast(cell, on)
    if (cell.cbOn or false) == on then return end
    cell.cbOn = on
    for _, r in ipairs({ cell.cbBg, cell.cbFill, cell.cbIcon, cell.cbName, cell.cbTime }) do
        if on then r:Show() else r:Hide() end
    end
end
local function SetCast(cell, kind, ref, t)
    local D = st.D
    local F, T, I
    if D then
        local l = kind ~= "boss" and ref.guid and D.gc and D.gc[ref.guid]
        if l then
            F, T, I = l.F, l.T, l.I
        elseif kind == "boss" then
            F, T, I = D.bcF, D.bcT, D.bcI
        end
    end
    local i = F and FO.CastIn(F, T, t) or 0
    if i == 0 then
        ShowCast(cell, false)
        return
    end
    local id = I[i]
    if cell.cbId ~= id then
        cell.cbId = id
        Kit.Icon.Spell(cell.cbIcon, id)
        cell.cbName:SetText(ns.SpellName(id) or "")
    end
    local span = T[i] - F[i]
    local q = span > 0 and floor(min(1, (t - F[i]) / span) * 50 + 0.5) or 50
    if cell.cbQ ~= q then
        cell.cbQ = q
        cell.cbFill:SetWidth(max(0.01, cell.cbW * q / 50))
    end
    local left = floor(max(0, T[i] - t) * 10)
    if cell.cbT ~= left then
        cell.cbT = left
        cell.cbTime:SetText(format("%.1f", left / 10))
    end
    ShowCast(cell, true)
end
local function SetThreat(cell, kind, ref, t)
    local r = V.Opt("thr") and kind ~= "tomb" and ThreatOf(st.scene, kind, ref, t) or nil
    if cell.thRow == r then return cell.thNum or 0 end
    cell.thRow = r
    local top = r and r.top
    local n = top and min(THR_ROWS, #top) or 0
    local TV = ns.ReplayThreatView
    for i = 1, THR_ROWS do
        local a, b = cell.thN[i], cell.thP[i]
        if i <= n then
            local e = top[i]
            a:SetText(ns.ReplayWho.Name(e.name))
            b:SetText(format("%d%%", floor(e.scaled + 0.5)))
            Kit.Text(b, TV.PctTone(e.scaled, e.name == r.who))
            a:Show()
            b:Show()
        else
            a:Hide()
            b:Hide()
        end
    end
    if n > 0 then
        cell.thBg:SetHeight(n * m.nick + 2)
        cell.thBg:Show()
    else
        cell.thBg:Hide()
    end
    cell.thNum = n
    return n
end
local function PlaceStrip(t)
    local scene = st.scene
    local n = V.Opt("bar") and FO.Live(scene, t, live) or 0
    local cap = st.cap
    local more = live.more
    if n > cap then
        more = more + n - cap + 1
        n = cap - 1
    end
    local thr = 0
    for i = 1, n do
        local cell = st.cells[i]
        local kind, ref = live.kind[i], live.ref[i]
        if cell.ref ~= ref or cell.kind ~= kind then Bind(cell, kind, ref) end
        local hp, est = live.hp[i], nil
        if not hp and kind == "add" and ref.died then
            hp = FO.HpByHits(st.D, ref.guid, t)
            est = hp ~= nil
            hp = hp or false
        end
        SetHp(cell, hp, est)
        SetAuras(cell, kind, ref, t)
        SetCast(cell, kind, ref, t)
        thr = max(thr, SetThreat(cell, kind, ref, t))
        local foe = ns.ReplayFollow.IsFoe(ref)
        if (cell.foeOn or false) ~= foe then
            cell.foeOn = foe
            Kit.Paint(cell.edge, foe and "sem.rep.focus" or "sem.rep.raidEdge")
        end
    end
    for i = n + 1, st.used do
        local cell = st.cells[i]
        if cell.ref then
            cell.ref, cell.kind, cell.thRow = nil, nil, false
            ShowCast(cell, false)
            cell:Hide()
            if st.hover == cell then
                st.hover = nil
                Kit.Tip.Hide()
            end
        end
    end
    st.used = n
    local fs = st.more
    if more > 0 and V.Opt("bar") then
        fs:SetText("+" .. more)
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", st.strip, "TOPLEFT", n * (m.w + GAP) + GAP, -m.h / 2)
        fs:Show()
    else
        fs:Hide()
    end
    local thrH = thr > 0 and CAST_GAP + thr * m.nick + 2 or 0
    SetHeight((n > 0 or more > 0) and (m.h + CAST_GAP + m.cast + thrH + MARGIN) or 0)
    local h = st.hover
    if h and h.ref and h:IsVisible() then
        if V.InfoOn() then
            local key = TipKey(h, t)
            if key ~= h.key or not st.tipOn then ShowTip(h, key) end
        elseif st.tipOn then
            st.tipOn = false
            h.key = nil
            Kit.Tip.Hide()
        end
    end
end
local feedFont
local feedSize = 12
local function FeedFont()
    local base = Kit.FontFor("GameFontHighlightSmall", true) or GameFontHighlightSmall
    feedSize = floor(Kit.FontSize("GameFontHighlightSmall", true) + FEED_PT + 0.5)
    if not feedFont then feedFont = CreateFont("HTP_FailWatchRepFeed") end
    feedFont:SetFontObject(base)
    local path = base:GetFont()
    if path then feedFont:SetFont(path, feedSize, "OUTLINE") end
    return feedFont
end
local function NewFlow(parent)
    local f = { fs = {}, txt = {}, ic = {}, id = {} }
    local font = feedFont or FeedFont()
    for i = 1, FEED_LINES * 2 do
        local fs = parent:CreateFontString(nil, "OVERLAY")
        fs:SetFontObject(font)
        fs:SetJustifyH(i <= FEED_LINES and "RIGHT" or "LEFT")
        Kit.Text(fs, i <= FEED_LINES and "sem.rep.flowDmg" or "sem.rep.flowHeal")
        fs:Hide()
        local ic = parent:CreateTexture(nil, "OVERLAY")
        ic:Hide()
        f.fs[i], f.txt[i], f.ic[i], f.id[i] = fs, "", ic, false
    end
    return f
end
HideFlow = function(f)
    if not f.k then return end
    f.k = nil
    for i = 1, #f.fs do
        f.fs[i]:Hide()
        f.ic[i]:Hide()
        f.txt[i] = ""
    end
end
local feedT, feedA, feedI = {}, {}, {}
local function PlaceFlow(f, k, fig, t)
    if not (fig and fig.shown) then
        HideFlow(f)
        return
    end
    f.k = k
    local half = (fig.uw or fig.w or 16) / 2
    local base = -fig.sy + (fig.hy or 0) - half * (fig.flat or 1)
    local lineH = feedSize + 2
    local iconW = feedSize + 1
    local filter = V.Filter()
    for s = 1, 2 do
        local n = FO.Feed(st.D, k, s == 2, t, FEED_LINES, feedT, feedA, feedI, filter)
        local x = fig.sx + (s == 1 and -(half + FEED_GAP) or (half + FEED_GAP))
        local y = base
        local ceilY = base + 2 * half * (fig.flat or 1)
        for i = 1, FEED_LINES do
            local slot = (s - 1) * FEED_LINES + i
            local fs = f.fs[slot]
            local age = i <= n and t - feedT[i] or 0
            if i <= n then y = i == 1 and base + age / FO.LIFE * FEED_RISE or max(base + age / FO.LIFE * FEED_RISE, y + lineH) end
            if i <= n and y <= ceilY then
                local txt = (s == 1 and "-" or "+") .. ns.Short(floor(feedA[i] + 0.5))
                if txt ~= f.txt[slot] then
                    f.txt[slot] = txt
                    fs:SetText(txt)
                end
                local ic = f.ic[slot]
                local id = feedI[i] and feedI[i] > 0 and feedI[i] or MELEE_ICON
                if id ~= f.id[slot] then
                    f.id[slot] = id
                    Kit.Icon.Spell(ic, id)
                end
                local dir = s == 1 and -1 or 1
                local anchor = s == 1 and "BOTTOMRIGHT" or "BOTTOMLEFT"
                ic:SetWidth(iconW)
                ic:SetHeight(iconW)
                ic:ClearAllPoints()
                ic:SetPoint(anchor, st.view, "CENTER", x, y + 1)
                fs:ClearAllPoints()
                fs:SetPoint(anchor, st.view, "CENTER", x + dir * (iconW + FEED_ICON_GAP), y)
                local a = max(0, 1 - (age / FO.LIFE) ^ 2)
                fs:SetAlpha(a)
                ic:SetAlpha(a)
                fs:Show()
                ic:Show()
            elseif f.txt[slot] ~= "" then
                f.txt[slot] = ""
                fs:Hide()
                f.ic[slot]:Hide()
            end
        end
    end
end
function V.Place(scene, t, figs)
    if not st.strip or scene ~= st.scene then return end
    st.t = t
    if st.strip:IsShown() then PlaceStrip(t) end
    local want1, want2 = nil, nil
    if V.Opt("flow") and st.D then
        local RV = ns.ReplayRaidView
        want1 = RV and RV.HoverK and RV.HoverK() or nil
        local focus = ns.ReplayLayersView.FocusName()
        local fk = focus and ns.Replay.ByK(scene)[focus]
        if fk and fk ~= want1 then want2 = fk end
        if not want1 then want1, want2 = want2, nil end
    end
    local n = #scene.tracks
    if want1 and want1 <= n then PlaceFlow(st.flows[1], want1, figs[want1], t) else HideFlow(st.flows[1]) end
    if want2 and want2 <= n then PlaceFlow(st.flows[2], want2, figs[want2], t) else HideFlow(st.flows[2]) end
end
function V.HitKey(scene, kind, ref, t)
    local D = scene and scene.layers and scene.layers.foes
    if not D or not V.Opt("hits") then return 0 end
    local key = 0
    local ng = GuidsOf(D, kind, ref)
    for g = 1, ng do
        local l = D.hits[guids[g]]
        if l then key = key + FO.Seek(l, t) end
    end
    return key
end
function V.Use(scene)
    st.scene = scene
    st.D = scene and scene.layers and scene.layers.foes or nil
    st.hover = nil
    for i = 1, #st.flows do HideFlow(st.flows[i]) end
    Layout()
end
function V.Build(ui)
    if st.strip then return end
    st.view, st.top = ui.view, ui.top
    local strip = CreateFrame("Frame", nil, ui.top)
    strip:SetFrameLevel(min(120, ui.top:GetFrameLevel() + 1))
    strip:Hide()
    st.strip = strip
    st.more = Kit.Str(strip, "GameFontHighlightSmall")
    Kit.Text(st.more, "sem.rep.raidText")
    st.more:Hide()
    for i = 1, 2 do st.flows[i] = NewFlow(ui.top) end
end
Kit.OnFont(function()
    if feedFont then FeedFont() end
    Layout()
end)
function V.Probe()
    return { strip = st.strip, cells = st.cells, used = st.used, cap = st.cap, more = st.more, flows = st.flows, m = m,
             h = st.h, live = live, hover = st.hover }
end
