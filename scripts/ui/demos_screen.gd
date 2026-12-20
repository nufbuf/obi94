class_name DemosScreen extends Control
const I18nScript = preload("res://scripts/core/i18n.gd")

# ==============================================================================
# DemosScreen: Экран списка и управления реплеями (демками)
# ==============================================================================

signal closed()
signal play_demo_requested(demo_path: String)

const DemoFormatScript = preload("res://scripts/demo/demo_format.gd")
const StickHeatmapScript = preload("res://scripts/ui/stick_heatmap_view.gd")
const ConfirmDialogScene = preload("res://ui/components/confirm_dialog.tscn")
const UITheme = preload("res://ui/theme/ui_theme.tres")
const PreviewTrashHelper = preload("res://scripts/ui/preview_trash_helper.gd")
const IO = preload("res://scripts/maps/custom_map_io.gd")
const AuthorCrypto = preload("res://scripts/maps/author_crypto.gd")
const ARENA = preload("res://maps/test_arena/map.tscn")
const DUEL_COLOR := Color("#FF9F1C")
const FREEZE_COLOR := Color(0.26, 0.85, 1.0, 1.0)
const BLUE_TEAM_COLOR := Color("#4DA6FF")
const MAX_DEMOS_LOAD := 500
const MAX_DEMO_FILE_BYTES := 50 * 1024 * 1024
const MAX_MAP_FILE_BYTES := 15 * 1024 * 1024
const MAX_MAP_OBJECTS := 25000

var _limit_banner: PanelContainer = null
var _limit_lbl: Label = null
var _btn_limit_warn: Button = null
var _limit_collapsed: bool = false
var _has_limit_warning: bool = false
var _thumb_queue_idx: int = 0
const DEFAULT_SHOT_POS := Vector3(-27.0, 22.0, -44.0)
const DEFAULT_SHOT_TARGET := Vector3(0.0, 4.0, 5.0)

var _view_catalog: VBoxContainer = null
var _view_detail: VBoxContainer = null
var _view_trash: VBoxContainer = null
var _demos_grid: GridContainer = null
var _empty_lbl: Label = null
var _demos_data: Array = [] # Array of Dictionary (metadata)
var _demo_by_path: Dictionary = {} # file_path -> Dictionary (metadata)
var _tile_by_path: Dictionary = {} # file_path -> Control (tile)
var _tile_sig_by_path: Dictionary = {} # file_path -> String ("mtime|size")
var _selected_idx: int = -1
var _selected_path: String = ""

# Фильтры и загрузка
var _filter_scope: String = "all" # "all" | "solo" | "net"
var _filter_net_kind: String = "all" # "all" | "casual" | "serious"
var _filter_mode: String = "all" # "all" | "football" | "duel" | "freeze" | "training"
var _last_visible_paths: Array[String] = []
var _scope_btns: Dictionary = {} # String -> Button
var _net_subfilter_box: HBoxContainer = null
var _net_kind_btns: Dictionary = {} # String -> Button
var _mode_chip_btns: Dictionary = {} # String -> Button
var _btn_adv_filters: Button = null
var _adv_filters_panel: PanelContainer = null
var _search_edit: LineEdit = null
var _player_input: LineEdit = null
var _player_chips_box: HFlowContainer = null
var _player_suggest_panel: PanelContainer = null
var _player_suggest_vb: VBoxContainer = null
var _stack_ctrl: Control = null
var _suppress_suggest_hide: bool = false
var _player_chips: Array = [] # Array of Dictionary {key, label, nick_low, code_norm, is_exact_aid}
var _known_players: Array = [] # Array of Dictionary {name, author_id, code_fmt, code_norm, name_low, count}
var _filter_date_mode: OptionButton = null
var _date_custom_box: HBoxContainer = null
var _date_day_spin: SpinBox = null
var _date_month_spin: SpinBox = null
var _date_year_spin: SpinBox = null
var _filter_dur_mode: OptionButton = null
var _dur_min_spin: SpinBox = null
var _dur_sec_spin: SpinBox = null
var _sort_by: OptionButton = null
var _loading_panel: PanelContainer = null
var _loading_lbl: Label = null
var _loading_bar: ProgressBar = null
var _render_banner: PanelContainer = null
var _render_spin_lbl: Label = null
var _render_banner_lbl: Label = null
var _render_banner_bar: ProgressBar = null
var _spin_timer: float = 0.0
var _spin_idx: int = 0

# Массовый выбор и корзина
var _select_mode: bool = false
var _selected_paths: Dictionary = {} # file_path -> Dictionary
var _btn_select_mode: Button = null
var _btn_trash_view: Button = null
var _bulk_bar: PanelContainer = null
var _bulk_lbl: Label = null
var _trash_list_vb: VBoxContainer = null
var _trash_empty_lbl: Label = null
var _pending_forever_id: String = ""

# Страница предпросмотра демки
var _lbl_details_title: Label = null
var _lbl_details_date: Label = null
var _lbl_details_info: Label = null
var _stats_tree: Tree = null
var _btn_det_back: Button = null
var _btn_play: Button = null
var _btn_sticks: Button = null
var _btn_delete: Button = null
var _det_btn_hb: HBoxContainer = null
var _det_trash_hb: HBoxContainer = null
var _btn_det_restore: Button = null
var _btn_det_delete_forever: Button = null
var _det_shot: TextureRect = null
var _det_shot_lbl: Label = null
var _det_preview_box: VBoxContainer = null
var _det_btn_load_preview: Button = null
var _det_preview_progress: ProgressBar = null
var _det_btn_render_3d: Button = null
var _det_codes_hb: HBoxContainer = null
var _det_shots: Array = []
var _det_shot_idx: int = 0
var _det_shot_note: String = ""
var _det_gen: int = 0
var _det_cur_dkey: String = ""
var _det_cur_map_path: String = ""
var _trash_detail_item: Dictionary = {}
var _trash_detail_meta: Dictionary = {}
var _stick_modal: Control = null
var _stick_modal_view: StickHeatmapView = null
var _stick_modal_title: Label = null
var _stick_modal_player_sel: OptionButton = null
var _stick_modal_demo_path: String = ""

# Настройки повторов (поповер автозаписи)
var _btn_autorec: Button = null
var _autorec_popover: PanelContainer = null
var _chk_record: CheckBox = null
var _demo_filter_chks: Array[Dictionary] = []
var _lbl_folder_path: Label = null
var _file_dialog: FileDialog = null
var _confirm_dialog: AcidConfirmDialog = null
var _pending_delete_path: String = ""
var _pending_delete_mode: String = "trash" # "trash" | "forever"

# Очередь мини-превью карт и сессионный кэш
static var _session_meta_cache: Dictionary = {} # file_path -> {"mtime": int, "size": int, "meta": Dictionary}
static var _session_map_dkey_cache: Dictionary = {} # map_path -> dkey
var _last_dir_sig: String = ""
var _load_gen: int = 0
var _render_gen: int = 0
var _thumb_queue: Array = []
var _thumb_queued_paths: Dictionary = {}
var _thumb_worker_gen: int = 0
var _thumb_worker_running: bool = false
var _demos_scroll: ScrollContainer = null
var _map_name_to_path: Dictionary = {}
var _map_code_to_path: Dictionary = {}
var _map_meta_by_path: Dictionary = {}
var _map_name_index_built: bool = false

func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	_build_ui()
	var ss = _get_settings()
	if ss and ss.has_signal("demo_record_settings_changed"):
		if not ss.demo_record_settings_changed.is_connected(_sync_demo_record_ui):
			ss.demo_record_settings_changed.connect(_sync_demo_record_ui)
	_sync_demo_record_ui()
	visibility_changed.connect(func():
		if visible:
			_select_mode = false
			_selected_paths.clear()
			_set_autorec_popover_open(false)
			_switch_view("catalog")
			_sync_demo_record_ui()
			refresh_demos()
		else:
			_set_autorec_popover_open(false)
			_thumb_worker_gen += 1
			_thumb_worker_running = false
	)
	_switch_view("catalog")
	if visible:
		refresh_demos()

func _switch_view(view_name: String) -> void:
	_hide_player_suggestions()
	var target_view: String = view_name
	var open_autorec: bool = false
	if target_view == "manage":
		target_view = "catalog"
		open_autorec = true
	_set_autorec_popover_open(open_autorec)
	if target_view != "catalog":
		_thumb_worker_gen += 1
		_thumb_worker_running = false
	if target_view != "detail":
		_det_gen += 1
	if _view_catalog: _view_catalog.visible = (target_view == "catalog")
	if _view_detail: _view_detail.visible = (target_view == "detail")
	if _view_trash: _view_trash.visible = (target_view == "trash")
	if target_view == "trash":
		_refresh_trash_view()
	elif target_view == "catalog" and not _last_dir_sig.is_empty() and not _thumb_queue.is_empty() and not _thumb_worker_running and visible:
		_start_thumb_worker()
	_update_bulk_ui()

func _update_trash_button() -> void:
	if _btn_trash_view:
		var cnt := PreviewTrashHelper.count_trash("demos")
		_btn_trash_view.text = I18nScript.t("TRASH (%d)") % cnt if cnt > 0 else I18nScript.t("TRASH")
		UIIcons.set_button_icon(_btn_trash_view, "trash", 16)

## Быстрое обновление режима выбора без пересоздания плиток (без лагов)
func _refresh_select_visuals() -> void:
	if _demos_grid == null:
		_update_bulk_ui()
		return
	for tile in _demos_grid.get_children():
		if not tile.has_meta("sel_chk"):
			continue
		var c := tile.get_meta("sel_chk") as CheckBox
		if not is_instance_valid(c):
			continue
		var want: bool = _selected_paths.has(str(tile.get_meta("sel_path")))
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
		_bulk_lbl.text = I18nScript.t("Selected replays: %d") % _selected_paths.size()

func _clear_all_tiles() -> void:
	for fp in _tile_by_path:
		var t := _tile_by_path[fp] as Node
		if is_instance_valid(t):
			t.queue_free()
	_tile_by_path.clear()
	_tile_sig_by_path.clear()
	_demo_by_path.clear()
	_thumb_queue.clear()
	_thumb_queued_paths.clear()
	if _demos_grid:
		for ch in _demos_grid.get_children():
			ch.queue_free()

func refresh_demos() -> void:
	_load_gen += 1
	var my_lgen := _load_gen
	PreviewTrashHelper.purge_expired("demos")
	_update_trash_button()

	var ss = _get_settings()
	var demos_dir: String = ss.get_resolved_demos_dir() if ss else "user://demos"
	if _lbl_folder_path:
		_lbl_folder_path.text = ProjectSettings.globalize_path(demos_dir)

	var dir := DirAccess.open(demos_dir)
	if dir == null:
		_last_dir_sig = ""
		_demos_data.clear()
		_clear_all_tiles()
		_selected_path = ""
		_selected_idx = -1
		_update_details_view()
		if _loading_panel: _loading_panel.visible = false
		if _empty_lbl: _empty_lbl.visible = true
		return

	dir.list_dir_begin()
	var fname := dir.get_next()
	var raw_files: Array[String] = []
	var all_paths_set: Dictionary = {}
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".obidemo"):
			var full_fp := demos_dir.path_join(fname)
			raw_files.append(full_fp)
			all_paths_set[full_fp] = true
		fname = dir.get_next()
	dir.list_dir_end()
	raw_files.sort()

	if ss:
		ss.begin_limits_probe()
	var max_demos := int(ss.limit_demos_count) if ss else MAX_DEMOS_LOAD
	var max_demo_mb := int(ss.limit_demo_mb) if ss else 50
	var max_demo_bytes := max_demo_mb * 1024 * 1024
	var limit_msgs: PackedStringArray = []
	if ss and ss.limits_auto_reset_notice:
		limit_msgs.append(I18nScript.t("A freeze or crash was detected with raised limits — all limits have been automatically reset to defaults."))
		ss.limits_auto_reset_notice = false
	if raw_files.size() > max_demos:
		var dated_files: Array[Dictionary] = []
		for fp in raw_files:
			dated_files.append({"fp": fp, "mtime": FileAccess.get_modified_time(fp)})
		dated_files.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var ma: int = int(a["mtime"])
			var mb: int = int(b["mtime"])
			if ma != mb:
				return ma < mb
			return str(a["fp"]) < str(b["fp"])
		)
		var excess: int = dated_files.size() - max_demos
		var to_trash: Array = []
		var trash_set: Dictionary = {}
		for i in range(excess):
			var fp: String = str(dated_files[i]["fp"])
			var disp: String = fp.get_file().get_basename()
			var c_entry = _session_meta_cache.get(fp, null)
			var extra_it := {}
			if c_entry is Dictionary and c_entry.get("meta") is Dictionary:
				var m: Dictionary = c_entry["meta"]
				disp = "%s (%s)" % [str(m.get("map_name", I18nScript.t("Replay"))), str(m.get("datetime", ""))]
				extra_it = _build_demo_trash_extra(m)
			to_trash.append({"path": fp, "name": disp, "extra": extra_it})
			trash_set[fp] = true
		var moved_cnt: int = PreviewTrashHelper.move_many_to_trash("demos", to_trash)
		if moved_cnt > 0:
			var kept: Array[String] = []
			for fp in raw_files:
				if trash_set.has(fp) and not FileAccess.file_exists(fp):
					all_paths_set.erase(fp)
					_session_meta_cache.erase(fp)
				else:
					kept.append(fp)
			raw_files = kept
			_last_dir_sig = ""
			_update_trash_button()
			limit_msgs.append(I18nScript.t("Replay limit (%d): %d old replay(s) automatically moved to trash.") % [max_demos, moved_cnt])
		if raw_files.size() > max_demos:
			limit_msgs.append(I18nScript.t("Folder has %d replays (limit %d) — loaded the first %d. Remove old recordings from the folder.") % [raw_files.size(), max_demos, max_demos])
			raw_files = raw_files.slice(raw_files.size() - max_demos)

	# Быстрая проверка сигнатуры папки с опорой на дисковый и сессионный индекс: если карточки уже построены — выходим мгновенно!
	DemoFormatScript.ensure_meta_index_loaded()
	var sig_parts := PackedStringArray()
	var file_stats: Array[Dictionary] = []
	var uncached_count: int = 0
	for fp in raw_files:
		var mtime: int = FileAccess.get_modified_time(fp)
		var fsz: int = -1
		var c_entry = _session_meta_cache.get(fp, null)
		if c_entry is Dictionary and int(c_entry.get("mtime", -1)) == mtime:
			var c_meta = c_entry.get("meta")
			if c_meta is Dictionary:
				DemoFormatScript.enrich_demo_metadata(c_meta, fp)
			fsz = int(c_entry.get("size", -1))
		if fsz < 0:
			var disk_meta := DemoFormatScript.get_cached_demo_metadata(fp, mtime)
			if not disk_meta.is_empty():
				fsz = int(disk_meta.get("file_size", 0))
				_session_meta_cache[fp] = {"mtime": mtime, "size": fsz, "meta": disk_meta}
		if fsz < 0:
			var f := FileAccess.open(fp, FileAccess.READ)
			fsz = f.get_length() if f else 0
			if f:
				f.close()
		file_stats.append({"fp": fp, "mtime": mtime, "size": fsz})
		sig_parts.append("%s|%d|%d" % [fp, mtime, fsz])
		if fsz <= max_demo_bytes:
			c_entry = _session_meta_cache.get(fp, null)
			if not (c_entry is Dictionary and int(c_entry.get("mtime", -1)) == mtime and int(c_entry.get("size", -1)) == fsz):
				uncached_count += 1
	var dir_sig := ";".join(sig_parts) + "|lim:%d:%d" % [max_demos, max_demo_mb]
	if dir_sig == _last_dir_sig and _demos_grid != null and not _tile_by_path.is_empty() and not _demos_data.is_empty():
		DemoFormatScript.flush_meta_index(demos_dir, all_paths_set)
		if _loading_panel: _loading_panel.visible = false
		if not _thumb_queue.is_empty():
			_start_thumb_worker()
		elif ss:
			ss.end_limits_probe()
		return

	if uncached_count > 0:
		if _loading_panel:
			_loading_panel.visible = true
			if _loading_lbl: _loading_lbl.text = I18nScript.t("Loading new replays…")
			if _loading_bar: _loading_bar.value = 5.0
		if _empty_lbl:
			_empty_lbl.visible = false
		if not is_inside_tree() or get_tree() == null:
			return
		await get_tree().process_frame
		if my_lgen != _load_gen or not is_inside_tree():
			return
		await IO.list_maps_async(get_tree())
		if my_lgen != _load_gen or not is_inside_tree():
			return

	var new_demos_data: Array = []
	var new_by_path: Dictionary = {}
	var new_sig_by_path: Dictionary = {}
	var skipped_heavy := 0
	var total := file_stats.size()
	var loaded_new := 0
	var slice_start_usec := Time.get_ticks_usec()
	for i in range(total):
		if my_lgen != _load_gen:
			return
		var st_info: Dictionary = file_stats[i]
		var fp: String = st_info["fp"]
		var mtime: int = int(st_info["mtime"])
		var fsz: int = int(st_info["size"])
		if fsz > max_demo_bytes:
			skipped_heavy += 1
			continue
		var meta: Dictionary = {}
		var c_entry = _session_meta_cache.get(fp, null)
		if c_entry is Dictionary and int(c_entry.get("mtime", -1)) == mtime and int(c_entry.get("size", -1)) == fsz:
			meta = c_entry["meta"]
		else:
			meta = DemoFormatScript.read_demo_metadata(fp)
			if not meta.is_empty():
				_session_meta_cache[fp] = {"mtime": mtime, "size": fsz, "meta": meta}
				DemoFormatScript.put_cached_demo_metadata(fp, mtime, fsz, meta)
			loaded_new += 1
			if Time.get_ticks_usec() - slice_start_usec >= 4000:
				if _loading_lbl: _loading_lbl.text = I18nScript.t("Loading replays… %d / %d") % [loaded_new, maxi(1, uncached_count)]
				if _loading_bar: _loading_bar.value = 10.0 + 70.0 * float(loaded_new) / float(maxi(1, uncached_count))
				if not is_inside_tree() or get_tree() == null:
					return
				await get_tree().process_frame
				if my_lgen != _load_gen or not is_inside_tree():
					return
				slice_start_usec = Time.get_ticks_usec()
		if not meta.is_empty():
			new_demos_data.append(meta)
			new_by_path[fp] = meta
			new_sig_by_path[fp] = "%d|%d" % [mtime, fsz]

	if skipped_heavy > 0:
		limit_msgs.append(I18nScript.t("Skipped %d replay(s) larger than %d MB — remove oversized files from the folder.") % [skipped_heavy, max_demo_mb])
	_has_limit_warning = not limit_msgs.is_empty()
	if _limit_lbl:
		_limit_lbl.text = "\n".join(limit_msgs)
	_sync_limit_banner_vis()

	if my_lgen != _load_gen or not is_inside_tree():
		return
	DemoFormatScript.flush_meta_index(demos_dir, all_paths_set)

	_demos_data = new_demos_data
	_demo_by_path = new_by_path

	# Инкрементально удаляем из пула только отсутствующие или изменившиеся плитки
	var removed_paths: Array[String] = []
	for existing_fp in _tile_by_path:
		var fp_s := str(existing_fp)
		if not new_by_path.has(fp_s) or str(_tile_sig_by_path.get(fp_s, "")) != str(new_sig_by_path.get(fp_s, "")):
			removed_paths.append(fp_s)
	for fp_s in removed_paths:
		var old_tile := _tile_by_path.get(fp_s) as Node
		if is_instance_valid(old_tile):
			old_tile.queue_free()
		_tile_by_path.erase(fp_s)
		_tile_sig_by_path.erase(fp_s)
		_thumb_queued_paths.erase(fp_s)
		if not new_by_path.has(fp_s):
			_selected_paths.erase(fp_s)

	if not _selected_path.is_empty() and not _demo_by_path.has(_selected_path):
		_selected_path = ""
		_selected_idx = -1
		_update_details_view()

	# Создаём плитки только для новых повторов
	var to_create: Array[String] = []
	for m in _demos_data:
		var fp_s := str(m.get("file_path", ""))
		if not fp_s.is_empty() and not _tile_by_path.has(fp_s):
			to_create.append(fp_s)

	if not to_create.is_empty():
		_map_name_index_built = false
		_rebuild_map_name_index()
		var maps_d := IO.maps_dir()
		PreviewTrashHelper.begin_dir_scan(maps_d)
		var total_new := to_create.size()
		for k in range(total_new):
			if my_lgen != _load_gen or not is_inside_tree():
				PreviewTrashHelper.end_dir_scan(maps_d)
				return
			var fp_s := to_create[k]
			var m_item: Dictionary = _demo_by_path[fp_s]
			var tile := _create_demo_tile(m_item)
			_tile_by_path[fp_s] = tile
			_tile_sig_by_path[fp_s] = str(new_sig_by_path.get(fp_s, ""))
			if _demos_grid:
				_demos_grid.add_child(tile)
			if (k + 1) % 12 == 0 and total_new > 12:
				if _loading_panel: _loading_panel.visible = true
				if _loading_lbl: _loading_lbl.text = I18nScript.t("Building cards… %d / %d") % [k + 1, total_new]
				if _loading_bar: _loading_bar.value = 80.0 + 20.0 * float(k + 1) / float(total_new)
				if get_tree() == null:
					PreviewTrashHelper.end_dir_scan(maps_d)
					return
				await get_tree().process_frame
				if my_lgen != _load_gen or not is_inside_tree():
					PreviewTrashHelper.end_dir_scan(maps_d)
					return
		PreviewTrashHelper.end_dir_scan(maps_d)

	if my_lgen != _load_gen or not is_inside_tree():
		return
	if _loading_panel:
		_loading_panel.visible = false
	_last_dir_sig = dir_sig
	_rebuild_known_players_index()
	_apply_filters_and_render()
	_start_thumb_worker()

func _is_demo_freeze(m: Dictionary) -> bool:
	return bool(m.get("is_freeze_tag", false)) or int(m.get("play_mode", -1)) == 3 or str(m.get("mode_name", "")).to_lower().contains("freeze") or str(m.get("mode_name", "")).to_lower().contains("замороз")


