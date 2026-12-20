class_name PlayerCardScreen extends Control
const I18nScript = preload("res://scripts/core/i18n.gd")

## Экран Карточки игрока («Acid Volt», Вариант А):
## верхний переключатель СЕТЕВАЯ (+ Все / Обычная / Серьёзная) / ОДИНОЧНАЯ,
## 4 главные вкладки (ОБЗОР / ФУТБОЛ / ДУЭЛЬ / ЗАМОРОЗКА) и подвкладки Сводка / Карты / Стики.

signal closed()

const UITheme = preload("res://ui/theme/ui_theme.tres")
const OswaldBoldFont = preload("res://ui/fonts/Oswald-Bold.ttf")
const RadarChartScript = preload("res://scripts/ui/radar_chart.gd")
const StickHeatmapScript = preload("res://scripts/ui/stick_heatmap_view.gd")
const CalcScript = preload("res://scripts/stats/player_stats_calculator.gd")
const ConfirmDialogScene = preload("res://ui/components/confirm_dialog.tscn")
const DemoFormatScript = preload("res://scripts/demo/demo_format.gd")
const AvatarServiceScript = preload("res://scripts/core/avatar_service.gd")

const MAIN_TABS: Array[Array] = [
	["overview", "OVERVIEW"],
	["football", "FOOTBALL"],
	["duel", "DUEL"],
	["freeze", "FREEZE TAG"],
]

const MODE_SUBTABS: Array[Array] = [
	["summary", "SUMMARY"],
	["maps", "MAPS"],
	["sticks", "STICKS"],
]

const MODE_COLORS: Dictionary = {
	"football": UI.ACCENT_PRIMARY,
	"duel": UI.STATE_WARNING,
	"freeze": UI.STATE_FREEZE,
}

# Фильтры
var _filter_scope: String = "net" # "net" | "solo"
var _filter_net_kind: String = "all" # "all" | "casual" | "serious"
var _filter_input: String = "all" # "all" | "pad" | "kbm"
var _filter_days: int = -1 # -1 | 30 | 7 | 0
var _filter_map_id: String = ""
var _active_main_tab: String = "overview" # "overview" | "football" | "duel" | "freeze"
var _active_mode_subtab: String = "summary" # "summary" | "maps" | "sticks"
var _user_chose_scope: bool = false
var _show_trend_line: bool = true

# Сравнение с другим игроком
var _compare_name: String = ""
var _compare_card: Dictionary = {}
var _compare_peer_id: int = -1
var _compare_avatar_hash: String = ""

# Шапка и глобальные фильтры
var _pilot_badge: PanelContainer = null
var _avatar_widget: PanelContainer = null
var _lbl_pilot_name: Label = null
var _lbl_trust_badge: Label = null
var _btn_clear_compare: Button = null
var _btn_clear_map: Button = null

var _filter_panel: PanelContainer = null
var _scope_btns: Dictionary = {}
var _net_subfilter_box: HBoxContainer = null
var _net_kind_btns: Dictionary = {}
var _period_select: OptionButton = null
var _input_select: OptionButton = null
var _main_tab_btns: Dictionary = {}

# Представления главных вкладок
var _overview_view: ScrollContainer = null
var _mode_view: VBoxContainer = null
var _mode_subtab_btns: Dictionary = {}
var _mode_summary_view: ScrollContainer = null
var _mode_maps_view: VBoxContainer = null
var _mode_sticks_view: VBoxContainer = null

# Виджеты вкладки ОБЗОР
var _ov_kpi_tiles: Array[Dictionary] = []
var _ov_mode_cards: Dictionary = {}
var _ov_form_row: HBoxContainer = null
var _ov_recent_vb: VBoxContainer = null

# Виджеты вкладок режимов (СВОДКА)
var _mode_kpi_tiles: Array[Dictionary] = []
var _mode_completion_tile: Dictionary = {}
var _lbl_trend: Label = null
var _btn_toggle_trend: Button = null
var _radar_chart: Control = null
var _legend_cmp_box: HBoxContainer = null
var _legend_cmp_lbl: Label = null
var _radar_details_grid: GridContainer = null
var _lbl_arch_title: Label = null
var _lbl_arch_desc: Label = null
var _arch_reasons_vb: VBoxContainer = null
var _mode_form_row: HBoxContainer = null
var _mode_recent_vb: VBoxContainer = null

# Виджеты подвкладки КАРТЫ
var _lbl_mode_extra: Label = null
var _maps_list_vb: VBoxContainer = null

# Виджеты подвкладки СТИКИ
var _btn_stick_tools_toggle: Button = null
var _stick_tools_panel: PanelContainer = null
var _stick_tools_open: bool = false
var _heatmap_view: VBoxContainer = null
var _lbl_heatmap_input_hint: Label = null
var _stick_map_select: OptionButton = null
var _selected_stick_map_key: String = ""
var _stick_demo_box: HBoxContainer = null
var _stick_demo_select: OptionButton = null
var _stick_demo_player_lbl: Label = null
var _stick_demo_player_select: OptionButton = null
var _selected_demo_path: String = ""
var _selected_demo_pid: int = -1
var _demos_cache_loaded: bool = false
var _demos_meta_list: Array = []
var _demo_filter_row: HBoxContainer = null
var _demo_filter_mode_btns: Dictionary = {}
var _demo_filter_mode: String = "all"
var _demo_filter_map_select: OptionButton = null
var _demo_filter_map_name: String = ""
var _demo_filter_date_select: OptionButton = null
var _demo_filter_date_val: String = ""
var _stick_clear_box: HBoxContainer = null
var _stick_clear_select: OptionButton = null
var _btn_stick_clear: Button = null
var _confirm_dialog: AcidConfirmDialog = null
var _pending_clear_action: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UITheme
	_build_ui()
	_confirm_dialog = ConfirmDialogScene.instantiate() as AcidConfirmDialog
	add_child(_confirm_dialog)
	_confirm_dialog.confirmed.connect(_on_stick_clear_confirmed)
	visibility_changed.connect(_on_visibility_changed)
	var stats: Node = get_node_or_null("/root/StatsService")
	if stats != null and stats.has_signal("profile_updated"):
		stats.profile_updated.connect(refresh_all)
	var ss: Node = get_node_or_null("/root/SettingsService")
	if ss != null and ss.has_signal("avatar_settings_changed"):
		ss.avatar_settings_changed.connect(_refresh_header_avatar)
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_signal("avatars_updated"):
		nm.avatars_updated.connect(func(_d: Dictionary) -> void: _refresh_header_avatar())
	_auto_select_scope_if_needed()
	_apply_tab_visibility()
	refresh_all()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if _confirm_dialog != null and _confirm_dialog.visible:
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_back_pressed()


func _on_visibility_changed() -> void:
	if visible:
		_demos_cache_loaded = false
		_auto_select_scope_if_needed()
		refresh_all()


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = UI.BG_MAIN
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var mg := MarginContainer.new()
	mg.set_anchors_preset(Control.PRESET_FULL_RECT)
	mg.add_theme_constant_override("margin_left", UI.SPACE_24)
	mg.add_theme_constant_override("margin_right", UI.SPACE_24)
	mg.add_theme_constant_override("margin_top", UI.SPACE_16)
	mg.add_theme_constant_override("margin_bottom", UI.SPACE_16)
	add_child(mg)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 12)
	mg.add_child(root_vb)

	# --- 1. Шапка: Назад, Пилот + Аватар, Сравнение, Подпись ---
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", UI.SPACE_16)
	root_vb.add_child(hdr)

	var back_btn := Button.new()
	back_btn.text = I18nScript.t("← BACK")
	back_btn.theme_type_variation = &"ButtonSecondary"
	back_btn.focus_mode = Control.FOCUS_NONE
	back_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	back_btn.custom_minimum_size = Vector2(130, UI.MIN_CLICK_H)
	back_btn.pressed.connect(_on_back_pressed)
	hdr.add_child(back_btn)

	_pilot_badge = PanelContainer.new()
	_style_pilot_badge(UI.ACCENT_PRIMARY)
	hdr.add_child(_pilot_badge)

	var pilot_hb := HBoxContainer.new()
	pilot_hb.add_theme_constant_override("separation", 10)
	_pilot_badge.add_child(pilot_hb)

	_avatar_widget = AvatarServiceScript.build_avatar_widget(AvatarServiceScript.get_local_texture(), 40, UI.ACCENT_PRIMARY)
	pilot_hb.add_child(_avatar_widget)

	_lbl_pilot_name = Label.new()
	_lbl_pilot_name.text = I18nScript.t("Pilot")
	_lbl_pilot_name.add_theme_font_override("font", OswaldBoldFont)
	_lbl_pilot_name.add_theme_font_size_override("font_size", 24)
	_lbl_pilot_name.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	_lbl_pilot_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	pilot_hb.add_child(_lbl_pilot_name)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(spacer)

	_btn_clear_compare = _make_filter_chip_btn(I18nScript.t("Compare ✕"), UI.STATE_WARNING, UI.MIN_CLICK_H)
	_btn_clear_compare.visible = false
	_btn_clear_compare.pressed.connect(clear_compare)
	hdr.add_child(_btn_clear_compare)

	_lbl_trust_badge = Label.new()
	_lbl_trust_badge.text = I18nScript.t("SIGNATURE: VERIFIED")
	_lbl_trust_badge.theme_type_variation = &"LabelCaption"
	hdr.add_child(_lbl_trust_badge)

	# --- 2. Панель фильтров (1-в-1 с Повторами) ---
	_filter_panel = PanelContainer.new()
	_filter_panel.theme_type_variation = &"PanelCard"
	root_vb.add_child(_filter_panel)

	var f_mg := MarginContainer.new()
	f_mg.add_theme_constant_override("margin_left", 14)
	f_mg.add_theme_constant_override("margin_right", 14)
	f_mg.add_theme_constant_override("margin_top", 6)
	f_mg.add_theme_constant_override("margin_bottom", 6)
	_filter_panel.add_child(f_mg)

	var f_hb := HBoxContainer.new()
	f_hb.add_theme_constant_override("separation", 12)
	f_mg.add_child(f_hb)

	var scope_box := HBoxContainer.new()
	scope_box.add_theme_constant_override("separation", 6)
	f_hb.add_child(scope_box)

	for sc_spec: Array in [["net", I18nScript.t("ONLINE")], ["solo", I18nScript.t("SOLO")]]:
		var sc_key: String = str(sc_spec[0])
		var sc_btn := _make_filter_chip_btn(str(sc_spec[1]), UI.ACCENT_PRIMARY, UI.MIN_CLICK_H)
		sc_btn.pressed.connect(set_scope_filter.bind(sc_key))
		scope_box.add_child(sc_btn)
		_scope_btns[sc_key] = sc_btn

	_net_subfilter_box = HBoxContainer.new()
	_net_subfilter_box.add_theme_constant_override("separation", 6)
	f_hb.add_child(_net_subfilter_box)

	for nk_spec: Array in [
		["all", I18nScript.t("All"), UI.ACCENT_PRIMARY],
		["casual", I18nScript.t("Casual"), UI.ACCENT_PRIMARY],
		["serious", I18nScript.t("Serious"), UI.STATE_WARNING],
	]:
		var nk_key: String = str(nk_spec[0])
		var nk_col := nk_spec[2] as Color
		var nk_btn := _make_filter_chip_btn(str(nk_spec[1]), nk_col, UI.MIN_CLICK_H)
		nk_btn.pressed.connect(set_net_kind_filter.bind(nk_key))
		_net_subfilter_box.add_child(nk_btn)
		_net_kind_btns[nk_key] = nk_btn

	_btn_clear_map = _make_filter_chip_btn(I18nScript.t("Map ✕"), UI.STATE_FREEZE, UI.MIN_CLICK_H)
	_btn_clear_map.custom_minimum_size = Vector2(0.0, UI.MIN_CLICK_H)
	_btn_clear_map.clip_text = true
	_btn_clear_map.visible = false
	_btn_clear_map.pressed.connect(func() -> void:
		_filter_map_id = ""
		refresh_all()
	)
	f_hb.add_child(_btn_clear_map)

	var f_sp := Control.new()
	f_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f_hb.add_child(f_sp)

	# Справа компактные выпадающие списки Период и Управление
	var per_lbl := Label.new()
	per_lbl.text = I18nScript.t("Period:")
	per_lbl.theme_type_variation = &"LabelCaption"
	per_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	f_hb.add_child(per_lbl)

	_period_select = OptionButton.new()
	_period_select.theme_type_variation = &"OptionButtonDefault"
	_period_select.custom_minimum_size = Vector2(132, UI.MIN_CLICK_H)
	for p_item: Array in [[-1, I18nScript.t("All time")], [30, I18nScript.t("30 days")], [7, I18nScript.t("7 days")], [0, I18nScript.t("Session")]]:
		var p_idx: int = _period_select.item_count
		_period_select.add_item(str(p_item[1]), p_idx)
		_period_select.set_item_metadata(p_idx, int(p_item[0]))
	_period_select.item_selected.connect(_on_period_option_selected)
	f_hb.add_child(_period_select)

	var inp_lbl := Label.new()
	inp_lbl.text = I18nScript.t("Controls:")
	inp_lbl.theme_type_variation = &"LabelCaption"
	inp_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	f_hb.add_child(inp_lbl)

	_input_select = OptionButton.new()
	_input_select.theme_type_variation = &"OptionButtonDefault"
	_input_select.custom_minimum_size = Vector2(142, UI.MIN_CLICK_H)
	for i_item: Array in [["all", I18nScript.t("All")], ["pad", I18nScript.t("Controller")], ["kbm", I18nScript.t("KB+M")]]:
		var i_idx: int = _input_select.item_count
		_input_select.add_item(str(i_item[1]), i_idx)
		_input_select.set_item_metadata(i_idx, str(i_item[0]))
	_input_select.item_selected.connect(_on_input_option_selected)
	f_hb.add_child(_input_select)

	# --- 3. 4 главные вкладки с 4 px лаймовым подчёркиванием ---
	var tabs_hb := HBoxContainer.new()
	tabs_hb.add_theme_constant_override("separation", UI.SPACE_8)
	root_vb.add_child(tabs_hb)

	for tab_spec: Array in MAIN_TABS:
		var t_key: String = str(tab_spec[0])
		var t_btn := Button.new()
		t_btn.text = I18nScript.t(str(tab_spec[1]))
		t_btn.focus_mode = Control.FOCUS_NONE
		t_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		t_btn.custom_minimum_size = Vector2(150, UI.TAB_H)
		t_btn.add_theme_font_override("font", OswaldBoldFont)
		t_btn.add_theme_font_size_override("font_size", 18)
		t_btn.pressed.connect(set_main_tab.bind(t_key))
		tabs_hb.add_child(t_btn)
		_main_tab_btns[t_key] = t_btn

	# --- 4. Контейнер содержимого ---
	var content_root := Control.new()
	content_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vb.add_child(content_root)

	_overview_view = _build_overview_tab(content_root)
	_mode_view = _build_mode_tab(content_root)


