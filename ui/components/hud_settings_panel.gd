class_name HudSettingsPanel
extends HBoxContainer

## Интерактивный редактор раскладки и прозрачности HUD в стиле Acid Volt.

const MinimapHudScript := preload("res://scripts/ui/minimap_hud.gd")
const ConfirmDialogScene := preload("res://ui/components/confirm_dialog.tscn")
const CollapsibleSectionScript := preload("res://ui/components/collapsible_section.gd")
const GameRulesScript := preload("res://autoload/game_rules.gd")
const UITheme := preload("res://ui/theme/ui_theme.tres")
const I18nScript := preload("res://scripts/core/i18n.gd")

const VIRTUAL_W: float = 1920.0
const VIRTUAL_H: float = 1080.0
const SNAP_THRESHOLD_PX: float = 8.0
const SAVE_DEBOUNCE_SEC: float = 0.25

var _vp_w: float = VIRTUAL_W
var _vp_h: float = VIRTUAL_H

const WIDGET_LABELS: Dictionary = {
	"hp": "Health Bar (HP)",
	"sticks": "Stick Indicators",
	"speed": "Speedometer",
	"football_score": "Football Scoreboard",
	"duel_self": "Duel: your score",
	"duel_opp": "Duel: enemy score",
	"duel_timer": "Duel: timer",
	"duel_bounty": "Duel: bounty",
	"duel_slowdown": "Duel: slowdown bar",
	"chat": "Chat",
	"killfeed": "Event Feed (KillFeed)",
}
const EXTRA_WIDGET_LABELS: Dictionary = {
	"minimap": "Minimap (Freeze Tag)",
}
const WIDGET_ORDER: Array[String] = ["hp", "sticks", "speed", "football_score", "duel_self", "duel_opp", "duel_timer", "duel_bounty", "duel_slowdown", "chat", "killfeed"]
const COMMON_WIDGET_IDS: Array[String] = ["hp", "sticks", "speed", "chat", "killfeed"]
const PREVIEW_MODES: Array[Dictionary] = [
	{"id": "football", "label": "FOOTBALL"},
	{"id": "duel", "label": "DUEL"},
	{"id": "freeze", "label": "FREEZE TAG"},
	{"id": "all", "label": "ALL"},
]

var _ss: Node = null
var _updating_sliders: bool = false
var _preview_mode: String = "all"
var _mode_buttons: Dictionary = {}
var _active_widget_ids: Array[String] = []

var _sl_master: HSlider = null
var _lbl_master: Label = null
var _chk_snap: CheckBox = null
var _snap_enabled: bool = true

var _opt_widget: OptionButton = null
var _opt_active_widget: OptionButton = null
var _sl_w_scale: HSlider = null
var _lbl_w_scale: Label = null
var _sl_w_alpha: HSlider = null
var _lbl_w_alpha: Label = null
var _xy_section: CollapsibleSectionScript = null
var _sl_w_off_x: HSlider = null
var _lbl_w_off_x: Label = null
var _sl_w_off_y: HSlider = null
var _lbl_w_off_y: Label = null
var _btn_reset_widget: Button = null
var _btn_reset_all: Button = null
var _confirm_reset_dialog: AcidConfirmDialog = null

var _opt_mm_shape: OptionButton = null
var _opt_mm_rot: OptionButton = null
var _sl_mm_range: HSlider = null
var _lbl_mm_range: Label = null
var _pv_minimap: Control = null
var _pv_freeze_top: Control = null
var _selected_override_wid: String = ""

var _preview_clip: Control = null
var _virtual_hud: Control = null

var _pv_hp: Control = null
var _pv_sticks: Control = null
var _pv_speed: Control = null
var _pv_football: Control = null
var _pv_duel: Control = null
var _pv_duel_self: Control = null
var _pv_duel_opp: Control = null
var _pv_duel_timer: Control = null
var _pv_duel_bounty: Control = null
var _pv_duel_slowdown: Control = null
var _pv_chat: Control = null
var _pv_killfeed: Control = null
var _pv_base_pos: Dictionary = {}

enum DragMode { NONE, MOVE, RESIZE }
const HANDLE_VISUAL_SIZE: float = 10.0
const HANDLE_HIT_RADIUS: float = 11.0

var _pv_editor_overlay: Control = null
var _drag_mode: int = DragMode.NONE
var _drag_widget_id: String = ""
var _drag_handle: int = -1
var _drag_start_pos: Vector2 = Vector2.ZERO
var _drag_start_offset: Vector2 = Vector2.ZERO
var _drag_start_scale: float = 1.0
var _drag_opp_corner: Vector2 = Vector2.ZERO
var _drag_start_diag: Vector2 = Vector2.ONE
var _hover_widget_id: String = ""
var _hover_handle: int = -1
var _snap_guide_x: float = -1.0
var _snap_guide_y: float = -1.0
var _dirty_while_hidden: bool = false

var _save_debounce_timer: Timer = null
var _pending_save: bool = false
var _pending_save_wid: String = ""

func _init() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", UI.SPACE_16)

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ss = get_node_or_null("/root/SettingsService")
	_save_debounce_timer = Timer.new()
	_save_debounce_timer.name = "SaveDebounceTimer"
	_save_debounce_timer.one_shot = true
	_save_debounce_timer.wait_time = SAVE_DEBOUNCE_SEC
	_save_debounce_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_save_debounce_timer.timeout.connect(_flush_pending_save)
	add_child(_save_debounce_timer)
	_build_ui()
	if _ss:
		for sig_name in ["hud_visual_settings_changed", "hud_hp_settings_changed", "chat_settings_changed", "killfeed_settings_changed"]:
			if _ss.has_signal(sig_name) and not _ss.is_connected(sig_name, _on_external_settings_changed):
				_ss.connect(sig_name, _on_external_settings_changed)
	var vp: Viewport = get_viewport()
	if vp and not vp.size_changed.is_connected(_sync_virtual_viewport_size):
		vp.size_changed.connect(_sync_virtual_viewport_size)
	if not visibility_changed.is_connected(_on_visibility_changed):
		visibility_changed.connect(_on_visibility_changed)
	_apply_preview_mode_visuals()
	_sync_virtual_viewport_size()
	_sync_from_settings()

func _exit_tree() -> void:
	_flush_pending_save()
	if _ss:
		for sig_name in ["hud_visual_settings_changed", "hud_hp_settings_changed", "chat_settings_changed", "killfeed_settings_changed"]:
			if _ss.has_signal(sig_name) and _ss.is_connected(sig_name, _on_external_settings_changed):
				_ss.disconnect(sig_name, _on_external_settings_changed)
	var vp: Viewport = get_viewport()
	if vp and vp.size_changed.is_connected(_sync_virtual_viewport_size):
		vp.size_changed.disconnect(_sync_virtual_viewport_size)

func _on_visibility_changed() -> void:
	if is_visible_in_tree():
		if _dirty_while_hidden:
			_dirty_while_hidden = false
			_sync_virtual_viewport_size()
			_sync_from_settings()
		else:
			call_deferred("_sync_virtual_viewport_size")
			call_deferred("_update_virtual_scale")
	else:
		_flush_pending_save()

func _on_external_settings_changed() -> void:
	if _updating_sliders:
		return
	if not is_visible_in_tree():
		_dirty_while_hidden = true
		return
	_sync_from_settings()

