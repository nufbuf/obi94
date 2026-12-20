# STATE.md — Точка входа в проект

- **Активный план:** `plans/PLAN-P13-i18n-and-release.md` (**П13 — завершён 100%**)
- **Текущий этап:** `Нет (все фазы 1–5 выполнены; можно планировать следующий цикл/обновление)`
- **Модель:** `Helium (Medium)` | `Спор:` `нет`
- **Промпт для нового чата:** `Открой plans/STATE.md и помоги выбрать следующую задачу для obi94.`

## Что сделано / что осталось (сводка 2026-12-20)
- **Сделано:** Весь план П13 полностью завершён — иконки/бренд, 4 карты, перевод EN/RU (3 703 записи), релиз `v0.1.0`, Discord (`https://discord.gg/jQpv8Ht8ax`), itch.io (`https://obi94.itch.io/obi94`, **Published**), mod.io (`https://mod.io/g/obi944`, **Pending** на модерации). Все ссылки в `README.md` запушены на GitHub (`e3f4ed5`).
- **Делает пользователь вручную / по желанию:** дождаться одобрения `mod.io`, загрузить первую тестовую `.obimap`-карту; закрыть открытые пункты `docs/GITHUB_RELEASE_CHECKLIST.md` (сверка деплоя `worker.js`).
- **Бэклог идей:** кнопка Discord/mod.io в меню игры, API-интеграция mod.io (отдельный план + правки импорта из `## Решения по публикации`).

## Handoff (обновлено 2026-12-20)
- **Этап 5.2 завершён (Статус 4, архив: `plans/PLAN-P13-i18n-and-release-archive.md`):**
  - itch.io опубликован (`https://obi94.itch.io/obi94`), архив `build/obi94-v0.1.0-win64.zip` (72.7 MB, 13 файлов, без `build/maps/` и `.TMP`), обложка `docs/brand/itch_cover_630x500.png`.
  - mod.io создан и отправлен на модерацию (`https://mod.io/g/obi944`, `Pending`), 4 картинки в `docs/brand/modio/`. API-ключи в репо не добавлялись.
  - Проверена совместимость `OBI2` (`obi_container.gd`, `author_crypto.gd`, `trust_store.gd`, `custom_map_io.gd:import_file`) с `mod.io` — конфликтов нет.
  - Документ `docs/PUBLISHING_GUIDE.md` создан; `README.md` со всеми 3 ссылками запушен на GitHub (`e3f4ed5`).
## Предыдущий Handoff (2026-12-19)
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
