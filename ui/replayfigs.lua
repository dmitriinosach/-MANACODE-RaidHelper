local ADDON, ns = ...
local format = string.format
local floor = math.floor
local ceil = math.ceil
local max = math.max
local min = math.min
local abs = math.abs
local sqrt = math.sqrt
local exp = math.exp
local ART = "Interface\\AddOns\\" .. ADDON .. "\\art\\replay\\"
local WHITE = "Interface\\Buttons\\WHITE8X8"
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local SIDE_TEX = ART .. "chip_side"
local ARC_TEX = ART .. "hparc"
local HALF_TEX = ART .. "hphalf"
local SPLIT_TRACK = "sem.rep.splitTrack"
local RES = {
    [128] = { ring = ART .. "ring128", disc = ART .. "disc128", share = 0.035 },
    [256] = { ring = ART .. "ring256", disc = ART .. "disc256", share = 0.0325 },
}
local ARC_N = 32
local ARC_COLS = 8
local ARC_W = 1024
local ARC_H = 512
local ARC_F = 128
local ARC_IN = 2.5
local ARC_SHARE = 10 / (ARC_F - 2 * ARC_IN)
local ARC_EDGE = 1.5 / (ARC_F - 2 * ARC_IN)
local TRAIL_A = 0.3
local HP_Q = 64
local HP_RATE = 10
local HP_EPS = 0.004
local CHIP_MIN = 0.15
local BIG_PX = 48
local EDGE = 1.5
local TUCK = 1
local DISC = 22
local BOSS_K = 1.5
local CHIP_H = 11
local BOSS_BASE = 2
local BOSS_TALL = 2.5
local ADD_BASE = 1.2
local VOL_BOSS_UP = 14
local VOL_ADD_UP = 7
local DROP_K = 1.08
local CHIP_DROP_K = 1.2
local CHIP_DROP_X = 0.12
local VOL_ICON = 18
local VOL_SHADOW = 22
local VOL_LIFT = 9
local VOL_PAD = 4
local VOL_DEAD_K = 0.5
local PLATE_A = 0.9
local DOT = 11
local DOT_X = -1
local DOT_Y = 2
local SIDE_H = 256
local SIDE_BASE = SIDE_H - 2 - 62 * 0.55
local SIDE_RY = 62 * 0.55
local SIDE_TOP = 1
local SIDE_BOTTOM = SIDE_H - 2
local SIDE_RX = 62 / 64
local CROWD_A = 0.8
local CROWD_OVER = 0.7
local KINDS = { "disc", "chip", "vol" }
local NEXT = { disc = "chip", chip = "vol", vol = "disc" }
local ROLE_TOKEN = { tank = "sem.rep.tank", heal = "sem.rep.heal", boss = "sem.lane.boss", add = "sem.rep.add" }
local ADD_FIT = 0.74
local SKULL_K = 0.45
local SKULL_IN = (1 - math.sqrt(0.5)) / 2
local ADD_TOKEN = "sem.rep.add"
local DD_TOKEN = "sem.rep.dd"
local DD_ARC = "sem.rep.ddHp"
local PCT_SIZE = 10
local PCT_H = 11
local PCT_BIG_SIZE = 13
local PCT_BIG_H = 14
local PCT_GAP = 1
local GROW_K = 1.15
local MC_K = 1.3
local MC_BODY = "sem.rep.mcBody"
local MC_DISC = 1.3
local GROW_TIME = 0.2
local PALE_ICON = "sem.rep.pale"
local function Red(fig)
    return fig.mcOn or fig.rage or false
end
local Figs = { KINDS = KINDS, ARC_N = ARC_N, ARC_TEX = ARC_TEX }
ns.ReplayFigs = Figs
local Kit = ns.Kit
local RD = ns.ReplayDraw
local st = { kind = "chip", hp = true, hpSaved = true, big = false, arcOk = true, px = 1, split = true, halfOk = true }
local Saved = RD.Saved
function Figs.Kind()
    return st.kind
end
function Figs.HpOn()
    return Saved().figHp ~= false
end
local function UpdateButton()
    if Figs.onChange then Figs.onChange(st.kind) end
end
function Figs.Load()
    local v = Saved().figs
    local was = st.kind
    st.kind = NEXT[v] and v or "chip"
    st.hpSaved = Figs.HpOn()
    st.split = Saved().ring ~= "plain"
    st.hp = st.hpSaved or st.big
    UpdateButton()
    if was ~= st.kind and Figs.Refresh then Figs.Refresh() end
end
local function NoHp(fig)
    return (fig.isBoss and not fig.bossHp) or (fig.isAdd and not fig.addHp) or false
end
local function Split(fig)
    return st.split and st.arcOk and st.halfOk and st.kind ~= "vol" and not fig.isBoss and not fig.isAdd
end
function Figs.SplitOn()
    return Saved().ring ~= "plain"
