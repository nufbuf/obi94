# CREDITS.md — Asset and Third-Party Component Licenses

> **Project code license:** `obi94` source code (GDScript, `.tscn` scenes, `.gdshader` shaders, and original project resources) is licensed under the **GNU Affero General Public License v3.0 (AGPL-3.0)** — full text in [LICENSE](LICENSE) at the repository root.
>
> **Third-party components and assets** (audio, music, fonts, icons, textures, geodata, libraries, and game engine) are distributed under their respective licenses listed below.

---

## 1. Audio (`audio/` and Procedural Synthesis)

> **Update 2026-12-02 (P2, Stage 1):** the audio pack was assembled from verified **CC0 packs** (Kenney Digital Audio, Kenney Sci-Fi Sounds, Kenney 85 Short Music Jingles, artisticdude Swishes Sound Pack, StumpyStrust Generic Horn, rubberduck 100 CC0 SFX) and sound effects generated via **Lumina SFX** (`LuminaBench/lumina-sfx`, **Lumina Open Game Audio License 1.0**, `CC0-1.0` sources). The lobby background track `audio/lobby_music.ogg` is licensed under **CC0 1.0 (Public Domain)**.

The `audio/` directory contains **39 audio files**: **3 Kenney Digital Audio files** (`CC0 1.0`), **6 files built from OpenGameArt CC0 packs** (`CC0 1.0`), **29 Lumina SFX files** (`Lumina Open Game Audio License 1.0`), and **1 lobby music track** (`CC0 1.0`). Procedural drone flight audio (`scripts/drone/drone_sound.gd`) and the lobby chat ping are synthesized by project code (`AGPL-3.0`).

