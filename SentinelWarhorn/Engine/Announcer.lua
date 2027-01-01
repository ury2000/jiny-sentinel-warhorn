local ADDON, ns = ...

local Announcer = {}
ns.Announcer = Announcer

Announcer.BURST_MAX = 3
Announcer.BURST_WINDOW = 3.0
Announcer.BURST_LOCKOUT = 3.0

Announcer.DEFAULT_TEMPLATES = {
    inc = "{zone} inc +{count} enemies",
    big = "{zone} +BIG Inc",
    clear = "{zone} safe",
    help = "Help {count} enemies at {zone}",
    helpBig = "Help BIG group at {zone}",
}

Announcer.SHORT_TEMPLATES = {
    inc = "{zone} inc +{count}",
    big = "{zone} +BIG Inc",
    clear = "{zone} safe",
    help = "Help +{count} at {zone}",
    helpBig = "Help BIG at {zone}",
}

local function SanitizeChatText(text)
    if not text then
        return ""
    end
    local cleaned = tostring(text):gsub("[\r\n]+", " "):gsub("%s+", " ")
    cleaned = cleaned:gsub("^%s+", ""):gsub("%s+$", "")
    return cleaned
end

function Announcer.GetSendChatFunc()
    if C_ChatInfo and type(C_ChatInfo.SendChatMessage) == "function" then
        return C_ChatInfo.SendChatMessage, "C_ChatInfo.SendChatMessage"
    end
    if type(_G.SendChatMessage) == "function" then
        return _G.SendChatMessage, "SendChatMessage"
    end
    return nil, "none"
end

function Announcer.IsMessagingLocked()
    if C_ChatInfo and type(C_ChatInfo.InChatMessagingLockdown) == "function" then
        local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
        if ok and locked then
            return true
        end
    end
    return false
end

function Announcer.FormatMessage(kind, zoneLabel, count)
    local db = ns.db or {}
    local tpl
    if kind == "help" then
        tpl = db.templateHelp or Announcer.DEFAULT_TEMPLATES.help
    elseif kind == "helpBig" then
        tpl = db.templateHelpBig or Announcer.DEFAULT_TEMPLATES.helpBig
    elseif kind == "big" then
        tpl = db.templateBig or Announcer.DEFAULT_TEMPLATES.big
    elseif kind == "clearCombat" then
        tpl = "{zone} clear"
    elseif kind == "clear" then
        tpl = db.templateClear or Announcer.DEFAULT_TEMPLATES.clear
    elseif kind == "omw" then
        if zoneLabel and zoneLabel ~= "" then
            return SanitizeChatText(zoneLabel .. " omw")
        end
        return "omw"
    elseif kind == "omwBare" then
        return "omw"
    else
        tpl = db.templateInc or Announcer.DEFAULT_TEMPLATES.inc
    end

    local safeZone = zoneLabel and zoneLabel ~= "" and zoneLabel or "Mid"
    local safeCount = tostring(count or 1)

    local msg = tpl:gsub("{zone}", function() return safeZone end)
    msg = msg:gsub("{count}", function() return safeCount end)
    return SanitizeChatText(msg)
end

local function GetSlashPrefix(channel)
    if channel == "INSTANCE_CHAT" then
        return "/i "
    elseif channel == "RAID" then
        return "/raid "
    elseif channel == "PARTY" then
        return "/p "
    elseif channel == "YELL" then
        return "/y "
    elseif channel == "SAY" then
        return "/s "
    end
    return "/i "
end

Announcer.GetSlashPrefix = GetSlashPrefix

-- Returns: channel (string|nil), reason ("ok"|"local"|"no_group")
function Announcer.ResolveChatChannel()
    local db = ns.db or {}
    local mode = db.channel or "AUTO"
    local inBG = ns.Locator and ns.Locator.IsInBattleground() or false
    local inInstGrp = (IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)) and true or false
    local inRaid = (IsInRaid and IsInRaid()) and true or false
    local inParty = (IsInGroup and IsInGroup()) and true or false

    if mode == "LOCAL" then
        return nil, "local"
    end

    if mode ~= "AUTO" then
        if mode == "INSTANCE_CHAT" then
            if inInstGrp or inBG then
                return "INSTANCE_CHAT", "ok"
            end
            return nil, "no_group"
        elseif mode == "RAID" then
            if inRaid or inBG then
                return "RAID", "ok"
            end
            return nil, "no_group"
        elseif mode == "PARTY" then
            if inParty then
                return "PARTY", "ok"
            end
            return nil, "no_group"
        end
        return mode, "ok"
    end

    -- AUTO routing: prefer INSTANCE_CHAT (/i) inside BGs/instance groups
    if inBG or inInstGrp then
        return "INSTANCE_CHAT", "ok"
    end
    if inRaid then
        return "RAID", "ok"
    end
    if inParty then
        return "PARTY", "ok"
    end
    return nil, "local"
