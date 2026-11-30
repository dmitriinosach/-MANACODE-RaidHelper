local _, ns = ...
local floor = math.floor
local max = math.max
local min = math.min
local sqrt = math.sqrt
local tostring = tostring
local format = string.format
local WHITE = "Interface\\Buttons\\WHITE8X8"
local GAP = 1
local Q = 100
local NICK_PT = 9
local FOCUS_PT = 12
local PCT_PT = 10
local TIME_PT = 7
local TARGET_PT = 7
local FOCUS_TARGET_PT = 8
local BAR_H = 3
local BIG_H = 8
local BAR_K = 1.15
local BIG_W = 40
local MIN_W = 10
local CB_H = 8
local CB_TXT_EM = 2
local CB_ROW_K = 1.15
local CB_BG_A = 0.35
local CB_NAME_EM = 9
local CB_TXT_PAD = 2
local ZOOM_K = 1.6
local SIZE_MIN, SIZE_MAX, SIZE_STEP, SIZE_DEFAULT = 80, 160, 10, 100
local K_Q = 20
local ROLE_GAP = 2
local ROLE_PAD = 3
local NICK_W = 2.6
local NICK_FOCUS_W = 4
local NICK_MIN = 18
local NICK_GAP = 1
local PAD = 1
local NICK_TRIES = 3
local PARTS = { 6, 1, 2, 3, 5, 7 }
local RING_D = 15
local RING_FOCUS_D = 21
local RING_ICON_K = 0.6
local RING_GAP = 2
local AMT_PT = 7
local RING_TGT_PT = 8
local RING_FOCUS_TGT_PT = 10
local RING_ARC_A = 0.7
local PLATE_PAD = 2
local AIM_ICON = 1130
local RING_DISC = "Interface\\AddOns\\" .. ns.ADDON .. "\\art\\replay\\disc128"
local FONT_PREFIX = "HTP_FailWatchRepLabel"
local V = { stats = { mana = 0, casts = 0, rage = 0, hidden = 0 } }
ns.ReplayUnitsView = V
local Kit = ns.Kit
local RD = ns.ReplayDraw
local RU = ns.ReplayUnits
local st = { data = nil, focus = nil, k = 1, gen = 0, hw = math.huge, hh = math.huge }
local RX1, RX2, RY1, RY2, RO, RK = {}, {}, {}, {}, {}, {}
local nRect = 0
local order = {}
local fonts = {}
local function Face(f, size)
    local base = Kit.FontFor("GameFontHighlightSmall", true) or GameFontHighlightSmall
    f:SetFontObject(base)
    local path = base:GetFont()
    if path then f:SetFont(path, size, "OUTLINE") end
end
local function FontOf(pt)
    local size = max(6, floor((pt + Kit.FontDelta()) * st.k + 0.5))
    local f = fonts[size]
    if not f then
        f = CreateFont(FONT_PREFIX .. size)
        Face(f, size)
        fonts[size] = f
    end
    return f, size
end
Kit.OnFont(function()
    for size, f in pairs(fonts) do Face(f, size) end
    st.gen = st.gen + 1
end)
local function Px(v)
    return floor(v * st.k + 0.5)
end
local Saved = RD.Saved
function V.Size()
    local v = tonumber(Saved().labelSize) or SIZE_DEFAULT
    if v < SIZE_MIN then v = SIZE_MIN elseif v > SIZE_MAX then v = SIZE_MAX end
    return v, SIZE_MIN, SIZE_MAX, SIZE_STEP
end
function V.SetSize(v)
    v = floor((tonumber(v) or SIZE_DEFAULT) / SIZE_STEP + 0.5) * SIZE_STEP
    if v < SIZE_MIN then v = SIZE_MIN elseif v > SIZE_MAX then v = SIZE_MAX end
    Saved().labelSize = v ~= SIZE_DEFAULT and v or nil
end
function V.Scale(zoom)
    local z = sqrt(max(0, zoom or 1))
    if z < 1 then z = 1 elseif z > ZOOM_K then z = ZOOM_K end
    return floor(z * V.Size() / SIZE_DEFAULT * K_Q + 0.5) / K_Q
end
local function Sized(fs, pt, key, fig)
    local f, size = FontOf(pt)
    if fig[key] ~= size then
        fig[key] = size
        fs:SetFontObject(f)
    end
    return size
end
local function Vis(region, on)
    if on then region:Show() else region:Hide() end
end
local function RoleOf(fig)
    local role = fig.role
    if role == "tank" or role == "heal" then return role end
    return nil
end
local function PrepNick(fig, big)
    local fs = fig.nkFs
    if not fs then
        fs = fig:CreateFontString(nil, "OVERLAY")
        fs:SetJustifyH("CENTER")
        fs:SetWordWrap(false)
        fs:Hide()
        fig.nkFs = fs
        fig.nkRole = fig:CreateTexture(nil, "OVERLAY")
        fig.nkRole:Hide()
    end
    local size = Sized(fs, big and FOCUS_PT or NICK_PT, "nkSize", fig)
    local role = RoleOf(fig)
    local y = floor((fig.top or 0) + ns.ReplayLayersView.BadgesUp(fig) + NICK_GAP + 0.5)
    local w = floor(max(NICK_MIN * st.k, (fig.uw or 0) * (big and NICK_FOCUS_W or NICK_W)) + 0.5)
    local text = fig.nick or fig.name
    if fig.nkName ~= text or fig.nkS ~= size or fig.nkWide ~= w or fig.nkBig ~= big or fig.nkRoleOn ~= role
        or fig.nkGen ~= st.gen then
        fig.nkName, fig.nkS, fig.nkWide, fig.nkBig, fig.nkGen, fig.nkY = text, size, w, big, st.gen, nil
        fig.nkTxt = text or ""
        Kit.Text(fs, big and "sem.rep.focusText" or "sem.rep.nick")
        local icon = role and size + ROLE_PAD or 0
        fig.nkH = max(size, icon)
        local room = w - (role and icon + ROLE_GAP or 0)
        fs:SetWidth(room)
        fs:SetText(fig.nkTxt)
        fig.nkW = room
        local text = min(room, fs:GetStringWidth() or room)
        fig.nkTW = text + (role and icon + ROLE_GAP or 0)
        fig.nkShift = role and (icon + ROLE_GAP) / 2 or 0
        local tex = fig.nkRole
        if role then
            Kit.Icon.RoleBig(tex, role)
            tex:SetWidth(icon)
            tex:SetHeight(icon)
            tex:ClearAllPoints()
            tex:SetPoint("RIGHT", fs, "CENTER", -text / 2 - ROLE_GAP, 0)
        end
        fig.nkRoleOn = role
    end
    if fig.nkY ~= y then
        fig.nkY, fig.nkLift = y, 0
        fs:ClearAllPoints()
        fs:SetPoint("BOTTOM", fig, "CENTER", fig.nkShift, y)
    end
    return y, size
