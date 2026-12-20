extends Node3D

const IO = preload("res://scripts/maps/custom_map_io.gd")
const AuthorCrypto = preload("res://scripts/maps/author_crypto.gd")
const TrustStore = preload("res://scripts/maps/trust_store.gd")
const TextureLib = preload("res://scripts/maps/texture_lib.gd")
const TextureStore = preload("res://scripts/maps/texture_store.gd")
const TextureSpherePreview = preload("res://scripts/maps/texture_sphere_preview.gd")
const ToolIconScript = preload("res://scripts/maps/tool_icon.gd")
const UITokens = preload("res://ui/ui_constants.gd")
const EDITOR_THEME = preload("res://ui/theme/ui_theme.tres")
const AcidConfirmScene = preload("res://ui/components/confirm_dialog.tscn")
const InfoTipButtonScript = preload("res://ui/components/info_tip_button.gd")
const ARENA = preload("res://maps/test_arena/map.tscn")
const LoadingOverlayScript = preload("res://scripts/ui/loading_overlay.gd")
const I18nScript = preload("res://scripts/core/i18n.gd")
const FLY_SPEED := 8.0
const SLOW_MULT := 0.3
const MOUSE_SENS := 0.0025
const SNAP := 0.5
const REACH := 300.0
const UNDO_MAX := 50
const SHAPES := ["block", "column", "slab", "sphere", "ramp", "wall", "beam", "cone", "pyramid", "prism", "hexcol", "hemisphere", "capsule", "ring", "pipe", "disc", "stick", "octa", "diamond", "frustum", "roof", "pentcol", "octcol", "pillar", "tile", "drone", "mannequin", "gate_sq", "gate_circle", "sig_door_sq", "sig_door_circle", "sig_frame_sq", "sig_frame_circle", "pattern_door_sq", "pattern_door_circle", "pattern_frame_sq", "pattern_frame_circle", "oneway_door_sq", "oneway_door_circle", "duel_role_door_orange_sq", "duel_role_door_orange_circle", "duel_role_door_blue_sq", "duel_role_door_blue_circle", "duel_spawn_1", "duel_spawn_2", "freeze_spawn_blue", "freeze_spawn_orange"]
enum UI { NONE, INV, SIZE, MENU, COLOR, DESC, LAYERS, TPLNEW, PAINT }
enum TOOL { BUILD, BRUSH, SELECT, MOVE, SCALE, DELETE, PLASTIC, SPRINT, RULER }
const AXES := [Vector3(1.0, 0.0, 0.0), Vector3(0.0, 1.0, 0.0), Vector3(0.0, 0.0, 1.0)]
const AXIS_COLS := [Color(1.0, 0.25, 0.25), Color(0.3, 1.0, 0.3), Color(0.3, 0.5, 1.0)]
const GIZ_PLANE_MIN := 0.24
const GIZ_PLANE_MAX := 0.46
const GIZ_PLANE_VIS_DOT := 0.15
const GIZ_PLANE_RAY_DOT := 0.08
const HOLE_SHAPES := [
	{"id": "circle", "name": "Circle (16-seg)"},
	{"id": "square", "name": "Square"},
	{"id": "rect", "name": "Rectangle"},
	{"id": "triangle", "name": "Triangle"},
	{"id": "diamond", "name": "Diamond"},
	{"id": "hex", "name": "Hexagon"},
	{"id": "oct", "name": "Octagon"},
	{"id": "oval", "name": "Oval"},
	{"id": "arch", "name": "Arch"},
	{"id": "trapezoid", "name": "Trapezoid"},
	{"id": "cross", "name": "Cross"},
	{"id": "star", "name": "Star (5-pt)"},
]
const KEY_ORDER := ["fwd", "back", "left", "right", "up", "down", "speed", "inv", "params", "rotate", "snap", "reset_params", "undo", "redo", "deselect", "paint_sel", "delete_sel", "mv_fwd", "mv_back", "mv_left", "mv_right", "mv_up", "mv_down", "fly", "templates", "giz_move", "giz_rot", "tool_build", "tool_brush", "tool_select", "tool_move", "tool_scale", "tool_delete", "tool_ruler", "color", "giz_axes", "box_sel", "rot_axis", "layers", "deform", "tool_plastic", "drone_ref", "copy", "paste", "group", "bake", "quick_scale", "sel_zone", "create_tpl", "light_toggle"]
const KEY_NAMES := {"fwd": "Forward", "back": "Back", "left": "Left", "right": "Right", "up": "Up", "down": "Down", "speed": "Speed 1 / 2 (toggle)", "inv": "Inventory", "params": "Shape properties", "rotate": "Rotate", "snap": "Grid snap on/off", "reset_params": "Reset properties", "undo": "Undo (with Ctrl)", "redo": "Redo (with Ctrl)", "deselect": "Exit mode / clear selection", "paint_sel": "Paint selection", "delete_sel": "Delete selection", "mv_fwd": "Nudge selection: forward", "mv_back": "Nudge selection: back", "mv_left": "Nudge selection: left", "mv_right": "Nudge selection: right", "mv_up": "Nudge selection: up", "mv_down": "Nudge selection: down", "fly": "Drone flight (toggle)", "templates": "Templates (inventory)", "giz_move": "Transform: move", "giz_rot": "Transform: rotate", "tool_build": "Tool: Build", "tool_brush": "Tool: Brush", "tool_select": "Tool: Select", "tool_move": "Tool: Move", "tool_scale": "Tool: Transform", "tool_delete": "Tool: Delete", "tool_ruler": "Tool: Ruler", "color": "Brush on/off (palette bottom-right)", "giz_axes": "Gizmo axes: object / world", "box_sel": "Box select", "rot_axis": "90° axis rotation", "layers": "Layers panel", "deform": "Vertex deform", "tool_plastic": "Tool: Sculpt", "drone_ref": "Drone silhouette at crosshair (hold)", "copy": "Copy selection (with Ctrl)", "paste": "Paste copied (with Ctrl)", "group": "Group / Ungroup (with Ctrl)", "bake": "Bake / Unbake (with Ctrl)", "quick_scale": "Quick transform (with Ctrl)", "sel_zone": "Selection zone (with Ctrl)", "create_tpl": "Create template from selection (with Ctrl)", "light_toggle": "Toggle object light (with Ctrl)"}
const KEY_DEFAULT := {"fwd": KEY_W, "back": KEY_S, "left": KEY_A, "right": KEY_D, "up": KEY_SPACE, "down": KEY_SHIFT, "speed": KEY_C, "inv": KEY_E, "params": KEY_F, "rotate": KEY_R, "snap": KEY_G, "reset_params": KEY_T, "undo": KEY_Z, "redo": KEY_X, "deselect": KEY_Q, "paint_sel": KEY_P, "delete_sel": KEY_DELETE, "mv_fwd": KEY_UP, "mv_back": KEY_DOWN, "mv_left": KEY_LEFT, "mv_right": KEY_RIGHT, "mv_up": KEY_PAGEUP, "mv_down": KEY_PAGEDOWN, "fly": KEY_F5, "templates": KEY_N, "giz_move": KEY_V, "giz_rot": KEY_B, "tool_build": KEY_F1, "tool_brush": KEY_F2, "tool_select": KEY_F3, "tool_move": KEY_F4, "tool_scale": KEY_F6, "tool_delete": KEY_F7, "tool_ruler": KEY_F8, "color": KEY_K, "giz_axes": KEY_O, "box_sel": KEY_H, "rot_axis": KEY_J, "layers": KEY_L, "deform": KEY_U, "tool_plastic": KEY_I, "drone_ref": KEY_Y, "copy": KEY_C, "paste": KEY_V, "group": KEY_G, "bake": KEY_B, "quick_scale": KEY_T, "sel_zone": KEY_I, "create_tpl": KEY_M, "light_toggle": KEY_J}

