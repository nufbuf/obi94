# MAP-01 — Футбол: «Стадион Неон-Колизей»

- **Режим:** Футбол (1v1 / 2v2 / 4v4 / 5v5)
- **ID встроенной карты:** `builtin`
- **Мир:** плоский мир (`world_mode = "open"`)
- **Статус:** Сделано в `scripts/maps/builtin_maps.gd`, ждёт проверки в Godot

---

## 1. Тематика и атмосфера

- **Стиль:** открытый футуристический кибер-стадион под вечерним небом — без тяжёлой закрытой коробки, с ощущением масштабной киберспортивной арены.
- **Тема пола (`ArenaThemes`):** `cyber_blue` (тёмно-синяя высококонтрастная сетка, мяч и дроны отлично читаются).
- **Свет и небо (`open_env`):** золотой закат / синие сумерки (`sun_elevation = 11°`, `sun_azimuth = 145°`, `clouds_density = 0.30`, `clouds_seed = 94`).
- **Палитра:**
  - База конструкций: тёмный графит / антрацит (`#1A2130`)
  - Половина Синих: неоновый голубой (`#29B6F6`)
  - Половина Оранжевых: яркий янтарно-оранжевый (`#FF7A1A`)
  - Нейтральный центр: холодный титан / светло-серый (`#B8C4D4`)

---

## 2. Игровые размеры и барьеры

- **Энергетический барьер (`bounds`):** `box`, **62 × 24 × 98 м**, центр `(0, 12, 0)`, потолок **вкл** (`Y = 24 м`), `fade_dist = 14 м`, `duel_zone_mode = "wall"`.
- **Игровая чаша внутри барьера:** **60 × 96 м** (отбойные бортики по периметру, 45° угловые щиты для рикошетов мяча, полупрозрачные стеклянные стены `Y = 2.4..15.5 м` со светящейся кромкой).
- **Ворота:**
  - Синие: `(0, 10, -44)`, смотрят на `+Z`
  - Оранжевые: `(0, 10, +44)`, смотрят на `-Z`
  - За воротами в торцевой стене оставлен чистый проём `|X| < 4.6 м` (под `GOAL_KEEP_OUT_RADIUS = 4.5 м`); под воротами — декоративная нижняя ниша `Y = 0..4.2 м` с неоновой окантовкой.
- **Ключевые зоны и препятствия:**
  - Многоуровневая система препятствий по всему полю (включая верхний ярус 12–28 м), чтобы нельзя было просто пролетать арену сверху над конструкциями.
  - Открытая точка вбрасывания мяча в центре (над ней — высокая арка/перекрёстные балки на высоте 16–24 м, но сам центр пола свободен).
  - 2 симметричных фланговых коридора с вертикальными пилонами, наклонными щитами-дефлекторами, пролётными арками и поперечными балками.
  - Средняя зона и подлёты к воротам: симметричные высокие колонны, парящие балки-перекладины, рамы/кольца для пролёта сквозь них и угловые 45° отбойники; прямая зона прямо перед кольцом ворот (6–8 м) остаётся проходимой для удара.
  - Потолочный каркас из редких, но перекрывающих верхние траектории диагональных и поперечных ферм/мостов до самой верхней границы (`26–30 м`), заставляющих летать сквозь проёмы и маневрировать.

---

## 3. Промпты для генерации референсов

> Формат: **16:9**, без текста и водяных знаков, без интерфейса игры (HUD).