end
local function ShowNick(fig, on)
    if (fig.nkOn or false) == on then return end
    fig.nkOn = on
    Vis(fig.nkFs, on)
    Vis(fig.nkRole, on and fig.nkRoleOn ~= nil)
end
function V.Use(scene)
    st.data = scene and (scene.units or (scene.base and scene.base.units)) or nil
end
function V.Focus(name)
    st.focus = name
end
local quiet = {}
function V.SetQuiet(q)
    quiet = q or {}
end
function V.Quiet(k)
    return quiet[k] == true
end
local function Pct(fig)
    if fig.mpPct then return fig.mpPct end
    local fs = fig:CreateFontString(nil, "OVERLAY")
    fs:SetJustifyH("CENTER")
    Kit.Text(fs, "sem.rep.pct")
    fs:Hide()
    fig.mpPct = fs
    return fs
end
local function EnsureMana(fig, token)
    if not fig.mpBg then
        fig.mpBg = fig:CreateTexture(nil, "ARTWORK")
        fig.mpBg:SetTexture(WHITE)
        Kit.Tint(fig.mpBg, "sem.rep.manaBg")
        fig.mpBg:Hide()
        fig.mpFill = fig:CreateTexture(nil, "OVERLAY")
        fig.mpFill:SetTexture(WHITE)
        fig.mpFill:SetPoint("TOPLEFT", fig.mpBg, "TOPLEFT", 0, 0)
        fig.mpFill:SetPoint("BOTTOMLEFT", fig.mpBg, "BOTTOMLEFT", 0, 0)
        fig.mpFill:Hide()
    end
    if fig.mpTok ~= token then
        fig.mpTok = token
        Kit.Tint(fig.mpFill, token)
    end
end
local function PrepMana(fig, v, big, token)
    EnsureMana(fig, token)
    local w = max(big and Px(BIG_W) or MIN_W, (fig.uw or 0) * BAR_K)
    local h = max(1, Px(big and BIG_H or BAR_H))
    local size = big and Sized(Pct(fig), PCT_PT, "mpSize", fig) or 0
    local key = ((floor(fig.under + 0.5) * 4096 + floor(w + 0.5)) * 64 + h) * 64 + size
    if fig.mpKey ~= key or fig.mpGen ~= st.gen then
        fig.mpKey, fig.mpGen, fig.mpQ = key, st.gen, nil
        local bg = fig.mpBg
        bg:ClearAllPoints()
        bg:SetWidth(w)
        bg:SetHeight(h)
        bg:SetPoint("TOP", fig, "CENTER", 0, fig.under - GAP)
        fig.mpW, fig.mpH = w, h
        if big then
            local fs = Pct(fig)
            fs:ClearAllPoints()
            fs:SetPoint("CENTER", bg, "CENTER", 0, 0)
        end
    end
    local q = floor(v * Q + 0.5)
    if fig.mpQ ~= q then
        fig.mpQ = q
        fig.mpFill:SetWidth(max(0.01, fig.mpW * q / Q))
        if big then
            local text = tostring(q) .. "%"
            if fig.mpTxt ~= text then
                fig.mpTxt = text
                Pct(fig):SetText(text)
            end
        end
    end
    fig.mpBigNow = big
    return h
end
local function ShowMana(fig, on)
    if not fig.mpBg then return end
    if (fig.mpOn or false) ~= on then
        fig.mpOn = on
        Vis(fig.mpBg, on)
    end
    local fill = on and (fig.mpQ or 0) > 0
    if (fig.mpFillOn or false) ~= fill then
        fig.mpFillOn = fill
        Vis(fig.mpFill, fill)
    end
    local pct = on and fig.mpBigNow == true
    if fig.mpPct and (fig.mpPctOn or false) ~= pct then
        fig.mpPctOn = pct
        Vis(fig.mpPct, pct)
    end
end
local function Bar(fig, layer, token)
    local tex = fig:CreateTexture(nil, layer)
    tex:SetTexture(WHITE)
    Kit.Tint(tex, token)
    tex:Hide()
    return tex
end
local function Label(fig, justify)
    local fs = fig:CreateFontString(nil, "OVERLAY")
    fs:SetJustifyH(justify)
    fs:SetWordWrap(false)
    Kit.Text(fs, "sem.rep.castText")
    fs:Hide()
    return fs
end
local function EnsureBar(fig)
    if fig.cbBg then return end
    fig.cbBg = Bar(fig, "ARTWORK", "sem.rep.castBg")
    fig.cbFill = Bar(fig, "OVERLAY", "sem.rep.cast")
    fig.cbFill:SetPoint("TOPLEFT", fig.cbBg, "TOPLEFT", 0, 0)
    fig.cbFill:SetPoint("BOTTOMLEFT", fig.cbBg, "BOTTOMLEFT", 0, 0)
    fig.cbIcon = fig:CreateTexture(nil, "ARTWORK")
    fig.cbIcon:SetPoint("RIGHT", fig.cbBg, "LEFT", -GAP, 0)
    fig.cbIcon:Hide()
    fig.cbTime = Label(fig, "CENTER")
    fig.cbTime:SetPoint("CENTER", fig.cbBg, "CENTER", 0, 0)
    fig.cbSide = fig:CreateTexture(nil, "ARTWORK")
    fig.cbSide:SetPoint("LEFT", fig.cbBg, "RIGHT", GAP, 0)
    fig.cbSide:Hide()
end
local function PlaceAction(fig, top)
    local h = max(1, Px(CB_H))
    local icon = h
    local size = Sized(fig.cbTime, TIME_PT, "cbTimeSize", fig)
    local w = max(floor(size * CB_TXT_EM + 2.5), floor((fig.uw or 0) * CB_ROW_K + 0.5) - icon - GAP)
    if fig.cbNamed then w = max(w, floor(size * CB_NAME_EM + 0.5)) end
    local row = max(h, icon)
    local y = top - row / 2
    if fig.cbY ~= y or fig.cbIconW ~= icon or fig.cbW ~= w then
        fig.cbY = y
        fig.cbBg:ClearAllPoints()
        fig.cbBg:SetPoint("CENTER", fig, "CENTER", (icon + GAP) / 2, y)
    end
    if fig.cbW ~= w then
        fig.cbW, fig.cbQ, fig.cbNameK = w, nil, nil
        fig.cbBg:SetWidth(w)
        fig.cbTime:SetWidth(w)
    end
    if fig.cbH ~= h then
        fig.cbH = h
        fig.cbBg:SetHeight(h)
    end
    if fig.cbIconW ~= icon then
        fig.cbIconW = icon
        fig.cbIcon:SetWidth(icon)
        fig.cbIcon:SetHeight(icon)
        fig.cbSide:SetWidth(icon)
        fig.cbSide:SetHeight(icon)
    end
    fig.cbRow = row
    return top - row
