# Agent Instructions

See [README.md](README.md) for project overview, features, slash commands, and architecture.

## Core Rules
- Write all code, comments, commit messages, and documentation in English (localized UI strings live in `SentinelWarhorn/Locales.lua` with strict `esES`/`esMX` and `enUS` key parity).
- Battleground chat announcements must always remain in English regardless of the player's client locale.
- Never add a `Co-authored-by:` trailer or other co-author attribution to commit messages unless explicitly requested by the user.

## Validation & Deployment
- Run `python tools/check_addon.py` after any `.lua`, `.toc`, `Bindings.xml`, or locale change.
- Always deploy to WoW Forever with `powershell -ExecutionPolicy Bypass -File tools/deploy.ps1` immediately after edits pass `check_addon.py` (without waiting to be asked).
- Restart the WoW client whenever files are added/removed in `SentinelWarhorn/SentinelWarhorn.toc` or `SentinelWarhorn/Bindings.xml` changes; otherwise use `/reload`.

## Code & Architecture Conventions
- Every `.lua` file must start on line 1 with `local ADDON, ns = ...` and attach modules to `ns`.
- Save all files as UTF-8 without BOM.
- Use only ASCII and Latin-1 glyphs in `.lua` files; avoid unsupported Unicode symbols.
- Centralize colors, fonts, and `BackdropTemplate` helpers in `SentinelWarhorn/Theme.lua`.
- Never use `InterfaceOptions_AddCategory` without a `Settings.RegisterCanvasLayoutCategory` primary path.
- Guard `SendChatMessage` calls with `INSTANCE_CHAT` inside Battlegrounds (`BATTLEGROUND` is invalid in WoW Classic 1.15+/1.60.1).
- Guard keybinding modifications with `InCombatLockdown()`.

## Version Control & Git Guidelines
- **Commit Format**: `type: commit title` when no issue is related, or `type(#{ticket}): commit title` when linked to an issue (max 90 chars, description after two empty lines). Do not use `(NOTICKET)`.
- **Allowed Types**: `feat`, `fix`, `refactor`, `test`, `chore`, `ci`, `docs`, `security`.
- **Push After Commit**: Whenever creating a git commit requested or approved by the user, immediately run `git push` to sync with the remote branch (do not push unrequested WIP).
