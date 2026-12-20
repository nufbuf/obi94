@tool
class_name ChamferStyleBox
extends StyleBox
## Октагональный StyleBox со срезанными углами для стиля «Acid Volt» (docs/STYLE.md).

enum CornerMask {
	NONE = 0,
	TOP_LEFT = 1,
	TOP_RIGHT = 2,
	BOTTOM_RIGHT = 4,
	BOTTOM_LEFT = 8,
	TOP_ONLY = 3,
	ALL = 15,
}

@export var fill_color: Color = Color("#151517"):
	set(v):
		fill_color = v
		emit_changed()

@export var border_color: Color = Color("#44464C"):
	set(v):
		border_color = v
		emit_changed()

@export_range(0.0, 12.0, 0.5) var border_width: float = 2.0:
	set(v):
		border_width = v
		emit_changed()

@export_range(0.0, 32.0, 1.0) var cut_size: float = 10.0:
	set(v):
		cut_size = v
		emit_changed()

@export_flags("Top Left:1", "Top Right:2", "Bottom Right:4", "Bottom Left:8") var cut_corners: int = CornerMask.ALL:
	set(v):
		cut_corners = v
		emit_changed()

@export_range(0.0, 12.0, 1.0) var bottom_edge_height: float = 0.0:
	set(v):
		bottom_edge_height = v
		emit_changed()

@export var bottom_edge_color: Color = Color("#96BF14"):
	set(v):
		bottom_edge_color = v
		emit_changed()

@export var double_border: bool = false:
	set(v):
		double_border = v
		emit_changed()

@export var corner_brackets: bool = false:
	set(v):
		corner_brackets = v
		emit_changed()

@export_range(0.1, 0.45, 0.05) var bracket_ratio: float = 0.25:
	set(v):
		bracket_ratio = v
		emit_changed()

@export var shadow_enabled: bool = false:
	set(v):
		shadow_enabled = v
		emit_changed()

@export var shadow_color: Color = Color(0.0, 0.0, 0.0, 0.45):
	set(v):
		shadow_color = v
		emit_changed()

@export var shadow_offset: Vector2 = Vector2(0.0, 4.0):
	set(v):
		shadow_offset = v
		emit_changed()

@export var hatch_texture: Texture2D:
	set(v):
		hatch_texture = v
		emit_changed()

@export var underline_only: bool = false:
	set(v):
		underline_only = v
		emit_changed()

@export var underline_color: Color = Color("#C8FF1A"):
	set(v):
		underline_color = v
		emit_changed()

@export_range(0.0, 8.0, 1.0) var underline_height: float = 2.0:
	set(v):
		underline_height = v
		emit_changed()


func _build_chamfer_polygon(rect: Rect2, inset: float = 0.0) -> PackedVector2Array:
	var r := rect.grow(-inset)
	if r.size.x <= 0.0 or r.size.y <= 0.0:
		return PackedVector2Array()

	var max_cut := minf(r.size.x, r.size.y) * 0.45
	var c := clampf(cut_size - inset * 0.5, 0.0, max_cut)
	var pts := PackedVector2Array()

	var tl := (cut_corners & CornerMask.TOP_LEFT) != 0 and c > 0.0
	var tr := (cut_corners & CornerMask.TOP_RIGHT) != 0 and c > 0.0
	var br := (cut_corners & CornerMask.BOTTOM_RIGHT) != 0 and c > 0.0
	var bl := (cut_corners & CornerMask.BOTTOM_LEFT) != 0 and c > 0.0

	var x0 := r.position.x
	var y0 := r.position.y
	var x1 := r.position.x + r.size.x
	var y1 := r.position.y + r.size.y

	if tl:
		pts.append(Vector2(x0, y0 + c))
		pts.append(Vector2(x0 + c, y0))
	else:
		pts.append(Vector2(x0, y0))

	if tr:
		pts.append(Vector2(x1 - c, y0))
		pts.append(Vector2(x1, y0 + c))
	else:
		pts.append(Vector2(x1, y0))

	if br:
		pts.append(Vector2(x1, y1 - c))
		pts.append(Vector2(x1 - c, y1))
	else:
		pts.append(Vector2(x1, y1))

	if bl:
		pts.append(Vector2(x0 + c, y1))
		pts.append(Vector2(x0, y1 - c))
	else:
		pts.append(Vector2(x0, y1))

	return pts


func _draw_closed_outline(to_canvas_item: RID, pts: PackedVector2Array, color: Color, width: float) -> void:
	if pts.size() < 3 or width <= 0.0 or color.a <= 0.0:
		return
	var closed := PackedVector2Array(pts)
	closed.append(pts[0])
	RenderingServer.canvas_item_add_polyline(to_canvas_item, closed, PackedColorArray([color]), width, false)