end
local function PrepTime(fig, left, cut)
    local q = cut and -1 or floor(left * 10)
    if fig.cbT ~= q then
        fig.cbT = q
        local text = cut and ns.T("iso.cast.cut") or format("%.1f", q / 10)
        fig.cbTime:SetText(text)
        fig.cbTxt = text
    end
end
local function PrepBarName(fig)
    local named = fig.cbNamed == true
    if named and not fig.cbName then
        fig.cbName = Label(fig, "LEFT")
        fig.cbName:SetPoint("LEFT", fig.cbBg, "LEFT", CB_TXT_PAD, 0)
    end
    if named then
        Sized(fig.cbName, TIME_PT, "cbNameSize", fig)
        if fig.cbNameId ~= fig.cbId then
            fig.cbNameId = fig.cbId
            fig.cbName:SetText(ns.SpellName(fig.cbId))
        end
    end
    local k = named and fig.cbW or 0
    if fig.cbNameK == k then return end
    fig.cbNameK = k
    fig.cbTime:ClearAllPoints()
    if named then
        local tw = floor((fig.cbTimeSize or TIME_PT) * CB_TXT_EM + 0.5)
        fig.cbTime:SetWidth(tw)
        fig.cbTime:SetJustifyH("RIGHT")
        fig.cbTime:SetPoint("RIGHT", fig.cbBg, "RIGHT", -CB_TXT_PAD, 0)
        fig.cbName:SetWidth(max(1, fig.cbW - tw - CB_TXT_PAD * 3))
    else
        fig.cbTime:SetWidth(fig.cbW)
        fig.cbTime:SetJustifyH("CENTER")
        fig.cbTime:SetPoint("CENTER", fig.cbBg, "CENTER", 0, 0)
    end
end
local function PrepAction(fig, id, share, left, token, top, bare)
    EnsureBar(fig)
    fig.cbBare = bare == true
    fig.cbNamed = not fig.cbBare and V.CastName()
    local bottom = PlaceAction(fig, top)
    if fig.cbId ~= id then
        fig.cbId, fig.cbNameId = id, nil
        Kit.Icon.Spell(fig.cbIcon, id)
    end
    PrepBarName(fig)
    if fig.cbTok ~= token then
        fig.cbTok = token
        Kit.Tint(fig.cbFill, token)
        Kit.Tint(fig.cbBg, token, CB_BG_A)
    end
    local q = floor(share * fig.cbW + 0.5)
    if fig.cbQ ~= q then
        fig.cbQ = q
        fig.cbFill:SetWidth(max(0.01, min(q, fig.cbW)))
    end
    PrepTime(fig, left, token == "sem.rep.castCut")
    return bottom
end
local function ShowAction(fig, on)
    if not fig.cbBg then return end
    if (fig.cbOn or false) ~= on then
        fig.cbOn = on
        Vis(fig.cbIcon, on)
    end
    local bar = on and not fig.cbBare
    if (fig.cbBarOn or false) ~= bar then
        fig.cbBarOn = bar
        Vis(fig.cbBg, bar)
        Vis(fig.cbTime, bar)
    end
    local nm = bar and fig.cbNamed == true
    if fig.cbName and (fig.cbNameOn or false) ~= nm then
        fig.cbNameOn = nm
        Vis(fig.cbName, nm)
    end
    local side = on and fig.wSide == true
    if (fig.cbSideOn or false) ~= side then
        fig.cbSideOn = side
        Vis(fig.cbSide, side)
    end
    local fill = bar and (fig.cbQ or 0) > 0
    if (fig.cbFillOn or false) ~= fill then
        fig.cbFillOn = fill
        Vis(fig.cbFill, fill)
    end
end
local shortId = {}
local function BossShort(key)
    if key == nil or key == "" then return nil end
    local id = key
    if type(key) == "string" then
        id = shortId[key]
        if id == nil then
            id = false
            for npc in pairs(ns.bossShort) do
                if ns.NpcName(npc) == key then
                    id = npc
                    break
                end
            end
            shortId[key] = id
        end
        if not id then return nil end
    end
    local short = ns.bossShort[id]
    if short then return ns.T("rep.short." .. short) end
    if ns.bosses[id] then return ns.T("rep.short.boss") end
    return nil
end
local function TargetName(scene, target)
    if type(target) == "number" then
        local track = scene.tracks[target]
        if track then return track.name, track.class, false end
        if target == 0 then
            return BossShort(scene.bossName) or BossShort(scene.fight.boss) or ns.T("rep.short.boss"), nil, true
        end
        return nil, nil, true
    end
    if type(target) == "table" then return BossShort(target.npc) or target.name, nil, true end
    if type(target) == "string" and target ~= "" then
        local class = ns.Encounters.ClassOf(target)
        if class == nil then return BossShort(target) or target, nil, true end
        return target, class, false
    end
    return nil, nil, true
end
local function Plate(fig, key)
    local tex = fig[key]
    if not tex then
        tex = fig:CreateTexture(nil, "ARTWORK")
        tex:SetTexture(WHITE)
        Kit.Tint(tex, "sem.rep.labelBg")
        tex:Hide()
        fig[key] = tex
    end
    return tex
end
local function AmtText(amt, heal)
    local r, g, b = Kit.Color(heal and "sem.rep.aimHeal" or "sem.rep.aimHit")
    return format("|cff%02x%02x%02x%s|r", floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5), ns.Short(amt))
end
local function PrepTarget(fig, scene, target, top, big, amt, heal)
    local name, class, mob
    if target ~= nil then name, class, mob = TargetName(scene, target) end
    if not name then return false end
    if not fig.cbTarget then fig.cbTarget = Label(fig, "CENTER") end
    local size = Sized(fig.cbTarget, big and FOCUS_TARGET_PT or TARGET_PT, "cbTargetSize", fig)
    if fig.cbTargetY ~= top then
        fig.cbTargetY = top
        fig.cbTarget:ClearAllPoints()
        fig.cbTarget:SetPoint("TOP", fig, "CENTER", 0, top)
    end
    local w = max(Px(BIG_W) * 2, floor((fig.uw or 0) * NICK_FOCUS_W + 0.5))
    local amount = amt and amt > 0 and AmtText(amt, heal == true) or nil
    local moved = fig.cbPlateY ~= top
    local changed = fig.cbTargetW ~= w or fig.cbTargetName ~= name or fig.cbTargetClass ~= class
        or fig.cbTargetMob ~= mob or fig.cbTargetS ~= size or fig.cbTargetAmt ~= amount
    if fig.cbTargetW ~= w then
        fig.cbTargetW = w
        fig.cbTarget:SetWidth(w)
    end
    if changed then
        fig.cbTargetName, fig.cbTargetClass, fig.cbTargetMob, fig.cbTargetS, fig.cbTargetAmt = name, class, mob, size, amount
        Kit.Text(fig.cbTarget, mob and "sem.rep.add" or "sem.rep.castText")
        fig.cbTargetText = (mob and name or ns.ReplayWho.Name(name, class)) .. (amount and " " .. amount or "")
        fig.cbTarget:SetText(fig.cbTargetText)
        fig.cbTargetTW = min(w, fig.cbTarget:GetStringWidth() or w)
    end
    if changed or moved then
        fig.cbPlateY = top
        local plate = Plate(fig, "cbPlate")
        plate:ClearAllPoints()
        plate:SetWidth(fig.cbTargetTW + PLATE_PAD * 2)
        plate:SetHeight(size + PLATE_PAD)
        plate:SetPoint("TOP", fig, "CENTER", 0, top + 1)
    end
    return true