func _is_demo_duel(m: Dictionary) -> bool:
	if _is_demo_freeze(m):
		return false
	var b_sc: int = int(m.get("blue_score", 0))
	var o_sc: int = int(m.get("orange_score", 0))
	return bool(m.get("is_duel", false)) or str(m.get("mode_name", "")).to_lower().contains("duel") or str(m.get("mode_name", "")).to_lower().contains("дуэл") or b_sc > 250 or o_sc > 250


func _get_demo_net_mode(m: Dictionary) -> String:
	var nm: String = str(m.get("net_mode", "")).strip_edges()
	if nm == "solo" or nm == "mp_casual" or nm == "mp_serious":
		return nm
	if not bool(m.get("is_network", false)):
		return "solo"
	return "mp_serious" if bool(m.get("is_serious", false)) else "mp_casual"


func _get_demo_record_context(m: Dictionary) -> String:
	var rc: String = str(m.get("record_context", "")).strip_edges()
	if rc == "workshop_flight" or rc == "editor_test" or rc == "match":
		return rc
	return "match"


func _is_demo_training(m: Dictionary) -> bool:
	var rc: String = _get_demo_record_context(m)
	return rc == "workshop_flight" or rc == "editor_test"

func _rebuild_known_players_index() -> void:
	_known_players.clear()
	var by_key: Dictionary = {}
	for m in _demos_data:
		var seen_in_demo: Dictionary = {}
		var r_arr = m.get("roster", [])
		if not (r_arr is Array):
			continue
		for r_it in r_arr:
			if not (r_it is Dictionary):
				continue
			var pname := str(r_it.get("name", "")).strip_edges()
			var paid := str(r_it.get("author_id", "")).strip_edges().to_upper()
			var code_norm := paid.replace("-", "")
			if pname.is_empty() and code_norm.is_empty():
				continue
			var k := ("aid:" + code_norm) if not code_norm.is_empty() else ("name:" + pname.to_lower())
			if not by_key.has(k):
				by_key[k] = {
					"key": k,
					"name": pname,
					"author_id": paid,
					"code_fmt": AuthorCrypto.format_code(paid) if not paid.is_empty() else "",
					"code_norm": code_norm,
					"name_low": pname.to_lower(),
					"count": 0
				}
			elif not pname.is_empty() and str((by_key[k] as Dictionary).get("name", "")).is_empty():
				(by_key[k] as Dictionary)["name"] = pname
				(by_key[k] as Dictionary)["name_low"] = pname.to_lower()
			if not seen_in_demo.has(k):
				seen_in_demo[k] = true
				(by_key[k] as Dictionary)["count"] = int((by_key[k] as Dictionary)["count"]) + 1
	var ss = _get_settings()
	var my_name := str(ss.player_name).strip_edges() if (ss != null and "player_name" in ss) else ""
	var my_aid := AuthorCrypto.get_my_author_id().strip_edges().to_upper()
	var my_norm := my_aid.replace("-", "")
	if not my_norm.is_empty():
		var mk := "aid:" + my_norm
		if not by_key.has(mk):
			by_key[mk] = {
				"key": mk,
				"name": my_name if not my_name.is_empty() else I18nScript.t("You"),
				"author_id": my_aid,
				"code_fmt": AuthorCrypto.format_code(my_aid),
				"code_norm": my_norm,
				"name_low": (my_name if not my_name.is_empty() else I18nScript.t("You")).to_lower(),
				"count": 0
			}
	for k in by_key:
		_known_players.append(by_key[k])
	_known_players.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: int = int(a.get("count", 0))
		var cb: int = int(b.get("count", 0))
		if ca != cb:
			return ca > cb
		return str(a.get("name", "")).naturalnocasecmp_to(str(b.get("name", ""))) < 0
	)

func _has_player_chip(chip_key: String) -> bool:
	for ch in _player_chips:
		if str((ch as Dictionary).get("key", "")) == chip_key:
			return true
	return false

func _add_player_chip_from_known(p: Dictionary) -> void:
	var k := str(p.get("key", ""))
	if k.is_empty() or _has_player_chip(k):
		return
	var nm := str(p.get("name", "")).strip_edges()
	var code_fmt := str(p.get("code_fmt", "")).strip_edges()
	var code_norm := str(p.get("code_norm", "")).strip_edges()
	var lbl := nm
	if not code_fmt.is_empty() and not nm.is_empty():
		lbl = "%s • %s" % [nm, AuthorCrypto.format_code(code_norm, 4, 8)]
	elif not code_fmt.is_empty():
		lbl = code_fmt
	_player_chips.append({
		"key": k,
		"label": lbl,
		"nick_low": nm.to_lower(),
		"code_norm": code_norm,
		"is_exact_aid": not code_norm.is_empty()
	})
	_rebuild_player_chips_ui()

func _add_player_chip_from_text(raw_text: String) -> void:
	var raw := raw_text.strip_edges()
	if raw.is_empty():
		return
	var low := raw.to_lower()
	var code_norm := raw.to_upper().replace("-", "").replace(" ", "")
	# Если ровно один известный игрок точно совпадает по коду или нику — используем его
	var matched := _find_matching_known_players(raw, 2)
	if matched.size() == 1:
		var only_p: Dictionary = matched[0]
		if str(only_p.get("name_low", "")) == low or (not code_norm.is_empty() and str(only_p.get("code_norm", "")).begins_with(code_norm)):
			_add_player_chip_from_known(only_p)
			return
	var k := "raw:" + low
	if _has_player_chip(k):
		return
	_player_chips.append({
		"key": k,
		"label": raw,
		"nick_low": low,
		"code_norm": code_norm,
		"is_exact_aid": false
	})
	_rebuild_player_chips_ui()

func _remove_player_chip(chip_key: String) -> void:
	for i in range(_player_chips.size() - 1, -1, -1):
		if str((_player_chips[i] as Dictionary).get("key", "")) == chip_key:
			_player_chips.remove_at(i)
	_rebuild_player_chips_ui()
	_apply_filters_and_render()

func _rebuild_player_chips_ui() -> void:
	if _player_chips_box == null:
		return
	for ch in _player_chips_box.get_children():
		ch.queue_free()
	_player_chips_box.visible = not _player_chips.is_empty()
	if _player_chips.is_empty():
		return
	for chip in _player_chips:
		var c_dict := chip as Dictionary
		var c_key := str(c_dict.get("key", ""))
		var b := Button.new()
		b.text = "%s  ✕" % str(c_dict.get("label", ""))
		b.tooltip_text = I18nScript.t("Remove filter for this player")
		b.focus_mode = FOCUS_NONE
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		b.custom_minimum_size = Vector2(0.0, 28.0)
		var sb := ChamferStyleBox.new()
		sb.fill_color = Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.14)
		sb.border_color = UI.ACCENT_PRIMARY
		sb.border_width = 1.0
		sb.cut_size = UI.CUT_SM
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 3.0
		sb.content_margin_bottom = 3.0
		var sb_h := sb.duplicate() as ChamferStyleBox
		sb_h.fill_color = Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.28)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb_h)
		b.add_theme_stylebox_override("pressed", sb_h)
		b.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		b.add_theme_color_override("font_hover_color", UI.ACCENT_PRIMARY)
		b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(func(): _remove_player_chip(c_key))
		_player_chips_box.add_child(b)
	if _player_chips.size() >= 2:
		var b_clr := Button.new()
		b_clr.text = I18nScript.t("RESET ALL")
		b_clr.theme_type_variation = &"ButtonSecondary"
		b_clr.focus_mode = FOCUS_NONE
		b_clr.custom_minimum_size = Vector2(115.0, 28.0)
		b_clr.add_theme_font_size_override("font_size", 12)
		b_clr.pressed.connect(func():
			_player_chips.clear()
			_rebuild_player_chips_ui()
			_apply_filters_and_render()
		)
		_player_chips_box.add_child(b_clr)

func _find_matching_known_players(query_raw: String, max_items: int = 8) -> Array:
	var q_low := query_raw.strip_edges().to_lower()
	var q_code := query_raw.strip_edges().to_upper().replace("-", "").replace(" ", "")
	var out: Array = []
	for p in _known_players:
		var pd := p as Dictionary
		var k := str(pd.get("key", ""))
		if _has_player_chip(k):
			continue
		if not q_low.is_empty():
			var ok := str(pd.get("name_low", "")).contains(q_low)
			if not ok and not q_code.is_empty():
				var cnorm := str(pd.get("code_norm", ""))
				ok = not cnorm.is_empty() and cnorm.contains(q_code)
			if not ok:
				continue
		out.append(pd)
		if out.size() >= max_items:
			break
	return out

func _refresh_player_suggestions() -> void:
	if _player_suggest_panel == null or _player_suggest_vb == null or _player_input == null:
		return
	var matches := _find_matching_known_players(_player_input.text, 8)
	for ch in _player_suggest_vb.get_children():
		ch.queue_free()
	if matches.is_empty():
		_player_suggest_panel.visible = false
		return
	for p in matches:
		var pd := p as Dictionary
		var nm := str(pd.get("name", I18nScript.t("Player")))
		var code_fmt := str(pd.get("code_fmt", ""))
		var cnt := int(pd.get("count", 0))
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = FOCUS_NONE
		b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		b.custom_minimum_size = Vector2(0.0, 32.0)
		var meta_part := (" • " + code_fmt) if not code_fmt.is_empty() else ""
		var cnt_part := (" (%d)" % cnt) if cnt > 0 else ""
		b.text = "%s%s%s" % [nm, meta_part, cnt_part]
		var sb_n := StyleBoxEmpty.new()
		var sb_h := ChamferStyleBox.new()
		sb_h.fill_color = Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.18)
		sb_h.border_color = UI.ACCENT_PRIMARY
		sb_h.border_width = 1.0
		sb_h.cut_size = UI.CUT_XS
		sb_h.content_margin_left = 8.0
		sb_h.content_margin_right = 8.0
		b.add_theme_stylebox_override("normal", sb_n)
		b.add_theme_stylebox_override("hover", sb_h)
		b.add_theme_stylebox_override("pressed", sb_h)
		b.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		b.add_theme_color_override("font_hover_color", UI.ACCENT_PRIMARY)
		b.add_theme_font_size_override("font_size", 14)
		b.button_down.connect(func(): _suppress_suggest_hide = true)
		b.button_up.connect(func(): _suppress_suggest_hide = false)
		b.pressed.connect(func():
			_suppress_suggest_hide = false
			_add_player_chip_from_known(pd)
			if _player_input:
				_player_input.text = ""
			_hide_player_suggestions()
			_apply_filters_and_render()
		)
		_player_suggest_vb.add_child(b)
	if _stack_ctrl and _player_suggest_panel.get_parent() == _stack_ctrl:
		_stack_ctrl.move_child(_player_suggest_panel, _stack_ctrl.get_child_count() - 1)
	_player_suggest_panel.size = Vector2(maxf(_player_input.size.x, 340.0), 0.0)
	_player_suggest_panel.global_position = Vector2(_player_input.global_position.x, _player_input.global_position.y + _player_input.size.y + 4.0)
	_player_suggest_panel.visible = true

func _hide_player_suggestions() -> void:
	if _player_suggest_panel:
		_player_suggest_panel.visible = false

func _demo_matches_player_query(m: Dictionary, nick_low: String, code_norm: String, exact_aid: bool) -> bool:
	if nick_low.is_empty() and code_norm.is_empty():
		return true
	var r_arr = m.get("roster", [])
	if r_arr is Array:
		for r_it in r_arr:
			if not (r_it is Dictionary):
				continue
			var r_name_low := str(r_it.get("name", "")).strip_edges().to_lower()
			var r_aid_norm := str(r_it.get("author_id", "")).strip_edges().to_upper().replace("-", "")
			if exact_aid and not code_norm.is_empty():
				if not r_aid_norm.is_empty():
					if r_aid_norm == code_norm:
						return true
				elif not nick_low.is_empty() and r_name_low == nick_low:
					return true
			else:
				if not nick_low.is_empty() and r_name_low.contains(nick_low):
					return true
				if not code_norm.is_empty() and not r_aid_norm.is_empty() and r_aid_norm.contains(code_norm):
					return true
	if not exact_aid and not nick_low.is_empty():
		var evs = m.get("events", [])
		if evs is Array:
			for ev in evs:
				if ev is Dictionary and str(ev.get("desc", "")).to_lower().contains(nick_low):
					return true
	return false

func _get_demo_search_codes(m: Dictionary) -> Dictionary:
	if m.has("_search_codes_cached"):
		return m["_search_codes_cached"] as Dictionary
	var map_code_raw := str(m.get("map_code", "")).strip_edges()
	var map_aid_raw := str(m.get("map_author_id", "")).strip_edges()
	if map_code_raw.is_empty() or map_aid_raw.is_empty():
		var map_p := _resolve_map_path_for_demo(m)
		if map_p == IO.BUILTIN or IO.is_builtin_map_ref(map_p, m):
			if map_code_raw.is_empty():
				map_code_raw = IO.BUILTIN_MAP_CODE
			if map_aid_raw.is_empty():
				map_aid_raw = IO.BUILTIN_AUTHOR_ID
		elif not map_p.is_empty() and _map_meta_by_path.has(map_p):
			var mm_d: Dictionary = _map_meta_by_path[map_p]
			if map_code_raw.is_empty():
				map_code_raw = str(mm_d.get("content_sha", ""))
			if map_aid_raw.is_empty():
				map_aid_raw = str(mm_d.get("author_id", ""))
	var res := {
		"map": map_code_raw.to_upper().replace("-", ""),
		"author": map_aid_raw.to_upper().replace("-", "")
	}
	m["_search_codes_cached"] = res
	return res

func _extract_demo_ymd(m: Dictionary) -> Dictionary:
	if m.has("_ymd_cached"):
		return m["_ymd_cached"] as Dictionary
	var y := 0
	var mo := 0
	var d := 0
	var dt := str(m.get("datetime", "")).strip_edges()
	if dt.length() >= 10 and dt[4] == "-" and dt[7] == "-":
		y = dt.substr(0, 4).to_int()
		mo = dt.substr(5, 2).to_int()
		d = dt.substr(8, 2).to_int()
	var ts := int(m.get("timestamp", m.get("mtime", 0)))
	if y <= 0 and ts > 0:
		var tz_bias: int = int(Time.get_time_zone_from_system().get("bias", 0)) * 60
		var ld: Dictionary = Time.get_datetime_dict_from_unix_time(ts + tz_bias)
		y = int(ld.get("year", 0))
		mo = int(ld.get("month", 0))
		d = int(ld.get("day", 0))
	elif ts <= 0 and y > 0:
		ts = int(Time.get_unix_time_from_datetime_dict({"year": y, "month": mo, "day": d, "hour": 12, "minute": 0, "second": 0}))
	var res := {"y": y, "m": mo, "d": d, "ts": ts}
	m["_ymd_cached"] = res
	return res

func _make_filter_chip_btn(txt: String, accent_col: Color) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(0.0, UI.MIN_CLICK_H)
	b.add_theme_font_size_override("font_size", 15)
	b.set_meta("accent_col", accent_col)
	_style_filter_chip_btn(b, false, accent_col)
	return b


func _style_filter_chip_btn(b: Button, active: bool, accent_col: Color) -> void:
	if b == null or not is_instance_valid(b):
		return
	var sb_n := ChamferStyleBox.new()
	sb_n.fill_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.16) if active else UI.BG_PANEL
	sb_n.border_color = accent_col if active else UI.BORDER_DEFAULT
	sb_n.border_width = UI.BORDER_W if active else 1.5
	sb_n.cut_size = UI.CUT_BTN
	sb_n.content_margin_left = 14.0
	sb_n.content_margin_right = 14.0
	sb_n.content_margin_top = 6.0
	sb_n.content_margin_bottom = 6.0
	var sb_h := sb_n.duplicate() as ChamferStyleBox
	sb_h.fill_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.24) if active else UI.BG_PANEL_ALT
	sb_h.border_color = accent_col if active else UI.BORDER_HOVER
	b.add_theme_stylebox_override("normal", sb_n)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb_h)
	b.add_theme_stylebox_override("focus", sb_h)
	var fg: Color = accent_col if active else UI.TEXT_SECONDARY
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", accent_col if active else UI.TEXT_PRIMARY)
	b.add_theme_color_override("font_pressed_color", fg)


func _refresh_filter_buttons_visuals() -> void:
	for k in _scope_btns:
		var b := _scope_btns[k] as Button
		_style_filter_chip_btn(b, str(k) == _filter_scope, UI.ACCENT_PRIMARY)
	if _net_subfilter_box:
		_net_subfilter_box.visible = (_filter_scope == "net")
	for k in _net_kind_btns:
		var b := _net_kind_btns[k] as Button
		var col: Color = b.get_meta("accent_col", UI.ACCENT_PRIMARY) if b != null else UI.ACCENT_PRIMARY
		_style_filter_chip_btn(b, str(k) == _filter_net_kind, col)
	for k in _mode_chip_btns:
		var b := _mode_chip_btns[k] as Button
		var col: Color = b.get_meta("accent_col", UI.ACCENT_PRIMARY) if b != null else UI.ACCENT_PRIMARY
		_style_filter_chip_btn(b, str(k) == _filter_mode, col)


func set_filter_scope(scope: String) -> void:
	if scope != "all" and scope != "solo" and scope != "net":
		scope = "all"
	_filter_scope = scope
	if _filter_scope != "net":
		_filter_net_kind = "all"
	_refresh_filter_buttons_visuals()
	_apply_filters_and_render()


func set_filter_net_kind(kind: String) -> void:
	if kind != "all" and kind != "casual" and kind != "serious":
		kind = "all"
	_filter_net_kind = kind
	_refresh_filter_buttons_visuals()
	_apply_filters_and_render()


func set_filter_mode(mode: String) -> void:
	if mode != "all" and mode != "football" and mode != "duel" and mode != "freeze" and mode != "training":
		mode = "all"
	_filter_mode = mode
	_refresh_filter_buttons_visuals()
	_apply_filters_and_render()


func _update_adv_filters_button() -> void:
	if _btn_adv_filters == null or not is_instance_valid(_btn_adv_filters):
		return
	var cnt: int = _player_chips.size()
	if _player_input and not _player_input.text.strip_edges().is_empty():
		cnt += 1
	if _filter_date_mode and _filter_date_mode.selected > 0:
		cnt += 1
	if _filter_dur_mode and _filter_dur_mode.selected > 0:
		cnt += 1
	_btn_adv_filters.text = I18nScript.t("Filters (%d)") % cnt if cnt > 0 else I18nScript.t("Filters")
	var open_or_active: bool = cnt > 0 or (_adv_filters_panel != null and _adv_filters_panel.visible)
	_style_filter_chip_btn(_btn_adv_filters, open_or_active, UI.ACCENT_PRIMARY)


func _reset_adv_filters() -> void:
	_player_chips.clear()
	_rebuild_player_chips_ui()
	if _player_input:
		_player_input.text = ""
	_hide_player_suggestions()
	if _filter_date_mode:
		_filter_date_mode.select(0)
	if _date_custom_box:
		_date_custom_box.visible = false
	if _filter_dur_mode:
		_filter_dur_mode.select(0)
	if _dur_min_spin:
		_dur_min_spin.editable = false
	if _dur_sec_spin:
		_dur_sec_spin.editable = false
	_apply_filters_and_render()


func _apply_filters_and_render() -> void:
	_render_gen += 1
	var q_raw := _search_edit.text.strip_edges() if _search_edit else ""
	var q_low := q_raw.to_lower()
	var q_code := q_raw.to_upper().replace("-", "").replace(" ", "")
	var p_raw := _player_input.text.strip_edges() if _player_input else ""
	var p_low := p_raw.to_lower()
	var p_code := p_raw.to_upper().replace("-", "").replace(" ", "")
	var date_mode: int = _filter_date_mode.selected if _filter_date_mode else 0
	var sel_y: int = int(_date_year_spin.value) if _date_year_spin else 0
	var sel_m: int = int(_date_month_spin.value) if _date_month_spin else 0
	var sel_d: int = int(_date_day_spin.value) if _date_day_spin else 0
	var today_dict: Dictionary = Time.get_date_dict_from_system()
	var today_y: int = int(today_dict.get("year", 0))
	var today_m: int = int(today_dict.get("month", 0))
	var today_d: int = int(today_dict.get("day", 0))
	var now_unix: int = int(Time.get_unix_time_from_system())
	var dur_mode: int = _filter_dur_mode.selected if _filter_dur_mode else 0
	var dur_target: int = (int(_dur_min_spin.value) * 60 + int(_dur_sec_spin.value)) if (_dur_min_spin and _dur_sec_spin) else 0
	var sort_idx: int = _sort_by.selected if _sort_by else 0

	var local_by_path: Dictionary = _demo_by_path.duplicate()
	var visible_paths: Array[String] = []
	for m in _demos_data:
		if not (m is Dictionary):
			continue
		var md := m as Dictionary
		var fp := str(md.get("file_path", ""))
		if fp.is_empty():
			continue
		if not local_by_path.has(fp):
			local_by_path[fp] = md
		var net_mode := _get_demo_net_mode(md)
		if _filter_scope == "solo" and net_mode != "solo":
			continue
		elif _filter_scope == "net":
			if net_mode == "solo":
				continue
			if _filter_net_kind == "casual" and net_mode != "mp_casual":
				continue
			if _filter_net_kind == "serious" and net_mode != "mp_serious":
				continue

		var is_freeze := _is_demo_freeze(md)
		var is_duel := _is_demo_duel(md)
		var is_training := _is_demo_training(md)
		if _filter_mode == "football" and (is_duel or is_freeze or is_training):
			continue
		elif _filter_mode == "duel" and (not is_duel or is_training):
			continue
		elif _filter_mode == "freeze" and (not is_freeze or is_training):
			continue
		elif _filter_mode == "training" and not is_training:
			continue

		if not q_raw.is_empty():
			var ok_map := str(md.get("map_name", "")).to_lower().contains(q_low)
			if not ok_map and not q_code.is_empty():
				var mcodes := _get_demo_search_codes(md)
				ok_map = str(mcodes.get("map", "")).contains(q_code) or str(mcodes.get("author", "")).contains(q_code)
			if not ok_map:
				continue
		if not _player_chips.is_empty():
			var ok_all_chips := true
			for chip in _player_chips:
				var cd := chip as Dictionary
				if not _demo_matches_player_query(md, str(cd.get("nick_low", "")), str(cd.get("code_norm", "")), bool(cd.get("is_exact_aid", false))):
					ok_all_chips = false
					break
			if not ok_all_chips:
				continue
		if not p_raw.is_empty():
			if not _demo_matches_player_query(md, p_low, p_code, false):
				continue
		if date_mode > 0:
			var ymd := _extract_demo_ymd(md)
			var dy := int(ymd.get("y", 0))
			var dm := int(ymd.get("m", 0))
			var dd := int(ymd.get("d", 0))
			var dts := int(ymd.get("ts", 0))
			if date_mode == 1:
				if dy != today_y or dm != today_m or dd != today_d:
					continue
			elif date_mode == 2:
				if dts <= 0 or (now_unix - dts) > 7 * 86400:
					continue
			elif date_mode == 3:
				if dts <= 0 or (now_unix - dts) > 30 * 86400:
					continue
			elif date_mode == 4:
				if dy != sel_y or dm != sel_m or dd != sel_d:
					continue
		var dur_s := int(md.get("duration_sec", 0))
		if dur_mode == 1 and dur_s <= dur_target:
			continue
		elif dur_mode == 2 and dur_s >= dur_target:
			continue
		visible_paths.append(fp)

	visible_paths.sort_custom(func(pa: String, pb: String) -> bool:
		var a: Dictionary = local_by_path.get(pa, {})
		var b: Dictionary = local_by_path.get(pb, {})
		match sort_idx:
			0: return int(a.get("timestamp", 0)) > int(b.get("timestamp", 0))
			1: return int(a.get("timestamp", 0)) < int(b.get("timestamp", 0))
			2: return int(a.get("file_size", 0)) < int(b.get("file_size", 0))
			3: return int(a.get("file_size", 0)) > int(b.get("file_size", 0))
			4: return int(a.get("duration_sec", 0)) > int(b.get("duration_sec", 0))
		return false
	)
	_last_visible_paths = visible_paths.duplicate()
	_update_adv_filters_button()

	var visible_set: Dictionary = {}
	for fp in visible_paths:
		visible_set[fp] = true

	for fp in _tile_by_path:
		var tile := _tile_by_path[fp] as Control
		if is_instance_valid(tile) and not visible_set.has(fp):
			tile.visible = false

	if _demos_grid:
		var order_idx := 0
		for fp in visible_paths:
			var tile := _tile_by_path.get(fp) as Control
			if is_instance_valid(tile):
				tile.visible = true
				if tile.get_index() != order_idx:
					_demos_grid.move_child(tile, order_idx)
				order_idx += 1

	if _empty_lbl:
		_empty_lbl.visible = visible_paths.is_empty()

	if not _thumb_queue.is_empty() and not _thumb_worker_running and _view_catalog != null and _view_catalog.visible:
		_start_thumb_worker()