end
function Figs.SetSplit(on)
    st.split = on and true or false
    Saved().ring = (not st.split) and "plain" or nil
    if Figs.Refresh then Figs.Refresh() end
end
local function HalfFrame(tex, f, flip)
    local col = (f - 1) % ARC_COLS
    local row = floor((f - 1) / ARC_COLS)
    local l, r = (col * ARC_F + ARC_IN) / ARC_W, ((col + 1) * ARC_F - ARC_IN) / ARC_W
    local t, b = (row * ARC_F + ARC_IN) / ARC_H, ((row + 1) * ARC_F - ARC_IN) / ARC_H
    if flip then tex:SetTexCoord(r, l, t, b) else tex:SetTexCoord(l, r, t, b) end
end
function Figs.SplitMana(fig, v)
    if not fig.mpHalf then return end
    local f = v and v > 0 and Figs.ArcOf(v) or 0
    if fig.mpF == f then return end
    fig.mpF = f
    if f > 0 then HalfFrame(fig.mpHalf, f, true) end
end
local function Arc(fig)
    return st.hp and st.arcOk and not NoHp(fig) and st.kind ~= "chip"
end
function Figs.ArcOk()
    return st.arcOk
end
local function Plate(fig)
    local tok = fig.rimOver or (Red(fig) and MC_BODY)
    if tok then
        Kit.Hue(fig.side, tok)
    else
        fig.side:SetVertexColor(fig.cr, fig.cg, fig.cb, PLATE_A)
    end
end
function Figs.Rim(fig, over)
    if over ~= nil then fig.rimOver = over or nil end
    local mc = Red(fig)
    if fig.mcPaint ~= mc then fig.mcPaint, fig.sQ = mc, nil end
    local tok = fig.rimOver or (mc and "sem.rep.mc") or (fig.dusk and "sem.rep.duskRim") or fig.rimTok
    if tok == DD_TOKEN and Arc(fig) then tok = DD_ARC end
    if tok == fig.rimTok and Split(fig) then tok = SPLIT_TRACK end
    fig.rimNow = tok
    Kit.Hue(fig.ring, tok)
    local _, _, _, a = Kit.Color(tok)
    Kit.Hue(fig.trail, tok, a * TRAIL_A)
    if st.kind == "vol" and fig.cr then Plate(fig) end
end
local function RefreshList(figs)
    for k = 1, #figs do
        local fig = figs[k]
        fig.sQ = nil
        fig.alpha = nil
        fig.pctN = nil
        if fig.pct then fig.pct:SetFontObject(st.big and Figs.PctBigFont() or Figs.PctFont()) end
        if fig.rimTok then Figs.Rim(fig) end
    end
end
local function Refresh()
    if st.figs then RefreshList(st.figs) end
    if st.adds then RefreshList(st.adds) end
    if ns.ReplayIso and ns.ReplayIso.Wake then ns.ReplayIso.Wake() end
end
Figs.Refresh = Refresh
function Figs.SetKind(kind)
    st.kind = NEXT[kind] and kind or "chip"
    Saved().figs = st.kind
    Refresh()
    UpdateButton()
end
function Figs.SetHp(on)
    st.hpSaved = on and true or false
    Saved().figHp = st.hpSaved
    st.hp = st.hpSaved or st.big
    Refresh()
end
function Figs.SetBig(on)
    on = on and true or false
    if st.big == on then return end
    st.big = on
    st.hp = st.hpSaved or on
    Refresh()
end
function Figs.Big()
    return st.big
end
function Figs.BindAdds(adds)
    st.adds = adds
end
function Figs.Bind(figs, view)
    st.figs = figs
    st.px = view.GetEffectiveScale and view:GetEffectiveScale() or 1
    if type(st.px) ~= "number" or st.px <= 0 then st.px = 1 end
end
local function ArcFrame(tex, f)
    local col = (f - 1) % ARC_COLS
    local row = floor((f - 1) / ARC_COLS)
    tex:SetTexCoord((col * ARC_F + ARC_IN) / ARC_W, ((col + 1) * ARC_F - ARC_IN) / ARC_W,
        (row * ARC_F + ARC_IN) / ARC_H, ((row + 1) * ARC_F - ARC_IN) / ARC_H)
end
Figs.ArcFrame = ArcFrame
function Figs.ArcOf(hp)
    return max(1, min(ARC_N, ceil(hp * ARC_N - 1e-6)))
end
local pctFont
local function PctFont()
    if pctFont then return pctFont end
    pctFont = CreateFont("HTP_FailWatchFigPct")
    pctFont:SetFontObject(GameFontHighlightSmall)
    local path = GameFontHighlightSmall:GetFont()
    if path then pctFont:SetFont(path, PCT_SIZE, "OUTLINE") end
    return pctFont