func _style_pilot_badge(border_col: Color) -> void:
	if _pilot_badge == null:
		return
	var sb := ChamferStyleBox.new()
	sb.fill_color = UI.BG_PANEL
	sb.border_color = border_col
	sb.border_width = UI.BORDER_W
	sb.cut_size = UI.CUT_SM
	sb.content_margin_left = 12.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	_pilot_badge.add_theme_stylebox_override("panel", sb)


func _make_filter_chip_btn(txt: String, accent_col: Color, min_h: float = UI.MIN_CLICK_H) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(0.0, min_h)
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


func _style_main_tab_btn(b: Button, active: bool) -> void:
	if b == null or not is_instance_valid(b):
		return
	var sb_n := ChamferStyleBox.new()
	sb_n.underline_only = true
	sb_n.underline_color = UI.ACCENT_PRIMARY
	sb_n.underline_height = 4.0 if active else 0.0
	sb_n.cut_size = UI.CUT_SM
	sb_n.cut_corners = ChamferStyleBox.CornerMask.TOP_ONLY
	sb_n.fill_color = Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.08) if active else Color(0.0, 0.0, 0.0, 0.0)
	sb_n.content_margin_left = 16.0
	sb_n.content_margin_right = 16.0
	sb_n.content_margin_top = 6.0
	sb_n.content_margin_bottom = 10.0

	var sb_h := sb_n.duplicate() as ChamferStyleBox
	sb_h.fill_color = Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.14 if active else 0.05)

	b.add_theme_stylebox_override("normal", sb_n)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb_h)
	b.add_theme_stylebox_override("focus", sb_h)
	var fg: Color = UI.ACCENT_PRIMARY if active else UI.TEXT_SECONDARY
	b.add_theme_color_override("font_color", fg)
	b.add_theme_color_override("font_hover_color", UI.ACCENT_PRIMARY if active else UI.TEXT_PRIMARY)
	b.add_theme_color_override("font_pressed_color", fg)


func _make_kpi_tile(parent: Control, caption: String, accent_col: Color = UI.TEXT_PRIMARY) -> Dictionary:
	var panel := PanelContainer.new()
	var sb := ChamferStyleBox.new()
	sb.fill_color = UI.BG_PANEL
	sb.border_color = UI.BORDER_DEFAULT
	sb.border_width = 1.5
	sb.cut_size = UI.CUT_SM
	sb.content_margin_left = 14.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 10.0
	panel.add_theme_stylebox_override("panel", sb)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	panel.add_child(vb)

	var lbl_cap := Label.new()
	lbl_cap.text = caption
	lbl_cap.theme_type_variation = &"LabelCaption"
	lbl_cap.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	lbl_cap.clip_text = true
	vb.add_child(lbl_cap)

	var lbl_val := Label.new()
	lbl_val.text = "0"
	lbl_val.add_theme_font_override("font", OswaldBoldFont)
	lbl_val.add_theme_font_size_override("font_size", 28)
	lbl_val.add_theme_color_override("font_color", accent_col)
	lbl_val.clip_text = true
	vb.add_child(lbl_val)

	var lbl_sub := Label.new()
	lbl_sub.text = ""
	lbl_sub.theme_type_variation = &"LabelCaption"
	lbl_sub.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	lbl_sub.clip_text = true
	vb.add_child(lbl_sub)

	return {"panel": panel, "cap": lbl_cap, "val": lbl_val, "sub": lbl_sub}


func _build_overview_tab(parent: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 12)
	scroll.add_child(vb)

	# 1. 4 главные плитки KPI
	var kpi_hb := HBoxContainer.new()
	kpi_hb.add_theme_constant_override("separation", 12)
	vb.add_child(kpi_hb)

	_ov_kpi_tiles.clear()
	_ov_kpi_tiles.append(_make_kpi_tile(kpi_hb, I18nScript.t("MATCHES PLAYED"), UI.ACCENT_PRIMARY))
	_ov_kpi_tiles.append(_make_kpi_tile(kpi_hb, I18nScript.t("TOTAL FLIGHT TIME"), UI.TEXT_PRIMARY))
	_ov_kpi_tiles.append(_make_kpi_tile(kpi_hb, I18nScript.t("FAVORITE MODE"), UI.STATE_WARNING))
	_ov_kpi_tiles.append(_make_kpi_tile(kpi_hb, I18nScript.t("FLIGHT CLEANLINESS"), UI.STATE_FREEZE))

	# 2. 3 кликабельные мини-карточки режимов
	var modes_hb := HBoxContainer.new()
	modes_hb.add_theme_constant_override("separation", 12)
	vb.add_child(modes_hb)

	for mk: String in CalcScript.MODE_KEYS:
		var m_col: Color = MODE_COLORS.get(mk, UI.ACCENT_PRIMARY) as Color
		var card := _build_overview_mode_card(modes_hb, mk, m_col)
		_ov_mode_cards[mk] = card

	# 3. Лента последних матчей Обзора
	var hist_card := PanelContainer.new()
	hist_card.theme_type_variation = &"PanelCard"
	hist_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hist_card.custom_minimum_size = Vector2(0, 180)
	vb.add_child(hist_card)

	var h_mg := MarginContainer.new()
	h_mg.add_theme_constant_override("margin_left", UI.SPACE_16)
	h_mg.add_theme_constant_override("margin_right", UI.SPACE_16)
	h_mg.add_theme_constant_override("margin_top", 12)
	h_mg.add_theme_constant_override("margin_bottom", 12)
	hist_card.add_child(h_mg)

	var h_vb := VBoxContainer.new()
	h_vb.add_theme_constant_override("separation", UI.SPACE_8)
	h_mg.add_child(h_vb)

	var form_hdr := HBoxContainer.new()
	form_hdr.add_theme_constant_override("separation", UI.SPACE_16)
	h_vb.add_child(form_hdr)

	var form_cap := Label.new()
	form_cap.text = I18nScript.t("RECENT MATCHES (ALL MODES)")
	form_cap.theme_type_variation = &"LabelCaption"
	form_cap.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	form_hdr.add_child(form_cap)

	_ov_form_row = HBoxContainer.new()
	_ov_form_row.add_theme_constant_override("separation", UI.SPACE_4)
	form_hdr.add_child(_ov_form_row)

	var r_scroll := ScrollContainer.new()
	r_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	r_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h_vb.add_child(r_scroll)

	_ov_recent_vb = VBoxContainer.new()
	_ov_recent_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ov_recent_vb.add_theme_constant_override("separation", UI.SPACE_4)
	r_scroll.add_child(_ov_recent_vb)

	return scroll


func _build_overview_mode_card(parent: Control, mode_key: String, accent_col: Color) -> Dictionary:
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 128)
	btn.pressed.connect(set_main_tab.bind(mode_key))

	var sb_n := ChamferStyleBox.new()
	sb_n.fill_color = UI.BG_PANEL
	sb_n.border_color = Color(accent_col.r, accent_col.g, accent_col.b, 0.55)
	sb_n.border_width = 1.5
	sb_n.cut_size = UI.CUT_PANEL
	sb_n.content_margin_left = 16.0
	sb_n.content_margin_right = 16.0
	sb_n.content_margin_top = 12.0
	sb_n.content_margin_bottom = 12.0

	var sb_h := sb_n.duplicate() as ChamferStyleBox
	sb_h.fill_color = UI.BG_PANEL_ALT
	sb_h.border_color = accent_col
	sb_h.border_width = UI.BORDER_W

	btn.add_theme_stylebox_override("normal", sb_n)
	btn.add_theme_stylebox_override("hover", sb_h)
	btn.add_theme_stylebox_override("pressed", sb_h)
	btn.add_theme_stylebox_override("focus", sb_h)
	parent.add_child(btn)

	var mg := MarginContainer.new()
	mg.set_anchors_preset(Control.PRESET_FULL_RECT)
	mg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mg.add_theme_constant_override("margin_left", 16)
	mg.add_theme_constant_override("margin_right", 16)
	mg.add_theme_constant_override("margin_top", 12)
	mg.add_theme_constant_override("margin_bottom", 12)
	btn.add_child(mg)

	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 4)
	mg.add_child(vb)

	var hdr := HBoxContainer.new()
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(hdr)

	var lbl_title := Label.new()
	lbl_title.text = CalcScript.get_mode_title(mode_key).to_upper()
	lbl_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_title.add_theme_font_override("font", OswaldBoldFont)
	lbl_title.add_theme_font_size_override("font_size", 22)
	lbl_title.add_theme_color_override("font_color", accent_col)
	lbl_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(lbl_title)

	var lbl_open := Label.new()
	lbl_open.text = I18nScript.t("OPEN →")
	lbl_open.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_open.theme_type_variation = &"LabelCaption"
	lbl_open.add_theme_color_override("font_color", accent_col)
	hdr.add_child(lbl_open)

	var lbl_record := Label.new()
	lbl_record.text = I18nScript.t("Games: %d • Winrate: %.1f%%") % [0, 0.0]
	lbl_record.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_record.theme_type_variation = &"LabelBody"
	lbl_record.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	vb.add_child(lbl_record)

	var lbl_kpi := Label.new()
	lbl_kpi.text = "—"
	lbl_kpi.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_kpi.theme_type_variation = &"LabelCaption"
	lbl_kpi.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	vb.add_child(lbl_kpi)

	var lbl_arch := Label.new()
	lbl_arch.text = I18nScript.t("Archetype: %s") % I18nScript.t("Rookie")
	lbl_arch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl_arch.theme_type_variation = &"LabelCaption"
	lbl_arch.add_theme_color_override("font_color", accent_col)
	vb.add_child(lbl_arch)

	return {
		"btn": btn,
		"record": lbl_record,
		"kpi": lbl_kpi,
		"arch": lbl_arch,
	}


