local ADDON, ns = ...

local SoundPing = {}
ns.SoundPing = SoundPing

SoundPing.MODES = { "tauren", "bell", "soundkit", "filedata", "off" }
SoundPing.CHANNELS = { "Master", "SFX" }
SoundPing.DEFAULT_COOLDOWN = 2.5

SoundPing.BUILTIN_FILES = {
    tauren = "Interface\\AddOns\\SentinelWarhorn\\Assets\\TaurenWarhorn.ogg",
    bell = "Interface\\AddOns\\SentinelWarhorn\\Assets\\DryBell.ogg",
}

local lastPlayedAt = {}
local detectorAttached = false

function SoundPing.SanitizeId(raw)
    if raw == nil then
        return nil
    end
    local str = tostring(raw):gsub("^%s+", ""):gsub("%s+$", "")
    if str == "" or not str:match("^%d+$") then
        return nil
    end
    local id = tonumber(str)
    if not id or id <= 0 then
        return nil
    end
    return id
end

function SoundPing.GetConfig()
    local db = ns.db or {}
    local mode = db.pingMode
    if mode ~= "tauren" and mode ~= "bell" and mode ~= "soundkit" and mode ~= "filedata" and mode ~= "off" then
        mode = "tauren"
    end
    local channel = db.pingChannel
    if channel ~= "Master" and channel ~= "SFX" then
        channel = "Master"
    end
    local customId = SoundPing.SanitizeId(db.pingCustomId)
    return mode, customId, channel
end

function SoundPing.IsCustomMode(mode)
    return mode == "soundkit" or mode == "filedata"
end

function SoundPing.CanPlay(eventKey, cooldownSec)
    local key = eventKey or "default"
    local cd = cooldownSec ~= nil and tonumber(cooldownSec) or SoundPing.DEFAULT_COOLDOWN
    if not cd or cd <= 0 then
        return true
    end
    local now = GetTime and GetTime() or 0
    local prev = lastPlayedAt[key]
    if prev and (now - prev) < cd then
        return false
    end
    return true
end

function SoundPing.PlaySoundSpec(mode, customId, channel)
    if mode == "off" then
        return false, "off"
    end
    local ch = (channel == "SFX") and "SFX" or "Master"

    local builtinPath = SoundPing.BUILTIN_FILES[mode]
    if builtinPath then
        if not PlaySoundFile then
            return false, "no_api"
        end
        local ok, willPlay = pcall(PlaySoundFile, builtinPath, ch)
        if not ok or willPlay == false then
            return false, "play_fail"
        end
        return true, "ok"
    end

    if mode == "soundkit" then
        local id = SoundPing.SanitizeId(customId)
        if not id then
            return false, "invalid_id"
        end
        if not PlaySound then
            return false, "no_api"
        end
        local ok, willPlay = pcall(PlaySound, id, ch)
        if not ok or willPlay == false then
            return false, "play_fail"
        end
        return true, "ok"
    end

    if mode == "filedata" then
        local id = SoundPing.SanitizeId(customId)
        if not id then
            return false, "invalid_id"
        end
        if not PlaySoundFile then
            return false, "no_api"
        end
        local ok, willPlay = pcall(PlaySoundFile, id, ch)
        if not ok or willPlay == false then
            return false, "play_fail"
        end
        return true, "ok"
    end

    return false, "invalid_mode"
end

function SoundPing.Play(eventKey, overrideMode, cooldownSec)
    local mode, customId, channel = SoundPing.GetConfig()
    if overrideMode then
        mode = overrideMode
    end
    if mode == "off" then
        return false, "off"
    end
    local key = eventKey or "default"
    if not SoundPing.CanPlay(key, cooldownSec) then
        return false, "cooldown"
    end
    local played, reason = SoundPing.PlaySoundSpec(mode, customId, channel)
    if played then
        lastPlayedAt[key] = GetTime and GetTime() or 0
    end
    return played, reason
end

function SoundPing.Preview(overrideMode, overrideCustomId, overrideChannel)
    local mode, customId, channel = SoundPing.GetConfig()
    if overrideMode ~= nil then
        mode = overrideMode
    end
    if overrideCustomId ~= nil then
        customId = SoundPing.SanitizeId(overrideCustomId)
    end
    if overrideChannel ~= nil then
        channel = overrideChannel
    end
    local played, reason = SoundPing.PlaySoundSpec(mode, customId, channel)
    if not played and ns.Print and ns.L then
        if reason == "invalid_id" then
            ns.Print(ns.L.MSG_SOUND_INVALID_ID)
        elseif reason == "play_fail" or reason == "no_api" then
            ns.Print(ns.L.MSG_SOUND_PLAY_FAIL)
        end
    end
    return played, reason
end

function SoundPing.AttachDetector()
    if detectorAttached or not ns.Detector or not ns.Detector.RegisterCallback then
        return false
    end
    detectorAttached = true
    ns.Detector.RegisterCallback(function(eventName)
        if eventName == "OMW_ALERT_ACTIVATED" then
            SoundPing.Play("omw")
        end
    end)
    return true
end