end
Figs.PctFont = PctFont
local pctBig
function Figs.PctBigFont()
    if pctBig then return pctBig end
    pctBig = CreateFont("HTP_FailWatchFigPctBig")
    pctBig:SetFontObject(GameFontHighlightSmall)
    local path = GameFontHighlightSmall:GetFont()
    if path then pctBig:SetFont(path, PCT_BIG_SIZE, "OUTLINE") end
    return pctBig
end
Figs.PCT_H = PCT_H
Figs.TRAIL_A = TRAIL_A
function Figs.Build(fig)
    fig.shadow = fig:CreateTexture(nil, "BACKGROUND")
    fig.side = fig:CreateTexture(nil, "BORDER")
    fig.side:SetTexture(SIDE_TEX)
    fig.side:Hide()
    fig.trail = fig:CreateTexture(nil, "BORDER")
    st.arcOk = fig.trail:SetTexture(ARC_TEX) and true or false
    ArcFrame(fig.trail, ARC_N)
    fig.ring = fig:CreateTexture(nil, "ARTWORK")
    fig.trail:SetAllPoints(fig.ring)
    fig.trail:Hide()
    fig.hpHalf = fig:CreateTexture(nil, "OVERLAY")
    st.halfOk = fig.hpHalf:SetTexture(HALF_TEX) and true or false
    fig.hpHalf:SetAllPoints(fig.ring)
    Kit.Hue(fig.hpHalf, "sem.rep.splitHp")
    fig.hpHalf:Hide()
    fig.mpHalf = fig:CreateTexture(nil, "OVERLAY")
    fig.mpHalf:SetTexture(HALF_TEX)
    fig.mpHalf:SetAllPoints(fig.ring)
    Kit.Hue(fig.mpHalf, "sem.rep.splitMana")
    fig.mpHalf:Hide()
    fig.icon = fig:CreateTexture(nil, "ARTWORK")
    ns.ReplayShield.Build(fig)
    fig.dot = fig:CreateTexture(nil, "OVERLAY")
    fig.dot:Hide()
    fig.pct = fig:CreateFontString(nil, "OVERLAY")
    fig.pct:SetFontObject(st.big and Figs.PctBigFont() or PctFont())
    fig.pct:SetJustifyH("CENTER")
    Kit.Text(fig.pct, "sem.rep.pct")
    fig.pct:Hide()
    fig.rimTok = DD_TOKEN
end
function Figs.Face(boss)
    local icon = boss and ns.encFaces and ns.encFaces[boss]
    if not icon then return nil end
    return ART .. "face\\" .. string.lower(icon:match("([^\\]+)$"))
end
function Figs.Config(fig, class, role)
    if role ~= "boss" then fig.face = nil end
    fig.clsTok = class
    fig.role = role or "dd"
    fig.rimTok = ROLE_TOKEN[role or ""] or DD_TOKEN
    fig.res, fig.skin, fig.hpNow, fig.hpQ = nil, nil, nil, nil
    fig.pctN, fig.growK, fig.rage, fig.pale = nil, nil, nil, nil
    ns.ReplayShield.Reset(fig)
    Figs.Rim(fig)
end
function Figs.ConfigAdd(fig, icon, hasHp, rim)
    if not fig.isAdd then
        fig.isAdd, fig.isBoss, fig.name = true, false, ""
        fig.cr, fig.cg, fig.cb = Kit.Color(ADD_TOKEN)
        Figs.Config(fig, nil, "add")
        fig.addRim = nil
    end
    rim = rim or false
    if fig.addRim ~= rim then
        fig.addRim = rim
        fig.rimTok = rim or ROLE_TOKEN.add
        fig.sQ = nil
        Figs.Rim(fig)
    end
    if fig.addIcon ~= icon then
        fig.addIcon, fig.skin, fig.sQ = icon, nil, nil
    end
    hasHp = hasHp == true
    if fig.addHp ~= hasHp then
        fig.addHp, fig.sQ, fig.hpNow = hasHp, nil, nil
    end
end
function Figs.Grow(fig, elapsed)
    local want = Red(fig) and MC_K or fig.grow and GROW_K or 1
    local k = fig.growK or 1
    if k == want then return k end
    local step = (max(want, k) - 1) / GROW_TIME * max(0, elapsed or 0)
    if k < want then k = min(want, k + step) else k = max(want, k - step) end
    fig.growK = k
    return k
end
local function BadgesOver(fig, up)
    local bd = fig.bdBase
    if not bd or fig.pctUp == up then return end
    fig.pctUp = up
    bd:ClearAllPoints()
    if up then
        bd:SetPoint("BOTTOM", fig.pct, "TOP", 0, PCT_GAP)
    else
        bd:SetPoint("BOTTOM", fig.icon, "TOP", 0, 0)
    end
