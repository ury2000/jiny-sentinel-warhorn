local ADDON, ns = ...

local OptionsPanel = {}
ns.OptionsPanel = OptionsPanel

local panel = nil
local category = nil
local activeKeyRow = nil
local refreshers = {}

local CHANNEL_ORDER = { "AUTO", "INSTANCE_CHAT", "RAID", "PARTY", "SAY", "YELL", "LOCAL" }

local BINDING_ROWS = {
    { id = "SENTINELWARHORN_INC_1", labelKey = "BIND_INC_1" },
    { id = "SENTINELWARHORN_INC_2", labelKey = "BIND_INC_2" },
    { id = "SENTINELWARHORN_INC_3", labelKey = "BIND_INC_3" },
    { id = "SENTINELWARHORN_INC_BIG", labelKey = "BIND_INC_BIG" },
    { id = "SENTINELWARHORN_CLEAR", labelKey = "BIND_CLEAR" },
    { id = "SENTINELWARHORN_TOGGLE", labelKey = "BIND_TOGGLE" },
}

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

local function IsModifierKey(key)
    return key == "LSHIFT" or key == "RSHIFT"
        or key == "LCTRL" or key == "RCTRL"
        or key == "LALT" or key == "RALT"
        or key == "SHIFT" or key == "CTRL" or key == "ALT"
end

local function StopKeyCapture()
    if not activeKeyRow then
        return
    end
    local row = activeKeyRow
    activeKeyRow = nil
    row:EnableKeyboard(false)
    if row.SetPropagateKeyboardInput then
        row:SetPropagateKeyboardInput(true)
    end
    row:SetScript("OnKeyDown", nil)
    row:SetStyle("keyBind")
    row:SetLabel(FormatBindingKey(row._bindingId))
end

local function ApplyBinding(bindingId, combo)
    local L = ns.L
    if InCombatLockdown and InCombatLockdown() then
        ns.Print(L.OPT_COMBAT_ERR)
        return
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
    StopKeyCapture()
    activeKeyRow = row
    row:SetStyle("keyListen")
    row:SetLabel(L.OPT_KEY_PRESS)
    row:EnableKeyboard(true)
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
        combo = combo .. key
        local targetId = self._bindingId
        StopKeyCapture()
        ApplyBinding(targetId, combo)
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

local function CreateSlider(parent, label, minVal, maxVal, step, fmt, getFunc, setFunc, x, y, width)
    local Theme = ns.Theme
    local title = parent:CreateFontString(nil, "OVERLAY")
    title:SetFontObject(Theme.Fonts().body)
    title:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    title:SetTextColor(Theme.UnpackRGBA(Theme.C.textPrimary))

    local slider = CreateFrame("Slider", nil, parent, "OptionsSliderTemplate")
    slider:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 16)
    slider:SetWidth(width or 180)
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

    return y - 46
end

local function CreateEditBox(parent, label, getFunc, setFunc, x, y, width)
    local Theme = ns.Theme
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(Theme.Fonts().body)
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetText(label)
    fs:SetTextColor(Theme.UnpackRGBA(Theme.C.textSecondary))

    local box = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    box:SetSize(width or 320, 24)
    box:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 16)
    box:SetAutoFocus(false)
    box:SetFontObject(Theme.Fonts().body)
    box:SetTextColor(Theme.UnpackRGBA(Theme.C.textPrimary))
    box:SetTextInsets(8, 8, 0, 0)
    Theme.ApplyBackdrop(box, Theme.C.bgCard, Theme.C.borderWindow, 1)

    local function Commit(self)
        setFunc(self:GetText() or "")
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