func _build_ui() -> void:
	var left_scroll := ScrollContainer.new()
	left_scroll.name = "InspectorScroll"
	left_scroll.custom_minimum_size = Vector2(336.0, 0.0)
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(left_scroll)

	var left_vb := VBoxContainer.new()
	left_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vb.add_theme_constant_override("separation", UI.SPACE_16)
	left_scroll.add_child(left_vb)

	# Карточка 1: Базовое
	var c_base: Dictionary = _make_inspector_card(I18nScript.t("BASIC"))
	left_vb.add_child(c_base["card"])
	var card_base: VBoxContainer = c_base["vbox"]

	var r_master := _make_slider_row(I18nScript.t("Master HUD Opacity"), 0.10, 1.0, 0.05)
	_sl_master = r_master["slider"]
	_lbl_master = r_master["val"]
	_sl_master.value_changed.connect(_on_master_alpha_changed)
	_sl_master.drag_ended.connect(_on_slider_drag_ended)
	card_base.add_child(r_master["row"])

	var preset_cap := Label.new()
	preset_cap.text = I18nScript.t("Quick layout presets")
	preset_cap.add_theme_font_size_override("font_size", 13)
	preset_cap.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	card_base.add_child(preset_cap)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", UI.SPACE_8)
	for p_def in [
		{"id": "standard", "label": "Standard"},
		{"id": "compact", "label": "Compact"},
		{"id": "minimal", "label": "Minimal"},
	]:
		var pid: String = str(p_def["id"])
		var pbtn := Button.new()
		pbtn.name = "PresetBtn_%s" % pid
		pbtn.text = I18nScript.t(str(p_def["label"]))
		pbtn.theme_type_variation = &"ButtonSecondary"
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.custom_minimum_size = Vector2(0.0, UI.MIN_CLICK_H)
		pbtn.add_theme_font_size_override("font_size", 14)
		pbtn.pressed.connect(func() -> void: apply_preset(pid))
		preset_row.add_child(pbtn)
	card_base.add_child(preset_row)

	_chk_snap = CheckBox.new()
	_chk_snap.name = "SnapToggle"
	_chk_snap.text = " " + I18nScript.t("Magnetic snap 8 px (Alt — off)")
	_chk_snap.button_pressed = _snap_enabled
	_chk_snap.custom_minimum_size = Vector2(0.0, UI.MIN_CLICK_H)
	_chk_snap.add_theme_font_size_override("font_size", 13)
	_chk_snap.toggled.connect(func(v: bool) -> void:
		_snap_enabled = v
		if not v:
			_snap_guide_x = -1.0
			_snap_guide_y = -1.0
			if _pv_editor_overlay and is_instance_valid(_pv_editor_overlay):
				_pv_editor_overlay.queue_redraw()
	)
	card_base.add_child(_chk_snap)

	_btn_reset_all = Button.new()
	_btn_reset_all.name = "BtnResetAllHud"
	_btn_reset_all.text = I18nScript.t("Reset All HUD")
	_btn_reset_all.theme_type_variation = &"ButtonDanger"
	_btn_reset_all.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_reset_all.custom_minimum_size = Vector2(0.0, UI.MIN_CLICK_H)
	_btn_reset_all.add_theme_font_size_override("font_size", 15)
	_btn_reset_all.pressed.connect(_on_reset_all_pressed)
	card_base.add_child(_btn_reset_all)

	# Карточка 2: Выбранный элемент
	var c_elem: Dictionary = _make_inspector_card(I18nScript.t("SELECTED ELEMENT"))
	left_vb.add_child(c_elem["card"])
	var card_elem: VBoxContainer = c_elem["vbox"]

	# Скрытый совместимый OptionButton (ровно 11 элементов для тестов)
	_opt_widget = OptionButton.new()
	_opt_widget.visible = false
	for i in range(WIDGET_ORDER.size()):
		var wid: String = WIDGET_ORDER[i]
		_opt_widget.add_item(I18nScript.t(str(WIDGET_LABELS.get(wid, wid))), i)
	_opt_widget.item_selected.connect(_on_widget_selected)
	card_elem.add_child(_opt_widget)

	_opt_active_widget = OptionButton.new()
	_opt_active_widget.name = "ActiveWidgetOption"
	_opt_active_widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_opt_active_widget.custom_minimum_size = Vector2(0.0, UI.MIN_CLICK_H)
	_opt_active_widget.item_selected.connect(_on_active_widget_selected)
	card_elem.add_child(_opt_active_widget)
	_rebuild_active_widget_list()

	var r_w_sc := _make_slider_row(I18nScript.t("Element Scale"), 0.50, 2.00, 0.01)
	_sl_w_scale = r_w_sc["slider"]
	_lbl_w_scale = r_w_sc["val"]
	_sl_w_scale.value_changed.connect(_on_widget_scale_changed)
	_sl_w_scale.drag_ended.connect(_on_slider_drag_ended)
	card_elem.add_child(r_w_sc["row"])

	var r_w_al := _make_slider_row(I18nScript.t("Element Opacity"), 0.10, 1.00, 0.05)
	_sl_w_alpha = r_w_al["slider"]
	_lbl_w_alpha = r_w_al["val"]
	_sl_w_alpha.value_changed.connect(_on_widget_alpha_changed)
	_sl_w_alpha.drag_ended.connect(_on_slider_drag_ended)
	card_elem.add_child(r_w_al["row"])

	_xy_section = CollapsibleSectionScript.new()
	_xy_section.name = "ExactOffsetSection"
	_xy_section.title_text = I18nScript.t("EXACT POSITION X / Y")
	_xy_section.expanded = false
	card_elem.add_child(_xy_section)

	var xy_body: VBoxContainer = _xy_section.get_content_container()
	var r_w_ox := _make_slider_row(I18nScript.t("Offset X (px)"), -960.0, 960.0, 1.0)
	_sl_w_off_x = r_w_ox["slider"]
	_lbl_w_off_x = r_w_ox["val"]
	_sl_w_off_x.value_changed.connect(_on_widget_offset_changed)
	_sl_w_off_x.drag_ended.connect(_on_slider_drag_ended)
	xy_body.add_child(r_w_ox["row"])

	var r_w_oy := _make_slider_row(I18nScript.t("Offset Y (px)"), -540.0, 540.0, 1.0)
	_sl_w_off_y = r_w_oy["slider"]
	_lbl_w_off_y = r_w_oy["val"]
	_sl_w_off_y.value_changed.connect(_on_widget_offset_changed)
	_sl_w_off_y.drag_ended.connect(_on_slider_drag_ended)
	xy_body.add_child(r_w_oy["row"])

	_btn_reset_widget = Button.new()
	_btn_reset_widget.name = "BtnResetWidget"
	_btn_reset_widget.text = I18nScript.t("Reset Element")
	_btn_reset_widget.theme_type_variation = &"ButtonSecondary"
	_btn_reset_widget.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_reset_widget.custom_minimum_size = Vector2(0.0, UI.MIN_CLICK_H)
	_btn_reset_widget.add_theme_font_size_override("font_size", 15)
	_btn_reset_widget.pressed.connect(_on_reset_widget_pressed)
	card_elem.add_child(_btn_reset_widget)

	# Карточка 3: Миникарта (Заморозка) — без дублей размера и прозрачности
	var c_mm: Dictionary = _make_inspector_card(I18nScript.t("MINIMAP (FREEZE TAG)"))
	left_vb.add_child(c_mm["card"])
	var card_mm: VBoxContainer = c_mm["vbox"]

	var r_mm_shape := _make_option_row(I18nScript.t("Shape"), [I18nScript.t("Round"), I18nScript.t("Square")])
	_opt_mm_shape = r_mm_shape["option"]
	_opt_mm_shape.item_selected.connect(func(idx: int) -> void:
		if not _updating_sliders and _ss and _ss.has_method("set_minimap_shape"):
			_ss.set_minimap_shape(idx)
			_refresh_preview()
	)
	card_mm.add_child(r_mm_shape["row"])

	var r_mm_rot := _make_option_row(I18nScript.t("Orientation"), [I18nScript.t("Rotate with player"), I18nScript.t("Static map")])
	_opt_mm_rot = r_mm_rot["option"]
	_opt_mm_rot.item_selected.connect(func(idx: int) -> void:
		if not _updating_sliders and _ss and _ss.has_method("set_minimap_rotation_mode"):
			_ss.set_minimap_rotation_mode(idx)
			_refresh_preview()
	)
	card_mm.add_child(r_mm_rot["row"])

	var r_mm_range := _make_slider_row(I18nScript.t("Map Range (m)"), 35.0, 180.0, 5.0)
	_sl_mm_range = r_mm_range["slider"]
	_lbl_mm_range = r_mm_range["val"]
	_sl_mm_range.value_changed.connect(_on_minimap_range_changed)
	_sl_mm_range.drag_ended.connect(_on_slider_drag_ended)
	card_mm.add_child(r_mm_range["row"])

	# Правая колонка — переключатель режимов + точная 16:9 мини-версия HUD
	var right_vb := VBoxContainer.new()
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vb.add_theme_constant_override("separation", UI.SPACE_8)
	add_child(right_vb)

	var mode_bar := HBoxContainer.new()
	mode_bar.name = "PreviewModeBar"
	mode_bar.add_theme_constant_override("separation", UI.SPACE_8)
	for m_def in PREVIEW_MODES:
		var mid: String = str(m_def["id"])
		var mbtn := Button.new()
		mbtn.name = "ModeBtn_%s" % mid
		mbtn.text = I18nScript.t(str(m_def["label"]))
		mbtn.toggle_mode = true
		mbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mbtn.custom_minimum_size = Vector2(0.0, UI.MIN_CLICK_H)
		mbtn.add_theme_font_size_override("font_size", 14)
		mbtn.pressed.connect(func() -> void: set_preview_mode(mid))
		mode_bar.add_child(mbtn)
		_mode_buttons[mid] = mbtn
	right_vb.add_child(mode_bar)

	var pv_title := Label.new()
	pv_title.text = I18nScript.t("Click — select • Drag — move • Corners — scale • Alt — no snap")
	pv_title.theme_type_variation = &"LabelHudCaption"
	pv_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv_title.add_theme_font_size_override("font_size", 13)
	pv_title.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	right_vb.add_child(pv_title)

	var aspect := AspectRatioContainer.new()
	aspect.name = "PreviewAspectContainer"
	aspect.ratio = 16.0 / 9.0
	aspect.stretch_mode = AspectRatioContainer.STRETCH_FIT
	aspect.alignment_horizontal = AspectRatioContainer.ALIGNMENT_CENTER
	aspect.alignment_vertical = AspectRatioContainer.ALIGNMENT_CENTER
	aspect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aspect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vb.add_child(aspect)

	var preview_frame := PanelContainer.new()
	preview_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_frame.custom_minimum_size = Vector2(360.0, 202.0)
	var p_sb := ChamferStyleBox.new()
	p_sb.fill_color = UI.BG_MAIN
	p_sb.border_color = UI.BORDER_DEFAULT
	p_sb.border_width = 1.5
	p_sb.cut_size = UI.CUT_SM
	p_sb.corner_brackets = true
	p_sb.content_margin_left = 6.0
	p_sb.content_margin_right = 6.0
	p_sb.content_margin_top = 6.0
	p_sb.content_margin_bottom = 6.0
	preview_frame.add_theme_stylebox_override("panel", p_sb)
	aspect.add_child(preview_frame)

	_preview_clip = Control.new()
	_preview_clip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_clip.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_preview_clip.clip_contents = true
	_preview_clip.resized.connect(_update_virtual_scale)
	preview_frame.add_child(_preview_clip)

	_virtual_hud = Control.new()
	_virtual_hud.size = Vector2(VIRTUAL_W, VIRTUAL_H)
	_virtual_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_virtual_hud.draw.connect(_on_draw_arena_bg)
	_preview_clip.add_child(_virtual_hud)

	_build_exact_mini_hud(_virtual_hud)

	_pv_editor_overlay = Control.new()
	_pv_editor_overlay.name = "HudEditorOverlay"
	_pv_editor_overlay.size = Vector2(VIRTUAL_W, VIRTUAL_H)
	_pv_editor_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_pv_editor_overlay.draw.connect(_on_draw_editor_overlay)
	_pv_editor_overlay.gui_input.connect(_on_editor_overlay_gui_input)
	_pv_editor_overlay.mouse_exited.connect(_on_editor_overlay_mouse_exited)
	_virtual_hud.add_child(_pv_editor_overlay)

	_confirm_reset_dialog = ConfirmDialogScene.instantiate() as AcidConfirmDialog
	_confirm_reset_dialog.name = "ConfirmResetHudDialog"
	_confirm_reset_dialog.theme = UITheme
	_confirm_reset_dialog.top_level = true
	_confirm_reset_dialog.z_index = 100
	_confirm_reset_dialog.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm_reset_dialog.confirmed.connect(_perform_reset_all)
	add_child(_confirm_reset_dialog)

	call_deferred("_update_virtual_scale")

func _sync_virtual_viewport_size() -> void:
	if not is_visible_in_tree():
		_dirty_while_hidden = true
		return
	var vp: Viewport = get_viewport()
	var w: float = VIRTUAL_W
	var h: float = VIRTUAL_H
	if vp and DisplayServer.get_name() != "headless":
		var sz: Vector2 = vp.get_visible_rect().size
		if sz.x >= 640.0 and sz.y >= 360.0:
			w = sz.x
			h = sz.y
	_vp_w = w
	_vp_h = h
	if _virtual_hud:
		_virtual_hud.size = Vector2(_vp_w, _vp_h)
		_virtual_hud.queue_redraw()
	if _pv_duel:
		_pv_duel.size = Vector2(_vp_w, _vp_h)
	if _pv_editor_overlay:
		_pv_editor_overlay.size = Vector2(_vp_w, _vp_h)
	_recompute_preview_base_positions()
	_update_virtual_scale()
	_refresh_preview()

func _recompute_preview_base_positions() -> void:
	var cx: float = _vp_w * 0.5
	var cy: float = _vp_h * 0.5
	_pv_base_pos["hp"] = Vector2(_vp_w - 274.0, _vp_h - 140.0)
	_pv_base_pos["sticks"] = Vector2(cx - 74.0, _vp_h - 94.0)
	_pv_base_pos["speed"] = Vector2(16.0, _vp_h - 126.0)
	_pv_base_pos["football_score"] = Vector2(16.0, cy - 130.0)
	_pv_base_pos["duel_self"] = Vector2(cx - 254.0, _vp_h - 94.0)
	_pv_base_pos["duel_opp"] = Vector2(cx + 90.0, _vp_h - 94.0)
	_pv_base_pos["duel_timer"] = Vector2(cx - 52.0, _vp_h - 132.0)
	_pv_base_pos["duel_bounty"] = Vector2(cx + 98.0, _vp_h - 132.0)
	_pv_base_pos["duel_slowdown"] = Vector2(_vp_w - 88.0, cy - 115.0)
	_pv_base_pos["chat"] = Vector2(16.0, _vp_h - 390.0)
	_pv_base_pos["killfeed"] = Vector2(_vp_w - 480.0, 16.0)
	_pv_base_pos["minimap"] = Vector2(_vp_w - 194.0, 14.0)
	if _pv_freeze_top and is_instance_valid(_pv_freeze_top):
		_pv_freeze_top.position = Vector2(cx - 270.0, 14.0)