end
local function AddHpFill(fig)
    if not fig.addHpFill then return end
    local w = fig.addHpW * (fig.pctN or 0) / 100
    if fig.addHpFillW ~= w then
        fig.addHpFillW = w
        fig.addHpFill:SetWidth(max(0.01, w))
    end
end
local function PlaceAddHp(fig)
    if not fig.addHpBg then
        local bg = fig:CreateTexture(nil, "ARTWORK")
        bg:SetTexture(WHITE)
        Kit.Tint(bg, "sem.rep.castBg")
        bg:SetHeight(4)
        fig.addHpBg = bg
        local fill = fig:CreateTexture(nil, "OVERLAY")
        fill:SetTexture(WHITE)
        Kit.Tint(fill, "sem.rep.addHp")
        fill:SetPoint("TOPLEFT", bg, "TOPLEFT", 0, 0)
        fill:SetPoint("BOTTOMLEFT", bg, "BOTTOMLEFT", 0, 0)
        fig.addHpFill = fill
        fig.pct:ClearAllPoints()
        fig.pct:SetPoint("LEFT", bg, "RIGHT", PCT_GAP, 0)
    end
    if fig.addHpW ~= fig.uw then
        fig.addHpW = fig.uw
        fig.addHpBg:SetWidth(fig.uw)
        AddHpFill(fig)
    end
    if fig.addHpY ~= fig.top then
        fig.addHpY = fig.top
        fig.addHpBg:ClearAllPoints()
        fig.addHpBg:SetPoint("BOTTOM", fig, "CENTER", 0, fig.top + PCT_GAP)
    end
end
local function PlacePct(fig, y, cap)
    fig.pctWant = st.hp and not NoHp(fig)
    if not fig.pctWant then
        BadgesOver(fig, false)
        return
    end
    if fig.isAdd then
        PlaceAddHp(fig)
        return
    end
    local pct = fig.pct
    pct:ClearAllPoints()
    if cap then
        pct:SetPoint("CENTER", fig, "CENTER", 0, y)
    else
        pct:SetPoint("BOTTOM", fig, "CENTER", 0, y + PCT_GAP)
        fig.top = y + PCT_GAP + (st.big and PCT_BIG_H or PCT_H)
    end
    BadgesOver(fig, not cap)
end
local function Skin(fig)
    local kind = st.kind
    if fig.skin == kind then return end
    fig.skin = kind
    local vol = kind == "vol"
    local lead = fig.role == "tank" or fig.role == "heal"
    if fig.role == "boss" and fig.face then
        fig.icon:SetTexture(fig.face)
        fig.icon:SetTexCoord(0, 1, 0, 1)
        if not fig.skull then fig.skull = fig:CreateTexture(nil, "OVERLAY") end
        Kit.Icon.Mark(fig.skull, ns.replayFeed.glyphs.boss.mark)
    elseif fig.role == "boss" then
        Kit.Icon.Mark(fig.icon, ns.replayFeed.glyphs.boss.mark)
    elseif fig.isAdd then
        if type(fig.addIcon) == "number" then
            Kit.Icon.Spell(fig.icon, fig.addIcon)
        else
            fig.icon:SetTexture(fig.addIcon)
            fig.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        end
    elseif vol and lead then
        Kit.Icon.RoleBig(fig.icon, fig.role)
    elseif vol then
        Kit.Icon.Class(fig.icon, fig.clsTok)
    else
        Kit.Icon.ClassCircle(fig.icon, fig.clsTok)
    end
    fig.dotWant = vol and lead
    if fig.dotWant then Kit.Icon.ClassCircle(fig.dot, fig.clsTok) end
    fig.ring:SetDrawLayer(vol and "BORDER" or "ARTWORK")
    if vol then
        fig.shadow:SetTexture(CIRCLE)
        fig.shadow:SetTexCoord(0, 1, 0, 1)
    else
        fig.side:SetTexture(SIDE_TEX)
    end
    fig.res = nil
end
local function Res(fig, d)
    local res = d * st.px >= BIG_PX and 256 or 128
    local R = RES[res]
    if fig.res ~= res then
        fig.res = res
        fig.ringTex = nil
        if st.kind == "vol" then
            fig.side:SetTexture(R.disc)
            fig.side:SetTexCoord(0, 1, 0, 1)
        else
            fig.shadow:SetTexture(R.disc)
            fig.shadow:SetTexCoord(0, 1, 0, 1)
        end
    end
    return R
end
local function RingTex(fig, R, arc)
    if arc and fig.ringTex ~= ARC_TEX then
        if fig.ring:SetTexture(ARC_TEX) then
            fig.ringTex, fig.arcF = ARC_TEX, nil
            Kit.Hue(fig.ring, fig.rimNow or fig.rimTok)
        else
            st.arcOk, arc = false, nil
            fig.ringTex = nil
            Refresh()
        end
    end
    if arc then
        if fig.arcF ~= arc then
            fig.arcF = arc
            ArcFrame(fig.ring, arc)
        end
        return ARC_SHARE, ARC_EDGE
    end
    if fig.ringTex ~= R.ring then
        fig.ring:SetTexture(R.ring)
        fig.ring:SetTexCoord(0, 1, 0, 1)
        fig.ringTex, fig.arcF = R.ring, nil
        Kit.Hue(fig.ring, fig.rimNow or fig.rimTok)
    end
    return R.share, EDGE / fig.res
