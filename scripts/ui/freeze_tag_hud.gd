class_name FreezeTagHud
extends Control

# ==============================================================================
# FreezeTagHud — Игровой HUD режима «Заморозка» (П5б, Этап 4.8, Acid Volt)
# - Компактное верхнее табло (Раунд / Счёт / Таймер) + 4v4 аватарки со статусами
# - Статусы слотов: Живой / Заморожен (иней + полоска) / Выбывший (череп + таймер)
# - Центральный отсчёт старта и форы в стиле футбольного CountdownOverlay
# - Выразительные Acid Volt баннеры с SVG-иконками и ролевым акцентом
# - Чистое скрытие при финале матча (hide_for_match_end)
# - Встроенная настраиваемая 2D-миникарта с ролевой раскраской и камерой
# ==============================================================================

const GameRulesScript := preload("res://autoload/game_rules.gd")
const MinimapHudScript := preload("res://scripts/ui/minimap_hud.gd")
const AvatarServiceScript := preload("res://scripts/core/avatar_service.gd")
const UIIconsScript := preload("res://ui/ui_icons.gd")
const UITheme := preload("res://ui/theme/ui_theme.tres")
const UI := preload("res://ui/ui_constants.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")

const COL_HUNTER := Color(0.28, 0.78, 1.0)
const COL_RUNNER := Color(1.0, 0.56, 0.16)
const COL_ICE := Color(0.45, 0.92, 1.0)

const SLOT_SIZE_PX: int = 50
const MAX_TEAM_SLOTS: int = 4

var minimap: Control = null

var _top_panel: Control = null
var _top_sb: ChamferStyleBox = null
var _center_card: PanelContainer = null
var _lbl_round: Label = null
var _lbl_score: Label = null
var _lbl_score_blue: Label = null
var _lbl_score_orange: Label = null
var _lbl_timer: Label = null
var _lbl_role: Label = null

var _slots_left_box: HBoxContainer = null
var _slots_right_box: HBoxContainer = null
var _blue_slots: Array[Dictionary] = []
var _orange_slots: Array[Dictionary] = []
var _avatar_tex_cache: Dictionary = {}

var _shield_panel: PanelContainer = null
var _lbl_shield: Label = null

var _event_panel: PanelContainer = null
var _event_sb: ChamferStyleBox = null
var _lbl_event: Label = null
var _event_timer: float = 0.0

var _unfreeze_panel: PanelContainer = null
var _lbl_unfreeze: Label = null
var _bar_unfreeze: ProgressBar = null

var _countdown_panel: PanelContainer = null
var _countdown_sb: ChamferStyleBox = null
var _lbl_cd_caption: Label = null
var _lbl_cd_num: Label = null
var _cd_tick_l: ColorRect = null
var _cd_tick_r: ColorRect = null
var _last_cd_key: String = ""

var _banner_panel: PanelContainer = null
var _banner_sb: ChamferStyleBox = null
var _banner_top_bar: ColorRect = null
var _banner_icon_box: PanelContainer = null
var _banner_icon_sb: ChamferStyleBox = null
var _banner_icon_rect: TextureRect = null
var _lbl_banner_tag: Label = null
var _lbl_banner_title: Label = null
var _lbl_banner_sub: Label = null
var _banner_timer: float = 0.0

var _mgr: Node = null
var _local_pid: int = 1
var _local_team: String = "blue"
var _ui_built: bool = false
const MGR_REFRESH_INTERVAL: float = 0.10

var _last_heading_xz: Vector2 = Vector2(0.0, -1.0)
var _radar_entries_buf: Array = []
var _radar_entry_pool: Array[Dictionary] = []
var _last_remote_dict: Variant = null
var _all_pids_buf: Array[int] = []
var _blue_pids_buf: Array[int] = []
var _orange_pids_buf: Array[int] = []
var _mgr_refresh_acc: float = 0.0
var _mgr_refresh_init: bool = false
var _last_mgr_phase: int = -1
var _last_mgr_round: int = -1
var _last_mgr_hunter: String = ""
var _last_local_frozen: bool = false

var _last_wb: int = -1
var _last_wo: int = -1
var _last_blue_col: Color = Color.TRANSPARENT
var _last_orange_col: Color = Color.TRANSPARENT
var _last_timer_col: Color = Color.TRANSPARENT
var _last_role_col: Color = Color.TRANSPARENT
var _last_cd_num_col: Color = Color.TRANSPARENT
var _last_shield_txt: String = ""
var _last_uf_key: String = ""

var _catch_flash_rect: ColorRect = null
var _catch_flash_mat: ShaderMaterial = null
var _catch_flash_timer: float = 0.0
var _catch_badge_panel: PanelContainer = null
var _lbl_catch_badge: Label = null
var _catch_badge_timer: float = 0.0

static var _cached_slot_frost_shader: Shader = null
static var _cached_catch_flash_shader: Shader = null


## Процедурная рамка из острых сосулек поверх слота замороженного игрока.
class IcicleFrameControl extends Control:
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip_contents = false

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w <= 2.0 or h <= 2.0:
			return
		var rect := Rect2(Vector2.ZERO, size)
		# Внешнее ледяное свечение и кристальная рамка
		draw_rect(rect.grow(1.5), Color(0.25, 0.85, 1.0, 0.55), false, 3.0)
		draw_rect(rect, Color(0.72, 0.96, 1.0, 0.98), false, 2.0)
		draw_rect(rect.grow(-1.5), Color(1.0, 1.0, 1.0, 0.85), false, 1.0)

		var col_light := Color(0.88, 0.98, 1.0, 0.96)
		var col_cyan := Color(0.32, 0.82, 1.0, 0.94)
		var col_spec := Color(1.0, 1.0, 1.0, 0.92)

		# Верхний ряд из 6 гранёных сосулек, свисающих по верхнему краю
		var top_specs: Array = [
			[0.10, 0.14, 10.5],
			[0.26, 0.15, 14.0],
			[0.42, 0.12, 8.0],
			[0.57, 0.15, 13.0],
			[0.74, 0.14, 11.5],
			[0.90, 0.13, 7.5],
		]
		for sp in top_specs:
			var cx: float = float(sp[0]) * w
			var hw: float = float(sp[1]) * w * 0.5
			var len_y: float = float(sp[2])
			var y_top: float = -2.5
			var tip := Vector2(cx, len_y)
			var p_left := Vector2(cx - hw, y_top)
			var p_mid := Vector2(cx, y_top - 0.5)
			var p_right := Vector2(cx + hw, y_top)
			draw_colored_polygon(PackedVector2Array([p_left, p_mid, tip]), col_light)
			draw_colored_polygon(PackedVector2Array([p_mid, p_right, tip]), col_cyan)
			draw_line(p_mid, tip, col_spec, 1.0)

		# Нижний ряд из 5 острых сосулек по нижней кромке
		var bot_specs: Array = [
			[0.16, 0.12, 6.0],
			[0.34, 0.13, 8.0],
			[0.52, 0.11, 5.0],
			[0.70, 0.13, 7.5],
			[0.86, 0.11, 4.5],
		]
		for bsp in bot_specs:
			var bx: float = float(bsp[0]) * w
			var bhw: float = float(bsp[1]) * w * 0.5
			var blen: float = float(bsp[2])
			var y_base: float = h - 0.5
			var btip := Vector2(bx, h + blen)
			var bl := Vector2(bx - bhw, y_base)
			var bm := Vector2(bx, y_base)
			var br := Vector2(bx + bhw, y_base)
			draw_colored_polygon(PackedVector2Array([bl, bm, btip]), col_light)
			draw_colored_polygon(PackedVector2Array([bm, br, btip]), col_cyan)
			draw_line(bm, btip, col_spec, 0.9)

		# Боковые ледяные шипы у верхних углов
		draw_colored_polygon(PackedVector2Array([Vector2(0.0, 4.0), Vector2(0.0, 10.0), Vector2(-4.5, 7.0)]), col_cyan)
		draw_colored_polygon(PackedVector2Array([Vector2(w, 4.0), Vector2(w, 10.0), Vector2(w + 4.5, 7.0)]), col_cyan)



static func _get_catch_flash_shader() -> Shader:
	if _cached_catch_flash_shader != null:
		return _cached_catch_flash_shader
	_cached_catch_flash_shader = Shader.new()
	_cached_catch_flash_shader.code = """shader_type canvas_item;

uniform float strength : hint_range(0.0, 1.0) = 0.0;
uniform vec4 ice_color : source_color = vec4(0.32, 0.90, 1.0, 1.0);
uniform vec4 volt_color : source_color = vec4(0.78, 1.0, 0.24, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float edge = max(abs(p.x), abs(p.y));
	float angle = atan(p.y, p.x);
	float shard = 0.72 + 0.28 * sin(angle * 12.0 + r * 8.0);
	float mask = smoothstep(0.42, 1.18, max(r * 0.92, edge)) * shard;
	vec3 col = mix(ice_color.rgb, volt_color.rgb, smoothstep(0.78, 1.05, edge) * 0.35);
	COLOR = vec4(col, clamp(mask * strength * 0.68, 0.0, 0.78));
}
"""
	return _cached_catch_flash_shader


