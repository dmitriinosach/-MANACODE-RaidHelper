local ADDON, ns = ...
local Kit = ns.Kit
local ROLE_ART = "Interface\\AddOns\\" .. ADDON .. "\\art\\kit\\round_"
local ROLE = { tank = "tank", heal = "heal", dd = "dd", TANK = "tank", HEALER = "heal", DAMAGER = "dd", healer = "heal", dps = "dd" }
function Kit.RoundPic(tex, file)
    tex:SetTexture(file)
    tex:SetTexCoord(0, 1, 0, 1)
end
function Kit.RolePicFile(role)
    return ROLE_ART .. (ROLE[role or "dd"] or "dd")
end
function Kit.RolePic(tex, role)
    Kit.RoundPic(tex, Kit.RolePicFile(role))
end
