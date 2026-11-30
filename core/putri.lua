local _, ns = ...
local band = bit.band
local format = string.format
local find = string.find
local max = math.max
local floor = math.floor
local min = math.min
local concat = table.concat
local tsort = table.sort
local F_BY_PLAYER = ns.F.BY_PLAYER
local ENTER_GAP = 5
local OOZE_SLOTS = { "rt", "gt", "ov", "gv" }
local ONLY = { ov = "green", gv = "red" }
local GLYPH = "|T%s:0:0:0:0:64:64:5:59:5:59|t"
local Putri = {}
ns.Putri = Putri
function Putri.Begin(s, fight, pets)
    local st
    for i = 1, #s.blocks do
        local b = s.blocks[i]
        local kind = b.def.kind
        if kind == "oozes" or kind == "abom" then
            st = st or { from = fight.from, to = fight.to, byName = s.byName, pets = pets or {}, aura = {},
                         spells = {}, npcs = {}, open = {}, guids = {}, order = {} }
            b.ids = {}
            if kind == "oozes" then
                st.oz = b
                b.abom, b.eps = {}, {}
                st.fair = ns.OozeFair and ns.OozeFair.Begin(s, fight, b)
                for k, spell in pairs(b.def.auras or {}) do
                    st.aura[ns.SpellKey(spell)] = k
                    st.spells[ns.SpellKey(spell)] = true
                end
            else
                st.ab = b
                b.drv, b.hsp, b.heals = {}, {}, {}
                st.npcKey = ns.NpcKeyOf(b.def.npc)
                st.enter, st.slow, st.eat = ns.SpellKey(b.def.enter), ns.SpellKey(b.def.slow), ns.SpellKey(b.def.eat)
                st.npcs[st.npcKey] = true
                st.spells[st.enter] = true
                st.targets = {}
                ns.NpcSet(b.def.names, st.targets)
            end
        end
    end
    return st
