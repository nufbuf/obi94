class_name PixelPainter
extends Control

const I18nScript = preload("res://scripts/core/i18n.gd")

const _IO = preload("res://scripts/maps/custom_map_io.gd")
const _MeshUnwrap = preload("res://scripts/maps/painter/pixel_mesh_unwrap.gd")
const _BrushMath = preload("res://scripts/maps/painter/pixel_brush_math.gd")
const _UnfoldTopo = preload("res://scripts/maps/painter/pixel_unfold_topo.gd")
const _OverlayBaker = preload("res://scripts/maps/painter/pixel_overlay_baker.gd")
const _OverlayGpu = preload("res://scripts/maps/painter/pixel_overlay_gpu.gd")
const _OverlayGizmo = preload("res://scripts/maps/painter/pixel_overlay_gizmo.gd")
const _BrushEngine = preload("res://scripts/maps/painter/pixel_brush_engine.gd")
const _TextRenderer = preload("res://scripts/maps/painter/pixel_text_renderer.gd")
const _PainterUi = preload("res://scripts/maps/painter/pixel_painter_ui.gd")
const _GameRules = preload("res://autoload/game_rules.gd")
const _TextureLib = preload("res://scripts/maps/texture_lib.gd")
const _TextureStore = preload("res://scripts/maps/texture_store.gd")
const _TextureSpherePreview = preload("res://scripts/maps/texture_sphere_preview.gd")
const _DecalPackLib = preload("res://scripts/maps/painter/decal_pack_lib.gd")
const _UITokens = preload("res://ui/ui_constants.gd")
const _UI_THEME: Theme = preload("res://ui/theme/ui_theme.tres")
const _LAYERED_SHADER: Shader = preload("res://shaders/object_paint_layered.gdshader")

## PixelPainter: «Цех покраски» — материалы основы, свободные кисти, наложение фото и живые наклейки Decal.

signal base_materials_applied(updates: Array, added_textures: Dictionary)
signal applied(png_b64: String, is_box: bool, paint_size: Vector3, flat_uvs: PackedFloat32Array)
signal multi_applied(results: Array)
signal decals_applied(decals: Array, added_textures: Dictionary)
signal closed()

enum STUDIO_TAB { BASE, PAINT, DECALS }
enum DECAL_PLACE_MODE { STAMP, LIVE }
enum TOOL { PEN, SPRAY, FILL, SHAPE, ERASER, PICKER }
enum BRUSH_SHAPE { SQUARE, CIRCLE, TRIANGLE, DIAMOND, LINE }
enum FILL_SUBMODE { FLOOD, GRADIENT }
enum SHAPE_KIND { LINE, RECT, CIRCLE }
enum OVERLAY_MODE { PROJECTION, WRAP }
enum OVERLAY_DRAG { NONE, SURFACE, PLANE, SCALE_UNIFORM, SCALE_X, SCALE_Y, ROTATE }

const LIGHT_PRESETS := ["Studio", "Bright", "Night"]

const RESOLUTION_PER_FACE := 32 # Базовый масштаб на грань
const OVERLAY_FACING_MIN := _OverlayBaker.OVERLAY_FACING_MIN
const OVERLAY_FACING_FADE := _OverlayBaker.OVERLAY_FACING_FADE
const OVERLAY_OCCLUSION_EPS := _OverlayBaker.OVERLAY_OCCLUSION_EPS
const OVERLAY_SMOOTH_CREASE_COS := _UnfoldTopo.OVERLAY_SMOOTH_CREASE_COS
const WRAP_CYLINDER_TYPES: Array[String] = _OverlayBaker.WRAP_CYLINDER_TYPES
const WRAP_SPHERE_TYPES: Array[String] = _OverlayBaker.WRAP_SPHERE_TYPES

var _target_node: Node = null
var _obj_dict: Dictionary = {}
var _type := "block"
var _scale_vec := Vector3.ONE
var _base_color := Color(0.72, 0.72, 0.74)
var _current_color := Color(0.9, 0.15, 0.15)
var _current_tool := TOOL.PEN
var _brush_size := 1
var _brush_shape: BRUSH_SHAPE = BRUSH_SHAPE.SQUARE
var _shape_btns: Dictionary = {}
var _show_grid := true

var _img: Image = null
var _tex: ImageTexture = null
var _img_w := 96
var _img_h := 64
var _is_box_shape := true
var _box_half := Vector3.ONE
var _preview_aabb := AABB(-Vector3.ONE, Vector3.ONE * 2.0)
var _cur_box_layout: Dictionary = {}

# История Undo/Redo (Copy-on-Write)
var _undo_stack: Array[Image] = []
var _redo_stack: Array[Image] = []
const MAX_UNDO := 25

# Сессионный кэш истории Undo/Redo для сохранения между выходами/заходами в Цех покраски (только в RAM редактора)
static var _session_history: Dictionary = {} # int (_paint_id) -> {"undo", "redo", "glow_undo", "glow_redo"}
static var _next_obj_paint_id: int = 1
const MAX_SESSION_HISTORY_OBJS := 32


static func clear_session_history() -> void:
	_session_history.clear()

# Наложение пользовательского изображения (GPU-превью + гизмо прямого управления)
var _overlay_active := false
var _loaded_img: Image = null
var _overlay_tex: ImageTexture = null
var _overlay_mips: Array[Image] = []
var _base_img_before_overlay: Image = null
var _overlay_cpu_dirty := false
var _left_panel: PanelContainer = null
var _left_scroll: ScrollContainer = null
var _left_body: VBoxContainer = null
var _top_panel: PanelContainer = null
var _vp_frame: Control = null
var _overlay_panel: Control = null
var _overlay_file_dialog: FileDialog = null
var _overlay_gizmo: _OverlayGizmo = null
var _overlay_gizmo_dirty := false

var _is_dragging_overlay := false
var _overlay_drag_mode: int = OVERLAY_DRAG.NONE
var _overlay_drag_handle_id: int = 0
var _overlay_drag_start_mouse := Vector2.ZERO
var _overlay_drag_start_scale := 1.0
var _overlay_drag_start_sx := 1.0
var _overlay_drag_start_sy := 1.0
var _overlay_drag_start_rot := 0.0
var _overlay_drag_start_angle := 0.0
var _overlay_drag_start_dist := 1.0
var _overlay_drag_plane_pt := Vector3.ZERO
var _overlay_drag_plane_nrm := Vector3.UP
var _overlay_drag_start_hit := Vector3.ZERO
var _overlay_drag_start_offset := Vector2.ZERO
var _overlay_drag_start_xmin := -1.0
var _overlay_drag_start_xmax := 1.0
var _overlay_drag_start_ymin := -1.0
var _overlay_drag_start_ymax := 1.0

var _overlay_hd_bake := true
var _overlay_drag_grab_mode := true
var _overlay_resize_one_side := false

var _overlay_mode: int = OVERLAY_MODE.PROJECTION
var _btn_overlay_mode_proj: Button = null
var _btn_overlay_mode_wrap: Button = null

var _overlay_pos := Vector3.ZERO
var _overlay_dir := Vector3.FORWARD
var _overlay_right := Vector3.RIGHT
var _overlay_up := Vector3.UP
var _overlay_base_size := Vector2(2.0, 2.0)
var _overlay_offset := Vector2.ZERO
var _overlay_scale_all := 1.0
var _overlay_scale_x := 1.0
var _overlay_scale_y := 1.0
var _overlay_rot := 0.0
var _overlay_flip_x := false
var _overlay_flip_y := false
var _overlay_opacity := 1.0
var _overlay_tile := false
var _btn_overlay_tile: Button = null
var _btn_overlay_flip_x: Button = null
var _btn_overlay_flip_y: Button = null

var _lbl_overlay_info: Label = null
var _slider_overlay_scale_all: HSlider = null
var _slider_overlay_scale_x: HSlider = null
var _slider_overlay_scale_y: HSlider = null
var _slider_overlay_offset_x: HSlider = null
var _slider_overlay_offset_y: HSlider = null
var _slider_overlay_rot: HSlider = null
var _slider_overlay_opacity: HSlider = null

# Живые наклейки (Decal + TextureLib + стартовый пак FPV-арена)
var _pivot_center := Vector3.ZERO
var _map_data_ref: Dictionary = {}
var _working_decals: Array = []
var _added_sticker_textures: Dictionary = {}
var _decal_nodes: Dictionary = {} # id -> Decal
var _decals_modified := false
var _decal_mode_active := false
var _active_decal_id := ""
var _decal_blend := 0.0
var _decal_neon := false
var _decal_neon_energy := 1.8
var _decal_depth: float = _IO.DECAL_DEFAULT_DEPTH
var _decal_place_mode: int = DECAL_PLACE_MODE.STAMP
var _decal_hd_bake := false
var _overlay_neon := false
var _overlay_source_name := ""
var _overlay_can_save_sticker := false
var _overlay_saved_to_stickers := false
var _overlay_is_text := false
var _text_has_content := true
var _text_content := "TEXT"
var _text_font_style: int = _TextRenderer.STYLE_OSWALD
var _text_align: int = HORIZONTAL_ALIGNMENT_CENTER
var _text_color := Color.WHITE
var _text_outline_size: int = 4
var _text_outline_color := Color(0.04, 0.05, 0.07, 1.0)
var _text_world_per_px := 0.008
var _text_ui_syncing := false
var _file_dialog_mode := "overlay" # "overlay" | "stamp_file" | "sticker" | "base_tex"
var _btn_stickers: Button = null
var _decal_panel_refs: Dictionary = {}
var _stickers_drawer_refs: Dictionary = {}

# Освещение вьюпорта и студийные вкладки
var _active_tab: int = STUDIO_TAB.PAINT
var _light_preset := 0
var _vp_env: Environment = null
var _vp_light1: DirectionalLight3D = null
var _vp_light2: DirectionalLight3D = null
var _added_base_textures: Dictionary = {}
var _recent_colors: Array[Color] = []
var _palette_btns: Array = []

# 3D Viewport nodes
var _vp_container: SubViewportContainer = null
var _vp: SubViewport = null
var _cam: Camera3D = null
var _pivot: Node3D = null
var _preview_mesh: MeshInstance3D = null
var _preview_mat: Material = null
var _paint_preview_shader: Shader = null
var _grid_mat: ShaderMaterial = null
var _grid_shader: Shader = null
var _multi_undo_stack: Array = []
var _multi_redo_stack: Array = []
var _multi_glow_undo_stack: Array = []
var _multi_glow_redo_stack: Array = []
var _preview_body: StaticBody3D = null

# Данные полигонов активного меша
var _mesh_verts: PackedVector3Array
var _mesh_uvs: PackedVector2Array
var _mesh_indices: PackedInt32Array
var _has_mesh_arrays := false

# Камера 3D и батчинг ховера/текстур
var _cam_yaw := 0.7
var _cam_pitch := 0.4
var _cam_dist := 4.0
var _min_cam_dist := 0.35
var _max_cam_dist := 25.0
var _zoom_speed := 0.35
var _cam_target := Vector3.ZERO
var _is_orbiting := false
var _is_panning := false
var _is_drawing := false
var _last_draw_screen_pos := Vector2.ZERO
var _hover_pending := false
var _hover_pending_pos := Vector2.ZERO
var _any_tex_dirty := false
var _hover_px := Vector2i(-1000, -1000)
var _hover_has_3d := false
var _hover_pos_3d := Vector3.ZERO
var _hover_nrm_3d := Vector3.UP
var _hover_tan_3d := Vector3.RIGHT
var _hover_bitan_3d := Vector3.BACK

# Текстурная кисть и свойства поверхности
const BRUSH_PATTERNS := [
	"Solid color",
	"Honeycomb",
	"Concrete",
	"Metal",
	"Carbon",
	"Dots",
	"Brick",
	"Checker",
	"Stripes",
	"Matte (grain)"
]
var _brush_pattern := 0
var _brush_pat_scale := 1
var _keep_grid := false
var _is_gloss := false
var _surface_modified := false
var _ob_pattern: OptionButton = null
var _slider_pat_scale: HSlider = null
var _lbl_pat_scale: Label = null
var _pattern_box: VBoxContainer = null

# Предвычисленные 3D-позиции и нормали центров текселей активного таргета
var _texel_3d_pos: PackedVector3Array
var _texel_3d_nrm: PackedVector3Array
var _texel_px_coords: PackedInt32Array
var _texel_tri: PackedInt32Array
var _texel_bary: PackedVector3Array
var _texel_density: float = _GameRules.PIXEL_DENSITY

# Инструменты Этапа 2: свободные кисти, стиль края, симметрия, неон, заливка, фигуры
var _paint_smooth := true
var _brush_neon := false
var _spray_tick := 0
var _sym_x := false
var _sym_y := false
var _sym_z := false
var _fill_submode: int = FILL_SUBMODE.FLOOD
var _fill_tolerance := 0.18
var _gradient_end_color := Color(0.1, 0.85, 0.95, 1.0)
var _gradient_to_transparent := true
var _shape_kind: int = SHAPE_KIND.LINE
var _shape_filled := false
var _shape_dragging := false
var _shape_preview_dirty := false
var _shape_cur_mouse := Vector2.ZERO
var _shape_shift_held := false
var _shape_start_pivot := Vector3.ZERO
var _shape_start_nrm := Vector3.UP
var _shape_start_tan := Vector3.RIGHT
var _shape_start_bitan := Vector3.BACK
var _shape_base_imgs: Array = []
var _shape_base_glows: Array = []
var _shape_base_modified: Array[bool] = []
var _shape_base_undo_dirty: Array[bool] = []

# UI
var _active_color_rect: ColorRect = null
var _hex_edit: LineEdit = null
var _c_pick_btn: ColorPickerButton = null
var _recent_colors_hb: HBoxContainer = null
var _btn_tab_base: Button = null
var _btn_tab_paint: Button = null
var _btn_tab_decals: Button = null
var _tab_base_box: VBoxContainer = null
var _tab_paint_box: VBoxContainer = null
var _tab_decals_box: Control = null
var _btn_light_preset: Button = null
var _budget_pill: PanelContainer = null
var _lbl_arena_weight: Label = null
var _obj_list_panel: PanelContainer = null
var _obj_list_hb: HBoxContainer = null
var _zoom_extra_box: VBoxContainer = null
var _btn_zoom_gear: Button = null
var _lbl_hint: Label = null
var _toast_panel: PanelContainer = null
var _toast_lbl: Label = null
var _toast_seq := 0
var _base_ui_syncing := false
var _base_cur_preview: TextureRect = null
var _base_cur_name: Label = null
var _base_cur_meta: Label = null
var _btn_base_clear: Button = null
var _btn_save_to_lib: Button = null
var _chk_gloss: CheckBox = null
var _chk_base_tint: CheckBox = null
var _chk_base_random: CheckBox = null
var _slider_base_scale: HSlider = null
var _slider_base_rot: HSlider = null
var _base_color_picker: ColorPickerButton = null
var _base_search: LineEdit = null
var _base_tex_grid: GridContainer = null
var _base_tex_opts_box: VBoxContainer = null
var _paint_brush_core_box: VBoxContainer = null
var _paint_shapes_hb: HBoxContainer = null
var _pat_scale_row: HBoxContainer = null
var _picker_hint_lbl: Label = null
var _paint_adv_section: Dictionary = {}
var _overlay_panel_refs: Dictionary = {}
var _btn_pen: Button = null
var _btn_spray: Button = null
var _btn_fill: Button = null
var _btn_shape: Button = null
var _btn_eraser: Button = null
var _btn_picker: Button = null
var _btn_text: Button = null
var _btn_edge_mode: Button = null
var _btn_neon: Button = null
var _btn_sym_x: Button = null
var _btn_sym_y: Button = null
var _btn_sym_z: Button = null
var _fill_opts_box: VBoxContainer = null
var _shape_opts_box: VBoxContainer = null
var _btn_fill_flood: Button = null
var _btn_fill_grad: Button = null
var _lbl_fill_tol: Label = null
var _slider_fill_tol: HSlider = null
var _grad_color_btn: ColorPickerButton = null
var _chk_grad_transp: CheckBox = null
var _btn_shape_line: Button = null
var _btn_shape_rect: Button = null
var _btn_shape_circle: Button = null
var _chk_shape_filled: CheckBox = null
var _lbl_brush_size: Label = null
var _slider_brush_size: HSlider = null
var _slider_zoom: HSlider = null
var _spin_max_dist: SpinBox = null
var _slider_zoom_speed: HSlider = null
var _lbl_zoom_speed_val: Label = null
var _btn_grid_toggle: Button = null
var _btn_undo: Button = null
var _btn_redo: Button = null
var _multi_nodes: Array[Node] = []
var _multi_objs: Array[Dictionary] = []
var _targets: Array[Dictionary] = []
var _active_target_idx: int = 0


func _init() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP


func setup(node: Node, obj: Dictionary) -> void:
	setup_multi([node], [obj])


func setup_multi(nodes: Array, objs: Array, map_data: Dictionary = {}) -> void:
	_multi_nodes.clear()
	_multi_objs.clear()
	for n in nodes:
		if n is Node:
			_multi_nodes.append(n)
	for o in objs:
		if o is Dictionary:
			_multi_objs.append(o)
	if _multi_nodes.is_empty():
		return
	_map_data_ref = map_data
	_working_decals = _IO.clean_decals_array(map_data.get("decals", [])) if map_data is Dictionary else []
	_added_sticker_textures.clear()
	_added_base_textures.clear()
	_decal_nodes.clear()
	_decals_modified = false
	_decal_mode_active = false
	_active_decal_id = ""
	_file_dialog_mode = "overlay"
	_active_tab = STUDIO_TAB.PAINT
	_light_preset = 0
	if _recent_colors.is_empty():
		_recent_colors = [_current_color, Color("#C8FF1A"), Color.WHITE, Color("#151517"), Color("#FF3B30"), Color("#1EA8FF")]
	_target_node = _multi_nodes[0]
	_obj_dict = _multi_objs[0]
	_type = str(_obj_dict.get("type", "block"))
	_scale_vec = _IO.vec3(_obj_dict.get("scale"), Vector3.ONE)
	_base_color = _IO.to_color(_obj_dict.get("color"))
	if _obj_dict.has("keep_grid"):
		_keep_grid = bool(_obj_dict.get("keep_grid", true))
	else:
		_keep_grid = (int(_obj_dict.get("tex", 4)) == 4)
	_is_gloss = bool(_obj_dict.get("gloss", false)) or int(_obj_dict.get("tex", 4)) == 1
	_paint_smooth = (_IO.get_paint_filter(_obj_dict) != "nearest") if _IO.has_own_paint_data(_obj_dict) else true

	_build_ui()
	_init_paint_preview_shader()
	_init_grid_shader()
	_init_texture_and_mesh()
	_rebuild_preview_decals()
	_rebuild_object_switcher()
	_refresh_base_tex_grid()
	_sync_base_ui_from_active_target()
	_refresh_stickers_drawer()
	_update_history_buttons()
	_update_arena_weight_indicator(false)
	_apply_light_preset(_light_preset)
	_set_active_tab(STUDIO_TAB.PAINT)
	_update_camera()


func _process(_delta: float) -> void:
	if _shape_dragging and _shape_preview_dirty:
		_shape_preview_dirty = false
		_render_shape_preview()
	if _hover_pending:
		_hover_pending = false
		if not _is_drawing and not _is_orbiting and not _is_panning and not _overlay_active and not _shape_dragging:
			var px_info := _get_pixel_at_pos(_hover_pending_pos)
			if px_info.x >= 0 and px_info.y >= 0:
				_hover_px = px_info
			else:
				_hover_px = Vector2i(-1000, -1000)
				_hover_has_3d = false
				_set_all_grid_param("hover_valid", false)
	if _any_tex_dirty:
		_BrushEngine.flush_dirty_textures(_targets)
		_any_tex_dirty = false
	if _overlay_active and _overlay_gizmo_dirty and _overlay_gizmo != null:
		_overlay_gizmo_dirty = false
		_overlay_gizmo.sync_state(_build_overlay_state())


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var vp_root := get_viewport()
		var fo: Control = vp_root.gui_get_focus_owner() if vp_root != null else null
		if fo != null and (fo is LineEdit or fo is TextEdit or fo is SpinBox):
			if event.keycode == KEY_ESCAPE:
				fo.release_focus()
				accept_event()
			return
		if event.keycode == KEY_ESCAPE:
			if _decal_mode_active:
				_finish_decal_edit()
				accept_event()
				return
			if _overlay_active:
				_cancel_overlay()
				accept_event()
				return
			if _shape_dragging:
				_cancel_shape_drag()
				accept_event()
				return
		if _overlay_active and not _decal_mode_active and not event.ctrl_pressed and not event.alt_pressed and event.keycode == KEY_T:
			_toggle_overlay_tile()
			accept_event()
			return
		if event.ctrl_pressed:
			if event.keycode == KEY_Z:
				if event.shift_pressed:
					_do_redo()
				else:
					_do_undo()
				accept_event()
			elif event.keycode == KEY_Y:
				_do_redo()
				accept_event()
		elif not event.alt_pressed:
			if not _overlay_active and not _decal_mode_active:
				if event.keycode == KEY_1:
					_set_active_tab(STUDIO_TAB.BASE)
					accept_event()
					return
				elif event.keycode == KEY_2:
					_set_active_tab(STUDIO_TAB.PAINT)
					accept_event()
					return
				elif event.keycode == KEY_3:
					_set_active_tab(STUDIO_TAB.DECALS)
					accept_event()
					return
			var paint_hot := true
			if event.keycode == KEY_B:
				_set_tool(TOOL.PEN)
			elif event.keycode == KEY_S:
				_set_tool(TOOL.SPRAY)
			elif event.keycode == KEY_G:
				_set_tool(TOOL.FILL)
			elif event.keycode == KEY_U:
				_set_tool(TOOL.SHAPE)
			elif event.keycode == KEY_E:
				_set_tool(TOOL.ERASER)
			elif event.keycode == KEY_I:
				_set_tool(TOOL.PICKER)
			elif event.keycode == KEY_T and not _overlay_active and not _decal_mode_active:
				_start_text_overlay()
				accept_event()
				return
			elif event.keycode == KEY_N:
				_set_brush_neon(not _brush_neon)
			else:
				paint_hot = false
			if paint_hot:
				if not _overlay_active and not _decal_mode_active and _active_tab != STUDIO_TAB.PAINT:
					_set_active_tab(STUDIO_TAB.PAINT)
				accept_event()


func _build_ui() -> void:
	theme = _PainterUi.create_studio_theme(_UI_THEME)

	var bg := ColorRect.new()
	bg.set_anchors_preset(PRESET_FULL_RECT)
	bg.color = _UITokens.BG_MAIN
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(bg)

	var root_vb := VBoxContainer.new()
	root_vb.set_anchors_preset(PRESET_FULL_RECT)
	root_vb.add_theme_constant_override("separation", 0)
	add_child(root_vb)

	# ------------------------------------------------------------------
	# Верхняя компактная панель (Header)
	# ------------------------------------------------------------------
	_top_panel = PanelContainer.new()
	_top_panel.custom_minimum_size = Vector2(0.0, 48.0)
	_top_panel.size_flags_horizontal = SIZE_EXPAND_FILL
	_top_panel.add_theme_stylebox_override("panel", _PainterUi.make_panel_sb(false, false, 10.0, 6.0, 0.0, 1.0, _UITokens.BG_PANEL))
	root_vb.add_child(_top_panel)

	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 6)
	_top_panel.add_child(top_hb)

	var brand_hb := HBoxContainer.new()
	brand_hb.add_theme_constant_override("separation", 6)
	brand_hb.size_flags_vertical = SIZE_SHRINK_CENTER
	top_hb.add_child(brand_hb)
	brand_hb.add_child(UIIcons.make_icon_rect("palette", 18, _UITokens.ACCENT_PRIMARY))

	var title_lbl := Label.new()
	title_lbl.text = I18nScript.t("PAINT SHOP")
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", _UITokens.ACCENT_PRIMARY)
	title_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	brand_hb.add_child(title_lbl)

	top_hb.add_child(VSeparator.new())

	_btn_undo = Button.new()
	_btn_undo.text = I18nScript.t("Undo", &"paint_undo")
	_btn_undo.tooltip_text = I18nScript.t("Undo last step (Ctrl+Z)")
	UIIcons.set_button_icon(_btn_undo, "undo", 14)
	_btn_undo.focus_mode = FOCUS_NONE
	_btn_undo.pressed.connect(_do_undo)
	top_hb.add_child(_btn_undo)

	_btn_redo = Button.new()
	_btn_redo.text = I18nScript.t("Redo")
	_btn_redo.tooltip_text = I18nScript.t("Redo undone step (Ctrl+Y)")
	UIIcons.set_button_icon(_btn_redo, "redo", 14)
	_btn_redo.focus_mode = FOCUS_NONE
	_btn_redo.pressed.connect(_do_redo)
	top_hb.add_child(_btn_redo)

	top_hb.add_child(VSeparator.new())

	_btn_grid_toggle = Button.new()
	_btn_grid_toggle.text = I18nScript.t("Guides")
	_btn_grid_toggle.tooltip_text = I18nScript.t("Show or hide guides on the object surface")
	UIIcons.set_button_icon(_btn_grid_toggle, "grid", 14)
	_btn_grid_toggle.focus_mode = FOCUS_NONE
	_btn_grid_toggle.pressed.connect(_toggle_grid)
	_PainterUi.style_toggle_btn(_btn_grid_toggle, _show_grid, _UITokens.ACCENT_PRIMARY)
	top_hb.add_child(_btn_grid_toggle)

	_btn_light_preset = Button.new()
	_btn_light_preset.text = I18nScript.t("Light: Studio")
	_btn_light_preset.tooltip_text = I18nScript.t("Switch viewport lighting (Studio / Bright / Night to preview Neon)")
	UIIcons.set_button_icon(_btn_light_preset, "bulb", 14)
	_btn_light_preset.focus_mode = FOCUS_NONE
	_btn_light_preset.pressed.connect(_cycle_light_preset)
	top_hb.add_child(_btn_light_preset)

	var btn_reset_cam := Button.new()
	btn_reset_cam.text = I18nScript.t("Recenter")
	btn_reset_cam.tooltip_text = I18nScript.t("Reset camera to initial position")
	UIIcons.set_button_icon(btn_reset_cam, "target", 14)
	btn_reset_cam.focus_mode = FOCUS_NONE
	btn_reset_cam.pressed.connect(_reset_camera)
	top_hb.add_child(btn_reset_cam)

	var top_spacer := Control.new()
	top_spacer.size_flags_horizontal = SIZE_EXPAND_FILL
	top_spacer.mouse_filter = MOUSE_FILTER_IGNORE
	top_hb.add_child(top_spacer)

	_budget_pill = PanelContainer.new()
	_budget_pill.size_flags_vertical = SIZE_SHRINK_CENTER
	_budget_pill.add_theme_stylebox_override("panel", _PainterUi.make_panel_sb(false, false, 10.0, 4.0, 5.0, 1.0, _UITokens.BG_MAIN))
	top_hb.add_child(_budget_pill)

	_lbl_arena_weight = Label.new()
	_lbl_arena_weight.text = I18nScript.t("Arena weight: 0.0 / 8 MB • Decals: 0 / 64")
	_lbl_arena_weight.add_theme_font_size_override("font_size", 12)
	_lbl_arena_weight.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	_lbl_arena_weight.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_budget_pill.add_child(_lbl_arena_weight)

	top_hb.add_child(VSeparator.new())

	var btn_cancel := Button.new()
	btn_cancel.text = I18nScript.t("Cancel")
	UIIcons.set_button_icon(btn_cancel, "close", 14)
	btn_cancel.focus_mode = FOCUS_NONE
	_PainterUi.style_action_btn(btn_cancel, "secondary")
	btn_cancel.pressed.connect(_on_cancel_pressed)
	top_hb.add_child(btn_cancel)

	var btn_save := Button.new()
	btn_save.text = I18nScript.t("Save")
	UIIcons.set_button_icon(btn_save, "save", 14)
	btn_save.focus_mode = FOCUS_NONE
	_PainterUi.style_action_btn(btn_save, "primary")
	btn_save.pressed.connect(_on_save_pressed)
	top_hb.add_child(btn_save)

	# ------------------------------------------------------------------
	# Основная рабочая область: левая док-панель + центральный 3D-вьюпорт
	# ------------------------------------------------------------------
	var work_hb := HBoxContainer.new()
	work_hb.size_flags_horizontal = SIZE_EXPAND_FILL
	work_hb.size_flags_vertical = SIZE_EXPAND_FILL
	work_hb.add_theme_constant_override("separation", 0)
	root_vb.add_child(work_hb)

	_left_panel = PanelContainer.new()
	_left_panel.custom_minimum_size = Vector2(318.0, 0.0)
	_left_panel.size_flags_vertical = SIZE_EXPAND_FILL
	_left_panel.add_theme_stylebox_override("panel", _PainterUi.make_panel_sb(false, false, 8.0, 8.0, 0.0, 1.0, _UITokens.BG_PANEL))
	work_hb.add_child(_left_panel)

	var dock_vb := VBoxContainer.new()
	dock_vb.add_theme_constant_override("separation", 8)
	dock_vb.size_flags_horizontal = SIZE_EXPAND_FILL
	dock_vb.size_flags_vertical = SIZE_EXPAND_FILL
	_left_panel.add_child(dock_vb)

	# Навигация из 3 вкладок в 1 клик: Основа -> Краска -> Наклейки
	var tab_hb := HBoxContainer.new()
	tab_hb.add_theme_constant_override("separation", 4)
	dock_vb.add_child(tab_hb)

	_btn_tab_base = Button.new()
	_btn_tab_base.text = I18nScript.t("Base")
	_btn_tab_base.tooltip_text = I18nScript.t("Surface material, color, and gloss (key 1)")
	UIIcons.set_button_icon(_btn_tab_base, "brick", 14)
	_btn_tab_base.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_tab_base.focus_mode = FOCUS_NONE
	_btn_tab_base.pressed.connect(func(): _set_active_tab(STUDIO_TAB.BASE))
	tab_hb.add_child(_btn_tab_base)

	_btn_tab_paint = Button.new()
	_btn_tab_paint.text = I18nScript.t("Paint", &"paint_tab")
	_btn_tab_paint.tooltip_text = I18nScript.t("Brushes, fill, shapes, symmetry, and neon (key 2)")
	UIIcons.set_button_icon(_btn_tab_paint, "brush", 14)
	_btn_tab_paint.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_tab_paint.focus_mode = FOCUS_NONE
	_btn_tab_paint.pressed.connect(func(): _set_active_tab(STUDIO_TAB.PAINT))
	tab_hb.add_child(_btn_tab_paint)

	_btn_tab_decals = Button.new()
	_btn_tab_decals.text = I18nScript.t("Decals (0)")
	_btn_tab_decals.tooltip_text = I18nScript.t("FPV-Arena starter pack, my stickers, and photos (key 3)")
	UIIcons.set_button_icon(_btn_tab_decals, "sparkles", 14)
	_btn_tab_decals.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_tab_decals.focus_mode = FOCUS_NONE
	_btn_tab_decals.pressed.connect(func(): _set_active_tab(STUDIO_TAB.DECALS))
	tab_hb.add_child(_btn_tab_decals)
	_btn_stickers = _btn_tab_decals

	_left_scroll = ScrollContainer.new()
	_left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_left_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	_left_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	dock_vb.add_child(_left_scroll)

	_left_body = VBoxContainer.new()
	_left_body.add_theme_constant_override("separation", 6)
	_left_body.size_flags_horizontal = SIZE_EXPAND_FILL
	_left_scroll.add_child(_left_body)

	_build_base_tab(_left_body)
	_build_paint_tab(_left_body)

	# ------------------------------------------------------------------
	# Центральный чистый 3D-вьюпорт
	# ------------------------------------------------------------------
	_vp_frame = Control.new()
	_vp_frame.size_flags_horizontal = SIZE_EXPAND_FILL
	_vp_frame.size_flags_vertical = SIZE_EXPAND_FILL
	_vp_frame.clip_contents = true
	_vp_frame.mouse_filter = MOUSE_FILTER_PASS
	work_hb.add_child(_vp_frame)

	_vp_container = SubViewportContainer.new()
	_vp_container.set_anchors_preset(PRESET_FULL_RECT)
	_vp_container.stretch = true
	_vp_container.mouse_filter = MOUSE_FILTER_STOP
	_vp_container.gui_input.connect(_on_vp_gui_input)
	_vp_frame.add_child(_vp_container)

	_vp = SubViewport.new()
	_vp.world_3d = World3D.new()
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_vp_container.add_child(_vp)

	_overlay_gizmo = _OverlayGizmo.new()
	_vp_frame.add_child(_overlay_gizmo)

	_vp_env = Environment.new()
	_vp_env.background_mode = Environment.BG_COLOR
	_vp_env.background_color = Color("#14151A")
	_vp_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_vp_env.ambient_light_color = Color(0.92, 0.94, 0.98)
	_vp_env.ambient_light_energy = 0.85
	_vp_env.glow_enabled = true
	_vp_env.glow_intensity = 0.45
	_vp_env.glow_bloom = 0.0
	_vp_env.glow_hdr_threshold = 1.25
	_vp_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE

	var we := WorldEnvironment.new()
	we.environment = _vp_env
	_vp.add_child(we)

	_vp_light1 = DirectionalLight3D.new()
	_vp_light1.rotation_degrees = Vector3(-45.0, 45.0, 0.0)
	_vp_light1.light_color = Color.WHITE
	_vp_light1.light_energy = 0.48
	_vp.add_child(_vp_light1)

	_vp_light2 = DirectionalLight3D.new()
	_vp_light2.rotation_degrees = Vector3(35.0, -135.0, 0.0)
	_vp_light2.light_color = Color.WHITE
	_vp_light2.light_energy = 0.28
	_vp.add_child(_vp_light2)

	_pivot = Node3D.new()
	_vp.add_child(_pivot)

	_cam = Camera3D.new()
	_cam.fov = 50.0
	_vp.add_child(_cam)

	# Компактный список объектов при мульти-покраске (левый верхний угол вьюпорта)
	_obj_list_panel = PanelContainer.new()
	_obj_list_panel.set_anchors_preset(PRESET_TOP_LEFT)
	_obj_list_panel.offset_left = 10.0
	_obj_list_panel.offset_top = 10.0
	_obj_list_panel.visible = false
	_obj_list_panel.add_theme_stylebox_override("panel", _PainterUi.make_panel_sb(false, false, 8.0, 5.0, 6.0, 0.88, _UITokens.BG_PANEL))
	_vp_frame.add_child(_obj_list_panel)

	var obj_wrap := VBoxContainer.new()
	obj_wrap.add_theme_constant_override("separation", 4)
	_obj_list_panel.add_child(obj_wrap)
	obj_wrap.add_child(_PainterUi.make_section_label(I18nScript.t("OBJECTS")))

	_obj_list_hb = HBoxContainer.new()
	_obj_list_hb.add_theme_constant_override("separation", 4)
	obj_wrap.add_child(_obj_list_hb)

	# Всплывающее уведомление сверху по центру вьюпорта
	_toast_panel = PanelContainer.new()
	_toast_panel.set_anchors_preset(PRESET_CENTER_TOP)
	_toast_panel.offset_left = -210.0
	_toast_panel.offset_right = 210.0
	_toast_panel.offset_top = 12.0
	_toast_panel.visible = false
	_toast_panel.mouse_filter = MOUSE_FILTER_IGNORE
	_toast_panel.add_theme_stylebox_override("panel", _PainterUi.make_panel_sb(true, true, 12.0, 6.0, 6.0, 0.94, _UITokens.BG_PANEL))
	_vp_frame.add_child(_toast_panel)

	_toast_lbl = Label.new()
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.add_theme_font_size_override("font_size", 12)
	_toast_lbl.add_theme_color_override("font_color", _UITokens.ACCENT_PRIMARY)
	_toast_lbl.mouse_filter = MOUSE_FILTER_IGNORE
	_toast_panel.add_child(_toast_lbl)

	# Компактная капсула камеры / зума (правый нижний угол вьюпорта)
	var zoom_panel := PanelContainer.new()
	zoom_panel.set_anchors_preset(PRESET_BOTTOM_RIGHT)
	zoom_panel.offset_left = -238.0
	zoom_panel.offset_top = -82.0
	zoom_panel.offset_right = -10.0
	zoom_panel.offset_bottom = -42.0
	zoom_panel.grow_vertical = GROW_DIRECTION_BEGIN
	zoom_panel.add_theme_stylebox_override("panel", _PainterUi.make_panel_sb(false, false, 8.0, 5.0, 6.0, 0.86, _UITokens.BG_PANEL))
	_vp_frame.add_child(zoom_panel)

	var zoom_vb := VBoxContainer.new()
	zoom_vb.add_theme_constant_override("separation", 4)
	zoom_panel.add_child(zoom_vb)

	var row_zoom := HBoxContainer.new()
	row_zoom.add_theme_constant_override("separation", 6)
	zoom_vb.add_child(row_zoom)

	var lbl_z := Label.new()
	lbl_z.text = I18nScript.t("Zoom")
	lbl_z.add_theme_font_size_override("font_size", 12)
	lbl_z.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	row_zoom.add_child(lbl_z)

	_slider_zoom = HSlider.new()
	_slider_zoom.min_value = _min_cam_dist
	_slider_zoom.max_value = _max_cam_dist
	_slider_zoom.step = 0.05
	_slider_zoom.value = _cam_dist
	_slider_zoom.size_flags_horizontal = SIZE_EXPAND_FILL
	_slider_zoom.size_flags_vertical = SIZE_SHRINK_CENTER
	_slider_zoom.value_changed.connect(func(v: float):
		_cam_dist = v
		_update_camera()
	)
	row_zoom.add_child(_slider_zoom)

	_btn_zoom_gear = Button.new()
	_btn_zoom_gear.text = ""
	_btn_zoom_gear.tooltip_text = I18nScript.t("Extra camera and scroll wheel speed settings")
	UIIcons.set_button_icon(_btn_zoom_gear, "settings", 14)
	_btn_zoom_gear.custom_minimum_size = Vector2(26.0, 24.0)
	_btn_zoom_gear.toggle_mode = true
	_btn_zoom_gear.focus_mode = FOCUS_NONE
	_PainterUi.style_toggle_btn(_btn_zoom_gear, false, _UITokens.ACCENT_PRIMARY)
	row_zoom.add_child(_btn_zoom_gear)

	_zoom_extra_box = VBoxContainer.new()
	_zoom_extra_box.add_theme_constant_override("separation", 4)
	_zoom_extra_box.visible = false
	zoom_vb.add_child(_zoom_extra_box)

	var row_maxd := HBoxContainer.new()
	row_maxd.add_theme_constant_override("separation", 6)
	_zoom_extra_box.add_child(row_maxd)
	var lbl_md := Label.new()
	lbl_md.text = I18nScript.t("Max (m):")
	lbl_md.add_theme_font_size_override("font_size", 11)
	lbl_md.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	row_maxd.add_child(lbl_md)
	_spin_max_dist = SpinBox.new()
	_spin_max_dist.min_value = 5.0
	_spin_max_dist.max_value = 1000.0
	_spin_max_dist.step = 1.0
	_spin_max_dist.value = _max_cam_dist
	_spin_max_dist.size_flags_horizontal = SIZE_EXPAND_FILL
	_spin_max_dist.value_changed.connect(func(v: float):
		_max_cam_dist = maxf(v, 5.0)
		_slider_zoom.max_value = _max_cam_dist
		if _cam != null:
			_cam.far = maxf(100.0, _max_cam_dist * 2.5)
	)
	row_maxd.add_child(_spin_max_dist)

	var row_spd := HBoxContainer.new()
	row_spd.add_theme_constant_override("separation", 6)
	_zoom_extra_box.add_child(row_spd)
	var lbl_s := Label.new()
	lbl_s.text = I18nScript.t("Sens.:")
	lbl_s.add_theme_font_size_override("font_size", 11)
	lbl_s.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	row_spd.add_child(lbl_s)
	_slider_zoom_speed = HSlider.new()
	_slider_zoom_speed.min_value = 0.05
	_slider_zoom_speed.max_value = 2.0
	_slider_zoom_speed.step = 0.05
	_slider_zoom_speed.value = _zoom_speed
	_slider_zoom_speed.size_flags_horizontal = SIZE_EXPAND_FILL
	_slider_zoom_speed.size_flags_vertical = SIZE_SHRINK_CENTER
	_slider_zoom_speed.value_changed.connect(func(v: float):
		_zoom_speed = v
		if _lbl_zoom_speed_val:
			_lbl_zoom_speed_val.text = "%.2f" % v
	)
	row_spd.add_child(_slider_zoom_speed)
	_lbl_zoom_speed_val = Label.new()
	_lbl_zoom_speed_val.text = "%.2f" % _zoom_speed
	_lbl_zoom_speed_val.custom_minimum_size = Vector2(34.0, 0.0)
	_lbl_zoom_speed_val.add_theme_font_size_override("font_size", 11)
	row_spd.add_child(_lbl_zoom_speed_val)

	_btn_zoom_gear.toggled.connect(func(on: bool):
		_zoom_extra_box.visible = on
		_PainterUi.style_toggle_btn(_btn_zoom_gear, on, _UITokens.ACCENT_PRIMARY)
		zoom_panel.offset_top = -142.0 if on else -82.0
	)

	# Ненавязчивая нижняя подсказка хоткеев в центре вьюпорта
	var hint_panel := PanelContainer.new()
	hint_panel.set_anchors_preset(PRESET_BOTTOM_WIDE)
	hint_panel.offset_left = 10.0
	hint_panel.offset_right = -10.0
	hint_panel.offset_top = -34.0
	hint_panel.offset_bottom = -8.0
	hint_panel.mouse_filter = MOUSE_FILTER_IGNORE
	hint_panel.add_theme_stylebox_override("panel", _PainterUi.make_panel_sb(false, false, 10.0, 3.0, 5.0, 0.72, _UITokens.BG_MAIN))
	_vp_frame.add_child(hint_panel)

	_lbl_hint = Label.new()
	_lbl_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lbl_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lbl_hint.clip_text = true
	_lbl_hint.add_theme_font_size_override("font_size", 11)
	_lbl_hint.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	_lbl_hint.mouse_filter = MOUSE_FILTER_IGNORE
	hint_panel.add_child(_lbl_hint)

	_build_overlay_panel()
	_build_decal_ui()
	_update_tool_buttons()
	_update_edge_mode_ui()
	_update_neon_ui()
	_update_symmetry_ui()
	_update_context_hint()

	_overlay_file_dialog = FileDialog.new()
	_overlay_file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_overlay_file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_overlay_file_dialog.use_native_dialog = true
	_overlay_file_dialog.filters = PackedStringArray([
		I18nScript.t("*.png,*.jpg,*.jpeg,*.webp,*.bmp,*.tga,*.svg ; Images (*.png, *.jpg, *.jpeg, *.webp, *.bmp, *.tga, *.svg)"),
		I18nScript.t("*.* ; All files (*.*)")
	])
	_overlay_file_dialog.file_selected.connect(_on_image_file_selected)
	add_child(_overlay_file_dialog)


