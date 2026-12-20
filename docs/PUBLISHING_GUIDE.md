# obi94 Publishing Guide (itch.io & mod.io)

Ready-to-paste copy, packaging checklists, and platform rules for **obi94 v0.1.0**.  
A short step-by-step guide in Russian for the project owner is at the end of this file.

---

## 1. Platform Links (Current & Planned)

| Platform | URL | Status |
|---|---|---|
| GitHub | `https://github.com/nufbuf/obi94` | Live |
| GitHub Releases | `https://github.com/nufbuf/obi94/releases` | Live (`v0.1.0`) |
| Discord | `https://discord.gg/jQpv8Ht8ax` | Live |
| itch.io | `https://obi94.itch.io/obi94` | Live |
| mod.io | `https://mod.io/g/obi944` | Created (Hidden — click **Publish** when ready) |

---

## 2. itch.io Page Pack (v0.1.0)

### Project Settings
- **Title:** `obi94 — FPV Simulator`
- **Short description / tagline:** `Open-source 120 Hz FPV simulator with multiplayer arenas (Football, Duel, Freeze Tag) & 3D map editor.`
- **Classification:** Games
- **Kind of project:** Downloadable
- **Release status:** Prototype (early alpha `v0.1.0`)
- **Pricing:** Free / Pay what you want (`$0` minimum — no paywall for AGPL-3.0)
- **Genre:** Simulation / Sports / Action
- **Tags:** `fpv`, `drone`, `simulator`, `multiplayer`, `godot`, `open-source`, `level-editor`, `sports`, `physics`, `controller`
- **AI disclosure (mandatory on itch.io):** Select **Yes** and check **Code**, **Graphics** (brand logo/icon/banner created with Google Flow), and **Sound** (29 SFX generated with Lumina SFX). Add a short note in the description (already included below).
- **Comments / Community:** Enable comments (or link to Discord `#feedback` and `#bug-reports`).

### Media Checklist
- **Cover image (`630×500`, <3 MB):** **Needs to be prepared** (crop `docs/brand/banner.png` or compose from `docs/screenshots/football.jpg` + `docs/brand/logo.png`).
- **Page banner (optional):** `docs/brand/banner.png` (`1280×640`, 752 KB — ready).
- **App / Favicon:** `docs/brand/app_icon.png` (`1024×1024`, 932 KB — ready).
- **Screenshots (`~16:9` EN, ready in `docs/screenshots/`):**
  - `football.jpg` (`1024×573`) — Football arena
  - `duel.jpg` (`1024×576`) — Duel showdown
  - `freeze_tag.jpg` (`1024×576`) — Freeze Tag
  - `map_editor.jpg` (`1024×575`) — 3D Map Editor
- **Optional later:** short gameplay GIF (<10–15 s).

### Ready-to-Paste Description (EN)
```markdown
**obi94** is a free, open-source FPV drone simulator built with **Godot 4.7.2** (`Forward Plus`, **120 Hz** Jolt Physics). It focuses on competitive team and duel arenas rather than racing alone, and includes a built-in 3D map editor and Paint Shop.

> **Status: early prototype (v0.1.0).** Expect bugs and rough edges. Feedback and bug reports are welcome in Discord or GitHub Issues.

### Game Modes
- **Football (1v1 / 2v2 / 4v4 / 5v5)** — team arena mode with ball passing, steals, goals, overtime, and bots.
- **Duel** — asymmetric hunter-vs-target showdown with role swaps.
- **Freeze Tag** — team rounds where you freeze opponents and unfreeze teammates.
- **Free Flight** — open practice on any map with god mode and no timer.
- **Map Editor & Paint Shop** — build and paint custom `.obimap` maps, blueprints (`.obibp`), and packs (`.obipack`).

### Features
- Online multiplayer via **ENet / WebRTC**
- Demo recording and playback
- Rate and throttle curve tuning + radio controller calibration wizard
- Keyboard & mouse support if you don't have a radio transmitter yet
- **English** (default) and **Russian** UI (switchable in Settings)

### System Requirements
- **OS:** Windows 10/11 (x86_64)
- **GPU:** Vulkan-compatible graphics card (`Forward Plus`)
- **Disk:** ~200 MB free space
- **Controls:** FPV radio controller (USB/HID) or keyboard + mouse

### First Launch & Windows SmartScreen Note
This prototype build is **unsigned** (no paid code-signing certificate yet), so Windows Defender SmartScreen may show a warning on first launch. Click **More info → Run anyway** if you downloaded it from this page or GitHub Releases. The full source code is public under AGPL-3.0 so you can inspect or build it yourself.

### Generative AI Disclosure
I'm an FPV pilot, not a programmer — I built this prototype **with the help of AI**:
- **Code:** AI-assisted GDScript prototype.
- **Graphics:** Brand logo, icon, and banner created using Google Flow.
- **Sound:** 29 sound effects generated via Lumina SFX (Lumina Open Game Audio License 1.0); other audio and lobby music are CC0 1.0. Full registry in `CREDITS.md`.

### Open Source & Links
- **License:** AGPL-3.0 (`LICENSE` and `CREDITS.md` are included in the download archive).
- **Source code (including lobby/WebRTC signaling worker `worker.js`):** https://github.com/nufbuf/obi94
- **GitHub Releases:** https://github.com/nufbuf/obi94/releases
- **Community Discord:** https://discord.gg/jQpv8Ht8ax
- **Custom Maps (mod.io):** *(link will be added after launch)*
```