func _rebuild_map_name_index() -> void:
	_map_name_to_path.clear()
	_map_code_to_path.clear()
	_map_meta_by_path.clear()
	for cm in IO.list_maps():
		var nm := str(cm.get("name", ""))
		var mp := str(cm.get("path", ""))
		var csha := str(cm.get("content_sha", "")).strip_edges().to_upper().replace("-", "")
		if not mp.is_empty():
			_map_meta_by_path[mp] = cm
		if not nm.is_empty() and not mp.is_empty() and not _map_name_to_path.has(nm):
			_map_name_to_path[nm] = mp
		if not csha.is_empty() and not mp.is_empty():
			if not _map_code_to_path.has(csha):
				_map_code_to_path[csha] = mp
			var short_code := csha.substr(0, mini(8, csha.length()))
			if not short_code.is_empty() and not _map_code_to_path.has(short_code):
				_map_code_to_path[short_code] = mp
	_map_name_index_built = true

func _disk_key_for_demo(m: Dictionary, map_p: String = "") -> String:
	if map_p == IO.BUILTIN or IO.is_builtin_map_ref(map_p, m):
		return PreviewTrashHelper.cache_key_for_map({"builtin": true})
	var mcode := str(m.get("map_code", "")).strip_edges()
	if not mcode.is_empty():
		var sk := PreviewTrashHelper.normalize_sha_key(mcode)
		if not sk.is_empty():
			return sk
	if not map_p.is_empty() and _map_meta_by_path.has(map_p):
		return PreviewTrashHelper.cache_key_for_map(_map_meta_by_path[map_p], map_p)
	if not map_p.is_empty():
		var cached_dk := str(_session_map_dkey_cache.get(map_p, ""))
		if not cached_dk.is_empty():
			return cached_dk
		var dk := PreviewTrashHelper.cache_key_for_map({}, map_p)
		_session_map_dkey_cache[map_p] = dk
		return dk
	return PreviewTrashHelper.cache_key_for_map(m, map_p)

func _resolve_map_path_for_demo(m: Dictionary) -> String:
	var mp := str(m.get("map_path", ""))
	if IO.is_builtin_map_ref(mp, m):
		return IO.BUILTIN
	if not mp.is_empty() and FileAccess.file_exists(mp):
		return mp
	var mname := str(m.get("map_name", "")).strip_edges()
	if (mname == "Standard Arena" or mname == "Стандартная арена") and not bool(m.get("is_custom_map", false)):
		return IO.BUILTIN
	if not _map_name_index_built:
		_rebuild_map_name_index()
	var mcode := str(m.get("map_code", "")).strip_edges().to_upper().replace("-", "")
	if mcode == "OBIFPV":
		return IO.BUILTIN
	if not mcode.is_empty():
		if _map_code_to_path.has(mcode):
			return str(_map_code_to_path[mcode])
		var short_mc := mcode.substr(0, mini(8, mcode.length()))
		if _map_code_to_path.has(short_mc):
			return str(_map_code_to_path[short_mc])
	return str(_map_name_to_path.get(mname, ""))

func _make_tile_pill_btn(label_txt: String, tip_txt: String, copy_val: String, text_col: Color) -> Button:
	var b := Button.new()
	b.text = label_txt
	b.tooltip_text = tip_txt
	b.focus_mode = FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND if not copy_val.is_empty() else CURSOR_ARROW
	b.custom_minimum_size = Vector2(0.0, 24.0)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", text_col)
	b.add_theme_color_override("font_hover_color", UI.ACCENT_PRIMARY if not copy_val.is_empty() else text_col)
	b.add_theme_color_override("font_pressed_color", UI.ACCENT_PRIMARY if not copy_val.is_empty() else text_col)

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
	if not copy_val.is_empty():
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
	else:
		b.mouse_filter = MOUSE_FILTER_IGNORE
	return b

func _make_tile_overlay_btn(btn_txt: String, font_sz: int = 14) -> Button:
	var b := Button.new()
	b.text = btn_txt
	b.focus_mode = FOCUS_NONE
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", font_sz)
	b.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	b.add_theme_color_override("font_hover_color", UI.ACCENT_PRIMARY)
	b.add_theme_color_override("font_pressed_color", UI.ACCENT_PRIMARY)

	var sb_n := ChamferStyleBox.new()
	sb_n.fill_color = Color(0.05, 0.05, 0.06, 0.84)
	sb_n.border_color = UI.BORDER_DEFAULT
	sb_n.border_width = 1.0
	sb_n.cut_size = UI.CUT_XS
	sb_n.content_margin_left = 4.0
	sb_n.content_margin_right = 4.0
	sb_n.content_margin_top = 2.0
	sb_n.content_margin_bottom = 2.0

	var sb_h := sb_n.duplicate() as ChamferStyleBox
	sb_h.fill_color = Color(0.11, 0.11, 0.13, 0.95)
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
	var dkey := str(tile.get_meta("dkey", ""))
	var map_p := str(tile.get_meta("map_path", ""))
	var demo_m: Dictionary = tile.get_meta("demo_meta", {})
	var can_render := (not map_p.is_empty()) or bool(demo_m.get("has_embedded_map", false))
	var can_cycle := shots.size() > 1 or (not bool(tile.get_meta("has_custom_cover", false)) and can_render and not dkey.is_empty() and not PreviewTrashHelper.is_render_skipped(dkey))
	tile.set_meta("can_cycle_shots", can_cycle)

func _set_tile_nav_visible(tile: Control, show: bool) -> void:
	if not is_instance_valid(tile):
		return
	var nav := tile.get_meta("nav_overlay", null) as Control
	if not is_instance_valid(nav):
		return
	var in_table := bool(tile.get_meta("showing_table", false))
	var want_show := show and not _select_mode and not in_table and bool(tile.get_meta("can_cycle_shots", true))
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
		var fp := str(tile.get_meta("sel_path", ""))
		if sb_norm:
			sb_norm.border_color = UI.ACCENT_PRIMARY if _selected_paths.has(fp) else UI.BORDER_DEFAULT
			tile.add_theme_stylebox_override("panel", sb_norm)
	_set_tile_nav_visible(tile, hovered)

func _make_tbl_cell(txt: String, min_w: float, col: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER, expand: bool = false) -> Label:
	var l := Label.new()
	l.mouse_filter = MOUSE_FILTER_IGNORE
	l.text = txt
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if expand:
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	else:
		l.custom_minimum_size = Vector2(min_w, 0.0)
	return l

func _ensure_tile_inline_table(tile: Control, m: Dictionary) -> void:
	if not is_instance_valid(tile) or bool(tile.get_meta("inline_table_built", false)):
		return
	tile.set_meta("inline_table_built", true)
	var host := tile.get_meta("inline_table_panel", null) as PanelContainer
	if not is_instance_valid(host):
		return
	var is_freeze := _is_demo_freeze(m)
	var is_duel := _is_demo_duel(m)
	var b_sc: int = int(m.get("blue_score", 0))
	var o_sc: int = int(m.get("orange_score", 0))
	var dur_s: int = int(m.get("duration_sec", 0))
	var dur_fmt := "%02d:%02d" % [dur_s / 60, dur_s % 60]

	var root_vb := VBoxContainer.new()
	root_vb.mouse_filter = MOUSE_FILTER_IGNORE
	root_vb.size_flags_horizontal = SIZE_EXPAND_FILL
	root_vb.size_flags_vertical = SIZE_EXPAND_FILL
	root_vb.add_theme_constant_override("separation", 4)
	host.add_child(root_vb)

	var top_bar := HBoxContainer.new()
	top_bar.mouse_filter = MOUSE_FILTER_IGNORE
	top_bar.custom_minimum_size = Vector2(0.0, 24.0)
	top_bar.add_theme_constant_override("separation", 6)
	root_vb.add_child(top_bar)

	var title_lbl := Label.new()
	title_lbl.mouse_filter = MOUSE_FILTER_IGNORE
	if is_freeze:
		title_lbl.text = I18nScript.t("FREEZE TAG  %d : %d  ·  %s") % [b_sc, o_sc, dur_fmt]
		title_lbl.add_theme_color_override("font_color", FREEZE_COLOR)
	elif is_duel:
		title_lbl.text = I18nScript.t("DUEL  ·  %s") % dur_fmt
		title_lbl.add_theme_color_override("font_color", DUEL_COLOR)
	else:
		title_lbl.text = I18nScript.t("FOOTBALL  %d : %d  ·  %s") % [b_sc, o_sc, dur_fmt]
		title_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.size_flags_horizontal = SIZE_EXPAND_FILL
	title_lbl.clip_text = true
	top_bar.add_child(title_lbl)

	var spacer_r := Control.new()
	spacer_r.mouse_filter = MOUSE_FILTER_IGNORE
	spacer_r.custom_minimum_size = Vector2(34.0, 0.0)
	top_bar.add_child(spacer_r)

	var head_hb := HBoxContainer.new()
	head_hb.mouse_filter = MOUSE_FILTER_IGNORE
	head_hb.add_theme_constant_override("separation", 4)
	root_vb.add_child(head_hb)
	head_hb.add_child(_make_tbl_cell(I18nScript.t("PLAYER"), 0.0, UI.TEXT_SECONDARY, HORIZONTAL_ALIGNMENT_LEFT, true))
	if is_freeze:
		for h_txt in [I18nScript.t("FRZ"), I18nScript.t("THW"), I18nScript.t("D"), I18nScript.t("PTS")]:
			head_hb.add_child(_make_tbl_cell(h_txt, 34.0, UI.TEXT_SECONDARY))
	elif is_duel:
		for h_txt in [I18nScript.t("PTS"), I18nScript.t("CAP"), I18nScript.t("D"), I18nScript.t("SWP")]:
			head_hb.add_child(_make_tbl_cell(h_txt, 34.0, UI.TEXT_SECONDARY))
	else:
		for h_txt in [I18nScript.t("G"), I18nScript.t("A"), I18nScript.t("S"), I18nScript.t("K"), I18nScript.t("D")]:
			head_hb.add_child(_make_tbl_cell(h_txt, 26.0, UI.TEXT_SECONDARY))

	var sep := ColorRect.new()
	sep.mouse_filter = MOUSE_FILTER_IGNORE
	sep.color = UI.BORDER_DEFAULT
	sep.custom_minimum_size = Vector2(0.0, 1.0)
	root_vb.add_child(sep)

	var scroll := ScrollContainer.new()
	scroll.mouse_filter = MOUSE_FILTER_PASS
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(scroll)

	var rows_vb := VBoxContainer.new()
	rows_vb.mouse_filter = MOUSE_FILTER_IGNORE
	rows_vb.size_flags_horizontal = SIZE_EXPAND_FILL
	rows_vb.add_theme_constant_override("separation", 2)
	scroll.add_child(rows_vb)

	var rows := _compute_demo_player_rows(m, is_duel, is_freeze)
	if rows.is_empty():
		var emp := _make_tbl_cell(I18nScript.t("No roster data"), 0.0, UI.TEXT_SECONDARY, HORIZONTAL_ALIGNMENT_CENTER, true)
		rows_vb.add_child(emp)
		return

	for st in rows:
		var r_hb := HBoxContainer.new()
		r_hb.mouse_filter = MOUSE_FILTER_IGNORE
		r_hb.custom_minimum_size = Vector2(0.0, 20.0)
		r_hb.add_theme_constant_override("separation", 4)
		rows_vb.add_child(r_hb)

		var team_dot := ColorRect.new()
		team_dot.mouse_filter = MOUSE_FILTER_IGNORE
		team_dot.custom_minimum_size = Vector2(3.0, 14.0)
		team_dot.size_flags_vertical = SIZE_SHRINK_CENTER
		team_dot.color = BLUE_TEAM_COLOR if str(st.get("team", "blue")) == "blue" else DUEL_COLOR
		r_hb.add_child(team_dot)

		r_hb.add_child(_make_tbl_cell(str(st["name"]), 0.0, UI.TEXT_PRIMARY, HORIZONTAL_ALIGNMENT_LEFT, true))
		if is_freeze:
			r_hb.add_child(_make_tbl_cell(str(st["freezes"]), 34.0, FREEZE_COLOR))
			r_hb.add_child(_make_tbl_cell(str(st["unfreezes"]), 34.0, Color(0.55, 1.0, 0.65)))
			r_hb.add_child(_make_tbl_cell(str(st["deaths"]), 34.0, UI.TEXT_SECONDARY))
			r_hb.add_child(_make_tbl_cell(str(st["score"]), 34.0, UI.ACCENT_PRIMARY))
		elif is_duel:
			r_hb.add_child(_make_tbl_cell(str(st["score"]), 34.0, UI.ACCENT_PRIMARY))
			r_hb.add_child(_make_tbl_cell(str(st["kills"]), 34.0, UI.TEXT_PRIMARY))
			r_hb.add_child(_make_tbl_cell(str(st["deaths"]), 34.0, UI.TEXT_SECONDARY))
			r_hb.add_child(_make_tbl_cell(str(st["swaps"]), 34.0, UI.TEXT_SECONDARY))
		else:
			r_hb.add_child(_make_tbl_cell(str(st["goals"]), 26.0, UI.ACCENT_PRIMARY))
			r_hb.add_child(_make_tbl_cell(str(st["passes"]), 26.0, UI.TEXT_PRIMARY))
			r_hb.add_child(_make_tbl_cell(str(st["steals"]), 26.0, UI.TEXT_PRIMARY))
			r_hb.add_child(_make_tbl_cell(str(st["kills"]), 26.0, UI.TEXT_PRIMARY))
			r_hb.add_child(_make_tbl_cell(str(st["deaths"]), 26.0, UI.TEXT_SECONDARY))

func _toggle_tile_table(tile: Control, m: Dictionary) -> void:
	if not is_instance_valid(tile):
		return
	var next_table := not bool(tile.get_meta("showing_table", false))
	tile.set_meta("showing_table", next_table)
	var thumb := tile.get_meta("thumb_rect", null) as Control
	var badge_tl := tile.get_meta("badge_tl", null) as Control
	var tbl_panel := tile.get_meta("inline_table_panel", null) as Control
	var btn_tgl := tile.get_meta("btn_table_toggle", null) as Button
	if next_table:
		_ensure_tile_inline_table(tile, m)
		if is_instance_valid(thumb): thumb.visible = false
		if is_instance_valid(badge_tl): badge_tl.visible = false
		_set_tile_nav_visible(tile, false)
		if is_instance_valid(tbl_panel): tbl_panel.visible = true
		if is_instance_valid(btn_tgl):
			btn_tgl.icon = null
			btn_tgl.text = "→"
			btn_tgl.tooltip_text = I18nScript.t("Back to preview")
	else:
		if is_instance_valid(tbl_panel): tbl_panel.visible = false
		if is_instance_valid(thumb): thumb.visible = true
		if is_instance_valid(badge_tl): badge_tl.visible = true
		if is_instance_valid(btn_tgl):
			btn_tgl.text = ""
			UIIcons.set_button_icon(btn_tgl, "chart", 15)
			btn_tgl.tooltip_text = I18nScript.t("Results table")
		_sync_tile_hover(tile)

