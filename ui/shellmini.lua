local _, ns = ...
local format = string.format
local floor = math.floor
local ceil = math.ceil
local max = math.max
local min = math.min
local Kit = ns.Kit
local K = {}
K.W, K.H = 280, 240
K.MIN_W, K.MIN_H = 180, 144
K.MAX_W, K.MAX_H = 560, 600
K.PAD = 8
K.TITLEH = 20
K.ROWH = 18
K.GAP = 3
K.WIDE_W = 400
K.FOOT = 8
K.GRIP = 14
K.LEADW = 14
K.LEADGAP = 4
K.COLGAP = 6
K.PCTW = 32
K.VIEWPAD = 12
K.PICK_ICON = 10
K.PICK_MAX = 10
K.BAR_A = 0.7
K.BAR_DIM = 0.6
K.TICK = 1
K.SIZE_DRAW = 0.1
K.RETRY = 3
K.WHITE8 = "Interface\\Buttons\\WHITE8X8"
K.VIEWS = { "faults", "dps", "hps", "taken", "deaths", "ff", "targets", "rolls" }
K.KNOWN = { faults = true, dps = true, hps = true, taken = true, deaths = true, ff = true, targets = true, rolls = true }
K.RATE = { dps = true, hps = true }
K.LIVE = { dps = true, hps = true, taken = true, ff = true }
K.DRILL = { dps = true, hps = true, taken = true }
K.AB_SUM = { dps = { "sum.tt.dmg", "sum.s.dps" }, hps = { "sum.tt.heal", "sum.s.hps" },
    taken = { "mini.taken.total", "mini.taken.rate" } }
K.VIEW_ICON = { faults = "gp", dps = "dps", hps = "hps", taken = "taken", deaths = "death", ff = "ff", targets = "target",
    rolls = "dice" }
K.RAID = "raid"
K.NAME_MIN = 64
K.CHAT_SIZE = 18
K.TAB = 22
K.TABGAP = 2
K.OUT = 3
K.SUB_MIN = 48
K.CORNER = 18
K.CORNERGAP = 3
K.CORNERX = 6
K.LIFT = 2
K.STRIPPAD = 4
K.STRIPGAP = 6
K.STRIPH = 4
K.NAMEGAP = 6
K.CHAINGAP = 4
K.TITLE_MIN = 60
K.PENS_PART = 0.5
local Mini = {}
ns.ShellMini = Mini
local frame, titleText, subText, head, restore, close, grip, chat, give, pickBtn, clearBtn, prevBtn, nextBtn
local strip
local gauge
local amtw, ratew = 44, 44
local leadWs = {}
local subTip = {}
local topItems
local bar
local titleh, rowh, leadw, pctw = K.TITLEH, K.ROWH, K.LEADW, K.PCTW
local top0 = K.PAD + K.TITLEH + K.GAP
local rowTop = top0
local seatTop
local chainMask
local older, newer
local navFight, navPick, navList, navN, navLive
local ft
local fts = {}
local modeText
local dpsBtn, dpsArrow
local tabs = {}
local railSide, railPer
local rows
local pool
local list = {}
local acc = 0
local dirty = true
local live = false
local scanning = false
local fight
local model
local asked
local tries = 0
local pickKey
local pickRef
local drill
local raidShown, raidSum
local raidMemo = {}
local sizing, sizedAt = false, 0
local fullSeen
local seenTop
local topN
local wasCombat = false
local rollPens
local classes = {}
local function Saved()
    local s = ns.GetDB().settings
    if type(s.shell) ~= "table" then s.shell = {} end
    if type(s.shell.minwin) ~= "table" then s.shell.minwin = {} end
    return s.shell.minwin
end
local function View()
    local v = Saved().view
    if not K.KNOWN[v or ""] then v = "dps" end
    return v
end
local function DpsMode()
    local m = Saved().dpsMode
    if not ns.MiniRows.DPS_MODE[m or ""] then m = "good" end
    return m
end
local function Drills()
    local view = View()
    return K.DRILL[view] and not (view == "dps" and DpsMode() == "waste") or false
end
local function Num(v)
    if type(v) == "number" and v == v then return v end
    return nil
end
local function Put(fs, text)
    if fs.miniText ~= text then
        fs.miniText = text
        fs:SetText(text)
    end
end
local function ClassOf(who)
    local c = classes[who]
    if c == nil then
        local _, token = UnitClass(who)
        c = token or (ns.Encounters and ns.Encounters.ClassOf(who)) or false
        classes[who] = c
    end
    return c or nil
end
local function Calm()
    return not ((ns.Meter and ns.Meter.Fighting()) or UnitAffectingCombat("player"))
end
local function Key(f)
    return tostring(f.boss) .. "|" .. floor(f.from or 0)
end
local function Find(fights, key)
    for i = 1, #fights do
        if Key(fights[i]) == key then return fights[i] end
    end
    return nil
end
local function Faults()
    return View() == "faults" and model ~= nil
end
local function Slots()
    if not frame then return 1 end
    if Faults() then
        local sl = ft and ft.L or ns.GPList.MINI
        return max(1, floor((frame:GetHeight() - rowTop - K.FOOT - sl.headh) / sl.rowh))
    end
    return max(1, floor((frame:GetHeight() - rowTop - K.FOOT) / rowh))
end
local function Count()
    if Faults() then return #ns.FaultTable.Rows(model, ft and ft.filter or "all") end
    return #list
end
local function OpenNow(f, who, t)
    ns.Shell.Open("log")
    if not f then return end
    if ns.Timeline and ns.Timeline.ShowFight then ns.Timeline.ShowFight(f) end
    if who and ns.TimelineLinks then ns.TimelineLinks.Focus(who, t) end
end
local function OpenRaid()
    local raid = raidShown
    if not (ns.Shell and raid) then return end
    local function Go()
        ns.Shell.Open("log")
        if ns.Timeline and ns.Timeline.ShowRaid then ns.Timeline.ShowRaid(raid) end
    end
    if ns.ShellNav then ns.ShellNav.Run(Go) else Go() end
end
local function OpenFull(f, who, t)
    if not ns.Shell then return end
    if ns.ShellNav then ns.ShellNav.Run(OpenNow, f, who, t) else OpenNow(f, who, t) end
end
local function DeathAsk(e)
    local f = e.fight
    if not (e.death and f and e.who and e.at and ns.Proof and ns.ProofView) then return nil end
    local s = ns.Summary.Peek(f, true)
    if not s then return nil end
    local pens = ns.Penalties and ns.Penalties.Evaluate(s, f, ns.Ledger and ns.Ledger.Key() or "gp") or {}
    return ns.Proof.Ask(f, e.who, pens[e.who], ns.Proof.IsDeath, true, e.at)
end
local function RowEnter(self)
    local e = self.e
    if not e or not ns.Tip then return end
    local lines = e.lines or (e.tip and e.tip(e.a, e.b, e.c, e.d))
    self.proof = DeathAsk(e)
    if self.proof then
        self.lines = lines or {}
        ns.ProofView.Enter(self, ns.Tip.Show)
    elseif lines and #lines > 0 then
        ns.Tip.Show(self, lines)
    end
    local f = e.fight
    if not (e.at and f and ns.DeathPreviewView) or (ns.Store and ns.Store.Bare and ns.Store.Bare(f)) then return end
    self.fight, self.at, self.who, self.preview = f, e.at, e.who, true
    ns.DeathPreviewView.Enter(self)
end
local TipHide = Kit.HideLines
local function RowLeave(self)
    TipHide()
    if self and self.proof and ns.ProofView then ns.ProofView.Leave(self) end
    if ns.DeathPreviewView then ns.DeathPreviewView.Leave() end
end
local function Drill(who)
    drill = who
    pool.offset = 0
    Mini.Rebuild()
