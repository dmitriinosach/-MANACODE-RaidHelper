local ADDON, ns = ...
local Kit = ns.Kit
local max = math.max
local min = math.min
local ceil = math.ceil
local TIP_PAD = 8
local TIP_GAP = 10
local TIP_LINE = 3
local TIP_SECTION = 6
local TIP_ICON = 18
local SIDES = { "LEFT", "RIGHT", "TOP", "BOTTOM" }
local SHADOW_A = { 0.22, 0.17, 0.13, 0.09, 0.06, 0.03 }
local SHADOW_STEP = 2
local SHADOW_DROP = 2
local TIP_LEVEL = 5
local INNER_A = 0.32
local INNER_INSET = 4
local PREV_PAD = 6
Kit.TIP_INNER_LEVEL = 20
local function OwnText(f)
    if f.isSelect and f.caption then return f.caption end
    if f.text and f.text.GetText then return f.text:GetText() end
    if f.label and f.label.GetText then return f.label:GetText() end
    if f.GetText then return f:GetText() end
    return nil
end
local first = true
local sizedShown = false
local function Line(text, c)
    if first then
        GameTooltip:SetText(text, c[1], c[2], c[3], 1, true)
        first = false
    else
        GameTooltip:AddLine(text, c[1], c[2], c[3], true)
    end