func _update_virtual_scale() -> void:
	if not is_visible_in_tree():
		_dirty_while_hidden = true
		return
	if not _preview_clip or not _virtual_hud:
		return
	var av: Vector2 = _preview_clip.size
	if av.x <= 10.0 or av.y <= 10.0:
		return
	var sc: float = minf(av.x / maxf(1.0, _vp_w), av.y / maxf(1.0, _vp_h))
	_virtual_hud.scale = Vector2(sc, sc)
	_virtual_hud.position = Vector2((av.x - _vp_w * sc) * 0.5, (av.y - _vp_h * sc) * 0.5)
	if _pv_editor_overlay and is_instance_valid(_pv_editor_overlay):
		_pv_editor_overlay.queue_redraw()

func _on_draw_arena_bg() -> void:
	if not is_visible_in_tree():
		return
	var w: float = _vp_w
	var h: float = _vp_h
	var sz := Vector2(w, h)
	var vp := Vector2(w * 0.5, h * 0.44)
	var fw: float = w * 0.42
	var fh: float = h * 0.40
	var f_tl := Vector2(vp.x - fw * 0.5, vp.y - fh * 0.5)
	var f_tr := Vector2(vp.x + fw * 0.5, vp.y - fh * 0.5)
	var f_br := Vector2(vp.x + fw * 0.5, vp.y + fh * 0.5)
	var f_bl := Vector2(vp.x - fw * 0.5, vp.y + fh * 0.5)

	var tl := Vector2.ZERO
	var tr := Vector2(w, 0.0)
	var br := sz
	var bl := Vector2(0.0, h)

	# 1. Потолок
	_virtual_hud.draw_colored_polygon(PackedVector2Array([tl, tr, f_tr, f_tl]), Color(0.11, 0.14, 0.19, 1.0))
	# 2. Пол
	_virtual_hud.draw_colored_polygon(PackedVector2Array([f_bl, f_br, br, bl]), Color(0.14, 0.17, 0.22, 1.0))
	# 3. Левая стена (лёгкий синий оттенок)
	_virtual_hud.draw_colored_polygon(PackedVector2Array([tl, f_tl, f_bl, bl]), Color(0.09, 0.13, 0.19, 1.0))
	# 4. Правая стена (лёгкий тёплый оттенок)
	_virtual_hud.draw_colored_polygon(PackedVector2Array([f_tr, tr, br, f_br]), Color(0.13, 0.13, 0.17, 1.0))
	# 5. Дальняя стена
	_virtual_hud.draw_colored_polygon(PackedVector2Array([f_tl, f_tr, f_br, f_bl]), Color(0.08, 0.10, 0.14, 1.0))

	# Потолочные LED-светильники в перспективе
	for depth in [0.22, 0.52, 0.80]:
		var t0: float = depth
		var t1: float = depth + 0.08
		var y0: float = lerpf(0.0, f_tl.y, t0)
		var y1: float = lerpf(0.0, f_tl.y, t1)
		for side in [-1.0, 1.0]:
			var lx0: float = lerpf(w * 0.5 + side * w * 0.20, vp.x + side * fw * 0.20, t0)
			var rx0: float = lerpf(w * 0.5 + side * w * 0.30, vp.x + side * fw * 0.30, t0)
			var lx1: float = lerpf(w * 0.5 + side * w * 0.20, vp.x + side * fw * 0.20, t1)
			var rx1: float = lerpf(w * 0.5 + side * w * 0.30, vp.x + side * fw * 0.30, t1)
			var lamp := PackedVector2Array([Vector2(lx0, y0), Vector2(rx0, y0), Vector2(rx1, y1), Vector2(lx1, y1)])
			_virtual_hud.draw_colored_polygon(lamp, Color(0.70, 0.86, 0.96, 0.32))

	# Перспективные рёбра комнаты и стойки стен
	var edge_col := Color(0.28, 0.36, 0.46, 0.55)
	_virtual_hud.draw_line(tl, f_tl, edge_col, 2.0)
	_virtual_hud.draw_line(tr, f_tr, edge_col, 2.0)
	_virtual_hud.draw_line(bl, f_bl, edge_col, 2.0)
	_virtual_hud.draw_line(br, f_br, edge_col, 2.0)
	_virtual_hud.draw_rect(Rect2(f_tl, Vector2(fw, fh)), edge_col, false, 2.0)

	for t_rib in [0.22, 0.48, 0.74]:
		var rtl := tl.lerp(f_tl, t_rib)
		var rtr := tr.lerp(f_tr, t_rib)
		var rbr := br.lerp(f_br, t_rib)
		var rbl := bl.lerp(f_bl, t_rib)
		var rib_col := Color(0.25, 0.32, 0.42, 0.38)
		_virtual_hud.draw_line(rtl, rbl, rib_col, 1.5)
		_virtual_hud.draw_line(rtr, rbr, rib_col, 1.5)
		_virtual_hud.draw_line(rbl, rbr, Color(0.26, 0.35, 0.46, 0.32), 1.5)
		_virtual_hud.draw_line(rtl, rtr, Color(0.22, 0.28, 0.36, 0.25), 1.2)

	# Продольные полосы пола
	for i in range(1, 8):
		var frac: float = float(i) / 8.0
		var p_near := Vector2(w * frac, h)
		var p_far := Vector2(lerpf(f_bl.x, f_br.x, frac), f_bl.y)
		_virtual_hud.draw_line(p_near, p_far, Color(0.26, 0.34, 0.44, 0.28), 1.2)

	# Светящиеся акценты по бокам стен (синий слева, оранжевый справа)
	_virtual_hud.draw_line(tl.lerp(bl, 0.58), f_tl.lerp(f_bl, 0.58), Color(0.20, 0.71, 1.0, 0.45), 2.5)
	_virtual_hud.draw_line(tr.lerp(br, 0.58), f_tr.lerp(f_br, 0.58), Color(1.0, 0.55, 0.10, 0.45), 2.5)

	# Дальние ворота арены в центре дальней стены
	var gw: float = fw * 0.38
	var gh: float = fh * 0.44
	var gate_rect := Rect2(Vector2(vp.x - gw * 0.5, f_bl.y - gh), Vector2(gw, gh))
	_virtual_hud.draw_rect(gate_rect, Color(0.05, 0.11, 0.18, 0.85), true)
	_virtual_hud.draw_rect(gate_rect, Color(0.20, 0.71, 1.0, 0.65), false, 2.5)

	# Центральный круг поля в перспективе
	var fc := Vector2(vp.x, lerpf(f_bl.y, h, 0.48))
	var circle_pts := PackedVector2Array()
	for s in range(33):
		var ang: float = TAU * float(s) / 32.0
		circle_pts.append(fc + Vector2(cos(ang) * w * 0.16, sin(ang) * h * 0.045))
	_virtual_hud.draw_polyline(circle_pts, Color(0.75, 0.90, 0.25, 0.28), 2.0, true)

	# Реальный прицел игрока в центре
	var c := sz * 0.5
	var xh_len: float = _ss.xh_len if (_ss and "xh_len" in _ss) else 10.0
	var xh_gap: float = _ss.xh_gap if (_ss and "xh_gap" in _ss) else 2.0
	var xh_thick: float = _ss.xh_thick if (_ss and "xh_thick" in _ss) else 2.0
	var xh_dot: float = _ss.xh_dot if (_ss and "xh_dot" in _ss) else 0.0
	var xh_alpha: float = _ss.xh_alpha if (_ss and "xh_alpha" in _ss) else 0.75
	var xh_col: Color = _ss.xh_color if (_ss and "xh_color" in _ss) else Color.WHITE
	xh_col.a = clampf(xh_alpha, 0.1, 1.0)
	if xh_len > 0.5:
		_virtual_hud.draw_line(c + Vector2(-xh_gap - xh_len, 0), c + Vector2(-xh_gap, 0), xh_col, xh_thick)
		_virtual_hud.draw_line(c + Vector2(xh_gap, 0), c + Vector2(xh_gap + xh_len, 0), xh_col, xh_thick)
		_virtual_hud.draw_line(c + Vector2(0, -xh_gap - xh_len), c + Vector2(0, -xh_gap), xh_col, xh_thick)
		_virtual_hud.draw_line(c + Vector2(0, xh_gap), c + Vector2(0, xh_gap + xh_len), xh_col, xh_thick)
	if xh_dot > 0.5:
		_virtual_hud.draw_circle(c, xh_dot, xh_col)

func _make_hud_style(border_col: Color = UI.BORDER_DEFAULT, bw: float = 1.5, cut: float = 10.0, brackets: bool = true) -> ChamferStyleBox:
	var st := ChamferStyleBox.new()
	st.fill_color = UI.HUD_PLATE_BG_SOLID
	st.border_color = border_col
	st.border_width = bw
	st.cut_size = cut
	st.corner_brackets = brackets
	return st

func _build_exact_mini_hud(root: Control) -> void:
	_pv_football = _build_football_plate()
	_pv_football.pivot_offset = Vector2(0.0, 130.0)
	root.add_child(_pv_football)

	_pv_speed = _build_speed_plate()
	_pv_speed.pivot_offset = Vector2(0.0, 110.0)
	root.add_child(_pv_speed)

	_pv_sticks = _build_sticks_widget()
	_pv_sticks.pivot_offset = Vector2(74.0, 80.0)
	root.add_child(_pv_sticks)

	_pv_duel = _build_duel_hud()
	root.add_child(_pv_duel)

	_pv_hp = _build_hp_plate()
	_pv_hp.pivot_offset = Vector2(250.0, 112.0)
	root.add_child(_pv_hp)

	_pv_chat = _build_chat_preview()
	_pv_chat.pivot_offset = Vector2(0.0, 254.0)
	root.add_child(_pv_chat)

	_pv_killfeed = _build_killfeed_preview()
	_pv_killfeed.pivot_offset = Vector2(464.0, 0.0)
	root.add_child(_pv_killfeed)

	_pv_minimap = MinimapHudScript.new()
	_pv_minimap._use_service_layout = false
	_pv_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pv_minimap.size = Vector2(180.0, 180.0)
	_pv_minimap.custom_minimum_size = Vector2(180.0, 180.0)
	_pv_minimap.pivot_offset = Vector2(180.0, 0.0)
	_pv_minimap.set_preview_geometry(Rect2(-55.0, -55.0, 110.0, 110.0), [
		{"rect": Rect2(-18.0, -24.0, 10.0, 10.0), "min_y": 0.0, "max_y": 8.0},
		{"rect": Rect2(12.0, -14.0, 12.0, 8.0), "min_y": 0.0, "max_y": 7.0},
	])
	_pv_minimap.set_radar_snapshot(Vector3.ZERO, Vector2(0.45, -0.89).normalized(), 3.0, [
		{"pos": Vector3(18.0, 3.0, -22.0), "fwd_xz": Vector2(-0.5, -0.8), "is_teammate": true, "team": "blue", "status": 0, "unfreeze_progress": 0.0},
		{"pos": Vector3(-24.0, 4.0, -15.0), "fwd_xz": Vector2(0.0, -1.0), "is_teammate": true, "team": "blue", "status": 1, "unfreeze_progress": 0.58},
		{"pos": Vector3(26.0, 5.0, 16.0), "fwd_xz": Vector2(0.0, 1.0), "is_teammate": false, "team": "orange", "status": 0, "unfreeze_progress": 0.0},
	], "blue")
	root.add_child(_pv_minimap)

	_pv_freeze_top = _build_freeze_top_preview()
	root.add_child(_pv_freeze_top)

	_recompute_preview_base_positions()


