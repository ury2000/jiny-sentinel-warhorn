local ADDON, ns = ...

local ActionBar = {}
ns.ActionBar = ActionBar

local BAR_HEIGHT = 38
local BTN_HEIGHT = 28
local BTN_GAP = 7
local PAD_X = 6
local GRIP_W = 12
local ZONE_BADGE_MIN_W = 46
local ZONE_BADGE_MAX_W = 112
local INPUT_W = 60

local bar = nil
local zonePicker = nil
local pendingCall = nil
local cdEndAt = 0
local cdDuration = 0
local cdBumpedUntil = 0
local lastDriverInputMode = nil

local function GetKeyText(bindingName)
    if not bindingName or not GetBindingKey then
        return nil
    end
    local key = GetBindingKey(bindingName)
    if not key then
        return nil
    end
    if _G.GetBindingText then
        return _G.GetBindingText(key, "KEY_", true)
    end
    return key
end

local function SaveBarPosition(frame)
    if not frame or not ns.db or not UIParent then
        return
    end
    local scale = frame:GetScale() or 1
    if scale == 0 then
        scale = 1
    end
    local left = frame:GetLeft()
    local top = frame:GetTop()
    local parentTop = UIParent:GetTop()
    if not left or not top or not parentTop then
        return
    end
    local x = math.floor(left + 0.5)
    local y = math.floor(top - (parentTop / scale) + 0.5)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", x, y)
    ns.db.pos = {
        point = "TOPLEFT",
        relPoint = "TOPLEFT",
        x = x,
        y = y,
    }
end

function ActionBar.ApplyPosition()
    if not bar then
        return
    end
    bar:ClearAllPoints()
    local pos = ns.db and ns.db.pos
    if pos and pos.point then
        bar:SetPoint(pos.point, UIParent, pos.relPoint or pos.point, pos.x or 0, pos.y or 0)
    else
        bar:SetPoint("CENTER", UIParent, "CENTER", 0, 180)
    end
end

function ActionBar.HidePopup()
    pendingCall = nil
    if zonePicker and (not InCombatLockdown or not InCombatLockdown()) then
        zonePicker:Hide()
    end
end

local function PopulateZonePicker()
    if not bar or not zonePicker then
        return false
    end
    local Theme = ns.Theme
    local L = ns.L
    local fonts = Theme.Fonts()
    local bg, autoZone = ns.Locator.ResolveContext()
    if not bg or not bg.zones or #bg.zones == 0 then
        return false
    end
    local targetZone = ns.Locator.GetTargetZone(bg, autoZone)
    local currentId = targetZone and targetZone.id or nil

    local list = {}
    for _, zone in ipairs(bg.zones) do
        if not zone.manualOnly then
            list[#list + 1] = zone
        end
    end
    if #list == 0 then
        return false
    end

    zonePicker.chips = zonePicker.chips or {}
    local pad = 3
    local gap = 3
    local chipH = 22
    local x = pad
    local db = ns.db or {}
    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
    if inCombat then
        return false
    end
    local channel = (db.channel ~= "LOCAL") and ns.Announcer.ResolveChatChannel() or nil
    local slashPrefix = channel and ns.Announcer.GetSlashPrefix(channel) or nil

    for i, zone in ipairs(list) do
        local chip = zonePicker.chips[i]
        if not chip then
            chip = Theme.CreateButton(zonePicker, "secondary", fonts.small, nil, "SentinelWarhornPickerChip" .. i, "SecureActionButtonTemplate,BackdropTemplate")
            chip:SetScript("PostClick", function(self, _, down)
                if down then
                    return
                end
                local zid = self._zoneId
                local call = pendingCall
                local hadMacro = self._hasMacro
                ActionBar.HidePopup()
                if not zid then
                    return
                end
                if InCombatLockdown and InCombatLockdown() then
                    local lockLabel = (ns.state and ns.state.appliedHasZone and ns.state.appliedZoneLabel) or L.UNKNOWN_ZONE
                    ns.Print(string.format(L.MSG_ZONE_LOCKED_COMBAT, lockLabel))
                    return
                end
                if call then
                    if not hadMacro then
                        if ns.Announcer and ns.Announcer.Send then
                            ns.Announcer.Send(call.kind, call.count, zid)
                        end
                    else
                        local cd = ns.db and tonumber(ns.db.cooldown) or 1.0
                        if cd > 0 then
                            StartCooldownOverlay(cd, false)
                        elseif ns.Announcer and ns.Announcer.RegisterBurstSend then
                            local warned, lockSec = ns.Announcer.RegisterBurstSend()
                            if warned then
                                StartCooldownOverlay(lockSec, true)
                            end
                        end
                    end
                else
                    ns.Locator.SetManualOverride(zid)
                    ActionBar.Refresh()
                end
            end)
            chip.tooltipFunc = function(self)
                local label = self._zoneLabel or ""
                if pendingCall then
                    local msg = ns.Announcer.FormatMessage(pendingCall.kind, label, pendingCall.count)
                    return string.format(L.PICKER_HINT_SEND, label, msg)
                end
                return string.format(L.PICKER_HINT_PIN, label)
            end
            chip:SetHeight(chipH)
            zonePicker.chips[i] = chip
        end

        local label = ns.Battlegrounds.GetZoneLabel(zone, true, bg.id)
        chip._zoneId = zone.id
        chip._zoneLabel = label
        if not inCombat then
            local macroText = nil
            if pendingCall and slashPrefix then
                local msg = ns.Announcer.FormatMessage(pendingCall.kind, label, pendingCall.count)
                if msg and msg ~= "" then
                    macroText = slashPrefix .. msg
                end
            end
            if chip._lastMacroText ~= macroText then
                chip._lastMacroText = macroText
                if macroText then
                    chip:SetAttribute("type", "macro")
                    chip:SetAttribute("macrotext", macroText)
                    chip._hasMacro = true
                else
                    chip:SetAttribute("type", nil)
                    chip:SetAttribute("macrotext", nil)
                    chip._hasMacro = false
                end
            end
        end
        chip:SetStyle((zone.id == currentId) and "zoneManual" or "secondary")
        chip:SetLabel(label, 7)
        chip:SetHeight(chipH)
        chip:ClearAllPoints()
        chip:SetPoint("LEFT", zonePicker, "LEFT", x, 0)
        chip:Show()
        x = x + chip:GetWidth() + gap
    end

    for i = #list + 1, #zonePicker.chips do
        zonePicker.chips[i]:Hide()
    end

    local totalW = math.max(40, x - gap + pad)
    zonePicker:SetSize(totalW, chipH + pad * 2)
    return true
end

local function ShowZonePicker(callInfo)
    if not bar or not zonePicker then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        ns.Print(ns.L.MSG_NO_ZONE)
        return
    end
    pendingCall = callInfo
    if not PopulateZonePicker() then
        pendingCall = nil
        zonePicker:Hide()
        ns.Print(ns.L.MSG_NO_ZONE)
        return
    end
    zonePicker:ClearAllPoints()
    zonePicker:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 4)
    zonePicker:Show()
