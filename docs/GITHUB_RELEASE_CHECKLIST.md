# GitHub Release Checklist — obi94 (AGPL-3.0)

> Track progress before publishing the first public release on GitHub.
> Check off `- [x]` items as they are completed.

---

## 1. Secrets, Personal Paths, and Server Audit

### Secrets, Tokens, Passwords, and Emails
- [x] Automated repository scan (excluding `.git/`, `.godot/`, `build/`, `.obi_cache/`, `codebase_contexts/`, binaries):
  - `api_key` / `secret` / `token` / `password` / `private_key` assignments: **0** (clean).
  - Known token prefixes (`ghp_`, `github_pat_`, `AKIA`, `sk-`, `xox`, `AIza`): **0** (clean).
  - Personal emails (`gmail`, `yandex`, `mail`, `outlook`, `hotmail`, `proton`): **0** (clean).
  - `export_presets.cfg`: no secrets, `encrypt_pck=false`, `codesign/enable=false`, `ssh_remote_deploy/enabled=false`.

### Personal Paths and Local Links
- [x] `docs/BENCHMARK.md` — personal path replaced with `%APPDATA%/Godot/app_userdata/obi94/bench_baseline_last.log`.
- [x] `docs/cloudflare_worker/README_DEPLOY.md` — old local file URI links replaced with relative repository links.

### Signaling Server and AGPL-3.0 Compliance
- [x] Network code (`scripts/net/online_dispatcher_client.gd`, `scripts/net/world_map_presence.gd`) uses the public Cloudflare Worker: `wss://obi94-lobby.avyvyavayavy.workers.dev`.
- [x] Complete worker source code is included in the repository: [worker.js](cloudflare_worker/worker.js) + [README_DEPLOY.md](cloudflare_worker/README_DEPLOY.md).
- [x] `README.md` documents the server source code location and links to the self-hosting deployment guide.
- [ ] Before release, confirm that the deployed instance at `wss://obi94-lobby.avyvyavayavy.workers.dev` matches the current `docs/cloudflare_worker/worker.js` in this repository.

---

## 2. AGPL-3.0 Licensing, Branding, and Localization

- [x] `LICENSE` (AGPL-3.0) is present at the repository root.
- [x] `addons/webrtc_native/lib/` audited; temporary files removed and dependency licenses listed in `CREDITS.md`.
- [x] `docs/brand/` assets added (`logo.png`, `app_icon.png`, `banner.png`) and `ui/textures/logo_title.png` updated.
- [x] `ui/icons/modes/*.png` verified (25 files; unused `football_5v5*.png` removed; `football_4v4.png` ball background restored).
- [x] Full EN/RU localization completed (`en` default, `ru` switchable in Settings; 8 `.po` files, 3,703 entries).
- [x] `README.md`, `CONTRIBUTING.md`, `CREDITS.md`, `docs/cloudflare_worker/README_DEPLOY.md`, `docs/MAP_PROTECTION_FORMAT.md`, and `docs/NETWORKING_ARCHITECTURE.md` translated to English.
- [x] Final list of files inside `docs/` confirmed: internal Russian working notes were moved out of the repository (`scratch/`, git-ignored).

---

## 3. Repository Cleanliness and `.gitignore`

- [x] Test user maps and temporary templates removed from `custom_maps/` and `templates/`.
- [x] Reference drone photos (`blue_drone*.jpg`, `orange_drone*.jpg` + `.import`), `OPT_PROGRESS.md`, `OPT2_PROGRESS.md`, and `concat_code_obi94.py` removed.
- [x] `.gitignore` includes `scratch/`, `tools/__pycache__/`, and `.obi_cache/` (without ignoring `*.uid`).
- [x] Review `git status` before the release commit — ensure no temporary logs, caches, personal files, or large unused binaries are tracked.

---

## 4. Code Quality, Tests, Export, and Clean Clone

- [x] Add final **English** screenshots (Football, Duel, Freeze Tag, Map Editor) to `docs/screenshots/` and embed them in `README.md`.
- [x] Run `py -3 -X utf8 tools/obi.py check` — clean (`OK`): 167 game `.gd` scripts compiled in batches, 0 failures.
- [x] Run targeted tests (i18n, main menu, workshop, free-flight map type) — green. Full `tools/obi.py test` skipped: only known legacy failures listed in `CONTRIBUTING.md` are expected.
- [x] **Clean clone test:** copy of the project imported in Godot `4.7.2` with zero errors on the second import (first import without `.godot` cache prints font/theme errors — expected). Fixed UTF-8 BOM in `scenes/map_editor.tscn` and `scenes/custom_map_play.tscn`.
- [x] **Windows export:** `build/obi94.exe` builds, launches, and was verified manually (main menu → flight, workshop, editor).
- [ ] *(Optional)* Linux export (if export templates are installed).

---

## 5. GitHub Publication and First Release

- [x] Create the public GitHub repository (license auto-detected from `LICENSE` → AGPL-3.0).
- [x] Set repository description, topics (`godot`, `fpv`, `drone`, `simulator`, `gdscript`), and social preview banner (`docs/brand/banner.png`, uploaded manually in Settings → General → Social preview).
- [x] Push the main branch.
- [x] Create a release tag (e.g., `v0.1.0`) and publish a **GitHub Release** with `obi94.exe` (or `.zip`) attached.
- [x] Include a link to `CREDITS.md`, the Windows x86_64 requirement, and quick-start instructions in the release notes.