func _build_mode_tab(parent: Control) -> VBoxContainer:
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 10)
	parent.add_child(root)

	# Полоса подвкладок режима: Сводка / Карты / Стики
	var sub_hb := HBoxContainer.new()
	sub_hb.add_theme_constant_override("separation", 8)
	root.add_child(sub_hb)

	_mode_subtab_btns.clear()
	for st_spec: Array in MODE_SUBTABS:
		var st_key: String = str(st_spec[0])
		var st_btn := _make_filter_chip_btn(I18nScript.t(str(st_spec[1])), UI.ACCENT_PRIMARY, 36.0)
		st_btn.pressed.connect(set_mode_subtab.bind(st_key))
		sub_hb.add_child(st_btn)
		_mode_subtab_btns[st_key] = st_btn

	var sub_sp := Control.new()
	sub_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_hb.add_child(sub_sp)

	var sub_content := Control.new()
	sub_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(sub_content)

	_mode_summary_view = _build_mode_summary_subtab(sub_content)
	_mode_maps_view = _build_maps_tab(sub_content)
	_mode_sticks_view = _build_sticks_tab(sub_content)
	return root


func _build_mode_summary_subtab(parent: Control) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 12)
	scroll.add_child(vb)

	# 1. Полоса 4–5 профильных KPI
	var kpi_hb := HBoxContainer.new()
	kpi_hb.add_theme_constant_override("separation", 10)
	vb.add_child(kpi_hb)

	_mode_kpi_tiles.clear()
	for i in range(4):
		var col: Color = UI.ACCENT_PRIMARY if i == 0 else UI.TEXT_PRIMARY
		_mode_kpi_tiles.append(_make_kpi_tile(kpi_hb, "KPI", col))

	# 5-й бейдж «Доиграно %» (показывается только в «Серьёзной игре»)
	_mode_completion_tile = _make_kpi_tile(kpi_hb, I18nScript.t("COMPLETION"), UI.STATE_WARNING)
	(_mode_completion_tile["panel"] as Control).visible = false

	# 2. Дашборд (2 колонки): слева 6-угольник + расшифровка, справа Архетип + последние матчи
	var dash_hb := HBoxContainer.new()
	dash_hb.add_theme_constant_override("separation", 12)
	dash_hb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(dash_hb)

	# Левая колонка
	var left_panel := PanelContainer.new()
	left_panel.theme_type_variation = &"PanelCard"
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dash_hb.add_child(left_panel)

	var l_mg := MarginContainer.new()
	l_mg.add_theme_constant_override("margin_left", 14)
	l_mg.add_theme_constant_override("margin_right", 14)
	l_mg.add_theme_constant_override("margin_top", 10)
	l_mg.add_theme_constant_override("margin_bottom", 10)
	left_panel.add_child(l_mg)

	var l_vb := VBoxContainer.new()
	l_vb.add_theme_constant_override("separation", 6)
	l_mg.add_child(l_vb)

	var r_hdr := HBoxContainer.new()
	r_hdr.add_theme_constant_override("separation", UI.SPACE_8)
	l_vb.add_child(r_hdr)

	var r_cap := Label.new()
	r_cap.text = I18nScript.t("STYLE PROFILE")
	r_cap.theme_type_variation = &"LabelCaption"
	r_cap.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	r_cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r_hdr.add_child(r_cap)

	_lbl_trend = Label.new()
	_lbl_trend.text = I18nScript.t("— STABLE")
	_lbl_trend.theme_type_variation = &"LabelCaption"
	r_hdr.add_child(_lbl_trend)

	_btn_toggle_trend = _make_filter_chip_btn(I18nScript.t("Trend: ON"), UI.ACCENT_PRIMARY, 32.0)
	_btn_toggle_trend.pressed.connect(_on_toggle_trend_pressed)
	r_hdr.add_child(_btn_toggle_trend)

	_radar_chart = RadarChartScript.new()
	_radar_chart.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_radar_chart.size_flags_vertical = Control.SIZE_EXPAND_FILL
	l_vb.add_child(_radar_chart)

	var leg_hb := HBoxContainer.new()
	leg_hb.add_theme_constant_override("separation", UI.SPACE_16)
	leg_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	l_vb.add_child(leg_hb)

	_add_legend_item(leg_hb, UI.ACCENT_PRIMARY, I18nScript.t("Current"))
	_add_legend_item(leg_hb, Color(UI.ACCENT_SECONDARY.r, UI.ACCENT_SECONDARY.g, UI.ACCENT_SECONDARY.b, 0.7), I18nScript.t("Previous (dashed)"))
	_legend_cmp_box = _add_legend_item(leg_hb, UI.STATE_WARNING, I18nScript.t("Opponent"))
	_legend_cmp_box.visible = false
	_legend_cmp_lbl = _legend_cmp_box.get_child(1) as Label

	# Расшифровка реальных значений по 6 осям
	var det_panel := PanelContainer.new()
	var det_sb := ChamferStyleBox.new()
	det_sb.fill_color = UI.BG_MAIN
	det_sb.border_color = UI.BORDER_DEFAULT
	det_sb.border_width = 1.0
	det_sb.cut_size = UI.CUT_SM
	det_sb.content_margin_left = 10.0
	det_sb.content_margin_right = 10.0
	det_sb.content_margin_top = 6.0
	det_sb.content_margin_bottom = 6.0
	det_panel.add_theme_stylebox_override("panel", det_sb)
	l_vb.add_child(det_panel)

	_radar_details_grid = GridContainer.new()
	_radar_details_grid.columns = 2
	_radar_details_grid.add_theme_constant_override("h_separation", 14)
	_radar_details_grid.add_theme_constant_override("v_separation", 4)
	det_panel.add_child(_radar_details_grid)

	# Правая колонка: Архетип + Лента последних матчей
	var right_vb := VBoxContainer.new()
	right_vb.add_theme_constant_override("separation", 12)
	right_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dash_hb.add_child(right_vb)

	var arch_card := PanelContainer.new()
	arch_card.theme_type_variation = &"PanelCard"
	right_vb.add_child(arch_card)

	var a_mg := MarginContainer.new()
	a_mg.add_theme_constant_override("margin_left", UI.SPACE_16)
	a_mg.add_theme_constant_override("margin_right", UI.SPACE_16)
	a_mg.add_theme_constant_override("margin_top", 12)
	a_mg.add_theme_constant_override("margin_bottom", 12)
	arch_card.add_child(a_mg)

	var a_vb := VBoxContainer.new()
	a_vb.add_theme_constant_override("separation", 4)
	a_mg.add_child(a_vb)

	var arch_cap := Label.new()
	arch_cap.text = I18nScript.t("PILOT ARCHETYPE")
	arch_cap.theme_type_variation = &"LabelCaption"
	arch_cap.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	a_vb.add_child(arch_cap)

	_lbl_arch_title = Label.new()
	_lbl_arch_title.text = I18nScript.t("Rookie")
	_lbl_arch_title.add_theme_font_override("font", OswaldBoldFont)
	_lbl_arch_title.add_theme_font_size_override("font_size", 26)
	_lbl_arch_title.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	a_vb.add_child(_lbl_arch_title)

	_lbl_arch_desc = Label.new()
	_lbl_arch_desc.text = "—"
	_lbl_arch_desc.theme_type_variation = &"LabelBody"
	_lbl_arch_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	a_vb.add_child(_lbl_arch_desc)

	_arch_reasons_vb = VBoxContainer.new()
	_arch_reasons_vb.add_theme_constant_override("separation", 2)
	a_vb.add_child(_arch_reasons_vb)

	# Лента матчей режима
	var hist_card := PanelContainer.new()
	hist_card.theme_type_variation = &"PanelCard"
	hist_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hist_card.custom_minimum_size = Vector2(0, 170)
	right_vb.add_child(hist_card)

	var h_mg := MarginContainer.new()
	h_mg.add_theme_constant_override("margin_left", UI.SPACE_16)
	h_mg.add_theme_constant_override("margin_right", UI.SPACE_16)
	h_mg.add_theme_constant_override("margin_top", 12)
	h_mg.add_theme_constant_override("margin_bottom", 12)
	hist_card.add_child(h_mg)

	var h_vb := VBoxContainer.new()
	h_vb.add_theme_constant_override("separation", UI.SPACE_8)
	h_mg.add_child(h_vb)

	var form_hdr := HBoxContainer.new()
	form_hdr.add_theme_constant_override("separation", UI.SPACE_16)
	h_vb.add_child(form_hdr)

	var form_cap := Label.new()
	form_cap.text = I18nScript.t("FORM (LAST 10)")
	form_cap.theme_type_variation = &"LabelCaption"
	form_cap.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	form_hdr.add_child(form_cap)

	_mode_form_row = HBoxContainer.new()
	_mode_form_row.add_theme_constant_override("separation", UI.SPACE_4)
	form_hdr.add_child(_mode_form_row)

	var m_scroll := ScrollContainer.new()
	m_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	m_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h_vb.add_child(m_scroll)

	_mode_recent_vb = VBoxContainer.new()
	_mode_recent_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_recent_vb.add_theme_constant_override("separation", UI.SPACE_4)
	m_scroll.add_child(_mode_recent_vb)

	return scroll


func _add_legend_item(parent: Control, col: Color, text: String) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	parent.add_child(hb)
	var sw := ColorRect.new()
	sw.color = col
	sw.custom_minimum_size = Vector2(10, 10)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(sw)
	var lbl := Label.new()
	lbl.text = text
	lbl.theme_type_variation = &"LabelCaption"
	lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	hb.add_child(lbl)
	return hb


func _build_maps_tab(parent: Control) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 12)
	parent.add_child(vb)

	var top_card := PanelContainer.new()
	top_card.theme_type_variation = &"PanelCard"
	vb.add_child(top_card)

	var t_mg := MarginContainer.new()
	t_mg.add_theme_constant_override("margin_left", UI.SPACE_16)
	t_mg.add_theme_constant_override("margin_right", UI.SPACE_16)
	t_mg.add_theme_constant_override("margin_top", UI.SPACE_8)
	t_mg.add_theme_constant_override("margin_bottom", UI.SPACE_8)
	top_card.add_child(t_mg)

	var t_hb := HBoxContainer.new()
	t_hb.add_theme_constant_override("separation", UI.SPACE_16)
	t_mg.add_child(t_hb)

	_lbl_mode_extra = Label.new()
	_lbl_mode_extra.text = I18nScript.t("Possession conversion: %.1f%%") % 0.0
	_lbl_mode_extra.theme_type_variation = &"LabelBody"
	_lbl_mode_extra.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_hb.add_child(_lbl_mode_extra)

	var hint := Label.new()
	hint.text = I18nScript.t("Click a map to filter stats by it")
	hint.theme_type_variation = &"LabelCaption"
	hint.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	t_hb.add_child(hint)

	var list_card := PanelContainer.new()
	list_card.theme_type_variation = &"PanelCard"
	list_card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(list_card)

	var l_mg := MarginContainer.new()
	l_mg.add_theme_constant_override("margin_left", UI.SPACE_16)
	l_mg.add_theme_constant_override("margin_right", UI.SPACE_16)
	l_mg.add_theme_constant_override("margin_top", UI.SPACE_16)
	l_mg.add_theme_constant_override("margin_bottom", UI.SPACE_16)
	list_card.add_child(l_mg)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	l_mg.add_child(scroll)

	_maps_list_vb = VBoxContainer.new()
	_maps_list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_maps_list_vb.add_theme_constant_override("separation", UI.SPACE_8)
	scroll.add_child(_maps_list_vb)

	return vb