func _build_freeze_top_preview() -> PanelContainer:
	var bar := PanelContainer.new()
	bar.name = "FreezeTopBarPreview"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.size = Vector2(540.0, 48.0)
	bar.position = Vector2(_vp_w * 0.5 - 270.0, 14.0)
	var st := _make_hud_style(UI.STATE_FREEZE, 1.5, UI.CUT_SM, true)
	st.content_margin_left = 12.0
	st.content_margin_right = 12.0
	st.content_margin_top = 4.0
	st.content_margin_bottom = 4.0
	bar.add_theme_stylebox_override("panel", st)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 10)
	bar.add_child(hb)

	for i in range(3):
		var slot := ColorRect.new()
		slot.custom_minimum_size = Vector2(26.0, 26.0)
		slot.color = Color(0.20, 0.71, 1.0, 0.25 if i == 2 else 0.75)
		hb.add_child(slot)

	var lbl_h := Label.new()
	lbl_h.text = I18nScript.t("HUNTERS %d") % 3
	lbl_h.add_theme_font_size_override("font_size", 13)
	lbl_h.add_theme_color_override("font_color", Color("#33B5FF"))
	hb.add_child(lbl_h)

	var lbl_t := Label.new()
	lbl_t.text = "01:24"
	lbl_t.add_theme_font_size_override("font_size", 18)
	lbl_t.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	hb.add_child(lbl_t)

	var lbl_r := Label.new()
	lbl_r.text = I18nScript.t("%d RUNNERS") % 2
	lbl_r.add_theme_font_size_override("font_size", 13)
	lbl_r.add_theme_color_override("font_color", Color("#FF8C1A"))
	hb.add_child(lbl_r)

	for i in range(3):
		var slot_r := ColorRect.new()
		slot_r.custom_minimum_size = Vector2(26.0, 26.0)
		slot_r.color = Color(1.0, 0.55, 0.14, 0.25 if i == 0 else 0.75)
		hb.add_child(slot_r)

	return bar

func _build_football_plate() -> PanelContainer:
	var side_panel := PanelContainer.new()
	side_panel.position = Vector2(16.0, _vp_h * 0.5 - 130.0)
	side_panel.size = Vector2(100.0, 260.0)
	var sp_style := _make_hud_style(UI.BORDER_DEFAULT, 2.0, UI.CUT_BTN, true)
	sp_style.content_margin_left = 12.0
	sp_style.content_margin_right = 12.0
	sp_style.content_margin_top = 12.0
	sp_style.content_margin_bottom = 12.0
	side_panel.add_theme_stylebox_override("panel", sp_style)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 8)
	side_panel.add_child(vb)

	var b_hdr := Label.new()
	b_hdr.text = "BLUE"
	b_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_hdr.add_theme_font_size_override("font_size", 14)
	b_hdr.add_theme_color_override("font_color", Color("#33B5FF"))
	vb.add_child(b_hdr)

	var b_val := Label.new()
	b_val.text = "2"
	b_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_val.add_theme_font_size_override("font_size", 32)
	b_val.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	vb.add_child(b_val)

	vb.add_child(HSeparator.new())

	var t_val := Label.new()
	t_val.text = "04:15"
	t_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_val.add_theme_font_size_override("font_size", 18)
	t_val.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	vb.add_child(t_val)

	vb.add_child(HSeparator.new())

	var o_val := Label.new()
	o_val.text = "1"
	o_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	o_val.add_theme_font_size_override("font_size", 32)
	o_val.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	vb.add_child(o_val)

	var o_hdr := Label.new()
	o_hdr.text = "ORANGE"
	o_hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	o_hdr.add_theme_font_size_override("font_size", 14)
	o_hdr.add_theme_color_override("font_color", Color("#FF8C1A"))
	vb.add_child(o_hdr)

	return side_panel

func _build_speed_plate() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.position = Vector2(16.0, _vp_h - 126.0)
	panel.size = Vector2(220.0, 110.0)
	var st := _make_hud_style(UI.BORDER_DEFAULT, 1.5, 10.0, true)
	st.content_margin_left = 12.0
	st.content_margin_right = 12.0
	st.content_margin_top = 8.0
	st.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", st)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	panel.add_child(vb)

	var cap := Label.new()
	cap.text = "/// SPEED \\\\\\"
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_theme_font_size_override("font_size", 10)
	cap.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	vb.add_child(cap)

	var val_row := HBoxContainer.new()
	val_row.alignment = BoxContainer.ALIGNMENT_CENTER
	val_row.add_theme_constant_override("separation", 6)
	vb.add_child(val_row)

	var val_lbl := Label.new()
	val_lbl.text = "124"
	val_lbl.add_theme_font_size_override("font_size", 36)
	val_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	val_row.add_child(val_lbl)

	var unit_lbl := Label.new()
	unit_lbl.text = "KM/H"
	unit_lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	unit_lbl.add_theme_font_size_override("font_size", 12)
	unit_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	val_row.add_child(unit_lbl)

	var scale_ctrl := Control.new()
	scale_ctrl.custom_minimum_size = Vector2(190, 28)
	scale_ctrl.draw.connect(func():
		var w: float = scale_ctrl.size.x
		var tick_y := 6.0
		for i in range(17):
			var frac: float = float(i) / 16.0
			var x: float = frac * w
			var is_major := (i % 4 == 0)
			var h := 8.0 if is_major else 4.0
			var col := Color(UI.TEXT_PRIMARY.r, UI.TEXT_PRIMARY.g, UI.TEXT_PRIMARY.b, 0.75 if is_major else 0.35)
			scale_ctrl.draw_line(Vector2(x, tick_y), Vector2(x, tick_y + h), col, 1.4 if is_major else 1.0)
		var mx: float = 0.62 * w
		var tri := PackedVector2Array([Vector2(mx, tick_y - 1.0), Vector2(mx - 4.5, tick_y - 6.0), Vector2(mx + 4.5, tick_y - 6.0)])
		scale_ctrl.draw_colored_polygon(tri, UI.ACCENT_PRIMARY)
	)
	vb.add_child(scale_ctrl)

	return panel

func _build_sticks_widget() -> Control:
	var root := Control.new()
	root.position = Vector2(_vp_w * 0.5 - 74.0, _vp_h - 94.0)
	root.size = Vector2(148.0, 80.0)

	for idx in range(2):
		var title_txt := "THR/YAW" if idx == 0 else "PIT/ROL"
		var sq := Panel.new()
		sq.position = Vector2(0.0 if idx == 0 else 88.0, 0.0)
		sq.size = Vector2(60.0, 60.0)
		var st := _make_hud_style(UI.BORDER_DEFAULT, 1.5, 4.0, true)
		sq.add_theme_stylebox_override("panel", st)
		sq.draw.connect(func():
			sq.draw_line(Vector2(30, 6), Vector2(30, 54), Color(1, 1, 1, 0.15), 1.0)
			sq.draw_line(Vector2(6, 30), Vector2(54, 30), Color(1, 1, 1, 0.15), 1.0)
			var dp := Vector2(30, 22) if idx == 0 else Vector2(38, 24)
			sq.draw_circle(dp, 4.0, UI.ACCENT_PRIMARY)
		)
		root.add_child(sq)

		var lbl := Label.new()
		lbl.text = title_txt
		lbl.position = Vector2(sq.position.x - 20.0, 62.0)
		lbl.size = Vector2(100.0, 16.0)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 9)
		lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		root.add_child(lbl)

	return root

func _build_duel_hud() -> Control:
	var root := Control.new()
	root.size = Vector2(_vp_w, _vp_h)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var cx: float = _vp_w * 0.5

	# Левая плашка дуэли (ВЫ)
	var self_p := _make_duel_box(preload("res://ui/icons/modes/duel_prey_64.png"), "10000", Color("#FF8C1A"), true)
	self_p.position = Vector2(cx - 254.0, _vp_h - 94.0)
	self_p.size = Vector2(164.0, 62.0)
	self_p.pivot_offset = Vector2(82.0, 31.0)
	root.add_child(self_p)
	_pv_duel_self = self_p

	# Правая плашка дуэли (ВРАГ)
	var opp_p := _make_duel_box(preload("res://ui/icons/modes/duel_hunter_64.png"), "10000", Color("#33B5FF"), false)
	opp_p.position = Vector2(cx + 90.0, _vp_h - 94.0)
	opp_p.size = Vector2(164.0, 62.0)
	opp_p.pivot_offset = Vector2(82.0, 31.0)
	root.add_child(opp_p)
	_pv_duel_opp = opp_p

	# Таймер дуэли по центру над стиками
	var t_p := PanelContainer.new()
	t_p.position = Vector2(cx - 52.0, _vp_h - 132.0)
	t_p.size = Vector2(104.0, 30.0)
	t_p.pivot_offset = Vector2(52.0, 15.0)
	t_p.add_theme_stylebox_override("panel", _make_hud_style(UI.BORDER_DEFAULT, 1.5, 6.0, true))
	var t_lbl := Label.new()
	t_lbl.text = "|  04:38  |"
	t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t_lbl.add_theme_font_size_override("font_size", 18)
	t_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	t_p.add_child(t_lbl)
	root.add_child(t_p)
	_pv_duel_timer = t_p

	# Бонус дуэли над правой плашкой без лишнего текста
	var b_p := PanelContainer.new()
	b_p.position = Vector2(cx + 98.0, _vp_h - 132.0)
	b_p.size = Vector2(102.0, 32.0)
	b_p.pivot_offset = Vector2(51.0, 16.0)
	b_p.add_theme_stylebox_override("panel", _make_hud_style(Color("#FF8C1A"), 1.5, 6.0, true))
	var b_val := Label.new()
	b_val.text = "+4558"
	b_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b_val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b_val.add_theme_font_size_override("font_size", 18)
	b_val.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	b_p.add_child(b_val)
	root.add_child(b_p)
	_pv_duel_bounty = b_p

	# Вертикальная шкала замедления добычи справа по центру
	var sd_p := PanelContainer.new()
	sd_p.position = Vector2(_vp_w - 88.0, _vp_h * 0.5 - 115.0)
	sd_p.size = Vector2(72.0, 230.0)
	sd_p.pivot_offset = Vector2(72.0, 115.0)
	_pv_duel_slowdown = sd_p
	var sd_st := _make_hud_style(Color(1.0, 0.55, 0.14, 0.80), 2.0, UI.CUT_SM, true)
	sd_st.content_margin_left = 8.0
	sd_st.content_margin_right = 8.0
	sd_st.content_margin_top = 8.0
	sd_st.content_margin_bottom = 8.0
	sd_p.add_theme_stylebox_override("panel", sd_st)

	var sd_vb := VBoxContainer.new()
	sd_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	sd_vb.add_theme_constant_override("separation", 5)
	sd_p.add_child(sd_vb)

	var sd_ic := TextureRect.new()
	sd_ic.texture = preload("res://ui/icons/modes/duel_prey_64.png")
	sd_ic.custom_minimum_size = Vector2(36, 36)
	sd_ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sd_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sd_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sd_vb.add_child(sd_ic)

	var sd_lbl := Label.new()
	sd_lbl.text = "35%"
	sd_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sd_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sd_lbl.add_theme_font_override("font", preload("res://ui/fonts/Oswald-Bold.ttf"))
	sd_lbl.add_theme_font_size_override("font_size", 24)
	sd_lbl.add_theme_color_override("font_color", Color(1.0, 0.78, 0.34))
	sd_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 1))
	sd_lbl.add_theme_constant_override("outline_size", 3)
	sd_vb.add_child(sd_lbl)

	var sd_track := Control.new()
	sd_track.custom_minimum_size = Vector2(28, 128)
	sd_track.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sd_track.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sd_track.draw.connect(func():
		var sz: Vector2 = sd_track.size
		if sz.x <= 6.0 or sz.y <= 10.0:
			return
		var cut: float = minf(5.0, minf(sz.x, sz.y) * 0.35)
		var x0: float = 0.0
		var y0: float = 0.0
		var x1: float = sz.x
		var y1: float = sz.y
		var bg_poly := PackedVector2Array([
			Vector2(x0 + cut, y0), Vector2(x1 - cut, y0),
			Vector2(x1, y0 + cut), Vector2(x1, y1 - cut),
			Vector2(x1 - cut, y1), Vector2(x0 + cut, y1),
			Vector2(x0, y1 - cut), Vector2(x0, y0 + cut),
		])
		sd_track.draw_colored_polygon(bg_poly, Color(0.04, 0.05, 0.07, 0.90))

		var prog := 0.70
		var pad := 2.5
		var ix0: float = x0 + pad
		var iy0: float = y0 + pad
		var ix1: float = x1 - pad
		var iy1: float = y1 - pad
		var icut: float = maxf(1.0, cut - 1.5)
		var fill_h: float = (iy1 - iy0) * prog
		var y_fill: float = clampf(iy1 - fill_h, iy0, iy1)
		var ys: Array[float] = [y_fill]
		if iy0 + icut > y_fill + 0.05 and iy0 + icut < iy1 - 0.05:
			ys.append(iy0 + icut)
		if iy1 - icut > y_fill + 0.05 and iy1 - icut < iy1 - 0.05:
			ys.append(iy1 - icut)
		ys.append(iy1)
		var dx_at := func(y: float) -> float:
			if y < iy0 + icut:
				return (iy0 + icut) - y
			if y > iy1 - icut:
				return y - (iy1 - icut)
			return 0.0
		var fill_poly := PackedVector2Array()
		for y in ys:
			fill_poly.append(Vector2(ix1 - dx_at.call(y), y))
		for idx in range(ys.size() - 1, -1, -1):
			var y: float = ys[idx]
			fill_poly.append(Vector2(ix0 + dx_at.call(y), y))
		sd_track.draw_colored_polygon(fill_poly, Color("#FF8C1A"))
		var dx_top: float = dx_at.call(y_fill)
		sd_track.draw_line(Vector2(ix0 + dx_top, y_fill), Vector2(ix1 - dx_top, y_fill), Color(1.0, 0.88, 0.55, 0.95), 1.8)

		var outline_pts := PackedVector2Array(bg_poly)
		outline_pts.append(bg_poly[0])
		sd_track.draw_polyline(outline_pts, UI.BORDER_DEFAULT.lerp(Color(1.0, 0.58, 0.16, 0.92), prog * 0.75), 1.5, true)
	)
	sd_vb.add_child(sd_track)
	root.add_child(sd_p)

	return root