var _data: Dictionary = {}
var _path := ""
var _arena: Node3D = null
var _nodes: Array = []
var _node_idx: Dictionary = {}        # Node3D -> int (индекс в _nodes и _data["objects"])
var _apply_objs_pending: Array = []   # для порционного spawn при undo/redo
var _opt_rf_queue: Array = []
var _opt_rf_sched := false
var _opt_bs_boxes: Array = []
var _opt_bs_t := 0
var _opt_bs_more := false
var _frozen: Dictionary = {}          # idx -> {"chunk": Dictionary-дескриптор чанка, "shape_idx": int}; для таких idx _nodes[idx] == null
var _frozen_res: Dictionary = {}      # результат IO.opt_freeze_build: map/bodies/by_shape/rids/nodes/shapes
var _frozen_by_shape: Dictionary = {} # Vector2i(rid.get_id(), shape_idx) -> idx объекта; заполняет _opt_freeze_all (shape_idx -> idx объекта)
var _cam: Camera3D
var _cam_vel: Vector3 = Vector3.ZERO
var _cam_smooth_stop: bool = true
var _yaw := PI
var _pitch := 0.0
var _sel_type := "nothing"
var _sel_scale := Vector3.ONE
var _sel_rot := Vector3.ZERO
var _sel_off := Vector3.ZERO
var _sel_size := Vector3.ONE
var _sel_color := Color(0.72, 0.72, 0.74)
# Стекло: обычная фигура с полупрозрачным цветом (прозрачность 5–95%, 100% нельзя)
const GLASS_A_MIN := 0.05
const GLASS_A_MAX := 0.95
const GLASS_TINT := Color(0.6, 0.82, 1.0)
const GLASS_SHAPES := ["block", "slab", "wall", "tile", "column", "sphere", "hemisphere", "ramp", "prism", "cone", "pyramid", "capsule"]
var _sel_glass := false
var _glass_row: Control = null
var _glass_sl: HSlider = null
var _glass_chk: CheckButton = null
var _glass_val_lbl: Label = null
var _glass_preset_btns: Array = []
var _glass_ui_syncing := false
var _glass_sl_undo_pushed := false
var _snap := true
var _ghost: Node3D = null
var _ghost_ok := true
var _ui_mode: int = UI.NONE
var _save_in := 0.0
var _icons: Dictionary = {}
var _inv: Control
var _fpanel: Control
var _menu: Control
var _confirm: Control
var _cur_icon: TextureRect
var _cur_name: Label
var _name_edit: LineEdit
var _protect_chk: CheckBox
var _protect_info: Label
var _copy_btn: Button
var _foreign_locked: bool = false
var _desc_edit: TextEdit
var _sliders: Array = []
var _tool: int = TOOL.BUILD
var _hotbar: Array = []
var _selected: Array = []
var _undo: Array = []
var _redo: Array = []
var _recent: Array = []
var _recent_box: GridContainer
var _picker: ColorPicker
var _color_win: Control
var _desc_win: Control
var _help_lbl: RichTextLabel
var _key_btns: Dictionary = {}
var _keys: Dictionary = {}
var _rebind_a := ""
var _sens_mult := 1.0
const SEL_GLOW_DEFAULT := 0.3
const SEL_COLOR_DEFAULT := Color(1.0, 0.85, 0.2)
const SEL_SCALE_DEFAULT := 1.0
const SEL_ZONE_COLOR_DEFAULT := Color(1.0, 0.85, 0.2)
const SEL_ZONE_ALPHA_DEFAULT := 0.12
const BS_COLOR_DEFAULT := Color(0.3, 0.8, 1.0)
const BS_ALPHA_DEFAULT := 0.18
var _sel_glow := SEL_GLOW_DEFAULT
var _sel_glow_col := SEL_COLOR_DEFAULT
var _sel_glow_scale := SEL_SCALE_DEFAULT
var _sel_zone_color := SEL_ZONE_COLOR_DEFAULT
var _sel_zone_alpha := SEL_ZONE_ALPHA_DEFAULT
var _bs_color := BS_COLOR_DEFAULT
var _bs_alpha := BS_ALPHA_DEFAULT
var _move_mult := 1.0
var _spd_panel: Control = null
var _spd_sl1: HSlider = null
var _spd_sl2: HSlider = null
var _spd_lbl1: Label = null
var _spd_lbl2: Label = null
var _spd_tag1: Label = null
var _spd_tag2: Label = null
var _key_import_dlg: FileDialog = null
var _key_export_dlg: FileDialog = null
var _key_config_edit: LineEdit = null
var _ui_layer: CanvasLayer
var _flying := false
var _drone = null
var _toast: Control
var _toast_lbl: Label
var _toast_t := 0.0
var _hint_box: VBoxContainer
var _left_tool_stack: VBoxContainer = null
var _ctx_bar: Control = null
var _ctx_actions_box: VBoxContainer = null
var _cross: Control
var _pulse_t := 0.0
var _undo_names: Array = []
var _redo_names: Array = []
const OPT2_UNDO_BUDGET := 60000
const OPT2_UNDO_SNAP_MAX := 200000
var _opt2_ju: Dictionary = {}
var _opt2_ju_group := 0
var _opt2_ju_glabel := ""
var _opt2_ju_defer: Array = []
var _opt2_ju_lbl := I18nScript.t("Change")
var _opt2_hist_mute := false
var _hist_box: VBoxContainer
var _clip: Array = []
var _templates: Array = []
var _tpl_name: LineEdit
var _tpl_list: GridContainer
var _tpl_del := -1
var _icon_pool_vp: SubViewport = null
var _icon_pool_root: Node3D = null
var _icon_pool_queue: Array = []
var _icon_pool_busy: bool = false
var _icon_pool_cache: Dictionary = {}
var _cur_color: ColorRect
var _inv_tabs: TabContainer
var _giz: Node3D
var _giz_parts: Dictionary = {}
var _giz_mode := 1
var _giz_open := false
var _giz_hover_axis := -1
var _giz_last_hover_vis := -99
var _giz_last_drag_vis := -99
var _left_panels_sig := ""
var _xf_lines_valid := false
var _xf_last_fb := Basis.IDENTITY
var _xf_last_mn := Vector3.ZERO
var _xf_last_mx := Vector3.ZERO
var _drag_axis := -1
var _drag_acc := 0.0
var _drag_dir := Vector2.RIGHT
var _drag_orig: Array = []
var _drag_pushed := false
var _drag_center := Vector3.ZERO
var _drag_t0 := 0.0
var _rmb := false
var _rmb_pos := Vector2.ZERO
var _rmb_t := 0
var _rmb_moved := 0.0
var _mp_ovr := Vector2(-1.0, -1.0)
var _move_mult2 := SLOW_MULT
var _speed2 := false
var _spd_clean := false
var _snap_lbl: Label
var _layers_win: Control
var _layers_box: VBoxContainer
var _layers_n := 100
var _layers_cnt := 0
var _qs_drag := false
var _clip_g: Dictionary = {}
var _sel_energy := 2.0
var _sel_range := 8.0
var _sel_emit := 0.0
var _lt_panel: Control = null
var _lt_open := false
var _pixel_painter: Control = null
var _btn_open_paint: Button = null
var _sel_lmode := 0
var _sel_focus := 45.0
var _lt_mode_ob: OptionButton = null
var _hint_sc: ScrollContainer = null
var _hint_list: VBoxContainer = null
var _tpl_tags: LineEdit
var _bp_import_dlg: FileDialog
var _bp_export_dlg: FileDialog
var _bp_export_idx := -1
var _drag_gb := Basis.IDENTITY
var _drag_free_pt := Vector3.ZERO
const OPT_PUMP_US := 8000
const OPT_CACHE_MAX := 512
var _opt_xf_live := false
var _opt_xf_live_box := AABB()
var _opt_xf_s := Vector3.ONE
var _opt_q: Array = []
var _opt_q_pos := 0
var _opt_fs_cache: Dictionary = {}
var _opt_cvx_cache: Dictionary = {}
var _opt_aabb_cache: Dictionary = {}
var _opt_sbf_sig: Array = []
var _opt_sbf_box := AABB()
var _opt_sbf_fb := Basis.IDENTITY
var _opt_sb_sig: Array = []
var _opt_sb_box := AABB()
var _giz_world := false
var _hover_vp: SubViewport = null
var _hover_root: Node3D = null
var _hover_pivot: Node3D = null
var _hover_btn: Button = null
var _layers_closed: Dictionary = {}
var _rot_hold := false
var _rot_moved := false
var _rot_hold_pos := Vector3.ZERO
var _rot_mpos := Vector2.ZERO
var _tpl_search: LineEdit
var _tpl_cur: Dictionary = {}
var _tpl_rel: Array = []
var _color_adv := false
var _def_box: GridContainer
var _mode_btn: Button
var _layer_sel_btns: Array = []
var _xf: Node3D
var _xf_lines: MeshInstance3D
var _xf_hs: Array = []
var _xf_d := Vector3.ZERO
var _xf_hp0 := Vector3.ZERO
var _xf_box0 := AABB()
var _xf_orig: Array = []
var _xf_pushed := false
var _fly_root: Node3D = null
var _tpl_scale := 1.0
var _tpl_baked := false
var _del_pushed := false
var _del_hover: Node = null
var _aim_t := 0.0
var _drone_ref: Node3D = null
var _layers_sig := 0
var _cur_box: Control
var _hb: Array = []
var _hb_box: HBoxContainer
var _hb_btns: Array = []
var _hb_active := -1
var _rot_sel := false
var _rot_orig: Array = []
var _rot_center := Vector3.ZERO
var _rot_acc := Vector2.ZERO
var _rot_pushed := false
var _sel_pts: PackedVector3Array = PackedVector3Array()
var _paint_drag := false
var _paint_pushed := false
var _paint_last = null
var _giz_side: Node3D
var _tpl_tv: Control
var _pack_dlg: FileDialog
var _packs: Array = []
var _drag_depth := 0.0
var _xf_fb := Basis.IDENTITY
var _xf_nrm := Vector3.ZERO
var _tpl_sel: Array = []
var _tpl_anchor := -1
var _tpl_btns: Dictionary = {}
var _tpl_zoom := 1.0
var _pack_name: LineEdit
var _pack_prot_chk: CheckBox
var _pack_btn: Button
var _hints_on := true
var _layers_seen: Dictionary = {}
var _bs_on := false
var _bs_drag := -1
var _bs_box := AABB()
var _bs_c0 := Vector3.ZERO
var _bs_root: Node3D = null
var _bs_mesh: MeshInstance3D = null
var _bs_hs: Array = []
var _pipette := false
var _aim_pick := false
var _pip_img: Image = null
var _hex_edit: LineEdit
var _rot_axis := false
var _tn_win: Control
var _tn_edit: LineEdit
var _pick_drag := false
var _color_folded := true
var _hint_btn: Button
var _hints_folded := true
var _layers_btn: Button
var _opt_suggest_btn: Button = null
var _bs_in: Array = []
var _bs_last := AABB()
var _bs_lines: MeshInstance3D = null
var _bs_bone: Node3D = null
var _bs_p0 := Vector3.ZERO
var _bs_f0 := Vector3.ZERO
var _sel_text := I18nScript.t("Text")
var _sel_font := ""
var _sel_fsize := 1.0
var _sel_tdepth := 0.2
var _tx_panel: Control = null
var _tx_dlg: FileDialog = null
var _cut_mode := false
var _cut_panel: Control = null
var _btn_cut_shape: Button = null
var _cut_node: Node3D = null
var _cut_target: Node3D = null
var _cut_target_idx := -1
var _cut_overlap_preview: Node3D = null
var _cut_preview_xf := Transform3D()
var _cut_preview_dirty := false
var _cut_preview_dirty_ms := 0
var _cut_overlap_mat: StandardMaterial3D = null
var _cut_overlap_wire_mat: StandardMaterial3D = null
var _cut_busy := false
var _rot_dirty := false
var _sel_tex := 4
var _df_on := false
var _df_i := -1
var _df_w := PackedVector3Array()
var _df_uvs := PackedVector2Array()
var _df_orig := PackedVector3Array()
var _df_ctr := Vector3.ZERO
var _df_h: Array = []
var _df_root: Node3D = null
var _df_vl: MeshInstance3D = null
var _df_fl: MeshInstance3D = null
var _df_al: MeshInstance3D = null
var _df_ol: MeshInstance3D = null
var _df_a := -1
var _df_drag := false
var _df_pushed := false
var _df_set := {}
var _df_cen := Vector3.ZERO
var _df_f0 := Vector3.ZERO
var _df_n := Vector3.UP
var _df_d := Vector3.ZERO
var _df_k := 1.0
var _ui_hover_c := false
var _tex_ob: OptionButton = null
var _tex_sig := -1
var _layers_sc: ScrollContainer = null
var _layers_rowmap: Dictionary = {}
var _ld_root: Node3D = null
var _ld_shaft: MeshInstance3D = null
var _ld_tip: MeshInstance3D = null
var _ld_drag := false
var _ld_idx := -1
var _ld_pushed := false
var _ld_plane_n := Vector3.ZERO
var _ld_plane_p := Vector3.ZERO
var _lt_on_cb: CheckButton = null
var _lt_dir_cb: CheckButton = null
var _lt_focus_row: Control = null
const PL_SHAPES := ["Circle", "Square", "Triangle", "Hexagon"]
const PL_METHODS := ["Sphere", "Hard", "Cone", "Plateau", "Wave"]
var _pl_mode := 0
var _pl_bm := 0
var _pl_shape := 0
var _pl_method := 0
var _pl_str := 30.0
var _pl_r := 1.0
var _pl_drag := false
var _pl_btn := 1
var _pl_sign := -1.0
var _pl_pushed := false
var _pl_n := Vector3.UP
var _pl_tu := Vector3.RIGHT
var _pl_tv := Vector3.FORWARD
var _pl_st := {}
var _pl_cl := 0.0
var _pl_dt := 0.0
var _pl_root: Node3D = null
var _pl_ring: MeshInstance3D = null
var _pl_ring_ol: MeshInstance3D = null
var _pl_panel: Control = null
var _pl_size_lbl: Label = null

