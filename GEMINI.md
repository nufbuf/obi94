# obi94 — FPV-симулятор (Godot 4.7, GDScript, Forward Plus, 120 Гц)

Пользователь не программист: отвечай **коротко, по-русски и простыми словами**.

## Навигация и чтение кода
- Вопрос «на чём мы остановились?» / «что дальше?» / «какой статус?» или просьба продолжить работу → сразу открой `plans/STATE.md` и следуй скиллу `vibe-protocol`.
- Сначала открой `CODEMAP.md` или используй `py -3 -X utf8 tools/obi.py`:
  - `outline <file> [filter]` — функции и точные `Lstart-Lend`
  - `sym <query>` / `refs <query>` / `scene <file.tscn>` / `editor-chain [query]`
- Читай код **функцией целиком** по `StartLine`/`EndLine` (включая её переменные/сигналы), а не обрывками по 30 строк.
- Файлы `>40 КБ` (`drone.gd`, `custom_map_io.gd`, `pixel_painter.gd`, `pixel_painter_ui.gd`, `editor_*.gd`, `map_editor.gd`, `network_manager.gd`, `net_connect_dialog.gd`, `lobby_screen.gd`, `main_menu.gd`, `freeze_tag_hud.gd`, `demos_screen.gd`, `player_card_screen.gd`, `stats_service.gd`, `settings_service.gd`, `hud_settings_panel.gd`, `controller_panel.gd`, `calibration_wizard.gd`, `settings_screen.gd`, `rates_view.gd` и т.д.) никогда не читай целиком.
- Перед правкой `drone.gd` обязательно прочти `core/GEMINI.md`.

## Правила GDScript 4.7 и правок
- Табы, статическая типизация (`var x: float`, `-> void`), сигналы вместо опроса, без API Godot 3 (`yield`, `onready`, `export`).
- Перед обращением к ноде, сигналу, методу или input-действию проверь их существование через `obi.py` (`scene`/`refs`/`sym`).
- Минимальный diff без попутного рефакторинга и удаления чужих комментариев.
- Большая задача (>3 файлов, новая система, правки сцен/автолоадов) → сначала короткий план и жди «ок».
- Если одна правка не сработала дважды — остановись, объясни причину и варианты.

## Не трогай без вопроса
- `project.godot`, `export_presets.cfg`, порядок автолоадов, файлы `tests/` (не «чини» тест правкой теста).
- Константы и формулы `core/flight_model.gd`, `autoload/game_rules.gd`.
- Сетевые RPC и сигналы `NetworkManager`, формат `.obimap`, ключи `user://settings.cfg` (только миграция).
- `.godot/`, `*.import`, `*.uid`, `build/`, `custom_maps/`, `codebase_contexts/`.

## Проверка и формат ответа
- Перед финальным ответом при правке `.gd` прогони:
  `py -3 -X utf8 tools/obi.py check --changed` и `py -3 -X utf8 tools/obi.py test --changed`.
- В конце всегда пиши: **«Что изменено»** и **«Как проверить в Godot»**.