end
local function ShowTarget(fig, on)
    if not fig.cbTarget or (fig.cbTargetOn or false) == on then return end
    fig.cbTargetOn = on
    Vis(fig.cbTarget, on)
    if fig.cbPlate then Vis(fig.cbPlate, on) end
end
local function PrepRing(fig, id, share, left, token, big, top)
    local Figs = ns.ReplayFigs
    if not fig.crBack then
        fig.crBack = fig:CreateTexture(nil, "ARTWORK")
        fig.crBack:SetTexture(RING_DISC)
        Kit.Tint(fig.crBack, "sem.rep.castBg")
        fig.crIcon = fig:CreateTexture(nil, "OVERLAY")
        fig.crTrack = fig:CreateTexture(nil, "OVERLAY")
        fig.crArc = fig:CreateTexture(nil, "OVERLAY")
        fig.crTrack:SetTexture(Figs.ARC_TEX)
        fig.crArc:SetTexture(Figs.ARC_TEX)
        Figs.ArcFrame(fig.crTrack, Figs.ARC_N)
        fig.crTime = Label(fig, "CENTER")
        fig.crTgt = Label(fig, "LEFT")
        fig.crAmt = Label(fig, "LEFT")
        fig.crParts = { fig.crBack, fig.crTrack, fig.crArc, fig.crIcon }
        for i = 1, 4 do fig.crParts[i]:Hide() end
    end
    local d = max(1, Px(big and RING_FOCUS_D or RING_D))
    local x = 0
    local y = floor(top - d / 2 + 0.5)
    if fig.crD ~= d or fig.crX ~= x or fig.crY ~= y then
        fig.crD, fig.crX, fig.crY = d, x, y
        local ic = floor(d * RING_ICON_K + 0.5)
        for i = 1, 4 do
            local r = fig.crParts[i]
            local s = i == 4 and ic or d
            r:ClearAllPoints()
            r:SetWidth(s)
            r:SetHeight(s)
            r:SetPoint("CENTER", fig, "CENTER", x, y)
        end
        fig.crTime:ClearAllPoints()
        fig.crTime:SetPoint("CENTER", fig, "CENTER", x, y)
    end
    if fig.crId ~= id then
        fig.crId = id
        Kit.Icon.Spell(fig.crIcon, id)
    end
    if fig.crTok ~= token then
        fig.crTok = token
        Kit.Tint(fig.crArc, token, RING_ARC_A)
        Kit.Tint(fig.crTrack, token, CB_BG_A)
    end
    local f = share > 0 and Figs.ArcOf(min(1, share)) or 0
    if fig.crF ~= f then
        fig.crF = f
        if f > 0 then Figs.ArcFrame(fig.crArc, f) end
    end
    Sized(fig.crTime, big and TIME_PT + 1 or TIME_PT, "crTimeSize", fig)
    local q = token == "sem.rep.castCut" and -1 or floor(left * 10)
    if fig.crT ~= q then
        fig.crT = q
        fig.crTxt = q < 0 and ns.T("iso.cast.cut") or format("%.1f", q / 10)
        fig.crTime:SetText(fig.crTxt)
    end
    fig.wRing = true
end
local function PrepRingText(fig, scene, target, amt, heal, big)
    local name, class, mob
    if target ~= nil then name, class, mob = TargetName(scene, target) end
    local size = Sized(fig.crTgt, big and RING_FOCUS_TGT_PT or RING_TGT_PT, "crTgtSize", fig)
    local asz = Sized(fig.crAmt, big and AMT_PT + 1 or AMT_PT, "crAmtSize", fig)
    local text = name and (mob and name or ns.ReplayWho.Name(name, class)) or nil
    local amount = amt and amt > 0 and ns.Short(amt) or nil
    local spell = V.CastName() and fig.crId and ns.SpellName(fig.crId) or nil
    if spell and not fig.crName then fig.crName = Label(fig, "LEFT") end
    local nsz = spell and Sized(fig.crName, big and RING_FOCUS_TGT_PT or RING_TGT_PT, "crNameS", fig) or 0
    local w = max(Px(BIG_W) * 2, floor((fig.uw or 0) * NICK_FOCUS_W + 0.5))
    if fig.crTgtTxt ~= text or fig.crTgtMob ~= mob or fig.crTgtS ~= size or fig.crAmtTxt ~= amount or fig.crHeal ~= heal
        or fig.crAmtS ~= asz or fig.crTxtW ~= w or fig.crNameTxt ~= spell or fig.crNameSz ~= nsz then
        fig.crTgtTxt, fig.crTgtMob, fig.crTgtS, fig.crAmtTxt, fig.crHeal, fig.crAmtS, fig.crTxtW =
            text, mob, size, amount, heal, asz, w
        fig.crNameTxt, fig.crNameSz = spell, nsz
        Kit.Text(fig.crTgt, mob and "sem.rep.add" or "sem.rep.castText")
        Kit.Text(fig.crAmt, heal and "sem.rep.aimHeal" or "sem.rep.aimHit")
        fig.crTgt:SetWidth(w)
        fig.crAmt:SetWidth(w)
        fig.crTgt:SetText(text or "")
        fig.crAmt:SetText(amount or "")
        fig.crTgtTW = text and min(w, fig.crTgt:GetStringWidth() or w) or 0
        fig.crAmtTW = amount and min(w, fig.crAmt:GetStringWidth() or w) or 0
        if fig.crName then
            fig.crName:SetWidth(w)
            fig.crName:SetText(spell or "")
        end
        fig.crNameTW = spell and min(w, fig.crName:GetStringWidth() or w) or 0
        fig.crPos = nil
    end
    local pos = fig.crX + floor(fig.crD / 2 + 0.5) + RING_GAP
    local both = text ~= nil and amount ~= nil
    local line2 = text ~= nil or amount ~= nil
    local key = ((pos * 4096 + fig.crY + 2048) * 2 + (both and 1 or 0)) * 2 + (spell and 1 or 0)
    if spell then
        fig.crTextW = max(fig.crNameTW, fig.crTgtTW + (both and RING_GAP + 1 or 0) + fig.crAmtTW)
        fig.crTH = line2 and nsz or nsz / 2
    else
        fig.crTextW = max(fig.crTgtTW, fig.crAmtTW)
        fig.crTH = both and size or size / 2
    end
    if fig.crPos ~= key then
        fig.crPos = key
        fig.crTgt:ClearAllPoints()
        fig.crAmt:ClearAllPoints()
        local h
        if spell then
            fig.crName:ClearAllPoints()
            fig.crName:SetPoint(line2 and "BOTTOMLEFT" or "LEFT", fig, "CENTER", pos, fig.crY)
            fig.crTgt:SetPoint("TOPLEFT", fig, "CENTER", pos, fig.crY)
            local ax = both and pos + fig.crTgtTW + RING_GAP + 1 or pos
            fig.crAmt:SetPoint("LEFT", fig, "CENTER", ax, fig.crY - (text and size or asz) / 2)
            h = nsz + (line2 and max(text and size or 0, amount and asz or 0) or 0) + PLATE_PAD
        elseif both then
            fig.crTgt:SetPoint("BOTTOMLEFT", fig, "CENTER", pos, fig.crY)
            fig.crAmt:SetPoint("TOPLEFT", fig, "CENTER", pos, fig.crY)
            h = size + asz + PLATE_PAD
        else
            fig.crTgt:SetPoint("LEFT", fig, "CENTER", pos, fig.crY)
            fig.crAmt:SetPoint("LEFT", fig, "CENTER", pos, fig.crY)
            h = (text and size or asz) + PLATE_PAD
        end
        local plate = Plate(fig, "crPlate")
        plate:ClearAllPoints()
        plate:SetWidth(fig.crTextW + PLATE_PAD * 2)
        plate:SetHeight(h)
        plate:SetPoint(spell and line2 and "TOPLEFT" or "LEFT", fig, "CENTER", pos - PLATE_PAD,
            spell and line2 and fig.crY + nsz + PLATE_PAD / 2 or fig.crY)
    end