var _sprint_pos_a: Vector3 = Vector3(0.0, 2.0, -15.0)
var _sprint_yaw_a: float = PI
var _sprint_has_yaw_a: bool = false
var _sprint_pos_b: Vector3 = Vector3(0.0, 5.0, 15.0)
var _sprint_scale_b: Vector3 = Vector3.ONE
var _sprint_rot_b: Vector3 = Vector3.ZERO
var _sprint_shape_b: String = "box"
var _sprint_marker_a: Node3D = null
var _sprint_marker_b: Area3D = null
var _sprint_flying: bool = false
var _sprint_active: bool = false
var _sprint_finished: bool = false
var _sprint_start_time: int = 0
var _sprint_attempts: Array = []
var _sprint_best_time: float = -1.0
var _sprint_cur_idx: int = 0
var _sprint_frozen: bool = false
var _sprint_waiting_throttle: bool = false
var _sprint_panel_right: Control = null
var _sprint_panel_right_vb: VBoxContainer = null
var _sprint_panel_left: Control = null
var _sprint_hud: CanvasLayer = null
var _sprint_timer_lbl: Label = null
var _sprint_status_lbl: Label = null
var _sprint_best_lbl: Label = null
var _sprint_history_vb: VBoxContainer = null
var _sprint_best_ui_lbl: Label = null
var _sprint_dist_lbl: Label = null
var _sprint_coords_lbl: Label = null
var _sprint_view_mode: int = 0
var _sprint_r_held: bool = false
var _sprint_confirm_dialog: Control = null
var _sprint_confirm_msg: Label = null
var _sprint_del_pending_attempt: int = -1
var _sprint_del_pending_run: int = -1
var _sprint_cur_path: Array = []
var _sprint_best_path: Array = []
var _sprint_path_line: MeshInstance3D = null
var _sprint_shown_path: Array = []
var _sprint_selected_attempt: int = -1
var _sprint_time_scale: float = 1.0
var _sprint_elapsed_time: float = 0.0
var _sprint_speed_lbl: Label = null
var _sprint_hud_speed_lbl: Label = null
var _sprint_speed_slider: Range = null
var _sprint_bracket_l_held: bool = false
var _sprint_bracket_r_held: bool = false
var _ed_compact_theme: Theme = null
var _hole_mode: bool = false
var _hole_view_dir: bool = false
var _hole_shape: String = "circle"
var _hole_angle: float = 0.0
var _hole_radius: float = 0.75
var _hole_preview: MeshInstance3D = null
var _hole_preview_shape: String = ""
var _hole_preview_radius: float = -1.0
var _hole_panel: Control = null
var _hole_angle_lbl: Label = null
var _hole_angle_slider: Range = null
var _hole_shape_opt: OptionButton = null
var _hole_toggle_btn: Button = null
var _bounds_ui_syncing: bool = false
var _bounds_chk_enabled: CheckBox = null
var _bounds_controls_box: VBoxContainer = null
var _bounds_wall_cfg_box: VBoxContainer = null
var _bounds_duel_shrink_box: VBoxContainer = null
var _bounds_duel_btn_wall: Button = null
var _bounds_duel_btn_shrink: Button = null
var _bounds_shrink_r0_sl: HSlider = null
var _bounds_shrink_r0_sp: SpinBox = null
var _bounds_shrink_rmin_sl: HSlider = null
var _bounds_shrink_rmin_sp: SpinBox = null
var _bounds_shrink_pos_spins: Array = []
var _bounds_shape_btns: Dictionary = {}
var _bounds_shape_hint_lbl: Label = null
var _bounds_chk_ceil: CheckBox = null
var _bounds_ceil_row: Control = null
var _bounds_size_sliders: Array = []
var _bounds_size_spins: Array = []
var _bounds_pos_spins: Array = []
var _bounds_rot_spins: Array = []
var _bounds_slider_undo_active: bool = false
var _env_ui_syncing: bool = false
var _env_sun_elev_sl: HSlider = null
var _env_sun_elev_lbl: Label = null
var _env_sun_azim_sl: HSlider = null
var _env_sun_azim_lbl: Label = null
var _env_no_light_warn: Label = null
var _env_clouds_chk: CheckBox = null
var _env_clouds_move_chk: CheckBox = null
var _env_clouds_dens_sl: HSlider = null
var _env_clouds_dens_lbl: Label = null
var _env_clouds_seed_lbl: Label = null
var _env_clouds_preset_btns: Array = []
var _env_sun_preset_btns: Array = []
var _hide_bounds_contour: bool = false
var _ruler_state: int = 0
var _ruler_a: Vector3 = Vector3.ZERO
var _ruler_b: Vector3 = Vector3.ZERO
var _ruler_obj_mode: bool = false
var _ruler_snap_vertex: bool = true
var _ruler_obj_xf: Transform3D = Transform3D.IDENTITY
var _ruler_obj_bb: AABB = AABB()
var _ruler_obj_name: String = ""
var _ruler_root: Node3D = null
var _ruler_beam_mi: MeshInstance3D = null
var _ruler_beam_ol: MeshInstance3D = null
var _ruler_ax_x: MeshInstance3D = null
var _ruler_ax_y: MeshInstance3D = null
var _ruler_ax_z: MeshInstance3D = null
var _ruler_box_mi: MeshInstance3D = null
var _ruler_marker_a: MeshInstance3D = null
var _ruler_marker_b: MeshInstance3D = null
var _ruler_marker_hover: MeshInstance3D = null
var _ruler_hud_layer: Control = null
var _ruler_badge_main: PanelContainer = null
var _ruler_badge_main_lbl: Label = null
var _ruler_badge_x: PanelContainer = null
var _ruler_badge_x_lbl: Label = null
var _ruler_badge_y: PanelContainer = null
var _ruler_badge_y_lbl: Label = null
var _ruler_badge_z: PanelContainer = null
var _ruler_badge_z_lbl: Label = null
var _ruler_panel: Control = null
var _ruler_btn_pts: Button = null
var _ruler_btn_obj: Button = null
var _ruler_hero_lbl: Label = null
var _ruler_sub_lbl: Label = null
var _ruler_row_x: HBoxContainer = null
var _ruler_val_x: Label = null
var _ruler_row_y: HBoxContainer = null
var _ruler_val_y: Label = null
var _ruler_row_z: HBoxContainer = null
var _ruler_val_z: Label = null
var _ruler_row_horiz: HBoxContainer = null
var _ruler_val_horiz: Label = null
var _ruler_lbl_x_name: Label = null
var _ruler_lbl_y_name: Label = null
var _ruler_lbl_z_name: Label = null
var _ruler_snap_cb: CheckButton = null
var _ruler_reset_btn: Button = null
var _ruler_last_sig: String = ""
var _ruler_last_sel_sig: int = -1
var _sel_tex_id: String = ""
var _sel_tex_scale: float = 0.5
var _sel_tex_rot: float = 0.0
var _sel_tex_tint: bool = false
var _sel_tex_random: bool = true
var _tex_lib_win: Control = null
var _tex_lib_mode: String = "object"
var _tex_lib_floor_opt: OptionButton = null
var _tex_lib_grid: GridContainer = null
var _tex_lib_search: LineEdit = null
var _tex_lib_title_lbl: Label = null
var _tex_lib_pack_sel: Dictionary = {}
var _tex_lib_pack_name: LineEdit = null
var _tex_lib_pack_inc_tpl: CheckBox = null
var _tex_lib_pack_prot: CheckBox = null
var _tex_lib_pack_btn: Button = null
var _tex_obj_prev_rect: TextureRect = null
var _tex_obj_name_lbl: Label = null
var _tex_obj_code_lbl: Label = null
var _tex_obj_scale_sl: HSlider = null
var _tex_obj_scale_lbl: Label = null
var _tex_obj_rot_sl: HSlider = null
var _tex_obj_rot_lbl: Label = null
var _tex_obj_tint_chk: CheckBox = null
var _tex_obj_rand_chk: CheckBox = null
var _floor_rand_chk: CheckBox = null
var _tex_obj_clear_btn: Button = null
var _tex_ui_syncing: bool = false
var _tex_scale_undo_pushed: bool = false
var _tex_rot_undo_pushed: bool = false
var _tex_export_dlg: FileDialog = null
var _tex_export_id: String = ""
var _tex_allow_override_paint: bool = false
var _tex_obj_ovr_paint_chk: CheckButton = null
var _tex_lib_ovr_paint_chk: CheckButton = null
var _tex_lib_warn_lbl: Label = null
var _decal_root: Node3D = null
var _menu_vb: VBoxContainer = null
var _menu_tabs: TabContainer = null
var _menu_tab_grid: GridContainer = null
var _menu_tab_btns: Array = []
var _menu_dock_hint: Label = null
var _menu_dock_mode: bool = false
var _menu_footer_danger_btns: Array = []
var _hist_summary_lbl: Label = null
var _help_cards_box: VBoxContainer = null
var _menu_tb_btn: Button = null
var _layers_tb_btn: Button = null
var _btn_text_tool: Button = null
var _spawn_dir_panel: Control = null
var _spawn_dir_angle_lbl: Label = null
var _spawn_dir_target_lbl: Label = null
var _spawn_dir_sl: HSlider = null
var _spawn_dir_sp: SpinBox = null
var _spawn_dir_btn_pair: Button = null
var _spawn_dir_ui_syncing: bool = false
var _spawn_dir_sl_undo_pushed: bool = false
var _spawn_dir_last_sig: String = ""