func _make_duel_box(icon_tex: Texture2D, score_txt: String, bar_col: Color, is_left: bool) -> PanelContainer:
	var p := PanelContainer.new()
	var st := _make_hud_style(UI.BORDER_DEFAULT, 1.5, 8.0, true)
	st.content_margin_left = 8.0
	st.content_margin_right = 8.0
	st.content_margin_top = 4.0
	st.content_margin_bottom = 4.0
	p.add_theme_stylebox_override("panel", st)

	var vb := VBoxContainer.new()
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_theme_constant_override("separation", 3)
	p.add_child(vb)

	var bar := ColorRect.new()
	bar.custom_minimum_size = Vector2(0, 3)
	bar.color = bar_col
	vb.add_child(bar)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 8)
	vb.add_child(hb)

	var ic := TextureRect.new()
	ic.texture = icon_tex
	ic.custom_minimum_size = Vector2(40, 40)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED

	var sc_lbl := Label.new()
	sc_lbl.text = score_txt
	sc_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc_lbl.add_theme_font_size_override("font_size", 24)
	sc_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)

	if is_left:
		hb.add_child(ic)
		hb.add_child(sc_lbl)
	else:
		hb.add_child(sc_lbl)
		hb.add_child(ic)

	return p

func _build_hp_plate() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.position = Vector2(_vp_w - 274.0, _vp_h - 140.0)
	panel.size = Vector2(250.0, 112.0)
	var st := _make_hud_style(UI.BORDER_DEFAULT, 1.5, 10.0, true)
	st.content_margin_left = 10.0
	st.content_margin_right = 10.0
	st.content_margin_top = 8.0
	st.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", st)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 5)
	panel.add_child(root_vb)

	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 10)
	root_vb.add_child(top_hb)

	var prop_box := PanelContainer.new()
	prop_box.custom_minimum_size = Vector2(62, 62)
	var prop_st := _make_hud_style(Color(UI.BORDER_DEFAULT.r, UI.BORDER_DEFAULT.g, UI.BORDER_DEFAULT.b, 0.55), 1.0, 6.0, true)
	prop_st.fill_color = Color(0.05, 0.06, 0.08, 0.55)
	prop_box.add_theme_stylebox_override("panel", prop_st)
	top_hb.add_child(prop_box)

	var prop_icon := Control.new()
	prop_icon.custom_minimum_size = Vector2(54, 54)
	prop_icon.draw.connect(func():
		var c := prop_icon.size * 0.5
		var offs := [Vector2(-13, -13), Vector2(13, -13), Vector2(-13, 13), Vector2(13, 13)]
		for o in offs:
			prop_icon.draw_line(c, c + o, Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.6), 2.0)
			prop_icon.draw_arc(c + o, 9.0, 0.0, TAU, 16, UI.ACCENT_PRIMARY, 1.8)
			prop_icon.draw_line(c + o - Vector2(6, 0), c + o + Vector2(6, 0), Color.WHITE, 1.5)
		prop_icon.draw_rect(Rect2(c - Vector2(4, 4), Vector2(8, 8)), UI.ACCENT_PRIMARY)
	)
	prop_box.add_child(prop_icon)

	var right_box := Control.new()
	right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_box.custom_minimum_size = Vector2(140, 68)
	top_hb.add_child(right_box)

	var num_lbl := Label.new()
	num_lbl.text = "100"
	num_lbl.set_anchors_preset(Control.PRESET_FULL_RECT)
	num_lbl.offset_left = -8.0
	num_lbl.offset_top = -3.0
	num_lbl.offset_right = -12.0
	num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	num_lbl.add_theme_font_size_override("font_size", 64)
	num_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	right_box.add_child(num_lbl)

	var hp_badge := PanelContainer.new()
	hp_badge.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	hp_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hp_badge.offset_left = -28.0
	hp_badge.offset_top = -2.0
	hp_badge.offset_bottom = 14.0
	var b_st := ChamferStyleBox.new()
	b_st.fill_color = Color(0.85, 0.88, 0.92, 0.92)
	b_st.border_width = 0.0
	b_st.cut_size = UI.CUT_XS
	b_st.content_margin_left = 6.0
	b_st.content_margin_right = 6.0
	hp_badge.add_theme_stylebox_override("panel", b_st)
	var b_lbl := Label.new()
	b_lbl.text = "HP"
	b_lbl.add_theme_font_size_override("font_size", 10)
	b_lbl.add_theme_color_override("font_color", Color(0.06, 0.07, 0.09))
	hp_badge.add_child(b_lbl)
	right_box.add_child(hp_badge)

	var meta_row := HBoxContainer.new()
	root_vb.add_child(meta_row)
	var lbl_hs := Label.new()
	lbl_hs.text = "HEALTH STATUS"
	lbl_hs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl_hs.add_theme_font_size_override("font_size", 8)
	lbl_hs.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	meta_row.add_child(lbl_hs)
	var lbl_h04 := Label.new()
	lbl_h04.text = "H-04"
	lbl_h04.add_theme_font_size_override("font_size", 8)
	lbl_h04.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	meta_row.add_child(lbl_h04)

	var seg_bar := Control.new()
	seg_bar.custom_minimum_size = Vector2(0, 12)
	seg_bar.draw.connect(func():
		var sz := seg_bar.size
		var num := 12
		var gap := 3.5
		var skew := 4.0
		var seg_w := maxf(4.0, (sz.x - skew - gap * float(num - 1)) / float(num))
		for i in range(num):
			var x0 := float(i) * (seg_w + gap)
			seg_bar.draw_colored_polygon(PackedVector2Array([
				Vector2(x0 + skew, 0.0),
				Vector2(x0 + skew + seg_w, 0.0),
				Vector2(x0 + seg_w, sz.y),
				Vector2(x0, sz.y),
			]), UI.ACCENT_PRIMARY)
	)
	root_vb.add_child(seg_bar)

	return panel

func _build_chat_preview() -> Control:
	var vb := VBoxContainer.new()
	vb.position = Vector2(16.0, _vp_h - 390.0)
	vb.size = Vector2(404.0, 254.0)
	vb.alignment = BoxContainer.ALIGNMENT_END
	vb.add_theme_constant_override("separation", 4)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE

	for msg in [
		["Pilot_1:", I18nScript.t("Pass to the goal!")],
		["Pilot_2:", I18nScript.t("Going for the ball")],
	]:
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		var st := _make_hud_style(Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.50), 1.0, 5.0, false)
		st.content_margin_left = 9.0
		st.content_margin_right = 10.0
		st.content_margin_top = 4.0
		st.content_margin_bottom = 4.0
		p.add_theme_stylebox_override("panel", st)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(2.5, 14.0)
		bar.color = UI.ACCENT_PRIMARY
		hb.add_child(bar)
		var s_lbl := Label.new()
		s_lbl.text = msg[0]
		s_lbl.add_theme_font_size_override("font_size", 13)
		s_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
		hb.add_child(s_lbl)
		var m_lbl := Label.new()
		m_lbl.text = msg[1]
		m_lbl.add_theme_font_size_override("font_size", 13)
		m_lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		hb.add_child(m_lbl)
		p.add_child(hb)
		vb.add_child(p)
	return vb

func _build_killfeed_preview() -> Control:
	var vb := VBoxContainer.new()
	vb.position = Vector2(_vp_w - 480.0, 16.0)
	vb.size = Vector2(464.0, 96.0)
	vb.alignment = BoxContainer.ALIGNMENT_BEGIN
	vb.add_theme_constant_override("separation", 6)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE

	for ev in [
		["Blue_01", I18nScript.t("GOAL"), I18nScript.t("ORANGE"), UI.ACCENT_PRIMARY],
		["Orange_02", I18nScript.t("TAG"), "Blue_03", Color(1.0, 0.78, 0.25)],
	]:
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_SHRINK_END
		var st := _make_hud_style(Color(ev[3].r, ev[3].g, ev[3].b, 0.55), 1.2, 6.0, false)
		st.content_margin_left = 10.0
		st.content_margin_right = 10.0
		st.content_margin_top = 5.0
		st.content_margin_bottom = 5.0
		p.add_theme_stylebox_override("panel", st)
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		var bar := ColorRect.new()
		bar.custom_minimum_size = Vector2(3.0, 16.0)
		bar.color = ev[3]
		hb.add_child(bar)
		var l1 := Label.new()
		l1.text = ev[0]
		l1.add_theme_font_size_override("font_size", 13)
		l1.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
		hb.add_child(l1)
		var b := Label.new()
		b.text = "[%s]" % ev[1]
		b.add_theme_font_size_override("font_size", 11)
		b.add_theme_color_override("font_color", ev[3])
		hb.add_child(b)
		var l2 := Label.new()
		l2.text = ev[2]
		l2.add_theme_font_size_override("font_size", 13)
		l2.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		hb.add_child(l2)
		p.add_child(hb)
		vb.add_child(p)
	return vb