func _create_demo_tile(m: Dictionary) -> Control:
	var dt_str: String = str(m.get("datetime", ""))
	var map_str: String = str(m.get("map_name", I18nScript.t("Map")))
	var is_freeze := _is_demo_freeze(m)
	var is_duel := _is_demo_duel(m)
	var b_sc: int = int(m.get("blue_score", 0))
	var o_sc: int = int(m.get("orange_score", 0))
	var dur_s: int = int(m.get("duration_sec", 0))
	var dur_fmt := "%02d:%02d" % [dur_s / 60, dur_s % 60]
	var fpath := str(m.get("file_path", ""))
	var map_p := _resolve_map_path_for_demo(m)
	var dkey := _disk_key_for_demo(m, map_p)

	var map_code_raw := str(m.get("map_code", "")).strip_edges()
	if map_code_raw.is_empty():
		if map_p == IO.BUILTIN or IO.is_builtin_map_ref(map_p, m):
			map_code_raw = IO.BUILTIN_MAP_CODE
		elif not map_p.is_empty() and _map_meta_by_path.has(map_p):
			var mm_d: Dictionary = _map_meta_by_path[map_p]
			map_code_raw = str(mm_d.get("content_sha", ""))
	var map_code_fmt := "—"
	if map_code_raw.to_upper() == IO.BUILTIN_MAP_CODE:
		map_code_fmt = IO.BUILTIN_MAP_CODE
	elif not map_code_raw.is_empty():
		map_code_fmt = AuthorCrypto.format_code(map_code_raw, 4, 8)
	var date_short := dt_str.substr(0, 16) if not dt_str.is_empty() else "—"

	var duel_s0 := b_sc
	var duel_s1 := o_sc
	if is_duel:
		var r_arr = m.get("roster", [])
		if r_arr is Array and r_arr.size() >= 2 and r_arr[0] is Dictionary and r_arr[1] is Dictionary:
			var p0: Dictionary = r_arr[0]
			var p1: Dictionary = r_arr[1]
			duel_s0 = int(p0.get("final_score", o_sc if str(p0.get("team", "")) == "orange" else b_sc))
			duel_s1 = int(p1.get("final_score", o_sc if str(p1.get("team", "")) == "orange" else b_sc))

	var tile := PanelContainer.new()
	tile.size_flags_horizontal = SIZE_EXPAND_FILL
	tile.custom_minimum_size = Vector2(280.0, 0.0)
	tile.clip_contents = true
	tile.mouse_filter = MOUSE_FILTER_PASS
	tile.mouse_default_cursor_shape = CURSOR_POINTING_HAND

	var sb_norm := ChamferStyleBox.new()
	sb_norm.fill_color = UI.BG_PANEL
	sb_norm.border_color = UI.ACCENT_PRIMARY if _selected_paths.has(fpath) else UI.BORDER_DEFAULT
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
	tile.set_meta("sel_path", fpath)

	var card_vb := VBoxContainer.new()
	card_vb.mouse_filter = MOUSE_FILTER_IGNORE
	card_vb.add_theme_constant_override("separation", UI.SPACE_8)
	tile.add_child(card_vb)

	# Верхняя часть плитки: точное 16:9 под ширину плитки (рендер / таблица результатов)
	var thumb_box := PanelContainer.new()
	thumb_box.mouse_filter = MOUSE_FILTER_IGNORE
	thumb_box.custom_minimum_size = Vector2(0.0, 200.0)
	thumb_box.size_flags_horizontal = SIZE_EXPAND_FILL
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
	thumb.mouse_filter = MOUSE_FILTER_IGNORE
	thumb.size_flags_horizontal = SIZE_EXPAND_FILL
	thumb.size_flags_vertical = SIZE_EXPAND_FILL
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb_box.add_child(thumb)

	var base_p := ""
	if not map_p.is_empty():
		base_p = IO.maps_dir().path_join("builtin_arena") if map_p == IO.BUILTIN else map_p.get_basename()
	var cust_p := PreviewTrashHelper.find_first_custom_preview(base_p) if not base_p.is_empty() else ""
	var has_custom := not cust_p.is_empty()

	if has_custom:
		var c_tex := PreviewTrashHelper.load_image_texture(cust_p, 480, 270)
		if c_tex != null:
			thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			thumb.texture = c_tex
			tile.set_meta("thumb_shots", [c_tex])
	elif not dkey.is_empty():
		var cached := PreviewTrashHelper.load_cached_thumb(dkey, 0)
		if cached != null:
			thumb.texture = cached
			tile.set_meta("thumb_shots", [cached])
		var can_render := (not map_p.is_empty()) or bool(m.get("has_embedded_map", false))
		if PreviewTrashHelper.is_render_skipped(dkey):
			if cached == null and not map_p.is_empty():
				_attach_manual_render_overlay(thumb_box, thumb, map_p, dkey)
		elif can_render and not PreviewTrashHelper.has_all_cached_shots(dkey) and not _thumb_queued_paths.has(fpath):
			_thumb_queued_paths[fpath] = true
			_thumb_queue.append({
				"map_path": map_p,
				"demo_meta": m,
				"tex_rect": thumb,
				"thumb_box": thumb_box,
				"tile": tile,
				"file_path": fpath,
				"dkey": dkey
			})

	# Слой оверлеев поверх рендера (стрелки, бейдж счёта, кнопка таблицы, встроенная таблица)
	var overlay := Control.new()
	overlay.mouse_filter = MOUSE_FILTER_IGNORE
	overlay.size_flags_horizontal = SIZE_EXPAND_FILL
	overlay.size_flags_vertical = SIZE_EXPAND_FILL
	thumb_box.add_child(overlay)

	var inline_table_panel := PanelContainer.new()
	inline_table_panel.set_anchors_preset(PRESET_FULL_RECT)
	inline_table_panel.mouse_filter = MOUSE_FILTER_IGNORE
	inline_table_panel.visible = false
	var tbl_sb := ChamferStyleBox.new()
	tbl_sb.fill_color = Color(0.06, 0.06, 0.08, 0.97)
	tbl_sb.border_color = UI.BORDER_DEFAULT
	tbl_sb.border_width = 1.0
	tbl_sb.cut_size = UI.CUT_XS
	tbl_sb.content_margin_left = 8.0
	tbl_sb.content_margin_right = 8.0
	tbl_sb.content_margin_top = 6.0
	tbl_sb.content_margin_bottom = 6.0
	inline_table_panel.add_theme_stylebox_override("panel", tbl_sb)
	overlay.add_child(inline_table_panel)

	var nav_overlay := Control.new()
	nav_overlay.set_anchors_preset(PRESET_FULL_RECT)
	nav_overlay.mouse_filter = MOUSE_FILTER_IGNORE
	nav_overlay.modulate.a = 0.0
	nav_overlay.visible = false
	overlay.add_child(nav_overlay)

	var btn_prev := _make_tile_overlay_btn("◀", 14)
	btn_prev.set_anchors_preset(PRESET_CENTER_LEFT)
	btn_prev.offset_left = 6.0
	btn_prev.offset_top = -18.0
	btn_prev.offset_right = 36.0
	btn_prev.offset_bottom = 18.0
	btn_prev.tooltip_text = I18nScript.t("Previous angle")
	btn_prev.pressed.connect(func(): _step_tile_shot(tile, -1))
	nav_overlay.add_child(btn_prev)

	var btn_next := _make_tile_overlay_btn("▶", 14)
	btn_next.set_anchors_preset(PRESET_CENTER_RIGHT)
	btn_next.offset_left = -36.0
	btn_next.offset_top = -18.0
	btn_next.offset_right = -6.0
	btn_next.offset_bottom = 18.0
	btn_next.tooltip_text = I18nScript.t("Next angle")
	btn_next.pressed.connect(func(): _step_tile_shot(tile, 1))
	nav_overlay.add_child(btn_next)

	var shot_badge := PanelContainer.new()
	shot_badge.mouse_filter = MOUSE_FILTER_IGNORE
	shot_badge.set_anchors_preset(PRESET_CENTER_BOTTOM)
	shot_badge.offset_left = -26.0
	shot_badge.offset_top = -28.0
	shot_badge.offset_right = 26.0
	shot_badge.offset_bottom = -6.0
	var sb_shot := ChamferStyleBox.new()
	sb_shot.fill_color = Color(0.05, 0.05, 0.06, 0.84)
	sb_shot.border_color = UI.BORDER_DEFAULT
	sb_shot.border_width = 1.0
	sb_shot.cut_size = UI.CUT_XS
	sb_shot.content_margin_left = 6.0
	sb_shot.content_margin_right = 6.0
	sb_shot.content_margin_top = 1.0
	sb_shot.content_margin_bottom = 1.0
	shot_badge.add_theme_stylebox_override("panel", sb_shot)
	nav_overlay.add_child(shot_badge)

	var shot_badge_lbl := Label.new()
	shot_badge_lbl.mouse_filter = MOUSE_FILTER_IGNORE
	shot_badge_lbl.text = "1/1"
	shot_badge_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shot_badge_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	shot_badge_lbl.add_theme_font_size_override("font_size", 12)
	shot_badge_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	shot_badge.add_child(shot_badge_lbl)

	# Компактный бейдж счёта и длительности в левом верхнем углу
	var badge_tl := PanelContainer.new()
	badge_tl.mouse_filter = MOUSE_FILTER_IGNORE
	badge_tl.set_anchors_preset(PRESET_TOP_LEFT)
	badge_tl.offset_left = 6.0
	badge_tl.offset_top = 6.0
	var sb_tl := ChamferStyleBox.new()
	sb_tl.fill_color = Color(0.05, 0.05, 0.06, 0.84)
	sb_tl.border_color = FREEZE_COLOR if is_freeze else (DUEL_COLOR if is_duel else UI.BORDER_DEFAULT)
	sb_tl.border_width = 1.0
	sb_tl.cut_size = UI.CUT_XS
	sb_tl.content_margin_left = 8.0
	sb_tl.content_margin_right = 8.0
	sb_tl.content_margin_top = 3.0
	sb_tl.content_margin_bottom = 3.0
	badge_tl.add_theme_stylebox_override("panel", sb_tl)
	overlay.add_child(badge_tl)

	var tl_hb := HBoxContainer.new()
	tl_hb.mouse_filter = MOUSE_FILTER_IGNORE
	tl_hb.add_theme_constant_override("separation", 4)
	badge_tl.add_child(tl_hb)

	var sc_left := Label.new()
	sc_left.mouse_filter = MOUSE_FILTER_IGNORE
	sc_left.text = str(duel_s0 if is_duel else b_sc)
	sc_left.add_theme_font_size_override("font_size", 13)
	sc_left.add_theme_color_override("font_color", DUEL_COLOR if is_duel else BLUE_TEAM_COLOR)
	tl_hb.add_child(sc_left)

	var sc_sep := Label.new()
	sc_sep.mouse_filter = MOUSE_FILTER_IGNORE
	sc_sep.text = ":"
	sc_sep.add_theme_font_size_override("font_size", 13)
	sc_sep.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	tl_hb.add_child(sc_sep)

	var sc_right := Label.new()
	sc_right.mouse_filter = MOUSE_FILTER_IGNORE
	sc_right.text = str(duel_s1 if is_duel else o_sc)
	sc_right.add_theme_font_size_override("font_size", 13)
	sc_right.add_theme_color_override("font_color", UI.TEXT_PRIMARY if is_duel else DUEL_COLOR)
	tl_hb.add_child(sc_right)

	var dur_lbl := Label.new()
	dur_lbl.mouse_filter = MOUSE_FILTER_IGNORE
	dur_lbl.text = "· " + dur_fmt
	dur_lbl.add_theme_font_size_override("font_size", 12)
	dur_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	tl_hb.add_child(dur_lbl)

	# Бейдж типа игры (СОЛО / СЕТЬ / СЕРЬЁЗНАЯ / ТРЕНИРОВКА) в левом нижнем углу
	var net_mode := _get_demo_net_mode(m)
	var is_training := _is_demo_training(m)
	var kind_text := I18nScript.t("SERIOUS") if net_mode == "mp_serious" else (I18nScript.t("ONLINE") if net_mode == "mp_casual" else I18nScript.t("SOLO"))
	var kind_col: Color = UI.STATE_WARNING if net_mode == "mp_serious" else (UI.ACCENT_PRIMARY if net_mode == "mp_casual" else UI.TEXT_SECONDARY)
	if is_training:
		kind_text = I18nScript.t("TRAINING") if net_mode == "solo" else (kind_text + " · " + I18nScript.t("TRN."))
		kind_col = UI.STATE_WARNING
	var badge_bl := PanelContainer.new()
	badge_bl.mouse_filter = MOUSE_FILTER_IGNORE
	badge_bl.set_anchors_preset(PRESET_BOTTOM_LEFT)
	badge_bl.offset_left = 6.0
	badge_bl.offset_bottom = -6.0
	badge_bl.offset_top = -26.0
	var sb_bl := ChamferStyleBox.new()
	sb_bl.fill_color = Color(0.05, 0.05, 0.06, 0.86)
	sb_bl.border_color = kind_col if net_mode != "solo" or is_training else UI.BORDER_DEFAULT
	sb_bl.border_width = 1.0
	sb_bl.cut_size = UI.CUT_XS
	sb_bl.content_margin_left = 7.0
	sb_bl.content_margin_right = 7.0
	sb_bl.content_margin_top = 2.0
	sb_bl.content_margin_bottom = 2.0
	badge_bl.add_theme_stylebox_override("panel", sb_bl)
	overlay.add_child(badge_bl)

	var kind_lbl := Label.new()
	kind_lbl.mouse_filter = MOUSE_FILTER_IGNORE
	kind_lbl.text = kind_text
	kind_lbl.add_theme_font_size_override("font_size", 11)
	kind_lbl.add_theme_color_override("font_color", kind_col)
	badge_bl.add_child(kind_lbl)

	# Кнопка переключения в таблицу (правый верхний угол)
	var btn_table_toggle := _make_tile_overlay_btn("", 15)
	btn_table_toggle.set_anchors_preset(PRESET_TOP_RIGHT)
	btn_table_toggle.offset_left = -36.0
	btn_table_toggle.offset_top = 6.0
	btn_table_toggle.offset_right = -6.0
	btn_table_toggle.offset_bottom = 32.0
	UIIcons.set_button_icon(btn_table_toggle, "chart", 15)
	btn_table_toggle.tooltip_text = I18nScript.t("Results table")
	btn_table_toggle.pressed.connect(func(): _toggle_tile_table(tile, m))
	overlay.add_child(btn_table_toggle)

	# Нижняя панель плитки (единая сетка с Мастерской)
	var bot_hb := HBoxContainer.new()
	bot_hb.mouse_filter = MOUSE_FILTER_IGNORE
	bot_hb.size_flags_horizontal = SIZE_EXPAND_FILL
	bot_hb.add_theme_constant_override("separation", UI.SPACE_8)
	card_vb.add_child(bot_hb)

	var chk: CheckBox = CheckBox.new()
	chk.button_pressed = _selected_paths.has(fpath)
	chk.focus_mode = FOCUS_NONE
	chk.size_flags_vertical = SIZE_SHRINK_CENTER
	chk.visible = _select_mode
	chk.toggled.connect(func(on: bool):
		if on:
			_selected_paths[fpath] = m
		else:
			_selected_paths.erase(fpath)
		sb_norm.border_color = UI.ACCENT_PRIMARY if on else UI.BORDER_DEFAULT
		tile.add_theme_stylebox_override("panel", sb_norm)
		_update_bulk_ui()
	)
	bot_hb.add_child(chk)
	tile.set_meta("sel_chk", chk)

	var mode_badge := PanelContainer.new()
	mode_badge.mouse_filter = MOUSE_FILTER_IGNORE
	mode_badge.custom_minimum_size = Vector2(52.0, 52.0)
	mode_badge.size_flags_vertical = SIZE_SHRINK_CENTER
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
	mode_icon.mouse_filter = MOUSE_FILTER_IGNORE
	mode_icon.texture = UIIcons.get_map_mode_badge_texture("freeze" if is_freeze else ("duel" if is_duel else "football"))
	mode_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mode_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mode_icon.size_flags_horizontal = SIZE_EXPAND_FILL
	mode_icon.size_flags_vertical = SIZE_EXPAND_FILL
	mode_badge.add_child(mode_icon)

	var name_panel := PanelContainer.new()
	name_panel.mouse_filter = MOUSE_FILTER_IGNORE
	name_panel.size_flags_horizontal = SIZE_EXPAND_FILL
	name_panel.size_flags_vertical = SIZE_EXPAND_FILL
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

	var map_lbl := Label.new()
	map_lbl.mouse_filter = MOUSE_FILTER_IGNORE
	map_lbl.text = map_str
	map_lbl.theme_type_variation = &"LabelHudCaption"
	map_lbl.add_theme_font_size_override("font_size", 18)
	map_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	map_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	map_lbl.max_lines_visible = 2
	map_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	map_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	map_lbl.size_flags_vertical = SIZE_EXPAND_FILL
	name_panel.add_child(map_lbl)

	var info_vb := VBoxContainer.new()
	info_vb.mouse_filter = MOUSE_FILTER_IGNORE
	info_vb.custom_minimum_size = Vector2(142.0, 0.0)
	info_vb.size_flags_vertical = SIZE_SHRINK_CENTER
	info_vb.add_theme_constant_override("separation", 4)
	bot_hb.add_child(info_vb)

	var can_copy_code := (map_code_fmt != "—")
	var btn_map_code := _make_tile_pill_btn(
		I18nScript.t("MAP: %s") % map_code_fmt,
		(I18nScript.t("Map code: %s\nClick to copy") % map_code_fmt) if can_copy_code else I18nScript.t("Map code not saved in replay"),
		map_code_fmt if can_copy_code else "",
		UI.TEXT_PRIMARY if can_copy_code else UI.TEXT_SECONDARY
	)
	info_vb.add_child(btn_map_code)

	var date_pill := _make_tile_pill_btn(
		date_short,
		(I18nScript.t("Match date: %s") % dt_str) if not dt_str.is_empty() else I18nScript.t("Unknown date"),
		"",
		UI.TEXT_SECONDARY
	)
	info_vb.add_child(date_pill)

	tile.set_meta("dkey", dkey)
	tile.set_meta("map_path", map_p)
	tile.set_meta("demo_meta", m)
	tile.set_meta("thumb_rect", thumb)
	tile.set_meta("nav_overlay", nav_overlay)
	tile.set_meta("shot_badge_lbl", shot_badge_lbl)
	tile.set_meta("badge_tl", badge_tl)
	tile.set_meta("inline_table_panel", inline_table_panel)
	tile.set_meta("btn_table_toggle", btn_table_toggle)
	tile.set_meta("showing_table", false)
	tile.set_meta("inline_table_built", false)
	tile.set_meta("nav_shown", false)
	tile.set_meta("shot_idx", 0)
	if not tile.has_meta("thumb_shots"):
		tile.set_meta("thumb_shots", [])
	tile.set_meta("shots_loaded", false)
	tile.set_meta("has_custom_cover", has_custom)
	tile.set_meta("base_preview_path", base_p)
	_update_tile_shot_badge(tile)

	var on_enter := func():
		_sync_tile_hover(tile)
		if not dkey.is_empty():
			PreviewTrashHelper.set_priority_key(dkey)
		_lazy_load_tile_shots(tile)
		if not has_custom and not dkey.is_empty() and ((not map_p.is_empty()) or bool(m.get("has_embedded_map", false))) and not PreviewTrashHelper.has_all_cached_shots(dkey) and not PreviewTrashHelper.is_render_skipped(dkey):
			if not _thumb_queued_paths.has(fpath):
				_thumb_queued_paths[fpath] = true
				_thumb_queue.append({
					"map_path": map_p,
					"demo_meta": m,
					"tex_rect": thumb,
					"thumb_box": thumb_box,
					"tile": tile,
					"file_path": fpath,
					"dkey": dkey
				})
			if not _thumb_worker_running:
				_start_thumb_worker()

	var on_exit := func():
		call_deferred("_sync_tile_hover", tile)

	tile.mouse_entered.connect(on_enter)
	tile.mouse_exited.connect(on_exit)
	var interactive_children: Array[Control] = [btn_prev, btn_next, btn_table_toggle, chk]
	if can_copy_code:
		interactive_children.append(btn_map_code)
	for ch_ctrl in interactive_children:
		ch_ctrl.mouse_entered.connect(func(): _sync_tile_hover(tile))
		ch_ctrl.mouse_exited.connect(on_exit)

	tile.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if _select_mode:
				if chk != null:
					chk.button_pressed = not chk.button_pressed
			else:
				_on_item_selected_path(fpath)
				_switch_view("detail")
	)

	return tile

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
	var shots: Array = []
	if bool(tile.get_meta("has_custom_cover", false)):
		var base_p := str(tile.get_meta("base_preview_path", ""))
		if not base_p.is_empty():
			var files := PreviewTrashHelper.find_all_custom_previews(base_p)
			for f in files:
				var c_tex := PreviewTrashHelper.load_image_texture(f, 480, 270)
				if c_tex != null:
					shots.append(c_tex)
		tile.set_meta("shots_loaded", true)
	else:
		var dkey := str(tile.get_meta("dkey", ""))
		if not dkey.is_empty():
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
		if not dkey.is_empty() and not bool(tile.get_meta("has_custom_cover", false)) and not PreviewTrashHelper.has_all_cached_shots(dkey) and not PreviewTrashHelper.is_render_skipped(dkey):
			var demo_m: Dictionary = tile.get_meta("demo_meta", {})
			var map_p := str(tile.get_meta("map_path", ""))
			var fpath := str(demo_m.get("file_path", ""))
			if ((not map_p.is_empty()) or bool(demo_m.get("has_embedded_map", false))) and not fpath.is_empty():
				if not _thumb_queued_paths.has(fpath):
					_thumb_queued_paths[fpath] = true
					_thumb_queue.append({"map_path": map_p, "demo_meta": demo_m, "tex_rect": tile.get_meta("thumb_rect"), "thumb_box": null, "tile": tile, "file_path": fpath, "dkey": dkey})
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
	for fp in _tile_by_path:
		var tile := _tile_by_path[fp] as Control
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
	if _view_detail != null and _view_detail.visible and _det_cur_dkey == dkey:
		var full_shots := PreviewTrashHelper.load_cached_shots(dkey)
		if not full_shots.is_empty():
			_det_shots = full_shots
			_det_shot_idx = clampi(_det_shot_idx, 0, _det_shots.size() - 1)
			_update_det_shot()

func _on_catalog_scroll_changed(_val: float) -> void:
	if not _thumb_queue.is_empty() and not _thumb_worker_running and is_visible_in_tree() and (_view_catalog == null or _view_catalog.visible):
		_start_thumb_worker()

func _is_tile_in_viewport(tile: Control) -> bool:
	if not is_instance_valid(tile) or not tile.visible or not tile.is_visible_in_tree():
		return false
	if _demos_scroll == null or _demos_scroll.size.y <= 1.0 or tile.size.y <= 1.0:
		return tile.get_index() < 9
	var vp_rect := _demos_scroll.get_global_rect().grow_individual(0.0, 140.0, 0.0, 140.0)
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
		if not has_first:
			if in_vp:
				if tile.get_index() < vis_first_score:
					vis_first_score = tile.get_index()
					vis_first_idx = i
			else:
				if tile.get_index() < rest_first_score:
					rest_first_score = tile.get_index()
					rest_first_idx = i
		else:
			var map_p_h := str(item.get("map_path", ""))
			var is_heavy := false
			if not map_p_h.is_empty() and _map_meta_by_path.has(map_p_h):
				var mm_h: Dictionary = _map_meta_by_path[map_p_h]
				is_heavy = int(mm_h.get("count", 0)) > 150 or int(mm_h.get("file_size", 0)) > 100 * 1024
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
		var ss = _get_settings()
		if ss: ss.end_limits_probe()
		return
	var abort_cb := func() -> bool:
		return my_gen != _thumb_worker_gen or not is_visible_in_tree() or (_view_catalog != null and not _view_catalog.visible)
	if get_tree() != null:
		await get_tree().process_frame
	if abort_cb.call():
		if _render_banner: _render_banner.visible = false
		if my_gen == _thumb_worker_gen:
			_thumb_worker_running = false
		return

	var vis_unique: Dictionary = {}
	for q_it in _thumb_queue:
		var dk := str(q_it["dkey"])
		var tile_q := q_it.get("tile") as Control
		if is_instance_valid(tile_q) and _is_tile_in_viewport(tile_q) and not vis_unique.has(dk) and not PreviewTrashHelper.has_cached_thumb(dk):
			vis_unique[dk] = true
	var show_banner := vis_unique.size() > 3
	if _render_banner:
		_render_banner.visible = show_banner
		if _render_banner_bar:
			_render_banner_bar.value = 0.0
	var done_u := 0
	var total_u := maxi(1, vis_unique.size())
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
		var dkey := str(item["dkey"])
		if PreviewTrashHelper.has_all_cached_shots(dkey):
			notify_map_shots_ready(dkey)
			_thumb_queue.remove_at(next_idx)
			continue
		var was_vis_miss := (not only_first or _is_tile_in_viewport(item.get("tile") as Control)) and not PreviewTrashHelper.has_cached_thumb(dkey)
		if was_vis_miss:
			done_u += 1
		if _render_banner and _render_banner.visible and was_vis_miss and _render_banner_lbl:
			_render_banner_lbl.text = I18nScript.t("You have many or heavy maps, so rendering their previews takes a moment (%d / %d). The game is not frozen — previews are preparing, please wait…") % [mini(done_u, total_u), total_u]
		if _render_banner and _render_banner.visible and was_vis_miss and _render_banner_bar:
			_render_banner_bar.value = 100.0 * float(mini(done_u - 1, total_u)) / float(total_u)
		var demo_m: Dictionary = item.get("demo_meta", {})
		var map_p := str(item.get("map_path", ""))
		var render_meta := {
			"path": map_p,
			"map_path": map_p,
			"map_name": str(demo_m.get("map_name", "")),
			"map_type": "freeze" if _is_demo_freeze(demo_m) else ("duel" if _is_demo_duel(demo_m) else "football"),
			"content_sha": str(demo_m.get("map_code", "")),
			"is_custom_map": bool(demo_m.get("is_custom_map", false)),
			"demo_file_path": str(item.get("file_path", "")),
		}
		var imgs := await PreviewTrashHelper.render_map_5_shots(self, render_meta, dkey, abort_cb, Callable(), only_first)
		if abort_cb.call():
			if _render_banner: _render_banner.visible = false
			if my_gen == _thumb_worker_gen:
				_thumb_worker_running = false
			return
		if not imgs.is_empty():
			notify_map_shots_ready(dkey)
		if not only_first or PreviewTrashHelper.has_all_cached_shots(dkey):
			for k in range(_thumb_queue.size() - 1, -1, -1):
				if str((_thumb_queue[k] as Dictionary).get("dkey", "")) == dkey:
					if PreviewTrashHelper.has_all_cached_shots(dkey) or k == next_idx:
						_thumb_queue.remove_at(k)
		if _render_banner and _render_banner.visible:
			var rem_vis := 0
			var seen_dk: Dictionary = {}
			for q_rem in _thumb_queue:
				var tr_tile := q_rem.get("tile") as Control
				var dk_r := str(q_rem.get("dkey", ""))
				if not dk_r.is_empty() and not seen_dk.has(dk_r) and is_instance_valid(tr_tile) and _is_tile_in_viewport(tr_tile) and not PreviewTrashHelper.has_cached_thumb(dk_r):
					seen_dk[dk_r] = true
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
		var ss = _get_settings()
		if ss: ss.end_limits_probe()