end

function Announcer.GetMacroText(kind, count)
    local msg = Announcer.GetPreviewMessage(kind, count)
    if not msg or msg == "" then
        return nil
    end
    local db = ns.db or {}
    local mode = db.channel or "AUTO"
    if mode == "LOCAL" then
        return nil
    end
    local channel = Announcer.ResolveChatChannel()
    if not channel then
        -- Outside a group, preview via local chat instead of throwing an error
        return nil
    end
    return GetSlashPrefix(channel) .. msg
end

function Announcer.GetPreviewMessage(kind, count)
    local bg, autoZone = ns.Locator.ResolveContext()
    local targetZone = ns.Locator.GetTargetZone(bg, autoZone)
    local zoneLabel = targetZone and ns.Battlegrounds.GetZoneLabel(targetZone, true) or ns.L.UNKNOWN_ZONE
    return Announcer.FormatMessage(kind, zoneLabel, count)
end

function Announcer.GetDebugStatus()
    local db = ns.db or {}
    local mode = db.channel or "AUTO"
    local channel = Announcer.ResolveChatChannel()
    local _, apiName = Announcer.GetSendChatFunc()
    local inBG = ns.Locator and ns.Locator.IsInBattleground() or false
    local inGrp = (IsInGroup and IsInGroup()) and true or false
    local inRaid = (IsInRaid and IsInRaid()) and true or false
    local inInstGrp = (IsInGroup and LE_PARTY_CATEGORY_INSTANCE and IsInGroup(LE_PARTY_CATEGORY_INSTANCE)) and true or false
    local locked = Announcer.IsMessagingLocked()
    local sampleMacro = Announcer.GetMacroText("inc", 1) or "nil"
    local keyDown = (GetCVarBool and GetCVarBool("ActionButtonUseKeyDown")) and "true" or "false"
    return string.format(
        ns.L.MSG_CHAT_DEBUG .. " | KeyDown:%s | Macro:%s",
        tostring(mode),
        tostring(channel or "LOCAL"),
        tostring(inBG),
        tostring(inGrp),
        tostring(inRaid),
        tostring(inInstGrp),
        tostring(apiName),
        tostring(locked),
        keyDown,
        sampleMacro
    )
end

