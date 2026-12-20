#!/usr/bin/env python3
"""obi.py — быстрый локальный навигатор, статлинт и тест-раннер для obi94 (Godot 4.7)."""

from __future__ import annotations

import argparse
import glob
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from typing import Any

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")
if hasattr(sys.stderr, "reconfigure"):
    sys.stderr.reconfigure(encoding="utf-8", errors="replace")

ROOT = Path(__file__).resolve().parent.parent
CACHE_DIR = ROOT / ".obi_cache"
INDEX_PATH = CACHE_DIR / "index.json"
GODOT_CACHE_PATH = CACHE_DIR / "godot_bin.txt"
TIMINGS_PATH = CACHE_DIR / "test_timings.json"
INDEX_VERSION = 1

EXCLUDED_DIRS = {
    ".git",
    ".godot",
    ".obi_cache",
    "build",
    "export",
    "codebase_contexts",
    "audio",
    "custom_maps",
    "templates",
    "addons",
    "export_templates",
}

EXCLUDED_REL_PREFIXES = ("docs/archive/",)

EDITOR_CHAIN = [
    "scripts/maps/editor/editor_base.gd",
    "scripts/maps/editor/editor_sel.gd",
    "scripts/maps/editor/editor_layers.gd",
    "scripts/maps/editor/editor_tpl.gd",
    "scripts/maps/editor/editor_ui_misc.gd",
    "scripts/maps/editor/editor_giz.gd",
    "scripts/maps/editor/editor_xf.gd",
    "scripts/maps/editor/editor_ui_build.gd",
    "scripts/maps/map_editor.gd",
]
EDITOR_SET = set(EDITOR_CHAIN)

RE_CLASS_NAME = re.compile(r"^class_name\s+([A-Za-z_]\w*)")
RE_EXTENDS = re.compile(r"^extends\s+([^\s#]+)")
RE_SIGNAL = re.compile(r"^signal\s+([A-Za-z_]\w*)([^\r\n#]*)")
RE_CONST = re.compile(r"^const\s+([A-Za-z_]\w*)([^\r\n#]*)")
RE_TOP_VAR = re.compile(
    r"^(?:@(?:export\w*|onready)\s+)*var\s+([A-Za-z_]\w*)"
)
RE_FUNC = re.compile(
    r"^(?:@rpc\([^\)]*\)\s+)?(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(([^)]*)\)(?:\s*->\s*([^\s:]+))?"
)
RE_RPC_INLINE = re.compile(r"^@rpc\b")
RE_EXPORT_INLINE = re.compile(r"^@export\w*\b")
RE_PRELOAD = re.compile(r'(?:preload|load)\(\s*"(res://[^"]+)"\s*\)')
RE_GROUP = re.compile(r'add_to_group\(\s*"([^"]+)"')

RE_EXT_RES = re.compile(r'^\[ext_resource\s+([^\]]+)\]')
RE_NODE = re.compile(r'^\[node\s+([^\]]+)\]')
RE_CONN = re.compile(r'^\[connection\s+([^\]]+)\]')
RE_KV = re.compile(r'(\w+)=("[^"]*"|[^\s\]]+)')

RE_LEGACY_YIELD = re.compile(r"\byield\s*\(")
RE_LEGACY_ONREADY = re.compile(r"^onready\s+var\b")
RE_LEGACY_EXPORT = re.compile(r"^export\s*(?:\(|var\b)")
RE_HOT_CALL = re.compile(r"\b(?:get_node|get_node_or_null|find_child|get_nodes_in_group)\s*\(")


def _norm_rel(path: Path) -> str:
    return path.relative_to(ROOT).as_posix()


def _is_excluded_dir(rel_dir: str) -> bool:
    if not rel_dir or rel_dir == ".":
        return False
    parts = rel_dir.split("/")
    if parts[0] in EXCLUDED_DIRS:
        return True
    rel_slash = rel_dir.rstrip("/") + "/"
    return any(rel_slash.startswith(p) for p in EXCLUDED_REL_PREFIXES)


def _iter_source_files() -> list[Path]:
    result: list[Path] = []
    for dirpath, dirnames, filenames in os.walk(ROOT):
        rel_dir = Path(dirpath).relative_to(ROOT).as_posix()
        if rel_dir == ".":
            rel_dir = ""
        # Фильтруем каталоги на месте, чтобы не обходить мусор
        kept: list[str] = []
        for d in dirnames:
            sub_rel = f"{rel_dir}/{d}" if rel_dir else d
            if not _is_excluded_dir(sub_rel):
                kept.append(d)
        dirnames[:] = kept
        for fn in filenames:
            if fn.endswith(".gd") or fn.endswith(".tscn"):
                result.append(Path(dirpath) / fn)
    return result