| Path / Asset | Source | Author | License | Status |
|---|---|---|---|---|
| `audio/drone_arm.ogg`, `audio/door_denied.ogg`, `audio/ui_error.ogg` (3 files) | Kenney Digital Audio pack (Kenney.nl) | Kenney | CC0 1.0 (Public Domain) | OK |
| `audio/ui_hover.wav`, `audio/ui_click.wav`, `audio/ui_confirm.wav`, `audio/ui_back.wav` | Lumina SFX (`github.com/LuminaBench/lumina-sfx`) | LuminaBench contributors (CC0-1.0 sources) | Lumina Open Game Audio License 1.0 | OK |
| `audio/countdown_tick.wav`, `audio/countdown_go.wav` | Lumina SFX (`github.com/LuminaBench/lumina-sfx`) | LuminaBench contributors | Lumina Open Game Audio License 1.0 | OK |
| `audio/match_overtime.wav` | OpenGameArt: [Generic Horn](https://opengameart.org/content/their-coming-generic-horn-sound) (`StumpyStrust`), [85 Short Music Jingles](https://opengameart.org/content/85-short-music-jingles) (`Kenney`), [Sci-Fi Sounds](https://opengameart.org/content/sci-fi-sounds) (`Kenney`), [100 CC0 SFX](https://opengameart.org/content/100-cc0-sfx) (`rubberduck`) | StumpyStrust, Kenney, rubberduck | CC0 1.0 (Public Domain) | OK |
| `audio/goal_scored.wav`, `audio/match_whistle.wav`, `audio/match_victory.wav`, `audio/match_defeat.wav` | Lumina SFX (`github.com/LuminaBench/lumina-sfx`) | LuminaBench contributors (CC0-1.0 sources) | Lumina Open Game Audio License 1.0 | OK |
| `audio/pass_send.wav`, `audio/pass_send_2.wav`, `audio/pass_send_3.wav` | OpenGameArt: [Swishes Sound Pack](https://opengameart.org/content/swishes-sound-pack) | artisticdude | CC0 1.0 (Public Domain) | OK |
| `audio/door_pass.wav`, `audio/door_pass_2.wav` | OpenGameArt: [Swishes Sound Pack](https://opengameart.org/content/swishes-sound-pack) (`artisticdude`) | artisticdude | CC0 1.0 (Public Domain) | OK |
| `audio/ball_bounce.wav`, `audio/ball_bounce_2.wav`, `audio/ball_bounce_3.wav`, `audio/ball_dropped.wav`, `audio/ball_lost.wav`, `audio/ball_steal.wav`, `audio/ball_knockout_pop.wav`, `audio/pass_receive.wav` | Lumina SFX (`github.com/LuminaBench/lumina-sfx`) | LuminaBench contributors (CC0-1.0 sources) | Lumina Open Game Audio License 1.0 | OK |
| `audio/damage_hit.wav`, `audio/damage_hit_2.wav`, `audio/damage_hit_3.wav`, `audio/drone_explosion.wav`, `audio/drone_flyby.wav`, `audio/drone_motor_loop.wav`, `audio/drone_respawn.wav`, `audio/duel_touch_kill.wav`, `audio/teleport_whoosh.wav` | Lumina SFX (`github.com/LuminaBench/lumina-sfx`) | LuminaBench contributors (CC0-1.0 sources) | Lumina Open Game Audio License 1.0 | OK |
| `audio/door_spawn.wav`, `audio/door_despawn.wav` | Lumina SFX (`github.com/LuminaBench/lumina-sfx`) | LuminaBench contributors (CC0-1.0 sources) | Lumina Open Game Audio License 1.0 | OK |
| `audio/lobby_music.ogg` ("Data Packet", `data_packet_loop.flac`, 64s loop) | OpenGameArt (`https://opengameart.org/content/data-packet`) | Tsorthan Grove | CC0 1.0 (Public Domain) | OK |
| Procedural sounds (`scripts/drone/drone_sound.gd`, `_build_chat_ping_stream()` in `scripts/autoload/sfx_service.gd`) | `obi94` project code | `obi94` authors | AGPL-3.0 | OK |

---

## 2. Fonts (`ui/fonts/`)

| Path / Asset | Source | Author | License | Status |
|---|---|---|---|---|
| `ui/fonts/Oswald-Bold.ttf` (license text: `ui/fonts/OFL-Oswald.txt`) | Google Fonts (`github.com/googlefonts/OswaldFont`) | The Oswald Project Authors | SIL Open Font License 1.1 (OFL-1.1) | OK |
| `ui/fonts/RobotoCondensed-Medium.ttf` (license text: `ui/fonts/OFL-RobotoCondensed.txt`) | Google Fonts (`github.com/googlefonts/roboto-classic`) | The Roboto Project Authors | SIL Open Font License 1.1 (OFL-1.1) | OK |

---

## 3. Icons, Textures, and Images (`ui/icons/`, `ui/textures/`, Project Root)

| Path / Asset | Source | Author | License | Status |
|---|---|---|---|---|
| `ui/icons/*.svg` (96 vector SVG icons for UI and map editor) | Created for `obi94` | `obi94` authors | AGPL-3.0 | OK |
| `ui/icons/modes/football_team_orange.svg`, `ui/icons/modes/football_team_blue.svg` (2 vector team emblems) | Created for `obi94` | `obi94` authors | AGPL-3.0 | OK |
| `ui/textures/noise_grain.png`, `ui/textures/hatch_disabled.png` (2 UI background/hatch textures) | Created for `obi94` | `obi94` authors | AGPL-3.0 | OK |
| `docs/brand/logo.png`, `ui/textures/logo_title.png`, `docs/brand/app_icon.png`, `docs/brand/banner.png` (`obi94` branding, logo, banner, and app icon) | Created for `obi94` (P13, Stage 1, Google Flow) | `obi94` authors | AGPL-3.0 | OK |
| `icon.svg` (fallback SVG icon from Godot template) | Godot Engine project template (`godotengine.org`) | Juan Linietsky, Ariel Manzur, and Godot contributors | MIT / CC BY 4.0 | OK (not used as `config/icon`) |
| `ui/icons/modes/*.png` (25 raster mode, role, and radar icons: `duel_prey*.png`, `duel_hunter*.png`, `duel_mode*.png`, `football_mode*.png`, `football_1v1*.png`, `football_2v2*.png`, `football_4v4*.png`, `quick_search_base*.png`, `quick_search_sweep*.png`) | Prepared by the project author (unused `football_5v5*.png` removed; `football_4v4.png` ball background restored in P13, Stage 1). Used in `drone.gd`, `scripts/ui/main_menu.gd`, `scripts/ui/net_connect_dialog.gd`, `ui/components/hud_settings_panel.gd`, `ui/duel_setup_screen.gd`, `ui/freeze_setup_screen.gd` | `obi94` authors | AGPL-3.0 | OK |

---

## 4. Data and Geodata (`data/`)

| Path / Asset | Source | Author | License | Status |
|---|---|---|---|---|
| `data/world_land.json` | Natural Earth 110m (`naturalearthdata.com`) | Natural Earth | Public Domain | OK |
| `data/world_borders.json` | Natural Earth 110m (`naturalearthdata.com`) | Natural Earth | Public Domain | OK |
| `data/rate_presets.json` | `obi94` rate presets configuration | `obi94` authors | AGPL-3.0 | OK |

---

## 5. Third-Party Components and Engine

| Path / Asset | Source | Author | License | Status |
|---|---|---|---|---|
| **Godot Engine 4.7** (Forward Plus, built-in Jolt Physics module) | `godotengine.org` | Godot Engine contributors | MIT License | OK |
| `addons/webrtc_native` (`webrtc-native` + libraries in `addons/webrtc_native/lib/`) | Official GDExtension `godotengine/webrtc-native` | Godot Engine / contributors | MIT (`LICENSE.webrtc-native`) + compatible open-source dependency licenses (see below) | OK |
| — `libdatachannel` (`addons/webrtc_native/LICENSE.libdatachannel`) | `paullouisageneau/libdatachannel` | Paul-Louis Ageneau and contributors | Mozilla Public License 2.0 (MPL-2.0) | OK |
| — `libjuice` (`addons/webrtc_native/LICENSE.libjuice`) | `paullouisageneau/libjuice` | Paul-Louis Ageneau and contributors | Mozilla Public License 2.0 (MPL-2.0) | OK |
| — `libsrtp` (`addons/webrtc_native/LICENSE.libsrtp`) | `cisco/libsrtp` | Cisco Systems, Inc. | BSD-3-Clause | OK |
| — `mbedtls` (`addons/webrtc_native/LICENSE.mbedtls`) | `Mbed-TLS/mbedtls` | Arm / Trusted Firmware | Apache-2.0 OR GPL-2.0-or-later | OK |
| — `plog` (`addons/webrtc_native/LICENSE.plog`) | `SergiusTheBest/plog` | Sergey Podobry | MIT License | OK |
| — `usrsctp` (`addons/webrtc_native/LICENSE.usrsctp`) | `sctplab/usrsctp` | Randall Stewart, Michael Tuexen | BSD-3-Clause | OK |

---

## 6. Asset Cleanup & Audit Summary

### Restored in P2 (Stage 1, 2026-12-02)
All 23 previously removed game/UI sound keys (plus variations) and 3 new P2 sounds (`countdown_tick` + `_v2`/`_v3`, `duel_touch_kill`, `ball_knockout_pop`) were generated locally via **Lumina SFX** (`Lumina Open Game Audio License 1.0`), and `audio/lobby_music.ogg` was replaced with the CC0 track "Data Packet" (Tsorthan Grove, OpenGameArt). See Section 1 for the full registry.

### Verified & Cleaned (P12 & P13)
- `ui/icons/modes/*.png` confirmed by the project author; unused `football_5v5*.png` removed; `football_4v4.png` ball background restored; new brand assets added (`docs/brand/logo.png`, `docs/brand/app_icon.png`, `docs/brand/banner.png`, `ui/textures/logo_title.png`).
- Drone reference photos (`blue_drone*.jpg`, `orange_drone*.jpg` and `.import`) and temporary files in `scratch/` removed.
