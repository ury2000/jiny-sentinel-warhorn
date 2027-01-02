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

    refreshers[#refreshers + 1] = function()
        fs:SetTextColor(Theme.UnpackRGBA(Theme.C.sageText))
    end

    Theme.Line(parent, Theme.C.borderWindow, "TOPLEFT", parent, "TOPLEFT", 16, y - 18, "TOPRIGHT", parent, "TOPRIGHT", -24, y - 18, 1)
    return y - 28
end

local function CreateCheckbox(parent, label, desc, getFunc, setFunc, x, y)
    local Theme = ns.Theme
    local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)

    local fs = cb:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(Theme.Fonts().body)
    fs:SetPoint("TOPLEFT", cb, "TOPRIGHT", 6, -3)
    fs:SetText(label)
    fs:SetTextColor(Theme.UnpackRGBA(Theme.C.textPrimary))

    local stepH = 28
    if desc and desc ~= "" then
        local d = cb:CreateFontString(nil, "OVERLAY")
        d:SetFontObject(Theme.Fonts().small)
        d:SetPoint("TOPLEFT", fs, "BOTTOMLEFT", 0, -2)
        d:SetWidth(460)
        d:SetJustifyH("LEFT")
        d:SetText(desc)
        d:SetTextColor(Theme.UnpackRGBA(Theme.C.textHint))
        stepH = 44
    end

    cb:SetScript("OnClick", function(self)
        setFunc(self:GetChecked() and true or false)
        ns.ActionBar.Refresh()
        OptionsPanel.Refresh()
    end)

    refreshers[#refreshers + 1] = function()
        cb:SetChecked(getFunc() and true or false)
    end

    return y - stepH
end

local function CreateSelectorRow(parent, label, getOptions, getValue, setValue, getLabel, y, openUpward)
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
    mainBtn.label:ClearAllPoints()
    mainBtn.label:SetPoint("LEFT", mainBtn, "LEFT", 8, 0)
    mainBtn.label:SetPoint("RIGHT", mainBtn, "RIGHT", -18, 0)
    mainBtn.label:SetJustifyH("LEFT")
    if mainBtn.label.SetWordWrap then
        mainBtn.label:SetWordWrap(false)
    end
    mainBtn:SetScript("OnMouseDown", nil)
    mainBtn:SetScript("OnMouseUp", nil)

    local arrow = mainBtn:CreateFontString(nil, "OVERLAY")
    arrow:SetFontObject(fonts.body)
    arrow:SetPoint("RIGHT", mainBtn, "RIGHT", -7, 0)
    arrow:SetJustifyH("RIGHT")
    arrow:SetText("v")
    arrow:SetTextColor(Theme.UnpackRGBA(Theme.C.textSecondary))
    mainBtn:HookScript("OnEnter", function(self)
        local st = self._style or Theme.ButtonStyles.secondary
        arrow:SetTextColor(Theme.UnpackRGBA(st.hoverText, 1, 1, 1, 1))
    end)
    mainBtn:HookScript("OnLeave", function()
        arrow:SetTextColor(Theme.UnpackRGBA(Theme.C.textSecondary))
    end)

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
    if openUpward then
        popup:SetPoint("BOTTOMLEFT", prevBtn, "TOPLEFT", 0, 2)
    else
        popup:SetPoint("TOPLEFT", prevBtn, "BOTTOMLEFT", 0, -2)
    end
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
        mainBtn:SetLabel(getLabel(getValue()))
    end

    return y - 32
end

local function CreateSlider(parent, label, minVal, maxVal, step, fmt, getFunc, setFunc, x, y, width, hintText, isHintActive)
    local Theme = ns.Theme
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(width or 210, hintText and 62 or 48)
    holder:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)

    local title = holder:CreateFontString(nil, "OVERLAY")
    title:SetFontObject(Theme.Fonts().body)
    title:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    title:SetTextColor(Theme.UnpackRGBA(Theme.C.textPrimary))

    local slider = CreateFrame("Slider", nil, holder, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -18)
    slider:SetWidth(width or 210)
    slider:SetMinMaxValues(minVal, maxVal)
    slider:SetValueStep(step)
    if slider.SetObeyStepOnDrag then
        slider:SetObeyStepOnDrag(true)
    end
    if slider.Low then slider.Low:SetText(tostring(minVal)) end
    if slider.High then slider.High:SetText(tostring(maxVal)) end
    if slider.Text then slider.Text:SetText("") end

    local hint = nil
    if hintText and hintText ~= "" then
        hint = holder:CreateFontString(nil, "OVERLAY")
        hint:SetFontObject(Theme.Fonts().small)
        hint:SetPoint("TOPLEFT", slider, "BOTTOMLEFT", 0, -10)
        hint:SetWidth(width or 210)
        hint:SetJustifyH("LEFT")
        hint:SetText(hintText)
        hint:SetTextColor(Theme.UnpackRGBA(Theme.C.textHint))
    end

    local function UpdateHintColor(val)
        if hint then
            local active = isHintActive and isHintActive(val)
            hint:SetTextColor(Theme.UnpackRGBA(active and Theme.C.goldText or Theme.C.textHint))
        end
    end

    local updating = false
    slider:SetScript("OnValueChanged", function(_, value)
        if updating then
            return
        end
        local rounded = math.floor(value / step + 0.5) * step
        title:SetText(label .. ": " .. Theme.Colorize(string.format(fmt, rounded)))
        UpdateHintColor(rounded)
        setFunc(rounded)
        ns.ActionBar.Refresh()
    end)

    refreshers[#refreshers + 1] = function()
        updating = true
        local v = tonumber(getFunc()) or minVal
        slider:SetValue(v)
        title:SetText(label .. ": " .. Theme.Colorize(string.format(fmt, v)))
        UpdateHintColor(v)
        updating = false
    end

    function holder:SetSliderWidth(w)
        self:SetWidth(w)
        slider:SetWidth(w)
        if hint then
            hint:SetWidth(w)
        end
    end

    return holder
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
        if ns.SoundPing and ns.SoundPing.StopPreview then
            ns.SoundPing.StopPreview()
        end
    end)

    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -4)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -24, 4)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(560, 1000)
    scroll:SetScrollChild(content)

    local layoutDynamic = nil
    scroll:SetScript("OnSizeChanged", function(_, width)
        if width and width > 0 then
            local cw = math.max(520, width - 4)
            content:SetWidth(cw)
            if layoutDynamic then
                layoutDynamic(cw)
            end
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
    title:SetText(Theme.Colorize(L.OPT_TITLE))

    refreshers[#refreshers + 1] = function()
        title:SetText(Theme.Colorize(L.OPT_TITLE))
    end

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
    y = CreateCheckbox(content, L.OPT_PREVIEW_OUTSIDE, L.OPT_PREVIEW_OUTSIDE_DESC,
        function() return ns.db.previewOutsideBG end,
        function(v) ns.db.previewOutsideBG = v end, 16, y)
    y = CreateCheckbox(content, L.OPT_LOCK_BAR, L.OPT_LOCK_BAR_DESC,
        function() return ns.db.locked end,
        function(v) ns.db.locked = v end, 16, y)
    y = CreateCheckbox(content, L.OPT_INPUT_MODE, L.OPT_INPUT_MODE_DESC,
        function() return ns.db.inputMode end,
        function(v) ns.db.inputMode = v end, 16, y)
    y = CreateCheckbox(content, L.OPT_SHOW_CLEAR, L.OPT_SHOW_CLEAR_DESC,
        function() return ns.db.showClear end,
        function(v) ns.db.showClear = v end, 16, y)
    y = CreateCheckbox(content, L.OPT_ENABLE_OMW, L.OPT_ENABLE_OMW_DESC,
        function() return ns.db.enableOmw == true end,
        function(v)
            ns.db.enableOmw = v
            if ns.Detector and ns.Detector.SyncEvents then
                ns.Detector.SyncEvents()
            end
            if ns.OmwSlot and ns.OmwSlot.Refresh then
                ns.OmwSlot.Refresh()
            end
        end, 16, y)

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

    -- Class / accent theme swatches (responsive 1-line when wide, wraps cleanly when narrow)
    local themeWrap = CreateFrame("Frame", nil, content)
    themeWrap:SetPoint("TOPLEFT", content, "TOPLEFT", 18, y)
    themeWrap:SetPoint("TOPRIGHT", content, "TOPRIGHT", -24, y)
    themeWrap:SetHeight(24)

    local themeLbl = themeWrap:CreateFontString(nil, "OVERLAY")
    themeLbl:SetFontObject(fonts.body)
    themeLbl:SetPoint("TOPLEFT", themeWrap, "TOPLEFT", 0, -5)
    themeLbl:SetWidth(205)
    themeLbl:SetJustifyH("LEFT")
    themeLbl:SetText(L.OPT_THEME .. ":")
    themeLbl:SetTextColor(Theme.UnpackRGBA(Theme.C.textSecondary))

    local swatchButtons = {}
    local orderedSwatches = {}
    local autoBtn = Theme.CreateButton(themeWrap, "secondary", fonts.small, function()
        CloseActivePopup()
        ns.db.theme = "AUTO"
        Theme.ApplyAccent("AUTO")
        OptionsPanel.Refresh()
        ns.ActionBar.Refresh()
    end)
    autoBtn:SetSize(88, 22)
    autoBtn:SetPoint("TOPLEFT", themeWrap, "TOPLEFT", 210, 0)
    autoBtn:SetLabel(L.THEME_AUTO)
    swatchButtons["AUTO"] = autoBtn

    for idx = 2, #Theme.ACCENT_ORDER do
        local id = Theme.ACCENT_ORDER[idx]
        local meta = Theme.ACCENTS[id]
        local btn = CreateFrame("Button", nil, themeWrap, "BackdropTemplate")
        btn:SetSize(20, 20)
        Theme.ApplyBackdrop(btn, Theme.HexToRGBA(meta.hex, 0.95), Theme.C.borderWindow, 1)
        btn:SetScript("OnClick", function()
            CloseActivePopup()
            ns.db.theme = id
            Theme.ApplyAccent(id)
            OptionsPanel.Refresh()
            ns.ActionBar.Refresh()
        end)
        btn:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText((L[meta.labelKey] or id) .. " (#" .. meta.hex .. ")", 1, 1, 1, 1, true)
            GameTooltip:Show()
        end)
        btn:SetScript("OnLeave", function()
            GameTooltip:Hide()
        end)
        swatchButtons[id] = btn
        orderedSwatches[#orderedSwatches + 1] = btn
    end

    refreshers[#refreshers + 1] = function()
        local cur = (ns.db and ns.db.theme) or "AUTO"
        local isAuto = (cur == "AUTO" or cur == "forever")
        local labelName = isAuto and "Forever" or (Theme.ACCENTS[cur] and L[Theme.ACCENTS[cur].labelKey] or cur)
        themeLbl:SetText(L.OPT_THEME .. ": " .. Theme.Colorize(labelName))
        autoBtn:SetStyle(isAuto and "primary" or "secondary")
        for id, btn in pairs(swatchButtons) do
            if id ~= "AUTO" then
                local meta = Theme.ACCENTS[id]
                if id == cur then
                    btn:SetBackdropBorderColor(1, 1, 1, 1)
                else
                    btn:SetBackdropBorderColor(Theme.UnpackRGBA(Theme.C.borderWindow))
                end
                btn:SetBackdropColor(Theme.UnpackRGBA(Theme.HexToRGBA(meta.hex, id == cur and 1.0 or 0.72)))
            end
        end
    end

    -- Bar style selector (Casual / Jiny vs Forever action bar) aligned on the same x=210 grid column
    local barStyleWrap = CreateFrame("Frame", nil, content)
    barStyleWrap:SetPoint("TOPLEFT", themeWrap, "BOTTOMLEFT", 0, -10)
    barStyleWrap:SetPoint("TOPRIGHT", themeWrap, "BOTTOMRIGHT", 0, -10)
    barStyleWrap:SetHeight(24)

    local barStyleLbl = barStyleWrap:CreateFontString(nil, "OVERLAY")
    barStyleLbl:SetFontObject(fonts.body)
    barStyleLbl:SetPoint("TOPLEFT", barStyleWrap, "TOPLEFT", 0, -5)
    barStyleLbl:SetWidth(205)
    barStyleLbl:SetJustifyH("LEFT")
    barStyleLbl:SetText(L.OPT_BAR_STYLE .. ":")
    barStyleLbl:SetTextColor(Theme.UnpackRGBA(Theme.C.textSecondary))

    local styleJinyBtn = Theme.CreateButton(barStyleWrap, "secondary", fonts.small, function()
        CloseActivePopup()
        ns.db.barStyle = "jiny"
        OptionsPanel.Refresh()
        ns.ActionBar.Refresh()
    end)
    styleJinyBtn:SetSize(88, 22)
    styleJinyBtn:SetPoint("TOPLEFT", barStyleWrap, "TOPLEFT", 210, 0)
    styleJinyBtn:SetLabel(L.BAR_STYLE_JINY)
    styleJinyBtn.tooltip = L.BAR_STYLE_JINY_TT

    local styleForeverBtn = Theme.CreateButton(barStyleWrap, "secondary", fonts.small, function()
        CloseActivePopup()
        ns.db.barStyle = "forever"
        OptionsPanel.Refresh()
        ns.ActionBar.Refresh()
    end)
    styleForeverBtn:SetSize(88, 22)
    styleForeverBtn:SetPoint("LEFT", styleJinyBtn, "RIGHT", 6, 0)
    styleForeverBtn:SetLabel(L.BAR_STYLE_FOREVER)
    styleForeverBtn.tooltip = L.BAR_STYLE_FOREVER_TT

    refreshers[#refreshers + 1] = function()
        local style = (ns.db and ns.db.barStyle == "forever") and "forever" or "jiny"
        local labelName = (style == "forever") and L.BAR_STYLE_FOREVER or L.BAR_STYLE_JINY
        barStyleLbl:SetText(L.OPT_BAR_STYLE .. ": " .. Theme.Colorize(labelName))
        styleJinyBtn:SetStyle(style == "jiny" and "primary" or "secondary")
        styleForeverBtn:SetStyle(style == "forever" and "primary" or "secondary")
    end

    -- Responsive sliders container (3 columns when wide, 2 columns otherwise)
    local slidersWrap = CreateFrame("Frame", nil, content)
    slidersWrap:SetPoint("TOPLEFT", barStyleWrap, "BOTTOMLEFT", 0, -14)
    slidersWrap:SetPoint("TOPRIGHT", barStyleWrap, "BOTTOMRIGHT", 0, -14)
    slidersWrap:SetHeight(66)

    local slScale = CreateSlider(slidersWrap, L.OPT_SCALE, 0.75, 1.50, 0.05, "%.2f",
        function() return ns.db.scale end,
        function(v) ns.db.scale = v end, 0, 0, 180)
    local slAlpha = CreateSlider(slidersWrap, L.OPT_ALPHA, 0.35, 1.00, 0.05, "%.2f",
        function() return ns.db.alpha end,
        function(v) ns.db.alpha = v end, 200, 0, 180)
    local slCooldown = CreateSlider(slidersWrap, L.OPT_COOLDOWN, 0.0, 5.0, 0.5, "%.1fs",
        function() return ns.db.cooldown end,
        function(v) ns.db.cooldown = v end, 400, 0, 180,
        L.OPT_COOLDOWN_ZERO_HINT,
        function(v) return (tonumber(v) or 0) <= 0 end)

    -- Lower container anchored below slidersWrap so dynamic reflow never overlaps
    local lowerWrap = CreateFrame("Frame", nil, content)
    lowerWrap:SetPoint("TOPLEFT", slidersWrap, "BOTTOMLEFT", -18, -10)
    lowerWrap:SetPoint("TOPRIGHT", slidersWrap, "BOTTOMRIGHT", 24, -10)
    lowerWrap:SetHeight(600)

    local topOffsetBeforeTheme = math.abs(y)
    local advancedOpen = false

    -- Reset position & safe local preview buttons
    local resetPosBtn = Theme.CreateButton(lowerWrap, "secondary", fonts.body, function()
        CloseActivePopup()
        ns.db.pos = nil
        ns.ActionBar.ApplyPosition()
        ns.Print(L.MSG_POS_RESET)
    end)
    resetPosBtn:SetSize(165, 24)
    resetPosBtn:SetPoint("TOPLEFT", lowerWrap, "TOPLEFT", 18, 0)
    resetPosBtn:SetLabel(L.OPT_RESET_POS)

    local testBtn = Theme.CreateButton(lowerWrap, "primary", fonts.body, function()
        CloseActivePopup()
        ns.Print(string.format(L.MSG_SENT_PREVIEW, ns.Announcer.GetPreviewMessage("inc", 3)))
    end)
    testBtn:SetSize(165, 24)
    testBtn:SetPoint("LEFT", resetPosBtn, "RIGHT", 10, 0)
    testBtn:SetLabel(L.OPT_TEST_MSG)

    refreshers[#refreshers + 1] = function()
        testBtn:SetStyle("primary")
    end

    -- Compact WoW Chat-box Preview (always visible)
    local chatBox = CreateFrame("Frame", nil, lowerWrap, "BackdropTemplate")
    chatBox:SetPoint("TOPLEFT", lowerWrap, "TOPLEFT", 18, -36)
    chatBox:SetPoint("TOPRIGHT", lowerWrap, "TOPRIGHT", -24, -36)
    chatBox:SetHeight(86)
    Theme.ApplyBackdrop(chatBox, { 0.02, 0.03, 0.05, 0.90 }, Theme.C.borderWindow, 1)

    local chatHeader = chatBox:CreateFontString(nil, "OVERLAY")
    chatHeader:SetFontObject(fonts.small)
    chatHeader:SetPoint("TOPLEFT", chatBox, "TOPLEFT", 10, -7)
    chatHeader:SetText(L.OPT_CHAT_PREVIEW_TITLE)
    chatHeader:SetTextColor(Theme.UnpackRGBA(Theme.C.textMuted))

    local chatLines = {}
    for i = 1, 4 do
        local line = chatBox:CreateFontString(nil, "OVERLAY")
        line:SetFontObject(fonts.body)
        line:SetPoint("TOPLEFT", chatBox, "TOPLEFT", 10, -(23 + (i - 1) * 15))
        line:SetPoint("TOPRIGHT", chatBox, "TOPRIGHT", -10, -(23 + (i - 1) * 15))
        line:SetJustifyH("LEFT")
        chatLines[i] = line
    end

    local function GetChannelChatMeta()
        local ch = ns.Announcer.ResolveChatChannel()
        local who = (UnitName and UnitName("player")) or "You"
        if ch == "INSTANCE_CHAT" then
            return "[Battleground] [" .. who .. "]: ", "ff7f00"
        elseif ch == "RAID" then
            return "[Raid] [" .. who .. "]: ", "ff7f00"
        elseif ch == "PARTY" then
            return "[Party] [" .. who .. "]: ", "aaaaff"
        elseif ch == "YELL" then
            return "[" .. who .. "] yells: ", "ff4040"
        elseif ch == "SAY" then
            return "[" .. who .. "] says: ", "ffffff"
        end
        return "|cff" .. (Theme.ActiveAccentHex or "2CB8C9") .. "[Sentinel Warhorn]|r ", "e2e8f0"
    end

    refreshers[#refreshers + 1] = function()
        local prefix, hex = GetChannelChatMeta()
        local p1 = ns.Announcer.GetPreviewMessage("inc", 3)
        local p2 = ns.Announcer.GetPreviewMessage("big")
        local p3 = ns.Announcer.GetPreviewMessage("clear")
        local p4 = ns.Announcer.GetPreviewMessage("help", 4)
        chatLines[1]:SetText("|cff" .. hex .. prefix .. p1 .. "|r")
        chatLines[2]:SetText("|cff" .. hex .. prefix .. p2 .. "|r")
        chatLines[3]:SetText("|cff" .. hex .. prefix .. p3 .. "|r")
        chatLines[4]:SetText("|cff" .. hex .. prefix .. p4 .. "|r  |cff64748b" .. L.OPT_CHAT_TAG_COMBAT .. "|r")
    end

    -- Collapsible Advanced Options (Message Templates + Keybindings, collapsed by default)
    local advWrap = CreateFrame("Frame", nil, lowerWrap)
    advWrap:SetPoint("TOPLEFT", chatBox, "BOTTOMLEFT", -18, -14)
    advWrap:SetPoint("TOPRIGHT", chatBox, "BOTTOMRIGHT", 24, -14)
    advWrap:SetHeight(48)

    local advHeaderBtn = Theme.CreateButton(advWrap, "secondary", fonts.body, function()
        CloseActivePopup()
        advancedOpen = not advancedOpen
        if layoutDynamic then
            layoutDynamic(content:GetWidth())
        end
    end)
    advHeaderBtn:SetSize(220, 24)
    advHeaderBtn:SetPoint("TOPLEFT", advWrap, "TOPLEFT", 18, 0)
    advHeaderBtn:SetLabel(L.OPT_ADV_SHOW)

    local advSubHint = advWrap:CreateFontString(nil, "OVERLAY")
    advSubHint:SetFontObject(fonts.small)
    advSubHint:SetPoint("LEFT", advHeaderBtn, "RIGHT", 10, 0)
    advSubHint:SetPoint("RIGHT", advWrap, "RIGHT", -24, 0)
    advSubHint:SetJustifyH("LEFT")
    advSubHint:SetText(L.OPT_SECTION_TEMPLATES_HINT)
    advSubHint:SetTextColor(Theme.UnpackRGBA(Theme.C.textHint))

    local advBody = CreateFrame("Frame", nil, advWrap)
    advBody:SetPoint("TOPLEFT", advWrap, "TOPLEFT", 0, -32)
    advBody:SetPoint("TOPRIGHT", advWrap, "TOPRIGHT", 0, -32)
    advBody:SetHeight(500)
    advBody:Hide()

    local ay = CreateSectionHeader(advBody, L.OPT_SECTION_TEMPLATES, 0)

    local tplHint = advBody:CreateFontString(nil, "OVERLAY")
    tplHint:SetFontObject(fonts.small)
    tplHint:SetPoint("TOPLEFT", advBody, "TOPLEFT", 18, ay)
    tplHint:SetPoint("TOPRIGHT", advBody, "TOPRIGHT", -24, ay)
    tplHint:SetJustifyH("LEFT")
    tplHint:SetText(L.OPT_TPL_HINT)
    tplHint:SetTextColor(Theme.UnpackRGBA(Theme.C.textHint))
    ay = ay - 22

    ay = CreateEditBox(advBody, L.OPT_TPL_INC,
        function() return ns.db.templateInc end,
        function(v) ns.db.templateInc = v ~= "" and v or ns.Announcer.DEFAULT_TEMPLATES.inc end, 18, ay, 420)
    ay = CreateEditBox(advBody, L.OPT_TPL_BIG,
        function() return ns.db.templateBig end,
        function(v) ns.db.templateBig = v ~= "" and v or ns.Announcer.DEFAULT_TEMPLATES.big end, 18, ay, 420)
    ay = CreateEditBox(advBody, L.OPT_TPL_CLEAR,
        function() return ns.db.templateClear end,
        function(v) ns.db.templateClear = v ~= "" and v or ns.Announcer.DEFAULT_TEMPLATES.clear end, 18, ay, 420)
    ay = CreateEditBox(advBody, L.OPT_TPL_HELP,
        function() return ns.db.templateHelp end,
        function(v) ns.db.templateHelp = v ~= "" and v or ns.Announcer.DEFAULT_TEMPLATES.help end, 18, ay, 420)
    ay = CreateEditBox(advBody, L.OPT_TPL_HELP_BIG,
        function() return ns.db.templateHelpBig end,
        function(v) ns.db.templateHelpBig = v ~= "" and v or ns.Announcer.DEFAULT_TEMPLATES.helpBig end, 18, ay, 420)

    local presetFullBtn = Theme.CreateButton(advBody, "secondary", fonts.body, function()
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
    presetFullBtn:SetPoint("TOPLEFT", advBody, "TOPLEFT", 18, ay)
    presetFullBtn:SetLabel(L.OPT_PRESET_FULL)

    local presetShortBtn = Theme.CreateButton(advBody, "secondary", fonts.body, function()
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

    local resetTplBtn = Theme.CreateButton(advBody, "secondary", fonts.body, function()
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

    local advTemplatesBottomY = ay - 38

    -- Base aliases per Battleground inside Advanced Options (single BG selector + 2-column grid)
    local aliasesWrap = CreateFrame("Frame", nil, advBody)
    aliasesWrap:SetPoint("TOPLEFT", advBody, "TOPLEFT", 0, advTemplatesBottomY)
    aliasesWrap:SetPoint("TOPRIGHT", advBody, "TOPRIGHT", 0, advTemplatesBottomY)
    aliasesWrap:SetHeight(220)

    local aliasBGId = (ns.db and ns.db.previewBG) or ns.Battlegrounds.ORDER[1]
    local aliasRows = {}
    local maxAliasZones = 0
    for _, bgId in ipairs(ns.Battlegrounds.ORDER) do
        local bgData = ns.Battlegrounds.GetById(bgId)
        if bgData and bgData.zones and #bgData.zones > maxAliasZones then
            maxAliasZones = #bgData.zones
        end
    end

    local function ClearAliasFocus()
        for _, item in ipairs(aliasRows) do
            if item.box and item.box:HasFocus() then
                item.box:ClearFocus()
            end
        end
    end

    local function SetAliasBG(val)
        ClearAliasFocus()
        aliasBGId = val
        if ns.Locator and not ns.Locator.IsInBattleground() and ns.db then
            ns.db.previewBG = val
            ns.Locator.ClearManualOverride()
            if ns.ActionBar and ns.ActionBar.Refresh then
                ns.ActionBar.Refresh()
            end
        end
        if layoutDynamic then
            layoutDynamic(content:GetWidth())
        end
    end

    local aly = CreateSectionHeader(aliasesWrap, L.OPT_SECTION_ALIASES, 0)
    local aliasHint = aliasesWrap:CreateFontString(nil, "OVERLAY")
    aliasHint:SetFontObject(fonts.small)
    aliasHint:SetPoint("TOPLEFT", aliasesWrap, "TOPLEFT", 18, aly)
    aliasHint:SetPoint("TOPRIGHT", aliasesWrap, "TOPRIGHT", -24, aly)
    aliasHint:SetJustifyH("LEFT")
    aliasHint:SetText(L.OPT_ALIASES_HINT)
    aliasHint:SetTextColor(Theme.UnpackRGBA(Theme.C.textHint))
    aly = aly - 28

    aly = CreateSelectorRow(aliasesWrap, L.OPT_ALIASES_BG,
        function() return ns.Battlegrounds.ORDER end,
        function() return aliasBGId end,
        SetAliasBG,
        function(id)
            local bg = ns.Battlegrounds.GetById(id)
            return bg and (bg.name .. " (" .. bg.short .. ")") or id
        end,
        aly)

    local aliasCountLbl = aliasesWrap:CreateFontString(nil, "OVERLAY")
    aliasCountLbl:SetFontObject(fonts.small)
    aliasCountLbl:SetPoint("TOPLEFT", aliasesWrap, "TOPLEFT", 18, aly - 5)
    aliasCountLbl:SetWidth(130)
    aliasCountLbl:SetJustifyH("LEFT")
    aliasCountLbl:SetTextColor(Theme.UnpackRGBA(Theme.C.textHint))

    local resetAliasesBtn = Theme.CreateButton(aliasesWrap, "secondary", fonts.small, function()
        CloseActivePopup()
        ClearAliasFocus()
        ns.Battlegrounds.ResetBattlegroundAliases(aliasBGId)
        local bg = ns.Battlegrounds.GetById(aliasBGId)
        ns.Print(string.format(L.MSG_ALIASES_RESET_BG, bg and bg.name or aliasBGId))
        OptionsPanel.Refresh()
        if ns.ActionBar and ns.ActionBar.Refresh then
            ns.ActionBar.Refresh()
        end
    end)
    resetAliasesBtn:SetSize(130, 22)
    resetAliasesBtn:SetPoint("LEFT", aliasCountLbl, "RIGHT", 12, 0)
    resetAliasesBtn:SetLabel(L.OPT_ALIASES_RESET_BG)

    local aliasesGridTop = aly - 30

    local function UpdateAliasBoxVisual(box)
        local hasText = (box:GetText() or "") ~= ""
        if box.placeholder then
            box.placeholder:SetShown(not box:HasFocus() and not hasText)
        end
        if hasText then
            box:SetBackdropBorderColor(Theme.UnpackRGBA(Theme.C.sageBorder))
        else
            box:SetBackdropBorderColor(Theme.UnpackRGBA(Theme.C.borderWindow))
        end
    end

    local function CommitAliasBox(box)
        if not box._bgId or not box._zoneId then
            return
        end
        local prev = ns.Battlegrounds.GetCustomZoneAlias(box._bgId, box._zoneId) or ""
        local cleaned = ns.Battlegrounds.SetCustomZoneAlias(box._bgId, box._zoneId, box:GetText() or "")
        if cleaned ~= prev then
            OptionsPanel.Refresh()
            if ns.ActionBar and ns.ActionBar.Refresh then
                ns.ActionBar.Refresh()
            end
        else
            box:SetText(cleaned)
            UpdateAliasBoxVisual(box)
        end
    end

    for i = 1, maxAliasZones do
        local rowLbl = aliasesWrap:CreateFontString(nil, "OVERLAY")
        rowLbl:SetFontObject(fonts.body)
        rowLbl:SetJustifyH("LEFT")
        if rowLbl.SetWordWrap then
            rowLbl:SetWordWrap(false)
        end
        rowLbl:SetTextColor(Theme.UnpackRGBA(Theme.C.textPrimary))

        local box = CreateFrame("EditBox", nil, aliasesWrap, "BackdropTemplate")
        box:SetSize(104, 22)
        box:SetAutoFocus(false)
        box:SetMaxLetters(ns.Battlegrounds.MAX_ALIAS_LENGTH or 16)
        box:SetFontObject(fonts.body)
        box:SetTextColor(Theme.UnpackRGBA(Theme.C.textPrimary))
        box:SetTextInsets(6, 6, 0, 0)
        Theme.ApplyBackdrop(box, Theme.C.bgCard, Theme.C.borderWindow, 1)

        local ph = box:CreateFontString(nil, "OVERLAY")
        ph:SetFontObject(fonts.body)
        ph:SetPoint("LEFT", box, "LEFT", 6, 0)
        ph:SetPoint("RIGHT", box, "RIGHT", -6, 0)
        ph:SetJustifyH("LEFT")
        if ph.SetWordWrap then
            ph:SetWordWrap(false)
        end
        ph:SetTextColor(Theme.UnpackRGBA(Theme.C.textMuted))
        box.placeholder = ph

        box:SetScript("OnEnterPressed", function(self)
            CommitAliasBox(self)
            self:ClearFocus()
        end)
        box:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            OptionsPanel.Refresh()
        end)
        box:SetScript("OnEditFocusGained", function(self)
            UpdateAliasBoxVisual(self)
        end)
        box:SetScript("OnEditFocusLost", function(self)
            CommitAliasBox(self)
            UpdateAliasBoxVisual(self)
        end)
        box:SetScript("OnTextChanged", function(self)
            UpdateAliasBoxVisual(self)
        end)
        box:SetScript("OnEnter", function(self)
            if self._defaultShort and GameTooltip then
                GameTooltip:SetOwner(self, "ANCHOR_TOP")
                GameTooltip:SetText(string.format(L.OPT_ALIASES_DEFAULT_TT, self._defaultShort, self._defaultName or self._defaultShort), 1, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end)
        box:SetScript("OnLeave", function()
            if GameTooltip then
                GameTooltip:Hide()
            end
        end)

        aliasRows[i] = { label = rowLbl, box = box }
    end

    refreshers[#refreshers + 1] = function()
        local bg = ns.Battlegrounds.GetById(aliasBGId) or ns.Battlegrounds.GetById(ns.Battlegrounds.ORDER[1])
        if bg then
            aliasBGId = bg.id
        end
        local zones = (bg and bg.zones) or {}
        local customCount = ns.Battlegrounds.CountCustomZoneAliases(aliasBGId)
        aliasCountLbl:SetText(string.format(L.OPT_ALIASES_COUNT, customCount))
        aliasCountLbl:SetTextColor(Theme.UnpackRGBA(customCount > 0 and Theme.C.goldText or Theme.C.textHint))
        resetAliasesBtn:SetEnabled(customCount > 0)
        resetAliasesBtn:SetAlpha(customCount > 0 and 1.0 or 0.5)

        for i, item in ipairs(aliasRows) do
            local zone = zones[i]
            if zone then
                local lblText
                if zone.short and zone.name and zone.short ~= zone.name then
                    lblText = zone.short .. " |cff94a3b8(" .. zone.name .. ")|r"
                else
                    lblText = zone.short or zone.name or zone.id
                end
                item.label:SetText(lblText)
                item.label:Show()
                item.box._bgId = aliasBGId
                item.box._zoneId = zone.id
                item.box._defaultShort = zone.short or zone.name or zone.id
                item.box._defaultName = zone.name or zone.short or zone.id
                item.box.placeholder:SetText(zone.short or zone.name or zone.id)
                if not item.box:HasFocus() then
                    item.box:SetText(ns.Battlegrounds.GetCustomZoneAlias(aliasBGId, zone.id) or "")
                    item.box:SetCursorPosition(0)
                end
                UpdateAliasBoxVisual(item.box)
                item.box:Show()
            else
                item.box._bgId = nil
                item.box._zoneId = nil
                item.label:Hide()
                item.box:Hide()
            end
        end
    end

    -- Keybindings inside Advanced Options (responsive 2-column grid)
    local keysWrap = CreateFrame("Frame", nil, advBody)
    keysWrap:SetPoint("TOPLEFT", aliasesWrap, "BOTTOMLEFT", 0, -10)
    keysWrap:SetPoint("TOPRIGHT", aliasesWrap, "BOTTOMRIGHT", 0, -10)
    keysWrap:SetHeight(180)

    local ky = CreateSectionHeader(keysWrap, L.OPT_SECTION_KEYS, 0)
    local keyHint = keysWrap:CreateFontString(nil, "OVERLAY")
    keyHint:SetFontObject(fonts.small)
    keyHint:SetPoint("TOPLEFT", keysWrap, "TOPLEFT", 18, ky)
    keyHint:SetPoint("TOPRIGHT", keysWrap, "TOPRIGHT", -24, ky)
    keyHint:SetJustifyH("LEFT")
    keyHint:SetText(L.OPT_KEY_HINT)
    keyHint:SetTextColor(Theme.UnpackRGBA(Theme.C.textHint))
    local keysGridTop = ky - 18

    local keyRowItems = {}
    for _, spec in ipairs(BINDING_ROWS) do
        local rowLbl = keysWrap:CreateFontString(nil, "OVERLAY")
        rowLbl:SetFontObject(fonts.body)
        rowLbl:SetJustifyH("LEFT")
        rowLbl:SetText(L[spec.labelKey] or spec.id)
        rowLbl:SetTextColor(Theme.UnpackRGBA(Theme.C.textPrimary))

        local bindBtn = Theme.CreateButton(keysWrap, "keyBind", fonts.body, function(self, button)
            if button == "RightButton" then
                StopKeyCapture()
                ApplyBinding(self._bindingId, nil)
            elseif button == "LeftButton" then
                StartKeyCapture(self)
            end
        end)
        bindBtn._defaultOnMouseDown = bindBtn:GetScript("OnMouseDown")
        bindBtn._bindingId = spec.id
        bindBtn:SetSize(120, 22)
        bindBtn:SetLabel(FormatBindingKey(spec.id))

        refreshers[#refreshers + 1] = function()
            if activeKeyRow ~= bindBtn then
                bindBtn:SetLabel(FormatBindingKey(spec.id))
            end
        end

        keyRowItems[#keyRowItems + 1] = { label = rowLbl, btn = bindBtn }
    end

    local openKeysBtn = Theme.CreateButton(keysWrap, "secondary", fonts.body, function()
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
    openKeysBtn:SetLabel(L.OPT_OPEN_BLIZZ_KEYS)

    -- Alert Ping Sound section inside Advanced Options (decoupled via ns.SoundPing)
    local function GetSoundModeLabel(key)
        local norm = (key == "soundkit" or key == "filedata") and "custom" or key
        local map = {
            tauren = L.SOUND_MODE_TAUREN,
            bell = L.SOUND_MODE_BELL,
            custom = L.SOUND_MODE_CUSTOM,
            off = L.SOUND_MODE_OFF,
        }
        return map[norm] or norm
    end

    local soundWrap = CreateFrame("Frame", nil, advBody)
    soundWrap:SetPoint("TOPLEFT", keysWrap, "BOTTOMLEFT", 0, -10)
    soundWrap:SetPoint("TOPRIGHT", keysWrap, "BOTTOMRIGHT", 0, -10)
    soundWrap:SetHeight(140)

    local sy = CreateSectionHeader(soundWrap, L.OPT_SECTION_SOUND, 0)
    local soundHint = soundWrap:CreateFontString(nil, "OVERLAY")
    soundHint:SetFontObject(fonts.small)
    soundHint:SetPoint("TOPLEFT", soundWrap, "TOPLEFT", 18, sy)
    soundHint:SetPoint("TOPRIGHT", soundWrap, "TOPRIGHT", -24, sy)
    soundHint:SetJustifyH("LEFT")
    soundHint:SetText(L.OPT_SOUND_HINT)
    soundHint:SetTextColor(Theme.UnpackRGBA(Theme.C.textHint))
    sy = sy - 28

    sy = CreateSelectorRow(soundWrap, L.OPT_SOUND_MODE,
        function() return ns.SoundPing and ns.SoundPing.MODES or { "tauren", "bell", "custom", "off" } end,
        function()
            local m = (ns.db and ns.db.pingMode) or "tauren"
            if m == "soundkit" or m == "filedata" then
                return "custom"
            end
            return m
        end,
        function(val)
            ns.db.pingMode = val
        end,
        GetSoundModeLabel,
        sy,
        true)

    local soundIdLbl = soundWrap:CreateFontString(nil, "OVERLAY")
    soundIdLbl:SetFontObject(fonts.body)
    soundIdLbl:SetPoint("TOPLEFT", soundWrap, "TOPLEFT", 18, sy - 5)
    soundIdLbl:SetWidth(205)
    soundIdLbl:SetJustifyH("LEFT")
    soundIdLbl:SetText(L.OPT_SOUND_CUSTOM_ID)
    soundIdLbl:SetTextColor(Theme.UnpackRGBA(Theme.C.textSecondary))

    local soundIdBox = CreateFrame("EditBox", nil, soundWrap, "BackdropTemplate")
    soundIdBox:SetSize(130, 24)
    soundIdBox:SetPoint("TOPLEFT", soundWrap, "TOPLEFT", 228, sy)
    soundIdBox:SetAutoFocus(false)
    soundIdBox:SetMaxLetters(32)
    soundIdBox:SetFontObject(fonts.body)
    soundIdBox:SetTextColor(Theme.UnpackRGBA(Theme.C.textPrimary))
    soundIdBox:SetTextInsets(8, 8, 0, 0)
    Theme.ApplyBackdrop(soundIdBox, Theme.C.bgCard, Theme.C.borderWindow, 1)

    soundIdBox.placeholder = soundIdBox:CreateFontString(nil, "OVERLAY")
    soundIdBox.placeholder:SetFontObject(fonts.small)
    soundIdBox.placeholder:SetPoint("LEFT", soundIdBox, "LEFT", 8, 0)
    soundIdBox.placeholder:SetText(L.OPT_SOUND_CUSTOM_PLACEHOLDER)
    soundIdBox.placeholder:SetTextColor(Theme.UnpackRGBA(Theme.C.textMuted))

    local soundTestBtn = nil

    local function UpdateSoundIdVisual()
        local mode = (ns.db and ns.db.pingMode) or "tauren"
        local isCustom = ns.SoundPing and ns.SoundPing.IsCustomMode and ns.SoundPing.IsCustomMode(mode) or false
        local hasText = (soundIdBox:GetText() or "") ~= ""
        soundIdBox.placeholder:SetShown(not hasText and not soundIdBox:HasFocus())
        if isCustom then
            soundIdBox:EnableMouse(true)
            soundIdBox:SetAlpha(1.0)
            soundIdLbl:SetTextColor(Theme.UnpackRGBA(Theme.C.textSecondary))
        else
            soundIdBox:ClearFocus()
            soundIdBox:EnableMouse(false)
            soundIdBox:SetAlpha(0.45)
            soundIdLbl:SetTextColor(Theme.UnpackRGBA(Theme.C.textMuted))
        end
        if soundTestBtn then
            if mode == "off" then
                soundTestBtn:Disable()
            else
                soundTestBtn:Enable()
            end
        end
    end

    local function CommitSoundId(self)
        local raw = self:GetText() or ""
        local cleaned = raw:gsub("%D", "")
        if cleaned ~= raw then
            self:SetText(cleaned)
        end
        if ns.db then
            ns.db.pingCustomId = cleaned
        end
        UpdateSoundIdVisual()
    end

    soundIdBox:SetScript("OnTextChanged", function(self)
        local raw = self:GetText() or ""
        local cleaned = raw:gsub("%D", "")
        if cleaned ~= raw then
            local cursor = self:GetCursorPosition() or #cleaned
            self:SetText(cleaned)
            self:SetCursorPosition(math.min(cursor, #cleaned))
            return
        end
        self.placeholder:SetShown(cleaned == "" and not self:HasFocus())
    end)
    soundIdBox:SetScript("OnEditFocusGained", function()
        soundIdBox.placeholder:Hide()
    end)
    soundIdBox:SetScript("OnEditFocusLost", function(self)
        CommitSoundId(self)
    end)
    soundIdBox:SetScript("OnEnterPressed", function(self)
        CommitSoundId(self)
        self:ClearFocus()
    end)
    soundIdBox:SetScript("OnEscapePressed", function(self)
        self:SetText((ns.db and ns.db.pingCustomId) or "")
        self:ClearFocus()
        UpdateSoundIdVisual()
    end)
    soundIdBox:SetScript("OnEnter", function(self)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            local tr, tg, tb = Theme.UnpackRGBA(Theme.C.accentText or Theme.C.sageText)
            GameTooltip:SetText(L.OPT_SOUND_CUSTOM_TT_TITLE, tr, tg, tb)
            GameTooltip:AddLine(L.OPT_SOUND_CUSTOM_TT_BODY, 0.90, 0.93, 0.97, true)
            GameTooltip:Show()
        end
    end)
    soundIdBox:SetScript("OnLeave", function()
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)

    local SetSoundTestPlaying = nil

    soundTestBtn = Theme.CreateButton(soundWrap, "primary", fonts.body, function()
        CloseActivePopup()
        if ns.SoundPing and ns.SoundPing.IsPreviewPlaying and ns.SoundPing.IsPreviewPlaying() then
            ns.SoundPing.StopPreview()
            return
        end
        CommitSoundId(soundIdBox)
        if ns.SoundPing and ns.SoundPing.Preview then
            ns.SoundPing.Preview(ns.db.pingMode, ns.db.pingCustomId)
        end
    end)
    soundTestBtn:SetSize(138, 24)
    soundTestBtn:SetPoint("LEFT", soundIdBox, "RIGHT", 10, 0)
    soundTestBtn:SetLabel(L.OPT_SOUND_TEST)
    soundTestBtn.label:ClearAllPoints()
    soundTestBtn.label:SetPoint("CENTER", soundTestBtn, "CENTER", 9, 0)
    soundTestBtn.playIcon = soundTestBtn:CreateTexture(nil, "OVERLAY")
    soundTestBtn.playIcon:SetSize(12, 12)
    soundTestBtn.playIcon:SetPoint("RIGHT", soundTestBtn.label, "LEFT", -6, 0)
    soundTestBtn.playIcon:SetTexture("Interface\\Buttons\\UI-SpellbookIcon-NextPage-Up")
    soundTestBtn.playIcon:SetTexCoord(0.25, 0.78, 0.22, 0.78)
    if soundTestBtn.playIcon.SetDesaturated then
        soundTestBtn.playIcon:SetDesaturated(true)
    end

    -- Reactive equalizer bars shown in place of the play icon while audio is playing
    local eqFrame = CreateFrame("Frame", nil, soundTestBtn)
    eqFrame:SetSize(15, 12)
    eqFrame:SetPoint("RIGHT", soundTestBtn.label, "LEFT", -5, 0)
    eqFrame:Hide()
    local eqBars = {}
    local eqPhases = { 0.0, 1.7, 3.1, 0.9 }
    local eqSpeeds = { 11.5, 14.0, 9.8, 12.8 }
    for i = 1, 4 do
        local bar = eqFrame:CreateTexture(nil, "OVERLAY")
        bar:SetColorTexture(1, 1, 1, 1)
        bar:SetSize(2, 6)
        bar:SetPoint("BOTTOMLEFT", eqFrame, "BOTTOMLEFT", (i - 1) * 4, 0)
        eqBars[i] = bar
    end
    local eqElapsed = 0
    eqFrame:SetScript("OnUpdate", function(_, elapsed)
        eqElapsed = eqElapsed + (elapsed or 0)
        for i = 1, 4 do
            local wave = 0.5 + 0.5 * math.sin(eqElapsed * eqSpeeds[i] + eqPhases[i])
            local h = math.max(3, math.floor(3 + wave * 9 + 0.5))
            eqBars[i]:SetHeight(h)
        end
    end)

    SetSoundTestPlaying = function(isPlaying)
        if not soundTestBtn then
            return
        end
        if isPlaying then
            eqElapsed = 0
            soundTestBtn.playIcon:Hide()
            eqFrame:Show()
        else
            eqFrame:Hide()
            soundTestBtn.playIcon:Show()
        end
    end

    if ns.SoundPing and ns.SoundPing.SetPreviewCallback then
        ns.SoundPing.SetPreviewCallback(SetSoundTestPlaying)
    end

    refreshers[#refreshers + 1] = function()
        if not soundIdBox:HasFocus() then
            soundIdBox:SetText((ns.db and ns.db.pingCustomId) or "")
            soundIdBox:SetCursorPosition(0)
        end
        soundTestBtn:SetStyle("primary")
        local pr, pg, pb = Theme.UnpackRGBA(Theme.C.accentText or Theme.C.sageText)
        if soundTestBtn.playIcon then
            soundTestBtn.playIcon:SetVertexColor(pr, pg, pb, 1)
        end
        for i = 1, #eqBars do
            eqBars[i]:SetColorTexture(pr, pg, pb, 1)
        end
        if SetSoundTestPlaying then
            SetSoundTestPlaying(ns.SoundPing and ns.SoundPing.IsPreviewPlaying and ns.SoundPing.IsPreviewPlaying() or false)
        end
        UpdateSoundIdVisual()
    end

    local soundH = math.abs(sy) + 34
    soundWrap:SetHeight(soundH)

    layoutDynamic = function(contentWidth)
        local availW = math.max(460, (contentWidth or content:GetWidth() or 560) - 42)

        -- Reflow color swatches aligned to the same x=210 grid column as selectors above
        local sx = 304
        local sy = 0
        for _, btn in ipairs(orderedSwatches) do
            if sx + 20 > availW then
                sx = 210
                sy = sy - 25
            end
            btn:ClearAllPoints()
            btn:SetPoint("TOPLEFT", themeWrap, "TOPLEFT", sx, sy - 1)
            sx = sx + 24
        end
        local themeH = (sy == 0) and 24 or (math.abs(sy) + 24)
        themeWrap:SetHeight(themeH)

        -- Reflow sliders: 3 columns when wide, 2 columns fallback
        local slH
        if availW >= 540 then
            local gap = 20
            local colW = math.min(220, math.floor((availW - gap * 2) / 3))
            slScale:SetSliderWidth(colW)
            slAlpha:SetSliderWidth(colW)
            slCooldown:SetSliderWidth(colW)
            slScale:ClearAllPoints()
            slScale:SetPoint("TOPLEFT", slidersWrap, "TOPLEFT", 0, 0)
            slAlpha:ClearAllPoints()
            slAlpha:SetPoint("TOPLEFT", slidersWrap, "TOPLEFT", colW + gap, 0)
            slCooldown:ClearAllPoints()
            slCooldown:SetPoint("TOPLEFT", slidersWrap, "TOPLEFT", (colW + gap) * 2, 0)
            slH = 68
        else
            local gap = 24
            local colW = math.min(220, math.floor((availW - gap) / 2))
            slScale:SetSliderWidth(colW)
            slAlpha:SetSliderWidth(colW)
            slCooldown:SetSliderWidth(colW)
            slScale:ClearAllPoints()
            slScale:SetPoint("TOPLEFT", slidersWrap, "TOPLEFT", 0, 0)
            slAlpha:ClearAllPoints()
            slAlpha:SetPoint("TOPLEFT", slidersWrap, "TOPLEFT", colW + gap, 0)
            slCooldown:ClearAllPoints()
            slCooldown:SetPoint("TOPLEFT", slidersWrap, "TOPLEFT", 0, -52)
            slH = 120
        end
        slidersWrap:SetHeight(slH)

        -- Reflow base aliases: 2 columns when wide, 1 column fallback
        local curBG = ns.Battlegrounds.GetById(aliasBGId) or ns.Battlegrounds.GetById(ns.Battlegrounds.ORDER[1])
        local zoneCount = (curBG and curBG.zones) and #curBG.zones or 0
        local aliasesBottomY
        if availW >= 540 then
            local colGap = 20
            local colW = math.floor((availW - colGap) / 2)
            local boxW = 104
            local lblW = math.max(100, colW - boxW - 8)
            for idx = 1, zoneCount do
                local item = aliasRows[idx]
                local col = (idx - 1) % 2
                local row = math.floor((idx - 1) / 2)
                local rx = 18 + col * (colW + colGap)
                local ry = aliasesGridTop - row * 28
                item.label:ClearAllPoints()
                item.label:SetPoint("TOPLEFT", aliasesWrap, "TOPLEFT", rx, ry - 4)
                item.label:SetWidth(lblW)
                item.box:ClearAllPoints()
                item.box:SetPoint("TOPLEFT", aliasesWrap, "TOPLEFT", rx + lblW + 8, ry)
                item.box:SetWidth(boxW)
            end
            local rows = math.ceil(zoneCount / 2)
            aliasesBottomY = aliasesGridTop - rows * 28 - 8
        else
            for idx = 1, zoneCount do
                local item = aliasRows[idx]
                local ry = aliasesGridTop - (idx - 1) * 28
                item.label:ClearAllPoints()
                item.label:SetPoint("TOPLEFT", aliasesWrap, "TOPLEFT", 18, ry - 4)
                item.label:SetWidth(245)
                item.box:ClearAllPoints()
                item.box:SetPoint("TOPLEFT", aliasesWrap, "TOPLEFT", 270, ry)
                item.box:SetWidth(170)
            end
            aliasesBottomY = aliasesGridTop - zoneCount * 28 - 8
        end
        local aliasesH = math.abs(aliasesBottomY) + 4
        aliasesWrap:SetHeight(aliasesH)

        -- Reflow keybindings: 2 columns when wide, 1 column fallback
        local keysBottomY
        if availW >= 540 then
            local colGap = 20
            local colW = math.floor((availW - colGap) / 2)
            local btnW = 104
            local lblW = math.max(100, colW - btnW - 8)
            for idx, item in ipairs(keyRowItems) do
                local col = (idx - 1) % 2
                local row = math.floor((idx - 1) / 2)
                local rx = 18 + col * (colW + colGap)
                local ry = keysGridTop - row * 26
                item.label:ClearAllPoints()
                item.label:SetPoint("TOPLEFT", keysWrap, "TOPLEFT", rx, ry - 5)
                item.label:SetWidth(lblW)
                item.btn:ClearAllPoints()
                item.btn:SetPoint("TOPLEFT", keysWrap, "TOPLEFT", rx + lblW + 8, ry)
                item.btn:SetWidth(btnW)
            end
            local rows = math.ceil(#keyRowItems / 2)
            keysBottomY = keysGridTop - rows * 26 - 8
        else
            for idx, item in ipairs(keyRowItems) do
                local ry = keysGridTop - (idx - 1) * 26
                item.label:ClearAllPoints()
                item.label:SetPoint("TOPLEFT", keysWrap, "TOPLEFT", 18, ry - 5)
                item.label:SetWidth(235)
                item.btn:ClearAllPoints()
                item.btn:SetPoint("TOPLEFT", keysWrap, "TOPLEFT", 260, ry)
                item.btn:SetWidth(180)
            end
            keysBottomY = keysGridTop - #keyRowItems * 26 - 8
        end
        openKeysBtn:ClearAllPoints()
        openKeysBtn:SetPoint("TOPLEFT", keysWrap, "TOPLEFT", 18, keysBottomY)
        local keysH = math.abs(keysBottomY) + 30
        keysWrap:SetHeight(keysH)

        -- Collapsible Advanced Options (Message Templates + Base Aliases + Keybindings + Alert Sound)
        advHeaderBtn:SetLabel(advancedOpen and L.OPT_ADV_HIDE or L.OPT_ADV_SHOW)
        advBody:SetShown(advancedOpen)
        local advBodyHeight = math.abs(advTemplatesBottomY) + aliasesH + 10 + keysH + 10 + soundH
        advBody:SetHeight(advBodyHeight)
        local advH = advancedOpen and (32 + advBodyHeight) or 30
        advWrap:SetHeight(advH)

        local lowerH = 36 + 86 + 14 + advH + 30
        lowerWrap:SetHeight(lowerH)
        content:SetHeight(topOffsetBeforeTheme + themeH + 10 + 24 + 14 + slH + 10 + lowerH)
    end

    layoutDynamic(content:GetWidth())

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
