# MAP-02 — Дуэль: «Индустриальный Реактор»

- **Режим:** Дуэль (1v1, охотник vs цель со сменой ролей)
- **ID встроенной карты:** `builtin:duel`
- **Мир:** плоский мир (`world_mode = "open"`)
- **Статус:** Сделано в `scripts/maps/builtin_maps.gd`, ждёт проверки в Godot

---

## 1. Тематика и атмосфера

- **Стиль:** заброшенная/техническая промзона вокруг открытого энергетического кольца — бетон, стальные рамы, чёткие контрастные силуэты для погони на большой скорости.
- **Тема пола (`ArenaThemes`):** `industrial` (фактурный бетон с нормал-рельефом).
- **Свет и небо (`open_env`):** низкий драматичный закат (`sun_elevation = 12°`, `sun_azimuth = 225°`, облака `0.45`).
- **Палитра:**
  - Основные корпуса и укрытия: матовый бетон (`#585D64`) и тёмная сталь (`#272C35`)
  - Оранжевые акценты / ролевые двери 1: сигнальный оранжевый (`#FF7F1A`)
  - Синие акценты / ролевые двери 2: холодный кобальт (`#29A8FA`)

---

## 2. Игровые размеры и барьеры

- **Энергетический барьер (`bounds`):** **`cylinder`**, режим дуэли **`shrink`** (сужение зоны), **`shrink_r0 = 46 м`** → **`shrink_r_min = 7 м`**, высота **32 м** (центр `(0, 16, 0)`), потолок **вкл**, `fade_dist = 16 м`.
- **Спавны:**
  - `duel_spawn_1`: `(0, 3.2, +35)` — прикрыт стартовым щитом `Z = +29.5` от прямого обстрела.
  - `duel_spawn_2`: `(0, 3.2, -35)` — симметрично прикрыт стартовым щитом `Z = -29.5`.
- **Радиальные кольца внутри цилиндра:**
  - **Финальное ядро (`r ≤ 7 м`):** открытый центр для честной финальной развязки (без глухой коробки).
  - **Среднее кольцо (`r = 14–22 м`):** крупные многоуровневые бетонные укрытия, рампа-переходы, пролёты и балки.
  - **Внешнее кольцо (`r = 24–34 м`):** 4 **ролевые двери** (`duel_role_door_orange_sq` / `duel_role_door_blue_sq`), отбойные щиты и сигнальные пилоны по кругу `r ≈ 41 м`.

---

## 3. Промпты для генерации референсов

> Формат: **16:9**, без текста и водяных знаков, без HUD.

### Ракурс 1 — Общий вид сверху под углом (3/4, круговая планировка)
> Isometric elevated 3/4 wide view of a circular industrial sci-fi FPV drone duel arena built on an infinite flat weathered concrete ground at dramatic sunset. Perfect circular arena footprint about 90 meters in diameter enclosed by a ring of slim steel perimeter pylons and subtle translucent energy dome wall. Open central circular pad with a suspended glowing orange geometric ring monument. Surrounding the center are 4 symmetrical brutalist concrete reactor blocks of varying heights connected by elevated steel walkways, ramps, and wide fly-through gaps. Outer ring features 4 glowing role gates (two orange #FF7F1A, two cobalt blue #29A8FA) framed in dark steel arches, plus angled deflection walls. Crisp long golden sunset shadows, moody overcast clouds, clean architectural concept art, hard-surface modular blocks, no text, no UI, no people.

### Ракурс 2 — Вид с точки спавна (погоня вдоль радиуса)
> Low-altitude FPV camera view from behind a dark steel starter cover shield looking toward the center of a circular brutalist industrial drone duel arena at sunset. Infinite flat concrete ground stretching to horizon, circular boundary marked by glowing pylons. Concrete monolith towers, steel crossbeams overhead creating vertical chase lanes, angled industrial ramps, and glowing orange (#FF7F1A) and cobalt blue (#29A8FA) gate frames on the flanks. Dramatic warm low sun casting crisp silhouettes against cool blue-grey clouds. High visibility, esports level design concept art, no text, no HUD.

### Ракурс 3 — Вид на центральное ядро (финал сужения зоны)
> Close elevated view of the central core of a brutalist concrete circular drone arena. Flat dark steel hexagonal or square landing pad surrounded by clean flyable airspace, slim concrete pillars flanking the edges, a bold floating industrial ring frame above center accented in orange LED strips, modular reactor blocks positioned symmetrically further back. Sunset lighting, clean hard-surface forms easy to recreate with geometric blocks, no clutter, no text, no UI.

---

## 4. Чек-лист перед переносом в игру
- [x] На общем виде хорошо читается круглая симметрия (всё помещается в цилиндр `r = 46 м`).
- [x] В центре есть открытая зона для финального сужения (`r ≤ 7 м`).
- [x] Чётко видны места под 4 ролевые двери, 2 спавна и разноуровневые укрытия.
- [x] Архитектура, ролевые арки, корпуса со сквозными туннелями и границы перенесены в `scripts/maps/builtin_maps.gd`.

---

## 5. Фактическая реализация (2026-12-19)
- **Файл:** `scripts/maps/builtin_maps.gd` (`ID_DUEL = "builtin:duel"`), **187 объектов** (`MAX_R = 44.43 м`, `MAX_Y = 25.8 м`).
- **Хелперы:** `_duel_tunnel_block` (корпуса со сквозными туннелями 5.6 × 5.0 м) и `_duel_role_arch` (портальные арки 8.4 × 7.0 м под ролевые двери).
- **Конструкция:**
  - Стартовые щиты на `Z = ±29.5 м` перед спавнами `Z = ±35.0 м`.
  - Центральное ядро (`r ≤ 7 м`, свободно по `Y = 0.3..8.5 м`): шестиугольная платформа `hexcol`, круговая разметка `r = 7.2 м`, два парящих неоновых энергокольца (`Y = 10.6 м` со стальным ободом и скобами, `Y = 14.2 м` на подвесах), 6 бетонных колонн на `r = 10.8 м`.
  - 4 разноуровневых корпуса-реактора (`±19, ±18`) со сквозными туннелями, ориентированными к центру (высокая башня с трубами/краном, бункер с краном, ступенчатый цех, командный пункт).
  - 4 подвесные стальные эстакады-мостка (`Y = 7.4 м`) и перекрестные верхние фермы (`Y = 23.0 м`).
  - Внешнее кольцо: 4 ролевые двери (`2 orange`, `2 blue`, проём `8.4 × 7.0 м`) на `r = 39.5 м` по диагоналям, 16-сегментный круговой борт со светящейся кромкой (`r = 43.0 м`) и 12 стальных мачт (`r = 43.5 м`).
- **Проверки:**
  - `py -3 -X utf8 tools/obi.py check scripts/maps/builtin_maps.gd` → `OK: 1 scripts compiled cleanly`.
  - Headless-валидация (`verify_duel.gd`) → `BUILD_FAIL=0 OOB=0 SPAWN_HITS=0 CORE_HITS=0`, живой запуск `builtin:duel` (`DRONE_EXISTS=true CAM_ACTIVE=true`).
  - Тесты `test --files scripts/maps/builtin_maps.gd` и `test_duel_slowdown` → `PASS`.
- **Осталось:** финальный тест в Godot (обновлены также: `bounds` низ `Y = -4..32 м`, разнесены центральные кольца по `Y` без Z-fighting и перерендерены превью).