func _build_base_tab(parent: Control) -> void:
	_tab_base_box = VBoxContainer.new()
	_tab_base_box.add_theme_constant_override("separation", 7)
	_tab_base_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_tab_base_box.visible = false
	parent.add_child(_tab_base_box)

	var card_cur := _PainterUi.make_card(_tab_base_box, I18nScript.t("CURRENT BASE MATERIAL"), true)

	var cur_hb := HBoxContainer.new()
	cur_hb.add_theme_constant_override("separation", 8)
	card_cur.add_child(cur_hb)

	_base_cur_preview = TextureRect.new()
	_base_cur_preview.custom_minimum_size = Vector2(48.0, 48.0)
	_base_cur_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_base_cur_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	cur_hb.add_child(_base_cur_preview)

	var cur_info_vb := VBoxContainer.new()
	cur_info_vb.size_flags_horizontal = SIZE_EXPAND_FILL
	cur_info_vb.add_theme_constant_override("separation", 2)
	cur_hb.add_child(cur_info_vb)

	_base_cur_name = Label.new()
	_base_cur_name.text = I18nScript.t("Solid color")
	_base_cur_name.clip_text = true
	_base_cur_name.add_theme_font_size_override("font_size", 13)
	cur_info_vb.add_child(_base_cur_name)

	_base_cur_meta = Label.new()
	_base_cur_meta.text = I18nScript.t("No texture")
	_base_cur_meta.clip_text = true
	_base_cur_meta.add_theme_font_size_override("font_size", 11)
	_base_cur_meta.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	cur_info_vb.add_child(_base_cur_meta)

	_btn_base_clear = Button.new()
	_btn_base_clear.text = I18nScript.t("Reset")
	_btn_base_clear.tooltip_text = I18nScript.t("Remove base material (paint on top is preserved)")
	_btn_base_clear.focus_mode = FOCUS_NONE
	_btn_base_clear.size_flags_vertical = SIZE_SHRINK_CENTER
	_btn_base_clear.pressed.connect(func(): _apply_base_texture_id(""))
	cur_hb.add_child(_btn_base_clear)

	var card_surf := _PainterUi.make_card(_tab_base_box, I18nScript.t("SURFACE & COLOR"))

	var base_col_hb := HBoxContainer.new()
	base_col_hb.add_theme_constant_override("separation", 4)
	card_surf.add_child(base_col_hb)

	var lbl_bcol := Label.new()
	lbl_bcol.text = I18nScript.t("Object color:")
	lbl_bcol.add_theme_font_size_override("font_size", 12)
	lbl_bcol.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	base_col_hb.add_child(lbl_bcol)

	_base_color_picker = ColorPickerButton.new()
	_base_color_picker.edit_alpha = false
	_base_color_picker.color = _base_color
	_base_color_picker.custom_minimum_size = Vector2(44.0, 24.0)
	_base_color_picker.focus_mode = FOCUS_NONE
	_base_color_picker.tooltip_text = I18nScript.t("Pick object color on a simple canvas")
	_PainterUi.configure_simple_color_picker(_base_color_picker)
	_base_color_picker.color_changed.connect(func(c: Color):
		if _base_ui_syncing:
			return
		_apply_base_color_to_targets(c)
	)
	base_col_hb.add_child(_base_color_picker)

	var quick_base_cols: Array[Color] = [
		Color.WHITE, Color("#B8BDC7"), Color("#7B808A"), Color("#3E4148"),
		Color("#1A1B20"), Color("#2E6BFF"), Color("#F58220"), Color("#C8FF1A")
	]
	for qcol in quick_base_cols:
		var qb := Button.new()
		qb.custom_minimum_size = Vector2(20.0, 22.0)
		qb.size_flags_horizontal = SIZE_EXPAND_FILL
		qb.focus_mode = FOCUS_NONE
		var qsb := _PainterUi.make_btn_sb(qcol, Color(1.0, 1.0, 1.0, 0.35) if qcol.v < 0.5 else Color(0.0, 0.0, 0.0, 0.35), 3.0, 0.0, 0.0, 1.0)
		qb.add_theme_stylebox_override("normal", qsb)
		qb.add_theme_stylebox_override("hover", qsb)
		qb.add_theme_stylebox_override("pressed", qsb)
		qb.pressed.connect(func():
			_apply_base_color_to_targets(qcol)
			if _base_color_picker != null:
				_base_color_picker.color = qcol
		)
		base_col_hb.add_child(qb)

	_chk_gloss = CheckBox.new()
	_chk_gloss.text = I18nScript.t("Gloss (specular)")
	_chk_gloss.tooltip_text = I18nScript.t("Make the surface smooth and glossy so light reflects off it")
	_chk_gloss.focus_mode = FOCUS_NONE
	_chk_gloss.button_pressed = _is_gloss
	_chk_gloss.toggled.connect(func(on: bool):
		if _base_ui_syncing:
			return
		_is_gloss = on
		_apply_base_prop_to_targets("base_gloss", on)
		if _targets.any(func(t: Dictionary): return bool(t.get("modified", false)) or _IO.has_own_paint_data(t.get("obj", {}))):
			_surface_modified = true
	)
	card_surf.add_child(_chk_gloss)

	_base_tex_opts_box = VBoxContainer.new()
	_base_tex_opts_box.add_theme_constant_override("separation", 4)
	_base_tex_opts_box.visible = false
	card_surf.add_child(_base_tex_opts_box)

	var scale_row := _PainterUi._make_slider_row(I18nScript.t("Scale:"), 0.1, 4.0, 0.05, _TextureLib.DEFAULT_UV_SCALE, 2, true, func(v: float):
		if _base_ui_syncing:
			return
		_apply_base_prop_to_targets("base_tex_scale", clampf(v, 0.05, 10.0))
	)
	_slider_base_scale = scale_row["slider"]
	_base_tex_opts_box.add_child(scale_row["row"])

	var rot_row := _PainterUi._make_slider_row(I18nScript.t("Rotation (°):"), 0.0, 360.0, 5.0, 0.0, 0, true, func(v: float):
		if _base_ui_syncing:
			return
		var rv := fposmod(v, 360.0)
		if rv >= 359.99 or rv < 0.01:
			rv = 0.0
		_apply_base_prop_to_targets("base_tex_rot", rv)
	)
	_slider_base_rot = rot_row["slider"]
	_slider_base_rot.tooltip_text = I18nScript.t("Base texture rotation angle (0°–360°). Works in both normal and randomized modes")
	_base_tex_opts_box.add_child(rot_row["row"])

	var opts_grid := GridContainer.new()
	opts_grid.columns = 2
	opts_grid.add_theme_constant_override("h_separation", 6)
	opts_grid.add_theme_constant_override("v_separation", 2)
	_base_tex_opts_box.add_child(opts_grid)

	_chk_base_tint = CheckBox.new()
	_chk_base_tint.text = I18nScript.t("Tint with color")
	_chk_base_tint.tooltip_text = I18nScript.t("Tint the selected texture with the object color on top")
	_chk_base_tint.focus_mode = FOCUS_NONE
	_chk_base_tint.toggled.connect(func(on: bool):
		if _base_ui_syncing:
			return
		_apply_base_prop_to_targets("base_tex_tint", on)
	)
	opts_grid.add_child(_chk_base_tint)

	_chk_base_random = CheckBox.new()
	_chk_base_random.text = I18nScript.t("Randomize tiling")
	_chk_base_random.tooltip_text = I18nScript.t("Random cell rotation and offset to hide seams and repeats on large walls (disabled on low presets in match for FPS)")
	_chk_base_random.focus_mode = FOCUS_NONE
	_chk_base_random.toggled.connect(func(on: bool):
		if _base_ui_syncing:
			return
		_apply_base_prop_to_targets("base_tex_random", on)
	)
	opts_grid.add_child(_chk_base_random)

	var card_lib := _PainterUi.make_card(_tab_base_box, I18nScript.t("MATERIAL LIBRARY"))

	var lib_act_hb := HBoxContainer.new()
	lib_act_hb.add_theme_constant_override("separation", 4)
	card_lib.add_child(lib_act_hb)

	var btn_imp_base := Button.new()
	btn_imp_base.text = I18nScript.t("+ Import")
	btn_imp_base.tooltip_text = I18nScript.t("Load an image from PC and make a seamless material")
	UIIcons.set_button_icon(btn_imp_base, "image", 14)
	btn_imp_base.size_flags_horizontal = SIZE_EXPAND_FILL
	btn_imp_base.focus_mode = FOCUS_NONE
	_PainterUi.style_action_btn(btn_imp_base, "primary")
	btn_imp_base.pressed.connect(func():
		_file_dialog_mode = "base_tex"
		if _overlay_file_dialog != null:
			_overlay_file_dialog.popup_centered_ratio(0.7)
	)
	lib_act_hb.add_child(btn_imp_base)

	_btn_save_to_lib = Button.new()
	_btn_save_to_lib.text = I18nScript.t("To library")
	_btn_save_to_lib.tooltip_text = I18nScript.t("Save the current map material to your library for other maps")
	UIIcons.set_button_icon(_btn_save_to_lib, "save", 14)
	_btn_save_to_lib.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_save_to_lib.focus_mode = FOCUS_NONE
	_btn_save_to_lib.pressed.connect(_save_active_base_to_store)
	lib_act_hb.add_child(_btn_save_to_lib)

	_base_search = LineEdit.new()
	_base_search.placeholder_text = I18nScript.t("Search material...")
	_base_search.clear_button_enabled = true
	_base_search.custom_minimum_size = Vector2(0.0, 28.0)
	_base_search.text_changed.connect(func(_s: String): _refresh_base_tex_grid())
	card_lib.add_child(_base_search)

	_base_tex_grid = GridContainer.new()
	_base_tex_grid.columns = 3
	_base_tex_grid.add_theme_constant_override("h_separation", 6)
	_base_tex_grid.add_theme_constant_override("v_separation", 6)
	card_lib.add_child(_base_tex_grid)


func _build_paint_tab(parent: Control) -> void:
	_tab_paint_box = VBoxContainer.new()
	_tab_paint_box.add_theme_constant_override("separation", 7)
	_tab_paint_box.size_flags_horizontal = SIZE_EXPAND_FILL
	parent.add_child(_tab_paint_box)

	var card_tools := _PainterUi.make_card(_tab_paint_box, I18nScript.t("TOOLS"), true)

	var tool_grid := GridContainer.new()
	tool_grid.columns = 2
	tool_grid.add_theme_constant_override("h_separation", 4)
	tool_grid.add_theme_constant_override("v_separation", 4)
	card_tools.add_child(tool_grid)

	_btn_pen = Button.new()
	_btn_pen.text = I18nScript.t("Marker (B)")
	_btn_pen.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_btn_pen.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_pen.custom_minimum_size = Vector2(0.0, 30.0)
	UIIcons.set_button_icon(_btn_pen, "brush", 15)
	_btn_pen.focus_mode = FOCUS_NONE
	_btn_pen.pressed.connect(func(): _set_tool(TOOL.PEN))
	tool_grid.add_child(_btn_pen)

	_btn_spray = Button.new()
	_btn_spray.text = I18nScript.t("Spray (S)")
	_btn_spray.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_btn_spray.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_spray.custom_minimum_size = Vector2(0.0, 30.0)
	UIIcons.set_button_icon(_btn_spray, "sparkles", 15)
	_btn_spray.focus_mode = FOCUS_NONE
	_btn_spray.pressed.connect(func(): _set_tool(TOOL.SPRAY))
	tool_grid.add_child(_btn_spray)

	_btn_fill = Button.new()
	_btn_fill.text = I18nScript.t("Fill (G)")
	_btn_fill.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_btn_fill.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_fill.custom_minimum_size = Vector2(0.0, 30.0)
	UIIcons.set_button_icon(_btn_fill, "palette", 15)
	_btn_fill.focus_mode = FOCUS_NONE
	_btn_fill.pressed.connect(func(): _set_tool(TOOL.FILL))
	tool_grid.add_child(_btn_fill)

	_btn_shape = Button.new()
	_btn_shape.text = I18nScript.t("Shapes (U)")
	_btn_shape.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_btn_shape.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_shape.custom_minimum_size = Vector2(0.0, 30.0)
	UIIcons.set_button_icon(_btn_shape, "square_outline", 15)
	_btn_shape.focus_mode = FOCUS_NONE
	_btn_shape.pressed.connect(func(): _set_tool(TOOL.SHAPE))
	tool_grid.add_child(_btn_shape)

	_btn_eraser = Button.new()
	_btn_eraser.text = I18nScript.t("Eraser (E)")
	_btn_eraser.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_btn_eraser.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_eraser.custom_minimum_size = Vector2(0.0, 30.0)
	UIIcons.set_button_icon(_btn_eraser, "eraser", 15)
	_btn_eraser.focus_mode = FOCUS_NONE
	_btn_eraser.pressed.connect(func(): _set_tool(TOOL.ERASER))
	tool_grid.add_child(_btn_eraser)

	_btn_picker = Button.new()
	_btn_picker.text = I18nScript.t("Eyedropper (I)")
	_btn_picker.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_btn_picker.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_picker.custom_minimum_size = Vector2(0.0, 30.0)
	UIIcons.set_button_icon(_btn_picker, "drop", 15)
	_btn_picker.focus_mode = FOCUS_NONE
	_btn_picker.pressed.connect(func(): _set_tool(TOOL.PICKER))
	tool_grid.add_child(_btn_picker)

	_btn_text = Button.new()
	_btn_text.text = I18nScript.t("Text (T)")
	_btn_text.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_btn_text.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_text.custom_minimum_size = Vector2(0.0, 30.0)
	_btn_text.tooltip_text = I18nScript.t("Add English or Russian text directly on the object (key T)")
	UIIcons.set_button_icon(_btn_text, "edit", 15)
	_btn_text.focus_mode = FOCUS_NONE
	_PainterUi.style_toggle_btn(_btn_text, false, _UITokens.ACCENT_PRIMARY)
	_btn_text.pressed.connect(_start_text_overlay)
	card_tools.add_child(_btn_text)

	var card_opts := _PainterUi.make_card(_tab_paint_box, I18nScript.t("TOOL OPTIONS"))

	# Контекстные параметры инструмента Заливка / Градиент
	_fill_opts_box = VBoxContainer.new()
	_fill_opts_box.add_theme_constant_override("separation", 4)
	_fill_opts_box.visible = false
	card_opts.add_child(_fill_opts_box)

	var fill_mode_hb := HBoxContainer.new()
	fill_mode_hb.add_theme_constant_override("separation", 4)
	_fill_opts_box.add_child(fill_mode_hb)

	_btn_fill_flood = Button.new()
	_btn_fill_flood.text = I18nScript.t("Fill")
	_btn_fill_flood.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_fill_flood.focus_mode = FOCUS_NONE
	_btn_fill_flood.pressed.connect(func(): _set_fill_submode(FILL_SUBMODE.FLOOD))
	fill_mode_hb.add_child(_btn_fill_flood)

	_btn_fill_grad = Button.new()
	_btn_fill_grad.text = I18nScript.t("Gradient")
	_btn_fill_grad.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_fill_grad.focus_mode = FOCUS_NONE
	_btn_fill_grad.pressed.connect(func(): _set_fill_submode(FILL_SUBMODE.GRADIENT))
	fill_mode_hb.add_child(_btn_fill_grad)

	_lbl_fill_tol = Label.new()
	_lbl_fill_tol.text = I18nScript.t("Tolerance: %d%%") % int(round(_fill_tolerance * 100.0))
	_lbl_fill_tol.add_theme_font_size_override("font_size", 12)
	_fill_opts_box.add_child(_lbl_fill_tol)

	_slider_fill_tol = HSlider.new()
	_slider_fill_tol.min_value = 0.0
	_slider_fill_tol.max_value = 100.0
	_slider_fill_tol.step = 1.0
	_slider_fill_tol.value = round(_fill_tolerance * 100.0)
	_slider_fill_tol.value_changed.connect(func(v: float):
		_fill_tolerance = clampf(v / 100.0, 0.0, 1.0)
		if _lbl_fill_tol != null:
			_lbl_fill_tol.text = I18nScript.t("Tolerance: %d%%") % int(round(v))
	)
	_fill_opts_box.add_child(_slider_fill_tol)

	_grad_color_btn = ColorPickerButton.new()
	_grad_color_btn.text = I18nScript.t("2nd color")
	_grad_color_btn.color = _gradient_end_color
	_grad_color_btn.focus_mode = FOCUS_NONE
	_grad_color_btn.custom_minimum_size = Vector2(0.0, 26.0)
	_PainterUi.configure_simple_color_picker(_grad_color_btn)
	_grad_color_btn.color_changed.connect(func(c: Color):
		_gradient_end_color = c
	)
	_fill_opts_box.add_child(_grad_color_btn)

	_chk_grad_transp = CheckBox.new()
	_chk_grad_transp.text = I18nScript.t("To transparent")
	_chk_grad_transp.focus_mode = FOCUS_NONE
	_chk_grad_transp.button_pressed = _gradient_to_transparent
	_chk_grad_transp.toggled.connect(func(on: bool):
		_gradient_to_transparent = on
		_update_tool_buttons()
	)
	_fill_opts_box.add_child(_chk_grad_transp)

	# Контекстные параметры инструмента Фигуры
	_shape_opts_box = VBoxContainer.new()
	_shape_opts_box.add_theme_constant_override("separation", 4)
	_shape_opts_box.visible = false
	card_opts.add_child(_shape_opts_box)

	var shape_kind_hb := HBoxContainer.new()
	shape_kind_hb.add_theme_constant_override("separation", 4)
	_shape_opts_box.add_child(shape_kind_hb)

	_btn_shape_line = Button.new()
	_btn_shape_line.text = I18nScript.t("Line")
	_btn_shape_line.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_shape_line.focus_mode = FOCUS_NONE
	_btn_shape_line.pressed.connect(func(): _set_shape_kind(SHAPE_KIND.LINE))
	shape_kind_hb.add_child(_btn_shape_line)

	_btn_shape_rect = Button.new()
	_btn_shape_rect.text = I18nScript.t("Rect")
	_btn_shape_rect.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_shape_rect.focus_mode = FOCUS_NONE
	_btn_shape_rect.pressed.connect(func(): _set_shape_kind(SHAPE_KIND.RECT))
	shape_kind_hb.add_child(_btn_shape_rect)

	_btn_shape_circle = Button.new()
	_btn_shape_circle.text = I18nScript.t("Circle")
	_btn_shape_circle.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_shape_circle.focus_mode = FOCUS_NONE
	_btn_shape_circle.pressed.connect(func(): _set_shape_kind(SHAPE_KIND.CIRCLE))
	shape_kind_hb.add_child(_btn_shape_circle)

	_chk_shape_filled = CheckBox.new()
	_chk_shape_filled.text = I18nScript.t("Fill shape")
	_chk_shape_filled.focus_mode = FOCUS_NONE
	_chk_shape_filled.button_pressed = _shape_filled
	_chk_shape_filled.toggled.connect(func(on: bool):
		_shape_filled = on
	)
	_shape_opts_box.add_child(_chk_shape_filled)

	var lbl_shift_hint := Label.new()
	lbl_shift_hint.text = I18nScript.t("Shift: 15° snap or exact square")
	lbl_shift_hint.add_theme_font_size_override("font_size", 11)
	lbl_shift_hint.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	_shape_opts_box.add_child(lbl_shift_hint)

	_paint_brush_core_box = VBoxContainer.new()
	_paint_brush_core_box.add_theme_constant_override("separation", 5)
	card_opts.add_child(_paint_brush_core_box)

	var size_hb := HBoxContainer.new()
	size_hb.add_theme_constant_override("separation", 6)
	_paint_brush_core_box.add_child(size_hb)

	_lbl_brush_size = Label.new()
	_lbl_brush_size.text = I18nScript.t("Size: %d px") % _brush_size
	_lbl_brush_size.custom_minimum_size = Vector2(90.0, 0.0)
	_lbl_brush_size.add_theme_font_size_override("font_size", 12)
	size_hb.add_child(_lbl_brush_size)

	_slider_brush_size = HSlider.new()
	_slider_brush_size.min_value = 1
	_slider_brush_size.max_value = 48
	_slider_brush_size.step = 1
	_slider_brush_size.value = _brush_size
	_slider_brush_size.size_flags_horizontal = SIZE_EXPAND_FILL
	_slider_brush_size.size_flags_vertical = SIZE_SHRINK_CENTER
	_slider_brush_size.value_changed.connect(func(v: float):
		_set_brush_size(int(v))
	)
	size_hb.add_child(_slider_brush_size)

	_paint_shapes_hb = HBoxContainer.new()
	_paint_shapes_hb.add_theme_constant_override("separation", 4)
	_paint_brush_core_box.add_child(_paint_shapes_hb)
	_shape_btns.clear()
	var shape_defs = [
		{"s": BRUSH_SHAPE.SQUARE, "icon": "square_filled", "tip": I18nScript.t("Square brush")},
		{"s": BRUSH_SHAPE.CIRCLE, "icon": "circle_filled", "tip": I18nScript.t("Circle brush")},
		{"s": BRUSH_SHAPE.TRIANGLE, "icon": "triangle_up", "tip": I18nScript.t("Triangle brush")},
		{"s": BRUSH_SHAPE.DIAMOND, "icon": "diamond", "tip": I18nScript.t("Diamond brush")},
		{"s": BRUSH_SHAPE.LINE, "icon": "line", "tip": I18nScript.t("Line brush")},
	]
	for sd in shape_defs:
		var s_btn := Button.new()
		s_btn.text = ""
		s_btn.custom_minimum_size = Vector2(0.0, 28.0)
		s_btn.size_flags_horizontal = SIZE_EXPAND_FILL
		s_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UIIcons.set_button_icon(s_btn, sd["icon"], 15)
		s_btn.tooltip_text = sd["tip"]
		s_btn.focus_mode = FOCUS_NONE
		var cur_s: BRUSH_SHAPE = sd["s"]
		s_btn.pressed.connect(func(): _set_brush_shape(cur_s))
		_shape_btns[cur_s] = s_btn
		_paint_shapes_hb.add_child(s_btn)
	_update_shape_buttons()

	_btn_neon = Button.new()
	_btn_neon.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_neon.focus_mode = FOCUS_NONE
	UIIcons.set_button_icon(_btn_neon, "bolt", 14)
	_btn_neon.tooltip_text = I18nScript.t("Paint with glowing Neon paint (key N)")
	_btn_neon.pressed.connect(func(): _set_brush_neon(not _brush_neon))
	_paint_brush_core_box.add_child(_btn_neon)

	_picker_hint_lbl = Label.new()
	_picker_hint_lbl.text = I18nScript.t("Click on the object to pick a color from the surface.")
	_picker_hint_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_picker_hint_lbl.add_theme_font_size_override("font_size", 11)
	_picker_hint_lbl.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	_picker_hint_lbl.visible = false
	card_opts.add_child(_picker_hint_lbl)

	_paint_adv_section = _PainterUi.make_collapsible_section(_tab_paint_box, I18nScript.t("Advanced (Symmetry, Pattern, Edge)"), false)
	var adv_body: VBoxContainer = _paint_adv_section["body"]

	_btn_edge_mode = Button.new()
	_btn_edge_mode.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_edge_mode.focus_mode = FOCUS_NONE
	_btn_edge_mode.tooltip_text = I18nScript.t("Switch edge style: Smooth (soft edges) or Pixel-art (crisp squares)")
	_btn_edge_mode.pressed.connect(func(): _set_edge_smooth(not _paint_smooth))
	adv_body.add_child(_btn_edge_mode)

	var sym_hb := HBoxContainer.new()
	sym_hb.add_theme_constant_override("separation", 4)
	adv_body.add_child(sym_hb)

	var lbl_sym := Label.new()
	lbl_sym.text = I18nScript.t("Symmetry:")
	lbl_sym.tooltip_text = I18nScript.t("Mirrors strokes simultaneously on the opposite side of the object")
	lbl_sym.add_theme_font_size_override("font_size", 12)
	lbl_sym.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	sym_hb.add_child(lbl_sym)

	_btn_sym_x = Button.new()
	_btn_sym_x.text = "X"
	_btn_sym_x.tooltip_text = I18nScript.t("Mirror width (left ↔ right)")
	_btn_sym_x.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_sym_x.focus_mode = FOCUS_NONE
	_btn_sym_x.pressed.connect(func(): _set_symmetry(not _sym_x, _sym_y, _sym_z))
	sym_hb.add_child(_btn_sym_x)

	_btn_sym_y = Button.new()
	_btn_sym_y.text = "Y"
	_btn_sym_y.tooltip_text = I18nScript.t("Mirror height (top ↔ bottom)")
	_btn_sym_y.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_sym_y.focus_mode = FOCUS_NONE
	_btn_sym_y.pressed.connect(func(): _set_symmetry(_sym_x, not _sym_y, _sym_z))
	sym_hb.add_child(_btn_sym_y)

	_btn_sym_z = Button.new()
	_btn_sym_z.text = "Z"
	_btn_sym_z.tooltip_text = I18nScript.t("Mirror depth (front ↔ back)")
	_btn_sym_z.size_flags_horizontal = SIZE_EXPAND_FILL
	_btn_sym_z.focus_mode = FOCUS_NONE
	_btn_sym_z.pressed.connect(func(): _set_symmetry(_sym_x, _sym_y, not _sym_z))
	sym_hb.add_child(_btn_sym_z)

	_pattern_box = VBoxContainer.new()
	_pattern_box.add_theme_constant_override("separation", 4)
	adv_body.add_child(_pattern_box)

	var pat_row := HBoxContainer.new()
	pat_row.add_theme_constant_override("separation", 6)
	_pattern_box.add_child(pat_row)

	var lbl_pat := Label.new()
	lbl_pat.text = I18nScript.t("Brush pattern:")
	lbl_pat.tooltip_text = I18nScript.t("Brush can paint with a built-in pattern instead of solid color")
	lbl_pat.add_theme_font_size_override("font_size", 12)
	lbl_pat.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	pat_row.add_child(lbl_pat)

	_ob_pattern = OptionButton.new()
	_ob_pattern.size_flags_horizontal = SIZE_EXPAND_FILL
	_ob_pattern.focus_mode = FOCUS_NONE
	for pi in range(BRUSH_PATTERNS.size()):
		_ob_pattern.add_item(I18nScript.t(BRUSH_PATTERNS[pi]), pi)
	_ob_pattern.select(_brush_pattern)
	_ob_pattern.item_selected.connect(func(idx: int):
		_brush_pattern = idx
		if _pat_scale_row != null:
			_pat_scale_row.visible = (_brush_pattern != 0)
		_set_tool(TOOL.PEN)
	)
	pat_row.add_child(_ob_pattern)

	_pat_scale_row = HBoxContainer.new()
	_pat_scale_row.add_theme_constant_override("separation", 6)
	_pat_scale_row.visible = (_brush_pattern != 0)
	_pattern_box.add_child(_pat_scale_row)

	_lbl_pat_scale = Label.new()
	_lbl_pat_scale.text = I18nScript.t("Pattern scale: %dx") % _brush_pat_scale
	_lbl_pat_scale.tooltip_text = I18nScript.t("Brush pattern scale (larger or smaller cells)")
	_lbl_pat_scale.custom_minimum_size = Vector2(114.0, 0.0)
	_lbl_pat_scale.add_theme_font_size_override("font_size", 11)
	_lbl_pat_scale.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	_pat_scale_row.add_child(_lbl_pat_scale)

	_slider_pat_scale = HSlider.new()
	_slider_pat_scale.min_value = 1
	_slider_pat_scale.max_value = 8
	_slider_pat_scale.step = 1
	_slider_pat_scale.value = _brush_pat_scale
	_slider_pat_scale.size_flags_horizontal = SIZE_EXPAND_FILL
	_slider_pat_scale.size_flags_vertical = SIZE_SHRINK_CENTER
	_slider_pat_scale.value_changed.connect(func(v: float):
		_brush_pat_scale = int(v)
		if _lbl_pat_scale != null:
			_lbl_pat_scale.text = I18nScript.t("Pattern scale: %dx") % _brush_pat_scale
	)
	_pat_scale_row.add_child(_slider_pat_scale)

	var card_color := _PainterUi.make_card(_tab_paint_box, I18nScript.t("COLOR & PALETTE"), true)

	var active_hb := HBoxContainer.new()
	active_hb.add_theme_constant_override("separation", 6)
	card_color.add_child(active_hb)

	_active_color_rect = ColorRect.new()
	_active_color_rect.color = _current_color
	_active_color_rect.custom_minimum_size = Vector2(34.0, 28.0)
	active_hb.add_child(_active_color_rect)

	_c_pick_btn = ColorPickerButton.new()
	_c_pick_btn.text = I18nScript.t("Pick")
	UIIcons.set_button_icon(_c_pick_btn, "palette", 14)
	_c_pick_btn.edit_alpha = false
	_c_pick_btn.color = _current_color
	_c_pick_btn.focus_mode = FOCUS_NONE
	_c_pick_btn.custom_minimum_size = Vector2(84.0, 28.0)
	_c_pick_btn.tooltip_text = I18nScript.t("Open simple color canvas")
	_PainterUi.configure_simple_color_picker(_c_pick_btn)
	_c_pick_btn.color_changed.connect(func(c: Color):
		_select_color(c)
	)
	active_hb.add_child(_c_pick_btn)

	_hex_edit = LineEdit.new()
	_hex_edit.text = "#" + _current_color.to_html(false).to_upper()
	_hex_edit.placeholder_text = "#RRGGBB"
	_hex_edit.size_flags_horizontal = SIZE_EXPAND_FILL
	_hex_edit.custom_minimum_size = Vector2(0.0, 28.0)
	_hex_edit.tooltip_text = I18nScript.t("HEX color code (e.g. #C8FF1A) + Enter")
	var apply_hex := func(txt: String) -> void:
		var cleaned := txt.strip_edges().trim_prefix("#")
		if (cleaned.length() == 6 or cleaned.length() == 8) and Color.html_is_valid(cleaned):
			var c_new := Color.html("#" + cleaned)
			c_new.a = 1.0
			_select_color(c_new, true)
		elif _hex_edit != null:
			_hex_edit.text = "#" + _current_color.to_html(false).to_upper()
	_hex_edit.text_submitted.connect(func(t: String):
		apply_hex.call(t)
		_hex_edit.release_focus()
	)
	_hex_edit.focus_exited.connect(func(): apply_hex.call(_hex_edit.text))
	active_hb.add_child(_hex_edit)

	var rec_hb := HBoxContainer.new()
	rec_hb.add_theme_constant_override("separation", 4)
	card_color.add_child(rec_hb)
	var lbl_rec := Label.new()
	lbl_rec.text = I18nScript.t("Recent:", &"paint_recent")
	lbl_rec.add_theme_font_size_override("font_size", 11)
	lbl_rec.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	rec_hb.add_child(lbl_rec)

	_recent_colors_hb = HBoxContainer.new()
	_recent_colors_hb.size_flags_horizontal = SIZE_EXPAND_FILL
	_recent_colors_hb.add_theme_constant_override("separation", 3)
	rec_hb.add_child(_recent_colors_hb)
	_refresh_recent_colors_ui()

	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	card_color.add_child(grid)

	var palette: Array[Color] = [
		Color.WHITE, Color(0.75, 0.75, 0.75), Color(0.45, 0.45, 0.45), Color(0.15, 0.15, 0.15), Color.BLACK, Color("#C8FF1A"),
		Color(0.95, 0.15, 0.15), Color(0.75, 0.05, 0.2), Color(0.98, 0.45, 0.1), Color(0.98, 0.85, 0.05), Color(0.15, 0.75, 0.15), Color(0.05, 0.45, 0.15),
		Color(0.1, 0.85, 0.85), Color(0.15, 0.6, 0.95), Color(0.15, 0.3, 0.95), Color(0.05, 0.1, 0.6), Color(0.65, 0.15, 0.85), Color(0.85, 0.2, 0.65),
		Color(0.95, 0.5, 0.75), Color(0.95, 0.75, 0.6), Color(0.55, 0.3, 0.15), Color(0.35, 0.18, 0.08), Color(0.8, 0.7, 0.55), Color(0.15, 0.85, 0.65)
	]

	_palette_btns.clear()
	for col in palette:
		var cbtn := Button.new()
		cbtn.custom_minimum_size = Vector2(0.0, 24.0)
		cbtn.size_flags_horizontal = SIZE_EXPAND_FILL
		cbtn.focus_mode = FOCUS_NONE
		var sb := _PainterUi.make_btn_sb(col, Color(1.0, 1.0, 1.0, 0.38) if col.v < 0.5 else Color(0.0, 0.0, 0.0, 0.38), 3.0, 0.0, 0.0, 1.0)
		cbtn.add_theme_stylebox_override("normal", sb)
		cbtn.add_theme_stylebox_override("hover", sb)
		cbtn.add_theme_stylebox_override("pressed", sb)
		cbtn.pressed.connect(func():
			_select_color(col, true)
		)
		grid.add_child(cbtn)
		_palette_btns.append(cbtn)

	var card_act := _PainterUi.make_card(_tab_paint_box)

	var photo_hb := HBoxContainer.new()
	photo_hb.add_theme_constant_override("separation", 4)
	card_act.add_child(photo_hb)

	var btn_load_img := Button.new()
	btn_load_img.text = I18nScript.t("Apply photo")
	UIIcons.set_button_icon(btn_load_img, "image", 15)
	btn_load_img.tooltip_text = I18nScript.t("Load a photo from PC and apply directly to the object's paint layer")
	btn_load_img.size_flags_horizontal = SIZE_EXPAND_FILL
	btn_load_img.focus_mode = FOCUS_NONE
	btn_load_img.custom_minimum_size = Vector2(0.0, 30.0)
	btn_load_img.pressed.connect(_open_image_dialog)
	photo_hb.add_child(btn_load_img)

	var btn_clear := Button.new()
	btn_clear.text = I18nScript.t("Clear paint")
	UIIcons.set_button_icon(btn_clear, "trash", 14)
	btn_clear.focus_mode = FOCUS_NONE
	_PainterUi.style_action_btn(btn_clear, "danger")
	btn_clear.pressed.connect(_clear_texture)
	card_act.add_child(btn_clear)


