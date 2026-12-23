local ADDON, ns = ...

local OptionsPanel = {}
ns.OptionsPanel = OptionsPanel

local panel = nil
local category = nil
local activeKeyRow = nil
local activePopup = nil
local refreshers = {}

local CHANNEL_ORDER = { "AUTO", "INSTANCE_CHAT", "RAID", "PARTY", "SAY", "YELL", "LOCAL" }

local BINDING_ROWS = {
    { id = "SENTINELWARHORN_INC_1", labelKey = "BIND_INC_1" },
    { id = "SENTINELWARHORN_INC_2", labelKey = "BIND_INC_2" },
    { id = "SENTINELWARHORN_INC_3", labelKey = "BIND_INC_3" },
    { id = "SENTINELWARHORN_INC_BIG", labelKey = "BIND_INC_BIG" },
    { id = "SENTINELWARHORN_CLEAR", labelKey = "BIND_CLEAR" },
    { id = "SENTINELWARHORN_TOGGLE", labelKey = "BIND_TOGGLE" },
    { id = "SENTINELWARHORN_RESET_AUTO", labelKey = "BIND_RESET_AUTO" },
    { id = "SENTINELWARHORN_CYCLE_ZONE", labelKey = "BIND_CYCLE_ZONE" },
}

local function CloseActivePopup()
    if activePopup then
        activePopup:Hide()
        activePopup = nil
    end
end

local function GetChannelLabel(key)
    local L = ns.L
    local map = {
        AUTO = L.CH_AUTO,
        INSTANCE_CHAT = L.CH_INSTANCE,
        RAID = L.CH_RAID,
        PARTY = L.CH_PARTY,
        SAY = L.CH_SAY,
        YELL = L.CH_YELL,
        LOCAL = L.CH_LOCAL,
    }
    return map[key] or key
end

local function FormatBindingKey(bindingId)
    local L = ns.L
    local key = GetBindingKey and GetBindingKey(bindingId) or nil
    if not key then
        return L.OPT_KEY_NONE
    end
    if GetBindingText then
        return GetBindingText(key, "KEY_", true)
    end
    return key
end

local function GetActionDisplayName(action)
    if not action or action == "" then
        return ""
    end
    local label = _G["BINDING_NAME_" .. action]
    if label and label ~= "" then
        return label
    end
    if GetBindingName then
        local ok, name = pcall(GetBindingName, action)
        if ok and name and name ~= "" then
            return name
        end
    end
    return action
end

local function IsModifierKey(key)
    return key == "LSHIFT" or key == "RSHIFT"
        or key == "LCTRL" or key == "RCTRL"
        or key == "LALT" or key == "RALT"
        or key == "SHIFT" or key == "CTRL" or key == "ALT"
end

local function BuildCombo(baseKey)
    local combo = ""
    if IsControlKeyDown and IsControlKeyDown() then
        combo = combo .. "CTRL-"
    end
    if IsAltKeyDown and IsAltKeyDown() then
        combo = combo .. "ALT-"
    end
    if IsShiftKeyDown and IsShiftKeyDown() then
        combo = combo .. "SHIFT-"
    end
    return combo .. baseKey
end

local function MapMouseButton(button)
    if button == "MiddleButton" then
        return "BUTTON3"
    elseif button == "Button4" then
        return "BUTTON4"
    elseif button == "Button5" then
        return "BUTTON5"
    end
    return nil
end

local function StopKeyCapture()
    if not activeKeyRow then
        return
    end
    local row = activeKeyRow
    activeKeyRow = nil
    row:EnableKeyboard(false)
    row:EnableMouseWheel(false)
    if row.SetPropagateKeyboardInput then
        row:SetPropagateKeyboardInput(true)
    end
    row:SetScript("OnKeyDown", nil)
    row:SetScript("OnMouseWheel", nil)
    row:SetScript("OnMouseDown", row._defaultOnMouseDown)
    row:SetStyle("keyBind")
    row:SetLabel(FormatBindingKey(row._bindingId))
end