end
local function RowClick(self, button)
    local e = self.e
    if not e or e.kind == "note" or e.kind == "roll" then return end
    if e.death and IsControlKeyDown() then
        self.proof = DeathAsk(e)
        if self.proof and ns.ProofView.Click(self, button or "LeftButton") then return end
    end
    local f = e.fight or fight
    local whole = raidSum ~= nil
    if e.back or (e.ab and button == "RightButton") then
        Drill(nil)
        return
    end
    if e.ab then
        if live then OpenFull(nil) else OpenFull(fight, e.who) end
        return
    end
    if button ~= "RightButton" and Drills() and not whole and e.who and not IsShiftKeyDown() then
        Drill(e.who)
        return
    end
    if button == "RightButton" then
        local one = e.at ~= nil or ((K.DRILL[View()] or View() == "ff") and not whole)
        if not live and f and e.who and one and ns.GPList then ns.GPList.ManualMenu(f, e.who) end
        return
    end
    if live then
        OpenFull(nil)
    elseif e.at then
        if not (ns.ReplayLink and ns.ReplayLink.Click(f, e.at, e.who, button)) then OpenFull(f, e.who, e.at) end
    elseif whole then
        if e.fight then OpenFull(e.fight) else OpenRaid() end
    elseif View() == "targets" then
        OpenFull(fight)
    else
        OpenFull(fight, e.who)
    end
end
local function Wheel(_, delta)
    pool:Clamp(Count(), Slots())
    if pool:Wheel(delta) then Mini.Draw() end
end
local function SeatRow(r, k)
    r:SetHeight(rowh)
    local y = -(rowTop + (k - 1) * rowh)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", frame, "TOPLEFT", K.PAD, y)
    r:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -K.PAD, y)
    r.lead:SetWidth(leadw)
    r.leadW = leadw
    r.pct:SetWidth(pctw)
    r.amt:SetWidth(amtw)
    r.laid = nil
end
local function NewRow(k)
    local r = CreateFrame("Button", nil, frame)
    r:EnableMouse(true)
    r:EnableMouseWheel(true)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    r:SetScript("OnEnter", RowEnter)
    r:SetScript("OnLeave", RowLeave)
    r:SetScript("OnClick", RowClick)
    r:SetScript("OnMouseWheel", Wheel)
    r:RegisterForDrag("LeftButton")
    r:SetScript("OnDragStart", function() frame:StartMoving() end)
    r:SetScript("OnDragStop", function() Mini.SavePlace() end)
    r.bar = r:CreateTexture(nil, "BORDER")
    r.bar:SetTexture(K.WHITE8)
    r.bar:SetPoint("TOPLEFT", r, "TOPLEFT", 0, -1)
    r.bar:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 1)
    r.bar:SetAlpha(K.BAR_A)
    r.lead = Kit.Str(r, "GameFontHighlightSmall")
    r.lead:SetPoint("LEFT", r, "LEFT", 2, 0)
    r.lead:SetJustifyH("RIGHT")
    r.pct = Kit.Str(r, "GameFontHighlightSmall")
    r.pct:SetPoint("RIGHT", r, "RIGHT", -2, 0)
    r.pct:SetJustifyH("RIGHT")
    r.val = Kit.Str(r, "GameFontHighlightSmall")
    r.val:SetPoint("RIGHT", r.pct, "LEFT", -4, 0)
    r.val:SetJustifyH("RIGHT")
    r.val:SetWordWrap(false)
    r.amt = Kit.Str(r, "GameFontHighlightSmall")
    r.amt:SetPoint("RIGHT", r.val, "LEFT", -K.COLGAP, 0)
    r.amt:SetJustifyH("RIGHT")
    r.amt:SetWordWrap(false)
    Kit.Text(r.amt, "text.bright")
    r.amt:Hide()
    r.name = Kit.Str(r, "GameFontHighlightSmall")
    r.name:SetPoint("LEFT", r.lead, "RIGHT", K.LEADGAP, 0)
    r.name:SetPoint("RIGHT", r.val, "LEFT", -4, 0)
    r.name:SetJustifyH("LEFT")
    r.name:SetWordWrap(false)
    SeatRow(r, k)
    return r
end
local function RoundEnter(b)
    b.hovered = true
    Kit.RoundTint(b, true, b.active)
    Kit.TipShow(b)
end
local function RoundLeave(b)
    b.hovered = false
    Kit.RoundTint(b, b.active, b.active)
    Kit.TipHide()
end
local function RoundClick(b)
    Kit.TipHide()
    if b.onClick then b.onClick(b) end
end
local function Round(parent, file, size)
    local b = CreateFrame("Button", nil, parent)
    b:SetWidth(size)
    b:SetHeight(size)
    Kit.RoundIcon(b, file)
    b.tipAnchor = "ANCHOR_TOP"
    b:RegisterForClicks("LeftButtonUp")
    b:SetScript("OnEnter", RoundEnter)
    b:SetScript("OnLeave", RoundLeave)
    b:SetScript("OnClick", RoundClick)
    return b
end
local function RowChat(r)
    local b = Kit.ChatButton(r, K.CHAT_SIZE)
    b:SetPoint("RIGHT", r, "RIGHT", -2, 0)
    b.onClick = function(self)
        local c = r.e and r.e.chat
        local R = ns.ChatReport
        if not (c and R and ns.ProofView) then return end
        local ctx = fight and R.FightCtx(fight, ns.Summary.Peek(fight)) or nil
        ns.ProofView.ReportMenu(self, function(n) return R.Detail(c.title, ctx, c.rows, n) end, "report.menu.detail", true)
    end
    r.chat = b
    return b
end
local function RowProof(r)
    local b = Kit.ChatButton(r, K.CHAT_SIZE)
    b:SetPoint("RIGHT", r, "RIGHT", -2, 0)
    b.onEnter = function(self)
        local ask = r.e and DeathAsk(r.e)
        if ask then ns.Tip.Show(self, ns.ProofView.Lines(ask)) end
    end
    b.onLeave = function() ns.Tip.Hide() end
    b.onClick = function(self, button)
        if button == "RightButton" then
            ns.ProofView.Menu(self)
            return
        end
        ns.Tip.Hide()
        local ask = r.e and DeathAsk(r.e)
        if ask then ns.Proof.Send(ask) end
    end
    r.proofBtn = b
    return b
end
local function PaintRow(r, e)
    r.e = e
    local note = e.kind == "note"
    local fill = e.fill or 0
    local wide = frame:GetWidth()
    Put(r.lead, e.lead or "")
    Kit.Text(r.lead, fill > 0 and "text.primary" or "text.note")
    if r.leadW ~= leadw then
        r.leadW = leadw
        r.lead:SetWidth(leadw)
    end
    local rate = e.rate
    local three = rate ~= nil and wide - K.PAD * 2 - leadw - amtw - ratew - pctw - K.LEADGAP - K.COLGAP - 10 >= K.NAME_MIN
    local lay = e.kind .. (rate and (three and "3" or "2") or "")
    if r.laid ~= lay then
        r.laid = lay
        r.name:ClearAllPoints()
        if note or e.kind == "head" or e.kind == "roll" then
            r.name:SetPoint("LEFT", r, "LEFT", 2, 0)
        else
            r.name:SetPoint("LEFT", r.lead, "RIGHT", K.LEADGAP, 0)
        end
        if note then
            r.name:SetPoint("RIGHT", r, "RIGHT", -4, 0)
        else
            r.name:SetPoint("RIGHT", three and r.amt or r.val, "LEFT", -4, 0)
        end
        if three then r.amt:Show() else r.amt:Hide() end
    end
    if three then Put(r.amt, e.amt or "") end
    Put(r.name, e.left or "")
    local fill = e.fill or 0
    if e.kind == "head" then
        Kit.Text(r.name, "text.title")
    elseif fill > 0 then
        Kit.Text(r.name, "text.bright")
    elseif e.class then
        Kit.ClassText(r.name, e.class)
    else
        Kit.Text(r.name, e.tone or "text.primary")
    end
    Put(r.val, rate or e.val or "")
    local vw = rate and ratew or 0
    if e.at then
        if r.valW ~= 0 then r.val:SetWidth(0) r.valW = 0 end
        local room = wide - K.PAD * 2 - leadw - K.LEADGAP - pctw - 8 - K.NAME_MIN - (e.death and K.CHAT_SIZE + 2 or 0)
        if r.val:GetStringWidth() > room then vw = max(40, floor(room)) end
    end
    if r.valW ~= vw then
        r.valW = vw
        r.val:SetWidth(vw)
    end
    Kit.Text(r.val, e.kind == "head" and "text.title" or (e.valTone or (fill > 0 and "text.bright" or "text.secondary")))
    Put(r.pct, e.pct or "")
    Kit.Text(r.pct, e.pctTone or (fill > 0 and "text.secondary" or "text.note"))
    local proof = e.death and ns.ProofView ~= nil
    local off = proof and -(K.CHAT_SIZE + 4) or -2
    if r.pctOff ~= off then
        r.pctOff = off
        r.pct:ClearAllPoints()
        r.pct:SetPoint("RIGHT", r, "RIGHT", off, 0)
    end
    if proof then
        local b = r.proofBtn or RowProof(r)
        Kit.PlateSize(b, min(rowh - 2, K.CHAT_SIZE))
        b:Show()
    elseif r.proofBtn then
        r.proofBtn:Hide()
    end
    if e.chat then
        local b = r.chat or RowChat(r)
        Kit.PlateSize(b, min(rowh - 2, K.CHAT_SIZE))
        b:Show()
    elseif r.chat then
        r.chat:Hide()
    end
    if fill > 0 then
        local cr, cg, cb = ns.GPList.ClassRGB(e.class)
        r.bar:SetVertexColor(cr * K.BAR_DIM, cg * K.BAR_DIM, cb * K.BAR_DIM)
        r.bar:SetWidth(max(1, (frame:GetWidth() - K.PAD * 2) * min(1, fill)))
        r.bar:Show()
    else
        r.bar:Hide()
    end
    r:Show()