func _sync_limit_banner_vis() -> void:
	var dismissed := PreviewTrashHelper.is_limit_dismissed("demos")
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
		var mp := str(item.get("map_path", ""))
		if is_instance_valid(t_box) and is_instance_valid(tr) and tr.texture == null and is_instance_valid(tile) and not bool(tile.get_meta("manual_overlay", false)):
			tile.set_meta("manual_overlay", true)
			_attach_manual_render_overlay(t_box, tr, mp, dk)
	PreviewTrashHelper.mark_many_skipped(rem_keys)
	_thumb_worker_gen += 1
	_thumb_worker_running = false
	_thumb_queue.clear()
	_thumb_queued_paths.clear()
	if _render_banner:
		_render_banner.visible = false
	var ss = _get_settings()
	if ss: ss.end_limits_probe()

func _attach_manual_render_overlay(thumb_box: PanelContainer, thumb: TextureRect, map_p: String, dkey: String) -> void:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.size_flags_vertical = SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", UI.SPACE_8)
	var lbl := Label.new()
	lbl.mouse_filter = MOUSE_FILTER_IGNORE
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
		_render_one_card_now(map_p, dkey, thumb, box, btn_r, lbl)
	)
	btn_hb.add_child(btn_r)
	thumb_box.add_child(box)

func _render_one_card_now(map_p: String, dkey: String, _thumb: TextureRect, overlay: Control, btn_r: Button, lbl_r: Label) -> void:
	PreviewTrashHelper.mark_render_skipped(dkey, false)
	if is_instance_valid(btn_r):
		btn_r.disabled = true
	if is_instance_valid(lbl_r):
		lbl_r.text = I18nScript.t("Rendering preview…")
	var my_gen := _thumb_worker_gen
	var req := {"path": map_p, "map_path": map_p, "force_render": true}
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

