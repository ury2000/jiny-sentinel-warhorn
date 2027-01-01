local ADDON, ns = ...

local DEFAULTS = {
    previewOutsideBG = false,
    locked = false,
    showClear = true,
    enableOmw = false,
    pingMode = "tauren",
    pingChannel = "Master",
    pingCustomId = "",
    inputMode = false,
    channel = "AUTO",
    previewBG = "AB",
    scale = 1.0,
    alpha = 0.95,
    cooldown = 1.0,
    theme = "AUTO",
    barStyle = "jiny",
    templateInc = "{zone} inc +{count} enemies",
    templateBig = "{zone} +BIG Inc",
    templateClear = "{zone} safe",
    templateHelp = "Help {count} enemies at {zone}",
    templateHelpBig = "Help BIG group at {zone}",
    pos = nil,
}

ns.state = {
    lastSentAt = nil,
    burstTimes = {},
    burstLockedUntil = 0,
    pendingSecureUpdate = false,
    forceHidden = false,
    lastBGId = nil,
    lastRealZoneId = nil,
    lastAutoSubzoneId = nil,
    appliedHasZone = false,
    appliedZoneId = nil,
    appliedZoneLabel = nil,
    appliedZoneName = nil,
    appliedIsManual = false,
    appliedMethod = nil,
}

function ns.Print(msg)
    local hex = (ns.Theme and ns.Theme.ActiveAccentHex) or "2CB8C9"
    local prefix = "|cff" .. hex .. "[Sentinel Warhorn]|r "
    if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage(prefix .. tostring(msg))
    end
end

function ns.OpenOptions()
    if ns.OptionsPanel and ns.OptionsPanel.Open then
        ns.OptionsPanel.Open()
    end
end

local function InitDB()
    if type(SentinelWarhornDB) ~= "table" then
        SentinelWarhornDB = {}
    end
    for k, v in pairs(DEFAULTS) do
        if SentinelWarhornDB[k] == nil then
            SentinelWarhornDB[k] = v
        end
    end
    if type(SentinelWarhornDB.zoneAliases) ~= "table" then
        SentinelWarhornDB.zoneAliases = {}
    end
    ns.db = SentinelWarhornDB
end

-- Global handlers referenced by Bindings.xml and Addon Compartment
function SentinelWarhorn_Announce(kind, count)
    ns.Announcer.Send(kind, count)
end

function SentinelWarhorn_ToggleBar()
    ns.ActionBar.Toggle()
end

local function GetLockedZoneDisplayLabel()
    if ns.state and ns.state.appliedHasZone and ns.state.appliedZoneLabel then
        return ns.state.appliedZoneLabel
    end
    return (ns.L and ns.L.UNKNOWN_ZONE) or "?"
end

function SentinelWarhorn_ResetAuto()
    if InCombatLockdown and InCombatLockdown() then
        ns.Print(string.format(ns.L.MSG_ZONE_LOCKED_COMBAT, GetLockedZoneDisplayLabel()))
        return false
    end
    ns.Locator.ClearManualOverride()
    ns.ActionBar.Refresh()
    ns.Print(ns.L.MSG_AUTO_RESET)
    return true
end

function SentinelWarhorn_CycleZone()
    if InCombatLockdown and InCombatLockdown() then
        ns.Print(string.format(ns.L.MSG_ZONE_LOCKED_COMBAT, GetLockedZoneDisplayLabel()))
        return false
    end
    local nextZone = ns.Locator.CycleZone()
    if nextZone then
        local label = ns.Battlegrounds.GetZoneLabel(nextZone, true)
        ns.Print(label .. " - " .. (nextZone.name or label))
    end
    return nextZone ~= nil
end

function SentinelWarhorn_OnAddonCompartmentClick(_, button)
    if button == "RightButton" then
        ns.OpenOptions()
    else
        ns.ActionBar.Toggle()
    end
end