end
local function ShowRing(fig, on)
    if not fig.crBack then return end
    if (fig.crOn or false) ~= on then
        fig.crOn = on
        Vis(fig.crBack, on)
        Vis(fig.crIcon, on)
        Vis(fig.crTrack, on)
        Vis(fig.crTime, on)
    end
    local arc = on and (fig.crF or 0) > 0
    if (fig.crArcOn or false) ~= arc then
        fig.crArcOn = arc
        Vis(fig.crArc, arc)
    end
    local tg = on and fig.crTgtTxt ~= nil
    if (fig.crTgtOn or false) ~= tg then
        fig.crTgtOn = tg
        Vis(fig.crTgt, tg)
    end
    local am = on and fig.crAmtTxt ~= nil
    if (fig.crAmtOn or false) ~= am then
        fig.crAmtOn = am
        Vis(fig.crAmt, am)
    end
    local nm = on and fig.crNameTxt ~= nil
    if fig.crName and (fig.crNameOn or false) ~= nm then
        fig.crNameOn = nm
        Vis(fig.crName, nm)
    end
    local pl = tg or am or nm
    if fig.crPlate and (fig.crPlateOn or false) ~= pl then
        fig.crPlateOn = pl
        Vis(fig.crPlate, pl)
    end
end
local function PrepAim(fig, scene, aim)
    local name, class, mob
    if aim ~= nil and aim ~= "" then name, class, mob = TargetName(scene, aim) end
    if not name then return false end
    if not fig.caFs then
        fig.caFs = Label(fig, "LEFT")
        fig.caIcon = fig:CreateTexture(nil, "OVERLAY")
        Kit.Icon.Spell(fig.caIcon, AIM_ICON)
        fig.caIcon:Hide()
    end
    local size = Sized(fig.caFs, FOCUS_TARGET_PT, "caSize", fig)
    local w = max(Px(BIG_W) * 2, floor((fig.uw or 0) * NICK_FOCUS_W + 0.5))
    if fig.caName ~= name or fig.caClass ~= class or fig.caMob ~= mob or fig.caS ~= size or fig.caW ~= w then
        fig.caName, fig.caClass, fig.caMob, fig.caS, fig.caW = name, class, mob, size, w
        Kit.Text(fig.caFs, mob and "sem.rep.add" or "sem.rep.castText")
        fig.caFs:SetWidth(w)
        fig.caTxt = mob and name or ns.ReplayWho.Name(name, class)
        fig.caFs:SetText(fig.caTxt)
        fig.caIW = size + 1
        fig.caIcon:SetWidth(fig.caIW)
        fig.caIcon:SetHeight(fig.caIW)
        fig.caTW = fig.caIW + GAP + min(w, fig.caFs:GetStringWidth() or w)
        fig.caPos = nil
    end
    return true
end
local function PlaceAim(fig)
    local y = fig.aAimY or 0
    local key = y * 4096 + (fig.caTW or 0)
    if fig.caPos == key then return end
    fig.caPos = key
    local x = -(fig.caTW or 0) / 2
    fig.caIcon:ClearAllPoints()
    fig.caIcon:SetPoint("BOTTOMLEFT", fig, "CENTER", x, y)
    fig.caFs:ClearAllPoints()
    fig.caFs:SetPoint("BOTTOMLEFT", fig, "CENTER", x + fig.caIW + GAP, y)
    local plate = Plate(fig, "caPlate")
    plate:ClearAllPoints()
    plate:SetWidth((fig.caTW or 0) + PLATE_PAD * 2)
    plate:SetHeight((fig.caS or 0) + PLATE_PAD)
    plate:SetPoint("BOTTOM", fig, "CENTER", 0, y - 1)
end
local function ShowAim(fig, on)
    if not fig.caFs or (fig.caOn or false) == on then return end
    fig.caOn = on
    Vis(fig.caFs, on)
    Vis(fig.caIcon, on)
    if fig.caPlate then Vis(fig.caPlate, on) end
end
local function BossTarget(boss, id, from, to)
    local F = boss and boss.F
    if not F or #F == 0 then return nil end
    local lo, hi = 1, #F + 1
    while lo < hi do
        local mid = floor((lo + hi) / 2)
        if F[mid] < from then lo = mid + 1 else hi = mid end
    end
    for i = lo, #F do
        if F[i] > to then break end
        if boss.I[i] == id then return boss.G[i] end
    end
    return nil
