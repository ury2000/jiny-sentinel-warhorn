local ADDON, ns = ...

local OmwSlot = {}
ns.OmwSlot = OmwSlot

local SLOT_H = 24
local DEFAULT_MOUNT_ICON = "Interface\\Icons\\Ability_Mount_RidingHorse"
local ICON_SIZE = 13

local function GetBarVisuals(isForever)
    local Theme = ns.Theme
    if isForever then
        return { 0.055, 0.051, 0.047, 0.82 }, { 0.43, 0.41, 0.36, 1.0 }, 26, 4
    end
    return Theme.C.bgWindow, Theme.C.borderWindow, 24, 6
end

local RACE_MOUNT_ICONS = {
    Human    = "Interface\\Icons\\Ability_Mount_RidingHorse",
    Dwarf    = "Interface\\Icons\\Ability_Mount_MountainRam",
    NightElf = "Interface\\Icons\\Ability_Mount_JungleTiger",
    Gnome    = "Interface\\Icons\\Ability_Mount_MechaStrider",
    Orc      = "Interface\\Icons\\Ability_Mount_BlackDireWolf",
    Scourge  = "Interface\\Icons\\Ability_Mount_UndeadHorse",
    Undead   = "Interface\\Icons\\Ability_Mount_UndeadHorse",
    Tauren   = "Interface\\Icons\\Ability_Mount_Kodo_01",
    Troll    = "Interface\\Icons\\Ability_Mount_Raptor",
}

local function GetMountIcon()
    if UnitRace then
        local _, raceFile = UnitRace("player")
        if raceFile and RACE_MOUNT_ICONS[raceFile] then
            return RACE_MOUNT_ICONS[raceFile]
        end
    end
    if UnitFactionGroup then
        local faction = UnitFactionGroup("player")
        if faction == "Horde" then
            return "Interface\\Icons\\Ability_Mount_BlackDireWolf"
        end
    end
    return DEFAULT_MOUNT_ICON
end

local function ApplyMonochromeIcon(tex, color, alpha)
    if not tex then
        return
    end
    tex:SetTexture(GetMountIcon())
    -- Tight crop removes Blizzard's square icon bezel
    tex:SetTexCoord(0.14, 0.86, 0.14, 0.86)
    if tex.SetDesaturated then
        tex:SetDesaturated(true)
    end
    local r, g, b = ns.Theme.UnpackRGBA(color, 0.55, 0.62, 0.71, 1)
    tex:SetVertexColor(r, g, b, alpha or 0.9)
end

local container = nil
local idleBtn = nil
local activeWrap = nil
local activePill = nil
local activeBtn = nil
local closeBtn = nil
local leftFloat = nil
local leftChevron = nil
local leftIcon = nil
local leftZoneText = nil
local ttlFill = nil
local ttlAnimGroup = nil
local ttlScaleAnim = nil

local pendingUpdate = false
local callbackRegistered = false

local function GetSlashPrefix()
    local db = ns.db or {}
    if db.channel == "LOCAL" then
        return nil
    end
    local channel = ns.Announcer and ns.Announcer.ResolveChatChannel and ns.Announcer.ResolveChatChannel() or nil
    if not channel then
        return nil
    end
    return ns.Announcer.GetSlashPrefix(channel)
end

local function SetSecureMacro(btn, msg)
    local prefix = GetSlashPrefix()
    local macroText = (prefix and msg and msg ~= "") and (prefix .. msg) or nil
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

local function StopTtlAnimation()
    if ttlAnimGroup and ttlAnimGroup:IsPlaying() then
        ttlAnimGroup:Stop()
    end
end

local function StartTtlAnimation(duration)
    if not ttlFill or not ttlAnimGroup or not ttlScaleAnim then
        return
    end
    StopTtlAnimation()
    local d = tonumber(duration) or 20
    if d <= 0 then
        return
    end
    ttlFill:Show()
    ttlScaleAnim:SetDuration(d)
    ttlAnimGroup:Play()
end