end
local function Put(tex, fig, w, h, x, y)
    tex:ClearAllPoints()
    tex:SetWidth(max(1, w))
    tex:SetHeight(max(1, h))
    tex:SetPoint("CENTER", fig, "CENTER", x, y)
end
local PING = { period = 1, k0 = 1.2, k1 = 3.4, a = 0.95 }
function Figs.Ping(fig, age)
    local tex = fig.ping
    if not age then
        if tex and fig.pingOn then
            fig.pingOn = false
            tex:Hide()
        end
        return
    end
    if not tex then
        tex = fig:CreateTexture(nil, "BACKGROUND")
        tex:SetTexture(ART .. "rim")
        Kit.Tint(tex, "sem.rep.focus")
        fig.ping = tex
    end
    local p = (age % PING.period) / PING.period
    local d = (fig.w or 0) * (PING.k0 + (PING.k1 - PING.k0) * p)
    Put(tex, fig, d, d * (fig.flat or 1), 0, 0)
    tex:SetAlpha(PING.a * (1 - p))
    if not fig.pingOn then
        fig.pingOn = true
        tex:Show()
    end
end
local function Column(tex, fig, w, flat, tall, lift)
    local ry = w / 2 * flat * SIDE_RX
    if tall < 1 or ry <= 0 then return false end
    local y0 = max(SIDE_TOP, SIDE_BASE - tall * SIDE_RY / ry)
    tex:ClearAllPoints()
    tex:SetWidth(w)
    tex:SetHeight(tall + ry)
    tex:SetPoint("TOP", fig, "CENTER", 0, tall + lift)
    tex:SetTexCoord(0, 1, y0 / SIDE_H, SIDE_BOTTOM / SIDE_H)
    return true
end
local function PlaceSide(fig, w, flat, tall, lift)
    fig.sideWant = Column(fig.side, fig, w, flat, tall, lift)
    if not fig.sideWant then return end
    if Red(fig) then
        Kit.Hue(fig.side, MC_BODY)
        return
    end
    local r, g, b = Kit.RGB("sem.rep.side")
    fig.side:SetVertexColor(fig.cr * r, fig.cg * g, fig.cb * b)
end
local function PlaceStand(fig, w, flat, tall, lift)
    if tall < 1 then
        fig.standWant = false
        return
    end
    if not fig.stand then
        fig.stand = fig:CreateTexture(nil, "BACKGROUND")
        fig.stand:SetTexture(SIDE_TEX)
        fig.stand:Hide()
        fig.standCap = fig:CreateTexture(nil, "BACKGROUND")
        fig.standCap:SetTexture(CIRCLE)
        fig.standCap:Hide()
    end
    fig.standWant = Column(fig.stand, fig, w, flat, tall, lift)
    if not fig.standWant then return end
    Kit.Hue(fig.stand, "sem.rep.stand")
    Put(fig.standCap, fig, w, w * flat, 0, tall + lift)
    Kit.Hue(fig.standCap, "sem.rep.standTop")
end
local function Dead(fig, inner, flat)
    Put(fig.icon, fig, inner, inner * flat, 0, 0)
    fig.skullWant = false
    if not fig.icon:SetDesaturated(true) then Kit.Hue(fig.icon, "sem.rep.gone") end
    fig.top, fig.hy, fig.under = inner * flat / 2, 0, nil
    fig.pctWant = false
    BadgesOver(fig, false)
end
local function PlaceSkull(fig, size, h)
    fig.skullWant = fig.skull ~= nil and fig.face ~= nil
    if not fig.skullWant then return end
    local s = size * SKULL_K
    fig.skull:ClearAllPoints()
    fig.skull:SetWidth(max(1, s))
    fig.skull:SetHeight(max(1, s))
    fig.skull:SetPoint("CENTER", fig.icon, "TOPRIGHT", -size * SKULL_IN, -(h or size) * SKULL_IN)
end
local function Alive(fig)
    fig.icon:SetDesaturated(false)
    Kit.Hue(fig.icon, Red(fig) and "sem.rep.mcIcon" or fig.pale and PALE_ICON or fig.dusk and "sem.rep.dusk" or "sem.rep.icon")
end
function Figs.Pale(fig, on)
    on = on and true or false
    if (fig.pale or false) == on then return end
    fig.pale = on
    fig.sQ = nil