def _parse_gd(path: Path) -> dict[str, Any]:
    text = path.read_text(encoding="utf-8", errors="replace")
    lines = text.splitlines()
    class_name = ""
    extends = ""
    signals: list[dict[str, Any]] = []
    rpcs: list[dict[str, Any]] = []
    exports: list[dict[str, Any]] = []
    consts: list[dict[str, Any]] = []
    top_vars: list[dict[str, Any]] = []
    funcs: list[dict[str, Any]] = []
    preloads: list[str] = []
    groups: list[str] = []
    first_func_line: int | None = None
    vars_after_func: list[dict[str, Any]] = []

    pending_rpc = False
    for idx, line in enumerate(lines, start=1):
        stripped = line.strip()
        if not stripped or stripped.startswith("#"):
            continue

        for m in RE_PRELOAD.finditer(line):
            p = m.group(1)
            if p not in preloads:
                preloads.append(p)
        for m in RE_GROUP.finditer(line):
            g = m.group(1)
            if g not in groups:
                groups.append(g)

        # Нас интересуют только верхнеуровневые объявления (без отступа)
        if line[0] in (" ", "\t"):
            continue

        if RE_RPC_INLINE.match(line):
            pending_rpc = True
            if "func " not in line:
                continue

        if not class_name:
            m = RE_CLASS_NAME.match(line)
            if m:
                class_name = m.group(1)
                continue
        if not extends:
            m = RE_EXTENDS.match(line)
            if m:
                extends = m.group(1)
                continue

        m = RE_SIGNAL.match(line)
        if m:
            signals.append({"name": m.group(1), "line": idx, "sig": f"signal {m.group(1)}{m.group(2).strip()}"})
            continue

        m = RE_CONST.match(line)
        if m:
            consts.append({"name": m.group(1), "line": idx, "sig": line.strip()[:100]})
            continue

        m = RE_FUNC.match(line)
        if m:
            fname = m.group(1)
            params = " ".join(m.group(2).split())
            ret = f" -> {m.group(3)}" if m.group(3) else ""
            sig = f"func {fname}({params}){ret}"
            if first_func_line is None:
                first_func_line = idx
            if pending_rpc or RE_RPC_INLINE.match(line):
                rpcs.append({"name": fname, "line": idx})
            pending_rpc = False
            funcs.append({"name": fname, "sig": sig, "start": idx, "end": len(lines)})
            continue

        pending_rpc = False
        if RE_EXPORT_INLINE.match(line):
            m_var = RE_TOP_VAR.match(line)
            if m_var:
                exports.append({"name": m_var.group(1), "line": idx})
        m_var = RE_TOP_VAR.match(line)
        if m_var:
            entry = {"name": m_var.group(1), "line": idx}
            top_vars.append(entry)
            if first_func_line is not None:
                vars_after_func.append(entry)

    # Уточняем end каждой функции до следующей функции (без пустых строк на хвосте)
    for i in range(len(funcs)):
        raw_end = funcs[i + 1]["start"] - 1 if i + 1 < len(funcs) else len(lines)
        while raw_end > funcs[i]["start"] and not lines[raw_end - 1].strip():
            raw_end -= 1
        funcs[i]["end"] = raw_end

    return {
        "kind": "gd",
        "lines": len(lines),
        "class_name": class_name,
        "extends": extends,
        "signals": signals,
        "rpcs": rpcs,
        "exports": exports,
        "consts": consts,
        "vars": top_vars,
        "funcs": funcs,
        "preloads": preloads,
        "groups": groups,
        "first_func_line": first_func_line,
        "vars_after_func": vars_after_func,
    }


def _parse_kv_attrs(blob: str) -> dict[str, str]:
    out: dict[str, str] = {}
    for m in RE_KV.finditer(blob):
        k = m.group(1)
        v = m.group(2)
        if len(v) >= 2 and v[0] == '"' and v[-1] == '"':
            v = v[1:-1]
        out[k] = v
    return out


def _parse_tscn(path: Path) -> dict[str, Any]:
    text = path.read_text(encoding="utf-8", errors="replace")
    lines = text.splitlines()
    ext_res: dict[str, str] = {}
    nodes: list[dict[str, Any]] = []
    connections: list[dict[str, Any]] = []
    cur_node: dict[str, Any] | None = None

    for line in lines:
        s = line.strip()
        m = RE_EXT_RES.match(s)
        if m:
            cur_node = None
            attrs = _parse_kv_attrs(m.group(1))
            if "id" in attrs and "path" in attrs:
                ext_res[attrs["id"]] = attrs["path"]
            continue

        m = RE_NODE.match(s)
        if m:
            attrs = _parse_kv_attrs(m.group(1))
            name = attrs.get("name", "")
            parent = attrs.get("parent", "")
            if "parent" not in attrs:
                node_path = "."
            elif parent == ".":
                node_path = name
            else:
                node_path = f"{parent}/{name}"
            groups_raw = attrs.get("groups", "")
            groups = re.findall(r'"([^"]+)"', groups_raw) if groups_raw else []
            cur_node = {
                "name": name,
                "path": node_path,
                "type": attrs.get("type", attrs.get("instance", "")),
                "script": "",
                "groups": groups,
            }
            if cur_node["type"].startswith("ExtResource("):
                rid = re.search(r'"([^"]+)"', cur_node["type"])
                if rid and rid.group(1) in ext_res:
                    cur_node["type"] = f"instance:{ext_res[rid.group(1)]}"
            nodes.append(cur_node)
            continue

        m = RE_CONN.match(s)
        if m:
            cur_node = None
            attrs = _parse_kv_attrs(m.group(1))
            connections.append(
                {
                    "signal": attrs.get("signal", ""),
                    "from": attrs.get("from", ""),
                    "to": attrs.get("to", ""),
                    "method": attrs.get("method", ""),
                }
            )
            continue

        if s.startswith("["):
            cur_node = None
            continue

        if cur_node is not None and s.startswith("script ="):
            rid = re.search(r'ExtResource\(\s*"([^"]+)"\s*\)', s)
            if rid and rid.group(1) in ext_res:
                cur_node["script"] = ext_res[rid.group(1)]

    return {
        "kind": "tscn",
        "lines": len(lines),
        "nodes": nodes,
        "connections": connections,
    }


