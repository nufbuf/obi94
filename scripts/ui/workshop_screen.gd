extends Control
const I18nScript = preload("res://scripts/core/i18n.gd")

const IO = preload("res://scripts/maps/custom_map_io.gd")
const AuthorCrypto = preload("res://scripts/maps/author_crypto.gd")
const TrustStore = preload("res://scripts/maps/trust_store.gd")
const ARENA = preload("res://maps/test_arena/map.tscn")
const UITheme = preload("res://ui/theme/ui_theme.tres")
const ConfirmDialogScene = preload("res://ui/components/confirm_dialog.tscn")
const PreviewTrashHelper = preload("res://scripts/ui/preview_trash_helper.gd")
const DUEL_COLOR := Color("#FF9F1C")
const FREEZE_COLOR := Color(0.26, 0.85, 1.0)
const SHOT_VIEWS := PreviewTrashHelper.SHOT_VIEWS

signal play_requested(path: String)
signal edit_requested(path: String)
signal new_requested(map_name: String, map_type: String, world_mode: String)
signal closed()

var _selected_map: Dictionary = {}
var _all_maps: Array = []
var _map_by_path: Dictionary = {}
var _tile_by_path: Dictionary = {}
var _tile_sig_by_path: Dictionary = {}
var _thumb_queued_paths: Dictionary = {}
var _last_dir_sig: String = ""
var _view_catalog: VBoxContainer
var _view_detail: VBoxContainer
var _view_manage: VBoxContainer
var _view_trash: VBoxContainer
var _cards_grid: GridContainer
var _create_panel: PanelContainer
var _filter_type: OptionButton
var _search_scope: OptionButton
var _sort_by: OptionButton
var _search_edit: LineEdit
var _create_type: OptionButton
var _loading_panel: PanelContainer
var _loading_lbl: Label
var _loading_bar: ProgressBar
var _render_banner: PanelContainer
var _render_spin_lbl: Label
var _render_banner_lbl: Label
var _render_banner_bar: ProgressBar
var _spin_timer: float = 0.0
var _spin_idx: int = 0
var _select_mode: bool = false
var _selected_paths: Dictionary = {} # path -> Dictionary (meta)
var _btn_select_mode: Button
var _btn_trash_view: Button
var _bulk_bar: PanelContainer
var _bulk_lbl: Label
var _trash_list_vb: VBoxContainer
var _trash_empty_lbl: Label
var _confirm_dlg: AcidConfirmDialog
var _pending_forever_id: String = ""
var _trash_detail_item: Dictionary = {}
var _btn_det_back: Button
var _det_row1: HBoxContainer
var _det_trash_row: HBoxContainer
var _thumb_queue: Array = []
var _thumb_worker_gen: int = 0
var _thumb_worker_running: bool = false
var _search_resume_gen: int = 0
var _search_pause_until_msec: int = 0
var _render_gen: int = 0
var _cat_scroll: ScrollContainer = null
var _detail_title: Label
var _detail_type: Label
var _btn_details_toggle: Button
var _details_box: PanelContainer
var _details_lbl: Label
var _btn_copy_map: Button
var _manage_status: Label
var _my_id_lbl: Label
var _shot: TextureRect
var _shot_lbl: Label
var _desc: Label
var _btn_play: Button
var _btn_edit: Button
var _btn_dl: Button
var _name_edit: LineEdit
var _status: Label
var _dir_lbl: Label
var _dialog: FileDialog
var _dir_dialog: FileDialog
var _shots: Array = []
var _shot_idx := 0
var _gen := 0
var _cache: Dictionary = {}
var _shot_note := ""
var _btn_load_preview: Button
var _preview_progress: ProgressBar
var _preview_box: VBoxContainer
var _img_dialog: FileDialog
var _btn_upload_preview: Button
var _btn_remove_preview: Button
var _btn_render_3d: Button
var _key_export_dlg: FileDialog
var _key_import_dlg: FileDialog
const SUPPORTED_IMG_EXTS: Array[String] = ["png", "jpg", "jpeg", "webp", "bmp", "tga", "svg"]
const HEAVY_PREVIEW := 150
const HEAVY_BYTES := 100 * 1024
const MAX_MAPS_LOAD := 500
const MAX_MAP_FILE_BYTES := 15 * 1024 * 1024
const MAX_MAP_OBJECTS := 25000

var _limit_banner: PanelContainer
var _limit_lbl: Label
var _btn_limit_warn: Button
var _limit_collapsed: bool = false
var _has_limit_warning: bool = false
var _thumb_queue_idx: int = 0

static func _format_size(bytes: int) -> String:
	if bytes <= 0:
		return "—"
	if bytes < 1024:
		return I18nScript.t("%d B") % bytes
	if bytes < 1024 * 1024:
		return I18nScript.t("%.1f KB") % (float(bytes) / 1024.0)
	return I18nScript.t("%.1f MB") % (float(bytes) / (1024.0 * 1024.0))

func _is_heavy_map(m: Dictionary) -> bool:
	if m.is_empty() or m.has("builtin"):
		return false
	var cnt := int(m.get("count", 0))
	var sz := int(m.get("file_size", 0))
	return cnt > HEAVY_PREVIEW or sz > HEAVY_BYTES

func _get_map_base_path(m: Dictionary) -> String:
	if m.is_empty():
		return ""
	if m.has("builtin"):
		return IO.maps_dir().path_join("builtin_arena")
	var p := str(m.get("path", ""))
	return p.get_basename()

func _find_custom_previews(m: Dictionary) -> PackedStringArray:
	if m.has("_trash_sidecars") and m["_trash_sidecars"] is PackedStringArray:
		return m["_trash_sidecars"]
	return PreviewTrashHelper.find_all_custom_previews(_get_map_base_path(m))

func _has_custom_preview(m: Dictionary) -> bool:
	return not _find_custom_previews(m).is_empty()

## Проверяет, принадлежит ли карта другому автору (по подписи или флагу защиты).
func _is_foreign_map(m: Dictionary, my_id: String = "") -> bool:
	if m.is_empty() or m.has("builtin"):
		return true
	var cur_id: String = my_id if not my_id.is_empty() else AuthorCrypto.get_my_author_id()
	var aid: String = str(m.get("author_id", ""))
	var has_sig: bool = bool(m.get("has_sig", false))
	var prot: bool = bool(m.get("protected", false))
	if has_sig and not aid.is_empty():
		return aid != cur_id
	if prot:
		return true
	return false

## Если на обложку чужой карты уже загружены фото — менять или удалять их может только её автор.
func _can_modify_cover(m: Dictionary, my_id: String = "") -> bool:
	if m.is_empty() or m.has("builtin"):
		return false
	if _has_custom_preview(m) and _is_foreign_map(m, my_id):
		return false
	return true

func _get_limits() -> Dictionary:
	var ss = get_node_or_null("/root/SettingsService") if is_inside_tree() else null
	if ss:
		return {
			"max_maps": int(ss.limit_maps_count),
			"max_mb": int(ss.limit_map_mb),
			"max_bytes": int(ss.limit_map_mb) * 1024 * 1024,
			"max_objs": int(ss.limit_map_objects),
		}
	return {"max_maps": MAX_MAPS_LOAD, "max_mb": 15, "max_bytes": MAX_MAP_FILE_BYTES, "max_objs": MAX_MAP_OBJECTS}

func _is_over_limit_map(m: Dictionary) -> bool:
	if m.is_empty() or m.has("builtin"):
		return false
	var lim := _get_limits()
	return int(m.get("count", 0)) > int(lim["max_objs"]) or int(m.get("file_size", 0)) > int(lim["max_bytes"])

func _load_preview_texture(file_path: String) -> Texture2D:
	return PreviewTrashHelper.load_image_texture(file_path, 1920, 1080)

func _load_custom_preview_textures(m: Dictionary) -> Array:
	var files := _find_custom_previews(m)
	var textures: Array = []
	for f in files:
		var tex := _load_preview_texture(f)
		if tex != null:
			textures.append(tex)
	return textures

func _ready() -> void:
	_build_ui()
	visibility_changed.connect(func():
		if visible:
			_select_mode = false
			_selected_paths.clear()
			_switch_view("catalog")
			refresh()
		else:
			_thumb_worker_gen += 1
			_thumb_worker_running = false
	)
	_switch_view("catalog")
	if visible:
		refresh()

func _switch_view(view_name: String) -> void:
	if view_name != "catalog":
		_thumb_worker_gen += 1
		_thumb_worker_running = false
	if view_name != "detail":
		_gen += 1
	if _view_catalog: _view_catalog.visible = (view_name == "catalog")
	if _view_detail: _view_detail.visible = (view_name == "detail")
	if _view_manage: _view_manage.visible = (view_name == "manage")
	if _view_trash: _view_trash.visible = (view_name == "trash")
	if view_name == "manage" and _my_id_lbl:
		_my_id_lbl.text = I18nScript.t("Your Author ID: %s") % AuthorCrypto.format_code(AuthorCrypto.get_my_author_id())
	if view_name == "trash":
		_refresh_trash_view()
	_update_bulk_ui()

func _set_status(msg: String) -> void:
	if _status:
		_status.text = msg
	if _manage_status:
		_manage_status.text = msg

func _update_trash_button() -> void:
	if _btn_trash_view:
		var cnt := PreviewTrashHelper.count_trash("maps")
		_btn_trash_view.text = I18nScript.t("TRASH (%d)") % cnt if cnt > 0 else I18nScript.t("TRASH")
		UIIcons.set_button_icon(_btn_trash_view, "trash", 16)

## Быстрое обновление режима выбора без пересоздания плиток (без лагов)
func _refresh_select_visuals() -> void:
	if _cards_grid == null:
		_update_bulk_ui()
		return
	for tile in _cards_grid.get_children():
		if not tile.has_meta("sel_chk"):
			continue
		var c := tile.get_meta("sel_chk") as CheckBox
		if not is_instance_valid(c):
			continue
		var p := str(tile.get_meta("sel_path"))
		var want: bool = _selected_paths.has(p)
		c.visible = _select_mode
		if c.button_pressed != want:
			c.set_pressed_no_signal(want)
		var sb := tile.get_meta("sel_sb") as ChamferStyleBox
		if sb:
			sb.border_color = UI.ACCENT_PRIMARY if want else UI.BORDER_DEFAULT
			(tile as Control).add_theme_stylebox_override("panel", sb)
		if _select_mode:
			_set_tile_nav_visible(tile, false)
	_update_bulk_ui()

func _update_bulk_ui() -> void:
	if _btn_select_mode:
		_btn_select_mode.text = I18nScript.t("CANCEL SELECT") if _select_mode else I18nScript.t("SELECT")
		UIIcons.set_button_icon(_btn_select_mode, "close" if _select_mode else "check", 16)
	if _bulk_bar:
		_bulk_bar.visible = _select_mode and (_view_catalog != null and _view_catalog.visible)
	if _bulk_lbl:
		_bulk_lbl.text = I18nScript.t("Selected maps: %d") % _selected_paths.size()

func _disk_key_for_map(m: Dictionary) -> String:
	return PreviewTrashHelper.cache_key_for_map(m)

func _tile_sig_for_map(m: Dictionary, over_limit: bool) -> String:
	var p := str(m.get("path", ""))
	var cust_p := PreviewTrashHelper.find_first_custom_preview(_get_map_base_path(m))
	var cust_mtime := FileAccess.get_modified_time(cust_p) if not cust_p.is_empty() else 0
	if m.has("builtin"):
		return "builtin|%s|%d" % [cust_p, cust_mtime]
	var mtime := FileAccess.get_modified_time(p)
	return "%s|%d|%d|%s|%s|%d|%d" % [
		p, mtime, int(m.get("file_size", 0)), str(m.get("name", "")), cust_p, cust_mtime, int(over_limit)
	]

func refresh() -> void:
	_render_gen += 1
	var my_rgen := _render_gen
	PreviewTrashHelper.purge_expired("maps")
	_update_trash_button()
	var ss = get_node_or_null("/root/SettingsService")
	if ss:
		ss.begin_limits_probe()
	var lim := _get_limits()
	var max_maps: int = int(lim["max_maps"])
	var list: Array = IO.builtin_maps_meta()
	var custom_list := await IO.list_maps_async(get_tree())
	if my_rgen != _render_gen or not is_inside_tree():
		if ss: ss.end_limits_probe()
		return
	var limit_msgs: PackedStringArray = []
	if ss and ss.limits_auto_reset_notice:
		limit_msgs.append(I18nScript.t("A freeze or crash was detected with raised limits — all limits have been automatically reset to defaults."))
		ss.limits_auto_reset_notice = false
	if custom_list.size() > max_maps:
		limit_msgs.append(I18nScript.t("Folder has %d maps (limit %d) — showing the first %d. Remove extra maps from the folder.") % [custom_list.size(), max_maps, max_maps])
		custom_list = custom_list.slice(0, max_maps)
	var over_cnt := 0
	for cm in custom_list:
		if _is_over_limit_map(cm):
			over_cnt += 1
	if over_cnt > 0:
		limit_msgs.append(I18nScript.t("%d map(s) exceed the size limit (>%d MB or >%d objects) — auto-render disabled to prevent freezes.") % [over_cnt, int(lim["max_mb"]), int(lim["max_objs"])])
	_has_limit_warning = not limit_msgs.is_empty()
	if _limit_lbl:
		_limit_lbl.text = "\n".join(limit_msgs)
	_sync_limit_banner_vis()
	list.append_array(custom_list)

	var maps_d := IO.maps_dir()
	PreviewTrashHelper.begin_dir_scan(maps_d)
	var new_by_path: Dictionary = {}
	var new_sig_by_path: Dictionary = {}
	var sig_parts := PackedStringArray([maps_d, str(max_maps), str(int(lim["max_mb"])), str(int(lim["max_objs"]))])
	for m in list:
		var mp := str(m.get("path", ""))
		if mp.is_empty():
			continue
		var over := _is_over_limit_map(m)
		var m_mtime: int = 0 if m.has("builtin") else int(FileAccess.get_modified_time(mp))
		m["_mtime"] = m_mtime
		var t_sig := _tile_sig_for_map(m, over)
		new_by_path[mp] = m
		new_sig_by_path[mp] = t_sig
		sig_parts.append(t_sig)
	var dir_sig := ";".join(sig_parts)

	if _dir_lbl:
		_dir_lbl.text = I18nScript.t("Maps folder: %s") % IO.real_dir()

	if dir_sig == _last_dir_sig and _cards_grid != null and not _tile_by_path.is_empty() and not _all_maps.is_empty():
		PreviewTrashHelper.end_dir_scan(maps_d)
		if _loading_panel: _loading_panel.visible = false
		if not _thumb_queue.is_empty():
			_start_thumb_worker()
		elif ss:
			ss.end_limits_probe()
		return

	_all_maps = list
	_map_by_path = new_by_path

	var removed_paths: Array[String] = []
	for existing_mp in _tile_by_path:
		var mp_s := str(existing_mp)
		if not new_by_path.has(mp_s) or str(_tile_sig_by_path.get(mp_s, "")) != str(new_sig_by_path.get(mp_s, "")):
			removed_paths.append(mp_s)
	for mp_s in removed_paths:
		var old_tile := _tile_by_path.get(mp_s) as Node
		if is_instance_valid(old_tile):
			old_tile.queue_free()
		_tile_by_path.erase(mp_s)
		_tile_sig_by_path.erase(mp_s)
		_thumb_queued_paths.erase(mp_s)
		if not new_by_path.has(mp_s):
			_selected_paths.erase(mp_s)

	var to_create: Array[String] = []
	for m in _all_maps:
		var mp_s := str(m.get("path", ""))
		if not mp_s.is_empty() and not _tile_by_path.has(mp_s):
			to_create.append(mp_s)

	if not to_create.is_empty():
		var total_new := to_create.size()
		if total_new > 12 and _loading_panel:
			_loading_panel.visible = true
			if _loading_lbl: _loading_lbl.text = I18nScript.t("Loading maps… %d / %d") % [0, total_new]
			if _loading_bar: _loading_bar.value = 15.0
		for i in range(total_new):
			if my_rgen != _render_gen or not is_inside_tree():
				PreviewTrashHelper.end_dir_scan(maps_d)
				return
			var mp_s := to_create[i]
			var m_item: Dictionary = _map_by_path[mp_s]
			var tile := _create_map_tile(m_item)
			_tile_by_path[mp_s] = tile
			_tile_sig_by_path[mp_s] = str(new_sig_by_path.get(mp_s, ""))
			if _cards_grid:
				_cards_grid.add_child(tile)
			if (i + 1) % 12 == 0 and total_new > 12:
				if _loading_lbl: _loading_lbl.text = I18nScript.t("Loading maps… %d / %d") % [i + 1, total_new]
				if _loading_bar: _loading_bar.value = 20.0 + 80.0 * float(i + 1) / float(total_new)
				if get_tree() == null:
					PreviewTrashHelper.end_dir_scan(maps_d)
					return
				await get_tree().process_frame
				if my_rgen != _render_gen or not is_inside_tree():
					PreviewTrashHelper.end_dir_scan(maps_d)
					return

	PreviewTrashHelper.end_dir_scan(maps_d)
	if my_rgen != _render_gen or not is_inside_tree():
		return
	if _loading_panel:
		_loading_panel.visible = false
	_last_dir_sig = dir_sig
	_apply_filters_and_render()
	_start_thumb_worker()