end
function Figs.Rage(fig, on)
    on = on and true or false
    if (fig.rage or false) == on then return end
    fig.rage = on
    Figs.Rim(fig)
end
function Figs.Dusk(fig, on)
    on = on and true or false
    if (fig.dusk or false) == on then return end
    fig.dusk = on
    fig.sQ = nil
    if fig.rimTok then Figs.Rim(fig) end
end
function Figs.Ghost(fig, on)
    on = on and true or false
    if (fig.ghost or false) == on then return end
    fig.ghost = on
    if on and not fig.ask then
        fig.ask = fig:CreateFontString(nil, "OVERLAY")
        fig.ask:SetFontObject(PctFont())
        fig.ask:SetJustifyH("CENTER")
        fig.ask:SetPoint("CENTER", fig.icon, "CENTER", 0, 0)
        fig.ask:SetText("?")
        Kit.Text(fig.ask, "sem.rep.ghost")
        fig.ask:Hide()
        fig.askOn = false
    end
    local want = on and fig.iconOn == true
    if fig.askOn ~= want then
        fig.askOn = want
        if want then fig.ask:Show() else fig.ask:Hide() end
    end
end
local function DrawVol(fig, dead, scale, flat, lift, hp)
    local sw = VOL_SHADOW * scale
    local sh = max(2, sw * flat)
    fig:SetWidth(sw)
    fig:SetHeight(sh)
    fig.w, fig.flat, fig.ringFlat, fig.tall, fig.standWant = sw, flat, 1, 0, false
    Put(fig.shadow, fig, sw, sh, 0, 0)
    Kit.Hue(fig.shadow, "sem.rep.drop")
    local ic = VOL_ICON * scale * (fig.isBoss and BOSS_K or 1)
    fig.ringWant, fig.sideWant, fig.trailWant, fig.dotNow = false, false, false, fig.dotWant
    if dead then
        Dead(fig, ic, VOL_DEAD_K)
        if fig.dotWant then Put(fig.dot, fig, DOT, DOT, ic / 2 + DOT_X, -ic * VOL_DEAD_K / 2 + DOT_Y) end
        return
    end
    local y0 = (VOL_LIFT + lift + (fig.isBoss and VOL_BOSS_UP or fig.isAdd and VOL_ADD_UP or 0)) * scale
    local cy = y0 + ic / 2
    Put(fig.icon, fig, ic, ic, 0, cy)
    PlaceSkull(fig, ic)
    Alive(fig)
    local plate = ic + VOL_PAD
    local R = Res(fig, plate)
    Put(fig.side, fig, plate, plate, 0, cy)
    Plate(fig)
    fig.sideWant, fig.pw = true, plate
    if fig.dotWant then Put(fig.dot, fig, DOT, DOT, ic / 2 + DOT_X, y0 + DOT_Y) end
    local top = y0 + ic
    local arc = Arc(fig) and Figs.ArcOf(hp) or nil
    if arc then
        local share, edge = RingTex(fig, R, arc)
        if fig.ringTex == ARC_TEX then
            local D = (plate - 2 * TUCK) / (1 - 2 * (edge + share))
            Put(fig.ring, fig, D, D, 0, cy)
            fig.rw, fig.ringWant, fig.trailWant = D, true, fig.arcF < ARC_N
            top = max(top, cy + D / 2)
        end
    end
    fig.top, fig.hy = top, cy
    fig.under, fig.uw = cy - plate / 2, plate
    PlacePct(fig, top, false)