static func _get_slot_frost_shader() -> Shader:
	if _cached_slot_frost_shader != null:
		return _cached_slot_frost_shader
	_cached_slot_frost_shader = Shader.new()
	_cached_slot_frost_shader.code = """shader_type canvas_item;

uniform float time_sec : hint_range(0.0, 10000.0) = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float edge = max(abs(p.x), abs(p.y));
	float angle = atan(p.y, p.x);
	float crystal = 0.5 + 0.5 * sin(angle * 8.0 + edge * 10.0) * cos(angle * 5.0 - time_sec * 1.4);
	float rim = smoothstep(0.45, 1.0, edge) * (0.55 + 0.45 * crystal);
	float veil = 0.16 + rim * 0.58;
	vec3 col = mix(vec3(0.45, 0.88, 1.0), vec3(0.88, 0.98, 1.0), rim);
	COLOR = vec4(col, clamp(veil, 0.0, 0.82));
}
"""
	return _cached_slot_frost_shader


func _init() -> void:
	name = "FreezeTagHUD"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	name = "FreezeTagHUD"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UITheme
	_ensure_ui()
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null and nm.has_signal("avatars_updated") and not nm.avatars_updated.is_connected(_on_avatars_updated):
		nm.avatars_updated.connect(_on_avatars_updated)


func _on_avatars_updated(_avatars: Dictionary) -> void:
	_avatar_tex_cache.clear()
	_refresh_from_manager()


func _make_acid_box(border_col: Color, cut: float = UI.CUT_SM, bg_alpha: float = 0.88) -> ChamferStyleBox:
	var sb := ChamferStyleBox.new()
	sb.cut_size = cut
	sb.border_width = 1.6
	sb.corner_brackets = true
	sb.fill_color = Color(UI.BG_PANEL.r, UI.BG_PANEL.g, UI.BG_PANEL.b, bg_alpha)
	sb.border_color = border_col
	return sb