function OptionsPanel.Refresh()
    for _, fn in ipairs(refreshers) do
        fn()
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
    end)

    local scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -4)
    scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -24, 4)

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(560, 760)
    scroll:SetScrollChild(content)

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

    -- Section 1: General & Action Bar
    local y = CreateSectionHeader(content, L.OPT_SECTION_GENERAL, -56)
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

    -- Output channel cycle selector
    local chLbl = content:CreateFontString(nil, "OVERLAY")
    chLbl:SetFontObject(fonts.body)
    chLbl:SetPoint("TOPLEFT", content, "TOPLEFT", 18, y - 4)
    chLbl:SetWidth(214)
    chLbl:SetJustifyH("LEFT")
    chLbl:SetText(L.OPT_CHANNEL .. ":")
    chLbl:SetTextColor(Theme.UnpackRGBA(Theme.C.textSecondary))

    local chBtn = Theme.CreateButton(content, "secondary", fonts.body, function()
        local cur = ns.db.channel or "AUTO"
        local nextIdx = 1
        for i, v in ipairs(CHANNEL_ORDER) do
            if v == cur then
                nextIdx = (i % #CHANNEL_ORDER) + 1
                break
            end
        end
        ns.db.channel = CHANNEL_ORDER[nextIdx]
        OptionsPanel.Refresh()
    end)
    chBtn:SetSize(250, 24)
    chBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 240, y)
    refreshers[#refreshers + 1] = function()
        chBtn:SetLabel(GetChannelLabel(ns.db.channel or "AUTO"))
    end
    y = y - 32

    -- Preview BG cycle selector
    local bgLbl = content:CreateFontString(nil, "OVERLAY")
    bgLbl:SetFontObject(fonts.body)
    bgLbl:SetPoint("TOPLEFT", content, "TOPLEFT", 18, y - 4)
    bgLbl:SetWidth(214)
    bgLbl:SetJustifyH("LEFT")
    bgLbl:SetText(L.OPT_PREVIEW_BG .. ":")
    bgLbl:SetTextColor(Theme.UnpackRGBA(Theme.C.textSecondary))

    local bgBtn = Theme.CreateButton(content, "secondary", fonts.body, function()
        local order = ns.Battlegrounds.ORDER
        local cur = ns.db.previewBG or "AB"
        local nextIdx = 1
        for i, id in ipairs(order) do
            if id == cur then
                nextIdx = (i % #order) + 1
                break
            end
        end
        ns.db.previewBG = order[nextIdx]
        ns.Locator.ClearManualOverride()
        OptionsPanel.Refresh()
        ns.ActionBar.Refresh()
    end)
    bgBtn:SetSize(250, 24)
    bgBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 240, y)
    refreshers[#refreshers + 1] = function()
        local bg = ns.Battlegrounds.GetById(ns.db.previewBG or "AB")
        bgBtn:SetLabel(bg and (bg.name .. " (" .. bg.short .. ")") or "Arathi Basin (AB)")
    end
    y = y - 36

    -- Sliders row
    CreateSlider(content, L.OPT_SCALE, 0.75, 1.50, 0.05, "%.2f",
        function() return ns.db.scale end,
        function(v) ns.db.scale = v end, 18, y, 155)
    CreateSlider(content, L.OPT_ALPHA, 0.35, 1.00, 0.05, "%.2f",
        function() return ns.db.alpha end,
        function(v) ns.db.alpha = v end, 198, y, 155)
    y = CreateSlider(content, L.OPT_COOLDOWN, 0.0, 5.0, 0.5, "%.1fs",
        function() return ns.db.cooldown end,
        function(v) ns.db.cooldown = v end, 378, y, 155)

    -- Reset position & test buttons
    local resetPosBtn = Theme.CreateButton(content, "secondary", fonts.body, function()
        ns.db.pos = nil
        ns.ActionBar.ApplyPosition()
        ns.Print(L.MSG_POS_RESET)
    end)
    resetPosBtn:SetSize(160, 24)
    resetPosBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 18, y)
    resetPosBtn:SetLabel(L.OPT_RESET_POS)

    local testBtn = Theme.CreateButton(content, "primary", fonts.body, function()
        ns.Announcer.Send("inc", 3)
    end)
    testBtn:SetSize(150, 24)
    testBtn:SetPoint("LEFT", resetPosBtn, "RIGHT", 10, 0)
    testBtn:SetLabel(L.OPT_TEST_MSG)

    y = y - 40

    -- Section 2: Message Templates
    y = CreateSectionHeader(content, L.OPT_SECTION_TEMPLATES, y)
    y = CreateEditBox(content, L.OPT_TPL_INC,
        function() return ns.db.templateInc end,
        function(v) ns.db.templateInc = v ~= "" and v or ns.Announcer.DEFAULT_TEMPLATES.inc end, 18, y, 360)
    y = CreateEditBox(content, L.OPT_TPL_BIG,
        function() return ns.db.templateBig end,
        function(v) ns.db.templateBig = v ~= "" and v or ns.Announcer.DEFAULT_TEMPLATES.big end, 18, y, 360)
    y = CreateEditBox(content, L.OPT_TPL_CLEAR,
        function() return ns.db.templateClear end,
        function(v) ns.db.templateClear = v ~= "" and v or ns.Announcer.DEFAULT_TEMPLATES.clear end, 18, y, 360)
    y = CreateEditBox(content, L.OPT_TPL_HELP,
        function() return ns.db.templateHelp end,
        function(v) ns.db.templateHelp = v ~= "" and v or ns.Announcer.DEFAULT_TEMPLATES.help end, 18, y, 360)
    y = CreateEditBox(content, L.OPT_TPL_HELP_BIG,
        function() return ns.db.templateHelpBig end,
        function(v) ns.db.templateHelpBig = v ~= "" and v or ns.Announcer.DEFAULT_TEMPLATES.helpBig end, 18, y, 360)

    local presetFullBtn = Theme.CreateButton(content, "secondary", fonts.body, function()
        ns.db.templateInc = ns.Announcer.DEFAULT_TEMPLATES.inc
        ns.db.templateBig = ns.Announcer.DEFAULT_TEMPLATES.big
        ns.db.templateClear = ns.Announcer.DEFAULT_TEMPLATES.clear
        ns.db.templateHelp = ns.Announcer.DEFAULT_TEMPLATES.help
        ns.db.templateHelpBig = ns.Announcer.DEFAULT_TEMPLATES.helpBig
        OptionsPanel.Refresh()
    end)
    presetFullBtn:SetSize(110, 24)
    presetFullBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 18, y)
    presetFullBtn:SetLabel(L.OPT_PRESET_FULL)

    local presetShortBtn = Theme.CreateButton(content, "secondary", fonts.body, function()
        ns.db.templateInc = ns.Announcer.SHORT_TEMPLATES.inc
        ns.db.templateBig = ns.Announcer.SHORT_TEMPLATES.big
        ns.db.templateClear = ns.Announcer.SHORT_TEMPLATES.clear
        ns.db.templateHelp = ns.Announcer.SHORT_TEMPLATES.help
        ns.db.templateHelpBig = ns.Announcer.SHORT_TEMPLATES.helpBig
        OptionsPanel.Refresh()
    end)
    presetShortBtn:SetSize(110, 24)
    presetShortBtn:SetPoint("LEFT", presetFullBtn, "RIGHT", 8, 0)
    presetShortBtn:SetLabel(L.OPT_PRESET_SHORT)

    local resetTplBtn = Theme.CreateButton(content, "secondary", fonts.body, function()
        ns.db.templateInc = ns.Announcer.DEFAULT_TEMPLATES.inc
        ns.db.templateBig = ns.Announcer.DEFAULT_TEMPLATES.big
        ns.db.templateClear = ns.Announcer.DEFAULT_TEMPLATES.clear
        ns.db.templateHelp = ns.Announcer.DEFAULT_TEMPLATES.help
        ns.db.templateHelpBig = ns.Announcer.DEFAULT_TEMPLATES.helpBig
        OptionsPanel.Refresh()
        ns.Print(L.MSG_TPL_RESET)
    end)
    resetTplBtn:SetSize(150, 24)
    resetTplBtn:SetPoint("LEFT", presetShortBtn, "RIGHT", 8, 0)
    resetTplBtn:SetLabel(L.OPT_RESET_TPL)

    y = y - 34

    local previewText = content:CreateFontString(nil, "OVERLAY")
    previewText:SetFontObject(fonts.body)
    previewText:SetPoint("TOPLEFT", content, "TOPLEFT", 18, y)
    previewText:SetTextColor(Theme.UnpackRGBA(Theme.C.goldText))
    refreshers[#refreshers + 1] = function()
        local p1 = ns.Announcer.GetPreviewMessage("inc", 3)
        local p2 = ns.Announcer.GetPreviewMessage("big")
        local p3 = ns.Announcer.GetPreviewMessage("clear")
        local p4 = ns.Announcer.GetPreviewMessage("help", 4)
        previewText:SetText(L.OPT_PREVIEW_LBL .. "  " .. p1 .. " | " .. p2 .. " | " .. p3 .. "\n" .. p4)
    end

    y = y - 40

    -- Section 3: Keybindings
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
            else
                StartKeyCapture(self)
            end
        end)
        bindBtn._bindingId = spec.id
        bindBtn:SetSize(160, 22)
        bindBtn:SetPoint("TOPLEFT", content, "TOPLEFT", 260, y)
        bindBtn:SetLabel(FormatBindingKey(spec.id))

        refreshers[#refreshers + 1] = function()
            if activeKeyRow ~= bindBtn then
                bindBtn:SetLabel(FormatBindingKey(spec.id))
            end
        end

        y = y - 26
    end

    y = y - 8
    local openKeysBtn = Theme.CreateButton(content, "secondary", fonts.body, function()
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
