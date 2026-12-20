# Правила зоны: Автолоады и сеть (`scripts/autoload/`)

- Порядок 10 автолоадов в `project.godot` критичен (`GameLog` → `GameRules` → `SettingsService` → `InputRouter` → `TeamScoreManager` → `NetworkManager` → `DroneStateSync` → `FpsCounter` → `SfxService` → `StatsService`) — не менять без вопроса.
- Сервер — источник истины (authority); не переноси логику матча/мяча/счёта на клиент.
- Не меняй RPC-сигнатуры и порядок параметров в `network_manager.gd` без вопроса — это ломает мультиплеер.
- Новые `InputMap`-действия добавляй в `SettingsService.apply_input_map()`, не в `project.godot` (запрещённые клавиши: Esc, Tab, Backspace, Up, Down, F3).
- Ключи `user://settings.cfg` не переименовывай — только миграция со старого ключа (`schema_version`).
