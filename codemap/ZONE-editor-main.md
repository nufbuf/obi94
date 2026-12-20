# ZONE-editor-main

Зона содержит два ключевых скрипта цепочки наследования редактора карт:
- `editor_sel.gd` (наследует `editor_base.gd`) — операции над выделением, пикинг, Undo/Redo, запекание, материалы, вырезание.
- `map_editor.gd` (наследует `editor_ui_build.gd`, финал цепочки) — жизненный цикл, ввод, размещение, спец-диалоги, спринт А→Б.

---

## `scripts/maps/map_editor.gd` (4500 строк)

Главный контроллер редактора карт: инициализация (с нормализацией `bounds`, применением `_update_bounds_visual_visibility()` и авто-миграцией устаревших `duel_zone_box`), ввод (коммит undo гизмо по отпусканию ЛКМ, запрет `TOOL.PLASTIC` на 3D-зоне), размещение, спец-объекты, инструмент «Линейка» (`TOOL.RULER`), авто-превью карт и спринт-замеры. Наследует `editor_ui_build.gd`; использует `IO` (`custom_map_io.gd`), `ARENA`, `ArenaThemes`, `PartLib`, `SmartPathLine`, `PreviewTrashHelper`, `UITokens`, `ChamferStyleBox`.

- **Блок 1 (L1–665): Жизненный цикл, сохранение/загрузка, авто-превью и главный цикл**
  - Отвечает за запуск арены, асинхронное/синхронное сохранение (в т.ч. сохранение `decals` и очистка неиспользуемых текстур на копии карты через `TextureLib.prune_unused()`), настройку текстур карты (`IO.opt2_textures_setup()`), пересборку живых наклеек (`_rebuild_editor_decals()`), авто-захват и сохранение обложки в `PreviewTrashHelper` и покадровое обновление редактора (блокировка камеры/хоткеев при открытом окне библиотеки текстур, `TextureSpherePreview.cleanup()` и `PixelPainter.clear_session_history()` в `_exit_tree()`).
  - Ключевые функции: `_ready`, `_apply_arena_preset`, `_notification`, `_handle_close_request`, `_setup_editor_preview_capture`, `_store_editor_preview_to_cache`, `_capture_and_cache_editor_preview`, `_save_sync_compile`, `_exit_tree`, `_save_cam_state`, `_load_cam_state`, `_load_spawn_all`, `_load_pending`, `_opt_freeze_all`, `_spawn_node`, `_save_as_own_copy`, `_mark_dirty`, `_save`, `_process`, ID-генераторы (`_get_next_signal_id`, `_get_next_pattern_id`, `_get_next_gate_id`, `_get_next_oneway_id`).
  - Зависит от: `WorkerThreadPool`, `IO` (`write_map`, `pref_get`/`pref_set`), `ArenaThemes`, `PartLib`, `ARENA`.

- **Блок 2 (L563–1442): Ввод, трассировка, размещение и переключение инструментов**
  - Отвечает за горячие клавиши, мышь/камеру, призрак объекта, референс дрона и смену инструментов.
  - Ключевые функции: `_unhandled_input`, `_hotkey`, `_input`, `_ray`, `_target_pos`, `_place_pos`, `_place`, `_opt_spawn_at`, `_delete_target`, `_update_sel_zone_appearance`, `_sel_zone_update`, `_scale_step`, `_select_type`, `_rebuild_ghost`, `_tint_ghost`, `_ensure_drone_ref`, `_update_drone_ref`, `_set_tool`, `_hover_begin`, `_hover_end`, `_look`.
  - Зависит от: `Camera3D`, `PhysicsRayQueryParameters3D`, `IO.can_place_box`, `UITokens`.

