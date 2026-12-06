local _, ns = ...
local format = string.format
local floor = math.floor
local max = math.max
local NO_ICON = "Interface\\Icons\\INV_Misc_QuestionMark"
local TITLE = { healdone = "rot.healdone", healin = "rot.healin", taken = "rot.taken" }
local RT = {}
ns.RotationTables = RT
RT.KEYS = { "healdone", "healin", "taken" }
local wides = {}
local ctxNow = function() return "" end
local function T(key)
    return ns.T(key)
end
local function Share(a, total)
    return format("%s  %d%%", ns.Short(a), floor(a * 100 / max(1, total) + 0.5))
end
local function Pct(n, of)
    if of <= 0 then return "—" end
    return format("%d%%", floor(n * 100 / of + 0.5))
end
local function Icon(id)
    return id and ns.SpellIcon(id) or NO_ICON
end
local function Sum(list)
    local s = 0
    for i = 1, #list do s = s + list[i].a end
    return s
end
local function HealDone(m)
    local rows, sum = {}, Sum(m.healDone)
    for i = 1, #m.healDone do
        local r = m.healDone[i]
        rows[i] = { who = r.label, icon = Icon(r.id), tone = "text.bright",
                    cells = { Share(r.a, sum), tostring(r.n), Pct(r.crit or 0, r.n) },
                    vals = { r.a, r.n, (r.crit or 0) / max(1, r.n) } }
    end
    return rows, { T("rot.col.healed"), T("rot.col.hits"), T("rot.col.crit") }
end
local function HealIn(m)
    local rows, sum = {}, Sum(m.healIn)
    for i = 1, #m.healIn do
        local r = m.healIn[i]
        rows[i] = { who = format(T("rot.pair"), r.src or "?", r.label), icon = Icon(r.id), tone = "text.bright",
                    cells = { Share(r.a, sum), Pct(r.over, r.a + r.over) },
                    vals = { r.a, r.over / max(1, r.a + r.over) } }
    end
    return rows, { T("rot.col.healed"), T("rot.col.over") }
end
local function Taken(m)
    local rows, sum = {}, Sum(m.taken)
    for i = 1, #m.taken do
        local r = m.taken[i]
        rows[i] = { who = r.src and format(T("rot.pair"), r.label, r.src) or r.label, icon = Icon(r.id),
                    tone = "text.bright",
                    cells = { Share(r.a, sum), tostring(r.n), r.n > 0 and ns.Short(r.a / r.n) or "—",
                              r.top > 0 and ns.Short(r.top) or "—", r.absorbed > 0 and ns.Short(r.absorbed) or "—",
                              r.miss > 0 and tostring(r.miss) or "—" },
                    vals = { r.a, r.n, r.n > 0 and r.a / r.n or 0, r.top, r.absorbed, r.miss } }
    end
    return rows, { T("rot.col.dmg2"), T("rot.col.n2"), T("rot.col.avg"), T("rot.col.top"), T("rot.col.abs"),
                   T("rot.col.miss") }
end
local BUILD = { healdone = HealDone, healin = HealIn, taken = Taken }
function RT.Has(m, key)
    if key == "healdone" then return #m.healDone > 0 end
    return m.raw
end
function RT.Place(parent, key, m, x, y, w, lines, wheel, ctx)
    local f = wides[key]
    if not f then
        f = ns.Badges.Wide(parent, nil, true)
        ns.Badges.ChatHead(f, function() return ctxNow() end)
        wides[key] = f
    end
    ctxNow = ctx
    f.fixed = lines
    local rows, cols = BUILD[key](m)
    f:SetModel({ title = T(TITLE[key]), cols = cols, heads = {}, rows = rows, empty = T("rot.empty"), onWheel = wheel })
    f:SetFrameLevel(parent:GetFrameLevel() + 6)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    f:Show()
    return f:Layout(w)
end
function RT.HideAll()
    for _, f in pairs(wides) do f:Hide() end
end
function RT.Frame(key)
    return wides[key]
end
