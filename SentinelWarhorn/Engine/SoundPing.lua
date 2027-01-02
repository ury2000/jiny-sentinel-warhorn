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

SoundPing.BUILTIN_DURATIONS = {
    tauren = 0.92,
    bell = 0.42,
}

SoundPing.DEFAULT_FILE_DURATION = 2.5
SoundPing.KIT_TIMEOUT = 10.0

local lastPlayedAt = {}
local detectorAttached = false
local previewCallback = nil
local previewPlaying = false
local previewHandle = nil
local previewGen = 0
local finishFrame = nil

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

local function NotifyPreviewState(isPlaying)
    previewPlaying = isPlaying and true or false
    if type(previewCallback) == "function" then
        previewCallback(previewPlaying)
    end
end

local function EnsureFinishListener()
    if finishFrame or not CreateFrame then
        return
    end
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "SOUNDKIT_FINISHED")
    f:SetScript("OnEvent", function(_, event, soundHandle)
        if event == "SOUNDKIT_FINISHED" and previewPlaying and previewHandle ~= nil and soundHandle == previewHandle then
            previewHandle = nil
            previewGen = previewGen + 1
            NotifyPreviewState(false)
        end
    end)
    finishFrame = f
end

function SoundPing.SetPreviewCallback(cb)
    previewCallback = cb
end

function SoundPing.IsPreviewPlaying()
    return previewPlaying
end

function SoundPing.StopPreview()
    local handle = previewHandle
    previewHandle = nil
    previewGen = previewGen + 1
    if handle and StopSound then
        pcall(StopSound, handle)
    end
    if previewPlaying then
        NotifyPreviewState(false)
    end
end

local function TryPlayKit(id, ch)
    if not PlaySound then
        return false, nil
    end
    local ok, willPlay, handle = pcall(PlaySound, id, ch, false, true)
    if ok and willPlay ~= false then
        return true, handle
    end
    return false, nil
end

local function TryPlayFile(idOrPath, ch)
    if not PlaySoundFile then
        return false, nil
    end
    local ok, willPlay, handle = pcall(PlaySoundFile, idOrPath, ch)
    if ok and willPlay ~= false then
        return true, handle
    end
    return false, nil
end

function SoundPing.PlaySoundSpec(mode, customId, channel)
    local normMode = NormalizeMode(mode)
    if normMode == "off" then
        return false, "off", nil, nil, nil
    end
    local ch = (channel == "SFX") and "SFX" or SoundPing.DEFAULT_CHANNEL

    local builtinPath = SoundPing.BUILTIN_FILES[normMode]
    if builtinPath then
        local ok, handle = TryPlayFile(builtinPath, ch)
        if ok then
            return true, "ok", handle, "file", SoundPing.BUILTIN_DURATIONS[normMode] or SoundPing.DEFAULT_FILE_DURATION
        end
        return false, "play_fail", nil, nil, nil
    end

    if normMode == "custom" then
        local id = SoundPing.SanitizeId(customId)
        if not id then
            return false, "invalid_id", nil, nil, nil
        end
        if not PlaySound and not PlaySoundFile then
            return false, "no_api", nil, nil, nil
        end
        -- SoundKitIDs are typically < 250k; FileDataIDs are typically larger.
        -- Try the likelier API first, then fall back automatically if rejected.
        local rawHint = type(customId) == "string" and string.lower(customId) or ""
        local preferFile = rawHint:find("playsoundfile", 1, true) ~= nil
            or (rawHint:find("playsound", 1, true) == nil and id >= 250000)

        if preferFile then
            local okFile, hFile = TryPlayFile(id, ch)
            if okFile then
                return true, "ok", hFile, "file", SoundPing.DEFAULT_FILE_DURATION
            end
            local okKit, hKit = TryPlayKit(id, ch)
            if okKit then
                return true, "ok", hKit, "kit", SoundPing.KIT_TIMEOUT
            end
        else
            local okKit, hKit = TryPlayKit(id, ch)
            if okKit then
                return true, "ok", hKit, "kit", SoundPing.KIT_TIMEOUT
            end
            local okFile, hFile = TryPlayFile(id, ch)
            if okFile then
                return true, "ok", hFile, "file", SoundPing.DEFAULT_FILE_DURATION
            end
        end
        return false, "play_fail", nil, nil, nil
    end

    return false, "invalid_mode", nil, nil, nil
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
    EnsureFinishListener()
    SoundPing.StopPreview()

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
    local played, reason, handle, _, duration = SoundPing.PlaySoundSpec(mode, customId, channel)
    if played then
        previewHandle = handle
        previewGen = previewGen + 1
        local myGen = previewGen
        NotifyPreviewState(true)
        local timeout = tonumber(duration) or SoundPing.DEFAULT_FILE_DURATION
        if C_Timer and C_Timer.After and timeout > 0 then
            C_Timer.After(timeout, function()
                if previewGen == myGen and previewPlaying then
                    previewHandle = nil
                    NotifyPreviewState(false)
                end
            end)
        end
    elseif ns.Print and ns.L then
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
