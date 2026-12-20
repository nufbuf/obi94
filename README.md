<p align="center">
  <img src="docs/brand/banner.png" alt="obi94 — FPV simulator built with Godot 4" width="100%">
</p>

# obi94 — FPV Simulator

An open-source FPV drone simulator featuring competitive multiplayer modes, **120 Hz** flight physics (Jolt Physics), radio controller support, and a built-in 3D map editor.

Engine: **Godot 4.7.2** (`Forward Plus`).  
Code license: **AGPL-3.0** — see [LICENSE](LICENSE).  
Interface languages: **English** (default) and **Russian** (switchable in Settings).

---

## About this project

I'm an FPV pilot, not a programmer. I was looking for an FPV game that is fun to play **in a team and in duels**, not just racing. The existing games with FPV-football and similar ideas didn't satisfy me, so I decided to try building my own prototype **with the help of AI**.

It is far from perfect. In places it is rough, sloppy and laggy, and it has its own problems. I never aimed to make a perfect product. I only wanted to show that a game like this **can be made, and that it is fun**.

If another team — building on this code or starting from scratch — makes their own version with mini-games, more modes and so on, I'll be glad about it: a professional team will do it far better than I can. That is exactly why the whole project is open source (AGPL-3.0). Fork it, learn from it, take ideas from it.

> **Status: early prototype (v0.1.0).** Expect bugs and rough edges. Bug reports and ideas are welcome in the Issues tab.

---

## Game Modes

- **Football (1v1 / 2v2 / 4v4 / 5v5)** — team arena mode with a ball, goals, passing, steals, overtime, and bots.
- **Duel** — asymmetric hunter-vs-target showdown inside a bounded arena with role swaps.
- **Freeze Tag** — team rounds where players freeze opponents and unfreeze teammates.
- **Free Flight** — open practice on any map with no time limit, plus god mode.
- **Map Editor & Paint Shop** — built-in 3D map editor (`.obimap` format), blueprints/packs (`.obibp` / `.obipack`), arena themes, and pixel painting on objects.

Additional features: online matches via **ENet / WebRTC**, demo recording and playback, rate and throttle curve tuning, and a radio controller calibration wizard (plus keyboard and mouse support).

---

## Showcase Video

[![obi94 Gameplay Showcase](https://img.youtube.com/vi/zoBqPfIB0io/hqdefault.jpg)](https://youtu.be/zoBqPfIB0io)

[Watch on YouTube (2:44)](https://youtu.be/zoBqPfIB0io) — Duels, Football, Freeze Tag, Free Flight, Map Editor & Replays.

---

## Screenshots

| | |
|---|---|
| ![Football](docs/screenshots/football.jpg) **Football** | ![Duel](docs/screenshots/duel.jpg) **Duel** |
| ![Freeze Tag](docs/screenshots/freeze_tag.jpg) **Freeze Tag** | ![Map Editor](docs/screenshots/map_editor.jpg) **Map Editor** |

---

## Requirements

- **Godot Engine 4.7.2** (standard build, **no** .NET and **no** Rust required).
- **Python 3** — optional, only for running repository navigation and validation scripts (`tools/obi.py`).
- For Windows exports: Export Templates for Godot 4.7.2.

---

## Running from Source

1. Clone the repository:
   ```bash
   git clone <repository-url>
   cd obi94
   ```
2. Open `project.godot` in **Godot 4.7.2**.
3. Press **F5** (launches the main menu scene `scenes/main_menu.tscn`).
4. On first launch, open controller settings to calibrate your FPV radio transmitter (or select the keyboard + mouse preset).

---

## Building

From the Godot editor:
1. Open **Project → Export…**
2. Select the **Windows Desktop** preset.
3. Click **Export Project…** — by default the executable is written to `build/obi94.exe`.

From the command line:
```bash
godot --headless --export-release "Windows Desktop" build/obi94.exe
```

---

## Community

- Discord: https://discord.gg/jQpv8Ht8ax
- itch.io: https://obi94.itch.io/obi94
- mod.io: https://mod.io/g/obi944

## Documentation

- [CONTRIBUTING.md](CONTRIBUTING.md) — branch workflow, GDScript 4.7 style guide, validation commands, and asset licensing rules.
- [CREDITS.md](CREDITS.md) — full registry of third-party assets, fonts, audio, geodata, and libraries.
- [docs/NETWORKING_ARCHITECTURE.md](docs/NETWORKING_ARCHITECTURE.md) — overview of the hybrid P2P WebRTC / ENet architecture.
- [docs/MAP_PROTECTION_FORMAT.md](docs/MAP_PROTECTION_FORMAT.md) — `OBI2` digital signature format for `.obimap`, `.obipart`, and `.obipack` files.
- [docs/cloudflare_worker/README_DEPLOY.md](docs/cloudflare_worker/README_DEPLOY.md) — guide to deploying your own lobby and WebRTC signaling worker.

*(Note: internal AI/developer notes such as `CODEMAP.md` and `GEMINI.md` are kept in Russian.)*

---

## Licensing and Server Source Code

- **`obi94` source code** (GDScript, `.tscn` scenes, `.gdshader` shaders, original SVGs/textures, and project resources) is licensed under the **GNU Affero General Public License v3.0 (AGPL-3.0)** — full text in [LICENSE](LICENSE).
- **Third-party assets and libraries** (audio, music, fonts, geodata, `addons/webrtc_native`) remain under their own licenses — see [CREDITS.md](CREDITS.md).
- **Godot Engine** is licensed under the **MIT License**.
- **Server / signaling component (AGPL-3.0):** in compliance with AGPL-3.0, the complete source code of the lobby dispatcher and WebRTC signaling worker running at `wss://obi94-lobby.avyvyavayavy.workers.dev` is published in this repository: [docs/cloudflare_worker/worker.js](docs/cloudflare_worker/worker.js) (deployment guide: [docs/cloudflare_worker/README_DEPLOY.md](docs/cloudflare_worker/README_DEPLOY.md)).