end
pool = Kit.List(NewRow, PaintRow, { clear = function(r) r.e = nil end })
rows = pool.rows
local function DrawFaults()
    local wide = frame:GetWidth() >= K.WIDE_W
    local key = wide and "wide" or "mini"
    local t = fts[key]
    if not t then
        t = ns.GPList.New(frame, wide and "HTP_FailWatchShellMiniFaultWide" or "HTP_FailWatchShellMiniFault",
            wide and ns.GPList.COMPACT or ns.GPList.MINI, true)
        t.onWheel = function(delta) Wheel(nil, delta) end
        fts[key] = t
    end
    if ft and ft ~= t then ft:Hide() end
    ft = t
    ft:ClearAllPoints()
    ft:SetPoint("TOPLEFT", frame, "TOPLEFT", K.PAD, -rowTop)
    ft:Draw(fight, model, frame:GetWidth() - K.PAD * 2, pool.offset, Slots())
    ft:Show()
end
local function PickLabel(f)
    local spot = ns.FightTree and ns.FightTree.Spot(f)
    local when = date("%H:%M", f.from)
    local tail = Kit.Hex(f.killed and "sem.win" or "sem.wipe") .. ns.Clock(max(0, f.to - f.from)) .. "|r"
    if spot and spot.n then return format(ns.T("mini.pick.row"), spot.n, ns.EncName(f.boss), when, tail) end
    return format(ns.T("mini.pick.row1"), ns.EncName(f.boss), when, tail)
end
local function Shown(w, on)
    if on then w:Show() else w:Hide() end
end
local function Neighbors()
    local E = ns.Encounters
    local fights = E and E.Ready() and E.Fights() or nil
    local n = fights and #fights or 0
    if navFight == fight and navPick == pickKey and navList == fights and navN == n and navLive == live then return end
    navFight, navPick, navList, navN, navLive = fight, pickKey, fights, n, live
    local was1, was2 = older, newer
    older, newer = nil, nil
    if pickKey == K.RAID then
        prevBtn.tip, nextBtn.tip = nil, ns.T("mini.current")
        return
    end
    if n == 0 then return end
    local idx = 0
    if fight then
        for i = 1, n do
            if fights[i] == fight then idx = i break end
        end
    end
    local spot = ns.FightTree and ns.FightTree.Spot(fight or fights[1])
    local raid = spot and spot.raid
    for i = idx + 1, n do
        local sp = raid and ns.FightTree.Spot(fights[i])
        if not raid or (sp and sp.raid == raid) then older = fights[i] break end
    end
    if pickKey ~= nil then
        for i = idx - 1, 1, -1 do
            local sp = raid and ns.FightTree.Spot(fights[i])
            if not raid or (sp and sp.raid == raid) then newer = fights[i] break end
        end
    end
    if older ~= was1 then prevBtn.tip = older and PickLabel(older) or nil end
    if newer ~= was2 or not newer then nextBtn.tip = newer and PickLabel(newer) or (pickKey and ns.T("mini.current")) or nil end
end
local function Chain()
    local mask = (give:IsShown() and 1 or 0) + (clearBtn:IsShown() and 2 or 0) + (chat:IsShown() and 4 or 0)
    if mask == chainMask then return end
    chainMask = mask
    local prev
    for i = 1, #topItems do
        local it = topItems[i]
        if it == subText or it:IsShown() then
            it:ClearAllPoints()
            if prev then
                it:SetPoint("RIGHT", prev, "LEFT", -K.CHAINGAP, 0)
            else
                it:SetPoint("RIGHT", bar, "RIGHT", it == subText and -2 or 0, 0)
            end
            prev = it
        end
    end
end
local function PaintHead()
    local view = View()
    local on = Faults() and model.pending > 0
    local rolls = view == "rolls"
    if rolls then
        if ns.RollPen.Count() > 0 then clearBtn:Enable() else clearBtn:Disable() end
    end
    Shown(clearBtn, rolls)
    Shown(chat, K.RATE[view] or rolls or view == "deaths")
    Shown(subText, (K.DRILL[view] or view == "deaths" or view == "ff" or rolls) and (subText.miniText or "") ~= "")
    Shown(strip, not rolls)
    if on then
        give.text:SetText(ns.GPList.AllText(model))
        give:SetWidth(floor(give.text:GetStringWidth() + K.VIEWPAD + 0.5))
        give.tip = format(ns.T("gpmini.all.tip"), ns.GPList.SumText(model.by), model.ready)
            .. ((model.raid or 0) > 0 and format(ns.T("sum.gp.title.roll"), model.raid) or "")
    end
    Shown(give, on)
    if not rolls then
        Neighbors()
        if older then prevBtn:Enable() else prevBtn:Disable() end
        if pickKey ~= nil then nextBtn:Enable() else nextBtn:Disable() end
    end
    Chain()
end
local function PlaceRows(y)
    local len = 1
    for i = 1, #list do
        local l = list[i].lead
        if l and #l > len then len = #l end
    end
    local lw = leadWs[len]
    if not lw then
        gauge:SetText(string.rep("0", len))
        lw = floor(gauge:GetStringWidth() + 0.5) + 2
        leadWs[len] = lw
    end
    leadw = lw
    rowTop = y
    if seatTop ~= rowTop then
        seatTop = rowTop
        for k = 1, #rows do SeatRow(rows[k], k) end
    end
end
local function PlaceRolls()
    if not rollPens then rollPens = ns.Badges.Detail(frame, nil, true) end
    local h = frame:GetHeight()
    local room = min(floor((h - top0 - K.FOOT) * K.PENS_PART), h - top0 - K.FOOT - K.GAP - rowh * 2)
    local offset = rollPens.offset or 0
    local raid, alt = ns.RollPen.Here()
    if rollPens.raid ~= raid or rollPens.alt ~= alt then offset = 0 end
    rollPens.raid, rollPens.alt = raid, alt
    rollPens.fixed = ns.Badges.Reach(rollPens, room)
    rollPens:SetModel(ns.FaultsRoll.SummaryModel(raid, alt))
    rollPens.offset = offset
    rollPens:ClearAllPoints()
    rollPens:SetPoint("TOPLEFT", frame, "TOPLEFT", K.PAD, -top0)
    local used = rollPens:Layout(frame:GetWidth() - K.PAD * 2)
    rollPens:Redraw()
    rollPens:Show()
    return top0 + used + K.GAP