end
local function Open(st, who, k, ts, id)
    local oz = st.oz
    local open = st.open[who]
    if not open then
        open = {}
        st.open[who] = open
    end
    if open[k] then return end
    local ep = { k = k, a = max(ts, st.from) - st.from }
    open[k] = ep
    local list = oz.eps[who]
    if not list then
        list = {}
        oz.eps[who] = list
    end
    list[#list + 1] = ep
    oz.ids[k] = oz.ids[k] or tonumber(id)
    if ONLY[k] then oz.vars = true end
end
local function Close(st, who, k, ts)
    local open = st.open[who]
    if not open then return end
    for key, ep in pairs(open) do
        if not k or key == k then
            ep.z = min(ts, st.to) - st.from
            open[key] = nil
        end
    end
end
local function AddDmg(b, who, target, tkey, amount)
    b.total = b.total + amount
    b.by[who] = (b.by[who] or 0) + amount
    local sp = b.split[who]
    if not sp then
        sp = {}
        b.split[who] = sp
    end
    sp[target] = (sp[target] or 0) + amount
    ns.Summary.Color(b, who, tkey, amount)
end
local function Stint(st, g, ts)
    local d = st.guids[g]
    if d then return d end
    local who = st.pets[g]
    if not (who and st.byName[who]) then
        who = st.pend and st.pendT and ts - st.pendT <= ENTER_GAP and st.pend or "?"
    end
    local a = max(ts, st.from)
    d = { who = who, a = a, z = a, slows = 0, casts = 0, eats = 0, energy = 0, dmg = 0, heal = {}, egive = {}, eby = {} }
    st.guids[g] = d
    st.order[#st.order + 1] = g
    return d
end
local function Abom(st, ts, sub, srcGUID, srcName, srcFlags, dstGUID, dstName, a1, a2, a4, a5, who, sk)
    local ab = st.ab
    if sk and sk == st.enter and sub == "SPELL_AURA_REMOVED" and dstName and st.byName[dstName] then
        st.pend, st.pendT = dstName, ts
        return
    end
    local npc = st.npcKey
    local srcKey, dstKey = ns.NpcKey(srcGUID), ns.NpcKey(dstGUID)
    local g = (srcKey == npc and srcGUID) or (dstKey == npc and dstGUID) or nil
    if not g then return end
    local d = Stint(st, g, ts)
    local selfPower = dstKey == npc and (sub == "SPELL_ENERGIZE" or sub == "SPELL_PERIODIC_ENERGIZE")
    if srcKey == npc and not selfPower then
        local driven = srcFlags ~= nil and band(srcFlags, F_BY_PLAYER) > 0
        if driven and ts > d.z then d.z = min(ts, st.to) end
        if sk and sk == st.slow and sub == "SPELL_AURA_APPLIED" and dstKey and st.targets[dstKey] then
            d.slows = d.slows + 1
            ab.ids.slow = ab.ids.slow or tonumber(a1)
        elseif sk and sk == st.slow and sub == "SPELL_CAST_SUCCESS" then
            d.casts = d.casts + 1
        elseif sk and sk == st.eat and sub == "SPELL_CAST_SUCCESS" then
            d.eats = d.eats + 1
            ab.ids.eat = ab.ids.eat or tonumber(a1)
        end
        local oz = st.oz
        if driven and oz and dstKey and oz.names[dstKey] and find(sub, "_DAMAGE", 1, true) then
            local amount = tonumber(sub == "SWING_DAMAGE" and a1 or a4) or 0
            d.dmg = d.dmg + amount
            if d.who ~= "?" then
                oz.abom[d.who] = (oz.abom[d.who] or 0) + amount
                if not who then
                    AddDmg(oz, d.who, dstName, dstKey, amount)
                    local swing = sub == "SWING_DAMAGE"
                    ns.Summary.Ab(oz, d.who, swing and "#swing" or tostring(a2), amount, nil, swing and 6603 or a1)
                end
            end
        end
    elseif dstKey == npc then
        if sub == "SPELL_ENERGIZE" or sub == "SPELL_PERIODIC_ENERGIZE" then
            local amount = tonumber(a4) or 0
            d.energy = d.energy + amount
            ab.power = true
            local key = (who or srcName or "?") .. " — " .. tostring(a2 or "?")
            d.egive[key] = (d.egive[key] or 0) + amount
            if who and who ~= d.who then
                local by = d.eby[who]
                if not by then
                    by = {}
                    d.eby[who] = by
                end
                local sp = tostring(a2 or "?")
                by[sp] = (by[sp] or 0) + amount
            end
        elseif find(sub, "_HEAL", 1, true) and who and st.byName[who] then
            local eff = (tonumber(a4) or 0) - (tonumber(a5) or 0)
            if eff > 0 then
                d.heal[who] = (d.heal[who] or 0) + eff
                local sp = ab.hsp[who]
                if not sp then
                    sp = {}
                    ab.hsp[who] = sp
                end
                local key = tostring(a2)
                sp[key] = (sp[key] or 0) + eff
            end
        end
    end
end
function Putri.Feed(st, ts, sub, srcGUID, srcName, srcFlags, dstGUID, dstName, a1, a2, a4, a5, who)
    if ts < st.from or ts > st.to then return end
    if sub == "UNIT_DIED" then
        if dstName and st.open[dstName] then Close(st, dstName, nil, ts) end
        return
    end
    local sk = ns.SpellOf(sub, a1)
    local k = st.oz and sk and st.aura[sk]
    if k and dstName and st.byName[dstName] then
        if sub == "SPELL_AURA_APPLIED" then
            Open(st, dstName, k, ts, a1)
        elseif sub == "SPELL_AURA_REMOVED" then
            Close(st, dstName, k, ts)
        end
        return
    end
    if st.ab then Abom(st, ts, sub, srcGUID, srcName, srcFlags, dstGUID, dstName, a1, a2, a4, a5, who, sk) end
end
function Putri.Finish(st)
    for who in pairs(st.open) do Close(st, who, nil, st.to) end
    local ab = st.ab
    if not ab then return end
    for i = 1, #st.order do
        local d = st.guids[st.order[i]]
        d.a, d.z = d.a - st.from, d.z - st.from
        ab.drv[#ab.drv + 1] = d
        for healer, v in pairs(d.heal) do
            ab.total = ab.total + v
            ab.heals[healer] = (ab.heals[healer] or 0) + v
        end
    end
    tsort(ab.drv, function(x, y) return x.a < y.a end)
end
local function T(key)
    return ns.T(key)
end
local function Put(out, kind, left, right, mid, tone)
    out[#out + 1] = { kind = kind, left = left, right = right, mid = mid, tone = tone }
end
local Short = ns.Short
local function Span(a, z)
    local Clock = ns.Clock
    return format("%s–%s", Clock(a), z and Clock(z) or "…")
end
local function Cell(v)
    return v > 0 and Short(v) or "—"
end
local function Pct(v, whole)
    return ns.Fixed(v * 100 / max(1, whole)) .. "%"
end
local function Of(eps, k)
    local out = {}
    for i = 1, #eps do
        if eps[i].k == k then out[#out + 1] = eps[i] end
    end
    return out
end
local function Periods(out, eps, k)
    local list = Of(eps, k)
    if #list == 0 then return end
    Put(out, "row", T("sum.oz." .. k), format("x%d", #list))
    local parts = {}
    for i = 1, #list do parts[i] = Span(list[i].a, list[i].z) end
    Put(out, "sub", concat(parts, ", "), nil, nil, "dim")
end
local function Could(out, eps)
    local list = {}
    for i = 1, #eps do
        if ONLY[eps[i].k] then list[#list + 1] = eps[i] end
    end
    if #list == 0 then
        Put(out, "row", T("sum.oz.can"), T("sum.oz.canboth"))
        return
    end
    tsort(list, function(x, y) return x.a < y.a end)
    Put(out, "row", T("sum.oz.can"), nil, nil, "dim")
    for i = 1, #list do
        Put(out, "sub", Span(list[i].a, list[i].z), T("sum.oz.can" .. ONLY[list[i].k]))
    end
    Put(out, "sub", T("sum.oz.rest"), T("sum.oz.canboth"), nil, "dim")
end
local function OozeTip(b, who, eps, class)
    local out = {}
    local sp = b.col and b.col[who] or {}
    out[1] = { kind = "head", left = who, right = Short(b.by[who] or 0), class = class }
    Put(out, "row", T("sum.oz.colgreen"), Short(sp[ns.NpcKeyOf(b.def.green)] or 0))
    Put(out, "row", T("sum.oz.colred"), Short(sp[ns.NpcKeyOf(b.def.red)] or 0))
    if (b.abom[who] or 0) > 0 then Put(out, "sub", T("sum.oz.fromabom"), Short(b.abom[who]), nil, "dim") end
    ns.BadgeTips.Abil(out, b.ab and b.ab[who], true)
    if b.vars then
        Put(out, "sep")
        Could(out, eps)
    end
    if #eps > 0 then Put(out, "sep") end
    for i = 1, #OOZE_SLOTS do Periods(out, eps, OOZE_SLOTS[i]) end
    local fair = b.fair and b.fair.by[who]
    if fair and ns.BadgeTips and ns.BadgeTips.OozeWhy then ns.BadgeTips.OozeWhy(out, fair, b.fair.oz) end
    return out
end
local function Heads(b, slots, fallback)
    local out = {}
    for i = 1, #slots do out[i] = b.ids[slots[i]] or (fallback and fallback[slots[i]]) or false end
    return out
end
local function OozeView(b, classOf)
    local names, seen = {}, {}
    for who in pairs(b.by) do
        seen[who] = true
        names[#names + 1] = who
    end
    for who in pairs(b.eps) do
        if not seen[who] then names[#names + 1] = who end
    end
    tsort(names, function(x, y)
        local vx, vy = b.by[x] or 0, b.by[y] or 0
        if vx ~= vy then return vx > vy end
        return x < y
    end)
    local slots, used = {}, {}
    for i = 1, #names do
        local eps = b.eps[names[i]] or {}
        for k = 1, #eps do used[eps[k].k] = true end
    end
    for i = 1, #OOZE_SLOTS do
        local k = OOZE_SLOTS[i]
        if used[k] or not ONLY[k] then slots[#slots + 1] = k end
    end
    local rows = {}
    for i = 1, #names do
        local who = names[i]
        local sp = b.col and b.col[who] or {}
        local eps = b.eps[who] or {}
        local marks = {}
        for k = 1, #slots do
            local n = #Of(eps, slots[k])
            marks[k] = n > 0 and { id = b.ids[slots[k]] or (b.def.icons and b.def.icons[slots[k]]), n = n } or false
        end
        local class = classOf and classOf(who) or nil
        rows[i] = { who = who, class = class, marks = marks,
                    cells = { Cell(b.by[who] or 0), Cell(sp[ns.NpcKeyOf(b.def.green)] or 0),
                              Cell(sp[ns.NpcKeyOf(b.def.red)] or 0) },
                    lines = OozeTip(b, who, eps, class) }
    end
    local tip = { { kind = "head", left = T(b.def.label), right = Short(b.total) } }
    local cols, heads = { T("sum.oz.colall"), T("sum.oz.colgreen"), T("sum.oz.colred") }, Heads(b, slots, b.def.icons)
    return { title = T(b.def.label), total = Short(b.total),
             cols = cols, heads = heads, rows = rows, tip = tip }
end
local function Drivers(b)
    local by, list = {}, {}
    for i = 1, #b.drv do
        local d = b.drv[i]
        local r = by[d.who]
        if not r then
            r = { who = d.who, secs = 0, slows = 0, casts = 0, eats = 0, energy = 0, dmg = 0, heal = {}, got = 0,
                  stints = {}, egive = {}, eby = {} }
            by[d.who] = r
            list[#list + 1] = r
        end
        r.secs = r.secs + max(0, d.z - d.a)
        r.slows, r.casts, r.eats = r.slows + d.slows, r.casts + d.casts, r.eats + d.eats
        r.energy, r.dmg = r.energy + d.energy, r.dmg + d.dmg
        for k, v in pairs(d.egive or {}) do r.egive[k] = (r.egive[k] or 0) + v end
        for giver, sp in pairs(d.eby or {}) do
            local to = r.eby[giver]
            if not to then
                to = {}
                r.eby[giver] = to
            end
            for k, v in pairs(sp) do to[k] = (to[k] or 0) + v end
        end
        for healer, v in pairs(d.heal) do
            r.heal[healer] = (r.heal[healer] or 0) + v
            r.got = r.got + v
        end
        r.stints[#r.stints + 1] = d
    end
    tsort(list, function(x, y) return x.secs > y.secs end)
    return list
end
local function DriverTip(b, r, class)
    local out = { { kind = "head", left = r.who, right = ns.Clock(r.secs), class = class } }
    local parts = {}
    for i = 1, #r.stints do parts[i] = Span(r.stints[i].a, r.stints[i].z) end
    Put(out, "row", T("sum.ab.drove"), concat(parts, ", "))
    Put(out, "row", T("sum.ab.slows"), format("x%d", r.slows), format(T("sum.ab.casts"), r.casts))
    Put(out, "row", T("sum.ab.eats"), format("x%d", r.eats))
    if b.power then
        Put(out, "row", T("sum.ab.energy"), tostring(r.energy))
        local es = {}
        for k, v in pairs(r.egive) do es[#es + 1] = { k = k, v = v } end
        tsort(es, function(x, y) return x.v > y.v end)
        for i = 1, #es do Put(out, "sub", es[i].k, "+" .. es[i].v) end
    else
        Put(out, "row", T("sum.ab.energy"), T("sum.ab.nopower"), nil, "dim")
    end
    if r.dmg > 0 then Put(out, "row", T("sum.ab.dmg"), Short(r.dmg)) end
    Put(out, "sep")
    Put(out, "row", T("sum.ab.healed"), Short(r.got))
    local hs = {}
    for healer, v in pairs(r.heal) do hs[#hs + 1] = { k = healer, v = v } end
    tsort(hs, function(x, y) return x.v > y.v end)
    for i = 1, #hs do Put(out, "sub", hs[i].k, Short(hs[i].v)) end
    return out
end
local function HealerTip(b, healer, v, class, energy)
    local out = { { kind = "head", left = healer, right = v > 0 and Short(v) or nil, class = class } }
    if energy then
        local es, sum = {}, 0
        for spell, x in pairs(energy) do
            es[#es + 1] = { k = spell, v = x }
            sum = sum + x
        end
        tsort(es, function(x, y) return x.v > y.v end)
        Put(out, "row", T("sum.ab.energy.gave"), tostring(sum))
        for i = 1, #es do Put(out, "sub", es[i].k, "+" .. es[i].v) end
        if v <= 0 then return out end
        Put(out, "sep")
    end
    Put(out, "row", T("sum.ab.healrow"), Short(b.heals[healer] or v))
    local parts = {}
    for spell, x in pairs(b.hsp[healer] or {}) do parts[#parts + 1] = { k = spell, v = x } end
    tsort(parts, function(x, y) return x.v > y.v end)
    for i = 1, #parts do Put(out, "sub", parts[i].k, Short(parts[i].v)) end
    return out
end
local function Glyph(id)
    local tex = id and ns.Effects.IconById(id)
    return tex and format(GLYPH, tex) or ""
end
local function HealerRows(b, r, classOf, rows, sub)
    local hs, seen = {}, {}
    for healer, v in pairs(r.heal) do
        hs[#hs + 1] = { k = healer, v = v, e = 0 }
        seen[healer] = hs[#hs]
    end
    for giver, sp in pairs(r.eby or {}) do
        local e = 0
        for _, x in pairs(sp) do e = e + x end
        local h = seen[giver]
        if not h then
            h = { k = giver, v = 0, e = 0 }
            hs[#hs + 1] = h
        end
        h.e = e
    end
    tsort(hs, function(x, y)
        if x.v ~= y.v then return x.v > y.v end
        if x.e ~= y.e then return x.e > y.e end
        return x.k < y.k
    end)
    for k = 1, #hs do
        local h = hs[k]
        local hc = classOf and classOf(h.k) or nil
        local cells = { h.v > 0 and Short(h.v) or "", h.v > 0 and Pct(h.v, r.got) or "" }
        local vals = { h.v > 0 and h.v or false, h.v > 0 and h.v or false }
        if b.power then
            cells[3], vals[3] = h.e > 0 and tostring(h.e) or "", h.e > 0 and h.e or false
        end
        rows[#rows + 1] = { who = h.k, class = hc, sub = sub, cells = cells, vals = vals, marks = {},
                            lines = HealerTip(b, h.k, h.v, hc, h.e > 0 and r.eby[h.k] or nil) }
    end
end
local function AbomView(b, classOf)
    local rows = {}
    local list = Drivers(b)
    local label = T(b.def.label)
    local tip = { { kind = "head", left = label, right = Short(b.total) } }
    for i = 1, #list do
        local r = list[i]
        local class = classOf and r.who ~= "?" and classOf(r.who) or nil
        rows[#rows + 1] = { who = Glyph(b.def.enter) .. format(T("sum.ab.drvrow"), r.who, ns.Clock(r.secs)), class = class,
                            cells = { Cell(r.got), Pct(r.got, b.total), b.power and tostring(r.energy) or nil },
                            vals = { r.got, r.got, b.power and r.energy or false }, marks = {}, lines = DriverTip(b, r, class) }
        HealerRows(b, r, classOf, rows, true)
        local lines = DriverTip(b, r, class)
        lines[1].kind = "row"
        Put(tip, "sep")
        for k = 1, #lines do tip[#tip + 1] = lines[k] end
    end
    local cols = { T("sum.ab.colheal"), T("sum.ab.colshare") }
    if b.power then cols[3] = T("sum.ab.colenergy") end
    return { title = label, total = Short(b.total), cols = cols, heads = {}, rows = rows, tip = tip }
end
local function Dec(v)
    local s = format("%.1f", v):gsub("%.0$", "")
    return ns.Dec(s)
end
local function Heat(v, top)
    if v <= 0 or top <= 0 then return false end
    if v * 3 >= top * 2 then return "text.warn" end
    if v * 3 < top then return "text.muted" end
    return false
end
local function PassBadge(s, spell)
    local key = ns.SpellKey(spell)
    for i = 1, #s.badges do
        local bd = s.badges[i]
        if bd.kind == "stack" and bd.pass and ns.SpellKey(bd.spell) == key then return i end
    end
    return nil
end
local function PlagueView(b, classOf, s)
    local i = s and PassBadge(s, b.def.spell)
    if not i then return false end
    local list, top, total = {}, 0, 0
    for k = 1, #s.players do
        local p = s.players[k]
        local st = p.badges and p.badges[i]
        if st and st.eps and st.eps[1] then
            list[#list + 1] = { p = p, st = st }
            top = max(top, st.tick or 0)
            total = total + (st.sec or 0)
        end
    end
    if #list == 0 then return false end
    tsort(list, function(x, y)
        local vx, vy = x.st.sec or 0, y.st.sec or 0
        if vx ~= vy then return vx > vy end
        return x.p.name < y.p.name
    end)
    local bd, rows = s.badges[i], {}
    for k = 1, #list do
        local p, st = list[k].p, list[k].st
        local class = classOf and classOf(p.name) or p.class
        local lines = ns.StackTips and ns.StackTips.Badge(st, bd) or {}
        lines[1] = { kind = "head", left = p.name, right = format(T("stk.sec"), Dec(st.sec or 0)), class = class }
        rows[k] = { who = p.name, class = class, marks = {},
                    cells = { Dec(st.sec or 0), tostring(#st.eps), Cell(st.tick or 0) },
                    vals = { st.sec or 0, #st.eps, st.tick or 0 },
                    tones = { false, false, Heat(st.tick or 0, top) }, lines = lines }
    end
    local tip = { { kind = "head", left = T(b.def.label) } }
    Put(tip, "row", T("sum.ub.carriers"), tostring(#list))
    Put(tip, "row", T("sum.ub.total"), format(T("stk.sec"), Dec(total)))
    if top > 0 then Put(tip, "row", T("sum.ub.coltick"), Short(top)) end
    local cols = { T("sum.ub.colsec"), T("sum.ub.coln"), T("sum.ub.coltick") }
    return { title = T(b.def.label),
             cols = cols,
             heads = {}, rows = rows, tip = tip }
end
function Putri.View(b, classOf, s)
    local kind = b.def.kind
    if kind == "oozes" and b.eps then return OozeView(b, classOf) end
    if kind == "abom" and b.drv then return AbomView(b, classOf) end
    if kind == "plague" then return PlagueView(b, classOf, s) end
    return nil
end
