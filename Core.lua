local ADDON_NAME, ns = ...

-- WoW Forever only. On any other client the constant is nil or differs, so the addon stays inert.
if WOW_PROJECT_ID ~= WOW_PROJECT_CAMELOT then
    return
end

local CHAT_PREFIX = "|cffc9a24bTheramore Guard|r"

-- The TOC's Version is filled in by the packager. A copy run straight from the repo still has the
-- unreplaced token, which starts with "@". Only the first character is tested, because the packager
-- would also replace the full token if it were written out here.
local function GetVersion()
    local version = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version")
    if not version or version == "" or version:sub(1, 1) == "@" then
        return "dev"
    end
    return version
end

ns.GetVersion = GetVersion

local function InitDB()
    -- Never key saved data by realm: GetRealmName() returns an empty string on Forever.
    TheramoreGuardDB = TheramoreGuardDB or {}
    ns.db = TheramoreGuardDB
end

local function PrintVersion()
    local _, _, _, interfaceVersion = GetBuildInfo()
    print(("%s: version %s, interface %s"):format(CHAT_PREFIX, GetVersion(), tostring(interfaceVersion)))
end

SLASH_THERAMOREGUARD1 = "/tg"
SlashCmdList.THERAMOREGUARD = PrintVersion

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, name)
    if event == "ADDON_LOADED" and name == ADDON_NAME then
        self:UnregisterEvent("ADDON_LOADED")
        InitDB()
    end
end)
