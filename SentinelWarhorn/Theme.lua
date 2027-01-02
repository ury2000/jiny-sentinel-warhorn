local ADDON, ns = ...

local Theme = {}
ns.Theme = Theme

Theme.WHITE8X8 = "Interface\\Buttons\\WHITE8X8"

local function Hex(h, a)
    local r = tonumber(h:sub(1, 2), 16) / 255
    local g = tonumber(h:sub(3, 4), 16) / 255
    local b = tonumber(h:sub(5, 6), 16) / 255
    return { r, g, b, a or 1 }
end

-- WoW Classic Forever (Bnet teal) default + the 9 Classic class colors
Theme.ACCENT_ORDER = {
    "AUTO", "hunter", "mage", "paladin", "rogue",
    "warrior", "druid", "priest", "shaman", "warlock",
}

Theme.FOREVER_HEX = "2CB8C9"

Theme.ACCENTS = {
    forever = { hex = "2CB8C9", labelKey = "THEME_AUTO" },
    hunter  = { hex = "AAD372", labelKey = "THEME_HUNTER" },
    mage    = { hex = "3FC7EB", labelKey = "THEME_MAGE" },
    paladin = { hex = "F48CBA", labelKey = "THEME_PALADIN" },
    rogue   = { hex = "FFF468", labelKey = "THEME_ROGUE" },
    warrior = { hex = "C69B6D", labelKey = "THEME_WARRIOR" },
    druid   = { hex = "FF7C0A", labelKey = "THEME_DRUID" },
    priest  = { hex = "FFFFFF", labelKey = "THEME_PRIEST" },
    shaman  = { hex = "0070DD", labelKey = "THEME_SHAMAN" },
    warlock = { hex = "8788EE", labelKey = "THEME_WARLOCK" },
}

local function MixColor(a, b, t)
    return {
        a[1] + (b[1] - a[1]) * t,
        a[2] + (b[2] - a[2]) * t,
        a[3] + (b[3] - a[3]) * t,
        1.0,
    }
end

local BASE_DARK = Hex("0b0f17", 1.0)
local BASE_WHITE = { 1, 1, 1, 1 }

Theme.ActiveAccentId = "forever"
Theme.ActiveAccentHex = Theme.FOREVER_HEX

function Theme.ResolveAccentHex(themeId)
    local id = themeId or (ns.db and ns.db.theme) or "AUTO"
    if id == "AUTO" or id == "forever" then
        return Theme.FOREVER_HEX, "forever"
    end
    local entry = Theme.ACCENTS[id]
    if entry then
        return entry.hex, id
    end
    return Theme.FOREVER_HEX, "forever"
end

function Theme.ApplyAccent(themeId)
    local hex, resolvedId = Theme.ResolveAccentHex(themeId)
    local base = Hex(hex, 1.0)
    Theme.ActiveAccentId = resolvedId
    Theme.ActiveAccentHex = hex

    local text = base
    local hoverText = MixColor(base, BASE_WHITE, 0.28)
    local bg = MixColor(base, BASE_DARK, 0.84)
    local hoverBg = MixColor(base, BASE_DARK, 0.76)
    local border = MixColor(base, BASE_DARK, 0.42)
    local hoverBorder = MixColor(base, BASE_DARK, 0.18)

    Theme.C.sageText = text
    Theme.C.sageBg = bg
    Theme.C.sageBorder = border
    Theme.C.accentText = text
    Theme.C.accentBg = bg
    Theme.C.accentBorder = border

    Theme.ButtonStyles.primary.bg = bg
    Theme.ButtonStyles.primary.border = border
    Theme.ButtonStyles.primary.text = text
    Theme.ButtonStyles.primary.hoverBg = hoverBg
    Theme.ButtonStyles.primary.hoverBorder = hoverBorder
    Theme.ButtonStyles.primary.hoverText = hoverText

    Theme.ButtonStyles.dropdownItemActive.bg = bg
    Theme.ButtonStyles.dropdownItemActive.border = border
    Theme.ButtonStyles.dropdownItemActive.text = text
    Theme.ButtonStyles.dropdownItemActive.hoverBg = hoverBg
    Theme.ButtonStyles.dropdownItemActive.hoverBorder = hoverBorder
    Theme.ButtonStyles.dropdownItemActive.hoverText = hoverText

    return hex, resolvedId
end

function Theme.Colorize(text)
    return "|cff" .. (Theme.ActiveAccentHex or "F59E0B") .. tostring(text or "") .. "|r"
end

