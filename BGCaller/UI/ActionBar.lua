local ADDON, ns = ...

local ActionBar = {}
ns.ActionBar = ActionBar

local BAR_HEIGHT = 38
local BTN_HEIGHT = 28
local BTN_GAP = 7
local PAD_X = 6
local GRIP_W = 12
local TOGGLE_BTN_W = 16
local ZONE_BTN_MIN_W = 104
local ZONE_BTN_MAX_W = 148
local POPUP_ROW_H = 22
local POPUP_MIN_W = 178
local INPUT_W = 60
local HELP_MIN_W = 96

local bar = nil
local popup = nil
local popupRows = {}
local cdEndAt = 0
local cdDuration = 0
local cdBumpedUntil = 0
local lastDriverInputMode = nil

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

local function StartCooldownOverlay(duration)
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
    bar.cdFill:SetColorTexture(0.64, 0.79, 0.53, 0.72)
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
            bar.cdFill:SetColorTexture(0.64, 0.79, 0.53, 0.72)
        end
    end)
end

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

local function GetRightTopAnchor(frame)
    if not frame or not UIParent then
        return nil
    end
    local scale = frame:GetScale() or 1
    if scale == 0 then
        scale = 1
    end
    local right = frame:GetRight()
    local top = frame:GetTop()
    local parentRight = UIParent:GetRight()
    local parentTop = UIParent:GetTop()
    if not right or not top or not parentRight or not parentTop then
        return nil
    end
    local x = right - (parentRight / scale)
    local y = top - (parentTop / scale)
    return "TOPRIGHT", "TOPRIGHT", math.floor(x + 0.5), math.floor(y + 0.5)
end

local function PinBarRightEdge(frame)
    local point, relPoint, x, y = GetRightTopAnchor(frame)
    if point then
        frame:ClearAllPoints()
        frame:SetPoint(point, UIParent, relPoint, x, y)
        return point, relPoint, x, y
    end
    return nil
end

local function SaveBarPosition(frame)
    if not frame or not ns.db then
        return
    end
    local point, relPoint, x, y = PinBarRightEdge(frame)
    if point then
        ns.db.pos = {
            point = point,
            relPoint = relPoint,
            x = x,
            y = y,
        }
    end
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
    if popup and popup:IsShown() then
        popup:Hide()
    end
end

local function EnsurePopupRow(index)
    local Theme = ns.Theme
    local existing = popupRows[index]
    if existing then
        return existing
    end
    local btn = Theme.CreateButton(popup, "dropdownItem", Theme.Fonts().body, function(self)
        if self._isAuto then
            ns.Locator.ClearManualOverride()
        elseif self._zoneId then
            ns.Locator.SetManualOverride(self._zoneId)
        end
        ActionBar.HidePopup()
        ActionBar.Refresh()
    end)
    btn:SetHeight(POPUP_ROW_H)
    btn.label:ClearAllPoints()
    btn.label:SetPoint("LEFT", btn, "LEFT", 8, 0)
    btn.label:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
    btn.label:SetJustifyH("LEFT")

    btn.dot = btn:CreateTexture(nil, "OVERLAY")
    btn.dot:SetSize(6, 6)
    btn.dot:SetPoint("RIGHT", btn, "RIGHT", -7, 0)
    btn.dot:SetColorTexture(Theme.UnpackRGBA(Theme.C.sageText))
    btn.dot:Hide()

    popupRows[index] = btn
    return btn
end