func _get_map_search_codes(m: Dictionary) -> Dictionary:
	if m.has("_search_codes_cached"):
		return m["_search_codes_cached"] as Dictionary
	var is_b: bool = m.has("builtin")
	var m_path := str(m.get("path", ""))
	var csha := ""
	var aid := ""
	if is_b:
		csha = IO.BUILTIN_MAP_CODE
		aid = IO.BUILTIN_AUTHOR_ID
	else:
		csha = str(m.get("content_sha", ""))
		if csha.is_empty():
			csha = IO.get_map_code(m)
		aid = str(m.get("author_id", ""))
		if aid.is_empty():
			aid = IO.compute_fallback_author_id(str(m.get("creator", "")), m, m_path)
	var map_norm := csha.strip_edges().to_upper().replace("-", "")
	var aid_norm := aid.strip_edges().to_upper().replace("-", "")
	var res := {"map": map_norm, "author": aid_norm}
	m["_search_codes_cached"] = res
	return res

func _pause_thumb_worker_for_input() -> void:
	_search_pause_until_msec = Time.get_ticks_msec() + 1200
	if _thumb_worker_running and PreviewTrashHelper.priority_dkey.is_empty():
		_thumb_worker_gen += 1
		_thumb_worker_running = false
	_schedule_thumb_worker_resume()

func _schedule_thumb_worker_resume() -> void:
	_search_resume_gen += 1
	var my_sgen := _search_resume_gen
	if not is_inside_tree() or get_tree() == null:
		return
	await get_tree().create_timer(1.25).timeout
	if my_sgen != _search_resume_gen or not is_inside_tree() or not visible:
		return
	if _view_catalog != null and not _view_catalog.visible:
		return
	if Time.get_ticks_msec() < _search_pause_until_msec:
		return
	if not _thumb_queue.is_empty() and not _thumb_worker_running:
		_start_thumb_worker()

func _map_activity_ts(m: Dictionary) -> int:
	var mp := str(m.get("path", ""))
	var rec_t := PreviewTrashHelper.get_recent_map_time(mp)
	var mt := int(m.get("_mtime", 0))
	var cr := int(m.get("created", 0))
	return maxi(rec_t, maxi(mt, cr))

func _apply_filters_and_render(_rgen: int = -1) -> void:
	var q_raw := _search_edit.text.strip_edges() if _search_edit else ""
	var q_low := q_raw.to_lower()
	var q_code := q_raw.to_upper().replace("-", "").replace(" ", "")
	var scope_idx: int = _search_scope.selected if _search_scope else 0
	var filter_idx: int = _filter_type.selected if _filter_type else 0
	var sort_idx: int = _sort_by.selected if _sort_by else 0

	var visible_paths: Array[String] = []
	for m in _all_maps:
		var mp := str(m.get("path", ""))
		if mp.is_empty():
			continue
		var mt: String = IO.get_map_type(m)
		if filter_idx == 1 and mt != IO.MAP_TYPE_FOOTBALL:
			continue
		if filter_idx == 2 and mt != IO.MAP_TYPE_DUEL:
			continue
		if filter_idx == 3 and mt != IO.MAP_TYPE_FREEZE:
			continue
		if filter_idx == 4 and mt != IO.MAP_TYPE_FREE_FLIGHT:
			continue
		if not q_raw.is_empty():
			var ok_q := false
			var match_name := str(m.get("name", "")).to_lower().contains(q_low)
			if scope_idx == 1:
				ok_q = match_name
			else:
				var codes := _get_map_search_codes(m)
				var match_map := not q_code.is_empty() and str(codes.get("map", "")).contains(q_code)
				var match_author := not q_code.is_empty() and str(codes.get("author", "")).contains(q_code)
				if scope_idx == 2:
					ok_q = match_map
				elif scope_idx == 3:
					ok_q = match_author
				else:
					ok_q = match_name or match_map or match_author
			if not ok_q:
				continue
		visible_paths.append(mp)

	var activity_by_path: Dictionary = {}
	if sort_idx == 0:
		for mp in visible_paths:
			activity_by_path[mp] = _map_activity_ts(_map_by_path.get(mp, {}))

	visible_paths.sort_custom(func(pa: String, pb: String) -> bool:
		var a: Dictionary = _map_by_path.get(pa, {})
		var b: Dictionary = _map_by_path.get(pb, {})
		match sort_idx:
			0: # Сначала недавние (последний заход или правка)
				var ra: int = int(activity_by_path.get(pa, 0))
				var rb: int = int(activity_by_path.get(pb, 0))
				if ra != rb:
					return ra > rb
				if a.has("builtin") != b.has("builtin"):
					return a.has("builtin")
				return int(a.get("created", 0)) > int(b.get("created", 0))
			1: # По дате (новые)
				if a.has("builtin") != b.has("builtin"):
					return a.has("builtin")
				return int(a.get("created", 0)) > int(b.get("created", 0))
			2: # По дате (старые)
				return int(a.get("created", 0)) < int(b.get("created", 0))
			3: # По весу (лёгкие)
				return int(a.get("file_size", 0)) < int(b.get("file_size", 0))
			4: # По весу (тяжёлые)
				return int(a.get("file_size", 0)) > int(b.get("file_size", 0))
			5: # По названию
				return str(a.get("name", "")).naturalnocasecmp_to(str(b.get("name", ""))) < 0
		return false
	)

	var visible_set: Dictionary = {}
	for mp in visible_paths:
		visible_set[mp] = true

	for mp in _tile_by_path:
		var tile := _tile_by_path[mp] as Control
		if is_instance_valid(tile) and not visible_set.has(mp):
			tile.visible = false

	if _cards_grid:
		var order_idx := 0
		for mp in visible_paths:
			var tile := _tile_by_path.get(mp) as Control
			if is_instance_valid(tile):
				tile.visible = true
				if tile.get_index() != order_idx:
					_cards_grid.move_child(tile, order_idx)
				order_idx += 1

	if not _thumb_queue.is_empty() and not _thumb_worker_running and _view_catalog != null and _view_catalog.visible:
		if Time.get_ticks_msec() >= _search_pause_until_msec:
			_start_thumb_worker()
		else:
			_schedule_thumb_worker_resume()

func _make_tile_pill_btn(label_txt: String, tip_txt: String, copy_val: String, text_col: Color) -> Button:
	var b := Button.new()
	b.text = label_txt
	b.tooltip_text = tip_txt
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(0.0, 24.0)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", text_col)
	b.add_theme_color_override("font_hover_color", UI.ACCENT_PRIMARY)
	b.add_theme_color_override("font_pressed_color", UI.ACCENT_PRIMARY)

	var sb_n := ChamferStyleBox.new()
	sb_n.fill_color = UI.BG_MAIN
	sb_n.border_color = UI.BORDER_DEFAULT
	sb_n.border_width = 1.0
	sb_n.cut_size = UI.CUT_XS
	sb_n.content_margin_left = 8.0
	sb_n.content_margin_right = 8.0
	sb_n.content_margin_top = 2.0
	sb_n.content_margin_bottom = 2.0

	var sb_h := sb_n.duplicate() as ChamferStyleBox
	sb_h.fill_color = UI.BG_PANEL_ALT
	sb_h.border_color = UI.ACCENT_PRIMARY

	b.add_theme_stylebox_override("normal", sb_n)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb_h)
	b.add_theme_stylebox_override("focus", sb_h)

	if not copy_val.is_empty():
		b.set_meta("base_text", label_txt)
		b.set_meta("copy_gen", 0)
		b.pressed.connect(func():
			DisplayServer.clipboard_set(copy_val)
			var next_gen := int(b.get_meta("copy_gen", 0)) + 1
			b.set_meta("copy_gen", next_gen)
			b.text = I18nScript.t("COPIED!")
			b.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
			if is_inside_tree() and get_tree() != null:
				await get_tree().create_timer(1.1).timeout
				if is_instance_valid(b) and int(b.get_meta("copy_gen", 0)) == next_gen:
					b.text = str(b.get_meta("base_text", label_txt))
					b.add_theme_color_override("font_color", text_col)
		)
	return b

func _make_tile_nav_btn(arrow_txt: String) -> Button:
	var b := Button.new()
	b.text = arrow_txt
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 14)
	b.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	b.add_theme_color_override("font_hover_color", UI.ACCENT_PRIMARY)
	b.add_theme_color_override("font_pressed_color", UI.ACCENT_PRIMARY)

	var sb_n := ChamferStyleBox.new()
	sb_n.fill_color = Color(0.05, 0.05, 0.06, 0.82)
	sb_n.border_color = UI.BORDER_DEFAULT
	sb_n.border_width = 1.0
	sb_n.cut_size = UI.CUT_XS
	sb_n.content_margin_left = 4.0
	sb_n.content_margin_right = 4.0
	sb_n.content_margin_top = 2.0
	sb_n.content_margin_bottom = 2.0

	var sb_h := sb_n.duplicate() as ChamferStyleBox
	sb_h.fill_color = Color(0.11, 0.11, 0.13, 0.94)
	sb_h.border_color = UI.ACCENT_PRIMARY

	b.add_theme_stylebox_override("normal", sb_n)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb_h)
	b.add_theme_stylebox_override("focus", sb_h)
	return b

func _update_tile_shot_badge(tile: Control) -> void:
	if not is_instance_valid(tile):
		return
	var badge_lbl := tile.get_meta("shot_badge_lbl", null) as Label
	var shots_val = tile.get_meta("thumb_shots", [])
	var shots: Array = shots_val if shots_val is Array else []
	var idx := int(tile.get_meta("shot_idx", 0))
	var total := maxi(1, shots.size())
	idx = clampi(idx, 0, total - 1)
	if is_instance_valid(badge_lbl):
		badge_lbl.text = "%d/%d" % [idx + 1, total]
	var can_cycle := shots.size() > 1 or (not bool(tile.get_meta("has_custom_cover", false)) and not bool(tile.get_meta("over_limit", false)) and not PreviewTrashHelper.is_render_skipped(str(tile.get_meta("dkey", ""))))
	tile.set_meta("can_cycle_shots", can_cycle)

func _set_tile_nav_visible(tile: Control, show: bool) -> void:
	if not is_instance_valid(tile):
		return
	var nav := tile.get_meta("nav_overlay", null) as Control
	if not is_instance_valid(nav):
		return
	var want_show := show and not _select_mode and bool(tile.get_meta("can_cycle_shots", true))
	if bool(tile.get_meta("nav_shown", false)) == want_show:
		return
	tile.set_meta("nav_shown", want_show)
	var old_tw = tile.get_meta("nav_tween") if tile.has_meta("nav_tween") else null
	if old_tw is Tween and is_instance_valid(old_tw):
		old_tw.kill()
	if not tile.is_inside_tree():
		nav.visible = want_show
		nav.modulate.a = 1.0 if want_show else 0.0
		return
	var tw := tile.create_tween()
	tile.set_meta("nav_tween", tw)
	if want_show:
		nav.visible = true
		tw.tween_property(nav, "modulate:a", 1.0, UI.ANIM_FAST)
	else:
		tw.tween_property(nav, "modulate:a", 0.0, UI.ANIM_FAST)
		tw.tween_callback(func():
			if is_instance_valid(nav) and is_instance_valid(tile) and not bool(tile.get_meta("nav_shown", false)):
				nav.visible = false
		)

func _sync_tile_hover(tile: Control) -> void:
	if not is_instance_valid(tile) or not tile.is_inside_tree():
		return
	var hovered := Rect2(Vector2.ZERO, tile.size).has_point(tile.get_local_mouse_position())
	var sb_norm := tile.get_meta("sel_sb", null) as ChamferStyleBox
	var sb_hover := tile.get_meta("hover_sb", null) as ChamferStyleBox
	if hovered:
		if sb_hover:
			tile.add_theme_stylebox_override("panel", sb_hover)
	else:
		var m_path := str(tile.get_meta("sel_path", ""))
		if sb_norm:
			sb_norm.border_color = UI.ACCENT_PRIMARY if _selected_paths.has(m_path) else UI.BORDER_DEFAULT
			tile.add_theme_stylebox_override("panel", sb_norm)
	_set_tile_nav_visible(tile, hovered)