const OPEN_ENV_SUN_PRESETS: Array = [
	["Dawn", 10.0, 1, 20],
	["Morning", 45.0, 21, 79],
	["Day", 90.0, 80, 100],
	["Sunset", 160.0, 101, 169],
	["Twilight", 178.0, 170, 180],
]

func _ed_get_theme() -> Theme:
	if _ed_compact_theme == null and EDITOR_THEME != null:
		_ed_compact_theme = EDITOR_THEME.duplicate(true) as Theme
		for tp in ["Button", "ButtonPrimary", "ButtonSecondary", "ButtonDanger", "ButtonGhost", "ButtonIcon", "ButtonIconPrimary", "CheckBox", "CheckButton", "Label", "LineEdit", "LineEditDefault", "OptionButton", "OptionButtonDefault", "TabContainer", "TabBar", "PopupMenu", "TextEdit"]:
			_ed_compact_theme.set_font_size("font_size", tp, 14)
		_ed_compact_theme.set_font_size("font_size", "LabelCaption", 12)
		_ed_compact_theme.set_font_size("font_size", "TooltipLabel", 12)
		_ed_compact_theme.set_font_size("font_size", "LabelSection", 18)
		for tp in ["Button", "ButtonPrimary", "ButtonSecondary", "ButtonDanger", "ButtonGhost"]:
			for st in ["normal", "hover", "pressed", "focus", "disabled"]:
				if _ed_compact_theme.has_stylebox(st, tp):
					var orig_sb := _ed_compact_theme.get_stylebox(st, tp)
					if orig_sb:
						var sb := orig_sb.duplicate() as StyleBox
						sb.content_margin_left = 10.0
						sb.content_margin_right = 10.0
						sb.content_margin_top = 5.0
						sb.content_margin_bottom = 5.0
						if sb is ChamferStyleBox:
							var csb := sb as ChamferStyleBox
							csb.cut_size = minf(csb.cut_size, 7.0)
							csb.bottom_edge_height = minf(csb.bottom_edge_height, 2.0)
						_ed_compact_theme.set_stylebox(st, tp, sb)
		for tp in ["OptionButton", "OptionButtonDefault", "LineEdit", "LineEditDefault", "TextEdit"]:
			for st in ["normal", "hover", "pressed", "focus", "disabled", "read_only"]:
				if _ed_compact_theme.has_stylebox(st, tp):
					var orig_sb := _ed_compact_theme.get_stylebox(st, tp)
					if orig_sb:
						var sb := orig_sb.duplicate() as StyleBox
						sb.content_margin_left = minf(sb.content_margin_left, 10.0)
						sb.content_margin_right = minf(sb.content_margin_right, 10.0)
						sb.content_margin_top = minf(sb.content_margin_top, 5.0)
						sb.content_margin_bottom = minf(sb.content_margin_bottom, 5.0)
						if sb is ChamferStyleBox:
							var csb := sb as ChamferStyleBox
							csb.cut_size = minf(csb.cut_size, 7.0)
						_ed_compact_theme.set_stylebox(st, tp, sb)
		for st in ["tab_selected", "tab_unselected", "tab_hovered", "tab_disabled"]:
			if _ed_compact_theme.has_stylebox(st, "TabContainer"):
				var tsb := _ed_compact_theme.get_stylebox(st, "TabContainer")
				if tsb:
					tsb.content_margin_left = 12.0
					tsb.content_margin_right = 12.0
					tsb.content_margin_top = 5.0
					tsb.content_margin_bottom = 5.0
	return _ed_compact_theme

