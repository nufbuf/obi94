extends Control

var progress: float = 1.0
var hot: bool = false
var marks: Array = []
var _drone = null

func set_state(p: float, is_hot: bool) -> void:
	progress = p
	hot = is_hot
	queue_redraw()

func set_marks(a: Array) -> void:
	marks = a
	queue_redraw()

func _ready() -> void:
	# Ищем дрон-владелец по иерархии: HUD -> Drone
	var hud = get_parent()
	while hud and not hud.has_method("_get_ask_pass_angles"):
		hud = hud.get_parent()
	_drone = hud

func _process(_delta: float) -> void:
	if not visible:
		return
	if _drone and _drone.has_method("_get_ask_pass_angles"):
		var new_marks = _drone._get_ask_pass_angles()
		if new_marks != marks:
			marks = new_marks
			queue_redraw()

func _draw() -> void:
	var c: Vector2 = size * 0.5
	var col: Color = Color(UI.STATE_DANGER.r, UI.STATE_DANGER.g, UI.STATE_DANGER.b, 0.95) if hot else Color(UI.ACCENT_PRIMARY.r, UI.ACCENT_PRIMARY.g, UI.ACCENT_PRIMARY.b, 0.9)
	draw_arc(c, 26.0, 0.0, TAU, 48, Color(UI.TEXT_PRIMARY.r, UI.TEXT_PRIMARY.g, UI.TEXT_PRIMARY.b, 0.14), 2.0, true)
	if progress > 0.005:
		draw_arc(c, 26.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(progress, 0.0, 1.0), 48, col, 3.0, true)
	var ss = get_node_or_null("/root/SettingsService")
	var fixed_a: float = -1.0
	if ss and "marker_adaptive_alpha" in ss and not ss.marker_adaptive_alpha:
		fixed_a = clampf(float(ss.marker_static_alpha), 0.1, 1.0)
	draw_marks(self, c, marks, float(ss.mark_size_ask_pass) if ss else 12.0, float(ss.mark_radius) if ss else 54.0, fixed_a)

static func draw_marks(ci: CanvasItem, c: Vector2, ms: Array, msize: float, mradius: float, fixed_alpha: float = -1.0) -> void:
	var fnt: Font = ThemeDB.fallback_font
	for m in ms:
		var dir := Vector2(sin(float(m["a"])), -cos(float(m["a"])))
		var k: float = float(m["k"])
		var alpha: float = fixed_alpha if fixed_alpha >= 0.0 else (0.45 + 0.55 * k)
		var cc := Color(0.3, 0.9, 1.0, alpha)
		var bc: Vector2 = c + dir * mradius
		var side := Vector2(-dir.y, dir.x)
		ci.draw_colored_polygon(PackedVector2Array([c + dir * (mradius + msize * 1.8), bc + side * (msize * 0.9), bc - side * (msize * 0.9)]), cc)
		ci.draw_circle(bc, msize, Color(0.02, 0.06, 0.1, (0.8 * alpha) if fixed_alpha >= 0.0 else (0.8 * (0.5 + 0.5 * k))))
		ci.draw_arc(bc, msize, 0.0, TAU, 24, cc, 2.5, true)
		ci.draw_string(fnt, bc + Vector2(-msize * 0.5, msize * 0.5), str(int(m["n"])), HORIZONTAL_ALIGNMENT_CENTER, msize, roundi(msize * 1.42), Color(1, 1, 1, cc.a))