func _create_map_tile(m: Dictionary) -> Control:
	var mt: String = IO.get_map_type(m)
	var is_duel: bool = (mt == IO.MAP_TYPE_DUEL)
	var is_freeze: bool = (mt == IO.MAP_TYPE_FREEZE)
	var is_b: bool = m.has("builtin")
	var m_path := str(m.get("path", ""))
	var csha := str(m.get("content_sha", ""))
	var aid := str(m.get("author_id", ""))
	if is_b:
		csha = IO.BUILTIN_MAP_CODE
		aid = IO.BUILTIN_AUTHOR_ID
	else:
		if csha.is_empty():
			csha = IO.get_map_code(m)
		if aid.is_empty():
			aid = IO.compute_fallback_author_id(str(m.get("creator", "")), m, m_path)
	var map_code_fmt := IO.BUILTIN_MAP_CODE if is_b else AuthorCrypto.format_code(csha, 4, 8)
	var author_code_short := IO.BUILTIN_AUTHOR_ID if is_b else AuthorCrypto.format_code(aid, 4, 8)
	var author_code_full := IO.BUILTIN_AUTHOR_ID if is_b else AuthorCrypto.format_code(aid)
	var creator_name := str(m.get("creator", "—"))
	var map_name := str(m.get("name", I18nScript.t("Map")))

	var tile := PanelContainer.new()
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.custom_minimum_size = Vector2(280.0, 0.0)
	tile.clip_contents = true
	tile.mouse_filter = Control.MOUSE_FILTER_PASS
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var sb_norm := ChamferStyleBox.new()
	sb_norm.fill_color = UI.BG_PANEL
	sb_norm.border_color = UI.ACCENT_PRIMARY if _selected_paths.has(m_path) else UI.BORDER_DEFAULT
	sb_norm.border_width = UI.BORDER_W
	sb_norm.cut_size = UI.CUT_PANEL
	sb_norm.content_margin_left = UI.SPACE_16
	sb_norm.content_margin_right = UI.SPACE_16
	sb_norm.content_margin_top = UI.SPACE_16
	sb_norm.content_margin_bottom = UI.SPACE_16

	var sb_hover := ChamferStyleBox.new()
	sb_hover.fill_color = UI.BG_PANEL_ALT
	sb_hover.border_color = UI.ACCENT_PRIMARY
	sb_hover.border_width = UI.BORDER_W
	sb_hover.cut_size = UI.CUT_PANEL
	sb_hover.content_margin_left = UI.SPACE_16
	sb_hover.content_margin_right = UI.SPACE_16
	sb_hover.content_margin_top = UI.SPACE_16
	sb_hover.content_margin_bottom = UI.SPACE_16

	tile.add_theme_stylebox_override("panel", sb_norm)
	tile.set_meta("sel_sb", sb_norm)
	tile.set_meta("hover_sb", sb_hover)
	tile.set_meta("sel_path", m_path)

	var card_vb := VBoxContainer.new()
	card_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_vb.add_theme_constant_override("separation", UI.SPACE_8)
	tile.add_child(card_vb)

	# Верхняя часть плитки: точное 16:9 под ширину плитки + плавные стрелочки 1/5
	var thumb_box := PanelContainer.new()
	thumb_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb_box.custom_minimum_size = Vector2(0.0, 200.0)
	thumb_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thumb_box.clip_contents = true
	thumb_box.resized.connect(func():
		var h := roundf(thumb_box.size.x * 9.0 / 16.0)
		if h > 60.0 and absf(thumb_box.custom_minimum_size.y - h) > 2.0:
			thumb_box.custom_minimum_size.y = h
	)
	var t_sb := ChamferStyleBox.new()
	t_sb.fill_color = UI.BG_MAIN
	t_sb.border_color = UI.BORDER_DEFAULT
	t_sb.border_width = 1.0
	t_sb.cut_size = UI.CUT_XS
	thumb_box.add_theme_stylebox_override("panel", t_sb)
	card_vb.add_child(thumb_box)

	var thumb := TextureRect.new()
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	thumb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thumb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb_box.add_child(thumb)

	var overlay := Control.new()
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	overlay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	thumb_box.add_child(overlay)

	var nav_overlay := Control.new()
	nav_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	nav_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav_overlay.modulate.a = 0.0
	nav_overlay.visible = false
	overlay.add_child(nav_overlay)

	var btn_prev := _make_tile_nav_btn("◀")
	btn_prev.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	btn_prev.offset_left = 6.0
	btn_prev.offset_top = -18.0
	btn_prev.offset_right = 36.0
	btn_prev.offset_bottom = 18.0
	btn_prev.tooltip_text = I18nScript.t("Previous angle")
	btn_prev.pressed.connect(func(): _step_tile_shot(tile, -1))
	nav_overlay.add_child(btn_prev)

	var btn_next := _make_tile_nav_btn("▶")
	btn_next.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	btn_next.offset_left = -36.0
	btn_next.offset_top = -18.0
	btn_next.offset_right = -6.0
	btn_next.offset_bottom = 18.0
	btn_next.tooltip_text = I18nScript.t("Next angle")
	btn_next.pressed.connect(func(): _step_tile_shot(tile, 1))
	nav_overlay.add_child(btn_next)

	var shot_badge := PanelContainer.new()
	shot_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shot_badge.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	shot_badge.offset_left = -26.0
	shot_badge.offset_top = -28.0
	shot_badge.offset_right = 26.0
	shot_badge.offset_bottom = -6.0
	var sb_badge := ChamferStyleBox.new()
	sb_badge.fill_color = Color(0.05, 0.05, 0.06, 0.82)
	sb_badge.border_color = UI.BORDER_DEFAULT
	sb_badge.border_width = 1.0
	sb_badge.cut_size = UI.CUT_XS
	sb_badge.content_margin_left = 6.0
	sb_badge.content_margin_right = 6.0
	sb_badge.content_margin_top = 1.0
	sb_badge.content_margin_bottom = 1.0
	shot_badge.add_theme_stylebox_override("panel", sb_badge)
	nav_overlay.add_child(shot_badge)

	var shot_badge_lbl := Label.new()
	shot_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shot_badge_lbl.text = "1/1"
	shot_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shot_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	shot_badge_lbl.add_theme_font_size_override("font_size", 12)
	shot_badge_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	shot_badge.add_child(shot_badge_lbl)

	# Нижняя панель: слева иконка режима, по центру плашка названия, справа двухъярусный блок кодов
	var bot_hb := HBoxContainer.new()
	bot_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_hb.add_theme_constant_override("separation", UI.SPACE_8)
	card_vb.add_child(bot_hb)

	var chk: CheckBox = null
	if not is_b:
		chk = CheckBox.new()
		chk.button_pressed = _selected_paths.has(m_path)
		chk.focus_mode = Control.FOCUS_NONE
		chk.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chk.visible = _select_mode
		chk.toggled.connect(func(on: bool):
			if on:
				_selected_paths[m_path] = m
			else:
				_selected_paths.erase(m_path)
			sb_norm.border_color = UI.ACCENT_PRIMARY if on else UI.BORDER_DEFAULT
			tile.add_theme_stylebox_override("panel", sb_norm)
			_update_bulk_ui()
		)
		bot_hb.add_child(chk)
		tile.set_meta("sel_chk", chk)

	var mode_badge := PanelContainer.new()
	mode_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mode_badge.custom_minimum_size = Vector2(52.0, 52.0)
	mode_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var mode_sb := ChamferStyleBox.new()
	mode_sb.fill_color = UI.BG_MAIN
	mode_sb.border_color = FREEZE_COLOR if is_freeze else (DUEL_COLOR if is_duel else UI.ACCENT_PRIMARY)
	mode_sb.border_width = 1.5
	mode_sb.cut_size = 13.0
	mode_sb.content_margin_left = 9.0
	mode_sb.content_margin_right = 9.0
	mode_sb.content_margin_top = 9.0
	mode_sb.content_margin_bottom = 9.0
	mode_badge.add_theme_stylebox_override("panel", mode_sb)
	bot_hb.add_child(mode_badge)

	var mode_icon := TextureRect.new()
	mode_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mode_icon.texture = UIIcons.get_map_mode_badge_texture(mt)
	mode_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mode_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mode_icon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mode_icon.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mode_badge.add_child(mode_icon)

	var name_panel := PanelContainer.new()
	name_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	name_panel.custom_minimum_size = Vector2(0.0, 52.0)
	var name_sb := ChamferStyleBox.new()
	name_sb.fill_color = UI.BG_MAIN
	name_sb.border_color = UI.BORDER_DEFAULT
	name_sb.border_width = 1.0
	name_sb.cut_size = UI.CUT_SM
	name_sb.content_margin_left = 10.0
	name_sb.content_margin_right = 10.0
	name_sb.content_margin_top = 4.0
	name_sb.content_margin_bottom = 4.0
	name_panel.add_theme_stylebox_override("panel", name_sb)
	bot_hb.add_child(name_panel)

	var name_lbl := Label.new()
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_lbl.text = map_name
	name_lbl.theme_type_variation = &"LabelHudCaption"
	name_lbl.add_theme_font_size_override("font_size", 18)
	name_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name_lbl.max_lines_visible = 2
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	name_panel.add_child(name_lbl)

	var codes_vb := VBoxContainer.new()
	codes_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	codes_vb.custom_minimum_size = Vector2(142.0, 0.0)
	codes_vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	codes_vb.add_theme_constant_override("separation", 4)
	bot_hb.add_child(codes_vb)

	var btn_map_code := _make_tile_pill_btn(
		I18nScript.t("MAP: %s") % map_code_fmt,
		I18nScript.t("Map code: %s\nClick to copy") % map_code_fmt,
		map_code_fmt,
		UI.TEXT_PRIMARY
	)
	codes_vb.add_child(btn_map_code)

	var btn_author_code := _make_tile_pill_btn(
		I18nScript.t("AUTHOR: %s") % author_code_short,
		I18nScript.t("Author code: %s\nAuthor: %s\nClick to copy") % [author_code_full, creator_name],
		author_code_full,
		UI.TEXT_SECONDARY
	)
	codes_vb.add_child(btn_author_code)

	var cust_p := PreviewTrashHelper.find_first_custom_preview(_get_map_base_path(m))
	var has_custom := not cust_p.is_empty()
	var dkey := _disk_key_for_map(m)
	var over_lim := _is_over_limit_map(m)
	tile.set_meta("dkey", dkey)
	tile.set_meta("map_meta", m)
	tile.set_meta("thumb_rect", thumb)
	tile.set_meta("nav_overlay", nav_overlay)
	tile.set_meta("shot_badge_lbl", shot_badge_lbl)
	tile.set_meta("nav_shown", false)
	tile.set_meta("over_limit", over_lim)
	tile.set_meta("shot_idx", 0)
	tile.set_meta("thumb_shots", [])
	tile.set_meta("shots_loaded", false)
	tile.set_meta("has_custom_cover", has_custom)

	if has_custom:
		var c_tex := PreviewTrashHelper.load_image_texture(cust_p, 480, 270)
		if c_tex != null:
			thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			thumb.texture = c_tex
			tile.set_meta("thumb_shots", [c_tex])
	else:
		var cached := PreviewTrashHelper.load_cached_thumb(dkey, 0)
		if cached != null:
			thumb.texture = cached
			tile.set_meta("thumb_shots", [cached])
		if over_lim:
			if cached == null:
				var ph := Label.new()
				ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
				ph.text = I18nScript.t("Limit exceeded\n(%d obj., %s)") % [int(m.get("count", 0)), _format_size(int(m.get("file_size", 0)))]
				ph.theme_type_variation = &"LabelCaption"
				ph.add_theme_color_override("font_color", UI.STATE_DANGER)
				ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				ph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				thumb_box.add_child(ph)
		elif PreviewTrashHelper.is_render_skipped(dkey):
			if cached == null:
				_attach_manual_render_overlay(thumb_box, thumb, m, dkey)
		elif not PreviewTrashHelper.has_all_cached_shots(dkey) and not _thumb_queued_paths.has(m_path):
			_thumb_queued_paths[m_path] = true
			_thumb_queue.append({"m": m, "tex_rect": thumb, "thumb_box": thumb_box, "tile": tile, "path": m_path, "dkey": dkey, "heavy": _is_heavy_map(m)})

	_update_tile_shot_badge(tile)

	var on_enter := func():
		_sync_tile_hover(tile)
		PreviewTrashHelper.set_priority_key(dkey)
		_lazy_load_tile_shots(tile)
		if not has_custom and not dkey.is_empty() and not PreviewTrashHelper.has_all_cached_shots(dkey) and not over_lim and not PreviewTrashHelper.is_render_skipped(dkey):
			if not _thumb_queued_paths.has(m_path):
				_thumb_queued_paths[m_path] = true
				_thumb_queue.append({"m": m, "tex_rect": thumb, "thumb_box": thumb_box, "tile": tile, "path": m_path, "dkey": dkey, "heavy": _is_heavy_map(m)})
			if not _thumb_worker_running:
				_start_thumb_worker()

	var on_exit := func():
		call_deferred("_sync_tile_hover", tile)

	tile.mouse_entered.connect(on_enter)
	tile.mouse_exited.connect(on_exit)
	for child_interactive in [btn_prev, btn_next, btn_map_code, btn_author_code]:
		(child_interactive as Control).mouse_entered.connect(func(): _sync_tile_hover(tile))
		(child_interactive as Control).mouse_exited.connect(on_exit)
	if chk != null:
		chk.mouse_entered.connect(func(): _sync_tile_hover(tile))
		chk.mouse_exited.connect(on_exit)

	tile.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if _select_mode:
				if not is_b and chk != null:
					chk.button_pressed = not chk.button_pressed
			else:
				_open_map_detail(m)
	)

	return tile

func _exit_tree() -> void:
	_render_gen += 1
	_thumb_worker_gen += 1
	_thumb_worker_running = false
	_gen += 1
	_thumb_queue.clear()

func _process(delta: float) -> void:
	if _render_banner and _render_banner.visible and _render_spin_lbl:
		_spin_timer += delta
		if _spin_timer >= 0.12:
			_spin_timer = 0.0
			_spin_idx = (_spin_idx + 1) % 4
			var frames := ["[ / ]", "[ — ]", "[ \\ ]", "[ | ]"]
			_render_spin_lbl.text = frames[_spin_idx]

func _lazy_load_tile_shots(tile: Control) -> Array:
	if not is_instance_valid(tile):
		return []
	if bool(tile.get_meta("shots_loaded", false)):
		var existing = tile.get_meta("thumb_shots", [])
		return existing if existing is Array else []
	var m: Dictionary = tile.get_meta("map_meta", {})
	var dkey := str(tile.get_meta("dkey", ""))
	var shots: Array = []
	if bool(tile.get_meta("has_custom_cover", false)):
		var files := _find_custom_previews(m)
		for f in files:
			var c_tex := PreviewTrashHelper.load_image_texture(f, 480, 270)
			if c_tex != null:
				shots.append(c_tex)
		tile.set_meta("shots_loaded", true)
	else:
		shots = PreviewTrashHelper.load_cached_thumb_shots(dkey)
		tile.set_meta("shots_loaded", shots.size() >= PreviewTrashHelper.SHOT_COUNT)
	if not shots.is_empty():
		tile.set_meta("thumb_shots", shots)
		var tr := tile.get_meta("thumb_rect") as TextureRect
		var idx := clampi(int(tile.get_meta("shot_idx", 0)), 0, shots.size() - 1)
		tile.set_meta("shot_idx", idx)
		if is_instance_valid(tr) and tr.texture == null:
			tr.texture = shots[idx]
	_update_tile_shot_badge(tile)
	return shots

