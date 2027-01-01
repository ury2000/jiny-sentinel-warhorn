local ADDON, ns = ...

local Detector = {}
ns.Detector = Detector

Detector.DEFAULT_TTL = 20
Detector.BURST_DEBOUNCE = 1.5
Detector.MAX_MSG_LEN = 90

local EXCLUDE = {
    safe = true,
    clear = true,
    clr = true,
    clean = true,
    omw = true,
    otw = true,
    coming = true,
    nvm = true,
    jk = true,
    ok = true,
    despejado = true,
    seguro = true,
}

local ALERT = {
    inc = true,
    incom = true,
    incoming = true,
    help = true,
    hlp = true,
    halp = true,
    def = true,
    defend = true,
    defense = true,
    need = true,
    push = true,
    pushing = true,
    zerg = true,
    big = true,
    huge = true,
    many = true,
    all = true,
    lost = true,
    losing = true,
    capped = true,
    taken = true,
    taking = true,
    assault = true,
    attack = true,
    attacking = true,
    enemy = true,
    enemies = true,
    horde = true,
    ally = true,
    alliance = true,
    rogue = true,
    rogues = true,
    druid = true,
    healer = true,
    sapped = true,
    ayuda = true,
    vienen = true,
    atacando = true,
    ataque = true,
    perdiendo = true,
    enemigos = true,
}

-- Extra common chat abbreviations per battleground and zone ID
local EXTRA_ALIASES = {
    AB = {
        ST = { "stabs", "stab", "stable" },
        LM = { "mill", "lumber" },
        BS = { "smith" },
        GM = { "mine", "mina" },
        FARM = { "fm" },
    },
    WSG = {
        ALLY_BASE = { "fr", "flag room" },
        ALLY_ROOF = { "roof" },
        ALLY_RAMP = { "ramp" },
        EFC = { "fc", "carrier" },
    },
    DI = {
        SC = { "cove" },
        AT = { "at" },
    },
    AV = {
        SFGY = { "sf" },
        IWB = { "icewing" },
        IBG = { "garrison" },
        DB = { "aid station" },
    },
}

-- Precompiled per-BG lookup index (rebuilt only on BG change)
local singleWord = {}
local multiWord = {}
local ambiguousMap = {}
local indexedBGId = nil
local tokens = {}

-- Active alert and observer state
local activeAlert = nil
local ttlTimer = nil
local callbacks = {}
local eventsRegistered = false

local eventFrame = CreateFrame("Frame")

local function WipeTable(t)
    if wipe then
        wipe(t)
    else
        for k in pairs(t) do
            t[k] = nil
        end
    end
end