-- JINY Suite dark palette with tactical PvP semantic accents
Theme.C = {
    bgWindow      = Hex("0b0f17", 0.94),
    bgHeader      = Hex("0e131e", 0.96),
    bgPopup       = Hex("0d121c", 0.98),
    bgCard        = Hex("131924", 0.92),
    borderWindow  = Hex("242f42", 1.00),
    borderSubtle  = Hex("1b2333", 1.00),
    borderActive  = Hex("5c4821", 1.00),
    textPrimary   = Hex("f1f5f9", 1.00),
    textSecondary = Hex("94a3b8", 1.00),
    textHint      = Hex("b8c4d4", 1.00),
    textMuted     = Hex("64748b", 1.00),
    sageText      = Hex("a3c988", 1.00),
    sageBg        = Hex("18241a", 1.00),
    sageBorder    = Hex("365236", 1.00),
    goldText      = Hex("f3c969", 1.00),
    goldBg        = Hex("251e10", 1.00),
    goldBorder    = Hex("5c4821", 1.00),
    emeraldText   = Hex("34d399", 1.00),
    emeraldBg     = Hex("0f251f", 1.00),
    emeraldBorder = Hex("1f5e4b", 1.00),
    warnText      = Hex("fbbf24", 1.00),
    warnBg        = Hex("261a0a", 1.00),
    warnBorder    = Hex("6b4514", 1.00),
    orangeText    = Hex("fb923c", 1.00),
    orangeBg      = Hex("2a160c", 1.00),
    orangeBorder  = Hex("7c3a16", 1.00),
    dangerText    = Hex("f87171", 1.00),
    dangerBg      = Hex("2a1418", 1.00),
    dangerBorder  = Hex("7c2d36", 1.00),
    crimsonText   = Hex("fda4af", 1.00),
    crimsonBg     = Hex("3a121d", 1.00),
    crimsonBorder = Hex("9f1239", 1.00),
    skyText       = Hex("38bdf8", 1.00),
    skyBg         = Hex("0d2230", 1.00),
    skyBorder     = Hex("1e4d6b", 1.00),
    omwBg         = Hex("141b26", 0.96),
    omwBorder     = Hex("283446", 1.00),
    omwTextIdle   = Hex("8c9eb5", 1.00),
    omwTextActive = Hex("facc15", 1.00),
    omwChevron    = Hex("5c6e82", 0.90),
    omwClose      = Hex("708299", 1.00),
    sep           = Hex("3b475e", 1.00),
}