func _make_inspector_card(title: String) -> Dictionary:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sb := ChamferStyleBox.new()
	sb.fill_color = UI.BG_PANEL
	sb.border_color = UI.BORDER_DEFAULT
	sb.border_width = 1.5
	sb.cut_size = UI.CUT_SM
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 12.0
	card.add_theme_stylebox_override("panel", sb)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", UI.SPACE_8)
	card.add_child(vb)

	var cap := Label.new()
	cap.text = title
	cap.theme_type_variation = &"LabelHudCaption"
	cap.add_theme_font_size_override("font_size", 14)
	cap.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	vb.add_child(cap)
	return {"card": card, "vbox": vb}


func _make_slider_row(title: String, min_v: float, max_v: float, step_v: float) -> Dictionary:
	var row := VBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 2)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", UI.SPACE_8)
	row.add_child(top)

	var lbl := Label.new()
	lbl.text = title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	top.add_child(lbl)

	var val := Label.new()
	val.text = "100%"
	val.custom_minimum_size = Vector2(56.0, 22.0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	val.add_theme_font_size_override("font_size", 13)
	val.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	top.add_child(val)

	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.custom_minimum_size = Vector2(0.0, 28.0)
	row.add_child(sl)

	return {"row": row, "slider": sl, "val": val}


func _make_option_row(title: String, items: Array[String]) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", UI.SPACE_8)

	var lbl := Label.new()
	lbl.text = title
	lbl.custom_minimum_size = Vector2(104.0, UI.MIN_CLICK_H)
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	row.add_child(lbl)

	var opt := OptionButton.new()
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.custom_minimum_size = Vector2(0.0, UI.MIN_CLICK_H)
	for i in range(items.size()):
		opt.add_item(items[i], i)
	row.add_child(opt)
	return {"row": row, "option": opt}


func _get_widget_label(wid: String) -> String:
	if EXTRA_WIDGET_LABELS.has(wid):
		return I18nScript.t(str(EXTRA_WIDGET_LABELS[wid]))
	return I18nScript.t(str(WIDGET_LABELS.get(wid, wid)))


func _get_mode_widget_ids(mode_id: String) -> Array[String]:
	var out: Array[String] = []
	for wid in COMMON_WIDGET_IDS:
		out.append(wid)
	match mode_id:
		"football":
			out.append("football_score")
		"duel":
			for dwid in ["duel_self", "duel_opp", "duel_timer", "duel_bounty", "duel_slowdown"]:
				out.append(dwid)
		"freeze":
			out.append("minimap")
		_:
			out.clear()
			for wid in WIDGET_ORDER:
				out.append(wid)
			out.append("minimap")
	return out


func _is_widget_visible_in_mode(wid: String, mode_id: String = _preview_mode) -> bool:
	return wid in _get_mode_widget_ids(mode_id)


func _preferred_mode_for_widget(wid: String) -> String:
	if wid == "minimap":
		return "freeze"
	if wid == "football_score":
		return "football"
	if wid.begins_with("duel_"):
		return "duel"
	return _preview_mode


func get_preview_mode() -> String:
	return _preview_mode


func sync_preview_mode_from_game() -> void:
	var target_mode: String = "football"
	if GameRulesScript.play_mode == GameRulesScript.PlayMode.DUEL:
		target_mode = "duel"
	elif GameRulesScript.play_mode == GameRulesScript.PlayMode.FREEZE_TAG:
		target_mode = "freeze"
	set_preview_mode(target_mode)


func set_preview_mode(mode_id: String) -> void:
	var valid_mode: String = mode_id if mode_id in ["football", "duel", "freeze", "all"] else "all"
	_preview_mode = valid_mode
	_apply_preview_mode_visuals()
	_rebuild_active_widget_list()
	if not _is_widget_visible_in_mode(_selected_widget_id(), _preview_mode) and not _active_widget_ids.is_empty():
		_select_widget_by_id(_active_widget_ids[0])
	else:
		_sync_active_widget_dropdown()
	_refresh_preview()


func _update_mode_buttons_style() -> void:
	for mid in _mode_buttons.keys():
		var btn := _mode_buttons[mid] as Button
		if not btn or not is_instance_valid(btn):
			continue
		var is_active: bool = (mid == _preview_mode)
		btn.set_pressed_no_signal(is_active)
		var sb := ChamferStyleBox.new()
		sb.fill_color = UI.ACCENT_PRIMARY if is_active else UI.BG_PANEL_ALT
		sb.border_color = UI.ACCENT_PRIMARY if is_active else UI.BORDER_DEFAULT
		sb.border_width = 1.5
		sb.cut_size = UI.CUT_SM
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 6.0
		sb.content_margin_bottom = 6.0
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)
		btn.add_theme_stylebox_override("focus", sb)
		var txt_col: Color = UI.TEXT_ON_ACCENT if is_active else UI.TEXT_PRIMARY
		btn.add_theme_color_override("font_color", txt_col)
		btn.add_theme_color_override("font_hover_color", txt_col)
		btn.add_theme_color_override("font_pressed_color", txt_col)
		btn.add_theme_color_override("font_focus_color", txt_col)


func _apply_preview_mode_visuals() -> void:
	_update_mode_buttons_style()
	if _pv_football and is_instance_valid(_pv_football):
		_pv_football.visible = _is_widget_visible_in_mode("football_score")
	if _pv_duel and is_instance_valid(_pv_duel):
		_pv_duel.visible = (_preview_mode == "duel" or _preview_mode == "all")
	if _pv_minimap and is_instance_valid(_pv_minimap):
		_pv_minimap.visible = _is_widget_visible_in_mode("minimap")
	if _pv_freeze_top and is_instance_valid(_pv_freeze_top):
		_pv_freeze_top.visible = (_preview_mode == "freeze" or _preview_mode == "all")


func _rebuild_active_widget_list() -> void:
	_active_widget_ids = _get_mode_widget_ids(_preview_mode)
	if not _opt_active_widget:
		return
	var prev_updating: bool = _updating_sliders
	_updating_sliders = true
	_opt_active_widget.clear()
	for i in range(_active_widget_ids.size()):
		var wid: String = _active_widget_ids[i]
		_opt_active_widget.add_item(_get_widget_label(wid), i)
	_sync_active_widget_dropdown()
	_updating_sliders = prev_updating


func _sync_active_widget_dropdown() -> void:
	if not _opt_active_widget:
		return
	var sel_id: String = _selected_widget_id()
	var idx: int = _active_widget_ids.find(sel_id)
	if idx >= 0 and idx < _opt_active_widget.item_count:
		_opt_active_widget.select(idx)


func _selected_widget_id() -> String:
	if not _selected_override_wid.is_empty():
		return _selected_override_wid
	if not _opt_widget or _opt_widget.selected < 0 or _opt_widget.selected >= WIDGET_ORDER.size():
		return WIDGET_ORDER[0]
	return WIDGET_ORDER[_opt_widget.selected]


func _sync_selected_widget_controls() -> void:
	if not _ss or not _sl_w_scale:
		return
	var wid: String = _selected_widget_id()
	var cfg: Dictionary = _ss.get_hud_widget_cfg(wid) if _ss.has_method("get_hud_widget_cfg") else {"scale": 1.0, "alpha": 1.0, "offset": Vector2.ZERO}
	var sc: float = float(cfg.get("scale", 1.0))
	var al: float = float(cfg.get("alpha", 1.0))
	var off: Vector2 = cfg.get("offset", Vector2.ZERO)
	_sl_w_scale.set_value_no_signal(sc)
	_lbl_w_scale.text = "%d%%" % int(round(sc * 100.0))
	_sl_w_alpha.set_value_no_signal(al)
	_lbl_w_alpha.text = "%d%%" % int(round(al * 100.0))
	_sl_w_off_x.set_value_no_signal(off.x)
	_lbl_w_off_x.text = "%d px" % int(round(off.x))
	_sl_w_off_y.set_value_no_signal(off.y)
	_lbl_w_off_y.text = "%d px" % int(round(off.y))
	_sync_active_widget_dropdown()


func _sync_from_settings() -> void:
	if not _ss:
		return
	_updating_sliders = true
	if _sl_master:
		_sl_master.set_value_no_signal(_ss.hud_alpha_master)
		_lbl_master.text = "%d%%" % int(round(_ss.hud_alpha_master * 100.0))

	_sync_selected_widget_controls()

	if _opt_mm_shape and "minimap_shape" in _ss:
		_opt_mm_shape.select(clampi(int(_ss.minimap_shape), 0, 1))
	if _opt_mm_rot and "minimap_rotation_mode" in _ss:
		_opt_mm_rot.select(clampi(int(_ss.minimap_rotation_mode), 0, 1))
	if _sl_mm_range and "minimap_world_range" in _ss:
		_sl_mm_range.set_value_no_signal(float(_ss.minimap_world_range))
		_lbl_mm_range.text = I18nScript.t("%d m") % int(round(_sl_mm_range.value))

	_updating_sliders = false
	_refresh_preview()


func _schedule_debounced_save(wid: String) -> void:
	_pending_save = true
	_pending_save_wid = wid
	if _save_debounce_timer and is_instance_valid(_save_debounce_timer) and is_inside_tree():
		_save_debounce_timer.start()


func _flush_pending_save() -> void:
	if _save_debounce_timer and is_instance_valid(_save_debounce_timer):
		_save_debounce_timer.stop()
	if not _pending_save:
		return
	var wid: String = _pending_save_wid
	_pending_save = false
	_pending_save_wid = ""
	if not _ss:
		return
	_ss.save_settings()
	if _ss.has_method("_emit_hud_widget_signals"):
		_ss._emit_hud_widget_signals(wid)
	else:
		_ss.hud_visual_settings_changed.emit()


func _on_slider_drag_ended(_value_changed: bool) -> void:
	_flush_pending_save()


func _on_widget_selected(_idx: int) -> void:
	_selected_override_wid = ""
	if _updating_sliders:
		return
	_updating_sliders = true
	_sync_selected_widget_controls()
	_updating_sliders = false
	if _pv_editor_overlay and is_instance_valid(_pv_editor_overlay):
		_pv_editor_overlay.queue_redraw()


func _on_active_widget_selected(idx: int) -> void:
	if _updating_sliders:
		return
	if idx < 0 or idx >= _active_widget_ids.size():
		return
	_select_widget_by_id(_active_widget_ids[idx])


func _on_widget_scale_changed(v: float) -> void:
	if _updating_sliders or not _ss:
		return
	var wid: String = _selected_widget_id()
	_updating_sliders = true
	if _ss.has_method("set_hud_widget_cfg"):
		_ss.set_hud_widget_cfg(wid, {"scale": v}, false)
	_sync_selected_widget_controls()
	_updating_sliders = false
	_refresh_preview()
	_schedule_debounced_save(wid)


func _on_widget_alpha_changed(v: float) -> void:
	if _updating_sliders or not _ss:
		return
	var wid: String = _selected_widget_id()
	_updating_sliders = true
	if _ss.has_method("set_hud_widget_cfg"):
		_ss.set_hud_widget_cfg(wid, {"alpha": v}, false)
	_sync_selected_widget_controls()
	_updating_sliders = false
	_refresh_preview()
	_schedule_debounced_save(wid)