-- Tracks rapid sends when cooldown is 0.
-- Returns: triggeredWarning (bool), lockoutSeconds (number)
function Announcer.RegisterBurstSend(now)
    local t = now or (GetTime and GetTime() or 0)
    local times = ns.state and ns.state.burstTimes
    if type(times) ~= "table" then
        times = {}
        if ns.state then
            ns.state.burstTimes = times
        end
    end
    local kept = {}
    for _, ts in ipairs(times) do
        if (t - ts) <= Announcer.BURST_WINDOW then
            kept[#kept + 1] = ts
        end
    end
    kept[#kept + 1] = t
    if #kept >= Announcer.BURST_MAX then
        if ns.state then
            ns.state.burstTimes = {}
            ns.state.burstLockedUntil = t + Announcer.BURST_LOCKOUT
        end
        ns.Print(string.format(ns.L.MSG_SPAM_WARN, Announcer.BURST_LOCKOUT))
        return true, Announcer.BURST_LOCKOUT
    end
    if ns.state then
        ns.state.burstTimes = kept
    end
    return false, 0
end

function Announcer.CheckBurstLockout(now)
    local t = now or (GetTime and GetTime() or 0)
    local lockedUntil = (ns.state and ns.state.burstLockedUntil) or 0
    if lockedUntil > t then
        return true, lockedUntil - t
    end
    return false, 0
end

function Announcer.Send(kind, count, explicitZoneId)
    local L = ns.L
    local db = ns.db or {}
    local now = GetTime and GetTime() or 0
    local cooldown = tonumber(db.cooldown) or 1.0

    if cooldown > 0 and ns.state.lastSentAt then
        local elapsed = now - ns.state.lastSentAt
        if elapsed < cooldown then
            ns.Print(string.format(L.MSG_COOLDOWN, cooldown - elapsed))
            if ns.ActionBar and ns.ActionBar.TriggerCooldown then
                ns.ActionBar.TriggerCooldown(cooldown, true)
            end
            return false
        end
    elseif cooldown <= 0 then
        local locked, rem = Announcer.CheckBurstLockout(now)
        if locked then
            ns.Print(string.format(L.MSG_SPAM_LOCKED, rem))
            if ns.ActionBar and ns.ActionBar.TriggerCooldown then
                ns.ActionBar.TriggerCooldown(rem, true)
            end
            return false
        end
    end

    local bg, autoZone = ns.Locator.ResolveContext()
    local targetZone, isManual
    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
    local hasApplied = ns.state and ns.state.appliedHasZone == true
    local appliedZoneId = ns.state and ns.state.appliedZoneId or nil

    if inCombat and hasApplied then
        if explicitZoneId and explicitZoneId ~= appliedZoneId then
            local lockLabel = (ns.state and ns.state.appliedZoneLabel) or L.UNKNOWN_ZONE
            ns.Print(string.format(L.MSG_ZONE_LOCKED_COMBAT, lockLabel))
            return false
        end
        if appliedZoneId then
            targetZone = ns.Battlegrounds.GetZone(bg, appliedZoneId)
            if not targetZone then
                local lockLabel = (ns.state and ns.state.appliedZoneLabel) or L.UNKNOWN_ZONE
                ns.Print(string.format(L.MSG_ZONE_LOCKED_COMBAT, lockLabel))
                return false
            end
            isManual = (ns.state and ns.state.appliedIsManual) and true or false
        else
            ns.Print(string.format(L.MSG_ZONE_LOCKED_COMBAT, L.UNKNOWN_ZONE))
            return false
        end
    elseif explicitZoneId then
        targetZone = ns.Battlegrounds.GetZone(bg, explicitZoneId)
        isManual = (explicitZoneId ~= (autoZone and autoZone.id))
    else
        targetZone, isManual = ns.Locator.GetTargetZone(bg, autoZone)
    end

    if not targetZone then
        ns.Print(L.MSG_NO_ZONE)
        return false
    end

    local zoneLabel = ns.Battlegrounds.GetZoneLabel(targetZone, true)
    local message = Announcer.FormatMessage(kind, zoneLabel, count)

    if message == "" then
        return false
    end

    if ns.state then
        ns.state.lastCallZone = zoneLabel
    end
    ns.state.lastSentAt = now

    local channel, reason = Announcer.ResolveChatChannel()

    if not channel then
        if reason == "no_group" then
            ns.Print(string.format(L.MSG_CHAT_NO_GROUP, tostring(db.channel or "AUTO"), message))
        else
            ns.Print(string.format(L.MSG_SENT_PREVIEW, message))
        end
    else
        local locked = Announcer.IsMessagingLocked()
        local sendFn = Announcer.GetSendChatFunc()
        if not sendFn then
            ns.Print(L.MSG_CHAT_NO_API)
            return false, message, channel
        end
        local ok, err = pcall(sendFn, message, channel)
        if not ok then
            ns.Print(string.format(L.MSG_CHAT_ERROR, tostring(channel), tostring(err)))
            if ChatFrame_OpenChat then
                ChatFrame_OpenChat(GetSlashPrefix(channel) .. message)
            end
            return false, message, channel
        elseif locked then
            ns.Print(string.format(L.MSG_CHAT_LOCKDOWN, message))
            if ChatFrame_OpenChat then
                ChatFrame_OpenChat(GetSlashPrefix(channel) .. message)
            end
        end
    end

    if isManual and db.autoResetAfterCall and not explicitZoneId and not inCombat then
        ns.Locator.ClearManualOverride()
        if ns.ActionBar and ns.ActionBar.Refresh then
            ns.ActionBar.Refresh()
        end
    end

    if cooldown > 0 and ns.ActionBar and ns.ActionBar.TriggerCooldown then
        ns.ActionBar.TriggerCooldown(cooldown, false)
    elseif cooldown <= 0 then
        local warned, lockSec = Announcer.RegisterBurstSend(now)
        if warned and ns.ActionBar and ns.ActionBar.TriggerCooldown then
            ns.ActionBar.TriggerCooldown(lockSec, false, true)
        end
    end

    return true, message, channel
end
