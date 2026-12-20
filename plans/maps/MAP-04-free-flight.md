# MAP-04 — Свободный полёт: «Пустынный Полигон / Солнечная База»

- **Режим:** Свободный полёт (тренировка, гонка, фристайл)
- **ID встроенной карты:** `builtin:free_flight`
- **Мир:** плоский мир (`world_mode = "open"`)
- **Статус:** Сделано в `scripts/maps/builtin_maps.gd`, ждёт проверки в Godot

---

## 1. Тематика и атмосфера

- **Стиль:** огромный солнечный испытательный FPV-полигон в пустыне — смесь гоночного парка, башен для дайвинга и индустриального фристайл-комплекса.
- **Тема пола (`ArenaThemes`):** `desert` (золотой песок с нормал-рельефом, отличная читаемость высоты над землёй).
- **Свет и небо (`open_env`):** яркий солнечный день (`sun_elevation = 42°`, `sun_azimuth = 160°`, облака `0.35`).
- **Палитра:**
  - Основные конструкции: тёмный антрацит (`#262B34`) и светлый песчаник (`#B59465`)
  - Гоночные ворота / акценты: ярко-оранжевый (`#FF7A1A`), бирюзовый (`#1EC7DC`), лаймовый (`#4CE06B`)

---

## 2. Игровые размеры и барьеры

- **Энергетический барьер (`bounds`):** `box`, **240 × 124 × 240 м**, центр `(0, 58, 0)` (низ под полом `Y = -4 м`, потолок **вкл** на `Y = 120 м`), `fade_dist = 30 м`.
- **4 чёткие тренировочные зоны вокруг центральной стартовой площадки `(0, 0)`:**
  - **Север:** скоростная замкнутая FPV-трасса (8–12 крупных ворот с перепадами высоты).
  - **Юг:** 3 башни для дайвинга (Split-S / powerloop) разной высоты (**18, 28, 40 м**) с проёмами у земли.
  - **Восток:** технический слалом из колонн + низкие рамки для лимбо.
  - **Запад:** фристайл-парк (рампы, большие трубы-тоннели, диагональные рамки, парящие арки).
- **Ориентиры границ:** редкие высокие сигнальные вышки по углам полигона (внутри барьера `±105 м`).

---

## 3. Промпты для генерации референсов

> Формат: **16:9**, без текста и водяных знаков, без HUD.

### Ракурс 1 — Общий вид с высоты птичьего полёта (весь полигон 240×240 м)
> High aerial 3/4 wide view of a massive futuristic FPV drone training park and freestyle playground on an infinite flat golden desert sand plain under a bright sunny sky with scattered soft clouds. Distinct clean training zones arranged around a central dark-slate takeoff pad with orange markings: North zone features a flowing oval racing circuit of large colorful circular gates (orange #FF7A1A, teal #1EC7DC, lime #4CE06B) at varied heights; South zone features 3 tall minimalist open-frame dive towers of ascending height (18m, 28m, 40m) with wide fly-through gaps; East zone features a precision slalom alley of tall sandstone-and-metal columns and low limbo frames; West zone features a freestyle skatepark-style cluster of large concrete tubes, angled ramps, and floating rectangular arches. Four slim beacon towers mark the outer square corners. Clean modular hard-surface architectural concept art, vibrant sunlit desert contrast, no text, no UI, no people.

### Ракурс 2 — Зона башен для дайвинга (юг) и старт
> Low-altitude FPV pilot view from a central dark takeoff pad looking toward 3 towering futuristic dive structures on a sunlit golden desert floor. Tall minimalist dark steel and sandstone towers with bright orange, teal, and lime top fly-through arch frames and open passages at ground level for powerloops and Split-S dives. Crisp bright sunlight, long sharp shadows on flat sand, vibrant blue sky with light clouds. High-clarity game environment concept art, easy-to-model geometric forms, no text, no HUD.

### Ракурс 3 — Скоростная трасса (север) и фристайл-парк (запад)
> Dynamic mid-altitude view across a sunlit desert FPV drone freestyle and racing park. Sweeping sequence of giant glowing orange, teal, and lime circular racing gates hovering above flat desert sand on slim support legs, adjacent to modular freestyle obstacles including a large cylindrical concrete fly-through pipe, wide angled launch ramps, and tilted square gates. Clean bright desert atmosphere, crisp modern sports-complex aesthetic, no clutter, no text, no UI.

---

## 4. Чек-лист перед переносом в игру
- [x] На общем виде чётко разделены 4 зоны вокруг центра (трасса, башни, слалом, фристайл).
- [x] Все конструкции выглядят просто и выразительно (их можно точно воспроизвести из примитивов `obi94`: блоки, плиты, колонны, стены, балки, рампы, кольца, трубы).
- [x] Понятен контраст между светлым полом и яркими акцентами ворот.
- [x] Архитектура всех 4 зон и периметра перенесены в `scripts/maps/builtin_maps.gd`.

---

## 5. Фактическая реализация (2026-12-19)
- **Файл:** `scripts/maps/builtin_maps.gd` (`ID_FREE_FLIGHT = "builtin:free_flight"`), **243 объекта** (`MAX_X = 102.3 м`, `MAX_Y = 40.7 м`, `MAX_Z = 102.3 м`).
- **Хелперы:** `_ff_race_gate` (вертикальные светящиеся кольца `rot = (90, yaw, 0)` на 2 стальных опорах) и `_ff_dive_tower` (открытые каркасные башни с чистым проёмом у земли и неоновой верхушкой).
- **Конструкция:**
  - Центр `(0, 0)`: круглая тёмная стартовая площадка (`r = 20 м`) с оранжевой радиальной разметкой и 8 низкими ангарами-модулями по кругу (`r = 25 м`, 4 открытых проезда по осям).
  - Север (`Z < -32 м`): овальная трасса из 10 крупных гоночных колец на опорах (`Y = 7.0..13.5 м`).
  - Юг (`Z > +32 м`): 3 каркасные башни для дайвинга (`18, 28, 40 м`), 2 рампы и 2 блока солнечных панелей.
  - Восток (`X > +32 м`): 12 песчаниковых колонн (`H = 12 м`) + 4 арки-лимбо (`Y = 4.5 м`).
  - Запад (`X < -32 м`): фристайл-парк — 2 большие горизонтальные бетонные трубы (`pipe`, диаметр `9 м`, длина `16 м`), 4 бетонные рампы, 3 стальные П-арки и 3 парящие диагональные рамки.
  - Периметр (`±100 м`): низкий бетонный бордюр с разрывами по осям, 4 высокие угловые вышки (`H = 26 м`) и солнечные панели.
- **Проверки:**
  - `py -3 -X utf8 tools/obi.py check scripts/maps/builtin_maps.gd scripts/ui/preview_trash_helper.gd` → `OK`.
  - Headless-валидация (`verify_free_flight.gd`) → `BUILD_FAIL=0 OOB=0`, `bottom_y = -4.0 м` на всех 4 картах, живой запуск `builtin:free_flight` (`DRONE_EXISTS=true CAM_ACTIVE=true`).
  - Перерендерены по 5 превью-картинок на GPU для всех 4 карт (`user://preview_cache/sha_OBI*`).
  - Тесты `test --files scripts/maps/builtin_maps.gd` → `PASS`.
- **Осталось:** финальный тест в Godot (обновлены также: одиночные кольца `_ff_race_gate` без Z-fighting, авто-режим `FREE_FLIGHT` без мяча и ворот в `custom_map_player.gd`/`map.gd`, превью без ворот).