func _on_widget_offset_changed(_v: float) -> void:
	if _updating_sliders or not _ss:
		return
	var wid: String = _selected_widget_id()
	var off := Vector2(_sl_w_off_x.value, _sl_w_off_y.value)
	_updating_sliders = true
	if _ss.has_method("set_hud_widget_cfg"):
		_ss.set_hud_widget_cfg(wid, {"offset": off}, false)
	_sync_selected_widget_controls()
	_updating_sliders = false
	_refresh_preview()
	_schedule_debounced_save(wid)


func _on_minimap_range_changed(v: float) -> void:
	if _updating_sliders or not _ss:
		return
	_lbl_mm_range.text = I18nScript.t("%d m") % int(round(v))
	if "minimap_world_range" in _ss:
		_ss.minimap_world_range = clampf(v, 35.0, 180.0)
	_refresh_preview()
	_schedule_debounced_save("minimap")


func _on_reset_widget_pressed() -> void:
	if not _ss:
		return
	_pending_save = false
	if _save_debounce_timer and is_instance_valid(_save_debounce_timer):
		_save_debounce_timer.stop()
	var wid: String = _selected_widget_id()
	_updating_sliders = true
	if _ss.has_method("reset_hud_widget"):
		_ss.reset_hud_widget(wid, true)
	_updating_sliders = false
	_sync_from_settings()


func _on_reset_all_pressed() -> void:
	if not _ss:
		return
	if _confirm_reset_dialog and is_instance_valid(_confirm_reset_dialog):
		_confirm_reset_dialog.open(
			I18nScript.t("RESET ALL HUD"),
			I18nScript.t("Restore default positions, scale, and opacity for all HUD elements?"),
			I18nScript.t("RESET")
		)
	else:
		_perform_reset_all()


func _perform_reset_all() -> void:
	if not _ss:
		return
	_pending_save = false
	if _save_debounce_timer and is_instance_valid(_save_debounce_timer):
		_save_debounce_timer.stop()
	_updating_sliders = true
	if _ss.has_method("reset_all_hud_widgets"):
		_ss.reset_all_hud_widgets(true)
	_updating_sliders = false
	_sync_from_settings()


func apply_preset(preset_id: String) -> void:
	if not _ss:
		return
	_pending_save = false
	if _save_debounce_timer and is_instance_valid(_save_debounce_timer):
		_save_debounce_timer.stop()
	if preset_id == "standard":
		_perform_reset_all()
		return
	var all_ids: Array[String] = _ss.get_all_hud_widget_ids() if _ss.has_method("get_all_hud_widget_ids") else WIDGET_ORDER
	_updating_sliders = true
	if preset_id == "compact":
		_ss.hud_alpha_master = 0.90
		for wid in all_ids:
			_ss.set_hud_widget_cfg(wid, {"scale": 0.85, "alpha": 0.90, "offset": Vector2.ZERO}, false)
	elif preset_id == "minimal":
		_ss.hud_alpha_master = 0.75
		for wid in all_ids:
			var al: float = 0.55 if wid in ["sticks", "chat", "killfeed"] else 0.75
			_ss.set_hud_widget_cfg(wid, {"scale": 0.75, "alpha": al, "offset": Vector2.ZERO}, false)
	_ss.save_settings()
	if _ss.has_method("_emit_hud_widget_signals"):
		_ss._emit_hud_widget_signals("")
	else:
		_ss.hud_visual_settings_changed.emit()
	_updating_sliders = false
	_sync_from_settings()


func _on_master_alpha_changed(v: float) -> void:
	if _updating_sliders or not _ss:
		return
	_updating_sliders = true
	_ss.hud_alpha_master = v
	if _ss.has_method("set_hud_widget_cfg"):
		var all_ids: Array[String] = _ss.get_all_hud_widget_ids() if _ss.has_method("get_all_hud_widget_ids") else WIDGET_ORDER
		for wid in all_ids:
			_ss.set_hud_widget_cfg(wid, {"alpha": v}, false)
	else:
		_ss.hud_alpha_hp = v
		_ss.hud_alpha_sticks = v
		_ss.hud_alpha_speed = v
		_ss.hud_alpha_football_score = v
		_ss.hud_alpha_duel_score = v
	_lbl_master.text = "%d%%" % int(round(v * 100.0))
	_sync_selected_widget_controls()
	_updating_sliders = false
	_refresh_preview()
	_schedule_debounced_save("")


func _apply_preview_widget(ctrl: Control, wid: String) -> void:
	if not ctrl or not _ss:
		return
	var cfg: Dictionary = _ss.get_hud_widget_cfg(wid) if _ss.has_method("get_hud_widget_cfg") else {"scale": 1.0, "alpha": 1.0, "offset": Vector2.ZERO}
	var sc: float = clampf(float(cfg.get("scale", 1.0)), 0.5, 2.0)
	var al: float = clampf(float(cfg.get("alpha", 1.0)), 0.1, 1.0)
	var off_v: Vector2 = cfg.get("offset", Vector2.ZERO)
	var base_pos: Vector2 = _pv_base_pos.get(wid, ctrl.position)
	var vp_sz := Vector2(_vp_w, _vp_h)
	var off_px: Vector2 = _ss.virtual_offset_to_viewport(off_v, vp_sz) if _ss.has_method("virtual_offset_to_viewport") else off_v
	if _ss.has_method("clamp_control_offset_to_viewport"):
		var clamp_sz: Vector2 = Vector2(464.0, 404.0) if wid == "killfeed" else ctrl.size
		if clamp_sz.x <= 1.0 or clamp_sz.y <= 1.0:
			clamp_sz = ctrl.get_combined_minimum_size()
		off_px = _ss.clamp_control_offset_to_viewport(base_pos, clamp_sz, ctrl.pivot_offset, sc, off_px, vp_sz)
	ctrl.modulate.a = al
	ctrl.scale = Vector2(sc, sc)
	ctrl.position = base_pos + off_px


func _refresh_preview() -> void:
	if not is_visible_in_tree():
		_dirty_while_hidden = true
		return
	if not _ss:
		return
	_apply_preview_mode_visuals()
	_apply_preview_widget(_pv_hp, "hp")
	_apply_preview_widget(_pv_sticks, "sticks")
	_apply_preview_widget(_pv_speed, "speed")
	_apply_preview_widget(_pv_football, "football_score")
	if _pv_duel:
		_pv_duel.modulate.a = 1.0
	_apply_preview_widget(_pv_duel_self, "duel_self")
	_apply_preview_widget(_pv_duel_opp, "duel_opp")
	_apply_preview_widget(_pv_duel_timer, "duel_timer")
	_apply_preview_widget(_pv_duel_bounty, "duel_bounty")
	_apply_preview_widget(_pv_duel_slowdown, "duel_slowdown")
	_apply_preview_widget(_pv_chat, "chat")
	_apply_preview_widget(_pv_killfeed, "killfeed")
	if _pv_minimap and is_instance_valid(_pv_minimap) and _pv_minimap.has_method("apply_config"):
		_pv_minimap.apply_config({
			"shape": int(_ss.minimap_shape) if "minimap_shape" in _ss else 0,
			"world_range": float(_ss.minimap_world_range) if "minimap_world_range" in _ss else 85.0,
			"size_px": 180.0,
			"alpha": 1.0,
			"rotation_mode": int(_ss.minimap_rotation_mode) if "minimap_rotation_mode" in _ss else 0,
		}, false)
		_apply_preview_widget(_pv_minimap, "minimap")
	if _pv_editor_overlay and is_instance_valid(_pv_editor_overlay):
		_pv_editor_overlay.queue_redraw()


func _get_preview_widget_ctrl(wid: String) -> Control:
	match wid:
		"hp":
			return _pv_hp
		"sticks":
			return _pv_sticks
		"speed":
			return _pv_speed
		"football_score":
			return _pv_football
		"duel_self":
			return _pv_duel_self
		"duel_opp":
			return _pv_duel_opp
		"duel_timer":
			return _pv_duel_timer
		"duel_bounty":
			return _pv_duel_bounty
		"duel_slowdown":
			return _pv_duel_slowdown
		"chat":
			return _pv_chat
		"killfeed":
			return _pv_killfeed
		"minimap":
			return _pv_minimap
	return null


func _get_preview_widget_rect(wid: String) -> Rect2:
	var ctrl: Control = _get_preview_widget_ctrl(wid)
	if not ctrl or not is_instance_valid(ctrl):
		return Rect2()
	var sz: Vector2 = ctrl.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		sz = ctrl.get_combined_minimum_size()
	var origin: Vector2 = ctrl.position + ctrl.pivot_offset - ctrl.pivot_offset * ctrl.scale
	return Rect2(origin, sz * ctrl.scale)


func _get_handle_points(r: Rect2) -> Array[Vector2]:
	return [
		r.position,
		Vector2(r.end.x, r.position.y),
		r.end,
		Vector2(r.position.x, r.end.y),
	]


func _get_overlay_inv_scale() -> float:
	var hud_sc: float = _virtual_hud.scale.x if (_virtual_hud and _virtual_hud.scale.x > 0.05) else 1.0
	return 1.0 / clampf(hud_sc, 0.2, 2.0)


func _hit_test_handle(pos: Vector2, wid: String) -> int:
	if not _is_widget_visible_in_mode(wid):
		return -1
	var r: Rect2 = _get_preview_widget_rect(wid)
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return -1
	var inv_sc: float = _get_overlay_inv_scale()
	var corners: Array[Vector2] = _get_handle_points(r.grow(3.0 * inv_sc))
	var hit_r: float = maxf(HANDLE_HIT_RADIUS, 12.0 * inv_sc)
	for i in range(corners.size()):
		if pos.distance_to(corners[i]) <= hit_r:
			return i
	return -1


func _hit_test_widget(pos: Vector2) -> String:
	var sel_id: String = _selected_widget_id()
	var inv_sc: float = _get_overlay_inv_scale()
	if _is_widget_visible_in_mode(sel_id) and _get_preview_widget_rect(sel_id).grow(3.0 * inv_sc).has_point(pos):
		return sel_id
	if sel_id != "minimap" and _is_widget_visible_in_mode("minimap") and _get_preview_widget_rect("minimap").grow(2.0 * inv_sc).has_point(pos):
		return "minimap"
	for i in range(WIDGET_ORDER.size() - 1, -1, -1):
		var wid: String = WIDGET_ORDER[i]
		if wid == sel_id or not _is_widget_visible_in_mode(wid):
			continue
		if _get_preview_widget_rect(wid).grow(2.0 * inv_sc).has_point(pos):
			return wid
	return ""


func _select_widget_by_id(wid: String) -> void:
	if not _is_widget_visible_in_mode(wid):
		var target_mode: String = _preferred_mode_for_widget(wid)
		if target_mode != _preview_mode:
			_preview_mode = target_mode
			_apply_preview_mode_visuals()
			_rebuild_active_widget_list()
	if wid == "minimap":
		_selected_override_wid = "minimap"
		_updating_sliders = true
		_sync_selected_widget_controls()
		_updating_sliders = false
		if _pv_editor_overlay and is_instance_valid(_pv_editor_overlay):
			_pv_editor_overlay.queue_redraw()
		return
	var idx: int = WIDGET_ORDER.find(wid)
	if idx < 0:
		return
	_selected_override_wid = ""
	_updating_sliders = true
	if _opt_widget:
		_opt_widget.select(idx)
	_sync_selected_widget_controls()
	_updating_sliders = false
	if _pv_editor_overlay and is_instance_valid(_pv_editor_overlay):
		_pv_editor_overlay.queue_redraw()


