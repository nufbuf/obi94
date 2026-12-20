# Contributing to obi94

Thank you for your interest in contributing! Below are the project guidelines that help keep the codebase clean and avoid breaking existing scenes, physics, or the network protocol.

## Environment Requirements

- **Godot Engine 4.7.2** (Forward Plus, built-in Jolt Physics). No Rust or .NET required.
- **Python 3** for running `tools/obi.py`.

---

## Branches and Pull Requests

1. Create a dedicated branch from the default branch for a single task or bugfix (for example, `fix/door-sync` or `feat/hud-timer`).
2. Keep diffs minimal: avoid unrelated refactoring and do not remove existing comments.
3. Do not commit `.godot/`, `build/`, local caches (`.obi_cache/`, `tools/__pycache__/`), or temporary files in `scratch/`.
4. In your PR description, briefly include:
   - what changed and why;
   - how to verify the change in Godot (3–5 simple steps);
   - the result of your validation checks (`check` / `test`).

---

## GDScript 4.7 Style Guide

- **Indentation:** tabs (matching the Godot editor default).
- **Static typing:** annotate variables, parameters, and return types (`var speed: float = 0.0`, `func reset() -> void:`).
- **Architecture:** prefer signals over polling inside `_process` / `_physics_process` where appropriate.
- **Godot 4 API only:** do not use deprecated Godot 3 syntax (`yield`, `onready`, `export`, etc.).
- **Shared/core files:** avoid changing the autoload order in `project.godot`, `export_presets.cfg`, physics/balance constants (`core/flight_model.gd`, `autoload/game_rules.gd`), the `.obimap` format, `NetworkManager` RPCs/signals, or `user://settings.cfg` keys (migrations only) without prior discussion.

---

## Navigation and Checks Before a PR

Use `tools/obi.py` to quickly inspect symbols, references, and scene trees:

```bash
py -3 -X utf8 tools/obi.py outline <file> [filter]
py -3 -X utf8 tools/obi.py sym <query>
py -3 -X utf8 tools/obi.py refs <query>
py -3 -X utf8 tools/obi.py scene <file.tscn>
py -3 -X utf8 tools/obi.py editor-chain [query]
```

Required checks before opening a PR (when modifying `.gd` files):

```bash
py -3 -X utf8 tools/obi.py check --changed
py -3 -X utf8 tools/obi.py test --changed
```

For a full project run:

```bash
py -3 -X utf8 tools/obi.py check
py -3 -X utf8 tools/obi.py test
```

### Known Pre-Existing Test Failures in `tests/`

The following tests already failed prior to the public repository preparation (do not treat them as regressions unless your changes touch them):

- `tests/test_p5b_freeze_tag_net_sync.gd` (line 243)
- `tests/test_proxy_ball_authority.gd` (line 96)
- `tests/test_tz_v08_features.gd` (line 38)
- `tests/test_demos_screen_confirm.gd` (`AcidConfirmDialog.dialog_text`)

In addition, after removing test user maps from `custom_maps/` and `templates/`, inspection tests (`test_inspect_*`) and `tests/bench_baseline.gd` may fail to locate those removed sample maps.

---

## Licensing for Code and New Assets

- All new code, `.tscn` scenes, and `.gdshader` shaders are accepted under **AGPL-3.0** (see [LICENSE](LICENSE)).
- Any third-party assets you add (audio, music, fonts, icons, textures, data) must have an open license compatible with redistribution (**CC0**, **MIT**, **OFL-1.1**, **BSD**, **Public Domain**, etc.).
- Document every new asset (path, source, author, license) in [CREDITS.md](CREDITS.md) within the same PR.
- Do not submit assets with unknown provenance or "non-commercial only" restrictions.
