local ADDON, ns = ...
local Kit = ns.Kit
local ART = "Interface\\AddOns\\" .. ADDON .. "\\art\\kit\\"
local BLANK = ART .. "blank"
local FILE = { open = ART .. "hand_open", grab = ART .. "hand_grab" }
local SIZE = 28
local hand
local handTex
local state
local function Follow(self)
    local u = UIParent:GetEffectiveScale()
    local x, y = GetCursorPosition()
    self:ClearAllPoints()
    self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / u, y / u)
    SetCursor(BLANK)
end
local function Hand()
    if hand then return hand end
    hand = CreateFrame("Frame", nil, UIParent)
    hand:SetFrameStrata("TOOLTIP")
    hand:SetWidth(SIZE)
    hand:SetHeight(SIZE)
    hand:EnableMouse(false)
    handTex = hand:CreateTexture(nil, "OVERLAY")
    handTex:SetAllPoints()
    hand:SetScript("OnUpdate", Follow)
    hand:Hide()
    return hand
end
function Kit.HandCursor(want)
    if want == state then return end
    state = want
    if not want then
        if hand then hand:Hide() end
        ResetCursor()
        return
    end
    local f = Hand()
    handTex:SetTexture(FILE[want] or FILE.open)
    Follow(f)
    if not f:IsShown() then f:Show() end
end
function Kit.HandState()
    return state
end