func _build_team_slot(idx: int) -> Dictionary:
	var slot_wrap := Control.new()
	slot_wrap.name = "TeamSlot_%d" % idx
	slot_wrap.custom_minimum_size = Vector2(SLOT_SIZE_PX, SLOT_SIZE_PX)
	slot_wrap.size = Vector2(SLOT_SIZE_PX, SLOT_SIZE_PX)
	slot_wrap.clip_contents = false
	slot_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot_wrap.visible = false

	var def_tex: Texture2D = AvatarServiceScript.get_default_texture(false)
	var avatar_box: PanelContainer = AvatarServiceScript.build_avatar_widget(def_tex, SLOT_SIZE_PX, COL_HUNTER)
	avatar_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	slot_wrap.add_child(avatar_box)

	var frost_rect := ColorRect.new()
	frost_rect.name = "FrostOverlay"
	frost_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	frost_rect.offset_left = 2.0
	frost_rect.offset_top = 2.0
	frost_rect.offset_right = -2.0
	frost_rect.offset_bottom = -2.0
	frost_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fmat := ShaderMaterial.new()
	fmat.shader = _get_slot_frost_shader()
	frost_rect.material = fmat
	frost_rect.visible = false
	slot_wrap.add_child(frost_rect)

	var icicle_frame := IcicleFrameControl.new()
	icicle_frame.name = "IcicleFrame"
	icicle_frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	icicle_frame.visible = false
	slot_wrap.add_child(icicle_frame)

	var uf_bg := ColorRect.new()
	uf_bg.name = "SlotUnfreezeBg"
	uf_bg.anchor_left = 0.0
	uf_bg.anchor_right = 1.0
	uf_bg.anchor_top = 1.0
	uf_bg.anchor_bottom = 1.0
	uf_bg.offset_left = 2.0
	uf_bg.offset_right = -2.0
	uf_bg.offset_top = -7.0
	uf_bg.offset_bottom = -2.0
	uf_bg.color = Color(0.04, 0.06, 0.10, 0.85)
	uf_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	uf_bg.visible = false
	slot_wrap.add_child(uf_bg)

	var uf_fill := ColorRect.new()
	uf_fill.name = "SlotUnfreezeFill"
	uf_fill.anchor_left = 0.0
	uf_fill.anchor_right = 0.0
	uf_fill.anchor_top = 0.0
	uf_fill.anchor_bottom = 1.0
	uf_fill.color = UI.ACCENT_PRIMARY
	uf_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	uf_bg.add_child(uf_fill)

	var dead_wrap := Control.new()
	dead_wrap.name = "DeadOverlay"
	dead_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	dead_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dead_wrap.visible = false
	slot_wrap.add_child(dead_wrap)

	var dead_dim := ColorRect.new()
	dead_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dead_dim.offset_left = 2.0
	dead_dim.offset_top = 2.0
	dead_dim.offset_right = -2.0
	dead_dim.offset_bottom = -2.0
	dead_dim.color = Color(0.05, 0.06, 0.09, 0.72)
	dead_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dead_wrap.add_child(dead_dim)

	var skull_icon := TextureRect.new()
	skull_icon.texture = UIIconsScript.get_icon("skull")
	skull_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	skull_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	skull_icon.custom_minimum_size = Vector2(24.0, 24.0)
	skull_icon.anchor_left = 0.5
	skull_icon.anchor_right = 0.5
	skull_icon.anchor_top = 0.5
	skull_icon.anchor_bottom = 0.5
	skull_icon.offset_left = -12.0
	skull_icon.offset_right = 12.0
	skull_icon.offset_top = -13.0
	skull_icon.offset_bottom = 11.0
	skull_icon.modulate = Color(0.95, 0.95, 0.96, 0.94)
	skull_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dead_wrap.add_child(skull_icon)

	var respawn_bg := ColorRect.new()
	respawn_bg.anchor_left = 0.0
	respawn_bg.anchor_right = 1.0
	respawn_bg.anchor_top = 1.0
	respawn_bg.anchor_bottom = 1.0
	respawn_bg.offset_left = 2.0
	respawn_bg.offset_right = -2.0
	respawn_bg.offset_top = -15.0
	respawn_bg.offset_bottom = -1.0
	respawn_bg.color = Color(0.04, 0.05, 0.08, 0.92)
	respawn_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	respawn_bg.visible = false
	dead_wrap.add_child(respawn_bg)

	var lbl_respawn := Label.new()
	lbl_respawn.set_anchors_preset(Control.PRESET_FULL_RECT)
	lbl_respawn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl_respawn.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl_respawn.add_theme_font_size_override("font_size", 11)
	lbl_respawn.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	lbl_respawn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	respawn_bg.add_child(lbl_respawn)

	var self_tag := ColorRect.new()
	self_tag.name = "SelfMarker"
	self_tag.anchor_left = 0.5
	self_tag.anchor_right = 0.5
	self_tag.anchor_top = 0.0
	self_tag.anchor_bottom = 0.0
	self_tag.offset_left = -8.0
	self_tag.offset_right = 8.0
	self_tag.offset_top = -2.0
	self_tag.offset_bottom = 2.0
	self_tag.color = UI.ACCENT_PRIMARY
	self_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	self_tag.visible = false
	slot_wrap.add_child(self_tag)

	var shield_ring := ReferenceRect.new()
	shield_ring.name = "ShieldRing"
	shield_ring.set_anchors_preset(Control.PRESET_FULL_RECT)
	shield_ring.border_color = COL_ICE
	shield_ring.border_width = 2.0
	shield_ring.editor_only = false
	shield_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shield_ring.visible = false
	slot_wrap.add_child(shield_ring)

	return {
		"root": slot_wrap,
		"avatar_box": avatar_box,
		"avatar_tex": avatar_box.get_node_or_null("AvatarTex") as TextureRect,
		"frost": frost_rect,
		"icicle_frame": icicle_frame,
		"uf_bg": uf_bg,
		"uf_fill": uf_fill,
		"dead": dead_wrap,
		"respawn_bg": respawn_bg,
		"lbl_respawn": lbl_respawn,
		"self_tag": self_tag,
		"shield_ring": shield_ring,
		"last_pid": -1,
		"last_border": Color.TRANSPARENT,
		"last_status": -1,
		"last_resp_sec": -1,
		"last_uf_prog": -1.0,
	}


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true

	# 1. Настраиваемая 2D-миникарта
	minimap = MinimapHudScript.new()
	add_child(minimap)

	# 2. Компактное верхнее табло + 4v4 аватарки
	_top_panel = HBoxContainer.new()
	_top_panel.name = "FreezeTopBar"
	_top_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_panel.anchor_left = 0.5
	_top_panel.anchor_right = 0.5
	_top_panel.anchor_top = 0.0
	_top_panel.anchor_bottom = 0.0
	_top_panel.offset_left = -336.0
	_top_panel.offset_right = 336.0
	_top_panel.offset_top = 10.0
	_top_panel.offset_bottom = 66.0
	_top_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	(_top_panel as HBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	(_top_panel as HBoxContainer).add_theme_constant_override("separation", 10)
	add_child(_top_panel)

	_slots_left_box = HBoxContainer.new()
	_slots_left_box.name = "BlueSlots"
	_slots_left_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slots_left_box.alignment = BoxContainer.ALIGNMENT_END
	_slots_left_box.custom_minimum_size = Vector2(218.0, SLOT_SIZE_PX)
	_slots_left_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slots_left_box.add_theme_constant_override("separation", 6)
	_top_panel.add_child(_slots_left_box)
	_blue_slots.clear()
	for i in range(MAX_TEAM_SLOTS):
		var sl: Dictionary = _build_team_slot(i)
		_slots_left_box.add_child(sl["root"] as Control)
		_blue_slots.append(sl)

	_center_card = PanelContainer.new()
	_center_card.name = "FreezeCenterScore"
	_center_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center_card.custom_minimum_size = Vector2(216.0, 52.0)
	_top_sb = _make_acid_box(Color(0.32, 0.82, 1.0, 0.82), UI.CUT_SM, 0.90)
	_top_sb.content_margin_left = 12.0
	_top_sb.content_margin_right = 12.0
	_top_sb.content_margin_top = 4.0
	_top_sb.content_margin_bottom = 4.0
	_center_card.add_theme_stylebox_override("panel", _top_sb)
	_top_panel.add_child(_center_card)

	var c_vb := VBoxContainer.new()
	c_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	c_vb.add_theme_constant_override("separation", 1)
	_center_card.add_child(c_vb)

	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.alignment = BoxContainer.ALIGNMENT_CENTER
	top_row.add_theme_constant_override("separation", 8)
	c_vb.add_child(top_row)

	var score_row := HBoxContainer.new()
	score_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	score_row.alignment = BoxContainer.ALIGNMENT_CENTER
	score_row.add_theme_constant_override("separation", 3)
	top_row.add_child(score_row)

	_lbl_score_blue = Label.new()
	_lbl_score_blue.theme_type_variation = &"LabelHudNumber"
	_lbl_score_blue.add_theme_font_size_override("font_size", 21)
	_lbl_score_blue.add_theme_color_override("font_color", COL_HUNTER)
	_lbl_score_blue.text = "0"
	score_row.add_child(_lbl_score_blue)

	_lbl_score = Label.new()
	_lbl_score.theme_type_variation = &"LabelHudNumber"
	_lbl_score.add_theme_font_size_override("font_size", 18)
	_lbl_score.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_lbl_score.text = ":"
	score_row.add_child(_lbl_score)

	_lbl_score_orange = Label.new()
	_lbl_score_orange.theme_type_variation = &"LabelHudNumber"
	_lbl_score_orange.add_theme_font_size_override("font_size", 21)
	_lbl_score_orange.add_theme_color_override("font_color", COL_RUNNER)
	_lbl_score_orange.text = "0"
	score_row.add_child(_lbl_score_orange)

	var sep_v := ColorRect.new()
	sep_v.custom_minimum_size = Vector2(1.0, 18.0)
	sep_v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sep_v.color = Color(1.0, 1.0, 1.0, 0.18)
	sep_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(sep_v)

	_lbl_timer = Label.new()
	_lbl_timer.theme_type_variation = &"LabelHudNumber"
	_lbl_timer.add_theme_font_size_override("font_size", 21)
	_lbl_timer.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	_lbl_timer.text = "02:00"
	top_row.add_child(_lbl_timer)

	var bot_row := HBoxContainer.new()
	bot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bot_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bot_row.add_theme_constant_override("separation", 10)
	c_vb.add_child(bot_row)

	_lbl_round = Label.new()
	_lbl_round.theme_type_variation = &"LabelHudCaption"
	_lbl_round.add_theme_font_size_override("font_size", 11)
	_lbl_round.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_lbl_round.text = I18nScript.t("ROUND 1/6")
	bot_row.add_child(_lbl_round)

	_lbl_role = Label.new()
	_lbl_role.theme_type_variation = &"LabelHudCaption"
	_lbl_role.add_theme_font_size_override("font_size", 11)
	_lbl_role.add_theme_color_override("font_color", COL_HUNTER)
	_lbl_role.text = I18nScript.t("RUNNER")
	bot_row.add_child(_lbl_role)

	_slots_right_box = HBoxContainer.new()
	_slots_right_box.name = "OrangeSlots"
	_slots_right_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_slots_right_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	_slots_right_box.custom_minimum_size = Vector2(218.0, SLOT_SIZE_PX)
	_slots_right_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slots_right_box.add_theme_constant_override("separation", 6)
	_top_panel.add_child(_slots_right_box)
	_orange_slots.clear()
	for i in range(MAX_TEAM_SLOTS):
		var sr: Dictionary = _build_team_slot(i)
		_slots_right_box.add_child(sr["root"] as Control)
		_orange_slots.append(sr)

	# 2b. Плашка щита неуязвимости (под табло)
	_shield_panel = PanelContainer.new()
	_shield_panel.name = "FreezeShieldBadge"
	_shield_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shield_panel.anchor_left = 0.5
	_shield_panel.anchor_right = 0.5
	_shield_panel.anchor_top = 0.0
	_shield_panel.anchor_bottom = 0.0
	_shield_panel.offset_left = -140.0
	_shield_panel.offset_right = 140.0
	_shield_panel.offset_top = 72.0
	_shield_panel.offset_bottom = 100.0
	_shield_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_shield_panel.visible = false
	var sh_sb := _make_acid_box(Color(0.45, 0.96, 1.0, 0.90), 6.0, 0.88)
	sh_sb.content_margin_left = 10.0
	sh_sb.content_margin_right = 10.0
	sh_sb.content_margin_top = 3.0
	sh_sb.content_margin_bottom = 3.0
	_shield_panel.add_theme_stylebox_override("panel", sh_sb)
	add_child(_shield_panel)

	_lbl_shield = Label.new()
	_lbl_shield.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_shield.add_theme_font_size_override("font_size", 12)
	_lbl_shield.add_theme_color_override("font_color", Color(0.65, 0.98, 1.0))
	_lbl_shield.text = I18nScript.t("🛡 INVULN SHIELD: 1.0s")
	_shield_panel.add_child(_lbl_shield)

	# 2c. Event-toast обратной связи (пролёт, чекпоинты, анти-кемпинг)
	_event_panel = PanelContainer.new()
	_event_panel.name = "FreezeEventToast"
	_event_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_event_panel.anchor_left = 0.5
	_event_panel.anchor_right = 0.5
	_event_panel.anchor_top = 0.0
	_event_panel.anchor_bottom = 0.0
	_event_panel.offset_left = -180.0
	_event_panel.offset_right = 180.0
	_event_panel.offset_top = 106.0
	_event_panel.offset_bottom = 136.0
	_event_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_event_panel.visible = false
	_event_sb = _make_acid_box(UI.ACCENT_PRIMARY, 6.0, 0.90)
	_event_sb.content_margin_left = 12.0
	_event_sb.content_margin_right = 12.0
	_event_sb.content_margin_top = 4.0
	_event_sb.content_margin_bottom = 4.0
	_event_panel.add_theme_stylebox_override("panel", _event_sb)
	add_child(_event_panel)

	_lbl_event = Label.new()
	_lbl_event.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_event.add_theme_font_size_override("font_size", 13)
	_lbl_event.add_theme_color_override("font_color", UI.ACCENT_PRIMARY)
	_event_panel.add_child(_lbl_event)

	# 3. Шкала прогресса разморозки
	_unfreeze_panel = PanelContainer.new()
	_unfreeze_panel.name = "FreezeUnfreezePanel"
	_unfreeze_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_unfreeze_panel.anchor_left = 0.5
	_unfreeze_panel.anchor_right = 0.5
	_unfreeze_panel.anchor_top = 1.0
	_unfreeze_panel.anchor_bottom = 1.0
	_unfreeze_panel.offset_left = -175.0
	_unfreeze_panel.offset_right = 175.0
	_unfreeze_panel.offset_top = -196.0
	_unfreeze_panel.offset_bottom = -146.0
	_unfreeze_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_unfreeze_panel.visible = false

	var uf_sb := _make_acid_box(Color(0.40, 0.92, 1.0, 0.90), UI.CUT_SM, 0.90)
	uf_sb.content_margin_left = 12.0
	uf_sb.content_margin_right = 12.0
	uf_sb.content_margin_top = 6.0
	uf_sb.content_margin_bottom = 6.0
	_unfreeze_panel.add_theme_stylebox_override("panel", uf_sb)
	add_child(_unfreeze_panel)

	var uf_vb := VBoxContainer.new()
	uf_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	uf_vb.add_theme_constant_override("separation", 4)
	_unfreeze_panel.add_child(uf_vb)

	_lbl_unfreeze = Label.new()
	_lbl_unfreeze.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_unfreeze.add_theme_font_size_override("font_size", 13)
	_lbl_unfreeze.add_theme_color_override("font_color", Color(0.76, 0.97, 1.0))
	_lbl_unfreeze.text = I18nScript.t("UNFREEZE 0%")
	uf_vb.add_child(_lbl_unfreeze)

	_bar_unfreeze = ProgressBar.new()
	_bar_unfreeze.min_value = 0.0
	_bar_unfreeze.max_value = 100.0
	_bar_unfreeze.value = 0.0
	_bar_unfreeze.show_percentage = false
	_bar_unfreeze.custom_minimum_size = Vector2(290.0, 11.0)
	for cp in GameRulesScript.FREEZE_UNFREEZE_CHECKPOINTS:
		var tick := ColorRect.new()
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tick.color = Color(1.0, 1.0, 1.0, 0.78)
		tick.anchor_left = cp
		tick.anchor_right = cp
		tick.anchor_top = 0.0
		tick.anchor_bottom = 1.0
		tick.offset_left = -1.0
		tick.offset_right = 1.0
		_bar_unfreeze.add_child(tick)
	uf_vb.add_child(_bar_unfreeze)

	# 4. Центральный баннер (стиль Acid Volt с SVG-бейджем)
	_banner_panel = PanelContainer.new()
	_banner_panel.name = "FreezeBannerPanel"
	_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_panel.anchor_left = 0.5
	_banner_panel.anchor_right = 0.5
	_banner_panel.anchor_top = 0.11
	_banner_panel.anchor_bottom = 0.11
	_banner_panel.offset_left = -265.0
	_banner_panel.offset_right = 265.0
	_banner_panel.offset_top = 0.0
	_banner_panel.offset_bottom = 84.0
	_banner_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner_panel.pivot_offset = Vector2(265.0, 42.0)
	_banner_panel.visible = false

	_banner_sb = _make_acid_box(Color(0.45, 0.88, 1.0, 0.94), UI.CUT_PANEL, 0.92)
	_banner_sb.border_width = 2.2
	_banner_sb.content_margin_left = 0.0
	_banner_sb.content_margin_right = 0.0
	_banner_sb.content_margin_top = 0.0
	_banner_sb.content_margin_bottom = 0.0
	_banner_panel.add_theme_stylebox_override("panel", _banner_sb)
	add_child(_banner_panel)

	var b_root_vb := VBoxContainer.new()
	b_root_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_root_vb.add_theme_constant_override("separation", 0)
	_banner_panel.add_child(b_root_vb)

	_banner_top_bar = ColorRect.new()
	_banner_top_bar.custom_minimum_size = Vector2(0.0, 3.0)
	_banner_top_bar.color = COL_ICE
	_banner_top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_root_vb.add_child(_banner_top_bar)

	var b_pad := MarginContainer.new()
	b_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_pad.add_theme_constant_override("margin_left", 16)
	b_pad.add_theme_constant_override("margin_right", 18)
	b_pad.add_theme_constant_override("margin_top", 10)
	b_pad.add_theme_constant_override("margin_bottom", 12)
	b_root_vb.add_child(b_pad)

	var b_hb := HBoxContainer.new()
	b_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_hb.alignment = BoxContainer.ALIGNMENT_CENTER
	b_hb.add_theme_constant_override("separation", 14)
	b_pad.add_child(b_hb)

	_banner_icon_box = PanelContainer.new()
	_banner_icon_box.custom_minimum_size = Vector2(46.0, 46.0)
	_banner_icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_banner_icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_icon_sb = ChamferStyleBox.new()
	_banner_icon_sb.cut_size = 7.0
	_banner_icon_sb.border_width = 1.6
	_banner_icon_sb.corner_brackets = false
	_banner_icon_sb.fill_color = Color(0.15, 0.40, 0.55, 0.22)
	_banner_icon_sb.border_color = COL_ICE
	_banner_icon_sb.set_content_margin_all(9)
	_banner_icon_box.add_theme_stylebox_override("panel", _banner_icon_sb)
	b_hb.add_child(_banner_icon_box)

	_banner_icon_rect = TextureRect.new()
	_banner_icon_rect.texture = UIIconsScript.get_icon("target")
	_banner_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_banner_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_banner_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_icon_box.add_child(_banner_icon_rect)

	var b_vb := VBoxContainer.new()
	b_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_vb.add_theme_constant_override("separation", 2)
	b_hb.add_child(b_vb)

	_lbl_banner_tag = Label.new()
	_lbl_banner_tag.theme_type_variation = &"LabelHudCaption"
	_lbl_banner_tag.add_theme_font_size_override("font_size", 10)
	_lbl_banner_tag.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_lbl_banner_tag.text = I18nScript.t("/// FREEZE TAG \\\\\\")
	b_vb.add_child(_lbl_banner_tag)

	_lbl_banner_title = Label.new()
	_lbl_banner_title.theme_type_variation = &"LabelTitle"
	_lbl_banner_title.add_theme_font_size_override("font_size", 26)
	_lbl_banner_title.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	b_vb.add_child(_lbl_banner_title)

	_lbl_banner_sub = Label.new()
	_lbl_banner_sub.add_theme_font_size_override("font_size", 13)
	_lbl_banner_sub.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	b_vb.add_child(_lbl_banner_sub)

	# 5. Центральный отсчёт старта/форы (как в футболе CountdownOverlay)
	_countdown_panel = PanelContainer.new()
	_countdown_panel.name = "FreezeCountdownPanel"
	_countdown_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_countdown_panel.anchor_left = 0.5
	_countdown_panel.anchor_right = 0.5
	_countdown_panel.anchor_top = 0.29
	_countdown_panel.anchor_bottom = 0.29
	_countdown_panel.offset_left = -96.0
	_countdown_panel.offset_right = 96.0
	_countdown_panel.offset_top = -54.0
	_countdown_panel.offset_bottom = 54.0
	_countdown_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_countdown_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_countdown_panel.pivot_offset = Vector2(96.0, 54.0)
	_countdown_panel.visible = false

	_countdown_sb = _make_acid_box(UI.ACCENT_PRIMARY, UI.CUT_PANEL, 0.86)
	_countdown_sb.border_width = 2.0
	_countdown_sb.content_margin_left = 18.0
	_countdown_sb.content_margin_right = 18.0
	_countdown_sb.content_margin_top = 8.0
	_countdown_sb.content_margin_bottom = 8.0
	_countdown_panel.add_theme_stylebox_override("panel", _countdown_sb)
	add_child(_countdown_panel)

	var cd_vb := VBoxContainer.new()
	cd_vb.alignment = BoxContainer.ALIGNMENT_CENTER
	cd_vb.add_theme_constant_override("separation", 0)
	cd_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_countdown_panel.add_child(cd_vb)

	_lbl_cd_caption = Label.new()
	_lbl_cd_caption.text = I18nScript.t("/// START IN \\\\\\")
	_lbl_cd_caption.theme_type_variation = &"LabelHudCaption"
	_lbl_cd_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_cd_caption.add_theme_font_size_override("font_size", 10)
	_lbl_cd_caption.add_theme_color_override("font_color", UI.TEXT_SECONDARY)
	_lbl_cd_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cd_vb.add_child(_lbl_cd_caption)

	var cd_row := HBoxContainer.new()
	cd_row.alignment = BoxContainer.ALIGNMENT_CENTER
	cd_row.add_theme_constant_override("separation", 14)
	cd_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cd_vb.add_child(cd_row)

	_cd_tick_l = ColorRect.new()
	_cd_tick_l.custom_minimum_size = Vector2(3.0, 38.0)
	_cd_tick_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cd_tick_l.color = UI.ACCENT_PRIMARY
	_cd_tick_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cd_row.add_child(_cd_tick_l)

	_lbl_cd_num = Label.new()
	_lbl_cd_num.theme_type_variation = &"LabelHudNumber"
	_lbl_cd_num.add_theme_font_size_override("font_size", 64)
	_lbl_cd_num.add_theme_color_override("font_color", UI.TEXT_PRIMARY)
	_lbl_cd_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_cd_num.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lbl_cd_num.text = "3"
	cd_row.add_child(_lbl_cd_num)

	_cd_tick_r = ColorRect.new()
	_cd_tick_r.custom_minimum_size = Vector2(3.0, 38.0)
	_cd_tick_r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_cd_tick_r.color = UI.ACCENT_PRIMARY
	_cd_tick_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cd_row.add_child(_cd_tick_r)

	# 7. Экранный отклик поимки бегуна охотником (рамка + мини-бейдж)
	_catch_flash_rect = ColorRect.new()
	_catch_flash_rect.name = "FreezeCatchFlash"
	_catch_flash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_catch_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_catch_flash_mat = ShaderMaterial.new()
	_catch_flash_mat.shader = _get_catch_flash_shader()
	_catch_flash_mat.set_shader_parameter("strength", 0.0)
	_catch_flash_rect.material = _catch_flash_mat
	_catch_flash_rect.visible = false
	add_child(_catch_flash_rect)
	move_child(_catch_flash_rect, 0)

	_catch_badge_panel = PanelContainer.new()
	_catch_badge_panel.name = "FreezeCatchBadge"
	_catch_badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_catch_badge_panel.anchor_left = 0.5
	_catch_badge_panel.anchor_right = 0.5
	_catch_badge_panel.anchor_top = 0.5
	_catch_badge_panel.anchor_bottom = 0.5
	_catch_badge_panel.offset_left = -130.0
	_catch_badge_panel.offset_right = 130.0
	_catch_badge_panel.offset_top = 40.0
	_catch_badge_panel.offset_bottom = 74.0
	_catch_badge_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_catch_badge_panel.visible = false
	var cb_sb := _make_acid_box(COL_ICE, 6.0, 0.90)
	cb_sb.content_margin_left = 14.0
	cb_sb.content_margin_right = 14.0
	cb_sb.content_margin_top = 5.0
	cb_sb.content_margin_bottom = 5.0
	_catch_badge_panel.add_theme_stylebox_override("panel", cb_sb)
	add_child(_catch_badge_panel)

	_lbl_catch_badge = Label.new()
	_lbl_catch_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_catch_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_catch_badge.add_theme_font_size_override("font_size", 14)
	_lbl_catch_badge.add_theme_color_override("font_color", COL_ICE)
	_lbl_catch_badge.text = I18nScript.t("❄ FROZEN!")
	_lbl_catch_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_catch_badge_panel.add_child(_lbl_catch_badge)


func bind_manager(mgr: Node, local_pid: int, local_team: String) -> void:
	_ensure_ui()
	unbind_manager()
	_mgr = mgr
	_local_pid = local_pid
	_local_team = local_team
	if _mgr == null or not is_instance_valid(_mgr):
		return

	if _mgr.has_signal("round_started") and not _mgr.round_started.is_connected(_on_round_started):
		_mgr.round_started.connect(_on_round_started)
	if _mgr.has_signal("phase_changed") and not _mgr.phase_changed.is_connected(_on_phase_changed):
		_mgr.phase_changed.connect(_on_phase_changed)
	if _mgr.has_signal("runner_headstart_ended") and not _mgr.runner_headstart_ended.is_connected(_on_headstart_ended):
		_mgr.runner_headstart_ended.connect(_on_headstart_ended)
	if _mgr.has_signal("round_ended") and not _mgr.round_ended.is_connected(_on_round_ended):
		_mgr.round_ended.connect(_on_round_ended)
	if _mgr.has_signal("match_ended") and not _mgr.match_ended.is_connected(_on_match_ended):
		_mgr.match_ended.connect(_on_match_ended)
	if _mgr.has_signal("unfreeze_flyby_triggered") and not _mgr.unfreeze_flyby_triggered.is_connected(_on_flyby_triggered):
		_mgr.unfreeze_flyby_triggered.connect(_on_flyby_triggered)
	if _mgr.has_signal("unfreeze_checkpoint_reached") and not _mgr.unfreeze_checkpoint_reached.is_connected(_on_checkpoint_reached):
		_mgr.unfreeze_checkpoint_reached.connect(_on_checkpoint_reached)
	if _mgr.has_signal("anti_camping_changed") and not _mgr.anti_camping_changed.is_connected(_on_anti_camping_changed):
		_mgr.anti_camping_changed.connect(_on_anti_camping_changed)
	if _mgr.has_signal("player_frozen") and not _mgr.player_frozen.is_connected(_on_player_frozen):
		_mgr.player_frozen.connect(_on_player_frozen)
	if _mgr.has_signal("player_died") and not _mgr.player_died.is_connected(_on_player_died):
		_mgr.player_died.connect(_on_player_died)
	if _mgr.has_signal("player_respawned") and not _mgr.player_respawned.is_connected(_on_player_respawned):
		_mgr.player_respawned.connect(_on_player_respawned)
	_refresh_from_manager()

	var phase_val: int = int(_mgr.get("phase")) if _mgr.get("phase") != null else 0
	var hs_timer: float = float(_mgr.get("runner_headstart_timer")) if _mgr.get("runner_headstart_timer") != null else 0.0
	if (phase_val == 1 or (phase_val == 2 and hs_timer > 0.0)) and (_banner_panel == null or not _banner_panel.visible):
		var r_idx: int = int(_mgr.get("round_index")) if _mgr.get("round_index") != null else 1
		var max_r: int = int(_mgr.get("max_rounds")) if _mgr.get("max_rounds") != null else GameRulesScript.FREEZE_ROUNDS_DEFAULT
		var h_team: String = str(_mgr.get("hunter_team")) if _mgr.get("hunter_team") != null else "blue"
		_on_round_started(maxi(1, r_idx), max_r, h_team)


func unbind_manager() -> void:
	if _mgr != null and is_instance_valid(_mgr):
		if _mgr.has_signal("round_started") and _mgr.round_started.is_connected(_on_round_started):
			_mgr.round_started.disconnect(_on_round_started)
		if _mgr.has_signal("phase_changed") and _mgr.phase_changed.is_connected(_on_phase_changed):
			_mgr.phase_changed.disconnect(_on_phase_changed)
		if _mgr.has_signal("runner_headstart_ended") and _mgr.runner_headstart_ended.is_connected(_on_headstart_ended):
			_mgr.runner_headstart_ended.disconnect(_on_headstart_ended)
		if _mgr.has_signal("round_ended") and _mgr.round_ended.is_connected(_on_round_ended):
			_mgr.round_ended.disconnect(_on_round_ended)
		if _mgr.has_signal("match_ended") and _mgr.match_ended.is_connected(_on_match_ended):
			_mgr.match_ended.disconnect(_on_match_ended)
		if _mgr.has_signal("unfreeze_flyby_triggered") and _mgr.unfreeze_flyby_triggered.is_connected(_on_flyby_triggered):
			_mgr.unfreeze_flyby_triggered.disconnect(_on_flyby_triggered)
		if _mgr.has_signal("unfreeze_checkpoint_reached") and _mgr.unfreeze_checkpoint_reached.is_connected(_on_checkpoint_reached):
			_mgr.unfreeze_checkpoint_reached.disconnect(_on_checkpoint_reached)
		if _mgr.has_signal("anti_camping_changed") and _mgr.anti_camping_changed.is_connected(_on_anti_camping_changed):
			_mgr.anti_camping_changed.disconnect(_on_anti_camping_changed)
		if _mgr.has_signal("player_frozen") and _mgr.player_frozen.is_connected(_on_player_frozen):
			_mgr.player_frozen.disconnect(_on_player_frozen)
		if _mgr.has_signal("player_died") and _mgr.player_died.is_connected(_on_player_died):
			_mgr.player_died.disconnect(_on_player_died)
		if _mgr.has_signal("player_respawned") and _mgr.player_respawned.is_connected(_on_player_respawned):
			_mgr.player_respawned.disconnect(_on_player_respawned)
	_mgr = null


func hide_for_match_end() -> void:
	_banner_timer = 0.0
	_event_timer = 0.0
	_catch_flash_timer = 0.0
	_catch_badge_timer = 0.0
	_last_cd_key = ""
	if _catch_flash_rect != null and is_instance_valid(_catch_flash_rect):
		_catch_flash_rect.visible = false
	if _catch_badge_panel != null and is_instance_valid(_catch_badge_panel):
		_catch_badge_panel.visible = false
	if _banner_panel != null and is_instance_valid(_banner_panel):
		_banner_panel.visible = false
	if _countdown_panel != null and is_instance_valid(_countdown_panel):
		_countdown_panel.visible = false
	if _event_panel != null and is_instance_valid(_event_panel):
		_event_panel.visible = false
	if _unfreeze_panel != null and is_instance_valid(_unfreeze_panel):
		_unfreeze_panel.visible = false
	if _shield_panel != null and is_instance_valid(_shield_panel):
		_shield_panel.visible = false
	visible = false


func show_banner(
	title: String,
	subtitle: String = "",
	duration_sec: float = 3.0,
	accent_color: Color = COL_ICE,
	tag_text: String = "",
	icon_name: String = "target"
) -> void:
	_ensure_ui()
	if _banner_sb:
		_banner_sb.border_color = accent_color
		if _banner_panel:
			_banner_panel.queue_redraw()
	if _banner_top_bar:
		_banner_top_bar.color = accent_color
	if _banner_icon_sb:
		_banner_icon_sb.border_color = accent_color
		_banner_icon_sb.fill_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.16)
		if _banner_icon_box:
			_banner_icon_box.queue_redraw()
	if _banner_icon_rect:
		_banner_icon_rect.texture = UIIconsScript.get_icon(icon_name)
		_banner_icon_rect.modulate = accent_color
	if _lbl_banner_tag:
		_lbl_banner_tag.text = "/// %s \\\\\\" % (I18nScript.t("FREEZE TAG") if tag_text.is_empty() else tag_text)
	if _lbl_banner_title:
		_lbl_banner_title.text = title
		_lbl_banner_title.add_theme_color_override("font_color", accent_color)
	if _lbl_banner_sub:
		_lbl_banner_sub.text = subtitle
		_lbl_banner_sub.visible = not subtitle.is_empty()
	if _banner_panel:
		_banner_panel.visible = true
		_banner_panel.modulate.a = 1.0
		if is_inside_tree():
			_banner_panel.scale = Vector2(1.06, 1.06)
			_banner_panel.modulate.a = 0.0
			var tw := _banner_panel.create_tween().set_parallel(true)
			tw.tween_property(_banner_panel, "scale", Vector2.ONE, UI.ANIM_OPEN).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(_banner_panel, "modulate:a", 1.0, UI.ANIM_OPEN)
	_banner_timer = maxf(0.2, duration_sec)