Theme.ButtonStyles = {
    secondary = {
        bg = Hex("131926"), border = Hex("263146"), text = Hex("cbd5e1"),
        hoverBg = Hex("1b2436"), hoverBorder = Hex("3a4b69"), hoverText = Hex("f1f5f9"),
    },
    primary = {
        bg = Hex("18241a"), border = Hex("365236"), text = Hex("a3c988"),
        hoverBg = Hex("213424"), hoverBorder = Hex("4f784f"), hoverText = Hex("cdeab8"),
    },
    zoneAuto = {
        bg = Hex("101824"), border = Hex("2a3a52"), text = Hex("e2e8f0"),
        hoverBg = Hex("162233"), hoverBorder = Hex("3e5678"), hoverText = Hex("ffffff"),
    },
    zoneManual = {
        bg = Hex("261d0f"), border = Hex("8a6621"), text = Hex("fde68a"),
        hoverBg = Hex("332612"), hoverBorder = Hex("b3842b"), hoverText = Hex("fef3c7"),
    },
    zoneToggle = {
        bg = Hex("101622"), border = Hex("222c40"), text = Hex("94a3b8"),
        hoverBg = Hex("182233"), hoverBorder = Hex("3b4f6e"), hoverText = Hex("f1f5f9"),
    },
    zoneToggleManual = {
        bg = Hex("261d0f"), border = Hex("8a6621"), text = Hex("fde68a"),
        hoverBg = Hex("332612"), hoverBorder = Hex("b3842b"), hoverText = Hex("fef3c7"),
    },
    inc1 = {
        bg = Hex("10202b"), border = Hex("1e4d6b"), text = Hex("7dd3fc"),
        hoverBg = Hex("163042"), hoverBorder = Hex("2b6e99"), hoverText = Hex("bae6fd"),
    },
    inc2 = {
        bg = Hex("261c0a"), border = Hex("6b4f14"), text = Hex("fcd34d"),
        hoverBg = Hex("36270d"), hoverBorder = Hex("99701c"), hoverText = Hex("fde68a"),
    },
    inc3 = {
        bg = Hex("2b150c"), border = Hex("7c3a16"), text = Hex("fdba74"),
        hoverBg = Hex("3b1d10"), hoverBorder = Hex("aa4e1d"), hoverText = Hex("fed7aa"),
    },
    incBig = {
        bg = Hex("361119"), border = Hex("9f1239"), text = Hex("fda4af"),
        hoverBg = Hex("4a1622"), hoverBorder = Hex("be123c"), hoverText = Hex("ffe4e6"),
    },
    clear = {
        bg = Hex("0f251f"), border = Hex("1f5e4b"), text = Hex("6ee7b7"),
        hoverBg = Hex("14332a"), hoverBorder = Hex("2c856a"), hoverText = Hex("a7f3d0"),
    },
    clearCombat = {
        bg = Hex("423308"), border = Hex("423308"), text = Hex("fef08a"),
        hoverBg = Hex("57430a"), hoverBorder = Hex("57430a"), hoverText = Hex("ffffff"),
    },
    omwIdle = {
        bg = Hex("141b26"), border = Hex("283446"), text = Hex("8c9eb5"),
        hoverBg = Hex("1c2636"), hoverBorder = Hex("3a4d68"), hoverText = Hex("e2e8f0"),
    },
    omwActive = {
        bg = Hex("141b26"), border = Hex("283446"), text = Hex("facc15"),
        hoverBg = Hex("1f2938"), hoverBorder = Hex("4c5f7a"), hoverText = Hex("fef08a"),
    },
    keyBind = {
        bg = Hex("101622"), border = Hex("273349"), text = Hex("cbd5e1"),
        hoverBg = Hex("192233"), hoverBorder = Hex("3e5273"), hoverText = Hex("f8fafc"),
    },
    keyListen = {
        bg = Hex("251e10"), border = Hex("b3842b"), text = Hex("fde68a"),
        hoverBg = Hex("251e10"), hoverBorder = Hex("b3842b"), hoverText = Hex("fde68a"),
    },
    dropdownItem = {
        bg = Hex("0d121c", 0.95), border = Hex("000000", 0), text = Hex("cbd5e1"),
        hoverBg = Hex("1b2538", 1.00), hoverBorder = Hex("2f4161", 1.00), hoverText = Hex("ffffff"),
    },
    dropdownItemActive = {
        bg = Hex("18241a", 1.00), border = Hex("365236", 1.00), text = Hex("a3c988"),
        hoverBg = Hex("213424", 1.00), hoverBorder = Hex("4f784f", 1.00), hoverText = Hex("cdeab8"),
    },
}

local fontsInit = false
local fontObjects = {}