func _select_color(c: Color, record_recent: bool = false) -> void:
	_current_color = c
	if _active_color_rect:
		_active_color_rect.color = c
	if _hex_edit and not _hex_edit.has_focus():
		_hex_edit.text = "#" + c.to_html(false).to_upper()
	if _c_pick_btn:
		_c_pick_btn.color = c
	if record_recent:
		_push_recent_color(c)
	if _current_tool == TOOL.ERASER or _current_tool == TOOL.PICKER:
		_set_tool(TOOL.PEN)


func _push_recent_color(c: Color) -> void:
	var c_norm := Color(c.r, c.g, c.b, 1.0)
	for i in range(_recent_colors.size() - 1, -1, -1):
		if _recent_colors[i].is_equal_approx(c_norm):
			_recent_colors.remove_at(i)
	_recent_colors.insert(0, c_norm)
	while _recent_colors.size() > 8:
		_recent_colors.pop_back()
	_refresh_recent_colors_ui()


func _refresh_recent_colors_ui() -> void:
	if _recent_colors_hb == null:
		return
	_clear_container_children(_recent_colors_hb)
	for col in _recent_colors:
		var rb := Button.new()
		rb.custom_minimum_size = Vector2(20.0, 20.0)
		rb.size_flags_horizontal = SIZE_EXPAND_FILL
		rb.focus_mode = FOCUS_NONE
		var sb := _PainterUi.make_btn_sb(col, Color(1.0, 1.0, 1.0, 0.35) if col.v < 0.5 else Color(0.0, 0.0, 0.0, 0.35), 3.0, 0.0, 0.0, 1.0)
		rb.add_theme_stylebox_override("normal", sb)
		rb.add_theme_stylebox_override("hover", sb)
		rb.add_theme_stylebox_override("pressed", sb)
		rb.pressed.connect(func():
			_select_color(col)
		)
		_recent_colors_hb.add_child(rb)


func _set_active_tab(tab: int) -> void:
	if _decal_mode_active:
		_finish_decal_edit()
	elif _overlay_active:
		_cancel_overlay()
	_active_tab = clampi(tab, STUDIO_TAB.BASE, STUDIO_TAB.DECALS)
	_sync_left_panel_mode()
	if _active_tab == STUDIO_TAB.BASE:
		_sync_base_ui_from_active_target()
		_refresh_base_tex_grid()
	elif _active_tab == STUDIO_TAB.DECALS:
		_refresh_stickers_drawer()
	_update_context_hint()


func _sync_left_panel_mode() -> void:
	var ov_box := _overlay_panel
	var dec_box := _decal_panel_refs.get("panel") as Control
	var is_dec := _decal_mode_active
	var is_ov := _overlay_active and not _decal_mode_active
	if _tab_base_box != null:
		_tab_base_box.visible = (not is_dec and not is_ov and _active_tab == STUDIO_TAB.BASE)
	if _tab_paint_box != null:
		_tab_paint_box.visible = (not is_dec and not is_ov and _active_tab == STUDIO_TAB.PAINT)
	if _tab_decals_box != null:
		_tab_decals_box.visible = (not is_dec and not is_ov and _active_tab == STUDIO_TAB.DECALS)
	if dec_box != null:
		dec_box.visible = is_dec
	if ov_box != null:
		ov_box.visible = is_ov
	_PainterUi.style_tab_btn(_btn_tab_base, not is_dec and not is_ov and _active_tab == STUDIO_TAB.BASE)
	_PainterUi.style_tab_btn(_btn_tab_paint, (not is_dec and not is_ov and _active_tab == STUDIO_TAB.PAINT) or (is_ov and _overlay_is_text))
	_PainterUi.style_tab_btn(_btn_tab_decals, is_dec or (not is_ov and _active_tab == STUDIO_TAB.DECALS))
	_update_context_hint()


func _update_context_hint() -> void:
	if _lbl_hint == null:
		return
	if _decal_mode_active:
		_lbl_hint.text = I18nScript.t("Drag along the wall or frame handles • Shift: 15° snap • Alt+Wheel: scale • Ctrl+Wheel: angle • Esc: done")
	elif _overlay_active and _overlay_is_text:
		_lbl_hint.text = I18nScript.t("Drag text on the object or frame handles • Click 3D to unfocus input • Alt+Wheel: scale • Esc: cancel")
	elif _overlay_active:
		_lbl_hint.text = I18nScript.t("Drag photo on the object or frame handles • T: tile • Alt+Wheel: scale • Ctrl+Wheel: angle • Esc: cancel")
	elif _active_tab == STUDIO_TAB.BASE:
		_lbl_hint.text = I18nScript.t("Select a material on the left — paint on top is preserved • RMB (or R+LMB): orbit • MMB / Ctrl+LMB: pan • Wheel: zoom")
	elif _active_tab == STUDIO_TAB.DECALS:
		_lbl_hint.text = I18nScript.t("Click a sticker on the left or upload a photo to place on the object • RMB: orbit • MMB / Ctrl+LMB: pan • Wheel: zoom")
	else:
		_lbl_hint.text = I18nScript.t("LMB: paint • RMB (or R+LMB): orbit • MMB / Ctrl+LMB: pan • Alt+Wheel: brush size • Wheel: zoom • Ctrl+Z/Y: undo/redo")


func _cycle_light_preset() -> void:
	_light_preset = (_light_preset + 1) % LIGHT_PRESETS.size()
	_apply_light_preset(_light_preset)


func _apply_light_preset(preset_idx: int) -> void:
	_light_preset = clampi(preset_idx, 0, LIGHT_PRESETS.size() - 1)
	if _btn_light_preset != null:
		_btn_light_preset.text = I18nScript.t("Light: %s") % I18nScript.t(LIGHT_PRESETS[_light_preset])
	if _vp_env != null:
		if _light_preset == 1:
			_vp_env.background_color = Color("#242832")
			_vp_env.ambient_light_energy = 1.15
		elif _light_preset == 2:
			_vp_env.background_color = Color("#07080C")
			_vp_env.ambient_light_energy = 0.25
		else:
			_vp_env.background_color = Color("#14151A")
			_vp_env.ambient_light_energy = 0.85
	if _vp_light1 != null:
		_vp_light1.light_energy = 0.72 if _light_preset == 1 else (0.14 if _light_preset == 2 else 0.48)
	if _vp_light2 != null:
		_vp_light2.light_energy = 0.42 if _light_preset == 1 else (0.08 if _light_preset == 2 else 0.28)


func _show_toast(msg: String, duration_s: float = 2.6) -> void:
	if _toast_panel == null or _toast_lbl == null:
		return
	_toast_seq += 1
	var my_seq := _toast_seq
	_toast_lbl.text = msg
	_toast_panel.visible = true
	if is_inside_tree():
		var tw := create_tween()
		tw.tween_interval(duration_s)
		tw.tween_callback(func():
			if is_instance_valid(_toast_panel) and _toast_seq == my_seq:
				_toast_panel.visible = false
		)


func _update_history_buttons() -> void:
	var u_cnt := _multi_undo_stack.size()
	var r_cnt := _multi_redo_stack.size()
	if _btn_undo != null:
		_btn_undo.text = I18nScript.t("Undo (%d)") % u_cnt if u_cnt > 0 else I18nScript.t("Undo", &"paint_undo")
		_btn_undo.disabled = (u_cnt == 0) and not _overlay_active and not _shape_dragging
	if _btn_redo != null:
		_btn_redo.text = I18nScript.t("Redo (%d)") % r_cnt if r_cnt > 0 else I18nScript.t("Redo")
		_btn_redo.disabled = (r_cnt == 0) or _overlay_active or _shape_dragging


func _update_arena_weight_indicator(recalc_modified_paint: bool = false) -> void:
	if _lbl_arena_weight == null:
		return
	var snap_tex: Dictionary = {}
	if _map_data_ref is Dictionary and _map_data_ref.get("textures") is Dictionary:
		snap_tex = (_map_data_ref["textures"] as Dictionary).duplicate(false)
	for tk in _added_base_textures:
		snap_tex[tk] = _added_base_textures[tk]
	for tk in _added_sticker_textures:
		snap_tex[tk] = _added_sticker_textures[tk]
	var snap_objs: Array = _map_data_ref.get("objects", []) if (_map_data_ref is Dictionary and _map_data_ref.get("objects") is Array) else []
	var snap_parts: Dictionary = _map_data_ref.get("parts", {}) if (_map_data_ref is Dictionary and _map_data_ref.get("parts") is Dictionary) else {}
	var budget := _IO.calc_media_budget({
		"textures": snap_tex,
		"objects": snap_objs,
		"parts": snap_parts,
		"decals": _working_decals,
	})
	var paint_delta: int = 0
	for td in _targets:
		if not bool(td.get("modified", false)):
			continue
		if recalc_modified_paint and bool(td.get("_bytes_dirty", false)):
			var cur_b: int = 0
			var im := td.get("img") as Image
			if im != null and not im.is_empty():
				var enc := _IO.encode_paint_image(im, str(td.get("paint_filter", "linear")))
				cur_b += _IO._b64_decoded_byte_size(str(enc.get("b64", "")))
			var gim := td.get("glow_img") as Image
			if gim != null and bool(td.get("has_neon", false)):
				var gb64 := _IO.encode_paint_glow_image(gim)
				cur_b += _IO._b64_decoded_byte_size(gb64)
			td["_cur_paint_bytes"] = cur_b
			td["_bytes_dirty"] = false
		if td.has("_cur_paint_bytes"):
			paint_delta += int(td["_cur_paint_bytes"]) - int(td.get("_orig_paint_bytes", 0))
	var total_bytes: int = maxi(0, int(budget.get("total_bytes", 0)) + paint_delta)
	var total_mb: float = float(total_bytes) / 1048576.0
	var d_cnt: int = _working_decals.size()
	var d_lim: int = int(budget.get("decals_limit", _IO.MAX_MAP_DECALS))
	_lbl_arena_weight.text = I18nScript.t("Arena weight: %.1f / %.0f MB • Decals: %d / %d") % [total_mb, float(budget.get("budget_mb", _IO.MEDIA_BUDGET_MB)), d_cnt, d_lim]
	var status: String = str(budget.get("status", "ok"))
	if total_bytes > _IO.MEDIA_BUDGET_BYTES or d_cnt > d_lim:
		status = "over"
	elif float(total_bytes) / float(_IO.MEDIA_BUDGET_BYTES) >= 0.75 or d_cnt >= 48:
		status = "warn"
	if status == "over":
		_lbl_arena_weight.add_theme_color_override("font_color", _UITokens.STATE_DANGER)
	elif status == "warn":
		_lbl_arena_weight.add_theme_color_override("font_color", Color("#FFC857"))
	else:
		_lbl_arena_weight.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
	if _budget_pill != null:
		var tex_mb := float(int(budget.get("textures_bytes", 0))) / 1048576.0
		var pnt_mb := float(maxi(0, int(budget.get("paint_bytes", 0)) + paint_delta)) / 1048576.0
		_budget_pill.tooltip_text = I18nScript.t("Arena budget (target ≤ %.0f MB for fast network transfer):\n• Materials & stickers: %.2f MB\n• Object paint: %.2f MB\n• Live decals: %d / %d") % [float(budget.get("budget_mb", _IO.MEDIA_BUDGET_MB)), tex_mb, pnt_mb, d_cnt, d_lim]


func _rebuild_object_switcher() -> void:
	if _obj_list_panel == null or _obj_list_hb == null:
		return
	_clear_container_children(_obj_list_hb)
	if _targets.size() <= 1:
		_obj_list_panel.visible = false
		return
	_obj_list_panel.visible = true
	for i in range(_targets.size()):
		var td: Dictionary = _targets[i]
		var ty := str(td.get("type", "block"))
		var obj_btn := Button.new()
		obj_btn.text = "%d. %s" % [i + 1, ty.capitalize()]
		obj_btn.focus_mode = FOCUS_NONE
		obj_btn.custom_minimum_size = Vector2(0.0, 24.0)
		var target_i := i
		obj_btn.pressed.connect(func(): _activate_target(target_i))
		_PainterUi.style_toggle_btn(obj_btn, i == _active_target_idx, _UITokens.ACCENT_PRIMARY)
		_obj_list_hb.add_child(obj_btn)


func _update_object_switcher_selection() -> void:
	if _obj_list_hb == null or _targets.size() <= 1:
		return
	for i in range(_obj_list_hb.get_child_count()):
		var b := _obj_list_hb.get_child(i) as Button
		if b != null:
			_PainterUi.style_toggle_btn(b, i == _active_target_idx, _UITokens.ACCENT_PRIMARY)


func _find_base_tex_rec(tid: String) -> Dictionary:
	if tid.is_empty():
		return {}
	if _added_base_textures.has(tid):
		return _added_base_textures[tid] as Dictionary
	if _map_data_ref is Dictionary and _map_data_ref.get("textures") is Dictionary:
		var mt := _map_data_ref["textures"] as Dictionary
		if mt.has(tid) and mt[tid] is Dictionary:
			return mt[tid] as Dictionary
	var lib_rec := _TextureLib.get_tex_rec(tid)
	if not lib_rec.is_empty():
		return lib_rec
	return _TextureStore.load_texture(tid)


func _apply_base_params_to_target(td: Dictionary) -> void:
	var smat := td.get("prev_mat") as ShaderMaterial
	if smat == null:
		return
	var tid: String = str(td.get("base_tex_id", ""))
	var b_col: Color = td.get("base_color", Color(0.72, 0.72, 0.74, 1.0))
	var base_img_tex: ImageTexture = _TextureLib.get_image_texture(tid) if not tid.is_empty() else null
	var use_base_tex: bool = base_img_tex != null
	smat.set_shader_parameter("use_base_tex", use_base_tex)
	if use_base_tex:
		smat.set_shader_parameter("base_tex", base_img_tex)
		var l_tint: Color = b_col if bool(td.get("base_tex_tint", false)) else Color(1.0, 1.0, 1.0, b_col.a)
		smat.set_shader_parameter("base_tint", l_tint)
		smat.set_shader_parameter("base_uv_scale", clampf(float(td.get("base_tex_scale", _TextureLib.DEFAULT_UV_SCALE)), 0.05, 10.0))
		var b_rot: float = fposmod(float(td.get("base_tex_rot", 0.0)), 360.0)
		if b_rot >= 359.99 or b_rot < 0.01:
			b_rot = 0.0
		smat.set_shader_parameter("base_uv_rot", b_rot)
		smat.set_shader_parameter("use_anti_pattern", bool(td.get("base_tex_random", true)))
	else:
		smat.set_shader_parameter("base_tint", b_col)
		smat.set_shader_parameter("use_anti_pattern", false)
	var gloss_on := bool(td.get("base_gloss", false))
	smat.set_shader_parameter("roughness_val", 0.12 if gloss_on else 0.82)
	smat.set_shader_parameter("metallic_val", 0.15 if gloss_on else 0.0)
	smat.set_shader_parameter("base_specular", 0.85 if gloss_on else 0.5)
	smat.set_shader_parameter("paint_roughness", 0.16 if gloss_on else 0.88)
	smat.set_shader_parameter("paint_specular", 0.75 if gloss_on else 0.12)


func _apply_base_prop_to_targets(key: String, val: Variant) -> void:
	for td in _targets:
		td[key] = val
		td["base_modified"] = true
		_apply_base_params_to_target(td)


func _apply_base_color_to_targets(c: Color) -> void:
	_base_color = c
	for td in _targets:
		td["base_color"] = c
		td["base_modified"] = true
		_apply_base_params_to_target(td)


func _apply_base_texture_id(tid: String) -> void:
	var clean_id := tid.strip_edges().to_lower()
	if not clean_id.is_empty():
		var rec := _find_base_tex_rec(clean_id)
		if rec.is_empty():
			_show_toast(I18nScript.t("Material not found in library"))
			return
		var cln := _TextureLib.clean_rec(rec)
		if not cln.is_empty():
			if not (_map_data_ref is Dictionary and _map_data_ref.get("textures") is Dictionary and (_map_data_ref["textures"] as Dictionary).has(clean_id)):
				_added_base_textures[clean_id] = cln
			var cur_t := _TextureLib.get_textures()
			if not cur_t.has(clean_id):
				var tcopy := cur_t.duplicate(false)
				tcopy[clean_id] = cln
				_TextureLib.set_textures(tcopy)
	for td in _targets:
		td["base_tex_id"] = clean_id
		td["base_modified"] = true
		_apply_base_params_to_target(td)
	_sync_base_ui_from_active_target()
	_refresh_base_tex_grid()
	_update_arena_weight_indicator(false)


func _import_base_texture_from_file(path: String) -> void:
	var disp := path.get_file().get_basename()
	var res := _TextureStore.import_image(path, disp, "", _TextureLib.DEFAULT_IMPORT_DIM, true, true)
	if not bool(res.get("ok", false)):
		_show_message(I18nScript.t(str(res.get("err", "Failed to import material."))))
		return
	var rec := res.get("rec", {}) as Dictionary
	var tid := str(res.get("id", rec.get("id", "")))
	if tid.is_empty() or rec.is_empty():
		return
	var cln := _TextureLib.clean_rec(rec)
	if not cln.is_empty():
		_added_base_textures[tid] = cln
		var cur_t := _TextureLib.get_textures().duplicate(false)
		cur_t[tid] = cln
		_TextureLib.set_textures(cur_t)
	_apply_base_texture_id(tid)
	_show_toast(I18nScript.t("Material \"%s\" added to library") % disp)


func _save_active_base_to_store() -> void:
	if _active_target_idx < 0 or _active_target_idx >= _targets.size():
		return
	var tid := str(_targets[_active_target_idx].get("base_tex_id", ""))
	if tid.is_empty():
		return
	var rec := _find_base_tex_rec(tid)
	if rec.is_empty():
		_show_toast(I18nScript.t("Failed to read material data"))
		return
	var saved_id := _TextureStore.install_rec(rec)
	if saved_id.is_empty():
		_show_toast(I18nScript.t("Failed to save to library"))
		return
	_sync_base_ui_from_active_target()
	_refresh_base_tex_grid()
	_show_toast(I18nScript.t("Material \"%s\" saved to library") % str(rec.get("name", tid)))


func _sync_base_ui_from_active_target() -> void:
	if _active_target_idx < 0 or _active_target_idx >= _targets.size():
		return
	var td := _targets[_active_target_idx]
	_base_ui_syncing = true
	var tid := str(td.get("base_tex_id", ""))
	var rec := _find_base_tex_rec(tid) if not tid.is_empty() else {}
	if _base_cur_name != null:
		_base_cur_name.text = str(rec.get("name", tid)) if not rec.is_empty() else I18nScript.t("Solid color")
	if _base_cur_meta != null:
		if not rec.is_empty():
			_base_cur_meta.text = I18nScript.t("%dx%d • Code: %s") % [int(rec.get("w", 0)), int(rec.get("h", 0)), _TextureLib.get_tex_code(rec)]
		else:
			_base_cur_meta.text = I18nScript.t("No base texture")
	if _base_cur_preview != null:
		if not rec.is_empty():
			var ctex := _TextureSpherePreview.get_cached(rec)
			_base_cur_preview.texture = ctex
			if ctex == null:
				_TextureSpherePreview.request_preview(self, rec, func(ptex: ImageTexture):
					if is_instance_valid(_base_cur_preview):
						_base_cur_preview.texture = ptex
				)
		else:
			_base_cur_preview.texture = null
	if _btn_base_clear != null:
		_btn_base_clear.disabled = tid.is_empty()
	if _btn_save_to_lib != null:
		var in_store := false if tid.is_empty() else not _TextureStore.load_texture(tid).is_empty()
		_btn_save_to_lib.disabled = tid.is_empty() or in_store
		_btn_save_to_lib.text = I18nScript.t("In library") if in_store else I18nScript.t("To library")
	if _base_tex_opts_box != null:
		_base_tex_opts_box.visible = not tid.is_empty()
	if _chk_gloss != null:
		_chk_gloss.set_pressed_no_signal(bool(td.get("base_gloss", false)))
	if _chk_base_tint != null:
		_chk_base_tint.set_pressed_no_signal(bool(td.get("base_tex_tint", false)))
		_chk_base_tint.disabled = tid.is_empty()
	if _chk_base_random != null:
		_chk_base_random.set_pressed_no_signal(bool(td.get("base_tex_random", true)))
		_chk_base_random.disabled = tid.is_empty()
	if _slider_base_scale != null:
		_PainterUi.set_slider_silent(_slider_base_scale, float(td.get("base_tex_scale", _TextureLib.DEFAULT_UV_SCALE)))
		_slider_base_scale.editable = not tid.is_empty()
	if _slider_base_rot != null:
		_PainterUi.set_slider_silent(_slider_base_rot, float(td.get("base_tex_rot", 0.0)))
		_slider_base_rot.editable = not tid.is_empty()
	if _base_color_picker != null:
		_base_color_picker.color = td.get("base_color", Color.WHITE)
	_base_ui_syncing = false


func _refresh_base_tex_grid() -> void:
	if _base_tex_grid == null:
		return
	_clear_container_children(_base_tex_grid)
	var by_id := {}
	for raw_it in _TextureStore.list():
		if raw_it is Dictionary:
			var it := raw_it as Dictionary
			if str(it.get("kind", "")) == "sticker":
				continue
			var tid := str(it.get("id", ""))
			if not tid.is_empty():
				by_id[tid] = it
	if _map_data_ref is Dictionary and _map_data_ref.get("textures") is Dictionary:
		var mtex := _map_data_ref["textures"] as Dictionary
		for tk in mtex:
			var rec = mtex[tk]
			if rec is Dictionary and str((rec as Dictionary).get("kind", "")) != "sticker":
				var id_m := str((rec as Dictionary).get("id", tk))
				if not by_id.has(id_m):
					by_id[id_m] = rec
	for tk2 in _added_base_textures:
		var rec2 = _added_base_textures[tk2]
		if rec2 is Dictionary and str((rec2 as Dictionary).get("kind", "")) != "sticker":
			var id_a := str((rec2 as Dictionary).get("id", tk2))
			by_id[id_a] = rec2

	var active_tid := str(_targets[_active_target_idx].get("base_tex_id", "")) if (_active_target_idx >= 0 and _active_target_idx < _targets.size()) else ""
	var q := _base_search.text.strip_edges().to_lower() if _base_search != null else ""
	var shown := 0
	for raw_tid in by_id:
		var tid: String = str(raw_tid)
		var it: Dictionary = by_id[tid]
		var tname := str(it.get("name", I18nScript.t("Material")))
		var tcode := _TextureLib.get_tex_code(it)
		if not q.is_empty():
			var hay: String = (tname + " " + tcode + " " + tid).to_lower()
			if hay.find(q) < 0:
				continue
		shown += 1
		var is_cur: bool = (tid == active_tid)
		var card_btn := Button.new()
		card_btn.custom_minimum_size = Vector2(88.0, 90.0)
		card_btn.focus_mode = FOCUS_NONE
		card_btn.tooltip_text = I18nScript.t("%s\nCode: %s") % [tname, tcode]
		_PainterUi.style_toggle_btn(card_btn, is_cur, _UITokens.ACCENT_PRIMARY)
		var cap_tid: String = tid
		card_btn.pressed.connect(func(): _apply_base_texture_id(cap_tid))

		var cvb := VBoxContainer.new()
		cvb.set_anchors_preset(PRESET_FULL_RECT)
		cvb.offset_left = 4.0
		cvb.offset_right = -4.0
		cvb.offset_top = 4.0
		cvb.offset_bottom = -4.0
		cvb.mouse_filter = MOUSE_FILTER_IGNORE
		cvb.add_theme_constant_override("separation", 2)
		card_btn.add_child(cvb)

		var sp_rect := TextureRect.new()
		sp_rect.custom_minimum_size = Vector2(54.0, 54.0)
		sp_rect.size_flags_horizontal = SIZE_SHRINK_CENTER
		sp_rect.size_flags_vertical = SIZE_EXPAND_FILL
		sp_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sp_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sp_rect.mouse_filter = MOUSE_FILTER_IGNORE
		cvb.add_child(sp_rect)

		var ctex := _TextureSpherePreview.get_cached(it)
		if ctex != null:
			sp_rect.texture = ctex
		else:
			var full_rec := _find_base_tex_rec(tid)
			if not full_rec.is_empty():
				_TextureSpherePreview.request_preview(self, full_rec, func(ptex: ImageTexture):
					if is_instance_valid(sp_rect):
						sp_rect.texture = ptex
				)

		var lbl_nm := Label.new()
		lbl_nm.text = tname
		lbl_nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_nm.clip_text = true
		lbl_nm.add_theme_font_size_override("font_size", 10)
		lbl_nm.mouse_filter = MOUSE_FILTER_IGNORE
		cvb.add_child(lbl_nm)

		_base_tex_grid.add_child(card_btn)

	if shown == 0:
		var empty_lbl := Label.new()
		empty_lbl.text = I18nScript.t("No materials") if q.is_empty() else I18nScript.t("Nothing found")
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.add_theme_color_override("font_color", _UITokens.TEXT_SECONDARY)
		_base_tex_grid.add_child(empty_lbl)


func _populate_baked_template_image(img: Image, final_mesh: Mesh, texel_map: Dictionary, o: Dictionary, s_vec: Vector3) -> void:
	if img == null or texel_map.is_empty():
		return
	var coords: PackedInt32Array = texel_map.get("coords", PackedInt32Array())
	var tri_arr: PackedInt32Array = texel_map.get("tri", PackedInt32Array())
	var pos_arr: PackedVector3Array = texel_map.get("pos", PackedVector3Array())
	var nrm_arr: PackedVector3Array = texel_map.get("nrm", PackedVector3Array())
	var n_texels := int(coords.size() / 2)
	if n_texels == 0:
		return

	if final_mesh is ArrayMesh and (final_mesh as ArrayMesh).get_surface_count() > 0:
		var arr := (final_mesh as ArrayMesh).surface_get_arrays(0)
		if arr.size() > Mesh.ARRAY_COLOR and arr[Mesh.ARRAY_COLOR] is PackedColorArray:
			var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
			for k in range(n_texels):
				if k < tri_arr.size():
					var t: int = tri_arr[k]
					if t >= 0 and t * 3 < cols.size():
						var c: Color = cols[t * 3]
						if c.a > 0.01:
							img.set_pixel(coords[k * 2], coords[k * 2 + 1], c)

	var parts: Array = o.get("parts", [])
	for part in parts:
		if not (part is Dictionary):
			continue
		var p_b64: String = _IO.get_paint_b64(part as Dictionary)
		if p_b64.is_empty():
			continue
		var buf := Marshalls.base64_to_raw(p_b64)
		if buf.is_empty():
			continue
		var p_img := _IO.decode_paint_image_bytes(buf)
		if p_img == null:
			continue

		var p_type := str(part.get("type", "block"))
		var p_scale: Vector3 = _IO.vec3(part.get("scale"), Vector3.ONE)
		var p_box_sz: Vector3 = get_box_size(p_type, p_scale)
		var p_pv := int(part.get("paint_v", 2))
		var p_pad := _MeshUnwrap.box_pad_for_paint_v(p_pv)
		var p_smart := p_pv >= 4
		var p_max_d := int(part.get("paint_max_dim", calc_smart_canvas_max_dim(p_box_sz))) if p_smart else _MeshUnwrap.ATLAS_MAX_SIZE
		var p_layout := calc_uniform_box_layout(p_box_sz, p_pad, p_max_d, p_smart)
		var p_xf := Transform3D(Basis.from_scale(s_vec), Vector3.ZERO) * Transform3D(Basis.from_euler(_IO.vec3(part.get("rot"), Vector3.ZERO) * (PI / 180.0)), _IO.vec3(part.get("pos"), Vector3.ZERO)) * Transform3D(Basis.from_scale(p_scale), Vector3.ZERO)
		var p_inv := p_xf.affine_inverse()
		var p_half := p_box_sz * 0.5

		for k in range(n_texels):
			if k >= pos_arr.size():
				break
			var lp := p_inv * pos_arr[k]
			if absf(lp.x) <= p_half.x + 0.05 and absf(lp.y) <= p_half.y + 0.05 and absf(lp.z) <= p_half.z + 0.05:
				var ln := (p_inv.basis * nrm_arr[k]).normalized() if k < nrm_arr.size() else Vector3.UP
				var face_idx := -1
				if absf(ln.y) > 0.7:
					face_idx = 0 if ln.y > 0 else 1
				elif absf(ln.z) > 0.7:
					face_idx = 2 if ln.z > 0 else 3
				elif absf(ln.x) > 0.7:
					face_idx = 4 if ln.x > 0 else 5

				if face_idx >= 0 and p_layout.has("rects") and face_idx < (p_layout["rects"] as Array).size():
					var rect: Rect2i = p_layout["rects"][face_idx]
					var u := 0.5
					var v := 0.5
					match face_idx:
						0:
							u = clampf((lp.x / p_box_sz.x) + 0.5, 0.0, 1.0)
							v = clampf((lp.z / p_box_sz.z) + 0.5, 0.0, 1.0)
						1:
							u = clampf((lp.x / p_box_sz.x) + 0.5, 0.0, 1.0)
							v = clampf(1.0 - ((lp.z / p_box_sz.z) + 0.5), 0.0, 1.0)
						2:
							u = clampf((lp.x / p_box_sz.x) + 0.5, 0.0, 1.0)
							v = clampf(1.0 - ((lp.y / p_box_sz.y) + 0.5), 0.0, 1.0)
						3:
							u = clampf(1.0 - ((lp.x / p_box_sz.x) + 0.5), 0.0, 1.0)
							v = clampf(1.0 - ((lp.y / p_box_sz.y) + 0.5), 0.0, 1.0)
						4:
							u = clampf(1.0 - ((lp.z / p_box_sz.z) + 0.5), 0.0, 1.0)
							v = clampf(1.0 - ((lp.y / p_box_sz.y) + 0.5), 0.0, 1.0)
						5:
							u = clampf((lp.z / p_box_sz.z) + 0.5, 0.0, 1.0)
							v = clampf(1.0 - ((lp.y / p_box_sz.y) + 0.5), 0.0, 1.0)
					var smp_x := clampi(rect.position.x + int(u * float(rect.size.x - 1)), 0, p_img.get_width() - 1)
					var smp_y := clampi(rect.position.y + int(v * float(rect.size.y - 1)), 0, p_img.get_height() - 1)
					var pc := p_img.get_pixel(smp_x, smp_y)
					if pc.a > 0.01:
						img.set_pixel(coords[k * 2], coords[k * 2 + 1], pc)