- **Блок 3 (L1443–2604): Спец-диалоги объектов, менеджер паттерн-дверей и клик мыши**
  - Отвечает за настройку сигнальных связок, шлюзов, ролевых дверей, дуэльных зон, труб и паттерн-дверей.
  - Ключевые функции: `_open_sig_delay_dialog`, `_open_airlock_dialog`, `_open_role_door_dialog`, `_open_duel_zone_dialog`, `_close_duel_zone_dialog`, `_open_pipe_wall_dialog`, `_update_live_signal_plasma_alpha`, `_update_live_pattern_plasma_alpha`, `_open_pattern_door_manager`, `_render_pattern_doors_list`, `_render_pattern_door_detail`, `_add_pattern_frame_to_door`, `_delete_pattern_step`, `_renumber_pattern_steps`, `_sync_pattern_panel_after_undo`, `_remove_at`, `_remove_many`, `_mouse_button`.
  - Зависит от: `ConfirmationDialog`, `PanelContainer`, `ShaderMaterial` плазмы, `_push_undo`.

- **Блок 4 (L2605–4260+): Спринт-замеры (А → Б), визуализация связей дверей и инструмент «Линейка» (`TOOL.RULER`)**
  - Отвечает за маркеры старта/финиша спринта (`_sprint_start` включает `simple_flight_hud` без дублирующей плашки выхода), запись/просмотр попыток, траектории, линии дверей/паттернов и 3D-линейку.
  - Ключевые функции: `_ensure_sprint_markers`, `_sprint_rebuild_finish_marker`, `_sprint_start`, `_sprint_stop`, `_sprint_quick_restart`, `_sprint_process`, `_sprint_check_finish_hit`, `_on_sprint_finish_entered`, `_sprint_update_path_line`, `_sprint_load_current_run`, `_sprint_save_current_run`, `_update_door_lines`, `_update_pattern_frames_visibility`, `_ruler_ensure_nodes`, `_ruler_cleanup`, `_ruler_clear`, `_ruler_hide_badges`, `_ruler_orient_beam`, `_ruler_place_badge`, `_ruler_screen_seg_len`, `_ruler_measure_selection`, `_ruler_obj_bounds`, `_ruler_snap_to_obj`, `_ruler_pick_point`, `_ruler_click`, `_ruler_process`, `_ruler_update_3d`, `_ruler_update_panel_ui`.
  - Зависит от: `Area3D` (сигнал `body_entered`), `SmartPathLine`, `Engine.time_scale`, `ImmediateMesh`, `CylinderMesh`, `ChamferStyleBox`.

---

## `scripts/maps/editor/editor_sel.gd` (5400 строк)

Логика выделения, трансформаций (вкл. 3D-зону `map_bounds`, обновление материалов `ShaderMaterial`/`ShellPreview`, защиту от копирования/удаления и ограничения по формам/сужающемуся шару), оптимизированного пикинга/Undo (в т.ч. сохранение/откат `bounds` и `decals`), запекания, покраски и вырезания геометрии. Наследует `editor_base.gd`; наследуется дальше по цепочке в `map_editor.gd`.

- **Блок 1 (L1–688): Запекание, инстансы opt2, удаление и AABB выделения**
  - Отвечает за bake/unbake, конвертацию `inst`/`baked`, пакетное удаление и расчёт границ выделения.
  - Ключевые функции: `_fast_dup_obj`, `_objs_work_weight`, `_make_prog_modal`, `_unbake_sel`, `_bake_sel`, `_unbake_idx`, `_bake_idx`, `_opt2_make_unique`, `_opt2_convert_sel`, `_opt2_convert_legacy_baked`, `_remove_many`, `_del_hover_update`, `_del_pick`, `_sel_box_f`, `_xf_frame`, `_rot_sel_apply`, `_sel_box`, `_paint_step`.
  - Зависит от: `IO`, `PartLib`, `UITokens`, `SHAPES`.