func show_event_toast(text: String, accent_col: Color = UI.ACCENT_PRIMARY, duration_sec: float = 2.0) -> void:
	_ensure_ui()
	if _event_sb:
		_event_sb.border_color = accent_col
		if _event_panel:
			_event_panel.queue_redraw()
	if _lbl_event:
		_lbl_event.text = text
		_lbl_event.add_theme_color_override("font_color", accent_col)
	if _event_panel:
		_event_panel.visible = true
		_event_panel.modulate.a = 1.0
	_event_timer = maxf(0.2, duration_sec)


func _on_flyby_triggered(victim_id: int, rescuer_id: int, boost: float, _progress: float) -> void:
	if rescuer_id == _local_pid or victim_id == _local_pid:
		var pct_b: int = int(round(boost * 100.0))
		show_event_toast(I18nScript.t("⚡ FLYBY +%d%% UNFREEZE!") % pct_b, UI.ACCENT_PRIMARY, 1.8)


func _on_checkpoint_reached(victim_id: int, cp_idx: int, _progress: float) -> void:
	var pct: int = 33 if cp_idx == 0 else 66
	var is_near: bool = (victim_id == _local_pid)
	if not is_near and _mgr != null and is_instance_valid(_mgr) and _mgr.has_method("is_runner"):
		is_near = _mgr.is_runner(_local_pid)
	if is_near:
		show_event_toast(I18nScript.t("✓ UNFREEZE CHECKPOINT %d%% LOCKED") % pct, COL_ICE, 1.8)