end
local function Draw(fig, dead, scale, flat, lift, hp)
    Skin(fig)
    if st.kind == "vol" then return DrawVol(fig, dead, scale, flat, lift, hp) end
    local d = DISC * scale * (fig.isBoss and BOSS_K or 1)
    local R = Res(fig, d)
    local chip = st.kind == "chip"
    local split = Split(fig)
    local arc = split and ARC_N or Arc(fig) and Figs.ArcOf(hp) or nil
    local share, edge = RingTex(fig, R, arc)
    if fig.ringTex ~= ARC_TEX then arc = nil end
    local inner = d * (1 - 2 * (edge + share)) + 2 * TUCK
    fig.ringWant = true
    fig:SetWidth(d)
    fig:SetHeight(max(2, d * flat))
    fig.w, fig.flat, fig.rw, fig.ringFlat = d, flat, d, flat
    local up = lift * scale
    local tall, base = 0, 0
    if chip and not dead then
        tall = CHIP_H * scale * sqrt(max(0, 1 - flat * flat))
        if fig.isBoss then
            tall, base = tall * BOSS_TALL, tall * BOSS_BASE
        elseif fig.isAdd then
            base = tall * ADD_BASE
        end
        if st.hp then tall = tall * max(base > 0 and 0 or CHIP_MIN, hp) end
    end
    fig.tall = tall + base
    fig.standWant = false
    if chip and base > 0 and not dead then
        Put(fig.shadow, fig, d * DROP_K, d * DROP_K * flat, 0, -d * flat * (DROP_K - 1))
        Kit.Hue(fig.shadow, "sem.rep.dropSoft")
    elseif chip then
        Put(fig.shadow, fig, d * CHIP_DROP_K, d * CHIP_DROP_K * flat, d * CHIP_DROP_X, -d * flat * CHIP_DROP_X)
        Kit.Hue(fig.shadow, "sem.rep.drop")
    elseif Red(fig) and not dead then
        Put(fig.shadow, fig, d * MC_DISC, d * MC_DISC * flat, 0, lift * scale)
        Kit.Hue(fig.shadow, MC_BODY)
    else
        Put(fig.shadow, fig, d * DROP_K, d * DROP_K * flat, 0, -d * flat * (DROP_K - 1))
        Kit.Hue(fig.shadow, "sem.rep.dropSoft")
    end
    fig.sideWant, fig.trailWant, fig.dotNow = false, false, false
    fig.splitWant = split and not dead and fig.ringTex == ARC_TEX
    if fig.splitWant then
        local f = hp > 0 and Figs.ArcOf(hp) or 0
        if fig.hpF ~= f then
            fig.hpF = f
            if f > 0 then HalfFrame(fig.hpHalf, f, false) end
        end
    end
    if dead then
        Dead(fig, inner, flat)
        return
    end
    if base > 0 then
        PlaceStand(fig, d, flat, base, up)
        up = up + base
    end
    if chip then PlaceSide(fig, d, flat, tall, up) end
    local cy = tall + up
    Put(fig.ring, fig, d, d * flat, 0, cy)
    fig.trailWant = arc ~= nil and arc < ARC_N
    local fit = fig.isAdd and ADD_FIT or 1
    Put(fig.icon, fig, inner * fit, inner * fit * flat, 0, cy)
    PlaceSkull(fig, inner * fit, inner * fit * flat)
    Alive(fig)
    fig.top, fig.hy = cy + d * flat / 2, cy
    fig.under, fig.uw = cy - d * flat / 2, d
    PlacePct(fig, chip and cy or fig.top, chip)
end
function Figs.Sprite(fig, s, scale, flat, elapsed)
    if fig.isBoss and fig.bossHp ~= (s.hpOk == true) then
        fig.bossHp, fig.sQ, fig.hpNow, fig.pctN = s.hpOk == true, nil, nil, nil
    end
    local want = s.dead and 0 or (s.hp or 1)
    local hp = fig.hpNow
    if not hp or not st.hp then
        hp = want
    elseif hp ~= want then
        hp = hp + (want - hp) * (1 - exp(-HP_RATE * max(0, elapsed or 0)))
        if abs(want - hp) < HP_EPS then hp = want end
    end
    fig.hpNow = hp
    if st.hp and not s.dead and not NoHp(fig) then
        local n = max(fig.isAdd and 0 or 1, min(100, floor((s.hp or 1) * 100 + 0.5)))
        if fig.pctN ~= n then
            fig.pctN = n
            fig.pct:SetText(n .. "%")
            AddHpFill(fig)
        end
    end
    local hq = st.hp and floor(hp * HP_Q + 0.5) or HP_Q
    local lift = fig.lift or 0
    local q = floor(scale * 50 + 0.5) + floor(flat * 100) * 1000 + lift * 1000000
    if fig.sQ == q and fig.sDead == s.dead and fig.hpQ == hq then return end
    fig.sQ, fig.sDead, fig.hpQ = q, s.dead, hq
    Draw(fig, s.dead, scale, flat, lift, hq / HP_Q)
end
local function Toggle(tex, on, fig, key)
    if fig[key] == on then return end
    fig[key] = on
    if on then tex:Show() else tex:Hide() end
end
function Figs.Parts(fig, icon, ring)
    Toggle(fig.icon, icon, fig, "iconOn")
    Toggle(fig.ring, ring and fig.ringWant ~= false, fig, "ringOn")
    Toggle(fig.side, ring and fig.sideWant or false, fig, "sideOn")
    if fig.stand then
        local on = ring and fig.standWant or false
        Toggle(fig.stand, on, fig, "standOn")
        Toggle(fig.standCap, on, fig, "standCapOn")
    end
    Toggle(fig.trail, ring and fig.trailWant or false, fig, "trailOn")
    if fig.hpHalf then
        local on = ring and fig.splitWant or false
        Toggle(fig.hpHalf, on and (fig.hpF or 0) > 0, fig, "hpHalfOn")
        Toggle(fig.mpHalf, on and (fig.mpF or 0) > 0, fig, "mpHalfOn")
    end
    Toggle(fig.dot, icon and fig.dotNow or false, fig, "dotOn")
    Toggle(fig.pct, icon and fig.pctWant or false, fig, "pctOn")
    if fig.addHpBg then
        Toggle(fig.addHpBg, fig.pctOn, fig, "addHpOn")
        Toggle(fig.addHpFill, fig.pctOn and fig.pctN > 0 or false, fig, "addHpFillOn")
    end
    if fig.ask then Toggle(fig.ask, icon and fig.ghost or false, fig, "askOn") end
    if fig.skull then Toggle(fig.skull, icon and fig.skullWant or false, fig, "skullOn") end