local function PopulatePopup()
    if not popup or not bar then
        return
    end
    local L = ns.L
    local Theme = ns.Theme
    local bg, autoZone, method = ns.Locator.ResolveContext()
    local targetZone, isManual = ns.Locator.GetTargetZone(bg, autoZone)

    for _, row in ipairs(popupRows) do
        row:Hide()
    end

    -- Header label inside popup showing active BG name
    popup.headerLabel:SetText((bg and bg.name or "BG") .. (method == "preview" and (" (" .. L.PREVIEW_TAG .. ")") or ""))

    local rowIndex = 0
    local maxTextW = popup.headerLabel:GetStringWidth() or 120

    -- Row 1: Auto (Player position)
    rowIndex = rowIndex + 1
    local autoRow = EnsurePopupRow(rowIndex)
    autoRow._isAuto = true
    autoRow._zoneId = nil
    local autoText = L.AUTO_OPTION
    if autoZone and method ~= "preview" then
        autoText = L.AUTO_LABEL .. ": " .. (autoZone.short or autoZone.name)
    end
    autoRow.label:SetText(autoText)
    autoRow:SetStyle((not isManual) and "dropdownItemActive" or "dropdownItem")
    autoRow.dot:Hide()
    autoRow:Show()
    local aw = (autoRow.label:GetStringWidth() or 100) + 28
    if aw > maxTextW then
        maxTextW = aw
    end

    -- Base / zone rows for active BG
    if bg and bg.zones then
        for _, zone in ipairs(bg.zones) do
            rowIndex = rowIndex + 1
            local row = EnsurePopupRow(rowIndex)
            row._isAuto = false
            row._zoneId = zone.id

            local label
            if zone.short and zone.name and zone.short ~= zone.name then
                label = zone.short .. "  -  " .. zone.name
            else
                label = zone.name or zone.short or zone.id
            end
            row.label:SetText(label)

            local isSelected = isManual and targetZone and targetZone.id == zone.id
            local isCurrentAuto = (autoZone and autoZone.id == zone.id and method ~= "preview")
            row:SetStyle(isSelected and "dropdownItemActive" or "dropdownItem")
            row.dot:SetShown(isCurrentAuto)
            row:Show()

            local rw = (row.label:GetStringWidth() or 100) + 32
            if rw > maxTextW then
                maxTextW = rw
            end
        end
    end

    local popupW = math.max(POPUP_MIN_W, math.ceil(maxTextW))
    local headerH = 20
    local topPad = 6
    local y = -(headerH + topPad)

    for i = 1, rowIndex do
        local row = popupRows[i]
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", popup, "TOPLEFT", 5, y)
        row:SetPoint("TOPRIGHT", popup, "TOPRIGHT", -5, y)
        y = y - (POPUP_ROW_H + 2)
    end

    popup:SetSize(popupW, math.abs(y) + 4)

    -- Anchor above or below depending on screen space
    popup:ClearAllPoints()
    local barBottom = bar:GetBottom() or 200
    local needed = popup:GetHeight() + 8
    if barBottom < needed then
        popup:SetPoint("BOTTOMLEFT", bar.zoneBtn, "TOPLEFT", 0, 4)
    else
        popup:SetPoint("TOPLEFT", bar.zoneBtn, "BOTTOMLEFT", 0, -4)
    end
end

local function TogglePopup()
    if not popup then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        return
    end
    if popup:IsShown() then
        popup:Hide()
    else
        PopulatePopup()
        popup:Show()
    end
end