func _on_anti_camping_changed(_victim_id: int, active: bool) -> void:
	if active:
		show_event_toast(I18nScript.t("🔥 ANTI-CAMPING: ICE IS MELTING!"), Color(1.0, 0.72, 0.25), 2.4)


func _on_player_frozen(victim_id: int, hunter_id: int, _frozen_pos: Vector3) -> void:
	if hunter_id != _local_pid or victim_id == _local_pid:
		return
	var v_name: String = ""
	if _last_remote_dict is Dictionary and _last_remote_dict.has(victim_id):
		var proxy = _last_remote_dict[victim_id]
		if proxy != null and is_instance_valid(proxy) and proxy.get("player_name") != null:
			v_name = str(proxy.get("player_name"))
	trigger_hunter_catch_fx(v_name)


func _on_player_died(victim_id: int) -> void:
	if victim_id != _local_pid or _mgr == null or not is_instance_valid(_mgr):
		return
	if not bool(_mgr.get("respawn_enabled")):
		return
	if not _mgr.has_method("is_runner") or not _mgr.is_runner(_local_pid):
		return
	var left_s: float = float(_mgr.get_respawn_time_left(_local_pid)) if _mgr.has_method("get_respawn_time_left") else 0.0
	var rem_resp: int = int(_mgr.get_runner_respawns_left(_local_pid)) if _mgr.has_method("get_runner_respawns_left") else -1
	if left_s > 0.0 and rem_resp == 0:
		show_event_toast(I18nScript.t("⏱ LAST RESPAWN THIS ROUND IN %d S") % int(ceil(left_s)), Color(1.0, 0.72, 0.25), 2.8)
	elif _mgr.has_method("is_respawn_limit_reached") and _mgr.is_respawn_limit_reached(_local_pid):
		show_event_toast(I18nScript.t("✕ RESPAWN LIMIT REACHED — OUT FOR THIS ROUND"), Color(1.0, 0.36, 0.30), 3.0)