func _step_tile_shot(tile: Control, step_d: int) -> void:
	var dkey := str(tile.get_meta("dkey", ""))
	if not dkey.is_empty():
		PreviewTrashHelper.set_priority_key(dkey)
	var shots := _lazy_load_tile_shots(tile)
	if shots.size() <= 1:
		if not dkey.is_empty() and not bool(tile.get_meta("has_custom_cover", false)) and not PreviewTrashHelper.has_all_cached_shots(dkey):
			var m: Dictionary = tile.get_meta("map_meta", {})
			var mp := str(m.get("path", ""))
			if not _is_over_limit_map(m) and not PreviewTrashHelper.is_render_skipped(dkey):
				if not mp.is_empty() and not _thumb_queued_paths.has(mp):
					_thumb_queued_paths[mp] = true
					_thumb_queue.append({"m": m, "tex_rect": tile.get_meta("thumb_rect"), "thumb_box": null, "tile": tile, "path": mp, "dkey": dkey, "heavy": _is_heavy_map(m)})
				if not _thumb_worker_running:
					_start_thumb_worker()
		_update_tile_shot_badge(tile)
		return
	var idx := posmod(int(tile.get_meta("shot_idx", 0)) + step_d, shots.size())
	tile.set_meta("shot_idx", idx)
	var tr := tile.get_meta("thumb_rect") as TextureRect
	if is_instance_valid(tr):
		tr.texture = shots[idx]
	_update_tile_shot_badge(tile)

func notify_map_shots_ready(dkey: String) -> void:
	if dkey.is_empty():
		return
	for mp in _tile_by_path:
		var tile := _tile_by_path[mp] as Control
		if not is_instance_valid(tile):
			continue
		if str(tile.get_meta("dkey", "")) != dkey or bool(tile.get_meta("has_custom_cover", false)):
			continue
		var tr := tile.get_meta("thumb_rect") as TextureRect
		if is_instance_valid(tr) and tr.texture == null:
			var t0 := PreviewTrashHelper.load_cached_thumb(dkey, 0)
			if t0 != null:
				tr.texture = t0
				tile.set_meta("thumb_shots", [t0])
		if bool(tile.get_meta("shots_loaded", false)) or PreviewTrashHelper.priority_dkey == dkey:
			var all_t := PreviewTrashHelper.load_cached_thumb_shots(dkey)
			if not all_t.is_empty():
				tile.set_meta("thumb_shots", all_t)
				tile.set_meta("shots_loaded", all_t.size() >= PreviewTrashHelper.SHOT_COUNT)
				var idx := clampi(int(tile.get_meta("shot_idx", 0)), 0, all_t.size() - 1)
				tile.set_meta("shot_idx", idx)
				if is_instance_valid(tr):
					tr.texture = all_t[idx]
		_update_tile_shot_badge(tile)

func _on_catalog_scroll_changed(_val: float) -> void:
	if not _thumb_queue.is_empty() and not _thumb_worker_running and is_visible_in_tree() and (_view_catalog == null or _view_catalog.visible):
		_start_thumb_worker()

func _is_tile_in_viewport(tile: Control) -> bool:
	if not is_instance_valid(tile) or not tile.visible or not tile.is_visible_in_tree():
		return false
	if _cat_scroll == null or _cat_scroll.size.y <= 1.0 or tile.size.y <= 1.0:
		return tile.get_index() < 9
	var vp_rect := _cat_scroll.get_global_rect().grow_individual(0.0, 140.0, 0.0, 140.0)
	return vp_rect.intersects(tile.get_global_rect())

func _pick_next_thumb_task() -> Dictionary:
	var prio_idx := -1
	var vis_first_idx := -1
	var vis_first_score := 999999
	var rest_first_idx := -1
	var rest_first_score := 999999
	var vis_full_idx := -1
	var rest_full_idx := -1
	for i in range(_thumb_queue.size()):
		var item: Dictionary = _thumb_queue[i]
		var dk := str(item.get("dkey", ""))
		if dk.is_empty() or PreviewTrashHelper.has_all_cached_shots(dk) or PreviewTrashHelper.is_render_skipped(dk):
			continue
		var tile := item.get("tile") as Control
		var tr := item.get("tex_rect") as TextureRect
		if not is_instance_valid(tile) or not is_instance_valid(tr):
			continue
		if not tile.visible:
			continue
		if dk == PreviewTrashHelper.priority_dkey:
			prio_idx = i
			break
		var in_vp := _is_tile_in_viewport(tile)
		var has_first := PreviewTrashHelper.has_cached_thumb(dk)
		var is_heavy := bool(item.get("heavy", false))
		var h_pen := 10 if is_heavy else 0
		if not has_first:
			if in_vp:
				var sc := tile.get_index() + h_pen
				if sc < vis_first_score:
					vis_first_score = sc
					vis_first_idx = i
			else:
				var sc2 := tile.get_index() + h_pen
				if sc2 < rest_first_score:
					rest_first_score = sc2
					rest_first_idx = i
		else:
			if is_heavy:
				continue
			if in_vp and vis_full_idx < 0:
				vis_full_idx = i
			elif not in_vp and rest_full_idx < 0:
				rest_full_idx = i
	if prio_idx >= 0:
		return {"idx": prio_idx, "only_first": false, "idle": false}
	if vis_first_idx >= 0:
		return {"idx": vis_first_idx, "only_first": true, "idle": false}
	if rest_first_idx >= 0:
		return {"idx": rest_first_idx, "only_first": true, "idle": true}
	if vis_full_idx >= 0:
		return {"idx": vis_full_idx, "only_first": false, "idle": true}
	if rest_full_idx >= 0:
		return {"idx": rest_full_idx, "only_first": false, "idle": true}
	return {}

func _pick_next_thumb_queue_idx() -> int:
	var task := _pick_next_thumb_task()
	return int(task.get("idx", -1))

func _start_thumb_worker() -> void:
	_thumb_worker_gen += 1
	var my_gen := _thumb_worker_gen
	_thumb_worker_running = true
	var pending: Array = []
	for q_it in _thumb_queue:
		var dk_chk := str(q_it.get("dkey", ""))
		var tr_chk := q_it.get("tex_rect") as TextureRect
		if is_instance_valid(tr_chk) and not dk_chk.is_empty() and not PreviewTrashHelper.has_all_cached_shots(dk_chk):
			pending.append(q_it)
	_thumb_queue = pending
	if _thumb_queue.is_empty():
		_thumb_queued_paths.clear()
		if _render_banner: _render_banner.visible = false
		_thumb_worker_running = false
		var ss = get_node_or_null("/root/SettingsService")
		if ss: ss.end_limits_probe()
		return
	var abort_cb := func() -> bool:
		return my_gen != _thumb_worker_gen or not is_visible_in_tree() or (_view_catalog != null and not _view_catalog.visible) or (PreviewTrashHelper.priority_dkey.is_empty() and Time.get_ticks_msec() < _search_pause_until_msec)
	if get_tree() != null:
		await get_tree().process_frame
	if abort_cb.call():
		if _render_banner: _render_banner.visible = false
		if my_gen == _thumb_worker_gen:
			_thumb_worker_running = false
		return

	var vis_miss_cnt := 0
	var has_heavy_vis := false
	for q_it in _thumb_queue:
		var tile_q := q_it.get("tile") as Control
		var dk_q := str(q_it.get("dkey", ""))
		if is_instance_valid(tile_q) and _is_tile_in_viewport(tile_q) and not PreviewTrashHelper.has_cached_thumb(dk_q):
			vis_miss_cnt += 1
			if bool(q_it.get("heavy", false)):
				has_heavy_vis = true
	var show_banner := has_heavy_vis or vis_miss_cnt > 4
	var q_total := maxi(1, vis_miss_cnt)
	if _render_banner:
		_render_banner.visible = show_banner
		if _render_banner_bar:
			_render_banner_bar.value = 0.0
	var done_cnt := 0
	_thumb_queue_idx = 0
	while not _thumb_queue.is_empty():
		if abort_cb.call():
			if _render_banner: _render_banner.visible = false
			if my_gen == _thumb_worker_gen:
				_thumb_worker_running = false
			return
		var task := _pick_next_thumb_task()
		if task.is_empty():
			break
		if bool(task.get("idle", false)):
			if _render_banner:
				_render_banner.visible = false
			await get_tree().create_timer(0.22).timeout
			if abort_cb.call():
				if _render_banner: _render_banner.visible = false
				if my_gen == _thumb_worker_gen:
					_thumb_worker_running = false
				return
			task = _pick_next_thumb_task()
			if task.is_empty():
				break
		var next_idx := int(task["idx"])
		var only_first := bool(task["only_first"])
		_thumb_queue_idx = next_idx
		var item: Dictionary = _thumb_queue[next_idx]
		var m: Dictionary = item["m"]
		var dkey: String = str(item["dkey"])
		var was_vis_miss := (not only_first or _is_tile_in_viewport(item.get("tile") as Control)) and not PreviewTrashHelper.has_cached_thumb(dkey)
		if was_vis_miss:
			done_cnt += 1
		if _render_banner and _render_banner.visible and was_vis_miss and _render_banner_lbl:
			_render_banner_lbl.text = I18nScript.t("You have many or heavy maps, so rendering their previews takes a moment (%d / %d). The game is not frozen — previews are preparing, please wait…") % [mini(done_cnt, q_total), q_total]
		if _render_banner and _render_banner.visible and was_vis_miss and _render_banner_bar:
			_render_banner_bar.value = 100.0 * float(mini(done_cnt - 1, q_total)) / float(q_total)
		var imgs := await PreviewTrashHelper.render_map_5_shots(self, m, dkey, abort_cb, Callable(), only_first)
		if abort_cb.call():
			if _render_banner: _render_banner.visible = false
			if my_gen == _thumb_worker_gen:
				_thumb_worker_running = false
			return
		if not imgs.is_empty():
			notify_map_shots_ready(dkey)
		if not only_first or PreviewTrashHelper.has_all_cached_shots(dkey):
			if next_idx < _thumb_queue.size() and str((_thumb_queue[next_idx] as Dictionary).get("dkey", "")) == dkey:
				_thumb_queue.remove_at(next_idx)
		if _render_banner and _render_banner.visible:
			var rem_vis := 0
			for q_rem in _thumb_queue:
				var tr_tile := q_rem.get("tile") as Control
				var dk_r := str(q_rem.get("dkey", ""))
				if is_instance_valid(tr_tile) and _is_tile_in_viewport(tr_tile) and not PreviewTrashHelper.has_cached_thumb(dk_r):
					rem_vis += 1
			if rem_vis == 0:
				_render_banner.visible = false
		await get_tree().process_frame
	if my_gen == _thumb_worker_gen:
		_thumb_worker_running = false
		var remaining: Array = []
		for q_it in _thumb_queue:
			var dk_f := str(q_it.get("dkey", ""))
			if not dk_f.is_empty() and not PreviewTrashHelper.has_all_cached_shots(dk_f):
				remaining.append(q_it)
		_thumb_queue = remaining
		if _thumb_queue.is_empty():
			_thumb_queued_paths.clear()
		if _render_banner:
			_render_banner.visible = false
		var ss = get_node_or_null("/root/SettingsService")
		if ss: ss.end_limits_probe()

func _sync_limit_banner_vis() -> void:
	var dismissed := PreviewTrashHelper.is_limit_dismissed("maps")
	var active := _has_limit_warning and not dismissed
	if _limit_banner:
		_limit_banner.visible = active and not _limit_collapsed
	if _btn_limit_warn:
		_btn_limit_warn.visible = active and _limit_collapsed

func _cancel_thumb_render() -> void:
	var rem_keys: Array = []
	for item in _thumb_queue:
		var dk := str(item.get("dkey", ""))
		if not dk.is_empty():
			rem_keys.append(dk)
		var t_box := item.get("thumb_box") as PanelContainer
		var tr := item.get("tex_rect") as TextureRect
		var tile := item.get("tile") as Control
		var m: Dictionary = item.get("m", {})
		if is_instance_valid(t_box) and is_instance_valid(tr) and tr.texture == null and is_instance_valid(tile) and not bool(tile.get_meta("manual_overlay", false)):
			tile.set_meta("manual_overlay", true)
			_attach_manual_render_overlay(t_box, tr, m, dk)
	PreviewTrashHelper.mark_many_skipped(rem_keys)
	_thumb_worker_gen += 1
	_thumb_worker_running = false
	_thumb_queue.clear()
	_thumb_queued_paths.clear()
	if _render_banner:
		_render_banner.visible = false
	var ss = get_node_or_null("/root/SettingsService")
	if ss: ss.end_limits_probe()

func _attach_manual_render_overlay(thumb_box: PanelContainer, thumb: TextureRect, m: Dictionary, dkey: String) -> void:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", UI.SPACE_8)
	var lbl := Label.new()
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.text = I18nScript.t("Heavy map —\nauto-render skipped")
	lbl.theme_type_variation = &"LabelCaption"
	lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(lbl)
	var btn_hb := HBoxContainer.new()
	btn_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(btn_hb)
	var btn_r := Button.new()
	btn_r.text = I18nScript.t("RENDER")
	btn_r.theme_type_variation = &"ButtonSecondary"
	btn_r.custom_minimum_size = Vector2(140.0, 32.0)
	btn_r.pressed.connect(func():
		_render_one_card_now(m, dkey, thumb, box, btn_r, lbl)
	)
	btn_hb.add_child(btn_r)
	thumb_box.add_child(box)

func _render_one_card_now(m: Dictionary, dkey: String, _thumb: TextureRect, overlay: Control, btn_r: Button, lbl_r: Label) -> void:
	PreviewTrashHelper.mark_render_skipped(dkey, false)
	if is_instance_valid(btn_r):
		btn_r.disabled = true
	if is_instance_valid(lbl_r):
		lbl_r.text = I18nScript.t("Rendering preview…")
	var my_gen := _thumb_worker_gen
	var req := m.duplicate(false)
	req["force_render"] = true
	var imgs := await PreviewTrashHelper.render_map_5_shots(self, req, dkey, func() -> bool:
		return my_gen != _thumb_worker_gen or not is_inside_tree()
	)
	if not imgs.is_empty():
		notify_map_shots_ready(dkey)
		if is_instance_valid(overlay):
			overlay.queue_free()
	else:
		if is_instance_valid(lbl_r):
			lbl_r.text = I18nScript.t("Failed to render")
		if is_instance_valid(btn_r):
			btn_r.disabled = false

func _open_map_detail(m: Dictionary) -> void:
	_thumb_worker_gen += 1
	_thumb_worker_running = false
	_trash_detail_item = {}
	_selected_map = m
	_switch_view("detail")
	_on_selected()