### Windows Release Archive (`obi94-v0.1.0-win64.zip`)
Use **manual `.zip` upload** for v0.1.0 (switch to `butler` later if you ship frequent patches). Default itch.io limit is **1 GB per file**; our uncompressed build is ~144 MB.

> **Important:** `export_presets.cfg` excludes `*.md` and `*.txt` from `.pck`, and AGPL-3.0 / third-party licenses require distributing license texts and a link to Corresponding Source (including `docs/cloudflare_worker/worker.js`) alongside the binary.

**Include in the `.zip`:**
- `build/obi94.exe` (~139.5 MB, `embed_pck=true`)
- `build/libwebrtc_native.windows.template_release.x86_64.dll` (~3.9 MB, required for WebRTC)
- `LICENSE` (AGPL-3.0)
- `CREDITS.md`
- `ui/fonts/OFL-Oswald.txt`
- `ui/fonts/OFL-RobotoCondensed.txt`
- All 7 files from `addons/webrtc_native/`:
  - `LICENSE.webrtc-native`
  - `LICENSE.libdatachannel`
  - `LICENSE.libjuice`
  - `LICENSE.libsrtp`
  - `LICENSE.mbedtls`
  - `LICENSE.plog`
  - `LICENSE.usrsctp`
- *(Recommended)* A copy or link to the **Lumina Open Game Audio License 1.0** text (29 SFX in `audio/`).

**Do NOT include in the `.zip`:**
- `build/maps/` (local test maps with Cyrillic/duplicate names)
- `build/*.TMP` (such as `libwebrtc_native...dll~RF253ada7.TMP`)
- `user://author_private.key` or any personal config files

*(Optional)* Compute and paste the archive `SHA-256` hash on the release page so players can verify downloads.

---

## 3. mod.io Guide (v1 Web Catalog)

### Scope Decision (v1 vs Future)
- **v1 (now):** **Web catalog only** + manual upload/download. No in-game API calls, no OAuth, and **no API keys in the repository**. The game's Workshop already supports importing maps via **IMPORT MAP (.obimap)** and drag-and-drop.
- **Content in v1:** `.obimap` maps (`kind = "map"`). Blueprints/parts (`.obipart`) and packs (`.obipack`) can be shared later (the importer supports them via drag-and-drop, though the file picker dialog currently filters `*.obimap` only).
- **Future plan (separate task):** In-game `HTTPRequest` browsing/subscription, external key/proxy configuration, GDPR/Terms consent dialog (required by mod.io when integrating SDK/API), and import hardening (see Section 4).

### Game Page Copy on mod.io (EN)
- **Name:** `obi94`
- **Summary:** `Custom arenas and maps (.obimap) for obi94 — free, open-source 120 Hz FPV drone simulator.`
- **Links:** GitHub `https://github.com/nufbuf/obi94`, Discord `https://discord.gg/jQpv8Ht8ax`, itch.io `https://obi94.itch.io/obi94`
- **Modding rule (paste into description/rules):**
  - Upload only maps and textures you created or have the rights to redistribute.
  - No NSFW, malicious, or infringing content.
  - Sign your maps using `OBI2` and list your **Author ID** (`XXXX-XXXX-XXXX`) and **Map Code** (`XXXX-XXXX`) so players can verify authenticity in the Workshop.

### Standard Mod Archive & Card Metadata
- **Archive format:** `.zip` containing:
  - `<map_name>.obimap` (signed `OBI2` container)
  - Optional `<map_name>_preview.png` (or `_preview_1.png`, `_preview_2.png`, ...)
- **Required tags / fields on the mod.io card:**
  - **Map type:** `football`, `duel`, `freeze`, or `free_flight`
  - **World mode:** `open` or `arena`
  - **Author ID:** `XXXX-XXXX-XXXX` (from Workshop)
  - **Map Code:** `XXXX-XXXX` (from Workshop)
  - **Container / game version:** `OBI2` / `v0.1.0`

### Reference Starter Collection (4 Built-in Maps)
| Map Name | Code | Type |
|---|---|---|
| Cyber-Arena Stadium | `OBI-FPV` | `football` |
| Basalt Canyon | `OBI-DUEL` | `duel` |
| Arctic Station | `OBI-FRZ` | `freeze` |
| Golden Proving Ground | `OBI-FLY` | `free_flight` |

