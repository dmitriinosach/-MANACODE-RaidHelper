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