func _on_player_respawned(pid: int) -> void:
	if pid != _local_pid or _mgr == null or not is_instance_valid(_mgr):
		return
	if not _mgr.has_method("is_runner") or not _mgr.is_runner(_local_pid):
		return
	if _mgr.has_method("get_runner_respawns_left") and int(_mgr.get_runner_respawns_left(_local_pid)) == 0:
		show_event_toast(I18nScript.t("⚠ LAST LIFE THIS ROUND"), Color(1.0, 0.72, 0.25), 2.4)


func trigger_hunter_catch_fx(victim_name: String = "") -> void:
	_ensure_ui()
	_catch_flash_timer = 0.42
	if _catch_flash_mat != null:
		_catch_flash_mat.set_shader_parameter("strength", 1.0)
	if _catch_flash_rect != null and is_instance_valid(_catch_flash_rect):
		_catch_flash_rect.visible = true
	_catch_badge_timer = 1.15
	if _lbl_catch_badge != null:
		_lbl_catch_badge.text = (I18nScript.t("❄ CAUGHT: %s") % victim_name) if not victim_name.is_empty() else I18nScript.t("❄ FROZEN!")
	if _catch_badge_panel != null and is_instance_valid(_catch_badge_panel):
		_catch_badge_panel.visible = true
		_catch_badge_panel.modulate.a = 1.0
		if is_inside_tree():
			_catch_badge_panel.scale = Vector2(1.12, 1.12)
			var tw := _catch_badge_panel.create_tween()
			tw.tween_property(_catch_badge_panel, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_round_started(r_idx: int, max_r: int, h_team: String) -> void:
	visible = true
	var is_hunt: bool = (_local_team == h_team)
	var role_col: Color = COL_HUNTER if is_hunt else COL_RUNNER
	var tag: String = I18nScript.t("ROUND %d / %d") % [r_idx, max_r] if r_idx <= 1 else I18nScript.t("ROUND %d / %d • ROLE SWAP") % [r_idx, max_r]
	var title: String = I18nScript.t("YOU ARE A HUNTER") if is_hunt else I18nScript.t("YOU ARE A RUNNER")
	var sub: String = I18nScript.t("Chase and tag the runner drones") if is_hunt else I18nScript.t("You have %.0f s head start — scatter and rescue allies") % GameRulesScript.FREEZE_RUNNER_HEADSTART_SEC
	var icon_n: String = "target" if is_hunt else "runner"
	show_banner(title, sub, 3.0, role_col, tag, icon_n)
	_refresh_from_manager()


func _on_phase_changed(_new_phase: int, _r_idx: int, _h_team: String) -> void:
	_refresh_from_manager()


func _on_headstart_ended(_r_idx: int, h_team: String) -> void:
	if _local_team == h_team:
		show_banner(I18nScript.t("THE HUNT BEGINS!"), I18nScript.t("Chase and tag the runners"), 2.0, COL_HUNTER, I18nScript.t("HUNT START"), "bolt")
	else:
		show_banner(I18nScript.t("HUNTERS ARE OUT!"), I18nScript.t("Evade and rescue allies (2.8m / flyby 3.8m)"), 2.2, COL_RUNNER, I18nScript.t("DANGER"), "bolt")


func _on_round_ended(r_idx: int, winner_team: String, reason: String, h_team: String, _elapsed: float) -> void:
	var win_is_hunter: bool = (winner_team == h_team)
	var win_txt: String = I18nScript.t("HUNTERS WIN") if win_is_hunter else I18nScript.t("RUNNERS WIN")
	var win_col: Color = COL_HUNTER if win_is_hunter else COL_RUNNER
	var reason_map: Dictionary = {
		"all_runners_caught": I18nScript.t("All runners were caught"),
		"all_hunters_dead": I18nScript.t("All hunters were eliminated"),
		"time_expired": I18nScript.t("Round time expired — runners survived"),
		"team_empty": I18nScript.t("Opponent team is empty"),
		"all_runners_frozen": I18nScript.t("All runners are frozen"),
		"runners_eliminated": I18nScript.t("All runners were eliminated"),
		"time_up": I18nScript.t("Round time expired — runners survived"),
	}
	show_banner(win_txt, str(reason_map.get(reason, reason)), 3.2, win_col, I18nScript.t("ROUND %d RESULT") % maxi(1, r_idx), "trophy")
	_refresh_from_manager()


func _on_match_ended(_winner_team: String, _is_tiebreaker: bool, _summary: Dictionary) -> void:
	_refresh_from_manager()
	hide_for_match_end()


func _resolve_slot_avatar_texture(pid: int, remote_dict: Variant) -> Texture2D:
	var is_bot: bool = (pid >= 9000 and pid < 9100)
	var av_hash: String = ""
	var nm: Node = get_node_or_null("/root/NetworkManager")
	if nm != null:
		if "players" in nm and nm.players is Dictionary and nm.players.has(pid):
			var pe = nm.players[pid]
			if pe != null:
				if "is_bot" in pe:
					is_bot = bool(pe.is_bot)
				if "avatar_hash" in pe:
					av_hash = str(pe.avatar_hash)
		if av_hash.is_empty() and nm.has_method("get_peer_avatar_hash"):
			av_hash = str(nm.get_peer_avatar_hash(pid))
	if not is_bot and remote_dict is Dictionary and remote_dict.has(pid):
		var pr = remote_dict[pid]
		if pr != null and is_instance_valid(pr):
			if pr.get("is_bot_proxy") != null:
				is_bot = bool(pr.get("is_bot_proxy"))
			if av_hash.is_empty() and pr.get("avatar_hash") != null:
				av_hash = str(pr.get("avatar_hash"))

	var ckey: String = "%d|%s|%s" % [pid, "1" if is_bot else "0", av_hash]
	if _avatar_tex_cache.has(ckey):
		return _avatar_tex_cache[ckey] as Texture2D

	var tex: Texture2D = null
	if is_bot:
		tex = AvatarServiceScript.get_default_texture(true)
	elif pid == _local_pid and (nm == null or not bool(nm.get("is_network_active"))):
		tex = AvatarServiceScript.get_local_texture()
	elif nm != null and nm.has_method("get_peer_avatar_texture"):
		tex = nm.get_peer_avatar_texture(pid, false)
	elif not av_hash.is_empty():
		tex = AvatarServiceScript.get_texture_for_hash(av_hash, false)
	else:
		tex = AvatarServiceScript.get_default_texture(false)

	if tex == null:
		tex = AvatarServiceScript.get_default_texture(is_bot)
	_avatar_tex_cache[ckey] = tex
	return tex


func _update_team_slots(slots: Array[Dictionary], team_pids: Array[int], role_col: Color, remote_dict: Variant) -> void:
	var respawn_en: bool = bool(_mgr.get("respawn_enabled")) if _mgr.get("respawn_enabled") != null else false
	for i in range(slots.size()):
		var sl: Dictionary = slots[i]
		var slot_root: Control = sl["root"]
		if i >= team_pids.size():
			slot_root.visible = false
			continue
		slot_root.visible = true
		var pid: int = team_pids[i]
		var pdata: Dictionary = _mgr.get_player_data(pid) if _mgr.has_method("get_player_data") else {}
		var status: int = int(pdata.get("status", 0))
		var uf_prog: float = clampf(float(pdata.get("unfreeze_progress", 0.0)), 0.0, 1.0)
		var invuln_left: float = _mgr.get_player_invuln_left(pid) if _mgr.has_method("get_player_invuln_left") else 0.0
		var resp_left: float = _mgr.get_respawn_time_left(pid) if (respawn_en and _mgr.has_method("get_respawn_time_left")) else 0.0

		var border_col: Color = role_col
		if status == 2:
			border_col = UI.BORDER_DEFAULT
		elif status == 1:
			border_col = COL_ICE

		var avatar_box: PanelContainer = sl["avatar_box"]
		var need_tex: bool = int(sl["last_pid"]) != pid
		var need_border: bool = (sl["last_border"] as Color) != border_col
		if need_tex or need_border:
			var tex: Texture2D = _resolve_slot_avatar_texture(pid, remote_dict)
			AvatarServiceScript.update_avatar_widget(avatar_box, tex, true, border_col)
			sl["last_pid"] = pid
			sl["last_border"] = border_col

		var av_tr: TextureRect = sl.get("avatar_tex") as TextureRect
		if av_tr == null or not is_instance_valid(av_tr):
			av_tr = avatar_box.get_node_or_null("AvatarTex") as TextureRect
			sl["avatar_tex"] = av_tr
		var prev_status: int = int(sl.get("last_status", -1))
		if av_tr != null and (status != prev_status or need_tex):
			if status == 2:
				av_tr.modulate = Color(0.32, 0.34, 0.38, 0.72)
			elif status == 1:
				av_tr.modulate = Color(0.72, 0.94, 1.0, 1.0)
			else:
				av_tr.modulate = Color.WHITE

		var frost_rect: ColorRect = sl["frost"]
		var frost_vis: bool = (status == 1)
		if frost_rect.visible != frost_vis:
			frost_rect.visible = frost_vis
		if frost_vis and frost_rect.material is ShaderMaterial:
			(frost_rect.material as ShaderMaterial).set_shader_parameter("time_sec", Time.get_ticks_msec() * 0.001)

		var icicle_frame: Control = sl.get("icicle_frame") as Control
		if icicle_frame != null:
			var ic_vis: bool = (status == 1)
			if icicle_frame.visible != ic_vis:
				icicle_frame.visible = ic_vis
				if ic_vis:
					icicle_frame.queue_redraw()

		var uf_bg: ColorRect = sl["uf_bg"]
		var uf_fill: ColorRect = sl["uf_fill"]
		var uf_vis: bool = (status == 1 and uf_prog > 0.01)
		if uf_bg.visible != uf_vis:
			uf_bg.visible = uf_vis
		if uf_vis and not is_equal_approx(float(sl.get("last_uf_prog", -1.0)), uf_prog):
			sl["last_uf_prog"] = uf_prog
			uf_fill.anchor_right = uf_prog
		elif not uf_vis:
			sl["last_uf_prog"] = -1.0

		var dead_wrap: Control = sl["dead"]
		if dead_wrap.visible != (status == 2):
			dead_wrap.visible = (status == 2)
		var resp_bg: ColorRect = sl["respawn_bg"]
		var lbl_resp: Label = sl["lbl_respawn"]
		var show_resp: bool = (status == 2 and respawn_en and resp_left > 0.05)
		if resp_bg.visible != show_resp:
			resp_bg.visible = show_resp
		if show_resp:
			var resp_sec: int = int(ceil(resp_left))
			if int(sl.get("last_resp_sec", -1)) != resp_sec:
				sl["last_resp_sec"] = resp_sec
				lbl_resp.text = "%ds" % resp_sec
		else:
			sl["last_resp_sec"] = -1

		var self_tag: ColorRect = sl["self_tag"]
		var is_self: bool = (pid == _local_pid)
		if self_tag.visible != is_self:
			self_tag.visible = is_self
		var shield_ring: ReferenceRect = sl["shield_ring"]
		var show_shield_ring: bool = (status == 0 and invuln_left > 0.05)
		if shield_ring.visible != show_shield_ring:
			shield_ring.visible = show_shield_ring
		sl["last_status"] = status


func _update_countdown_view(phase_val: int, p_timer: float, hs_timer: float, r_idx: int, is_hunt: bool) -> void:
	if _countdown_panel == null:
		return
	var active: bool = false
	var rem: float = 0.0
	var mode_tag: String = ""
	var cap_txt: String = ""
	var acc_col: Color = UI.ACCENT_PRIMARY
	var y_anchor: float = 0.29
	var target_scale: float = 1.0
	var target_alpha: float = 1.0

	if phase_val == 1 and p_timer > 0.0:
		active = true
		rem = p_timer
		mode_tag = "round"
		cap_txt = I18nScript.t("/// ROUND %d START \\\\\\") % maxi(1, r_idx)
		acc_col = UI.ACCENT_PRIMARY
		y_anchor = 0.29
		target_scale = 1.0
		target_alpha = 1.0
	elif phase_val == 2 and hs_timer > 0.0:
		active = true
		rem = hs_timer
		if is_hunt:
			mode_tag = "hunt"
			cap_txt = I18nScript.t("/// HUNT IN \\\\\\")
			acc_col = COL_HUNTER
			y_anchor = 0.29
			target_scale = 1.0
			target_alpha = 1.0
		else:
			mode_tag = "fora"
			cap_txt = I18nScript.t("/// HEAD START — FLY! \\\\\\")
			acc_col = COL_RUNNER
			y_anchor = 0.22
			target_scale = 0.78
			target_alpha = 0.88

	if not active:
		_countdown_panel.visible = false
		_last_cd_key = ""
		return

	var num: int = clampi(int(ceil(rem)), 1, 99)
	var cd_key: String = "%s:%d" % [mode_tag, num]
	_countdown_panel.visible = true
	_countdown_panel.anchor_top = y_anchor
	_countdown_panel.anchor_bottom = y_anchor
	_countdown_panel.modulate.a = target_alpha
	if _lbl_cd_caption and _lbl_cd_caption.text != cap_txt:
		_lbl_cd_caption.text = cap_txt
	if _countdown_sb and _countdown_sb.border_color != acc_col:
		_countdown_sb.border_color = acc_col
	if _cd_tick_l and _cd_tick_l.color != acc_col:
		_cd_tick_l.color = acc_col
	if _cd_tick_r and _cd_tick_r.color != acc_col:
		_cd_tick_r.color = acc_col
	if _lbl_cd_num:
		var num_str: String = str(num)
		if _lbl_cd_num.text != num_str:
			_lbl_cd_num.text = num_str
		var num_col: Color = acc_col if num <= 2 else UI.TEXT_PRIMARY
		if num_col != _last_cd_num_col:
			_last_cd_num_col = num_col
			_lbl_cd_num.add_theme_color_override("font_color", num_col)

	if cd_key != _last_cd_key:
		_last_cd_key = cd_key
		_countdown_panel.queue_redraw()
		if is_inside_tree():
			_countdown_panel.scale = Vector2(target_scale * 1.12, target_scale * 1.12)
			var tw := _countdown_panel.create_tween()
			tw.tween_property(_countdown_panel, "scale", Vector2(target_scale, target_scale), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		else:
			_countdown_panel.scale = Vector2(target_scale, target_scale)


func _refresh_from_manager(remote_dict: Variant = null) -> void:
	if _mgr == null or not is_instance_valid(_mgr) or not _ui_built:
		return
	var r_idx: int = int(_mgr.get("round_index")) if _mgr.get("round_index") != null else 0
	var max_r: int = int(_mgr.get("max_rounds")) if _mgr.get("max_rounds") != null else GameRulesScript.FREEZE_ROUNDS_DEFAULT
	var wins = _mgr.get("round_wins")
	var wb: int = int(wins.get("blue", 0)) if wins is Dictionary else 0
	var wo: int = int(wins.get("orange", 0)) if wins is Dictionary else 0
	var h_team: String = str(_mgr.get("hunter_team")) if _mgr.get("hunter_team") != null else "blue"
	var phase_val: int = int(_mgr.get("phase")) if _mgr.get("phase") != null else 0
	var p_timer: float = float(_mgr.get("phase_timer")) if _mgr.get("phase_timer") != null else 0.0
	var hs_timer: float = float(_mgr.get("runner_headstart_timer")) if _mgr.get("runner_headstart_timer") != null else 0.0

	var round_str: String = I18nScript.t("ROUND %d/%d") % [maxi(1, r_idx), max_r]
	if _lbl_round.text != round_str:
		_lbl_round.text = round_str

	var blue_role_col: Color = COL_HUNTER if h_team == "blue" else COL_RUNNER
	var orange_role_col: Color = COL_HUNTER if h_team == "orange" else COL_RUNNER
	if _lbl_score_blue:
		if wb != _last_wb:
			_last_wb = wb
			_lbl_score_blue.text = str(wb)
		if blue_role_col != _last_blue_col:
			_last_blue_col = blue_role_col
			_lbl_score_blue.add_theme_color_override("font_color", blue_role_col)
	if _lbl_score_orange:
		if wo != _last_wo:
			_last_wo = wo
			_lbl_score_orange.text = str(wo)
		if orange_role_col != _last_orange_col:
			_last_orange_col = orange_role_col
			_lbl_score_orange.add_theme_color_override("font_color", orange_role_col)

	var total_sec: int = maxi(0, int(ceil(p_timer)))
	var timer_str: String = "%02d:%02d" % [int(total_sec / 60), total_sec % 60]
	if _lbl_timer.text != timer_str:
		_lbl_timer.text = timer_str
	var timer_col: Color = UI.STATE_DANGER if (phase_val == 2 and total_sec <= 10) else UI.ACCENT_PRIMARY
	if timer_col != _last_timer_col:
		_last_timer_col = timer_col
		_lbl_timer.add_theme_color_override("font_color", timer_col)

	var is_hunt: bool = (_local_team == h_team)
	var role_col: Color = COL_HUNTER if is_hunt else COL_RUNNER
	var role_str: String = I18nScript.t("HUNTER") if is_hunt else I18nScript.t("RUNNER")
	if _lbl_role.text != role_str:
		_lbl_role.text = role_str
	if role_col != _last_role_col:
		_last_role_col = role_col
		_lbl_role.add_theme_color_override("font_color", role_col)
	if _top_sb:
		var target_border := Color(role_col.r, role_col.g, role_col.b, 0.82)
		if _top_sb.border_color != target_border:
			_top_sb.border_color = target_border
			if _center_card:
				_center_card.queue_redraw()

	# Обновление 4v4 слотов аватарок
	var p_map = _mgr.get("players")
	if p_map is Dictionary:
		_blue_pids_buf.clear()
		_orange_pids_buf.clear()
		_all_pids_buf.clear()
		for k in p_map.keys():
			_all_pids_buf.append(int(k))
		_all_pids_buf.sort()
		for pid in _all_pids_buf:
			var entry = p_map[pid]
			if not (entry is Dictionary):
				continue
			var t_str: String = str(entry.get("team", "blue"))
			if t_str == "orange":
				_orange_pids_buf.append(pid)
			else:
				_blue_pids_buf.append(pid)
		_update_team_slots(_blue_slots, _blue_pids_buf, blue_role_col, remote_dict)
		_update_team_slots(_orange_slots, _orange_pids_buf, orange_role_col, remote_dict)

	_update_countdown_view(phase_val, p_timer, hs_timer, r_idx, is_hunt)

	if _shield_panel and _lbl_shield:
		var invuln_left: float = _mgr.get_player_invuln_left(_local_pid) if _mgr.has_method("get_player_invuln_left") else 0.0
		var sh_vis: bool = (invuln_left > 0.05)
		if _shield_panel.visible != sh_vis:
			_shield_panel.visible = sh_vis
		if sh_vis:
			var shield_txt: String = I18nScript.t("🛡 INVULN SHIELD: %.1fs") % invuln_left
			if shield_txt != _last_shield_txt:
				_last_shield_txt = shield_txt
				_lbl_shield.text = shield_txt
		else:
			_last_shield_txt = ""


func update_from_drone(drone: Node, delta: float) -> void:
	_ensure_ui()
	if drone == null or not is_instance_valid(drone):
		return
	if drone.get("current_team") != null:
		_local_team = str(drone.get("current_team"))
	if drone.get("net_peer_id") != null:
		_local_pid = int(drone.get("net_peer_id"))

	if _banner_timer > 0.0:
		_banner_timer = maxf(0.0, _banner_timer - delta)
		if _banner_timer <= 0.0 and _banner_panel:
			_banner_panel.visible = false
		elif _banner_timer < 0.45 and _banner_panel:
			_banner_panel.modulate.a = clampf(_banner_timer / 0.45, 0.0, 1.0)

	if _event_timer > 0.0:
		_event_timer = maxf(0.0, _event_timer - delta)
		if _event_timer <= 0.0 and _event_panel:
			_event_panel.visible = false
		elif _event_timer < 0.4 and _event_panel:
			_event_panel.modulate.a = clampf(_event_timer / 0.4, 0.0, 1.0)

	if _catch_flash_timer > 0.0:
		_catch_flash_timer = maxf(0.0, _catch_flash_timer - delta)
		if _catch_flash_timer <= 0.0 and _catch_flash_rect:
			_catch_flash_rect.visible = false
		elif _catch_flash_mat != null:
			_catch_flash_mat.set_shader_parameter("strength", clampf(_catch_flash_timer / 0.42, 0.0, 1.0))

	if _catch_badge_timer > 0.0:
		_catch_badge_timer = maxf(0.0, _catch_badge_timer - delta)
		if _catch_badge_timer <= 0.0 and _catch_badge_panel:
			_catch_badge_panel.visible = false
		elif _catch_badge_timer < 0.30 and _catch_badge_panel:
			_catch_badge_panel.modulate.a = clampf(_catch_badge_timer / 0.30, 0.0, 1.0)

	var remote_dict = drone.get("remote_drones")
	_last_remote_dict = remote_dict
	var local_frozen: bool = bool(drone.get("is_frozen"))
	var local_dead: bool = bool(drone.get("is_dead"))

	var cur_phase: int = int(_mgr.get("phase")) if (_mgr != null and is_instance_valid(_mgr) and _mgr.get("phase") != null) else 0
	var cur_round: int = int(_mgr.get("round_index")) if (_mgr != null and is_instance_valid(_mgr) and _mgr.get("round_index") != null) else 0
	var cur_hunter: String = str(_mgr.get("hunter_team")) if (_mgr != null and is_instance_valid(_mgr) and _mgr.get("hunter_team") != null) else "blue"
	_mgr_refresh_acc += delta
	var mgr_changed: bool = (not _mgr_refresh_init) or (cur_phase != _last_mgr_phase) or (cur_round != _last_mgr_round) or (cur_hunter != _last_mgr_hunter) or (local_frozen != _last_local_frozen)
	if mgr_changed or _mgr_refresh_acc >= MGR_REFRESH_INTERVAL:
		_mgr_refresh_init = true
		_mgr_refresh_acc = 0.0
		_last_mgr_phase = cur_phase
		_last_mgr_round = cur_round
		_last_mgr_hunter = cur_hunter
		_last_local_frozen = local_frozen
		_refresh_from_manager(remote_dict)

	# Прогресс разморозки (для самого замороженного или спасателя рядом со сферой)
	var show_uf: bool = false
	var uf_pct: float = 0.0
	var uf_title: String = I18nScript.t("UNFREEZE")
	var local_pos: Vector3 = drone.global_position

	if local_frozen and _mgr != null and is_instance_valid(_mgr) and _mgr.has_method("get_player_data"):
		var my_d: Dictionary = _mgr.get_player_data(_local_pid)
		var my_prog: float = float(my_d.get("unfreeze_progress", 0.0))
		if my_prog > 0.001:
			show_uf = true
			uf_pct = my_prog
			uf_title = I18nScript.t("BEING UNFREEZED")

	var h_team: String = cur_hunter
	_radar_entries_buf.clear()
	var pool_idx: int = 0
	if remote_dict is Dictionary:
		var best_dist: float = GameRulesScript.FREEZE_UNFREEZE_RADIUS + 0.05
		for pid_key in remote_dict.keys():
			var proxy = remote_dict[pid_key]
			if proxy == null or not is_instance_valid(proxy):
				continue
			var p_pos: Vector3 = proxy.global_position
			var p_tm: bool = bool(proxy.get("is_teammate"))
			var p_dead: bool = bool(proxy.get("is_dead"))
			var p_frozen: bool = bool(proxy.get("is_frozen"))
			var p_prog: float = float(proxy.get("unfreeze_progress")) if proxy.get("unfreeze_progress") != null else 0.0
			if _mgr != null and is_instance_valid(_mgr) and _mgr.has_method("get_player_data"):
				var pd: Dictionary = _mgr.get_player_data(int(pid_key))
				if not pd.is_empty():
					p_prog = float(pd.get("unfreeze_progress", p_prog))
			var st_int: int = 2 if p_dead else (1 if p_frozen else 0)
			var b_fwd: Vector3 = -proxy.global_transform.basis.z
			var p_team: String = str(proxy.get("team")) if proxy.get("team") != null else ""
			var role_team: String = "blue" if p_team == h_team else "orange"
			if pool_idx >= _radar_entry_pool.size():
				_radar_entry_pool.append({})
			var entry_d: Dictionary = _radar_entry_pool[pool_idx]
			pool_idx += 1
			entry_d["pos"] = p_pos
			entry_d["fwd_xz"] = Vector2(b_fwd.x, b_fwd.z)
			entry_d["is_teammate"] = p_tm
			entry_d["team"] = role_team
			entry_d["status"] = st_int
			entry_d["unfreeze_progress"] = p_prog
			_radar_entries_buf.append(entry_d)
			if not local_frozen and not local_dead and p_tm and p_frozen:
				var d_ally: float = local_pos.distance_to(p_pos)
				if d_ally <= best_dist:
					best_dist = d_ally
					show_uf = true
					uf_pct = p_prog
					uf_title = I18nScript.t("RESCUING: %s") % str(proxy.get("player_name"))

	if _unfreeze_panel:
		if local_frozen:
			_unfreeze_panel.offset_top = -268.0
			_unfreeze_panel.offset_bottom = -216.0
		else:
			_unfreeze_panel.offset_top = -196.0
			_unfreeze_panel.offset_bottom = -146.0
		if _unfreeze_panel.visible != show_uf:
			_unfreeze_panel.visible = show_uf
		if show_uf:
			var pct_i: int = int(round(clampf(uf_pct, 0.0, 1.0) * 100.0))
			var uf_key: String = "%s:%d" % [uf_title, pct_i]
			if uf_key != _last_uf_key:
				_last_uf_key = uf_key
				_lbl_unfreeze.text = "%s %d%%" % [uf_title, pct_i]
				_bar_unfreeze.value = float(pct_i)
		else:
			_last_uf_key = ""

	if minimap != null and minimap.has_method("set_radar_snapshot"):
		var cam_basis: Basis = drone.global_transform.basis
		var vp: Viewport = drone.get_viewport()
		var active_cam: Camera3D = vp.get_camera_3d() if vp != null else null
		if active_cam != null and is_instance_valid(active_cam):
			cam_basis = active_cam.global_transform.basis
		else:
			var drone_cam = drone.get("camera")
			if drone_cam is Camera3D and is_instance_valid(drone_cam):
				cam_basis = (drone_cam as Camera3D).global_transform.basis
		_last_heading_xz = MinimapHudScript.extract_stable_heading_xz(cam_basis, _last_heading_xz)
		var local_role_team: String = "blue" if _local_team == h_team else "orange"
		minimap.set_radar_snapshot(local_pos, _last_heading_xz, local_pos.y, _radar_entries_buf, local_role_team)
