# STATE.md — Точка входа в проект

- **Активный план:** `plans/PLAN-P13-i18n-and-release.md` (**П13 — Графика, карты, перевод EN/RU, релиз и комьюнити**)
- **Текущий этап:** `Этап 5.1 — Дискорд-сервер и ссылки комьюнити` (Фаза 5, раздел `## Этап 5.1` в плане)
- **Модель:** `Helium (Medium)` | `Спор:` `нет`
- **Промпт для нового чата:** `Открой plans/STATE.md и продолжай по скиллу vibe-protocol.`

## Handoff (обновлено 2026-12-19)
- **Этап 4.2 завершён (Статус 4, архив: `plans/PLAN-P13-i18n-and-release-archive.md`):**
  - `build/obi94.exe` собран и проверен человеком; чистая копия импортируется без ошибок; скриншоты в `docs/screenshots/` и в `README.md`.
  - Исправлен BOM в `scenes/map_editor.tscn` и `scenes/custom_map_play.tscn` (из-за него в билде не открывались редактор и игра на своих картах).
  - Мастерская: DOWNLOAD качает выбранную встроенную карту (`workshop_screen.gd::_on_download`); новый тип карты `free_flight` (`IO.MAP_TYPE_FREE_FLIGHT`; в редакторе/превью для него `arena.freeze_mode = true`, чтобы не было ворот и мяча; тест `tests/test_map_type_free_flight.gd`).
  - Внутренние русские заметки из `docs/` перенесены в `scratch/docs_internal/` (gitignore). `docs/STYLE.md` оставлен (на него ссылается код).
- **Осталось по релизу (делает пользователь):** опубликовать репозиторий и Release `v0.1.0` по памятке; в `docs/GITHUB_RELEASE_CHECKLIST.md` открыты пункты раздела 5 и сверка деплоя воркера (`worker.js`) + ревью `git status` перед коммитом.
- **Грабли:**
  - В `tests/` остаются ~37 старых автотестов с русскими строками — не трогать без согласия.
  - `obi.py check` без файлов и `--changed` таймаутятся (30 с) — гонять `py -3 -X utf8 tools/obi.py check <список файлов>`; `--all` не существует.
  - `build/obi94.exe` нельзя пересобрать, пока игра запущена (файл занят).
  - Профиль игрока лежит в `%APPDATA%\Godot\app_userdata\obi94\` (общий для редактора и exe); `author_private.key` никому не отдавать.
- **Предыдущие завершённые этапы (архив):** Этапы 1, 3.1–3.9, 4.1, 4.2; Этап 2 — 4 встроенные карты и превью (`OK_MAPS=4`).
- **Инварианты:** не ломать RPC `NetworkManager`, ключи `settings.cfg` (только миграция), формат `.obimap`, формулы `flight_model.gd`/`game_rules.gd`, `tests/`. Файлы `>40 КБ` не читать целиком.
- **Известные старые сбои в `tests/`:** `test_p5b_freeze_tag_net_sync.gd:L243`, `test_proxy_ball_authority.gd:L96`, `test_tz_v08_features.gd:L38`, `test_demos_screen_confirm.gd` (+ `test_inspect_*` и `bench_baseline.gd` после удаления `custom_maps/`/`templates/`).