func _build_ui() -> void:
	theme = UITheme
	var bg := ColorRect.new()
	bg.set_anchors_preset(PRESET_FULL_RECT)
	bg.color = UI.BG_MAIN
	add_child(bg)

	var main_margin := MarginContainer.new()
	main_margin.set_anchors_preset(PRESET_FULL_RECT)
	for s in ["left", "right", "top", "bottom"]:
		main_margin.add_theme_constant_override("margin_" + s, UI.PANEL_PAD)
	add_child(main_margin)

	var stack := Control.new()
	stack.size_flags_horizontal = SIZE_EXPAND_FILL
	stack.size_flags_vertical = SIZE_EXPAND_FILL
	main_margin.add_child(stack)
	_stack_ctrl = stack

	var ss = _get_settings()

	# ==========================================================================
	# ЭКРАН 1: КАТАЛОГ ПОВТОРОВ (Плитки-дашборд на весь экран)
	# ==========================================================================
	_view_catalog = VBoxContainer.new()
	_view_catalog.set_anchors_preset(PRESET_FULL_RECT)
	_view_catalog.add_theme_constant_override("separation", UI.SPACE_16)
	stack.add_child(_view_catalog)

	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", UI.SPACE_8)
	_view_catalog.add_child(top_hb)

	var btn_back := Button.new()
	btn_back.theme_type_variation = &"ButtonSecondary"
	btn_back.text = I18nScript.t("← MAIN MENU")
	btn_back.custom_minimum_size = Vector2(170, UI.MIN_CLICK_H)
	btn_back.pressed.connect(func(): closed.emit())
	top_hb.add_child(btn_back)

	var title := Label.new()
	title.text = I18nScript.t("REPLAYS")
	title.theme_type_variation = &"LabelSection"
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	top_hb.add_child(title)

	_btn_limit_warn = Button.new()
	_btn_limit_warn.text = ""
	UIIcons.set_button_icon(_btn_limit_warn, "warning", 18)
	_btn_limit_warn.tooltip_text = I18nScript.t("Show limit warning")
	_btn_limit_warn.custom_minimum_size = Vector2(UI.MIN_CLICK_H, UI.MIN_CLICK_H)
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
	top_hb.add_child(_btn_limit_warn)

	_btn_select_mode = Button.new()
	_btn_select_mode.theme_type_variation = &"ButtonSecondary"
	_btn_select_mode.text = I18nScript.t("SELECT")
	UIIcons.set_button_icon(_btn_select_mode, "check", 16)
	_btn_select_mode.custom_minimum_size = Vector2(140, UI.MIN_CLICK_H)
	_btn_select_mode.pressed.connect(func():
		_select_mode = not _select_mode
		if not _select_mode:
			_selected_paths.clear()
		_refresh_select_visuals()
	)
	top_hb.add_child(_btn_select_mode)

	_btn_trash_view = Button.new()
	_btn_trash_view.theme_type_variation = &"ButtonSecondary"
	_btn_trash_view.text = I18nScript.t("TRASH")
	UIIcons.set_button_icon(_btn_trash_view, "trash", 16)
	_btn_trash_view.custom_minimum_size = Vector2(140, UI.MIN_CLICK_H)
	_btn_trash_view.pressed.connect(func(): _switch_view("trash"))
	top_hb.add_child(_btn_trash_view)

	_btn_autorec = Button.new()
	_btn_autorec.text = I18nScript.t("● AUTO-REC: ON (6/8)")
	_btn_autorec.focus_mode = FOCUS_NONE
	_btn_autorec.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	_btn_autorec.custom_minimum_size = Vector2(220, UI.MIN_CLICK_H)
	_btn_autorec.add_theme_font_size_override("font_size", 15)
	_btn_autorec.pressed.connect(func():
		var want_open: bool = _autorec_popover != null and not _autorec_popover.visible
		_set_autorec_popover_open(want_open)
	)
	top_hb.add_child(_btn_autorec)

	var btn_refresh := Button.new()
	btn_refresh.theme_type_variation = &"ButtonSecondary"
	btn_refresh.text = I18nScript.t("REFRESH")
	UIIcons.set_button_icon(btn_refresh, "refresh", 16)
	btn_refresh.custom_minimum_size = Vector2(130, UI.MIN_CLICK_H)
	btn_refresh.pressed.connect(refresh_demos)
	top_hb.add_child(btn_refresh)

	# Ряд 1 фильтров: сегмент Все / Одиночная / Сетевая + контекстный Обычная / Серьёзная + поиск + сортировка + Фильтры (N)
	var flt_bar1 := HBoxContainer.new()
	flt_bar1.add_theme_constant_override("separation", UI.SPACE_8)
	_view_catalog.add_child(flt_bar1)

	var scope_box := HBoxContainer.new()
	scope_box.add_theme_constant_override("separation", 4)
	flt_bar1.add_child(scope_box)
	_scope_btns.clear()
	for sp_spec: Array in [["all", I18nScript.t("ALL")], ["solo", I18nScript.t("SOLO")], ["net", I18nScript.t("ONLINE")]]:
		var sp_key: String = str(sp_spec[0])
		var sp_btn := _make_filter_chip_btn(str(sp_spec[1]), UI.ACCENT_PRIMARY)
		sp_btn.pressed.connect(func(): set_filter_scope(sp_key))
		scope_box.add_child(sp_btn)
		_scope_btns[sp_key] = sp_btn

	_net_subfilter_box = HBoxContainer.new()
	_net_subfilter_box.add_theme_constant_override("separation", 4)
	_net_subfilter_box.visible = false
	flt_bar1.add_child(_net_subfilter_box)
	_net_kind_btns.clear()
	for nk_spec: Array in [
		["all", I18nScript.t("All"), UI.ACCENT_PRIMARY],
		["casual", I18nScript.t("Casual"), UI.ACCENT_PRIMARY],
		["serious", I18nScript.t("Serious"), UI.STATE_WARNING],
	]:
		var nk_key: String = str(nk_spec[0])
		var nk_col := nk_spec[2] as Color
		var nk_btn := _make_filter_chip_btn(str(nk_spec[1]), nk_col)
		nk_btn.pressed.connect(func(): set_filter_net_kind(nk_key))
		_net_subfilter_box.add_child(nk_btn)
		_net_kind_btns[nk_key] = nk_btn

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = I18nScript.t("Search map or code…")
	_search_edit.right_icon = UIIcons.get_icon("search")
	_search_edit.clear_button_enabled = true
	_search_edit.custom_minimum_size = Vector2(180, UI.INPUT_H)
	_search_edit.size_flags_horizontal = SIZE_EXPAND_FILL
	_search_edit.text_changed.connect(func(_t: String): _apply_filters_and_render())
	flt_bar1.add_child(_search_edit)

	_sort_by = OptionButton.new()
	_sort_by.theme_type_variation = &"OptionButtonDefault"
	_sort_by.add_item(I18nScript.t("Newest first"))
	_sort_by.add_item(I18nScript.t("Oldest first"))
	_sort_by.add_item(I18nScript.t("Lightest first"))
	_sort_by.add_item(I18nScript.t("Heaviest first"))
	_sort_by.add_item(I18nScript.t("By duration"))
	_sort_by.custom_minimum_size = Vector2(165, UI.INPUT_H)
	_sort_by.item_selected.connect(func(_idx: int): _apply_filters_and_render())
	flt_bar1.add_child(_sort_by)

	_btn_adv_filters = _make_filter_chip_btn(I18nScript.t("Filters"), UI.ACCENT_PRIMARY)
	_btn_adv_filters.custom_minimum_size = Vector2(130, UI.MIN_CLICK_H)
	_btn_adv_filters.pressed.connect(func():
		if _adv_filters_panel:
			_adv_filters_panel.visible = not _adv_filters_panel.visible
			_update_adv_filters_button()
	)
	flt_bar1.add_child(_btn_adv_filters)

	# Ряд 2 фильтров: чипы режимов
	var mode_chips_flow := HFlowContainer.new()
	mode_chips_flow.add_theme_constant_override("h_separation", UI.SPACE_8)
	mode_chips_flow.add_theme_constant_override("v_separation", 6)
	_view_catalog.add_child(mode_chips_flow)
	_mode_chip_btns.clear()
	for md_spec: Array in [
		["all", I18nScript.t("All"), UI.ACCENT_PRIMARY],
		["football", I18nScript.t("Football"), UI.ACCENT_PRIMARY],
		["duel", I18nScript.t("Duel"), DUEL_COLOR],
		["freeze", I18nScript.t("Freeze"), FREEZE_COLOR],
		["training", I18nScript.t("Training"), UI.STATE_WARNING],
	]:
		var md_key: String = str(md_spec[0])
		var md_col := md_spec[2] as Color
		var md_btn := _make_filter_chip_btn(str(md_spec[1]), md_col)
		md_btn.pressed.connect(func(): set_filter_mode(md_key))
		mode_chips_flow.add_child(md_btn)
		_mode_chip_btns[md_key] = md_btn

	_refresh_filter_buttons_visuals()

	# Глубокий слой: скрытая панель расширенных фильтров (игроки, дата, длительность)
	_adv_filters_panel = PanelContainer.new()
	_adv_filters_panel.theme_type_variation = &"PanelCard"
	_adv_filters_panel.visible = false
	_view_catalog.add_child(_adv_filters_panel)

	var adv_vb := VBoxContainer.new()
	adv_vb.add_theme_constant_override("separation", UI.SPACE_8)
	_adv_filters_panel.add_child(adv_vb)

	var adv_row1 := HBoxContainer.new()
	adv_row1.add_theme_constant_override("separation", UI.SPACE_8)
	adv_vb.add_child(adv_row1)

	_player_input = LineEdit.new()
	_player_input.placeholder_text = I18nScript.t("Add player (name or code, Enter)…")
	_player_input.right_icon = UIIcons.get_icon("user")
	_player_input.clear_button_enabled = true
	_player_input.custom_minimum_size = Vector2(240, UI.INPUT_H)
	_player_input.size_flags_horizontal = SIZE_EXPAND_FILL
	_player_input.text_changed.connect(func(_t: String):
		_refresh_player_suggestions()
		_apply_filters_and_render()
	)
	_player_input.text_submitted.connect(func(t: String):
		_add_player_chip_from_text(t)
		if _player_input:
			_player_input.text = ""
		_hide_player_suggestions()
		_apply_filters_and_render()
	)
	_player_input.focus_entered.connect(func():
		_refresh_player_suggestions()
	)
	_player_input.focus_exited.connect(func():
		if is_inside_tree() and get_tree() != null:
			get_tree().create_timer(0.16).timeout.connect(func():
				if not _suppress_suggest_hide and is_instance_valid(_player_input) and not _player_input.has_focus():
					_hide_player_suggestions()
			)
	)
	adv_row1.add_child(_player_input)

	var btn_add_player := Button.new()
	btn_add_player.theme_type_variation = &"ButtonSecondary"
	btn_add_player.text = I18nScript.t("+ PLAYER")
	btn_add_player.focus_mode = FOCUS_NONE
	btn_add_player.custom_minimum_size = Vector2(104, UI.INPUT_H)
	btn_add_player.pressed.connect(func():
		if _player_input and not _player_input.text.strip_edges().is_empty():
			_add_player_chip_from_text(_player_input.text)
			_player_input.text = ""
			_hide_player_suggestions()
			_apply_filters_and_render()
		elif _player_input:
			_player_input.grab_focus()
			_refresh_player_suggestions()
	)
	adv_row1.add_child(btn_add_player)

	var btn_reset_adv := Button.new()
	btn_reset_adv.theme_type_variation = &"ButtonSecondary"
	btn_reset_adv.text = I18nScript.t("RESET")
	btn_reset_adv.focus_mode = FOCUS_NONE
	btn_reset_adv.custom_minimum_size = Vector2(120, UI.INPUT_H)
	btn_reset_adv.pressed.connect(_reset_adv_filters)
	adv_row1.add_child(btn_reset_adv)

	var adv_row2 := HFlowContainer.new()
	adv_row2.add_theme_constant_override("h_separation", UI.SPACE_8)
	adv_row2.add_theme_constant_override("v_separation", 6)
	adv_vb.add_child(adv_row2)

	_filter_date_mode = OptionButton.new()
	_filter_date_mode.theme_type_variation = &"OptionButtonDefault"
	_filter_date_mode.add_item(I18nScript.t("Date: Any"))
	_filter_date_mode.add_item(I18nScript.t("Date: Today"))
	_filter_date_mode.add_item(I18nScript.t("Date: 7 days"))
	_filter_date_mode.add_item(I18nScript.t("Date: 30 days"))
	_filter_date_mode.add_item(I18nScript.t("Date: Custom…"))
	_filter_date_mode.custom_minimum_size = Vector2(175, UI.INPUT_H)
	_filter_date_mode.item_selected.connect(func(idx: int):
		if _date_custom_box:
			_date_custom_box.visible = (idx == 4)
		_apply_filters_and_render()
	)
	adv_row2.add_child(_filter_date_mode)

	var today_d := Time.get_date_dict_from_system()
	_date_custom_box = HBoxContainer.new()
	_date_custom_box.add_theme_constant_override("separation", 4)
	_date_custom_box.visible = false
	adv_row2.add_child(_date_custom_box)

	_date_day_spin = SpinBox.new()
	_date_day_spin.min_value = 1
	_date_day_spin.max_value = 31
	_date_day_spin.value = int(today_d.get("day", 1))
	_date_day_spin.prefix = I18nScript.t("D ")
	_date_day_spin.custom_minimum_size = Vector2(78, UI.INPUT_H)
	_date_day_spin.value_changed.connect(func(_v: float):
		if _filter_date_mode and _filter_date_mode.selected == 4:
			_apply_filters_and_render()
	)
	_date_custom_box.add_child(_date_day_spin)

	_date_month_spin = SpinBox.new()
	_date_month_spin.min_value = 1
	_date_month_spin.max_value = 12
	_date_month_spin.value = int(today_d.get("month", 1))
	_date_month_spin.prefix = I18nScript.t("M ")
	_date_month_spin.custom_minimum_size = Vector2(78, UI.INPUT_H)
	_date_month_spin.value_changed.connect(func(_v: float):
		if _filter_date_mode and _filter_date_mode.selected == 4:
			_apply_filters_and_render()
	)
	_date_custom_box.add_child(_date_month_spin)

	_date_year_spin = SpinBox.new()
	_date_year_spin.min_value = 2020
	_date_year_spin.max_value = 2099
	_date_year_spin.value = int(today_d.get("year", 2026))
	_date_year_spin.custom_minimum_size = Vector2(92, UI.INPUT_H)
	_date_year_spin.value_changed.connect(func(_v: float):
		if _filter_date_mode and _filter_date_mode.selected == 4:
			_apply_filters_and_render()
	)
	_date_custom_box.add_child(_date_year_spin)

	_filter_dur_mode = OptionButton.new()
	_filter_dur_mode.theme_type_variation = &"OptionButtonDefault"
	_filter_dur_mode.add_item(I18nScript.t("Duration: Any"))
	_filter_dur_mode.add_item(I18nScript.t("Duration: Over (>)"))
	_filter_dur_mode.add_item(I18nScript.t("Duration: Under (<)"))
	_filter_dur_mode.custom_minimum_size = Vector2(210, UI.INPUT_H)
	_filter_dur_mode.item_selected.connect(func(idx: int):
		var en := idx > 0
		if _dur_min_spin: _dur_min_spin.editable = en
		if _dur_sec_spin: _dur_sec_spin.editable = en
		_apply_filters_and_render()
	)
	adv_row2.add_child(_filter_dur_mode)

	_dur_min_spin = SpinBox.new()
	_dur_min_spin.min_value = 0
	_dur_min_spin.max_value = 180
	_dur_min_spin.value = 5
	_dur_min_spin.suffix = I18nScript.t(" min")
	_dur_min_spin.editable = false
	_dur_min_spin.custom_minimum_size = Vector2(110, UI.INPUT_H)
	_dur_min_spin.value_changed.connect(func(_v: float):
		if _filter_dur_mode and _filter_dur_mode.selected > 0:
			_apply_filters_and_render()
	)
	adv_row2.add_child(_dur_min_spin)

	_dur_sec_spin = SpinBox.new()
	_dur_sec_spin.min_value = 0
	_dur_sec_spin.max_value = 59
	_dur_sec_spin.value = 0
	_dur_sec_spin.suffix = I18nScript.t(" sec")
	_dur_sec_spin.editable = false
	_dur_sec_spin.custom_minimum_size = Vector2(110, UI.INPUT_H)
	_dur_sec_spin.value_changed.connect(func(_v: float):
		if _filter_dur_mode and _filter_dur_mode.selected > 0:
			_apply_filters_and_render()
	)
	adv_row2.add_child(_dur_sec_spin)

	# Строка активных тегов-чипов игроков
	_player_chips_box = HFlowContainer.new()
	_player_chips_box.add_theme_constant_override("h_separation", UI.SPACE_8)
	_player_chips_box.add_theme_constant_override("v_separation", 6)
	_player_chips_box.visible = false
	_view_catalog.add_child(_player_chips_box)

	# Плавающая панель автоподсказок известных игроков поверх каталога
	_player_suggest_panel = PanelContainer.new()
	_player_suggest_panel.visible = false
	_player_suggest_panel.z_index = 20
	var ps_sb := ChamferStyleBox.new()
	ps_sb.fill_color = UI.BG_PANEL_ALT
	ps_sb.border_color = UI.ACCENT_PRIMARY
	ps_sb.border_width = 1.5
	ps_sb.cut_size = UI.CUT_SM
	ps_sb.content_margin_left = 6.0
	ps_sb.content_margin_right = 6.0
	ps_sb.content_margin_top = 6.0
	ps_sb.content_margin_bottom = 6.0
	_player_suggest_panel.add_theme_stylebox_override("panel", ps_sb)
	stack.add_child(_player_suggest_panel)

	_player_suggest_vb = VBoxContainer.new()
	_player_suggest_vb.add_theme_constant_override("separation", 2)
	_player_suggest_panel.add_child(_player_suggest_vb)

	# Панель массовых действий
	_bulk_bar = PanelContainer.new()
	_bulk_bar.theme_type_variation = &"PanelCard"
	_bulk_bar.visible = false
	_view_catalog.add_child(_bulk_bar)
	var bulk_hb := HBoxContainer.new()
	bulk_hb.add_theme_constant_override("separation", UI.SPACE_8)
	_bulk_bar.add_child(bulk_hb)
	_bulk_lbl = Label.new()
	_bulk_lbl.text = I18nScript.t("Selected replays: %d") % 0
	_bulk_lbl.theme_type_variation = &"LabelCaption"
	_bulk_lbl.size_flags_horizontal = SIZE_EXPAND_FILL
	bulk_hb.add_child(_bulk_lbl)
	var b_sel_all := Button.new()
	b_sel_all.theme_type_variation = &"ButtonSecondary"
	b_sel_all.text = I18nScript.t("SELECT ALL")
	b_sel_all.custom_minimum_size = Vector2(140, UI.MIN_CLICK_H)
	b_sel_all.pressed.connect(func():
		for fp in _tile_by_path:
			var t := _tile_by_path[fp] as Control
			if is_instance_valid(t) and t.visible:
				_selected_paths[fp] = _demo_by_path.get(fp, {})
		_refresh_select_visuals()
	)
	bulk_hb.add_child(b_sel_all)
	var b_unsel := Button.new()
	b_unsel.theme_type_variation = &"ButtonSecondary"
	b_unsel.text = I18nScript.t("DESELECT ALL")
	b_unsel.custom_minimum_size = Vector2(170, UI.MIN_CLICK_H)
	b_unsel.pressed.connect(func():
		_selected_paths.clear()
		_refresh_select_visuals()
	)
	bulk_hb.add_child(b_unsel)
	var b_del_bulk := Button.new()
	b_del_bulk.theme_type_variation = &"ButtonDanger"
	b_del_bulk.text = I18nScript.t("MOVE TO TRASH")
	UIIcons.set_button_icon(b_del_bulk, "trash", 16)
	b_del_bulk.custom_minimum_size = Vector2(160, UI.MIN_CLICK_H)
	b_del_bulk.pressed.connect(_move_selected_to_trash)
	bulk_hb.add_child(b_del_bulk)

	# Индикатор загрузки
	_loading_panel = PanelContainer.new()
	_loading_panel.theme_type_variation = &"PanelCard"
	_loading_panel.visible = false
	_view_catalog.add_child(_loading_panel)
	var load_hb := HBoxContainer.new()
	load_hb.add_theme_constant_override("separation", UI.SPACE_16)
	_loading_panel.add_child(load_hb)
	_loading_lbl = Label.new()
	_loading_lbl.text = I18nScript.t("Loading replays…")
	_loading_lbl.theme_type_variation = &"LabelCaption"
	_loading_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	load_hb.add_child(_loading_lbl)
	_loading_bar = ProgressBar.new()
	_loading_bar.size_flags_horizontal = SIZE_EXPAND_FILL
	_loading_bar.custom_minimum_size = Vector2(200, 20)
	load_hb.add_child(_loading_bar)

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
	_render_banner_lbl.size_flags_horizontal = SIZE_EXPAND_FILL
	rb_hb.add_child(_render_banner_lbl)
	_render_banner_bar = ProgressBar.new()
	_render_banner_bar.custom_minimum_size = Vector2(180, 20)
	rb_hb.add_child(_render_banner_bar)
	var btn_cancel_render := Button.new()
	btn_cancel_render.text = I18nScript.t("CANCEL")
	btn_cancel_render.theme_type_variation = &"ButtonDanger"
	btn_cancel_render.custom_minimum_size = Vector2(110, 32)
	btn_cancel_render.pressed.connect(func(): _cancel_thumb_render())
	rb_hb.add_child(btn_cancel_render)

	# Предупреждение о превышении лимита повторов/размера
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
	_limit_lbl.size_flags_horizontal = SIZE_EXPAND_FILL
	lb_hb.add_child(_limit_lbl)
	var btn_lim_min := Button.new()
	btn_lim_min.text = I18nScript.t("MINIMIZE")
	btn_lim_min.theme_type_variation = &"ButtonSecondary"
	btn_lim_min.custom_minimum_size = Vector2(105, 30)
	btn_lim_min.pressed.connect(func():
		_limit_collapsed = true
		_sync_limit_banner_vis()
	)
	lb_hb.add_child(btn_lim_min)
	var btn_lim_close := Button.new()
	btn_lim_close.text = I18nScript.t("✕ CLOSE")
	btn_lim_close.theme_type_variation = &"ButtonDanger"
	btn_lim_close.custom_minimum_size = Vector2(105, 30)
	btn_lim_close.pressed.connect(func():
		PreviewTrashHelper.set_limit_dismissed("demos", true)
		_limit_collapsed = false
		_sync_limit_banner_vis()
	)
	lb_hb.add_child(btn_lim_close)

	_empty_lbl = Label.new()
	_empty_lbl.text = I18nScript.t("No matching replays found.")
	_empty_lbl.theme_type_variation = &"LabelCaption"
	_empty_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_lbl.visible = false
	_view_catalog.add_child(_empty_lbl)

	var cat_scroll := ScrollContainer.new()
	cat_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	cat_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cat_scroll.get_v_scroll_bar().value_changed.connect(_on_catalog_scroll_changed)
	_demos_scroll = cat_scroll
	_view_catalog.add_child(cat_scroll)

	_demos_grid = GridContainer.new()
	_demos_grid.columns = 3
	_demos_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	_demos_grid.add_theme_constant_override("h_separation", UI.SPACE_16)
	_demos_grid.add_theme_constant_override("v_separation", UI.SPACE_16)
	cat_scroll.add_child(_demos_grid)

	# ==========================================================================
	# ЭКРАН 2: ПРЕДПРОСМОТР ВЫБРАННОЙ ДЕМКИ (На весь экран)
	# ==========================================================================
	_view_detail = VBoxContainer.new()
	_view_detail.set_anchors_preset(PRESET_FULL_RECT)
	_view_detail.add_theme_constant_override("separation", UI.SPACE_16)
	_view_detail.visible = false
	stack.add_child(_view_detail)

	var det_head := HBoxContainer.new()
	det_head.add_theme_constant_override("separation", UI.SPACE_16)
	_view_detail.add_child(det_head)

	var btn_det_back := Button.new()
	btn_det_back.theme_type_variation = &"ButtonSecondary"
	btn_det_back.text = I18nScript.t("← BACK TO REPLAYS")
	btn_det_back.custom_minimum_size = Vector2(210, UI.MIN_CLICK_H)
	btn_det_back.pressed.connect(func():
		_switch_view("trash" if not _trash_detail_item.is_empty() else "catalog")
	)
	_btn_det_back = btn_det_back
	det_head.add_child(btn_det_back)

	_lbl_details_title = Label.new()
	_lbl_details_title.text = I18nScript.t("MATCH")
	_lbl_details_title.theme_type_variation = &"LabelSection"
	_lbl_details_title.size_flags_horizontal = SIZE_EXPAND_FILL
	det_head.add_child(_lbl_details_title)

	_lbl_details_date = Label.new()
	_lbl_details_date.text = ""
	_lbl_details_date.theme_type_variation = &"LabelCaption"
	_lbl_details_date.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	det_head.add_child(_lbl_details_date)

	var det_cols := HBoxContainer.new()
	det_cols.size_flags_vertical = SIZE_EXPAND_FILL
	det_cols.add_theme_constant_override("separation", UI.SPACE_24)
	_view_detail.add_child(det_cols)

	# Левая колонка: галерея 5 рендеров карты, коды, сводка и кнопки действий
	var left_card := PanelContainer.new()
	left_card.theme_type_variation = &"PanelWindow"
	left_card.size_flags_horizontal = SIZE_EXPAND_FILL
	left_card.size_flags_stretch_ratio = 0.92
	det_cols.add_child(left_card)

	var left_vb := VBoxContainer.new()
	left_vb.add_theme_constant_override("separation", UI.SPACE_8)
	left_card.add_child(left_vb)

	var det_shot_panel := PanelContainer.new()
	det_shot_panel.size_flags_vertical = SIZE_EXPAND_FILL
	det_shot_panel.custom_minimum_size = Vector2(360.0, 200.0)
	var det_sb := ChamferStyleBox.new()
	det_sb.fill_color = UI.BG_MAIN
	det_sb.border_color = UI.BORDER_DEFAULT
	det_sb.border_width = UI.BORDER_W
	det_sb.cut_size = UI.CUT_SM
	det_shot_panel.add_theme_stylebox_override("panel", det_sb)
	left_vb.add_child(det_shot_panel)

	_det_shot = TextureRect.new()
	_det_shot.set_anchors_preset(PRESET_FULL_RECT)
	_det_shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_det_shot.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	det_shot_panel.add_child(_det_shot)

	_det_preview_box = VBoxContainer.new()
	_det_preview_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_det_preview_box.add_theme_constant_override("separation", UI.SPACE_8)
	det_shot_panel.add_child(_det_preview_box)

	var det_load_btn := AcidMenuButton.new()
	det_load_btn.variant = AcidMenuButton.VariantKind.SECONDARY
	det_load_btn.text = I18nScript.t("LOAD PREVIEW")
	UIIcons.set_button_icon(det_load_btn, "camera", 16)
	det_load_btn.custom_minimum_size = Vector2(210.0, UI.MIN_CLICK_H)
	det_load_btn.size_flags_horizontal = SIZE_SHRINK_CENTER
	det_load_btn.visible = false
	det_load_btn.pressed.connect(func():
		var m := _get_selected_demo()
		if not m.is_empty():
			_det_gen += 1
			_load_det_shots(m, _det_gen, true)
	)
	_det_btn_load_preview = det_load_btn
	_det_preview_box.add_child(_det_btn_load_preview)

	_det_preview_progress = ProgressBar.new()
	_det_preview_progress.custom_minimum_size = Vector2(240.0, 20.0)
	_det_preview_progress.size_flags_horizontal = SIZE_SHRINK_CENTER
	_det_preview_progress.visible = false
	_det_preview_box.add_child(_det_preview_progress)

	var det_nav := HBoxContainer.new()
	det_nav.alignment = BoxContainer.ALIGNMENT_CENTER
	det_nav.add_theme_constant_override("separation", UI.SPACE_8)
	left_vb.add_child(det_nav)

	var btn_det_prev := Button.new()
	btn_det_prev.theme_type_variation = &"ButtonSecondary"
	btn_det_prev.text = "◀"
	btn_det_prev.custom_minimum_size = Vector2(52.0, UI.MIN_CLICK_H)
	btn_det_prev.pressed.connect(func(): _step_det_shot(-1))
	det_nav.add_child(btn_det_prev)

	_det_shot_lbl = Label.new()
	_det_shot_lbl.theme_type_variation = &"LabelCaption"
	_det_shot_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_det_shot_lbl.custom_minimum_size = Vector2(110.0, 0.0)
	_det_shot_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	det_nav.add_child(_det_shot_lbl)

	var btn_det_next := Button.new()
	btn_det_next.theme_type_variation = &"ButtonSecondary"
	btn_det_next.text = "▶"
	btn_det_next.custom_minimum_size = Vector2(52.0, UI.MIN_CLICK_H)
	btn_det_next.pressed.connect(func(): _step_det_shot(1))
	det_nav.add_child(btn_det_next)

	_det_btn_render_3d = Button.new()
	_det_btn_render_3d.theme_type_variation = &"ButtonSecondary"
	_det_btn_render_3d.text = I18nScript.t("3D VIEW")
	UIIcons.set_button_icon(_det_btn_render_3d, "camera", 16)
	_det_btn_render_3d.custom_minimum_size = Vector2(120.0, UI.MIN_CLICK_H)
	_det_btn_render_3d.pressed.connect(func():
		var m := _get_selected_demo()
		if not m.is_empty():
			_det_gen += 1
			_load_det_shots(m, _det_gen, true)
	)
	det_nav.add_child(_det_btn_render_3d)

	_det_codes_hb = HBoxContainer.new()
	_det_codes_hb.add_theme_constant_override("separation", UI.SPACE_8)
	left_vb.add_child(_det_codes_hb)

	var summary_hdr := Label.new()
	summary_hdr.text = I18nScript.t("MATCH SUMMARY")
	summary_hdr.theme_type_variation = &"LabelHudCaption"
	left_vb.add_child(summary_hdr)

	var info_card := PanelContainer.new()
	info_card.theme_type_variation = &"PanelCard"
	left_vb.add_child(info_card)

	_lbl_details_info = Label.new()
	_lbl_details_info.text = ""
	_lbl_details_info.theme_type_variation = &"LabelBody"
	_lbl_details_info.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	_lbl_details_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_card.add_child(_lbl_details_info)

	var btn_hb := HBoxContainer.new()
	btn_hb.add_theme_constant_override("separation", UI.SPACE_16)
	_det_btn_hb = btn_hb
	left_vb.add_child(btn_hb)

	var play_btn := AcidMenuButton.new()
	play_btn.variant = AcidMenuButton.VariantKind.PRIMARY
	play_btn.text = I18nScript.t("▶ WATCH REPLAY")
	play_btn.size_flags_horizontal = SIZE_EXPAND_FILL
	play_btn.pressed.connect(_on_play_pressed)
	_btn_play = play_btn
	btn_hb.add_child(_btn_play)

	var sticks_btn := AcidMenuButton.new()
	sticks_btn.variant = AcidMenuButton.VariantKind.SECONDARY
	sticks_btn.text = I18nScript.t("STICKS")
	sticks_btn.tooltip_text = I18nScript.t("Stick heatmap for this replay")
	sticks_btn.pressed.connect(_on_sticks_pressed)
	_btn_sticks = sticks_btn
	btn_hb.add_child(_btn_sticks)

	var del_btn := AcidMenuButton.new()
	del_btn.variant = AcidMenuButton.VariantKind.DANGER
	del_btn.text = I18nScript.t("MOVE TO TRASH")
	UIIcons.set_button_icon(del_btn, "trash", 16)
	del_btn.pressed.connect(_on_delete_pressed)
	_btn_delete = del_btn
	btn_hb.add_child(_btn_delete)

	var trash_hb := HBoxContainer.new()
	trash_hb.add_theme_constant_override("separation", UI.SPACE_16)
	trash_hb.visible = false
	_det_trash_hb = trash_hb
	left_vb.add_child(trash_hb)

	var rest_btn := AcidMenuButton.new()
	rest_btn.variant = AcidMenuButton.VariantKind.PRIMARY
	rest_btn.text = I18nScript.t("RESTORE")
	UIIcons.set_button_icon(rest_btn, "recycle", 16)
	rest_btn.size_flags_horizontal = SIZE_EXPAND_FILL
	rest_btn.pressed.connect(_on_det_restore_pressed)
	_btn_det_restore = rest_btn
	trash_hb.add_child(_btn_det_restore)

	var del_for_btn := AcidMenuButton.new()
	del_for_btn.variant = AcidMenuButton.VariantKind.DANGER
	del_for_btn.text = I18nScript.t("DELETE FOREVER")
	UIIcons.set_button_icon(del_for_btn, "fire", 16)
	del_for_btn.size_flags_horizontal = SIZE_EXPAND_FILL
	del_for_btn.pressed.connect(_on_det_delete_forever_pressed)
	_btn_det_delete_forever = del_for_btn
	trash_hb.add_child(_btn_det_delete_forever)

	# Правая колонка: таблица статистики игроков (Футбол / Дуэль)
	var right_card := PanelContainer.new()
	right_card.theme_type_variation = &"PanelWindow"
	right_card.size_flags_horizontal = SIZE_EXPAND_FILL
	right_card.size_flags_stretch_ratio = 1.08
	det_cols.add_child(right_card)

	var right_vb := VBoxContainer.new()
	right_vb.add_theme_constant_override("separation", UI.SPACE_16)
	right_card.add_child(right_vb)

	var lbl_ev_tag := Label.new()
	lbl_ev_tag.text = I18nScript.t("PLAYER STATS")
	lbl_ev_tag.theme_type_variation = &"LabelHudCaption"
	right_vb.add_child(lbl_ev_tag)

	_stats_tree = Tree.new()
	_stats_tree.size_flags_vertical = SIZE_EXPAND_FILL
	_stats_tree.column_titles_visible = true
	_stats_tree.hide_root = true
	_stats_tree.select_mode = Tree.SELECT_ROW
	right_vb.add_child(_stats_tree)

	# ==========================================================================
	# ПОПОВЕР 3: БЫСТРЫЙ ДОСТУП К АВТОЗАПИСИ И ПАПКЕ ХРАНЕНИЯ
	# ==========================================================================
	_autorec_popover = PanelContainer.new()
	_autorec_popover.visible = false
	_autorec_popover.z_index = 25
	var pop_sb := ChamferStyleBox.new()
	pop_sb.fill_color = UI.BG_PANEL_ALT
	pop_sb.border_color = UI.ACCENT_PRIMARY
	pop_sb.border_width = UI.BORDER_W
	pop_sb.cut_size = UI.CUT_PANEL
	pop_sb.corner_brackets = true
	pop_sb.content_margin_left = float(UI.SPACE_16)
	pop_sb.content_margin_right = float(UI.SPACE_16)
	pop_sb.content_margin_top = float(UI.SPACE_16)
	pop_sb.content_margin_bottom = float(UI.SPACE_16)
	_autorec_popover.add_theme_stylebox_override("panel", pop_sb)
	stack.add_child(_autorec_popover)

	var pop_vb := VBoxContainer.new()
	pop_vb.add_theme_constant_override("separation", UI.SPACE_8)
	_autorec_popover.add_child(pop_vb)

	var pop_head := HBoxContainer.new()
	pop_head.add_theme_constant_override("separation", UI.SPACE_8)
	pop_vb.add_child(pop_head)

	var pop_title := Label.new()
	pop_title.text = I18nScript.t("AUTO-RECORD REPLAYS")
	pop_title.theme_type_variation = &"LabelHudCaption"
	pop_title.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	pop_title.size_flags_horizontal = SIZE_EXPAND_FILL
	pop_head.add_child(pop_title)

	var btn_pop_close := Button.new()
	btn_pop_close.theme_type_variation = &"ButtonSecondary"
	btn_pop_close.text = "✕"
	btn_pop_close.focus_mode = FOCUS_NONE
	btn_pop_close.custom_minimum_size = Vector2(UI.MIN_CLICK_H, UI.MIN_CLICK_H)
	btn_pop_close.pressed.connect(func(): _set_autorec_popover_open(false))
	pop_head.add_child(btn_pop_close)

	_chk_record = CheckBox.new()
	_chk_record.text = " " + I18nScript.t("Auto-record all matches")
	_chk_record.custom_minimum_size = Vector2(0.0, UI.MIN_CLICK_H)
	_chk_record.button_pressed = ss.demos_enabled if ss else true
	pop_vb.add_child(_chk_record)

	var sep_pop1 := HSeparator.new()
	pop_vb.add_child(sep_pop1)

	var matrix_cols := HBoxContainer.new()
	matrix_cols.add_theme_constant_override("separation", UI.SPACE_16)
	pop_vb.add_child(matrix_cols)

	var solo_col := VBoxContainer.new()
	solo_col.size_flags_horizontal = SIZE_EXPAND_FILL
	solo_col.add_theme_constant_override("separation", 4)
	matrix_cols.add_child(solo_col)
	var solo_hdr := Label.new()
	solo_hdr.text = I18nScript.t("SOLO PLAY")
	solo_hdr.theme_type_variation = &"LabelCaption"
	solo_hdr.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	solo_col.add_child(solo_hdr)

	var net_col := VBoxContainer.new()
	net_col.size_flags_horizontal = SIZE_EXPAND_FILL
	net_col.add_theme_constant_override("separation", 4)
	matrix_cols.add_child(net_col)
	var net_hdr := Label.new()
	net_hdr.text = I18nScript.t("ONLINE PLAY")
	net_hdr.theme_type_variation = &"LabelCaption"
	net_hdr.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	net_col.add_child(net_hdr)

	var tr_hdr := Label.new()
	tr_hdr.text = I18nScript.t("WORKSHOP & EDITOR")
	tr_hdr.theme_type_variation = &"LabelCaption"
	tr_hdr.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	pop_vb.add_child(tr_hdr)

	var train_cols := HBoxContainer.new()
	train_cols.add_theme_constant_override("separation", UI.SPACE_16)
	pop_vb.add_child(train_cols)

	var filter_specs: Array[Array] = [
		["demo_rec_football_solo", I18nScript.t("Football"), solo_col],
		["demo_rec_duel_solo", I18nScript.t("Duel"), solo_col],
		["demo_rec_freeze_solo", I18nScript.t("Freeze"), solo_col],
		["demo_rec_football_net", I18nScript.t("Football"), net_col],
		["demo_rec_duel_net", I18nScript.t("Duel"), net_col],
		["demo_rec_freeze_net", I18nScript.t("Freeze"), net_col],
		["demo_rec_workshop_flight", I18nScript.t("Workshop flight"), train_cols],
		["demo_rec_editor_test", I18nScript.t("Editor test"), train_cols],
	]
	_demo_filter_chks.clear()
	for spec: Array in filter_specs:
		var prop_name: String = str(spec[0])
		var parent_box := spec[2] as BoxContainer
		var f_chk := CheckBox.new()
		f_chk.text = " " + str(spec[1])
		f_chk.size_flags_horizontal = SIZE_EXPAND_FILL
		if ss:
			f_chk.button_pressed = bool(ss.get(prop_name))
			f_chk.disabled = not ss.demos_enabled
		f_chk.toggled.connect(func(val: bool):
			var cur_ss = _get_settings()
			if cur_ss:
				if cur_ss.has_method("set_demo_record_flag"):
					cur_ss.set_demo_record_flag(prop_name, val)
				else:
					cur_ss.set(prop_name, val)
					cur_ss.save_settings()
					_sync_demo_record_ui()
		)
		parent_box.add_child(f_chk)
		_demo_filter_chks.append({"prop": prop_name, "chk": f_chk})

	_chk_record.toggled.connect(func(val: bool):
		var cur_ss = _get_settings()
		if cur_ss:
			if cur_ss.has_method("set_demo_record_flag"):
				cur_ss.set_demo_record_flag("demos_enabled", val)
			else:
				cur_ss.demos_enabled = val
				cur_ss.save_settings()
				_sync_demo_record_ui()
	)

	var sep_pop2 := HSeparator.new()
	pop_vb.add_child(sep_pop2)

	var folder_hdr := Label.new()
	folder_hdr.text = I18nScript.t("STORAGE FOLDER")
	folder_hdr.theme_type_variation = &"LabelCaption"
	folder_hdr.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	pop_vb.add_child(folder_hdr)

	_lbl_folder_path = Label.new()
	_lbl_folder_path.text = "user://demos"
	_lbl_folder_path.theme_type_variation = &"LabelCaption"
	_lbl_folder_path.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	_lbl_folder_path.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	pop_vb.add_child(_lbl_folder_path)

	var folder_btns := HBoxContainer.new()
	folder_btns.add_theme_constant_override("separation", UI.SPACE_8)
	pop_vb.add_child(folder_btns)

	var btn_change_folder := Button.new()
	btn_change_folder.theme_type_variation = &"ButtonSecondary"
	btn_change_folder.text = I18nScript.t("CHANGE FOLDER…")
	btn_change_folder.size_flags_horizontal = SIZE_EXPAND_FILL
	UIIcons.set_button_icon(btn_change_folder, "folder", 16)
	btn_change_folder.custom_minimum_size = Vector2(0.0, UI.MIN_CLICK_H)
	btn_change_folder.pressed.connect(_on_change_folder_pressed)
	folder_btns.add_child(btn_change_folder)

	var btn_open_folder := Button.new()
	btn_open_folder.theme_type_variation = &"ButtonSecondary"
	btn_open_folder.text = I18nScript.t("OPEN FOLDER")
	btn_open_folder.size_flags_horizontal = SIZE_EXPAND_FILL
	UIIcons.set_button_icon(btn_open_folder, "folder", 16)
	btn_open_folder.custom_minimum_size = Vector2(0.0, UI.MIN_CLICK_H)
	btn_open_folder.pressed.connect(func():
		var cur_ss = _get_settings()
		var p: String = cur_ss.get_resolved_demos_dir() if cur_ss else "user://demos"
		var global_p: String = ProjectSettings.globalize_path(p)
		if not DirAccess.dir_exists_absolute(global_p):
			DirAccess.make_dir_recursive_absolute(global_p)
		if OS.get_name() == "Windows":
			var native_p: String = global_p.replace("/", "\\")
			OS.create_process("explorer.exe", [native_p])
		else:
			OS.shell_open(global_p)
	)
	folder_btns.add_child(btn_open_folder)

	# ==========================================================================
	# ЭКРАН 4: КОРЗИНА ПОВТОРОВ (автоудаление через 7 дней)
	# ==========================================================================
	_view_trash = VBoxContainer.new()
	_view_trash.set_anchors_preset(PRESET_FULL_RECT)
	_view_trash.add_theme_constant_override("separation", UI.SPACE_16)
	_view_trash.visible = false
	stack.add_child(_view_trash)

	var tr_head := HBoxContainer.new()
	tr_head.add_theme_constant_override("separation", UI.SPACE_16)
	_view_trash.add_child(tr_head)
	var btn_tr_back := Button.new()
	btn_tr_back.theme_type_variation = &"ButtonSecondary"
	btn_tr_back.text = I18nScript.t("← BACK TO REPLAYS")
	btn_tr_back.custom_minimum_size = Vector2(210, UI.MIN_CLICK_H)
	btn_tr_back.pressed.connect(func(): _switch_view("catalog"))
	tr_head.add_child(btn_tr_back)
	var tr_title := Label.new()
	tr_title.text = I18nScript.t("REPLAY TRASH")
	tr_title.theme_type_variation = &"LabelSection"
	tr_title.size_flags_horizontal = SIZE_EXPAND_FILL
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
	tr_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	_view_trash.add_child(tr_scroll)
	_trash_list_vb = VBoxContainer.new()
	_trash_list_vb.size_flags_horizontal = SIZE_EXPAND_FILL
	_trash_list_vb.add_theme_constant_override("separation", UI.SPACE_8)
	tr_scroll.add_child(_trash_list_vb)

	# Диалог выбора папки
	_file_dialog = FileDialog.new()
	_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_file_dialog.title = I18nScript.t("Select folder for saving replays")
	_file_dialog.dir_selected.connect(_on_dir_selected)
	add_child(_file_dialog)

	# Диалог подтверждения удаления
	_confirm_dialog = ConfirmDialogScene.instantiate() as AcidConfirmDialog
	_confirm_dialog.confirmed.connect(_on_delete_confirmed)
	add_child(_confirm_dialog)