func _build_sticks_tab(parent: Control) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", UI.SPACE_8)
	parent.add_child(vb)

	# Строка контекста + кнопка раскрытия панели «Источник и очистка»
	var top_bar := HBoxContainer.new()
	top_bar.add_theme_constant_override("separation", UI.SPACE_16)
	vb.add_child(top_bar)

	_lbl_heatmap_input_hint = Label.new()
	_lbl_heatmap_input_hint.text = I18nScript.t("Overall pilot activity")
	_lbl_heatmap_input_hint.theme_type_variation = &"LabelCaption"
	_lbl_heatmap_input_hint.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_lbl_heatmap_input_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lbl_heatmap_input_hint.clip_text = true
	_lbl_heatmap_input_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top_bar.add_child(_lbl_heatmap_input_hint)

	_btn_stick_tools_toggle = _make_filter_chip_btn(I18nScript.t("Source & clear ▾"), UI.ACCENT_PRIMARY, 34.0)
	_btn_stick_tools_toggle.pressed.connect(_toggle_stick_tools_panel)
	top_bar.add_child(_btn_stick_tools_toggle)

	# Сворачиваемая панель источника и очистки (по умолчанию скрыта)
	_stick_tools_panel = PanelContainer.new()
	_stick_tools_panel.theme_type_variation = &"PanelCard"
	_stick_tools_panel.visible = false
	vb.add_child(_stick_tools_panel)

	var st_mg := MarginContainer.new()
	st_mg.add_theme_constant_override("margin_left", 14)
	st_mg.add_theme_constant_override("margin_right", 14)
	st_mg.add_theme_constant_override("margin_top", 8)
	st_mg.add_theme_constant_override("margin_bottom", 8)
	_stick_tools_panel.add_child(st_mg)

	var st_vb := VBoxContainer.new()
	st_vb.add_theme_constant_override("separation", UI.SPACE_8)
	st_mg.add_child(st_vb)

	# Строка 1 внутри панели: Карта + Повтор + Пилот + Очистка
	var ctrl_row := HBoxContainer.new()
	ctrl_row.add_theme_constant_override("separation", 10)
	st_vb.add_child(ctrl_row)

	var map_lbl := Label.new()
	map_lbl.text = I18nScript.t("Map:")
	map_lbl.theme_type_variation = &"LabelCaption"
	map_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	ctrl_row.add_child(map_lbl)

	_stick_map_select = OptionButton.new()
	_stick_map_select.theme_type_variation = &"OptionButtonDefault"
	_stick_map_select.custom_minimum_size = Vector2(200, 34)
	_stick_map_select.item_selected.connect(_on_stick_map_selected)
	ctrl_row.add_child(_stick_map_select)

	_stick_demo_box = HBoxContainer.new()
	_stick_demo_box.add_theme_constant_override("separation", 8)
	ctrl_row.add_child(_stick_demo_box)

	var demo_lbl := Label.new()
	demo_lbl.text = I18nScript.t("Replay:")
	demo_lbl.theme_type_variation = &"LabelCaption"
	demo_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_stick_demo_box.add_child(demo_lbl)

	_stick_demo_select = OptionButton.new()
	_stick_demo_select.theme_type_variation = &"OptionButtonDefault"
	_stick_demo_select.custom_minimum_size = Vector2(220, 34)
	_stick_demo_select.item_selected.connect(_on_stick_demo_selected)
	_stick_demo_box.add_child(_stick_demo_select)

	_stick_demo_player_lbl = Label.new()
	_stick_demo_player_lbl.text = I18nScript.t("Pilot:")
	_stick_demo_player_lbl.theme_type_variation = &"LabelCaption"
	_stick_demo_player_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_stick_demo_player_lbl.visible = false
	_stick_demo_box.add_child(_stick_demo_player_lbl)

	_stick_demo_player_select = OptionButton.new()
	_stick_demo_player_select.theme_type_variation = &"OptionButtonDefault"
	_stick_demo_player_select.custom_minimum_size = Vector2(140, 34)
	_stick_demo_player_select.visible = false
	_stick_demo_player_select.item_selected.connect(_on_stick_demo_player_selected)
	_stick_demo_box.add_child(_stick_demo_player_select)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl_row.add_child(spacer)

	_stick_clear_box = HBoxContainer.new()
	_stick_clear_box.add_theme_constant_override("separation", 8)
	ctrl_row.add_child(_stick_clear_box)

	_stick_clear_select = OptionButton.new()
	_stick_clear_select.theme_type_variation = &"OptionButtonDefault"
	_stick_clear_select.custom_minimum_size = Vector2(185, 34)
	_stick_clear_select.item_selected.connect(func(_idx: int) -> void:
		_update_stick_clear_button(get_node_or_null("/root/StatsService"))
	)
	_stick_clear_box.add_child(_stick_clear_select)

	_btn_stick_clear = Button.new()
	_btn_stick_clear.text = I18nScript.t("Clear…")
	_btn_stick_clear.theme_type_variation = &"ButtonSecondary"
	_btn_stick_clear.custom_minimum_size = Vector2(100, 34)
	_btn_stick_clear.pressed.connect(_on_stick_clear_pressed)
	_stick_clear_box.add_child(_btn_stick_clear)

	# Строка 2 внутри панели: фильтры списка повторов
	_demo_filter_row = HBoxContainer.new()
	_demo_filter_row.add_theme_constant_override("separation", 12)
	_demo_filter_row.visible = false
	st_vb.add_child(_demo_filter_row)

	var df_lbl := Label.new()
	df_lbl.text = I18nScript.t("Replay filter:")
	df_lbl.theme_type_variation = &"LabelCaption"
	df_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_demo_filter_row.add_child(df_lbl)

	for item: Array in [
		["all", I18nScript.t("All"), UI.ACCENT_PRIMARY],
		["football", I18nScript.t("Football"), UI.ACCENT_PRIMARY],
		["duel", I18nScript.t("Duel"), UI.STATE_WARNING],
		["freeze", I18nScript.t("Freeze"), UI.STATE_FREEZE],
	]:
		var btn := _make_filter_chip_btn(str(item[1]), item[2] as Color, 32.0)
		btn.pressed.connect(_set_demo_mode_filter.bind(str(item[0])))
		_demo_filter_row.add_child(btn)
		_demo_filter_mode_btns[str(item[0])] = btn

	_demo_filter_map_select = OptionButton.new()
	_demo_filter_map_select.theme_type_variation = &"OptionButtonDefault"
	_demo_filter_map_select.custom_minimum_size = Vector2(170, 32)
	_demo_filter_map_select.item_selected.connect(_on_demo_filter_map_selected)
	_demo_filter_row.add_child(_demo_filter_map_select)

	_demo_filter_date_select = OptionButton.new()
	_demo_filter_date_select.theme_type_variation = &"OptionButtonDefault"
	_demo_filter_date_select.custom_minimum_size = Vector2(150, 32)
	_demo_filter_date_select.item_selected.connect(_on_demo_filter_date_selected)
	_demo_filter_row.add_child(_demo_filter_date_select)

	_update_demo_mode_btns_style()

	_heatmap_view = StickHeatmapScript.new()
	_heatmap_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_heatmap_view.period_changed.connect(_on_heatmap_period_changed)
	vb.add_child(_heatmap_view)

	return vb


# ==============================================================================
# Навигация и фильтры
# ==============================================================================

func _resolved_net_filter() -> String:
	if _filter_scope == "solo":
		return "solo"
	if _filter_net_kind == "casual":
		return "mp_casual"
	if _filter_net_kind == "serious":
		return "mp_serious"
	return "mp"


func _auto_select_scope_if_needed() -> void:
	if _user_chose_scope or not _compare_card.is_empty():
		return
	var stats: Node = get_node_or_null("/root/StatsService")
	if stats == null or not stats.has_method("get_profile"):
		return
	var mp_prof: Dictionary = stats.get_profile({
		"net": "mp",
		"input": _filter_input,
		"play_mode": "overview",
		"days": _filter_days,
	})
	var mp_cnt: int = int(mp_prof.get("summary", {}).get("matches_started", 0))
	if mp_cnt > 0:
		_filter_scope = "net"
		return
	var solo_prof: Dictionary = stats.get_profile({
		"net": "solo",
		"input": _filter_input,
		"play_mode": "overview",
		"days": _filter_days,
	})
	var solo_cnt: int = int(solo_prof.get("summary", {}).get("matches_started", 0))
	if solo_cnt > 0:
		_filter_scope = "solo"


func set_scope_filter(scope: String) -> void:
	_user_chose_scope = true
	_filter_scope = "solo" if scope == "solo" else "net"
	refresh_all()


func set_net_kind_filter(kind: String) -> void:
	_user_chose_scope = true
	if kind != "all" and kind != "casual" and kind != "serious":
		kind = "all"
	_filter_net_kind = kind
	refresh_all()


func set_main_tab(tab_key: String) -> void:
	if tab_key != "overview" and tab_key != "football" and tab_key != "duel" and tab_key != "freeze":
		tab_key = "overview"
	_active_main_tab = tab_key
	_apply_tab_visibility()
	refresh_all()


func set_mode_subtab(sub_key: String) -> void:
	if sub_key != "summary" and sub_key != "maps" and sub_key != "sticks":
		sub_key = "summary"
	_active_mode_subtab = sub_key
	_apply_tab_visibility()
	if sub_key == "sticks":
		if _heatmap_view != null and _heatmap_view.current_days_back != _filter_days:
			_heatmap_view.set_period_days(_filter_days, false)
		_refresh_heatmap()
	else:
		_set_top_stick_filters_disabled(false)
		refresh_all()


func _apply_tab_visibility() -> void:
	var is_overview: bool = (_active_main_tab == "overview")
	var is_sticks: bool = (not is_overview) and (_active_mode_subtab == "sticks")
	if _overview_view != null:
		_overview_view.visible = is_overview
	if _mode_view != null:
		_mode_view.visible = not is_overview
	if not is_overview:
		if _mode_summary_view != null:
			_mode_summary_view.visible = (_active_mode_subtab == "summary")
		if _mode_maps_view != null:
			_mode_maps_view.visible = (_active_mode_subtab == "maps")
		if _mode_sticks_view != null:
			_mode_sticks_view.visible = is_sticks

	for k: String in _main_tab_btns.keys():
		_style_main_tab_btn(_main_tab_btns[k] as Button, k == _active_main_tab)
	for k: String in _mode_subtab_btns.keys():
		_style_filter_chip_btn(_mode_subtab_btns[k] as Button, k == _active_mode_subtab, UI.ACCENT_PRIMARY)

	if _btn_clear_map != null:
		_btn_clear_map.visible = (_filter_map_id != "" and not is_sticks)
	if not is_sticks:
		_set_top_stick_filters_disabled(false)


func _toggle_stick_tools_panel() -> void:
	_stick_tools_open = not _stick_tools_open
	if _stick_tools_panel != null:
		_stick_tools_panel.visible = _stick_tools_open
	if _btn_stick_tools_toggle != null:
		_btn_stick_tools_toggle.text = I18nScript.t("Source & clear ▴") if _stick_tools_open else I18nScript.t("Source & clear ▾")
		_style_filter_chip_btn(_btn_stick_tools_toggle, _stick_tools_open, UI.ACCENT_PRIMARY)


func _on_toggle_trend_pressed() -> void:
	_show_trend_line = not _show_trend_line
	if _radar_chart != null and _radar_chart.has_method("set_show_prev"):
		_radar_chart.set_show_prev(_show_trend_line)
	if _btn_toggle_trend != null:
		_btn_toggle_trend.text = I18nScript.t("Trend: ON") if _show_trend_line else I18nScript.t("Trend: OFF")
		_style_filter_chip_btn(_btn_toggle_trend, _show_trend_line, UI.ACCENT_PRIMARY)


func _on_period_option_selected(idx: int) -> void:
	if _period_select == null:
		return
	var days: int = int(_period_select.get_item_metadata(idx))
	_filter_days = days
	if _heatmap_view != null:
		_heatmap_view.set_period_days(days, false)
	refresh_all()


func _on_input_option_selected(idx: int) -> void:
	if _input_select == null:
		return
	_filter_input = str(_input_select.get_item_metadata(idx))
	refresh_all()


func _on_heatmap_period_changed(days_back: int) -> void:
	_filter_days = days_back
	_sync_dropdowns_to_state()
	refresh_all()


func _on_stick_map_selected(idx: int) -> void:
	if _stick_map_select == null:
		return
	_selected_stick_map_key = str(_stick_map_select.get_item_metadata(idx))
	_selected_demo_path = ""
	_selected_demo_pid = -1
	_refresh_heatmap()


func _on_stick_demo_selected(idx: int) -> void:
	if _stick_demo_select == null:
		return
	_selected_demo_path = str(_stick_demo_select.get_item_metadata(idx))
	_selected_demo_pid = -1
	_refresh_heatmap()


func _on_stick_demo_player_selected(idx: int) -> void:
	if _stick_demo_player_select == null:
		return
	_selected_demo_pid = int(_stick_demo_player_select.get_item_metadata(idx))
	_refresh_heatmap()


func _set_demo_mode_filter(mode: String) -> void:
	_demo_filter_mode = mode
	_update_demo_mode_btns_style()
	_refresh_heatmap()


func _on_demo_filter_map_selected(idx: int) -> void:
	if _demo_filter_map_select == null:
		return
	_demo_filter_map_name = str(_demo_filter_map_select.get_item_metadata(idx))
	_refresh_heatmap()


func _on_demo_filter_date_selected(idx: int) -> void:
	if _demo_filter_date_select == null:
		return
	_demo_filter_date_val = str(_demo_filter_date_select.get_item_metadata(idx))
	_refresh_heatmap()


func _update_demo_mode_btns_style() -> void:
	for k: String in _demo_filter_mode_btns.keys():
		var b := _demo_filter_mode_btns[k] as Button
		var col: Color = b.get_meta("accent_col", UI.ACCENT_PRIMARY) as Color
		_style_filter_chip_btn(b, k == _demo_filter_mode, col)


func _on_back_pressed() -> void:
	closed.emit()