func _build_target_data(n: Node, o: Dictionary, center: Vector3, t_idx: int) -> Dictionary:
	var ty := str(o.get("type", "block"))
	var s_vec: Vector3 = _IO.vec3(o.get("scale"), Vector3.ONE)
	var b_col: Color = _IO.to_color(o.get("color"))
	var orig_mi: MeshInstance3D = null
	if n.get_child_count() > 0 and n.get_child(0) is MeshInstance3D:
		orig_mi = n.get_child(0) as MeshInstance3D

	var is_box: bool = is_box_type(ty) and not o.has("deformed") and not (ty == "carved")
	var box_sz: Vector3 = get_box_size(ty, s_vec) if is_box else (orig_mi.mesh.get_aabb().size if orig_mi != null and orig_mi.mesh != null else Vector3.ONE)
	if box_sz.length_squared() < 0.001:
		box_sz = Vector3.ONE

	var final_mesh: Mesh = null
	var img_w := 96
	var img_h := 64
	var cur_layout: Dictionary = {}
	var mesh_uvs := PackedVector2Array()
	var texel_density: float = _GameRules.PIXEL_DENSITY

	var saved_b64: String = _IO.get_paint_b64(o)
	var has_existing := not saved_b64.is_empty()
	var old_pv := int(o.get("paint_v", 1))
	var use_smart: bool = (not has_existing) or old_pv >= 4 or o.has("paint_webp") or _IO.is_paint_layered(o)
	var max_dim: int = int(o.get("paint_max_dim", calc_smart_canvas_max_dim(box_sz))) if use_smart else _MeshUnwrap.ATLAS_MAX_SIZE
	var flt_mode: String = _IO.get_paint_filter(o) if has_existing else "linear"

	if is_box:
		cur_layout = calc_uniform_box_layout(box_sz, _MeshUnwrap.BOX_FACE_PAD, max_dim, use_smart)
		img_w = cur_layout["img_w"]
		img_h = cur_layout["img_h"]
		texel_density = float(cur_layout.get("density", _GameRules.PIXEL_DENSITY))
		final_mesh = create_unwrapped_box_mesh(box_sz, box_sz, _MeshUnwrap.BOX_FACE_PAD, max_dim, use_smart)
	else:
		var raw_mesh: Mesh = null
		if orig_mi != null and orig_mi.mesh != null and ty != "baked" and ty != "inst":
			raw_mesh = orig_mi.mesh
		elif ty == "carved" and o.has("v"):
			raw_mesh = create_unwrapped_carved_mesh(o.get("v"), o.get("paint_uv", []))
		elif ty == "text":
			raw_mesh = _IO.make_text_mesh(o)
		elif ty == "baked":
			raw_mesh = _IO.make_baked_base_mesh(o, s_vec)
		elif ty == "inst":
			raw_mesh = _IO.make_inst_base_mesh(o, s_vec)
		elif ty == "pipe":
			raw_mesh = _IO.make_pipe_mesh(s_vec, _IO.pipe_wall_of(o))
		else:
			raw_mesh = _IO.make_mesh(ty, s_vec)
		var raw_faces: PackedVector3Array = raw_mesh.get_faces()
		var can_reuse_uv := false
		if o.has("paint_uv") and has_existing and raw_faces.size() >= 3:
			var raw_uv = o["paint_uv"]
			if (raw_uv is Array or raw_uv is PackedFloat32Array) and raw_uv.size() == raw_faces.size() * 2:
				mesh_uvs = from_flat_uv(raw_uv)
				can_reuse_uv = true
		if can_reuse_uv:
			var norm_src: Mesh = raw_mesh
			if not o.has("deformed") and ty != "carved" and ty != "baked" and ty != "inst" and ty != "text":
				var clean_m: Mesh = _IO.make_pipe_mesh(s_vec, _IO.pipe_wall_of(o)) if ty == "pipe" else _IO.make_mesh(ty, s_vec)
				if clean_m != null and clean_m.get_faces().size() == raw_faces.size():
					norm_src = clean_m
			var norms := _MeshUnwrap.extract_expanded_normals(norm_src, raw_faces)
			var arr: Array = []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = raw_faces
			arr[Mesh.ARRAY_NORMAL] = norms
			arr[Mesh.ARRAY_TEX_UV] = mesh_uvs
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			final_mesh = am
			var buf := Marshalls.base64_to_raw(saved_b64)
			var t_img := _IO.decode_paint_image_bytes(buf)
			if t_img != null:
				img_w = t_img.get_width()
				img_h = t_img.get_height()
			else:
				img_w = 256
				img_h = 256
			box_sz = am.get_aabb().size
			texel_density = float(o.get("paint_density", _GameRules.PIXEL_DENSITY))
		else:
			var unwrap_res := unwrap_mesh_charts(raw_mesh, max_dim, use_smart)
			final_mesh = unwrap_res["mesh"]
			img_w = unwrap_res["img_w"]
			img_h = unwrap_res["img_h"]
			mesh_uvs = unwrap_res["uvs"]
			texel_density = float(unwrap_res.get("density", _GameRules.PIXEL_DENSITY))
			cur_layout = unwrap_res
			box_sz = final_mesh.get_aabb().size

	var img: Image = null
	var has_saved := false
	if has_existing:
		var buf := Marshalls.base64_to_raw(saved_b64)
		if not buf.is_empty():
			var loaded_img := _IO.decode_paint_image_bytes(buf)
			if loaded_img != null:
				var old_size := box_sz
				if o.has("paint_size"):
					var raw_ps = o["paint_size"]
					if raw_ps is Array and (raw_ps as Array).size() >= 3:
						old_size = Vector3(float(raw_ps[0]), float(raw_ps[1]), float(raw_ps[2]))
				if loaded_img.get_width() == img_w and loaded_img.get_height() == img_h and (not is_box or old_pv >= 3):
					img = loaded_img
					has_saved = true
				elif is_box:
					img = Image.create(img_w, img_h, false, Image.FORMAT_RGBA8)
					img.fill(Color(0, 0, 0, 0))
					var old_layout: Dictionary
					if old_pv >= 4:
						var old_max_d := int(o.get("paint_max_dim", calc_smart_canvas_max_dim(old_size)))
						old_layout = calc_uniform_box_layout(old_size, _MeshUnwrap.box_pad_for_paint_v(old_pv), old_max_d, true)
					elif old_pv >= 2:
						old_layout = calc_uniform_box_layout(old_size, _MeshUnwrap.box_pad_for_paint_v(old_pv))
					else:
						old_layout = _get_legacy_layout(loaded_img.get_width(), loaded_img.get_height())
					_resample_box_faces(loaded_img, old_layout, img, cur_layout, Image.INTERPOLATE_BILINEAR if flt_mode == "linear" else Image.INTERPOLATE_NEAREST)
					has_saved = true
				else:
					img = loaded_img.duplicate()
					img.resize(img_w, img_h, Image.INTERPOLATE_BILINEAR if flt_mode == "linear" else Image.INTERPOLATE_NEAREST)
					has_saved = true
	if not has_saved:
		img = Image.create(img_w, img_h, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))

	var tex := ImageTexture.create_from_image(img)

	var glow_img: Image = null
	var glow_tex: ImageTexture = null
	var saved_glow_b64: String = _IO.get_paint_glow_b64(o)
	if not saved_glow_b64.is_empty():
		var gbuf := Marshalls.base64_to_raw(saved_glow_b64)
		var decoded_g := _IO.decode_paint_glow_image_bytes(gbuf)
		if decoded_g != null:
			var gs := _BrushMath.calc_glow_size(img_w, img_h)
			if decoded_g.get_width() != gs.x or decoded_g.get_height() != gs.y:
				decoded_g.resize(gs.x, gs.y, Image.INTERPOLATE_BILINEAR)
				if decoded_g.get_format() != Image.FORMAT_R8:
					decoded_g.convert(Image.FORMAT_R8)
			glow_img = decoded_g
			glow_tex = ImageTexture.create_from_image(glow_img)

	var smat := ShaderMaterial.new()
	smat.shader = _LAYERED_SHADER
	var raw_ltid: String = _IO.lib_tex_of(o)
	var td_gloss: bool = bool(o.get("gloss", false)) or int(o.get("tex", 4)) == 1
	var td_keep_grid: bool = bool(o.get("keep_grid", true)) if o.has("keep_grid") else (int(o.get("tex", 4)) == 4)
	var td_tex_scale: float = clampf(float(o.get("tex_scale", _TextureLib.DEFAULT_UV_SCALE)), 0.05, 10.0)
	var td_tex_rot: float = _IO.tex_rot_of(o)
	var td_tex_tint: bool = bool(o.get("tex_tint", false))
	var td_tex_random: bool = bool(o.get("tex_random", true))
	var base_img_tex: ImageTexture = _TextureLib.get_image_texture(raw_ltid) if not raw_ltid.is_empty() else null
	var use_base_tex: bool = base_img_tex != null
	smat.set_shader_parameter("use_base_tex", use_base_tex)
	if use_base_tex:
		smat.set_shader_parameter("base_tex", base_img_tex)
		var l_tint: Color = b_col if td_tex_tint else Color(1.0, 1.0, 1.0, b_col.a)
		smat.set_shader_parameter("base_tint", l_tint)
		smat.set_shader_parameter("base_uv_scale", td_tex_scale)
		smat.set_shader_parameter("base_uv_rot", td_tex_rot)
		smat.set_shader_parameter("use_anti_pattern", td_tex_random)
	else:
		smat.set_shader_parameter("base_tint", b_col)
		smat.set_shader_parameter("use_anti_pattern", false)
	smat.set_shader_parameter("roughness_val", 0.12 if td_gloss else 0.82)
	smat.set_shader_parameter("metallic_val", 0.15 if td_gloss else 0.0)
	smat.set_shader_parameter("base_specular", 0.85 if td_gloss else 0.5)
	smat.set_shader_parameter("glow_strength", clampf(float(o.get("glow", 0.0)), 0.0, 100.0))
	smat.set_shader_parameter("paint_tex_linear", tex)
	smat.set_shader_parameter("paint_tex_nearest", tex)
	smat.set_shader_parameter("paint_use_nearest", flt_mode == "nearest")
	smat.set_shader_parameter("paint_roughness", 0.16 if td_gloss else 0.88)
	smat.set_shader_parameter("paint_specular", 0.75 if td_gloss else 0.12)
	if glow_tex != null:
		smat.set_shader_parameter("paint_glow_tex", glow_tex)
	var base_mat: Material = smat
	var prev_mat: ShaderMaterial = smat
	var orig_paint_bytes: int = _IO._b64_decoded_byte_size(saved_b64) + _IO._b64_decoded_byte_size(saved_glow_b64)

	var p_mesh := MeshInstance3D.new()
	p_mesh.mesh = final_mesh
	p_mesh.layers = 1
	p_mesh.material_override = base_mat

	var p_body := StaticBody3D.new()
	var col_shape := CollisionShape3D.new()
	col_shape.shape = final_mesh.create_trimesh_shape()
	p_body.add_child(col_shape)
	p_body.set_meta("t_idx", t_idx)

	var n3d := n as Node3D
	var n_gpos := n3d.global_position if (n3d != null and n3d.is_inside_tree()) else (n3d.position if n3d != null else Vector3.ZERO)
	var n_grot := n3d.global_rotation if (n3d != null and n3d.is_inside_tree()) else (n3d.rotation if n3d != null else Vector3.ZERO)
	var rel_pos := n_gpos - center
	p_mesh.position = rel_pos
	p_mesh.rotation = n_grot
	p_body.position = rel_pos
	p_body.rotation = n_grot

	_pivot.add_child(p_mesh)
	_pivot.add_child(p_body)

	var unfold_topo := _build_mesh_unfold_topology(final_mesh)
	var texel_map := _build_texel_3d_map(final_mesh, img_w, img_h, unfold_topo.get("smooth_normals", PackedVector3Array()))
	if not has_saved and ty == "baked":
		_populate_baked_template_image(img, final_mesh, texel_map, o, s_vec)
		tex.update(img)

	# Кэшируем геометрию меша один раз на таргет
	var c_verts := PackedVector3Array()
	var c_uvs := PackedVector2Array()
	var c_idx := PackedInt32Array()
	var has_arr := false
	if final_mesh != null and final_mesh.get_surface_count() > 0:
		var arr := final_mesh.surface_get_arrays(0)
		if not arr.is_empty():
			c_verts = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
			if arr.size() > Mesh.ARRAY_TEX_UV and arr[Mesh.ARRAY_TEX_UV] is PackedVector2Array:
				c_uvs = arr[Mesh.ARRAY_TEX_UV]
			if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] is PackedInt32Array:
				c_idx = arr[Mesh.ARRAY_INDEX]
			has_arr = c_verts.size() >= 3 and c_uvs.size() == c_verts.size()

	if not o.has("_paint_id"):
		o["_paint_id"] = _next_obj_paint_id
		_next_obj_paint_id += 1
	var u_stack: Array[Image] = []
	var r_stack: Array[Image] = []

	return {
		"node": n,
		"obj": o,
		"type": ty,
		"scale": s_vec,
		"base_color": b_col,
		"is_box": is_box,
		"box_sz": box_sz,
		"box_half": box_sz * 0.5,
		"img": img,
		"tex": tex,
		"glow_img": glow_img,
		"glow_tex": glow_tex,
		"has_neon": (glow_img != null),
		"glow_dirty": false,
		"glow_undo_dirty": false,
		"last_glow_snapshot": null,
		"img_w": img_w,
		"img_h": img_h,
		"density": texel_density,
		"paint_max_dim": max_dim,
		"paint_filter": flt_mode,
		"paint_layered": true,
		"use_smart": use_smart,
		"paint_v": 4 if use_smart else 3,
		"box_layout": cur_layout,
		"final_mesh": final_mesh,
		"mesh_instance": p_mesh,
		"base_mat": base_mat,
		"prev_mat": prev_mat,
		"body": p_body,
		"mesh_uvs": mesh_uvs,
		"mesh_verts": c_verts,
		"mesh_uvs_arr": c_uvs,
		"mesh_indices": c_idx,
		"has_mesh_arrays": has_arr,
		"cached_xf": p_mesh.transform,
		"inv_xf": p_mesh.transform.affine_inverse(),
		"mesh_aabb": p_mesh.mesh.get_aabb() if p_mesh.mesh != null else AABB(),
		"texel_pos": texel_map["pos"],
		"texel_nrm": texel_map["nrm"],
		"texel_smooth_nrm": texel_map.get("smooth_nrm", texel_map["nrm"]),
		"texel_coords": texel_map["coords"],
		"texel_grid": texel_map.get("grid", {}),
		"texel_cell_size": float(texel_map.get("cell_size", 0.15)),
		"texel_tri": texel_map.get("tri", PackedInt32Array()),
		"texel_bary": texel_map.get("bary", PackedVector3Array()),
		"uv_mask": texel_map.get("uv_mask", PackedByteArray()),
		"unfold_topo": unfold_topo,
		"undo_stack": u_stack,
		"redo_stack": r_stack,
		"tex_dirty": false,
		"pad_dirty": false,
		"undo_dirty": true,
		"last_snapshot": null,
		"modified": false,
		"base_tex_id": raw_ltid,
		"base_tex_scale": td_tex_scale,
		"base_tex_rot": td_tex_rot,
		"base_tex_tint": td_tex_tint,
		"base_tex_random": td_tex_random,
		"base_gloss": td_gloss,
		"base_keep_grid": td_keep_grid,
		"base_modified": false,
		"_orig_paint_bytes": orig_paint_bytes,
		"_bytes_dirty": false
	}


static func _closest_bary_on_tri_2d(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> Vector4:
	var ab := b - a
	var ac := c - a
	var ap := p - a
	var d1 := ab.dot(ap)
	var d2 := ac.dot(ap)
	if d1 <= 0.0 and d2 <= 0.0:
		return Vector4(1.0, 0.0, 0.0, p.distance_squared_to(a))

	var bp := p - b
	var d3 := ab.dot(bp)
	var d4 := ac.dot(bp)
	if d3 >= 0.0 and d4 <= d3:
		return Vector4(0.0, 1.0, 0.0, p.distance_squared_to(b))

	var vc := d1 * d4 - d3 * d2
	if vc <= 0.0 and d1 >= 0.0 and d3 <= 0.0:
		var denom_ab := d1 - d3
		var v := clampf(d1 / denom_ab, 0.0, 1.0) if absf(denom_ab) > 1e-12 else 0.0
		var closest_ab := a + ab * v
		return Vector4(1.0 - v, v, 0.0, p.distance_squared_to(closest_ab))

	var cp := p - c
	var d5 := ab.dot(cp)
	var d6 := ac.dot(cp)
	if d6 >= 0.0 and d5 <= d6:
		return Vector4(0.0, 0.0, 1.0, p.distance_squared_to(c))

	var vb := d5 * d2 - d1 * d6
	if vb <= 0.0 and d2 >= 0.0 and d6 <= 0.0:
		var denom_ac := d2 - d6
		var w := clampf(d2 / denom_ac, 0.0, 1.0) if absf(denom_ac) > 1e-12 else 0.0
		var closest_ac := a + ac * w
		return Vector4(1.0 - w, 0.0, w, p.distance_squared_to(closest_ac))

	var va := d3 * d6 - d5 * d4
	if va <= 0.0 and (d4 - d3) >= 0.0 and (d5 - d6) >= 0.0:
		var denom_bc := (d4 - d3) + (d5 - d6)
		var w_bc := clampf((d4 - d3) / denom_bc, 0.0, 1.0) if absf(denom_bc) > 1e-12 else 0.0
		var closest_bc := b + (c - b) * w_bc
		return Vector4(0.0, 1.0 - w_bc, w_bc, p.distance_squared_to(closest_bc))

	var denom := va + vb + vc
	if absf(denom) <= 1e-12:
		var best_b := Vector3(1.0, 0.0, 0.0)
		var best_d2 := p.distance_squared_to(a)
		var ab_l2 := ab.length_squared()
		if ab_l2 > 1e-12:
			var t_ab := clampf(ap.dot(ab) / ab_l2, 0.0, 1.0)
			var d2_ab := p.distance_squared_to(a + ab * t_ab)
			if d2_ab < best_d2:
				best_d2 = d2_ab
				best_b = Vector3(1.0 - t_ab, t_ab, 0.0)
		var ac_l2 := ac.length_squared()
		if ac_l2 > 1e-12:
			var t_ac := clampf(ap.dot(ac) / ac_l2, 0.0, 1.0)
			var d2_ac := p.distance_squared_to(a + ac * t_ac)
			if d2_ac < best_d2:
				best_d2 = d2_ac
				best_b = Vector3(1.0 - t_ac, 0.0, t_ac)
		var bc := c - b
		var bc_l2 := bc.length_squared()
		if bc_l2 > 1e-12:
			var t_bc := clampf(bp.dot(bc) / bc_l2, 0.0, 1.0)
			var d2_bc := p.distance_squared_to(b + bc * t_bc)
			if d2_bc < best_d2:
				best_d2 = d2_bc
				best_b = Vector3(0.0, 1.0 - t_bc, t_bc)
		var d2_b := p.distance_squared_to(b)
		if d2_b < best_d2:
			best_d2 = d2_b
			best_b = Vector3(0.0, 1.0, 0.0)
		var d2_c := p.distance_squared_to(c)
		if d2_c < best_d2:
			best_d2 = d2_c
			best_b = Vector3(0.0, 0.0, 1.0)
		return Vector4(best_b.x, best_b.y, best_b.z, best_d2)

	var inv := 1.0 / denom
	var v_in := clampf(vb * inv, 0.0, 1.0)
	var w_in := clampf(vc * inv, 0.0, 1.0)
	var u_in := maxf(0.0, 1.0 - v_in - w_in)
	var bsum := u_in + v_in + w_in
	if bsum > 1e-6:
		u_in /= bsum
		v_in /= bsum
		w_in /= bsum
	var closest_in := a * u_in + b * v_in + c * w_in
	return Vector4(u_in, v_in, w_in, p.distance_squared_to(closest_in))


func _build_texel_3d_map(m: Mesh, img_w: int, img_h: int, smooth_normals: PackedVector3Array = PackedVector3Array()) -> Dictionary:
	var out_pos := PackedVector3Array()
	var out_nrm := PackedVector3Array()
	var out_smooth_nrm := PackedVector3Array()
	var out_coords := PackedInt32Array()
	var out_tri := PackedInt32Array()
	var out_bary := PackedVector3Array()
	if m == null or m.get_surface_count() == 0:
		return {"pos": out_pos, "nrm": out_nrm, "smooth_nrm": out_smooth_nrm, "coords": out_coords}
	var arr := m.surface_get_arrays(0)
	if arr.is_empty():
		return {"pos": out_pos, "nrm": out_nrm, "smooth_nrm": out_smooth_nrm, "coords": out_coords}
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var uvs: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV] if arr.size() > Mesh.ARRAY_TEX_UV and arr[Mesh.ARRAY_TEX_UV] is PackedVector2Array else PackedVector2Array()
	var idxs: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr.size() > Mesh.ARRAY_INDEX and arr[Mesh.ARRAY_INDEX] is PackedInt32Array else PackedInt32Array()
	if verts.size() < 3 or uvs.size() != verts.size():
		return {"pos": out_pos, "nrm": out_nrm, "smooth_nrm": out_smooth_nrm, "coords": out_coords}

	var visited := PackedByteArray()
	visited.resize(img_w * img_h)
	visited.fill(0)

	var tc := int(idxs.size() / 3) if idxs.size() > 0 else int(verts.size() / 3)
	var has_smooth := smooth_normals.size() == tc * 3
	var fw := float(img_w)
	var fh := float(img_h)

	for t in range(tc):
		var i0: int = idxs[t * 3] if idxs.size() > 0 else t * 3
		var i1: int = idxs[t * 3 + 1] if idxs.size() > 0 else t * 3 + 1
		var i2: int = idxs[t * 3 + 2] if idxs.size() > 0 else t * 3 + 2
		var v0 := verts[i0]
		var v1 := verts[i1]
		var v2 := verts[i2]
		var tri_n := Plane(v0, v1, v2).normal
		if tri_n.length_squared() < 1e-12:
			tri_n = Vector3.UP
		var sn0 := smooth_normals[t * 3] if has_smooth else tri_n
		var sn1 := smooth_normals[t * 3 + 1] if has_smooth else tri_n
		var sn2 := smooth_normals[t * 3 + 2] if has_smooth else tri_n
		var p0 := Vector2(uvs[i0].x * fw, uvs[i0].y * fh)
		var p1 := Vector2(uvs[i1].x * fw, uvs[i1].y * fh)
		var p2 := Vector2(uvs[i2].x * fw, uvs[i2].y * fh)

		var min_x := clampi(floori(minf(p0.x, minf(p1.x, p2.x))), 0, img_w - 1)
		var max_x := clampi(ceili(maxf(p0.x, maxf(p1.x, p2.x))), 0, img_w - 1)
		var min_y := clampi(floori(minf(p0.y, minf(p1.y, p2.y))), 0, img_h - 1)
		var max_y := clampi(ceili(maxf(p0.y, maxf(p1.y, p2.y))), 0, img_h - 1)

		var e0 := p1 - p0
		var e1 := p2 - p0
		var denom := e0.x * e1.y - e1.x * e0.y
		if absf(denom) < 1e-5:
			continue
		var inv_denom := 1.0 / denom

		for py in range(min_y, max_y + 1):
			var cy := float(py) + 0.5
			var row_off := py * img_w
			for px in range(min_x, max_x + 1):
				if visited[row_off + px] != 0:
					continue
				var cx := float(px) + 0.5
				var d2x := cx - p0.x
				var d2y := cy - p0.y
				var b1 := (d2x * e1.y - e1.x * d2y) * inv_denom
				var b2 := (e0.x * d2y - d2x * e0.y) * inv_denom
				var b0 := 1.0 - b1 - b2
				if b0 < 0.0 or b1 < 0.0 or b2 < 0.0:
					continue
				visited[row_off + px] = 1
				var pos3 := v0 * b0 + v1 * b1 + v2 * b2
				out_tri.push_back(t)
				out_bary.push_back(Vector3(b0, b1, b2))
				out_pos.push_back(pos3)
				out_nrm.push_back(tri_n)
				if has_smooth:
					var sn_cand := sn0 * b0 + sn1 * b1 + sn2 * b2
					out_smooth_nrm.push_back(sn_cand.normalized() if sn_cand.length_squared() > 1e-8 else tri_n)
				out_coords.push_back(px)
				out_coords.push_back(py)

	var pass1_count := out_pos.size()
	var border_slot: Dictionary = {}
	var border_d2 := PackedFloat32Array()
	for t in range(tc):
		var i0: int = idxs[t * 3] if idxs.size() > 0 else t * 3
		var i1: int = idxs[t * 3 + 1] if idxs.size() > 0 else t * 3 + 1
		var i2: int = idxs[t * 3 + 2] if idxs.size() > 0 else t * 3 + 2
		var v0 := verts[i0]
		var v1 := verts[i1]
		var v2 := verts[i2]
		var tri_n := Plane(v0, v1, v2).normal
		if tri_n.length_squared() < 1e-12:
			tri_n = Vector3.UP
		var sn0 := smooth_normals[t * 3] if has_smooth else tri_n
		var sn1 := smooth_normals[t * 3 + 1] if has_smooth else tri_n
		var sn2 := smooth_normals[t * 3 + 2] if has_smooth else tri_n
		var p0 := Vector2(uvs[i0].x * fw, uvs[i0].y * fh)
		var p1 := Vector2(uvs[i1].x * fw, uvs[i1].y * fh)
		var p2 := Vector2(uvs[i2].x * fw, uvs[i2].y * fh)

		var min_x := clampi(floori(minf(p0.x, minf(p1.x, p2.x)) - 1.0), 0, img_w - 1)
		var max_x := clampi(ceili(maxf(p0.x, maxf(p1.x, p2.x)) + 1.0), 0, img_w - 1)
		var min_y := clampi(floori(minf(p0.y, minf(p1.y, p2.y)) - 1.0), 0, img_h - 1)
		var max_y := clampi(ceili(maxf(p0.y, maxf(p1.y, p2.y)) + 1.0), 0, img_h - 1)

		for py in range(min_y, max_y + 1):
			var cy := float(py) + 0.5
			var row_off := py * img_w
			for px in range(min_x, max_x + 1):
				var flat_idx := row_off + px
				if visited[flat_idx] != 0:
					continue
				var cb := _closest_bary_on_tri_2d(Vector2(float(px) + 0.5, cy), p0, p1, p2)
				if cb.w > 1.0:
					continue
				var pos3 := v0 * cb.x + v1 * cb.y + v2 * cb.z
				var bvec := Vector3(cb.x, cb.y, cb.z)
				var sn_val := tri_n
				if has_smooth:
					var sn_cand := sn0 * cb.x + sn1 * cb.y + sn2 * cb.z
					if sn_cand.length_squared() > 1e-8:
						sn_val = sn_cand.normalized()
				if border_slot.has(flat_idx):
					var slot: int = border_slot[flat_idx]
					if cb.w < border_d2[slot - pass1_count]:
						border_d2[slot - pass1_count] = cb.w
						out_tri[slot] = t
						out_bary[slot] = bvec
						out_pos[slot] = pos3
						out_nrm[slot] = tri_n
						if has_smooth:
							out_smooth_nrm[slot] = sn_val
				else:
					var slot := out_pos.size()
					border_slot[flat_idx] = slot
					border_d2.push_back(cb.w)
					out_tri.push_back(t)
					out_bary.push_back(bvec)
					out_pos.push_back(pos3)
					out_nrm.push_back(tri_n)
					if has_smooth:
						out_smooth_nrm.push_back(sn_val)
					out_coords.push_back(px)
					out_coords.push_back(py)

	for flat_idx in border_slot.keys():
		visited[int(flat_idx)] = 2

	var cell_sz := 0.15
	var grid: Dictionary = {}
	for i in range(out_pos.size()):
		var pt := out_pos[i]
		var ck := Vector3i(floori(pt.x / cell_sz), floori(pt.y / cell_sz), floori(pt.z / cell_sz))
		if not grid.has(ck):
			grid[ck] = PackedInt32Array()
		grid[ck].push_back(i)

	return {
		"pos": out_pos,
		"nrm": out_nrm,
		"smooth_nrm": out_smooth_nrm if has_smooth else out_nrm,
		"coords": out_coords,
		"tri": out_tri,
		"bary": out_bary,
		"uv_mask": visited,
		"grid": grid,
		"cell_size": cell_sz
	}


func _init_texture_and_mesh() -> void:
	_targets.clear()
	var center := Vector3.ZERO
	for n in _multi_nodes:
		if n is Node3D:
			center += (n as Node3D).global_position if (n as Node3D).is_inside_tree() else (n as Node3D).position
	center /= float(maxi(1, _multi_nodes.size()))
	_pivot_center = center

	var comb_aabb := AABB()
	var first_bb := true
	for t_idx in range(_multi_nodes.size()):
		var td := _build_target_data(_multi_nodes[t_idx], _multi_objs[t_idx], center, t_idx)
		_targets.append(td)
		var m_aabb: AABB = td["mesh_instance"].mesh.get_aabb() if td["mesh_instance"].mesh != null else AABB()
		var w_aabb := AABB(td["mesh_instance"].position + m_aabb.position, m_aabb.size)
		if first_bb:
			comb_aabb = w_aabb
			first_bb = false
		else:
			comb_aabb = comb_aabb.merge(w_aabb)

	_preview_aabb = comb_aabb
	var diag := _preview_aabb.size.length()
	_min_cam_dist = clampf(diag * 0.12, 0.12, 0.85)
	_cam_dist = maxf(diag * 1.45, _min_cam_dist * 3.0)
	_max_cam_dist = maxf(25.0, _cam_dist * 4.0)
	if _slider_zoom != null:
		_slider_zoom.min_value = _min_cam_dist
		_slider_zoom.max_value = _max_cam_dist
		_slider_zoom.value = _cam_dist
	if _spin_max_dist != null:
		_spin_max_dist.value = _max_cam_dist
	if _cam != null:
		_cam.far = maxf(100.0, _max_cam_dist * 2.5)

	if _grid_shader == null:
		_init_grid_shader()

	for td in _targets:
		var gm := ShaderMaterial.new()
		gm.render_priority = 2
		gm.shader = _grid_shader
		gm.set_shader_parameter("grid_size", Vector2(td["img_w"], td["img_h"]))
		gm.set_shader_parameter("texel_density", float(td.get("density", _GameRules.PIXEL_DENSITY)))
		gm.set_shader_parameter("line_color", Color(0.0, 0.0, 0.0, 0.55))
		gm.set_shader_parameter("show_grid", _show_grid)
		gm.set_shader_parameter("hover_px", Vector2i(-1000, -1000))
		gm.set_shader_parameter("hover_valid", false)
		gm.set_shader_parameter("brush_size", _brush_size)
		gm.set_shader_parameter("brush_shape", int(_brush_shape))
		var p_mat: Material = td.get("prev_mat") as Material
		if p_mat != null:
			p_mat.next_pass = gm
		td["grid_mat"] = gm

	if not _targets.is_empty():
		var first_flt: String = str(_targets[0].get("paint_filter", "linear"))
		_set_edge_smooth(first_flt != "nearest", false)

	if _overlay_gizmo != null:
		_overlay_gizmo.setup(_pivot, _cam, _vp, _vp_container)

	_restore_session_history()
	_activate_target(0)


func _filter_session_steps(raw_imgs: Array, raw_glows: Array, exp_sz: Vector2i, exp_gsz: Vector2i) -> Dictionary:
	var out_imgs: Array = []
	var out_glows: Array = []
	for i in range(raw_imgs.size()):
		var im = raw_imgs[i]
		if not (im is Image) or (im as Image).get_size() != exp_sz:
			continue
		var gim = raw_glows[i] if i < raw_glows.size() else null
		if gim is Image and (gim as Image).get_size() != exp_gsz:
			gim = null
		out_imgs.append((im as Image).duplicate())
		out_glows.append((gim as Image).duplicate() if (gim is Image) else null)
	return {"imgs": out_imgs, "glows": out_glows}


func _restore_session_history() -> void:
	_multi_undo_stack.clear()
	_multi_redo_stack.clear()
	_multi_glow_undo_stack.clear()
	_multi_glow_redo_stack.clear()
	if _targets.is_empty():
		return

	var per_target_u: Array = []
	var per_target_gu: Array = []
	var per_target_r: Array = []
	var per_target_gr: Array = []
	var max_u := 0
	var max_r := 0

	for td in _targets:
		var iw := int(td.get("img_w", 0))
		var ih := int(td.get("img_h", 0))
		var exp_sz := Vector2i(iw, ih)
		var exp_gsz := _BrushMath.calc_glow_size(iw, ih)
		var pid: int = int(td["obj"].get("_paint_id", -1))
		if pid > 0 and _session_history.has(pid):
			var hist: Dictionary = _session_history[pid]
			var fu := _filter_session_steps(hist.get("undo", []), hist.get("glow_undo", []), exp_sz, exp_gsz)
			var fr := _filter_session_steps(hist.get("redo", []), hist.get("glow_redo", []), exp_sz, exp_gsz)
			var u_arr: Array = fu["imgs"]
			var gu_arr: Array = fu["glows"]
			var r_arr: Array = fr["imgs"]
			var gr_arr: Array = fr["glows"]
			max_u = maxi(max_u, u_arr.size())
			max_r = maxi(max_r, r_arr.size())
			per_target_u.append(u_arr)
			per_target_gu.append(gu_arr)
			per_target_r.append(r_arr)
			per_target_gr.append(gr_arr)
		else:
			per_target_u.append([])
			per_target_gu.append([])
			per_target_r.append([])
			per_target_gr.append([])

	for si in range(max_u):
		var step: Array = []
		var gstep: Array = []
		for ti in range(_targets.size()):
			var td := _targets[ti]
			var u_arr: Array = per_target_u[ti]
			var gu_arr: Array = per_target_gu[ti]
			if u_arr.is_empty():
				var cur_im := td.get("img") as Image
				step.append(cur_im.duplicate() if cur_im != null else null)
				var cur_gim := td.get("glow_img") as Image
				gstep.append(cur_gim.duplicate() if (cur_gim != null and bool(td.get("has_neon", false))) else null)
			else:
				var idx := maxi(0, si - (max_u - u_arr.size()))
				var im := u_arr[idx] as Image
				var gim = gu_arr[idx] if idx < gu_arr.size() else null
				step.append(im.duplicate())
				gstep.append((gim as Image).duplicate() if (gim is Image) else null)
		_multi_undo_stack.append(step)
		_multi_glow_undo_stack.append(gstep)

	for si in range(max_r):
		var step_r: Array = []
		var gstep_r: Array = []
		for ti in range(_targets.size()):
			var td := _targets[ti]
			var r_arr: Array = per_target_r[ti]
			var gr_arr: Array = per_target_gr[ti]
			if r_arr.is_empty():
				var cur_im := td.get("img") as Image
				step_r.append(cur_im.duplicate() if cur_im != null else null)
				var cur_gim := td.get("glow_img") as Image
				gstep_r.append(cur_gim.duplicate() if (cur_gim != null and bool(td.get("has_neon", false))) else null)
			else:
				var idx := maxi(0, si - (max_r - r_arr.size()))
				var im := r_arr[idx] as Image
				var gim = gr_arr[idx] if idx < gr_arr.size() else null
				step_r.append(im.duplicate())
				gstep_r.append((gim as Image).duplicate() if (gim is Image) else null)
		_multi_redo_stack.append(step_r)
		_multi_glow_redo_stack.append(gstep_r)

	for td in _targets:
		td["undo_dirty"] = true
		td["glow_undo_dirty"] = true
		td["last_snapshot"] = null
		td["last_glow_snapshot"] = null
	_update_history_buttons()


func _activate_target(idx: int) -> void:
	if idx < 0 or idx >= _targets.size():
		return
	_active_target_idx = idx
	var td: Dictionary = _targets[idx]
	_target_node = td["node"]
	_obj_dict = td["obj"]
	_type = td["type"]
	_scale_vec = td["scale"]
	_base_color = td["base_color"]
	_is_box_shape = td["is_box"]
	_box_half = td["box_half"]
	_img = td["img"]
	_tex = td["tex"]
	_img_w = td["img_w"]
	_img_h = td["img_h"]
	_cur_box_layout = td["box_layout"]
	_preview_mesh = td["mesh_instance"]
	_preview_mat = td["prev_mat"]
	_grid_mat = td.get("grid_mat")
	_preview_body = td["body"]
	_undo_stack = td["undo_stack"]
	_redo_stack = td["redo_stack"]
	_texel_3d_pos = td["texel_pos"]
	_texel_3d_nrm = td["texel_nrm"]
	_texel_px_coords = td["texel_coords"]
	_texel_tri = td.get("texel_tri", PackedInt32Array())
	_texel_bary = td.get("texel_bary", PackedVector3Array())
	_texel_density = float(td.get("density", _GameRules.PIXEL_DENSITY))
	if td.has("mesh_verts") and td.has("mesh_uvs_arr"):
		_mesh_verts = td["mesh_verts"]
		_mesh_uvs = td["mesh_uvs_arr"]
		_mesh_indices = td.get("mesh_indices", PackedInt32Array())
		_has_mesh_arrays = bool(td.get("has_mesh_arrays", false))
	else:
		_extract_mesh_arrays(td["final_mesh"])
	_update_object_switcher_selection()
	_sync_base_ui_from_active_target()


func _set_all_grid_param(param_name: String, val: Variant) -> void:
	if _grid_mat != null:
		_grid_mat.set_shader_parameter(param_name, val)
	for td in _targets:
		var gm: ShaderMaterial = td.get("grid_mat")
		if gm != null:
			gm.set_shader_parameter(param_name, val)


func _sync_hover_to_all_grid_mats() -> void:
	if _active_target_idx < 0 or _active_target_idx >= _targets.size():
		return
	var active_td: Dictionary = _targets[_active_target_idx]
	var active_mi: MeshInstance3D = active_td.get("mesh_instance")
	if active_mi == null:
		return
	var hpos_pivot: Vector3 = active_mi.transform * _hover_pos_3d
	var hn_pivot: Vector3 = (active_mi.transform.basis * _hover_nrm_3d).normalized()
	var htan_pivot: Vector3 = (active_mi.transform.basis * _hover_tan_3d).normalized()
	var hbitan_pivot: Vector3 = (active_mi.transform.basis * _hover_bitan_3d).normalized()

	for td in _targets:
		var gm: ShaderMaterial = td.get("grid_mat")
		var mi: MeshInstance3D = td.get("mesh_instance")
		if gm == null or mi == null:
			continue
		var p_inv: Transform3D = td["inv_xf"] if (td.has("cached_xf") and (td["cached_xf"] as Transform3D) == mi.transform and td.has("inv_xf")) else mi.transform.affine_inverse()
		var local_hpos := p_inv * hpos_pivot
		var local_hnrm := (p_inv.basis * hn_pivot).normalized()
		var local_htan := (p_inv.basis * htan_pivot).normalized()
		var local_hbitan := (p_inv.basis * hbitan_pivot).normalized()
		gm.set_shader_parameter("hover_valid", _hover_has_3d)
		gm.set_shader_parameter("hover_pos_3d", local_hpos)
		gm.set_shader_parameter("hover_nrm_3d", local_hnrm)
		gm.set_shader_parameter("hover_tan_3d", local_htan)
		gm.set_shader_parameter("hover_bitan_3d", local_hbitan)
		gm.set_shader_parameter("hover_px", _hover_px if td == active_td else Vector2i(-1000, -1000))
		gm.set_shader_parameter("brush_size", _brush_size)
		gm.set_shader_parameter("brush_shape", int(_brush_shape))
		gm.set_shader_parameter("show_grid", _show_grid)


func _init_paint_preview_shader() -> void:
	if _paint_preview_shader != null:
		return
	var sh := Shader.new()
	sh.code = """
	shader_type spatial;
	render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
	uniform sampler2D paint_tex_linear : source_color, filter_linear, repeat_disable, hint_default_transparent;
	uniform sampler2D paint_tex_nearest : source_color, filter_nearest, repeat_disable, hint_default_transparent;
	uniform bool paint_use_nearest = false;
	uniform sampler2D paint_glow_tex : filter_linear, repeat_disable, hint_default_black;
	uniform float paint_neon_energy = 2.4;
	void fragment() {
		vec4 p = paint_use_nearest ? texture(paint_tex_nearest, UV) : texture(paint_tex_linear, UV);
		if (p.a <= 0.002) {
			discard;
		}
		float nm = texture(paint_glow_tex, UV).r;
		ALBEDO = p.rgb * (1.0 + nm * paint_neon_energy);
		ALPHA = p.a;
	}
	"""
	_paint_preview_shader = sh