end
local function PlaceBossCast(scene, t, fig, guid)
    if not fig then return end
    local FO = ns.ReplayFoes
    local L = scene.layers
    local D = L and L.foes
    local F, T, I = D and D.bcF, D and D.bcT, D and D.bcI
    if guid then
        local l = D and D.gc and D.gc[guid]
        F, T, I = l and l.F, l and l.T, l and l.I
    end
    local i = F and fig.shown and fig.under and FO and FO.CastIn(F, T, t) or 0
    if i == 0 or (not guid or guid == L.mainGuid) and L.bossDied and t >= L.bossDied then
        ShowRing(fig, false)
        fig.tipOn, fig.bossCast = false, nil
        return
    end
    local from, to, id = F[i], T[i], I[i]
    local share = to > from and min(1, (t - from) / (to - from)) or 1
    PrepRing(fig, id, share, max(0, to - t), "sem.rep.cast", true, fig.under - GAP)
    PrepRingText(fig, scene, BossTarget(L.arrows and L.arrows.boss, id, from, to + 0.5), nil, false, true)
    ShowRing(fig, true)
    local r, x, y = (fig.crD or 0) / 2, (fig.sx or 0) + (fig.crX or 0), -(fig.sy or 0) + (fig.crY or 0)
    fig.tipX1, fig.tipX2, fig.tipY1, fig.tipY2, fig.tipId, fig.tipOn = x - r, x + r, y - r, y + r, id, true
    fig.bossCast = id
end
local function PlaceBodies(scene, t, boss, afigs)
    local L = scene.layers
    local many = L ~= nil and L.bodies ~= nil and #L.bodies > 0
    if boss then
        if many and boss.shown then
            boss.nick = BossShort(scene.bossName) or scene.bossName
            PrepNick(boss, false)
            ShowNick(boss, true)
        else
            boss.nick = nil
            ShowNick(boss, false)
        end
    end
    for j = 1, afigs and #afigs or 0 do
        local fig = afigs[j]
        local a = fig.shown and fig.ccAdd
        if a and a.own then
            fig.nick = BossShort(a.npc) or a.name
            PrepNick(fig, false)
            ShowNick(fig, true)
            PlaceBossCast(scene, t, fig, a.guid)
        elseif fig.nick then
            fig.nick = nil
            ShowNick(fig, false)
            ShowRing(fig, false)
        end
    end
end
function V.CastRing()
    return Saved().castView ~= "bar"
end
function V.SetCastRing(on)
    Saved().castView = (not on) and "bar" or nil
end
function V.CastName()
    return Saved().castName == true
end
function V.SetCastName(on)
    Saved().castName = on and true or nil
end
local function LaneAt(lane, t)
    if not lane then return nil end
    local i = RU.Seek(lane.F, lane.ui or 1, t)
    if i == 0 then return nil end
    lane.ui = i
    if t < lane.T[i] then return lane.G[i] end
    return nil
end
local function PrepActionFor(fig, scene, data, k, t, focus, act, top)
    local ar = scene.layers and scene.layers.arrows
    local rec, p, left = RU.CastAt(data.casts[fig.name], t)
    fig.cbRec = act and rec or nil
    fig.wCast, fig.wTarget, fig.wSide, fig.wRing, fig.wAim = false, false, false, false, false
    local ring = V.CastRing()
    local amt
    local ins = act and data.inst and data.inst[fig.name]
    local jOn, jOff = 0, 0
    local j = ins and RU.InstAt(ins, t) or 0
    while j > 0 and t - ins.T[j] < RU.GCD_LIFE and (jOn == 0 or jOff == 0) do
        if ins.O and ins.O[j] then
            if jOff == 0 then jOff = j end
        elseif jOn == 0 then
            jOn = j
        end
        j = j - 1
    end
    local targets = ar and ar.instTargets and ar.instTargets[k]
    local rowTop = top
    local targetTop = rowTop - max(1, Px(CB_H)) - GAP
    local target
    if rec and act then
        local cut = rec.cut and t >= rec.stop
        local token = cut and "sem.rep.castCut" or rec.chan and "sem.rep.castChan" or "sem.rep.cast"
        local share = cut and 1 or rec.chan and 1 - p or p
        if ring then
            PrepRing(fig, rec.id, share, left, token, focus, rowTop)
        else
            PrepAction(fig, rec.id, share, left, token, rowTop)
        end
        if not cut then
            local landed = ar and ar.castTargets and ar.castTargets[rec]
            target = landed or rec.aim
            amt = landed and ar.castAmt and ar.castAmt[rec] or nil
        end
        fig.wCast = true
    elseif jOn > 0 then
        left = RU.GCD_LIFE - (t - ins.T[jOn])
        if ring then
            PrepRing(fig, ins.R[jOn], left / RU.GCD_LIFE, left, "sem.rep.gcd", focus, rowTop)
        else
            PrepAction(fig, ins.R[jOn], left / RU.GCD_LIFE, left, "sem.rep.gcd", rowTop)
        end
        target = targets and targets[jOn]
        fig.wCast = true
    elseif jOff > 0 then
        left = RU.GCD_LIFE - (t - ins.T[jOff])
        if ring then
            PrepRing(fig, ins.R[jOff], 1, left, "sem.rep.gcd", focus, rowTop)
        else
            PrepAction(fig, ins.R[jOff], 1, left, "sem.rep.gcd", rowTop, true)
        end
        target = targets and targets[jOff]
        fig.wCast, jOff = true, 0
    end
    if jOff > 0 and fig.wCast and not ring and ins.R[jOff] ~= fig.cbId then
        if fig.cbSideId ~= ins.R[jOff] then
            fig.cbSideId = ins.R[jOff]
            Kit.Icon.Spell(fig.cbSide, fig.cbSideId)
        end
        fig.wSide = true
    end
    if ring and fig.wCast then
        PrepRingText(fig, scene, target, amt, type(target) == "number" and target > 0, focus)
    elseif fig.wCast and PrepTarget(fig, scene, target, ring and top or targetTop, focus, amt,
        type(target) == "number" and target > 0) then
        fig.wTarget = true
    end
    if focus then
        local sel = rec and rec.aim
        if sel == nil or sel == "" then sel = LaneAt(ar and ar.lanes and ar.lanes[k], t) end
        fig.wAim = PrepAim(fig, scene, sel)
    end
end
function V.CastsAll()
    return Saved().castsAll ~= false
end
function V.SetCastsAll(on)
    if on then Saved().castsAll = nil else Saved().castsAll = false end
end
function V.SetRule(rule)
    st.casts = rule and rule.casts or nil
    st.mana = rule and rule.mana or nil
end
function V.CastShown(role, mine)
    if mine then return true end
    if st.casts then return role == st.casts end
    return V.CastsAll()