local function MakeFont(name, size, flags, useShadow)
    local f = CreateFont(name)
    local ok = f:SetFont(STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF", size, flags or "")
    if not ok then
        f:SetFontObject(GameFontNormalSmall)
    end
    if useShadow then
        f:SetShadowOffset(1, -1)
        f:SetShadowColor(0, 0, 0, 1.0)
    end
    return f
end

function Theme.Fonts()
    if not fontsInit then
        fontObjects.title = MakeFont("SentinelWarhornFontTitle", 15, "", true)
        fontObjects.heading = MakeFont("SentinelWarhornFontHeading", 13, "", true)
        fontObjects.body = MakeFont("SentinelWarhornFontBody", 12, "", true)
        fontObjects.small = MakeFont("SentinelWarhornFontSmall", 11, "", true)
        fontObjects.btn = MakeFont("SentinelWarhornFontBtn", 12, "OUTLINE")
        fontObjects.zone = MakeFont("SentinelWarhornFontZone", 11, "OUTLINE")
        fontsInit = true
    end
    return fontObjects
end

function Theme.HexToRGBA(hex, a)
    return Hex(hex, a)
end

function Theme.UnpackRGBA(color, dr, dg, db, da)
    if type(color) ~= "table" then
        return dr or 1, dg or 1, db or 1, da ~= nil and da or 1
    end
    local r = color[1] ~= nil and color[1] or (dr or 1)
    local g = color[2] ~= nil and color[2] or (dg or 1)
    local b = color[3] ~= nil and color[3] or (db or 1)
    local a = color[4] ~= nil and color[4] or (da ~= nil and da or 1)
    return r, g, b, a
end

function Theme.ApplyBackdrop(frame, bgColor, borderColor, edgeSize)
    if not frame or not frame.SetBackdrop then
        return
    end
    local edge = edgeSize or 1
    frame:SetBackdrop({
        bgFile = Theme.WHITE8X8,
        edgeFile = Theme.WHITE8X8,
        edgeSize = edge,
        insets = { left = edge, right = edge, top = edge, bottom = edge },
    })
    frame:SetBackdropColor(Theme.UnpackRGBA(bgColor, 0, 0, 0, 1))
    frame:SetBackdropBorderColor(Theme.UnpackRGBA(borderColor, 0, 0, 0, 0))
end

local function ApplyButtonVisual(btn, hovered)
    local style = btn._style or Theme.ButtonStyles.secondary
    local enabled = btn:IsEnabled()
    if enabled and hovered then
        btn:SetBackdropColor(Theme.UnpackRGBA(style.hoverBg, 0.1, 0.1, 0.1, 1))
        btn:SetBackdropBorderColor(Theme.UnpackRGBA(style.hoverBorder, 0, 0, 0, 0))
        btn.label:SetTextColor(Theme.UnpackRGBA(style.hoverText, 1, 1, 1, 1))
    else
        btn:SetBackdropColor(Theme.UnpackRGBA(style.bg, 0.1, 0.1, 0.1, 1))
        btn:SetBackdropBorderColor(Theme.UnpackRGBA(style.border, 0, 0, 0, 0))
        btn.label:SetTextColor(Theme.UnpackRGBA(style.text, 1, 1, 1, 1))
    end
    btn:SetAlpha(enabled and 1.0 or 0.45)
end

function Theme.CreateButton(parent, styleName, fontObject, onClick, frameName, template)
    local btn = CreateFrame("Button", frameName, parent, template or "BackdropTemplate")
    if template then
        btn:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
        if btn.SetAttribute then
            btn:SetAttribute("useOnKeyDown", false)
        end
    else
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    end
    btn.label = btn:CreateFontString(nil, "OVERLAY")
    btn.label:SetFontObject(fontObject or Theme.Fonts().body)
    btn.label:SetPoint("CENTER", 0, 0)
    btn.label:SetJustifyH("CENTER")
    btn._hovered = false
    btn._styleName = styleName or "secondary"
    btn._style = Theme.ButtonStyles[btn._styleName] or Theme.ButtonStyles.secondary

    Theme.ApplyBackdrop(btn, btn._style.bg, btn._style.border, 1)
    ApplyButtonVisual(btn, false)

    function btn:SetStyle(name)
        self._styleName = name
        self._style = Theme.ButtonStyles[name] or Theme.ButtonStyles.secondary
        ApplyButtonVisual(self, self._hovered)
    end

    function btn:SetLabel(text, padX)
        self.label:SetText(text or "")
        if padX then
            local w = math.ceil(self.label:GetStringWidth() or 0)
            self:SetWidth(w + padX * 2)
        end
    end

    btn:SetScript("OnEnter", function(self)
        self._hovered = true
        ApplyButtonVisual(self, true)
        if self.tooltip or type(self.tooltipFunc) == "function" then
            local text = type(self.tooltipFunc) == "function" and self.tooltipFunc(self) or self.tooltip
            if text and text ~= "" then
                GameTooltip:SetOwner(self, self.tooltipAnchor or "ANCHOR_TOP")
                GameTooltip:SetText(text, 1, 1, 1, 1, true)
                GameTooltip:Show()
            end
        end
    end)

    btn:SetScript("OnLeave", function(self)
        self._hovered = false
        ApplyButtonVisual(self, false)
        if self.tooltip or self.tooltipFunc then
            GameTooltip:Hide()
        end
    end)

    btn:SetScript("OnMouseDown", function(self)
        if self:IsEnabled() then
            self.label:SetPoint("CENTER", 1, -1)
        end
    end)

    btn:SetScript("OnMouseUp", function(self)
        self.label:SetPoint("CENTER", 0, 0)
    end)

    if type(onClick) == "function" then
        btn:SetScript("OnClick", function(self, button)
            if self:IsEnabled() then
                onClick(self, button)
            end
        end)
    end

    hooksecurefunc(btn, "Enable", function(self)
        ApplyButtonVisual(self, self._hovered)
    end)

    hooksecurefunc(btn, "Disable", function(self)
        self._hovered = false
        ApplyButtonVisual(self, false)
    end)

    return btn
end

function Theme.Line(parent, color, point1, rel1, relPoint1, x1, y1, point2, rel2, relPoint2, x2, y2, thickness)
    local tex = parent:CreateTexture(nil, "BORDER")
    tex:SetColorTexture(Theme.UnpackRGBA(color, 0.2, 0.2, 0.2, 1))
    if point1 then
        tex:SetPoint(point1, rel1 or parent, relPoint1 or point1, x1 or 0, y1 or 0)
    end
    if point2 then
        tex:SetPoint(point2, rel2 or parent, relPoint2 or point2, x2 or 0, y2 or 0)
    end
    if thickness then
        tex:SetSize(thickness, thickness)
    end
    return tex
end