func _open_trash_map_detail(it: Dictionary) -> void:
	_thumb_worker_gen += 1
	_thumb_worker_running = false
	var trash_path := PreviewTrashHelper.trash_item_file_path("maps", it)
	var extra: Dictionary = it.get("extra", {}) if it.get("extra", {}) is Dictionary else {}
	var m := {}
	if not trash_path.is_empty() and FileAccess.file_exists(trash_path):
		m = IO.read_map_meta_entry(trash_path)
	if m.is_empty():
		m = {
			"path": trash_path,
			"name": str(it.get("name", I18nScript.t("Map"))),
			"creator": str(extra.get("creator", I18nScript.t("Unknown"))),
			"map_type": str(extra.get("map_type", IO.MAP_TYPE_FOOTBALL)),
			"count": int(extra.get("count", 0)),
			"created": int(extra.get("created", 0)),
			"file_size": int(extra.get("file_size", 0)),
			"description": "",
			"protected": false,
			"author_id": str(extra.get("author_id", "")),
			"content_sha": str(extra.get("content_sha", "")),
			"has_sig": false,
		}
	else:
		if str(m.get("content_sha", "")).is_empty() and not str(extra.get("content_sha", "")).is_empty():
			m["content_sha"] = extra["content_sha"]
		if str(m.get("author_id", "")).is_empty() and not str(extra.get("author_id", "")).is_empty():
			m["author_id"] = extra["author_id"]
	m["_trash_item"] = it.duplicate(true)
	m["_trash_sidecars"] = PreviewTrashHelper.trash_sidecar_paths("maps", it)
	_trash_detail_item = it.duplicate(true)
	_selected_map = m
	_switch_view("detail")
	_on_selected()

func _on_det_restore_pressed() -> void:
	if _trash_detail_item.is_empty():
		return
	var tid := str(_trash_detail_item.get("id", ""))
	if tid.is_empty():
		return
	if PreviewTrashHelper.restore_from_trash("maps", tid):
		_trash_detail_item = {}
		_update_trash_button()
		_switch_view("trash")
		refresh()

func _on_det_delete_forever_pressed() -> void:
	if _trash_detail_item.is_empty():
		return
	var tid := str(_trash_detail_item.get("id", ""))
	if tid.is_empty():
		return
	_pending_forever_id = tid
	if _confirm_dlg:
		_confirm_dlg.open(I18nScript.t("DELETE FOREVER"), I18nScript.t("Permanently delete map \"%s\"? This cannot be undone.") % str(_trash_detail_item.get("name", "")), I18nScript.t("DELETE"))

func _selected_meta() -> Dictionary:
	return _selected_map

func _on_selected() -> void:
	_gen += 1
	_shots = []
	_shot_note = ""
	_shot_idx = 0
	if _shot:
		_shot.texture = null
	var m := _selected_meta()
	var in_trash := not _trash_detail_item.is_empty()
	if _btn_det_back:
		_btn_det_back.text = I18nScript.t("← BACK TO TRASH") if in_trash else I18nScript.t("← BACK TO MAPS")
	if _det_row1:
		_det_row1.visible = not in_trash
	if _det_trash_row:
		_det_trash_row.visible = in_trash
	if m.is_empty():
		_desc.text = ""
		_btn_play.disabled = true
		_btn_edit.disabled = true
		_btn_dl.visible = false
		if _btn_copy_map: _btn_copy_map.visible = false
		if _btn_upload_preview: _btn_upload_preview.disabled = true
		if _btn_remove_preview: _btn_remove_preview.visible = false
		if _btn_render_3d: _btn_render_3d.disabled = true
		_update_shot()
		return
	var is_b := m.has("builtin")
	var mt: String = IO.get_map_type(m)
	if _detail_title:
		_detail_title.text = str(m.get("name", I18nScript.t("Map")))
	if _detail_type:
		_detail_type.text = I18nScript.t("FREEZE TAG") if mt == IO.MAP_TYPE_FREEZE else (I18nScript.t("FREE FLIGHT") if mt == IO.MAP_TYPE_FREE_FLIGHT else (I18nScript.t("DUEL") if mt == IO.MAP_TYPE_DUEL else I18nScript.t("FOOTBALL")))
	var base_desc := str(m.get("description", ""))
	_desc.text = base_desc if not base_desc.is_empty() else I18nScript.t("No description.")

	# Подробности карты (скрыты под кнопкой-спойлером)
	var detail_lines: PackedStringArray = []
	detail_lines.append(I18nScript.t("Author: %s") % str(m.get("creator", "—")))
	detail_lines.append(I18nScript.t("Objects: %s") % str(m.get("count", 0)))
	detail_lines.append(I18nScript.t("File size: %s") % _format_size(int(m.get("file_size", 0))))
	detail_lines.append(I18nScript.t("Created: %s") % ("—" if int(m.get("created", 0)) == 0 else Time.get_date_string_from_unix_time(int(m.get("created", 0)))))
	var aid := str(m.get("author_id", ""))
	var csha := str(m.get("content_sha", ""))
	if is_b:
		aid = IO.BUILTIN_AUTHOR_ID
		csha = IO.BUILTIN_MAP_CODE
	else:
		if csha.is_empty():
			csha = IO.get_map_code(m)
		if aid.is_empty():
			aid = IO.compute_fallback_author_id(str(m.get("creator", "")), m, str(m.get("path", "")))
	detail_lines.append(I18nScript.t("Map code: %s") % AuthorCrypto.format_code(csha, 4, 8))
	detail_lines.append(I18nScript.t("Author code: %s") % AuthorCrypto.format_code(aid))
	if not is_b:
		var has_sig := bool(m.get("has_sig", false))
		var prot := bool(m.get("protected", false))
		var sig_st := AuthorCrypto.SIG_VALID if has_sig else AuthorCrypto.SIG_UNSIGNED
		var trust := TrustStore.check_and_remember("map", str(m.get("name", "")), str(m.get("creator", "")), sig_st, aid, csha, prot)
		if has_sig and not aid.is_empty():
			detail_lines.append(I18nScript.t("Protection: signed by author (ID: %s)") % AuthorCrypto.format_code(aid))
		else:
			detail_lines.append(I18nScript.t("Protection: unsigned"))
		if bool(trust.get("conflict", false)) or (bool(trust.get("updated", false)) and str(trust.get("reason", "")) != ""):
			detail_lines.append(str(trust["reason"]))
	if in_trash:
		detail_lines.append(I18nScript.t("In trash • Days until deletion: %d") % int(_trash_detail_item.get("days_left", 7)))
	if _details_lbl:
		_details_lbl.text = "\n".join(detail_lines)
	if _details_box:
		_details_box.visible = in_trash
	if _btn_details_toggle:
		_btn_details_toggle.text = I18nScript.t("MAP DETAILS ▾") if in_trash else I18nScript.t("MAP DETAILS ▸")
	if _btn_copy_map:
		_btn_copy_map.visible = not csha.is_empty()

	_btn_play.disabled = in_trash
	_btn_edit.disabled = is_b or in_trash
	_btn_dl.visible = is_b and not in_trash
	var can_mod_cover := _can_modify_cover(m) and not in_trash
	if _btn_upload_preview:
		_btn_upload_preview.visible = not in_trash
		_btn_upload_preview.disabled = not can_mod_cover
		_btn_upload_preview.tooltip_text = "" if can_mod_cover else (I18nScript.t("Standard Arena preview is fixed") if is_b else I18nScript.t("Only the map author can change cover images"))
	if _btn_render_3d: _btn_render_3d.disabled = false
	_set_status("")
	var custom_texs := _load_custom_preview_textures(m)
	if not custom_texs.is_empty():
		_shots = custom_texs
		_shot_idx = 0
		_update_shot()
		return
	_update_shot()
	_make_shots(m, _gen)

func _make_shots(m: Dictionary, my: int, force: bool = false) -> void:
	var disk_key := _disk_key_for_map(m)
	if not force and _cache.has(disk_key):
		_shots = _cache[disk_key]
		_update_shot()
		return
	if not force:
		var custom_texs := _load_custom_preview_textures(m)
		if not custom_texs.is_empty():
			_shots = custom_texs
			_shot_idx = 0
			_update_shot()
			return
		var disk_shots := PreviewTrashHelper.load_cached_shots(disk_key)
		if not disk_shots.is_empty():
			_cache[disk_key] = disk_shots
			_shots = disk_shots
			_shot_idx = 0
			_update_shot()
			return
	if not force and _is_heavy_map(m):
		var cnt := int(m.get("count", 0))
		var sz := int(m.get("file_size", 0))
		_shot_note = I18nScript.t("Heavy map (%d objects, %s)") % [cnt, _format_size(sz)]
		if _btn_load_preview: _btn_load_preview.visible = true
		if _preview_progress: _preview_progress.visible = false
		_update_shot()
		return
	_shot_note = ""
	if _btn_load_preview: _btn_load_preview.visible = false
	if _preview_progress:
		_preview_progress.visible = true
		_preview_progress.value = 10.0
	_update_shot()
	await get_tree().create_timer(0.1).timeout
	if my != _gen or not is_inside_tree():
		if _preview_progress: _preview_progress.visible = false
		return
	var req := m.duplicate(false)
	req["force_render"] = force
	if force:
		PreviewTrashHelper.invalidate_cache_key(disk_key)
		_cache.erase(disk_key)
	var abort_cb := func() -> bool:
		return my != _gen or not is_inside_tree()
	var prog_cb := func(p: float) -> void:
		if _preview_progress:
			_preview_progress.value = p
	var out_imgs := await PreviewTrashHelper.render_map_5_shots(self, req, disk_key, abort_cb, prog_cb)
	if abort_cb.call():
		if _preview_progress: _preview_progress.visible = false
		return
	var out: Array = PreviewTrashHelper.load_cached_shots(disk_key)
	if out.is_empty():
		for img in out_imgs:
			if img is Image and not (img as Image).is_empty():
				out.append(ImageTexture.create_from_image(img as Image))
	if _preview_progress:
		_preview_progress.value = 100.0
		_preview_progress.visible = false
	_cache[disk_key] = out
	_shots = out
	_shot_idx = 0
	_update_shot()
	notify_map_shots_ready(disk_key)

func _update_shot() -> void:
	var m := _selected_meta()
	var in_trash := not _trash_detail_item.is_empty()
	var has_cust := not m.is_empty() and _has_custom_preview(m)
	var can_mod_cover := _can_modify_cover(m) and not in_trash
	if _btn_remove_preview:
		_btn_remove_preview.visible = (not in_trash) and has_cust and can_mod_cover
	if _btn_upload_preview and not m.is_empty():
		_btn_upload_preview.disabled = not can_mod_cover
	if _shots.is_empty():
		_shot.texture = null
		_shot_lbl.text = _shot_note if _shot_note != "" else (I18nScript.t("Loading…") if not m.is_empty() else "")
		var is_heavy := not m.is_empty() and _is_heavy_map(m) and not has_cust
		if _preview_box:
			_preview_box.visible = true
			if _preview_progress and not _preview_progress.visible:
				_btn_load_preview.visible = is_heavy
	else:
		if _preview_box:
			_preview_box.visible = false
		_shot.texture = _shots[_shot_idx]
		_shot_lbl.text = "%d / %d" % [_shot_idx + 1, _shots.size()]

func _step_shot(d: int) -> void:
	if _shots.is_empty():
		return
	_shot_idx = posmod(_shot_idx + d, _shots.size())
	_update_shot()

