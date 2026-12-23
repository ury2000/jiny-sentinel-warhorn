local ADDON, ns = ...

local BG = {}
ns.Battlegrounds = BG

-- Ordered list of battlegrounds available in WoW Classic Forever
BG.ORDER = { "AB", "WSG", "DI", "AV" }

BG.DATA = {
    AB = {
        id = "AB",
        name = "Arathi Basin",
        short = "AB",
        uiMapID = 1461,
        defaultZoneId = "BS",
        aliases = {
            "Arathi Basin",
            "Cuenca de Arathi",
        },
        zones = {
            {
                id = "ST",
                short = "ST",
                name = "Stables",
                x = 0.383,
                y = 0.280,
                subzones = { "Stables", "Establos" },
            },
            {
                id = "LM",
                short = "LM",
                name = "Lumber Mill",
                x = 0.385,
                y = 0.594,
                subzones = { "Lumber Mill", "Aserradero" },
            },
            {
                id = "BS",
                short = "BS",
                name = "Blacksmith",
                x = 0.482,
                y = 0.444,
                subzones = { "Blacksmith", "Herrería", "Herreria" },
            },
            {
                id = "GM",
                short = "GM",
                name = "Gold Mine",
                x = 0.590,
                y = 0.282,
                subzones = { "Gold Mine", "Mina de Oro" },
            },
            {
                id = "FARM",
                short = "Farm",
                name = "Farm",
                x = 0.587,
                y = 0.584,
                subzones = { "Farm", "Granja" },
            },
        },
    },

    WSG = {
        id = "WSG",
        name = "Warsong Gulch",
        short = "WSG",
        uiMapID = 1460,
        defaultZoneId = "MID",
        aliases = {
            "Warsong Gulch",
            "Garganta Grito de Guerra",
        },
        zones = {
            {
                id = "ALLY_BASE",
                short = "Ally Base",
                name = "Silverwing Hold",
                x = 0.500,
                y = 0.145,
                subzones = {
                    "Silverwing Hold",
                    "Silverwing Flag Room",
                    "Bastión Ala de Plata",
                    "Bastion Ala de Plata",
                    "Sala de la Bandera Ala de Plata",
                },
            },
            {
                id = "ALLY_ROOF",
                short = "Ally Roof",
                name = "Alliance Roof",
                x = 0.495,
                y = 0.095,
                subzones = { "Silverwing Roof" },
                manualOnly = true,
            },
            {
                id = "ALLY_TUN",
                short = "Ally Tun",
                name = "Alliance Tunnel",
                x = 0.460,
                y = 0.260,
                subzones = {
                    "Silverwing Tunnel",
                    "Túnel Ala de Plata",
                    "Tunel Ala de Plata",
                },
            },
            {
                id = "ALLY_RAMP",
                short = "Ally Ramp",
                name = "Alliance Ramp",
                x = 0.555,
                y = 0.275,
                subzones = { "Silverwing Ramp" },
            },
            {
                id = "MID",
                short = "Mid",
                name = "Midfield",
                x = 0.500,
                y = 0.500,
                subzones = {},
            },
            {
                id = "HORDE_RAMP",
                short = "Horde Ramp",
                name = "Horde Ramp",
                x = 0.445,
                y = 0.720,
                subzones = { "Warsong Ramp" },
            },
            {
                id = "HORDE_TUN",
                short = "Horde Tun",
                name = "Horde Tunnel",
                x = 0.540,
                y = 0.735,
                subzones = {
                    "Warsong Tunnel",
                    "Túnel Grito de Guerra",
                    "Tunel Grito de Guerra",
                },
            },
            {
                id = "HORDE_BASE",
                short = "Horde Base",
                name = "Warsong Lumber Mill",
                x = 0.500,
                y = 0.855,
                subzones = {
                    "Warsong Lumber Mill",
                    "Warsong Flag Room",
                    "Aserradero Grito de Guerra",
                    "Sala de la Bandera Grito de Guerra",
                },
            },
            {
                id = "ALLY_FLAG",
                short = "Ally Flag",
                name = "Alliance Flag",
                subzones = {},
                manualOnly = true,
            },
            {
                id = "HORDE_FLAG",
                short = "Horde Flag",
                name = "Horde Flag",
                subzones = {},
                manualOnly = true,
            },
            {
                id = "EFC",
                short = "EFC",
                name = "Enemy Flag Carrier",
                subzones = {},
                manualOnly = true,
            },
        },
    },

    DI = {
        id = "DI",
        name = "Darkspear Islands",
        short = "DI",
        uiMapID = 2524,
        defaultZoneId = "FLAG",
        aliases = {
            "Darkspear Islands",
            "Darkspear Isle",
            "Islas Lanza Negra",
            "Isla Lanza Negra",
        },
        zones = {
            {
                id = "SC",
                short = "SC",
                name = "Shipwreck Cove",
                x = 0.415,
                y = 0.434,
                subzones = {
                    "Shipwreck Cove",
                    "Cala del Naufragio",
                    "Naufragio",
                    "Shipwreck",
                },
            },
            {
                id = "AT",
                short = "AT",
                name = "Abandoned Tower",
                x = 0.616,
                y = 0.452,
                subzones = {
                    "Abandoned Tower",
                    "Torre Abandonada",
                    "Torre",
                    "Tower",
                },
            },
            {
                id = "CAMP",
                short = "Camp",
                name = "The Camp",
                x = 0.421,
                y = 0.624,
                subzones = {
                    "The Camp",
                    "Camp",
                    "El Campamento",
                    "Campamento",
                },
            },
            {
                id = "RUINS",
                short = "Ruins",
                name = "The Ruins",
                x = 0.613,
                y = 0.621,
                subzones = {
                    "The Ruins",
                    "Ruins",
                    "Las Ruinas",
                    "Ruinas",
                },
            },
            {
                id = "FLAG",
                short = "Flag",
                name = "Darkspear Flag",
                x = 0.511,
                y = 0.524,
                subzones = {
                    "Darkspear Flag",
                    "Bandera Lanza Negra",
                    "Bandera",
                },
            },
        },
    },

    AV = {
        id = "AV",
        name = "Alterac Valley",
        short = "AV",
        uiMapID = 1459,
        defaultZoneId = "SFGY",
        aliases = {
            "Alterac Valley",
            "Valle de Alterac",
        },
        zones = {
            {
                id = "DB",
                short = "DB",
                name = "Dun Baldar",
                x = 0.420,
                y = 0.140,
                subzones = { "Dun Baldar", "Stormpike Aid Station", "Puesto de Socorro Pico Tormenta" },
            },
            {
                id = "SPGY",
                short = "SPGY",
                name = "Stormpike Graveyard",
                x = 0.495,
                y = 0.175,
                subzones = { "Stormpike Graveyard", "Cementerio Pico Tormenta" },
            },
            {
                id = "IWB",
                short = "IWB",
                name = "Icewing Bunker",
                x = 0.445,
                y = 0.305,
                subzones = { "Icewing Bunker", "Búnker Ala Gélida", "Bunker Ala Gelida" },
            },
            {
                id = "SHGY",
                short = "SHGY",
                name = "Stonehearth Graveyard",
                x = 0.505,
                y = 0.365,
                subzones = {
                    "Stonehearth Graveyard",
                    "Stonehearth Outpost",
                    "Cementerio Piedrahogar",
                    "Avanzada Piedrahogar",
                },
            },
            {
                id = "SHB",
                short = "SHB",
                name = "Stonehearth Bunker",
                x = 0.530,
                y = 0.435,
                subzones = { "Stonehearth Bunker", "Búnker Piedrahogar", "Bunker Piedrahogar" },
            },
            {
                id = "SFGY",
                short = "SFGY",
                name = "Snowfall Graveyard",
                x = 0.450,
                y = 0.460,
                subzones = { "Snowfall Graveyard", "Cementerio de la Nevisca" },
            },
            {
                id = "IBG",
                short = "IBG",
                name = "Iceblood Garrison",
                x = 0.455,
                y = 0.565,
                subzones = { "Iceblood Garrison", "Cuartel Sangre Fría", "Cuartel Sangre Fria" },
            },
            {
                id = "IBGY",
                short = "IBGY",
                name = "Iceblood Graveyard",
                x = 0.510,
                y = 0.600,
                subzones = { "Iceblood Graveyard", "Cementerio Sangre Fría", "Cementerio Sangre Fria" },
            },
            {
                id = "IBT",
                short = "IBT",
                name = "Iceblood Tower",
                x = 0.505,
                y = 0.665,
                subzones = { "Iceblood Tower", "Torre Sangre Fría", "Torre Sangre Fria" },
            },
            {
                id = "TP",
                short = "TP",
                name = "Tower Point",
                x = 0.465,
                y = 0.725,
                subzones = { "Tower Point", "Punta de la Torre" },
            },
            {
                id = "FWGY",
                short = "FWGY",
                name = "Frostwolf Graveyard",
                x = 0.500,
                y = 0.785,
                subzones = { "Frostwolf Graveyard", "Cementerio Lobo Gélido", "Cementerio Lobo Gelido" },
            },
            {
                id = "FW",
                short = "FW Keep",
                name = "Frostwolf Keep",
                x = 0.490,
                y = 0.870,
                subzones = {
                    "Frostwolf Keep",
                    "Frostwolf Relief Hut",
                    "Bastión Lobo Gélido",
                    "Bastion Lobo Gelido",
                    "Refugio Lobo Gélido",
                    "Refugio Lobo Gelido",
                },
            },
        },
    },
}