func _get_selected_demo() -> Dictionary:
	if not _trash_detail_item.is_empty() and not _trash_detail_meta.is_empty():
		return _trash_detail_meta
	if not _selected_path.is_empty() and _demo_by_path.has(_selected_path):
		return _demo_by_path[_selected_path]
	if _selected_idx >= 0 and _selected_idx < _demos_data.size():
		return _demos_data[_selected_idx]
	return {}

func _on_item_selected(idx: int) -> void:
	_trash_detail_item = {}
	_trash_detail_meta = {}
	_selected_idx = idx
	if idx >= 0 and idx < _demos_data.size():
		_selected_path = str((_demos_data[idx] as Dictionary).get("file_path", ""))
	else:
		_selected_path = ""
	_update_details_view()

func _on_item_selected_path(fpath: String) -> void:
	_trash_detail_item = {}
	_trash_detail_meta = {}
	_selected_path = fpath
	_selected_idx = -1
	for i in range(_demos_data.size()):
		if str((_demos_data[i] as Dictionary).get("file_path", "")) == fpath:
			_selected_idx = i
			break
	_update_details_view()

func _is_demo_map_heavy(map_p: String, dkey: String) -> bool:
	if map_p == IO.BUILTIN:
		return false
	if not dkey.is_empty() and PreviewTrashHelper.is_render_skipped(dkey):
		return true
	if not map_p.is_empty() and _map_meta_by_path.has(map_p):
		var mm: Dictionary = _map_meta_by_path[map_p]
		return int(mm.get("count", 0)) > 150 or int(mm.get("file_size", 0)) > 100 * 1024
	if not map_p.is_empty() and FileAccess.file_exists(map_p):
		var f := FileAccess.open(map_p, FileAccess.READ)
		if f:
			var sz := f.get_length()
			f.close()
			return sz > 100 * 1024
	return false

func _update_det_shot() -> void:
	if _det_shot == null or _det_shot_lbl == null:
		return
	if _det_shots.is_empty():
		_det_shot.texture = null
		_det_shot_lbl.text = _det_shot_note if not _det_shot_note.is_empty() else "—"
		if _det_preview_box:
			_det_preview_box.visible = true
	else:
		_det_shot_idx = clampi(_det_shot_idx, 0, _det_shots.size() - 1)
		_det_shot.texture = _det_shots[_det_shot_idx]
		_det_shot_lbl.text = "%d / %d" % [_det_shot_idx + 1, _det_shots.size()]
		if _det_preview_box:
			var busy := _det_preview_progress != null and _det_preview_progress.visible
			var need_btn := _det_btn_load_preview != null and _det_btn_load_preview.visible
			_det_preview_box.visible = busy or need_btn

func _step_det_shot(d: int) -> void:
	if _det_shots.is_empty():
		if _det_btn_load_preview != null and _det_btn_load_preview.visible:
			var m := _get_selected_demo()
			if not m.is_empty():
				_det_gen += 1
				_load_det_shots(m, _det_gen, true)
		return
	_det_shot_idx = posmod(_det_shot_idx + d, _det_shots.size())
	_update_det_shot()

func _load_det_shots(m: Dictionary, my_gen: int, force: bool = false) -> void:
	_det_shots = []
	_det_shot_idx = 0
	_det_shot_note = ""
	if _det_btn_load_preview: _det_btn_load_preview.visible = false
	if _det_preview_progress: _det_preview_progress.visible = false
	if _det_btn_render_3d: _det_btn_render_3d.disabled = false
	if m.is_empty():
		_det_cur_dkey = ""
		_det_cur_map_path = ""
		_update_det_shot()
		return
	var map_p := _resolve_map_path_for_demo(m)
	var dkey := _disk_key_for_demo(m, map_p)
	_det_cur_map_path = map_p
	_det_cur_dkey = dkey
	var has_emb := bool(m.get("has_embedded_map", false)) and not str(m.get("file_path", "")).is_empty() and FileAccess.file_exists(str(m.get("file_path", "")))
	var can_render := (map_p == IO.BUILTIN) or (not map_p.is_empty() and FileAccess.file_exists(map_p)) or has_emb
	if _det_btn_render_3d:
		_det_btn_render_3d.disabled = not can_render
	if not force and not map_p.is_empty() and map_p != IO.BUILTIN:
		var cfiles := PreviewTrashHelper.find_all_custom_previews(map_p.get_basename())
		if not cfiles.is_empty():
			var ctexs: Array = []
			for cf in cfiles:
				var tex := PreviewTrashHelper.load_image_texture(cf, 1920, 1080)
				if tex != null:
					ctexs.append(tex)
			if not ctexs.is_empty():
				_det_shots = ctexs
				_det_shot_idx = 0
				_update_det_shot()
				return
	if not force and not dkey.is_empty():
		if PreviewTrashHelper.has_all_cached_shots(dkey):
			var full_s := PreviewTrashHelper.load_cached_shots(dkey)
			if not full_s.is_empty():
				_det_shots = full_s
				_det_shot_idx = 0
				_update_det_shot()
				return
		if PreviewTrashHelper.has_cached_thumb(dkey):
			_det_shots = PreviewTrashHelper.load_cached_thumb_shots(dkey)
			_det_shot_idx = 0
	if not can_render:
		if _det_shots.is_empty():
			_det_shot_note = I18nScript.t("Map unavailable")
		_update_det_shot()
		return
	if not force and _is_demo_map_heavy(map_p, dkey):
		if _det_shots.size() <= 1:
			_det_shot_note = I18nScript.t("Heavy map")
			if _det_btn_load_preview: _det_btn_load_preview.visible = true
		_update_det_shot()
		return
	_det_shot_note = I18nScript.t("Rendering 3D…")
	if _det_btn_load_preview: _det_btn_load_preview.visible = false
	if _det_preview_progress:
		_det_preview_progress.visible = true
		_det_preview_progress.value = 10.0
	_update_det_shot()
	if not is_inside_tree() or get_tree() == null:
		return
	await get_tree().process_frame
	if my_gen != _det_gen or not is_inside_tree():
		if _det_preview_progress: _det_preview_progress.visible = false
		return
	if force and not dkey.is_empty():
		PreviewTrashHelper.mark_render_skipped(dkey, false)
		PreviewTrashHelper.invalidate_cache_key(dkey)
	var req := {
		"path": map_p,
		"map_path": map_p,
		"map_name": str(m.get("map_name", "")),
		"map_type": "freeze" if _is_demo_freeze(m) else ("duel" if _is_demo_duel(m) else "football"),
		"content_sha": str(m.get("map_code", "")),
		"is_custom_map": bool(m.get("is_custom_map", false)),
		"demo_file_path": str(m.get("file_path", "")),
		"force_render": force,
	}
	var abort_cb := func() -> bool:
		return my_gen != _det_gen or not is_inside_tree()
	var prog_cb := func(p: float) -> void:
		if _det_preview_progress:
			_det_preview_progress.value = p
	var imgs := await PreviewTrashHelper.render_map_5_shots(self, req, dkey, abort_cb, prog_cb, false)
	if abort_cb.call():
		if _det_preview_progress: _det_preview_progress.visible = false
		return
	var out: Array = PreviewTrashHelper.load_cached_shots(dkey)
	if out.is_empty():
		for img in imgs:
			if img is Image and not (img as Image).is_empty():
				out.append(ImageTexture.create_from_image(img as Image))
	if _det_preview_progress:
		_det_preview_progress.value = 100.0
		_det_preview_progress.visible = false
	if not out.is_empty():
		_det_shots = out
		_det_shot_idx = 0
		_det_shot_note = ""
		notify_map_shots_ready(dkey)
	elif _det_shots.is_empty():
		_det_shot_note = I18nScript.t("Failed to render")
	_update_det_shot()

func _update_details_view() -> void:
	var in_trash := not _trash_detail_item.is_empty()
	if _btn_det_back:
		_btn_det_back.text = I18nScript.t("← BACK TO TRASH") if in_trash else I18nScript.t("← BACK TO REPLAYS")
	if _det_btn_hb:
		_det_btn_hb.visible = not in_trash
	if _det_trash_hb:
		_det_trash_hb.visible = in_trash
	if _det_codes_hb:
		for ch in _det_codes_hb.get_children():
			ch.queue_free()
	var m: Dictionary = _get_selected_demo()
	if m.is_empty():
		if _lbl_details_title: _lbl_details_title.text = I18nScript.t("Select a replay from the list")
		if _lbl_details_info: _lbl_details_info.text = ""
		if _btn_play: _btn_play.disabled = true
		if _btn_delete: _btn_delete.disabled = true
		if _stats_tree: _stats_tree.clear()
		_det_gen += 1
		_load_det_shots({}, _det_gen)
		return

	_btn_play.disabled = in_trash
	_btn_delete.disabled = in_trash

	_lbl_details_title.text = I18nScript.t("Match: %s (%s)") % [m.get("map_name", I18nScript.t("Map")), m.get("mode_name", "")]

	var b_sc: int = int(m.get("blue_score", 0))
	var o_sc: int = int(m.get("orange_score", 0))
	var win_team: String = str(m.get("winner", "draw"))
	var is_freeze: bool = _is_demo_freeze(m)
	var is_duel: bool = _is_demo_duel(m)
	var win_str: String = I18nScript.t("Blue wins!") if win_team == "blue" else (I18nScript.t("Orange wins!") if win_team == "orange" else I18nScript.t("Draw"))
	var score_summary: String = I18nScript.t("Blue %d : %d Orange (%s)") % [b_sc, o_sc, win_str]
	if is_freeze:
		var tb_f: float = float(m.get("hunter_time_blue", 0.0))
		var to_f: float = float(m.get("hunter_time_orange", 0.0))
		score_summary = I18nScript.t("Rounds: Blue %d : %d Orange (%s)") % [b_sc, o_sc, win_str]
		if tb_f > 0.0 or to_f > 0.0:
			score_summary += I18nScript.t(" • Hunt time: %.1fs / %.1fs") % [tb_f, to_f]
	elif is_duel:
		var w_name: String = str(m.get("winner_name", ""))
		var r_arr: Array = m.get("roster", []) if m.get("roster") is Array else []
		if w_name.is_empty() and win_team != "draw":
			for r_it in r_arr:
				if r_it is Dictionary and str(r_it.get("team", "")) == win_team:
					w_name = str(r_it.get("name", ""))
					break
		win_str = (I18nScript.t("Winner: %s!") % w_name) if not w_name.is_empty() else (I18nScript.t("Draw") if b_sc == o_sc else I18nScript.t("Finished"))
		if r_arr.size() >= 2 and r_arr[0] is Dictionary and r_arr[1] is Dictionary:
			var p0: Dictionary = r_arr[0]
			var p1: Dictionary = r_arr[1]
			var s0: int = int(p0.get("final_score", o_sc if str(p0.get("team", "")) == "orange" else b_sc))
			var s1: int = int(p1.get("final_score", o_sc if str(p1.get("team", "")) == "orange" else b_sc))
			score_summary = "%s (%d) vs %s (%d) • %s" % [str(p0.get("name", I18nScript.t("Player 1"))), s0, str(p1.get("name", I18nScript.t("Player 2"))), s1, win_str]
		else:
			score_summary = "%d : %d (%s)" % [max(b_sc, o_sc), min(b_sc, o_sc), win_str]

	var dur_s: int = int(m.get("duration_sec", 0))
	var total_players: int = int(m.get("humans_count", 1)) + int(m.get("bots_count", 0))
	if m.has("roster") and m["roster"] is Array and (m["roster"] as Array).size() > total_players:
		total_players = (m["roster"] as Array).size()
	if _lbl_details_date:
		_lbl_details_date.text = str(m.get("datetime", ""))
	var map_code_raw := str(m.get("map_code", ""))
	var map_aid_raw := str(m.get("map_author_id", ""))
	var map_code_fmt := AuthorCrypto.format_code(map_code_raw, 4, 8) if not map_code_raw.is_empty() else "—"
	var map_aid_fmt := AuthorCrypto.format_code(map_aid_raw) if not map_aid_raw.is_empty() else "—"
	if _det_codes_hb:
		var b_mc := _make_tile_pill_btn(I18nScript.t("Map code: %s") % map_code_fmt, (I18nScript.t("Copy map code (%s)") % map_code_fmt) if map_code_fmt != "—" else I18nScript.t("Map code unavailable"), "" if map_code_fmt == "—" else map_code_fmt, UI.TEXT_PRIMARY)
		b_mc.size_flags_horizontal = SIZE_EXPAND_FILL
		_det_codes_hb.add_child(b_mc)
		var b_ac := _make_tile_pill_btn(I18nScript.t("Author code: %s") % map_aid_fmt, (I18nScript.t("Copy author code (%s)") % map_aid_fmt) if map_aid_fmt != "—" else I18nScript.t("Author code unavailable"), "" if map_aid_fmt == "—" else map_aid_fmt, UI.TEXT_SECONDARY)
		b_ac.size_flags_horizontal = SIZE_EXPAND_FILL
		_det_codes_hb.add_child(b_ac)
	var net_mode: String = _get_demo_net_mode(m)
	var type_label: String = I18nScript.t("Online · Serious") if net_mode == "mp_serious" else (I18nScript.t("Online · Casual") if net_mode == "mp_casual" else I18nScript.t("Solo"))
	var rec_ctx: String = _get_demo_record_context(m)
	if rec_ctx == "workshop_flight":
		type_label += I18nScript.t(" · Training (workshop)")
	elif rec_ctx == "editor_test":
		type_label += I18nScript.t(" · Editor test")
	var extra_trash_line := ""
	if in_trash:
		extra_trash_line = I18nScript.t("\nIn trash • Days until deletion: %d") % int(_trash_detail_item.get("days_left", 7))
	_lbl_details_info.text = I18nScript.t("Type: %s\nResult: %s\nDuration: %02d:%02d • Players: %d\nMap code: %s • Author code: %s%s") % [
		type_label,
		score_summary,
		dur_s / 60, dur_s % 60,
		total_players,
		map_code_fmt,
		map_aid_fmt,
		extra_trash_line
	]

	_populate_stats_table(m, is_duel, is_freeze)
	_det_gen += 1
	_load_det_shots(m, _det_gen)

func _compute_demo_player_rows(m: Dictionary, is_duel: bool, is_freeze: bool = false) -> Array:
	var stats: Dictionary = {} # pid -> dict
	var roster: Array = m.get("roster", []) if m.get("roster") is Array else []
	for r_it in roster:
		if not (r_it is Dictionary):
			continue
		var pid: int = int(r_it.get("pid", 0))
		stats[pid] = {
			"name": (I18nScript.t("[BOT] ") if bool(r_it.get("is_bot", false)) else "") + str(r_it.get("name", I18nScript.t("Player"))),
			"team": str(r_it.get("team", "blue")),
			"author_id": str(r_it.get("author_id", "")),
			"score": int(r_it.get("final_score", 0)),
			"goals": 0,
			"passes": 0,
			"steals": 0,
			"kills": 0,
			"deaths": int(r_it.get("deaths", 0)) if is_freeze else 0,
			"swaps": 0,
			"freezes": int(r_it.get("freezes", 0)),
			"unfreezes": int(r_it.get("unfreezes", 0)),
		}

	var events: Array = m.get("events", []) if m.get("events") is Array else []
	var has_freeze_events: bool = false
	var ev_deaths_by_pid: Dictionary = {}
	for ev in events:
		if not (ev is Dictionary):
			continue
		var t := str(ev.get("type", ""))
		var actor := int(ev.get("actor", -1))
		var target := int(ev.get("target", -1))
		if actor >= 0 and not stats.has(actor):
			stats[actor] = {"name": I18nScript.t("Player #%d") % actor, "team": "blue", "author_id": "", "score": 0, "goals": 0, "passes": 0, "steals": 0, "kills": 0, "deaths": 0, "swaps": 0, "freezes": 0, "unfreezes": 0}
		match t:
			"goal":
				if stats.has(actor):
					if is_duel:
						stats[actor]["kills"] += 1
					else:
						stats[actor]["goals"] += 1
			"pass":
				if stats.has(actor): stats[actor]["passes"] += 1
			"steal":
				if stats.has(actor): stats[actor]["steals"] += 1
			"kill":
				if stats.has(actor): stats[actor]["kills"] += 1
				if target >= 0 and stats.has(target):
					if is_freeze:
						ev_deaths_by_pid[target] = int(ev_deaths_by_pid.get(target, 0)) + 1
					else:
						stats[target]["deaths"] += 1
			"death", "crash":
				if stats.has(actor):
					if is_freeze:
						ev_deaths_by_pid[actor] = int(ev_deaths_by_pid.get(actor, 0)) + 1
					else:
						stats[actor]["deaths"] += 1
			"role_swap":
				if stats.has(actor): stats[actor]["swaps"] += 1
			"freeze":
				if not has_freeze_events:
					has_freeze_events = true
					for k_pid in stats.keys():
						stats[k_pid]["freezes"] = 0
						stats[k_pid]["unfreezes"] = 0
				if stats.has(actor): stats[actor]["freezes"] += 1
			"unfreeze":
				if not has_freeze_events:
					has_freeze_events = true
					for k_pid in stats.keys():
						stats[k_pid]["freezes"] = 0
						stats[k_pid]["unfreezes"] = 0
				if stats.has(actor): stats[actor]["unfreezes"] += 1

	if is_freeze:
		for k_pid in stats.keys():
			var st_item: Dictionary = stats[k_pid]
			if ev_deaths_by_pid.has(k_pid):
				st_item["deaths"] = maxi(int(st_item["deaths"]), int(ev_deaths_by_pid[k_pid]))
			st_item["score"] = int(st_item["freezes"]) * 100 + int(st_item["unfreezes"]) * 75

	var rows: Array = stats.values()
	if is_freeze:
		rows.sort_custom(func(a, b): return int(a["score"]) > int(b["score"]))
	elif is_duel:
		rows.sort_custom(func(a, b): return int(a["score"]) > int(b["score"]))
	else:
		rows.sort_custom(func(a, b): return (int(a["goals"]) * 3 + int(a["kills"])) > (int(b["goals"]) * 3 + int(b["kills"])))
	return rows