local function AddAlias(alias, zone, isAmbiguous)
    if not alias or alias == "" then
        return
    end
    local key = string.lower(alias):gsub("^%s+", ""):gsub("%s+$", "")
    if key == "" then
        return
    end
    if key:find(" ", 1, true) then
        for i = 1, #multiWord do
            if multiWord[i][1] == key then
                return
            end
        end
        multiWord[#multiWord + 1] = { key, zone }
    else
        singleWord[key] = zone
        if isAmbiguous then
            ambiguousMap[key] = zone.id
        end
    end
end

function Detector.BuildIndex(bg, force)
    if not bg then
        return
    end
    if not force and indexedBGId == bg.id then
        return
    end
    indexedBGId = bg.id
    WipeTable(singleWord)
    WipeTable(multiWord)
    WipeTable(ambiguousMap)

    local bgExtras = EXTRA_ALIASES[bg.id]
    local BG = ns.Battlegrounds

    for _, zone in ipairs(bg.zones or {}) do
        AddAlias(zone.id, zone, bg.id == "DI" and zone.id == "AT")
        AddAlias(zone.short, zone, bg.id == "DI" and zone.id == "AT")
        AddAlias(zone.name, zone, false)

        if zone.subzones then
            for _, sz in ipairs(zone.subzones) do
                AddAlias(sz, zone, false)
            end
        end

        if bgExtras and bgExtras[zone.id] then
            for _, extra in ipairs(bgExtras[zone.id]) do
                AddAlias(extra, zone, bg.id == "DI" and zone.id == "AT" and extra == "at")
            end
        end

        if BG and BG.GetCustomZoneAlias then
            local custom = BG.GetCustomZoneAlias(bg.id, zone.id)
            if custom then
                AddAlias(custom, zone, false)
            end
        end
    end

    table.sort(multiWord, function(a, b)
        return #a[1] > #b[1]
    end)
end

local function IsAmbiguousAtMatch(rawMsg, idx, tokenCount)
    -- Allow explicit uppercase "AT" anywhere as a standalone word
    if rawMsg:find("%f[%a]AT%f[%A]") then
        return false
    end
    local nextTok = tokens[idx + 1]
    if nextTok and (ALERT[nextTok] or nextTok:match("^%d%d?$")) then
        return false
    end
    local prevTok = tokens[idx - 1]
    if idx == 1 and tokenCount >= 2 then
        return false
    end
    if prevTok and (prevTok == "help" or prevTok == "inc" or prevTok == "def") and tokenCount == 2 then
        return false
    end
    return true
end

local function IsSecretValue(val)
    if issecretvalue and issecretvalue(val) then
        return true
    end
    return false
end

local function IsSelfSender(senderGUID, senderName)
    if senderGUID and not IsSecretValue(senderGUID) and UnitGUID then
        local myGUID = UnitGUID("player")
        if myGUID and not IsSecretValue(myGUID) then
            return senderGUID == myGUID
        end
    end
    if not IsSecretValue(senderName) and type(senderName) == "string" and UnitName then
        local myName, myRealm = UnitName("player")
        if myName and not IsSecretValue(myName) then
            local sName, sRealm = senderName:match("^([^%-]+)%-(.+)$")
            if sName then
                local normMyRealm = (GetNormalizedRealmName and GetNormalizedRealmName()) or myRealm
                if normMyRealm and not IsSecretValue(normMyRealm) and normMyRealm ~= "" then
                    return string.lower(sName) == string.lower(myName)
                        and string.lower(sRealm) == string.lower(normMyRealm)
                end
            else
                return string.lower(senderName) == string.lower(myName)
            end
        end
    end
    return false
end

-- Returns: flag, zone, count
-- flag: "OMW_ON" | "CLEAR" | "QUESTION" | "SAME_ZONE" | "NO_ZONE" | "NO_INTENT" | "SECRET_MSG"
function Detector.Analyze(msg, bg, currentZoneId)
    if IsSecretValue(msg) then
        return "SECRET_MSG", nil, nil
    end
    if type(msg) ~= "string" or not bg then
        return "NO_ZONE", nil, nil
    end
    local len = #msg
    if len < 2 or len > Detector.MAX_MSG_LEN then
        return "NO_INTENT", nil, nil
    end

    Detector.BuildIndex(bg)

    local isQuestion = (msg:find("?", 1, true) ~= nil) or (msg:find("\194\191", 1, true) ~= nil)
    local count = msg:match("%+%s*(%d%d?)") or msg:match("%f[%d](%d%d?)%f[%D]")
    local hasPlus = (msg:find("+", 1, true) ~= nil)
    if not count and hasPlus then
        count = "+"
    end

    local lower = string.lower(msg)
    WipeTable(tokens)
    local n = 0
    for tok in lower:gmatch("[^%s%p]+") do
        n = n + 1
        tokens[n] = tok
    end
    if n == 0 then
        return "NO_INTENT", nil, nil
    end

    local matchedZone = nil
    local hasAlert = false
    local hasExclude = false

    for i = 1, n do
        local t = tokens[i]
        if EXCLUDE[t] then
            hasExclude = true
        end
        if ALERT[t] then
            hasAlert = true
        end
        if not matchedZone then
            local cand = singleWord[t]
            if cand then
                if ambiguousMap[t] == cand.id and t == "at" then
                    if not IsAmbiguousAtMatch(msg, i, n) then
                        matchedZone = cand
                    end
                else
                    matchedZone = cand
                end
            end
        end
    end

    if not matchedZone then
        for i = 1, #multiWord do
            if lower:find(multiWord[i][1], 1, true) then
                matchedZone = multiWord[i][2]
                break
            end
        end
    end

    if hasExclude then
        return "CLEAR", matchedZone, count
    end

    if not matchedZone then
        return "NO_ZONE", nil, count
    end

    local implicitAlert = (count ~= nil)
    if not hasAlert and not implicitAlert then
        if isQuestion then
            return "QUESTION", matchedZone, count
        end
        return "NO_INTENT", matchedZone, count
    end

    if currentZoneId and matchedZone.id == currentZoneId then
        return "SAME_ZONE", matchedZone, count
    end

    return "OMW_ON", matchedZone, count
end

local function CancelTimer()
    if ttlTimer and ttlTimer.Cancel then
        ttlTimer:Cancel()
    end
    ttlTimer = nil
end

local function Notify(eventName, payload)
    for i = 1, #callbacks do
        callbacks[i](eventName, payload)
    end
end

function Detector.RegisterCallback(fn)
    if type(fn) == "function" then
        callbacks[#callbacks + 1] = fn
    end
end

function Detector.GetActiveAlert()
    return activeAlert
end

local function ScheduleExpiry(duration)
    CancelTimer()
    if C_Timer and C_Timer.NewTimer then
        ttlTimer = C_Timer.NewTimer(duration, function()
            ttlTimer = nil
            Detector.ClearAlert("ttl_expired")
        end)
    end
end

local function ActivateAlert(zone, rawMsg)
    local now = GetTime and GetTime() or 0
    local duration = Detector.DEFAULT_TTL
    local zoneLabel = ns.Battlegrounds.GetZoneLabel(zone, true)

    -- Debounce repeated alerts for the same zone to avoid UI churn in AV bursts
    if activeAlert and activeAlert.zone and activeAlert.zone.id == zone.id
        and (now - (activeAlert.updatedAt or 0)) < Detector.BURST_DEBOUNCE then
        activeAlert.expiresAt = now + duration
        activeAlert.updatedAt = now
        activeAlert.rawMsg = rawMsg
        ScheduleExpiry(duration)
        return
    end

    activeAlert = {
        zone = zone,
        zoneLabel = zoneLabel,
        rawMsg = rawMsg,
        duration = duration,
        expiresAt = now + duration,
        updatedAt = now,
    }
    ScheduleExpiry(duration)
    Notify("OMW_ALERT_ACTIVATED", activeAlert)
end

function Detector.ClearAlert(reason)
    CancelTimer()
    if not activeAlert then
        return
    end
    local prev = activeAlert
    activeAlert = nil
    Notify("OMW_ALERT_CLEARED", { alert = prev, reason = reason or "cleared" })
end

function Detector.MarkSent(msg)
    CancelTimer()
    local prev = activeAlert
    activeAlert = nil
    Notify("OMW_SENT", { alert = prev, msg = msg or "omw" })
end

local function ProcessIncoming(rawMsg, senderGUID, bgOverride, zoneOverride, senderName)
    if not ns.db or ns.db.enableOmw ~= true then
        return "DISABLED", nil, nil
    end
    if IsSecretValue(rawMsg) then
        return "SECRET_MSG", nil, nil
    end
    if IsSelfSender(senderGUID, senderName) then
        return "SELF", nil, nil
    end

    local bg = bgOverride
    local autoZone = zoneOverride
    if not bg and ns.Locator then
        bg, autoZone = ns.Locator.ResolveContext()
    end
    if not bg then
        return "NO_BG", nil, nil
    end

    local currentZoneId = autoZone and autoZone.id or nil
    local flag, zone, count = Detector.Analyze(rawMsg, bg, currentZoneId)

    if flag == "OMW_ON" and zone then
        ActivateAlert(zone, rawMsg)
    elseif flag == "CLEAR" and zone and activeAlert and activeAlert.zone and activeAlert.zone.id == zone.id then
        Detector.ClearAlert("clear_callout")
    end

    return flag, zone, count
end

function Detector.TriggerFromText(rawMsg)
    local bg, autoZone = ns.Locator.ResolveContext()
    if not bg then
        return "NO_BG", nil, nil
    end
    local currentZoneId = autoZone and autoZone.id or nil
    local flag, zone, count = Detector.Analyze(rawMsg, bg, currentZoneId)
    if flag == "OMW_ON" and zone then
        ActivateAlert(zone, rawMsg)
    elseif flag == "CLEAR" and zone and activeAlert and activeAlert.zone and activeAlert.zone.id == zone.id then
        Detector.ClearAlert("clear_callout")
    end
    return flag, zone, count
end

eventFrame:SetScript("OnEvent", function(_, event, arg1, arg2, _, _, _, _, _, _, _, _, _, arg12)
    if event == "CHAT_MSG_INSTANCE_CHAT"
        or event == "CHAT_MSG_INSTANCE_CHAT_LEADER"
        or event == "CHAT_MSG_RAID"
        or event == "CHAT_MSG_RAID_LEADER" then
        ProcessIncoming(arg1, arg12, nil, nil, arg2)
    end
end)

function Detector.SyncEvents()
    local shouldListen = (ns.db and ns.db.enableOmw == true)
        and (ns.Locator and ns.Locator.IsInBattleground())

    if shouldListen and not eventsRegistered then
        eventFrame:RegisterEvent("CHAT_MSG_INSTANCE_CHAT")
        eventFrame:RegisterEvent("CHAT_MSG_INSTANCE_CHAT_LEADER")
        eventFrame:RegisterEvent("CHAT_MSG_RAID")
        eventFrame:RegisterEvent("CHAT_MSG_RAID_LEADER")
        eventsRegistered = true
        local bg = ns.Locator.GetActiveBattleground()
        if bg then
            Detector.BuildIndex(bg)
        end
    elseif not shouldListen and eventsRegistered then
        eventFrame:UnregisterEvent("CHAT_MSG_INSTANCE_CHAT")
        eventFrame:UnregisterEvent("CHAT_MSG_INSTANCE_CHAT_LEADER")
        eventFrame:UnregisterEvent("CHAT_MSG_RAID")
        eventFrame:UnregisterEvent("CHAT_MSG_RAID_LEADER")
        eventsRegistered = false
        Detector.ClearAlert("left_bg")
    elseif not shouldListen then
        if activeAlert and (not ns.db or ns.db.enableOmw ~= true) then
            Detector.ClearAlert("disabled")
        end
    end
end