def _load_or_update_index(force: bool = False) -> dict[str, Any]:
    data: dict[str, Any] = {"version": INDEX_VERSION, "files": {}}
    if not force and INDEX_PATH.exists():
        try:
            loaded = json.loads(INDEX_PATH.read_text(encoding="utf-8"))
            if loaded.get("version") == INDEX_VERSION and isinstance(loaded.get("files"), dict):
                data = loaded
        except Exception:
            data = {"version": INDEX_VERSION, "files": {}}

    old_files: dict[str, Any] = data["files"]
    new_files: dict[str, Any] = {}
    changed = False

    for path in _iter_source_files():
        rel = _norm_rel(path)
        st = path.stat()
        prev = old_files.get(rel)
        if (
            prev is not None
            and prev.get("mtime_ns") == st.st_mtime_ns
            and prev.get("size") == st.st_size
        ):
            new_files[rel] = prev
            continue

        parsed = _parse_gd(path) if rel.endswith(".gd") else _parse_tscn(path)
        parsed["mtime_ns"] = st.st_mtime_ns
        parsed["size"] = st.st_size
        new_files[rel] = parsed
        changed = True

    if len(new_files) != len(old_files):
        changed = True

    if changed or not INDEX_PATH.exists():
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        data["files"] = new_files
        INDEX_PATH.write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")

    return data


def _resolve_rel(file_arg: str, files_map: dict[str, Any]) -> str | None:
    norm = file_arg.replace("\\", "/").lstrip("./")
    if norm.startswith("res://"):
        norm = norm[6:]
    if norm in files_map:
        return norm
    matches = [k for k in files_map if k.endswith("/" + norm) or Path(k).name == norm]
    if len(matches) == 1:
        return matches[0]
    if matches:
        # Предпочитаем точное совпадение суффикса
        return sorted(matches, key=len)[0]
    return None


def _find_godot() -> Path | None:
    env_bin = os.environ.get("OBI_GODOT_BIN", "").strip()
    if env_bin and Path(env_bin).is_file():
        return Path(env_bin)

    if GODOT_CACHE_PATH.exists():
        cached = GODOT_CACHE_PATH.read_text(encoding="utf-8", errors="replace").strip()
        if cached and Path(cached).is_file():
            return Path(cached)

    candidates: list[Path] = []
    patterns = [
        r"F:\*\Godot\Godot*console.exe",
        r"F:\Godot\Godot*console.exe",
        r"C:\Program Files*\Godot*\Godot*console.exe",
        r"C:\Godot\Godot*console.exe",
        r"D:\Godot\Godot*console.exe",
        r"E:\Godot\Godot*console.exe",
    ]
    for pat in patterns:
        for hit in glob.glob(pat):
            p = Path(hit)
            if p.is_file():
                candidates.append(p)

    which_g = shutil.which("godot")
    if which_g and which_g.lower().endswith(".exe") and Path(which_g).is_file():
        candidates.append(Path(which_g))

    if not candidates:
        return None

    candidates.sort(key=lambda p: p.stat().st_mtime, reverse=True)
    best = candidates[0]
    CACHE_DIR.mkdir(parents=True, exist_ok=True)
    GODOT_CACHE_PATH.write_text(str(best), encoding="utf-8")
    return best


def _git_changed_gd() -> list[str]:
    try:
        proc = subprocess.run(
            ["git", "status", "--porcelain"],
            cwd=str(ROOT),
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=10,
        )
    except Exception:
        return []
    out: list[str] = []
    for raw in proc.stdout.splitlines():
        if len(raw) < 4:
            continue
        code = raw[:2]
        if "D" in code:
            continue
        path_part = raw[3:].strip()
        if " -> " in path_part:
            path_part = path_part.split(" -> ", 1)[1].strip()
        path_part = path_part.strip('"').replace("\\", "/")
        if not path_part.endswith(".gd"):
            continue
        if path_part.startswith(("docs/", "addons/", "docs/archive/")):
            continue
        if (ROOT / path_part).is_file():
            out.append(path_part)
    return out


def cmd_outline(args: argparse.Namespace) -> int:
    idx = _load_or_update_index()
    files = idx["files"]
    rel = _resolve_rel(args.file, files)
    if not rel or files[rel]["kind"] != "gd":
        print(f"Файл не найден в индексе .gd: {args.file}")
        return 1

    info = files[rel]
    kb = info["size"] / 1024.0
    head = f"{rel} ({info['lines']} строк, {kb:.1f} КБ)"
    if info["class_name"]:
        head += f" | class_name {info['class_name']}"
    if info["extends"]:
        head += f" | extends {info['extends']}"
    print(head)

    flt = (args.filter or "").lower()
    if info["signals"] and not flt:
        sigs = ", ".join(f"{s['name']}@L{s['line']}" for s in info["signals"][:12])
        extra = f" (+{len(info['signals']) - 12})" if len(info["signals"]) > 12 else ""
        print(f"Signals: {sigs}{extra}")
    if rel.endswith("editor_base.gd") and info["vars_after_func"]:
        bad = ", ".join(f"{v['name']}@L{v['line']}" for v in info["vars_after_func"])
        print(f"WARN var after func: {bad}")

    funcs = info["funcs"]
    if flt:
        funcs = [f for f in funcs if flt in f["name"].lower() or flt in f["sig"].lower()]

    limit = None if args.all else 120
    shown = funcs if limit is None else funcs[:limit]
    for f in shown:
        print(f"  L{f['start']}-{f['end']}  {f['sig']}")
    if limit is not None and len(funcs) > limit:
        print(f"... показано {limit} из {len(funcs)} функций (добавь фильтр или --all)")
    return 0


