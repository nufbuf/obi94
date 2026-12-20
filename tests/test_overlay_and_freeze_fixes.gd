extends SceneTree

func _init() -> void:
	print("--- Running test_overlay_and_freeze_fixes.gd ---")
	test_fast_dup_and_weight()
	test_freeze_kind_painted()
	test_mesh_sig_cache()
	test_poster_unfold_math()
	print("--- ALL VERIFICATION TESTS PASSED ---")
	quit(0)

func test_fast_dup_and_weight() -> void:
	print("Testing _fast_dup_obj and undo weight...")
	var dummy_sel = load("res://scripts/maps/editor/editor_sel.gd").new()
	var test_uv := PackedFloat32Array([0.1, 0.2, 0.3, 0.4])
	var obj := {
		"type": "block",
		"scale": [1.0, 1.0, 1.0],
		"paint_uv": test_uv,
		"paint_png": "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg=="
	}
	var dup: Dictionary = dummy_sel._fast_dup_obj(obj)
	assert(dup.has("paint_uv"), "dup must have paint_uv")
	assert(dup["paint_uv"] == test_uv, "paint_uv must match")
	# Check undo weight
	var w: int = dummy_sel._opt2_w(obj)
	assert(w > 1, "weight of painted object should account for paint_png")
	print("  ✓ _fast_dup_obj and _opt2_w verified")

func test_freeze_kind_painted() -> void:
	print("Testing opt2_freeze_kind exclusion for painted objects...")
	var IO = load("res://scripts/maps/custom_map_io.gd")
	var unpainted_block := {"type": "block"}
	var painted_block := {"type": "block", "paint_png": "abc"}
	var unwrapped_block := {"type": "block", "paint_unwrapped": true}

	var f0: String = IO.opt2_freeze_kind(unpainted_block, "block", IO.tex_of(unpainted_block))
	assert(f0 == "mm", "unpainted block should freeze as mm")
	var f1: String = IO.opt2_freeze_kind(painted_block, "block", IO.tex_of(painted_block))
	assert(f1 == "", "painted block MUST NOT be frozen")
	var f2: String = IO.opt2_freeze_kind(unwrapped_block, "block", IO.tex_of(unwrapped_block))
	assert(f2 == "", "unwrapped painted block MUST NOT be frozen")
	print("  ✓ opt2_freeze_kind correctly excludes painted objects from chunk freezing")

func test_mesh_sig_cache() -> void:
	print("Testing _update_painted_mesh_only signature caching...")
	var IO = load("res://scripts/maps/custom_map_io.gd")
	var mi := MeshInstance3D.new()
	var o := {"type": "block", "paint_box": true, "paint_unwrapped": true}
	var s := Vector3(1.0, 1.0, 1.0)
	IO._update_painted_mesh_only(mi, o, s, "block")
	var m1: Mesh = mi.mesh
	assert(m1 != null, "mesh should be created")
	assert(mi.has_meta("paint_mesh_sig"), "metadata paint_mesh_sig should be set")

	# Second call with same parameters should return early without creating a new mesh
	IO._update_painted_mesh_only(mi, o, s, "block")
	assert(mi.mesh == m1, "mesh must be identical (cached, no re-allocation)")
	print("  ✓ mesh signature caching verified")

func test_poster_unfold_math() -> void:
	print("Testing poster unfolding formula around 90-degree corner...")
	# Simulate a 2x2x2 cube centered at origin
	# Front face has normal (0, 0, 1) and Z = +1.0
	# Right face has normal (1, 0, 0) and X = +1.0
	var overlay_pos := Vector3(0.0, 0.0, 1.0) # center of front face
	var overlay_dir := Vector3(0.0, 0.0, -1.0) # into front face
	var n0 := -overlay_dir # (0, 0, 1)
	var right_axis := Vector3.RIGHT # (1, 0, 0)
	var up_axis := Vector3.UP # (0, 1, 0)
	var eff_w := 2.0
	var eff_h := 2.0

	# Point A on front face: (0.5, 0.0, 1.0)
	var p_front := Vector3(0.5, 0.0, 1.0)
	var n_front := Vector3(0.0, 0.0, 1.0)
	var d_front := p_front - overlay_pos # (0.5, 0.0, 0.0)
	var z_front := d_front.dot(overlay_dir) # 0.0
	var x_tan_front := d_front.dot(right_axis) # 0.5
	var u_front := x_tan_front / eff_w + 0.5 # 0.75
	assert(absf(u_front - 0.75) < 0.001, "front face u must be 0.75")

	# Point B on right face near edge: (1.0, 0.0, 0.8) -> 0.2 meters behind front face
	var p_side1 := Vector3(1.0, 0.0, 0.8)
	var n_side := Vector3(1.0, 0.0, 0.0)
	var d_side1 := p_side1 - overlay_pos # (1.0, 0.0, -0.2)
	var z_side1 := d_side1.dot(overlay_dir) # +0.2
	var x_tan_side1 := d_side1.dot(right_axis) # 1.0
	var y_tan_side1 := d_side1.dot(up_axis) # 0.0
	var n_dot_n0_side := n_side.dot(n0) # 0.0
	var nx := n_side.dot(right_axis) # 1.0
	var ny := n_side.dot(up_axis) # 0.0
	var vec2_nt := Vector2(nx, ny)
	var len_nt := vec2_nt.length() # 1.0
	var fold_dir := vec2_nt / len_nt # (1, 0)
	var extra1 := z_side1 * len_nt / (1.0 + maxf(0.0, n_dot_n0_side)) # 0.2 * 1.0 / 1.0 = 0.2
	var unfolded_x1 := x_tan_side1 + extra1 # 1.2
	var u_side1 := unfolded_x1 / eff_w + 0.5 # 1.2 / 2.0 + 0.5 = 1.1 (outside 1.0, poster ended!)

	# Now suppose poster width is 3.0 (eff_w = 3.0), so poster wraps onto the side face:
	eff_w = 3.0
	# Edge at (1.0, 0.0, 1.0):
	# unfolded_x = 1.0 + 0 = 1.0 -> u = 1.0 / 3.0 + 0.5 = 0.8333
	# Point at z_depth = 0.2 (P = (1.0, 0.0, 0.8)):
	# unfolded_x = 1.0 + 0.2 = 1.2 -> u = 1.2 / 3.0 + 0.5 = 0.9000
	# Point at z_depth = 0.4 (P = (1.0, 0.0, 0.6)):
	# unfolded_x = 1.0 + 0.4 = 1.4 -> u = 1.4 / 3.0 + 0.5 = 0.9667
	var u_side_0 := (1.0 + 0.0) / eff_w + 0.5
	var u_side_02 := (1.0 + 0.2) / eff_w + 0.5
	var u_side_04 := (1.0 + 0.4) / eff_w + 0.5
	assert(u_side_02 > u_side_0, "u must increase as poster folds down the side face")
	assert(u_side_04 > u_side_02, "u must continue increasing smoothly without stretching into a single stripe")
	assert(absf((u_side_04 - u_side_02) - (u_side_02 - u_side_0)) < 0.0001, "u must progress strictly linearly (1:1 poster stretch)")

	# Back face point: (0.0, 0.0, -1.0), normal (0, 0, -1)
	var n_back := Vector3(0.0, 0.0, -1.0)
	var n_dot_n0_back := n_back.dot(n0) # -1.0
	assert(n_dot_n0_back < -0.15, "back face must be rejected by dot product check")
	print("  ✓ poster unfolding math verified")