func _default_lobby_net_kind() -> String:
	var nm: Node = get_node_or_null("/root/NetworkManager") if is_inside_tree() else null
	if nm != null and "is_serious_match" in nm:
		return "serious" if bool(nm.get("is_serious_match")) else "casual"
	return "serious"


func open_for_lobby_self(play_mode: String = "football") -> void:
	_compare_name = ""
	_compare_card = {}
	_compare_peer_id = -1
	_compare_avatar_hash = ""
	_selected_demo_path = ""
	_selected_demo_pid = -1
	_demos_cache_loaded = false
	_user_chose_scope = true
	_filter_scope = "net"
	_filter_net_kind = _default_lobby_net_kind()
	_filter_days = -1
	_filter_map_id = ""
	_active_main_tab = play_mode if play_mode in ["football", "duel", "freeze"] else "football"
	_active_mode_subtab = "summary"
	if _heatmap_view != null:
		_heatmap_view.set_period_days(-1, false)
	_apply_tab_visibility()
	refresh_all()


func open_compare_card(peer_name: String, remote_card: Dictionary, play_mode: String = "", peer_id: int = -1, avatar_hash: String = "") -> void:
	_compare_name = peer_name
	_compare_card = remote_card.duplicate(true)
	_compare_peer_id = peer_id
	_compare_avatar_hash = avatar_hash
	if _compare_avatar_hash.is_empty() and remote_card.get("payload") is Dictionary:
		_compare_avatar_hash = str((remote_card["payload"] as Dictionary).get("avatar_hash", ""))
	_selected_demo_path = ""
	_selected_demo_pid = -1
	_user_chose_scope = true
	_filter_scope = "net"
	_filter_net_kind = _default_lobby_net_kind()
	_filter_days = -1
	_filter_map_id = ""
	var chosen_mode: String = play_mode
	if not (chosen_mode in ["football", "duel", "freeze"]) and remote_card.has("play_mode"):
		chosen_mode = str(remote_card.get("play_mode", "football"))
	_active_main_tab = chosen_mode if chosen_mode in ["football", "duel", "freeze"] else "football"
	_active_mode_subtab = "summary"
	if _heatmap_view != null:
		_heatmap_view.set_period_days(-1, false)
	_apply_tab_visibility()
	refresh_all()


func clear_compare() -> void:
	_compare_name = ""
	_compare_card = {}
	_compare_peer_id = -1
	_compare_avatar_hash = ""
	refresh_all()


# ==============================================================================
# Обновление UI
# ==============================================================================

func _refresh_header_avatar() -> void:
	if _avatar_widget == null or not is_instance_valid(_avatar_widget):
		return
	var viewing_remote: bool = not _compare_card.is_empty()
	if not viewing_remote:
		_style_pilot_badge(UI.ACCENT_PRIMARY)
		AvatarServiceScript.update_avatar_widget(_avatar_widget, AvatarServiceScript.get_local_texture(), true, UI.ACCENT_PRIMARY)
		return
	_style_pilot_badge(UI.STATE_WARNING)
	var tex: Texture2D = null
	var nm: Node = get_node_or_null("/root/NetworkManager") if is_inside_tree() else null
	if _compare_peer_id > 0 and nm != null and nm.has_method("get_peer_avatar_texture"):
		var h: String = _compare_avatar_hash
		if h.is_empty() and nm.has_method("get_peer_avatar_hash"):
			h = str(nm.get_peer_avatar_hash(_compare_peer_id))
		if not h.is_empty():
			tex = AvatarServiceScript.get_texture_for_hash(h, false)
		else:
			tex = nm.get_peer_avatar_texture(_compare_peer_id, false)
	else:
		tex = AvatarServiceScript.get_texture_for_hash(_compare_avatar_hash, false)
	AvatarServiceScript.update_avatar_widget(_avatar_widget, tex, true, UI.STATE_WARNING)


func _sync_dropdowns_to_state() -> void:
	if _period_select != null:
		for i in range(_period_select.item_count):
			if int(_period_select.get_item_metadata(i)) == _filter_days:
				_period_select.select(i)
				break
	if _input_select != null:
		for i in range(_input_select.item_count):
			if str(_input_select.get_item_metadata(i)) == _filter_input:
				_input_select.select(i)
				break


func _update_filter_buttons_style() -> void:
	for k: String in _scope_btns.keys():
		_style_filter_chip_btn(_scope_btns[k] as Button, k == _filter_scope, UI.ACCENT_PRIMARY)
	if _net_subfilter_box != null:
		_net_subfilter_box.visible = (_filter_scope == "net")
	for k: String in _net_kind_btns.keys():
		var b := _net_kind_btns[k] as Button
		var col: Color = b.get_meta("accent_col", UI.ACCENT_PRIMARY) as Color
		_style_filter_chip_btn(b, k == _filter_net_kind, col)
	_sync_dropdowns_to_state()
	_apply_tab_visibility()


func _extract_compare_data(target_mode: String) -> Dictionary:
	var out: Dictionary = {
		"has_cmp": false,
		"slice": {},
		"trust": "VERIFIED",
		"input_lbl": "",
		"radar": [],
	}
	if _compare_card.is_empty():
		return out
	var cmp_slice: Dictionary = {}
	var cmp_trust: String = "VERIFIED"
	var cmp_input_lbl: String = ""
	if _compare_card.has("payload") and _compare_card["payload"] is Dictionary:
		var pl: Dictionary = _compare_card["payload"]
		cmp_trust = str(pl.get("trust", "UNVERIFIED"))
		var nm_v: Node = get_node_or_null("/root/NetworkManager")
		if nm_v != null and nm_v.has_method("verify_signed_card"):
			if not bool(nm_v.verify_signed_card(_compare_card)):
				cmp_trust = "UNVERIFIED"
		cmp_input_lbl = I18nScript.t("KB+M") if str(pl.get("input", "pad")) == "kbm" else I18nScript.t("Controller")
		var sub_mode = pl.get(target_mode, {})
		if sub_mode is Dictionary:
			cmp_slice = sub_mode
	elif str(_compare_card.get("play_mode", "")) == target_mode:
		cmp_slice = _compare_card
		cmp_trust = str(_compare_card.get("trust", "VERIFIED"))

	var cmp_radar: Array[float] = []
	if not cmp_slice.is_empty():
		for v in cmp_slice.get("radar", []):
			cmp_radar.append(float(v))
	out["has_cmp"] = not cmp_slice.is_empty()
	out["slice"] = cmp_slice
	out["trust"] = cmp_trust
	out["input_lbl"] = cmp_input_lbl
	out["radar"] = cmp_radar
	return out


func refresh_all() -> void:
	if not is_inside_tree():
		return
	_update_filter_buttons_style()
	_refresh_header_avatar()

	var settings: Node = get_node_or_null("/root/SettingsService")
	if _lbl_pilot_name != null:
		var pname: String = str(settings.get("player_name")) if (settings != null and "player_name" in settings) else I18nScript.t("Pilot")
		_lbl_pilot_name.text = pname

	var net_param: String = _resolved_net_filter()
	var stats: Node = get_node_or_null("/root/StatsService")
	var trust: String = "VERIFIED"
	var prof: Dictionary = {}
	var filter_dict: Dictionary = {
		"net": net_param,
		"input": _filter_input,
		"play_mode": _active_main_tab,
		"map_id": _filter_map_id,
		"days": _filter_days,
	}
	if stats != null:
		if stats.has_method("get_trust_status"):
			trust = str(stats.get_trust_status())
		if stats.has_method("get_profile"):
			prof = stats.get_profile(filter_dict)
	else:
		prof = CalcScript.compute_profile({}, filter_dict)

	var is_sticks: bool = (_active_main_tab != "overview" and _active_mode_subtab == "sticks")
	if _btn_clear_map != null:
		_btn_clear_map.visible = (_filter_map_id != "" and not is_sticks)
		_btn_clear_map.text = I18nScript.t("Map: %s ✕") % _filter_map_id

	var target_cmp_mode: String = _active_main_tab if _active_main_tab != "overview" else str(prof.get("favorite_mode", "football"))
	if target_cmp_mode.is_empty():
		target_cmp_mode = "football"
	var cmp_info: Dictionary = _extract_compare_data(target_cmp_mode)
	var has_cmp: bool = bool(cmp_info["has_cmp"])
	var cmp_slice: Dictionary = cmp_info["slice"]
	var cmp_trust: String = str(cmp_info["trust"])
	var cmp_input_lbl: String = str(cmp_info["input_lbl"])
	var cmp_radar: Array[float] = []
	for rv in cmp_info["radar"]:
		cmp_radar.append(float(rv))

	var viewing_remote: bool = not _compare_card.is_empty()
	var cmp_trust_tag: String = I18nScript.t(" [UNVERIFIED]") if (viewing_remote and cmp_trust.to_lower() != "verified") else ""
	if _btn_clear_compare != null:
		_btn_clear_compare.visible = viewing_remote
		_btn_clear_compare.text = I18nScript.t("Compare: %s%s ✕") % [_compare_name, cmp_trust_tag]

	if _lbl_pilot_name != null:
		if viewing_remote:
			_lbl_pilot_name.text = _compare_name
			_lbl_pilot_name.add_theme_color_override("font_color", UI.STATE_WARNING)
		else:
			_lbl_pilot_name.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)

	var display_trust: String = cmp_trust if viewing_remote else trust
	if _lbl_trust_badge != null:
		if display_trust.to_lower() == "verified":
			_lbl_trust_badge.text = I18nScript.t("PLAYER SIGNATURE: VERIFIED") if viewing_remote else I18nScript.t("SIGNATURE: VERIFIED")
			_lbl_trust_badge.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
		else:
			_lbl_trust_badge.text = I18nScript.t("PLAYER SIGNATURE: UNVERIFIED") if viewing_remote else I18nScript.t("SIGNATURE: UNVERIFIED")
			_lbl_trust_badge.add_theme_color_override("font_color", UI.STATE_DANGER)

	if _active_main_tab == "overview":
		_refresh_overview(prof)
	else:
		_refresh_mode_view(prof, cmp_slice, has_cmp, cmp_radar, cmp_trust, cmp_input_lbl)
		_refresh_heatmap()


func _refresh_overview(prof: Dictionary) -> void:
	var s: Dictionary = prof.get("summary", {})
	var started: int = int(s.get("matches_started", 0))
	var wins: int = int(s.get("wins", 0))
	var losses: int = int(s.get("losses", 0))
	var draws: int = int(s.get("draws", 0))
	var wr: float = float(s.get("winrate_pct", 0.0))
	var air_sec: float = float(s.get("total_air_time_sec", 0.0))
	var avg_dur: float = float(s.get("avg_duration_sec", 0.0))
	var fav_key: String = str(prof.get("favorite_mode", ""))
	var fav_title: String = str(prof.get("favorite_mode_title", "—"))
	var clean_pct: float = float(s.get("flight_cleanliness_pct", 0.0))
	var crashes_pm: float = float(s.get("crashes_per_min", 0.0))
	var mode_summaries: Dictionary = prof.get("mode_summaries", {})

	if _ov_kpi_tiles.size() >= 4:
		(_ov_kpi_tiles[0]["val"] as Label).text = str(started)
		(_ov_kpi_tiles[0]["sub"] as Label).text = (I18nScript.t("%dW – %dL – %dD • %.0f%% winrate") % [wins, losses, draws, wr]) if started > 0 else "0W – 0L – 0D"

		(_ov_kpi_tiles[1]["val"] as Label).text = _fmt_duration_hours(air_sec)
		(_ov_kpi_tiles[1]["sub"] as Label).text = (I18nScript.t("Avg match: %s") % _fmt_duration_short(avg_dur)) if started > 0 else I18nScript.t("No data")

		(_ov_kpi_tiles[2]["val"] as Label).text = fav_title
		var fav_games: int = int(mode_summaries.get(fav_key, {}).get("matches", 0)) if not fav_key.is_empty() else 0
		(_ov_kpi_tiles[2]["sub"] as Label).text = (I18nScript.t("%d games in mode") % fav_games) if fav_games > 0 else I18nScript.t("Play your first match")

		(_ov_kpi_tiles[3]["val"] as Label).text = ("%.0f%%" % clean_pct) if started > 0 else "—"
		(_ov_kpi_tiles[3]["sub"] as Label).text = (I18nScript.t("%.2f crash/min") % crashes_pm) if started > 0 else I18nScript.t("No data")

	for mk: String in CalcScript.MODE_KEYS:
		if not _ov_mode_cards.has(mk):
			continue
		var card: Dictionary = _ov_mode_cards[mk]
		var ms: Dictionary = mode_summaries.get(mk, {})
		var m_cnt: int = int(ms.get("matches", 0))
		var m_wr: float = float(ms.get("winrate_pct", 0.0))
		var k_lbl: String = str(ms.get("kpi_label", "—"))
		var k_val: String = str(ms.get("kpi_value", "0"))
		var m_arch: String = str(ms.get("archetype_title", I18nScript.t("Rookie")))
		(card["record"] as Label).text = I18nScript.t("Games: %d  •  Winrate: %.1f%%") % [m_cnt, m_wr]
		(card["kpi"] as Label).text = "%s: %s" % [k_lbl, k_val]
		(card["arch"] as Label).text = I18nScript.t("Archetype: %s") % m_arch

	_rebuild_form_and_recent(_ov_form_row, _ov_recent_vb, prof.get("recent_matches", []), true)


