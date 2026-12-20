#!/usr/bin/env python3
"""Fail-open PreToolUse хук для экономии квоты: блокирует мусор и чтение гигантов целиком."""

from __future__ import annotations

import json
import os
import sys
from pathlib import Path

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")

ROOT = Path(__file__).resolve().parent.parent
DISABLED_FLAG = ROOT / ".obi_cache" / "hooks.disabled"

EXCLUDED_DIRS = (
    "/.git/",
    "/.godot/",
    "/.obi_cache/",
    "/build/",
    "/export/",
    "/codebase_contexts/",
    "/audio/",
    "/custom_maps/",
    "/templates/",
    "/docs/archive/",
)

EXCLUDED_EXTS = {
    ".import", ".uid", ".png", ".jpg", ".jpeg", ".webp",
    ".wav", ".ogg", ".mp3", ".ttf", ".otf", ".exe", ".pck",
    ".zip", ".7z", ".obimap", ".obibp", ".obipack",
}

MAX_WHOLE_BYTES = 40_000


def _respond(obj: dict) -> None:
    print(json.dumps(obj, ensure_ascii=False))


def _run() -> None:
    if DISABLED_FLAG.exists():
        _respond({})
        return

    raw = sys.stdin.buffer.read().decode("utf-8", errors="replace").strip()
    if not raw:
        _respond({})
        return

    payload = json.loads(raw)
    args = (payload.get("toolCall") or {}).get("args") or {}
    path_str = args.get("Path") or args.get("AbsolutePath") or args.get("path") or args.get("file_path") or ""
    if not path_str:
        _respond({"decision": "allow"})
        return

    norm = "/" + path_str.replace("\\", "/").lstrip("/")
    low = norm.lower()
    if any(seg in low for seg in EXCLUDED_DIRS) or Path(low).suffix in EXCLUDED_EXTS:
        _respond({
            "decision": "deny",
            "reason": "Файл в списке исключений (экономия квоты). Открывай только при прямой задаче пользователя.",
        })
        return

    p = Path(path_str)
    if not p.is_absolute():
        p = ROOT / path_str

    start_line = args.get("StartLine") if args.get("StartLine") is not None else args.get("start_line")
    end_line = args.get("EndLine") if args.get("EndLine") is not None else args.get("end_line")
    if start_line is None and end_line is None and p.is_file() and os.path.getsize(p) > MAX_WHOLE_BYTES:
        rel = p.name
        try:
            rel = p.resolve().relative_to(ROOT).as_posix()
        except Exception:
            pass
        _respond({
            "decision": "deny",
            "reason": f"Файл >40 КБ нельзя читать целиком. Сначала найди нужную функцию через: py -3 -X utf8 tools/obi.py outline {rel} (или sym/refs), затем читай через read_file с StartLine и EndLine.",
        })
        return

    _respond({"decision": "allow"})


def main() -> None:
    try:
        _run()
    except BaseException:
        _respond({})


if __name__ == "__main__":
    main()