func _ed_apply_theme(ctrl: Control) -> void:
	var th := _ed_get_theme()
	if ctrl and th:
		ctrl.theme = th

func _ed_panel_sb(brackets: bool = true, accent_border: bool = false, pad_x: float = 14.0, pad_y: float = 12.0, cut: float = 10.0, bg_alpha: float = 0.96) -> ChamferStyleBox:
	var sb := ChamferStyleBox.new()
	sb.fill_color = Color(UITokens.BG_PANEL.r, UITokens.BG_PANEL.g, UITokens.BG_PANEL.b, bg_alpha)
	sb.border_color = UITokens.ACCENT_PRIMARY if accent_border else UITokens.BORDER_DEFAULT
	sb.border_width = 2.0
	sb.cut_size = cut
	sb.corner_brackets = brackets
	sb.bracket_ratio = 0.22
	sb.shadow_enabled = true
	sb.shadow_color = UITokens.SHADOW_COLOR
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb

func _ed_btn_sb(fill: Color, border: Color, cut: float = 6.0, pad_x: float = 10.0, pad_y: float = 6.0) -> ChamferStyleBox:
	var sb := ChamferStyleBox.new()
	sb.fill_color = fill
	sb.border_color = border
	sb.border_width = 2.0
	sb.cut_size = cut
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	return sb

func _ed_confirm_dialog(title_text: String, msg_text: String, on_confirm: Callable, _danger: bool = false) -> void:
	var dlg := AcidConfirmScene.instantiate() as AcidConfirmDialog
	var parent: Node = _ui_layer if _ui_layer != null else self
	parent.add_child(dlg)
	dlg.cancel_text = I18nScript.t("CANCEL")
	dlg.confirmed.connect(func():
		if on_confirm.is_valid():
			on_confirm.call()
		dlg.queue_free()
	)
	dlg.cancelled.connect(func(): dlg.queue_free())
	dlg.open(title_text, msg_text, I18nScript.t("CONFIRM"))

func _save_as_own_copy() -> void:
	pass

func _mpos() -> Vector2:
	if _mp_ovr.x >= 0.0:
		return _mp_ovr
	if _rmb or _pick_drag or (_ui_hover_c and _tool == TOOL.BUILD):
		return get_viewport().get_visible_rect().size * 0.5
	return get_viewport().get_mouse_position()

func _sync_sliders() -> void:
	pass

func _giz_hover_update() -> void:
	pass

func _update_speed_panel() -> void:
	pass

func _sync_left_tool_panels() -> void:
	pass

func _export_keys_string() -> String:
	return ""

func _import_keys_string(_text: String) -> bool:
	return false

func _export_keys_file(_path: String) -> void:
	pass

func _import_keys_file(_path: String) -> void:
	pass

func _apply_hid(i: int) -> void:
	pass

func _exit() -> void:
	pass

func _save() -> void:
	pass

func _save_sync_compile() -> void:
	pass

const GOAL_LOCAL_CORNERS: Array[Vector3] = [
	Vector3(-2.6, -1.85, -0.6),
	Vector3(2.6, -1.85, -0.6),
	Vector3(-2.6, 1.85, -0.6),
	Vector3(2.6, 1.85, -0.6),
	Vector3(-2.6, -1.85, 2.0),
	Vector3(2.6, -1.85, 2.0),
	Vector3(-2.6, 1.85, 2.0),
	Vector3(2.6, 1.85, 2.0),
]

func _calc_goal_offsets(yaw_deg: float) -> Array[Vector3]:
	var b := Basis(Vector3.UP, deg_to_rad(yaw_deg))
	var min_o := Vector3(INF, INF, INF)
	var max_o := Vector3(-INF, -INF, -INF)
	for c in GOAL_LOCAL_CORNERS:
		var rc := b * c
		min_o.x = minf(min_o.x, rc.x)
		max_o.x = maxf(max_o.x, rc.x)
		min_o.y = minf(min_o.y, rc.y)
		max_o.y = maxf(max_o.y, rc.y)
		min_o.z = minf(min_o.z, rc.z)
		max_o.z = maxf(max_o.z, rc.z)
	return [min_o, max_o]

func _clamp_goal_pos(p: Vector3, yaw_deg: float, cur_size: Vector3) -> Vector3:
	var offs := _calc_goal_offsets(yaw_deg)
	var min_o: Vector3 = offs[0]
	var max_o: Vector3 = offs[1]
	var out := p
	out.x = clampf(out.x, -cur_size.x * 0.5 - min_o.x, cur_size.x * 0.5 - max_o.x)
	out.y = clampf(out.y, -min_o.y, cur_size.y - max_o.y)
	out.z = clampf(out.z, -cur_size.z * 0.5 - min_o.z, cur_size.z * 0.5 - max_o.z)
	return out

func _apply_arena_preset(_target_sz: Vector3, _name_str: String) -> void:
	pass

func _get_arena() -> Node3D:
	if _arena != null and is_instance_valid(_arena):
		return _arena
	var n = get_node_or_null("TestArena")
	if n is Node3D:
		_arena = n
		return _arena
	return null

func _set_arena_dim(axis: int, val: float) -> void:
	var a := _get_arena()
	if not is_instance_valid(a):
		return
	var sz: Vector3 = a.arena_size
	if axis == 0: sz.x = val
	elif axis == 1: sz.y = val
	elif axis == 2: sz.z = val
	a.set_arena_size(sz)
	_data["arena_size"] = [sz.x, sz.y, sz.z]
	_mark_dirty()

func _set_world_mode(new_mode: String) -> void:
	var wm := IO.WORLD_MODE_OPEN if new_mode == IO.WORLD_MODE_OPEN else IO.WORLD_MODE_ARENA
	_data["world_mode"] = wm
	if wm == IO.WORLD_MODE_OPEN and not (_data.get("bounds") is Dictionary):
		_data["bounds"] = IO.get_default_bounds()
	elif wm == IO.WORLD_MODE_ARENA and not _data.has("arena_size"):
		_data["arena_size"] = [120.0, 64.0, 180.0]
	var a := _get_arena()
	if is_instance_valid(a) and a.has_method("switch_world_mode"):
		a.switch_world_mode(wm, _data)
		if _data.has("arena_themes") and _data["arena_themes"] is Dictionary:
			ArenaThemes.apply_map_themes(a, _data["arena_themes"])
		_update_bounds_visual_visibility()
	_mark_dirty()

func _update_bounds_visual_visibility() -> void:
	var ob := _get_bounds_node()
	if is_instance_valid(ob):
		ob.visible = not _hide_bounds_contour

func _ensure_bounds_dict() -> Dictionary:
	var b: Dictionary = IO.get_bounds(_data)
	_data["bounds"] = b
	return b

func _get_bounds_node() -> Node3D:
	var a := _get_arena()
	if not is_instance_valid(a):
		return null
	return a.get_node_or_null("OpenBounds") as Node3D

func _is_bounds_node(n: Variant) -> bool:
	return is_instance_valid(n) and n is Node and str((n as Node).get_meta("match_entity", "")) == "map_bounds"

func _is_bounds_selected() -> bool:
	for n in _selected:
		if _is_bounds_node(n):
			return true
	return false

func _is_duel_shrink_active() -> bool:
	return IO.get_map_type(_data) == IO.MAP_TYPE_DUEL and str(_ensure_bounds_dict().get("duel_zone_mode", IO.DUEL_ZONE_MODE_WALL)) == IO.DUEL_ZONE_MODE_SHRINK

func _get_bounds_shape() -> String:
	return str(_ensure_bounds_dict().get("shape", IO.BOUNDS_SHAPE_BOX))

func _get_bounds_size() -> Vector3:
	var b := _ensure_bounds_dict()
	if _is_duel_shrink_active():
		var d: float = clampf(float(b.get("shrink_r0", IO.DUEL_SHRINK_R0_DEFAULT)), IO.DUEL_SHRINK_R0_MIN, IO.DUEL_SHRINK_R0_MAX) * 2.0
		return Vector3(d, d, d)
	var sz_arr = b.get("size", [IO.DEFAULT_OPEN_BOUNDS_SIZE.x, IO.DEFAULT_OPEN_BOUNDS_SIZE.y, IO.DEFAULT_OPEN_BOUNDS_SIZE.z])
	if sz_arr is Array and (sz_arr as Array).size() >= 3:
		return Vector3(float(sz_arr[0]), float(sz_arr[1]), float(sz_arr[2]))
	return IO.DEFAULT_OPEN_BOUNDS_SIZE