func _refresh_mode_view(prof: Dictionary, cmp_slice: Dictionary, has_cmp: bool, cmp_radar: Array[float], cmp_trust: String, cmp_input_lbl: String) -> void:
	var viewing_remote: bool = not _compare_card.is_empty()
	var s: Dictionary = cmp_slice.get("summary", {}) if (viewing_remote and has_cmp) else prof.get("summary", {})
	var started: int = int(s.get("matches_started", 0))
	var wins: int = int(s.get("wins", 0))
	var losses: int = int(s.get("losses", 0))
	var draws: int = int(s.get("draws", 0))
	var wr: float = float(s.get("winrate_pct", 0.0))

	# 1. Профильные KPI (4 + 5-й для Серьёзной игры)
	var kpi_specs: Array[Array] = []
	if _active_main_tab == "football":
		kpi_specs = [
			[I18nScript.t("GOALS / MATCH"), "%.2f" % float(s.get("goals_per_match", 0.0)), I18nScript.t("Total goals: %d") % int(s.get("goals_total", 0))],
			[I18nScript.t("ASSISTS / MATCH"), "%.2f" % float(s.get("assists_per_match", 0.0)), I18nScript.t("Total assists: %d") % int(s.get("assists_total", 0))],
			[I18nScript.t("CONVERSION"), "%.1f%%" % float(s.get("possession_conversion_pct", 0.0)), I18nScript.t("Possession: %.1f s/m") % float(s.get("possession_sec_per_match", 0.0))],
			[I18nScript.t("WINRATE"), "%.1f%%" % wr, "%dW – %dL – %dD (%d)" % [wins, losses, draws, started]],
		]
	elif _active_main_tab == "duel":
		kpi_specs = [
			[I18nScript.t("HUNTER"), "%.0f" % float(s.get("duel_hunter_avg", 0.0)), I18nScript.t("Pts/round (%d r.)") % int(s.get("duel_hunter_rounds", 0))],
			[I18nScript.t("RUNNER"), "%.0f" % float(s.get("duel_victim_avg", 0.0)), I18nScript.t("Pts/round (%d r.)") % int(s.get("duel_victim_rounds", 0))],
			[I18nScript.t("CLOSE <5 M"), I18nScript.t("%.1f s") % float(s.get("duel_close_sec_avg", 0.0)), I18nScript.t("Avg per round")],
			[I18nScript.t("WINRATE"), "%.1f%%" % wr, "%dW – %dL – %dD (%d)" % [wins, losses, draws, started]],
		]
	else:
		kpi_specs = [
			[I18nScript.t("FREEZES"), I18nScript.t("%.2f /m") % float(s.get("freeze_freezes_per_match", 0.0)), I18nScript.t("Total: %d") % int(s.get("freeze_freezes_total", 0))],
			[I18nScript.t("SAVES"), I18nScript.t("%.2f /m") % float(s.get("freeze_unfreezes_per_match", 0.0)), I18nScript.t("Total: %d") % int(s.get("freeze_unfreezes_total", 0))],
			[I18nScript.t("ROUNDS"), "%.1f%%" % float(s.get("freeze_round_winrate_pct", 0.0)), I18nScript.t("%d of %d") % [int(s.get("freeze_rounds_won", 0)), int(s.get("freeze_rounds_played", 0))]],
			[I18nScript.t("WINRATE"), "%.1f%%" % wr, "%dW – %dL – %dD (%d)" % [wins, losses, draws, started]],
		]

	for i in range(mini(4, _mode_kpi_tiles.size())):
		(_mode_kpi_tiles[i]["cap"] as Label).text = str(kpi_specs[i][0])
		(_mode_kpi_tiles[i]["val"] as Label).text = str(kpi_specs[i][1])
		(_mode_kpi_tiles[i]["sub"] as Label).text = str(kpi_specs[i][2])

	var show_completion: bool = (_filter_scope == "net" and _filter_net_kind == "serious")
	if not _mode_completion_tile.is_empty():
		(_mode_completion_tile["panel"] as Control).visible = show_completion
		if show_completion:
			(_mode_completion_tile["val"] as Label).text = "%.1f%%" % float(s.get("completion_pct", 0.0))
			(_mode_completion_tile["sub"] as Label).text = I18nScript.t("%d of %d games") % [int(s.get("matches_finished", 0)), started]

	# 2. Легенда сравнения
	if _legend_cmp_box != null:
		_legend_cmp_box.visible = has_cmp
	if _legend_cmp_lbl != null and has_cmp:
		var cmp_arch: String = str(cmp_slice.get("archetype", {}).get("title", ""))
		var extra_parts: Array[String] = []
		if cmp_arch != "":
			extra_parts.append(cmp_arch)
		if cmp_input_lbl != "":
			extra_parts.append(cmp_input_lbl)
		if cmp_trust.to_lower() != "verified":
			extra_parts.append(I18nScript.t("UNVERIFIED"))
		var suffix: String = (" (%s)" % ", ".join(extra_parts)) if not extra_parts.is_empty() else ""
		_legend_cmp_lbl.text = "%s%s" % [_compare_name, suffix]

	# 3. 6-угольник + расшифровка реальных значений
	var labels: Array[String] = []
	for l in prof.get("labels", []):
		labels.append(str(l))
	var radar_vals: Array[float] = []
	for v in prof.get("radar", []):
		radar_vals.append(float(v))
	var prev_vals: Array[float] = []
	for v in prof.get("prev_radar", []):
		prev_vals.append(float(v))

	if _radar_chart != null:
		_radar_chart.set_data(labels, radar_vals, prev_vals, cmp_radar)

	var trend: String = str(prof.get("trend", "flat"))
	if _lbl_trend != null:
		if trend == "up":
			_lbl_trend.text = I18nScript.t("▲ RISING")
			_lbl_trend.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
		elif trend == "down":
			_lbl_trend.text = I18nScript.t("▼ FALLING")
			_lbl_trend.add_theme_color_override("font_color", UI.STATE_DANGER)
		else:
			_lbl_trend.text = I18nScript.t("— STABLE")
			_lbl_trend.add_theme_color_override("font_color", UI.TEXT_SECONDARY)

	_rebuild_radar_details(prof.get("radar_details", []))

	# 4. Архетип + причины
	var arch: Dictionary = cmp_slice.get("archetype", {}) if (viewing_remote and has_cmp) else prof.get("archetype", {})
	if _lbl_arch_title != null:
		_lbl_arch_title.text = str(arch.get("title", I18nScript.t("Rookie")))
	if _lbl_arch_desc != null:
		_lbl_arch_desc.text = str(arch.get("desc", ""))
	_rebuild_archetype_reasons(arch.get("reasons", []))

	# 5. Последние матчи и Карты
	_rebuild_form_and_recent(_mode_form_row, _mode_recent_vb, prof.get("recent_matches", []), false)

	if _lbl_mode_extra != null:
		if _active_main_tab == "duel":
			_lbl_mode_extra.text = I18nScript.t("Avg close-range time (<5 m): %.1f s") % float(s.get("duel_close_sec_avg", 0.0))
		elif _active_main_tab == "freeze":
			_lbl_mode_extra.text = I18nScript.t("Rounds won: %.1f%% • Avg hunt time: %.1f s") % [float(s.get("freeze_round_winrate_pct", 0.0)), float(s.get("freeze_avg_hunter_sec", 0.0))]
		else:
			_lbl_mode_extra.text = I18nScript.t("Possession conversion: %.1f%%") % float(s.get("possession_conversion_pct", 0.0))

	_rebuild_maps_list(prof.get("maps", []))


func _clear_children(node: Node) -> void:
	if node == null:
		return
	for ch in node.get_children():
		node.remove_child(ch)
		ch.queue_free()


func _rebuild_radar_details(details: Array) -> void:
	if _radar_details_grid == null:
		return
	_clear_children(_radar_details_grid)
	for item in details:
		if not (item is Dictionary):
			continue
		var d: Dictionary = item
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 6)
		_radar_details_grid.add_child(row)

		var lbl := Label.new()
		lbl.text = "%s:" % str(d.get("label", ""))
		lbl.theme_type_variation = &"LabelCaption"
		lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.clip_text = true
		row.add_child(lbl)

		var val := Label.new()
		var has_data: bool = bool(d.get("has_data", false))
		var v_txt: String = str(d.get("value_text", "—"))
		var sc: int = int(roundf(float(d.get("score", 0.0))))
		val.text = ("%s (%d)" % [v_txt, sc]) if has_data else v_txt
		val.theme_type_variation = &"LabelCaption"
		val.add_theme_color_override("font_color", UI.ACCENT_PRIMARY if has_data else UI.TEXT_DISABLED)
		row.add_child(val)


func _rebuild_archetype_reasons(reasons: Array) -> void:
	if _arch_reasons_vb == null:
		return
	_clear_children(_arch_reasons_vb)
	for r in reasons:
		var r_str: String = str(r).strip_edges()
		if r_str.is_empty():
			continue
		var lbl := Label.new()
		lbl.text = "• " + r_str
		lbl.theme_type_variation = &"LabelCaption"
		lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_arch_reasons_vb.add_child(lbl)


func _rebuild_form_and_recent(form_row: HBoxContainer, recent_vb: VBoxContainer, recent: Array, show_mode_tag: bool) -> void:
	if form_row != null:
		_clear_children(form_row)
		var form_count: int = mini(10, recent.size())
		if form_count == 0:
			var empty_f := Label.new()
			empty_f.text = "—"
			empty_f.theme_type_variation = &"LabelCaption"
			form_row.add_child(empty_f)
		else:
			for i in range(form_count):
				var m: Dictionary = recent[i]
				var w_str: String = str(m.get("win", "draw"))
				var pill := Label.new()
				pill.custom_minimum_size = Vector2(22, 22)
				pill.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				pill.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				pill.add_theme_font_size_override("font_size", 12)
				if w_str == "win":
					pill.text = "W"
					pill.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
				elif w_str == "loss":
					pill.text = "L"
					pill.add_theme_color_override("font_color", UI.STATE_DANGER)
				else:
					pill.text = "D"
					pill.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
				form_row.add_child(pill)

	if recent_vb != null:
		_clear_children(recent_vb)
		if recent.is_empty():
			var empty_lbl := Label.new()
			empty_lbl.text = I18nScript.t("No matches for selected filters")
			empty_lbl.theme_type_variation = &"LabelCaption"
			empty_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
			recent_vb.add_child(empty_lbl)
			return
		var show_net_tag: bool = (_filter_scope == "net" and _filter_net_kind == "all")
		for m in recent:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", UI.SPACE_8)
			recent_vb.add_child(row)

			var res_lbl := Label.new()
			var w_str: String = str(m.get("win", "draw"))
			res_lbl.custom_minimum_size = Vector2(36, 0)
			res_lbl.add_theme_font_size_override("font_size", UI.FONT_CAPTION)
			if w_str == "win":
				res_lbl.text = "WIN"
				res_lbl.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
			elif w_str == "loss":
				res_lbl.text = "LOSS"
				res_lbl.add_theme_color_override("font_color", UI.STATE_DANGER)
			else:
				res_lbl.text = "DRAW"
				res_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
			row.add_child(res_lbl)

			if show_mode_tag:
				var mk: String = str(m.get("play_mode", "football"))
				var m_tag := Label.new()
				m_tag.custom_minimum_size = Vector2(54, 0)
				m_tag.add_theme_font_size_override("font_size", UI.FONT_CAPTION)
				if mk == "duel":
					m_tag.text = I18nScript.t("[DUEL]")
					m_tag.add_theme_color_override("font_color", UI.STATE_WARNING)
				elif mk == "freeze":
					m_tag.text = I18nScript.t("[FRZ]")
					m_tag.add_theme_color_override("font_color", UI.STATE_FREEZE)
				else:
					m_tag.text = I18nScript.t("[FTB]")
					m_tag.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
				row.add_child(m_tag)

			if show_net_tag:
				var m_net: String = str(m.get("net", ""))
				var tag_lbl := Label.new()
				tag_lbl.custom_minimum_size = Vector2(46, 0)
				tag_lbl.add_theme_font_size_override("font_size", UI.FONT_CAPTION)
				if m_net == "mp_serious":
					tag_lbl.text = I18nScript.t("[SER]")
					tag_lbl.add_theme_color_override("font_color", UI.STATE_WARNING)
				else:
					tag_lbl.text = I18nScript.t("[CAS]")
					tag_lbl.add_theme_color_override("font_color", UI.STATE_FREEZE)
				row.add_child(tag_lbl)

			var score_lbl := Label.new()
			score_lbl.text = str(m.get("score_text", "—"))
			score_lbl.custom_minimum_size = Vector2(115, 0)
			score_lbl.add_theme_font_size_override("font_size", UI.FONT_CAPTION)
			row.add_child(score_lbl)

			var map_lbl := Label.new()
			map_lbl.text = str(m.get("map_id", "unknown"))
			map_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			map_lbl.clip_text = true
			map_lbl.add_theme_font_size_override("font_size", UI.FONT_CAPTION)
			map_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
			row.add_child(map_lbl)

			var dur_lbl := Label.new()
			dur_lbl.text = _fmt_duration_short(float(m.get("dur", 0.0)))
			dur_lbl.add_theme_font_size_override("font_size", UI.FONT_CAPTION)
			dur_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
			row.add_child(dur_lbl)