end
local function Feet(f)
    local more = f.tipFoot
    if not (f.tipClick or f.tipAlt or (more and more[1])) then return nil end
    local out = {}
    if f.tipClick then out[#out + 1] = { kind = "foot", key = "lmb", left = f.tipClick } end
    if f.tipAlt then out[#out + 1] = { kind = "foot", key = "rmb", left = f.tipAlt } end
    for i = 1, more and #more or 0 do out[#out + 1] = more[i] end
    return out
end
function Kit.TipShow(f)
    local body = f.tip
    local title = f.tipTitle
    if title == nil then title = OwnText(f) end
    if title == false or title == "" then title = nil end
    local link = f.tipLink
    local feet = Feet(f)
    if title and body and title == body then body = nil end
    if not title and not link and not body and not f.tipDim and not feet then return end
    local spell = link and feet and Kit.Tip.SpellLines(tonumber(link:match("^spell:(%d+)$")))
    if (not link or spell) and (feet or Kit.Sized(f)) then
        local lines = {}
        if spell then
            for i = 1, #spell do lines[#lines + 1] = spell[i] end
        elseif title then
            lines[#lines + 1] = { kind = "title", left = title, rgb = f.tipColor or Kit.GameColor("tip.title") }
        end
        if body then lines[#lines + 1] = { kind = "text", left = body, rgb = f.tipBodyColor or Kit.GameColor(f.tipTone or "tip.body") } end
        if f.tipDim then lines[#lines + 1] = { kind = "note", left = f.tipDim, rgb = Kit.GameColor("tip.dim") } end
        local more = f.tipLines
        if more then
            local d = Kit.GameColor("tip.dim")
            for i = 1, #more do lines[#lines + 1] = { kind = "note", left = more[i], rgb = d } end
        end
        for i = 1, feet and #feet or 0 do lines[#lines + 1] = feet[i] end
        GameTooltip:Hide()
        sizedShown = true
        Kit.Tip.Dock(f, lines)
        return
    end
    sizedShown = false
    GameTooltip:SetOwner(f, f.tipAnchor or "ANCHOR_RIGHT")
    first = true
    if link then
        GameTooltip:SetHyperlink(link)
        GameTooltip:AddLine(" ")
        first = false
    elseif title then
        Line(title, f.tipColor or Kit.GameColor("tip.title"))
    end
    if body then Line(body, f.tipBodyColor or Kit.GameColor(f.tipTone or "tip.body")) end
    if f.tipDim then Line(f.tipDim, Kit.GameColor("tip.dim")) end
    local more = f.tipLines
    if more then
        local d = Kit.GameColor("tip.dim")
        for i = 1, #more do GameTooltip:AddLine(more[i], d[1], d[2], d[3]) end
    end
    for i = 1, feet and #feet or 0 do
        local key = feet[i].key
        local name = key and Kit.KEYCAP[key]
        Line((name and ns.T(name) or key or "") .. " — " .. feet[i].left, Kit.GameColor("tip.dim"))
    end
    GameTooltip:Show()
end
function Kit.TipHide()
    GameTooltip:Hide()
    if sizedShown then
        sizedShown = false
        Kit.Tip.Hide()
    end
end
function Kit.ShowLines(self)
    if self.lines then ns.Tip.Dock(self, self.lines, self.tipIcon) end
end
function Kit.HideLines()
    if ns.Tip then ns.Tip.Hide() end
end
function Kit.HoverLines(f)
    f:EnableMouse(true)
    f:SetScript("OnEnter", Kit.ShowLines)
    f:SetScript("OnLeave", Kit.HideLines)
end
local TIP_COL = 20
local TIP_MAXW = 300
local TIP_SEP = 6
local TIP_HEAD = 5
local ROUND_FILL = 0.8
local KEY_PAD = 5
local KEY_SIDE = 2
local KEY_MINW = 28
Kit.KEYCAP = { lmb = "key.lmb", rmb = "key.rmb", shift = "key.shift", ctrl = "key.ctrl", alt = "key.alt" }
local KINDS = {
    head = { font = "GameFontNormal", left = "tip.title", right = "tip.dim", small = "GameFontHighlightSmall" },
    title = { font = "GameFontNormal", left = "tip.title", gap = 0 },
    row = { font = "GameFontHighlight", left = "tip.body", right = "text.primary" },
    sub = { font = "GameFontHighlightSmall", left = "text.secondary", right = "text.secondary", grow = 1 },
    text = { font = "GameFontHighlight", left = "tip.body" },
    note = { font = "GameFontHighlightSmall", left = "tip.dim" },
    foot = { font = "GameFontHighlightSmall", left = "tip.dim", gap = TIP_SEP, grow = 1 },
}
local TONES = { bad = "text.bad", good = "text.good", warn = "text.warn", dim = "tip.dim" }
local Tip = {}
Kit.Tip = Tip
local tipFrame, tipIcon
local dockSide
local dockOwner
local avoidFns = {}
local avoidList = {}
local areaFn
local tipW, tipH = 0, 0
local tipMain = 0
local footY = {}
local tipInner
local tipUnder
local tipLines = {}
local tipSized = false
local tipMids = {}
local tipRights = {}
local tipKeys
local function TipFrame()
    if tipFrame then return tipFrame end
    local f = CreateFrame("Frame", (ns.KitPrefix or ADDON) .. "Tip", UIParent)
    f:SetFrameStrata("TOOLTIP")
    f:SetClampedToScreen(true)
    Kit.Skin(f, "tip")
    f:SetFrameLevel(TIP_LEVEL)
    local shadow = CreateFrame("Frame", nil, f)
    shadow:SetFrameLevel(TIP_LEVEL - 1)
    shadow:SetAllPoints(f)
    for i = 1, #SHADOW_A do
        local t = shadow:CreateTexture(nil, "BACKGROUND")
        local sp = i * SHADOW_STEP
        t:SetPoint("TOPLEFT", f, "TOPLEFT", -sp, sp - SHADOW_DROP)
        t:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", sp, -sp - SHADOW_DROP)
        Kit.Paint(t, "text.shadow", SHADOW_A[i])
    end
    tipInner = f:CreateTexture(nil, "BORDER")
    Kit.Paint(tipInner, "text.shadow", INNER_A)
    tipInner:Hide()
    tipIcon = f:CreateTexture(nil, "ARTWORK")
    tipIcon:SetWidth(TIP_ICON)
    tipIcon:SetHeight(TIP_ICON)
    tipIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    tipIcon:SetPoint("TOPLEFT", TIP_PAD, -TIP_PAD)
    f:Hide()
    tipFrame = f
    return f
end
local function Pooled(pool, i)
    local fs = pool[i]
    if not fs then
        fs = tipFrame:CreateFontString(nil, "OVERLAY")
        Kit.Halo(fs)
        pool[i] = fs
    end
    return fs
end
local Tone = Kit.RGB
local function Fill(fs, text, font, justify, r, g, b, grow)
    local object = Kit.FontFor(font, tipSized) or _G[font]
    local path, size, flags
    if object and object.GetFont then path, size, flags = object:GetFont() end
    fs:SetFontObject(object)
    if path and size then fs:SetFont(path, size + (grow or 0), flags) end
    fs:ClearAllPoints()
    fs:SetWidth(0)
    fs:SetHeight(0)
    fs:SetWordWrap(false)
    fs:SetNonSpaceWrap(false)
    fs:SetJustifyH(justify)
    if not pcall(fs.SetText, fs, text) then
        local stock = _G[font]
        local file, pt, opts
        if stock and stock.GetFont then file, pt, opts = stock:GetFont() end
        fs:SetFontObject(stock)
        if file and (size or pt) then fs:SetFont(file, (size or pt) + (grow or 0), opts) end
        fs:SetText(text)
    end
    fs:SetTextColor(r, g, b)
    fs:Show()
    return fs:GetStringWidth() or 0, fs:GetStringHeight() or 0
end
local KEY_ROLE = { face = "tip.key", side = "tip.keySide", text = "tip.keyText" }
local function KeyColor(role)
    return Tone(KEY_ROLE[role])
end
local function KeyText(fs, text)
    Fill(fs, text, "GameFontNormalSmall", "CENTER", 1, 1, 1)
end
local function KeyRound()
    return Kit.Theme().button.backdropRound
end
local function Keycap(i, key)
    if not tipKeys then
        tipKeys = ns.Keycap.New(tipFrame, { color = KeyColor, text = KeyText, backdrop = KeyRound, edge = ROUND_FILL,
            pad = KEY_PAD, vpad = 0, side = KEY_SIDE, minW = KEY_MINW })
    end
    local name = Kit.KEYCAP[key]
    return tipKeys:Draw(i, name and ns.T(name) or key)
end
local function HideKey(i)
    if tipKeys then tipKeys:Hide(i) end
end
local function Room(lead)
    return TIP_MAXW * Kit.FontScale("GameFontHighlight", tipSized) - lead
end
local function Wrap(fs, fw, fh, room)
    if fw <= room then return fw, fh end
    fs:SetWordWrap(true)
    fs:SetWidth(room)
    return room, max(fs:GetStringHeight() or 0, fh * ceil(fw / room))
end
local function Measure(i, l, lead, w)
    local L, M, R = Pooled(tipLines, i), Pooled(tipMids, i), Pooled(tipRights, i)
    M:Hide()
    R:Hide()
    HideKey(i)
    if l.kind == nil and l.left == nil then
        local font = i == 1 and "GameFontNormal" or "GameFontHighlight"
        if type(l[2]) == "string" then
            local m = { gap = l[3] and TIP_SECTION or 0, indent = 0 }
            local r, g, b = Tone(l[2])
            m.lw, m.h = Fill(L, l[1] or "", font, "LEFT", r, g, b)
            m.lw, m.h = Wrap(L, m.lw, m.h, Room(lead))
            if m.lw + lead > w.wide then w.wide = m.lw + lead end
            return m
        end
        local m = { gap = l[5] and TIP_SECTION or 0, indent = 0 }
        m.lw, m.h = Fill(L, l[1] or "", font, "LEFT",
            l[2] or 1, l[3] or 1, l[4] or 1)
        m.lw, m.h = Wrap(L, m.lw, m.h, Room(lead))
        if m.lw + lead > w.wide then w.wide = m.lw + lead end
        return m
    end
    if l.kind == "sep" then
        L:Hide()
        return { sep = true, gap = 0, indent = 0, h = 0, lw = 0 }
    end
    local spec = KINDS[l.kind] or KINDS.row
    local m = { gap = spec.gap or 0, indent = spec.indent or 0, head = l.kind == "head" }
    local r, g, b
    if l.class then
        r, g, b = Kit.ClassColor(l.class)
    elseif l.tone and not l.right and not l.mid and TONES[l.tone] then
        r, g, b = Tone(TONES[l.tone])
    else
        r, g, b = Tone(spec.left)
    end
    if l.rgb then r, g, b = l.rgb[1], l.rgb[2], l.rgb[3] end
    m.lw, m.h = Fill(L, l.left or "", spec.font, "LEFT", r, g, b, spec.grow)
    if l.key and l.kind == "foot" then
        m.chip = Keycap(i, l.key)
        m.indent = m.chip.w + tipKeys.gap
    end
    local right, mid = l.right, l.mid
    if mid and not right then right, mid = mid, nil end
    local lead2 = m.indent + lead
    if not right then
        m.lw, m.h = Wrap(L, m.lw, m.h, Room(lead2))
        if m.chip and m.chip.h > m.h then m.h = m.chip.h end
        if m.lw + lead2 > w.wide then w.wide = m.lw + lead2 end
        return m
    end
    local token = TONES[l.tone or ""] or spec.right or spec.left
    local font = spec.small or spec.font
    local grow = not spec.small and spec.grow or nil
    local tr, tg, tb = Tone(token)
    local rw, rh = Fill(R, right, font, "RIGHT", tr, tg, tb, grow)
    if not m.head then
        local room = Room(lead2)
        local mw = mid and Fill(M, mid, font, "RIGHT", tr, tg, tb, grow) or 0
        if m.lw + TIP_COL + rw + (mid and mw + TIP_COL or 0) > room then
            m.lw, m.h = Wrap(L, m.lw, m.h, room)
            if mid then
                rw, rh = Fill(R, mid, font, "RIGHT", tr, tg, tb, grow)
                local bw, bh = Fill(M, right, font, "LEFT", tr, tg, tb, grow)
                bw, bh = Wrap(M, bw, bh, room)
                m.under, m.right, m.lh = true, true, max(m.h, rh)
                m.h = m.lh + TIP_LINE + bh
                if rw > w.span then w.span = rw end
                if m.lw + lead2 > w.left then w.left = m.lw + lead2 end
                if bw + lead2 > w.wide then w.wide = bw + lead2 end
                return m
            end
            R:SetJustifyH("LEFT")
            rw, rh = Wrap(R, rw, rh, room)
            m.below, m.lh = true, m.h
            m.h = m.h + TIP_LINE + rh
            local need = max(m.lw, rw) + lead2
            if need > w.wide then w.wide = need end
            return m
        end
    end
    m.right = true
    if rh > m.h then m.h = rh end
    if m.head then
        local need = m.lw + lead2 + TIP_COL + rw
        if mid then
            local mw, mh = Fill(M, mid, font, "RIGHT", tr, tg, tb)
            m.mid = true
            if mh > m.h then m.h = mh end
            need = need + mw + TIP_COL
        end
        if need > w.wide then w.wide = need end
        return m
    end
    if mid then
        local mw, mh = Fill(M, mid, font, "RIGHT", tr, tg, tb, grow)
        m.mid = true
        if mh > m.h then m.h = mh end
        if mw > w.mid then w.mid = mw end
        if rw > w.right then w.right = rw end
    elseif rw > w.span then
        w.span = rw
    end
    if m.lw + lead2 > w.left then w.left = m.lw + lead2 end
    return m
end
local function Layout(lines, icon, owner)
    local f = TipFrame()
    tipSized = Kit.Sized(owner)
    if icon then
        tipIcon:SetTexture(icon)
        tipIcon:Show()
    else
        tipIcon:Hide()
    end
    local n = #lines
    local w = { left = 0, mid = 0, right = 0, span = 0, wide = 0 }
    local list = {}
    for i = 1, n do
        local lead = (i == 1 and icon) and (TIP_ICON + 6) or 0
        local m = Measure(i, lines[i], lead, w)
        if lead > 0 and m.h < TIP_ICON then m.h = TIP_ICON end
        if i > 1 and lines[i].kind == "foot" and lines[i - 1].kind == "foot" then m.gap = 0 end
        list[i] = m
    end
    local keyW = tipKeys and tipKeys:Column(n) or 0
    for i = 1, n do
        local m = list[i]
        if m.chip then
            m.indent = keyW + tipKeys.gap
            local need = m.lw + m.indent
            if m.right then
                if need > w.left then w.left = need end
            elseif need > w.wide then
                w.wide = need
            end
        end
    end
    for i = n + 1, #tipLines do
        tipLines[i]:Hide()
        tipMids[i]:Hide()
        tipRights[i]:Hide()
        HideKey(i)
    end
    local values = w.span
    if w.mid > 0 and w.mid + TIP_COL + w.right > values then values = w.mid + TIP_COL + w.right end
    local inner = w.wide
    if values > 0 and w.left + TIP_COL + values > inner then inner = w.left + TIP_COL + values end
    local footFrom = n + 1
    while footFrom > 1 and lines[footFrom - 1].kind == "foot" do footFrom = footFrom - 1 end
    for i = #footY, 1, -1 do footY[i] = nil end
    local y = -TIP_PAD
    local mainY = nil
    for i = 1, n do
        local m = list[i]
        if i == footFrom then mainY = y end
        if m.sep then
            y = y - TIP_SEP
        else
            y = y - m.gap
            local point, base = "TOPRIGHT", y
            local L = tipLines[i]
            local chip = m.chip and m.chip.box
            if i == 1 and icon then
                L:SetPoint("LEFT", tipIcon, "RIGHT", 6, 0)
                point, base = "RIGHT", y - TIP_ICON / 2
            elseif chip then
                chip:ClearAllPoints()
                chip:SetPoint("TOPLEFT", TIP_PAD, y)
                L:SetPoint("LEFT", m.chip.face, "RIGHT", tipKeys.gap, 0)
            else
                L:SetPoint("TOPLEFT", TIP_PAD + m.indent, y)
            end
            if i >= footFrom then footY[#footY + 1] = { i = i, x = TIP_PAD + m.indent, y = y, chip = chip } end
            if m.under then
                tipMids[i]:SetPoint("TOPLEFT", f, "TOPLEFT", TIP_PAD + m.indent, y - m.lh - TIP_LINE)
            end
            if m.below then
                tipRights[i]:SetPoint("TOPLEFT", f, "TOPLEFT", TIP_PAD + m.indent, y - m.lh - TIP_LINE)
            elseif m.right then
                tipRights[i]:SetPoint(point, f, "TOPRIGHT", -TIP_PAD, base)
            end
            if m.mid and m.head then
                tipMids[i]:SetPoint("RIGHT", tipRights[i], "LEFT", -TIP_COL, 0)
            elseif m.mid then
                tipMids[i]:SetPoint(point, f, "TOPRIGHT", -TIP_PAD - w.right - TIP_COL, base)
            end
            y = y - m.h - TIP_LINE
            if m.head then y = y - TIP_HEAD end
        end
    end
    local width = inner + TIP_PAD * 2
    tipW, tipH = width, -y + TIP_PAD - TIP_LINE
    tipMain = mainY and (-mainY + TIP_PAD - TIP_LINE) or tipH
    f:SetWidth(tipW)
    f:SetHeight(tipH)
    tipInner:Hide()
    return f, width
end
local tipOwner
local watched = setmetatable({}, { __mode = "k" })
local function Recheck(self)
    self:SetScript("OnUpdate", nil)
    if tipOwner and not tipOwner:IsVisible() then Tip.Hide() end
end
local function OwnerHidden(self)
    if tipOwner == self and tipFrame then tipFrame:SetScript("OnUpdate", Recheck) end
end
local function Watch(owner)
    tipOwner = owner
    if owner.HookScript and not watched[owner] then
        watched[owner] = true
        owner:HookScript("OnHide", OwnerHidden)
    end
end
function Tip.Show(owner, lines, icon, reach, reachLeft)
    Watch(owner)
    local f, width = Layout(lines, icon, owner)
    dockSide = nil
    f:ClearAllPoints()
    local left = owner:GetLeft()
    local scale = owner:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local l, r = (reachLeft or 0) * scale, (reach or 0) * scale
    if left and left * scale < width + TIP_GAP + l then
        f:SetPoint("LEFT", owner, "RIGHT", TIP_GAP + r, 0)
    else
        f:SetPoint("RIGHT", owner, "LEFT", -TIP_GAP - l, 0)
    end
    f:Show()
end
function Tip.ShowRight(owner, lines, icon)
    Watch(owner)
    local f, width = Layout(lines, icon, owner)
    dockSide = nil
    f:ClearAllPoints()
    local right = owner:GetRight()
    local scale = owner:GetEffectiveScale() / UIParent:GetEffectiveScale()
    if right and right * scale + width + TIP_GAP > (UIParent:GetWidth() or 0) then
        f:SetPoint("RIGHT", owner, "LEFT", -TIP_GAP, 0)
    else
        f:SetPoint("LEFT", owner, "RIGHT", TIP_GAP, 0)
    end
    f:Show()
end
function Tip.SetAvoid(fn)
    avoidFns[#avoidFns + 1] = fn
end
local function Avoid()
    for i = #avoidList, 1, -1 do avoidList[i] = nil end
    for i = 1, #avoidFns do
        local list = avoidFns[i]()
        if list then
            for k = 1, #list do avoidList[#avoidList + 1] = list[k] end
        end
    end
    return avoidList
end
local function Rect(f, scaleOf)
    if not (f and f.GetLeft) then return nil, 0, 0, 0 end
    local l, r, b, t = f:GetLeft(), f:GetRight(), f:GetBottom(), f:GetTop()
    if not (l and r and b and t) then return nil, 0, 0, 0 end
    local s = (scaleOf or f):GetEffectiveScale() or 1
    return l * s, r * s, b * s, t * s
end
function Tip.SetArea(fn)
    areaFn = fn
end
local function AreaOf(owner)
    local win, page = nil, nil
    if areaFn then win, page = areaFn() end
    if not (win and page and win:IsShown()) then return nil, nil end
    local p = owner
    while p do
        if p == win then return win, page end
        p = p:GetParent()
    end
    return nil, nil
end
local function Covered(l, r, b, t, f)
    local fl, fr, fb, ft = Rect(f)
    if not fl then return 0 end
    local w = min(r, fr) - max(l, fl)
    local h = min(t, ft) - max(b, fb)
    if w <= 0 or h <= 0 then return 0 end
    return w * h
end
local function Spot(side, o, w1, h1, W, H, g, bx)
    local x, y
    if side == "LEFT" then
        x, y = o[1] - g - W, (o[3] + o[4] + h1) / 2
    elseif side == "RIGHT" then
        x, y = o[2] + g, (o[3] + o[4] + h1) / 2
    elseif side == "TOP" then
        x, y = o[1], o[4] + g + H
    else
        x, y = o[1], o[3] - g
    end
    local fits
    local x0, y0, x1, y1 = bx[1], bx[2], bx[3], bx[4]
    if side == "LEFT" or side == "RIGHT" then
        fits = x >= x0 and x + W <= x1 and H <= y1 - y0
    else
        fits = y - H >= y0 and y <= y1 and W <= x1 - x0
    end
    x = max(x0, min(x, x1 - W))
    y = min(y1, max(y, y0 + H))
    return { side = side, x = x, y = y, fits = fits, area = 0 }
end
local function Score(spot, W, H, owner, avoid)
    local l, r, b, t = spot.x, spot.x + W, spot.y - H, spot.y
    local area = Covered(l, r, b, t, owner)
    for k = 1, #avoid do
        if avoid[k] ~= owner and avoid[k]:IsShown() then area = area + Covered(l, r, b, t, avoid[k]) end
    end
    spot.area = area
end
local function Better(a, b)
    if a.fits ~= b.fits then return a.fits end
    return a.area < b.area
end
local function Merge(under)
    local f = tipFrame
    local shift = 0
    tipUnder = under
    if under then
        local s, u = f:GetEffectiveScale() or 1, under:GetEffectiveScale() or 1
        local uw, uh = (under:GetWidth() or 0) * u / s, (under:GetHeight() or 0) * u / s
        shift = uh + PREV_PAD * 2
        local w = max(tipW, uw + PREV_PAD * 2)
        f:SetWidth(w)
        f:SetHeight(tipH + shift)
        if under.kitBd then
            under:SetBackdrop(nil)
            under.kitBd = nil
        end
        under:ClearAllPoints()
        under:SetPoint("TOPLEFT", f, "TOPLEFT", PREV_PAD * s / u, -(tipMain + PREV_PAD) * s / u)
        tipInner:ClearAllPoints()
        tipInner:SetPoint("TOPLEFT", f, "TOPLEFT", INNER_INSET, -tipMain)
        tipInner:SetWidth(w - INNER_INSET * 2)
        tipInner:SetHeight(shift)
        tipInner:Show()
    else
        f:SetWidth(tipW)
        f:SetHeight(tipH)
        tipInner:Hide()
    end
    for k = 1, #footY do
        local e = footY[k]
        if e.chip then
            e.chip:ClearAllPoints()
            e.chip:SetPoint("TOPLEFT", TIP_PAD, e.y - shift)
        else
            local L = tipLines[e.i]
            L:ClearAllPoints()
            L:SetPoint("TOPLEFT", e.x, e.y - shift)
        end
    end
end
function Tip.Block(owner, top, under)
    local o1, o2, o3, o4 = Rect(owner)
    top:ClearAllPoints()
    if top == tipFrame then Merge(under) elseif not top.kitBd then Kit.Skin(top, "tip") end
    if not o1 then
        top:SetPoint("RIGHT", owner, "LEFT", -TIP_GAP, 0)
        return "RIGHT"
    end
    local o = { o1, o2, o3, o4 }
    local s = top:GetEffectiveScale() or 1
    local ui = UIParent:GetEffectiveScale() or 1
    local sw, sh = (UIParent:GetWidth() or 0) * ui, (UIParent:GetHeight() or 0) * ui
    local w1, h1 = (top:GetWidth() or 0) * s, (top:GetHeight() or 0) * s
    local W, H = w1, h1
    local g = TIP_GAP * s
    local bx = { 0, 0, sw, sh }
    local win, page = AreaOf(owner)
    if win then
        local pl, pr, pb, pt = Rect(page, win)
        if pl and W <= pr - pl and H <= pt - pb then bx = { pl, pb, pr, pt } end
    end
    local avoid = Avoid()
    local best
    for i = 1, #SIDES do
        local spot = Spot(SIDES[i], o, w1, h1, W, H, g, bx)
        Score(spot, W, H, owner, avoid)
        if i == 1 and spot.fits and spot.area == 0 then
            best = spot
            break
        end
        if not best or Better(spot, best) then best = spot end
    end
    local edge = best.side == "LEFT" and "RIGHT" or "LEFT"
    local x = edge == "RIGHT" and best.x + W or best.x
    top:SetPoint("TOP" .. edge, UIParent, "BOTTOMLEFT", x / s, best.y / s)
    return edge
end
function Tip.Dock(owner, lines, icon)
    local keep = dockOwner == owner and dockSide and tipUnder and tipUnder:IsShown() and tipUnder or nil
    Watch(owner)
    local f = Layout(lines, icon, owner)
    dockOwner = owner
    dockSide = Tip.Block(owner, f, keep)
    f:Show()
end
function Tip.Around(owner, extra)
    if tipFrame and dockSide and dockOwner == owner and tipFrame:IsShown() then
        dockSide = Tip.Block(owner, tipFrame, extra)
    else
        Tip.Block(owner, extra)
    end
end
local SCAN = (ns.KitPrefix or ADDON) .. "SpellScan"
local scan
function Tip.SpellLines(id)
    if not (id and GetSpellInfo(id)) then return nil end
    scan = scan or CreateFrame("GameTooltip", SCAN, nil, "GameTooltipTemplate")
    scan:SetOwner(UIParent, "ANCHOR_NONE")
    scan:ClearLines()
    scan:SetHyperlink("spell:" .. id)
    local out = {}
    for i = 1, scan:NumLines() or 0 do
        local l, r = _G[SCAN .. "TextLeft" .. i], _G[SCAN .. "TextRight" .. i]
        local text = l and l:GetText()
        if text and text ~= "" then
            local right = r and r:IsShown() and r:GetText() or nil
            if right == "" then right = nil end
            if i == 1 then
                out[#out + 1] = { kind = "head", left = text, right = right }
            else
                local _, g, b = l:GetTextColor()
                if g > 0.6 and b < 0.4 then
                    out[#out + 1] = { kind = "text", left = text, rgb = Kit.GameColor("tip.title") }
                elseif right then
                    out[#out + 1] = { kind = "row", left = text, right = right }
                else
                    out[#out + 1] = { kind = "text", left = text }
                end
            end
        end
    end
    scan:Hide()
    return #out > 0 and out or nil
end
function Tip.Docked()
    if tipFrame and dockSide and tipFrame:IsShown() then return tipFrame, dockSide end
    return nil, nil
end
function Tip.Hide()
    dockSide, dockOwner, tipOwner = nil, nil, nil
    if tipFrame then tipFrame:Hide() end
end