func _init_grid_shader() -> void:
	if _grid_shader != null:
		return
	var sh := Shader.new()
	sh.code = """
	shader_type spatial;
	render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
	uniform vec2 grid_size = vec2(96.0, 64.0);
	uniform float texel_density = 28.5714;
	uniform vec4 line_color : source_color = vec4(0.0, 0.0, 0.0, 0.55);
	uniform bool show_grid = true;
	uniform ivec2 hover_px = ivec2(-1000, -1000);
	uniform bool hover_valid = false;
	uniform vec3 hover_pos_3d = vec3(0.0);
	uniform vec3 hover_nrm_3d = vec3(0.0, 1.0, 0.0);
	uniform vec3 hover_tan_3d = vec3(1.0, 0.0, 0.0);
	uniform vec3 hover_bitan_3d = vec3(0.0, 0.0, 1.0);
	uniform int brush_size = 1;
	uniform int brush_shape = 0;
	uniform vec4 brush_color : source_color = vec4(0.784, 1.0, 0.102, 0.96);

	varying vec3 v_local_pos;
	varying vec3 v_local_nrm;

	void vertex() {
		v_local_pos = VERTEX;
		v_local_nrm = NORMAL;
	}

	bool check_shape(float rx, float ry, int sz, int shape) {
		if (sz <= 1) {
			return abs(rx) <= 0.52 && abs(ry) <= 0.52;
		}
		float h = float(sz) * 0.5;
		if (shape == 0) {
			return abs(rx) <= (h + 0.05) && abs(ry) <= (h + 0.05);
		} else if (shape == 1) {
			return (rx * rx + ry * ry) <= (h + 0.05) * (h + 0.05);
		} else if (shape == 2) {
			if (abs(ry) > h + 0.05) return false;
			float y_norm = clamp((ry + h) / max(float(sz), 1.0), 0.0, 1.0);
			float half_w = y_norm * h;
			return abs(rx) <= (half_w + 0.38);
		} else if (shape == 3) {
			return (abs(rx) + abs(ry)) <= (h + 0.25);
		} else if (shape == 4) {
			return abs(rx) <= (h + 0.05) && abs(ry) <= 0.52;
		}
		return false;
	}

	void fragment() {
		vec2 p_float = UV * grid_size;
		ivec2 ipx = ivec2(floor(p_float));
		vec2 g = fract(p_float);

		bool in_brush = false;
		if (hover_valid) {
			if (brush_size <= 1) {
				in_brush = (ipx == hover_px);
			} else {
				vec3 fn = normalize(v_local_nrm);
				vec3 hn = normalize(hover_nrm_3d);
				if (dot(fn, hn) >= -0.25) {
					vec3 d = (v_local_pos - hover_pos_3d) * texel_density;
					float rx = dot(d, hover_tan_3d);
					float ry = dot(d, hover_bitan_3d);
					float rz = abs(dot(d, hn));
					float max_r = float(brush_size) * 0.5 + 0.65;
					float sx = sign(rx);
					float sy = sign(ry);
					float ax = abs(rx);
					float ay = abs(ry);
					if (ax >= ay) {
						rx = sx * (ax + rz * 0.85);
					} else {
						ry = sy * (ay + rz * 0.85);
					}
					if (rz <= max_r) {
						in_brush = check_shape(rx, ry, brush_size, brush_shape);
					}
				}
			}
		}

		bool on_brush_border = false;
		if (in_brush) {
			float border_w = 0.14;
			if (g.x < border_w || g.x > (1.0 - border_w) || g.y < border_w || g.y > (1.0 - border_w)) {
				on_brush_border = true;
			}
		}

		if (on_brush_border) {
			ALBEDO = brush_color.rgb;
			ALPHA = brush_color.a;
		} else if (in_brush) {
			ALBEDO = brush_color.rgb;
			ALPHA = 0.22;
		} else if (show_grid) {
			vec2 raw_fw = fwidth(p_float);
			float fw_max = max(raw_fw.x, raw_fw.y);
			float grid_fade = 1.0 - smoothstep(0.08, 0.22, fw_max);
			if (grid_fade <= 0.01) {
				discard;
			}
			float lw = max(fw_max * 0.85, 0.055);
			float edge_min = min(min(g.x, 1.0 - g.x), min(g.y, 1.0 - g.y));
			if (edge_min < lw) {
				float checker = mod(floor(p_float.x * 2.0) + floor(p_float.y * 2.0), 2.0);
				ALBEDO = mix(vec3(0.05), vec3(0.92), checker * 0.45);
				ALPHA = 0.48 * grid_fade;
			} else {
				discard;
			}
		} else {
			discard;
		}
	}
	"""
	_grid_shader = sh


func _set_brush_shape(s: BRUSH_SHAPE) -> void:
	_brush_shape = s
	_update_shape_buttons()
	_set_all_grid_param("brush_shape", int(_brush_shape))


func _update_shape_buttons() -> void:
	for s in _shape_btns:
		var b: Button = _shape_btns[s]
		_PainterUi.style_toggle_btn(b, s == _brush_shape, _UITokens.ACCENT_PRIMARY)


func _toggle_grid() -> void:
	_show_grid = not _show_grid
	if _btn_grid_toggle:
		_btn_grid_toggle.text = I18nScript.t("Guides")
		_PainterUi.style_toggle_btn(_btn_grid_toggle, _show_grid, _UITokens.ACCENT_PRIMARY)
	_set_all_grid_param("show_grid", _show_grid)


func _extract_mesh_arrays(m: Mesh) -> void:
	_has_mesh_arrays = false
	if m == null or m.get_surface_count() == 0:
		return
	var arr = m.surface_get_arrays(0)
	if arr.is_empty():
		return
	_mesh_verts = arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var raw_uvs = arr[Mesh.ARRAY_TEX_UV]
	_mesh_uvs = raw_uvs if raw_uvs is PackedVector2Array else PackedVector2Array()
	var raw_idx = arr[Mesh.ARRAY_INDEX]
	_mesh_indices = raw_idx if raw_idx is PackedInt32Array else PackedInt32Array()
	_has_mesh_arrays = _mesh_verts.size() >= 3 and _mesh_uvs.size() == _mesh_verts.size()


func _to_vp_pos(screen_pos: Vector2) -> Vector2:
	if _vp != null and _vp_container != null and _vp_container.size.x > 0.0 and _vp_container.size.y > 0.0:
		return screen_pos * (Vector2(_vp.size) / _vp_container.size)
	return screen_pos


func _apply_smart_wheel_zoom(zoom_in: bool) -> void:
	var sens_mult := clampf(_zoom_speed / 0.35, 0.25, 4.0)
	var factor := clampf(1.0 - 0.12 * sens_mult, 0.65, 0.96)
	if zoom_in:
		_cam_dist = clampf(_cam_dist * factor, _min_cam_dist, _max_cam_dist)
	else:
		_cam_dist = clampf(_cam_dist / factor, _min_cam_dist, _max_cam_dist)
	if _slider_zoom != null:
		_PainterUi.set_slider_silent(_slider_zoom, _cam_dist)
	_update_camera()


func _on_vp_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb_focus: InputEventMouseButton = event
		if mb_focus.pressed and mb_focus.button_index != MOUSE_BUTTON_WHEEL_UP and mb_focus.button_index != MOUSE_BUTTON_WHEEL_DOWN:
			var vp_r := get_viewport()
			var fo_cur: Control = vp_r.gui_get_focus_owner() if vp_r != null else null
			if fo_cur != null and (fo_cur is LineEdit or fo_cur is TextEdit or fo_cur is SpinBox):
				fo_cur.release_focus()
	if _overlay_active and _handle_overlay_input(event):
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			if mb.alt_pressed or Input.is_key_pressed(KEY_ALT):
				_set_brush_size(_brush_size + 1)
			else:
				_apply_smart_wheel_zoom(true)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			if mb.alt_pressed or Input.is_key_pressed(KEY_ALT):
				_set_brush_size(_brush_size - 1)
			else:
				_apply_smart_wheel_zoom(false)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if _shape_dragging and mb.pressed:
				_cancel_shape_drag()
				accept_event()
				return
			_is_orbiting = mb.pressed
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_is_panning = mb.pressed
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if not mb.pressed:
				var was_drawing := _is_drawing
				_is_panning = false
				_is_drawing = false
				_is_orbiting = false
				if _shape_dragging:
					_finish_shape_drag(mb.position, mb.shift_pressed or Input.is_key_pressed(KEY_SHIFT))
				elif _any_tex_dirty:
					_BrushEngine.flush_dirty_textures(_targets)
					_any_tex_dirty = false
				if was_drawing:
					_dilate_dirty_targets(true)
					_update_arena_weight_indicator(true)
			elif mb.ctrl_pressed or Input.is_key_pressed(KEY_CTRL):
				_is_panning = true
				_is_drawing = false
			elif Input.is_key_pressed(KEY_R):
				_is_orbiting = true
			elif _current_tool == TOOL.FILL and _fill_submode == FILL_SUBMODE.FLOOD:
				_push_recent_color(_current_color)
				_apply_flood_fill_at(mb.position)
			elif _current_tool == TOOL.SHAPE or (_current_tool == TOOL.FILL and _fill_submode == FILL_SUBMODE.GRADIENT):
				_push_recent_color(_current_color)
				_begin_shape_drag(mb.position, mb.shift_pressed or Input.is_key_pressed(KEY_SHIFT))
			else:
				if _current_tool == TOOL.PEN or _current_tool == TOOL.SPRAY:
					_push_recent_color(_current_color)
				_push_undo_step()
				_is_drawing = true
				_last_draw_screen_pos = mb.position
				_draw_at_pos(mb.position)
			accept_event()

	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _is_orbiting:
			_cam_yaw -= mm.relative.x * 0.008
			_cam_pitch = clampf(_cam_pitch - mm.relative.y * 0.008, -1.45, 1.45)
			_update_camera()
			accept_event()
		elif _is_panning:
			var right := _cam.global_transform.basis.x
			var up := _cam.global_transform.basis.y
			_cam_target += right * (-mm.relative.x * 0.002 * _cam_dist)
			_cam_target += up * (mm.relative.y * 0.002 * _cam_dist)
			_update_camera()
			accept_event()
		elif _shape_dragging:
			_shape_cur_mouse = mm.position
			_shape_shift_held = mm.shift_pressed or Input.is_key_pressed(KEY_SHIFT)
			_shape_preview_dirty = true
			accept_event()
		elif _is_drawing:
			_draw_stroke_to(mm.position)
			accept_event()
		else:
			_hover_pending = true
			_hover_pending_pos = mm.position
			accept_event()


func _push_undo_step() -> void:
	if _any_tex_dirty:
		_BrushEngine.flush_dirty_textures(_targets)
		_any_tex_dirty = false
	_BrushEngine.push_undo_step(
		_targets, _multi_undo_stack, _multi_redo_stack, MAX_UNDO,
		{"undo": _multi_glow_undo_stack, "redo": _multi_glow_redo_stack}
	)
	_update_history_buttons()


func _do_undo() -> void:
	if _decal_mode_active:
		return
	if _overlay_active:
		_cancel_overlay()
		return
	if _shape_dragging:
		_cancel_shape_drag()
		return
	if _any_tex_dirty:
		_BrushEngine.flush_dirty_textures(_targets)
		_any_tex_dirty = false
	if not _BrushEngine.apply_history_step(
		_targets, _multi_undo_stack, _multi_redo_stack,
		{"from": _multi_glow_undo_stack, "to": _multi_glow_redo_stack}
	):
		return
	if _active_target_idx >= 0 and _active_target_idx < _targets.size():
		_img = _targets[_active_target_idx]["img"]
		_tex = _targets[_active_target_idx]["tex"]
	for td in _targets:
		td["_bytes_dirty"] = true
	_dilate_dirty_targets(true)
	_update_history_buttons()
	_update_arena_weight_indicator(true)


func _do_redo() -> void:
	if _overlay_active or _shape_dragging:
		return
	if _any_tex_dirty:
		_BrushEngine.flush_dirty_textures(_targets)
		_any_tex_dirty = false
	if not _BrushEngine.apply_history_step(
		_targets, _multi_redo_stack, _multi_undo_stack,
		{"from": _multi_glow_redo_stack, "to": _multi_glow_undo_stack}
	):
		return
	if _active_target_idx >= 0 and _active_target_idx < _targets.size():
		_img = _targets[_active_target_idx]["img"]
		_tex = _targets[_active_target_idx]["tex"]
	for td in _targets:
		td["_bytes_dirty"] = true
	_dilate_dirty_targets(true)
	_update_history_buttons()
	_update_arena_weight_indicator(true)


func _get_pixel_at_pos(screen_pos: Vector2) -> Vector2i:
	_hover_has_3d = false
	if _vp == null or _cam == null or _img == null:
		return Vector2i(-1000, -1000)
	var w3d: World3D = _vp.find_world_3d()
	if w3d == null:
		w3d = _vp.world_3d
	if w3d == null or w3d.direct_space_state == null:
		return Vector2i(-1000, -1000)

	var ray_pos := _to_vp_pos(screen_pos)
	var from := _cam.project_ray_origin(ray_pos)
	var dir := _cam.project_ray_normal(ray_pos)
	var ray_len := maxf(70.0, _max_cam_dist * 2.5)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * ray_len)
	var hit := w3d.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return Vector2i(-1000, -1000)

	var collider = hit.get("collider")
	if collider != null and collider.has_meta("t_idx"):
		var tidx: int = int(collider.get_meta("t_idx"))
		if tidx != _active_target_idx:
			_activate_target(tidx)

	if _active_target_idx < 0 or _active_target_idx >= _targets.size() or _preview_mesh == null:
		return Vector2i(-1000, -1000)

	var hit_pos: Vector3 = hit["position"]
	var face_idx: int = int(hit.get("face_index", -1))
	var hit_local := _preview_mesh.to_local(hit_pos)
	var nrm_local := (_preview_mesh.global_transform.basis.inverse() * (hit.get("normal", Vector3.UP) as Vector3)).normalized()
	var from_l := _preview_mesh.to_local(from)
	var dir_l := (_preview_mesh.global_transform.basis.inverse() * dir).normalized()

	var active_td: Dictionary = _targets[_active_target_idx]
	var pick := _BrushEngine.pick_uv_fast(active_td, from_l, dir_l, hit_local, nrm_local, face_idx)
	if not bool(pick.get("ok", false)):
		return Vector2i(-1000, -1000)

	var uv: Vector2 = pick["uv"]
	_set_hover_basis(pick["pos"], pick["nrm"])
	var px := clampi(int(uv.x * float(_img_w)), 0, _img_w - 1)
	var py := clampi(int(uv.y * float(_img_h)), 0, _img_h - 1)
	return Vector2i(px, py)


func _set_hover_basis(pos_l: Vector3, nrm_l: Vector3) -> void:
	_hover_has_3d = true
	_hover_pos_3d = pos_l
	var n := nrm_l.normalized() if nrm_l.length_squared() > 1e-8 else Vector3.UP
	_hover_nrm_3d = n
	if absf(n.y) > 0.92:
		_hover_tan_3d = Vector3.RIGHT
		_hover_bitan_3d = Vector3(0.0, 0.0, signf(n.y))
	else:
		_hover_tan_3d = Vector3(-n.z, 0.0, n.x).normalized()
		_hover_bitan_3d = n.cross(_hover_tan_3d).normalized()
	_sync_hover_to_all_grid_mats()


func _draw_stroke_to(to_pos: Vector2) -> void:
	var from_pos: Vector2 = _last_draw_screen_pos
	_last_draw_screen_pos = to_pos
	if _current_tool == TOOL.PICKER:
		_draw_at_pos(to_pos)
		return
	var dist: float = from_pos.distance_to(to_pos)
	if dist < 2.0:
		_draw_at_pos(to_pos)
		return
	var is_spray := (_current_tool == TOOL.SPRAY)
	var step_dist := maxf(4.0, float(_brush_size) * 0.45) if is_spray else maxf(3.0, float(_brush_size) * 0.6)
	var steps: int = clampi(int(ceil(dist / step_dist)), 1, 16)
	var is_draw_tool := (_current_tool == TOOL.PEN or is_spray)
	var c := _current_color if is_draw_tool else Color(0, 0, 0, 0)
	var prev_px := Vector2i(-1000, -1000)
	var prev_tidx := -1
	var any_drawn := false
	for s in range(1, steps + 1):
		var sp := from_pos.lerp(to_pos, float(s) / float(steps))
		var px_info := _get_pixel_at_pos(sp)
		if px_info.x >= 0 and px_info.y >= 0:
			if not is_spray and _brush_size <= 1 and px_info == prev_px and _active_target_idx == prev_tidx:
				continue
			prev_px = px_info
			prev_tidx = _active_target_idx
			_apply_brush(px_info.x, px_info.y, c, true)
			any_drawn = true
	if any_drawn:
		_any_tex_dirty = true


func _draw_at_pos(screen_pos: Vector2) -> void:
	_last_draw_screen_pos = screen_pos
	var px_info := _get_pixel_at_pos(screen_pos)
	if px_info.x < 0 or px_info.y < 0:
		return
	var px := px_info.x
	var py := px_info.y

	if _current_tool == TOOL.PICKER:
		var picked_col := _img.get_pixel(px, py)
		if picked_col.a < 0.05:
			picked_col = _base_color
		_select_color(picked_col, true)
		_set_tool(TOOL.PEN)
		return

	var is_draw_tool := (_current_tool == TOOL.PEN or _current_tool == TOOL.SPRAY)
	var c := _current_color if is_draw_tool else Color(0, 0, 0, 0)
	_apply_brush(px, py, c, true)
	_any_tex_dirty = true