func _rebuild_maps_list(maps: Array) -> void:
	if _maps_list_vb == null:
		return
	_clear_children(_maps_list_vb)
	if maps.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = I18nScript.t("No matches played on maps for selected filters yet")
		empty_lbl.theme_type_variation = &"LabelBody"
		empty_lbl.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
		_maps_list_vb.add_child(empty_lbl)
		return

	for item in maps:
		var mid: String = str(item.get("map_id", "unknown"))
		var cnt: int = int(item.get("matches", 0))
		var share: float = float(item.get("share_pct", 0.0))
		var wr: float = float(item.get("winrate_pct", 0.0))
		var is_selected: bool = (mid == _filter_map_id)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, UI.ROW_H)
		btn.theme_type_variation = &"ButtonPrimary" if is_selected else &"ButtonSecondary"
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.text = I18nScript.t("  %s   |   Games: %d (%.1f%%)   |   Winrate: %.1f%%") % [mid, cnt, share, wr]
		btn.pressed.connect(func() -> void:
			_filter_map_id = "" if _filter_map_id == mid else mid
			refresh_all()
		)
		_maps_list_vb.add_child(btn)


# ==============================================================================
# Тепловые карты стиков (источник, повторы, очистка)
# ==============================================================================

func _set_top_stick_filters_disabled(dis: bool) -> void:
	if _period_select != null:
		_period_select.disabled = dis
	if _input_select != null:
		_input_select.disabled = dis


func _refresh_heatmap() -> void:
	if _heatmap_view == null:
		return
	var heat_input: String = "kbm" if _filter_input == "kbm" else "pad"
	var stats: Node = get_node_or_null("/root/StatsService")
	_rebuild_stick_map_options(stats, heat_input)
	_rebuild_stick_demo_options()

	var is_demo_mode: bool = (not _selected_demo_path.is_empty()) and _compare_card.is_empty()
	var is_sticks_tab: bool = (_active_main_tab != "overview" and _active_mode_subtab == "sticks")
	_set_top_stick_filters_disabled(is_demo_mode and is_sticks_tab)
	_heatmap_view.set_period_selector_visible(not is_demo_mode)

	if is_demo_mode:
		if _stick_clear_box != null:
			_stick_clear_box.visible = false
		var ss: Node = get_node_or_null("/root/SettingsService")
		var my_name: String = str(ss.get("player_name")) if (ss != null and "player_name" in ss) else ""
		var res: Dictionary = DemoFormatScript.extract_stick_heatmap(_selected_demo_path, _selected_demo_pid, 64, my_name)
		_update_demo_player_selector(res)
		if not bool(res.get("ok", false)):
			_heatmap_view.set_heatmaps([], [], 60.0, I18nScript.t("Failed to load replay"))
			if _lbl_heatmap_input_hint != null:
				_lbl_heatmap_input_hint.text = I18nScript.t("Failed to read replay: %s") % str(res.get("err", ""))
			return
		var hz: float = float(res.get("tick_rate", 60.0))
		_heatmap_view.set_heatmaps(res.get("left", []), res.get("right", []), hz, I18nScript.t("No live ticks for selected pilot in replay"))
		if _lbl_heatmap_input_hint != null:
			var d_meta: Dictionary = _find_demo_meta_by_path(_selected_demo_path)
			var m_name: String = str(d_meta.get("map_name", I18nScript.t("Map")))
			var dt_str: String = str(d_meta.get("datetime", ""))
			var dur_s: int = maxi(0, int(roundf(float(res.get("duration_sec", 0.0)))))
			var pname: String = str(res.get("player_name", ""))
			var score_part: String = ""
			if d_meta.has("blue_score") and d_meta.has("orange_score"):
				score_part = I18nScript.t(" • Score %d:%d") % [int(d_meta.get("blue_score", 0)), int(d_meta.get("orange_score", 0))]
			var p_part: String = (I18nScript.t(" • Pilot: %s") % pname) if not pname.is_empty() else ""
			var dt_part: String = (" • %s" % dt_str) if not dt_str.is_empty() else ""
			_lbl_heatmap_input_hint.text = I18nScript.t("Replay: %s%s%s%s • Duration: %d:%02d") % [m_name, dt_part, score_part, p_part, dur_s / 60, dur_s % 60]
		return

	if _stick_demo_player_lbl != null:
		_stick_demo_player_lbl.visible = false
	if _stick_demo_player_select != null:
		_stick_demo_player_select.visible = false

	var dev_txt: String = I18nScript.t("KB+M") if heat_input == "kbm" else (I18nScript.t("Controller / Gamepad (All shows controller)") if _filter_input == "all" else I18nScript.t("Controller / Gamepad"))
	var cur_samples: int = 0
	if stats != null and stats.has_method("get_stick_heatmap"):
		var hm: Dictionary = stats.get_stick_heatmap(heat_input, _heatmap_view.current_days_back, "all", _selected_stick_map_key)
		var l_bins: Array = hm.get("left", [])
		_heatmap_view.set_heatmaps(l_bins, hm.get("right", []))
		if not _selected_stick_map_key.is_empty():
			cur_samples = int(hm.get("samples", 0))
		else:
			if l_bins.size() > PlayerStatsStore.STICK_TICKS_IDX:
				cur_samples = int(l_bins[PlayerStatsStore.STICK_TICKS_IDX])
		if _lbl_heatmap_input_hint != null:
			var hint_txt: String = ""
			if not _selected_stick_map_key.is_empty():
				var mname: String = str(hm.get("name", I18nScript.t("Map")))
				var mcode: String = str(hm.get("code", ""))
				var msec: float = float(cur_samples) / 120.0
				var code_part: String = (" [%s]" % mcode) if not mcode.is_empty() else ""
				hint_txt = I18nScript.t("Map: %s%s • All-time flight: %s • %s") % [mname, code_part, _fmt_duration_hours(msec), dev_txt]
			else:
				hint_txt = I18nScript.t("Overall pilot activity (all airborne flights) • Independent of mode and map • %s") % dev_txt
			if not _compare_card.is_empty():
				hint_txt += I18nScript.t(" • Showing your sticks (opponent data is not shared)")
			_lbl_heatmap_input_hint.text = hint_txt
	else:
		_heatmap_view.set_heatmaps([], [])
	_rebuild_stick_clear_options(stats, heat_input, cur_samples)
	_update_stick_clear_button(stats)


func _demo_date_str(d: Dictionary) -> String:
	var dt_str: String = str(d.get("datetime", ""))
	if dt_str.length() >= 10 and dt_str[4] == "-":
		return dt_str.substr(0, 10)
	var ts: int = int(d.get("timestamp", d.get("mtime", 0)))
	return PlayerStatsStore.date_string_from_unix(ts) if ts > 0 else ""


func _rebuild_demo_filter_dropdowns() -> void:
	if _demo_filter_map_select != null:
		var seen_maps: Dictionary = {}
		var map_names: Array[String] = []
		for d in _demos_meta_list:
			var mn: String = str(d.get("map_name", ""))
			if not mn.is_empty() and not seen_maps.has(mn):
				seen_maps[mn] = true
				map_names.append(mn)
		map_names.sort()
		_demo_filter_map_select.clear()
		_demo_filter_map_select.add_item(I18nScript.t("All maps"), 0)
		_demo_filter_map_select.set_item_metadata(0, "")
		var m_sel: int = 0
		for mn in map_names:
			var idx: int = _demo_filter_map_select.item_count
			_demo_filter_map_select.add_item(mn, idx)
			_demo_filter_map_select.set_item_metadata(idx, mn)
			if mn == _demo_filter_map_name:
				m_sel = idx
		if m_sel == 0:
			_demo_filter_map_name = ""
		_demo_filter_map_select.select(m_sel)

	if _demo_filter_date_select != null:
		var seen_dates: Dictionary = {}
		var dates_arr: Array[String] = []
		for d in _demos_meta_list:
			var ds: String = _demo_date_str(d)
			if not ds.is_empty() and not seen_dates.has(ds):
				seen_dates[ds] = true
				dates_arr.append(ds)
		dates_arr.sort()
		dates_arr.reverse()
		_demo_filter_date_select.clear()
		_demo_filter_date_select.add_item(I18nScript.t("All dates"), 0)
		_demo_filter_date_select.set_item_metadata(0, "")
		_demo_filter_date_select.add_item(I18nScript.t("Last 7 days"), 1)
		_demo_filter_date_select.set_item_metadata(1, "7d")
		var d_sel: int = 1 if _demo_filter_date_val == "7d" else 0
		for ds in dates_arr:
			var idx: int = _demo_filter_date_select.item_count
			_demo_filter_date_select.add_item(ds, idx)
			_demo_filter_date_select.set_item_metadata(idx, ds)
			if ds == _demo_filter_date_val:
				d_sel = idx
		if d_sel == 0 and _demo_filter_date_val != "":
			_demo_filter_date_val = ""
		_demo_filter_date_select.select(d_sel)


func _is_demo_freeze_meta(d: Dictionary) -> bool:
	return bool(d.get("is_freeze_tag", false)) or int(d.get("play_mode", -1)) == 3 or str(d.get("mode_name", "")).to_lower().contains("freeze") or str(d.get("mode_name", "")).to_lower().contains("замороз")


func _is_demo_duel_meta(d: Dictionary) -> bool:
	if _is_demo_freeze_meta(d):
		return false
	return bool(d.get("is_duel", false)) or str(d.get("mode_name", "")).to_lower().contains("duel") or str(d.get("mode_name", "")).to_lower().contains("дуэл")


func _demo_matches_filters(d: Dictionary, now_unix: int) -> bool:
	var is_freeze: bool = _is_demo_freeze_meta(d)
	var is_duel: bool = _is_demo_duel_meta(d)
	if _demo_filter_mode == "freeze" and not is_freeze:
		return false
	if _demo_filter_mode == "duel" and not is_duel:
		return false
	if _demo_filter_mode == "football" and (is_duel or is_freeze):
		return false
	if not _demo_filter_map_name.is_empty() and str(d.get("map_name", "")) != _demo_filter_map_name:
		return false
	if _demo_filter_date_val == "7d":
		var ts: int = int(d.get("timestamp", d.get("mtime", 0)))
		if ts > 0 and (now_unix - ts) > 7 * 86400:
			return false
	elif not _demo_filter_date_val.is_empty():
		if _demo_date_str(d) != _demo_filter_date_val:
			return false
	return true