- **Блок 2 (L689–1658): Буфер обмена, трансформация, покраска, свет и группировка**
  - Отвечает за копирование/вставку (с перелинковкой паттернов), сдвиг/поворот, покраску, лампы и группы.
  - Ключевые функции: `_paste_objects`, `_opt2_paste_core`, `_prepare_pasted_pattern_links`, `_copy_sel`, `_rotate_sel`, `_move_sel_key`, `_move_sel`, `_delete_selected`, `_paint_selected`, `_paint_target`, `_paint_node`, `_light_edit`, `_aim_start`, `_aim_apply`, `_lt_toggle_sel`, `_lt_ui_sync`, `_ungroup_sel`, `_group_sel`, `_qs_step`, `_toggle_select`, `_clear_sel`.
  - Зависит от: `PartLib`, `Undo`-механизма, узлов света/материалов сцены.

- **Блок 3 (L1659–2859): Пространственный пикинг opt2, заморозка, подсветка выделения и Undo/Redo**
  - Отвечает за grid-кэш лучевого пикинга, thaw/refreeze, 3D-плазменную шейдерную обводку в стиле плазмы зоны с `MODEL_NORMAL_MATRIX` и настройками цвета/масштаба (`_sel_glow_col`, `_sel_glow_scale`), рекурсивное наложение `material_overlay` (`_set_sel_overlay_recursive`), адаптацию яркости и журнальный Undo/Redo.
  - Ключевые функции: `_opt2_pk_begin`, `_opt2_pk_pump`, `_opt2_pk_tick`, `_opt2_pk_cast`, `_opt2_ray_idx`, `_opt2_ray_resolve`, `_opt_thaw`, `_opt_refreeze`, `_opt_apply_diff`, `_calc_node_luminance`, `_sel_lum_process`, `_get_sel_overlay_mat`, `_update_sel_overlay_params`, `_set_sel_overlay_recursive`, `_mark_sel`, `_redo_step`, `_undo_step`, `_push_undo`, `_opt2_undo_begin`, `_opt2_undo_commit`, `_opt2_step_apply`, `_clear_all`, `_remove_at`.
  - Зависит от: `Opt2Prof`, `PartLib`, `IO.opt2_carved_verts`, `ShaderMaterial`.

- **Блок 4 (L2855–5400): Текстуры, свечение, «Цех покраски», наклейки, вырезание силуэтом и режим отверстий**
  - Отвечает за текстурирование (в т.ч. библиотеку текстур `_apply_lib_tex_to_selected()` с масштабом/поворотом `tex_rot`, `_tex_sync_from_sel()`, защиту раскрашенных объектов и шаблонов через `IO.is_obj_painted()` с флагом `tex_override_paint` и уведомлением при выключенном `_tex_allow_override_paint`, `is_lib_tex` в `_paint_node()`/`_tex_apply_selected()`/`_emit_apply_selected()`), свечение, интеграцию с «Цехом покраски» (`pp.base_materials_applied` для основы/материала/поворота/глянца, `pp.multi_applied` и `pp.decals_applied` для покраски и живых наклеек в одной группе Undo `"Цех покраски"`), CSG/mesh-вырезание силуэтом (с запеканием 1:1 и масштабно-независимым упрощением до 1500 треугольников) и пробивание сквозных отверстий.
  - Ключевые функции: `_tex_apply_selected`, `_apply_lib_tex_to_selected`, `_tex_sync_from_sel`, `_emit_apply_selected`, `_emit_sync_from_sel`, `_open_pixel_painter`, `_bake_csg_mesh_1to1`, `_make_csg_mesh_node`, `_apply_cutter_material`, `_start_cut_mode`, `_cancel_cut_mode`, `_apply_cut_mode`, `_obj_world_aabb_by_idx`, `_punch_hole_at`, `_hole_ensure_preview`, `_hole_preview_update`, `_hole_wheel`, `_hole_click`, `_toggle_hole_mode`.
  - Зависит от: `StandardMaterial3D`, `ShaderMaterial` (`TextureLib`), `ArrayMesh`, `_ray`, `_opt2_ray_resolve`.

---

## Неясное
- Нет.