-- Build fast lookup indexes
BG.BY_MAP_ID = {}
BG.BY_ALIAS = {}

for _, bgId in ipairs(BG.ORDER) do
    local bg = BG.DATA[bgId]
    if bg then
        if bg.uiMapID then
            BG.BY_MAP_ID[bg.uiMapID] = bg
        end
        if bg.aliases then
            for _, alias in ipairs(bg.aliases) do
                BG.BY_ALIAS[string.lower(alias)] = bg
            end
        end
        bg.zoneById = {}
        bg.subzoneLookup = {}
        for _, zone in ipairs(bg.zones) do
            bg.zoneById[zone.id] = zone
            if zone.subzones then
                for _, sz in ipairs(zone.subzones) do
                    bg.subzoneLookup[string.lower(sz)] = zone
                end
            end
        end
    end
end

function BG.GetById(bgId)
    return bgId and BG.DATA[bgId] or nil
end

function BG.GetZone(bg, zoneId)
    if not bg or not zoneId then
        return nil
    end
    return bg.zoneById[zoneId]
end

function BG.GetDefaultZone(bg)
    if not bg then
        return nil
    end
    return bg.zoneById[bg.defaultZoneId] or bg.zones[1]
end

function BG.GetZoneLabel(zone, useShort)
    if not zone then
        return ""
    end
    if useShort ~= false then
        return zone.short or zone.name or zone.id
    end
    return zone.name or zone.short or zone.id
end