func _rebuild_stick_demo_options() -> void:
	if _stick_demo_box == null or _stick_demo_select == null:
		return
	_stick_demo_box.visible = _compare_card.is_empty()
	if not _stick_demo_box.visible:
		if _demo_filter_row != null:
			_demo_filter_row.visible = false
		return
	if not _demos_cache_loaded:
		_demos_cache_loaded = true
		var ss: Node = get_node_or_null("/root/SettingsService")
		var ddir: String = str(ss.call("get_resolved_demos_dir")) if (ss != null and ss.has_method("get_resolved_demos_dir")) else "user://demos"
		_demos_meta_list = DemoFormatScript.list_demos_metadata(ddir, 300)
		_rebuild_demo_filter_dropdowns()

	if _demo_filter_row != null:
		_demo_filter_row.visible = not _demos_meta_list.is_empty()

	_stick_demo_select.clear()
	_stick_demo_select.add_item(I18nScript.t("— None (overall stats) —"), 0)
	_stick_demo_select.set_item_metadata(0, "")
	var sel_idx: int = 0
	var now_unix: int = int(Time.get_unix_time_from_system())
	for i in range(_demos_meta_list.size()):
		var d: Dictionary = _demos_meta_list[i]
		if not _demo_matches_filters(d, now_unix):
			continue
		var fp: String = str(d.get("file_path", ""))
		if fp.is_empty():
			continue
		var m_name: String = str(d.get("map_name", I18nScript.t("Map")))
		var dt_str: String = str(d.get("datetime", ""))
		var short_dt: String = dt_str.substr(5, 11) if dt_str.length() >= 16 else dt_str
		var dur_s: int = maxi(0, int(roundf(float(d.get("duration_sec", 0.0)))))
		var mode_tag: String = I18nScript.t("Z") if _is_demo_freeze_meta(d) else (I18nScript.t("D") if _is_demo_duel_meta(d) else I18nScript.t("F"))
		var label: String = "[%s] %s • %s (%d:%02d)" % [mode_tag, short_dt, m_name, dur_s / 60, dur_s % 60] if not short_dt.is_empty() else ("[%s] %s (%d:%02d)" % [mode_tag, m_name, dur_s / 60, dur_s % 60])
		var idx: int = _stick_demo_select.item_count
		_stick_demo_select.add_item(label, idx)
		_stick_demo_select.set_item_metadata(idx, fp)
		if fp == _selected_demo_path:
			sel_idx = idx
	if sel_idx == 0:
		_selected_demo_path = ""
	_stick_demo_select.select(sel_idx)


func _update_demo_player_selector(res: Dictionary) -> void:
	if _stick_demo_player_select == null or _stick_demo_player_lbl == null:
		return
	var players: Array = res.get("players", [])
	var show_sel: bool = bool(res.get("ok", false)) and players.size() > 1
	_stick_demo_player_lbl.visible = show_sel
	_stick_demo_player_select.visible = show_sel
	if not show_sel:
		return
	_stick_demo_player_select.clear()
	var chosen_pid: int = int(res.get("player_pid", -1))
	var sel_idx: int = 0
	for i in range(players.size()):
		var p: Dictionary = players[i]
		var pid: int = int(p.get("pid", -1))
		var pname: String = str(p.get("name", I18nScript.t("Pilot %d") % pid))
		if bool(p.get("bot", false)):
			pname += I18nScript.t(" [Bot]")
		_stick_demo_player_select.add_item(pname, i)
		_stick_demo_player_select.set_item_metadata(i, pid)
		if pid == chosen_pid:
			sel_idx = i
	if _stick_demo_player_select.item_count > 0:
		_stick_demo_player_select.select(sel_idx)


func _find_demo_meta_by_path(fp: String) -> Dictionary:
	for d in _demos_meta_list:
		if str(d.get("file_path", "")) == fp:
			return d
	return {}


func _rebuild_stick_map_options(stats: Node, heat_input: String) -> void:
	if _stick_map_select == null:
		return
	_stick_map_select.clear()
	_stick_map_select.add_item(I18nScript.t("All maps (total flight)"), 0)
	_stick_map_select.set_item_metadata(0, "")
	var sel_idx: int = 0
	if stats != null and stats.has_method("get_stick_maps_list"):
		var maps: Array = stats.get_stick_maps_list(heat_input)
		for i in range(maps.size()):
			var m: Dictionary = maps[i]
			var mk: String = str(m.get("map_key", ""))
			var mname: String = str(m.get("name", mk))
			var mcode: String = str(m.get("code", ""))
			var dur_txt: String = _fmt_duration_hours(float(m.get("samples", 0)) / 120.0)
			var label: String = ("%s [%s] (%s)" % [mname, mcode, dur_txt]) if not mcode.is_empty() else ("%s (%s)" % [mname, dur_txt])
			var item_idx: int = _stick_map_select.item_count
			_stick_map_select.add_item(label, item_idx)
			_stick_map_select.set_item_metadata(item_idx, mk)
			if mk == _selected_stick_map_key:
				sel_idx = item_idx
	if sel_idx == 0:
		_selected_stick_map_key = ""
	_stick_map_select.select(sel_idx)


static func _fmt_samples_dur(samples: int) -> String:
	var sec: int = maxi(0, int(roundf(float(samples) / 120.0)))
	if sec < 60:
		return I18nScript.t("~%d sec") % sec
	var mins: int = sec / 60
	if mins < 60:
		return I18nScript.t("~%d min") % mins
	var hrs: int = mins / 60
	return I18nScript.t("~%d h %d min") % [hrs, mins % 60]


func _rebuild_stick_clear_options(stats: Node, heat_input: String, cur_samples: int) -> void:
	if _stick_clear_box == null or _stick_clear_select == null:
		return
	_stick_clear_box.visible = _compare_card.is_empty()
	if not _stick_clear_box.visible:
		return
	var prev_key: String = ""
	if _stick_clear_select.selected >= 0 and _stick_clear_select.selected < _stick_clear_select.item_count:
		var prev_meta = _stick_clear_select.get_item_metadata(_stick_clear_select.selected)
		if prev_meta is Dictionary:
			prev_key = str(prev_meta.get("uid", ""))
	_stick_clear_select.clear()

	if not _selected_stick_map_key.is_empty():
		var m_idx: int = _stick_clear_select.item_count
		var m_label: String = I18nScript.t("Selected map (%s)") % _fmt_samples_dur(cur_samples)
		_stick_clear_select.add_item(m_label, m_idx)
		_stick_clear_select.set_item_metadata(m_idx, {
			"uid": "map:" + _selected_stick_map_key,
			"kind": "map",
			"map_key": _selected_stick_map_key,
			"input": heat_input,
			"samples": cur_samples,
			"label": I18nScript.t("Selected map"),
		})
	elif _heatmap_view != null and _heatmap_view.current_days_back >= 0:
		var d_back: int = _heatmap_view.current_days_back
		var p_name: String = I18nScript.t("Current session") if d_back == 0 else (I18nScript.t("Last %d d.") % d_back)
		var p_idx: int = _stick_clear_select.item_count
		_stick_clear_select.add_item("%s (%s)" % [p_name, _fmt_samples_dur(cur_samples)], p_idx)
		_stick_clear_select.set_item_metadata(p_idx, {
			"uid": "period:%d" % d_back,
			"kind": "period",
			"days_back": d_back,
			"input": heat_input,
			"samples": cur_samples,
			"label": p_name,
		})

	if stats != null and stats.has_method("get_stick_days_list"):
		var days: Array = stats.get_stick_days_list(heat_input)
		for d_entry in days:
			var d_str: String = str(d_entry.get("day", ""))
			var d_smp: int = int(d_entry.get("samples", 0))
			var d_idx: int = _stick_clear_select.item_count
			_stick_clear_select.add_item(I18nScript.t("Day: %s (%s)") % [d_str, _fmt_samples_dur(d_smp)], d_idx)
			_stick_clear_select.set_item_metadata(d_idx, {
				"uid": "day:" + d_str,
				"kind": "day",
				"day": d_str,
				"input": heat_input,
				"samples": d_smp,
				"label": I18nScript.t("Day %s") % d_str,
			})

	if _stick_clear_select.item_count > 0:
		_stick_clear_select.add_separator()
	var all_samples: int = 0
	if stats != null and stats.has_method("get_stick_heatmap"):
		var hm_all: Dictionary = stats.get_stick_heatmap(heat_input, -1, "all", "")
		var hm_all_l: Array = hm_all.get("left", [])
		if hm_all_l.size() > PlayerStatsStore.STICK_TICKS_IDX:
			all_samples = int(hm_all_l[PlayerStatsStore.STICK_TICKS_IDX])
	var all_idx: int = _stick_clear_select.item_count
	_stick_clear_select.add_item(I18nScript.t("All time (all days & maps)"), all_idx)
	_stick_clear_select.set_item_metadata(all_idx, {
		"uid": "all",
		"kind": "all",
		"input": heat_input,
		"samples": all_samples,
		"label": I18nScript.t("All time (all days & maps)"),
	})

	var sel_idx: int = 0
	for i in range(_stick_clear_select.item_count):
		var meta = _stick_clear_select.get_item_metadata(i)
		if meta is Dictionary and str(meta.get("uid", "")) == prev_key:
			sel_idx = i
			break
	if _stick_clear_select.item_count > 0:
		_stick_clear_select.select(sel_idx)


func _update_stick_clear_button(stats: Node) -> void:
	if _btn_stick_clear == null or _stick_clear_select == null:
		return
	var trust_ok: bool = (stats != null and stats.has_method("get_trust_status") and str(stats.get_trust_status()) == "verified")
	if not trust_ok:
		_btn_stick_clear.disabled = true
		_btn_stick_clear.tooltip_text = I18nScript.t("Deletion unavailable: profile signature is unverified")
		return
	var sel: int = _stick_clear_select.selected
	if sel < 0 or sel >= _stick_clear_select.item_count:
		_btn_stick_clear.disabled = true
		_btn_stick_clear.tooltip_text = ""
		return
	var meta = _stick_clear_select.get_item_metadata(sel)
	if not (meta is Dictionary) or int(meta.get("samples", 0)) <= 0:
		_btn_stick_clear.disabled = true
		_btn_stick_clear.tooltip_text = I18nScript.t("No data to delete")
		return
	_btn_stick_clear.disabled = false
	_btn_stick_clear.tooltip_text = I18nScript.t("Delete selected stick data")


func _on_stick_clear_pressed() -> void:
	if _stick_clear_select == null or _confirm_dialog == null:
		return
	var sel: int = _stick_clear_select.selected
	if sel < 0 or sel >= _stick_clear_select.item_count:
		return
	var meta = _stick_clear_select.get_item_metadata(sel)
	if not (meta is Dictionary):
		return
	_pending_clear_action = meta.duplicate(true)
	var kind: String = str(meta.get("kind", ""))
	var inp: String = str(meta.get("input", "pad"))
	var dev_name: String = I18nScript.t("KB+M") if inp == "kbm" else I18nScript.t("Controller / Gamepad")
	var smp: int = int(meta.get("samples", 0))
	var area_label: String = str(meta.get("label", ""))
	var title_txt: String = I18nScript.t("CLEAR ALL STICK STATS?") if kind == "all" else I18nScript.t("DELETE STICK STATS")
	var ok_txt: String = I18nScript.t("CLEAR ALL") if kind == "all" else I18nScript.t("DELETE")
	var ticks_cnt: int = maxi(0, smp)
	var msg := I18nScript.t("Delete stick heatmap data?\n\nScope: %s\nDevice: %s\nSize: %s (%d ticks)\n\nThis action cannot be undone.\nMatch stats (wins, goals, rating) will not change.") % [area_label, dev_name, _fmt_samples_dur(smp), ticks_cnt]
	_confirm_dialog.open(title_txt, msg, ok_txt)


func _on_stick_clear_confirmed() -> void:
	if _pending_clear_action.is_empty():
		return
	var stats: Node = get_node_or_null("/root/StatsService")
	if stats == null:
		_pending_clear_action.clear()
		return
	var kind: String = str(_pending_clear_action.get("kind", ""))
	var inp: String = str(_pending_clear_action.get("input", "pad"))
	if kind == "map" and stats.has_method("delete_map_stick_data"):
		stats.delete_map_stick_data(str(_pending_clear_action.get("map_key", "")), inp)
		_selected_stick_map_key = ""
	elif kind == "period" and stats.has_method("delete_stick_recent_days"):
		stats.delete_stick_recent_days(int(_pending_clear_action.get("days_back", 0)), inp, "all")
	elif kind == "day" and stats.has_method("delete_stick_day"):
		stats.delete_stick_day(str(_pending_clear_action.get("day", "")), inp, "all")
	elif kind == "all" and stats.has_method("clear_all_stick_data"):
		stats.clear_all_stick_data(inp, "all", true)
		_selected_stick_map_key = ""
	_pending_clear_action.clear()
	_refresh_heatmap()


static func _fmt_duration_short(sec: float) -> String:
	var s: int = maxi(0, int(roundf(sec)))
	var m: int = s / 60
	var rem: int = s % 60
	return "%d:%02d" % [m, rem]


static func _fmt_duration_hours(sec: float) -> String:
	var total_m: int = maxi(0, int(sec / 60.0))
	var h: int = total_m / 60
	var m: int = total_m % 60
	if h > 0:
		return I18nScript.t("%d h %02d min") % [h, m]
	return I18nScript.t("%d min") % m
