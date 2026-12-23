# Sentinel Warhorn

Compact, draggable Battleground callout addon for **World of Warcraft: Classic Forever** (`Interface: 16001`).
Announces incoming enemies and base status **always in English** via one-click buttons or keybindings.

## Supported Battlegrounds

- **Arathi Basin** (`ST`, `LM`, `BS`, `GM`, `Farm`)
- **Warsong Gulch** (`Ally Base`, `Ally Roof`, `Ally Tun`, `Ally Ramp`, `Mid`, `Horde Ramp`, `Horde Tun`, `Horde Base`, `Ally Flag`, `Horde Flag`, `EFC`)
- **Darkspear Islands** (`SC`, `AT`, `Camp`, `Ruins`, `Flag`)
- **Alterac Valley** (`DB`, `SPGY`, `IWB`, `SHGY`, `SHB`, `SFGY`, `IBG`, `IBGY`, `IBT`, `TP`, `FWGY`, `FW Keep`)

## Features

- **English-only callouts** regardless of client locale (`enUS`, `esES`, `esMX`).
- **Auto-detected base/zone** from subzone name or nearest map coordinates.
- **Compact, draggable action bar** with combat-aware **Help** buttons and anti-spam cooldown.
- **Customizable message templates** (Standard and Short presets) in `Options -> AddOns -> Sentinel Warhorn`.
- **Native & in-panel keybindings** for `+1`, `+2`, `+3`, `+BIG Inc`, `Safe`, and toggle bar.
- **Smart channel routing** (`INSTANCE_CHAT` in BGs, `RAID`, `PARTY`, or local preview when solo).

## Installation

1. Download the latest release or clone this repository.
2. Copy the `SentinelWarhorn` folder into your WoW AddOns directory (e.g. `World of Warcraft\_forever_\Interface\AddOns\SentinelWarhorn`).
3. Restart WoW (or run `/reload` if updating).

## Slash Commands

- `/warhorn` or `/sw` - Toggle the action bar
- `/warhorn config` - Open `Options -> AddOns -> Sentinel Warhorn`
- `/warhorn lock` - Lock / unlock dragging
- `/warhorn preview` - Toggle preview bar outside Battlegrounds
- `/warhorn auto` - Reset pinned target zone to auto-detection
- `/warhorn reset` - Reset bar position to default
- `/warhorn coords` - Print current BG, `uiMapID`, coordinates, subzone, and detected base
