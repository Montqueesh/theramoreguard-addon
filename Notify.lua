-- Reminder delivery: the game side of Reminders.lua. Decides nothing itself; it asks
-- Reminders.Due what is due, shows it and records it as shown.
-- Everything here is local to the player: a chat-frame line, an on-screen message and a sound.
-- The addon sends no chat messages and no addon messages.
local _, ns = ...

-- WoW Forever only, like Core.lua.
if WOW_PROJECT_ID ~= WOW_PROJECT_CAMELOT then
    return
end

local Reminders = ns.Reminders

-- The exact in-game guild name. Not the TOC title, which has no "The".
local GUILD_NAME = "The Theramore Guard"
local CHECK_SECONDS = 30
local BRASS = { r = 0.79, g = 0.64, b = 0.29 }

local Notify = {}
ns.Notify = Notify

local started = false
local guildConfirmed = false
local lastCheck -- GetServerTime() at the previous check that was allowed to run

-- true when the character is in the guild, false when it is not, nil while the client has not
-- loaded the guild's name yet (common right after login).
local function InGuild()
    if not IsInGuild() then
        return false
    end
    local name = GetGuildInfo("player")
    if not name then
        return nil
    end
    return name == GUILD_NAME
end

local function Show(text, withSound)
    ns.Print(text)
    RaidNotice_AddMessage(RaidWarningFrame, text, BRASS)
    if withSound then
        PlaySound(SOUNDKIT.RAID_WARNING, "Master")
    end
end

-- Runs every 30 seconds and compares GetServerTime() with the reminder instants, so no timer is
-- ever set for hours ahead: a PC that slept or a long session cannot drift.
local function Check()
    local db = ns.db
    if not db then
        return
    end
    local settings = db.settings
    local inGuild = InGuild()
    guildConfirmed = inGuild == true
    -- While the guild is unknown (or wrong) nothing is shown and nothing is recorded as shown, so
    -- a reminder that passes meanwhile is caught up once the guild name arrives.
    if settings.guildOnly and not guildConfirmed then
        return
    end
    local now = GetServerTime()
    local previous = lastCheck
    lastCheck = now
    Reminders.Prune(db.shown, now)
    -- The offset is measured on every check. Right after login the calendar can be empty; server
    -- events then have no reminders until a later check reads it.
    local due = Reminders.Due(ns.Data.schedule, now, previous, db.shown, ns.MeasureServerOffset(), settings)
    for _, item in ipairs(due) do
        for _, key in ipairs(item.keys) do
            db.shown[key] = item.occurrence.start
        end
        Show(Reminders.Text(item.occurrence, now), settings.sound)
    end
end

-- /tg test: a sample reminder. Ignores the guild check, the other switches and the shown keys,
-- but follows the sound setting.
function Notify.Test()
    Show("Test reminder. Guild raid forms up in 30 minutes.", ns.db and ns.db.settings.sound)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_GUILD_UPDATE")
frame:RegisterEvent("GUILD_ROSTER_UPDATE")
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        started = true
        C_Timer.NewTicker(CHECK_SECONDS, Check)
        Check()
    elseif started and not guildConfirmed then
        -- Guild data often arrives after login: check again as soon as it does.
        Check()
    end
end)
