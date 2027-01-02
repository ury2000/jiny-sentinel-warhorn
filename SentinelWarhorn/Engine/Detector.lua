local ADDON, ns = ...

local Detector = {}
ns.Detector = Detector

Detector.DEFAULT_TTL = 20
Detector.BURST_DEBOUNCE = 1.5
Detector.MAX_MSG_LEN = 90

local HARD_EXCLUDE = {
    nvm = true,
    jk = true,
}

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

local STRONG_ALERT = {
    inc = true,
    incom = true,
    incoming = true,
    help = true,
    hlp = true,
    halp = true,
    def = true,
    defend = true,
    defense = true,
    zerg = true,
    big = true,
    huge = true,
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
    rogue = true,
    rogues = true,
    sapped = true,
    ayuda = true,
    vienen = true,
    atacando = true,
    ataque = true,
    perdiendo = true,
    enemigos = true,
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
local indexedAliasRev = -1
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
    local BG = ns.Battlegrounds
    local curAliasRev = (BG and BG.GetAliasRevision and BG.GetAliasRevision()) or 0
    if not force and indexedBGId == bg.id and indexedAliasRev == curAliasRev then
        return
    end
    indexedBGId = bg.id
    indexedAliasRev = curAliasRev
    WipeTable(singleWord)
    WipeTable(multiWord)
    WipeTable(ambiguousMap)

    local bgExtras = EXTRA_ALIASES[bg.id]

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
    -- Trailing "at" with no following word cannot be a preposition (e.g. "2 at", "inc 2 at", "help 3 at")
    if idx == tokenCount and tokenCount >= 2 and prevTok
        and (prevTok:match("^%d%d?$") or STRONG_ALERT[prevTok]) then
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
    if type(senderGUID) == "string" and senderGUID ~= "" and not IsSecretValue(senderGUID) and UnitGUID then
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

local function ExtractEnemyCount(rawMsg)
    -- Strip common non-enemy numeric patterns before extracting a count
    local s = string.lower(rawMsg)
    s = s:gsub("%d%d?%s*%%", " ")
    s = s:gsub("%d%d?:%d%d", " ")
    s = s:gsub("%d%d?/%d%d?", " ")
    s = s:gsub("level%s+%d%d?", " ")
    s = s:gsub("lvl%s+%d%d?", " ")
    s = s:gsub("lv%s+%d%d?", " ")
    s = s:gsub("%d%d?%s*minutes?%f[%A]", " ")
    s = s:gsub("%d%d?%s*mins?%f[%A]", " ")
    s = s:gsub("%d%d?%s*seconds?%f[%A]", " ")
    s = s:gsub("%d%d?%s*secs?%f[%A]", " ")
    s = s:gsub("%d%d?%s*hours?%f[%A]", " ")
    s = s:gsub("%d%d?%s*s%f[%A]", " ")
    s = s:gsub("%d%d?%s*m%f[%A]", " ")
    s = s:gsub("%d%d?%s*h%f[%A]", " ")

    local count = s:match("%+%s*(%d%d?)") or s:match("%f[%d](%d%d?)%f[%D]")
    if not count and s:find("+", 1, true) then
        count = "+"
    end
    return count
end

local function AnalyzeClause(rawClause, currentZoneId)
    local isQuestion = (rawClause:find("?", 1, true) ~= nil) or (rawClause:find("\194\191", 1, true) ~= nil)
    local count = ExtractEnemyCount(rawClause)

    local lower = string.lower(rawClause)
    -- Replace UTF-8 inverted Spanish punctuation (U+00BF, U+00A1) since Lua %p is ASCII-only
    local tokenSrc = lower:gsub("\194\191", " "):gsub("\194\161", " ")
    WipeTable(tokens)
    local n = 0
    for tok in tokenSrc:gmatch("[^%s%p]+") do
        n = n + 1
        tokens[n] = tok
    end
    if n == 0 then
        return "NO_INTENT", nil, nil
    end

    local matchedZone = nil
    local hasAlert = false
    local hasStrongAlert = false
    local hasExclude = false
    local hasHardExclude = false

    for i = 1, n do
        local t = tokens[i]
        if EXCLUDE[t] then
            hasExclude = true
            if HARD_EXCLUDE[t] then
                hasHardExclude = true
            end
        end
        if ALERT[t] then
            hasAlert = true
            if STRONG_ALERT[t] then
                hasStrongAlert = true
            end
        end
        if not matchedZone then
            local cand = singleWord[t]
            if cand then
                if ambiguousMap[t] == cand.id and t == "at" then
                    if not IsAmbiguousAtMatch(rawClause, i, n) then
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

    local implicitAlert = (count ~= nil)
    if hasHardExclude or (hasExclude and not hasStrongAlert) then
        return "CLEAR", matchedZone, count
    end

    if not matchedZone then
        return "NO_ZONE", nil, count
    end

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

    -- For compound messages with commas/semicolons (e.g. "lm safe, bs inc 3"),
    -- evaluate each clause so an alert clause is not shadowed by a clear clause.
    if msg:find("[,;]") then
        local bestFlag, bestZone, bestCount = nil, nil, nil
        for part in msg:gmatch("[^,;]+") do
            local trimmed = part:gsub("^%s+", ""):gsub("%s+$", "")
            if #trimmed >= 2 then
                local f, z, c = AnalyzeClause(trimmed, currentZoneId)
                if f == "OMW_ON" then
                    return f, z, c
                elseif f == "SAME_ZONE" and bestFlag ~= "SAME_ZONE" then
                    bestFlag, bestZone, bestCount = f, z, c
                elseif not bestFlag and f ~= "NO_INTENT" then
                    bestFlag, bestZone, bestCount = f, z, c
                end
            end
        end
        if bestFlag then
            return bestFlag, bestZone, bestCount
        end
    end

    return AnalyzeClause(msg, currentZoneId)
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
