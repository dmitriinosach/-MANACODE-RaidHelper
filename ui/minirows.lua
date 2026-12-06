local _, ns = ...
local format = string.format
local floor = math.floor
local max = math.max
local min = math.min
local tsort = table.sort
local concat = table.concat
local BLOCK_ROWS = 10
local TARGET_COLS = 3
local TARGET_KINDS = { damageTo = true, usefulTo = true, targets = true, oozes = true }
local COUNT_KINDS = { dispels = true, casts = true, removed = true }
local HIT_KINDS = { taken = true, shades = true }
local Rows = {}
ns.MiniRows = Rows
local Short = ns.Short
local function ClassOf(who, s)
    local known = s and s.byName and s.byName[who]
    return (ns.Encounters and ns.Encounters.ClassOf(who)) or (known and known.class) or nil
end
Rows.ClassOf = ClassOf
local function Note(out, text, tone)
    out[#out + 1] = { kind = "note", left = text, tone = tone or "text.note" }
end
local function ByValue(list)
    tsort(list, function(a, b)
        if a.v ~= b.v then return a.v > b.v end
        return a.who < b.who
    end)
end
local function RateRows(out, list, sec, total)
    ByValue(list)
    local top = list[1] and list[1].v or 1
    for i = 1, #list do
        local e = list[i]
        out[#out + 1] = { kind = "row", lead = tostring(i), left = e.who, class = e.class,
            val = format("%s  %s", Short(e.v), ns.Rate(e.v / sec)), amt = Short(e.v), rate = ns.Rate(e.v / sec),
            pct = format("%d%%", floor(e.v * 100 / max(1, total) + 0.5)),
            fill = e.v / max(1, top), who = e.who, v = e.v, tip = e.tip, a = e.p or e.who, b = e.s or e.to,
            c = e.inner or e.tanks, d = e.hd }
    end
    if #list == 0 then Note(out, ns.T("sum.k.none")) end
end
Rows.DPS_MODES = { "good", "all", "boss", "waste" }
Rows.DPS_MODE = { good = true, all = true, boss = true, waste = true }
function Rows.DmgOf(p, s, mode)
    if mode == "all" then return p.dmg or 0 end
    if mode == "boss" then return p.bossDmg or 0 end
    if mode == "waste" then
        if p.raid then return p.waste or 0 end
        return ns.Waste and (ns.Waste.Of(s, p)) or 0
    end
    return ns.Totals.Good(p)
end
function Rows.LiveBy(mode)
    local M = ns.Meter
    if mode == "waste" then return nil end
    if mode == "all" then return M.whoAll end
    if mode == "boss" then return M.whoBoss end
    return M.who
end
function Rows.Tanks(s, roster)
    local set = {}
    local list = s and s.players or {}
    for i = 1, #list do
        if list[i].role == "tank" and not list[i].raid then set[list[i].name] = true end
    end
    if roster and GetNumRaidMembers then
        for i = 1, GetNumRaidMembers() do
            local n, _, _, _, _, _, _, _, _, role = GetRaidRosterInfo(i)
            if n and role == "MAINTANK" then set[n] = true end
        end
    end
    return set
end
function Rows.HealSplit(who, to, tanks)
    local tank, raid, self = 0, 0, 0
    for dst, v in pairs(to or {}) do
        if tanks[dst] then
            tank = tank + v
        elseif dst == who then
            self = self + v
        else
            raid = raid + v
        end
    end
    return tank, raid, self
end
local function SplitLines(out, who, to, tanks)
    local tank, raid, self = Rows.HealSplit(who, to, tanks)
    local total = tank + raid + self
    if total <= 0 then return end
    out[#out + 1] = { kind = "sub", left = ns.T("mini.heal.to") }
    local parts = { { "mini.heal.tanks", tank }, { "mini.heal.raid", raid }, { "mini.heal.self", self } }
    for i = 1, #parts do
        local v = parts[i][2]
        if v > 0 then
            out[#out + 1] = { kind = "row", left = ns.T(parts[i][1]),
                right = format("%s  %d%%", Short(v), floor(v * 100 / total + 0.5)) }
        end
    end
end
local function BeforeFeet(lines, extra)
    if #extra == 0 then return end
    local at = #lines + 1
    while at > 1 and lines[at - 1].kind == "foot" do at = at - 1 end
    for i = #extra, 1, -1 do table.insert(lines, at, extra[i]) end
end
local function LiveTip(who, d)
    local M = ns.Meter
    local lines = ns.BadgeTips.Live(who, d.class, d.label, d.v, d.sec, (d.heal and M.healAb or M.whoAb)[who], d.heal)
    if d.heal then SplitLines(lines, who, d.to, d.tanks or {}) end
    lines[#lines + 1] = { kind = "foot", key = "lmb", left = ns.T(d.heal and "mini.heal.foot" or "mini.ab.foot") }
    return lines
end
function Rows.Live(out, classOf, heal, mode, tanks)
    local M = ns.Meter
    local sec = max(1, M.FightTime())
    local list, total = {}, 0
    local label = ns.T(heal and "sum.tt.heal" or ("mini.dps." .. (mode or "good") .. ".sum"))
    for who, v in pairs(heal and M.heals or Rows.LiveBy(mode) or {}) do
        if v > 0 then
            local class = classOf(who)
            list[#list + 1] = { who = who, v = v, class = class, tip = LiveTip, s = { v = v, sec = sec, label = label,
                class = class, heal = heal, to = heal and M.healTo and M.healTo[who] or nil, tanks = tanks } }
            total = total + v
        end
    end
    RateRows(out, list, sec, total)
    return sec, total / sec, total
end
local function DrillTip(p, s, inner, hd)
    local lines = inner(p, s)
    for i = 1, #lines do
        local l = lines[i]
        if l.kind == "foot" and l.key == "lmb" then
            lines[i] = { kind = "foot", key = "lmb", left = ns.T(hd and "mini.heal.foot" or "mini.ab.foot") }
        end
    end
    if hd then
        local extra = {}
        SplitLines(extra, p.name, hd.to, hd.tanks)
        BeforeFeet(lines, extra)
    end
    return lines
end
function Rows.Dps(out, s, heal, mode, healed, tanks)
    local sec = max(1, ns.Totals.Time(s))
    local list, total = {}, 0
    local tip = (mode == "waste" and not heal) and ns.BadgeTips.Player or DrillTip
    for i = 1, #s.players do
        local p = s.players[i]
        local v = heal and (p.heal or 0) or Rows.DmgOf(p, s, mode)
        if v > 0 then
            list[#list + 1] = { who = p.name, v = v, class = p.class or ClassOf(p.name, s), p = p, s = s,
                tip = p.raid and ns.BadgeTips.RaidPlayer or tip, inner = not p.raid and ns.BadgeTips.Player or nil,
                hd = heal and not p.raid and { to = healed and healed.to[p.name], tanks = tanks or {} } or nil }
            total = total + v
        end
    end
    RateRows(out, list, sec, total)
    return total / sec, total
end
local function AbTip(name, r)
    local hits = r.c > 0 and format(ns.T("sum.ab.crit"), r.n, floor(r.c * 100 / max(1, r.n) + 0.5))
        or format(ns.T("sum.ab.hits"), r.n)
    return {
        { kind = "head", left = name, right = Short(r.a) },
        { kind = "row", left = ns.T("mini.ab.hits"), right = hits },
        { kind = "row", left = ns.T("mini.ab.avg"), right = Short(r.a / max(1, r.n)) },
        { kind = "foot", key = "lmb", left = ns.T("sum.tt.foot") },
        { kind = "foot", key = "rmb", left = ns.T("mini.ab.back") },
    }
end
function Rows.Abilities(out, who, class, own, pets, rest, sec)
    out[#out + 1] = { kind = "head", left = "‹  " .. who, back = true }
    return Rows.AbilityRows(out, who, class, own, pets, rest, sec)
end
function Rows.AbilityRows(out, who, class, own, pets, rest, sec)
    local list, total = {}, rest and rest.a or 0
    for key, r in pairs(own or {}) do
        if r.a > 0 then
            list[#list + 1] = { who = key, v = r.a, r = r, pet = r.pet }
            total = total + r.a
        end
    end
    for key, r in pairs(pets or {}) do
        if r.a > 0 then
            list[#list + 1] = { who = key, v = r.a, r = r, pet = true }
            total = total + r.a
        end
    end
    ByValue(list)
    local top = list[1] and list[1].v or 1
    sec = max(1, sec)
    for i = 1, #list do
        local e = list[i]
        local name = e.who == ns.Totals.MELEE_KEY and ns.T("sum.ab.melee") or e.who
        if e.pet then name = format(ns.T("mini.ab.pet"), name) end
        local icon = e.r.id and ns.Effects and ns.Effects.IconById(e.r.id)
        out[#out + 1] = { kind = "row", lead = tostring(i), left = icon and format("|T%s:0|t %s", icon, name) or name,
            class = class, val = format("%s  %s", Short(e.v), ns.Rate(e.v / sec)), amt = Short(e.v), rate = ns.Rate(e.v / sec),
            pct = format("%d%%", floor(e.v * 100 / max(1, total) + 0.5)), fill = e.v / max(1, top), who = who, ab = true,
            tip = AbTip, a = name, b = e.r }
    end
    if rest and rest.n > 0 then Note(out, format(ns.T("mini.rest"), rest.n, Short(rest.a))) end
    if #list == 0 then Note(out, ns.T("mini.ab.none")) end
    return total
end
local HEAL_TO_MAX = 10
local function TargetTip(name, v, total)
    return {
        { kind = "head", left = name, right = format("%s  %d%%", Short(v), floor(v * 100 / max(1, total) + 0.5)) },
        { kind = "foot", key = "lmb", left = ns.T("sum.tt.foot") },
        { kind = "foot", key = "rmb", left = ns.T("mini.ab.back") },
    }
end
function Rows.HealDrill(out, who, class, own, rest, sec, to, tanks, s, note)
    out[#out + 1] = { kind = "head", left = "‹  " .. who, back = true }
    sec = max(1, sec)
    local list, total, top = {}, 0, 1
    for dst, v in pairs(to or {}) do
        if v > 0 then
            list[#list + 1] = { who = dst, v = v, tank = tanks[dst] == true }
            total = total + v
            if v > top then top = v end
        end
    end
    tsort(list, function(a, b)
        if a.tank ~= b.tank then return a.tank end
        if a.v ~= b.v then return a.v > b.v end
        return a.who < b.who
    end)
    local tank = Rows.HealSplit(who, to, tanks)
    out[#out + 1] = { kind = "head", left = ns.T("mini.heal.to"), who = who, ab = true,
        val = total > 0 and format(ns.T("mini.heal.share"), floor(tank * 100 / total + 0.5)) or nil }
    if note then Note(out, note) end
    local role = ns.Kit and ns.Kit.RolePicFile and format("|T%s:0|t ", ns.Kit.RolePicFile("tank")) or ""
    for i = 1, min(HEAL_TO_MAX, #list) do
        local e = list[i]
        out[#out + 1] = { kind = "row", lead = tostring(i), left = (e.tank and role or "") .. e.who,
            class = ClassOf(e.who, s), val = format("%s  %s", Short(e.v), ns.Rate(e.v / sec)), amt = Short(e.v),
            rate = ns.Rate(e.v / sec), pct = format("%d%%", floor(e.v * 100 / max(1, total) + 0.5)), fill = e.v / top,
            who = who, ab = true, tip = TargetTip, a = e.who, b = e.v, c = total }
    end
    if #list > HEAL_TO_MAX then
        local more = 0
        for i = HEAL_TO_MAX + 1, #list do more = more + list[i].v end
        Note(out, format(ns.T("mini.rest"), #list - HEAL_TO_MAX, Short(more)))
    end
    out[#out + 1] = { kind = "head", left = ns.T("mini.ab.with"), who = who, ab = true }
    return Rows.AbilityRows(out, who, class, own, nil, rest, sec)
end
local FF_TIP = 6
local function TopLines(out, caption, map, total, icon)
    local list = {}
    for key, v in pairs(map or {}) do list[#list + 1] = { who = key, v = v } end
    if #list == 0 then return end
    ByValue(list)
    out[#out + 1] = { kind = "sub", left = caption }
    for i = 1, min(FF_TIP, #list) do
        local e = list[i]
        out[#out + 1] = { kind = "row", left = icon and icon(e.who) or e.who,
            right = format("%s  %d%%", Short(e.v), floor(e.v * 100 / max(1, total) + 0.5)) }
    end
    if #list > FF_TIP then
        local rest = 0
        for i = FF_TIP + 1, #list do rest = rest + list[i].v end
        out[#out + 1] = { kind = "note", left = format(ns.T("mini.rest"), #list - FF_TIP, Short(rest)) }
    end
end
local function FriendlyTip(who, d, class)
    local total = d.by[who] or 0
    local lines = { { kind = "head", left = who, right = Short(total), class = class } }
    TopLines(lines, ns.T("mini.ff.to"), d.to[who], total)
    TopLines(lines, ns.T("mini.ab.with"), d.ab[who], total, function(label)
        local id = d.id[label]
        local icon = id and ns.Effects and ns.Effects.IconById(id)
        return icon and format("|T%s:0|t %s", icon, label) or label
    end)
    return lines
end
function Rows.Friendly(out, d, classOf)
    local list, total = {}, 0
    for who, v in pairs(d.by) do
        if v > 0 then
            list[#list + 1] = { who = who, v = v }
            total = total + v
        end
    end
    ByValue(list)
    local top = list[1] and list[1].v or 1
    for i = 1, #list do
        local e = list[i]
        local class = classOf(e.who)
        out[#out + 1] = { kind = "row", lead = tostring(i), left = e.who, class = class, val = Short(e.v),
            pct = format("%d%%", floor(e.v * 100 / max(1, total) + 0.5)), fill = e.v / max(1, top), who = e.who,
            tip = FriendlyTip, a = e.who, b = d, c = class }
    end
    if #list == 0 then Note(out, ns.T("mini.ff.none")) end
    return total
end
local function TakenTip(who, d, class)
    local total = d.by[who] or 0
    local lines = { { kind = "head", left = who, right = Short(total), class = class } }
    local ab, sums = d.ab[who] or {}, {}
    for key, r in pairs(ab) do sums[key] = r.a end
    TopLines(lines, ns.T("mini.ab.with"), sums, total, function(key)
        local r = ab[key]
        local name = key == ns.Totals.MELEE_KEY and ns.T("sum.ab.melee") or key
        local icon = r and r.id and ns.Effects and ns.Effects.IconById(r.id)
        return icon and format("|T%s:0|t %s", icon, name) or name
    end)
    TopLines(lines, ns.T("mini.taken.from"), d.from[who], total)
    lines[#lines + 1] = { kind = "foot", key = "lmb", left = ns.T("mini.ab.foot") }
    lines[#lines + 1] = { kind = "foot", key = "rmb", left = ns.T("sum.tt.foot.r") }
    return lines
end
function Rows.Taken(out, d, classOf, sec)
    local list, total = {}, 0
    for who, v in pairs(d.by) do
        if v > 0 then
            local class = classOf(who)
            list[#list + 1] = { who = who, v = v, class = class, tip = TakenTip, p = who, s = d, inner = class }
            total = total + v
        end
    end
    RateRows(out, list, max(1, sec), total)
    return total
end
function Rows.Raid(fights, peek)
    local sum = { raid = true, dur = 0, combat = 0, players = {}, byName = {}, n = 0, miss = 0, parts = {} }
    for i = 1, #fights do
        local f = fights[i]
        local s = peek(f)
        if s then
            sum.n = sum.n + 1
            sum.dur = sum.dur + ns.Totals.Time(s)
            sum.combat = sum.combat + ns.Totals.Active(s)
            sum.parts[#sum.parts + 1] = { fight = f, s = s }
            for k = 1, #s.players do
                local p = s.players[k]
                local m = sum.byName[p.name]
                if not m then
                    m = { raid = true, name = p.name, class = p.class or ClassOf(p.name, s), dmg = 0, goodDmg = 0, heal = 0,
                          bossDmg = 0, waste = 0, deaths = 0, tries = 0 }
                    sum.byName[p.name] = m
                    sum.players[#sum.players + 1] = m
                end
                m.dmg = m.dmg + (p.dmg or 0)
                m.goodDmg = m.goodDmg + ns.Totals.Good(p)
                m.bossDmg = m.bossDmg + (p.bossDmg or 0)
                m.waste = m.waste + Rows.DmgOf(p, s, "waste")
                m.heal = m.heal + (p.heal or 0)
                m.deaths = m.deaths + (p.deaths or 0)
                m.tries = m.tries + 1
            end
        else
            sum.miss = sum.miss + 1
        end
    end
    tsort(sum.parts, function(a, b)
        if a.fight.from ~= b.fight.from then return a.fight.from > b.fight.from end
        return tostring(a.fight.boss) < tostring(b.fight.boss)
    end)
    return sum
end
local GRADE_TONE = { red = "text.bad", yellow = "text.warn", green = "text.good" }
local function DeathList(s)
    local list = {}
    for i = 1, #s.players do
        local p = s.players[i]
        for k = 1, #(p.deathInfo or {}) do list[#list + 1] = { p = p, d = p.deathInfo[k] } end
    end
    tsort(list, function(a, b)
        if a.d.t ~= b.d.t then return a.d.t < b.d.t end
        return a.p.name < b.p.name
    end)
    return list
end
local function DeathRows(out, f, s, list)
    local tail = 0
    for i = 1, #list do
        local p, d = list[i].p, list[i].d
        local k = d.killer
        local what = ns.T("sum.tt.nokiller")
        if k then what = k.spell == "#melee" and ns.T("tl.swing") or tostring(k.spell) end
        if d.tail then tail = tail + 1 end
        local tone = d.tail and "text.note" or GRADE_TONE[d.grade or ""]
        out[#out + 1] = { kind = "row", lead = ns.Clock(max(0, d.t - f.from)), left = p.name,
            class = p.class or ClassOf(p.name, s), val = what, valTone = tone,
            pct = k and (k.amount or 0) > 0 and Short(k.amount) or "", pctTone = tone,
            who = p.name, at = d.t, fight = f, death = true, tip = ns.BadgeTips.DeathLog, a = p, b = d, c = f }
    end
    return tail
end
local function DeathSub(n, tail)
    if tail > 0 then return format(ns.T("mini.deaths.tail"), n - tail, tail) end
    return tostring(n)
end
function Rows.Deaths(out, f, s)
    local list = DeathList(s)
    local tail = DeathRows(out, f, s, list)
    if #list == 0 then Note(out, ns.T("mini.nodeaths"), "text.good") end
    return DeathSub(#list, tail)
end
function Rows.DeathChat(out, f, s, n)
    local list = DeathList(s)
    local added, dead, tail = 0, 0, 0
    for i = 1, #list do
        local p, d = list[i].p, list[i].d
        if d.tail then
            tail = tail + 1
        else
            dead = dead + 1
            if added < n then
                added = added + 1
                local k = d.killer
                local what = ns.T("sum.tt.nokiller")
                if k then
                    what = k.spell == "#melee" and ns.T("tl.swing")
                        or ns.Proof and ns.Proof.Link(k.id, ns.ChatReport.Plain(k.spell)) or ns.ChatReport.Plain(k.spell)
                    if (k.amount or 0) > 0 then what = what .. " " .. Short(k.amount) end
                end
                out[#out + 1] = format(ns.T("report.death.row"), dead, ns.Clock(max(0, d.t - f.from)), p.name, what)
            end
        end
    end
    return added, dead, tail
end
function Rows.RaidDeaths(out, sum, title)
    local n, tail = 0, 0
    for i = 1, #sum.parts do
        local f, s = sum.parts[i].fight, sum.parts[i].s
        local list = DeathList(s)
        if #list > 0 then
            out[#out + 1] = { kind = "head", left = title(f), val = tostring(#list), fight = f }
            n = n + #list
            tail = tail + DeathRows(out, f, s, list)
        end
    end
    if n == 0 then Note(out, ns.T("mini.nodeaths"), "text.good") end
    return DeathSub(n, tail)
end
local function Columns(b, view)
    local keep = {}
    for c = b.def.lead and 2 or 1, #view.cols - 1 do
        local sum = 0
        for i = 1, #view.rows do sum = sum + (view.rows[i].vals[c] or 0) end
        if sum > 0 and #keep < TARGET_COLS then keep[#keep + 1] = c end
    end
    return keep
end
local function Pick(list, keep)
    local out = {}
    for i = 1, #keep do out[i] = list[keep[i]] end
    return concat(out, " / ")
end
local function Value(b, who, v)
    local kind = b.def.kind
    if COUNT_KINDS[kind] then return tostring(v) end
    if (HIT_KINDS[kind] or b.def.soak) and b.hits then return format("%s x%d", Short(v), b.hits[who] or 0) end
    return Short(v)
end
function Rows.Cells(b, s)
    local view = TARGET_KINDS[b.def.kind] and ns.Targets and ns.Targets.View(b, function(who) return ClassOf(who, s) end)
    local cells, keep = {}, view and Columns(b, view) or {}
    if not view then return nil, cells, keep end
    for i = 1, #view.rows do cells[view.rows[i].who] = view.rows[i] end
    return #keep > 0 and Pick(view.cols, keep) or nil, cells, keep
end
function Rows.ByWho(b)
    local list = {}
    for who, v in pairs(b.by) do
        if v > 0 then list[#list + 1] = { who = who, v = v } end
    end
    ByValue(list)
    return list
end
function Rows.Pick(r, keep)
    return Pick(r.cells, keep)
end
local function BlockRows(b, s, out)
    local label = ns.T(b.label or b.def.label)
    local count = COUNT_KINDS[b.def.kind]
    local head = { kind = "head", left = label, val = count and tostring(b.total) or Short(max(0, b.total)) }
    out[#out + 1] = head
    local list = Rows.ByWho(b)
    local cols, cells, keep = Rows.Cells(b, s)
    if cols then head.val = cols .. "  " .. head.val end
    local chat = {}
    head.chat = { title = cols and format("%s (%s)", label, cols) or label, rows = chat }
    local top = list[1] and list[1].v or 1
    local shown = min(BLOCK_ROWS, #list)
    for i = 1, #list do
        local e = list[i]
        local r = cells[e.who]
        local val = Value(b, e.who, e.v)
        if r and #keep > 0 then val = Pick(r.cells, keep) end
        local pct = format("%d%%", floor(e.v * 100 / max(1, b.total) + 0.5))
        chat[i] = { who = e.who, val = val, rest = { pct } }
        if i <= shown then
            local class = ClassOf(e.who, s)
            out[#out + 1] = { kind = "row", lead = tostring(i), left = e.who, class = class, val = val, pct = pct,
                fill = e.v / max(1, top), lines = r and r.lines or nil, tip = not r and ns.BadgeTips.Row or nil, a = b,
                b = e.who, c = e.v, d = class, who = e.who }
        end
    end
    if #list > shown then Note(out, format(ns.T("mini.more"), #list - shown)) end
    if #list == 0 then Note(out, ns.T("sum.k.none")) end
end
local function SpellKey(id)
    return ns.SpellKey and ns.SpellKey(id) or id
end
local function NpcKey(id)
    return ns.NpcKeyOf and ns.NpcKeyOf(id) or id
end
local function RuleKeys(f)
    local spells, npcs = {}, {}
    local rules = ns.Penalties and ns.Penalties.Rules(f.boss, ns.Penalties.DiffOf(f)) or {}
    for i = 1, #rules do
        local r = rules[i]
        ns.SpellSet(r.spells, spells)
        ns.NpcSet(r.targets, npcs)
        ns.NpcSet(r.srcs, npcs)
        if r.npc then npcs[NpcKey(tonumber(r.npc) or r.npc)] = true end
    end
    return spells, npcs
end
local function Linked(def, spells, npcs)
    local list = def.spells or {}
    for i = 1, #list do
        if spells[SpellKey(list[i])] then return true end
    end
    if def.spell and spells[SpellKey(def.spell)] then return true end
    list = def.names or {}
    for i = 1, #list do
        if npcs[NpcKey(list[i])] then return true end
    end
    return def.npc ~= nil and npcs[NpcKey(def.npc)] == true
end
local function Peaks(st)
    local peak, above = 0, 0
    local eps = st and st.eps or {}
    for k = 1, #eps do
        local pk = eps[k].pk or 0
        if pk > peak then peak = pk end
        if st.over and pk > st.over then above = above + 1 end
    end
    return peak, above
end
local function OverOf(s, i)
    if s.badges[i].kind ~= "stack" then return nil end
    for k = 1, #s.players do
        local st = s.players[k].badges and s.players[k].badges[i]
        if st and st.over then return st.over end
    end
    return nil
end
function Rows.Over(s, i)
    local list = {}
    for k = 1, #s.players do
        local p = s.players[k]
        local st = p.badges and p.badges[i]
        local peak, above = Peaks(st)
        if above > 0 then list[#list + 1] = { who = p.name, v = above, peak = peak, p = p, st = st } end
    end
    tsort(list, function(a, b)
        if a.v ~= b.v then return a.v > b.v end
        if a.peak ~= b.peak then return a.peak > b.peak end
        return a.who < b.who
    end)
    return list
end
local function StackRows(s, i, over, out)
    local bd = s.badges[i]
    local list = Rows.Over(s, i)
    local title = format(ns.T("mini.over"), ns.T(bd.tip or ""), over)
    local chat = {}
    out[#out + 1] = { kind = "head", left = title, val = tostring(#list), chat = { title = title, rows = chat } }
    local top = list[1] and list[1].v or 1
    for k = 1, #list do
        local e = list[k]
        local val, pct = format(ns.T("mini.peak"), e.peak), format("x%d", e.v)
        chat[k] = { who = e.who, val = val, rest = { pct } }
        if k <= BLOCK_ROWS then
            out[#out + 1] = { kind = "row", lead = tostring(k), left = e.who, class = e.p.class or ClassOf(e.who, s),
                val = val, pct = pct, fill = e.v / max(1, top), tip = ns.StackTips and ns.StackTips.Badge or nil,
                a = e.st, b = bd, who = e.who }
        end
    end
    if #list > BLOCK_ROWS then Note(out, format(ns.T("mini.more"), #list - BLOCK_ROWS)) end
    if #list == 0 then Note(out, ns.T("stk.never"), "text.good") end
end
function Rows.Important(f, s)
    local out = {}
    local spells, npcs = RuleKeys(f)
    for i = 1, #s.blocks do
        local b = s.blocks[i]
        local hidden = ns.SumHide and ns.SumHide.Hidden(f.boss, b.def)
        if b.by and not hidden and (TARGET_KINDS[b.def.kind] or Linked(b.def, spells, npcs)) then
            out[#out + 1] = { b = b }
        end
    end
    for i = 1, #(s.badges or {}) do
        local over = OverOf(s, i)
        if over then out[#out + 1] = { i = i, over = over } end
    end
    return out
end
function Rows.IsCount(b)
    return COUNT_KINDS[b.def.kind] == true
end
function Rows.HasHits(b)
    return (HIT_KINDS[b.def.kind] or b.def.soak) and b.hits ~= nil or false
end
function Rows.Targets(out, f, s)
    local list = Rows.Important(f, s)
    for k = 1, #list do
        local e = list[k]
        if e.b then BlockRows(e.b, s, out) else StackRows(s, e.i, e.over, out) end
    end
    if #list == 0 then Note(out, ns.T("mini.notargets")) end
end
