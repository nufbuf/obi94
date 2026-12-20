# MAP-03 — Заморозка: «Арктическая Исследовательская База»

- **Режим:** Заморозка / Freeze Tag (4v4)
- **ID встроенной карты:** `builtin:freeze`
- **Мир:** плоский мир (`world_mode = "open"`)
- **Статус:** Сделано в `scripts/maps/builtin_maps.gd`, ждёт проверки в Godot

---

## 1. Тематика и атмосфера

- **Стиль:** чистая современная полярная станция на бескрайнем ледяном поле — контраст светлого льда, тёмно-сланцевых модулей, ледяного голубого и яркого оранжевого.
- **Тема пола (`ArenaThemes`):** `arctic` (ледяной пол с кристаллическим рельефом).
- **Свет и небо (`open_env`):** яркий морозный день (`sun_elevation = 32°`, `sun_azimuth = 110°`, облака `0.55`).
- **Палитра:**
  - Модули станции: тёмный сланец (`#334152`) и светлый матовый композит (`#D8E6F5`)
  - Команда Синих / лёд: прозрачно-голубой неон (`#2EC2FF`)
  - Команда Оранжевых / спасение: тёплый сигнальный оранжевый (`#FF8A24`)

---

## 2. Игровые размеры и барьеры

- **Энергетический барьер (`bounds`):** `box`, **84 × 30 × 112 м**, центр `(0, 15, 0)`, потолок **вкл**, `fade_dist = 18 м`.
- **Периметр площадки:** низкие белые бортики + тёмно-сланцевые стойки внутри барьера (`±39.5 м` по X, `±52.5 м` по Z) и 4 высоких угловых маяка-шпиля.
- **Командные базы 4v4:**
  - `freeze_spawn_orange`: `(0, 0.18, +44)`, смотрит на `-Z`
  - `freeze_spawn_blue`: `(0, 0.18, -44)`, смотрит на `+Z`
  - Перед каждой базой — **чистый коридор вылета шириной 16 м** без препятствий, за спавном — цветной портал на `Z = ±49 м`.
- **Ключевые зоны:**
  - **Центральная площадь спасения (`r ≈ 12 м`):** открытый простор для массовых разморозок и командных боёв.
  - **2 симметричных фланговых коридора:** обходные арки/тоннели и наклонные щиты для скрытных заходов.
  - **Верхний ярус (16–22 м):** редкие балки и обзорные арки для пикирования на замороженных союзников.

---

## 3. Промпты для генерации референсов

> Формат: **16:9**, без текста и водяных знаков, без HUD.

### Ракурс 1 — Общий вид сверху под углом (3/4, планировка всей базы)
> Isometric elevated 3/4 wide view of a sleek futuristic Arctic research station FPV drone arena on an infinite flat frozen ice sheet under a crisp bright winter sky. Rectangular arena about 80x110 meters enclosed by low white-composite perimeter barriers and evenly spaced dark-slate beacon pillars with subtle glowing tips. At the near end sits an orange team 4-slot launch pad (#FF8A24), at the far end sits a matching blue team 4-slot launch pad (#2EC2FF), both with wide clear takeoff corridors. Open circular central courtyard plaza with a large suspended frosted ring landmark above center, flanked by 4 low angular dark-slate shelter modules. Wide symmetrical side flanking lanes lined with clean geometric arches, angled wind-deflector walls, and overhead cross-beams. High-contrast minimalist sci-fi polar architecture, clean shadows on textured ice, no text, no UI, no people.

### Ракурс 2 — Вид с базы Оранжевых к центру
> Wide FPV camera view from a 4-drone orange-accented launch platform (#FF8A24) looking straight into the open central plaza of a futuristic Arctic research base arena. Infinite flat icy landscape stretching past low perimeter barriers to distant cold horizon under bright winter sun and soft clouds. Wide unobstructed takeoff lane framed by a tall high arch overhead, dark-slate modular ice bunkers on the left and right, symmetrical flanking arches glowing faintly with orange on the near side and ice-blue (#2EC2FF) on the far side toward the distant blue base. Crisp, readable esports map design, hard-surface modular shapes, no text, no HUD.

### Ракурс 3 — Фланговый обходной коридор и центр
> Mid-height architectural view along the side flanking lane of a futuristic Arctic drone arena. Sleek angled white-frosted wind-shield walls, bold rectangular fly-through gates accented in bright blue and orange LED strips, overhead ice-blue steel beam, dark-slate shelter blocks framing an open sunlit central ice courtyard. Clean geometric silhouettes, bright cold daylight, no visual noise, no text, no UI.

---

## 4. Чек-лист перед переносом в игру
- [x] Чётко видны обе базы (напротив друг друга) и широкий свободный вылет.
- [x] Центр карты открыт для командных боёв и разморозки.
- [x] Фланговые маршруты читаются с первого взгляда и не загромождают всю арену.
- [x] Архитектура, базы, центральное ледяное кольцо и фланговые коридоры перенесены в `scripts/maps/builtin_maps.gd`.

---

## 5. Фактическая реализация (2026-12-19)
- **Файл:** `scripts/maps/builtin_maps.gd` (`ID_FREEZE = "builtin:freeze"`), **180 объектов** (`MAX_X = 40.2 м`, `MAX_Y = 11.77 м`, `MAX_Z = 53.2 м`).
- **Хелперы:** `_freeze_flank_arch` (П-образные фланговые арки `7.5 × 7.2 м` с неоновой окантовкой) и `_freeze_shelter_module` (низкие сланцевые модули-бункеры с солнечными панелями и антеннами).
- **Конструкция:**
  - Командные базы 4v4 на `Z = ±44.0 м` с боковыми бортиками, антеннами-мачтами, задним порталом-козырьком (`Z = ±49.0 м`) и светлой взлётной дорожкой к центру.
  - Центральная «Площадь спасения» (`r ≤ 12 м` свободно) с круговой разметкой, большим парящим ледяным кольцом (`Y = 10.4 м`) на двух наклонных А-опорах и 4 угловыми модулями-бункерами (`±14.8, ±14.8`).
  - Два симметричных фланговых коридора (`X = ±32.5 м`): по 5 пролётных арок, верхняя продольная балка-ферма (`Y = 11.5 м`), наклонные ледяные ветрозащитные стеклянные экраны (`glass = true`) и белые ветроотбойники перед входами во фланги.
  - Периметр `±39.5 × ±52.5 м` из белых бортиков, сланцевых стоек и 4 высоких угловых маяков (`H = 10.5 м`).
- **Проверки:**
  - `py -3 -X utf8 tools/obi.py check scripts/maps/builtin_maps.gd` → `OK: 1 scripts compiled cleanly`.
  - Headless-валидация (`verify_freeze.gd`) → `BUILD_FAIL=0 OOB=0 BASE_HITS=0 PLAZA_HITS=0`, живой запуск `builtin:freeze` (`DRONE_EXISTS=true CAM_ACTIVE=true`).
  - Тесты `test --files scripts/maps/builtin_maps.gd` и `test_p5b_freeze_tag_core` → `PASS`.
- **Осталось:** финальный тест в Godot (обновлены также: `bounds` низ `Y = -4..30 м`, разнесены центральные кольца по `Y` без Z-fighting и перерендерены превью).