local function ApplyBinding(bindingId, combo)
    local L = ns.L
    if InCombatLockdown and InCombatLockdown() then
        ns.Print(L.OPT_COMBAT_ERR)
        return
    end
    local prevAction = nil
    if combo and GetBindingAction then
        local existing = GetBindingAction(combo)
        if existing and existing ~= "" and existing ~= bindingId then
            prevAction = existing
        end
    end
    local old1, old2 = GetBindingKey(bindingId)
    if old1 then
        SetBinding(old1, nil)
    end
    if old2 then
        SetBinding(old2, nil)
    end
    if combo then
        SetBinding(combo, bindingId)
        ns.Print(string.format(L.MSG_KEY_BOUND, _G["BINDING_NAME_" .. bindingId] or bindingId, combo))
        if prevAction then
            ns.Print(string.format(L.MSG_KEY_OVERWRITE, combo, GetActionDisplayName(prevAction)))
        end
    else
        ns.Print(string.format(L.MSG_KEY_UNBOUND, _G["BINDING_NAME_" .. bindingId] or bindingId))
    end
    if SaveBindings and GetCurrentBindingSet then
        SaveBindings(GetCurrentBindingSet())
    end
    OptionsPanel.Refresh()
end

local function StartKeyCapture(row)
    local L = ns.L
    if InCombatLockdown and InCombatLockdown() then
        ns.Print(L.OPT_COMBAT_ERR)
        return
    end
    if activeKeyRow == row then
        StopKeyCapture()
        return
    end
    CloseActivePopup()
    StopKeyCapture()
    activeKeyRow = row
    row:SetStyle("keyListen")
    row:SetLabel(L.OPT_KEY_PRESS)
    row:EnableKeyboard(true)
    row:EnableMouseWheel(true)
    if row.SetPropagateKeyboardInput then
        row:SetPropagateKeyboardInput(false)
    end
    row:SetScript("OnKeyDown", function(self, key)
        if not key or IsModifierKey(key) then
            return
        end
        if key == "ESCAPE" then
            StopKeyCapture()
            return
        end
        local combo = BuildCombo(key)
        local targetId = self._bindingId
        StopKeyCapture()
        ApplyBinding(targetId, combo)
    end)
    row:SetScript("OnMouseWheel", function(self, delta)
        local wheelKey = (delta and delta > 0) and "MOUSEWHEELUP" or "MOUSEWHEELDOWN"
        local combo = BuildCombo(wheelKey)
        local targetId = self._bindingId
        StopKeyCapture()
        ApplyBinding(targetId, combo)
    end)
    row:SetScript("OnMouseDown", function(self, button)
        local mapped = MapMouseButton(button)
        if mapped then
            local combo = BuildCombo(mapped)
            local targetId = self._bindingId
            StopKeyCapture()
            ApplyBinding(targetId, combo)
        elseif self._defaultOnMouseDown then
            self._defaultOnMouseDown(self, button)
        end
    end)
end

local function CreateSectionHeader(parent, text, y)
    local Theme = ns.Theme
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(Theme.Fonts().heading)
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", 16, y)
    fs:SetText(text)
    fs:SetTextColor(Theme.UnpackRGBA(Theme.C.sageText))

    Theme.Line(parent, Theme.C.borderWindow, "TOPLEFT", parent, "TOPLEFT", 16, y - 16, "TOPRIGHT", parent, "TOPRIGHT", -24, y - 16, 1)
    return y - 28
end

