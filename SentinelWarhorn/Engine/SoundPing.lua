local ADDON, ns = ...

local SoundPing = {}
ns.SoundPing = SoundPing

SoundPing.MODES = { "tauren", "bell", "custom", "off" }
SoundPing.DEFAULT_CHANNEL = "Master"
SoundPing.DEFAULT_COOLDOWN = 2.5

SoundPing.BUILTIN_FILES = {
    tauren = "Interface\\AddOns\\SentinelWarhorn\\Assets\\TaurenWarhorn.ogg",
    bell = "Interface\\AddOns\\SentinelWarhorn\\Assets\\DryBell.ogg",
}

local lastPlayedAt = {}
local detectorAttached = false

local function NormalizeMode(mode)
    if mode == "soundkit" or mode == "filedata" then
        return "custom"
    end
    if mode == "tauren" or mode == "bell" or mode == "custom" or mode == "off" then
        return mode
    end
    return "tauren"
end

function SoundPing.SanitizeId(raw)
    if raw == nil then
        return nil
    end
    local str = tostring(raw):gsub("^%s+", ""):gsub("%s+$", "")
    if str == "" then
        return nil
    end
    local numStr = str:match("^(%d+)$") or str:match("(%d+)")
    if not numStr then
        return nil
    end
    local id = tonumber(numStr)
    if not id or id <= 0 then
        return nil
    end
    return id
end

function SoundPing.GetConfig()
    local db = ns.db or {}
    local mode = NormalizeMode(db.pingMode)
    local customId = SoundPing.SanitizeId(db.pingCustomId)
    return mode, customId, SoundPing.DEFAULT_CHANNEL
end

function SoundPing.IsCustomMode(mode)
    return NormalizeMode(mode) == "custom"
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

local function TryPlayKit(id, ch)
    if not PlaySound then
        return false
    end
    local ok, willPlay = pcall(PlaySound, id, ch)
    return ok and willPlay ~= false
end

local function TryPlayFile(idOrPath, ch)
    if not PlaySoundFile then
        return false
    end
    local ok, willPlay = pcall(PlaySoundFile, idOrPath, ch)
    return ok and willPlay ~= false
end

function SoundPing.PlaySoundSpec(mode, customId, channel)
    local normMode = NormalizeMode(mode)
    if normMode == "off" then
        return false, "off"
    end
    local ch = (channel == "SFX") and "SFX" or SoundPing.DEFAULT_CHANNEL

    local builtinPath = SoundPing.BUILTIN_FILES[normMode]
    if builtinPath then
        if TryPlayFile(builtinPath, ch) then
            return true, "ok"
        end
        return false, "play_fail"
    end

    if normMode == "custom" then
        local id = SoundPing.SanitizeId(customId)
        if not id then
            return false, "invalid_id"
        end
        if not PlaySound and not PlaySoundFile then
            return false, "no_api"
        end
        -- SoundKitIDs are typically < 250k; FileDataIDs are typically larger.
        -- Try the likelier API first, then fall back automatically if rejected.
        local rawHint = type(customId) == "string" and string.lower(customId) or ""
        local preferFile = rawHint:find("playsoundfile", 1, true) ~= nil
            or (rawHint:find("playsound", 1, true) == nil and id >= 250000)

        if preferFile then
            if TryPlayFile(id, ch) or TryPlayKit(id, ch) then
                return true, "ok"
            end
        else
            if TryPlayKit(id, ch) or TryPlayFile(id, ch) then
                return true, "ok"
            end
        end
        return false, "play_fail"
    end

    return false, "invalid_mode"
end

function SoundPing.Play(eventKey, overrideMode, cooldownSec)
    local mode, customId, channel = SoundPing.GetConfig()
    if overrideMode then
        mode = NormalizeMode(overrideMode)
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
        mode = NormalizeMode(overrideMode)
    end
    if overrideCustomId ~= nil then
        customId = overrideCustomId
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