static func _barycentric_weights(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	return _BrushMath.barycentric_weights(p, a, b, c)


static func is_pixel_in_brush(dx: int, dy: int, sz: int, shape: BRUSH_SHAPE) -> bool:
	return _BrushMath.is_pixel_in_brush(dx, dy, sz, shape)


func _apply_pixel_color_to_target(td: Dictionary, px: int, py: int, c: Color) -> void:
	var im: Image = td.get("img")
	if im == null or px < 0 or px >= im.get_width() or py < 0 or py >= im.get_height():
		return
	if _current_tool == TOOL.PEN and _brush_pattern > 0 and c.a > 0.01:
		im.set_pixel(px, py, _BrushMath.get_pattern_pixel_color(px, py, c, _brush_pattern, _brush_pat_scale))
	else:
		im.set_pixel(px, py, c)
	td["modified"] = true
	td["undo_dirty"] = true
	td["tex_dirty"] = true


func _apply_pixel_color(px: int, py: int, c: Color) -> void:
	if _active_target_idx >= 0 and _active_target_idx < _targets.size():
		_apply_pixel_color_to_target(_targets[_active_target_idx], px, py, c)
	elif _img != null:
		_img.set_pixel(px, py, c)


func _apply_brush(px: int, py: int, c: Color, defer_tex_update: bool = false, _touched_targets: Dictionary = {}) -> void:
	var b_mode := _BrushEngine.BRUSH_MODE_MARKER
	if _current_tool == TOOL.SPRAY:
		b_mode = _BrushEngine.BRUSH_MODE_SPRAY
	elif _current_tool == TOOL.ERASER or c.a <= 0.005:
		b_mode = _BrushEngine.BRUSH_MODE_ERASER
	var is_draw := (b_mode != _BrushEngine.BRUSH_MODE_ERASER)
	var touched := _BrushEngine.apply_brush(
		_targets, _active_target_idx, px, py, c,
		is_draw, _brush_size, int(_brush_shape),
		_brush_pattern, _brush_pat_scale,
		_hover_has_3d, _hover_pos_3d, _hover_nrm_3d, _hover_tan_3d, _hover_bitan_3d,
		_paint_smooth, b_mode, _brush_neon, _spray_tick,
		_sym_x, _sym_y, _sym_z, _preview_aabb.get_center()
	)
	_spray_tick += 1
	if touched:
		for td_t in _targets:
			if bool(td_t.get("tex_dirty", false)) or bool(td_t.get("glow_dirty", false)):
				td_t["_bytes_dirty"] = true
				td_t["pad_dirty"] = true
		if defer_tex_update:
			_any_tex_dirty = true
		else:
			_BrushEngine.flush_dirty_textures(_targets)
			_any_tex_dirty = false


func _update_camera() -> void:
	if _cam == null:
		return
	var rot_basis := Basis.from_euler(Vector3(_cam_pitch, _cam_yaw, 0.0), EULER_ORDER_YXZ)
	var offset := rot_basis * Vector3(0.0, 0.0, _cam_dist)
	_cam.global_transform = Transform3D(rot_basis, _cam_target + offset)
	if _overlay_active and _overlay_gizmo != null:
		if _cam.is_inside_tree():
			_overlay_gizmo.sync_state(_build_overlay_state())
		else:
			_overlay_gizmo_dirty = true


func _reset_camera() -> void:
	_cam_yaw = 0.7
	_cam_pitch = 0.4
	_cam_dist = maxf(_preview_aabb.size.length() * 1.5, 2.2)
	_cam_target = Vector3.ZERO
	if _slider_zoom != null:
		_slider_zoom.value = _cam_dist
	_update_camera()


func _set_tool(t: TOOL) -> void:
	if _shape_dragging:
		_cancel_shape_drag()
	_current_tool = t
	_update_tool_buttons()


func _update_tool_buttons() -> void:
	_PainterUi.style_toggle_btn(_btn_pen, _current_tool == TOOL.PEN, _UITokens.ACCENT_PRIMARY)
	_PainterUi.style_toggle_btn(_btn_spray, _current_tool == TOOL.SPRAY, _UITokens.ACCENT_PRIMARY)
	_PainterUi.style_toggle_btn(_btn_fill, _current_tool == TOOL.FILL, _UITokens.ACCENT_PRIMARY)
	_PainterUi.style_toggle_btn(_btn_shape, _current_tool == TOOL.SHAPE, _UITokens.ACCENT_PRIMARY)
	_PainterUi.style_toggle_btn(_btn_eraser, _current_tool == TOOL.ERASER, _UITokens.ACCENT_PRIMARY)
	_PainterUi.style_toggle_btn(_btn_picker, _current_tool == TOOL.PICKER, _UITokens.ACCENT_PRIMARY)
	if _paint_brush_core_box != null:
		_paint_brush_core_box.visible = (_current_tool != TOOL.FILL and _current_tool != TOOL.PICKER)
	if _paint_shapes_hb != null:
		_paint_shapes_hb.visible = (_current_tool == TOOL.PEN or _current_tool == TOOL.SPRAY or _current_tool == TOOL.ERASER)
	if _btn_neon != null:
		_btn_neon.visible = (_current_tool != TOOL.ERASER and _current_tool != TOOL.PICKER)
	if _picker_hint_lbl != null:
		_picker_hint_lbl.visible = (_current_tool == TOOL.PICKER)
	if _fill_opts_box:
		_fill_opts_box.visible = (_current_tool == TOOL.FILL)
	if _shape_opts_box:
		_shape_opts_box.visible = (_current_tool == TOOL.SHAPE)
	if _pattern_box:
		_pattern_box.visible = (_current_tool != TOOL.ERASER and _current_tool != TOOL.PICKER)
	if _pat_scale_row != null:
		_pat_scale_row.visible = (_brush_pattern != 0)
	_PainterUi.style_toggle_btn(_btn_fill_flood, _fill_submode == FILL_SUBMODE.FLOOD, _UITokens.ACCENT_PRIMARY)
	_PainterUi.style_toggle_btn(_btn_fill_grad, _fill_submode == FILL_SUBMODE.GRADIENT, _UITokens.ACCENT_PRIMARY)
	if _lbl_fill_tol:
		_lbl_fill_tol.visible = (_fill_submode == FILL_SUBMODE.FLOOD)
	if _slider_fill_tol:
		_slider_fill_tol.visible = (_fill_submode == FILL_SUBMODE.FLOOD)
	if _chk_grad_transp:
		_chk_grad_transp.visible = (_fill_submode == FILL_SUBMODE.GRADIENT)
	if _grad_color_btn:
		_grad_color_btn.visible = (_fill_submode == FILL_SUBMODE.GRADIENT) and not _gradient_to_transparent
	_PainterUi.style_toggle_btn(_btn_shape_line, _shape_kind == SHAPE_KIND.LINE, _UITokens.ACCENT_PRIMARY)
	_PainterUi.style_toggle_btn(_btn_shape_rect, _shape_kind == SHAPE_KIND.RECT, _UITokens.ACCENT_PRIMARY)
	_PainterUi.style_toggle_btn(_btn_shape_circle, _shape_kind == SHAPE_KIND.CIRCLE, _UITokens.ACCENT_PRIMARY)
	if _chk_shape_filled:
		_chk_shape_filled.visible = (_shape_kind != SHAPE_KIND.LINE)


func _set_fill_submode(mode: int) -> void:
	if _shape_dragging:
		_cancel_shape_drag()
	_fill_submode = mode
	_update_tool_buttons()


func _set_shape_kind(kind: int) -> void:
	if _shape_dragging:
		_cancel_shape_drag()
	_shape_kind = kind
	_update_tool_buttons()


func _set_edge_smooth(smooth: bool, mark_modified: bool = true) -> void:
	_paint_smooth = smooth
	var flt_str := "linear" if smooth else "nearest"
	for td in _targets:
		td["paint_filter"] = flt_str
		var p_mat := td.get("prev_mat") as ShaderMaterial
		if p_mat != null:
			p_mat.set_shader_parameter("paint_use_nearest", not smooth)
		if mark_modified:
			td["modified"] = true
			td["_bytes_dirty"] = true
	if mark_modified:
		_surface_modified = true
	_update_edge_mode_ui()


func _update_edge_mode_ui() -> void:
	if _btn_edge_mode == null:
		return
	if _paint_smooth:
		_btn_edge_mode.text = I18nScript.t("Edge: Smooth")
		_PainterUi.style_toggle_btn(_btn_edge_mode, true, Color("#39D3FF"))
	else:
		_btn_edge_mode.text = I18nScript.t("Edge: Pixel")
		_PainterUi.style_toggle_btn(_btn_edge_mode, true, Color("#FFC857"))


func _set_brush_neon(on: bool) -> void:
	_brush_neon = on
	_update_neon_ui()


func _update_neon_ui() -> void:
	if _btn_neon == null:
		return
	_btn_neon.text = I18nScript.t("Neon (N): ON") if _brush_neon else I18nScript.t("Neon (N): Off")
	_PainterUi.style_toggle_btn(_btn_neon, _brush_neon, _UITokens.ACCENT_PRIMARY)


func _set_symmetry(sx: bool, sy: bool, sz: bool) -> void:
	_sym_x = sx
	_sym_y = sy
	_sym_z = sz
	_update_symmetry_ui()


func _update_symmetry_ui() -> void:
	var sym_accent := Color("#39D3FF")
	_PainterUi.style_toggle_btn(_btn_sym_x, _sym_x, sym_accent)
	_PainterUi.style_toggle_btn(_btn_sym_y, _sym_y, sym_accent)
	_PainterUi.style_toggle_btn(_btn_sym_z, _sym_z, sym_accent)


func _apply_flood_fill_at(screen_pos: Vector2) -> bool:
	var px_info := _get_pixel_at_pos(screen_pos)
	if px_info.x < 0 or px_info.y < 0:
		return false
	_push_undo_step()
	var ok := _BrushEngine.apply_flood_fill(
		_targets, _active_target_idx, px_info.x, px_info.y,
		_current_color, _fill_tolerance, _brush_neon,
		_hover_has_3d, _hover_pos_3d, _hover_nrm_3d,
		_sym_x, _sym_y, _sym_z, _preview_aabb.get_center()
	)
	if ok:
		for td in _targets:
			if bool(td.get("tex_dirty", false)) or bool(td.get("glow_dirty", false)):
				td["_bytes_dirty"] = true
				td["pad_dirty"] = true
		_BrushEngine.flush_dirty_textures(_targets)
		_any_tex_dirty = false
		_dilate_dirty_targets(true)
		_update_arena_weight_indicator(true)
	else:
		if not _multi_undo_stack.is_empty():
			_multi_undo_stack.pop_back()
		if not _multi_glow_undo_stack.is_empty():
			_multi_glow_undo_stack.pop_back()
		_update_history_buttons()
	return ok


func _begin_shape_drag(screen_pos: Vector2, shift_held: bool) -> bool:
	var px_info := _get_pixel_at_pos(screen_pos)
	if px_info.x < 0 or px_info.y < 0 or not _hover_has_3d:
		return false
	if _active_target_idx < 0 or _active_target_idx >= _targets.size():
		return false
	var active_mi := _targets[_active_target_idx].get("mesh_instance") as MeshInstance3D
	if active_mi == null:
		return false
	_push_undo_step()
	_shape_base_imgs.clear()
	_shape_base_glows.clear()
	_shape_base_modified.clear()
	_shape_base_undo_dirty.clear()
	for td in _targets:
		var im := td.get("img") as Image
		_shape_base_imgs.append(im.duplicate() if im != null else null)
		var gim := td.get("glow_img") as Image
		_shape_base_glows.append(gim.duplicate() if (gim != null and bool(td.get("has_neon", false))) else null)
		_shape_base_modified.append(bool(td.get("modified", false)))
		_shape_base_undo_dirty.append(bool(td.get("undo_dirty", false)))
		td["_preview_touched"] = false

	_shape_start_pivot = active_mi.transform * _hover_pos_3d
	_shape_start_nrm = (active_mi.transform.basis * _hover_nrm_3d).normalized()
	_shape_start_tan = (active_mi.transform.basis * _hover_tan_3d).normalized()
	_shape_start_bitan = (active_mi.transform.basis * _hover_bitan_3d).normalized()
	_shape_cur_mouse = screen_pos
	_shape_shift_held = shift_held
	_shape_dragging = true
	_shape_preview_dirty = true
	return true


func _resolve_shape_end_pivot(screen_pos: Vector2) -> Vector3:
	var hit := _raycast_mesh_surface(screen_pos)
	if not hit.is_empty():
		var hn: Vector3 = hit.get("pivot_nrm", Vector3.ZERO)
		if hn.dot(_shape_start_nrm) > 0.25:
			return hit.get("pivot_pos", _shape_start_pivot) as Vector3
	if _cam != null and _pivot != null and _cam.is_inside_tree() and _pivot.is_inside_tree():
		var ray_pos := _to_vp_pos(screen_pos)
		var from_w := _cam.project_ray_origin(ray_pos)
		var dir_w := _cam.project_ray_normal(ray_pos)
		var from_p := _pivot.to_local(from_w)
		var dir_p := (_pivot.global_transform.basis.inverse() * dir_w).normalized()
		var pl := Plane(_shape_start_nrm, _shape_start_pivot)
		var res = pl.intersects_ray(from_p, dir_p)
		if res is Vector3:
			return res as Vector3
	return _shape_start_pivot


func _render_shape_preview() -> void:
	if not _shape_dragging:
		return
	var end_piv := _resolve_shape_end_pivot(_shape_cur_mouse)
	if _current_tool == TOOL.FILL and _fill_submode == FILL_SUBMODE.GRADIENT:
		var end_col := Color(_current_color.r, _current_color.g, _current_color.b, 0.0) if _gradient_to_transparent else _gradient_end_color
		_BrushEngine.apply_gradient(
			_targets, _shape_start_pivot, end_piv, _shape_start_nrm,
			_current_color, end_col, _brush_neon,
			_sym_x, _sym_y, _sym_z, _preview_aabb.get_center(),
			_shape_base_imgs, _shape_base_glows
		)
	elif _current_tool == TOOL.SHAPE:
		_BrushEngine.apply_shape(
			_targets, _shape_kind, _shape_start_pivot, end_piv,
			_shape_start_nrm, _shape_start_tan, _shape_start_bitan,
			_current_color, _brush_size, _shape_filled, _paint_smooth, _shape_shift_held, _brush_neon,
			_sym_x, _sym_y, _sym_z, _preview_aabb.get_center(),
			_shape_base_imgs, _shape_base_glows
		)
	_any_tex_dirty = true


func _finish_shape_drag(screen_pos: Vector2, shift_held: bool) -> void:
	if not _shape_dragging:
		return
	_shape_cur_mouse = screen_pos
	_shape_shift_held = shift_held
	_shape_preview_dirty = false
	_render_shape_preview()
	for td in _targets:
		if bool(td.get("tex_dirty", false)) or bool(td.get("glow_dirty", false)):
			td["_bytes_dirty"] = true
			td["pad_dirty"] = true
	_BrushEngine.flush_dirty_textures(_targets)
	_any_tex_dirty = false
	_dilate_dirty_targets(true)
	_shape_dragging = false
	_shape_base_imgs.clear()
	_shape_base_glows.clear()
	_shape_base_modified.clear()
	_shape_base_undo_dirty.clear()
	for td in _targets:
		td.erase("_preview_touched")
	_update_history_buttons()
	_update_arena_weight_indicator(true)


func _cancel_shape_drag() -> void:
	if not _shape_dragging:
		return
	_BrushEngine.restore_snapshots(_targets, _shape_base_imgs, _shape_base_glows)
	var n_m := mini(_targets.size(), _shape_base_modified.size())
	for ti in range(n_m):
		_targets[ti]["modified"] = _shape_base_modified[ti]
		_targets[ti]["undo_dirty"] = _shape_base_undo_dirty[ti]
		_targets[ti].erase("_preview_touched")
	if not _multi_undo_stack.is_empty():
		_multi_undo_stack.pop_back()
	if not _multi_glow_undo_stack.is_empty():
		_multi_glow_undo_stack.pop_back()
	_shape_dragging = false
	_shape_preview_dirty = false
	_any_tex_dirty = false
	_shape_base_imgs.clear()
	_shape_base_glows.clear()
	_shape_base_modified.clear()
	_shape_base_undo_dirty.clear()
	_update_history_buttons()


func _set_brush_size(sz: int) -> void:
	_brush_size = clampi(sz, 1, 48)
	if _lbl_brush_size:
		_lbl_brush_size.text = I18nScript.t("Size: %d px") % _brush_size
	if _slider_brush_size and int(_slider_brush_size.value) != _brush_size:
		_slider_brush_size.value = _brush_size
	_set_all_grid_param("brush_size", _brush_size)


func _clear_texture() -> void:
	if _decal_mode_active:
		_finish_decal_edit()
	elif _overlay_active:
		_cancel_overlay()
	if _shape_dragging:
		_cancel_shape_drag()
	_push_undo_step()
	for td in _targets:
		var im: Image = td.get("img")
		if im != null:
			im.fill(Color(0, 0, 0, 0))
			(td["tex"] as ImageTexture).update(im)
			td["modified"] = true
			td["undo_dirty"] = true
			td["tex_dirty"] = false
			td["_bytes_dirty"] = true
		var gim: Image = td.get("glow_img") as Image
		if gim != null:
			gim.fill(Color(0, 0, 0, 1))
			var gtex := td.get("glow_tex") as ImageTexture
			if gtex != null:
				gtex.update(gim)
			td["has_neon"] = false
			td["glow_dirty"] = false
			td["glow_undo_dirty"] = true
	_any_tex_dirty = false
	_update_history_buttons()
	_update_arena_weight_indicator(true)


# ==============================================================================
# Наложение изображений (GPU-превью + гизмо + быстрое запекание)
# ==============================================================================

func _open_image_dialog() -> void:
	_file_dialog_mode = "overlay"
	if _overlay_file_dialog != null:
		_overlay_file_dialog.popup_centered_ratio(0.7)


func _on_image_file_selected(path: String) -> void:
	var mode := _file_dialog_mode
	_file_dialog_mode = "overlay"
	if not FileAccess.file_exists(path):
		_show_message(I18nScript.t("Selected file does not exist."))
		return
	var fa := FileAccess.open(path, FileAccess.READ)
	if fa == null:
		_show_message(I18nScript.t("Failed to open file for reading."))
		return
	var fsize := fa.get_length()
	fa.close()
	if fsize > 50 * 1024 * 1024:
		_show_message(I18nScript.t("File size exceeds 50 MB (%d MB). Choose a smaller file.") % int(fsize / (1024 * 1024)))
		return
	if mode == "base_tex":
		_import_base_texture_from_file(path)
		return
	var raw_img := Image.load_from_file(path)
	if raw_img == null or raw_img.is_empty():
		_show_message(I18nScript.t("Failed to read image: unsupported format."))
		return
	var orig_w := raw_img.get_width()
	var orig_h := raw_img.get_height()
	if orig_w > 16384 or orig_h > 16384:
		_show_message(I18nScript.t("Image resolution exceeds 16K (max 16384x16384)."))
		return

	if mode == "sticker":
		_import_sticker_from_loaded_image(raw_img, path.get_file().get_basename())
		return

	var opt_res := _TextureLib.optimize_user_photo(raw_img, 1024)
	if bool(opt_res.get("ok", false)) and opt_res.get("img") is Image:
		raw_img = opt_res["img"] as Image
	else:
		raw_img.convert(Image.FORMAT_RGBA8)

	_start_overlay(raw_img, orig_w, orig_h, path.get_file(), true, path.get_file().get_basename())


func _show_message(msg: String) -> void:
	var dlg := AcceptDialog.new()
	dlg.title = I18nScript.t("Warning")
	dlg.dialog_text = msg
	add_child(dlg)
	dlg.popup_centered()
	dlg.confirmed.connect(func(): dlg.queue_free())
	dlg.canceled.connect(func(): dlg.queue_free())


func _start_overlay(
	img: Image,
	orig_w: int,
	orig_h: int,
	filename: String,
	can_save_sticker: bool = false,
	source_name: String = ""
) -> void:
	if _shape_dragging:
		_cancel_shape_drag()
	if _decal_mode_active:
		_finish_decal_edit()
	elif _overlay_active:
		_cancel_overlay()
	if _any_tex_dirty:
		_BrushEngine.flush_dirty_textures(_targets)
		_any_tex_dirty = false
	_hover_pending = false
	_hover_has_3d = false
	_hover_px = Vector2i(-1000, -1000)
	_set_all_grid_param("hover_valid", false)

	_loaded_img = img
	_overlay_mips.clear()
	_overlay_tex = _OverlayGpu.create_overlay_texture(_loaded_img)
	_overlay_cpu_dirty = false
	_overlay_neon = false
	_overlay_can_save_sticker = can_save_sticker
	_overlay_saved_to_stickers = false
	_overlay_is_text = false
	_text_has_content = true
	_overlay_source_name = source_name if not source_name.is_empty() else filename.get_basename()

	for td in _targets:
		var im: Image = td.get("img")
		if im != null:
			td["base_img_before_overlay"] = im.duplicate()
	_base_img_before_overlay = _targets[_active_target_idx]["base_img_before_overlay"] if _active_target_idx < _targets.size() else (_img.duplicate() if _img != null else null)
	_overlay_active = true

	var aabb_sz := _preview_aabb.size
	var max_dim := maxf(aabb_sz.x, maxf(aabb_sz.y, aabb_sz.z))

	_snap_overlay_to_surface()

	var px_sz: float = _GameRules.PIXEL_SIZE
	_overlay_base_size = Vector2(float(img.get_width()) * px_sz, float(img.get_height()) * px_sz)

	_overlay_offset = Vector2.ZERO
	_overlay_scale_all = 1.0
	_overlay_scale_x = 1.0
	_overlay_scale_y = 1.0
	_overlay_rot = 0.0
	_overlay_flip_x = false
	_overlay_flip_y = false
	_overlay_opacity = 1.0
	_overlay_tile = false
	_overlay_mode = OVERLAY_MODE.PROJECTION
	if _can_use_wrap_mode() and _active_target_idx >= 0 and _active_target_idx < _targets.size():
		if _OverlayBaker.is_target_smooth_wrappable(_targets[_active_target_idx]):
			_overlay_mode = OVERLAY_MODE.WRAP
	_overlay_drag_mode = OVERLAY_DRAG.NONE
	_is_dragging_overlay = false

	var off_max := maxf(5.0, maxf(max_dim, maxf(_overlay_base_size.x, _overlay_base_size.y)) * 1.5)
	if _slider_overlay_offset_x != null:
		_slider_overlay_offset_x.min_value = -off_max
		_slider_overlay_offset_x.max_value = off_max
	if _slider_overlay_offset_y != null:
		_slider_overlay_offset_y.min_value = -off_max
		_slider_overlay_offset_y.max_value = off_max

	_OverlayGpu.attach_to_targets(_targets, _overlay_tex)
	if _overlay_gizmo != null:
		_overlay_gizmo.set_active(true)

	_update_overlay_ui_controls(orig_w, orig_h, filename)
	_update_overlay_neon_ui()
	_update_overlay_save_sticker_ui()
	_sync_text_overlay_ui()
	_sync_left_panel_mode()
	_update_history_buttons()
	_update_overlay_preview()


func _sync_overlay_behavior_toggles() -> void:
	var chk_hd := _overlay_panel_refs.get("chk_hd") as CheckBox
	if chk_hd != null:
		chk_hd.set_pressed_no_signal(_overlay_hd_bake)
	var chk_og := _overlay_panel_refs.get("chk_grab") as CheckBox
	if chk_og != null:
		chk_og.set_pressed_no_signal(_overlay_drag_grab_mode)
	var chk_oos := _overlay_panel_refs.get("chk_one_side") as CheckBox
	if chk_oos != null:
		chk_oos.set_pressed_no_signal(_overlay_resize_one_side)
	var chk_dg := _decal_panel_refs.get("chk_grab") as CheckBox
	if chk_dg != null:
		chk_dg.set_pressed_no_signal(_overlay_drag_grab_mode)
	var chk_dos := _decal_panel_refs.get("chk_one_side") as CheckBox
	if chk_dos != null:
		chk_dos.set_pressed_no_signal(_overlay_resize_one_side)
	var chk_dhd := _decal_panel_refs.get("chk_hd") as CheckBox
	if chk_dhd != null:
		chk_dhd.set_pressed_no_signal(_decal_hd_bake)


func _update_overlay_neon_ui() -> void:
	var btn := _overlay_panel_refs.get("btn_neon") as Button
	if btn == null:
		return
	btn.set_pressed_no_signal(_overlay_neon)
	btn.text = I18nScript.t("Neon glow: ON") if _overlay_neon else I18nScript.t("Neon glow: OFF")
	_PainterUi.style_toggle_btn(btn, _overlay_neon, _UITokens.ACCENT_PRIMARY)


func _update_overlay_save_sticker_ui() -> void:
	var btn := _overlay_panel_refs.get("btn_save_sticker") as Button
	if btn == null:
		return
	btn.visible = _overlay_can_save_sticker
	if _overlay_saved_to_stickers:
		btn.text = I18nScript.t("Saved to \"My Stickers\" ✓")
		btn.disabled = true
	else:
		btn.text = I18nScript.t("Save to \"My Stickers\"")
		btn.disabled = false


func _save_current_overlay_to_stickers() -> Dictionary:
	if _loaded_img == null or _loaded_img.is_empty():
		return {}
	var s_name := _overlay_source_name if not _overlay_source_name.is_empty() else I18nScript.t("Sticker")
	var rec := _TextureLib.build_sticker_from_image(_loaded_img, s_name, "", _TextureLib.DEFAULT_IMPORT_DIM)
	if rec.is_empty():
		_show_message(I18nScript.t("Failed to prepare sticker from image."))
		return {}
	if str(rec.get("kind", "")).is_empty():
		rec["kind"] = "sticker"
	var tid := str(rec["id"])
	_added_sticker_textures[tid] = rec
	var cur_tex_dict: Dictionary = _TextureLib.get_textures()
	if not cur_tex_dict.has(tid):
		var tcopy := cur_tex_dict.duplicate(false)
		tcopy[tid] = rec
		_TextureLib.set_textures(tcopy)
	_DecalPackLib.save_user_sticker(rec)
	_overlay_saved_to_stickers = true
	_update_overlay_save_sticker_ui()
	_show_toast(I18nScript.t("Saved to \"My Stickers\""))
	_refresh_stickers_drawer()
	return rec


func _build_overlay_panel() -> void:
	var parent_host: Control = _left_body if _left_body != null else self
	var refs := _PainterUi.build_overlay_panel(parent_host, {
		"on_mode_proj": func(): _set_overlay_mode(OVERLAY_MODE.PROJECTION),
		"on_mode_wrap": func(): _set_overlay_mode(OVERLAY_MODE.WRAP),
		"on_hd_toggled": func(on: bool):
			_overlay_hd_bake = on
			_sync_overlay_behavior_toggles(),
		"on_grab_toggled": func(on: bool):
			_overlay_drag_grab_mode = on
			_sync_overlay_behavior_toggles(),
		"on_one_side_toggled": func(on: bool):
			_overlay_resize_one_side = on
			_sync_overlay_behavior_toggles(),
		"on_neon_toggled": func(on: bool):
			_overlay_neon = on
			_update_overlay_neon_ui(),
		"on_save_to_stickers": _save_current_overlay_to_stickers,
		"on_tile_toggled": func(pressed: bool):
			if _overlay_tile != pressed:
				_overlay_tile = pressed
				_update_tile_button_ui()
				_update_overlay_preview(),
		"on_scale_all": func(v: float):
			_overlay_scale_all = v
			_update_overlay_preview(),
		"on_scale_x": func(v: float):
			_overlay_scale_x = v
			_update_overlay_preview(),
		"on_scale_y": func(v: float):
			_overlay_scale_y = v
			_update_overlay_preview(),
		"on_offset_x": func(v: float):
			_overlay_offset.x = v
			_update_overlay_preview(),
		"on_offset_y": func(v: float):
			_overlay_offset.y = v
			_update_overlay_preview(),
		"on_rot": func(v: float):
			_overlay_rot = v
			_update_overlay_preview(),
		"on_rot90": func():
			_overlay_rot = wrapf(_overlay_rot + 90.0, -180.0, 180.0)
			_PainterUi.set_slider_silent(_slider_overlay_rot, _overlay_rot)
			_update_overlay_preview(),
		"on_flip_x": func():
			_overlay_flip_x = not _overlay_flip_x
			_update_overlay_flip_ui()
			_update_overlay_preview(),
		"on_flip_y": func():
			_overlay_flip_y = not _overlay_flip_y
			_update_overlay_flip_ui()
			_update_overlay_preview(),
		"on_fit": _fit_overlay_to_face,
		"on_reset": _reset_overlay_transform,
		"on_1to1": func():
			_overlay_scale_all = 1.0
			_overlay_scale_x = 1.0
			_overlay_scale_y = 1.0
			_sync_overlay_sliders_from_state()
			_update_overlay_preview(),
		"on_opacity": func(v: float):
			_overlay_opacity = v
			_update_overlay_preview(),
		"on_bake": _bake_overlay,
		"on_cancel": _cancel_overlay,
		"on_text_changed": func():
			if _text_ui_syncing:
				return
			var te := _overlay_panel_refs.get("text_edit") as TextEdit
			if te != null:
				_text_content = te.text
				_refresh_live_text_overlay(),
		"on_text_font_selected": func(style_idx: int):
			_text_font_style = clampi(style_idx, _TextRenderer.STYLE_OSWALD, _TextRenderer.STYLE_ROBOTO_WIDE)
			_sync_text_overlay_ui()
			_refresh_live_text_overlay(),
		"on_text_align_selected": func(align_val: int):
			_text_align = align_val
			_sync_text_overlay_ui()
			_refresh_live_text_overlay(),
		"on_text_color_changed": func(c: Color):
			_text_color = c
			_refresh_live_text_overlay(),
		"on_text_outline_size": func(v: float):
			_text_outline_size = clampi(roundi(v), 0, 16)
			_refresh_live_text_overlay(),
		"on_text_outline_color_changed": func(c: Color):
			_text_outline_color = c
			_refresh_live_text_overlay(),
	})
	_overlay_panel_refs = refs
	_overlay_panel = refs["panel"]
	_lbl_overlay_info = refs["lbl_info"]
	_btn_overlay_mode_proj = refs["btn_mode_proj"]
	_btn_overlay_mode_wrap = refs["btn_mode_wrap"]
	_btn_overlay_tile = refs["btn_tile"]
	_btn_overlay_flip_x = refs["btn_flip_x"]
	_btn_overlay_flip_y = refs["btn_flip_y"]
	_slider_overlay_scale_all = refs["slider_scale_all"]
	_slider_overlay_scale_x = refs["slider_scale_x"]
	_slider_overlay_scale_y = refs["slider_scale_y"]
	_slider_overlay_offset_x = refs["slider_offset_x"]
	_slider_overlay_offset_y = refs["slider_offset_y"]
	_slider_overlay_rot = refs["slider_rot"]
	_slider_overlay_opacity = refs["slider_opacity"]
	_sync_overlay_behavior_toggles()
	_sync_text_overlay_ui()


func _render_text_image() -> Image:
	var im := _TextRenderer.render_text(_text_content, {
		"font_style": _text_font_style,
		"font_size": 72,
		"text_color": _text_color,
		"outline_size": _text_outline_size,
		"outline_color": _text_outline_color,
		"align": _text_align,
		"padding": 8,
	})
	if im != null and not im.is_empty():
		_MeshUnwrap.bleed_transparent_rgb(im, 2)
	return im


func _sync_text_overlay_ui() -> void:
	if _overlay_panel_refs.is_empty():
		return
	var is_txt := _overlay_is_text
	var head_title := _overlay_panel_refs.get("head_title") as Label
	if head_title != null:
		head_title.text = I18nScript.t("TEXT ON OBJECT") if is_txt else I18nScript.t("PHOTO OVERLAY")
	var head_hint := _overlay_panel_refs.get("head_hint") as Label
	if head_hint != null:
		head_hint.text = (
			I18nScript.t("Enter text below • Drag on the object and rotate using handles (Shift: 15°)")
			if is_txt else
			I18nScript.t("Drag photo with mouse • Pull frame and rotation ring (Shift: 15°)")
		)
	var text_card := _overlay_panel_refs.get("text_card") as Control
	if text_card != null:
		text_card.visible = is_txt
	var chk_hd := _overlay_panel_refs.get("chk_hd") as CheckBox
	if chk_hd != null:
		chk_hd.text = I18nScript.t("Sharp text (HD)") if is_txt else I18nScript.t("Sharp photo (HD)")
	var btn_bake := _overlay_panel_refs.get("btn_bake") as Button
	if btn_bake != null:
		btn_bake.disabled = is_txt and not _text_has_content

	if not is_txt:
		return

	_text_ui_syncing = true
	var te := _overlay_panel_refs.get("text_edit") as TextEdit
	if te != null and te.text != _text_content:
		te.text = _text_content
	var font_btns: Array = _overlay_panel_refs.get("text_font_btns", [])
	for fi in range(font_btns.size()):
		var fb := font_btns[fi] as Button
		if fb != null:
			var on := (fi == _text_font_style)
			fb.set_pressed_no_signal(on)
			_PainterUi.style_toggle_btn(fb, on, _UITokens.ACCENT_PRIMARY)
	var align_vals: Array[int] = [HORIZONTAL_ALIGNMENT_LEFT, HORIZONTAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_RIGHT]
	var align_btns: Array = _overlay_panel_refs.get("text_align_btns", [])
	for ai in range(mini(align_btns.size(), align_vals.size())):
		var ab := align_btns[ai] as Button
		if ab != null:
			var on: bool = (_text_align == align_vals[ai])
			ab.set_pressed_no_signal(on)
			_PainterUi.style_toggle_btn(ab, on, Color("#39D3FF"))
	var tcol_btn := _overlay_panel_refs.get("text_color_btn") as ColorPickerButton
	if tcol_btn != null:
		tcol_btn.color = _text_color
	var ocol_btn := _overlay_panel_refs.get("text_outline_color_btn") as ColorPickerButton
	if ocol_btn != null:
		ocol_btn.color = _text_outline_color
	var out_sl := _overlay_panel_refs.get("text_outline_slider") as HSlider
	_PainterUi.set_slider_silent(out_sl, float(_text_outline_size))
	_text_ui_syncing = false


func _refresh_live_text_overlay() -> void:
	if not _overlay_active or not _overlay_is_text:
		return
	var im := _render_text_image()
	if im == null or im.is_empty():
		_text_has_content = false
		var blank := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		blank.fill(Color(0.0, 0.0, 0.0, 0.0))
		_loaded_img = blank
		_overlay_mips.clear()
		_overlay_tex = _OverlayGpu.create_overlay_texture(blank)
		_OverlayGpu.attach_to_targets(_targets, _overlay_tex)
		if _lbl_overlay_info != null:
			_lbl_overlay_info.text = I18nScript.t("Enter text in the field below")
		var btn_bake := _overlay_panel_refs.get("btn_bake") as Button
		if btn_bake != null:
			btn_bake.disabled = true
		_update_overlay_preview()
		return

	_text_has_content = true
	_loaded_img = im
	_overlay_mips.clear()
	_overlay_tex = _OverlayGpu.create_overlay_texture(im)
	_OverlayGpu.attach_to_targets(_targets, _overlay_tex)
	_overlay_base_size = Vector2(
		maxf(0.05, float(im.get_width()) * _text_world_per_px),
		maxf(0.05, float(im.get_height()) * _text_world_per_px)
	)
	if _lbl_overlay_info != null:
		var px_cm := _GameRules.PIXEL_SIZE * 100.0
		_lbl_overlay_info.text = I18nScript.t("Text (%dx%d) • 1 px = %.1f cm") % [im.get_width(), im.get_height(), px_cm]
	var btn_bake := _overlay_panel_refs.get("btn_bake") as Button
	if btn_bake != null:
		btn_bake.disabled = false
	_update_overlay_preview()


func _start_text_overlay() -> void:
	if _active_tab != STUDIO_TAB.PAINT and not _overlay_active and not _decal_mode_active:
		_set_active_tab(STUDIO_TAB.PAINT)
	if _text_content.strip_edges().is_empty():
		_text_content = I18nScript.t("TEXT")
	_text_color = _current_color
	_text_outline_color = Color.WHITE if _current_color.get_luminance() < 0.18 else Color(0.04, 0.05, 0.07, 1.0)
	var im := _render_text_image()
	if im == null or im.is_empty():
		_text_content = I18nScript.t("TEXT")
		im = _render_text_image()
	if im == null or im.is_empty():
		return
	var base_len := clampf(minf(maxf(_preview_aabb.size.x, 0.4), maxf(_preview_aabb.size.y, 0.4)) * 0.65, 0.35, 1.8)
	_text_world_per_px = clampf(base_len / float(maxi(im.get_width(), im.get_height())), 0.0025, 0.025)
	_start_overlay(im, im.get_width(), im.get_height(), I18nScript.t("Text"), false, I18nScript.t("Text"))
	_overlay_is_text = true
	_text_has_content = true
	_overlay_base_size = Vector2(
		maxf(0.05, float(im.get_width()) * _text_world_per_px),
		maxf(0.05, float(im.get_height()) * _text_world_per_px)
	)
	_sync_text_overlay_ui()
	_sync_left_panel_mode()
	_update_overlay_preview()
	var te := _overlay_panel_refs.get("text_edit") as TextEdit
	if te != null and te.is_inside_tree():
		te.grab_focus()
		te.select_all()


func _update_overlay_flip_ui() -> void:
	if _btn_overlay_flip_x != null:
		_btn_overlay_flip_x.set_pressed_no_signal(_overlay_flip_x)
		_PainterUi.style_toggle_btn(_btn_overlay_flip_x, _overlay_flip_x, Color("#39D3FF"))
	if _btn_overlay_flip_y != null:
		_btn_overlay_flip_y.set_pressed_no_signal(_overlay_flip_y)
		_PainterUi.style_toggle_btn(_btn_overlay_flip_y, _overlay_flip_y, Color("#39D3FF"))


func _sync_overlay_sliders_from_state() -> void:
	if _decal_mode_active and not _decal_panel_refs.is_empty():
		_PainterUi.set_slider_silent(_decal_panel_refs.get("slider_scale_all") as HSlider, _overlay_scale_all)
		_PainterUi.set_slider_silent(_decal_panel_refs.get("slider_scale_x") as HSlider, _overlay_scale_x)
		_PainterUi.set_slider_silent(_decal_panel_refs.get("slider_scale_y") as HSlider, _overlay_scale_y)
		_PainterUi.set_slider_silent(_decal_panel_refs.get("slider_rot") as HSlider, _overlay_rot)
		_PainterUi.set_slider_silent(_decal_panel_refs.get("slider_opacity") as HSlider, _overlay_opacity)
		_PainterUi.set_slider_silent(_decal_panel_refs.get("slider_blend") as HSlider, _decal_blend)
		_PainterUi.set_slider_silent(_decal_panel_refs.get("slider_depth") as HSlider, _decal_depth)
		_PainterUi.set_slider_silent(_decal_panel_refs.get("slider_neon_energy") as HSlider, _decal_neon_energy)
		return
	_PainterUi.set_slider_silent(_slider_overlay_scale_all, _overlay_scale_all)
	_PainterUi.set_slider_silent(_slider_overlay_scale_x, _overlay_scale_x)
	_PainterUi.set_slider_silent(_slider_overlay_scale_y, _overlay_scale_y)
	_PainterUi.set_slider_silent(_slider_overlay_offset_x, _overlay_offset.x)
	_PainterUi.set_slider_silent(_slider_overlay_offset_y, _overlay_offset.y)
	_PainterUi.set_slider_silent(_slider_overlay_rot, _overlay_rot)
	_PainterUi.set_slider_silent(_slider_overlay_opacity, _overlay_opacity)


func _update_overlay_ui_controls(orig_w: int, orig_h: int, filename: String) -> void:
	if _lbl_overlay_info != null:
		var px_cm := _GameRules.PIXEL_SIZE * 100.0
		_lbl_overlay_info.text = I18nScript.t("%s (%dx%d) • 1 px = %.1f cm") % [filename, orig_w, orig_h, px_cm]
	_sync_overlay_sliders_from_state()
	_update_overlay_flip_ui()
	_update_tile_button_ui()
	_update_overlay_mode_ui()


func _fit_overlay_to_face() -> void:
	if not _overlay_active or _loaded_img == null:
		return
	var fit := _OverlayGizmo.compute_fit_to_face(_targets, _overlay_pos, _overlay_dir, _overlay_right, _overlay_up, _overlay_base_size, _preview_aabb)
	_set_overlay_surface_point(fit["pos"], fit["nrm"])
	_overlay_scale_all = float(fit["scale_all"])
	_overlay_scale_x = 1.0
	_overlay_scale_y = 1.0
	_overlay_rot = 0.0
	_overlay_offset = fit["offset"]
	_sync_overlay_sliders_from_state()
	_update_overlay_preview()


func _reset_overlay_transform() -> void:
	if not _overlay_active:
		return
	_overlay_offset = Vector2.ZERO
	_overlay_scale_all = 1.0
	_overlay_scale_x = 1.0
	_overlay_scale_y = 1.0
	_overlay_rot = 0.0
	_overlay_flip_x = false
	_overlay_flip_y = false
	_overlay_opacity = 1.0
	_snap_overlay_to_surface()
	_update_overlay_flip_ui()
	_sync_overlay_sliders_from_state()
	_update_overlay_preview()


static func is_target_wrappable(td: Dictionary) -> bool:
	return _OverlayBaker.is_target_wrappable(td)


func _can_use_wrap_mode() -> bool:
	if _targets.is_empty():
		return false
	for td in _targets:
		if not is_target_wrappable(td):
			return false
	return true


func _set_overlay_mode(mode: int) -> void:
	if mode == OVERLAY_MODE.WRAP and not _can_use_wrap_mode():
		mode = OVERLAY_MODE.PROJECTION
	var changed := (_overlay_mode != mode)
	_overlay_mode = mode
	_update_overlay_mode_ui()
	if changed:
		_update_overlay_preview()


func _update_overlay_mode_ui() -> void:
	var can_wrap := _can_use_wrap_mode()
	if _overlay_mode == OVERLAY_MODE.WRAP and not can_wrap:
		_overlay_mode = OVERLAY_MODE.PROJECTION
	var is_proj := (_overlay_mode == OVERLAY_MODE.PROJECTION)
	if _btn_overlay_mode_proj != null:
		_btn_overlay_mode_proj.set_pressed_no_signal(is_proj)
		_PainterUi.style_toggle_btn(_btn_overlay_mode_proj, is_proj, _UITokens.ACCENT_PRIMARY)
	if _btn_overlay_mode_wrap != null:
		_btn_overlay_mode_wrap.disabled = not can_wrap
		_btn_overlay_mode_wrap.set_pressed_no_signal((not is_proj) and can_wrap)
		_PainterUi.style_toggle_btn(_btn_overlay_mode_wrap, (not is_proj) and can_wrap, _UITokens.ACCENT_PRIMARY)
		_btn_overlay_mode_wrap.tooltip_text = I18nScript.t("Wrap poster around the shape (available for boxes, cylinders, and spheres)") if can_wrap else I18nScript.t("Wrap mode is unavailable for the selected complex/concave shape")


func _toggle_overlay_tile() -> void:
	_overlay_tile = not _overlay_tile
	_update_tile_button_ui()
	_update_overlay_preview()


func _update_tile_button_ui() -> void:
	if _btn_overlay_tile != null:
		_btn_overlay_tile.set_pressed_no_signal(_overlay_tile)
		if _overlay_tile:
			_btn_overlay_tile.text = I18nScript.t("Tile (mosaic): ON")
		else:
			_btn_overlay_tile.text = I18nScript.t("Tile (mosaic): OFF")
		_PainterUi.style_toggle_btn(_btn_overlay_tile, _overlay_tile, Color("#39D3FF"))


func _build_overlay_state() -> Dictionary:
	var iw := _loaded_img.get_width() if _loaded_img != null else 1
	var ih := _loaded_img.get_height() if _loaded_img != null else 1
	var mip_cnt := _overlay_mips.size()
	if mip_cnt <= 0 and _loaded_img != null:
		mip_cnt = 1
		var mw := iw
		var mh := ih
		while mw > 1 or mh > 1:
			mw = maxi(1, mw >> 1)
			mh = maxi(1, mh >> 1)
			mip_cnt += 1
	return {
		"active": _overlay_active,
		"mode": _overlay_mode,
		"pos": _overlay_pos,
		"dir": _overlay_dir,
		"right": _overlay_right,
		"up": _overlay_up,
		"base_size": _overlay_base_size,
		"offset": _overlay_offset,
		"scale_all": _overlay_scale_all,
		"scale_x": _overlay_scale_x,
		"scale_y": _overlay_scale_y,
		"rot": _overlay_rot,
		"flip_x": _overlay_flip_x,
		"flip_y": _overlay_flip_y,
		"opacity": _overlay_opacity,
		"tile": _overlay_tile,
		"hd_sharp": _overlay_hd_bake,
		"img_w": iw,
		"img_h": ih,
		"mip_count": maxi(1, mip_cnt)
	}


func _update_overlay_preview() -> void:
	if not _overlay_active:
		return
	if not _decal_mode_active and _loaded_img == null:
		return
	var state := _build_overlay_state()
	if _decal_mode_active:
		_sync_active_decal_from_gizmo()
	else:
		_OverlayGpu.update_targets(_targets, state)
	if _overlay_gizmo != null:
		if _cam != null and _cam.is_inside_tree():
			_overlay_gizmo.sync_state(state)
			_overlay_gizmo_dirty = false
		else:
			_overlay_gizmo_dirty = true


func _update_overlay_render() -> void:
	if not _overlay_active or _loaded_img == null:
		return
	if _overlay_mips.is_empty() or _overlay_mips[0] != _loaded_img:
		_overlay_mips = _OverlayBaker.build_overlay_mip_pyramid(_loaded_img)
	_OverlayBaker.bake_all_targets(_targets, _overlay_mips, _loaded_img, _build_overlay_state())
	_overlay_cpu_dirty = true


func _upgrade_targets_for_hd_photo(target_dim: int = 1024, only_indices: Array[int] = []) -> void:
	for ti in range(_targets.size()):
		if not only_indices.is_empty() and not only_indices.has(ti):
			continue
		var td: Dictionary = _targets[ti]
		var old_w := int(td.get("img_w", 0))
		var old_h := int(td.get("img_h", 0))
		var cur_max := int(td.get("paint_max_dim", maxi(old_w, old_h)))
		if maxi(old_w, old_h) >= target_dim or cur_max >= target_dim:
			continue

		var is_box := bool(td.get("is_box", false))
		var flt_mode := str(td.get("paint_filter", "linear"))
		var interp := Image.INTERPOLATE_BILINEAR if flt_mode == "linear" else Image.INTERPOLATE_NEAREST
		var new_w := old_w
		var new_h := old_h
		var new_density := float(td.get("density", _GameRules.PIXEL_DENSITY))
		var new_layout: Dictionary = td.get("box_layout", {})
		var final_mesh: Mesh = td.get("final_mesh") as Mesh

		if is_box:
			var box_sz: Vector3 = td.get("box_sz", Vector3.ONE)
			var old_layout: Dictionary = td.get("box_layout", {})
			new_layout = calc_uniform_box_layout(box_sz, _MeshUnwrap.BOX_FACE_PAD, target_dim, true)
			new_w = int(new_layout.get("img_w", old_w))
			new_h = int(new_layout.get("img_h", old_h))
			if new_w <= old_w and new_h <= old_h:
				continue
			new_density = float(new_layout.get("density", new_density))
			final_mesh = create_unwrapped_box_mesh(box_sz, box_sz, _MeshUnwrap.BOX_FACE_PAD, target_dim, true)

			var old_im := td.get("img") as Image
			var new_im := Image.create(new_w, new_h, false, Image.FORMAT_RGBA8)
			new_im.fill(Color(0, 0, 0, 0))
			if old_im != null and not old_layout.is_empty():
				_resample_box_faces(old_im, old_layout, new_im, new_layout, interp)
			if old_im != null:
				old_im.copy_from(new_im)
				td["img"] = old_im
			else:
				td["img"] = new_im

			var old_bim := td.get("base_img_before_overlay") as Image
			if old_bim != null:
				var new_bim := Image.create(new_w, new_h, false, Image.FORMAT_RGBA8)
				new_bim.fill(Color(0, 0, 0, 0))
				if not old_layout.is_empty():
					_resample_box_faces(old_bim, old_layout, new_bim, new_layout, interp)
				td["base_img_before_overlay"] = new_bim
		else:
			var old_max := maxi(1, maxi(old_w, old_h))
			var scale_f := float(target_dim) / float(old_max)
			new_w = clampi(int(round(float(old_w) * scale_f)), maxi(2, old_w), target_dim)
			new_h = clampi(int(round(float(old_h) * scale_f)), maxi(2, old_h), target_dim)
			if new_w <= old_w and new_h <= old_h:
				continue
			new_density = new_density * (float(new_w) / float(maxi(1, old_w)))

			var old_im := td.get("img") as Image
			if old_im != null:
				old_im.resize(new_w, new_h, interp)
				td["img"] = old_im

			var old_bim := td.get("base_img_before_overlay") as Image
			if old_bim != null:
				var new_bim := old_bim.duplicate() as Image
				new_bim.resize(new_w, new_h, interp)
				td["base_img_before_overlay"] = new_bim

		var old_gim := td.get("glow_img") as Image
		if old_gim != null:
			var new_gsz := _BrushMath.calc_glow_size(new_w, new_h)
			var new_gim := old_gim.duplicate() as Image
			new_gim.resize(new_gsz.x, new_gsz.y, Image.INTERPOLATE_BILINEAR)
			if new_gim.get_format() != Image.FORMAT_R8:
				new_gim.convert(Image.FORMAT_R8)
			td["glow_img"] = new_gim
			var new_gtex := ImageTexture.create_from_image(new_gim)
			td["glow_tex"] = new_gtex
			var sm_g := td.get("prev_mat") as ShaderMaterial
			if sm_g != null:
				sm_g.set_shader_parameter("paint_glow_tex", new_gtex)

		td["final_mesh"] = final_mesh
		td["box_layout"] = new_layout
		td["img_w"] = new_w
		td["img_h"] = new_h
		td["density"] = new_density
		td["paint_max_dim"] = target_dim
		td["paint_v"] = 4
		td["use_smart"] = true
		td["undo_dirty"] = true
		td["glow_undo_dirty"] = true
		td["last_snapshot"] = null
		td["last_glow_snapshot"] = null
		td["_bytes_dirty"] = true

		var mi := td.get("mesh_instance") as MeshInstance3D
		if mi != null and final_mesh != null:
			mi.mesh = final_mesh
			if final_mesh.get_surface_count() > 0:
				var arr := final_mesh.surface_get_arrays(0)
				if not arr.is_empty():
					var raw_v = arr[Mesh.ARRAY_VERTEX]
					var raw_u = arr[Mesh.ARRAY_TEX_UV]
					var raw_i = arr[Mesh.ARRAY_INDEX]
					td["mesh_verts"] = raw_v if raw_v is PackedVector3Array else PackedVector3Array()
					td["mesh_uvs_arr"] = raw_u if raw_u is PackedVector2Array else PackedVector2Array()
					td["mesh_indices"] = raw_i if raw_i is PackedInt32Array else PackedInt32Array()
					td["has_mesh_arrays"] = (td["mesh_verts"] as PackedVector3Array).size() >= 3 and (td["mesh_uvs_arr"] as PackedVector2Array).size() == (td["mesh_verts"] as PackedVector3Array).size()

		var tex := ImageTexture.create_from_image(td["img"] as Image)
		td["tex"] = tex
		var pmat := td.get("prev_mat") as ShaderMaterial
		if pmat != null:
			pmat.set_shader_parameter("paint_tex_linear", tex)
			pmat.set_shader_parameter("paint_tex_nearest", tex)
		var gmat := td.get("grid_mat") as ShaderMaterial
		if gmat != null:
			gmat.set_shader_parameter("grid_size", Vector2(new_w, new_h))
			gmat.set_shader_parameter("texel_density", new_density)

		var topo: Dictionary = td.get("unfold_topo", {})
		var tmap := _build_texel_3d_map(final_mesh, new_w, new_h, topo.get("smooth_normals", PackedVector3Array()))
		td["texel_pos"] = tmap["pos"]
		td["texel_nrm"] = tmap["nrm"]
		td["texel_smooth_nrm"] = tmap.get("smooth_nrm", tmap["nrm"])
		td["texel_coords"] = tmap["coords"]
		td["texel_grid"] = tmap.get("grid", {})
		td["texel_cell_size"] = float(tmap.get("cell_size", 0.15))
		td["texel_tri"] = tmap.get("tri", PackedInt32Array())
		td["texel_bary"] = tmap.get("bary", PackedVector3Array())
		td["uv_mask"] = tmap.get("uv_mask", PackedByteArray())
		td["pad_dirty"] = true

	if _active_target_idx >= 0 and _active_target_idx < _targets.size():
		var atd := _targets[_active_target_idx]
		_img = atd["img"]
		_tex = atd["tex"]
		_img_w = int(atd["img_w"])
		_img_h = int(atd["img_h"])
		_cur_box_layout = atd["box_layout"]
		_texel_density = float(atd.get("density", _GameRules.PIXEL_DENSITY))
		_texel_3d_pos = atd["texel_pos"]
		_texel_3d_nrm = atd["texel_nrm"]
		_texel_px_coords = atd["texel_coords"]
		_texel_tri = atd.get("texel_tri", PackedInt32Array())
		_texel_bary = atd.get("texel_bary", PackedVector3Array())
		_mesh_verts = atd.get("mesh_verts", PackedVector3Array())
		_mesh_uvs = atd.get("mesh_uvs_arr", PackedVector2Array())
		_mesh_indices = atd.get("mesh_indices", PackedInt32Array())
		_has_mesh_arrays = bool(atd.get("has_mesh_arrays", false))
		_base_img_before_overlay = atd.get("base_img_before_overlay") as Image


func _stamp_neon_glow_from_diff(td: Dictionary, before_im: Image, neon_energy: float) -> bool:
	if before_im == null:
		return false
	var after_im := td.get("img") as Image
	if after_im == null:
		return false
	if after_im.get_format() != Image.FORMAT_RGBA8:
		after_im.convert(Image.FORMAT_RGBA8)
	var before_rgba := before_im
	if before_rgba.get_format() != Image.FORMAT_RGBA8:
		before_rgba = before_im.duplicate() as Image
		before_rgba.convert(Image.FORMAT_RGBA8)
	var b_bytes := before_rgba.get_data()
	var a_bytes := after_im.get_data()
	var tw := after_im.get_width()
	var th := after_im.get_height()
	if b_bytes.size() != a_bytes.size() or a_bytes.size() != tw * th * 4:
		return false
	var gim := _BrushEngine.ensure_glow_image(td)
	var gtex := _BrushEngine.ensure_glow_texture(td)
	var gw := gim.get_width()
	var gh := gim.get_height()
	var gdata := gim.get_data()
	var neon_w_scale := clampf(neon_energy / 1.8, 0.45, 1.0)
	var stamped := false
	for py in range(th):
		var row_off := py * tw * 4
		for px in range(tw):
			var off := row_off + px * 4
			var aa := a_bytes[off + 3]
			if aa <= 10:
				continue
			if a_bytes[off] != b_bytes[off] or a_bytes[off + 1] != b_bytes[off + 1] or a_bytes[off + 2] != b_bytes[off + 2] or aa != b_bytes[off + 3]:
				var nw := clampf((float(aa) / 255.0) * neon_w_scale, 0.25, 1.0)
				_BrushEngine._stamp_glow_byte(gdata, gw, gh, tw, th, px, py, nw, true, false)
				stamped = true
	if stamped:
		gim.set_data(gw, gh, false, Image.FORMAT_R8, gdata)
		if gtex != null:
			gtex.update(gim)
		td["has_neon"] = true
		td["glow_undo_dirty"] = true
	return stamped


func _bake_overlay() -> void:
	if not _overlay_active:
		return
	if _overlay_is_text and not _text_has_content:
		_cancel_overlay()
		return
	if _overlay_cpu_dirty:
		for td in _targets:
			var b_im: Image = td.get("base_img_before_overlay")
			var t_im: Image = td.get("img")
			if b_im != null and t_im != null:
				t_im.copy_from(b_im)
				td["undo_dirty"] = true
	_push_undo_step()
	var state := _build_overlay_state()
	state["defer_dilate"] = true
	if _overlay_hd_bake and _loaded_img != null and (_overlay_is_text or maxi(_loaded_img.get_width(), _loaded_img.get_height()) >= 128):
		var affected := _OverlayBaker.find_affected_targets(_targets, state)
		if not affected.is_empty():
			_upgrade_targets_for_hd_photo(1024, affected)
	var before_imgs: Array[Image] = []
	if _overlay_neon:
		for td in _targets:
			var bim := td.get("base_img_before_overlay") as Image
			if bim == null:
				bim = td.get("img") as Image
			before_imgs.append(bim.duplicate() as Image if bim != null else null)
	if _loaded_img != null:
		if _overlay_mips.is_empty() or _overlay_mips[0] != _loaded_img:
			_overlay_mips = _OverlayBaker.build_overlay_mip_pyramid(_loaded_img)
		_OverlayBaker.bake_all_targets(_targets, _overlay_mips, _loaded_img, state)
		_overlay_cpu_dirty = true
	_OverlayGpu.detach_from_targets(_targets)
	if _overlay_gizmo != null:
		_overlay_gizmo.set_active(false)
	var had_neon := _overlay_neon
	_overlay_active = false
	_overlay_cpu_dirty = false
	_overlay_neon = false
	_overlay_is_text = false
	_text_has_content = true
	_overlay_can_save_sticker = false
	_overlay_saved_to_stickers = false
	_overlay_drag_mode = OVERLAY_DRAG.NONE
	_is_dragging_overlay = false
	_overlay_tile = false
	_overlay_mode = OVERLAY_MODE.PROJECTION
	_update_tile_button_ui()
	_update_overlay_mode_ui()
	_update_overlay_neon_ui()
	_update_overlay_save_sticker_ui()
	_sync_text_overlay_ui()
	for ti in range(_targets.size()):
		var td: Dictionary = _targets[ti]
		var changed := bool(td.get("_last_bake_changed", false))
		td["base_img_before_overlay"] = null
		td.erase("_uf_cache_key")
		td.erase("_uf_cache_val")
		if changed:
			td["modified"] = true
			td["undo_dirty"] = true
			td["tex_dirty"] = false
			td["pad_dirty"] = true
			td["_bytes_dirty"] = true
			if had_neon and ti < before_imgs.size() and before_imgs[ti] != null:
				_stamp_neon_glow_from_diff(td, before_imgs[ti], 1.8)
	_dilate_dirty_targets(true)
	_base_img_before_overlay = null
	_loaded_img = null
	_overlay_tex = null
	_overlay_mips.clear()
	_sync_left_panel_mode()
	_update_history_buttons()
	_update_arena_weight_indicator(true)


func _cancel_overlay() -> void:
	if not _overlay_active:
		return
	_OverlayGpu.detach_from_targets(_targets)
	if _overlay_gizmo != null:
		_overlay_gizmo.set_active(false)
	for td in _targets:
		if _overlay_cpu_dirty:
			var b_im: Image = td.get("base_img_before_overlay")
			var t_im: Image = td.get("img")
			if b_im != null and t_im != null:
				t_im.copy_from(b_im)
				(td["tex"] as ImageTexture).update(t_im)
		td["base_img_before_overlay"] = null
		td["tex_dirty"] = false
		td.erase("_uf_cache_key")
		td.erase("_uf_cache_val")
	_base_img_before_overlay = null
	_overlay_active = false
	_overlay_cpu_dirty = false
	_overlay_neon = false
	_overlay_is_text = false
	_text_has_content = true
	_overlay_can_save_sticker = false
	_overlay_saved_to_stickers = false
	_overlay_drag_mode = OVERLAY_DRAG.NONE
	_is_dragging_overlay = false
	_overlay_tile = false
	_overlay_mode = OVERLAY_MODE.PROJECTION
	_update_tile_button_ui()
	_update_overlay_mode_ui()
	_update_overlay_neon_ui()
	_update_overlay_save_sticker_ui()
	_sync_text_overlay_ui()
	_loaded_img = null
	_overlay_tex = null
	_overlay_mips.clear()
	_sync_left_panel_mode()
	_update_history_buttons()


static func _box_corner_ds_dt(pu: float, z: float, hu: float, u0: float, hv: float, v0: float, side_sign: float, sgn_v: float) -> Vector2:
	return _OverlayBaker.box_corner_ds_dt(pu, z, hu, u0, hv, v0, side_sign, sgn_v)


static func _project_texel_to_overlay(
	pos_l: Vector3,
	nrm_l: Vector3,
	origin_l: Vector3,
	forward_l: Vector3,
	right_l: Vector3,
	up_l: Vector3,
	eff_w: float,
	eff_h: float,
	offset: Vector2,
	flip_x: bool,
	flip_y: bool,
	is_tile: bool
) -> Vector3:
	return _OverlayBaker.project_texel_to_overlay(pos_l, nrm_l, origin_l, forward_l, right_l, up_l, eff_w, eff_h, offset, flip_x, flip_y, is_tile)


func _get_target_tri_mesh(td: Dictionary) -> TriangleMesh:
	return _OverlayBaker.get_target_tri_mesh(td)


static func _compute_occlusion_cavity(tri_mesh: TriangleMesh, origin_l: Vector3, ray_dir: Vector3) -> Dictionary:
	return _OverlayBaker.compute_occlusion_cavity(tri_mesh, origin_l, ray_dir)


static func _is_texel_occluded(
	tri_mesh: TriangleMesh,
	pos_l: Vector3,
	nrm_l: Vector3,
	ray_dir: Vector3,
	cavity: Dictionary = {}
) -> bool:
	return _OverlayBaker.is_texel_occluded(tri_mesh, pos_l, nrm_l, ray_dir, cavity)


static func _build_overlay_mip_pyramid(src_img: Image) -> Array[Image]:
	return _OverlayBaker.build_overlay_mip_pyramid(src_img)


static func _select_overlay_mip_level(
	iw: int,
	ih: int,
	eff_w: float,
	eff_h: float,
	texel_density: float,
	mip_count: int
) -> int:
	return _OverlayBaker.select_overlay_mip_level(iw, ih, eff_w, eff_h, texel_density, mip_count)


func _overlay_sample_color(q: Vector2, eff_w: float, eff_h: float, iw: int, ih: int, texel_density: float = -1.0) -> Color:
	var u := (q.x - _overlay_offset.x) / eff_w + 0.5
	var v := -(q.y - _overlay_offset.y) / eff_h + 0.5
	if _overlay_flip_x:
		u = 1.0 - u
	if _overlay_flip_y:
		v = 1.0 - v
	if _overlay_tile:
		u = fposmod(u, 1.0)
		v = fposmod(v, 1.0)
	elif u < 0.0 or u >= 1.0 or v < 0.0 or v >= 1.0:
		return Color(0, 0, 0, 0)
	if _loaded_img == null:
		return Color(0, 0, 0, 0)
	if _overlay_mips.is_empty() or _overlay_mips[0] != _loaded_img:
		_overlay_mips = _OverlayBaker.build_overlay_mip_pyramid(_loaded_img)
	var dens := texel_density if texel_density > 0.0 else (_texel_density if _texel_density > 0.0 else _GameRules.PIXEL_DENSITY)
	var mip_lvl := _OverlayBaker.select_overlay_mip_level(iw, ih, eff_w, eff_h, dens, _overlay_mips.size())
	var sample_img: Image = _overlay_mips[mip_lvl]
	return _OverlayBaker.sample_uv_color(u, v, sample_img.get_width(), sample_img.get_height(), sample_img, _overlay_opacity, 1.0)


func _set_overlay_surface_point(pos: Vector3, nrm: Vector3) -> void:
	_overlay_pos = pos
	var n := nrm.normalized() if nrm.length_squared() > 1e-4 else Vector3.UP
	_overlay_dir = -n
	var up_cand := Vector3.UP - n * Vector3.UP.dot(n)
	if up_cand.length_squared() < 0.05:
		var right_cand := _overlay_right - n * _overlay_right.dot(n)
		if right_cand.length_squared() >= 0.05:
			up_cand = n.cross(right_cand.normalized())
	if up_cand.length_squared() < 0.05:
		up_cand = _overlay_up - n * _overlay_up.dot(n)
	if up_cand.length_squared() < 0.05:
		up_cand = Vector3.FORWARD - n * Vector3.FORWARD.dot(n)
	if up_cand.length_squared() < 0.05:
		up_cand = Vector3.BACK - n * Vector3.BACK.dot(n)
	_overlay_up = up_cand.normalized()
	_overlay_right = _overlay_up.cross(n).normalized()


func _snap_overlay_to_surface() -> void:
	if _vp != null and _cam != null:
		var vp_center := _vp.size * 0.5
		if _vp_container != null and _vp_container.size.x > 0.0 and _vp_container.size.y > 0.0:
			vp_center = _vp_container.size * 0.5
		var hit_info := _raycast_mesh_surface(vp_center)
		if not hit_info.is_empty():
			_set_overlay_surface_point(hit_info["local_pos"], hit_info["local_nrm"])
			return

	if _cam != null and not _targets.is_empty():
		var cam_pos_p := _pivot.to_local(_cam.global_position) if _pivot.is_inside_tree() else _cam.position
		var cam_dir_p := (_pivot.global_transform.basis.inverse() * (-_cam.global_transform.basis.z)).normalized() if _pivot.is_inside_tree() else -_cam.transform.basis.z

		var best_hit := Vector3.ZERO
		var best_nrm := Vector3.UP
		var best_dist := INF
		var best_topo: Dictionary = {}
		var best_xf := Transform3D.IDENTITY
		var best_t := -1
		var best_local_c := Vector3.ZERO
		var best_local_n := Vector3.UP

		for td in _targets:
			var mi: MeshInstance3D = td.get("mesh_instance")
			if mi == null:
				continue
			var m_xf: Transform3D = mi.transform
			var topo: Dictionary = td.get("unfold_topo", {})
			var tc: int = topo.get("tc", 0)
			var centers: PackedVector3Array = topo.get("tri_centers", PackedVector3Array())
			var norms: PackedVector3Array = topo.get("tri_normals", PackedVector3Array())
			for t in range(tc):
				var n_p := (m_xf.basis * norms[t]).normalized()
				if n_p.dot(cam_dir_p) >= -0.05:
					continue
				var c_p := m_xf * centers[t]
				var d := (c_p - cam_pos_p).length()
				if d < best_dist:
					best_dist = d
					best_hit = c_p
					best_nrm = n_p
					best_topo = topo
					best_xf = m_xf
					best_t = t
					best_local_c = centers[t]
					best_local_n = norms[t]

		if best_dist < INF:
			var sn_l := _sample_smooth_surface_normal(best_topo, best_local_c, best_t, best_local_n)
			best_nrm = (best_xf.basis * sn_l).normalized()
			_set_overlay_surface_point(best_hit, best_nrm)
			return

	var ctr := _preview_aabb.get_center()
	var d_cam := -_cam.transform.basis.z if _cam != null else Vector3.FORWARD
	_set_overlay_surface_point(ctr, -d_cam)


static func _build_mesh_unfold_topology(m: Mesh) -> Dictionary:
	return _UnfoldTopo.build_mesh_unfold_topology(m)


static func _sample_smooth_surface_normal(topo: Dictionary, local_pos: Vector3, face_idx: int = -1, fallback_nrm: Vector3 = Vector3.UP) -> Vector3:
	return _UnfoldTopo.sample_smooth_surface_normal(topo, local_pos, face_idx, fallback_nrm)


static func _get_topo_vert(topo: Dictionary, t: int, k: int) -> Vector3:
	return _UnfoldTopo.get_topo_vert(topo, t, k)


func _uf_compute_for_target(
	td: Dictionary,
	pos_pivot: Vector3,
	dir_pivot: Vector3,
	right_pivot: Vector3,
	up_pivot: Vector3,
	max_radius: float,
	is_tile: bool = false,
	overlay_rect: Rect2 = Rect2()
) -> Dictionary:
	return _UnfoldTopo.uf_compute_for_target(td, pos_pivot, dir_pivot, right_pivot, up_pivot, max_radius, is_tile, overlay_rect)


func _raycast_mesh_surface(screen_pos: Vector2) -> Dictionary:
	if _vp == null or _cam == null or not _cam.is_inside_tree() or _targets.is_empty():
		return {}
	var w3d: World3D = _vp.find_world_3d()
	if w3d == null:
		w3d = _vp.world_3d
	if w3d == null or w3d.direct_space_state == null:
		return {}
	var ray_pos := _to_vp_pos(screen_pos)
	var from := _cam.project_ray_origin(ray_pos)
	var dir := _cam.project_ray_normal(ray_pos)
	var ray_len := maxf(70.0, _max_cam_dist * 2.5)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * ray_len)
	var hit := w3d.direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return {}
	var hit_pos: Vector3 = hit["position"]
	var hit_pivot: Vector3 = _pivot.to_local(hit_pos) if _pivot != null and _pivot.is_inside_tree() else hit_pos
	var hit_nrm_raw: Vector3 = hit.get("normal", Vector3.UP) as Vector3
	var nrm_pivot: Vector3 = (_pivot.global_transform.basis.inverse() * hit_nrm_raw).normalized() if _pivot != null and _pivot.is_inside_tree() else hit_nrm_raw.normalized()
	var collider = hit.get("collider")
	if collider != null and collider.has_meta("t_idx"):
		var tidx := int(collider.get_meta("t_idx"))
		if tidx >= 0 and tidx < _targets.size():
			var td: Dictionary = _targets[tidx]
			var mi: MeshInstance3D = td.get("mesh_instance") as MeshInstance3D
			var topo: Dictionary = td.get("unfold_topo", {})
			if mi != null and not topo.is_empty():
				var p_inv: Transform3D = td["inv_xf"] if (td.has("cached_xf") and (td["cached_xf"] as Transform3D) == mi.transform and td.has("inv_xf")) else mi.transform.affine_inverse()
				var hit_l := p_inv * hit_pivot
				var nrm_l := (p_inv.basis * nrm_pivot).normalized()
				var face_idx := int(hit.get("face_index", -1))
				var smooth_l := _sample_smooth_surface_normal(topo, hit_l, face_idx, nrm_l)
				nrm_pivot = (mi.transform.basis * smooth_l).normalized()
	return {"local_pos": hit_pivot, "local_nrm": nrm_pivot, "pivot_pos": hit_pivot, "pivot_nrm": nrm_pivot}


