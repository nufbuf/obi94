# PLAN-P9-optimization-render.md — П9: Оптимизация I — измерения, рендер, загрузка, пресеты «Картошка»

## Шапка

1. **Краткое описание:** Целенаправленная оптимизация рендера, видеопамяти, загрузки карт и пресетов графики на основе замеров эталонных сценариев S1–S5 (`docs/BENCHMARK.md`). Цели: (а) стабильные **≥ 60 FPS** (`≤ 16.67 мс`) на слабом ПК (Intel UHD / Vega 3 / GT 1030, ~8 ГБ RAM) на пресете **«Картошка»**; (б) стабильные **≥ 200 FPS** (в т.ч. **`1% low ≥ 200 FPS`**) на ПК разработчика (`Ryzen 7 2700X + RTX 2070, 1080p`) в матче с ботами (`S3` 4v4 и `S5` 5v5); (в) снижение видеопамяти редактора `S4` с `1050–1170 МБ` до `< 350 МБ`; (г) ускорение загрузки плотной карты `S2` без регрессии картинки и тестов.
2. **Файлы плана:**
   - План: `plans/PLAN-P9-optimization-render.md`
   - Архив: `plans/PLAN-P9-optimization-render-archive.md` (создаётся при первом этапе со статусом 4)
   - Мастер-план: `plans/PLAN-master.md`
   - Точка входа: `plans/STATE.md`
   - Замеры и карта кода: `docs/BENCHMARK.md`, `CODEMAP.md`
3. **Промпт-заготовка для нового чата:**
   `Открой plans/STATE.md и продолжай по скиллу vibe-protocol.`
4. **Статус плана:** Выполнен (все этапы 1–6 подтверждены человеком, закрыт 2026-12-18).
5. **Согласованные решения пользователя (2026-12-17):**
   - Разрешена точечная правка `project.godot:62` (обновление устаревшего ключа `jolt_3d/memory/max_temp_memory` на актуальный ключ Godot 4.7 `jolt_physics_3d/...` для снятия предупреждения о 32 МиБ); все графические оптимизации выполняются в рантайме без других правок `project.godot`.
   - Сохраняются все существующие ID пресетов `0..4` (`LOW=0, BALANCED=1, HIGH=2, CUSTOM=3, ESPORTS=4`), добавляются новые ID `GFX_PRESET_POTATO = 5` («Картошка») и `GFX_PRESET_ULTRA = 6` («Ультра») с понятным порядком отображения в UI.
   - Одобрена структура плана из 6 этапов.
6. **Жёсткие инварианты и контракты тестов (не ломать!):**
   - `tests/test_settings_migration.gd` (`SETTINGS_SCHEMA_VERSION == 3`, `graphics_quality_preset == 3` для `Custom`), `tests/test_paint_shop_stage1.gd:269-291` (`is_anti_pattern_allowed() == true` на `HIGH`, `false` на `ESPORTS`/`LOW`/`BALANCED` и «Картошке»).
   - `tests/test_display_scale_stage1.gd` (`content_scale` `1920x1080`, `CANVAS_ITEMS`, `EXPAND`, `factor=1.0`; `render_scale` в `[0.5, 1.0]`, `< 1.0` -> `SCALING_3D_MODE_FSR`), `tests/test_display_window_stage2.gd` (подстрока `"FSR"` в подсказке).
   - `tests/test_stage3_open_env.gd` (юниформы `flat_world_sky.gdshader`, `DirectionalLight3D`, `WorldEnvironment`, `fast_sky_enabled`, `shadows_enabled`, `fl_mi.material_override as ShaderMaterial`).
   - `tests/test_p8_stage2_glass.gd` (стекло: `TRANSPARENCY_ALPHA`, `CULL_BACK`, `cast_shadow == OFF`, `gi_mode == DISABLED`, 0 окклюдеров), `tests/test_workshop_preview.gd` (`preview_only` = 0 коллизий/окклюдеров), `tests/test_paint_shop_stage4.gd` (`_vp_env` Цеха покраски с `glow_bloom == 0` и `glow_hdr_threshold >= 1.2`), `tests/test_paint_shop_stage5.gd:240-242` (`bleed_transparent_rgb` для линейной покраски).
   - `tests/test_drone_features.gd:60` и `tests/test_tz_v08_features.gd:56-57` (нода `DroneTrail` должна оставаться в сцене; отключать через `emitting = false` / `visible = false`), контракт `"BodyMesh"` / `props` / `mat_team` / `apply_team_outline` в `DroneModelBuilder` и `RemoteDroneProxy`.
   - Цепочка 9 скриптов редактора (`editor_base.gd → ... → map_editor.gd`): все верхнеуровневые `var` и заглушки в `editor_base.gd`, обязательный `tests/test_editor_scripts_compile.gd`.
   - Не трогать: `export_presets.cfg`, порядок автолоадов, `core/flight_model.gd`, `autoload/game_rules.gd`, RPC `NetworkManager`, формат `.obimap`, файлы `tests/` (кроме `tests/bench_baseline.gd` и новых автотестов `tests/test_p9_*.gd`).