func _draw_corner_brackets(to_canvas_item: RID, rect: Rect2, color: Color, width: float) -> void:
	if width <= 0.0 or color.a <= 0.0:
		return
	var max_cut := minf(rect.size.x, rect.size.y) * 0.45
	var c := clampf(cut_size, 0.0, max_cut)
	var x0 := rect.position.x
	var y0 := rect.position.y
	var x1 := rect.position.x + rect.size.x
	var y1 := rect.position.y + rect.size.y
	var arm_x := maxf(12.0, rect.size.x * bracket_ratio)
	var arm_y := maxf(12.0, rect.size.y * bracket_ratio)
	var col_arr := PackedColorArray([color])

	# Верхний левый угол
	var tl_pts := PackedVector2Array([
		Vector2(x0, y0 + minf(rect.size.y * 0.45, c + arm_y)),
		Vector2(x0, y0 + c),
		Vector2(x0 + c, y0),
		Vector2(x0 + minf(rect.size.x * 0.45, c + arm_x), y0),
	])
	RenderingServer.canvas_item_add_polyline(to_canvas_item, tl_pts, col_arr, width, false)

	# Верхний правый угол
	var tr_pts := PackedVector2Array([
		Vector2(x1 - minf(rect.size.x * 0.45, c + arm_x), y0),
		Vector2(x1 - c, y0),
		Vector2(x1, y0 + c),
		Vector2(x1, y0 + minf(rect.size.y * 0.45, c + arm_y)),
	])
	RenderingServer.canvas_item_add_polyline(to_canvas_item, tr_pts, col_arr, width, false)

	# Нижний правый угол
	var br_pts := PackedVector2Array([
		Vector2(x1, y1 - minf(rect.size.y * 0.45, c + arm_y)),
		Vector2(x1, y1 - c),
		Vector2(x1 - c, y1),
		Vector2(x1 - minf(rect.size.x * 0.45, c + arm_x), y1),
	])
	RenderingServer.canvas_item_add_polyline(to_canvas_item, br_pts, col_arr, width, false)

	# Нижний левый угол
	var bl_pts := PackedVector2Array([
		Vector2(x0 + minf(rect.size.x * 0.45, c + arm_x), y1),
		Vector2(x0 + c, y1),
		Vector2(x0, y1 - c),
		Vector2(x0, y1 - minf(rect.size.y * 0.45, c + arm_y)),
	])
	RenderingServer.canvas_item_add_polyline(to_canvas_item, bl_pts, col_arr, width, false)


func _draw(to_canvas_item: RID, rect: Rect2) -> void:
	if rect.size.x <= 1.0 or rect.size.y <= 1.0:
		return

	if underline_only:
		if fill_color.a > 0.0:
			var bg_pts := _build_chamfer_polygon(rect, 0.0)
			if bg_pts.size() >= 3:
				RenderingServer.canvas_item_add_polygon(to_canvas_item, bg_pts, PackedColorArray([fill_color]))
		if underline_height > 0.0 and underline_color.a > 0.0:
			var line_rect := Rect2(rect.position.x, rect.position.y + rect.size.y - underline_height, rect.size.x, underline_height)
			RenderingServer.canvas_item_add_rect(to_canvas_item, line_rect, underline_color)
		return

	# 1. Жёсткая тень
	if shadow_enabled and shadow_color.a > 0.0:
		var shadow_pts := _build_chamfer_polygon(Rect2(rect.position + shadow_offset, rect.size), 0.0)
		if shadow_pts.size() >= 3:
			RenderingServer.canvas_item_add_polygon(to_canvas_item, shadow_pts, PackedColorArray([shadow_color]))

	# 2. Нижняя «толстая кромка» (для Primary / Danger)
	var body_rect := rect
	if bottom_edge_height > 0.0 and rect.size.y > bottom_edge_height + 2.0:
		var edge_pts := _build_chamfer_polygon(rect, 0.0)
		if edge_pts.size() >= 3:
			RenderingServer.canvas_item_add_polygon(to_canvas_item, edge_pts, PackedColorArray([bottom_edge_color]))
		body_rect = Rect2(rect.position, Vector2(rect.size.x, rect.size.y - bottom_edge_height))

	# 3. Основная заливка
	var main_pts := _build_chamfer_polygon(body_rect, 0.0)
	if main_pts.size() < 3:
		return

	if fill_color.a > 0.0:
		RenderingServer.canvas_item_add_polygon(to_canvas_item, main_pts, PackedColorArray([fill_color]))

	# 4. Диагональная штриховка (для disabled)
	if hatch_texture != null:
		var tex_size := hatch_texture.get_size()
		if tex_size.x > 0.0 and tex_size.y > 0.0:
			var uvs := PackedVector2Array()
			for p in main_pts:
				uvs.append(Vector2((p.x - body_rect.position.x) / tex_size.x, (p.y - body_rect.position.y) / tex_size.y))
			RenderingServer.canvas_item_add_polygon(to_canvas_item, main_pts, PackedColorArray([Color.WHITE]), uvs, hatch_texture.get_rid())

	# 5. Рамка (угловые скобы или сплошная / двойная)
	if corner_brackets:
		_draw_corner_brackets(to_canvas_item, body_rect.grow(-border_width * 0.5), border_color, border_width)
	elif border_width > 0.0 and border_color.a > 0.0:
		_draw_closed_outline(to_canvas_item, main_pts, border_color, border_width)
		if double_border:
			var inner_pts := _build_chamfer_polygon(body_rect, border_width + 2.0)
			var inner_col := Color(border_color.r, border_color.g, border_color.b, border_color.a * 0.4)
			_draw_closed_outline(to_canvas_item, inner_pts, inner_col, 1.0)