def cmd_sym(args: argparse.Namespace) -> int:
    idx = _load_or_update_index()
    q = args.query.lower()
    hits: list[str] = []
    for rel, info in sorted(idx["files"].items()):
        if info["kind"] != "gd":
            continue
        if info["class_name"] and q in info["class_name"].lower():
            hits.append(f"{rel}:1  class_name {info['class_name']}")
        for s in info["signals"]:
            if q in s["name"].lower():
                hits.append(f"{rel}:L{s['line']}  {s['sig']}")
        for c in info["consts"]:
            if q in c["name"].lower():
                hits.append(f"{rel}:L{c['line']}  {c['sig']}")
        for f in info["funcs"]:
            if q in f["name"].lower():
                hits.append(f"{rel}:L{f['start']}-{f['end']}  {f['sig']}")
    for line in hits[:40]:
        print(line)
    if len(hits) > 40:
        print(f"... и ещё {len(hits) - 40} совпадений")
    if not hits:
        print(f"Совпадений не найдено: {args.query}")
    return 0


def cmd_refs(args: argparse.Namespace) -> int:
    idx = _load_or_update_index()
    q = args.query
    q_low = q.lower()
    zone = (args.zone or "").replace("\\", "/").lstrip("./")
    limit = args.limit
    hits: list[str] = []
    total = 0

    for rel in sorted(idx["files"].keys()):
        if zone and not rel.startswith(zone):
            continue
        p = ROOT / rel
        try:
            lines = p.read_text(encoding="utf-8", errors="replace").splitlines()
        except Exception:
            continue
        for ln, text in enumerate(lines, start=1):
            if q_low in text.lower():
                total += 1
                if len(hits) < limit:
                    snippet = text.strip()
                    if len(snippet) > 140:
                        snippet = snippet[:137] + "..."
                    hits.append(f"{rel}:{ln}: {snippet}")

    for h in hits:
        print(h)
    if total > len(hits):
        print(f"... и ещё {total - len(hits)} совпадений (всего {total})")
    elif total == 0:
        print(f"Ссылки не найдены: {q}")
    return 0


def cmd_editor_chain(args: argparse.Namespace) -> int:
    idx = _load_or_update_index()
    files = idx["files"]
    q = (args.query or "").lower()
    print("Цепочка редактора (9 слоёв):")
    for i, rel in enumerate(EDITOR_CHAIN, start=1):
        info = files.get(rel)
        if not info:
            print(f"  {i}. {rel} [ОТСУТСТВУЕТ]")
            continue
        extra = ""
        if rel.endswith("editor_base.gd"):
            bad = info["vars_after_func"]
            extra = f" | var-order: {'OK' if not bad else 'FAIL ' + str(bad)}"
        print(f"  {i}. {rel} ({info['lines']} строк, {len(info['funcs'])} func){extra}")

    if q:
        print(f"\nСовпадения по '{args.query}':")
        found = 0
        for rel in EDITOR_CHAIN:
            info = files.get(rel)
            if not info:
                continue
            for v in info["vars"]:
                if q in v["name"].lower():
                    print(f"  {rel}:L{v['line']}  var {v['name']}")
                    found += 1
            for f in info["funcs"]:
                if q in f["name"].lower():
                    print(f"  {rel}:L{f['start']}-{f['end']}  {f['sig']}")
                    found += 1
        if not found:
            print("  (ничего не найдено)")
    return 0


def cmd_scene(args: argparse.Namespace) -> int:
    idx = _load_or_update_index()
    rel = _resolve_rel(args.file, idx["files"])
    if not rel or idx["files"][rel]["kind"] != "tscn":
        print(f"Сцена .tscn не найдена: {args.file}")
        return 1
    info = idx["files"][rel]
    print(f"{rel} ({len(info['nodes'])} нод, {len(info['connections'])} связей):")
    for n in info["nodes"][:80]:
        parts = [f"  ${n['path']}"]
        if n["type"]:
            parts.append(f"[{n['type']}]")
        if n["script"]:
            parts.append(f"script={n['script']}")
        if n["groups"]:
            parts.append(f"groups={','.join(n['groups'])}")
        print(" ".join(parts))
    if len(info["nodes"]) > 80:
        print(f"  ... и ещё {len(info['nodes']) - 80} нод")
    if info["connections"]:
        print("Connections:")
        for c in info["connections"][:30]:
            print(f"  {c['from']}.{c['signal']} -> {c['to']}.{c['method']}()")
    return 0


def _static_lint(rel_list: list[str], idx: dict[str, Any]) -> tuple[list[str], list[str]]:
    errors: list[str] = []
    warnings: list[str] = []
    files = idx["files"]

    for rel in rel_list:
        p = ROOT / rel
        if not p.is_file():
            continue
        lines = p.read_text(encoding="utf-8", errors="replace").splitlines()
        in_physics = False
        for ln, line in enumerate(lines, start=1):
            stripped = line.strip()
            if not stripped or stripped.startswith("#"):
                continue
            if line[0] not in (" ", "\t"):
                in_physics = stripped.startswith("func _physics_process(")
            if RE_LEGACY_YIELD.search(line) and not stripped.startswith("#"):
                errors.append(f"{rel}:{ln}: legacy Godot 3 yield()")
            if RE_LEGACY_ONREADY.match(line):
                errors.append(f"{rel}:{ln}: legacy Godot 3 'onready var' (нужно @onready)")
            if RE_LEGACY_EXPORT.match(line):
                errors.append(f"{rel}:{ln}: legacy Godot 3 'export' (нужно @export)")
            if in_physics and RE_HOT_CALL.search(line):
                warnings.append(f"{rel}:{ln}: вызов get_node/find_child/get_nodes_in_group внутри _physics_process")

        if rel.endswith("editor_base.gd") and rel in files:
            for v in files[rel]["vars_after_func"]:
                errors.append(f"{rel}:{v['line']}: var '{v['name']}' объявлена после первой func")

    return errors, warnings