func _apply_drag_snap(wid: String, raw_off_virt: Vector2) -> Vector2:
	_snap_guide_x = -1.0
	_snap_guide_y = -1.0
	if not _snap_enabled or Input.is_key_pressed(KEY_ALT):
		return raw_off_virt
	var ctrl: Control = _get_preview_widget_ctrl(wid)
	if not ctrl or not is_instance_valid(ctrl) or not _ss:
		return raw_off_virt
	var cfg: Dictionary = _ss.get_hud_widget_cfg(wid) if _ss.has_method("get_hud_widget_cfg") else {}
	var sc: float = clampf(float(cfg.get("scale", 1.0)), 0.5, 2.0)
	var sz: Vector2 = ctrl.size
	if sz.x <= 1.0 or sz.y <= 1.0:
		sz = ctrl.get_combined_minimum_size()
	var base_pos: Vector2 = _pv_base_pos.get(wid, ctrl.position)
	var vp_sz := Vector2(_vp_w, _vp_h)
	var off_px: Vector2 = _ss.virtual_offset_to_viewport(raw_off_virt, vp_sz) if _ss.has_method("virtual_offset_to_viewport") else raw_off_virt
	var origin: Vector2 = base_pos + ctrl.pivot_offset - ctrl.pivot_offset * sc + off_px
	var r := Rect2(origin, sz * sc)

	var safe_m: float = float(UI.HUD_SAFE_MARGIN)
	var thresh: float = SNAP_THRESHOLD_PX
	var x_targets: Array[Array] = [
		[r.position.x, safe_m],
		[r.end.x, _vp_w - safe_m],
		[r.get_center().x, _vp_w * 0.5],
	]
	var best_dx: float = 0.0
	var best_dist_x: float = thresh + 0.01
	for pair in x_targets:
		var delta: float = float(pair[1]) - float(pair[0])
		if absf(delta) < best_dist_x:
			best_dist_x = absf(delta)
			best_dx = delta
			_snap_guide_x = float(pair[1])
	if best_dist_x > thresh:
		_snap_guide_x = -1.0
	else:
		off_px.x += best_dx

	var y_targets: Array[Array] = [
		[r.position.y, safe_m],
		[r.end.y, _vp_h - safe_m],
		[r.get_center().y, _vp_h * 0.5],
	]
	var best_dy: float = 0.0
	var best_dist_y: float = thresh + 0.01
	for pair in y_targets:
		var delta_y: float = float(pair[1]) - float(pair[0])
		if absf(delta_y) < best_dist_y:
			best_dist_y = absf(delta_y)
			best_dy = delta_y
			_snap_guide_y = float(pair[1])
	if best_dist_y > thresh:
		_snap_guide_y = -1.0
	else:
		off_px.y += best_dy

	return Vector2(
		roundf(off_px.x * (VIRTUAL_W / maxf(1.0, _vp_w))),
		roundf(off_px.y * (VIRTUAL_H / maxf(1.0, _vp_h)))
	)


func _on_editor_overlay_mouse_exited() -> void:
	if _drag_mode == DragMode.NONE:
		_hover_widget_id = ""
		_hover_handle = -1
		if _pv_editor_overlay and is_instance_valid(_pv_editor_overlay):
			_pv_editor_overlay.mouse_default_cursor_shape = Control.CURSOR_ARROW
			_pv_editor_overlay.queue_redraw()


func _on_draw_editor_overlay() -> void:
	if not is_visible_in_tree():
		return
	if not _pv_editor_overlay or not is_instance_valid(_pv_editor_overlay):
		return
	var inv_sc: float = _get_overlay_inv_scale()
	if _drag_mode == DragMode.MOVE:
		var safe_m: float = float(UI.HUD_SAFE_MARGIN)
		var safe_rect := Rect2(safe_m, safe_m, maxf(0.0, _vp_w - safe_m * 2.0), maxf(0.0, _vp_h - safe_m * 2.0))
		_pv_editor_overlay.draw_rect(safe_rect, Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.25), false, 1.5 * inv_sc)
		if _snap_guide_x >= 0.0:
			_pv_editor_overlay.draw_line(Vector2(_snap_guide_x, 0.0), Vector2(_snap_guide_x, _vp_h), UI.ACCENT_PRIMARY, 2.0 * inv_sc)
		if _snap_guide_y >= 0.0:
			_pv_editor_overlay.draw_line(Vector2(0.0, _snap_guide_y), Vector2(_vp_w, _snap_guide_y), UI.ACCENT_PRIMARY, 2.0 * inv_sc)

	var sel_id: String = _selected_widget_id()
	if not _hover_widget_id.is_empty() and _hover_widget_id != sel_id and _is_widget_visible_in_mode(_hover_widget_id):
		var hr: Rect2 = _get_preview_widget_rect(_hover_widget_id).grow(2.0 * inv_sc)
		if hr.size.x > 0.0 and hr.size.y > 0.0:
			_pv_editor_overlay.draw_rect(hr, Color(1.0, 1.0, 1.0, 0.35), false, 1.5 * inv_sc)

	if not _is_widget_visible_in_mode(sel_id):
		return
	var sr: Rect2 = _get_preview_widget_rect(sel_id)
	if sr.size.x <= 0.0 or sr.size.y <= 0.0:
		return
	var r: Rect2 = sr.grow(3.0 * inv_sc)
	_pv_editor_overlay.draw_rect(r, Color(0.0, 0.0, 0.0, 0.80), false, 4.0 * inv_sc)
	_pv_editor_overlay.draw_rect(r, UI.ACCENT_PRIMARY, false, 2.0 * inv_sc)

	var corners: Array[Vector2] = _get_handle_points(r)
	var vis_sz: float = HANDLE_VISUAL_SIZE * inv_sc
	var half: float = vis_sz * 0.5
	for i in range(corners.size()):
		var c: Vector2 = corners[i]
		var h_rect := Rect2(c - Vector2(half, half), Vector2(vis_sz, vis_sz))
		var is_active: bool = (_drag_mode == DragMode.RESIZE and _drag_handle == i) or (_drag_mode == DragMode.NONE and _hover_handle == i)
		_pv_editor_overlay.draw_rect(h_rect, UI.ACCENT_PRIMARY if is_active else Color.WHITE, true)
		_pv_editor_overlay.draw_rect(h_rect, Color(0.05, 0.06, 0.08, 0.95), false, 1.5 * inv_sc)


func _update_hover_cursor(pos: Vector2) -> void:
	var sel_id: String = _selected_widget_id()
	_hover_handle = _hit_test_handle(pos, sel_id)
	if _hover_handle >= 0:
		_hover_widget_id = sel_id
		if _hover_handle == 0 or _hover_handle == 2:
			_pv_editor_overlay.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
		else:
			_pv_editor_overlay.mouse_default_cursor_shape = Control.CURSOR_BDIAGSIZE
	else:
		_hover_widget_id = _hit_test_widget(pos)
		_pv_editor_overlay.mouse_default_cursor_shape = Control.CURSOR_MOVE if not _hover_widget_id.is_empty() else Control.CURSOR_ARROW
	_pv_editor_overlay.queue_redraw()


func _on_editor_overlay_gui_input(event: InputEvent) -> void:
	if not _ss or not _pv_editor_overlay:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				var sel_id: String = _selected_widget_id()
				var h_idx: int = _hit_test_handle(mb.position, sel_id)
				if h_idx >= 0:
					var inv_sc: float = _get_overlay_inv_scale()
					var r: Rect2 = _get_preview_widget_rect(sel_id).grow(3.0 * inv_sc)
					var corners: Array[Vector2] = _get_handle_points(r)
					var cfg_r: Dictionary = _ss.get_hud_widget_cfg(sel_id)
					_drag_mode = DragMode.RESIZE
					_drag_widget_id = sel_id
					_drag_handle = h_idx
					_drag_start_scale = float(cfg_r.get("scale", 1.0))
					_drag_opp_corner = corners[(h_idx + 2) % 4]
					_drag_start_diag = corners[h_idx] - _drag_opp_corner
					_pv_editor_overlay.accept_event()
					_pv_editor_overlay.queue_redraw()
					return
				var hit_wid: String = _hit_test_widget(mb.position)
				if not hit_wid.is_empty():
					_select_widget_by_id(hit_wid)
					var cfg_m: Dictionary = _ss.get_hud_widget_cfg(hit_wid)
					_drag_mode = DragMode.MOVE
					_drag_widget_id = hit_wid
					_drag_handle = -1
					_drag_start_pos = mb.position
					_drag_start_offset = cfg_m.get("offset", Vector2.ZERO)
					_snap_guide_x = -1.0
					_snap_guide_y = -1.0
					_pv_editor_overlay.mouse_default_cursor_shape = Control.CURSOR_MOVE
					_pv_editor_overlay.accept_event()
					_pv_editor_overlay.queue_redraw()
					return
			else:
				if _drag_mode != DragMode.NONE:
					var finished_wid: String = _drag_widget_id
					_drag_mode = DragMode.NONE
					_drag_handle = -1
					_drag_widget_id = ""
					_snap_guide_x = -1.0
					_snap_guide_y = -1.0
					_pending_save = false
					if _save_debounce_timer and is_instance_valid(_save_debounce_timer):
						_save_debounce_timer.stop()
					_ss.save_settings()
					if _ss.has_method("_emit_hud_widget_signals"):
						_ss._emit_hud_widget_signals(finished_wid)
					else:
						_ss.hud_visual_settings_changed.emit()
					_update_hover_cursor(mb.position)
					_pv_editor_overlay.accept_event()
					return
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _drag_mode == DragMode.MOVE and not _drag_widget_id.is_empty():
			var delta_virt := Vector2(
				(mm.position.x - _drag_start_pos.x) * (1920.0 / maxf(1.0, _vp_w)),
				(mm.position.y - _drag_start_pos.y) * (1080.0 / maxf(1.0, _vp_h))
			)
			var raw_off := Vector2(
				roundf(_drag_start_offset.x + delta_virt.x),
				roundf(_drag_start_offset.y + delta_virt.y)
			)
			var new_off: Vector2 = _apply_drag_snap(_drag_widget_id, raw_off)
			_updating_sliders = true
			if _ss.has_method("set_hud_widget_cfg"):
				_ss.set_hud_widget_cfg(_drag_widget_id, {"offset": new_off}, false)
			if _ss.has_method("_emit_hud_widget_signals"):
				_ss._emit_hud_widget_signals(_drag_widget_id)
			else:
				_ss.hud_visual_settings_changed.emit()
			_updating_sliders = false
			_sync_from_settings()
			_pv_editor_overlay.accept_event()
			return
		elif _drag_mode == DragMode.RESIZE and not _drag_widget_id.is_empty():
			var diag_len: float = maxf(16.0, _drag_start_diag.length())
			var dir: Vector2 = _drag_start_diag / diag_len
			var cur_vec: Vector2 = mm.position - _drag_opp_corner
			var ratio: float = cur_vec.dot(dir) / diag_len
			var new_sc: float = snappedf(clampf(_drag_start_scale * ratio, 0.50, 2.00), 0.01)
			_updating_sliders = true
			if _ss.has_method("set_hud_widget_cfg"):
				_ss.set_hud_widget_cfg(_drag_widget_id, {"scale": new_sc}, false)
			if _ss.has_method("_emit_hud_widget_signals"):
				_ss._emit_hud_widget_signals(_drag_widget_id)
			else:
				_ss.hud_visual_settings_changed.emit()
			_updating_sliders = false
			_sync_from_settings()
			_pv_editor_overlay.accept_event()
			return
		else:
			_update_hover_cursor(mm.position)