*(You can export or keep one sample `.obimap` from the editor to test your first mod.io upload.)*

### How Players Install a Downloaded Map
1. Download the `.zip` from mod.io and extract the `.obimap` file.
2. Open **obi94 → Workshop** and either click **IMPORT MAP (.obimap)** or drag-and-drop the `.obimap` file onto the window.
   - Alternatively, place `.obimap` files manually in `<exe_dir>/maps/` (or `res://custom_maps/` when running from Godot).
   - Parts (`.obipart`) and packs (`.obipack`) go into `user://parts/` and `user://packs/` via drag-and-drop.
3. Verify the **Author ID** and **Map Code** shown in the Workshop against the mod.io card (`TrustStore` warns if a map with the same name is replaced by a different author).

---

## 4. Security, Legal Red Lines & Future Hardening Backlog

### Red Lines (do NOT violate)
- Never commit mod.io API keys, `BUTLER_API_KEY`, `COTURN_SECRET`, or `author_private.key` to GitHub.
- Never publish binaries without `LICENSE`, `CREDITS.md`, `OFL-*.txt`, `addons/webrtc_native/LICENSE.*`, and a link to Corresponding Source (including `docs/cloudflare_worker/worker.js`).
- Never hide AI usage on itch.io (disclose Code, Graphics/Google Flow, Sound/Lumina SFX).
- Do not integrate mod.io API/auto-download into the game client during Stage 5.2.

### Security & Hardening Backlog (for a future mod.io API plan)
Findings recorded during Stage 5.2 code review (not changed in v0.1.0):
1. `scripts/maps/custom_map_io.gd` (`import_file`, L1924-1947): currently still saves `unsigned`/`invalid` files after verification; decide warning vs block policy for auto-downloaded mods.
2. `scripts/maps/custom_map_io.gd` (JSON branch in `read_map()`, L785-794): no file-size check before reading; `MAX_OBJECTS` is `5e6`; `ObiContainer.MAX_FILE` is `128 MB` / `MAX_UNPACKED` is `512 MB` (`obi_container.gd`, L8-9).
3. `scripts/maps/custom_map_io.gd` (`_opt2_read_obi`, L1079): return error of `TextureLib.validate(...)` is ignored.
4. `scripts/ui/workshop_screen.gd` (L2355): file picker filter is currently `*.obimap` only (even though `import_file` and drag-and-drop support `.obipart`/`.obipack`).
5. `docs/cloudflare_worker/worker.js`: uses `CORS: "*"` and has no explicit per-IP rate limit (has payload cap and cooldown).
6. Add the full text of **Lumina Open Game Audio License 1.0** to the repo (or link) and verify Google Flow terms for redistributing brand images under `AGPL-3.0`.
7. Fill `application/icon` and `file_version` in `export_presets.cfg` before the next release build.

---

## 5. Пошаговая инструкция для владельца (на русском)

### Шаг A — Собрать чистый архив `obi94-v0.1.0-win64.zip`
1. Создай временную папку (например, на рабочем столе) и скопируй туда:
   - `build/obi94.exe` и `build/libwebrtc_native.windows.template_release.x86_64.dll` (папку `build/maps/` и файл `*.TMP` **не копируй!**);
   - `LICENSE`, `CREDITS.md`;
   - `ui/fonts/OFL-Oswald.txt`, `ui/fonts/OFL-RobotoCondensed.txt`;
   - все 7 файлов `LICENSE.*` из `addons/webrtc_native/`.
2. Запакуй содержимое этой папки в `obi94-v0.1.0-win64.zip`.

### Шаг B — Создать страницу на itch.io
1. Зарегистрируйся/войди на `itch.io` → **Upload new project**.
2. Заполни поля из **раздела 2** (название, tagline, описание EN, теги, Free / `$0`).
3. В блоке **Generative AI disclosure** выбери **Yes** и отметь **Code**, **Graphics**, **Sound**.
4. Загрузи обложку **`630×500`** (обрезка из `docs/brand/banner.png` или скриншот с логотипом), 4 скриншота из `docs/screenshots/` и архив `obi94-v0.1.0-win64.zip` (отметь платформу **Windows**).
5. Открой черновик, проверь скачивание и переключи видимость на **Public** (когда всё устроит).

### Шаг C — Создать страницу игры на mod.io
1. Войди на `mod.io` → **Add Game** (бесплатный тариф для инди).
2. Заполни поля из **раздела 3** (название `obi94`, краткое описание, ссылки GitHub / Discord / itch.io, правила загрузки).
3. Для теста загрузи **одну** свою карту в `.zip` (`<имя>.obimap` + превью `.png`), указав тип карты, Author ID и Map Code.

### Шаг D — Завершить Этап 5.2
Пришли сюда две готовые ссылки (`itch.io` и `mod.io`) — я добавлю их в `README.md` рядом с Discord и закрою этап.