func _handle_overlay_input(event: InputEvent) -> bool:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN) and mb.pressed:
			var up_wheel := (mb.button_index == MOUSE_BUTTON_WHEEL_UP)
			if mb.ctrl_pressed or Input.is_key_pressed(KEY_CTRL):
				var step_deg := 15.0 if (mb.shift_pressed or Input.is_key_pressed(KEY_SHIFT)) else 5.0
				_overlay_rot = wrapf(_overlay_rot + (step_deg if up_wheel else -step_deg), -180.0, 180.0)
				_sync_overlay_sliders_from_state()
				_update_overlay_preview()
				accept_event()
				return true
			var on_handle := _overlay_gizmo != null and _overlay_gizmo.hit_test(mb.position) != _OverlayGizmo.HANDLE.NONE
			if mb.alt_pressed or Input.is_key_pressed(KEY_ALT) or mb.shift_pressed or Input.is_key_pressed(KEY_SHIFT) or on_handle:
				var factor := 1.08 if up_wheel else (1.0 / 1.08)
				_overlay_scale_all = clampf(_overlay_scale_all * factor, 0.02, 20.0)
				_sync_overlay_sliders_from_state()
				_update_overlay_preview()
				accept_event()
				return true
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if not mb.pressed:
				if _overlay_drag_mode != OVERLAY_DRAG.NONE or _is_dragging_overlay:
					_overlay_drag_mode = OVERLAY_DRAG.NONE
					_is_dragging_overlay = false
					if _overlay_gizmo != null:
						_overlay_gizmo.set_drag_info(_OverlayGizmo.HANDLE.NONE)
					accept_event()
					return true
			else:
				if mb.ctrl_pressed or Input.is_key_pressed(KEY_CTRL):
					return false
				var rot_rad := deg_to_rad(_overlay_rot)
				var right_ax := _overlay_right.rotated(_overlay_dir, rot_rad)
				var up_ax := _overlay_up.rotated(_overlay_dir, rot_rad)
				_overlay_drag_plane_pt = _overlay_pos + right_ax * _overlay_offset.x + up_ax * _overlay_offset.y
				_overlay_drag_plane_nrm = -_overlay_dir

				var hit_h := _overlay_gizmo.hit_test(mb.position) if _overlay_gizmo != null else _OverlayGizmo.HANDLE.NONE
				var eff_w0 := maxf(0.001, _overlay_base_size.x * _overlay_scale_all * _overlay_scale_x)
				var eff_h0 := maxf(0.001, _overlay_base_size.y * _overlay_scale_all * _overlay_scale_y)
				_overlay_drag_start_xmin = _overlay_offset.x - eff_w0 * 0.5
				_overlay_drag_start_xmax = _overlay_offset.x + eff_w0 * 0.5
				_overlay_drag_start_ymin = _overlay_offset.y - eff_h0 * 0.5
				_overlay_drag_start_ymax = _overlay_offset.y + eff_h0 * 0.5
				_overlay_drag_start_offset = _overlay_offset
				_overlay_drag_start_scale = _overlay_scale_all
				_overlay_drag_start_sx = _overlay_scale_x
				_overlay_drag_start_sy = _overlay_scale_y
				if hit_h == _OverlayGizmo.HANDLE.ROTATE:
					_overlay_drag_mode = OVERLAY_DRAG.ROTATE
					_overlay_drag_handle_id = hit_h
					_overlay_drag_start_rot = _overlay_rot
					var c2d := _overlay_gizmo.get_screen_center() if _overlay_gizmo.has_screen_center() else mb.position
					_overlay_drag_start_angle = (mb.position - c2d).angle()
					_overlay_gizmo.set_drag_info(hit_h, "%.0f°" % _overlay_rot, mb.position, false)
					accept_event()
					return true
				elif hit_h in [_OverlayGizmo.HANDLE.CORNER_TL, _OverlayGizmo.HANDLE.CORNER_TR, _OverlayGizmo.HANDLE.CORNER_BR, _OverlayGizmo.HANDLE.CORNER_BL]:
					var pr := _overlay_gizmo.project_ray_to_overlay_plane(mb.position, _overlay_drag_plane_pt, _overlay_drag_plane_nrm)
					if bool(pr["ok"]):
						var d3: Vector3 = (pr["pos"] as Vector3) - _overlay_drag_plane_pt
						_overlay_drag_mode = OVERLAY_DRAG.SCALE_UNIFORM
						_overlay_drag_handle_id = hit_h
						_overlay_drag_start_dist = maxf(0.02, Vector2(d3.dot(right_ax), d3.dot(up_ax)).length())
						_overlay_gizmo.set_drag_info(hit_h, "%.2f×" % _overlay_scale_all, mb.position, false)
						accept_event()
						return true
				elif hit_h in [_OverlayGizmo.HANDLE.EDGE_L, _OverlayGizmo.HANDLE.EDGE_R]:
					var pr_x := _overlay_gizmo.project_ray_to_overlay_plane(mb.position, _overlay_drag_plane_pt, _overlay_drag_plane_nrm)
					if bool(pr_x["ok"]):
						_overlay_drag_mode = OVERLAY_DRAG.SCALE_X
						_overlay_drag_handle_id = hit_h
						_overlay_gizmo.set_drag_info(hit_h, "X: %.2f×" % _overlay_scale_x, mb.position, false)
						accept_event()
						return true
				elif hit_h in [_OverlayGizmo.HANDLE.EDGE_T, _OverlayGizmo.HANDLE.EDGE_B]:
					var pr_y := _overlay_gizmo.project_ray_to_overlay_plane(mb.position, _overlay_drag_plane_pt, _overlay_drag_plane_nrm)
					if bool(pr_y["ok"]):
						_overlay_drag_mode = OVERLAY_DRAG.SCALE_Y
						_overlay_drag_handle_id = hit_h
						_overlay_gizmo.set_drag_info(hit_h, "Y: %.2f×" % _overlay_scale_y, mb.position, false)
						accept_event()
						return true

				if mb.shift_pressed or Input.is_key_pressed(KEY_SHIFT):
					if _overlay_gizmo != null:
						var pr_p := _overlay_gizmo.project_ray_to_overlay_plane(mb.position, _overlay_drag_plane_pt, _overlay_drag_plane_nrm)
						if bool(pr_p["ok"]):
							_overlay_drag_mode = OVERLAY_DRAG.PLANE
							_is_dragging_overlay = true
							_overlay_drag_start_hit = pr_p["pos"]
							_overlay_drag_start_offset = _overlay_offset
							accept_event()
							return true

				var hit_info := _raycast_mesh_surface(mb.position)
				if _overlay_drag_grab_mode and _overlay_gizmo != null:
					var same_face: bool = hit_info.is_empty() or ((hit_info["local_nrm"] as Vector3).dot(-_overlay_dir) >= 0.75)
					if not same_face and not hit_info.is_empty():
						_overlay_offset = Vector2.ZERO
						_set_overlay_surface_point(hit_info["local_pos"], hit_info["local_nrm"])
						var r_new := _overlay_right.rotated(_overlay_dir, rot_rad)
						var u_new := _overlay_up.rotated(_overlay_dir, rot_rad)
						_overlay_drag_plane_pt = _overlay_pos
						_overlay_drag_plane_nrm = -_overlay_dir
						_update_overlay_preview()
						right_ax = r_new
						up_ax = u_new
					var pr_grab := _overlay_gizmo.project_ray_to_overlay_plane(mb.position, _overlay_drag_plane_pt, _overlay_drag_plane_nrm)
					if bool(pr_grab["ok"]):
						_overlay_drag_mode = OVERLAY_DRAG.PLANE
						_is_dragging_overlay = true
						_overlay_drag_start_hit = pr_grab["pos"]
						_overlay_drag_start_offset = _overlay_offset
						accept_event()
						return true
				if not hit_info.is_empty():
					_overlay_drag_mode = OVERLAY_DRAG.SURFACE
					_is_dragging_overlay = true
					_overlay_drag_start_mouse = mb.position
					if _decal_mode_active:
						_overlay_offset = Vector2.ZERO
					_set_overlay_surface_point(hit_info["local_pos"], hit_info["local_nrm"])
					_update_overlay_preview()
					accept_event()
					return true
				elif _overlay_gizmo != null:
					var pr_out := _overlay_gizmo.project_ray_to_overlay_plane(mb.position, _overlay_drag_plane_pt, _overlay_drag_plane_nrm)
					if bool(pr_out["ok"]):
						_overlay_drag_mode = OVERLAY_DRAG.PLANE
						_is_dragging_overlay = true
						_overlay_drag_start_hit = pr_out["pos"]
						_overlay_drag_start_offset = _overlay_offset
						accept_event()
						return true

	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _overlay_drag_mode == OVERLAY_DRAG.NONE:
			if _overlay_gizmo != null and not _is_orbiting and not _is_panning:
				var hh := _overlay_gizmo.hit_test(mm.position)
				_overlay_gizmo.set_hover_handle(hh)
				if _vp_container != null:
					_vp_container.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hh != _OverlayGizmo.HANDLE.NONE else Control.CURSOR_ARROW
			return false

		if _overlay_drag_mode == OVERLAY_DRAG.SURFACE:
			var hit_info := _raycast_mesh_surface(mm.position)
			if not hit_info.is_empty():
				_set_overlay_surface_point(hit_info["local_pos"], hit_info["local_nrm"])
			else:
				var vp_w: float = _vp_container.size.x if (_vp_container != null and _vp_container.size.x > 0.0) else float(maxi(1, _vp.size.x))
				var sens := (_overlay_base_size.x * _overlay_scale_all / vp_w) * 1.5
				var right_axis := _overlay_right.rotated(_overlay_dir, deg_to_rad(_overlay_rot))
				var up_axis := _overlay_up.rotated(_overlay_dir, deg_to_rad(_overlay_rot))
				_overlay_pos += right_axis * (mm.relative.x * sens) - up_axis * (mm.relative.y * sens)
			_update_overlay_preview()
			accept_event()
			return true

		elif _overlay_drag_mode == OVERLAY_DRAG.PLANE and _overlay_gizmo != null:
			var pr_p := _overlay_gizmo.project_ray_to_overlay_plane(mm.position, _overlay_drag_plane_pt, _overlay_drag_plane_nrm)
			if bool(pr_p["ok"]):
				var d3: Vector3 = (pr_p["pos"] as Vector3) - _overlay_drag_start_hit
				var right_ax := _overlay_right.rotated(_overlay_dir, deg_to_rad(_overlay_rot))
				var up_ax := _overlay_up.rotated(_overlay_dir, deg_to_rad(_overlay_rot))
				_overlay_offset = _overlay_drag_start_offset + Vector2(d3.dot(right_ax), d3.dot(up_ax))
				_sync_overlay_sliders_from_state()
				_update_overlay_preview()
			accept_event()
			return true

		elif _overlay_drag_mode == OVERLAY_DRAG.ROTATE and _overlay_gizmo != null:
			var c2d := _overlay_gizmo.get_screen_center() if _overlay_gizmo.has_screen_center() else mm.position
			var cur_ang := (mm.position - c2d).angle()
			var delta_deg := rad_to_deg(wrapf(cur_ang - _overlay_drag_start_angle, -PI, PI))
			var new_rot := wrapf(_overlay_drag_start_rot + delta_deg, -180.0, 180.0)
			var snap_on := mm.shift_pressed or Input.is_key_pressed(KEY_SHIFT)
			if snap_on:
				new_rot = _OverlayGizmo.snap_angle_15(new_rot)
			_overlay_rot = new_rot
			_overlay_gizmo.set_drag_info(_OverlayGizmo.HANDLE.ROTATE, "%.0f°%s" % [_overlay_rot, " (15°)" if snap_on else ""], mm.position, snap_on)
			_sync_overlay_sliders_from_state()
			_update_overlay_preview()
			accept_event()
			return true

		elif (_overlay_drag_mode == OVERLAY_DRAG.SCALE_UNIFORM or _overlay_drag_mode == OVERLAY_DRAG.SCALE_X or _overlay_drag_mode == OVERLAY_DRAG.SCALE_Y) and _overlay_gizmo != null:
			var pr_s := _overlay_gizmo.project_ray_to_overlay_plane(mm.position, _overlay_drag_plane_pt, _overlay_drag_plane_nrm)
			if bool(pr_s["ok"]):
				var right_ax := _overlay_right.rotated(_overlay_dir, deg_to_rad(_overlay_rot))
				var up_ax := _overlay_up.rotated(_overlay_dir, deg_to_rad(_overlay_rot))
				if _overlay_resize_one_side:
					var d_pos: Vector3 = (pr_s["pos"] as Vector3) - _overlay_pos
					var cur_x := d_pos.dot(right_ax)
					var cur_y := d_pos.dot(up_ax)
					var base_w := maxf(0.001, _overlay_base_size.x * _overlay_scale_all)
					var base_h := maxf(0.001, _overlay_base_size.y * _overlay_scale_all)
					if _overlay_drag_mode == OVERLAY_DRAG.SCALE_X:
						if _overlay_drag_handle_id == _OverlayGizmo.HANDLE.EDGE_R:
							var req_w := maxf(0.04, cur_x - _overlay_drag_start_xmin)
							_overlay_scale_x = clampf(req_w / base_w, 0.05, 10.0)
							var act_w := base_w * _overlay_scale_x
							_overlay_offset.x = _overlay_drag_start_xmin + act_w * 0.5
						else:
							var req_w := maxf(0.04, _overlay_drag_start_xmax - cur_x)
							_overlay_scale_x = clampf(req_w / base_w, 0.05, 10.0)
							var act_w := base_w * _overlay_scale_x
							_overlay_offset.x = _overlay_drag_start_xmax - act_w * 0.5
					elif _overlay_drag_mode == OVERLAY_DRAG.SCALE_Y:
						if _overlay_drag_handle_id == _OverlayGizmo.HANDLE.EDGE_T:
							var req_h := maxf(0.04, cur_y - _overlay_drag_start_ymin)
							_overlay_scale_y = clampf(req_h / base_h, 0.05, 10.0)
							var act_h := base_h * _overlay_scale_y
							_overlay_offset.y = _overlay_drag_start_ymin + act_h * 0.5
						else:
							var req_h := maxf(0.04, _overlay_drag_start_ymax - cur_y)
							_overlay_scale_y = clampf(req_h / base_h, 0.05, 10.0)
							var act_h := base_h * _overlay_scale_y
							_overlay_offset.y = _overlay_drag_start_ymax - act_h * 0.5
					else:
						var is_right := (_overlay_drag_handle_id == _OverlayGizmo.HANDLE.CORNER_TR or _overlay_drag_handle_id == _OverlayGizmo.HANDLE.CORNER_BR)
						var is_top := (_overlay_drag_handle_id == _OverlayGizmo.HANDLE.CORNER_TL or _overlay_drag_handle_id == _OverlayGizmo.HANDLE.CORNER_TR)
						var ax := _overlay_drag_start_xmin if is_right else _overlay_drag_start_xmax
						var ay := _overlay_drag_start_ymin if is_top else _overlay_drag_start_ymax
						var sx_dir := 1.0 if is_right else -1.0
						var sy_dir := 1.0 if is_top else -1.0
						var req_w := maxf(0.04, (cur_x - ax) * sx_dir)
						var req_h := maxf(0.04, (cur_y - ay) * sy_dir)
						if mm.alt_pressed or Input.is_key_pressed(KEY_ALT):
							_overlay_scale_x = clampf(req_w / base_w, 0.05, 10.0)
							_overlay_scale_y = clampf(req_h / base_h, 0.05, 10.0)
						else:
							var old_w := maxf(0.04, _overlay_drag_start_xmax - _overlay_drag_start_xmin)
							var old_h := maxf(0.04, _overlay_drag_start_ymax - _overlay_drag_start_ymin)
							var ratio := maxf(req_w / old_w, req_h / old_h)
							_overlay_scale_all = clampf(_overlay_drag_start_scale * ratio, 0.02, 20.0)
						var act_w := _overlay_base_size.x * _overlay_scale_all * _overlay_scale_x
						var act_h := _overlay_base_size.y * _overlay_scale_all * _overlay_scale_y
						_overlay_offset.x = ax + sx_dir * act_w * 0.5
						_overlay_offset.y = ay + sy_dir * act_h * 0.5
				else:
					var d3: Vector3 = (pr_s["pos"] as Vector3) - _overlay_drag_plane_pt
					if _overlay_drag_mode == OVERLAY_DRAG.SCALE_UNIFORM:
						if mm.alt_pressed or Input.is_key_pressed(KEY_ALT):
							var qx := maxf(0.02, absf(d3.dot(right_ax)))
							var qy := maxf(0.02, absf(d3.dot(up_ax)))
							_overlay_scale_x = clampf((qx * 2.0) / maxf(0.001, _overlay_base_size.x * _overlay_scale_all), 0.05, 10.0)
							_overlay_scale_y = clampf((qy * 2.0) / maxf(0.001, _overlay_base_size.y * _overlay_scale_all), 0.05, 10.0)
						else:
							var dist_p := maxf(0.01, Vector2(d3.dot(right_ax), d3.dot(up_ax)).length())
							var ratio := dist_p / maxf(0.01, _overlay_drag_start_dist)
							_overlay_scale_all = clampf(_overlay_drag_start_scale * ratio, 0.02, 20.0)
					elif _overlay_drag_mode == OVERLAY_DRAG.SCALE_X:
						var qx := maxf(0.02, absf(d3.dot(right_ax)))
						_overlay_scale_x = clampf((qx * 2.0) / maxf(0.001, _overlay_base_size.x * _overlay_scale_all), 0.05, 10.0)
					elif _overlay_drag_mode == OVERLAY_DRAG.SCALE_Y:
						var qy := maxf(0.02, absf(d3.dot(up_ax)))
						_overlay_scale_y = clampf((qy * 2.0) / maxf(0.001, _overlay_base_size.y * _overlay_scale_all), 0.05, 10.0)
				var eff_w := _overlay_base_size.x * _overlay_scale_all * _overlay_scale_x
				var eff_h := _overlay_base_size.y * _overlay_scale_all * _overlay_scale_y
				_overlay_gizmo.set_drag_info(_overlay_drag_handle_id, I18nScript.t("%.2f× (%.2f×%.2f m)") % [_overlay_scale_all, eff_w, eff_h], mm.position, false)
				_sync_overlay_sliders_from_state()
				_update_overlay_preview()
			accept_event()
			return true
	return false


static func _extract_target_session_steps(ti: int, stack: Array, glow_stack: Array) -> Dictionary:
	var out_imgs: Array = []
	var out_glows: Array = []
	var prev_im: Image = null
	var prev_gim: Image = null
	var first := true
	for si in range(stack.size()):
		var step = stack[si]
		if not (step is Array) or ti >= (step as Array).size():
			continue
		var im = (step as Array)[ti]
		if not (im is Image):
			continue
		var im_ref := im as Image
		var gim_raw = null
		if si < glow_stack.size():
			var gstep = glow_stack[si]
			if gstep is Array and ti < (gstep as Array).size():
				gim_raw = (gstep as Array)[ti]
		var gim_ref: Image = (gim_raw as Image) if (gim_raw is Image) else null
		if not first and im_ref == prev_im and gim_ref == prev_gim:
			continue
		first = false
		prev_im = im_ref
		prev_gim = gim_ref
		out_imgs.append(im_ref.duplicate())
		out_glows.append(gim_ref.duplicate() if gim_ref != null else null)
	while out_imgs.size() > MAX_UNDO:
		out_imgs.pop_front()
		if not out_glows.is_empty():
			out_glows.pop_front()
	return {"imgs": out_imgs, "glows": out_glows}


# ==============================================================================
# Живые наклейки (Decal + TextureLib + стартовый пак FPV-арена)
# ==============================================================================

func _build_decal_ui() -> void:
	var parent_host: Control = _left_body if _left_body != null else self
	_decal_panel_refs = _PainterUi.build_decal_panel(parent_host, {
		"on_grab_toggled": func(on: bool):
			_overlay_drag_grab_mode = on
			_sync_overlay_behavior_toggles(),
		"on_one_side_toggled": func(on: bool):
			_overlay_resize_one_side = on
			_sync_overlay_behavior_toggles(),
		"on_hd_toggled": func(on: bool):
			_decal_hd_bake = on
			_sync_overlay_behavior_toggles(),
		"on_scale_all": func(v: float):
			_overlay_scale_all = v
			_update_overlay_preview(),
		"on_scale_x": func(v: float):
			_overlay_scale_x = v
			_update_overlay_preview(),
		"on_scale_y": func(v: float):
			_overlay_scale_y = v
			_update_overlay_preview(),
		"on_rot": func(v: float):
			_overlay_rot = v
			_update_overlay_preview(),
		"on_opacity": func(v: float):
			_overlay_opacity = v
			_update_overlay_preview(),
		"on_blend": func(v: float):
			_decal_blend = clampf(v, 0.0, 1.0)
			_update_overlay_preview(),
		"on_depth": func(v: float):
			_decal_depth = clampf(v, _IO.DECAL_MIN_DEPTH, _IO.DECAL_MAX_DEPTH)
			_update_overlay_preview(),
		"on_neon_toggled": func(on: bool):
			_decal_neon = on
			_update_decal_neon_ui()
			_update_overlay_preview(),
		"on_neon_energy": func(v: float):
			_decal_neon_energy = clampf(v, 0.2, 4.0)
			_update_overlay_preview(),
		"on_fit": _fit_overlay_to_face,
		"on_rot90": func():
			_overlay_rot = wrapf(_overlay_rot + 90.0, -180.0, 180.0)
			_sync_overlay_sliders_from_state()
			_update_overlay_preview(),
		"on_flip_x": func():
			_overlay_flip_x = not _overlay_flip_x
			_update_decal_flip_ui()
			_update_overlay_preview(),
		"on_flip_y": func():
			_overlay_flip_y = not _overlay_flip_y
			_update_decal_flip_ui()
			_update_overlay_preview(),
		"on_done": _finish_decal_edit,
		"on_duplicate": _duplicate_active_decal,
		"on_bake_to_paint": _bake_active_decal_to_paint,
		"on_delete": _delete_active_decal,
	})
	_stickers_drawer_refs = _PainterUi.build_stickers_drawer(parent_host, {
		"on_close": func():
			_set_active_tab(STUDIO_TAB.PAINT),
		"on_place_mode_stamp": func():
			_set_decal_place_mode(DECAL_PLACE_MODE.STAMP),
		"on_place_mode_live": func():
			_set_decal_place_mode(DECAL_PLACE_MODE.LIVE),
		"on_import_sticker": func():
			_file_dialog_mode = "stamp_file" if _decal_place_mode == DECAL_PLACE_MODE.STAMP else "sticker"
			if _overlay_file_dialog != null:
				_overlay_file_dialog.popup_centered_ratio(0.7),
	})
	_tab_decals_box = _stickers_drawer_refs.get("panel") as Control
	_sync_overlay_behavior_toggles()
	_update_decal_place_mode_ui()


func _set_decal_place_mode(mode: int) -> void:
	_decal_place_mode = DECAL_PLACE_MODE.LIVE if mode == DECAL_PLACE_MODE.LIVE else DECAL_PLACE_MODE.STAMP
	_update_decal_place_mode_ui()


func _update_decal_place_mode_ui() -> void:
	if _stickers_drawer_refs.is_empty():
		return
	var is_stamp := (_decal_place_mode == DECAL_PLACE_MODE.STAMP)
	var btn_stamp := _stickers_drawer_refs.get("btn_mode_stamp") as Button
	if btn_stamp != null:
		btn_stamp.set_pressed_no_signal(is_stamp)
		_PainterUi.style_toggle_btn(btn_stamp, is_stamp, _UITokens.ACCENT_PRIMARY)
	var btn_live := _stickers_drawer_refs.get("btn_mode_live") as Button
	if btn_live != null:
		btn_live.set_pressed_no_signal(not is_stamp)
		_PainterUi.style_toggle_btn(btn_live, not is_stamp, _UITokens.ACCENT_PRIMARY)
	var lbl_desc := _stickers_drawer_refs.get("lbl_desc") as Label
	if lbl_desc != null:
		if is_stamp:
			lbl_desc.text = I18nScript.t("Stamp bakes directly into the texture (∞). Switch to \"Live\" for neon, seams across objects, and editing later.")
		else:
			lbl_desc.text = I18nScript.t("Live decal (limit %d) — great for neon, seams across objects, and editing later.") % _IO.MAX_MAP_DECALS
	var btn_import := _stickers_drawer_refs.get("btn_import") as Button
	if btn_import != null:
		if is_stamp:
			btn_import.tooltip_text = I18nScript.t("Load PNG/JPG/WebP and stamp into texture (option to save to \"My Stickers\")")
		else:
			btn_import.tooltip_text = I18nScript.t("Load PNG/JPG/WebP as a live decal (≤ 512 px)")


func _toggle_stickers_drawer() -> void:
	_set_active_tab(STUDIO_TAB.DECALS)


func _update_decal_count_labels() -> void:
	var cnt := _working_decals.size()
	if _btn_tab_decals != null:
		_btn_tab_decals.text = I18nScript.t("Decals (%d)") % cnt
	var col_cnt := _UITokens.STATE_DANGER if cnt >= _IO.MAX_MAP_DECALS else _UITokens.ACCENT_PRIMARY
	var lbl_d := _decal_panel_refs.get("lbl_count") as Label
	if lbl_d != null:
		lbl_d.text = I18nScript.t("Decals: %d / %d") % [cnt, _IO.MAX_MAP_DECALS]
		lbl_d.add_theme_color_override("font_color", col_cnt)
	var lbl_s := _stickers_drawer_refs.get("lbl_count") as Label
	if lbl_s != null:
		lbl_s.text = I18nScript.t("On map: %d / %d") % [cnt, _IO.MAX_MAP_DECALS]
		lbl_s.add_theme_color_override("font_color", col_cnt)
	var btn_live := _stickers_drawer_refs.get("btn_mode_live") as Button
	if btn_live != null:
		btn_live.text = I18nScript.t("Live decal (%d / %d)") % [cnt, _IO.MAX_MAP_DECALS]
	_update_arena_weight_indicator(false)