local function CreateCheckbox(parent, label, getFunc, setFunc, x, y)
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)

    local fs = cb:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(ns.Theme.Fonts().body)
    fs:SetPoint("LEFT", cb, "RIGHT", 6, 0)
    fs:SetText(label)
    fs:SetTextColor(ns.Theme.UnpackRGBA(ns.Theme.C.textPrimary))

    cb:SetScript("OnClick", function(self)
        setFunc(self:GetChecked() and true or false)
        ns.ActionBar.Refresh()
        OptionsPanel.Refresh()
    end)

    refreshers[#refreshers + 1] = function()
        cb:SetChecked(getFunc() and true or false)
    end

    return y - 26
end

local function CreateSelectorRow(parent, label, getOptions, getValue, setValue, getLabel, y)
    local Theme = ns.Theme
    local fonts = Theme.Fonts()

    local lbl = parent:CreateFontString(nil, "OVERLAY")
    lbl:SetFontObject(fonts.body)
    lbl:SetPoint("TOPLEFT", parent, "TOPLEFT", 18, y - 5)
    lbl:SetWidth(205)
    lbl:SetJustifyH("LEFT")
    lbl:SetText(label .. ":")
    lbl:SetTextColor(Theme.UnpackRGBA(Theme.C.textSecondary))

    local prevBtn = Theme.CreateButton(parent, "secondary", fonts.body, function()
        CloseActivePopup()
        local opts = getOptions()
        local cur = getValue()
        local prevIdx = #opts
        for i, v in ipairs(opts) do
            if v == cur then
                prevIdx = ((i - 2) % #opts) + 1
                break
            end
        end
        setValue(opts[prevIdx])
        OptionsPanel.Refresh()
    end)
    prevBtn:SetSize(24, 24)
    prevBtn:SetPoint("TOPLEFT", parent, "TOPLEFT", 228, y)
    prevBtn:SetLabel("<")

    local mainBtn = Theme.CreateButton(parent, "secondary", fonts.body, nil)
    mainBtn:SetSize(222, 24)
    mainBtn:SetPoint("LEFT", prevBtn, "RIGHT", 4, 0)

    local nextBtn = Theme.CreateButton(parent, "secondary", fonts.body, function()
        CloseActivePopup()
        local opts = getOptions()
        local cur = getValue()
        local nextIdx = 1
        for i, v in ipairs(opts) do
            if v == cur then
                nextIdx = (i % #opts) + 1
                break
            end
        end
        setValue(opts[nextIdx])
        OptionsPanel.Refresh()
    end)
    nextBtn:SetSize(24, 24)
    nextBtn:SetPoint("LEFT", mainBtn, "RIGHT", 4, 0)
    nextBtn:SetLabel(">")

    local popup = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    popup:SetFrameStrata("DIALOG")
    popup:SetFrameLevel(parent:GetFrameLevel() + 20)
    popup:SetPoint("TOPLEFT", prevBtn, "BOTTOMLEFT", 0, -2)
    popup:SetWidth(278)
    popup:Hide()
    Theme.ApplyBackdrop(popup, Theme.C.bgPopup, Theme.C.borderWindow, 1)

    local itemButtons = {}
    local function PopulatePopup()
        local opts = getOptions()
        local cur = getValue()
        local itemH = 22
        local pad = 4
        for _, b in ipairs(itemButtons) do
            b:Hide()
        end
        for i, val in ipairs(opts) do
            local b = itemButtons[i]
            if not b then
                b = Theme.CreateButton(popup, "dropdownItem", fonts.body, nil)
                b:SetHeight(itemH)
                itemButtons[i] = b
            end
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", popup, "TOPLEFT", pad, -(pad + (i - 1) * itemH))
            b:SetWidth(278 - pad * 2)
            b.label:SetJustifyH("LEFT")
            b.label:ClearAllPoints()
            b.label:SetPoint("LEFT", b, "LEFT", 8, 0)
            b.label:SetPoint("RIGHT", b, "RIGHT", -8, 0)
            b:SetStyle(val == cur and "dropdownItemActive" or "dropdownItem")
            b:SetLabel(getLabel(val))
            b:SetScript("OnClick", function()
                CloseActivePopup()
                setValue(val)
                OptionsPanel.Refresh()
            end)
            b:Show()
        end
        popup:SetHeight(pad * 2 + #opts * itemH)
    end

    mainBtn:SetScript("OnClick", function()
        if activePopup == popup then
            CloseActivePopup()
            return
        end
        StopKeyCapture()
        CloseActivePopup()
        PopulatePopup()
        activePopup = popup
        popup:Show()
    end)

    refreshers[#refreshers + 1] = function()
        mainBtn:SetLabel(getLabel(getValue()) .. "  v")
    end

    return y - 32
end

local function CreateSlider(parent, label, minVal, maxVal, step, fmt, getFunc, setFunc, x, y, width)
    local Theme = ns.Theme
    local title = parent:CreateFontString(nil, "OVERLAY")
    title:SetFontObject(Theme.Fonts().body)
    title:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    title:SetTextColor(Theme.UnpackRGBA(Theme.C.textPrimary))

    local slider = CreateFrame("Slider", nil, parent, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 18)
    slider:SetWidth(width or 210)
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    if slider.SetObeyStepOnDrag then
        slider:SetObeyStepOnDrag(true)
    end
    if slider.Low then slider.Low:SetText(tostring(minVal)) end
    if slider.High then slider.High:SetText(tostring(maxVal)) end
    if slider.Text then slider.Text:SetText("") end

    local updating = false
    slider:SetScript("OnValueChanged", function(_, value)
        if updating then
            return
        end
        local rounded = math.floor(value / step + 0.5) * step
        title:SetText(label .. ": |cffa3c988" .. string.format(fmt, rounded) .. "|r")
        setFunc(rounded)
        ns.ActionBar.Refresh()
    end)

    refreshers[#refreshers + 1] = function()
        updating = true
        local v = tonumber(getFunc()) or minVal
        slider:SetValue(v)
        title:SetText(label .. ": |cffa3c988" .. string.format(fmt, v) .. "|r")
        updating = false
    end

    return y - 50
end

local function CreateEditBox(parent, label, getFunc, setFunc, x, y, width)
    local Theme = ns.Theme
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(Theme.Fonts().body)
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetText(label)
    fs:SetTextColor(Theme.UnpackRGBA(Theme.C.textSecondary))

    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    box:SetSize(width or 380, 24)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 16)
    box:SetAutoFocus(false)
    box:SetFontObject(Theme.Fonts().body)
    box:SetTextColor(Theme.UnpackRGBA(Theme.C.textPrimary))
    box:SetTextInsets(8, 8, 0, 0)
    Theme.ApplyBackdrop(box, Theme.C.bgCard, Theme.C.borderWindow, 1)

    local function Commit(self)
        local raw = self:GetText() or ""
        local trimmed = raw:gsub("^%s+", ""):gsub("%s+$", "")
        if trimmed == "" then
            setFunc("")
            ns.Print(ns.L.MSG_TPL_EMPTY_RESTORED)
        else
            setFunc(raw)
        end
        OptionsPanel.Refresh()
        ns.ActionBar.Refresh()
    end

    box:SetScript("OnEnterPressed", function(self)
        Commit(self)
        self:ClearFocus()
    end)
    box:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
        OptionsPanel.Refresh()
    end)
    box:SetScript("OnEditFocusLost", function(self)
        Commit(self)
    end)
    box:SetScript("OnShow", function(self)
        self:SetTextColor(Theme.UnpackRGBA(Theme.C.textPrimary))
        self:SetText(getFunc() or "")
        self:SetCursorPosition(0)
    end)

    refreshers[#refreshers + 1] = function()
        if not box:HasFocus() then
            box:SetTextColor(Theme.UnpackRGBA(Theme.C.textPrimary))
            box:SetText(getFunc() or "")
            box:SetCursorPosition(0)
        end
    end

    return y - 48
end

local function TemplatesMatch(preset)
    if not ns.db or not preset then
        return false
    end
    return ns.db.templateInc == preset.inc
        and ns.db.templateBig == preset.big
        and ns.db.templateClear == preset.clear
        and ns.db.templateHelp == preset.help
        and ns.db.templateHelpBig == preset.helpBig
end

function OptionsPanel.Refresh()
    for _, fn in ipairs(refreshers) do
        fn()
    end
end

function OptionsPanel.RefreshIfShown()
    if panel and panel:IsShown() then
        OptionsPanel.Refresh()
    end
end

function OptionsPanel.Create()
    if panel then
        return panel
    end

    local L = ns.L
    local Theme = ns.Theme
    local fonts = Theme.Fonts()

    panel = CreateFrame("Frame", "SentinelWarhornOptionsPanel", UIParent)
    panel.name = L.ADDON_NAME
    panel:SetScript("OnShow", function()
        OptionsPanel.Refresh()
    end)
    panel:SetScript("OnHide", function()
        StopKeyCapture()
        CloseActivePopup()
    end)

    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -4)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -24, 4)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(560, 860)
    scroll:SetScrollChild(content)

    scroll:SetScript("OnSizeChanged", function(_, width)
        if width and width > 0 then
            content:SetWidth(math.max(520, width - 4))
        end
    end)

    -- Logo & Title
    local logo = content:CreateTexture(nil, "ARTWORK")
    logo:SetSize(32, 32)
    logo:SetPoint("TOPLEFT", content, "TOPLEFT", 16, -12)
    logo:SetTexture("Interface\\AddOns\\SentinelWarhorn\\Assets\\SentinelWarhornIcon")

    local title = content:CreateFontString(nil, "OVERLAY")
    title:SetFontObject(fonts.title)
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, 0)
    title:SetText("|cffa3c988" .. L.OPT_TITLE .. "|r")

    local subtitle = content:CreateFontString(nil, "OVERLAY")
    subtitle:SetFontObject(fonts.body)
    subtitle:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    subtitle:SetText(L.ADDON_SUBTITLE)
    subtitle:SetTextColor(Theme.UnpackRGBA(Theme.C.textSecondary))

    -- Combat warning banner (visible only during InCombatLockdown)
    local combatBanner = CreateFrame("Frame", nil, content, "BackdropTemplate")
    combatBanner:SetHeight(24)
    combatBanner:SetPoint("TOPLEFT", content, "TOPLEFT", 16, -50)
    combatBanner:SetPoint("TOPRIGHT", content, "TOPRIGHT", -24, -50)
    Theme.ApplyBackdrop(combatBanner, Theme.C.dangerBg, Theme.C.dangerBorder, 1)
    combatBanner.text = combatBanner:CreateFontString(nil, "OVERLAY")
    combatBanner.text:SetFontObject(fonts.small)
    combatBanner.text:SetPoint("LEFT", combatBanner, "LEFT", 8, 0)
    combatBanner.text:SetPoint("RIGHT", combatBanner, "RIGHT", -8, 0)
    combatBanner.text:SetJustifyH("LEFT")
    combatBanner.text:SetTextColor(Theme.UnpackRGBA(Theme.C.dangerText))
    combatBanner.text:SetText(L.OPT_COMBAT_NOTICE)
    combatBanner:Hide()

    refreshers[#refreshers + 1] = function()
        local inCombat = (InCombatLockdown and InCombatLockdown()) and true or false
        combatBanner:SetShown(inCombat)
    end

    -- Section 1: General & Action Bar
    local y = CreateSectionHeader(content, L.OPT_SECTION_GENERAL, -82)
    y = CreateCheckbox(content, L.OPT_ONLY_IN_BG,
        function() return ns.db.onlyInBG end,
        function(v) ns.db.onlyInBG = v end, 16, y)
    y = CreateCheckbox(content, L.OPT_PREVIEW_OUTSIDE,
        function() return ns.db.previewOutsideBG end,
        function(v) ns.db.previewOutsideBG = v end, 16, y)
    y = CreateCheckbox(content, L.OPT_LOCK_BAR,
        function() return ns.db.locked end,
        function(v) ns.db.locked = v end, 16, y)
    y = CreateCheckbox(content, L.OPT_INPUT_MODE,
        function() return ns.db.inputMode end,
        function(v) ns.db.inputMode = v end, 16, y)
    y = CreateCheckbox(content, L.OPT_SHOW_CLEAR,
        function() return ns.db.showClear end,
        function(v) ns.db.showClear = v end, 16, y)
    y = CreateCheckbox(content, L.OPT_USE_SHORT,
        function() return ns.db.useShortNames end,
        function(v) ns.db.useShortNames = v end, 16, y)

    y = y - 6

    -- Output channel selector (< [Current v] >) - refreshes secure action bar macros immediately
    y = CreateSelectorRow(content, L.OPT_CHANNEL,
        function() return CHANNEL_ORDER end,
        function() return ns.db.channel or "AUTO" end,
        function(val)
            ns.db.channel = val
            ns.ActionBar.Refresh()
        end,
        GetChannelLabel,
        y)

    -- Preview BG selector (< [Current v] >)
    y = CreateSelectorRow(content, L.OPT_PREVIEW_BG,
        function() return ns.Battlegrounds.ORDER end,
        function() return ns.db.previewBG or "AB" end,
        function(val)
            ns.db.previewBG = val
            ns.Locator.ClearManualOverride()
            ns.ActionBar.Refresh()
        end,
        function(id)
            local bg = ns.Battlegrounds.GetById(id)
            return bg and (bg.name .. " (" .. bg.short .. ")") or id
        end,
        y)

    y = y - 8

    -- Sliders in spacious 2-column grid
    CreateSlider(content, L.OPT_SCALE, 0.75, 1.50, 0.05, "%.2f",
        function() return ns.db.scale end,
        function(v) ns.db.scale = v end, 18, y, 210)
    y = CreateSlider(content, L.OPT_ALPHA, 0.35, 1.00, 0.05, "%.2f",
        function() return ns.db.alpha end,
        function(v) ns.db.alpha = v end, 258, y, 210)
    y = CreateSlider(content, L.OPT_COOLDOWN, 0.0, 5.0, 0.5, "%.1fs",
        function() return ns.db.cooldown end,
        function(v) ns.db.cooldown = v end, 18, y, 210)

    -- Reset position & safe local preview button
    local resetPosBtn = Theme.CreateButton(content, "secondary", fonts.body, function()
        CloseActivePopup()
        ns.db.pos = nil
        ns.ActionBar.ApplyPosition()
        ns.Print(L.MSG_POS_RESET)
    end)
    resetPosBtn:SetSize(165, 24)
    resetPosBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 18, y)
    resetPosBtn:SetLabel(L.OPT_RESET_POS)

    local testBtn = Theme.CreateButton(content, "primary", fonts.body, function()
        CloseActivePopup()
        ns.Print(string.format(L.MSG_SENT_PREVIEW, ns.Announcer.GetPreviewMessage("inc", 3)))
    end)
    testBtn:SetSize(165, 24)
    testBtn:SetPoint("LEFT", resetPosBtn, "RIGHT", 10, 0)
    testBtn:SetLabel(L.OPT_TEST_MSG)

    y = y - 40

    -- Section 2: Message Templates
    y = CreateSectionHeader(content, L.OPT_SECTION_TEMPLATES, y)

    local tplHint = content:CreateFontString(nil, "OVERLAY")
    tplHint:SetFontObject(fonts.small)
    tplHint:SetPoint("TOPLEFT", content, "TOPLEFT", 18, y)
    tplHint:SetPoint("TOPRIGHT", content, "TOPRIGHT", -24, y)
    tplHint:SetJustifyH("LEFT")
    tplHint:SetText(L.OPT_TPL_HINT)
    tplHint:SetTextColor(Theme.UnpackRGBA(Theme.C.textMuted))
    y = y - 22

    y = CreateEditBox(content, L.OPT_TPL_INC,
        function() return ns.db.templateInc end,
        function(v) ns.db.templateInc = v ~= "" and v or ns.Announcer.DEFAULT_TEMPLATES.inc end, 18, y, 420)
    y = CreateEditBox(content, L.OPT_TPL_BIG,
        function() return ns.db.templateBig end,
        function(v) ns.db.templateBig = v ~= "" and v or ns.Announcer.DEFAULT_TEMPLATES.big end, 18, y, 420)
    y = CreateEditBox(content, L.OPT_TPL_CLEAR,
        function() return ns.db.templateClear end,
        function(v) ns.db.templateClear = v ~= "" and v or ns.Announcer.DEFAULT_TEMPLATES.clear end, 18, y, 420)
    y = CreateEditBox(content, L.OPT_TPL_HELP,
        function() return ns.db.templateHelp end,
        function(v) ns.db.templateHelp = v ~= "" and v or ns.Announcer.DEFAULT_TEMPLATES.help end, 18, y, 420)
    y = CreateEditBox(content, L.OPT_TPL_HELP_BIG,
        function() return ns.db.templateHelpBig end,
        function(v) ns.db.templateHelpBig = v ~= "" and v or ns.Announcer.DEFAULT_TEMPLATES.helpBig end, 18, y, 420)

    local presetFullBtn = Theme.CreateButton(content, "secondary", fonts.body, function()
        CloseActivePopup()
        ns.db.templateInc = ns.Announcer.DEFAULT_TEMPLATES.inc
        ns.db.templateBig = ns.Announcer.DEFAULT_TEMPLATES.big
        ns.db.templateClear = ns.Announcer.DEFAULT_TEMPLATES.clear
        ns.db.templateHelp = ns.Announcer.DEFAULT_TEMPLATES.help
        ns.db.templateHelpBig = ns.Announcer.DEFAULT_TEMPLATES.helpBig
        OptionsPanel.Refresh()
        ns.ActionBar.Refresh()
    end)
    presetFullBtn:SetSize(110, 24)
    presetFullBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 18, y)
    presetFullBtn:SetLabel(L.OPT_PRESET_FULL)

    local presetShortBtn = Theme.CreateButton(content, "secondary", fonts.body, function()
        CloseActivePopup()
        ns.db.templateInc = ns.Announcer.SHORT_TEMPLATES.inc
        ns.db.templateBig = ns.Announcer.SHORT_TEMPLATES.big
        ns.db.templateClear = ns.Announcer.SHORT_TEMPLATES.clear
        ns.db.templateHelp = ns.Announcer.SHORT_TEMPLATES.help
        ns.db.templateHelpBig = ns.Announcer.SHORT_TEMPLATES.helpBig
        OptionsPanel.Refresh()
        ns.ActionBar.Refresh()
    end)
    presetShortBtn:SetSize(110, 24)
    presetShortBtn:SetPoint("LEFT", presetFullBtn, "RIGHT", 8, 0)
    presetShortBtn:SetLabel(L.OPT_PRESET_SHORT)

    local resetTplBtn = Theme.CreateButton(content, "secondary", fonts.body, function()
        CloseActivePopup()
        ns.db.templateInc = ns.Announcer.DEFAULT_TEMPLATES.inc
        ns.db.templateBig = ns.Announcer.DEFAULT_TEMPLATES.big
        ns.db.templateClear = ns.Announcer.DEFAULT_TEMPLATES.clear
        ns.db.templateHelp = ns.Announcer.DEFAULT_TEMPLATES.help
        ns.db.templateHelpBig = ns.Announcer.DEFAULT_TEMPLATES.helpBig
        OptionsPanel.Refresh()
        ns.ActionBar.Refresh()
        ns.Print(L.MSG_TPL_RESET)
    end)
    resetTplBtn:SetSize(160, 24)
    resetTplBtn:SetPoint("LEFT", presetShortBtn, "RIGHT", 8, 0)
    resetTplBtn:SetLabel(L.OPT_RESET_TPL)

    refreshers[#refreshers + 1] = function()
        presetFullBtn:SetStyle(TemplatesMatch(ns.Announcer.DEFAULT_TEMPLATES) and "primary" or "secondary")
        presetShortBtn:SetStyle(TemplatesMatch(ns.Announcer.SHORT_TEMPLATES) and "primary" or "secondary")
    end

    y = y - 34

    local previewText = content:CreateFontString(nil, "OVERLAY")
    previewText:SetFontObject(fonts.body)
    previewText:SetPoint("TOPLEFT", content, "TOPLEFT", 18, y)
    previewText:SetPoint("TOPRIGHT", content, "TOPRIGHT", -24, y)
    previewText:SetJustifyH("LEFT")
    previewText:SetTextColor(Theme.UnpackRGBA(Theme.C.goldText))
    refreshers[#refreshers + 1] = function()
        local p1 = ns.Announcer.GetPreviewMessage("inc", 3)
        local p2 = ns.Announcer.GetPreviewMessage("big")
        local p3 = ns.Announcer.GetPreviewMessage("clear")
        local p4 = ns.Announcer.GetPreviewMessage("help", 4)
        previewText:SetText(L.OPT_PREVIEW_LBL .. "  " .. p1 .. " | " .. p2 .. " | " .. p3 .. "\n" .. p4)
    end

    y = y - 40

    -- Section 3: Keybindings (all 8 actions from Bindings.xml, keyboard + mouse + wheel)
    y = CreateSectionHeader(content, L.OPT_SECTION_KEYS, y)
    local keyHint = content:CreateFontString(nil, "OVERLAY")
    keyHint:SetFontObject(fonts.small)
    keyHint:SetPoint("TOPLEFT", content, "TOPLEFT", 18, y)
    keyHint:SetText(L.OPT_KEY_HINT)
    keyHint:SetTextColor(Theme.UnpackRGBA(Theme.C.textMuted))
    y = y - 20

    for _, spec in ipairs(BINDING_ROWS) do
        local rowLbl = content:CreateFontString(nil, "OVERLAY")
        rowLbl:SetFontObject(fonts.body)
        rowLbl:SetPoint("TOPLEFT", content, "TOPLEFT", 18, y - 5)
        rowLbl:SetText(L[spec.labelKey] or spec.id)
        rowLbl:SetTextColor(Theme.UnpackRGBA(Theme.C.textPrimary))

        local bindBtn = Theme.CreateButton(content, "keyBind", fonts.body, function(self, button)
            if button == "RightButton" then
                StopKeyCapture()
                ApplyBinding(self._bindingId, nil)
            elseif button == "LeftButton" then
                StartKeyCapture(self)
            end
        end)
        bindBtn._defaultOnMouseDown = bindBtn:GetScript("OnMouseDown")
        bindBtn._bindingId = spec.id
        bindBtn:SetSize(180, 22)
        bindBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 260, y)
        bindBtn:SetLabel(FormatBindingKey(spec.id))

        refreshers[#refreshers + 1] = function()
            if activeKeyRow ~= bindBtn then
                bindBtn:SetLabel(FormatBindingKey(spec.id))
            end
        end

        y = y - 26
    end

    y = y - 10
    local openKeysBtn = Theme.CreateButton(content, "secondary", fonts.body, function()
        CloseActivePopup()
        StopKeyCapture()
        if Settings and Settings.OpenToCategory and Settings.KEYBINDINGS_CATEGORY_ID then
            Settings.OpenToCategory(Settings.KEYBINDINGS_CATEGORY_ID)
        elseif KeyBindingFrame_LoadUI then
            KeyBindingFrame_LoadUI()
            if KeyBindingFrame and KeyBindingFrame.Show then
                KeyBindingFrame:Show()
            end
        end
    end)
    openKeysBtn:SetSize(180, 24)
    openKeysBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 18, y)
    openKeysBtn:SetLabel(L.OPT_OPEN_BLIZZ_KEYS)

    content:SetHeight(math.abs(y) + 50)

    -- Register in Options -> AddOns (modern Settings API with legacy fallback)
    if Settings and Settings.RegisterCanvasLayoutCategory then
        category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
        Settings.RegisterAddOnCategory(category)
        panel.category = category
    elseif InterfaceOptions_AddCategory then
        InterfaceOptions_AddCategory(panel)
    end

    return panel
end

function OptionsPanel.Open()
    if not panel then
        OptionsPanel.Create()
    end
    OptionsPanel.Refresh()
    if Settings and Settings.OpenToCategory and category and category.GetID then
        Settings.OpenToCategory(category:GetID())
    elseif InterfaceOptionsFrame_OpenToCategory then
        InterfaceOptionsFrame_OpenToCategory(panel)
        InterfaceOptionsFrame_OpenToCategory(panel)
    end
end
