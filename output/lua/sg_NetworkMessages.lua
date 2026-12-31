-- Derived from ns2siege+ Custom Game Mode, ZycaR (c) 2016. MIT License,
-- Copyright (c) 2012 LoDC. The full notice and all credits are in CREDITS.txt.
--
-- siegex for build 347: door announcements sent to players.
--
-- Players are told when the front doors, the siege doors and sudden death are 60, 30 and 10
-- seconds away, and again when each one happens. The text shows in the middle of the screen
-- and is also written to the chat, so it can be read back.

kSiegeMessageTypes = enum({
    'FrontDoorOpened',
    'SiegeDoorOpened',
    'SuddenDeathActivated',
    'FrontDoorSoon',
    'SiegeDoorSoon',
    'SuddenDeathSoon',
    'SecondSiegeDoorOpened',
    'SecondSiegeDoorSoon'
})

-- The announcer lines, in sgx_doors: SiegeX's two voices with an echo, and the lines of the old Siege
-- mods (source/soundsrc/make_door_bank.py). Which are played is the server's choice (kSiegeConfig.announcer) and goes
-- with every message; each client plays the line itself when the message arrives. The second siege door has the siege
-- doors' line. "custom" is for another mod's own lines (SiegeXSetAnnouncer below); without any it sounds like voice2.
kSiegeAnnouncers = { "voice2", "voice1", "classic", "custom" }
local kAnnouncerEvents =
{
    voice1 = { bank = "sound/sgx_doors.fev", front = "/doors/voice1_front", siege = "/doors/voice1_siege", sudden = "/doors/voice1_sudden" },
    voice2 = { bank = "sound/sgx_doors.fev", front = "/doors/voice2_front", siege = "/doors/voice2_siege", sudden = "/doors/voice2_sudden" },
    classic = { bank = "sound/sgx_doors.fev", front = "/doors/classic_front", siege = "/doors/classic_siege", sudden = "/doors/classic_sudden" }
}

kSiegeAnnouncerSounds = { }

for index, name in ipairs(kSiegeAnnouncers) do
    local events, sounds = kAnnouncerEvents[name] or kAnnouncerEvents.voice2, { }
    if GetFileExists and GetFileExists(events.bank) then
        sounds[kSiegeMessageTypes.FrontDoorOpened] = PrecacheAsset(events.bank .. events.front)
        sounds[kSiegeMessageTypes.SiegeDoorOpened] = PrecacheAsset(events.bank .. events.siege)
        sounds[kSiegeMessageTypes.SuddenDeathActivated] = PrecacheAsset(events.bank .. events.sudden)
        sounds[kSiegeMessageTypes.SecondSiegeDoorOpened] = sounds[kSiegeMessageTypes.SiegeDoorOpened]
    end
    kSiegeAnnouncerSounds[index] = sounds
end

-- For other mods: their own lines, heard with the announcer setting at "custom" (MANUAL.txt, section 12). To be called
-- while the game loads, the same on server and client, best from a "post" file hook on this file. A line that is left
-- out, or whose bank is missing, stays voice2's; the warnings before are silent unless given. false makes one silent.
local kCustomLines =
{
    front = kSiegeMessageTypes.FrontDoorOpened,
    siege = kSiegeMessageTypes.SiegeDoorOpened,
    siege2 = kSiegeMessageTypes.SecondSiegeDoorOpened,
    sudden = kSiegeMessageTypes.SuddenDeathActivated,
    frontSoon = kSiegeMessageTypes.FrontDoorSoon,
    siegeSoon = kSiegeMessageTypes.SiegeDoorSoon,
    siege2Soon = kSiegeMessageTypes.SecondSiegeDoorSoon,
    suddenSoon = kSiegeMessageTypes.SuddenDeathSoon
}
local customGiven = false