func _update_decal_neon_ui() -> void:
	var btn := _decal_panel_refs.get("btn_neon") as Button
	if btn == null:
		return
	btn.set_pressed_no_signal(_decal_neon)
	btn.text = I18nScript.t("Neon glow: ON") if _decal_neon else I18nScript.t("Neon glow: OFF")
	_PainterUi.style_toggle_btn(btn, _decal_neon, _UITokens.ACCENT_PRIMARY)


func _update_decal_flip_ui() -> void:
	var bfx := _decal_panel_refs.get("btn_flip_x") as Button
	if bfx != null:
		bfx.set_pressed_no_signal(_overlay_flip_x)
		_PainterUi.style_toggle_btn(bfx, _overlay_flip_x, Color("#39D3FF"))
	var bfy := _decal_panel_refs.get("btn_flip_y") as Button
	if bfy != null:
		bfy.set_pressed_no_signal(_overlay_flip_y)
		_PainterUi.style_toggle_btn(bfy, _overlay_flip_y, Color("#39D3FF"))


func _get_merged_map_data_for_stickers() -> Dictionary:
	var tex_merged: Dictionary = {}
	if _map_data_ref is Dictionary and _map_data_ref.get("textures") is Dictionary:
		tex_merged = (_map_data_ref["textures"] as Dictionary).duplicate(false)
	for tk in _added_sticker_textures:
		tex_merged[tk] = _added_sticker_textures[tk]
	return {"textures": tex_merged, "decals": _working_decals}


func _get_nearby_decals() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var world_aabb := AABB(_preview_aabb.position + _pivot_center, _preview_aabb.size)
	for raw_d in _working_decals:
		if not (raw_d is Dictionary):
			continue
		var d := raw_d as Dictionary
		var dpos := _IO.vec3(d.get("pos"), Vector3.ZERO)
		var sz := _IO.vec3(d.get("size"), Vector3(1.5, _IO.DECAL_DEFAULT_DEPTH, 1.5))
		var pad := maxf(maxf(sz.x, sz.y), sz.z) + 2.0
		if world_aabb.grow(pad).has_point(dpos):
			out.append(d)
	return out


func _rebuild_preview_decals() -> void:
	for did in _decal_nodes:
		var old_n = _decal_nodes[did]
		if old_n is Node and is_instance_valid(old_n):
			if (old_n as Node).get_parent() != null:
				(old_n as Node).get_parent().remove_child(old_n as Node)
			(old_n as Node).queue_free()
	_decal_nodes.clear()
	if _pivot == null:
		return
	for d in _get_nearby_decals():
		var did := str(d.get("id", ""))
		var node := _IO.build_decal_node(d, _pivot_center, true)
		if node != null:
			_pivot.add_child(node)
			_decal_nodes[did] = node


static func _clear_container_children(c: Node) -> void:
	if c == null:
		return
	for ch in c.get_children():
		c.remove_child(ch)
		ch.queue_free()


static func _make_sticker_tile_btn(tex: Texture2D, title: String, tip: String, on_click: Callable) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(88.0, 82.0)
	btn.focus_mode = Control.FOCUS_NONE
	btn.tooltip_text = tip
	_PainterUi.style_toggle_btn(btn, false, _UITokens.ACCENT_PRIMARY)
	btn.pressed.connect(on_click)
	var vb := VBoxContainer.new()
	vb.set_anchors_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 4.0
	vb.offset_right = -4.0
	vb.offset_top = 4.0
	vb.offset_bottom = -4.0
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 2)
	btn.add_child(vb)
	var tr := TextureRect.new()
	tr.texture = tex
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(0.0, 50.0)
	tr.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(tr)
	var lbl := Label.new()
	lbl.text = title
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.clip_text = true
	lbl.add_theme_font_size_override("font_size", 10)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(lbl)
	return btn


func _decal_display_name(d: Dictionary) -> String:
	var pid := str(d.get("pack_id", ""))
	if not pid.is_empty():
		var meta := _DecalPackLib.get_item_meta(pid)
		return I18nScript.t(str(meta.get("name", pid)))
	var tid := str(d.get("tex_id", ""))
	if _added_sticker_textures.has(tid):
		return str((_added_sticker_textures[tid] as Dictionary).get("name", tid))
	var rec := _TextureLib.get_tex_rec(tid)
	return str(rec.get("name", tid)) if not rec.is_empty() else tid


func _refresh_stickers_drawer() -> void:
	_update_decal_count_labels()
	_update_decal_place_mode_ui()
	if _stickers_drawer_refs.is_empty():
		return
	var pack_grid := _stickers_drawer_refs.get("pack_grid") as GridContainer
	var user_grid := _stickers_drawer_refs.get("user_grid") as GridContainer
	var lbl_user_empty := _stickers_drawer_refs.get("lbl_user_empty") as Label
	var live_vbox := _stickers_drawer_refs.get("live_vbox") as VBoxContainer
	var lbl_live_empty := _stickers_drawer_refs.get("lbl_live_empty") as Label

	_clear_container_children(pack_grid)
	if pack_grid != null:
		for item in _DecalPackLib.PACK_ITEMS:
			var pid := str(item["id"])
			var p_name := I18nScript.t(str(item["name"]))
			var p_tex := _DecalPackLib.get_sticker_texture(pid)
			var b := _make_sticker_tile_btn(p_tex, p_name, p_name + I18nScript.t("\nFPV-Arena starter pack (0 B in map)"), func():
				_on_pack_sticker_clicked(pid)
			)
			pack_grid.add_child(b)

	_clear_container_children(user_grid)
	var user_list := _DecalPackLib.list_user_stickers(_get_merged_map_data_for_stickers())
	if lbl_user_empty != null:
		lbl_user_empty.visible = user_list.is_empty()
	if user_grid != null:
		for rec in user_list:
			var r_copy := rec.duplicate()
			var r_name := str(r_copy.get("name", I18nScript.t("Sticker")))
			var r_tex := _TextureLib.get_image_texture_from_rec(r_copy)
			var b := _make_sticker_tile_btn(r_tex, r_name, r_name + I18nScript.t("\nReused without duplicating VRAM"), func():
				_on_user_sticker_clicked(r_copy)
			)
			user_grid.add_child(b)

	_clear_container_children(live_vbox)
	var nearby := _get_nearby_decals()
	if lbl_live_empty != null:
		lbl_live_empty.visible = nearby.is_empty()
	if live_vbox != null:
		for d in nearby:
			var did := str(d.get("id", ""))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			var sz := _IO.vec3(d.get("size"), Vector3(1.5, 0.35, 1.5))
			var btn_pick := Button.new()
			btn_pick.size_flags_horizontal = SIZE_EXPAND_FILL
			btn_pick.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn_pick.focus_mode = FOCUS_NONE
			var neon_tag := I18nScript.t(" [Neon]") if bool(d.get("neon", false)) else ""
			btn_pick.text = I18nScript.t("%s (%.1f×%.1f m)%s") % [_decal_display_name(d), sz.x, sz.z, neon_tag]
			var d_tex := _IO.resolve_decal_texture(d)
			if d_tex != null:
				btn_pick.icon = d_tex
				btn_pick.expand_icon = true
			_PainterUi.style_toggle_btn(btn_pick, _decal_mode_active and _active_decal_id == did, _UITokens.ACCENT_PRIMARY)
			btn_pick.pressed.connect(func():
				_select_live_decal(did)
			)
			row.add_child(btn_pick)
			var btn_rm := Button.new()
			btn_rm.text = ""
			UIIcons.set_button_icon(btn_rm, "trash", 14)
			btn_rm.focus_mode = FOCUS_NONE
			btn_rm.tooltip_text = I18nScript.t("Delete decal")
			_PainterUi.style_action_btn(btn_rm, "danger")
			btn_rm.pressed.connect(func():
				_delete_decal_by_id(did)
			)
			row.add_child(btn_rm)
			live_vbox.add_child(row)


func _find_decal_index(decal_id: String) -> int:
	for i in range(_working_decals.size()):
		var d = _working_decals[i]
		if d is Dictionary and str((d as Dictionary).get("id", "")) == decal_id:
			return i
	return -1


func _start_stamp_from_image(img: Image, display_name: String, default_neon: bool = false) -> bool:
	if img == null or img.is_empty():
		return false
	var iw := maxi(1, img.get_width())
	var ih := maxi(1, img.get_height())
	_start_overlay(img, iw, ih, display_name, false, display_name)
	var max_wh := float(maxi(iw, ih))
	var base_len := clampf(minf(maxf(_preview_aabb.size.x, 0.4), maxf(_preview_aabb.size.y, 0.4)) * 0.65, 0.35, 1.6)
	_overlay_base_size = Vector2(maxf(0.15, base_len * (float(iw) / max_wh)), maxf(0.15, base_len * (float(ih) / max_wh)))
	if default_neon:
		_overlay_neon = true
		_update_overlay_neon_ui()
	_update_overlay_preview()
	return true


func _start_stamp_from_pack(pack_id: String) -> bool:
	if not _DecalPackLib.is_pack_id(pack_id):
		return false
	var meta := _DecalPackLib.get_item_meta(pack_id)
	var img := _DecalPackLib.get_sticker_image(pack_id)
	var s_name := str(meta.get("name", pack_id))
	return _start_stamp_from_image(img, s_name, bool(meta.get("default_neon", false)))


func _start_stamp_from_user_sticker(rec: Dictionary) -> bool:
	var cln := _TextureLib.clean_rec(rec)
	if cln.is_empty():
		return false
	var img := _TextureLib.decode_image(cln)
	if img == null or img.is_empty():
		return false
	return _start_stamp_from_image(img, str(cln.get("name", I18nScript.t("Sticker"))), false)


func _on_pack_sticker_clicked(pack_id: String) -> void:
	if _decal_place_mode == DECAL_PLACE_MODE.STAMP:
		_start_stamp_from_pack(pack_id)
	else:
		_spawn_pack_decal(pack_id)


func _on_user_sticker_clicked(rec: Dictionary) -> void:
	if _decal_place_mode == DECAL_PLACE_MODE.STAMP:
		_start_stamp_from_user_sticker(rec)
	else:
		_spawn_user_sticker_decal(rec)


func _spawn_pack_decal(pack_id: String) -> Dictionary:
	if not _DecalPackLib.is_pack_id(pack_id):
		return {}
	if _working_decals.size() >= _IO.MAX_MAP_DECALS:
		_show_message(I18nScript.t("Limit reached: max %d decals per map. Bake unused decals into paint or delete them.") % _IO.MAX_MAP_DECALS)
		return {}
	var meta := _DecalPackLib.get_item_meta(pack_id)
	var img := _DecalPackLib.get_sticker_image(pack_id)
	return _spawn_decal_dict({"pack_id": pack_id, "neon": bool(meta.get("default_neon", false))}, img)


func _spawn_user_sticker_decal(rec: Dictionary) -> Dictionary:
	var cln := _TextureLib.clean_rec(rec)
	if cln.is_empty():
		return {}
	if _working_decals.size() >= _IO.MAX_MAP_DECALS:
		_show_message(I18nScript.t("Limit reached: max %d decals per map. Bake unused decals into paint or delete them.") % _IO.MAX_MAP_DECALS)
		return {}
	if str(cln.get("kind", "")).is_empty():
		cln["kind"] = "sticker"
	var tid := str(cln["id"])
	_added_sticker_textures[tid] = cln
	var cur_tex_dict: Dictionary = _TextureLib.get_textures()
	if not cur_tex_dict.has(tid):
		var tcopy := cur_tex_dict.duplicate(false)
		tcopy[tid] = cln
		_TextureLib.set_textures(tcopy)
	_DecalPackLib.save_user_sticker(cln)
	var img := _TextureLib.decode_image(cln)
	return _spawn_decal_dict({"tex_id": tid, "neon": false}, img)


func _import_sticker_from_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var raw_img := Image.load_from_file(path)
	if raw_img == null or raw_img.is_empty():
		return {}
	return _import_sticker_from_loaded_image(raw_img, path.get_file().get_basename())


func _import_sticker_from_loaded_image(raw_img: Image, display_name: String) -> Dictionary:
	var rec := _TextureLib.build_sticker_from_image(raw_img, display_name, "", _TextureLib.DEFAULT_IMPORT_DIM)
	if rec.is_empty():
		_show_message(I18nScript.t("Failed to prepare sticker from image."))
		return {}
	return _spawn_user_sticker_decal(rec)


func _spawn_decal_dict(seed: Dictionary, img: Image) -> Dictionary:
	if _decal_mode_active:
		_finish_decal_edit()
	elif _overlay_active:
		_cancel_overlay()
	if _shape_dragging:
		_cancel_shape_drag()
	if _any_tex_dirty:
		_BrushEngine.flush_dirty_textures(_targets)
		_any_tex_dirty = false

	_snap_overlay_to_surface()
	var iw := maxi(1, img.get_width() if (img != null and not img.is_empty()) else 256)
	var ih := maxi(1, img.get_height() if (img != null and not img.is_empty()) else 256)
	var max_wh := float(maxi(iw, ih))
	var base_len := clampf(minf(maxf(_preview_aabb.size.x, 0.4), maxf(_preview_aabb.size.y, 0.4)) * 0.65, 0.35, 1.6)
	var w := maxf(0.15, base_len * (float(iw) / max_wh))
	var h := maxf(0.15, base_len * (float(ih) / max_wh))

	var n_ax := (-_overlay_dir).normalized()
	var r_ax := _overlay_right.normalized()
	var u_ax := _overlay_up.normalized()
	var decal_basis := Basis(r_ax, n_ax, -u_ax).orthonormalized()
	var eu := decal_basis.get_euler()

	var raw_d: Dictionary = {
		"id": _IO.make_decal_id(),
		"pos": [_overlay_pos.x + _pivot_center.x, _overlay_pos.y + _pivot_center.y, _overlay_pos.z + _pivot_center.z],
		"rot": [rad_to_deg(eu.x), rad_to_deg(eu.y), rad_to_deg(eu.z)],
		"size": [w, _IO.DECAL_DEFAULT_DEPTH, h],
		"blend": 0.0,
		"opacity": 1.0,
		"neon": bool(seed.get("neon", false)),
		"neon_energy": 1.8,
		"flip_x": false,
		"flip_y": false,
	}
	if seed.has("pack_id"):
		raw_d["pack_id"] = str(seed["pack_id"])
	elif seed.has("tex_id"):
		raw_d["tex_id"] = str(seed["tex_id"])
	var cln := _IO.clean_decal_dict(raw_d)
	if cln.is_empty():
		return {}

	_working_decals.append(cln)
	_decals_modified = true
	var did := str(cln["id"])
	var node := _IO.build_decal_node(cln, _pivot_center, true)
	if node != null and _pivot != null:
		_pivot.add_child(node)
		_decal_nodes[did] = node

	_select_live_decal(did)
	return cln


func _select_live_decal(decal_id: String) -> void:
	var idx := _find_decal_index(decal_id)
	if idx < 0:
		return
	var d: Dictionary = _working_decals[idx]
	if _shape_dragging:
		_cancel_shape_drag()
	if _overlay_active and not _decal_mode_active:
		_cancel_overlay()
	if _any_tex_dirty:
		_BrushEngine.flush_dirty_textures(_targets)
		_any_tex_dirty = false

	_hover_pending = false
	_hover_has_3d = false
	_hover_px = Vector2i(-1000, -1000)
	_set_all_grid_param("hover_valid", false)

	_decal_mode_active = true
	_overlay_active = true
	_active_decal_id = decal_id
	_loaded_img = _IO.resolve_decal_image(d)
	if _loaded_img == null or _loaded_img.is_empty():
		_loaded_img = Image.create(64, 64, false, Image.FORMAT_RGBA8)

	var wpos := _IO.vec3(d.get("pos"), _pivot_center)
	var rdeg := _IO.vec3(d.get("rot"), Vector3.ZERO)
	var sz := _IO.vec3(d.get("size"), Vector3(1.5, _IO.DECAL_DEFAULT_DEPTH, 1.5))
	var b := Basis.from_euler(Vector3(deg_to_rad(rdeg.x), deg_to_rad(rdeg.y), deg_to_rad(rdeg.z))).orthonormalized()
	_overlay_pos = wpos - _pivot_center
	_overlay_dir = (-b.y).normalized()
	_overlay_right = b.x.normalized()
	_overlay_up = (-b.z).normalized()
	_overlay_base_size = Vector2(maxf(0.05, sz.x), maxf(0.05, sz.z))
	_overlay_offset = Vector2.ZERO
	_overlay_scale_all = 1.0
	_overlay_scale_x = 1.0
	_overlay_scale_y = 1.0
	_overlay_rot = 0.0
	_overlay_flip_x = bool(d.get("flip_x", false))
	_overlay_flip_y = bool(d.get("flip_y", false))
	_overlay_opacity = clampf(float(d.get("opacity", 1.0)), 0.05, 1.0)
	_overlay_tile = false
	_overlay_mode = OVERLAY_MODE.PROJECTION
	_overlay_drag_mode = OVERLAY_DRAG.NONE
	_is_dragging_overlay = false
	_decal_blend = clampf(float(d.get("blend", 0.0)), 0.0, 1.0)
	_decal_neon = bool(d.get("neon", false))
	_decal_neon_energy = clampf(float(d.get("neon_energy", 1.8)), 0.2, 4.0)
	_decal_depth = clampf(sz.y, _IO.DECAL_MIN_DEPTH, _IO.DECAL_MAX_DEPTH)

	var lbl_info := _decal_panel_refs.get("lbl_info") as Label
	if lbl_info != null:
		var src_tag := I18nScript.t("0 B (FPV pack)") if d.has("pack_id") else I18nScript.t("WebP from library")
		lbl_info.text = "%s • %s" % [_decal_display_name(d), src_tag]
	_update_decal_count_labels()
	_update_decal_neon_ui()
	_update_decal_flip_ui()
	_sync_overlay_sliders_from_state()

	_sync_left_panel_mode()
	_update_history_buttons()
	if _overlay_gizmo != null:
		_overlay_gizmo.set_active(true)
	_update_overlay_preview()


func _sync_active_decal_from_gizmo() -> void:
	if not _decal_mode_active or _active_decal_id.is_empty():
		return
	var idx := _find_decal_index(_active_decal_id)
	if idx < 0:
		return
	var rot_rad := deg_to_rad(_overlay_rot)
	var r_ax := _overlay_right.rotated(_overlay_dir, rot_rad).normalized()
	var u_ax := _overlay_up.rotated(_overlay_dir, rot_rad).normalized()
	var n_ax := (-_overlay_dir).normalized()
	var ctr_pivot := _overlay_pos + r_ax * _overlay_offset.x + u_ax * _overlay_offset.y
	var eff_w := clampf(_overlay_base_size.x * _overlay_scale_all * _overlay_scale_x, 0.05, 64.0)
	var eff_h := clampf(_overlay_base_size.y * _overlay_scale_all * _overlay_scale_y, 0.05, 64.0)
	var decal_basis := Basis(r_ax, n_ax, -u_ax).orthonormalized()
	var eu := decal_basis.get_euler()

	var d: Dictionary = (_working_decals[idx] as Dictionary).duplicate()
	d["pos"] = [ctr_pivot.x + _pivot_center.x, ctr_pivot.y + _pivot_center.y, ctr_pivot.z + _pivot_center.z]
	d["rot"] = [rad_to_deg(eu.x), rad_to_deg(eu.y), rad_to_deg(eu.z)]
	d["size"] = [eff_w, clampf(_decal_depth, _IO.DECAL_MIN_DEPTH, _IO.DECAL_MAX_DEPTH), eff_h]
	d["blend"] = clampf(_decal_blend, 0.0, 1.0)
	d["opacity"] = clampf(_overlay_opacity, 0.05, 1.0)
	d["neon"] = _decal_neon
	d["neon_energy"] = clampf(_decal_neon_energy, 0.2, 4.0)
	d["flip_x"] = _overlay_flip_x
	d["flip_y"] = _overlay_flip_y

	var cln := _IO.clean_decal_dict(d)
	if cln.is_empty():
		return
	_working_decals[idx] = cln
	_decals_modified = true
	var d_node := _decal_nodes.get(_active_decal_id) as Decal
	if d_node == null or not is_instance_valid(d_node):
		d_node = _IO.build_decal_node(cln, _pivot_center, true)
		if d_node != null and _pivot != null:
			_pivot.add_child(d_node)
			_decal_nodes[_active_decal_id] = d_node
	else:
		_IO.apply_decal_node_props(d_node, cln, _pivot_center, true)


func _finish_decal_edit() -> void:
	if not _decal_mode_active:
		return
	_sync_active_decal_from_gizmo()
	_decal_mode_active = false
	_overlay_active = false
	_active_decal_id = ""
	_overlay_drag_mode = OVERLAY_DRAG.NONE
	_is_dragging_overlay = false
	_loaded_img = null
	if _overlay_gizmo != null:
		_overlay_gizmo.set_active(false)
	_sync_left_panel_mode()
	_update_history_buttons()
	_update_decal_count_labels()
	_refresh_stickers_drawer()


func _duplicate_active_decal() -> Dictionary:
	if not _decal_mode_active or _active_decal_id.is_empty():
		return {}
	if _working_decals.size() >= _IO.MAX_MAP_DECALS:
		_show_message(I18nScript.t("Limit reached: max %d decals per map.") % _IO.MAX_MAP_DECALS)
		return {}
	_sync_active_decal_from_gizmo()
	var idx := _find_decal_index(_active_decal_id)
	if idx < 0:
		return {}
	var copy_d: Dictionary = (_working_decals[idx] as Dictionary).duplicate(true)
	copy_d["id"] = _IO.make_decal_id()
	var r_ax := _overlay_right.rotated(_overlay_dir, deg_to_rad(_overlay_rot)).normalized()
	var old_p := _IO.vec3(copy_d.get("pos"), _pivot_center)
	var new_p := old_p + r_ax * 0.25
	copy_d["pos"] = [new_p.x, new_p.y, new_p.z]
	var cln := _IO.clean_decal_dict(copy_d)
	if cln.is_empty():
		return {}
	_working_decals.append(cln)
	_decals_modified = true
	var nid := str(cln["id"])
	var node := _IO.build_decal_node(cln, _pivot_center, true)
	if node != null and _pivot != null:
		_pivot.add_child(node)
		_decal_nodes[nid] = node
	_select_live_decal(nid)
	return cln


func _delete_decal_by_id(did: String) -> void:
	var idx := _find_decal_index(did)
	if idx < 0:
		return
	var was_active := (_decal_mode_active and _active_decal_id == did)
	if was_active:
		_decal_mode_active = false
		_overlay_active = false
		_active_decal_id = ""
		_overlay_drag_mode = OVERLAY_DRAG.NONE
		_is_dragging_overlay = false
		_loaded_img = null
		if _overlay_gizmo != null:
			_overlay_gizmo.set_active(false)
	_working_decals.remove_at(idx)
	_decals_modified = true
	var d_node = _decal_nodes.get(did)
	if d_node is Node and is_instance_valid(d_node):
		if (d_node as Node).get_parent() != null:
			(d_node as Node).get_parent().remove_child(d_node as Node)
		(d_node as Node).queue_free()
	_decal_nodes.erase(did)
	_sync_left_panel_mode()
	_update_history_buttons()
	_refresh_stickers_drawer()


func _delete_active_decal() -> void:
	if _decal_mode_active and not _active_decal_id.is_empty():
		_delete_decal_by_id(_active_decal_id)


func _bake_active_decal_to_paint() -> bool:
	if not _decal_mode_active or _active_decal_id.is_empty():
		return false
	if _any_tex_dirty:
		_BrushEngine.flush_dirty_textures(_targets)
		_any_tex_dirty = false
	_sync_active_decal_from_gizmo()
	var idx := _find_decal_index(_active_decal_id)
	if idx < 0:
		return false
	var d: Dictionary = _working_decals[idx]
	var src_img := _IO.resolve_decal_image(d)
	if src_img == null or src_img.is_empty():
		return false
	if d.has("tint"):
		var tc := _IO.to_color(d["tint"])
		if not tc.is_equal_approx(Color.WHITE):
			src_img = src_img.duplicate() as Image
			if src_img.get_format() != Image.FORMAT_RGBA8:
				src_img.convert(Image.FORMAT_RGBA8)
			var sb := src_img.get_data()
			for i in range(0, sb.size(), 4):
				sb[i] = clampi(roundi(float(sb[i]) * tc.r), 0, 255)
				sb[i + 1] = clampi(roundi(float(sb[i + 1]) * tc.g), 0, 255)
				sb[i + 2] = clampi(roundi(float(sb[i + 2]) * tc.b), 0, 255)
				sb[i + 3] = clampi(roundi(float(sb[i + 3]) * tc.a), 0, 255)
			src_img.set_data(src_img.get_width(), src_img.get_height(), false, Image.FORMAT_RGBA8, sb)

	for td in _targets:
		var im: Image = td.get("img") as Image
		if im != null:
			var dup := im.duplicate() as Image
			if dup.get_format() != Image.FORMAT_RGBA8:
				dup.convert(Image.FORMAT_RGBA8)
			td["base_img_before_overlay"] = dup
	_push_undo_step()

	var bake_state := _build_overlay_state()
	var bake_mode := OVERLAY_MODE.PROJECTION
	if _can_use_wrap_mode() and _active_target_idx >= 0 and _active_target_idx < _targets.size():
		if _OverlayBaker.is_target_smooth_wrappable(_targets[_active_target_idx]):
			bake_mode = OVERLAY_MODE.WRAP
	bake_state["mode"] = bake_mode
	bake_state["tile"] = false
	bake_state["opacity"] = clampf(_overlay_opacity * lerpf(1.0, 0.80, _decal_blend), 0.05, 1.0)
	bake_state["defer_dilate"] = true

	if _decal_hd_bake:
		var affected := _OverlayBaker.find_affected_targets(_targets, bake_state)
		if not affected.is_empty():
			_upgrade_targets_for_hd_photo(1024, affected)

	var neon_on := bool(d.get("neon", false))
	var neon_energy := float(d.get("neon_energy", 1.8))
	var before_imgs: Array[Image] = []
	if neon_on:
		for td in _targets:
			var bim := td.get("base_img_before_overlay") as Image
			before_imgs.append(bim.duplicate() as Image if bim != null else null)

	_OverlayBaker.bake_all_targets(_targets, [], src_img, bake_state)

	for ti in range(_targets.size()):
		var td: Dictionary = _targets[ti]
		var changed := bool(td.get("_last_bake_changed", false))
		td["base_img_before_overlay"] = null
		td.erase("_uf_cache_key")
		td.erase("_uf_cache_val")
		if changed:
			td["modified"] = true
			td["undo_dirty"] = true
			td["tex_dirty"] = false
			td["pad_dirty"] = true
			td["_bytes_dirty"] = true
			if neon_on and ti < before_imgs.size() and before_imgs[ti] != null:
				_stamp_neon_glow_from_diff(td, before_imgs[ti], neon_energy)

	_dilate_dirty_targets(true)
	var baked_id := _active_decal_id
	_delete_decal_by_id(baked_id)
	_update_history_buttons()
	_update_arena_weight_indicator(true)
	return true


func _on_save_pressed() -> void:
	if _shape_dragging:
		_finish_shape_drag(_shape_cur_mouse, _shape_shift_held)
	if _decal_mode_active:
		_finish_decal_edit()
	elif _overlay_active:
		_bake_overlay()
	if _any_tex_dirty:
		_BrushEngine.flush_dirty_textures(_targets)
		_any_tex_dirty = false
	for ti in range(_targets.size()):
		var td: Dictionary = _targets[ti]
		var pid: int = int(td["obj"].get("_paint_id", -1))
		if pid <= 0:
			continue
		var u_ext := _extract_target_session_steps(ti, _multi_undo_stack, _multi_glow_undo_stack)
		var r_ext := _extract_target_session_steps(ti, _multi_redo_stack, _multi_glow_redo_stack)
		var u_save: Array = u_ext["imgs"]
		var r_save: Array = r_ext["imgs"]
		_session_history.erase(pid)
		if not u_save.is_empty() or not r_save.is_empty():
			_session_history[pid] = {
				"undo": u_save,
				"redo": r_save,
				"glow_undo": u_ext["glows"],
				"glow_redo": r_ext["glows"],
			}
			while _session_history.size() > MAX_SESSION_HISTORY_OBJS:
				_session_history.erase(_session_history.keys()[0])
	var results: Array = []
	var paint_objs: Dictionary = {}
	for td in _targets:
		var has_paint_mod := bool(td.get("modified", false)) or (_surface_modified and _IO.has_own_paint_data(td["obj"]))
		if not has_paint_mod:
			continue
		paint_objs[td["obj"]] = true
		_dilate_target_padding(td, false)
		td["pad_dirty"] = false
		var t_img: Image = td["img"]
		var td_filter: String = str(td.get("paint_filter", "linear"))
		var enc: Dictionary = _IO.encode_paint_image(t_img, td_filter)
		var paint_key: String = str(enc.get("key", "paint_png"))
		var b64: String = str(enc.get("b64", ""))
		if b64.is_empty():
			paint_key = "paint_png"
			b64 = Marshalls.raw_to_base64(t_img.save_png_to_buffer())
		var glow_b64: String = _IO.encode_paint_glow_image(td.get("glow_img") as Image)
		var bsz: Vector3 = td["box_sz"] if td["is_box"] else td["final_mesh"].get_aabb().size
		var flat_uvs := PackedFloat32Array()
		if not td["is_box"] and td["mesh_uvs"].size() > 0:
			flat_uvs = to_flat_uv(td["mesh_uvs"])
		results.append({
			"node": td["node"],
			"obj": td["obj"],
			"png": b64,
			"paint_key": paint_key,
			"paint_webp": b64 if paint_key == "paint_webp" else "",
			"paint_glow_webp": glow_b64,
			"paint_filter": td_filter,
			"paint_layered": bool(td.get("paint_layered", true)),
			"paint_max_dim": int(td.get("paint_max_dim", 512)),
			"paint_v": int(td.get("paint_v", 4)),
			"is_box": td["is_box"],
			"paint_size": bsz,
			"flat_uvs": flat_uvs,
			"keep_grid": bool(td.get("base_keep_grid", _keep_grid)),
			"gloss": bool(td.get("base_gloss", _is_gloss)),
			"density": float(td.get("density", _GameRules.PIXEL_DENSITY))
		})
	var base_updates: Array = []
	for td in _targets:
		if not bool(td.get("base_modified", false)):
			continue
		base_updates.append({
			"node": td["node"],
			"obj": td["obj"],
			"tex_id": str(td.get("base_tex_id", "")),
			"tex_scale": float(td.get("base_tex_scale", _TextureLib.DEFAULT_UV_SCALE)),
			"tex_rot": fposmod(float(td.get("base_tex_rot", 0.0)), 360.0),
			"tex_tint": bool(td.get("base_tex_tint", false)),
			"tex_random": bool(td.get("base_tex_random", true)),
			"color": td.get("base_color", _base_color),
			"gloss": bool(td.get("base_gloss", _is_gloss)),
			"keep_grid": bool(td.get("base_keep_grid", _keep_grid)),
			"has_pending_paint": paint_objs.has(td["obj"]),
		})
	if not base_updates.is_empty():
		emit_signal("base_materials_applied", base_updates, _added_base_textures.duplicate(true))
	if not results.is_empty():
		emit_signal("multi_applied", results)
		var r0 = results[0]
		emit_signal("applied", r0["png"], r0["is_box"], r0["paint_size"], r0["flat_uvs"])
	if _decals_modified:
		emit_signal("decals_applied", _working_decals.duplicate(true), _added_sticker_textures.duplicate(true))
	emit_signal("closed")
	queue_free()


func _on_cancel_pressed() -> void:
	if _shape_dragging:
		_cancel_shape_drag()
	if _decal_mode_active:
		_finish_decal_edit()
	elif _overlay_active:
		_cancel_overlay()
	if _map_data_ref is Dictionary and _map_data_ref.get("textures") is Dictionary:
		_TextureLib.set_textures(_map_data_ref["textures"] as Dictionary)
	emit_signal("closed")
	queue_free()


# ==============================================================================
# Статические делегаты в PixelMeshUnwrap (обратная совместимость)
# ==============================================================================

static func resample_painted_object(od: Dictionary, new_size: Vector3, old_size: Vector3) -> void:
	_MeshUnwrap.resample_painted_object(od, new_size, old_size)
static func get_box_size(type: String, s: Vector3) -> Vector3:
	return _MeshUnwrap.get_box_size(type, s)
static func calc_smart_canvas_max_dim(size: Vector3) -> int:
	return _MeshUnwrap.calc_smart_canvas_max_dim(size)
static func box_pad_for_paint_v(paint_v: int) -> int:
	return _MeshUnwrap.box_pad_for_paint_v(paint_v)
static func calc_uniform_box_layout(size: Vector3, pad: int = _MeshUnwrap.BOX_FACE_PAD, max_atlas_size: int = _MeshUnwrap.ATLAS_MAX_SIZE, target_fill: bool = false) -> Dictionary:
	return _MeshUnwrap.calc_uniform_box_layout(size, pad, max_atlas_size, target_fill)
static func _get_legacy_layout(img_w: int, img_h: int) -> Dictionary:
	return _MeshUnwrap._get_legacy_layout(img_w, img_h)
static func _resample_box_faces(src_img: Image, src_layout: Dictionary, dst_img: Image, dst_layout: Dictionary, interp: Image.Interpolation = Image.INTERPOLATE_NEAREST) -> void:
	_MeshUnwrap._resample_box_faces(src_img, src_layout, dst_img, dst_layout, interp)
static func create_unwrapped_box_mesh(mesh_size: Vector3, layout_size: Vector3 = Vector3.ZERO, pad: int = _MeshUnwrap.BOX_FACE_PAD, max_atlas_size: int = _MeshUnwrap.ATLAS_MAX_SIZE, target_fill: bool = false) -> ArrayMesh:
	return _MeshUnwrap.create_unwrapped_box_mesh(mesh_size, layout_size, pad, max_atlas_size, target_fill)
static func is_box_type(type: String) -> bool:
	return _MeshUnwrap.is_box_type(type)
static func to_flat_uv(uvs: PackedVector2Array) -> PackedFloat32Array:
	return _MeshUnwrap.to_flat_uv(uvs)
static func from_flat_uv(flat: Array) -> PackedVector2Array:
	return _MeshUnwrap.from_flat_uv(flat)
static func apply_flat_uvs_to_mesh(m: Mesh, flat: Array) -> Mesh:
	return _MeshUnwrap.apply_flat_uvs_to_mesh(m, flat)
static func unwrap_mesh_charts(source_mesh: Mesh, max_atlas_size: int = _MeshUnwrap.ATLAS_MAX_SIZE, smart_fit: bool = false) -> Dictionary:
	return _MeshUnwrap.unwrap_mesh_charts(source_mesh, max_atlas_size, smart_fit)
static func create_unwrapped_carved_mesh(raw_v: Variant, flat_uvs: Variant) -> ArrayMesh:
	return _MeshUnwrap.create_unwrapped_carved_mesh(raw_v, flat_uvs)
func _dilate_target_padding(td: Dictionary, update_tex: bool = true) -> void:
	var im := td.get("img") as Image
	var uv_mask_v = td.get("uv_mask")
	if im == null or not (uv_mask_v is PackedByteArray):
		return
	var uv_mask := uv_mask_v as PackedByteArray
	if uv_mask.size() != im.get_width() * im.get_height():
		return
	_MeshUnwrap.dilate_uv_padding(im, uv_mask, 4)
	if update_tex:
		var tex := td.get("tex") as ImageTexture
		if tex != null:
			tex.update(im)


func _dilate_dirty_targets(update_tex: bool = true) -> void:
	for td in _targets:
		if bool(td.get("pad_dirty", false)):
			td["pad_dirty"] = false
			_dilate_target_padding(td, update_tex)


static func extract_expanded_normals(source_mesh: Mesh, raw_faces: PackedVector3Array) -> PackedVector3Array:
	return _MeshUnwrap.extract_expanded_normals(source_mesh, raw_faces)
static func dilate_uv_padding(img: Image, uv_mask: PackedByteArray, radius: int = 4) -> void:
	_MeshUnwrap.dilate_uv_padding(img, uv_mask, radius)
static func bleed_transparent_rgb(img: Image, passes: int = 2) -> void:
	_MeshUnwrap.bleed_transparent_rgb(img, passes)
static func create_unwrapped_complex_mesh(type: String, s: Vector3, flat_uvs: Variant, obj: Dictionary = {}) -> ArrayMesh:
	return _MeshUnwrap.create_unwrapped_complex_mesh(type, s, flat_uvs, obj)
static func extract_object_paint_soup(o: Dictionary, mi: MeshInstance3D = null) -> Dictionary:
	return _MeshUnwrap.extract_object_paint_soup(o, mi)
static func reunwrap_and_remap_paint(
	od: Dictionary,
	new_local_verts: PackedVector3Array,
	new_uvs: PackedVector2Array,
	old_world_verts: PackedVector3Array = PackedVector3Array(),
	old_uvs: PackedVector2Array = PackedVector2Array(),
	new_center: Vector3 = Vector3.ZERO,
	keep_existing_uvs: bool = false
) -> void:
	_MeshUnwrap.reunwrap_and_remap_paint(od, new_local_verts, new_uvs, old_world_verts, old_uvs, new_center, keep_existing_uvs)