def _compress_godot_log(raw: str, max_lines: int = 22) -> list[str]:
    keep: list[str] = []
    lines = raw.splitlines()
    for i, line in enumerate(lines):
        low = line.lower()
        if (
            "script error" in low
            or "parse error" in low
            or line.startswith("ERROR:")
            or line.startswith("FAIL:")
            or line.startswith("SUMMARY:")
            or line.startswith("OK:")
            or "at: " in low
            or "❌" in line
        ):
            keep.append(line.strip())
    if not keep and lines:
        keep = [l.strip() for l in lines[-10:] if l.strip()]
    return keep[:max_lines]


def _make_isolated_godot_env(sandbox_dir: Path) -> dict[str, str]:
    sandbox_dir.mkdir(parents=True, exist_ok=True)
    env = os.environ.copy()
    env["APPDATA"] = str(sandbox_dir)
    env["XDG_DATA_HOME"] = str(sandbox_dir / "xdg_data")
    env["XDG_CONFIG_HOME"] = str(sandbox_dir / "xdg_config")
    env["OBI_ISOLATED_USERDATA"] = "1"
    return env


def cmd_check(args: argparse.Namespace) -> int:
    idx = _load_or_update_index()
    targets: list[str] = []

    if args.changed or not args.files:
        targets = _git_changed_gd()
    else:
        for f in args.files:
            rel = _resolve_rel(f, idx["files"])
            if rel and rel.endswith(".gd"):
                targets.append(rel)
            else:
                norm = f.replace("\\", "/").lstrip("./")
                if norm.startswith("res://"):
                    norm = norm[6:]
                if (ROOT / norm).is_file():
                    targets.append(norm)
                else:
                    print(f"FAIL: файл не найден: {f}")
                    return 1

    # Дедупликация + расширение цепочки редактора
    seen: set[str] = set()
    ordered: list[str] = []
    for t in targets:
        if t not in seen:
            seen.add(t)
            ordered.append(t)
    if any(t in EDITOR_SET for t in ordered):
        for ec in EDITOR_CHAIN:
            if ec not in seen:
                seen.add(ec)
                ordered.append(ec)

    if not ordered:
        print("OK: нет изменённых .gd для проверки")
        return 0

    lint_err, lint_warn = _static_lint(ordered, idx)
    for w in lint_warn[:5]:
        print(f"WARN: {w}")
    if lint_err:
        for e in lint_err[:15]:
            print(f"LINT FAIL: {e}")
        return 1

    godot = _find_godot()
    if not godot:
        print("FAIL: Godot*console.exe не найден (задай OBI_GODOT_BIN)")
        return 1

    res_args = [f"res://{t}" for t in ordered]
    cmd = [
        str(godot),
        "--headless",
        "--path",
        str(ROOT),
        "-s",
        "res://tools/obi_check.gd",
        "--",
        *res_args,
    ]
    t0 = time.perf_counter()
    try:
        with tempfile.TemporaryDirectory(prefix="obi_check_sandbox_") as tmp_dir:
            proc = subprocess.run(
                cmd,
                cwd=str(ROOT),
                env=_make_isolated_godot_env(Path(tmp_dir)),
                capture_output=True,
                text=True,
                encoding="utf-8",
                errors="replace",
                timeout=30,
            )
    except subprocess.TimeoutExpired:
        print("FAIL: Godot check timeout (30s)")
        return 1

    dt = time.perf_counter() - t0
    combined = (proc.stdout or "") + "\n" + (proc.stderr or "")
    if proc.returncode == 0 and "FAIL:" not in combined and "SCRIPT ERROR" not in combined:
        print(f"OK: {len(ordered)} scripts compiled cleanly ({dt:.2f}s)")
        return 0

    print(f"FAIL: check ({dt:.2f}s, exit={proc.returncode})")
    for line in _compress_godot_log(combined, max_lines=20):
        print(f"  {line}")
    return 1


def _is_diag_test(rel: str) -> bool:
    name = Path(rel).name
    if name.startswith(("test_inspect_", "test_reproduce_", "test_run_")):
        return True
    p = ROOT / rel
    try:
        txt = p.read_text(encoding="utf-8", errors="replace")
    except Exception:
        return False
    if "[ОТЛОЖЕНО]" in txt:
        return True
    has_check = any(tok in txt for tok in ("assert", "printerr", "quit(1)", "FAIL"))
    return not has_check


