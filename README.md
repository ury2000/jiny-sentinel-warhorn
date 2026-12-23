# Sentinel Warhorn (WoW Classic Forever)

Compact, draggable Battleground callout addon for **World of Warcraft: Classic Forever** (`Interface: 16001`).
Announces incoming enemies and clear status **always in English** using one-click action buttons or customizable keybindings.

## Supported Battlegrounds

| Battleground | `uiMapID` | Zones / Bases |
| :--- | :---: | :--- |
| **Arathi Basin** | `1461` | `ST`, `LM`, `BS`, `GM`, `Farm` |
| **Warsong Gulch** | `1460` | `Ally Base`, `Ally Roof`, `Ally Tun`, `Ally Ramp`, `Mid`, `Horde Ramp`, `Horde Tun`, `Horde Base`, `Ally Flag`, `Horde Flag`, `EFC` |
| **Darkspear Islands** (*Islas Lanza Negra*) | `2524` | `SC` (Shipwreck Cove), `AT` (Abandoned Tower), `Camp` (The Camp), `Ruins` (The Ruins), `Flag` (Darkspear Flag) |
| **Alterac Valley** | `1459` | `DB`, `SPGY`, `IWB`, `SHGY`, `SHB`, `SFGY`, `IBG`, `IBGY`, `IBT`, `TP`, `FWGY`, `FW Keep` |

## Features

- **English-only chat callouts** regardless of client locale (`enUS`, `esES`, `esMX`).
- **Auto-detected player base/zone**: checks named subzones first (English & Spanish aliases) and falls back to nearest map coordinate centroid via `C_Map.GetPlayerMapPosition`.
- **Override dropdown for calling other bases**: standing at `LM` and see 3 heading to `ST`? Open the zone dropdown, select `ST`, click `[3]` (or press your keybind), and optionally auto-reset back to `AUTO`.
- **Draggable compact action bar**: `[Grip] [Zone Dropdown v] | [1] [2] [3] [+] [CLR]`.
- **Customizable templates** in `Options -> AddOns -> Sentinel Warhorn`:
  - Standard preset: `{zone} inc +{count} enemies`, `{zone} +BIG Inc`, `{zone} clear`
  - Short preset: `{zone} inc +{count}`, `{zone} +BIG Inc`, `{zone} clear`
- **Native & in-panel keybindings** (`Bindings.xml` + quick rebind buttons in Options -> AddOns -> Sentinel Warhorn):
  - `+1`, `+2`, `+3`, `+BIG Inc`, `Clear`, `Cycle BG zone`, `Reset to AUTO`, `Toggle bar`.
- **Smart channel routing**: defaults to `INSTANCE_CHAT` inside Battlegrounds, `RAID` in raids, `PARTY` in parties, and local chat preview when solo.

## Slash Commands

- `/sw` or `/warhorn` - Toggle the action bar
- `/sw config` - Open `Options -> AddOns -> Sentinel Warhorn`
- `/sw lock` - Lock / unlock dragging
- `/sw preview` - Toggle preview bar outside Battlegrounds
- `/sw auto` - Reset pinned target zone back to AUTO player position
- `/sw reset` - Reset bar position to default
- `/sw coords` - Print current BG, `uiMapID`, coordinates, subzone, and detected base

## Architecture

```text
SentinelWarhorn/
  SentinelWarhorn.toc
  Bindings.xml
  Locales.lua             -- UI strings (esES/esMX & enUS parity) + binding labels
  Theme.lua               -- JINY Suite dark theme & BackdropTemplate helpers
  Data/Battlegrounds.lua  -- WoW Classic Forever BG metadata, coords, EN/ES subzones
  Engine/Locator.lua      -- BG & base detection + manual override state
  Engine/Announcer.lua    -- English template formatting, cooldown, INSTANCE_CHAT routing
  UI/ActionBar.lua        -- Draggable HUD bar + pooled zone picker dropdown
  UI/OptionsPanel.lua     -- Options -> AddOns panel + live template preview + keybinder
  Core.lua                -- SavedVariables, events, ticker, slash commands, global hooks
tools/
  check_addon.py          -- Static validator (TOC, XML, encoding, locale parity, blocks)
  deploy.ps1              -- Mirrors SentinelWarhorn/ to WoW _forever_\Interface\AddOns\SentinelWarhorn
```

## Validation & Deployment

```powershell
python tools/check_addon.py
powershell -ExecutionPolicy Bypass -File tools/deploy.ps1 -DryRun
powershell -ExecutionPolicy Bypass -File tools/deploy.ps1
```

## CurseForge Release

- **Manual zip**:
  ```powershell
  powershell -ExecutionPolicy Bypass -File tools/package.ps1
  ```
  Produces `dist/SentinelWarhorn-<version>.zip` with `SentinelWarhorn/` at the archive root.
- **Automated (GitHub Actions)**:
  1. Create the project on CurseForge and uncomment `## X-Curse-Project-ID:` in `SentinelWarhorn/SentinelWarhorn.toc`.
  2. Add your CurseForge API token as GitHub repository secret `CF_API_KEY`.
  3. Push a version tag (`git tag -a v1.0.1 -m "Release v1.0.1"; git push origin v1.0.1`).