func _btn(parent: Control, text: String, cb: Callable, kind: int = AcidMenuButton.VariantKind.SECONDARY, compact: bool = false, icon_name: String = "") -> Button:
	var b: Button
	if compact:
		b = Button.new()
		match kind:
			AcidMenuButton.VariantKind.PRIMARY:
				b.theme_type_variation = &"ButtonPrimary"
			AcidMenuButton.VariantKind.DANGER:
				b.theme_type_variation = &"ButtonDanger"
			AcidMenuButton.VariantKind.GHOST:
				b.theme_type_variation = &"ButtonGhost"
			_:
				b.theme_type_variation = &"ButtonSecondary"
		b.custom_minimum_size = Vector2(0.0, UI.MIN_CLICK_H)
	else:
		var mb := AcidMenuButton.new()
		mb.variant = kind
		b = mb
	b.text = text
	if icon_name != "":
		UIIcons.set_button_icon(b, icon_name, 16)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _build_ui() -> void:
	theme = UITheme
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = UI.BG_MAIN
	add_child(bg)
	var mg := MarginContainer.new()
	mg.set_anchors_preset(Control.PRESET_FULL_RECT)
	for s in ["left", "right", "top", "bottom"]:
		mg.add_theme_constant_override("margin_" + s, UI.PANEL_PAD)
	add_child(mg)

	var stack := Control.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mg.add_child(stack)

	# ==========================================================================
	# ЭКРАН 1: КАТАЛОГ КАРТ (Плитки-дашборд на весь экран)
	# ==========================================================================
	_view_catalog = VBoxContainer.new()
	_view_catalog.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view_catalog.add_theme_constant_override("separation", UI.SPACE_16)
	stack.add_child(_view_catalog)

	var cat_head := HBoxContainer.new()
	cat_head.add_theme_constant_override("separation", UI.SPACE_8)
	_view_catalog.add_child(cat_head)
	var b_back := _btn(cat_head, I18nScript.t("← BACK"), func(): closed.emit(), AcidMenuButton.VariantKind.SECONDARY, true)
	b_back.custom_minimum_size = Vector2(120.0, UI.MIN_CLICK_H)
	var title := Label.new()
	title.text = I18nScript.t("WORKSHOP")
	title.theme_type_variation = &"LabelSection"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cat_head.add_child(title)

	_btn_limit_warn = Button.new()
	_btn_limit_warn.text = ""
	UIIcons.set_button_icon(_btn_limit_warn, "warning", 18)
	_btn_limit_warn.tooltip_text = I18nScript.t("Show limit warning")
	_btn_limit_warn.custom_minimum_size = Vector2(UI.INPUT_H, UI.INPUT_H)
	_btn_limit_warn.visible = false
	var warn_sb := ChamferStyleBox.new()
	warn_sb.fill_color = UI.BG_PANEL
	warn_sb.border_color = DUEL_COLOR
	warn_sb.border_width = UI.BORDER_W
	warn_sb.cut_size = UI.CUT_BTN
	var warn_hb := warn_sb.duplicate() as ChamferStyleBox
	warn_hb.fill_color = UI.BG_PANEL_ALT
	_btn_limit_warn.add_theme_stylebox_override("normal", warn_sb)
	_btn_limit_warn.add_theme_stylebox_override("hover", warn_hb)
	_btn_limit_warn.add_theme_stylebox_override("pressed", warn_hb)
	_btn_limit_warn.add_theme_color_override("font_color", DUEL_COLOR)
	_btn_limit_warn.add_theme_color_override("font_hover_color", DUEL_COLOR)
	_btn_limit_warn.pressed.connect(func():
		_limit_collapsed = false
		_sync_limit_banner_vis()
	)
	cat_head.add_child(_btn_limit_warn)

	_btn_select_mode = _btn(cat_head, I18nScript.t("SELECT"), func():
		_select_mode = not _select_mode
		if not _select_mode:
			_selected_paths.clear()
		_refresh_select_visuals()
	, AcidMenuButton.VariantKind.SECONDARY, true, "check")
	_btn_select_mode.custom_minimum_size = Vector2(140.0, UI.INPUT_H)

	_btn_trash_view = _btn(cat_head, I18nScript.t("TRASH"), func(): _switch_view("trash"), AcidMenuButton.VariantKind.SECONDARY, true, "trash")
	_btn_trash_view.custom_minimum_size = Vector2(140.0, UI.INPUT_H)

	_btn(cat_head, I18nScript.t("MANAGE"), func(): _switch_view("manage"), AcidMenuButton.VariantKind.SECONDARY, true, "settings").custom_minimum_size = Vector2(160.0, UI.INPUT_H)
	_btn(cat_head, I18nScript.t("+ CREATE MAP"), func():
		if _create_panel:
			_create_panel.visible = not _create_panel.visible
			if _create_panel.visible and _name_edit:
				_name_edit.grab_focus()
	, AcidMenuButton.VariantKind.PRIMARY, true).custom_minimum_size = Vector2(170.0, UI.INPUT_H)

	# Панель поиска и фильтров
	var flt_bar := HBoxContainer.new()
	flt_bar.add_theme_constant_override("separation", UI.SPACE_8)
	_view_catalog.add_child(flt_bar)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = I18nScript.t("Search: name, map code, or author…")
	_search_edit.right_icon = UIIcons.get_icon("search")
	_search_edit.clear_button_enabled = true
	_search_edit.custom_minimum_size = Vector2(240.0, UI.INPUT_H)
	_search_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_edit.focus_entered.connect(_pause_thumb_worker_for_input)
	_search_edit.text_changed.connect(func(_t: String):
		_pause_thumb_worker_for_input()
		_apply_filters_and_render()
	)
	flt_bar.add_child(_search_edit)

	_search_scope = OptionButton.new()
	_search_scope.theme_type_variation = &"OptionButtonDefault"
	_search_scope.add_item(I18nScript.t("Search: Everywhere"))
	_search_scope.add_item(I18nScript.t("Search: Name"))
	_search_scope.add_item(I18nScript.t("Search: Map code"))
	_search_scope.add_item(I18nScript.t("Search: Author code"))
	_search_scope.custom_minimum_size = Vector2(180.0, UI.INPUT_H)
	_search_scope.item_selected.connect(func(idx: int):
		if _search_edit:
			match idx:
				1: _search_edit.placeholder_text = I18nScript.t("Search by map name…")
				2: _search_edit.placeholder_text = I18nScript.t("Map code (e.g. A3F9-8C12 or A3F98C12)…")
				3: _search_edit.placeholder_text = I18nScript.t("Author code (e.g. B4E1-9F20 or B4E19F20)…")
				_: _search_edit.placeholder_text = I18nScript.t("Search: name, map code, or author…")
		_apply_filters_and_render()
	)
	flt_bar.add_child(_search_scope)

	_filter_type = OptionButton.new()
	_filter_type.theme_type_variation = &"OptionButtonDefault"
	_filter_type.add_item(I18nScript.t("Type: All"))
	_filter_type.add_item(I18nScript.t("Type: Football"))
	_filter_type.add_item(I18nScript.t("Type: Duel"))
	_filter_type.add_item(I18nScript.t("Type: Freeze"))
	_filter_type.add_item(I18nScript.t("Type: Free Flight"))
	_filter_type.custom_minimum_size = Vector2(140.0, UI.INPUT_H)
	_filter_type.item_selected.connect(func(_idx: int): _apply_filters_and_render())
	flt_bar.add_child(_filter_type)

	_sort_by = OptionButton.new()
	_sort_by.theme_type_variation = &"OptionButtonDefault"
	_sort_by.add_item(I18nScript.t("Recent first"))
	_sort_by.add_item(I18nScript.t("Newest first"))
	_sort_by.add_item(I18nScript.t("Oldest first"))
	_sort_by.add_item(I18nScript.t("Lightest first"))
	_sort_by.add_item(I18nScript.t("Heaviest first"))
	_sort_by.add_item(I18nScript.t("By name (A-Z)"))
	_sort_by.custom_minimum_size = Vector2(180.0, UI.INPUT_H)
	var saved_sort := clampi(int(PreviewTrashHelper.get_ui_pref("workshop_sort", 0)), 0, _sort_by.item_count - 1)
	_sort_by.select(saved_sort)
	_sort_by.item_selected.connect(func(idx: int):
		PreviewTrashHelper.set_ui_pref("workshop_sort", idx)
		_apply_filters_and_render()
	)
	flt_bar.add_child(_sort_by)

	# Панель массовых действий (в режиме выбора)
	_bulk_bar = PanelContainer.new()
	_bulk_bar.theme_type_variation = &"PanelCard"
	_bulk_bar.visible = false
	_view_catalog.add_child(_bulk_bar)
	var bulk_hb := HBoxContainer.new()
	bulk_hb.add_theme_constant_override("separation", UI.SPACE_8)
	_bulk_bar.add_child(bulk_hb)
	_bulk_lbl = Label.new()
	_bulk_lbl.text = I18nScript.t("Selected maps: %d") % 0
	_bulk_lbl.theme_type_variation = &"LabelCaption"
	_bulk_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bulk_hb.add_child(_bulk_lbl)
	_btn(bulk_hb, I18nScript.t("SELECT ALL"), func():
		for m in _all_maps:
			if not m.has("builtin"):
				var mp := str(m.get("path", ""))
				var t := _tile_by_path.get(mp) as Control
				if is_instance_valid(t) and t.visible:
					_selected_paths[mp] = m
		_refresh_select_visuals()
	, AcidMenuButton.VariantKind.SECONDARY, true)
	_btn(bulk_hb, I18nScript.t("DESELECT ALL"), func():
		_selected_paths.clear()
		_refresh_select_visuals()
	, AcidMenuButton.VariantKind.SECONDARY, true)
	_btn(bulk_hb, I18nScript.t("MOVE TO TRASH"), _move_selected_to_trash, AcidMenuButton.VariantKind.DANGER, true, "trash")

	# Индикатор загрузки карт
	_loading_panel = PanelContainer.new()
	_loading_panel.theme_type_variation = &"PanelCard"
	_loading_panel.visible = false
	_view_catalog.add_child(_loading_panel)
	var load_hb := HBoxContainer.new()
	load_hb.add_theme_constant_override("separation", UI.SPACE_16)
	_loading_panel.add_child(load_hb)
	_loading_lbl = Label.new()
	_loading_lbl.text = I18nScript.t("Loading maps…")
	_loading_lbl.theme_type_variation = &"LabelCaption"
	_loading_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	load_hb.add_child(_loading_lbl)
	_loading_bar = ProgressBar.new()
	_loading_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_loading_bar.custom_minimum_size = Vector2(200.0, 20.0)
	load_hb.add_child(_loading_bar)

	# Сворачиваемая панель создания новой карты
	_create_panel = PanelContainer.new()
	_create_panel.theme_type_variation = &"PanelCard"
	_create_panel.visible = false
	_view_catalog.add_child(_create_panel)
	var create_hb := HBoxContainer.new()
	create_hb.add_theme_constant_override("separation", UI.SPACE_8)
	_create_panel.add_child(create_hb)
	_name_edit = LineEdit.new()
	_name_edit.placeholder_text = I18nScript.t("Enter new map name…")
	_name_edit.max_length = 32
	_name_edit.custom_minimum_size = Vector2(260.0, UI.INPUT_H)
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create_hb.add_child(_name_edit)
	_create_type = OptionButton.new()
	_create_type.theme_type_variation = &"OptionButtonDefault"
	_create_type.add_item(I18nScript.t("Football"))
	_create_type.add_item(I18nScript.t("Duel"))
	_create_type.add_item(I18nScript.t("Freeze"))
	_create_type.add_item(I18nScript.t("Free Flight"))
	_create_type.custom_minimum_size = Vector2(132.0, UI.INPUT_H)
	create_hb.add_child(_create_type)
	_btn(create_hb, I18nScript.t("CREATE & OPEN"), func():
		var nm := _name_edit.text.strip_edges()
		if nm == "":
			nm = I18nScript.t("New Map")
		var sel_t: int = _create_type.selected if _create_type else 0
		var mt := IO.MAP_TYPE_FOOTBALL
		if sel_t == 3:
			mt = IO.MAP_TYPE_FREE_FLIGHT
		elif sel_t == 2:
			mt = IO.MAP_TYPE_FREEZE
		elif sel_t == 1:
			mt = IO.MAP_TYPE_DUEL
		new_requested.emit(nm, mt, IO.WORLD_MODE_OPEN)
	, AcidMenuButton.VariantKind.PRIMARY, true).custom_minimum_size = Vector2(190.0, UI.INPUT_H)
	_btn(create_hb, I18nScript.t("CANCEL"), func(): _create_panel.visible = false, AcidMenuButton.VariantKind.SECONDARY, true).custom_minimum_size = Vector2(110.0, UI.INPUT_H)

	# Баннер рендера тяжёлых/многих карт с крутящимся индикатором
	_render_banner = PanelContainer.new()
	_render_banner.theme_type_variation = &"PanelCard"
	_render_banner.visible = false
	_view_catalog.add_child(_render_banner)
	var rb_hb := HBoxContainer.new()
	rb_hb.add_theme_constant_override("separation", UI.SPACE_16)
	_render_banner.add_child(rb_hb)
	_render_spin_lbl = Label.new()
	_render_spin_lbl.text = "[ / ]"
	_render_spin_lbl.theme_type_variation = &"LabelHudCaption"
	_render_spin_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	rb_hb.add_child(_render_spin_lbl)
	_render_banner_lbl = Label.new()
	_render_banner_lbl.text = I18nScript.t("Preparing map previews, please wait…")
	_render_banner_lbl.theme_type_variation = &"LabelCaption"
	_render_banner_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	_render_banner_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_render_banner_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rb_hb.add_child(_render_banner_lbl)
	_render_banner_bar = ProgressBar.new()
	_render_banner_bar.custom_minimum_size = Vector2(180.0, 20.0)
	rb_hb.add_child(_render_banner_bar)
	var btn_cancel_render := _btn(rb_hb, I18nScript.t("CANCEL"), func(): _cancel_thumb_render(), AcidMenuButton.VariantKind.DANGER, true)
	btn_cancel_render.custom_minimum_size = Vector2(110.0, 32.0)

	# Предупреждение о превышении лимита карт/размера
	_limit_banner = PanelContainer.new()
	_limit_banner.theme_type_variation = &"PanelCard"
	_limit_banner.visible = false
	_view_catalog.add_child(_limit_banner)
	var lb_hb := HBoxContainer.new()
	lb_hb.add_theme_constant_override("separation", UI.SPACE_8)
	_limit_banner.add_child(lb_hb)
	_limit_lbl = Label.new()
	_limit_lbl.theme_type_variation = &"LabelCaption"
	_limit_lbl.add_theme_color_override("font_color", DUEL_COLOR)
	_limit_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_limit_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lb_hb.add_child(_limit_lbl)
	var btn_lim_min := _btn(lb_hb, I18nScript.t("MINIMIZE"), func():
		_limit_collapsed = true
		_sync_limit_banner_vis()
	, AcidMenuButton.VariantKind.SECONDARY, true)
	btn_lim_min.custom_minimum_size = Vector2(105.0, 30.0)
	var btn_lim_close := _btn(lb_hb, I18nScript.t("✕ CLOSE"), func():
		PreviewTrashHelper.set_limit_dismissed("maps", true)
		_limit_collapsed = false
		_sync_limit_banner_vis()
	, AcidMenuButton.VariantKind.DANGER, true)
	btn_lim_close.custom_minimum_size = Vector2(105.0, 30.0)

	var cat_scroll := ScrollContainer.new()
	cat_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cat_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cat_scroll.get_v_scroll_bar().value_changed.connect(_on_catalog_scroll_changed)
	_cat_scroll = cat_scroll
	_view_catalog.add_child(cat_scroll)
	_cards_grid = GridContainer.new()
	_cards_grid.columns = 3
	_cards_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_grid.add_theme_constant_override("h_separation", UI.SPACE_16)
	_cards_grid.add_theme_constant_override("v_separation", UI.SPACE_16)
	cat_scroll.add_child(_cards_grid)

	# ==========================================================================
	# ЭКРАН 2: СТРАНИЦА ВЫБРАННОЙ КАРТЫ (На весь экран)
	# ==========================================================================
	_view_detail = VBoxContainer.new()
	_view_detail.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view_detail.add_theme_constant_override("separation", UI.SPACE_16)
	_view_detail.visible = false
	stack.add_child(_view_detail)

	var det_head := HBoxContainer.new()
	det_head.add_theme_constant_override("separation", UI.SPACE_16)
	_view_detail.add_child(det_head)
	_btn_det_back = _btn(det_head, I18nScript.t("← BACK TO MAPS"), func():
		_gen += 1
		if not _trash_detail_item.is_empty():
			_trash_detail_item = {}
			_switch_view("trash")
			return
		_switch_view("catalog")
		if _last_dir_sig.is_empty():
			refresh()
		elif not _thumb_queue.is_empty():
			_start_thumb_worker()
	, AcidMenuButton.VariantKind.SECONDARY, true)
	_btn_det_back.custom_minimum_size = Vector2(180.0, UI.MIN_CLICK_H)
	_detail_title = Label.new()
	_detail_title.text = I18nScript.t("MAP")
	_detail_title.theme_type_variation = &"LabelSection"
	_detail_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	det_head.add_child(_detail_title)
	_detail_type = Label.new()
	_detail_type.text = I18nScript.t("FOOTBALL")
	_detail_type.theme_type_variation = &"LabelHudCaption"
	_detail_type.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	det_head.add_child(_detail_type)

	var det_hb := HBoxContainer.new()
	det_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	det_hb.add_theme_constant_override("separation", UI.SPACE_24)
	_view_detail.add_child(det_hb)

	# Левая колонка: большая галерея превью
	var left_det := PanelContainer.new()
	left_det.theme_type_variation = &"PanelWindow"
	left_det.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_det.size_flags_stretch_ratio = 1.25
	det_hb.add_child(left_det)
	var left_vb := VBoxContainer.new()
	left_vb.add_theme_constant_override("separation", UI.SPACE_16)
	left_det.add_child(left_vb)

	var shot_panel := PanelContainer.new()
	shot_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shot_panel.custom_minimum_size = Vector2(560.0, 320.0)
	var sb := ChamferStyleBox.new()
	sb.fill_color = UI.BG_MAIN
	sb.border_color = UI.BORDER_DEFAULT
	sb.border_width = UI.BORDER_W
	sb.cut_size = UI.CUT_SM
	shot_panel.add_theme_stylebox_override("panel", sb)
	left_vb.add_child(shot_panel)

	_shot = TextureRect.new()
	_shot.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	shot_panel.add_child(_shot)

	_preview_box = VBoxContainer.new()
	_preview_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_preview_box.add_theme_constant_override("separation", UI.SPACE_8)
	shot_panel.add_child(_preview_box)

	var load_prev_btn := AcidMenuButton.new()
	load_prev_btn.variant = AcidMenuButton.VariantKind.SECONDARY
	load_prev_btn.text = I18nScript.t("LOAD PREVIEW")
	UIIcons.set_button_icon(load_prev_btn, "camera", 16)
	load_prev_btn.custom_minimum_size = Vector2(220.0, UI.MIN_CLICK_H)
	load_prev_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	load_prev_btn.visible = false
	load_prev_btn.pressed.connect(func():
		var mm := _selected_meta()
		if not mm.is_empty():
			_gen += 1
			_make_shots(mm, _gen, true)
	)
	_btn_load_preview = load_prev_btn
	_preview_box.add_child(_btn_load_preview)

	_preview_progress = ProgressBar.new()
	_preview_progress.custom_minimum_size = Vector2(280.0, 24.0)
	_preview_progress.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_preview_progress.visible = false
	_preview_box.add_child(_preview_progress)

	_shot.mouse_filter = Control.MOUSE_FILTER_STOP
	_shot.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and _shots.is_empty():
			var mm := _selected_meta()
			if not mm.is_empty():
				_gen += 1
				_make_shots(mm, _gen, true)
	)

	var nav := HBoxContainer.new()
	nav.alignment = BoxContainer.ALIGNMENT_CENTER
	nav.add_theme_constant_override("separation", UI.SPACE_8)
	left_vb.add_child(nav)
	_btn(nav, "◀", func(): _step_shot(-1), AcidMenuButton.VariantKind.SECONDARY, true).custom_minimum_size = Vector2(56.0, UI.MIN_CLICK_H)
	_shot_lbl = Label.new()
	_shot_lbl.theme_type_variation = &"LabelCaption"
	_shot_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_shot_lbl.custom_minimum_size = Vector2(120.0, 0.0)
	_shot_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nav.add_child(_shot_lbl)
	_btn(nav, "▶", func(): _step_shot(1), AcidMenuButton.VariantKind.SECONDARY, true).custom_minimum_size = Vector2(56.0, UI.MIN_CLICK_H)

	var p_act := HBoxContainer.new()
	p_act.alignment = BoxContainer.ALIGNMENT_CENTER
	p_act.add_theme_constant_override("separation", UI.SPACE_8)
	left_vb.add_child(p_act)
	_btn_upload_preview = _btn(p_act, I18nScript.t("CUSTOM PREVIEW"), func():
		var m := _selected_meta()
		if m.is_empty():
			_set_status(I18nScript.t("Select a map from the list first"))
		elif m.has("builtin"):
			_set_status(I18nScript.t("Standard Arena preview is fixed"))
		elif not _can_modify_cover(m):
			_set_status(I18nScript.t("Only the map author can change cover images"))
		else:
			_img_dialog.popup_centered_ratio(0.7)
	, AcidMenuButton.VariantKind.SECONDARY, true, "image")
	_btn_upload_preview.custom_minimum_size = Vector2(170.0, UI.MIN_CLICK_H)

	_btn_render_3d = _btn(p_act, I18nScript.t("3D VIEW"), func():
		var m := _selected_meta()
		if not m.is_empty():
			_gen += 1
			_make_shots(m, _gen, true)
	, AcidMenuButton.VariantKind.SECONDARY, true, "camera")
	_btn_render_3d.custom_minimum_size = Vector2(120.0, UI.MIN_CLICK_H)

	_btn_remove_preview = _btn(p_act, I18nScript.t("RESET"), _on_remove_custom_preview, AcidMenuButton.VariantKind.DANGER, true, "close")
	_btn_remove_preview.custom_minimum_size = Vector2(130.0, UI.MIN_CLICK_H)
	_btn_remove_preview.visible = false

	# Правая колонка: описание, скрываемые подробности, код карты и кнопки
	var right_det := PanelContainer.new()
	right_det.theme_type_variation = &"PanelWindow"
	right_det.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_det.size_flags_stretch_ratio = 0.85
	det_hb.add_child(right_det)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", UI.SPACE_16)
	right_det.add_child(vb)

	var desc_card := PanelContainer.new()
	desc_card.theme_type_variation = &"PanelCard"
	vb.add_child(desc_card)
	var desc_vb := VBoxContainer.new()
	desc_vb.add_theme_constant_override("separation", UI.SPACE_4)
	desc_card.add_child(desc_vb)

	var dl := Label.new()
	dl.text = I18nScript.t("DESCRIPTION:")
	dl.theme_type_variation = &"LabelCaption"
	dl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	desc_vb.add_child(dl)
	_desc = Label.new()
	_desc.theme_type_variation = &"LabelCaption"
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.custom_minimum_size = Vector2(360.0, 80.0)
	desc_vb.add_child(_desc)

	var info_row := HBoxContainer.new()
	info_row.add_theme_constant_override("separation", UI.SPACE_8)
	vb.add_child(info_row)
	_btn_details_toggle = _btn(info_row, I18nScript.t("MAP DETAILS ▸"), func():
		if _details_box:
			_details_box.visible = not _details_box.visible
			_btn_details_toggle.text = I18nScript.t("MAP DETAILS ▾") if _details_box.visible else I18nScript.t("MAP DETAILS ▸")
	, AcidMenuButton.VariantKind.SECONDARY, true, "info")
	_btn_details_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_btn_copy_map = _btn(info_row, I18nScript.t("MAP CODE"), func():
		var m := _selected_meta()
		var csha := str(m.get("content_sha", ""))
		if m.is_empty() or csha.is_empty():
			_set_status(I18nScript.t("Selected map has no code (resave it in the editor)"))
			return
		var code := AuthorCrypto.format_code(csha, 4, 8)
		DisplayServer.clipboard_set(code)
		_set_status(I18nScript.t("Map code copied: %s") % code)
	, AcidMenuButton.VariantKind.SECONDARY, true)
	_btn_copy_map.custom_minimum_size = Vector2(150.0, UI.MIN_CLICK_H)

	_details_box = PanelContainer.new()
	_details_box.theme_type_variation = &"PanelCard"
	_details_box.visible = false
	vb.add_child(_details_box)
	_details_lbl = Label.new()
	_details_lbl.theme_type_variation = &"LabelCaption"
	_details_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_details_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_details_box.add_child(_details_lbl)

	var spc := Control.new()
	spc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(spc)

	_status = Label.new()
	_status.theme_type_variation = &"LabelCaption"
	_status.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_status)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", UI.SPACE_8)
	_det_row1 = row1
	vb.add_child(row1)
	_btn_play = _btn(row1, I18nScript.t("▶ PLAY"), func():
		var m := _selected_meta()
		if not m.is_empty():
			PreviewTrashHelper.touch_recent_map(str(m["path"]))
			play_requested.emit(str(m["path"]))
	, AcidMenuButton.VariantKind.PRIMARY)
	_btn_play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_edit = _btn(row1, I18nScript.t("EDIT"), func():
		var m := _selected_meta()
		if not m.is_empty() and not m.has("builtin"):
			PreviewTrashHelper.touch_recent_map(str(m["path"]))
			edit_requested.emit(str(m["path"]))
	, AcidMenuButton.VariantKind.SECONDARY, false, "edit")
	_btn_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_dl = _btn(row1, I18nScript.t("DOWNLOAD"), _on_download, AcidMenuButton.VariantKind.SECONDARY, false, "download")
	_btn_dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	_det_trash_row = HBoxContainer.new()
	_det_trash_row.add_theme_constant_override("separation", UI.SPACE_8)
	_det_trash_row.visible = false
	vb.add_child(_det_trash_row)
	var b_tr_rest := _btn(_det_trash_row, I18nScript.t("RESTORE"), _on_det_restore_pressed, AcidMenuButton.VariantKind.PRIMARY, false, "recycle")
	b_tr_rest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b_tr_del := _btn(_det_trash_row, I18nScript.t("DELETE FOREVER"), _on_det_delete_forever_pressed, AcidMenuButton.VariantKind.DANGER, false, "fire")
	b_tr_del.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# ==========================================================================
	# ЭКРАН 3: УПРАВЛЕНИЕ МАСТЕРСКОЙ (универсальные настройки)
	# ==========================================================================
	_view_manage = VBoxContainer.new()
	_view_manage.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view_manage.add_theme_constant_override("separation", UI.SPACE_24)
	_view_manage.visible = false
	stack.add_child(_view_manage)

	var man_head := HBoxContainer.new()
	man_head.add_theme_constant_override("separation", UI.SPACE_16)
	_view_manage.add_child(man_head)
	_btn(man_head, I18nScript.t("← BACK TO MAPS"), func(): _switch_view("catalog"), AcidMenuButton.VariantKind.SECONDARY, true).custom_minimum_size = Vector2(180.0, UI.MIN_CLICK_H)
	var man_title := Label.new()
	man_title.text = I18nScript.t("WORKSHOP MANAGEMENT")
	man_title.theme_type_variation = &"LabelSection"
	man_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	man_head.add_child(man_title)

	var man_cols := HBoxContainer.new()
	man_cols.add_theme_constant_override("separation", UI.SPACE_24)
	_view_manage.add_child(man_cols)

	# Блок 1: Ключ автора и ID
	var key_panel := PanelContainer.new()
	key_panel.theme_type_variation = &"PanelWindow"
	key_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	man_cols.add_child(key_panel)
	var key_vb := VBoxContainer.new()
	key_vb.add_theme_constant_override("separation", UI.SPACE_16)
	key_panel.add_child(key_vb)
	var key_hdr := Label.new()
	key_hdr.text = I18nScript.t("AUTHORSHIP & KEY")
	key_hdr.theme_type_variation = &"LabelHudCaption"
	key_vb.add_child(key_hdr)
	_my_id_lbl = Label.new()
	_my_id_lbl.theme_type_variation = &"LabelCaption"
	_my_id_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	key_vb.add_child(_my_id_lbl)
	_btn(key_vb, I18nScript.t("COPY MY AUTHOR ID"), func():
		var my_id := AuthorCrypto.format_code(AuthorCrypto.get_my_author_id())
		DisplayServer.clipboard_set(my_id)
		_set_status(I18nScript.t("Your Author ID copied: %s") % my_id)
	, AcidMenuButton.VariantKind.SECONDARY, true, "clipboard")
	_btn(key_vb, I18nScript.t("BACKUP PRIVATE KEY"), func():
		_key_export_dlg.current_file = "author_private.key"
		_key_export_dlg.popup_centered_ratio(0.65)
	, AcidMenuButton.VariantKind.SECONDARY, true, "key")
	_btn(key_vb, I18nScript.t("RESTORE KEY FROM FILE"), func():
		_key_import_dlg.popup_centered_ratio(0.65)
	, AcidMenuButton.VariantKind.SECONDARY, true)

	# Блок 2: Файлы и папка карт
	var files_panel := PanelContainer.new()
	files_panel.theme_type_variation = &"PanelWindow"
	files_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	man_cols.add_child(files_panel)
	var files_vb := VBoxContainer.new()
	files_vb.add_theme_constant_override("separation", UI.SPACE_16)
	files_panel.add_child(files_vb)
	var files_hdr := Label.new()
	files_hdr.text = I18nScript.t("MAPS FOLDER & IMPORT")
	files_hdr.theme_type_variation = &"LabelHudCaption"
	files_vb.add_child(files_hdr)
	_dir_lbl = Label.new()
	_dir_lbl.theme_type_variation = &"LabelCaption"
	_dir_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_dir_lbl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	files_vb.add_child(_dir_lbl)
	_btn(files_vb, I18nScript.t("IMPORT MAP (.obimap)"), func(): _dialog.popup_centered_ratio(0.7), AcidMenuButton.VariantKind.SECONDARY, true)
	_btn(files_vb, I18nScript.t("OPEN MAPS FOLDER"), _open_dir, AcidMenuButton.VariantKind.SECONDARY, true)
	_btn(files_vb, I18nScript.t("CHOOSE ANOTHER FOLDER"), func(): _dir_dialog.popup_centered_ratio(0.7), AcidMenuButton.VariantKind.SECONDARY, true)

	_manage_status = Label.new()
	_manage_status.theme_type_variation = &"LabelCaption"
	_manage_status.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	_manage_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_view_manage.add_child(_manage_status)

	# ==========================================================================
	# ЭКРАН 4: КОРЗИНА КАРТ (автоудаление через 7 дней)
	# ==========================================================================
	_view_trash = VBoxContainer.new()
	_view_trash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_view_trash.add_theme_constant_override("separation", UI.SPACE_16)
	_view_trash.visible = false
	stack.add_child(_view_trash)

	var tr_head := HBoxContainer.new()
	tr_head.add_theme_constant_override("separation", UI.SPACE_16)
	_view_trash.add_child(tr_head)
	_btn(tr_head, I18nScript.t("← BACK TO MAPS"), func(): _switch_view("catalog"), AcidMenuButton.VariantKind.SECONDARY, true).custom_minimum_size = Vector2(180.0, UI.MIN_CLICK_H)
	var tr_title := Label.new()
	tr_title.text = I18nScript.t("MAP TRASH")
	tr_title.theme_type_variation = &"LabelSection"
	tr_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr_head.add_child(tr_title)
	var tr_note := Label.new()
	tr_note.text = I18nScript.t("Auto-deleted after 7 days")
	tr_note.theme_type_variation = &"LabelCaption"
	tr_note.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	tr_head.add_child(tr_note)

	_trash_empty_lbl = Label.new()
	_trash_empty_lbl.text = I18nScript.t("Trash is empty.")
	_trash_empty_lbl.theme_type_variation = &"LabelCaption"
	_trash_empty_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_trash_empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_trash_empty_lbl.visible = false
	_view_trash.add_child(_trash_empty_lbl)

	var tr_scroll := ScrollContainer.new()
	tr_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_view_trash.add_child(tr_scroll)
	_trash_list_vb = VBoxContainer.new()
	_trash_list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trash_list_vb.add_theme_constant_override("separation", UI.SPACE_8)
	tr_scroll.add_child(_trash_list_vb)

	_confirm_dlg = ConfirmDialogScene.instantiate() as AcidConfirmDialog
	_confirm_dlg.confirmed.connect(func():
		if not _pending_forever_id.is_empty():
			PreviewTrashHelper.delete_forever("maps", _pending_forever_id)
			var was_viewing_deleted := not _trash_detail_item.is_empty() and str(_trash_detail_item.get("id", "")) == _pending_forever_id
			_pending_forever_id = ""
			if was_viewing_deleted:
				_trash_detail_item = {}
				_switch_view("trash")
			else:
				_refresh_trash_view()
			_update_trash_button()
	)
	add_child(_confirm_dlg)

	_dialog = FileDialog.new()
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.use_native_dialog = true
	_dialog.filters = PackedStringArray([I18nScript.t("*.obimap ; OBI-FPV Map")])
	_dialog.file_selected.connect(_on_import_selected)
	get_window().files_dropped.connect(_imp_ws_drop)
	add_child(_dialog)
	_dir_dialog = FileDialog.new()
	_dir_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_dir_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dir_dialog.use_native_dialog = true
	_dir_dialog.dir_selected.connect(func(p: String):
		IO.set_maps_dir(p)
		refresh()
	)
	add_child(_dir_dialog)
	_img_dialog = FileDialog.new()
	_img_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILES
	_img_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_img_dialog.use_native_dialog = true
	_img_dialog.filters = PackedStringArray([
		I18nScript.t("*.png,*.jpg,*.jpeg,*.webp,*.bmp,*.tga,*.svg ; Images (*.png, *.jpg, *.jpeg, *.webp, *.bmp, *.tga, *.svg)"),
		I18nScript.t("*.png ; PNG image"),
		I18nScript.t("*.jpg,*.jpeg ; JPEG image"),
		I18nScript.t("*.webp ; WebP image"),
		I18nScript.t("*.* ; All files")
	])
	_img_dialog.files_selected.connect(_on_preview_files_selected)
	add_child(_img_dialog)

	_key_export_dlg = FileDialog.new()
	_key_export_dlg.title = I18nScript.t("Backup author key (never share this file!)")
	_key_export_dlg.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	_key_export_dlg.access = FileDialog.ACCESS_FILESYSTEM
	_key_export_dlg.use_native_dialog = true
	_key_export_dlg.filters = PackedStringArray([I18nScript.t("*.key ; Author key (*.key)")])
	_key_export_dlg.file_selected.connect(func(p: String):
		if AuthorCrypto.export_key_file(p):
			_status.text = I18nScript.t("Key saved: %s (keep it secret!)") % p.get_file()
		else:
			_status.text = I18nScript.t("Failed to save key")
	)
	add_child(_key_export_dlg)

	_key_import_dlg = FileDialog.new()
	_key_import_dlg.title = I18nScript.t("Restore author key")
	_key_import_dlg.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_key_import_dlg.access = FileDialog.ACCESS_FILESYSTEM
	_key_import_dlg.use_native_dialog = true
	_key_import_dlg.filters = PackedStringArray([I18nScript.t("*.key ; Author key (*.key)")])
	_key_import_dlg.file_selected.connect(func(p: String):
		var res := AuthorCrypto.import_key_file(p)
		if bool(res.get("ok", false)):
			_status.text = I18nScript.t("Key restored! Your ID: %s") % AuthorCrypto.format_code(str(res["author_id"]))
			refresh()
		else:
			_status.text = str(res.get("err", I18nScript.t("Failed to load key")))
	)
	add_child(_key_import_dlg)