local function UpdateLayout()
    if not bar then
        return
    end
    local showClear = not ns.db or ns.db.showClear ~= false
    local hideZone = ns.db and ns.db.hideZoneSelector == true
    local inputMode = ns.db and ns.db.inputMode == true
    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false

    -- Keep the right edge pinned so collapsing/expanding slides the left side only
    if not inCombat and bar:GetRight() then
        local currentPoint = bar:GetPoint(1)
        if currentPoint ~= "TOPRIGHT" then
            SaveBarPosition(bar)
        end
    end

    local x = PAD_X

    bar.grip:ClearAllPoints()
    bar.grip:SetPoint("LEFT", bar, "LEFT", x, 0)
    x = x + GRIP_W + BTN_GAP

    bar.zoneToggleBtn:ClearAllPoints()
    bar.zoneToggleBtn:SetPoint("LEFT", bar, "LEFT", x, 0)
    bar.zoneToggleBtn:SetLabel(hideZone and "<" or ">")
    x = x + TOGGLE_BTN_W + BTN_GAP

    if hideZone then
        bar.zoneBtn:Hide()
        bar.sep:Hide()
        ActionBar.HidePopup()
    else
        bar.zoneBtn:Show()
        bar.zoneBtn:ClearAllPoints()
        bar.zoneBtn:SetPoint("LEFT", bar, "LEFT", x, 0)
        x = x + bar.zoneBtn:GetWidth() + BTN_GAP + 2

        bar.sep:Show()
        bar.sep:ClearAllPoints()
        bar.sep:SetPoint("LEFT", bar, "LEFT", x, 0)
        x = x + 1 + BTN_GAP + 2
    end

    bar.actionsWrap:ClearAllPoints()
    bar.actionsWrap:SetPoint("LEFT", bar, "LEFT", x, 0)

    local groupW = 0
    if inCombat then
        groupW = bar.helpBtn:GetWidth()
    elseif inputMode then
        local ix = 0
        bar.enemyInput:ClearAllPoints()
        bar.enemyInput:SetPoint("LEFT", bar.inputGroup, "LEFT", ix, 0)
        ix = ix + bar.enemyInput:GetWidth() + BTN_GAP

        bar.btnSend:ClearAllPoints()
        bar.btnSend:SetPoint("LEFT", bar.inputGroup, "LEFT", ix, 0)
        ix = ix + bar.btnSend:GetWidth() + BTN_GAP

        bar.btnInputClear:ClearAllPoints()
        bar.btnInputClear:SetPoint("LEFT", bar.inputGroup, "LEFT", ix, 0)
        ix = ix + bar.btnInputClear:GetWidth()

        bar.inputGroup:SetSize(ix, BTN_HEIGHT)
        groupW = ix
    else
        local buttons = { bar.btn1, bar.btn2, bar.btn3, bar.btnBig }
        if showClear then
            buttons[#buttons + 1] = bar.btnClear
            bar.btnClear:Show()
        else
            bar.btnClear:Hide()
        end

        local bx = 0
        for _, b in ipairs(buttons) do
            b:ClearAllPoints()
            b:SetPoint("LEFT", bar.normalGroup, "LEFT", bx, 0)
            bx = bx + b:GetWidth() + BTN_GAP
        end
        groupW = bx - BTN_GAP
        bar.normalGroup:SetSize(groupW, BTN_HEIGHT)
    end

    bar.actionsWrap:SetSize(groupW, BTN_HEIGHT)
    bar:SetSize(x + groupW + PAD_X, BAR_HEIGHT)
end

local function MakeActionTooltip(kind, count)
    return function()
        local L = ns.L
        local msg = ns.Announcer.GetPreviewMessage(kind, count)
        local bindMap = {
            inc1 = "BGCALLER_INC_1",
            inc2 = "BGCALLER_INC_2",
            inc3 = "BGCALLER_INC_3",
            big = "BGCALLER_INC_BIG",
            clear = "BGCALLER_CLEAR",
        }
        local keyId = (kind == "inc") and ("inc" .. tostring(count)) or kind
        local keyText = GetKeyText(bindMap[keyId])
        local text = string.format(L.TT_INC_FMT, msg)
        if keyText then
            text = text .. "\n|cff94a3b8[" .. keyText .. "]|r"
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

    bar = CreateFrame("Frame", "BGCallerActionBar", UIParent, "BackdropTemplate")
    bar:SetSize(320, BAR_HEIGHT)
    bar:SetFrameStrata("MEDIUM")
    bar:SetClampedToScreen(true)
    bar:SetMovable(true)
    bar:EnableMouse(true)
    bar:RegisterForDrag("LeftButton")
    Theme.ApplyBackdrop(bar, Theme.C.bgWindow, Theme.C.borderWindow, 1)

    bar:SetScript("OnDragStart", function(self)
        if not ns.db or not ns.db.locked then
            self:StartMoving()
            ActionBar.HidePopup()
        end
    end)

    bar:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SaveBarPosition(self)
    end)

    bar:SetScript("OnHide", function()
        if not UIParent or UIParent:IsShown() then
            ActionBar.HidePopup()
        end
    end)

    -- Left drag grip handle
    local grip = CreateFrame("Button", nil, bar)
    grip:SetSize(GRIP_W, BTN_HEIGHT)
    grip:RegisterForDrag("LeftButton")
    grip:RegisterForClicks("RightButtonUp")
    bar.grip = grip

    -- 2x3 grip dot matrix using WHITE8X8
    for row = 0, 2 do
        for col = 0, 1 do
            local dot = grip:CreateTexture(nil, "OVERLAY")
            dot:SetSize(2, 2)
            dot:SetColorTexture(Theme.UnpackRGBA(Theme.C.textMuted))
            dot:SetPoint("CENTER", grip, "CENTER", -2 + col * 4, 5 - row * 5)
        end
    end

    grip:SetScript("OnDragStart", function()
        if not ns.db or not ns.db.locked then
            bar:StartMoving()
            ActionBar.HidePopup()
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

    -- Collapse/expand toggle button for the zone selector (collapses right, expands left)
    local zoneToggleBtn = Theme.CreateButton(bar, "zoneToggle", fonts.small, function(_, button)
        if InCombatLockdown and InCombatLockdown() then
            return
        end
        if button == "RightButton" then
            ns.Locator.ClearManualOverride()
            ActionBar.HidePopup()
            ActionBar.Refresh()
            ns.Print(L.MSG_AUTO_RESET)
            return
        end
        if ns.db then
            ns.db.hideZoneSelector = not ns.db.hideZoneSelector
        end
        ActionBar.HidePopup()
        ActionBar.Refresh()
        if ns.OptionsPanel and ns.OptionsPanel.Refresh then
            ns.OptionsPanel.Refresh()
        end
    end)
    zoneToggleBtn:SetSize(TOGGLE_BTN_W, BTN_HEIGHT)
    zoneToggleBtn:SetLabel(">")
    zoneToggleBtn.tooltipFunc = function()
        if InCombatLockdown and InCombatLockdown() then
            return L.TT_ZONE_COMBAT
        end
        if ns.db and ns.db.hideZoneSelector then
            local bg, autoZone, method = ns.Locator.ResolveContext()
            local targetZone, isManual = ns.Locator.GetTargetZone(bg, autoZone)
            local useShort = not ns.db or ns.db.useShortNames ~= false
            local zName = ns.Battlegrounds.GetZoneLabel(targetZone, useShort)
            local tag = isManual and L.MANUAL_TAG or (method == "preview" and (bg and bg.short or "BG") or L.AUTO_LABEL)
            return string.format(L.TT_ZONE_SHOW, tag .. ": " .. (zName ~= "" and zName or L.NO_ZONE))
        end
        return L.TT_ZONE_HIDE
    end
    bar.zoneToggleBtn = zoneToggleBtn

    -- Zone selector dropdown button
    local zoneBtn = Theme.CreateButton(bar, "zoneAuto", fonts.zone, function(_, button)
        if InCombatLockdown and InCombatLockdown() then
            return
        end
        if button == "RightButton" then
            ns.Locator.ClearManualOverride()
            ActionBar.HidePopup()
            ActionBar.Refresh()
            ns.Print(L.MSG_AUTO_RESET)
        else
            TogglePopup()
        end
    end)
    zoneBtn:SetSize(ZONE_BTN_MIN_W, BTN_HEIGHT)
    zoneBtn.label:ClearAllPoints()
    zoneBtn.label:SetPoint("LEFT", zoneBtn, "LEFT", 7, 0)
    zoneBtn.label:SetPoint("RIGHT", zoneBtn, "RIGHT", -16, 0)
    zoneBtn.label:SetJustifyH("LEFT")
    zoneBtn.arrow = zoneBtn:CreateFontString(nil, "OVERLAY")
    zoneBtn.arrow:SetFontObject(fonts.small)
    zoneBtn.arrow:SetPoint("RIGHT", zoneBtn, "RIGHT", -5, 0)
    zoneBtn.arrow:SetText("v")
    zoneBtn.arrow:SetTextColor(Theme.UnpackRGBA(Theme.C.textSecondary))
    zoneBtn.tooltipFunc = function()
        local bg, autoZone, method = ns.Locator.ResolveContext()
        local targetZone, isManual = ns.Locator.GetTargetZone(bg, autoZone)
        local bgName = bg and bg.name or "?"
        local targetName = targetZone and (targetZone.name or targetZone.short) or L.NO_ZONE
        local mode = isManual and L.MANUAL_TAG or (method == "preview" and L.PREVIEW_TAG or L.AUTO_LABEL)
        if InCombatLockdown and InCombatLockdown() then
            return bgName .. " [" .. mode .. ": " .. targetName .. "]\n|cfff87171" .. L.TT_ZONE_COMBAT .. "|r"
        end
        return bgName .. " [" .. mode .. ": " .. targetName .. "]\n|cff94a3b8" .. L.TT_ZONE_BTN .. "|r"
    end
    bar.zoneBtn = zoneBtn

    -- Subtle vertical separator
    local sep = bar:CreateTexture(nil, "BORDER")
    sep:SetSize(1, 22)
    sep:SetColorTexture(Theme.UnpackRGBA(Theme.C.sep))
    bar.sep = sep

    -- Actions wrapper holds normal buttons, input mode group, combat HELP button, and subtle cooldown shield
    local actionsWrap = CreateFrame("Frame", nil, bar)
    actionsWrap:SetSize(180, BTN_HEIGHT)
    bar.actionsWrap = actionsWrap

    local normalGroup = CreateFrame("Frame", "BGCallerNormalGroup", actionsWrap, "SecureHandlerStateTemplate")
    normalGroup:SetAllPoints(actionsWrap)
    bar.normalGroup = normalGroup

    local inputGroup = CreateFrame("Frame", "BGCallerInputGroup", actionsWrap, "SecureHandlerStateTemplate")
    inputGroup:SetAllPoints(actionsWrap)
    inputGroup:Hide()
    bar.inputGroup = inputGroup

    -- Secure macro action buttons: [1] [2] [3] [+] [CLR]
    -- Using SecureActionButtonTemplate bypasses InChatMessagingLockdown as a direct player click
    local function CreateCalloutButton(parent, frameName, styleName, fontObj, width, label, kind, count)
        local btn = Theme.CreateButton(parent, styleName, fontObj, nil, frameName, "SecureActionButtonTemplate,BackdropTemplate")
        btn:SetSize(width, BTN_HEIGHT)
        btn:SetLabel(label)
        btn._callKind = kind
        btn._callCount = count
        btn.tooltipFunc = MakeActionTooltip(kind, count)
        btn:SetScript("PostClick", function(self, _, down)
            if down then
                return
            end
            ActionBar.HidePopup()
            local bg, autoZone = ns.Locator.ResolveContext()
            local targetZone = ns.Locator.GetTargetZone(bg, autoZone)
            local useShort = not ns.db or ns.db.useShortNames ~= false
            local zLbl = ns.Battlegrounds.GetZoneLabel(targetZone, useShort)
            if ns.state and zLbl ~= "" then
                ns.state.lastCallZone = zLbl
            end

            local cd = ns.db and tonumber(ns.db.cooldown) or 1.0
            StartCooldownOverlay(cd)

            if not self._hasMacro then
                local c = self._isCustomInput and GetCustomCount() or self._callCount
                ns.Print(string.format(ns.L.MSG_SENT_PREVIEW, ns.Announcer.GetPreviewMessage(self._callKind, c)))
            end
            if ns.state and ns.state.manualZoneId and ns.db and ns.db.autoResetAfterCall then
                if not InCombatLockdown or not InCombatLockdown() then
                    ns.Locator.ClearManualOverride()
                    ActionBar.Refresh()
                end
            end
        end)
        return btn
    end

    bar.btn1 = CreateCalloutButton(normalGroup, "BGCallerBtn1", "inc1", fonts.btn, 30, L.BTN_INC_1, "inc", 1)
    bar.btn2 = CreateCalloutButton(normalGroup, "BGCallerBtn2", "inc2", fonts.btn, 30, L.BTN_INC_2, "inc", 2)
    bar.btn3 = CreateCalloutButton(normalGroup, "BGCallerBtn3", "inc3", fonts.btn, 30, L.BTN_INC_3, "inc", 3)
    bar.btnBig = CreateCalloutButton(normalGroup, "BGCallerBtnBig", "incBig", fonts.btn, 34, L.BTN_INC_BIG, "big")
    bar.btnClear = CreateCalloutButton(normalGroup, "BGCallerBtnClear", "clear", fonts.small, 38, L.BTN_CLEAR, "clear")

    -- Input mode controls: [count] [SEND] [CLR]
    local enemyInput = CreateFrame("EditBox", "BGCallerEnemyInput", inputGroup, "BackdropTemplate")
    enemyInput:SetSize(INPUT_W, BTN_HEIGHT)
    enemyInput:SetAutoFocus(false)
    enemyInput:SetMaxLetters(6)
    enemyInput:SetJustifyH("CENTER")
    enemyInput:SetFontObject(fonts.btn)
    enemyInput:SetTextColor(Theme.UnpackRGBA(Theme.C.textPrimary))
    enemyInput:SetText("1")
    Theme.ApplyBackdrop(enemyInput, Theme.C.bgCard, Theme.C.borderWindow, 1)
    enemyInput:SetScript("OnTextChanged", function()
        if ns.ActionBar and ns.ActionBar.UpdateSecureAttributes then
            ActionBar.UpdateSecureAttributes()
        end
    end)
    enemyInput:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    enemyInput:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    bar.enemyInput = enemyInput

    bar.btnSend = CreateCalloutButton(inputGroup, "BGCallerBtnSend", "primary", fonts.small, 46, L.BTN_SEND, "inc", 1)
    bar.btnSend._isCustomInput = true
    bar.btnSend.tooltipFunc = function()
        return string.format(L.TT_SEND_CUSTOM, ns.Announcer.GetPreviewMessage("inc", GetCustomCount()))
    end

    bar.btnInputClear = CreateCalloutButton(inputGroup, "BGCallerBtnInputClear", "clear", fonts.small, 38, L.BTN_CLEAR, "clear")

    -- Combat-only ! HELP button (no enemy count, remembers last zone)
    bar.helpBtn = CreateCalloutButton(actionsWrap, "BGCallerBtnHelp", "incBig", fonts.btn, HELP_MIN_W, L.BTN_HELP, "help")
    bar.helpBtn:ClearAllPoints()
    bar.helpBtn:SetPoint("LEFT", actionsWrap, "LEFT", 0, 0)
    bar.helpBtn.tooltipFunc = function()
        return string.format(L.TT_HELP, ns.Announcer.GetPreviewMessage("help"))
    end
    bar.helpBtn:Hide()

    if RegisterStateDriver then
        RegisterStateDriver(bar.helpBtn, "visibility", "[combat] show; hide")
    end

    -- Non-protected subtle anti-spam blocker (transparent shield + 2px bottom bar)
    local cdOverlay = CreateFrame("Button", nil, actionsWrap)
    cdOverlay:SetAllPoints(actionsWrap)
    cdOverlay:SetFrameLevel(actionsWrap:GetFrameLevel() + 12)
    cdOverlay:EnableMouse(true)
    cdOverlay:Hide()
    cdOverlay:SetScript("OnClick", function()
        local now = GetTime and GetTime() or 0
        cdBumpedUntil = now + 0.18
        if bar.cdFill then
            bar.cdFill:SetColorTexture(0.97, 0.44, 0.44, 0.85)
        end
    end)
    local cdFill = cdOverlay:CreateTexture(nil, "OVERLAY")
    cdFill:SetHeight(2)
    cdFill:SetPoint("BOTTOMLEFT", cdOverlay, "BOTTOMLEFT", 0, 0)
    cdFill:SetColorTexture(0.64, 0.79, 0.53, 0.72)
    bar.cdOverlay = cdOverlay
    bar.cdFill = cdFill

    -- Dropdown popup menu
    popup = CreateFrame("Frame", "BGCallerZonePopup", bar, "BackdropTemplate")
    popup:SetFrameStrata("DIALOG")
    popup:SetClampedToScreen(true)
    popup:EnableMouse(true)
    Theme.ApplyBackdrop(popup, Theme.C.bgPopup, Theme.C.borderWindow, 1)
    popup:Hide()

    popup.headerLabel = popup:CreateFontString(nil, "OVERLAY")
    popup.headerLabel:SetFontObject(fonts.small)
    popup.headerLabel:SetPoint("TOPLEFT", popup, "TOPLEFT", 9, -6)
    popup.headerLabel:SetTextColor(Theme.UnpackRGBA(Theme.C.sageText))

    popup.headerLine = Theme.Line(popup, Theme.C.borderSubtle, "TOPLEFT", popup, "TOPLEFT", 5, -21, "TOPRIGHT", popup, "TOPRIGHT", -5, -21, 1)

    ActionBar.ApplyPosition()
    ActionBar.Refresh()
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
    if not db.onlyInBG then
        return true
    end
    return false
end

function ActionBar.SetCombatState(inCombat)
    if not bar then
        return
    end
    local Theme = ns.Theme
    if inCombat then
        ActionBar.HidePopup()
        bar:SetBackdropBorderColor(0.62, 0.07, 0.22, 1.0)
        if bar.zoneBtn then
            bar.zoneBtn:Disable()
            bar.zoneBtn:SetAlpha(0.55)
        end
        if bar.zoneToggleBtn then
            bar.zoneToggleBtn:Disable()
            bar.zoneToggleBtn:SetAlpha(0.55)
        end
    else
        if bar.zoneBtn then
            bar.zoneBtn:Enable()
            bar.zoneBtn:SetAlpha(1.0)
        end
        if bar.zoneToggleBtn then
            bar.zoneToggleBtn:Enable()
            bar.zoneToggleBtn:SetAlpha(1.0)
        end
        local bg, autoZone = ns.Locator.ResolveContext()
        local _, isManual = ns.Locator.GetTargetZone(bg, autoZone)
        bar:SetBackdropBorderColor(Theme.UnpackRGBA(isManual and Theme.C.borderActive or Theme.C.borderWindow))
    end
    UpdateLayout()
end

function ActionBar.UpdateSecureAttributes()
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
    local useShort = db.useShortNames ~= false
    local bg, autoZone = ns.Locator.ResolveContext()
    local targetZone = ns.Locator.GetTargetZone(bg, autoZone)
    local zoneLabel = ns.Battlegrounds.GetZoneLabel(targetZone, useShort)
    local channel = (db.channel ~= "LOCAL") and ns.Announcer.ResolveChatChannel() or nil
    local slashPrefix = channel and ns.Announcer.GetSlashPrefix(channel) or nil

    local buttons = {
        bar.btn1, bar.btn2, bar.btn3, bar.btnBig, bar.btnClear,
        bar.btnSend, bar.btnInputClear, bar.helpBtn,
    }
    for _, btn in ipairs(buttons) do
        if btn and btn._callKind then
            local macroText = nil
            if slashPrefix then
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
end

function ActionBar.Refresh()
    if not bar then
        return
    end
    local L = ns.L
    local Theme = ns.Theme
    local db = ns.db or {}

    bar:SetScale(tonumber(db.scale) or 1.0)
    bar:SetAlpha(tonumber(db.alpha) or 1.0)

    ActionBar.UpdateSecureAttributes()

    local bg, autoZone, method = ns.Locator.ResolveContext()
    local targetZone, isManual = ns.Locator.GetTargetZone(bg, autoZone)
    local useShort = db.useShortNames ~= false
    local zoneText = ns.Battlegrounds.GetZoneLabel(targetZone, useShort)
    if zoneText == "" then
        zoneText = L.NO_ZONE
    end

    local prefix
    if isManual then
        prefix = "|cfffbbf24" .. L.MANUAL_TAG .. ":|r "
        bar.zoneBtn:SetStyle("zoneManual")
        bar:SetBackdropBorderColor(Theme.UnpackRGBA(Theme.C.borderActive))
    elseif method == "preview" then
        prefix = "|cff64748b" .. (bg and bg.short or "BG") .. ":|r "
        bar.zoneBtn:SetStyle("zoneAuto")
        bar:SetBackdropBorderColor(Theme.UnpackRGBA(Theme.C.borderWindow))
    else
        prefix = "|cffa3c988" .. L.AUTO_LABEL .. ":|r "
        bar.zoneBtn:SetStyle("zoneAuto")
        bar:SetBackdropBorderColor(Theme.UnpackRGBA(Theme.C.borderWindow))
    end

    local hideZone = db.hideZoneSelector == true
    local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
    if inCombat then
        bar:SetBackdropBorderColor(0.62, 0.07, 0.22, 1.0)
        bar.zoneBtn:Disable()
        bar.zoneBtn:SetAlpha(0.55)
        bar.zoneToggleBtn:Disable()
        bar.zoneToggleBtn:SetAlpha(0.55)
    else
        bar.zoneBtn:Enable()
        bar.zoneBtn:SetAlpha(1.0)
        bar.zoneToggleBtn:Enable()
        bar.zoneToggleBtn:SetAlpha(1.0)
    end
    if bar.zoneToggleBtn then
        bar.zoneToggleBtn:SetStyle((hideZone and isManual) and "zoneToggleManual" or "zoneToggle")
    end

    bar.zoneBtn.label:SetText(prefix .. zoneText)
    local desiredW = math.ceil((bar.zoneBtn.label:GetStringWidth() or 70) + 28)
    if desiredW < ZONE_BTN_MIN_W then
        desiredW = ZONE_BTN_MIN_W
    elseif desiredW > ZONE_BTN_MAX_W then
        desiredW = ZONE_BTN_MAX_W
    end
    bar.zoneBtn:SetWidth(desiredW)

    UpdateLayout()

    if popup and popup:IsShown() then
        PopulatePopup()
    end

    if ActionBar.ShouldShow() then
        bar:Show()
    else
        bar:Hide()
    end
end

function ActionBar.Toggle()
    if not bar then
        ActionBar.Create()
    end
    ns.state.forceHidden = bar:IsShown()
    ActionBar.Refresh()
end
