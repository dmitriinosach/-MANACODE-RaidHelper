local ADDON, root = ...
root = ManaCodeRaidHelper or root
root.Lead = root.Lead or {}
local ns = root.Lead
local A = {}
ns.AutoPull = A
local WAIT = 2
local AGAIN = 30
local function yells()
    return root.autoPull or {}
end
local last = {}
local pending
local function opts()
    local db = ns.Store.DB()
    db.autoPull = db.autoPull or {}
    return db.autoPull
end
function A.Enabled(id)
    return opts()[id] and true or false
end
function A.Toggle(id)
    local o = opts()
    o[id] = not o[id] or nil
    ns.Session.Changed()
end
function A.Secs(id)
    local out = {}
    for _, y in ipairs(yells()) do
        if y.id == id and out[#out] ~= y.sec then out[#out + 1] = y.sec end
    end
    return out
end
function A.Match(msg)
    if type(msg) ~= "string" then return nil end
    for _, y in ipairs(yells()) do
        if msg:find(y.say, 1, true) then return y.id, y.sec end
    end
    return nil
end
local function pulling()
    local P = root.PullTimer
    if not (P and P.Clock) then return false end
    local kind, left = P.Clock()
    return kind == "pull" and left ~= nil and left > 0
end
local function dbm()
    return ns.Timers.Slash("/dbm")
end
A.Cmd = dbm
local function fire(sec)
    sec = math.floor(sec)
    local run = dbm()
    if sec < 3 or not run then return false end
    run("pull " .. sec)
    return true
end
local f = ns.NewFrame("Frame")
f:Hide()
function A.OnYell(msg, now)
    local id, sec = A.Match(msg)
    if not id or not A.Enabled(id) then return false end
    if last[id] and now - last[id] < AGAIN then return false end
    if not dbm() or not ns.RaidCmd.Officer() then return false end
    last[id] = now
    if ns.RaidCmd.Leader() then return fire(sec) end
    pending = { at = now + WAIT, sec = sec - WAIT }
    f:Show()
    return true
end
function A.Tick(now)
    if not pending or now < pending.at then return false end
    local p = pending
    pending = nil
    f:Hide()
    if pulling() then return false end
    return fire(p.sec)
end
ns.Listen(f, "CHAT_MSG_MONSTER_YELL")
f:SetScript("OnEvent", function(_, _, msg)
    A.OnYell(msg, GetTime())
end)
f:SetScript("OnUpdate", function()
    A.Tick(GetTime())
end)