def _select_tests_for_files(idx: dict[str, Any], rel_files: list[str]) -> list[str]:
    files = idx["files"]
    all_tests = sorted(
        rel for rel in files
        if rel.startswith("tests/test_") and rel.endswith(".gd")
    )
    normalized: list[str] = []
    for rf in rel_files:
        s = rf.strip().replace("\\", "/")
        if s.startswith("res://"):
            s = s[len("res://"):]
        if s:
            normalized.append(s)
    if not normalized:
        return []

    selected: set[str] = set()
    for ch in normalized:
        if ch.startswith("tests/test_") and ch.endswith(".gd"):
            selected.add(ch)
            continue
        if ch in EDITOR_SET:
            selected.add("tests/test_editor_scripts_compile.gd")
        res_ch = f"res://{ch}"
        stem = Path(ch).stem.lower()
        tokens = [t for t in stem.split("_") if len(t) >= 4 and t not in ("script", "model", "test", "editor", "service")]
        for t in all_tests:
            t_info = files[t]
            if res_ch in t_info.get("preloads", []):
                selected.add(t)
                continue
            t_name = Path(t).stem.lower()
            if stem in t_name or any(tok in t_name for tok in tokens):
                selected.add(t)

    return sorted(t for t in selected if not _is_diag_test(t))


def _select_changed_tests(idx: dict[str, Any]) -> list[str]:
    return _select_tests_for_files(idx, _git_changed_gd())


def _force_kill_process_tree(pid: int) -> None:
    if pid <= 0:
        return
    if os.name == "nt":
        try:
            subprocess.run(
                ["taskkill", "/PID", str(pid), "/T", "/F"],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                timeout=5,
            )
        except Exception:
            pass


def _run_one_godot_test(
    godot: Path,
    rel: str,
    sandbox_dir: Path,
    timeout_sec: int = 30,
) -> tuple[str, bool, list[str]]:
    cmd = [
        str(godot),
        "--headless",
        "--path",
        str(ROOT),
        "-s",
        f"res://{rel}",
    ]
    popen_kwargs: dict[str, Any] = {
        "cwd": str(ROOT),
        "env": _make_isolated_godot_env(sandbox_dir),
        "stdin": subprocess.DEVNULL,
        "stdout": subprocess.PIPE,
        "stderr": subprocess.PIPE,
        "text": True,
        "encoding": "utf-8",
        "errors": "replace",
    }
    if os.name == "nt":
        popen_kwargs["creationflags"] = subprocess.CREATE_NEW_PROCESS_GROUP

    proc = subprocess.Popen(cmd, **popen_kwargs)
    try:
        stdout, stderr = proc.communicate(timeout=timeout_sec)
        combined = (stdout or "") + "\n" + (stderr or "")
        has_script_err = (
            "SCRIPT ERROR" in combined
            or "Parse Error" in combined
            or "Assertion failed" in combined
        )
        if proc.returncode == 0 and not has_script_err:
            return (rel, True, [])
        return (rel, False, _compress_godot_log(combined, max_lines=10))
    except subprocess.TimeoutExpired:
        _force_kill_process_tree(proc.pid)
        try:
            proc.kill()
        except Exception:
            pass
        try:
            out_t, err_t = proc.communicate(timeout=2)
        except Exception:
            out_t, err_t = "", ""
        lines = [f"TIMEOUT ({timeout_sec}s)"] + _compress_godot_log(
            (out_t or "") + "\n" + (err_t or ""), max_lines=4
        )
        return (rel, False, lines)


def _load_test_timings() -> dict[str, int]:
    if not TIMINGS_PATH.is_file():
        return {}
    try:
        data = json.loads(TIMINGS_PATH.read_text(encoding="utf-8"))
        if isinstance(data, dict):
            return {str(k): int(v) for k, v in data.items() if isinstance(v, (int, float))}
    except Exception:
        pass
    return {}


def _save_test_timings(timings: dict[str, int]) -> None:
    try:
        CACHE_DIR.mkdir(parents=True, exist_ok=True)
        TIMINGS_PATH.write_text(json.dumps(timings, ensure_ascii=False, indent=2), encoding="utf-8")
    except Exception:
        pass