func _open_dir() -> void:
	var p := IO.real_dir()
	if OS.get_name() == "Windows":
		OS.create_process("explorer.exe", [p.replace("/", "\\")])
	else:
		OS.shell_open(p)

func _on_download() -> void:
	var sel: Dictionary = _selected_meta()
	var map_data: Dictionary = IO.load_builtin_map(str(sel.get("path", IO.BUILTIN)))
	if map_data.is_empty():
		map_data = IO.builtin_map()
	var p := IO.save_copy(map_data)
	refresh()
	_status.text = (I18nScript.t("Downloaded: %s") % p.get_file()) if p != "" else I18nScript.t("Failed to save")

func _on_import_selected(path: String) -> void:
	var xt := path.get_extension().to_lower()
	var err := IO.import_file(path)
	if xt == "obipart" or xt == "obipack":
		if err != "":
			_status.text = err
		else:
			_status.text = I18nScript.t("Part added to library (in editor: Templates tab)")
		return
	refresh()
	if err != "":
		_status.text = err
	else:
		_status.text = I18nScript.t("Map imported")

func _on_preview_files_selected(paths: PackedStringArray) -> void:
	var m := _selected_meta()
	if m.is_empty() or m.has("builtin"):
		_set_status(I18nScript.t("Cannot upload preview for this map"))
		return
	if not _can_modify_cover(m):
		_set_status(I18nScript.t("Only the map author can change cover images"))
		return
	if paths.is_empty():
		return
	var base := _get_map_base_path(m)
	if base == "":
		return
	_delete_custom_preview_files(m)
	var count := 0
	var last_err := ""
	var total := paths.size()
	for i in range(total):
		var p := paths[i]
		var ext := p.get_extension().to_lower()
		if not SUPPORTED_IMG_EXTS.has(ext):
			continue
		var v_err := PreviewTrashHelper.validate_custom_image(p)
		if not v_err.is_empty():
			last_err = v_err
			continue
		var dst: String = ""
		if total == 1:
			dst = base + "_preview." + ext
		else:
			dst = base + "_preview_%d." % (i + 1) + ext
		var err := DirAccess.copy_absolute(p, dst)
		if err == OK:
			count += 1
	if count > 0:
		_cache.clear()
		_last_dir_sig = ""
		_tile_sig_by_path.erase(str(m.get("path", "")))
		_status.text = I18nScript.t("Preview updated successfully (%d)") % count + (" (%s)" % last_err if not last_err.is_empty() else "")
		_on_selected()
	else:
		_status.text = I18nScript.t("Error: %s") % (last_err if not last_err.is_empty() else I18nScript.t("failed to save preview"))