end
local function Free(k, x1, x2, y1, y2)
    for i = 1, nRect do
        if RO[i] ~= k and x1 < RX2[i] + PAD and x2 + PAD > RX1[i] and y1 < RY2[i] + PAD and y2 + PAD > RY1[i] then
            return false
        end
    end
    return true
end
local function Take(k, kind, x1, x2, y1, y2)
    if x1 < -st.hw or x2 > st.hw or y1 < -st.hh or y2 > st.hh then return false end
    if not Free(k, x1, x2, y1, y2) then return false end
    nRect = nRect + 1
    RX1[nRect], RX2[nRect], RY1[nRect], RY2[nRect], RO[nRect], RK[nRect] = x1, x2, y1, y2, k, kind
    return true
end
local function Settle(fig, k, part)
    local cx, cy = fig.sx or 0, -(fig.sy or 0)
    if part == 1 then
        if not fig.wNick then return end
        local w, h = fig.nkTW or 0, fig.nkH or fig.nkS or 0
        local below = (h - (fig.nkS or 0)) / 2
        local b1 = fig.aTomb and cy + fig.aTombY - PAD
        local b2 = b1 and b1 + (fig.tbH or 0) + PAD * 2
        for step = 0, NICK_TRIES do
            local y = cy + fig.nkY - below + step * (h + PAD + 1)
            if not (b1 and y < b2 and y + h > b1) and Take(k, 1, cx - w / 2, cx + w / 2, y, y + h) then
                fig.aNick, fig.aNickUp = true, step * (h + PAD + 1)
                return
            end
        end
    elseif part == 2 then
        if not fig.wMana then return end
        local top = cy + fig.under - GAP
        local w = fig.mpW or 0
        fig.aMana = Take(k, 2, cx - w / 2, cx + w / 2, top - (fig.mpH or 0), top)
    elseif part == 3 then
        if not fig.wCast then return end
        if fig.wRing then
            local r, x, y = (fig.crD or 0) / 2, cx + (fig.crX or 0), cy + (fig.crY or 0)
            local tw = (fig.crTextW or 0) > 0 and RING_GAP + fig.crTextW or 0
            local th = max(r, fig.crTH or 0)
            fig.aCast = Take(k, 3, x - r, x + r + tw, y - th, y + th)
            fig.tipX1, fig.tipX2, fig.tipY1, fig.tipY2, fig.tipId = x - r, x + r, y - r, y + r, fig.crId
            return
        end
        local icon, w, row = fig.cbIconW or 0, fig.cbW or 0, fig.cbRow or 0
        local mid = cx + (icon + GAP) / 2
        local y = cy + fig.cbY
        local right = fig.cbBare and mid - w / 2 - GAP or mid + w / 2 + (fig.wSide and GAP + icon or 0)
        local x1 = mid - w / 2 - GAP - icon
        fig.aCast = Take(k, 3, x1, right, y - row / 2, y + row / 2)
        fig.tipX1, fig.tipX2, fig.tipY1, fig.tipY2, fig.tipId = x1, x1 + icon, y - row / 2, y + row / 2, fig.cbId
    elseif part == 6 then
        if not fig.wTomb then return end
        local h = fig.nkH or fig.nkS or 0
        local base = cy + (fig.nkY or 0) - (h - (fig.nkS or 0)) / 2 + (fig.aNickUp or 0) + h + PAD + 1
        local x1, th = cx - (fig.uw or 0) / 2, fig.tbH or 0
        for step = 0, NICK_TRIES do
            local y = base + step * (th + PAD + 1)
            if Take(k, 6, x1, x1 + (fig.tbW or 0), y, y + th) then
                fig.aTomb, fig.aTombY = true, y - cy
                return
            end
        end
    elseif part == 5 and fig.wTarget and (not fig.wCast or fig.aCast) then
        local w = fig.cbTargetTW or 0
        local top = cy + fig.cbTargetY
        fig.aTarget = Take(k, 5, cx - w / 2, cx + w / 2, top - (fig.cbTargetS or 0), top)
    elseif part == 7 and fig.wAim then
        local w, h = fig.caTW or 0, fig.caS or 0
        local nh = fig.nkH or fig.nkS or 0
        local base = fig.aNick and cy + (fig.nkY or 0) - (nh - (fig.nkS or 0)) / 2 + (fig.aNickUp or 0) + nh + PAD + 1
            or cy + (fig.top or 0)
        if fig.aTomb then base = max(base, cy + fig.aTombY + (fig.tbH or 0) + PAD + 1) end
        for step = 0, NICK_TRIES do
            local y = base + step * (h + PAD + 1)
            if Take(k, 7, cx - w / 2, cx + w / 2, y, y + h) then
                fig.aAim, fig.aAimY = true, y - cy
                return
            end
        end
    end
end
local function Apply(fig)
    if fig.aNick and fig.nkLift ~= fig.aNickUp then
        fig.nkLift = fig.aNickUp
        fig.nkFs:ClearAllPoints()
        fig.nkFs:SetPoint("BOTTOM", fig, "CENTER", fig.nkShift, fig.nkY + fig.nkLift)
    end
    ShowNick(fig, fig.aNick)
    ShowMana(fig, fig.aMana)
    ShowAction(fig, fig.aCast and not fig.wRing)
    ShowRing(fig, fig.aCast and fig.wRing == true)
    ShowTarget(fig, fig.aTarget)
    if fig.aAim then PlaceAim(fig) end
    ShowAim(fig, fig.aAim)
    fig.tipOn = fig.aCast
    local TV = ns.ReplayTombView
    if TV and (fig.wTomb or fig.tbOn) then TV.Show(fig, fig.aTomb, fig.aTombY) end
    return (fig.wTomb and not fig.aTomb and 1 or 0) + (fig.wNick and not fig.aNick and 1 or 0) + (fig.wMana and not fig.aMana and 1 or 0)
        + (fig.wCast and not fig.aCast and 1 or 0)
        + (fig.wTarget and not fig.aTarget and 1 or 0) + (fig.wAim and not fig.aAim and 1 or 0)
end
local function Before(figs, a, b)
    local fa, fb = figs[a], figs[b]
    local pa = fa.name == st.focus and 2 or fa.role == "tank" and 1 or 0
    local pb = fb.name == st.focus and 2 or fb.role == "tank" and 1 or 0
    if pa ~= pb then return pa > pb end
    return (fa.sy or 0) > (fb.sy or 0)