def _balance_test_chunks(targets: list[str], jobs: int, timings: dict[str, int]) -> list[list[str]]:
    def est_ms(rel: str) -> int:
        if rel in timings:
            return max(1, timings[rel])
        try:
            return max(10, (ROOT / rel).stat().st_size // 40)
        except Exception:
            return 100

    ordered = sorted(targets, key=est_ms, reverse=True)
    chunks: list[list[str]] = [[] for _ in range(jobs)]
    loads: list[int] = [0] * jobs
    for rel in ordered:
        idx_min = min(range(jobs), key=lambda i: loads[i])
        chunks[idx_min].append(rel)
        loads[idx_min] += est_ms(rel)
    return [c for c in chunks if c]


def _run_godot_test_batch(
    godot: Path,
    chunk: list[str],
    sandbox_dir: Path,
    list_file: Path,
    out_file: Path,
    per_test_timeout: float = 2.0,
    batch_timeout_sec: int = 35,
) -> tuple[list[tuple[str, bool, list[str]]], dict[str, int]]:
    list_file.write_text("\n".join(f"res://{rel}" for rel in chunk), encoding="utf-8")
    cmd = [
        str(godot),
        "--headless",
        "--path",
        str(ROOT),
        "-s",
        "res://tests/_batch_worker.gd",
        "--",
        "--list",
        str(list_file),
        "--per-test-timeout",
        f"{per_test_timeout:.2f}",
        "--out",
        str(out_file),
    ]
    popen_kwargs: dict[str, Any] = {
        "cwd": str(ROOT),
        "env": _make_isolated_godot_env(sandbox_dir),
        "stdin": subprocess.DEVNULL,
        "stdout": subprocess.PIPE,
        "stderr": subprocess.PIPE,
        "text": True,
        "encoding": "utf-8",
        "errors": "replace",
    }
    if os.name == "nt":
        popen_kwargs["creationflags"] = subprocess.CREATE_NEW_PROCESS_GROUP

    proc = subprocess.Popen(cmd, **popen_kwargs)
    timed_out = False
    try:
        stdout, stderr = proc.communicate(timeout=batch_timeout_sec)
    except subprocess.TimeoutExpired:
        timed_out = True
        _force_kill_process_tree(proc.pid)
        try:
            proc.kill()
        except Exception:
            pass
        try:
            stdout, stderr = proc.communicate(timeout=2)
        except Exception:
            stdout, stderr = "", ""

    combined = (stdout or "") + "\n" + (stderr or "")
    if out_file.is_file():
        try:
            combined += "\n" + out_file.read_text(encoding="utf-8", errors="replace")
        except Exception:
            pass

    per_test_logs: dict[str, list[str]] = {}
    current_test: str | None = None
    parsed: dict[str, tuple[bool, str, int]] = {}

    for raw_line in combined.splitlines():
        if raw_line.startswith("@@OBI_TEST_START:res://"):
            current_test = raw_line[len("@@OBI_TEST_START:res://"):].strip()
            per_test_logs.setdefault(current_test, [])
            continue
        if raw_line.startswith("@@OBI_TEST_RESULT:res://"):
            rest = raw_line[len("@@OBI_TEST_RESULT:res://"):]
            if ":PASS:" in rest:
                rel_p, ms_str = rest.split(":PASS:", 1)
                ms_val = int(ms_str[:-2]) if ms_str.endswith("ms") and ms_str[:-2].isdigit() else 10
                parsed[rel_p] = (True, "", ms_val)
            elif ":FAIL:" in rest:
                rel_p, fail_rest = rest.split(":FAIL:", 1)
                parts = fail_rest.rsplit(":", 1)
                reason = parts[0]
                ms_val = int(parts[1][:-2]) if len(parts) == 2 and parts[1].endswith("ms") and parts[1][:-2].isdigit() else int(per_test_timeout * 1000)
                parsed[rel_p] = (False, reason, ms_val)
            current_test = None
            continue
        if current_test is not None:
            per_test_logs[current_test].append(raw_line)

    results: list[tuple[str, bool, list[str]]] = []
    timings_out: dict[str, int] = {}
    for rel in chunk:
        if rel in parsed:
            ok, reason, ms_val = parsed[rel]
            timings_out[rel] = ms_val
            if ok:
                results.append((rel, True, []))
            else:
                logs = "\n".join(per_test_logs.get(rel, []))
                err_lines = [reason] + _compress_godot_log(logs, max_lines=8)
                results.append((rel, False, err_lines))
        else:
            reason = f"BATCH TIMEOUT ({batch_timeout_sec}s)" if timed_out else "BATCH CRASHED OR NO RESULT"
            logs = "\n".join(per_test_logs.get(rel, []))
            results.append((rel, False, [reason] + _compress_godot_log(logs, max_lines=6)))
    return results, timings_out


def cmd_test(args: argparse.Namespace) -> int:
    idx = _load_or_update_index()
    files = idx["files"]
    all_tests = sorted(
        rel for rel in files
        if rel.startswith("tests/test_") and rel.endswith(".gd")
    )

    if args.match:
        m_low = args.match.lower()
        targets = [t for t in all_tests if m_low in Path(t).name.lower()]
    elif args.files:
        targets = _select_tests_for_files(idx, args.files)
        if not targets:
            print("OK: релевантных автотестов для указанных файлов не найдено")
            return 0
    elif args.all:
        targets = all_tests if args.include_diag else [t for t in all_tests if not _is_diag_test(t)]
    else:
        targets = _select_changed_tests(idx)
        if not targets:
            print("OK: релевантных автотестов для изменённых файлов не найдено (используй --match или --all)")
            return 0

    godot = _find_godot()
    if not godot:
        print("FAIL: Godot*console.exe не найден")
        return 1

    timeout_sec = max(5, min(60, int(getattr(args, "timeout", 30) or 30)))
    use_batch = (not getattr(args, "no_batch", False)) and len(targets) >= 4

    if args.jobs > 0:
        jobs = max(1, min(args.jobs, len(targets)))
    else:
        max_auto = 10 if use_batch else 6
        cpu_cnt = os.cpu_count() or 4
        auto_j = max(2, min(max_auto, (cpu_cnt * 2) // 3 if use_batch else cpu_cnt // 2))
        jobs = max(1, min(auto_j, len(targets)))

    passed = 0
    failed: list[tuple[str, list[str]]] = []
    t_start = time.perf_counter()

    with tempfile.TemporaryDirectory(prefix="obi_test_sandbox_", ignore_cleanup_errors=True) as tmp_dir:
        sandbox_root = Path(tmp_dir)
        if use_batch:
            timings = _load_test_timings()
            chunks = _balance_test_chunks(targets, jobs, timings)
            jobs = len(chunks)
            per_test_timeout = min(3.0, max(1.0, float(timeout_sec) / 15.0 if timeout_sec != 30 else 1.5))
            with ThreadPoolExecutor(max_workers=jobs) as pool:
                futs = [
                    pool.submit(
                        _run_godot_test_batch,
                        godot,
                        chunk,
                        sandbox_root / f"b_{idx_b}",
                        sandbox_root / f"list_{idx_b}.txt",
                        sandbox_root / f"out_{idx_b}.txt",
                        per_test_timeout,
                        timeout_sec,
                    )
                    for idx_b, chunk in enumerate(chunks)
                ]
                for fut in as_completed(futs):
                    batch_res, batch_timings = fut.result()
                    timings.update(batch_timings)
                    for rel, ok, err_lines in batch_res:
                        if ok:
                            passed += 1
                        else:
                            failed.append((rel, err_lines))
            _save_test_timings(timings)
        else:
            with ThreadPoolExecutor(max_workers=jobs) as pool:
                futs = [
                    pool.submit(_run_one_godot_test, godot, rel, sandbox_root / f"t_{idx_t}", timeout_sec)
                    for idx_t, rel in enumerate(targets)
                ]
                for fut in as_completed(futs):
                    rel, ok, err_lines = fut.result()
                    if ok:
                        passed += 1
                    else:
                        failed.append((rel, err_lines))

    failed.sort(key=lambda item: item[0])
    total_dt = time.perf_counter() - t_start
    print(f"TEST SUMMARY: PASS={passed} FAIL={len(failed)} TOTAL={len(targets)} ({total_dt:.2f}s, jobs={jobs})")
    budget = 24
    for rel, lines in failed:
        if budget <= 0:
            print("... (остальные ошибки обрезаны)")
            break
        print(f"FAIL: {rel}")
        budget -= 1
        for l in lines[: min(10, budget)]:
            print(f"  {l}")
            budget -= 1

    return 1 if failed else 0


def cmd_doctor(_args: argparse.Namespace) -> int:
    t0 = time.perf_counter()
    idx = _load_or_update_index(force=True)
    dt = time.perf_counter() - t0
    files = idx["files"]
    gd_cnt = sum(1 for v in files.values() if v["kind"] == "gd")
    tscn_cnt = sum(1 for v in files.values() if v["kind"] == "tscn")
    godot = _find_godot()
    hook_cfg = ROOT / ".agents" / "hooks.json"
    hook_py = ROOT / "tools" / "obi_hook.py"

    print(f"Python: {sys.version.split()[0]} | Root: {ROOT}")
    print(f"Godot:  {godot if godot else 'NOT FOUND'}")
    print(f"Index:  {gd_cnt} .gd + {tscn_cnt} .tscn ({dt:.2f}s) -> {INDEX_PATH.relative_to(ROOT)}")
    print(f"Hook:   hooks.json={'OK' if hook_cfg.is_file() else 'MISSING'}, obi_hook.py={'OK' if hook_py.is_file() else 'MISSING'}")

    startup = [
        "GEMINI.md",
        "CODEMAP.md",
        "plans/STATE.md",
        ".agents/skills/vibe-protocol/SKILL.md",
        ".agents/skills/godot-efficient-workflow/SKILL.md",
    ]
    total_b = 0
    print("Startup context sizes:")
    for s in startup:
        p = ROOT / s
        if p.is_file():
            sz = p.stat().st_size
            total_b += sz
            print(f"  {s:<46} {sz:>6} B")
        else:
            print(f"  {s:<46} MISSING")
    print(f"  TOTAL STARTUP CORE: {total_b} B ({total_b / 1024.0:.2f} KB)")
    return 0


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(prog="obi.py", description="Инструмент навигации и проверки obi94")
    sub = p.add_subparsers(dest="cmd", required=True)

    p_out = sub.add_parser("outline", help="Оглавление .gd с границами функций")
    p_out.add_argument("file")
    p_out.add_argument("filter", nargs="?", default="")
    p_out.add_argument("--all", action="store_true")
    p_out.set_defaults(func=cmd_outline)

    p_sym = sub.add_parser("sym", help="Поиск объявлений функций/сигналов/классов/констант")
    p_sym.add_argument("query")
    p_sym.set_defaults(func=cmd_sym)

    p_ref = sub.add_parser("refs", help="Поиск ссылок и вызовов по коду")
    p_ref.add_argument("query")
    p_ref.add_argument("--zone", default="")
    p_ref.add_argument("--limit", type=int, default=30)
    p_ref.set_defaults(func=cmd_refs)

    p_ec = sub.add_parser("editor-chain", help="9-слойная цепочка наследования редактора")
    p_ec.add_argument("query", nargs="?", default="")
    p_ec.set_defaults(func=cmd_editor_chain)

    p_sc = sub.add_parser("scene", help="Дерево нод и связей .tscn")
    p_sc.add_argument("file")
    p_sc.set_defaults(func=cmd_scene)

    p_chk = sub.add_parser("check", help="Статлинт + компиляция .gd за 1 запуск Godot")
    p_chk.add_argument("--changed", action="store_true")
    p_chk.add_argument("files", nargs="*")
    p_chk.set_defaults(func=cmd_check)

    p_tst = sub.add_parser("test", help="Однопроходный раннер тестов Godot")
    p_tst.add_argument("--changed", action="store_true")
    p_tst.add_argument("--files", nargs="+", default=[], help="Запустить тесты только для указанных файлов")
    p_tst.add_argument("--match", default="")
    p_tst.add_argument("--all", action="store_true")
    p_tst.add_argument("--include-diag", action="store_true")
    p_tst.add_argument("-j", "--jobs", type=int, default=0, help="Число параллельных процессов Godot (0 = авто)")
    p_tst.add_argument("--timeout", type=int, default=30, help="Жёсткий таймаут на 1 тест/батч в секундах (5..60, по умолчанию 30)")
    p_tst.add_argument("--no-batch", action="store_true", help="Запускать каждый тест в отдельном процессе Godot")
    p_tst.set_defaults(func=cmd_test)

    p_doc = sub.add_parser("doctor", help="Самодиагностика среды и размеров контекста")
    p_doc.set_defaults(func=cmd_doctor)

    return p


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    raise SystemExit(main())