function SentinelWarhorn_OnAddonCompartmentEnter(_, menuButtonFrame)
    if GameTooltip and menuButtonFrame then
        GameTooltip:SetOwner(menuButtonFrame, "ANCHOR_LEFT")
        GameTooltip:SetText(ns.L.TT_COMPARTMENT, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end
end

function SentinelWarhorn_OnAddonCompartmentLeave()
    if GameTooltip then
        GameTooltip:Hide()
    end
end

local zoneRetryPending = false

local function SyncSubzoneAndPin(bg, autoZone, method)
    if InCombatLockdown and InCombatLockdown() then
        return false
    end
    if not bg then
        bg, autoZone, method = ns.Locator.ResolveContext()
    end
    if method == "subzone" and autoZone and autoZone.id then
        if autoZone.id ~= ns.state.lastAutoSubzoneId then
            if ns.state.manualZoneId then
                ns.Locator.ClearManualOverride()
            end
            ns.state.lastAutoSubzoneId = autoZone.id
            return true
        end
    else
        ns.state.lastAutoSubzoneId = nil
    end
    return false
end

local function ScheduleZoneRecheck()
    if zoneRetryPending or not C_Timer or not C_Timer.After then
        return
    end
    zoneRetryPending = true
    -- One-shot retry covers WoW firing ZONE_CHANGED slightly before GetSubZoneText() updates
    C_Timer.After(0.25, function()
        zoneRetryPending = false
        if not ns.db or (InCombatLockdown and InCombatLockdown()) then
            return
        end
        if ns.Locator.IsInBattleground() then
            SyncSubzoneAndPin()
            ns.ActionBar.Refresh()
        end
    end)
end

local function HandleZoneUpdate(fromZoneEvent)
    local bg, autoZone, method = ns.Locator.ResolveContext()
    local activeBG = ns.Locator.IsInBattleground() and bg or nil
    local newBGId = activeBG and activeBG.id or nil
    if newBGId ~= ns.state.lastBGId then
        ns.state.lastBGId = newBGId
        ns.state.lastAutoSubzoneId = nil
        ns.Locator.ClearManualOverride(true)
        ns.Locator.ClearStickyZone()
        if ns.Detector and ns.Detector.ClearAlert then
            ns.Detector.ClearAlert("bg_changed")
        end
        if newBGId then
            ns.state.forceHidden = false
        end
    elseif newBGId then
        SyncSubzoneAndPin(bg, autoZone, method)
        if autoZone and ns.Detector and ns.Detector.GetActiveAlert then
            local alert = ns.Detector.GetActiveAlert()
            if alert and alert.zone and alert.zone.id == autoZone.id then
                ns.Detector.ClearAlert("arrived")
            end
        end
    end
    if ns.Detector and ns.Detector.SyncEvents then
        ns.Detector.SyncEvents()
    end
    ns.ActionBar.Refresh()
    if fromZoneEvent and newBGId then
        ScheduleZoneRecheck()
    end
end

local function HandleSlash(raw)
    local L = ns.L
    local cmd = (raw or ""):gsub("^%s+", ""):gsub("%s+$", "")
    local lower = string.lower(cmd)

    if lower == "" or lower == "toggle" then
        ns.ActionBar.Toggle()
    elseif lower == "config" or lower == "opt" or lower == "options" then
        ns.OpenOptions()
    elseif lower == "lock" then
        ns.db.locked = not ns.db.locked
        ns.ActionBar.Refresh()
        ns.Print(ns.db.locked and L.MSG_LOCKED or L.MSG_UNLOCKED)
    elseif lower == "preview" then
        ns.db.previewOutsideBG = not ns.db.previewOutsideBG
        ns.state.forceHidden = false
        ns.ActionBar.Refresh()
        if ns.OptionsPanel and ns.OptionsPanel.Refresh then
            ns.OptionsPanel.Refresh()
        end
    elseif lower == "auto" then
        SentinelWarhorn_ResetAuto()
    elseif lower == "reset" then
        ns.db.pos = nil
        ns.ActionBar.ApplyPosition()
        ns.Print(L.MSG_POS_RESET)
    elseif lower:sub(1, 7) == "omwtest" then
        local sample = cmd:sub(8):gsub("^%s+", "")
        if sample == "" then
            sample = "st inc +2"
        end
        if ns.Detector and ns.Detector.TriggerFromText then
            local flag, zone, count = ns.Detector.TriggerFromText(sample)
            ns.Print("OMW test [" .. tostring(flag) .. "] zone=" .. tostring(zone and zone.short or "-") .. " count=" .. tostring(count or "-") .. " msg=" .. sample)
        end
    elseif lower == "coords" or lower == "debug" then
        local bg, autoZone, method, mapID, px, py, subzone = ns.Locator.ResolveContext()
        local posStr = (px and py) and string.format("%.3f, %.3f", px, py) or "n/a"
        local baseStr = (autoZone and (autoZone.short or autoZone.name) or "n/a") .. " (" .. tostring(method) .. ")"
        ns.Print(string.format(
            L.MSG_COORDS,
            bg and bg.name or "none",
            tostring(mapID),
            posStr,
            tostring(subzone ~= "" and subzone or "n/a"),
            baseStr
        ))
        if ns.Announcer and ns.Announcer.GetDebugStatus then
            ns.Print(ns.Announcer.GetDebugStatus())
        end
    else
        ns.Print(L.MSG_HELP)
    end
end

local eventFrame = CreateFrame("Frame")
eventFrame:RegisterEvent("ADDON_LOADED")
eventFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
eventFrame:RegisterEvent("ZONE_CHANGED")
eventFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
eventFrame:RegisterEvent("ZONE_CHANGED_INDOORS")
eventFrame:RegisterEvent("PLAYER_REGEN_DISABLED")
eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")

eventFrame:SetScript("OnEvent", function(self, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= ADDON then
            return
        end
        self:UnregisterEvent("ADDON_LOADED")
        InitDB()
        if ns.Theme and ns.Theme.ApplyAccent then
            ns.Theme.ApplyAccent(ns.db.theme)
        end
        ns.OptionsPanel.Create()
        ns.ActionBar.Create()
        if ns.Detector and ns.Detector.SyncEvents then
            ns.Detector.SyncEvents()
        end
        if ns.SoundPing and ns.SoundPing.AttachDetector then
            ns.SoundPing.AttachDetector()
        end

        SLASH_SENTINELWARHORN1 = "/warhorn"
        SlashCmdList.SENTINELWARHORN = HandleSlash
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ns.ActionBar and ns.ActionBar.SetCombatState then
            ns.ActionBar.SetCombatState(true)
        end
        if ns.OptionsPanel and ns.OptionsPanel.RefreshIfShown then
            ns.OptionsPanel.RefreshIfShown()
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if ns.Locator.IsInBattleground() then
            SyncSubzoneAndPin()
        end
        if ns.ActionBar and ns.ActionBar.Refresh then
            ns.ActionBar.Refresh()
        end
        if ns.OmwSlot and ns.OmwSlot.ApplyPending then
            ns.OmwSlot.ApplyPending()
        end
        if ns.OptionsPanel and ns.OptionsPanel.RefreshIfShown then
            ns.OptionsPanel.RefreshIfShown()
        end
    elseif event == "PLAYER_ENTERING_WORLD"
        or event == "ZONE_CHANGED"
        or event == "ZONE_CHANGED_NEW_AREA"
        or event == "ZONE_CHANGED_INDOORS" then
        if ns.db then
            HandleZoneUpdate(event ~= "PLAYER_ENTERING_WORLD")
        end
    end
end)