end
function Mini.Draw()
    if not frame then return end
    if View() == "rolls" then
        PlaceRows(PlaceRolls())
    else
        if rollPens then rollPens:Hide() end
        PlaceRows(top0)
    end
    PaintHead()
    local n = Slots()
    pool:Clamp(Count(), n)
    if Faults() then
        pool:Hide()
        DrawFaults()
        return
    end
    if ft then ft:Hide() end
    pool:Draw(list, n)
end
local function Title(text, sub)
    Put(titleText, text)
    Put(subText, sub or "")
end
local function Totals(total, rate, heal)
    local sum, per = ns.Short(total), ns.Rate(rate)
    local key = heal and "sum.tt.heal" or "mini.dps." .. DpsMode() .. ".sum"
    subTip[1] = { kind = "row", left = ns.T(key), right = sum }
    subTip[2] = { kind = "row", left = ns.T(heal and "sum.s.hps" or "sum.s.dps"), right = per }
    return sum .. "  " .. per
end
local function Outcome(f)
    return Kit.Hex(f.killed and "sem.win" or "sem.wipe") .. ns.T(f.killed and "fl.win" or "fl.wipe") .. "|r"
end
local function FightTitle(f)
    local clock = ns.Clock(max(0, f.to - f.from))
    local spot = ns.FightTree and ns.FightTree.Spot(f)
    if spot and spot.n then return format(ns.T("mini.title"), ns.EncName(f.boss), spot.n, Outcome(f), clock) end
    return format(ns.T("mini.title1"), ns.EncName(f.boss), Outcome(f), clock)