> Правила работы: скилл `.agents/skills/vibe-protocol/SKILL.md` (памятка для человека: `plans/PROTOCOL.md`).

---

## Решения (по итогам полного 2-раундового спора 4 субагентов от 2026-12-17)

1. **Видеопамять редактора (S4: `1050–1170 МБ → <350 МБ`):**
   - **Выбрано:** заменить ~63–150 постоянных `SubViewport` с `MSAA_4X` и `own_world_3d = true` (`editor_ui_build.gd:151-160,2619-2706`, `editor_tpl.gd:302-337,1195-1234,1437-1488`, `editor_layers.gd:187,257`) на **1 общий рендер-пул `SubViewport` → `ImageTexture`** + **1 временный hover-`SubViewport`** для вращения в `_hover_begin` (`map_editor.gd:724-726,1757-1767`, отключаемый на «Картошке»).
   - **Отвергнуто:** оставлять постоянные `SubViewport` с пониженным разрешением (всё равно десятки HDR/Forward+ render targets в VRAM) или полностью убирать вращение при наведении.
2. **Пресеты графики и обратная совместимость `settings.cfg`:**
   - **Выбрано:** сохранить ID `0..4` (`LOW=0, BALANCED=1, HIGH=2, CUSTOM=3, ESPORTS=4`) и `SETTINGS_SCHEMA_VERSION = 3`, добавить `GFX_PRESET_POTATO = 5` и `GFX_PRESET_ULTRA = 6`; порядок в UI задать отдельно (`Картошка → Киберспорт → Низкие → Баланс → Высокие → Ультра → Пользовательские`). Оставить `is_anti_pattern_allowed() == true` для `HIGH` и `ULTRA`. Все рычаги рендера (`mesh_lod_threshold`, `positional_shadow_atlas_size`, `RenderingServer.directional_shadow_atlas_set_size`, анизотропия, `use_debanding`) применять динамически в `SettingsService._apply_viewport_render_settings()`.
   - **Отвергнуто:** сдвиг «Картошки» на ID `0` (ломает конфиги игроков и `test_settings_migration.gd`) и перенос `anti_pattern` только в «Ультра» (ломает `test_paint_shop_stage1.gd:269-291`).
3. **Бой 4v4/5v5 (`1% low ≥ 200 FPS`) — LOD дронов, `DroneTrail`, арена и мяч:**
   - **Выбрано:** починить `DroneModelBuilder.build_simple()` (`drone_model_builder.gd:174-175`) с гибридным LOD на `RemoteDroneProxy`: `< 18 м` — полная модель (на «Картошке» без прозрачных дисков `PROP_SURF_BLUR`), `≥ 18 м` — 1-мешевый LOD (`vertex_color` + командная эмиссия, 1 draw call вместо 22 поверхностей, сохраняя `"BodyMesh"` и `apply_team_outline`). В `DroneTrail` — уровни детализации (`SUBDIV`/`MAX_POINTS` + линейный фолбэк без Catmull-Rom на слабых пресетах; на «Картошке» `emitting = false, visible = false`). В `map.gd` — отключить `cast_shadow`/`gi_mode` на статических стенах/поле/потолке/неон-кольцах, упростить `TorusMesh` ворот (`64×32 → 32×16`) и объединить визуальный меш 16 сегментов туннеля (не трогая 16 коллизий!). В `football_ball.tscn` — `SphereMesh 24×12`, но **сохранить `OmniLight3D` и `emission`** ради читаемости высоты мяча. В `shaders/lens_fisheye.gdshader:4` — заменить `filter_linear_mipmap` на `filter_linear`.
   - **Отвергнуто:** отключение `OmniLight3D` мяча на «Картошке» (убивает ориентир высоты мяча), удаление ноды `DroneTrail` (ломает `test_drone_features.gd:60`), перевод `map.gd` на `instance_shader_parameter` для пола/стен (ломает `test_stage3_open_env.gd` и `ArenaThemes`).
4. **Текстуры, VRAM и загрузка карт (`S2`):**
   - **Выбрано:** на «Картошке» делать быстрый C++ даунскейл текстур покраски/библиотеки (`>256/512`) строго при создании игрового `_paint_tex_cache` (**никогда** в редакторе и Цехе покраски!), снижать `ArenaTextureGen.TEX_SIZE` до `128`, не хранить дубликат CPU `Image` в `_paint_img_cache` в игровом режиме, пропускать повторный декод `img_b64` + SHA-256 в `TextureLib.validate` для валидного OBI2, очищать статические кэши только при выходе в главное меню (не при «редактор ↔ тест-полёт» и не при рестарте карты).
   - **Отвергнуто:** runtime `Image.compress(COMPRESS_S3TC/BPTC)` на CPU (добавляет +500–2000 мс к загрузке S2, портит `nearest` пиксель-арт и карты нормалей), отключение `bleed_transparent_rgb` для линейной покраски (ломает `test_paint_shop_stage5.gd:240-242` и возвращает тёмные ореолы), отказ от `SurfaceTool.index()` в `_bake_finish` (утроение вершин на GPU), тяжёлый prewarm всех шейдеров на экране загрузки.
