local _, ns = ...
local Ext = { VERSION = 1, errors = 0 }
ns.ShellExt = Ext
ManaCodeRaidHelperShell = Ext
local PREFIX = "ext:"
local ORDER = 55
local broken = {}
local function Safe(key, fn, ...)
    if not fn or broken[key] then return end
    local ok, err = pcall(fn, ...)
    if ok then return end
    broken[key] = true
    Ext.errors = Ext.errors + 1
    local handler = geterrorhandler and geterrorhandler()
    if handler then handler(err) end
end
local function Key(key)
    return PREFIX .. key
end
function Ext.Page(key, def)
    if type(key) ~= "string" or type(def) ~= "table" or type(def.build) ~= "function"
        or (type(def.label) ~= "string" and type(def.label) ~= "function") then
        return false
    end
    local id = Key(key)
    if ns.Shell.Has(id) then return false end
    local label = def.label
    ns.Shell.Register(id, {
        label = function()
            if type(label) == "function" then
                local ok, text = pcall(label)
                return ok and tostring(text) or key
            end
            return label
        end,
        order = tonumber(def.order) or ORDER,
        build = function(page)
            Safe(id, def.build, page)
            Safe(id, def.size, page, page:GetWidth(), page:GetHeight())
        end,
        OnShow = function(page) Safe(id, def.show, page) end,
        OnHide = function(page) Safe(id, def.hide, page) end,
        OnSize = function(page, w, h) Safe(id, def.size, page, w, h) end,
        OnTheme = function(page) Safe(id, def.theme, page) end,
    })
    return true
end
function Ext.Has(key)
    return ns.Shell.Has(Key(key))
end
function Ext.Open(key)
    if ns.Shell.Has(Key(key)) then ns.Shell.Open(Key(key)) end
end
function Ext.Toggle(key)
    if ns.Shell.Has(Key(key)) then ns.Shell.Toggle(Key(key)) end
end
function Ext.IsOpen(key)
    return ns.Shell.IsOpen(Key(key))
end
function Ext.Hide()
    ns.Shell.Hide()
end
function Ext.Broken(key)
    return broken[Key(key)] == true
end
Ext.ABSENT = {
    { key = "tactics", addon = "ManaCode_Tactics", url = "https://github.com/dmitriinosach/-MANACODE-Tactics/releases",
        loc = "shell.absent.tactics" },
}
local APP_KEY = nil
APP_KEY = ".updater"
local Kit = ns.Kit
local ABS_W = 460
local ABS_GAP = 10
local function AbsentOff(a)
    if not GetAddOnInfo then return false end
    local _, _, _, _, _, reason = GetAddOnInfo(a.addon)
    return reason ~= nil and reason ~= "MISSING"
end
local function AbsentBuild(page, a)
    local off = AbsentOff(a)
    local box = CreateFrame("Frame", nil, page)
    box:SetPoint("CENTER", page, "CENTER", 0, 20)
    page.absent = box
    local lines = {}
    local function Line(font, text, token)
        local fs = Kit.Str(box, font)
        fs:SetJustifyH("CENTER")
        fs:SetText(text)
        if token then Kit.Text(fs, token) end
        lines[#lines + 1] = fs
        return fs
    end
    Kit.Title(Line("GameFontNormalLarge", ns.T(a.loc .. (off and ".off" or ".missing"))))
    Line("GameFontHighlight", ns.T(a.loc .. ".what"), "text.secondary")
    if off then
        Line("GameFontHighlight", ns.T(a.loc .. ".on"), "text.primary")
    else
        Line("GameFontHighlight", ns.T(a.loc .. ".get"), "text.primary")
        if APP_KEY then Line("GameFontHighlight", ns.T(a.loc .. APP_KEY), "text.primary") end
        box.field = ns.About.LinkField(box, a.url, Kit.GrowH(24, "GameFontHighlightSmall"), ns.T(a.loc .. ".tab"), nil)
    end
    box.lines = lines
end
local function AbsentSize(page, w)
    local box = page.absent
    if not box then return end
    local width = math.max(200, math.min(math.floor(ABS_W * Kit.FontScale("GameFontHighlight", true) + 0.5), w - 40))
    box:SetWidth(width)
    local y = 0
    for i, fs in ipairs(box.lines) do
        fs:ClearAllPoints()
        fs:SetWidth(width)
        fs:SetPoint("TOP", box, "TOP", 0, -y)
        y = y + fs:GetStringHeight() + (i == 1 and ABS_GAP * 1.5 or ABS_GAP)
    end
    if box.field then
        box.field:ClearAllPoints()
        box.field:SetWidth(width)
        box.field:SetPoint("TOP", box, "TOP", 0, -(y + ABS_GAP))
        y = y + ABS_GAP + box.field:GetHeight()
    end
    box:SetHeight(math.max(1, y))
end
function Ext.Absent(a)
    if IsAddOnLoaded and IsAddOnLoaded(a.addon) then return false end
    return Ext.Page(a.key, {
        label = function() return ns.T(a.loc .. ".tab") end,
        build = function(page) AbsentBuild(page, a) end,
        size = function(page, w) AbsentSize(page, w) end,
        theme = function(page) AbsentSize(page, page:GetWidth()) end,
    })
end
local login = CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    for _, a in ipairs(Ext.ABSENT) do Ext.Absent(a) end
end)