func _populate_stats_table(m: Dictionary, is_duel: bool, is_freeze: bool = false) -> void:
	if not _stats_tree:
		return
	_stats_tree.clear()
	var root := _stats_tree.create_item()
	var rows := _compute_demo_player_rows(m, is_duel, is_freeze)
	if is_freeze:
		_stats_tree.columns = 6
		var heads := [I18nScript.t("Player"), I18nScript.t("Team"), I18nScript.t("Freezes"), I18nScript.t("Unfreezes"), I18nScript.t("Deaths"), I18nScript.t("Points")]
		for c in range(6):
			_stats_tree.set_column_title(c, heads[c])
			_stats_tree.set_column_expand(c, c == 0)
			if c > 0:
				_stats_tree.set_column_custom_minimum_width(c, 88)
		for st in rows:
			var it := _stats_tree.create_item(root)
			it.set_text(0, str(st["name"]))
			var p_aid := str(st.get("author_id", ""))
			if not p_aid.is_empty():
				it.set_tooltip_text(0, I18nScript.t("Player code: %s") % AuthorCrypto.format_code(p_aid))
			it.set_text(1, I18nScript.t("Blue") if str(st["team"]) == "blue" else I18nScript.t("Orange"))
			it.set_text(2, str(st["freezes"]))
			it.set_text(3, str(st["unfreezes"]))
			it.set_text(4, str(st["deaths"]))
			it.set_text(5, str(st["score"]))
	elif is_duel:
		_stats_tree.columns = 5
		var heads := [I18nScript.t("Player"), I18nScript.t("Points"), I18nScript.t("Captures"), I18nScript.t("Deaths"), I18nScript.t("Role swaps")]
		for c in range(5):
			_stats_tree.set_column_title(c, heads[c])
			_stats_tree.set_column_expand(c, c == 0)
			if c > 0:
				_stats_tree.set_column_custom_minimum_width(c, 95)
		for st in rows:
			var it := _stats_tree.create_item(root)
			it.set_text(0, str(st["name"]))
			var p_aid := str(st.get("author_id", ""))
			if not p_aid.is_empty():
				it.set_tooltip_text(0, I18nScript.t("Player code: %s") % AuthorCrypto.format_code(p_aid))
			it.set_text(1, str(st["score"]))
			it.set_text(2, str(st["kills"]))
			it.set_text(3, str(st["deaths"]))
			it.set_text(4, str(st["swaps"]))
	else:
		_stats_tree.columns = 7
		var heads := [I18nScript.t("Player"), I18nScript.t("Team"), I18nScript.t("Goals"), I18nScript.t("Assists"), I18nScript.t("Steals"), I18nScript.t("Kills"), I18nScript.t("Deaths")]
		for c in range(7):
			_stats_tree.set_column_title(c, heads[c])
			_stats_tree.set_column_expand(c, c == 0)
			if c > 0:
				_stats_tree.set_column_custom_minimum_width(c, 82)
		for st in rows:
			var it := _stats_tree.create_item(root)
			it.set_text(0, str(st["name"]))
			var p_aid := str(st.get("author_id", ""))
			if not p_aid.is_empty():
				it.set_tooltip_text(0, I18nScript.t("Player code: %s") % AuthorCrypto.format_code(p_aid))
			it.set_text(1, I18nScript.t("Blue") if str(st["team"]) == "blue" else I18nScript.t("Orange"))
			it.set_text(2, str(st["goals"]))
			it.set_text(3, str(st["passes"]))
			it.set_text(4, str(st["steals"]))
			it.set_text(5, str(st["kills"]))
			it.set_text(6, str(st["deaths"]))

func _on_play_pressed() -> void:
	var m: Dictionary = _get_selected_demo()
	if m.is_empty():
		return
	var path: String = str(m.get("file_path", ""))
	if path != "":
		play_demo_requested.emit(path)

func _on_sticks_pressed() -> void:
	var m: Dictionary = _get_selected_demo()
	if m.is_empty():
		return
	var path: String = str(m.get("file_path", ""))
	if path == "":
		return
	_stick_modal_demo_path = path
	_ensure_stick_modal()
	var ss: Node = get_node_or_null("/root/SettingsService")
	var my_name: String = str(ss.get("player_name")) if (ss != null and "player_name" in ss) else ""
	var res: Dictionary = DemoFormatScript.extract_stick_heatmap(path, -1, 64, my_name)
	if _stick_modal_player_sel != null:
		_stick_modal_player_sel.clear()
		var players: Array = res.get("players", [])
		var chosen_pid: int = int(res.get("player_pid", -1))
		var sel_idx: int = 0
		for i in range(players.size()):
			var p: Dictionary = players[i]
			var pid: int = int(p.get("pid", -1))
			var pname: String = str(p.get("name", I18nScript.t("Pilot %d") % pid))
			if bool(p.get("bot", false)):
				pname += I18nScript.t(" [Bot]")
			_stick_modal_player_sel.add_item(pname, i)
			_stick_modal_player_sel.set_item_metadata(i, pid)
			if pid == chosen_pid:
				sel_idx = i
		_stick_modal_player_sel.visible = players.size() > 1
		if _stick_modal_player_sel.item_count > 0:
			_stick_modal_player_sel.select(sel_idx)
	_apply_demo_stick_result(res, str(m.get("map_name", I18nScript.t("Replay"))))
	_stick_modal.visible = true

func _apply_demo_stick_result(res: Dictionary, map_name: String) -> void:
	if not bool(res.get("ok", false)):
		if _stick_modal_title != null:
			_stick_modal_title.text = I18nScript.t("ERROR: %s") % str(res.get("err", I18nScript.t("Failed to read replay")))
		if _stick_modal_view != null:
			_stick_modal_view.set_heatmaps([], [])
		return
	var dur_s: int = maxi(0, int(roundf(float(res.get("duration_sec", 0.0)))))
	var pname: String = str(res.get("player_name", ""))
	if _stick_modal_title != null:
		var p_part: String = (" • " + pname) if not pname.is_empty() else ""
		_stick_modal_title.text = I18nScript.t("REPLAY STICKS • %s%s (%d:%02d)") % [map_name, p_part, dur_s / 60, dur_s % 60]
	if _stick_modal_view != null:
		_stick_modal_view.set_heatmaps(res.get("left", []), res.get("right", []), float(res.get("tick_rate", 60.0)))

func _ensure_stick_modal() -> void:
	if _stick_modal != null:
		return
	_stick_modal = Control.new()
	_stick_modal.set_anchors_preset(PRESET_FULL_RECT)
	_stick_modal.visible = false
	add_child(_stick_modal)

	var dim := ColorRect.new()
	dim.set_anchors_preset(PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.0, 0.0, 0.72)
	_stick_modal.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(PRESET_FULL_RECT)
	_stick_modal.add_child(center)

	var win := PanelContainer.new()
	win.theme_type_variation = &"PanelWindow"
	win.custom_minimum_size = Vector2(900, 560)
	center.add_child(win)

	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_left", UI.SPACE_24)
	mg.add_theme_constant_override("margin_right", UI.SPACE_24)
	mg.add_theme_constant_override("margin_top", UI.SPACE_16)
	mg.add_theme_constant_override("margin_bottom", UI.SPACE_16)
	win.add_child(mg)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", UI.SPACE_16)
	mg.add_child(vb)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", UI.SPACE_16)
	vb.add_child(hdr)

	_stick_modal_title = Label.new()
	_stick_modal_title.text = I18nScript.t("REPLAY STICKS")
	_stick_modal_title.theme_type_variation = &"LabelBody"
	_stick_modal_title.size_flags_horizontal = SIZE_EXPAND_FILL
	hdr.add_child(_stick_modal_title)

	_stick_modal_player_sel = OptionButton.new()
	_stick_modal_player_sel.custom_minimum_size = Vector2(200, 32)
	_stick_modal_player_sel.item_selected.connect(func(idx: int) -> void:
		if _stick_modal_demo_path == "" or _stick_modal_player_sel == null:
			return
		var pid: int = int(_stick_modal_player_sel.get_item_metadata(idx))
		var res: Dictionary = DemoFormatScript.extract_stick_heatmap(_stick_modal_demo_path, pid, 64)
		var m: Dictionary = _get_selected_demo()
		_apply_demo_stick_result(res, str(m.get("map_name", I18nScript.t("Replay"))))
	)
	hdr.add_child(_stick_modal_player_sel)

	var close_btn := AcidMenuButton.new()
	close_btn.variant = AcidMenuButton.VariantKind.SECONDARY
	close_btn.text = I18nScript.t("CLOSE")
	close_btn.pressed.connect(func() -> void:
		if _stick_modal != null:
			_stick_modal.visible = false
	)
	hdr.add_child(close_btn)

	_stick_modal_view = StickHeatmapScript.new()
	_stick_modal_view.size_flags_vertical = SIZE_EXPAND_FILL
	_stick_modal_view.set_period_selector_visible(false)
	vb.add_child(_stick_modal_view)

func _on_delete_pressed() -> void:
	var m: Dictionary = _get_selected_demo()
	if m.is_empty():
		return
	_pending_delete_path = str(m.get("file_path", ""))
	if _pending_delete_path == "":
		return
	_pending_delete_mode = "trash"
	var map_name: String = str(m.get("map_name", I18nScript.t("match")))
	var date_str: String = str(m.get("datetime", ""))
	if _confirm_dialog:
		var msg := I18nScript.t("Move match recording to trash?\n(It will be automatically deleted after 7 days)\n\nMap: %s\nDate: %s") % [map_name, date_str]
		_confirm_dialog.open(I18nScript.t("MOVE TO TRASH"), msg, I18nScript.t("MOVE TO TRASH"))

func _remove_demo_from_ui(fpath: String) -> void:
	_session_meta_cache.erase(fpath)
	DemoFormatScript.remove_cached_demo_metadata(fpath)
	_demo_by_path.erase(fpath)
	_selected_paths.erase(fpath)
	_thumb_queued_paths.erase(fpath)
	_tile_sig_by_path.erase(fpath)
	var tile := _tile_by_path.get(fpath) as Node
	if is_instance_valid(tile):
		tile.queue_free()
	_tile_by_path.erase(fpath)
	for i in range(_demos_data.size() - 1, -1, -1):
		if str((_demos_data[i] as Dictionary).get("file_path", "")) == fpath:
			_demos_data.remove_at(i)
	if _selected_path == fpath:
		_selected_path = ""
		_selected_idx = -1
		_update_details_view()

func _build_demo_trash_extra(m: Dictionary) -> Dictionary:
	return {
		"map_code": str(m.get("map_code", "")),
		"map_author_id": str(m.get("map_author_id", "")),
		"map_name": str(m.get("map_name", "")),
		"mode_name": str(m.get("mode_name", "")),
		"is_duel": _is_demo_duel(m),
		"is_freeze_tag": _is_demo_freeze(m),
		"blue_score": int(m.get("blue_score", 0)),
		"orange_score": int(m.get("orange_score", 0)),
		"winner": str(m.get("winner", "draw")),
		"winner_name": str(m.get("winner_name", "")),
		"duration_sec": int(m.get("duration_sec", 0)),
		"datetime": str(m.get("datetime", "")),
		"is_custom_map": bool(m.get("is_custom_map", false)),
		"map_path": str(m.get("map_path", "")),
	}

func _open_trash_demo_detail(it: Dictionary) -> void:
	var trash_path := PreviewTrashHelper.trash_item_file_path("demos", it)
	var m := {}
	if not trash_path.is_empty() and FileAccess.file_exists(trash_path):
		m = DemoFormatScript.read_demo_metadata(trash_path)
	var extra: Dictionary = it.get("extra", {}) if it.get("extra", {}) is Dictionary else {}
	if m.is_empty():
		m = extra.duplicate(true)
		m["file_path"] = trash_path
		if str(m.get("map_name", "")).is_empty():
			m["map_name"] = str(it.get("name", I18nScript.t("Replay")))
		if str(m.get("mode_name", "")).is_empty():
			m["mode_name"] = I18nScript.t("Freeze") if bool(extra.get("is_freeze_tag", false)) else (I18nScript.t("Duel") if bool(extra.get("is_duel", false)) else I18nScript.t("Football"))
	else:
		for k in ["map_code", "map_author_id", "map_name", "map_path"]:
			if str(m.get(k, "")).is_empty() and not str(extra.get(k, "")).is_empty():
				m[k] = extra[k]
	_trash_detail_item = it.duplicate(true)
	_trash_detail_meta = m
	_selected_path = ""
	_selected_idx = -1
	_switch_view("detail")
	_update_details_view()

func _on_det_restore_pressed() -> void:
	if _trash_detail_item.is_empty():
		return
	var tid := str(_trash_detail_item.get("id", ""))
	if tid.is_empty():
		return
	if PreviewTrashHelper.restore_from_trash("demos", tid):
		_trash_detail_item = {}
		_trash_detail_meta = {}
		_update_trash_button()
		_switch_view("trash")
		refresh_demos()

func _on_det_delete_forever_pressed() -> void:
	if _trash_detail_item.is_empty():
		return
	var tid := str(_trash_detail_item.get("id", ""))
	if tid.is_empty():
		return
	_pending_delete_mode = "forever"
	_pending_forever_id = tid
	if _confirm_dialog:
		_confirm_dialog.open(I18nScript.t("DELETE FOREVER"), I18nScript.t("Permanently delete replay \"%s\"? This cannot be undone.") % str(_trash_detail_item.get("name", "")), I18nScript.t("DELETE"))

func _on_delete_confirmed() -> void:
	if _pending_delete_mode == "forever" and not _pending_forever_id.is_empty():
		PreviewTrashHelper.delete_forever("demos", _pending_forever_id)
		var was_viewing_deleted := not _trash_detail_item.is_empty() and str(_trash_detail_item.get("id", "")) == _pending_forever_id
		_pending_forever_id = ""
		if was_viewing_deleted:
			_trash_detail_item = {}
			_trash_detail_meta = {}
			_switch_view("trash")
		else:
			_refresh_trash_view()
		_update_trash_button()
		return
	if _pending_delete_path != "" and FileAccess.file_exists(_pending_delete_path):
		var m: Dictionary = _demo_by_path.get(_pending_delete_path, _get_selected_demo())
		var disp := "%s (%s)" % [str(m.get("map_name", I18nScript.t("Replay"))), str(m.get("datetime", ""))]
		var extra := _build_demo_trash_extra(m)
		var target_path := _pending_delete_path
		PreviewTrashHelper.move_to_trash("demos", target_path, disp, extra)
		_pending_delete_path = ""
		_remove_demo_from_ui(target_path)
		DemoFormatScript.flush_meta_index()
		_last_dir_sig = ""
		_update_trash_button()
		_switch_view("catalog")
		_apply_filters_and_render()

func _move_selected_to_trash() -> void:
	if _selected_paths.is_empty():
		return
	var moved_paths: Array[String] = []
	for p in _selected_paths.keys():
		var m: Dictionary = _selected_paths[p]
		var disp := "%s (%s)" % [str(m.get("map_name", I18nScript.t("Replay"))), str(m.get("datetime", ""))]
		var extra := _build_demo_trash_extra(m)
		if PreviewTrashHelper.move_to_trash("demos", p, disp, extra):
			moved_paths.append(str(p))
	for p in moved_paths:
		_remove_demo_from_ui(p)
	_selected_paths.clear()
	_select_mode = false
	_update_bulk_ui()
	_update_trash_button()
	if not moved_paths.is_empty():
		DemoFormatScript.flush_meta_index()
		_last_dir_sig = ""
		_apply_filters_and_render()

func _refresh_trash_view() -> void:
	if not _trash_list_vb:
		return
	for ch in _trash_list_vb.get_children():
		ch.queue_free()
	var items := PreviewTrashHelper.list_trash("demos")
	if _trash_empty_lbl:
		_trash_empty_lbl.visible = items.is_empty()
	for it in items:
		var tid := str(it.get("id", ""))
		var extra: Dictionary = it.get("extra", {}) if it.get("extra", {}) is Dictionary else {}
		var is_freeze := bool(extra.get("is_freeze_tag", false)) or str(extra.get("mode_name", "")).to_lower().find("freeze") >= 0 or str(extra.get("mode_name", "")).to_lower().find("замороз") >= 0
		var is_duel := (not is_freeze) and (bool(extra.get("is_duel", false)) or str(extra.get("mode_name", "")).to_lower().find("duel") >= 0 or str(extra.get("mode_name", "")).to_lower().find("дуэл") >= 0)
		var mcode_raw := str(extra.get("map_code", ""))
		var maid_raw := str(extra.get("map_author_id", ""))
		var mpath_ex := str(extra.get("map_path", ""))
		var dkey := _disk_key_for_demo(extra, mpath_ex)

		var card := PanelContainer.new()
		card.mouse_filter = Control.MOUSE_FILTER_STOP
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.tooltip_text = I18nScript.t("Click to open full replay preview")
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
				_open_trash_demo_detail(it_copy)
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
		thumb_tr.set_anchors_preset(PRESET_FULL_RECT)
		thumb_tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		thumb_tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var cached_th: Texture2D = PreviewTrashHelper.load_cached_thumb(dkey, 0) if not dkey.is_empty() else null
		if cached_th != null:
			thumb_tr.texture = cached_th
		else:
			thumb_tr.texture = UIIcons.get_map_mode_badge_texture("freeze" if is_freeze else ("duel" if is_duel else "football"))
		thumb_wrap.add_child(thumb_tr)

		var vb := VBoxContainer.new()
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.size_flags_horizontal = SIZE_EXPAND_FILL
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
		mode_ic.texture = UIIcons.get_map_mode_badge_texture("freeze" if is_freeze else ("duel" if is_duel else "football"))
		top_line.add_child(mode_ic)

		var nm := Label.new()
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nm.text = str(it.get("name", I18nScript.t("Replay")))
		nm.theme_type_variation = &"LabelHudCaption"
		nm.size_flags_horizontal = SIZE_EXPAND_FILL
		nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		top_line.add_child(nm)

		if extra.has("blue_score") or extra.has("orange_score"):
			var sc_lbl := Label.new()
			sc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var b_s := int(extra.get("blue_score", 0))
			var o_s := int(extra.get("orange_score", 0))
			var d_s := int(extra.get("duration_sec", 0))
			var mode_txt := str(extra.get("mode_name", I18nScript.t("Freeze") if is_freeze else (I18nScript.t("Duel") if is_duel else I18nScript.t("Football"))))
			sc_lbl.text = "%s • %d:%d • %02d:%02d" % [mode_txt, b_s, o_s, d_s / 60, d_s % 60]
			sc_lbl.theme_type_variation = &"LabelCaption"
			sc_lbl.add_theme_color_override("font_color", FREEZE_COLOR if is_freeze else (DUEL_COLOR if is_duel else BLUE_TEAM_COLOR))
			top_line.add_child(sc_lbl)

		var sub_parts := PackedStringArray()
		if not mcode_raw.is_empty():
			sub_parts.append(I18nScript.t("Map code: %s") % AuthorCrypto.format_code(mcode_raw, 4, 8))
		if not maid_raw.is_empty():
			sub_parts.append(I18nScript.t("Author code: %s") % AuthorCrypto.format_code(maid_raw))
		sub_parts.append(I18nScript.t("Days until deletion: %d") % int(it.get("days_left", 7)))
		sub_parts.append(I18nScript.t("Click for preview"))

		var info := Label.new()
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.text = " • ".join(sub_parts)
		info.theme_type_variation = &"LabelCaption"
		info.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		vb.add_child(info)

		var b_rest := Button.new()
		b_rest.theme_type_variation = &"ButtonSecondary"
		b_rest.text = I18nScript.t("RESTORE")
		UIIcons.set_button_icon(b_rest, "recycle", 16)
		b_rest.custom_minimum_size = Vector2(170, UI.MIN_CLICK_H)
		b_rest.pressed.connect(func():
			if PreviewTrashHelper.restore_from_trash("demos", tid):
				_refresh_trash_view()
				_update_trash_button()
				refresh_demos()
		)
		hb.add_child(b_rest)
		var b_del := Button.new()
		b_del.theme_type_variation = &"ButtonDanger"
		b_del.text = I18nScript.t("DELETE FOREVER")
		UIIcons.set_button_icon(b_del, "fire", 16)
		b_del.custom_minimum_size = Vector2(190, UI.MIN_CLICK_H)
		b_del.pressed.connect(func():
			_pending_delete_mode = "forever"
			_pending_forever_id = tid
			if _confirm_dialog:
				_confirm_dialog.open(I18nScript.t("DELETE FOREVER"), I18nScript.t("Permanently delete replay \"%s\"? This cannot be undone.") % str(it.get("name", "")), I18nScript.t("DELETE"))
		)
		hb.add_child(b_del)

func _set_autorec_popover_open(open: bool) -> void:
	if _autorec_popover == null or not is_instance_valid(_autorec_popover):
		return
	if open:
		_sync_demo_record_ui()
		if _stack_ctrl and _autorec_popover.get_parent() == _stack_ctrl:
			_stack_ctrl.move_child(_autorec_popover, _stack_ctrl.get_child_count() - 1)
			var stack_w: float = _stack_ctrl.size.x
			if stack_w <= 10.0:
				stack_w = 1280.0
			var pop_w: float = clampf(stack_w - 16.0, 360.0, 540.0)
			_autorec_popover.size = Vector2(pop_w, 0.0)
			_autorec_popover.position = Vector2(maxf(8.0, stack_w - pop_w), float(UI.MIN_CLICK_H + 10))
		_autorec_popover.visible = true
	else:
		_autorec_popover.visible = false


func _sync_demo_record_ui() -> void:
	var ss = _get_settings()
	if ss == null:
		return
	if _chk_record and is_instance_valid(_chk_record):
		_chk_record.set_pressed_no_signal(ss.demos_enabled)
	for item in _demo_filter_chks:
		var f_chk: CheckBox = item["chk"]
		if is_instance_valid(f_chk):
			f_chk.set_pressed_no_signal(bool(ss.get(str(item["prop"]))))
			f_chk.disabled = not ss.demos_enabled
	if _btn_autorec and is_instance_valid(_btn_autorec):
		var active_cnt: int = ss.get_demo_record_active_count() if ss.has_method("get_demo_record_active_count") else 0
		var is_on: bool = bool(ss.demos_enabled) and active_cnt > 0
		_btn_autorec.text = (I18nScript.t("● AUTO-REC: ON (%d/8)") % active_cnt) if is_on else I18nScript.t("○ AUTO-REC: OFF")
		_style_filter_chip_btn(_btn_autorec, is_on, UI.ACCENT_PRIMARY)


func _on_change_folder_pressed() -> void:
	if _file_dialog:
		_file_dialog.popup_centered(Vector2i(700, 500))

func _on_dir_selected(dir_path: String) -> void:
	var ss = _get_settings()
	if ss:
		ss.demos_dir = dir_path
		ss.save_settings()
	refresh_demos()

func _exit_tree() -> void:
	var ss = _get_settings()
	if ss and ss.has_signal("demo_record_settings_changed") and ss.demo_record_settings_changed.is_connected(_sync_demo_record_ui):
		ss.demo_record_settings_changed.disconnect(_sync_demo_record_ui)
	_load_gen += 1
	_render_gen += 1
	_det_gen += 1
	_thumb_worker_gen += 1
	_thumb_worker_running = false
	_thumb_queue.clear()

func _get_settings() -> Node:
	if is_inside_tree() and get_tree() and get_tree().root.has_node("SettingsService"):
		return get_tree().root.get_node("SettingsService")
	return null