func _is_cylinder_bounds_selected() -> bool:
	return _is_bounds_selected() and not _is_duel_shrink_active() and _get_bounds_shape() == IO.BOUNDS_SHAPE_CYLINDER

func _bounds_shape_label(sh: String) -> String:
	if sh == IO.BOUNDS_SHAPE_SPHERE:
		return I18nScript.t("Sphere")
	if sh == IO.BOUNDS_SHAPE_CYLINDER:
		return I18nScript.t("Cylinder")
	return I18nScript.t("Rectangle")

func _apply_bounds_data_live(rebuild_visual: bool = true) -> void:
	var b: Dictionary = IO.get_bounds(_data)
	_data["bounds"] = b
	var is_shrink := _is_duel_shrink_active()
	var hidden_wall: bool = not bool(b.get("enabled", true)) and not is_shrink
	if (hidden_wall or _hide_bounds_contour) and _is_bounds_selected():
		_clear_sel()
	var a := _get_arena()
	if is_instance_valid(a):
		a.apply_custom_world_config(_data)
		if rebuild_visual:
			if a.has_method("rebuild_open_bounds"):
				a.rebuild_open_bounds()
		else:
			IO.set_active_arena_bounds_dict(b)
			var ob := _get_bounds_node()
			if is_instance_valid(ob):
				if is_shrink:
					var bp: Array = b.get("pos", [0.0, 20.0, 0.0])
					ob.transform = Transform3D(Basis.IDENTITY, Vector3(float(bp[0]), float(bp[1]), float(bp[2])))
				else:
					ob.transform = IO.active_bounds_transform
		_update_bounds_visual_visibility()
	_opt_box_dirty()
	_sync_bounds_ui()
	_mark_dirty()

func _sync_open_bounds_to_arena() -> void:
	_apply_bounds_data_live(true)

func _set_bounds_enabled(enabled: bool) -> void:
	var b := _ensure_bounds_dict()
	if bool(b.get("enabled", true)) == enabled:
		return
	_opt2_undo_begin([])
	b["enabled"] = enabled
	_apply_bounds_data_live(true)
	_opt2_undo_commit(I18nScript.t("Bounds limiter"))

func _set_bounds_ceiling(enabled: bool) -> void:
	var b := _ensure_bounds_dict()
	var rot_arr = b.get("rot", [0.0, 0.0, 0.0])
	if not enabled and str(b.get("shape", IO.BOUNDS_SHAPE_BOX)) == IO.BOUNDS_SHAPE_BOX and rot_arr is Array and (rot_arr as Array).size() >= 3:
		if absf(float(rot_arr[0])) > 0.01 or absf(float(rot_arr[2])) > 0.01:
			_say(I18nScript.t("Ceiling is required while box is tilted (reset X/Z rotation)"), 2.5)
			_sync_bounds_ui()
			return
	if bool(b.get("ceiling", true)) == enabled:
		return
	_opt2_undo_begin([])
	b["ceiling"] = enabled
	_apply_bounds_data_live(true)
	_opt2_undo_commit(I18nScript.t("Zone ceiling"))

func _set_bounds_dim(axis: int, val: float, with_undo: bool = true) -> void:
	var b := _ensure_bounds_dict()
	var sz_arr: Array = b.get("size", [IO.DEFAULT_OPEN_BOUNDS_SIZE.x, IO.DEFAULT_OPEN_BOUNDS_SIZE.y, IO.DEFAULT_OPEN_BOUNDS_SIZE.z])
	if axis < 0 or axis >= 3 or sz_arr.size() < 3:
		return
	var clamped_v: float = clampf(val, IO.BOUNDS_MIN_SIZE[axis], IO.BOUNDS_MAX_SIZE[axis])
	if absf(float(sz_arr[axis]) - clamped_v) < 0.0001:
		return
	if with_undo:
		_opt2_undo_begin([])
	sz_arr[axis] = clamped_v
	b["size"] = sz_arr
	_apply_bounds_data_live(true)
	if with_undo:
		_opt2_undo_commit(I18nScript.t("Zone size"))

func _apply_bounds_preset(target_sz: Vector3) -> void:
	var b := _ensure_bounds_dict()
	var sz_arr: Array = b.get("size", [IO.DEFAULT_OPEN_BOUNDS_SIZE.x, IO.DEFAULT_OPEN_BOUNDS_SIZE.y, IO.DEFAULT_OPEN_BOUNDS_SIZE.z])
	var cur_y: float = float(sz_arr[1]) if sz_arr.size() >= 3 else target_sz.y
	_opt2_undo_begin([])
	b["size"] = [target_sz.x, cur_y, target_sz.z]
	_apply_bounds_data_live(true)
	_opt2_undo_commit(I18nScript.t("Zone size (preset)"))

func _set_bounds_shape(new_shape: String) -> void:
	if not IO.BOUNDS_SHAPES.has(new_shape):
		return
	var b := _ensure_bounds_dict()
	if str(b.get("shape", IO.BOUNDS_SHAPE_BOX)) == new_shape:
		return
	_opt2_undo_begin([])
	b["shape"] = new_shape
	_apply_bounds_data_live(true)
	_opt2_undo_commit(I18nScript.t("Zone shape: ") + _bounds_shape_label(new_shape))
	_say(I18nScript.t("Zone shape: ") + _bounds_shape_label(new_shape), 2.0)

func _set_bounds_pos_axis(axis: int, val: float, with_undo: bool = true) -> void:
	var b := _ensure_bounds_dict()
	var pos_arr: Array = b.get("pos", [0.0, IO.DEFAULT_OPEN_BOUNDS_SIZE.y * 0.5, 0.0])
	if axis < 0 or axis >= 3 or pos_arr.size() < 3:
		return
	var clamped_v: float = clampf(val, -100000.0, 100000.0)
	if absf(float(pos_arr[axis]) - clamped_v) < 0.0001:
		return
	if with_undo:
		_opt2_undo_begin([])
	pos_arr[axis] = clamped_v
	b["pos"] = pos_arr
	_apply_bounds_data_live(true)
	if with_undo:
		_opt2_undo_commit(I18nScript.t("Zone position"))

func _set_bounds_rot_axis(axis: int, val: float, with_undo: bool = true) -> void:
	var b := _ensure_bounds_dict()
	var sh: String = str(b.get("shape", IO.BOUNDS_SHAPE_BOX))
	if sh == IO.BOUNDS_SHAPE_CYLINDER and axis != 1:
		_say(I18nScript.t("Cylinder cannot be tilted — only Y-axis rotation is allowed"), 2.5)
		_sync_bounds_ui()
		return
	var rot_arr: Array = b.get("rot", [0.0, 0.0, 0.0])
	if axis < 0 or axis >= 3 or rot_arr.size() < 3:
		return
	var clamped_v: float = clampf(val, -180.0, 180.0)
	if absf(float(rot_arr[axis]) - clamped_v) < 0.0001:
		return
	if with_undo:
		_opt2_undo_begin([])
	rot_arr[axis] = clamped_v
	b["rot"] = rot_arr
	_apply_bounds_data_live(true)
	if with_undo:
		_opt2_undo_commit(I18nScript.t("Zone rotation"))

func _set_bounds_duel_mode(new_mode: String) -> void:
	var dm: String = IO.DUEL_ZONE_MODE_SHRINK if new_mode == IO.DUEL_ZONE_MODE_SHRINK else IO.DUEL_ZONE_MODE_WALL
	var b := _ensure_bounds_dict()
	if str(b.get("duel_zone_mode", IO.DUEL_ZONE_MODE_WALL)) == dm:
		return
	_opt2_undo_begin([])
	b["duel_zone_mode"] = dm
	if dm == IO.DUEL_ZONE_MODE_WALL and not bool(b.get("enabled", true)):
		b["enabled"] = true
	_apply_bounds_data_live(true)
	_opt2_undo_commit(I18nScript.t("Duel zone type"))
	_say(I18nScript.t("Duel zone mode: ") + (I18nScript.t("Classic shrinking sphere") if dm == IO.DUEL_ZONE_MODE_SHRINK else I18nScript.t("Wall zone (default)")), 2.5)