end
local function Clock(sec)
    return format("%d:%02d", floor(sec / 60), sec % 60)
end
function Figs.DiedText(q, l)
    local dur = l < 60 and format(ns.T("iso.died.sec"), l) or Clock(l)
    return format(ns.T("iso.died"), Clock(q), dur)
end
function Figs.Died(fig, sec, lying)
    local q = sec and floor(max(0, sec)) or nil
    local l = q and floor(max(0, lying or 0)) or nil
    if q and not fig.rip then
        fig.rip = fig:CreateFontString(nil, "OVERLAY")
        fig.rip:SetFontObject(PctFont())
        fig.rip:SetJustifyH("CENTER")
        fig.rip:SetPoint("TOP", fig.icon, "BOTTOM", 0, -PCT_GAP)
        Kit.Text(fig.rip, "sem.death")
        fig.rip:Hide()
        fig.ripOn = false
    end
    if not fig.rip then return end
    if q and (fig.ripQ ~= q or fig.ripL ~= l) then
        fig.ripQ, fig.ripL = q, l
        fig.rip:SetText(Figs.DiedText(q, l))
    end
    Toggle(fig.rip, q ~= nil and fig.iconOn == true, fig, "ripOn")
end
function Figs.Pulse(fig, extra)
    if st.kind == "vol" and fig.pw then
        fig.side:SetWidth(fig.pw + extra)
        fig.side:SetHeight(fig.pw + extra)
    end
    local w = (fig.rw or 0) + extra
    fig.ring:SetWidth(w)
    fig.ring:SetHeight(max(1, w * (fig.ringFlat or 1)))
end
local function SetA(fig, a)
    if fig.alpha ~= a then
        fig.alpha = a
        fig:SetAlpha(a)
    end
end
function Figs.Alpha(figs, order, count, focus)
    local stand = st.kind == "chip"
    for i = 1, count do
        local fig = figs[order[i]]
        if fig.shown then
            local a = fig.baseA or 1
            if stand and fig.sideOn and (fig.tier or 1) < 3 and (not focus or fig.name ~= focus) then
                local reach = (fig.tall or 0) + (fig.w or 0) * (fig.flat or 1)
                for j = i + 1, count do
                    local g = figs[order[j]]
                    if g.shown then
                        local dy = g.sy - fig.sy
                        if dy > reach then break end
                        if dy > 0 and abs(g.sx - fig.sx) < ((fig.w or 0) + (g.w or 0)) / 2 * CROWD_OVER then
                            a = a * CROWD_A
                            break
                        end
                    end
                end
            end
            SetA(fig, floor(a * 100 + 0.5) / 100)
        end
    end
end
function Figs.Probe(fig)
    local n = 0
    for _, key in ipairs({ "shadow", "side", "trail", "ring", "icon", "dot" }) do
        if fig[key] then n = n + 1 end
    end
    return { kind = st.kind, saved = Saved().figs, textures = n, rim = fig.rimTok, side = fig.sideOn or false,
             res = fig.res, hp = fig.hpNow, arc = fig.ringTex == ARC_TEX and fig.arcF or nil,
             trail = fig.trailOn or false, tall = fig.tall, arcOk = st.arcOk,
             pct = fig.pctOn and fig.pctN or nil, grow = fig.growK or 1,
             split = fig.splitWant or false, hpHalf = fig.hpHalfOn and fig.hpF or nil,
             mpHalf = fig.mpHalfOn and fig.mpF or nil }
end
if ns.Settings and ns.Settings.Section then
    ns.Settings.Section("look", "replay", {
        label = "set.replay",
        order = 30,
        items = {
            { kind = "choice", key = "room", buttons = true, label = "set.replay.room", tip = "set.replay.room.tip",
              options = { { key = "flat", label = "set.replay.room.flat" }, { key = "real", label = "set.replay.room.real" } },
              default = "real",
              hint = function() return ns.RoomPacks and ns.RoomPacks.Hint(nil) or "" end,
              get = function()
                  local iso = ns.GetDB().settings.iso
                  return type(iso) == "table" and iso.geo == false and "flat" or "real"
              end,
              set = function(k) ns.ReplayIso.SetGeo(k == "real", true) end },
            { kind = "check", key = "figHp", label = "set.replay.hp", tip = "set.replay.hp.tip", default = true, order = 1,
              get = Figs.HpOn, set = Figs.SetHp },
        },
    })
end
