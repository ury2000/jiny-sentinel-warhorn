local ADDON, ns = ...

local Locator = {}
ns.Locator = Locator

local function GetTrimmedLower(str)
    if not str or str == "" then
        return nil
    end
    local trimmed = str:gsub("^%s+", ""):gsub("%s+$", "")
    if trimmed == "" then
        return nil
    end
    return string.lower(trimmed)
end

function Locator.IsInBattleground()
    if IsInInstance then
        local inInstance, instanceType = IsInInstance()
        if inInstance and instanceType == "pvp" then
            return true
        end
    end
    return false
end

function Locator.GetPlayerMapPosition(mapID)
    if not mapID or not C_Map or not C_Map.GetPlayerMapPosition then
        return nil, nil
    end
    local pos = C_Map.GetPlayerMapPosition(mapID, "player")
    if not pos then
        return nil, nil
    end
    local x, y
    if pos.GetXY then
        x, y = pos:GetXY()
    else
        x, y = pos.x, pos.y
    end
    if not x or not y or (x == 0 and y == 0) then
        return nil, nil
    end
    return x, y
end

function Locator.GetActiveBattleground()
    local BG = ns.Battlegrounds
    local mapID = nil
    if C_Map and C_Map.GetBestMapForUnit then
        mapID = C_Map.GetBestMapForUnit("player")
    end

    if mapID and BG.BY_MAP_ID[mapID] then
        return BG.BY_MAP_ID[mapID], mapID
    end

    local zoneNames = {}
    if GetRealZoneText then
        zoneNames[#zoneNames + 1] = GetRealZoneText()
    end
    if GetZoneText then
        zoneNames[#zoneNames + 1] = GetZoneText()
    end
    if mapID and C_Map and C_Map.GetMapInfo then
        local info = C_Map.GetMapInfo(mapID)
        if info and info.name then
            zoneNames[#zoneNames + 1] = info.name
        end
    end

    for _, raw in ipairs(zoneNames) do
        local key = GetTrimmedLower(raw)
        if key and BG.BY_ALIAS[key] then
            return BG.BY_ALIAS[key], mapID
        end
    end

    return nil, mapID
end

local function MatchBySubzone(bg)
    local candidates = {}
    if GetSubZoneText then
        candidates[#candidates + 1] = GetSubZoneText()
    end
    if GetMinimapZoneText then
        candidates[#candidates + 1] = GetMinimapZoneText()
    end

    for _, raw in ipairs(candidates) do
        local key = GetTrimmedLower(raw)
        if key then
            if bg.subzoneLookup[key] then
                return bg.subzoneLookup[key], raw
            end
            for aliasKey, zone in pairs(bg.subzoneLookup) do
                if aliasKey ~= "" and key:find(aliasKey, 1, true) then
                    return zone, raw
                end
            end
        end
    end
    return nil, candidates[1] or ""
end

local function IsSpawnSubzone(bg)
    if not bg or not bg.spawnLookup then
        return false
    end
    local candidates = {}
    if GetSubZoneText then
        candidates[#candidates + 1] = GetSubZoneText()
    end
    if GetMinimapZoneText then
        candidates[#candidates + 1] = GetMinimapZoneText()
    end

    for _, raw in ipairs(candidates) do
        local key = GetTrimmedLower(raw)
        if key and bg.spawnLookup[key] then
            return true
        end
    end
    return false
end

local function MatchByCoords(bg, px, py)
    if not px or not py then
        return nil, nil
    end
    local bestZone = nil
    local bestDistSq = nil
    for _, zone in ipairs(bg.zones) do
        if not zone.manualOnly and zone.x and zone.y then
            local dx = px - zone.x
            local dy = py - zone.y
            local distSq = dx * dx + dy * dy
            if not bestDistSq or distSq < bestDistSq then
                bestDistSq = distSq
                bestZone = zone
            end
        end
    end
    return bestZone, bestDistSq and math.sqrt(bestDistSq) or nil
end

-- Returns: bg, zone, method ("subzone"|"spawn"|"coords"|"sticky"|"fallback"|"none"|"unknown_bg"|"preview"), rawMapID, px, py, subzoneText, inBG
function Locator.ResolveContext()
    local BG = ns.Battlegrounds
    local inBG = Locator.IsInBattleground()
    local bg, mapID = Locator.GetActiveBattleground()

    if not bg then
        if inBG then
            return nil, nil, "unknown_bg", mapID, nil, nil, GetSubZoneText and GetSubZoneText() or "", true
        end
        local db = ns.db
        local previewId = db and db.previewBG or "AB"
        local previewBG = BG.GetById(previewId) or BG.GetById("AB")
        return previewBG, BG.GetDefaultZone(previewBG), "preview", mapID, nil, nil, GetSubZoneText and GetSubZoneText() or "", false
    end

    local lookupMapID = mapID or bg.uiMapID
    local px, py = Locator.GetPlayerMapPosition(lookupMapID)
    local subzoneZone, rawSubzone = MatchBySubzone(bg)

    -- Prefer exact named subzone matches when standing inside a base/flag room
    if subzoneZone and not subzoneZone.manualOnly then
        if ns.state then
            ns.state.lastRealZoneId = subzoneZone.id
        end
        return bg, subzoneZone, "subzone", lookupMapID, px, py, rawSubzone or "", true
    end

    -- Spawn rooms never count as a callable base; clear any previous sticky base
    if IsSpawnSubzone(bg) then
        if ns.state then
            ns.state.lastRealZoneId = nil
        end
        return bg, nil, "spawn", lookupMapID, px, py, rawSubzone or "", true
    end

    -- Fallback to closest coordinate centroid (when the client exposes player coords)
    local coordZone = MatchByCoords(bg, px, py)
    if coordZone then
        if ns.state then
            ns.state.lastRealZoneId = coordZone.id
        end
        return bg, coordZone, "coords", lookupMapID, px, py, rawSubzone or "", true
    end

    -- Maps like WSG prefer a neutral fallback (e.g. Mid) instead of sticky history
    if bg.disableSticky then
        if bg.fallbackZoneId then
            local fallbackZone = BG.GetZone(bg, bg.fallbackZoneId)
            if fallbackZone then
                return bg, fallbackZone, "fallback", lookupMapID, px, py, rawSubzone or "", true
            end
        end
        return bg, nil, "none", lookupMapID, px, py, rawSubzone or "", true
    end

    -- Keep the last real detected base while moving just outside its subzone border
    local stickyId = ns.state and ns.state.lastRealZoneId
    local stickyZone = stickyId and BG.GetZone(bg, stickyId) or nil
    if stickyZone then
        return bg, stickyZone, "sticky", lookupMapID, px, py, rawSubzone or "", true
    end

    return bg, nil, "none", lookupMapID, px, py, rawSubzone or "", true
end

function Locator.GetTargetZone(bg, autoZone)
    local BG = ns.Battlegrounds
    local manualId = ns.state and ns.state.manualZoneId
    if manualId and bg then
        local manualZone = BG.GetZone(bg, manualId)
        if manualZone then
            return manualZone, true
        end
    end
    return autoZone, false
end

function Locator.ClearManualOverride()
    if ns.state then
        ns.state.manualZoneId = nil
    end
end

function Locator.ClearStickyZone()
    if ns.state then
        ns.state.lastRealZoneId = nil
    end
end

function Locator.SetManualOverride(zoneId)
    if ns.state then
        ns.state.manualZoneId = zoneId
    end
end

function Locator.CycleZone()
    local bg, autoZone = Locator.ResolveContext()
    if not bg or not bg.zones or #bg.zones == 0 then
        return nil
    end
    local currentId = ns.state and ns.state.manualZoneId
    if not currentId then
        currentId = autoZone and autoZone.id or nil
    end
    local nextIndex = 1
    for i, zone in ipairs(bg.zones) do
        if zone.id == currentId then
            nextIndex = (i % #bg.zones) + 1
            break
        end
    end
    local nextZone = bg.zones[nextIndex]
    Locator.SetManualOverride(nextZone.id)
    if ns.ActionBar and ns.ActionBar.Refresh then
        ns.ActionBar.Refresh()
    end
    return nextZone
end
