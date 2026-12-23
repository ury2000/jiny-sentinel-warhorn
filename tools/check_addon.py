#!/usr/bin/env python3
"""Static validator for the SentinelWarhorn WoW Classic Forever addon."""

from __future__ import annotations

import pathlib
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET

ROOT = pathlib.Path(__file__).resolve().parent.parent
ADDON_DIR = ROOT / "SentinelWarhorn"
TOC_PATH = ADDON_DIR / "SentinelWarhorn.toc"
BINDINGS_PATH = ADDON_DIR / "Bindings.xml"


def check_toc(errors: list[str]) -> list[pathlib.Path]:
    if not TOC_PATH.exists():
        errors.append(f"Missing TOC file: {TOC_PATH}")
        return []

    raw = TOC_PATH.read_bytes()
    if raw.startswith(b"\xef\xbb\xbf"):
        errors.append("SentinelWarhorn.toc has UTF-8 BOM (must be UTF-8 without BOM)")

    lua_files: list[pathlib.Path] = []
    for line_no, line in enumerate(raw.decode("utf-8").splitlines(), start=1):
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue
        rel = stripped.replace("\\", "/")
        target = ADDON_DIR / rel
        if not target.exists():
            errors.append(f"SentinelWarhorn.toc:{line_no}: missing listed file '{stripped}'")
        elif target.suffix.lower() == ".lua":
            lua_files.append(target)

    listed = {p.resolve() for p in lua_files}
    for p in sorted(ADDON_DIR.rglob("*.lua")):
        if p.resolve() not in listed:
            errors.append(f"Orphan Lua file not listed in SentinelWarhorn.toc: {p.relative_to(ROOT)}")

    return lua_files


def check_bindings_xml(errors: list[str]) -> None:
    if not BINDINGS_PATH.exists():
        errors.append("Missing SentinelWarhorn/Bindings.xml")
        return

    raw = BINDINGS_PATH.read_bytes()
    if raw.startswith(b"\xef\xbb\xbf"):
        errors.append("Bindings.xml has UTF-8 BOM (must be UTF-8 without BOM)")

    try:
        root = ET.fromstring(raw.decode("utf-8"))
    except ET.ParseError as exc:
        errors.append(f"Bindings.xml: invalid XML ({exc})")
        return

    names = [el.attrib.get("name", "") for el in root.findall("Binding")]
    if not names:
        errors.append("Bindings.xml: no <Binding> entries found")

    # Verify matching BINDING_NAME_* declarations exist in Locales.lua
    loc_text = (ADDON_DIR / "Locales.lua").read_text(encoding="utf-8")
    for name in names:
        if not name:
            errors.append("Bindings.xml: <Binding> missing name attribute")
            continue
        expected = f"BINDING_NAME_{name}"
        if expected not in loc_text:
            errors.append(f"Locales.lua: missing global label {expected} for Bindings.xml")


def check_lua_file(path: pathlib.Path, errors: list[str], warnings: list[str]) -> None:
    rel = path.relative_to(ROOT)
    raw = path.read_bytes()
    if raw.startswith(b"\xef\xbb\xbf"):
        errors.append(f"{rel}: UTF-8 BOM detected")

    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError as exc:
        errors.append(f"{rel}: invalid UTF-8 ({exc})")
        return

    lines = text.splitlines()
    if not lines or lines[0].strip() != "local ADDON, ns = ...":
        errors.append(f"{rel}: line 1 must be 'local ADDON, ns = ...'")

    for idx, ch in enumerate(text):
        if ord(ch) > 0xFF:
            line_no = text.count("\n", 0, idx) + 1
            errors.append(f"{rel}:{line_no}: unsupported non-Latin-1 character U+{ord(ch):04X} ({ch!r})")
            break

    code_only = re.sub(r"--[^\n]*", "", text)

    if path.name == "ActionBar.lua" and "UIParent:IsShown()" not in code_only:
        errors.append(f"{rel}: missing UIParent:IsShown() guard on OnHide handler")

    # Guard against recursive local GetBindingText shadowing WoW global
    if re.search(r"\blocal\s+function\s+GetBindingText\b", code_only):
        errors.append(f"{rel}: local function GetBindingText shadows WoW global")

    luac = shutil.which("luac") or shutil.which("luac5.1") or shutil.which("luac54")
    if luac:
        proc = subprocess.run([luac, "-p", str(path)], capture_output=True, text=True)
        if proc.returncode != 0:
            errors.append(f"{rel}: syntax error from {luac}: {proc.stderr.strip()}")
    else:
        warnings.append("luac not installed; skipped compiler-level Lua syntax check (ran block-balance check)")
        no_str = re.sub(r'"(?:\\.|[^"\\])*"', '""', code_only)
        no_str = re.sub(r"'(?:\\.|[^'\\])*'", "''", no_str)
        no_str = re.sub(r"\[\[.*?\]\]", '""', no_str, flags=re.S)
        tokens = re.findall(r"(?<![\.\:])\b(function|if|for|while|repeat|do|end|until|elseif)\b", no_str)
        opens = 0
        closes = 0
        for i, tok in enumerate(tokens):
            if tok in ("function", "if", "for", "while", "repeat"):
                opens += 1
            elif tok == "do":
                prev_ok = False
                for j in range(i - 1, -1, -1):
                    if tokens[j] in ("for", "while"):
                        prev_ok = True
                        break
                    if tokens[j] in ("end", "function", "if", "repeat", "do"):
                        break
                if not prev_ok:
                    opens += 1
            elif tok in ("end", "until"):
                closes += 1
        if opens != closes:
            errors.append(f"{rel}: unbalanced Lua blocks (opens={opens}, closes={closes})")


def check_locale_parity(errors: list[str]) -> None:
    loc_path = ADDON_DIR / "Locales.lua"
    if not loc_path.exists():
        errors.append("Missing SentinelWarhorn/Locales.lua")
        return

    text = loc_path.read_text(encoding="utf-8")
    m_es = re.search(r"if\s+isES\s+then(.*?)^\s*else\s*$(.*?)^\s*end\s*$", text, flags=re.S | re.M)
    if not m_es:
        errors.append("Locales.lua: could not find 'if isES then ... else ... end' block")
        return

    es_keys = set(re.findall(r"^\s*L\.([A-Z0-9_]+)\s*=", m_es.group(1), flags=re.M))
    en_keys = set(re.findall(r"^\s*L\.([A-Z0-9_]+)\s*=", m_es.group(2), flags=re.M))

    missing_en = sorted(es_keys - en_keys)
    missing_es = sorted(en_keys - es_keys)
    if missing_en:
        errors.append(f"Locales.lua: keys missing in enUS branch: {', '.join(missing_en)}")
    if missing_es:
        errors.append(f"Locales.lua: keys missing in esES/esMX branch: {', '.join(missing_es)}")


def main() -> int:
    errors: list[str] = []
    warnings: list[str] = []

    lua_files = check_toc(errors)
    check_bindings_xml(errors)

    luac_warned = False
    for path in lua_files:
        before = len(warnings)
        check_lua_file(path, errors, warnings)
        if len(warnings) > before and luac_warned:
            warnings.pop()
        elif len(warnings) > before:
            luac_warned = True

    check_locale_parity(errors)

    for w in warnings:
        print(f"WARN: {w}")
    for e in errors:
        print(f"ERROR: {e}")

    if errors:
        print(f"\nFAILED with {len(errors)} error(s).")
        return 1

    print(f"OK: validated {len(lua_files)} Lua files, TOC load order, Bindings.xml, locale parity, and encoding.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