end

local function ToggleZonePicker()
    if not zonePicker then
        return
    end
    if zonePicker:IsShown() and not pendingCall then
        ActionBar.HidePopup()
    else
        ShowZonePicker(nil)
    end
end

local function GetCustomCount()
    if bar and bar.enemyInput then
        local txt = (bar.enemyInput:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
        if txt ~= "" then
            return txt
        end
    end
    return "1"
end

local function StopCooldownOverlay()
    if not bar or not bar.cdOverlay then
        return
    end
    cdEndAt = 0
    cdDuration = 0
    bar.cdOverlay:SetScript("OnUpdate", nil)
    bar.cdOverlay:Hide()
    if bar.actionsWrap then
        bar.actionsWrap:SetAlpha(1.0)
    end
end

local function StartCooldownOverlay(duration, isSpamWarning)
    if not bar or not bar.cdOverlay then
        return
    end
    local cd = tonumber(duration) or 0
    if cd <= 0 then
        StopCooldownOverlay()
        return
    end
    local now = GetTime and GetTime() or 0
    cdDuration = cd
    cdEndAt = now + cd
    cdBumpedUntil = 0
    bar.cdOverlay:Show()
    local fillColor = isSpamWarning and ns.Theme.C.dangerText or ns.Theme.C.sageText
    local ar, ag, ab = ns.Theme.UnpackRGBA(fillColor, 0.96, 0.62, 0.04, 1)
    bar.cdFill:SetColorTexture(ar, ag, ab, isSpamWarning and 0.92 or 0.78)
    bar.cdFill:SetWidth(bar.cdOverlay:GetWidth() or 120)
    if bar.actionsWrap then
        bar.actionsWrap:SetAlpha(0.58)
    end
    bar.cdOverlay:SetScript("OnUpdate", function(self)
        local t = GetTime and GetTime() or 0
        local rem = cdEndAt - t
        if rem <= 0.02 then
            StopCooldownOverlay()
            return
        end
        local maxW = self:GetWidth() or 120
        local pct = rem / cdDuration
        if pct < 0 then pct = 0 elseif pct > 1 then pct = 1 end
        bar.cdFill:SetWidth(math.max(1, maxW * pct))
        if cdBumpedUntil > 0 and t >= cdBumpedUntil then
            cdBumpedUntil = 0
            local c2 = isSpamWarning and ns.Theme.C.dangerText or ns.Theme.C.sageText
            local r2, g2, b2 = ns.Theme.UnpackRGBA(c2, 0.96, 0.62, 0.04, 1)
            bar.cdFill:SetColorTexture(r2, g2, b2, isSpamWarning and 0.92 or 0.78)
        end
    end)
end

local function TriggerCooldownBump()
    if not bar or not bar.cdOverlay or not bar.cdOverlay:IsShown() then
        return
    end
    local now = GetTime and GetTime() or 0
    cdBumpedUntil = now + 0.18
    if bar.cdFill then
        bar.cdFill:SetColorTexture(0.97, 0.44, 0.44, 0.85)
    end
end

function ActionBar.TriggerCooldown(duration, isBump, isSpamWarning)
    if isBump then
        TriggerCooldownBump()
    else
        StartCooldownOverlay(duration, isSpamWarning)
    end
end

local function ApplyZoneBadgeStyle(inCombat, isManual, isUnknown, isSticky)
    if not bar or not bar.zoneBadge then
        return
    end
    local Theme = ns.Theme
    local isForever = ns.db and ns.db.barStyle == "forever"
    if inCombat then
        bar:SetBackdropColor(Theme.UnpackRGBA(isForever and { 0.08, 0.04, 0.05, 0.88 } or Theme.C.bgWindow))
        bar:SetBackdropBorderColor(0.78, 0.12, 0.27, 1.0)
        bar.zoneBadge:SetBackdropColor(Theme.UnpackRGBA(Theme.C.bgCard))
        bar.zoneBadge:SetBackdropBorderColor(0.78, 0.12, 0.27, 1.0)
        bar.zoneBadge.label:SetTextColor(Theme.UnpackRGBA(Theme.C.crimsonText))
    elseif isManual then
        local st = Theme.ButtonStyles.zoneManual
        bar:SetBackdropColor(Theme.UnpackRGBA(isForever and { 0.055, 0.051, 0.047, 0.82 } or Theme.C.bgWindow))
        bar:SetBackdropBorderColor(Theme.UnpackRGBA(isForever and { 0.43, 0.41, 0.36, 1.0 } or Theme.C.borderWindow))
        bar.zoneBadge:SetBackdropColor(Theme.UnpackRGBA(st.bg))
        bar.zoneBadge:SetBackdropBorderColor(Theme.UnpackRGBA(st.border))
        bar.zoneBadge.label:SetTextColor(Theme.UnpackRGBA(st.text))
    elseif isUnknown then
        bar:SetBackdropColor(Theme.UnpackRGBA(isForever and { 0.055, 0.051, 0.047, 0.82 } or Theme.C.bgWindow))
        bar:SetBackdropBorderColor(Theme.UnpackRGBA(isForever and { 0.43, 0.41, 0.36, 1.0 } or Theme.C.borderWindow))
        bar.zoneBadge:SetBackdropColor(Theme.UnpackRGBA(Theme.C.bgCard))
        bar.zoneBadge:SetBackdropBorderColor(Theme.UnpackRGBA(Theme.C.borderWindow))
        bar.zoneBadge.label:SetTextColor(Theme.UnpackRGBA(Theme.C.textMuted))
    elseif isSticky then
        bar:SetBackdropColor(Theme.UnpackRGBA(isForever and { 0.055, 0.051, 0.047, 0.82 } or Theme.C.bgWindow))
        bar:SetBackdropBorderColor(Theme.UnpackRGBA(isForever and { 0.43, 0.41, 0.36, 1.0 } or Theme.C.borderWindow))
        bar.zoneBadge:SetBackdropColor(Theme.UnpackRGBA(Theme.C.bgCard))
        bar.zoneBadge:SetBackdropBorderColor(Theme.UnpackRGBA(Theme.C.sageBorder))
        bar.zoneBadge.label:SetTextColor(Theme.UnpackRGBA(Theme.C.textSecondary))
    else
        bar:SetBackdropColor(Theme.UnpackRGBA(isForever and { 0.055, 0.051, 0.047, 0.82 } or Theme.C.bgWindow))
        bar:SetBackdropBorderColor(Theme.UnpackRGBA(isForever and { 0.43, 0.41, 0.36, 1.0 } or Theme.C.borderWindow))
        bar.zoneBadge:SetBackdropColor(Theme.UnpackRGBA(Theme.C.bgCard))
        bar.zoneBadge:SetBackdropBorderColor(Theme.UnpackRGBA(Theme.C.sageBorder))
        bar.zoneBadge.label:SetTextColor(Theme.UnpackRGBA(Theme.C.sageText))
    end
end

local function ApplyBarStyle()
    if not bar then
        return
    end
    local isForever = ns.db and ns.db.barStyle == "forever"
    local barH = isForever and 44 or BAR_HEIGHT
    local btnH = isForever and 34 or 30
    local numW = btnH
    local clearW = isForever and 46 or 42
    local sendW = isForever and 50 or 46
    local inputW = isForever and 56 or INPUT_W

    bar:SetHeight(barH)
    bar.zoneBadge:SetHeight(btnH)
    bar.actionsWrap:SetHeight(btnH)
    bar.enemyInput:SetSize(inputW, btnH)
    if bar.sep then
        bar.sep:SetHeight(isForever and 26 or 22)
        if isForever then
            bar.sep:SetColorTexture(0.66, 0.62, 0.55, 0.32)
        else
            bar.sep:SetColorTexture(ns.Theme.UnpackRGBA(ns.Theme.C.sep))
        end
    end

    local squareBtns = {
        bar.btn1, bar.btn2, bar.btn3, bar.btnBig,
        bar.help1, bar.help2, bar.help3, bar.helpBig,
    }
    for _, b in ipairs(squareBtns) do
        if b then
            b:SetSize(numW, btnH)
        end
    end
    if bar.btnClear then bar.btnClear:SetSize(clearW, btnH) end
    if bar.btnInputClear then bar.btnInputClear:SetSize(clearW, btnH) end
    if bar.btnSend then bar.btnSend:SetSize(sendW, btnH) end
    if bar.helpClear then bar.helpClear:SetSize(clearW, btnH) end

    local allBtns = {
        bar.btn1, bar.btn2, bar.btn3, bar.btnBig, bar.btnClear,
        bar.btnSend, bar.btnInputClear,
        bar.help1, bar.help2, bar.help3, bar.helpBig, bar.helpClear,
    }
    for _, b in ipairs(allBtns) do
        if b then
            if not b._gloss then
                local g = b:CreateTexture(nil, "ARTWORK")
                g:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
                g:SetPoint("TOPRIGHT", b, "TOPRIGHT", -1, -1)
                g:SetHeight(math.floor(btnH * 0.44))
                g:SetColorTexture(1, 1, 1, 0.10)
                b._gloss = g
            end
            b._gloss:SetHeight(math.floor(btnH * 0.44))
            b._gloss:SetShown(isForever)
            if b.label then
                b.label:SetJustifyH("CENTER")
                b.label:SetJustifyV("MIDDLE")
                b.label:ClearAllPoints()
                local yOff = (b._callKind == "big" or b._callKind == "helpBig") and 1 or 0
                b.label:SetPoint("CENTER", b, "CENTER", 0, yOff)
            end
        end
    end
    if bar.zoneBadge and bar.zoneBadge._gloss then
        bar.zoneBadge._gloss:SetHeight(math.floor(btnH * 0.44))
        bar.zoneBadge._gloss:SetShown(isForever)
    end
end

local function UpdateGripVisual()
    if not bar or not bar.gripDots then
        return
    end
    local color = (ns.db and ns.db.locked) and ns.Theme.C.goldText or ns.Theme.C.textMuted
    for _, dot in ipairs(bar.gripDots) do
        dot:SetColorTexture(ns.Theme.UnpackRGBA(color))
    end
end

local function LayoutRow(parent, buttons, gap)
    local x = 0
    for _, b in ipairs(buttons) do
        b:ClearAllPoints()
        b:SetPoint("LEFT", parent, "LEFT", x, 0)
        x = x + b:GetWidth() + gap
    end
    return math.max(0, x - gap)
end

local function UpdateLayout()
    if not bar then
        return
    end
    local showClear = not ns.db or ns.db.showClear ~= false
    local inputMode = ns.db and ns.db.inputMode == true
    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
    local isForever = ns.db and ns.db.barStyle == "forever"
    local btnGap = isForever and 3 or BTN_GAP
    local btnH = isForever and 34 or 30
    local barH = isForever and 44 or BAR_HEIGHT

    local x = PAD_X

    bar.grip:ClearAllPoints()
    bar.grip:SetPoint("LEFT", bar, "LEFT", x, 0)
    x = x + GRIP_W + btnGap

    bar.zoneBadge:ClearAllPoints()
    bar.zoneBadge:SetPoint("LEFT", bar, "LEFT", x, 0)
    x = x + bar.zoneBadge:GetWidth() + btnGap + 2

    bar.sep:ClearAllPoints()
    bar.sep:SetPoint("LEFT", bar, "LEFT", x, 0)
    x = x + 1 + btnGap + 2

    bar.actionsWrap:ClearAllPoints()
    bar.actionsWrap:SetPoint("LEFT", bar, "LEFT", x, 0)

    local normalW = LayoutRow(bar.normalGroup, showClear
        and { bar.btn1, bar.btn2, bar.btn3, bar.btnBig, bar.btnClear }
        or { bar.btn1, bar.btn2, bar.btn3, bar.btnBig }, btnGap)
    if not inCombat then
        bar.btnClear:SetShown(showClear)
    end
    bar.normalGroup:SetSize(normalW, btnH)

    local inputW = LayoutRow(bar.inputGroup, showClear
        and { bar.enemyInput, bar.btnSend, bar.btnInputClear }
        or { bar.enemyInput, bar.btnSend }, btnGap)
    if not inCombat then
        bar.btnInputClear:SetShown(showClear)
    end
    bar.inputGroup:SetSize(inputW, btnH)

    local combatW = LayoutRow(bar.combatGroup, showClear
        and { bar.help1, bar.help2, bar.help3, bar.helpBig, bar.helpClear }
        or { bar.help1, bar.help2, bar.help3, bar.helpBig }, btnGap)
    if not inCombat then
        bar.helpClear:SetShown(showClear)
    end
    bar.combatGroup:SetSize(combatW, btnH)

    local groupW
    if inCombat then
        groupW = combatW
    elseif inputMode then
        groupW = inputW
    else
        groupW = normalW
    end

    bar.actionsWrap:SetSize(groupW, btnH)
    bar:SetSize(x + groupW + PAD_X, barH)
end

local function GetDisplayZoneState(inCombat, bg, autoZone, method)
    if inCombat and ns.state and ns.state.appliedHasZone then
        local zId = ns.state.appliedZoneId
        local isUnknown = (zId == nil)
        local isManual = ns.state.appliedIsManual and true or false
        local isSticky = (not isManual) and (ns.state.appliedMethod == "sticky")
        return zId, ns.state.appliedZoneLabel, ns.state.appliedZoneName, isManual, isUnknown, isSticky
    end
    local targetZone, isManual = ns.Locator.GetTargetZone(bg, autoZone)
    if not targetZone then
        return nil, nil, nil, false, true, false
    end
    local isSticky = (not isManual) and (method == "sticky")
    local zLabel = ns.Battlegrounds.GetZoneLabel(targetZone, true)
    local zName = targetZone.name or targetZone.short
    return targetZone.id, zLabel, zName, isManual, false, isSticky
end

local function ApplyZoneBadgeLabel(zoneLabel, isManual, isUnknown, isSticky)
    if not bar or not bar.zoneBadge then
        return
    end
    local L = ns.L
    local badgeText
    if isUnknown or not zoneLabel then
        badgeText = L.UNKNOWN_ZONE
    elseif isManual then
        badgeText = L.MANUAL_TAG .. ": " .. zoneLabel
    elseif isSticky then
        badgeText = L.STICKY_PREFIX .. zoneLabel
    else
        badgeText = zoneLabel
    end

    bar.zoneBadge.label:SetText(badgeText)
    local desiredW = math.ceil((bar.zoneBadge.label:GetStringWidth() or 28) + 16)
    if desiredW < ZONE_BADGE_MIN_W then
        desiredW = ZONE_BADGE_MIN_W
    elseif desiredW > (isManual and (ZONE_BADGE_MAX_W + 28) or ZONE_BADGE_MAX_W) then
        desiredW = isManual and (ZONE_BADGE_MAX_W + 28) or ZONE_BADGE_MAX_W
    end
    bar.zoneBadge:SetWidth(desiredW)
end

local function MakeActionTooltip(kind, count, isHelp)
    return function()
        local L = ns.L
        local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
        local msg
        local hasLockedZone = true
        if inCombat and ns.state and ns.state.appliedHasZone then
            local lockLabel = ns.state.appliedZoneLabel
            hasLockedZone = (ns.state.appliedZoneId ~= nil and lockLabel ~= nil)
            msg = ns.Announcer.FormatMessage(kind, lockLabel or L.UNKNOWN_ZONE, count)
        else
            msg = ns.Announcer.GetPreviewMessage(kind, count)
        end
        local fmt = isHelp and L.TT_HELP or L.TT_INC_FMT
        local text = string.format(fmt, msg)
        if inCombat then
            if not hasLockedZone then
                text = "|cfff87171" .. string.format(L.MSG_ZONE_LOCKED_COMBAT, L.UNKNOWN_ZONE) .. "|r"
            else
                text = text .. "\n|cfff87171" .. L.TT_CALL_COMBAT_LOCKED .. "|r"
            end
        end
        if not isHelp then
            local bindMap = {
                inc1 = "SENTINELWARHORN_INC_1",
                inc2 = "SENTINELWARHORN_INC_2",
                inc3 = "SENTINELWARHORN_INC_3",
                big = "SENTINELWARHORN_INC_BIG",
                clear = "SENTINELWARHORN_CLEAR",
            }
            local keyId = (kind == "inc") and ("inc" .. tostring(count)) or kind
            local keyText = GetKeyText(bindMap[keyId])
            if keyText then
                text = text .. "\n|cff94a3b8[" .. keyText .. "]|r"
            end
        end
        return text
    end
end

function ActionBar.Create()
    if bar then
        return bar
    end

    local L = ns.L
    local Theme = ns.Theme
    local fonts = Theme.Fonts()

    bar = CreateFrame("Frame", "SentinelWarhornActionBar", UIParent, "BackdropTemplate")
    bar:SetSize(280, BAR_HEIGHT)
    bar:SetFrameStrata("MEDIUM")
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    Theme.ApplyBackdrop(bar, Theme.C.bgWindow, Theme.C.borderWindow, 1)

    bar:SetScript("OnDragStart", function(self)
        if not ns.db or not ns.db.locked then
            self:StartMoving()
        end
    end)

    bar:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SaveBarPosition(self)
    end)

    bar:SetScript("OnHide", function()
        ActionBar.HidePopup()
        if not UIParent or UIParent:IsShown() then
            StopCooldownOverlay()
        end
    end)

    -- Left drag grip handle
    local grip = CreateFrame("Button", nil, bar)
    grip:SetSize(GRIP_W, BTN_HEIGHT)
    grip:RegisterForDrag("LeftButton")
    grip:RegisterForClicks("RightButtonUp")
    bar.grip = grip

    bar.gripDots = {}
    for row = 0, 2 do
        for col = 0, 1 do
            local dot = grip:CreateTexture(nil, "OVERLAY")
            dot:SetSize(2, 2)
            dot:SetColorTexture(Theme.UnpackRGBA(Theme.C.textMuted))
            dot:SetPoint("CENTER", grip, "CENTER", -2 + col * 4, 5 - row * 5)
            bar.gripDots[#bar.gripDots + 1] = dot
        end
    end

    grip:SetScript("OnDragStart", function()
        if not ns.db or not ns.db.locked then
            bar:StartMoving()
        end
    end)
    grip:SetScript("OnDragStop", function()
        bar:StopMovingOrSizing()
        SaveBarPosition(bar)
    end)
    grip:SetScript("OnClick", function(_, button)
        if button == "RightButton" then
            ns.OpenOptions()
        end
    end)
    grip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(ns.db and ns.db.locked and L.TT_DRAG_LOCKED or L.TT_DRAG, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)

    -- Fixed base badge showing the auto-detected (or manually pinned) zone abbreviation
    local zoneBadge = CreateFrame("Frame", nil, bar, "BackdropTemplate")
    zoneBadge:SetSize(ZONE_BADGE_MIN_W, BTN_HEIGHT)
    zoneBadge:EnableMouse(true)
    Theme.ApplyBackdrop(zoneBadge, Theme.C.bgCard, Theme.C.sageBorder, 1)

    zoneBadge.label = zoneBadge:CreateFontString(nil, "OVERLAY")
    zoneBadge.label:SetFontObject(fonts.zone)
    zoneBadge.label:SetPoint("CENTER", zoneBadge, "CENTER", 0, 0)
    zoneBadge.label:SetTextColor(Theme.UnpackRGBA(Theme.C.sageText))

    zoneBadge._gloss = zoneBadge:CreateTexture(nil, "ARTWORK")
    zoneBadge._gloss:SetPoint("TOPLEFT", zoneBadge, "TOPLEFT", 1, -1)
    zoneBadge._gloss:SetPoint("TOPRIGHT", zoneBadge, "TOPRIGHT", -1, -1)
    zoneBadge._gloss:SetHeight(14)
    zoneBadge._gloss:SetColorTexture(1, 1, 1, 0.10)
    zoneBadge._gloss:Hide()

    zoneBadge:SetScript("OnMouseUp", function(_, button)
        if button ~= "RightButton" and button ~= "LeftButton" then
            return
        end
        if InCombatLockdown and InCombatLockdown() then
            local lockLabel = (ns.state and ns.state.appliedHasZone and ns.state.appliedZoneLabel) or L.UNKNOWN_ZONE
            ns.Print(string.format(L.MSG_ZONE_LOCKED_COMBAT, lockLabel))
            return
        end
        if button == "RightButton" then
            ActionBar.HidePopup()
            if ns.state and ns.state.manualZoneId and SentinelWarhorn_ResetAuto then
                SentinelWarhorn_ResetAuto()
            end
        elseif button == "LeftButton" then
            ToggleZonePicker()
        end
    end)
    zoneBadge:SetScript("OnEnter", function(self)
        local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
        local bg, autoZone, method = ns.Locator.ResolveContext()
        local dispId, dispLabel, dispName, isManual, isUnknown, isSticky = GetDisplayZoneState(inCombat, bg, autoZone, method)
        local zName = dispName or L.NO_ZONE
        local zShort = dispLabel or L.UNKNOWN_ZONE
        local bgName = bg and bg.name or "BG"
        local hint
        if inCombat then
            hint = "|cfff87171" .. L.TT_ZONE_COMBAT .. "|r"
            if autoZone and autoZone.id ~= dispId then
                local realLabel = ns.Battlegrounds.GetZoneLabel(autoZone, true)
                hint = hint .. "\n|cfffde68a" .. string.format(L.TT_ZONE_COMBAT_REAL_POS, realLabel) .. "|r"
            end
        elseif isManual then
            hint = "|cfffde68a" .. L.TT_ZONE_MANUAL .. "|r"
        elseif isUnknown then
            hint = "|cff94a3b8" .. L.TT_ZONE_UNKNOWN .. "|r"
        elseif isSticky then
            hint = "|cff94a3b8" .. string.format(L.TT_ZONE_STICKY, zName) .. "|r"
        else
            hint = "|cff94a3b8" .. L.TT_ZONE_BTN .. "|r"
        end
        local mode = (method == "preview") and (" [" .. L.PREVIEW_TAG .. "]") or ""
        if isManual then
            mode = mode .. " [" .. L.MANUAL_TAG .. "]"
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(bgName .. mode .. "\n" .. zShort .. " - " .. zName .. "\n" .. hint, 1, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    zoneBadge:SetScript("OnLeave", function()
        GameTooltip:Hide()
    end)
    bar.zoneBadge = zoneBadge

    -- Subtle vertical separator
    local sep = bar:CreateTexture(nil, "BORDER")
    sep:SetSize(1, 22)
    sep:SetColorTexture(Theme.UnpackRGBA(Theme.C.sep))
    bar.sep = sep

    -- Actions wrapper holds normal group, input group, combat help group, and cooldown shield
    local actionsWrap = CreateFrame("Frame", nil, bar)
    actionsWrap:SetSize(180, BTN_HEIGHT)
    bar.actionsWrap = actionsWrap

    local normalGroup = CreateFrame("Frame", "SentinelWarhornNormalGroup", actionsWrap, "SecureHandlerStateTemplate")
    normalGroup:SetAllPoints(actionsWrap)
    bar.normalGroup = normalGroup

    local inputGroup = CreateFrame("Frame", "SentinelWarhornInputGroup", actionsWrap, "SecureHandlerStateTemplate")
    inputGroup:SetAllPoints(actionsWrap)
    inputGroup:Hide()
    bar.inputGroup = inputGroup

    local combatGroup = CreateFrame("Frame", "SentinelWarhornCombatGroup", actionsWrap, "SecureHandlerStateTemplate")
    combatGroup:SetAllPoints(actionsWrap)
    combatGroup:Hide()
    bar.combatGroup = combatGroup

    local function CreateCalloutButton(parent, frameName, styleName, fontObj, width, label, kind, count, isHelp)
        local btn = Theme.CreateButton(parent, styleName, fontObj, nil, frameName, "SecureActionButtonTemplate,BackdropTemplate")
        btn:SetSize(width, BTN_HEIGHT)
        btn:SetLabel(label)
        btn._callKind = kind
        btn._callCount = count
        btn.tooltipFunc = MakeActionTooltip(kind, count, isHelp)
        btn:SetScript("PostClick", function(self, _, down)
            if down then
                return
            end
            local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
            if inCombat and not self._hasMacro then
                local lockLabel = (ns.state and ns.state.appliedHasZone and ns.state.appliedZoneLabel) or ns.L.UNKNOWN_ZONE
                if not (ns.state and ns.state.appliedHasZone and ns.state.appliedZoneId) then
                    ns.Print(string.format(ns.L.MSG_ZONE_LOCKED_COMBAT, lockLabel))
                    return
                end
                local c = self._isCustomInput and GetCustomCount() or self._callCount
                ns.Print(string.format(ns.L.MSG_SENT_PREVIEW, ns.Announcer.FormatMessage(self._callKind, lockLabel, c)))
                return
            end
            local bg, autoZone = ns.Locator.ResolveContext()
            local targetZone = ns.Locator.GetTargetZone(bg, autoZone)
            if not targetZone and not self._hasMacro then
                local c = self._isCustomInput and GetCustomCount() or self._callCount
                ShowZonePicker({ kind = self._callKind, count = c })
                return
            end
            local cd = ns.db and tonumber(ns.db.cooldown) or 1.0
            if cd > 0 then
                StartCooldownOverlay(cd, false)
            elseif ns.Announcer and ns.Announcer.RegisterBurstSend then
                local warned, lockSec = ns.Announcer.RegisterBurstSend()
                if warned then
                    StartCooldownOverlay(lockSec, true)
                end
            end
            if not self._hasMacro then
                local c = self._isCustomInput and GetCustomCount() or self._callCount
                ns.Print(string.format(ns.L.MSG_SENT_PREVIEW, ns.Announcer.GetPreviewMessage(self._callKind, c)))
            end
        end)
        return btn
    end

    -- Out of combat: [1] [2] [3] [+] [SAFE] (incoming + safe)
    bar.btn1 = CreateCalloutButton(normalGroup, "SentinelWarhornBtn1", "inc1", fonts.btn, 30, L.BTN_INC_1, "inc", 1, false)
    bar.btn2 = CreateCalloutButton(normalGroup, "SentinelWarhornBtn2", "inc2", fonts.btn, 30, L.BTN_INC_2, "inc", 2, false)
    bar.btn3 = CreateCalloutButton(normalGroup, "SentinelWarhornBtn3", "inc3", fonts.btn, 30, L.BTN_INC_3, "inc", 3, false)
    bar.btnBig = CreateCalloutButton(normalGroup, "SentinelWarhornBtnBig", "incBig", fonts.btn, 30, L.BTN_INC_BIG, "big", nil, false)
    bar.btnClear = CreateCalloutButton(normalGroup, "SentinelWarhornBtnClear", "clear", fonts.small, 42, L.BTN_CLEAR, "clear", nil, false)

    -- Out of combat (Input mode): [count] [SEND] [SAFE]
    local enemyInput = CreateFrame("EditBox", "SentinelWarhornEnemyInput", inputGroup, "BackdropTemplate")
    enemyInput:SetSize(INPUT_W, BTN_HEIGHT)
    enemyInput:SetAutoFocus(false)
    enemyInput:SetMaxLetters(6)
    enemyInput:SetJustifyH("CENTER")
    enemyInput:SetFontObject(fonts.btn)
    enemyInput:SetTextColor(Theme.UnpackRGBA(Theme.C.textPrimary))
    enemyInput:SetText("1")
    bar._lastCustomCount = "1"
    Theme.ApplyBackdrop(enemyInput, Theme.C.bgCard, Theme.C.borderWindow, 1)
    enemyInput:SetScript("OnTextChanged", function(self)
        local raw = self:GetText() or ""
        local sanitized = raw:gsub("[^%d%+%-]", "")
        if sanitized ~= raw then
            local cursor = self:GetCursorPosition() or #sanitized
            self:SetText(sanitized)
            self:SetCursorPosition(math.min(cursor, #sanitized))
            return
        end
        local effective = (sanitized ~= "") and sanitized or "1"
        if effective == bar._lastCustomCount then
            return
        end
        bar._lastCustomCount = effective
        if ns.ActionBar and ns.ActionBar.UpdateSecureAttributes then
            ActionBar.UpdateSecureAttributes()
        end
    end)
    enemyInput:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    enemyInput:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    bar.enemyInput = enemyInput

    bar.btnSend = CreateCalloutButton(inputGroup, "SentinelWarhornBtnSend", "primary", fonts.small, 46, L.BTN_SEND, "inc", 1, false)
    bar.btnSend._isCustomInput = true
    bar.btnSend.tooltipFunc = function()
        local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
        local msg
        if inCombat and ns.state and ns.state.appliedHasZone then
            msg = ns.Announcer.FormatMessage("inc", ns.state.appliedZoneLabel or L.UNKNOWN_ZONE, GetCustomCount())
        else
            msg = ns.Announcer.GetPreviewMessage("inc", GetCustomCount())
        end
        return string.format(L.TT_SEND_CUSTOM, msg)
    end
    bar.btnInputClear = CreateCalloutButton(inputGroup, "SentinelWarhornBtnInputClear", "clear", fonts.small, 42, L.BTN_CLEAR, "clear", nil, false)

    -- In combat: [1] [2] [3] [+] [CLEAR] (Help templates + fixed "{zone} clear")
    bar.help1 = CreateCalloutButton(combatGroup, "SentinelWarhornHelpBtn1", "inc1", fonts.btn, 30, L.BTN_INC_1, "help", 1, true)
    bar.help2 = CreateCalloutButton(combatGroup, "SentinelWarhornHelpBtn2", "inc2", fonts.btn, 30, L.BTN_INC_2, "help", 2, true)
    bar.help3 = CreateCalloutButton(combatGroup, "SentinelWarhornHelpBtn3", "inc3", fonts.btn, 30, L.BTN_INC_3, "help", 3, true)
    bar.helpBig = CreateCalloutButton(combatGroup, "SentinelWarhornHelpBtnBig", "incBig", fonts.btn, 30, L.BTN_INC_BIG, "helpBig", nil, true)
    bar.helpClear = CreateCalloutButton(combatGroup, "SentinelWarhornHelpBtnClear", "clearCombat", fonts.small, 42, L.BTN_CLEAR_COMBAT, "clearCombat", nil, false)
    local clearCombatStyle = Theme.ButtonStyles.clearCombat
    Theme.ApplyBackdrop(bar.helpClear, clearCombatStyle.bg, clearCombatStyle.border, 2)

    if RegisterStateDriver then
        RegisterStateDriver(bar.combatGroup, "visibility", "[combat] show; hide")
    end

    -- Non-protected subtle anti-spam blocker (transparent shield + 2px bottom bar)
    local cdOverlay = CreateFrame("Button", nil, actionsWrap)
    cdOverlay:SetAllPoints(actionsWrap)
    cdOverlay:SetFrameLevel(actionsWrap:GetFrameLevel() + 12)
    cdOverlay:EnableMouse(true)
    cdOverlay:Hide()
    cdOverlay:SetScript("OnClick", function()
        TriggerCooldownBump()
    end)
    local cdFill = cdOverlay:CreateTexture(nil, "OVERLAY")
    cdFill:SetHeight(2)
    cdFill:SetPoint("BOTTOMLEFT", cdOverlay, "BOTTOMLEFT", 0, 0)
    cdFill:SetColorTexture(0.64, 0.79, 0.53, 0.72)
    bar.cdOverlay = cdOverlay
    bar.cdFill = cdFill

    -- Compact non-protected base picker strip shown above the bar on demand
    zonePicker = CreateFrame("Frame", "SentinelWarhornZonePicker", bar, "BackdropTemplate")
    zonePicker:SetFrameStrata("HIGH")
    zonePicker:SetClampedToScreen(true)
    zonePicker:EnableMouse(true)
    zonePicker:Hide()
    Theme.ApplyBackdrop(zonePicker, Theme.C.bgHeader, Theme.C.borderWindow, 1)
    zonePicker:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            ActionBar.HidePopup()
        end
    end)
    bar.zonePicker = zonePicker

    ActionBar.ApplyPosition()
    ActionBar.Refresh()
    if ns.OmwSlot and ns.OmwSlot.Create then
        ns.OmwSlot.Create(bar)
    end
    return bar
end

function ActionBar.ShouldShow()
    local db = ns.db or {}
    if ns.state and ns.state.forceHidden then
        return false
    end
    local inBG = ns.Locator.IsInBattleground()
    if inBG then
        return true
    end
    if db.previewOutsideBG then
        return true
    end
    return false
end

function ActionBar.SetCombatState(inCombat)
    if not bar then
        return
    end
    local bg, autoZone, method = ns.Locator.ResolveContext()
    local _, dispLabel, _, isManual, isUnknown, isSticky = GetDisplayZoneState(inCombat, bg, autoZone, method)
    ApplyZoneBadgeLabel(dispLabel, isManual, isUnknown, isSticky)
    ApplyZoneBadgeStyle(inCombat, isManual, isUnknown, isSticky)
    UpdateLayout()
end

function ActionBar.UpdateSecureAttributes(cachedBg, cachedAutoZone, hasContext, cachedMethod)
    if not bar then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        if ns.state then
            ns.state.pendingSecureUpdate = true
        end
        return
    end
    if ns.state then
        ns.state.pendingSecureUpdate = false
    end

    local inputMode = ns.db and ns.db.inputMode == true
    if RegisterStateDriver and UnregisterStateDriver and lastDriverInputMode ~= inputMode then
        lastDriverInputMode = inputMode
        if inputMode then
            UnregisterStateDriver(bar.normalGroup, "visibility")
            bar.normalGroup:Hide()
            RegisterStateDriver(bar.inputGroup, "visibility", "[combat] hide; show")
        else
            UnregisterStateDriver(bar.inputGroup, "visibility")
            bar.inputGroup:Hide()
            RegisterStateDriver(bar.normalGroup, "visibility", "[combat] hide; show")
        end
    end

    -- Resolve BG zone and chat channel once instead of per button
    local db = ns.db or {}
    local bg, autoZone, method
    if hasContext then
        bg, autoZone, method = cachedBg, cachedAutoZone, cachedMethod
    else
        bg, autoZone, method = ns.Locator.ResolveContext()
    end
    local targetZone, isManual = ns.Locator.GetTargetZone(bg, autoZone)
    local zoneLabel = targetZone and ns.Battlegrounds.GetZoneLabel(targetZone, true) or nil
    local channel = (db.channel ~= "LOCAL") and ns.Announcer.ResolveChatChannel() or nil
    local slashPrefix = channel and ns.Announcer.GetSlashPrefix(channel) or nil

    local buttons = {
        bar.btn1, bar.btn2, bar.btn3, bar.btnBig, bar.btnClear,
        bar.btnSend, bar.btnInputClear,
        bar.help1, bar.help2, bar.help3, bar.helpBig, bar.helpClear,
    }
    for _, btn in ipairs(buttons) do
        if btn and btn._callKind then
            local macroText = nil
            if targetZone and slashPrefix then
                local count = btn._isCustomInput and GetCustomCount() or btn._callCount
                local msg = ns.Announcer.FormatMessage(btn._callKind, zoneLabel, count)
                if msg and msg ~= "" then
                    macroText = slashPrefix .. msg
                end
            end
            if btn._lastMacroText ~= macroText then
                btn._lastMacroText = macroText
                if macroText then
                    btn:SetAttribute("type", "macro")
                    btn:SetAttribute("macrotext", macroText)
                    btn._hasMacro = true
                else
                    btn:SetAttribute("type", nil)
                    btn:SetAttribute("macrotext", nil)
                    btn._hasMacro = false
                end
            end
        end
    end

    if ns.state then
        ns.state.appliedHasZone = true
        ns.state.appliedZoneId = targetZone and targetZone.id or nil
        ns.state.appliedZoneLabel = zoneLabel
        ns.state.appliedZoneName = targetZone and (targetZone.name or targetZone.short) or nil
        ns.state.appliedIsManual = isManual and true or false
        ns.state.appliedMethod = method
    end
end

function ActionBar.Refresh()
    if not bar then
        return
    end
    local db = ns.db or {}

    bar:SetScale(tonumber(db.scale) or 1.0)
    bar:SetAlpha(tonumber(db.alpha) or 1.0)

    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
    local bg, autoZone, method = ns.Locator.ResolveContext()
    ActionBar.UpdateSecureAttributes(bg, autoZone, true, method)
    local _, dispLabel, _, isManual, isUnknown, isSticky = GetDisplayZoneState(inCombat, bg, autoZone, method)
    ApplyZoneBadgeLabel(dispLabel, isManual, isUnknown, isSticky)

    if bar.btnSend and bar.btnSend.SetStyle then
        bar.btnSend:SetStyle("primary")
    end
    ApplyBarStyle()
    ApplyZoneBadgeStyle(inCombat, isManual, isUnknown, isSticky)
    UpdateGripVisual()

    UpdateLayout()

    if zonePicker and zonePicker:IsShown() then
        if not inCombat then
            if pendingCall and not isUnknown then
                ActionBar.HidePopup()
            else
                PopulateZonePicker()
            end
        end
    end

    if ActionBar.ShouldShow() then
        bar:Show()
    else
        bar:Hide()
    end

    if ns.OmwSlot and ns.OmwSlot.Refresh then
        ns.OmwSlot.Refresh()
    end
end

function ActionBar.Toggle()
    if not bar then
        ActionBar.Create()
    end
    ns.state.forceHidden = bar:IsShown()
    ActionBar.Refresh()
end