### Ракурс 1 — Общий вид сверху под углом (3/4, главный референс планировки)
> Isometric elevated 3/4 wide view of an open-air futuristic FPV drone soccer stadium set on an infinite flat dark-blue neon grid ground at twilight. Rectangular arena footprint roughly 60x96 meters surrounded by sleek low angled rebound walls, glowing corner pylons, and clean translucent energy barrier boundary. One end of the stadium is accented with bright orange LED trim (#FF7A1A) and a large elevated circular orange ring goal; the opposite end is accented with cyan blue LED trim (#29B6F6) and a matching blue circular ring goal. The entire pitch is richly filled with symmetrical tactical multi-level obstacles designed so drones cannot simply fly over them: tall full-height vertical pillars reaching up to the ceiling barrier, stacked pass-through rectangular and octagonal gates, angled rebound baffles, suspended mid-air crossbars and elevated catwalk bridges spanning both width and length, and high interlocking steel overhead trusses/arches crisscrossing from 12m to 28m height to block lazy high-altitude flyovers while keeping exciting flight gaps beneath and between structures. Clear small kickoff spot on the ground at the center circle framed by towering angled arches and a high overhead cross-truss, and navigable strike pockets directly inside each goal mouth flanked by tall vertical blocker columns and high crossbeams. Symmetrical side wings with dense geometric slalom pillars, double-deck pass-through arches, and floating illuminated frames. Deep charcoal matte metal architecture (#1A2130), dramatic sunset-to-twilight sky with soft clouds, crisp clean silhouettes, architectural concept art, no text, no UI, no people.

### Ракурс 2 — Вид с линии ворот Оранжевых вдоль поля
> Wide eye-level FPV camera view from just inside the orange ring goal looking straight across a futuristic open-air drone soccer stadium toward the blue ring goal in the distance. Infinite flat dark-blue glowing grid floor extending past the stadium walls into twilight horizon. Sleek matte charcoal rebound boards with bright orange lights on the foreground half and cyan blue lights on the far half. Open unobstructed central lane, symmetrical side arches and tall lighting pylons flanking the pitch, subtle angled corner bank walls, high clean sky with soft evening clouds. Minimalist sci-fi esports arena architecture, ultra-clear sightlines, photorealistic lighting, no text, no HUD, no drones blocking view.

### Ракурс 3 — Деталь центра и бокового фланга
> Mid-altitude architectural view of the midfield side wing of a futuristic open-air drone soccer stadium. Dark matte steel pillars, geometric pass-through arches framing the sideline, angled rebound panels along the glowing grid floor, slim overhead beam crossing high above the pitch. Orange (#FF7A1A) and cyan (#29B6F6) accent light strips on dark charcoal geometry, twilight sky with golden horizon glow. Clean low-poly friendly hard-surface sci-fi design, no clutter, no text, no UI.

---

## 4. Чек-лист перед переносом в игру
- [x] Получены минимум 2–3 согласованных по стилю изображения (общий вид + вид вдоль поля).
- [x] На референсах чётко видно, что ворота, центр и подлёты к воротам не загромождены.
- [x] Понятно, какие элементы — отбойные бортики, какие — высокие пилоны/арки, какие — декоративные акценты.
- [x] Архитектура, препятствия и плотные границы перенесены в `scripts/maps/builtin_maps.gd`.

---

## 5. Фактическая реализация (2026-12-19)
- **Файл:** `scripts/maps/builtin_maps.gd` (`ID_FOOTBALL = "builtin"`), **396 объектов**.
- **Хелперы:** `_mk` расширен параметрами `glow` и `glass`; добавлены `_box`, `_truss_beam_x`, `_truss_beam_z`, `_hex_gate`, `_double_gate`.
- **Конструкция:**
  - Периметр `60 × 96 м`: бортики (`Y = 0..2.4 м`) + неон + углы 45° + стеклянные стены (`Y = 2.4..15.5 м`) с верхней кромкой + 8 пилонов-маяков + нижние декоративные ниши под воротами (`Y = 0..4.2 м`).
  - Верхний каркас (`Y = 19.6..20.8 м`): 5 поперечных (`Z = -44, -18, 0, 18, 44`) и 2 продольные (`X = ±10`) стальные фермы на опорах + 2 центральные наклонные А-образные арки (`Z = 0`).
  - Центральное неоновое кольцо на подвесах (`Y = 15.2 м`, над спавном мяча `Y = 7.5 м`).
  - 4 двухъярусные пролётные рамки-«восьмёрки» (`X = ±14.8, Z = ±20.0`).
  - 8 подвесных неоновых шестиугольников на тросах (4 под поперечными фермами `Z = ±18`, 4 под углом вдоль флангов `Z = ±7.5`).
  - Наземные препятствия: 4 высоких пилона перед штрафной (`H = 7.2 м`), 12 пилонов флангового слалома (`H = 4.6 м`), 12 усечённых конусов (`frustum`, `H = 2.4 м`), 8 наклонных щитов-дефлекторов, неоновая разметка пола (`Y = 0.02 м`).
- **Проверки:**
  - `py -3 -X utf8 tools/obi.py check scripts/maps/builtin_maps.gd` → `OK: 1 scripts compiled cleanly`.
  - Headless-проверка `CustomMapIO.builtin_map()` → `396` объектов, `BUILD_FAIL=0`, `KEEP_OUT_HITS=0`.
  - Тесты `test --files scripts/maps/builtin_maps.gd`, `test_goal_pocket`, `test_gate_markers`, `test_own_goal_ignored`, `test_stage3_open_env` → все `PASS`.
- **Осталось:** финальный тест в Godot (обновлены также: `bounds` низ `Y = -4..24 м`, фикс серого экрана в `custom_map_player.gd` и чистый ракурс превью `SHOT_VIEWS[0..1]` в `preview_trash_helper.gd`).