5. **Дальность прорисовки (`visibility_range`) и окклюзия:**
   - **Выбрано:** множитель `vis_range_mult` применять только к мелкому декору (`OPT_VIS_TIERS` в `custom_map_io.gd:5934`), **никогда** к воротам, мячу, дронам, маркерам спринта, границам арены и объектам `≥ 1.5 м`; при выключенном `use_occlusion_culling` одновременно пропускать спавн `OccluderInstance3D` в `custom_map_io.gd`.
   - **Отвергнуто:** жёсткий `visibility_range_end` на крупные чанки `MultiMesh` (вызывает исчезновение стен на высокой скорости FPV).
6. **Jolt temp memory в `project.godot:62`:**
   - **Выбрано:** по согласию пользователя обновить 1 строку в `project.godot` с устаревшего `jolt_3d/memory/max_temp_memory` на актуальный ключ Godot 4.7 (`jolt_physics_3d/limits/temporary_memory_buffer_size` — проверить точное имя ключа в Godot 4.7 через `ProjectSettings` перед правкой!), чтобы убрать предупреждение `exceeded capacity of 32 MiB`.

---

## Этапы

### Этап 1. Апгрейд бенчмарка (`bench_baseline.gd`, `Opt2Prof`) и фиксация базы до П9 — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P9-optimization-render-archive.md)

### Этап 2. Оптимизация видеопамяти редактора (`VRAM 1050+ → <350 МБ` в S4) — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P9-optimization-render-archive.md)

### Этап 3. Бой 4v4 / 5v5 (`≥200 FPS`, `1% low ≥ 200 FPS`): LOD дронов, шлейфы, арена и мяч — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P9-optimization-render-archive.md)

### Этап 4. Пресеты «Картошка» и «Ультра», рычаги `RenderingServer` и лёгкие шейдеры — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P9-optimization-render-archive.md)

### Этап 5. Скорость загрузки карт (`S2`), память (`RAM`) и дальность декора — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P9-optimization-render-archive.md)

### Этап 6. Финальный парный замер «было / стало» (S1–S5 + «Картошка») и закрытие П9 — Сделано и подтверждено человеком (подробности в архиве: plans/PLAN-P9-optimization-render-archive.md)

---

## Журнал изменений

- 2026-12-17: Создан и одобрен пользователем рабочий план П9 (Этапы 1–6) по итогам разведки, свежего headless-замера после П8 и 2-раундового спора 4 ролей. Пользователь разрешил точечную правку ключа памяти Jolt в `project.godot:62` и утвердил добавление пресетов «Картошка» (ID 5) и «Ультра» (ID 6) без сдвига старых ID `0..4`.
- 2026-12-17: Этап 1 (апгрейд `bench_baseline.gd`, детализация `Opt2Prof`, правка ключа Jolt в `project.godot:62`, фиксация §11 в `docs/BENCHMARK.md`) выполнен и подтверждён пользователем (Статус 4).
- 2026-12-18: Этап 2 (общий рендер-пул иконок редактора `SubViewport → ImageTexture`, 1 временный hover-`SubViewport`, тест `tests/test_p9_stage2_editor_vram.gd`) выполнен и подтверждён пользователем (Статус 4).
- 2026-12-18: Этап 3 (1-мешевый LOD `build_simple` + гибридный LOD `<18м/≥18м` в `RemoteDroneProxy`, `MultiMeshInstance3D` во взрывах, режимы `DroneTrail`, оптимизация `test_arena`/`football_ball`/`lens_fisheye`, тест `tests/test_p9_stage3_match_render.gd`) выполнен и подтверждён пользователем (Статус 4).
- 2026-12-18: Этап 4 (пресеты `GFX_PRESET_POTATO=5` и `GFX_PRESET_ULTRA=6`, динамические рычаги `Viewport`/`RenderingServer`, вкладка `graphics_tab.gd` с 3 тумблерами, `simple_grid`/`simple_mode` шейдеры, unshaded-стекло и отключение лишних ламп на «Картошке», тест `tests/test_p9_stage4_presets_potato.gd`) выполнен и подтверждён пользователем (Статус 4).
- 2026-12-18: Этап 5 (даунскейл текстур строго в игровом `_paint_tex_cache` на «Картошке» и `TEX_SIZE=128`, ускорение `TextureLib.validate`, пропуск `OccluderInstance3D` и дальность только для мелкого декора `<1.5 м`, `clear_runtime_caches()`, тест `tests/test_p9_stage5_loading_caches.gd`) выполнен и подтверждён пользователем (Статус 4).
- 2026-12-18: Этап 6 (парный headless-замер S1–S5 на `high`/`potato`, запись §12 в `docs/BENCHMARK.md`, проверка 10 скриптов и 16/17 тестов П9, фиксация корневых `.jpg` для П12, закрытие П9 и переход к П10) выполнен и подтверждён пользователем (Статус 4). План П9 полностью закрыт.