func _reset_bounds_center() -> void:
	var b := _ensure_bounds_dict()
	var sz_arr: Array = b.get("size", [IO.DEFAULT_OPEN_BOUNDS_SIZE.x, IO.DEFAULT_OPEN_BOUNDS_SIZE.y, IO.DEFAULT_OPEN_BOUNDS_SIZE.z])
	var hy_center: float = float(sz_arr[1]) * 0.5 if sz_arr.size() >= 3 else IO.DEFAULT_OPEN_BOUNDS_SIZE.y * 0.5
	_opt2_undo_begin([])
	b["pos"] = [0.0, hy_center, 0.0]
	_apply_bounds_data_live(true)
	_opt2_undo_commit(I18nScript.t("Reset zone center"))

func _reset_bounds_rot() -> void:
	_opt2_undo_begin([])
	var b := _ensure_bounds_dict()
	b["rot"] = [0.0, 0.0, 0.0]
	_apply_bounds_data_live(true)
	_opt2_undo_commit(I18nScript.t("Reset zone rotation"))

func _set_bounds_shrink_r0(val: float, with_undo: bool = true) -> void:
	var b := _ensure_bounds_dict()
	var clamped_r0: float = clampf(val, IO.DUEL_SHRINK_R0_MIN, IO.DUEL_SHRINK_R0_MAX)
	var cur_r0: float = float(b.get("shrink_r0", IO.DUEL_SHRINK_R0_DEFAULT))
	if absf(cur_r0 - clamped_r0) < 0.0001:
		return
	if with_undo:
		_opt2_undo_begin([])
	b["shrink_r0"] = clamped_r0
	if float(b.get("shrink_r_min", 0.0)) > clamped_r0:
		b["shrink_r_min"] = clamped_r0
	_apply_bounds_data_live(true)
	if with_undo:
		_opt2_undo_commit(I18nScript.t("Starting sphere radius"))

func _set_bounds_shrink_rmin(val: float, with_undo: bool = true) -> void:
	var b := _ensure_bounds_dict()
	var cur_r0: float = clampf(float(b.get("shrink_r0", IO.DUEL_SHRINK_R0_DEFAULT)), IO.DUEL_SHRINK_R0_MIN, IO.DUEL_SHRINK_R0_MAX)
	var clamped_min: float = clampf(val, 0.0, cur_r0)
	var cur_min: float = float(b.get("shrink_r_min", 0.0))
	if absf(cur_min - clamped_min) < 0.0001:
		return
	if with_undo:
		_opt2_undo_begin([])
	b["shrink_r_min"] = clamped_min
	_apply_bounds_data_live(true)
	if with_undo:
		_opt2_undo_commit(I18nScript.t("Minimum sphere radius"))

func _apply_bounds_shrink_preset(r0_val: float) -> void:
	_set_bounds_shrink_r0(r0_val, true)

func _reset_bounds_shrink_center() -> void:
	_opt2_undo_begin([])
	var b := _ensure_bounds_dict()
	b["pos"] = [0.0, 20.0, 0.0]
	_apply_bounds_data_live(true)
	_opt2_undo_commit(I18nScript.t("Reset sphere center"))

func _select_map_bounds(open_scale: bool = false) -> void:
	if IO.get_world_mode(_data) != IO.WORLD_MODE_OPEN:
		_say(I18nScript.t("3D bounds are only available for open-world maps"), 2.5)
		return
	if _hide_bounds_contour:
		_say(I18nScript.t("Boundary outline hidden (enable in Editor Settings)"), 3.0)
		return
	var b := _ensure_bounds_dict()
	var is_shrink := _is_duel_shrink_active()
	if not is_shrink and not bool(b.get("enabled", true)):
		_opt2_undo_begin([])
		b["enabled"] = true
		_apply_bounds_data_live(true)
		_opt2_undo_commit(I18nScript.t("Bounds limiter"))
	var ob := _get_bounds_node()
	if ob == null:
		_apply_bounds_data_live(true)
		ob = _get_bounds_node()
	if not is_instance_valid(ob):
		return
	_clear_sel()
	_selected.append(ob)
	_mark_sel(ob, true)
	_set_tool(TOOL.SCALE if open_scale else TOOL.SELECT)
	if not open_scale:
		_giz_open = true
	_set_ui(UI.NONE)
	if is_shrink:
		_say(I18nScript.t("Shrinking sphere selected. %s") % (I18nScript.t("Drag frame face/corner to change radius.") if open_scale else I18nScript.t("V — drag center, F6 — resize radius.")), 4.0)
	else:
		_say(I18nScript.t("3D bounds selected (%s). %s") % [_bounds_shape_label(str(b.get("shape", IO.BOUNDS_SHAPE_BOX))), I18nScript.t("Drag frame faces/corners.") if open_scale else I18nScript.t("V — move, B — rotate, F6 — resize sides.")], 4.0)

func _center_editor_camera() -> void:
	if _cam:
		_cam.global_position = Vector3(0.0, 18.0, -35.0)
		_yaw = 0.0
		_pitch = -0.35
		_cam.rotation = Vector3(_pitch, _yaw, 0.0)
		_cam_vel = Vector3.ZERO

func _select_arena_goal(team: String) -> void:
	_clear_sel()
	var a := _get_arena()
	if not is_instance_valid(a):
		return
	var g: Node3D = a.goal_blue if team == "blue" else a.goal_orange
	if is_instance_valid(g):
		_selected.append(g)
		_mark_sel(g, true)
		_set_tool(TOOL.MOVE)
		_set_ui(UI.NONE)
		_say(I18nScript.t("Selected ") + (I18nScript.t("Blue") if team == "blue" else I18nScript.t("Orange")) + I18nScript.t(" goal."))

func _select_ball_marker(type: String) -> void:
	_clear_sel()
	var a := _get_arena()
	if not is_instance_valid(a):
		return
	var m = a.get_ball_marker(type)
	if is_instance_valid(m):
		_selected.append(m)
		_mark_sel(m, true)
		_set_tool(TOOL.MOVE)
		_set_ui(UI.NONE)
		_say(I18nScript.t("Selected ball spawn: ") + type)

func _reset_ball_spawns_ui() -> void:
	var a := _get_arena()
	if not is_instance_valid(a):
		return
	a.reset_ball_spawns_default()
	if not (_data.get("ball_spawns") is Dictionary):
		_data["ball_spawns"] = {}
	for k in ["start", "blue", "orange"]:
		var bp: Vector3 = a.ball_spawns[k]
		_data["ball_spawns"][k] = [bp.x, bp.y, bp.z]
	_mark_dirty()
	_say(I18nScript.t("Ball spawns reset to defaults."))

func _sprint_start() -> void:
	pass

func _sprint_stop() -> void:
	pass

func _sprint_set_point_a() -> void:
	pass

func _sprint_set_point_b() -> void:
	pass

func _sprint_load_current_run() -> void:
	pass

func _sprint_save_current_run() -> void:
	pass

func _sprint_update_right_panel() -> void:
	pass

func _sync_sprint_markers_visibility() -> void:
	pass

func _sprint_add_run() -> void:
	pass

func _sprint_rename_run(_name: String) -> void:
	pass

func _sprint_delete_run(_idx: int) -> void:
	pass

func _sprint_delete_attempt(_attempt_idx: int) -> void:
	pass

func _sprint_select_finish() -> void:
	pass

func _sprint_select_start() -> void:
	pass

func _sprint_rebuild_finish_marker() -> void:
	pass

func _sprint_update_finish_live(_sc: Vector3) -> void:
	pass

func _sprint_set_finish_shape(_new_shape: String) -> void:
	pass

func _sprint_set_time_scale(_new_scale: float) -> void:
	pass

func _sprint_show_attempt_path(_attempt_idx: int) -> void:
	pass

func _sprint_update_path_line() -> void:
	pass

func _update_sprint_tab_ui() -> void:
	pass

func _ghost_shown() -> bool:
	return false

func _hover_begin(_btn: Button, _spec: Dictionary) -> void:
	pass

func _hover_end() -> void:
	pass

func _release_hover_vp() -> void:
	pass

func _is_potato_preset() -> bool:
	return false

func _is_low_gpu_icons() -> bool:
	return false

func _request_shape_icon(_t: String) -> ImageTexture:
	return null

func _request_tpl_icon(_objs: Array, _target_size: int = 320, _owner: Node = null, _cache_key: String = "", _high_priority: bool = false) -> ImageTexture:
	return null

func _pump_icon_pool() -> void:
	pass

func _mark_dirty() -> void:
	pass

func _is_sprint_selected() -> bool:
	if not _selected.is_empty():
		for n in _selected:
			if is_instance_valid(n) and n.has_meta("match_entity"):
				var m = str(n.get_meta("match_entity"))
				if m == "sprint_start" or m == "sprint_finish":
					return true
	return false

func _clear_sel() -> void:
	pass

func _mark_sel(_n: Node3D, _sel: bool) -> void:
	pass

func _update_sel_overlay_params() -> void:
	pass