local function ApplyGloss(frame, isForever)
    if not frame then
        return
    end
    if not frame._gloss then
        local g = frame:CreateTexture(nil, "ARTWORK")
        g:SetPoint("TOPLEFT", frame, "TOPLEFT", 1, -1)
        g:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -1, -1)
        g:SetHeight(11)
        g:SetColorTexture(1, 1, 1, 0.10)
        frame._gloss = g
    end
    frame._gloss:SetShown(isForever)
end

local function ApplyVisualState()
    if not container then
        return
    end
    local enabled = (ns.db and ns.db.enableOmw == true) and true or false
    if not enabled then
        StopTtlAnimation()
        idleBtn:Hide()
        activeWrap:Hide()
        container:Hide()
        return
    end

    container:Show()
    local Theme = ns.Theme
    local isForever = ns.db and ns.db.barStyle == "forever"
    local barBg, barBorder, slotH, gapY = GetBarVisuals(isForever)
    local alert = ns.Detector and ns.Detector.GetActiveAlert and ns.Detector.GetActiveAlert() or nil

    -- Align right edge flush with main bar outer border + consistent vertical gap
    local parentBar = container:GetParent()
    if parentBar then
        container:ClearAllPoints()
        container:SetPoint("TOPRIGHT", parentBar, "BOTTOMRIGHT", 0, -gapY)
    end

    -- Match main bar exact background, opacity, and 1px border
    idleBtn:SetBackdropColor(Theme.UnpackRGBA(barBg))
    idleBtn:SetBackdropBorderColor(Theme.UnpackRGBA(barBorder))
    activePill:SetBackdropColor(Theme.UnpackRGBA(barBg))
    activePill:SetBackdropBorderColor(Theme.UnpackRGBA(barBorder))

    ApplyGloss(idleBtn, isForever)
    ApplyGloss(activePill, isForever)

    if alert and alert.zoneLabel then
        idleBtn:Hide()
        activeWrap:Show()

        local msg = ns.Announcer.FormatMessage("omw", alert.zoneLabel)
        SetSecureMacro(activeBtn, msg)
        activeBtn._omwMsg = msg
        activeBtn._rawAlert = alert.rawMsg or ""

        ApplyMonochromeIcon(leftIcon, Theme.C.omwTextActive, 0.95)
        leftZoneText:SetText(alert.zoneLabel .. " ·")
        local zoneW = math.ceil((leftZoneText:GetStringWidth() or 24) + 2)
        leftZoneText:SetWidth(zoneW)
        local chevW = math.ceil((leftChevron:GetStringWidth() or 12) + 2)
        leftFloat:SetSize(chevW + 4 + ICON_SIZE + 5 + zoneW, slotH)

        local activeLabelW = math.ceil((activeBtn.label:GetStringWidth() or 28) + 4)
        local btnW = math.max(30, activeLabelW)
        activeBtn:SetSize(btnW, slotH)
        local pillW = 10 + btnW + 5 + 14 + 8
        activePill:SetSize(pillW, slotH)
        activeWrap:SetSize(leftFloat:GetWidth() + 6 + pillW, slotH)
        container:SetSize(activeWrap:GetWidth(), slotH)

        local remaining = (alert.expiresAt and GetTime) and (alert.expiresAt - GetTime()) or alert.duration
        StartTtlAnimation(remaining)
    else
        StopTtlAnimation()
        activeWrap:Hide()
        idleBtn:Show()

        local msg = ns.Announcer.FormatMessage("omwBare")
        SetSecureMacro(idleBtn, msg)
        idleBtn._omwMsg = msg

        ApplyMonochromeIcon(idleBtn.icon, Theme.C.omwTextIdle, 0.85)
        local labelW = math.ceil((idleBtn.label:GetStringWidth() or 28) + 2)
        local w = 10 + ICON_SIZE + 6 + labelW + 10
        idleBtn:SetSize(w, slotH)
        container:SetSize(w, slotH)
    end
end

function OmwSlot.Refresh()
    if not container then
        return
    end
    if InCombatLockdown and InCombatLockdown() then
        pendingUpdate = true
        return
    end
    pendingUpdate = false
    ApplyVisualState()
end