function SiegeXSetAnnouncer(lines)

    if type(lines) ~= "table" then
        Shared.Message("[SiegeX] SiegeXSetAnnouncer needs a table of sounds")
        return false
    end

    local sounds, taken = { }, { }
    for messageType, sound in pairs(kSiegeAnnouncerSounds[1]) do
        sounds[messageType] = sound
    end

    for name, sound in pairs(lines) do
        local messageType = kCustomLines[name]
        local bank = type(sound) == "string" and string.match(sound, "^(.-%.fev)/.")
        if not messageType then
            Shared.Message("[SiegeX] SiegeXSetAnnouncer: unknown line \"" .. tostring(name) .. "\", ignored")
        elseif sound == false then
            sounds[messageType] = nil
            taken[name] = true
        elseif not bank then
            Shared.Message("[SiegeX] SiegeXSetAnnouncer: " .. name .. " must be a sound event such as \"sound/mymod.fev/doors/front\", or false. Ignored")
        elseif GetFileExists and not GetFileExists(bank) then
            Shared.Message("[SiegeX] SiegeXSetAnnouncer: " .. bank .. " is missing, " .. name .. " ignored")
        else
            sounds[messageType] = PrecacheAsset(sound)
            taken[name] = true
        end
    end

    -- The second siege door has the siege doors' line unless it has one of its own.
    if taken.siege and not taken.siege2 then
        sounds[kCustomLines.siege2] = sounds[kCustomLines.siege]
    end
    if taken.siegeSoon and not taken.siege2Soon then
        sounds[kCustomLines.siege2Soon] = sounds[kCustomLines.siegeSoon]
    end

    kSiegeAnnouncerSounds[#kSiegeAnnouncers] = sounds
    customGiven = next(taken) ~= nil
    return customGiven

end

Shared.RegisterNetworkMessage("SiegeMessage",
{
    type = "enum kSiegeMessageTypes",
    seconds = "integer (0 to 3600)",
    announcer = "integer (1 to 4)"      -- index into kSiegeAnnouncers
})

if Server then

    local toldNoCustom = false

    local function GetAnnouncer()

        for index, name in ipairs(kSiegeAnnouncers) do
            if kSiegeConfig and kSiegeConfig.announcer == name then
                if name == "custom" and not customGiven and not toldNoCustom then
                    toldNoCustom = true
                    Shared.Message("[SiegeX] announcer is \"custom\", but no mod has brought sounds for it. voice2 is heard")
                end
                return index
            end
        end

        return 1

    end

    function SendSiegeMessage(team, messageType, seconds)

        if not team or not messageType or not GetGamerules():GetGameStarted() then
            return
        end

        local message = { type = messageType, seconds = math.floor(seconds or 0), announcer = GetAnnouncer() }

        team:ForEachPlayer(function(player)
            Server.SendNetworkMessage(player, "SiegeMessage", message, true)
        end)

    end

end

if Client then

    local kSiegeMessages =
    {
        [kSiegeMessageTypes.FrontDoorOpened] = "Front doors are open!",
        [kSiegeMessageTypes.SiegeDoorOpened] = "Siege doors are open!",
        [kSiegeMessageTypes.SuddenDeathActivated] = "Sudden death! No more repairs on command structures!",
        [kSiegeMessageTypes.FrontDoorSoon] = "Front doors open in %d seconds",
        [kSiegeMessageTypes.SiegeDoorSoon] = "Siege doors open in %d seconds",
        [kSiegeMessageTypes.SuddenDeathSoon] = "Sudden death in %d seconds",
        [kSiegeMessageTypes.SecondSiegeDoorOpened] = "Second siege door is open!",
        [kSiegeMessageTypes.SecondSiegeDoorSoon] = "Second siege door opens in %d seconds"
    }

    local function OnSiegeMessage(message)

        local text = kSiegeMessages[message.type]
        if not text then
            return
        end

        text = string.format(text, message.seconds or 0)

        local player = Client.GetLocalPlayer()
        if player and HasMixin(player, "TeamMessage") then
            player:SetTeamMessage(string.UTF8Upper(text))
        end

        if ChatUI_AddSystemMessage then
            ChatUI_AddSystemMessage(text)
        end

        local sounds = kSiegeAnnouncerSounds[message.announcer] or kSiegeAnnouncerSounds[1]
        local sound = sounds[message.type]
        if sound then
            if StartSoundEffect then
                StartSoundEffect(sound)
            else
                Shared.PlaySound(nil, sound)
            end
        end

    end

    Client.HookNetworkMessage("SiegeMessage", OnSiegeMessage)

end