func _delete_custom_preview_files(m: Dictionary) -> void:
	var existing := _find_custom_previews(m)
	for f in existing:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(f)

func _on_remove_custom_preview() -> void:
	var m := _selected_meta()
	var in_trash := not _trash_detail_item.is_empty()
	if _btn_det_back:
		_btn_det_back.text = I18nScript.t("← BACK TO TRASH") if in_trash else I18nScript.t("← BACK TO MAPS")
	if _det_row1:
		_det_row1.visible = not in_trash
	if _det_trash_row:
		_det_trash_row.visible = in_trash
	if m.is_empty():
		return
	if not _can_modify_cover(m):
		_set_status(I18nScript.t("Only the map author can remove cover images"))
		return
	_delete_custom_preview_files(m)
	_cache.clear()
	_last_dir_sig = ""
	_tile_sig_by_path.erase(str(m.get("path", "")))
	_status.text = I18nScript.t("Custom preview removed. Loading 3D view…")
	_gen += 1
	var cached_shots := PreviewTrashHelper.load_cached_shots(_disk_key_for_map(m))
	if not cached_shots.is_empty():
		_make_shots(m, _gen, false)
	else:
		_make_shots(m, _gen, true)

func _imp_ws_drop(files: PackedStringArray) -> void:
	if not is_visible_in_tree():
		return
	var img_files := PackedStringArray()
	for p in files:
		var xt := p.get_extension().to_lower()
		if xt == "obimap" or xt == "obipart" or xt == "obipack":
			_on_import_selected(p)
		elif SUPPORTED_IMG_EXTS.has(xt):
			img_files.append(p)
	if not img_files.is_empty():
		var m := _selected_meta()
		if m.is_empty():
			_set_status(I18nScript.t("Select a map from the list to attach a preview"))
		elif m.has("builtin"):
			_set_status(I18nScript.t("Cannot change the Standard Arena preview"))
		elif not _can_modify_cover(m):
			_set_status(I18nScript.t("Only the map author can change cover images"))
		else:
			_on_preview_files_selected(img_files)

func _remove_map_from_ui(mp: String) -> void:
	_map_by_path.erase(mp)
	_selected_paths.erase(mp)
	_thumb_queued_paths.erase(mp)
	_tile_sig_by_path.erase(mp)
	var tile := _tile_by_path.get(mp) as Node
	if is_instance_valid(tile):
		tile.queue_free()
	_tile_by_path.erase(mp)
	for i in range(_all_maps.size() - 1, -1, -1):
		if str((_all_maps[i] as Dictionary).get("path", "")) == mp:
			_all_maps.remove_at(i)

func _move_selected_to_trash() -> void:
	if _selected_paths.is_empty():
		return
	var moved_paths: Array[String] = []
	for p in _selected_paths.keys():
		var m: Dictionary = _selected_paths[p]
		if m.has("builtin"):
			continue
		var sidecars := _find_custom_previews(m)
		var extra := {
			"map_type": IO.get_map_type(m),
			"creator": str(m.get("creator", "")),
			"count": int(m.get("count", 0)),
			"file_size": int(m.get("file_size", 0)),
			"created": int(m.get("created", 0)),
			"content_sha": IO.get_map_code(m),
			"author_id": IO.get_author_code(m),
		}
		if PreviewTrashHelper.move_to_trash("maps", p, str(m.get("name", p.get_file())), extra, sidecars):
			moved_paths.append(str(p))
	for p in moved_paths:
		_remove_map_from_ui(p)
	_selected_paths.clear()
	_select_mode = false
	_update_bulk_ui()
	_update_trash_button()
	if not moved_paths.is_empty():
		IO.invalidate_maps_cache()
		_last_dir_sig = ""
		_apply_filters_and_render()

func _refresh_trash_view() -> void:
	if not _trash_list_vb:
		return
	for ch in _trash_list_vb.get_children():
		ch.queue_free()
	var items := PreviewTrashHelper.list_trash("maps")
	if _trash_empty_lbl:
		_trash_empty_lbl.visible = items.is_empty()
	for it in items:
		var tid := str(it.get("id", ""))
		var extra: Dictionary = it.get("extra", {}) if it.get("extra", {}) is Dictionary else {}
		var trash_mt := IO.normalize_map_type(str(extra.get("map_type", IO.MAP_TYPE_FOOTBALL)))
		var is_duel := (trash_mt == IO.MAP_TYPE_DUEL)
		var is_freeze := (trash_mt == IO.MAP_TYPE_FREEZE)
		var csha := str(extra.get("content_sha", ""))
		var aid := str(extra.get("author_id", ""))
		var creator := str(extra.get("creator", ""))
		var obj_cnt := int(extra.get("count", 0))
		var f_sz := int(extra.get("file_size", 0))
		var dkey := PreviewTrashHelper.normalize_sha_key(csha) if not csha.is_empty() else ""

		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.tooltip_text = I18nScript.t("Click to open full map preview")
		var sb_n := ChamferStyleBox.new()
		sb_n.fill_color = UI.BG_PANEL
		sb_n.border_color = UI.BORDER_DEFAULT
		sb_n.border_width = 1.0
		sb_n.cut_size = UI.CUT_SM
		sb_n.content_margin_left = 12.0
		sb_n.content_margin_right = 12.0
		sb_n.content_margin_top = 10.0
		sb_n.content_margin_bottom = 10.0
		var sb_h := sb_n.duplicate() as ChamferStyleBox
		sb_h.fill_color = UI.BG_PANEL_ALT
		sb_h.border_color = UI.ACCENT_PRIMARY
		card.add_theme_stylebox_override("panel", sb_n)
		card.mouse_entered.connect(func():
			if is_instance_valid(card):
				card.add_theme_stylebox_override("panel", sb_h)
		)
		card.mouse_exited.connect(func():
			if is_instance_valid(card):
				card.add_theme_stylebox_override("panel", sb_n)
		)
		var it_copy: Dictionary = it.duplicate(true)
		card.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				_open_trash_map_detail(it_copy)
		)
		_trash_list_vb.add_child(card)

		var hb := HBoxContainer.new()
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_theme_constant_override("separation", UI.SPACE_16)
		card.add_child(hb)

		var thumb_wrap := PanelContainer.new()
		thumb_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb_wrap.custom_minimum_size = Vector2(104.0, 58.0)
		var th_sb := ChamferStyleBox.new()
		th_sb.fill_color = UI.BG_MAIN
		th_sb.border_color = UI.BORDER_DEFAULT
		th_sb.border_width = 1.0
		th_sb.cut_size = UI.CUT_XS
		thumb_wrap.add_theme_stylebox_override("panel", th_sb)
		hb.add_child(thumb_wrap)

		var thumb_tr := TextureRect.new()
		thumb_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		thumb_tr.set_anchors_preset(Control.PRESET_FULL_RECT)
		thumb_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var sidecar_ps := PreviewTrashHelper.trash_sidecar_paths("maps", it)
		var thumb_tex: Texture2D = null
		if not sidecar_ps.is_empty():
			thumb_tex = PreviewTrashHelper.load_image_texture(sidecar_ps[0], 480, 270)
		if thumb_tex == null and not dkey.is_empty():
			thumb_tex = PreviewTrashHelper.load_cached_thumb(dkey, 0)
		thumb_tr.texture = thumb_tex if thumb_tex != null else UIIcons.get_map_mode_badge_texture(trash_mt)
		thumb_wrap.add_child(thumb_tr)

		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 4)
		hb.add_child(vb)

		var top_line := HBoxContainer.new()
		top_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_line.add_theme_constant_override("separation", UI.SPACE_8)
		vb.add_child(top_line)

		var mode_ic := TextureRect.new()
		mode_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mode_ic.custom_minimum_size = Vector2(18.0, 18.0)
		mode_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		mode_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		mode_ic.texture = UIIcons.get_map_mode_badge_texture(trash_mt)
		top_line.add_child(mode_ic)

		var nm := Label.new()
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nm.text = str(it.get("name", I18nScript.t("Map")))
		nm.theme_type_variation = &"LabelHudCaption"
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		top_line.add_child(nm)

		var meta_top := PackedStringArray()
		meta_top.append(I18nScript.t("FREEZE TAG") if is_freeze else (I18nScript.t("DUEL") if is_duel else I18nScript.t("FOOTBALL")))
		if not creator.is_empty():
			meta_top.append(I18nScript.t("Author: %s") % creator)
		if obj_cnt > 0:
			meta_top.append(I18nScript.t("Objects: %d") % obj_cnt)
		if f_sz > 0:
			meta_top.append(_format_size(f_sz))
		var meta_lbl := Label.new()
		meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		meta_lbl.text = " • ".join(meta_top)
		meta_lbl.theme_type_variation = &"LabelCaption"
		meta_lbl.add_theme_color_override("font_color", DUEL_COLOR if is_duel else UI.ACCENT_PRIMARY)
		top_line.add_child(meta_lbl)

		var sub_parts := PackedStringArray()
		if not csha.is_empty():
			sub_parts.append(I18nScript.t("Map code: %s") % AuthorCrypto.format_code(csha, 4, 8))
		if not aid.is_empty():
			sub_parts.append(I18nScript.t("Author code: %s") % AuthorCrypto.format_code(aid))
		sub_parts.append(I18nScript.t("Days until deletion: %d") % int(it.get("days_left", 7)))
		sub_parts.append(I18nScript.t("Click for preview"))

		var info := Label.new()
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.text = " • ".join(sub_parts)
		info.theme_type_variation = &"LabelCaption"
		info.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		vb.add_child(info)

		_btn(hb, I18nScript.t("RESTORE"), func():
			if PreviewTrashHelper.restore_from_trash("maps", tid):
				_refresh_trash_view()
				_update_trash_button()
				refresh()
		, AcidMenuButton.VariantKind.SECONDARY, true, "recycle").custom_minimum_size = Vector2(170.0, UI.MIN_CLICK_H)
		_btn(hb, I18nScript.t("DELETE FOREVER"), func():
			_pending_forever_id = tid
			if _confirm_dlg:
				_confirm_dlg.open(I18nScript.t("DELETE FOREVER"), I18nScript.t("Permanently delete map \"%s\"? This cannot be undone.") % str(it.get("name", "")), I18nScript.t("DELETE"))
		, AcidMenuButton.VariantKind.DANGER, true, "fire").custom_minimum_size = Vector2(190.0, UI.MIN_CLICK_H)