function OmwSlot.ApplyPending()
    if pendingUpdate then
        OmwSlot.Refresh()
    end
end

function OmwSlot.Create(parentBar)
    if container or not parentBar then
        return container
    end

    local Theme = ns.Theme
    local L = ns.L
    local fonts = Theme.Fonts()

    container = CreateFrame("Frame", "SentinelWarhornOmwSlot", parentBar)
    container:SetSize(64, SLOT_H)
    container:SetPoint("TOPRIGHT", parentBar, "BOTTOMRIGHT", 0, -4)
    container:SetFrameStrata("MEDIUM")

    -- State 2: Inactive (solid pill with muted horse icon + OMW)
    idleBtn = CreateFrame("Button", "SentinelWarhornOmwIdleBtn", container, "SecureActionButtonTemplate,BackdropTemplate")
    idleBtn:SetSize(64, SLOT_H)
    idleBtn:SetPoint("RIGHT", container, "RIGHT", 0, 0)
    idleBtn:RegisterForClicks("LeftButtonUp", "LeftButtonDown")
    if idleBtn.SetAttribute then
        idleBtn:SetAttribute("useOnKeyDown", false)
    end
    Theme.ApplyBackdrop(idleBtn, Theme.C.omwBg, Theme.C.omwBorder, 1)

    local idleIcon = idleBtn:CreateTexture(nil, "ARTWORK")
    idleIcon:SetSize(ICON_SIZE, ICON_SIZE)
    idleIcon:SetPoint("LEFT", idleBtn, "LEFT", 10, 0)
    idleIcon:SetTexture(GetMountIcon())
    idleIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    idleIcon:SetAlpha(0.80)
    idleBtn.icon = idleIcon

    idleBtn.label = idleBtn:CreateFontString(nil, "OVERLAY")
    idleBtn.label:SetFontObject(fonts.small)
    idleBtn.label:SetShadowOffset(1, -1)
    idleBtn.label:SetShadowColor(0, 0, 0, 0.9)
    idleBtn.label:SetPoint("LEFT", idleIcon, "RIGHT", 6, 0)
    idleBtn.label:SetText(L.BTN_OMW)
    idleBtn.label:SetTextColor(Theme.UnpackRGBA(Theme.C.omwTextIdle))

    idleBtn:SetScript("OnEnter", function(self)
        local isForever = ns.db and ns.db.barStyle == "forever"
        local st = Theme.ButtonStyles.omwIdle
        local _, barBorder = GetBarVisuals(isForever)
        self:SetBackdropColor(Theme.UnpackRGBA(st.hoverBg))
        self:SetBackdropBorderColor(Theme.UnpackRGBA(barBorder))
        self.label:SetTextColor(Theme.UnpackRGBA(st.hoverText))
        ApplyMonochromeIcon(idleIcon, st.hoverText, 1.0)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(string.format(L.TT_OMW_IDLE, self._omwMsg or "omw"), 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    idleBtn:SetScript("OnLeave", function(self)
        local isForever = ns.db and ns.db.barStyle == "forever"
        local barBg, barBorder = GetBarVisuals(isForever)
        self:SetBackdropColor(Theme.UnpackRGBA(barBg))
        self:SetBackdropBorderColor(Theme.UnpackRGBA(barBorder))
        self.label:SetTextColor(Theme.UnpackRGBA(Theme.C.omwTextIdle))
        ApplyMonochromeIcon(idleIcon, Theme.C.omwTextIdle, 0.85)
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    idleBtn:SetScript("PostClick", function(self, _, down)
        if down then
            return
        end
        if not self._hasMacro then
            ns.Print(string.format(L.MSG_SENT_PREVIEW, self._omwMsg or "omw"))
        end
        if ns.Detector and ns.Detector.MarkSent then
            ns.Detector.MarkSent(self._omwMsg or "omw")
        end
        local cd = ns.db and tonumber(ns.db.cooldown) or 1.0
        if cd > 0 and ns.ActionBar and ns.ActionBar.TriggerCooldown then
            ns.ActionBar.TriggerCooldown(cd, false)
        end
    end)

    -- State 1: Active (floating left context + solid right pill with OMW and X)
    activeWrap = CreateFrame("Frame", nil, container)
    activeWrap:SetSize(140, SLOT_H)
    activeWrap:SetPoint("RIGHT", container, "RIGHT", 0, 0)
    activeWrap:Hide()

    activePill = CreateFrame("Frame", nil, activeWrap, "BackdropTemplate")
    activePill:SetSize(64, SLOT_H)
    activePill:SetPoint("RIGHT", activeWrap, "RIGHT", 0, 0)
    Theme.ApplyBackdrop(activePill, Theme.C.omwBg, Theme.C.omwBorder, 1)

    activeBtn = CreateFrame("Button", "SentinelWarhornOmwActiveBtn", activePill, "SecureActionButtonTemplate")
    activeBtn:SetSize(32, SLOT_H)
    activeBtn:SetPoint("LEFT", activePill, "LEFT", 10, 0)
    activeBtn:RegisterForClicks("LeftButtonUp", "LeftButtonDown", "RightButtonUp")
    if activeBtn.SetAttribute then
        activeBtn:SetAttribute("useOnKeyDown", false)
    end
    activeBtn.label = activeBtn:CreateFontString(nil, "OVERLAY")
    activeBtn.label:SetFontObject(fonts.small)
    activeBtn.label:SetShadowOffset(1, -1)
    activeBtn.label:SetShadowColor(0, 0, 0, 0.9)
    activeBtn.label:SetPoint("CENTER", activeBtn, "CENTER", 0, 0)
    activeBtn.label:SetText(L.BTN_OMW)
    activeBtn.label:SetTextColor(Theme.UnpackRGBA(Theme.C.omwTextActive))

    activeBtn:SetScript("OnEnter", function(self)
        local isForever = ns.db and ns.db.barStyle == "forever"
        local st = Theme.ButtonStyles.omwActive
        local _, barBorder = GetBarVisuals(isForever)
        activePill:SetBackdropColor(Theme.UnpackRGBA(st.hoverBg))
        activePill:SetBackdropBorderColor(Theme.UnpackRGBA(barBorder))
        self.label:SetTextColor(Theme.UnpackRGBA(st.hoverText))
        if GameTooltip then
            GameTooltip:SetOwner(activePill, "ANCHOR_BOTTOM")
            GameTooltip:SetText(string.format(L.TT_OMW_ACTIVE, self._omwMsg or "omw", self._rawAlert or ""), 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    activeBtn:SetScript("OnLeave", function(self)
        local isForever = ns.db and ns.db.barStyle == "forever"
        local barBg, barBorder = GetBarVisuals(isForever)
        activePill:SetBackdropColor(Theme.UnpackRGBA(barBg))
        activePill:SetBackdropBorderColor(Theme.UnpackRGBA(barBorder))
        self.label:SetTextColor(Theme.UnpackRGBA(Theme.C.omwTextActive))
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    activeBtn:SetScript("PostClick", function(self, button, down)
        if down then
            return
        end
        if button == "RightButton" then
            if ns.Detector and ns.Detector.ClearAlert then
                ns.Detector.ClearAlert("right_click")
            end
            return
        end
        if not self._hasMacro then
            ns.Print(string.format(L.MSG_SENT_PREVIEW, self._omwMsg or "omw"))
        end
        if ns.Detector and ns.Detector.MarkSent then
            ns.Detector.MarkSent(self._omwMsg or "omw")
        end
        local cd = ns.db and tonumber(ns.db.cooldown) or 1.0
        if cd > 0 and ns.ActionBar and ns.ActionBar.TriggerCooldown then
            ns.ActionBar.TriggerCooldown(cd, false)
        end
    end)

    closeBtn = CreateFrame("Button", nil, activePill)
    closeBtn:SetSize(16, 16)
    closeBtn:SetPoint("RIGHT", activePill, "RIGHT", -5, 0)
    closeBtn.label = closeBtn:CreateFontString(nil, "OVERLAY")
    closeBtn.label:SetFontObject(fonts.small)
    closeBtn.label:SetPoint("CENTER", closeBtn, "CENTER", 0, 0)
    closeBtn.label:SetText("X")
    closeBtn.label:SetTextColor(Theme.UnpackRGBA(Theme.C.omwClose))
    closeBtn:SetScript("OnEnter", function(self)
        self.label:SetTextColor(1, 1, 1, 1)
        if GameTooltip then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(L.TT_OMW_CLOSE, 1, 1, 1, 1, true)
            GameTooltip:Show()
        end
    end)
    closeBtn:SetScript("OnLeave", function(self)
        self.label:SetTextColor(Theme.UnpackRGBA(Theme.C.omwClose))
        if GameTooltip then
            GameTooltip:Hide()
        end
    end)
    closeBtn:SetScript("OnClick", function()
        if ns.Detector and ns.Detector.ClearAlert then
            ns.Detector.ClearAlert("dismissed")
        end
    end)

    -- Bottom 2px TTL bar driven by AnimationGroup (zero Lua OnUpdate)
    ttlFill = activePill:CreateTexture(nil, "OVERLAY")
    ttlFill:SetHeight(2)
    ttlFill:SetPoint("BOTTOMLEFT", activePill, "BOTTOMLEFT", 1, 1)
    ttlFill:SetPoint("BOTTOMRIGHT", activePill, "BOTTOMRIGHT", -1, 1)
    ttlFill:SetColorTexture(0.98, 0.80, 0.08, 0.80)
    ttlFill:Hide()

    if ttlFill.CreateAnimationGroup then
        ttlAnimGroup = ttlFill:CreateAnimationGroup()
        ttlScaleAnim = ttlAnimGroup:CreateAnimation("Scale")
        ttlScaleAnim:SetOrder(1)
        if ttlScaleAnim.SetScaleFrom then
            ttlScaleAnim:SetScaleFrom(1, 1)
            ttlScaleAnim:SetScaleTo(0, 1)
        else
            ttlScaleAnim:SetScale(0, 1)
        end
        ttlScaleAnim:SetOrigin("LEFT", 0, 0)
        ttlAnimGroup:SetScript("OnFinished", function()
            ttlFill:Hide()
        end)
    end

    -- Floating transparent context to the left of activePill (no bg, no border)
    leftFloat = CreateFrame("Frame", nil, activeWrap)
    leftFloat:SetSize(72, SLOT_H)
    leftFloat:SetPoint("RIGHT", activePill, "LEFT", -6, 0)

    leftChevron = leftFloat:CreateFontString(nil, "OVERLAY")
    leftChevron:SetFontObject(fonts.small)
    leftChevron:SetPoint("LEFT", leftFloat, "LEFT", 0, 0)
    leftChevron:SetText(">>")
    leftChevron:SetTextColor(Theme.UnpackRGBA(Theme.C.omwChevron))

    leftIcon = leftFloat:CreateTexture(nil, "ARTWORK")
    leftIcon:SetSize(ICON_SIZE, ICON_SIZE)
    leftIcon:SetPoint("LEFT", leftChevron, "RIGHT", 4, 0)
    leftIcon:SetTexture(GetMountIcon())
    leftIcon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    leftIcon:SetAlpha(0.95)

    leftZoneText = leftFloat:CreateFontString(nil, "OVERLAY")
    leftZoneText:SetFontObject(fonts.small)
    leftZoneText:SetShadowOffset(1, -1)
    leftZoneText:SetShadowColor(0, 0, 0, 0.9)
    leftZoneText:SetPoint("LEFT", leftIcon, "RIGHT", 5, 0)
    leftZoneText:SetText("")
    leftZoneText:SetTextColor(Theme.UnpackRGBA(Theme.C.omwTextActive))

    if not callbackRegistered and ns.Detector and ns.Detector.RegisterCallback then
        callbackRegistered = true
        ns.Detector.RegisterCallback(function(eventName)
            if eventName == "OMW_ALERT_ACTIVATED"
                or eventName == "OMW_ALERT_CLEARED"
                or eventName == "OMW_SENT" then
                OmwSlot.Refresh()
            end
        end)
    end

    OmwSlot.Refresh()
    return container
end