func _update_sel_zone_appearance() -> void:
	pass

func _update_bs_appearance() -> void:
	pass

func _sel_lum_process(_delta: float) -> void:
	pass

func _invalidate_obj_lum(_n: Node) -> void:
	pass

func _recalc_selection_luminance() -> void:
	pass

func _place_pos() -> Vector3:
	return Vector3.ZERO

func _push_recent(c: Color) -> void:
	pass

func _ray(include_areas: bool = false) -> Dictionary:
	return {}

func _rebuild_ghost() -> void:
	pass

func _refresh_history() -> void:
	pass

func _refresh_layers() -> void:
	pass

func _refresh_hint() -> void:
	pass

func _say(text: String, secs: float = 3.0) -> void:
	pass

func _select_type(t: String) -> void:
	pass

func _set_tool(t: int) -> void:
	pass

func _set_ui(m: int) -> void:
	pass

func _spawn_node(o: Dictionary) -> Node3D:
	return null

func _opt_spawn_at(i: int) -> Node3D:
	return null

func _opt_freeze_all(objs: Array) -> void:
	pass

func _target_pos() -> Vector3:
	return Vector3.ZERO

func _tpl_bounds(objs: Array) -> AABB:
	return AABB()

func _xf_pick() -> Vector3:
	return Vector3.ZERO

func _xf_start(d: Vector3) -> void:
	pass

func _xf_update() -> void:
	pass

func _zoom_step() -> float:
	return 0.0

func _df_press() -> void:
	pass

func _ld_pick() -> bool:
	return false

func _ld_start() -> void:
	pass

func _opt_box_dirty() -> void:
	pass

func _opt2_undo_begin(_idxs: Array) -> void:
	pass

func _opt2_undo_commit(_label: String) -> void:
	pass

func _opt2_ju_settle() -> void:
	pass

func _sync_bounds_ui() -> void:
	pass

func _ensure_open_env_dict() -> Dictionary:
	var env_d: Dictionary = IO.get_open_env(_data)
	_data["open_env"] = env_d
	return env_d

func _apply_open_env_live() -> void:
	var env_d: Dictionary = IO.normalize_open_env(_data.get("open_env", {}))
	_data["open_env"] = env_d
	var a := _get_arena()
	if is_instance_valid(a) and a.has_method("apply_open_world_env_dict"):
		a.apply_open_world_env_dict(env_d)
	_sync_open_env_ui()
	_mark_dirty()

func _set_open_env_sun_elev(elev: float) -> void:
	var env_d := _ensure_open_env_dict()
	env_d["sun_elevation"] = clampf(elev, IO.OPEN_ENV_SUN_ELEV_MIN, IO.OPEN_ENV_SUN_ELEV_MAX)
	_apply_open_env_live()

func _set_open_env_sun_azim(azim: float) -> void:
	var env_d := _ensure_open_env_dict()
	env_d["sun_azimuth"] = fposmod(azim, 360.0)
	_apply_open_env_live()

func _get_open_env_sun_preset_name(elev: float) -> String:
	var e_i: int = clampi(int(round(elev)), int(IO.OPEN_ENV_SUN_ELEV_MIN), int(IO.OPEN_ENV_SUN_ELEV_MAX))
	for p in OPEN_ENV_SUN_PRESETS:
		if e_i >= int(p[2]) and e_i <= int(p[3]):
			return str(p[0])
	return "Day"

func _apply_open_env_sun_preset(preset_name: String, elev: float, azim: float = -1.0) -> void:
	var env_d := _ensure_open_env_dict()
	env_d["sun_elevation"] = clampf(elev, IO.OPEN_ENV_SUN_ELEV_MIN, IO.OPEN_ENV_SUN_ELEV_MAX)
	if azim >= 0.0:
		env_d["sun_azimuth"] = fposmod(azim, 360.0)
	_apply_open_env_live()
	_say(I18nScript.t("Time of day: %s") % I18nScript.t(preset_name))

func _set_open_env_clouds_enabled(enabled: bool) -> void:
	var env_d := _ensure_open_env_dict()
	env_d["clouds_enabled"] = enabled
	_apply_open_env_live()

func _set_open_env_clouds_moving(moving: bool) -> void:
	var env_d := _ensure_open_env_dict()
	env_d["clouds_moving"] = moving
	_apply_open_env_live()

func _set_open_env_clouds_density(density: float) -> void:
	var env_d := _ensure_open_env_dict()
	env_d["clouds_density"] = clampf(density, 0.0, 1.0)
	_apply_open_env_live()

func _randomize_open_env_clouds() -> void:
	var env_d := _ensure_open_env_dict()
	var old_s: int = int(env_d.get("clouds_seed", 0))
	var new_s: int = randi_range(1, 9999)
	if new_s == old_s:
		new_s = (old_s % 9999) + 1
	env_d["clouds_seed"] = new_s
	_apply_open_env_live()
	_say(I18nScript.t("Cloud pattern updated (#%d)") % new_s)

func _reset_open_env_defaults() -> void:
	_data["open_env"] = IO.get_default_open_env()
	_apply_open_env_live()
	_say(I18nScript.t("Environment reset to default (Day)"))

func _sync_open_env_ui() -> void:
	pass

func _open_duel_zone_dialog(_idx: int, _obj: Dictionary) -> void:
	pass

func _start_cut_mode(_shape_type: String, _tpl_data: Dictionary = {}) -> void:
	pass

func _apply_cut_mode() -> void:
	pass

func _cancel_cut_mode() -> void:
	pass

func _ruler_clear() -> void:
	pass

func _ruler_cleanup() -> void:
	pass

func _ruler_measure_selection() -> void:
	pass

func _open_tex_library_dialog(_mode: String = "object", _floor_opt: OptionButton = null) -> void:
	pass

func _refresh_tex_lib_grid() -> void:
	pass

func _sync_obj_tex_panel() -> void:
	pass

func _apply_lib_tex_to_selected(_tex_id: String, _tex_scale: float = -1.0, _tex_tint_val: Variant = null, _push_undo_step: bool = true, _tex_rand_val: Variant = null, _tex_rot_val: Variant = null) -> bool:
	return false

func _set_tex_override_paint(_on: bool) -> void:
	pass

func _apply_lib_tex_to_surface(_surface_key: String, _tex_id: String, _opt_t: OptionButton = null) -> void:
	pass

func _imp_tex_open(_path: String) -> void:
	pass

func _tex_pack_create() -> void:
	pass

func _rebuild_editor_decals() -> void:
	if _decal_root != null and is_instance_valid(_decal_root):
		if _decal_root.get_parent() != null:
			_decal_root.get_parent().remove_child(_decal_root)
		_decal_root.queue_free()
	_decal_root = null
	var decals_arr: Variant = _data.get("decals", [])
	if decals_arr is Array and not (decals_arr as Array).is_empty():
		_decal_root = IO.build_decals(self, decals_arr as Array, false)

func _glass_set(_on: bool, _apply_sel: bool = false) -> void:
	pass

func _glass_sync() -> void:
	pass

func _glass_apply_selected(_on: bool, _alpha: float = -1.0, _push_undo_step: bool = true) -> void:
	pass

func _glass_sync_from_sel() -> void:
	pass

func _menu_is_live_dock() -> bool:
	return false

func _menu_apply_layout() -> void:
	pass

func _is_spawn_dir_type(t: String) -> bool:
	return t == "duel_spawn_1" or t == "duel_spawn_2" or t == "freeze_spawn_blue" or t == "freeze_spawn_orange"

func _spawn_dir_norm_deg(deg: float) -> float:
	var d := fposmod(deg, 360.0)
	return 0.0 if (d >= 359.95 or d < 0.05) else snappedf(d, 0.1)

func _spawn_dir_yaw_from_dir(dir: Vector3) -> float:
	return _spawn_dir_norm_deg(rad_to_deg(atan2(-dir.x, -dir.z)))

func _spawn_dir_get_selected_nodes() -> Array[Node3D]:
	return []

func _spawn_dir_is_active() -> bool:
	return false

func _spawn_dir_current_yaw() -> float:
	return 0.0

func _spawn_dir_set_yaw(_yaw_deg: float, _push_undo_step: bool = true) -> void:
	pass

func _spawn_dir_add_delta(_delta_deg: float) -> void:
	pass

func _spawn_dir_face_center() -> void:
	pass

func _spawn_dir_face_camera() -> void:
	pass

func _spawn_dir_face_each_other() -> void:
	pass

func _spawn_dir_sync_ui(_force: bool = false) -> void:
	pass

func _spawn_dir_ui_build(_cl: Node) -> void:
	pass

func _refresh_help_cards() -> void:
	pass