end
local function Only(text, tone)
    list[#list + 1] = { kind = "note", left = text, tone = tone or "text.note" }
end
local function Again()
    dirty = true
end
local function GPChanged()
    dirty = true
    if frame and frame:IsShown() and (View() == "faults" or View() == "rolls") then Mini.Rebuild() end
end
local function Invalidated()
    asked = nil
    dirty = true
end
local function Fights()
    local E = ns.Encounters
    if not E then return nil end
    if not E.Ready() then
        if not scanning and Calm() then
            scanning = true
            E.Scan(function()
                scanning = false
                dirty = true
            end)
        end
        dirty = true
        return nil
    end
    return E.Fights()
end
local function Adopt(fights)
    local sv = ns.SummaryView
    local f = sv and sv.Fight and sv.Fight()
    if f == fullSeen then return end
    fullSeen = f
    if not f then return end
    if fights[1] and Key(fights[1]) == Key(f) then
        pickKey = nil
    else
        pickKey = Key(f)
    end
end
local function Pending()
    local live = ns.Store and ns.Store.Live()
    return live ~= nil and live.pull ~= nil
end
local function Ask(f)
    local S = ns.Summary
    local s = S.Peek(f)
    if s then return s, false end
    if not Calm() or S.Busy(f) then return nil, true end
    if asked == f then
        if tries >= K.RETRY or (S.Failed and S.Failed(f)) then return nil, false end
        tries = tries + 1
    else
        asked, tries = f, 0
    end
    S.Of(f, Again)
    s = S.Peek(f)
    return s, s == nil
end
local function Chosen(fights)
    Adopt(fights)
    if pickKey == K.RAID then return (pickRef and Find(fights, pickRef)) or fights[1] end
    if pickKey then
        local f = Find(fights, pickKey)
        if f then return f end
        pickKey = nil
    end
    return fights[1]
end
local function AbTotals(total, sec, view)
    local sum, per = ns.Short(total), ns.Rate(total / max(1, sec))
    local keys = K.AB_SUM[view]
    subTip[1] = { kind = "row", left = drill .. ": " .. ns.T(keys[1]), right = sum }
    subTip[2] = { kind = "row", left = ns.T(keys[2]), right = per }
    return sum .. "  " .. per
end
local function TakenTotal(total, sec)
    local sum, per = ns.Short(total), ns.Rate(total / max(1, sec))
    subTip[1] = { kind = "row", left = ns.T("mini.taken.total"), right = sum }
    subTip[2] = { kind = "row", left = ns.T("mini.taken.rate"), right = per }
    return sum .. "  " .. per
end
local function LiveRows(heal)
    local M = ns.Meter
    local by = M and (heal and M.heals or ns.MiniRows.LiveBy(DpsMode()))
    if not (by and next(by)) then return false end
    local tanks = heal and ns.MiniRows.Tanks(fight and ns.Summary.Peek(fight, true), true) or nil
    if drill then
        local sec = max(1, M.FightTime())
        local total
        if heal then
            total = ns.MiniRows.HealDrill(list, drill, ClassOf(drill), M.healAb[drill], nil, sec, M.healTo[drill], tanks)
        else
            total = ns.MiniRows.Abilities(list, drill, ClassOf(drill), M.whoAb[drill], nil, nil, sec)
        end
        Title(format(ns.T("mini.live"), ns.Clock(sec)), AbTotals(total, sec, heal and "hps" or "dps"))
        return true
    end
    local sec, rate, total = ns.MiniRows.Live(list, ClassOf, heal, DpsMode(), tanks)
    Title(format(ns.T("mini.live"), ns.Clock(sec)), Totals(total, rate, heal))
    return true
end
local function FriendlyTotal(total)
    local sum = ns.Short(total)
    subTip[1] = { kind = "row", left = ns.T("mini.ff.total"), right = sum }
    return sum
end
local function LiveFriendly()
    local M = ns.Meter
    if not (M and M.ff) then return false end
    local total = ns.MiniRows.Friendly(list, { by = M.ff, ab = M.ffAb, id = M.ffId, to = M.ffTo }, ClassOf)
    Title(format(ns.T("mini.live"), ns.Clock(max(1, M.FightTime()))), FriendlyTotal(total))
    return true
end
local function LiveTaken()
    local M = ns.Meter
    if not (M and M.taken) then return false end
    local sec = max(1, M.FightTime())
    local clock = format(ns.T("mini.live"), ns.Clock(sec))
    if drill then
        local total = ns.MiniRows.Abilities(list, drill, ClassOf(drill), M.takenAb[drill], nil, nil, sec)
        Title(clock, AbTotals(total, sec, "taken"))
        return true
    end
    local total = ns.MiniRows.Taken(list, { by = M.taken, ab = M.takenAb, from = M.takenFrom }, ClassOf, sec)
    Title(clock, TakenTotal(total, sec))
    return true
end
local function LiveView()
    local view = View()
    if view == "ff" then return LiveFriendly() end
    if view == "taken" then return LiveTaken() end
    return LiveRows(view == "hps")
end
local function FightRows(f, s)
    local view = View()
    local sub
    if K.RATE[view] and drill then
        local heal = view == "hps"
        local p = s.byName and s.byName[drill]
        local own = p and (heal and p.healBy or p.dmgBy)
        local rest = p and ((p.role == "heal") == heal) and p.abRest or nil
        local sec = ns.Totals.Time(s)
        local total
        if heal then
            local inc = ns.Incoming.Of(f, Again)
            local note = not inc and ns.T("sum.busy") or inc.bare and ns.T("mini.bare") or nil
            total = ns.MiniRows.HealDrill(list, drill, p and p.class or ClassOf(drill), own, rest, sec,
                inc and inc.healed.to[drill], ns.MiniRows.Tanks(s), s, note)
        else
            total = ns.MiniRows.Abilities(list, drill, p and p.class or ClassOf(drill), own, p and p.petBy or nil, rest, sec)
        end
        sub = AbTotals(total, sec, view)
    elseif K.RATE[view] then
        local heal = view == "hps"
        local inc = heal and ns.Incoming.Of(f, Again) or nil
        local rate, total = ns.MiniRows.Dps(list, s, heal, DpsMode(), inc and inc.healed, heal and ns.MiniRows.Tanks(s) or nil)
        sub = Totals(total, rate, heal)
    elseif view == "deaths" then
        sub = ns.MiniRows.Deaths(list, f, s)
        subTip[1] = { kind = "row", left = ns.T("mini.view.deaths"), right = sub }
    elseif view == "targets" then
        ns.MiniRows.Targets(list, f, s)
    elseif view == "ff" or view == "taken" then
        local inc = ns.Incoming.Of(f, Again)
        local sec = ns.Totals.Time(s)
        if not inc then
            Only(ns.T("sum.busy"))
        elseif inc.bare then
            Only(ns.T("mini.bare"))
        elseif view == "ff" then
            sub = FriendlyTotal(ns.MiniRows.Friendly(list, inc.ff, ClassOf))
        elseif drill then
            sub = AbTotals(ns.MiniRows.Abilities(list, drill, ClassOf(drill), inc.taken.ab[drill], nil, nil, sec), sec, "taken")
        else
            sub = TakenTotal(ns.MiniRows.Taken(list, inc.taken, ClassOf, sec), sec)
        end
    else
        model = ns.GPList and ns.GPList.Build(f, s) or nil
        if not model then Only(ns.T("gpmini.none")) end
    end
    Title(FightTitle(f), sub)
end
local function PeekPass(f)
    return ns.Summary.Peek(f, true)
end
local function RaidRows(ref)
    local spot = ns.FightTree and ns.FightTree.Spot(ref)
    local raid = spot and spot.raid
    if not raid then return false end
    local R = ns.MiniRows
    local fights, gen = ns.FightTree.RaidFights(raid), ns.Summary.Gen()
    local m = raidMemo
    local sum = m.raid == raid and m.gen == gen and m.n == #fights and m.last == fights[#fights] and m.sum
    if not sum then
        sum = R.Raid(fights, PeekPass)
        m.raid, m.gen, m.n, m.last, m.sum = raid, gen, #fights, fights[#fights], sum
    end
    raidShown, raidSum = raid, sum
    drill = nil
    local view = View()
    local sub
    if K.RATE[view] then
        local rate, total = R.Dps(list, sum, view == "hps", DpsMode())
        sub = Totals(total, rate, view == "hps")
    elseif view == "deaths" then
        sub = R.RaidDeaths(list, sum, FightTitle)
        subTip[1] = { kind = "row", left = ns.T("mini.view.deaths"), right = sub }
    else
        Only(ns.T("mini.raid.only"))
    end
    if sum.miss > 0 then Only(format(ns.T("mini.raid.miss"), sum.miss)) end
    Title(format(ns.T("mini.raid.title"), sum.n, ns.Clock(sum.dur)), sub)
    return true
end
local function RollRows()
    local R, FR = ns.RollPen, ns.FaultsRoll
    local throws, best = R.Throws(), R.Best()
    for i = 1, #throws do
        local t = throws[i]
        local val = FR.Range(t)
        if t.pen > 0 then val = val .. " " .. Kit.Hex("text.bad") .. FR.Minus(t.pen) .. "|r" end
        list[#list + 1] = { kind = "roll", who = t.who, left = FR.Who(t.who), class = ClassOf(t.who), val = val,
            valTone = "text.bright", pct = tostring(t.net), pctTone = t.net == best and "text.good" or "text.bright",
            lines = FR.SoftTip(t.who) }
    end
    if not throws[1] then Only(ns.T("roll.throws.empty")) end
    Title("", format(ns.T("roll.throws"), #throws))
end
local function Newer()
    local M = ns.Meter
    return topN ~= nil and M ~= nil and M.FightN ~= nil and M.FightN() > topN
end
local function WantLive()
    local M = ns.Meter
    local view = View()
    if view == "dps" and DpsMode() == "waste" then return false end
    return K.LIVE[view] and pickKey == nil and M ~= nil and (M.Fighting() or Newer()) or false
end
function Mini.Rebuild()
    if not frame then return end
    dirty = false
    wipe(list)
    wipe(subTip)
    model, raidSum = nil, nil
    if pickKey ~= K.RAID then wipe(raidMemo) end
    if View() == "rolls" then
        live = false
        RollRows()
        Mini.Draw()
        return
    end
    live = WantLive() and LiveView()
    if live then
        fight = nil
        Mini.Draw()
        return
    end
    local fights = Fights()
    local f = fights and Chosen(fights)
    local wait = f ~= nil and pickKey == nil and Pending()
    if wait then
        f = nil
        dirty = true
    end
    fight = f
    local rate = K.RATE[View()]
    if not f then
        local key = scanning and "tl.scanning" or (wait and "sum.busy" or "gpmini.nofight")
        Title(ns.T(key))
        if not (rate and LiveRows(View() == "hps")) and not wait then
            Only(ns.T(scanning and "tl.scanning" or "gpmini.none"))
        end
        Mini.Draw()
        return
    end
    if pickKey == K.RAID then
        if RaidRows(f) then
            Mini.Draw()
            return
        end
        pickKey = nil
    end
    local s, more = Ask(f)
    if s then
        FightRows(f, s)
    else
        if more then dirty = true end
        if not (rate and pickKey == nil and LiveRows(View() == "hps")) then
            Title(FightTitle(f))
            Only(ns.T("sum.busy"))
        end
    end
    Mini.Draw()
end
local function PaintTabs(key)
    for i = 1, #K.VIEWS do
        local k = K.VIEWS[i]
        local b = tabs[k]
        local on = k == key
        if b.active ~= on then
            b.active = on
            Kit.RoundTint(b, on or b.hovered, on)
        end
    end
    local dps = key == "dps"
    Put(modeText, ns.T(dps and "mini.dps." .. DpsMode() or "mini.view." .. key))
    Shown(dpsBtn, dps)
    Shown(dpsArrow, dps)
    if dps then dpsBtn:SetWidth(floor(modeText:GetStringWidth() + 0.5) + dpsArrow:GetWidth() + 4) end
    if K.RATE[key] or key == "rolls" or key == "deaths" then
        chat.tip = ns.T(key == "rolls" and "roll.report.tip" or key == "deaths" and "report.tip.deaths"
            or (key == "hps" and "report.tip.heal" or "report.tip"))
    end
end
local function PlaceRail()
    local n, step = #K.VIEWS, K.TAB + K.TABGAP
    if not tabs[K.VIEWS[n]] then return end
    local cols = ceil(n / max(1, floor((frame:GetHeight() + K.TABGAP) / step)))
    local per = ceil(n / cols)
    local reach = K.OUT + cols * step
    local l, r, edge = frame:GetLeft(), frame:GetRight(), UIParent:GetRight()
    local side = "LEFT"
    if l and r and edge and l < reach and r + reach <= edge then side = "RIGHT" end
    if side == railSide and per == railPer then return end
    railSide, railPer = side, per
    local left = side == "LEFT"
    for i = 1, n do
        local b = tabs[K.VIEWS[i]]
        local x = K.OUT + floor((i - 1) / per) * step
        local y = -((i - 1) % per) * step
        b:ClearAllPoints()
        if left then
            b:SetPoint("TOPRIGHT", frame, "TOPLEFT", -x, y)
        else
            b:SetPoint("TOPLEFT", frame, "TOPRIGHT", x, y)
        end
        b.tipAnchor = left and "ANCHOR_LEFT" or "ANCHOR_RIGHT"
    end
end
local function SetView(key)
    Saved().view = key
    drill = nil
    pool.offset = 0
    PaintTabs(key)
    if key == "faults" and ns.Panel and ns.Panel.SetAlert then ns.Panel.SetAlert("gp", false) end
    Mini.Rebuild()
end
function Mini.SetView(key)
    if frame and frame:IsShown() and K.KNOWN[key] then SetView(key) end
end
function Mini.View()
    return View()
end
local function Fighting()
    local M = ns.Meter
    if M then return M.Fighting() and true or false end
    return UnitAffectingCombat("player") and true or false
end
local function Watch()
    local combat = Fighting()
    if combat ~= wasCombat then
        wasCombat = combat
        dirty = true
    end
    local E = ns.Encounters
    local top = E and E.Ready() and E.Fights()[1]
    if not top then return end
    local k = Key(top)
    if k == seenTop then return end
    seenTop = k
    local M = ns.Meter
    topN = M and M.FightN and M.FightN() or 0
    dirty = true
end
local function Rolled()
    if frame and frame:IsShown() and View() == "rolls" then Mini.Rebuild() end
end
local function Tick(self, elapsed)
    acc = acc + elapsed
    if acc < K.TICK then return end
    acc = 0
    Watch()
    local M = ns.Meter
    local view = View()
    if WantLive() and (view == "ff" or view == "taken" or next(view == "hps" and M.heals or ns.MiniRows.LiveBy(DpsMode()))) then
        Mini.Rebuild()
        return
    end
    if live then dirty = true end
    if dirty then Mini.Rebuild() end
end
local function Choose(f)
    pickKey = f and Key(f) or nil
    pool.offset, asked = 0, nil
    Mini.Rebuild()
end
local function ChooseRaid(ref)
    pickKey, pickRef = K.RAID, ref and Key(ref) or nil
    pool.offset, asked = 0, nil
    Mini.Rebuild()
end
function Mini.Pick(f)
    if not frame then return end
    local E = ns.Encounters
    local top = E and E.Ready() and E.Fights()[1]
    Choose((f and top and Key(f) ~= Key(top)) and f or nil)
end
local function Step(step)
    local E = ns.Encounters
    local fights = E and E.Ready() and E.Fights()
    if not fights then return end
    if step < 0 then
        if older then Choose(older) end
    elseif pickKey ~= nil then
        if newer == fights[1] then newer = nil end
        Choose(newer)
    end
end
local function PickMenu()
    if Kit.MenuOpenAt(head) then
        Kit.SelectClose()
        return
    end
    local E = ns.Encounters
    local fights = E and E.Ready() and E.Fights() or {}
    local ref = fight or fights[1]
    local spot = ref and ns.FightTree and ns.FightTree.Spot(ref)
    local raid = spot and spot.raid
    local items = { { text = ns.T("mini.current"), selected = pickKey == nil, func = function() Choose(nil) end } }
    if raid then
        items[2] = { text = ns.T("mini.raid"), selected = pickKey == K.RAID, func = function() ChooseRaid(ref) end }
    end
    local n = 0
    for i = 1, #fights do
        local f = fights[i]
        local sp = raid and ns.FightTree.Spot(f)
        if not raid or (sp and sp.raid == raid) then
            n = n + 1
            if n > K.PICK_MAX then break end
            items[#items + 1] = { text = PickLabel(f), selected = pickKey == Key(f), func = function() Choose(f) end }
        end
    end
    TipHide()
    Kit.Menu(items, head)
end
local function ModeLines(n, mode)
    local R, rows, sec, head = ns.MiniRows, {}, 1, nil
    local label = ns.T("mini.dps." .. mode .. ".sum")
    if live then
        local M = ns.Meter
        for who, v in pairs(R.LiveBy(mode) or {}) do
            if v > 0 then rows[#rows + 1] = { who = who, v = v } end
        end
        sec = M.FightTime()
        head = format(ns.T("report.head.mode.live"), label, ns.Clock(sec))
    else
        local s = raidSum or (fight and ns.Summary.Peek(fight))
        if not s then return {} end
        for i = 1, #s.players do
            local p = s.players[i]
            local v = R.DmgOf(p, s, mode)
            if v > 0 then rows[#rows + 1] = { who = p.name, v = v } end
        end
        sec = ns.Totals.Time(s)
        if raidSum then
            head = format(ns.T("report.head.mode.raid"), label, raidSum.n, ns.Clock(raidSum.dur))
        else
            head = format(ns.T("report.head.mode"), label, ns.EncName(fight.boss),
                ns.T(fight.killed and "report.kill" or "report.wipe"), ns.Clock(s.dur))
        end
    end
    return ns.ChatReport.Lines(head, sec, rows, n)
end
local function DeathCount(dead, tail)
    if tail > 0 then return format(ns.T("report.deaths.tail"), dead, tail) end
    return tostring(dead)
end
local function DeathLines(n)
    local R, C = ns.MiniRows, ns.ChatReport
    local out = { "" }
    local dead, tail = 0, 0
    if raidSum then
        local left = n
        for i = 1, #raidSum.parts do
            local part = raidSum.parts[i]
            local head = #out + 1
            out[head] = C.Fit("— " .. C.Plain(FightTitle(part.fight)))
            local added, d, t = R.DeathChat(out, part.fight, part.s, left)
            left, dead, tail = left - added, dead + d, tail + t
            if added == 0 then out[head] = nil end
        end
        out[1] = format(ns.T("report.head.deaths"), ns.T("mini.raid"), DeathCount(dead, tail))
        return out
    end
    local s = fight and ns.Summary.Peek(fight)
    if not s then return {} end
    local _
    _, dead, tail = R.DeathChat(out, fight, s, n)
    out[1] = C.Fit(format(ns.T("report.head.deaths"), C.Plain(FightTitle(fight)), DeathCount(dead, tail)))
    return out
end
local function ReportLines(n)
    if View() == "deaths" then return DeathLines(n) end
    local heal = View() == "hps"
    local mode = not heal and DpsMode() or "good"
    if mode ~= "good" then return ModeLines(n, mode) end
    if live then return ns.ChatReport.Live(n, heal) end
    if raidSum then
        local rows = {}
        for i = 1, #raidSum.players do
            local p = raidSum.players[i]
            local v = heal and p.heal or p.goodDmg
            if v > 0 then rows[#rows + 1] = { who = p.name, v = v } end
        end
        local head = format(ns.T(heal and "report.head.raid.heal" or "report.head.raid"), raidSum.n, ns.Clock(raidSum.dur))
        return ns.ChatReport.Lines(head, ns.Totals.Time(raidSum), rows, n)
    end
    local s = fight and ns.Summary.Peek(fight)
    if not s then return {} end
    return ns.ChatReport.Summary(fight, s, n, heal)
end
function Mini.SavePlace()
    if not frame then return end
    frame:StopMovingOrSizing()
    local l, t = frame:GetLeft(), frame:GetTop()
    local p = Saved()
    if l and t then
        p.x, p.y = floor(l + 0.5), floor(t + 0.5)
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", p.x, p.y)
    end
    p.w, p.h = floor(frame:GetWidth() + 0.5), floor(frame:GetHeight() + 0.5)
    PlaceRail()
end
local function HeadEnter()
    head.hot = true
    Kit.Text(titleText, "button.textHover")
end
local function HeadLeave()
    head.hot = false
    Kit.Text(titleText, "text.title")
end
local function BarEnter(self, foot)
    if not ns.Tip then return end
    local key = View()
    local lines = { { kind = "head", left = ns.T("mini.view." .. key) } }
    for i = 1, #subTip do lines[#lines + 1] = subTip[i] end
    lines[#lines + 1] = { kind = "text", left = ns.T("mini.view." .. key .. ".tip") }
    if foot then lines[#lines + 1] = { kind = "foot", key = "lmb", left = ns.T(foot) } end
    ns.Tip.Show(self, lines)
end
local function RowButton(kind, parent)
    local b = Kit.Button(parent or frame, nil, kind)
    Kit.RoundButton(b)
    Kit.ExactSize(b)
    Kit.Bind(b.text, "GameFontNormalSmall")
    b.tipAnchor = "ANCHOR_TOP"
    return b
end
local function Measure(text)
    gauge:SetText(text)
    return floor(gauge:GetStringWidth() + 0.5)
end
local function Dims()
    titleh, rowh = Kit.FontGrow(K.TITLEH), Kit.FontGrow(K.ROWH)
    pctw = Kit.FontGrow(K.PCTW)
    amtw, ratew = Measure(ns.Short(888880000)) + 2, Measure(ns.Rate(888880)) + 2
    wipe(leadWs)
    top0 = K.PAD + titleh + K.GAP
    seatTop, chainMask = nil, nil
end
local function Size(b, w)
    b:SetWidth(w or floor(b.text:GetStringWidth() + K.VIEWPAD + 0.5))
    b:SetHeight(titleh)
end
local function Seat()
    bar:SetHeight(titleh)
    local sh = titleh + K.STRIPH
    strip:SetHeight(sh)
    close:ClearAllPoints()
    close:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -K.CORNERX, K.LIFT + floor((sh - K.CORNER) / 2))
    frame:SetClampRectInsets(0, 0, K.LIFT + sh, 0)
    Size(give)
    Size(clearBtn)
    Size(prevBtn, titleh)
    Size(nextBtn, titleh)
    local cs = min(titleh, Kit.FontGrow(K.CHAT_SIZE))
    Kit.PlateSize(chat, cs)
    local ps = Kit.FontGrow(K.PICK_ICON)
    pickBtn.icon:SetWidth(ps)
    pickBtn.icon:SetHeight(ps)
    pickBtn:SetWidth(ps + 6)
    pickBtn:SetHeight(ps + 6)
    local chatW = chat:GetWidth() + K.CHAINGAP
    local right = {
        dps = amtw + ratew + 8 + chatW, hps = amtw + ratew + 8 + chatW,
        faults = give:GetWidth() + Kit.FontGrow(30),
        deaths = Measure(format(ns.T("mini.deaths.tail"), 88, 88)),
        ff = Measure(ns.Short(888888)),
        taken = amtw + ratew + 8,
        rolls = Measure(format(ns.T("roll.throws"), 888)) + chatW + clearBtn:GetWidth() + K.CHAINGAP,
    }
    local topW = 0
    local was = modeText:GetText()
    for i = 1, #K.VIEWS do
        local key = K.VIEWS[i]
        modeText:SetText(ns.T("mini.view." .. key))
        topW = max(topW, floor(modeText:GetStringWidth() + 0.5) + (right[key] or 0))
    end
    local ps0 = Kit.FontGrow(K.PICK_ICON)
    dpsArrow.icon:SetWidth(ps0)
    dpsArrow.icon:SetHeight(ps0)
    dpsArrow:SetWidth(ps0 + 6)
    dpsArrow:SetHeight(ps0 + 6)
    dpsBtn:SetHeight(titleh)
    local modes = ns.MiniRows.DPS_MODES
    for i = 1, #modes do
        modeText:SetText(ns.T("mini.dps." .. modes[i]))
        topW = max(topW, floor(modeText:GetStringWidth() + 0.5) + dpsArrow:GetWidth() + 4 + right.dps)
    end
    modeText:SetText(was)
    if View() == "dps" then dpsBtn:SetWidth(floor(modeText:GetStringWidth() + 0.5) + dpsArrow:GetWidth() + 4) end
    topW = K.PAD * 2 + 4 + K.NAMEGAP + topW
    local stripW = K.STRIPPAD * 2 + pickBtn:GetWidth() + K.TITLE_MIN + K.NAMEGAP + prevBtn:GetWidth() * 2
        + K.STRIPGAP + K.CORNER * 2 + K.CORNERGAP + K.CORNERX
    local minW = min(K.MAX_W, max(K.MIN_W, topW, stripW))
    local rail = #K.VIEWS * (K.TAB + K.TABGAP) - K.TABGAP
    local minH = min(K.MAX_H, max(K.MIN_H, rail, top0 + K.FOOT + rowh * 4 + 14))
    frame:SetMinResize(minW, minH)
    if frame:GetWidth() < minW then frame:SetWidth(minW) end
    if frame:GetHeight() < minH then frame:SetHeight(minH) end
    PlaceRail()
end
local function TabClick(b)
    if not b.active then SetView(b.key) end
end
local function BuildTabs()
    for i = 1, #K.VIEWS do
        local key = K.VIEWS[i]
        local b = Round(frame, K.VIEW_ICON[key], K.TAB)
        b.key = key
        b.tipTitle = ns.T("mini.view." .. key)
        b.tip = ns.T("mini.view." .. key .. ".tip")
        b.onClick = TabClick
        tabs[key] = b
    end
end
local function SetDpsMode(m)
    if m == DpsMode() then return end
    Saved().dpsMode = m
    drill = nil
    pool.offset = 0
    PaintTabs(View())
    Mini.Rebuild()
end
local function DpsMenu()
    if Kit.MenuOpenAt(dpsBtn) then
        Kit.SelectClose()
        return
    end
    local items, modes, now = { { text = ns.T("mini.dps.pick"), isTitle = true } }, ns.MiniRows.DPS_MODES, DpsMode()
    for i = 1, #modes do
        local m = modes[i]
        items[#items + 1] = { text = ns.T("mini.dps." .. m), tip = ns.T("mini.dps." .. m .. ".tip"), selected = m == now,
            func = function() SetDpsMode(m) end }
    end
    TipHide()
    Kit.Menu(items, dpsBtn)
end
local function BuildDpsMode()
    dpsBtn = CreateFrame("Button", nil, bar)
    dpsBtn:SetPoint("LEFT", bar, "LEFT", 0, 0)
    dpsBtn:SetFrameLevel(bar:GetFrameLevel() + 2)
    dpsBtn:SetHeight(K.TITLEH)
    dpsBtn:SetWidth(K.TITLEH)
    dpsBtn:RegisterForDrag("LeftButton")
    dpsBtn:SetScript("OnDragStart", function() frame:StartMoving() end)
    dpsBtn:SetScript("OnDragStop", function() Mini.SavePlace() end)
    dpsBtn:SetScript("OnClick", DpsMenu)
    dpsBtn:SetScript("OnEnter", function(self)
        Kit.Text(modeText, "button.textHover")
        BarEnter(self, "mini.dps.pick")
    end)
    dpsBtn:SetScript("OnLeave", function()
        Kit.Text(modeText, "text.title")
        TipHide()
    end)
    dpsArrow = Kit.IconButton(bar, nil, K.PICK_ICON)
    Kit.Arrow(dpsArrow.icon, false)
    dpsArrow:SetPoint("LEFT", modeText, "RIGHT", 0, 0)
    dpsArrow:SetFrameLevel(bar:GetFrameLevel() + 3)
    dpsArrow:EnableMouse(false)
    dpsBtn:Hide()
    dpsArrow:Hide()
end
local function BuildWin()
    close = Round(frame, "close", K.CORNER)
    close.tipTitle = ns.T("kit.win.close")
    close.onClick = function()
        if ns.Shell then ns.Shell.Hide() else frame:Hide() end
    end
    restore = Round(frame, "expand", K.CORNER)
    restore.tipTitle = ns.T("kit.strip.restore")
    restore.tip = ns.T("mini.restore.tip")
    restore.onClick = function()
        if raidSum then OpenRaid() else OpenFull(not live and fight or nil) end
    end
    restore:SetPoint("RIGHT", close, "LEFT", -K.CORNERGAP, 0)
    bar = CreateFrame("Button", nil, frame)
    bar:SetPoint("TOPLEFT", frame, "TOPLEFT", K.PAD, -K.PAD)
    bar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -K.PAD, -K.PAD)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    bar:SetScript("OnDragStart", function() frame:StartMoving() end)
    bar:SetScript("OnDragStop", function() Mini.SavePlace() end)
    bar:SetScript("OnDoubleClick", function() restore.onClick(restore) end)
    bar:SetScript("OnEnter", function(self) BarEnter(self) end)
    bar:SetScript("OnLeave", TipHide)
    modeText = Kit.Str(bar, "GameFontNormal")
    modeText:SetPoint("LEFT", bar, "LEFT", 2, 0)
    modeText:SetJustifyH("LEFT")
    modeText:SetWordWrap(false)
    Kit.Text(modeText, "text.title")
    BuildDpsMode()
end
local function NavButton(label, tip, step)
    local b = RowButton(nil, strip)
    b.text:SetText(label)
    b.tipTitle = ns.T(tip)
    b.onClick = function() Step(step) end
    return b
end
local function BuildHead()
    BuildTabs()
    BuildWin()
    strip = CreateFrame("Frame", nil, frame)
    strip:SetPoint("BOTTOMLEFT", frame, "TOPLEFT", 0, K.LIFT)
    strip:SetPoint("BOTTOMRIGHT", frame, "TOPRIGHT", -(K.CORNERX + K.CORNER * 2 + K.CORNERGAP + K.STRIPGAP), K.LIFT)
    Kit.Skin(strip, "pop")
    head = CreateFrame("Button", nil, strip)
    head:SetPoint("TOPLEFT", strip, "TOPLEFT", K.STRIPPAD, 0)
    head:SetPoint("BOTTOMRIGHT", strip, "BOTTOMRIGHT", -K.STRIPPAD, 0)
    head:EnableMouse(true)
    head:RegisterForDrag("LeftButton")
    head:SetScript("OnDragStart", function() frame:StartMoving() end)
    head:SetScript("OnDragStop", function() Mini.SavePlace() end)
    head:SetScript("OnEnter", HeadEnter)
    head:SetScript("OnLeave", HeadLeave)
    head:SetScript("OnClick", PickMenu)
    local level = head:GetFrameLevel() + 2
    pickBtn = Kit.IconButton(strip, nil, K.PICK_ICON)
    Kit.Arrow(pickBtn.icon, false)
    pickBtn:SetPoint("LEFT", head, "LEFT", 0, 0)
    pickBtn:SetFrameLevel(level)
    pickBtn:EnableMouse(false)
    pickBtn.onClick = PickMenu
    prevBtn = NavButton("<", "fl.nav.prev", -1)
    nextBtn = NavButton(">", "fl.nav.next", 1)
    prevBtn:SetFrameLevel(level)
    nextBtn:SetFrameLevel(level)
    nextBtn:SetPoint("RIGHT", head, "RIGHT", 0, 0)
    prevBtn:SetPoint("RIGHT", nextBtn, "LEFT", 0, 0)
    titleText = Kit.Str(head, "GameFontNormalSmall")
    Kit.Text(titleText, "text.title")
    titleText:SetJustifyH("LEFT")
    titleText:SetWordWrap(false)
    titleText:SetPoint("LEFT", pickBtn, "RIGHT", 2, 0)
    titleText:SetPoint("RIGHT", prevBtn, "LEFT", -K.NAMEGAP, 0)
    level = bar:GetFrameLevel() + 2
    chat = Kit.ChatButton(frame, K.CHAT_SIZE)
    chat:SetFrameLevel(level)
    chat.tip = ns.T("report.tip")
    chat.onClick = function(self)
        if View() == "rolls" then
            ns.RollPen.Report()
        elseif ns.ProofView then
            local heal, deaths = View() == "hps", View() == "deaths"
            ns.ProofView.ReportMenu(self, ReportLines, heal and "report.menu.heal" or deaths and "report.menu.deaths" or nil,
                nil, heal and "report.none.heal" or deaths and "report.none.deaths" or nil)
        end
    end
    give = RowButton("main")
    give.text:SetText(ns.T("gpmini.all"))
    give:SetFrameLevel(level)
    give.tipTitle = ns.T("gpmini.all")
    give.onClick = function()
        if fight and model then ns.GPList.Issue(fight, model.all) end
    end
    give:Hide()
    clearBtn = RowButton("quiet")
    clearBtn.text:SetText(ns.T("roll.clear"))
    clearBtn:SetFrameLevel(level)
    clearBtn.tipTitle = ns.T("roll.clear")
    clearBtn.tip = ns.T("roll.clear.tip")
    clearBtn.onClick = function() ns.RollPen.Clear() end
    clearBtn:Hide()
    subText = Kit.Str(bar, "GameFontHighlightSmall")
    subText:SetJustifyH("RIGHT")
    Kit.Text(subText, "sem.stat.dps")
    topItems = { give, clearBtn, chat, subText }
end
local function BuildGrip()
    grip = Kit.Grip(frame, K.GRIP)
    grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -2, 2)
    grip:SetFrameLevel(frame:GetFrameLevel() + 5)
    grip.tipTitle = ns.T("iso.tip.grip")
    grip.onDown = function(_, button)
        if button == "LeftButton" then
            sizing = true
            frame:StartSizing("BOTTOMRIGHT")
        end
    end
    grip.onUp = function()
        local was = sizing
        sizing = false
        Mini.SavePlace()
        if was then Mini.Draw() end
    end
end
local function Hold()
    local M = ns.Meter
    if not (M and M.Want and M.Split) then return end
    local _, kind = GetInstanceInfo()
    local on = kind == "raid" or (frame ~= nil and frame:IsShown())
    M.Want("mini", on)
    M.Split(on)
end
local zone = CreateFrame("Frame")
zone:RegisterEvent("PLAYER_ENTERING_WORLD")
zone:RegisterEvent("ZONE_CHANGED_NEW_AREA")
zone:SetScript("OnEvent", Hold)
local function Build()
    local p = Saved()
    frame = CreateFrame("Frame", "HTP_FailWatchShellMini", UIParent)
    frame:SetWidth(min(K.MAX_W, max(K.MIN_W, Num(p.w) or K.W)))
    frame:SetHeight(min(K.MAX_H, max(K.MIN_H, Num(p.h) or K.H)))
    frame:SetFrameStrata("HIGH")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:SetResizable(true)
    frame:SetMinResize(K.MIN_W, K.MIN_H)
    frame:SetMaxResize(K.MAX_W, K.MAX_H)
    frame:EnableMouse(true)
    frame:EnableMouseWheel(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self) self:StartMoving() end)
    frame:SetScript("OnDragStop", function() Mini.SavePlace() end)
    frame:SetScript("OnMouseWheel", Wheel)
    frame:SetScript("OnSizeChanged", function()
        if sizing then
            local now = GetTime()
            if now - sizedAt < K.SIZE_DRAW then return end
            sizedAt = now
        end
        PlaceRail()
        Mini.Draw()
    end)
    frame:SetScript("OnShow", Hold)
    frame:SetScript("OnHide", function()
        Mini.SavePlace()
        TipHide()
        Kit.SelectClose()
        Hold()
    end)
    frame:SetScript("OnUpdate", ns.Prof.Wrap("hot.panel", Tick))
    frame:Hide()
    frame.sized = true
    Kit.Skin(frame, "pop")
    gauge = Kit.Str(frame, "GameFontHighlightSmall")
    gauge:Hide()
    Dims()
    BuildHead()
    BuildGrip()
    Seat()
    PaintTabs(View())
end
function Mini.Show(x, y)
    if not frame then Build() end
    local p = Saved()
    x, y = Num(p.x) or x, Num(p.y) or y
    frame:ClearAllPoints()
    if x and y then
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    else
        frame:SetPoint("TOP", UIParent, "TOP", 0, -120)
    end
    pool.offset, asked = 0, nil
    wasCombat = Fighting()
    frame:Show()
    PlaceRail()
    if View() == "faults" and ns.Panel and ns.Panel.SetAlert then ns.Panel.SetAlert("gp", false) end
    Mini.Rebuild()
end
function Mini.Hide()
    if frame and frame:IsShown() then frame:Hide() end
end
function Mini.IsShown()
    return frame ~= nil and frame:IsShown() and true or false
end
function Mini.Probe()
    if not frame then return nil end
    return { frame = frame, rows = rows, list = list, mode = modeText, tabs = tabs, side = railSide, restore = restore, close = close,
             grip = grip, head = head, title = titleText, sub = subText, live = live, fight = fight, chat = chat,
             give = give, pick = pickBtn, faults = ft, model = model, pickKey = pickKey, drill = drill, clear = clearBtn, rollPens = rollPens,
             prev = prevBtn, next = nextBtn, bar = bar, strip = strip, rowTop = rowTop, raid = raidSum, tip = subTip,
             leadw = leadw, amtw = amtw, ratew = ratew, dpsBtn = dpsBtn, dpsArrow = dpsArrow, dpsMode = DpsMode() }
end
if ns.Encounters and ns.Encounters.Invalidate then hooksecurefunc(ns.Encounters, "Invalidate", Invalidated) end
if ns.GPList and ns.GPList.OnChange then ns.GPList.OnChange(GPChanged) end
if ns.RollPen then ns.RollPen.OnChange(Rolled) end
Kit.OnTheme(function()
    if not frame then return end
    Seat()
    if frame:IsShown() then Mini.Draw() end
end)
Kit.OnFont(function()
    if not frame then return end
    Dims()
    Seat()
    for k = 1, #rows do rows[k].laid = nil end
    if frame:IsShown() then Mini.Draw() end
end)