end
function V.Place(scene, t, figs, n, zoom, cam, afigs)
    st.k = V.Scale(zoom or 1)
    st.hw, st.hh = cam and cam.w / 2 or math.huge, cam and cam.h / 2 or math.huge
    local data = st.data
    local all = V.CastsAll()
    local shown, casting, rage = 0, 0, 0
    local m = 0
    local TV = ns.ReplayTombView
    for k = 1, n do
        local fig = figs[k]
        local s = scene.states[k]
        local alive = data and fig.shown and fig.under and not (s and s.dead)
        local focus = fig.name == st.focus
        fig.wNick, fig.wMana, fig.wCast, fig.wTarget = false, false, false, false
        fig.wRing, fig.wAim = false, false
        local hush = quiet[k] == true
        if hush then alive = false end
        if fig.shown and fig.icon and not hush then
            PrepNick(fig, focus)
            fig.wNick = true
        end
        fig.wTomb = TV and fig.shown and TV.Want(scene, fig, k, t) or false
        local mn = alive and data.mana[fig.name]
        ns.ReplayFigs.SplitMana(fig, mn and RU.ManaAt(mn, t) or nil)
        if alive then
            local veh = data.vpow and RU.ManaAt(data.vpow[fig.name], t)
            local mn = not veh and not fig.splitWant and (focus or st.mana ~= "heal" or fig.role == st.mana)
                and data.mana[fig.name]
            local v = veh or (mn and RU.ManaAt(mn, t))
            local top = fig.under - GAP - max(1, Px(focus and BIG_H or BAR_H)) - GAP
            if v then
                PrepMana(fig, v, focus, veh and "sem.rep.rage" or "sem.rep.mana")
                fig.wMana = true
                if veh then rage = rage + 1 else shown = shown + 1 end
            end
            local act = focus or (st.casts and fig.role == st.casts) or (not st.casts and all)
            PrepActionFor(fig, scene, data, k, t, focus, act, top)
            if fig.wCast then casting = casting + 1 end
        else
            fig.cbRec = nil
        end
        if fig.shown then
            m = m + 1
            order[m] = k
        else
            ShowNick(fig, false)
            ShowMana(fig, false)
            ShowAction(fig, false)
            ShowTarget(fig, false)
            ShowRing(fig, false)
            ShowAim(fig, false)
            fig.tipOn = false
            if TV and fig.tbOn then TV.Show(fig, false) end
        end
    end
    for i = m + 1, #order do order[i] = nil end
    for i = 2, m do
        local v = order[i]
        local j = i - 1
        while j >= 1 and Before(figs, v, order[j]) do
            order[j + 1] = order[j]
            j = j - 1
        end
        order[j + 1] = v
    end
    nRect = 0
    local hidden = 0
    local first = m > 0 and figs[order[1]].name == st.focus and 1 or 0
    for i = 1, m do
        local fig = figs[order[i]]
        fig.aNick, fig.aMana, fig.aCast, fig.aTarget, fig.aNickUp = false, false, false, false, 0
        fig.aAim = false
        fig.aTomb, fig.aTombY = false, nil
    end
    if first == 1 then
        for p = 1, #PARTS do Settle(figs[order[1]], order[1], PARTS[p]) end
    end
    for p = 1, #PARTS do
        for i = first + 1, m do Settle(figs[order[i]], order[i], PARTS[p]) end
    end
    for i = 1, m do hidden = hidden + Apply(figs[order[i]]) end
    PlaceBossCast(scene, t, figs[n + 1], scene.layers and scene.layers.mainGuid)
    PlaceBodies(scene, t, figs[n + 1], afigs)
    V.stats.mana, V.stats.casts, V.stats.rage, V.stats.hidden = shown, casting, rage, hidden
end
local tip = {}
function V.Hover(figs, n, mx, my)
    local best
    for k = 1, mx and n + 1 or 0 do
        local fig = figs[k]
        if fig and fig.shown and fig.tipOn and fig.tipId then
            local y = -my
            if mx >= fig.tipX1 - PAD and mx <= fig.tipX2 + PAD and y >= fig.tipY1 - PAD and y <= fig.tipY2 + PAD then
                best = fig
                break
            end
        end
    end
    if not best then
        if tip.fig then
            tip.fig, tip.id = nil, nil
            Kit.Tip.Hide()
        end
        return false
    end
    if tip.fig ~= best or tip.id ~= best.tipId then
        tip.fig, tip.id = best, best.tipId
        local lines = Kit.Tip.SpellLines(best.tipId)
        if lines then
            Kit.Tip.ShowRight(best, lines, ns.SpellIcon(best.tipId))
        else
            Kit.Tip.Hide()
        end
    end
    return true
end
function V.Nick(fig)
    return fig and fig.nkOn and fig.nkTxt or nil
end
function V.Rects()
    local out = {}
    for i = 1, nRect do out[i] = { RX1[i], RX2[i], RY1[i], RY2[i], RO[i], RK[i] } end
    return out
end
function V.Probe(fig)
    local cast = fig.wCast and fig.cbRec or nil
    local bar = fig.wCast and not fig.wRing
    return { mana = fig.wMana and fig.mpQ or nil, big = fig.wMana and fig.mpBigNow == true or false,
             w = fig.wMana and fig.mpW or nil, h = fig.wMana and fig.mpH or nil, pct = fig.mpTxt,
             bar = fig.wMana and fig.mpTok or nil,
             cast = cast, fill = bar and fig.cbQ or nil,
             actionW = bar and (fig.cbW + fig.cbIconW + GAP) or nil,
             bare = bar and fig.cbBare or nil, side = fig.wSide and fig.cbSideId or nil,
             tone = fig.wCast and (fig.wRing and fig.crTok or fig.cbTok) or nil,
             id = fig.wCast and (fig.wRing and fig.crId or fig.cbId) or nil,
             left = bar and not fig.cbBare and fig.cbTxt or nil,
             target = fig.wTarget and fig.cbTargetText or nil,
             ring = fig.wRing and fig.crTxt or nil, ringTarget = fig.wRing and fig.crTgtTxt or nil,
             ringAmt = fig.wRing and fig.crAmtTxt or nil, aim = fig.wAim and fig.caTxt or nil,
             ringName = fig.wRing and fig.crNameTxt or nil,
             name = bar and fig.cbNamed and fig.cbNameOn and fig.cbNameId == fig.cbId and ns.SpellName(fig.cbId) or nil,
             bossCast = fig.bossCast, bossRing = fig.bossCast and fig.crOn and fig.crTxt or nil,
             bossTarget = fig.bossCast and fig.crTgtTxt or nil,
             nick = fig.wNick and fig.nkTxt or nil, nickW = fig.wNick and fig.nkW or nil,
             nickSize = fig.wNick and fig.nkSize or nil, role = fig.wNick and fig.nkRoleOn or nil,
             timeSize = fig.cbTimeSize, targetSize = fig.cbTargetSize, k = st.k,
             shown = { nick = fig.nkOn or false, mana = fig.mpOn or false, cast = fig.cbOn or fig.crOn or false,
                       target = fig.cbTargetOn or false, aim = fig.caOn or false },
             inst = 0 }
end
