extends SceneTree

# ==============================================================================
# test_template_and_multi_paint.gd: Тестирование шаблонов с текстурами и мульти-покраски
# ==============================================================================

func _init() -> void:
	print("\n" + "=".repeat(60))
	print("   TESTING TEMPLATES WITH PAINT & MULTI-OBJECT PAINTING")
	print("=".repeat(60))

	var IO = preload("res://scripts/maps/custom_map_io.gd")
	var PixelPainterScript = preload("res://scripts/maps/pixel_painter.gd")
	var UnwrapScript = preload("res://scripts/maps/painter/pixel_mesh_unwrap.gd")

	# Создаём тестовое мини-изображение 16x16 в формате PNG Base64
	var test_img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	test_img.fill(Color(1.0, 0.0, 0.0, 1.0))
	var test_buf := test_img.save_png_to_buffer()
	var test_b64 := Marshalls.raw_to_base64(test_buf)

	# --- Test 1: bp_pack сохраняет параметры покраски деталей ---
	print("\n--- Test 1: bp_pack preserves painting and appearance ---")
	var src_part := {
		"type": "block",
		"pos": [0, 0, 0],
		"rot": [0, 0, 0],
		"scale": [1, 1, 1],
		"color": [1, 1, 1, 1],
		"paint_png": test_b64,
		"paint_uv": [0.0, 0.0, 1.0, 0.0, 0.5, 1.0],
		"keep_grid": true,
		"gloss": true
	}
	var packed_bp := IO.bp_pack("TestTemplate", [], [src_part], {})
	assert(packed_bp.has("objects"), "Packed blueprint must have objects")
	var p_objs: Array = packed_bp["objects"]
	assert(p_objs.size() == 1, "Packed blueprint must have 1 object")
	var packed_part: Dictionary = p_objs[0]
	assert(packed_part.get("paint_png") == test_b64, "paint_png must be preserved in bp_pack")
	assert(bool(packed_part.get("keep_grid")) == true, "keep_grid must be preserved in bp_pack")
	assert(bool(packed_part.get("gloss")) == true, "gloss must be preserved in bp_pack")
	print("✅ Test 1 PASS: bp_pack correctly preserves paint properties")

	# --- Test 2: Spawning baked template with painted parts ---
	print("\n--- Test 2: Spawning baked template with painted parts ---")
	var partA := {
		"type": "block",
		"pos": [-1.0, 0.0, 0.0],
		"rot": [0, 0, 0],
		"scale": [1, 1, 1],
		"color": [0, 1, 0, 1],
		"paint_png": test_b64
	}
	var partB := {
		"type": "cylinder" if IO.TYPES.has("cylinder") else "column",
		"pos": [1.0, 0.0, 0.0],
		"rot": [0, 0, 0],
		"scale": [1, 1, 1],
		"color": [0, 0, 1, 1],
		"paint_png": test_b64
	}
	var baked_obj := {
		"type": "baked",
		"name": "CompositeTemplate",
		"pos": [0, 0, 0],
		"rot": [0, 0, 0],
		"scale": [1, 1, 1],
		"color": [0.7, 0.7, 0.7, 1.0],
		"parts": [partA, partB]
	}
	var built_node: Node3D = IO.build_object(baked_obj, true, false, false, false)
	assert(built_node != null, "Built node must not be null")
	# Node should contain child mesh instances for painted parts
	var found_painted_parts := 0
	for ch in built_node.get_children():
		if ch is Node3D and ch.get_child_count() > 0 and ch.get_child(0) is MeshInstance3D:
			found_painted_parts += 1
		elif ch is MeshInstance3D and ch != built_node.get_child(0):
			found_painted_parts += 1
	assert(found_painted_parts >= 2, "Baked template must spawn separate visual instances for painted parts (found %d)" % found_painted_parts)
	built_node.queue_free()
	print("✅ Test 2 PASS: Baked template spawns with all painted parts intact")

	# --- Test 3: make_baked_base_mesh and create_unwrapped_complex_mesh ---
	print("\n--- Test 3: Unwrapped complex mesh for baked template (No Cube Bug) ---")
	var base_m: ArrayMesh = IO.make_baked_base_mesh(baked_obj, Vector3.ONE)
	assert(base_m != null and base_m.get_surface_count() > 0, "make_baked_base_mesh must produce a valid mesh")
	var unwrap_m: ArrayMesh = UnwrapScript.create_unwrapped_complex_mesh("baked", Vector3.ONE, [], baked_obj)
	assert(unwrap_m != null and unwrap_m.get_surface_count() > 0, "create_unwrapped_complex_mesh must not be null for baked")
	var aabb: AABB = unwrap_m.get_aabb()
	# The composite of two shapes at -1 and +1 should have width > 2.0 (not a 1x1x1 cube!)
	assert(aabb.size.x >= 2.5, "Composite mesh must span both parts, width should be >= 2.5 (was %.2f)" % aabb.size.x)
	print("✅ Test 3 PASS: Baked template preserves composite geometry, does NOT turn into a cube")

	# --- Test 4: Multi-Target Pixel Painter Setup and Shader Materials ---
	print("\n--- Test 4: Multi-target PixelPainter initialization ---")
	var n1 := MeshInstance3D.new()
	n1.mesh = BoxMesh.new()
	n1.position = Vector3(-1.0, 0.0, 0.0)
	var o1 := {"type": "block", "pos": [-1, 0, 0], "scale": [1, 1, 1], "color": [1, 1, 1, 1]}

	var n2 := MeshInstance3D.new()
	n2.mesh = BoxMesh.new()
	n2.position = Vector3(1.0, 0.0, 0.0)
	var o2 := {"type": "block", "pos": [1, 0, 0], "scale": [1, 1, 1], "color": [1, 1, 1, 1]}

	root.add_child(n1)
	root.add_child(n2)

	var pp = PixelPainterScript.new()
	root.add_child(pp)
	pp.setup_multi([n1, n2], [o1, o2])

	assert(pp._targets.size() == 2, "PixelPainter must have 2 targets")
	assert(pp._targets[0].has("grid_mat") and pp._targets[0]["grid_mat"] != null, "Target 0 must have grid_mat")
	assert(pp._targets[1].has("grid_mat") and pp._targets[1]["grid_mat"] != null, "Target 1 must have grid_mat")

	# Check combined AABB does not jump when activating target 1
	var initial_dist: float = pp._cam_dist
	pp._activate_target(1)
	assert(is_equal_approx(pp._cam_dist, initial_dist), "Camera distance must remain stable across targets (was %.2f vs %.2f)" % [pp._cam_dist, initial_dist])

	# Check multi-target undo snapshot
	pp._push_undo_step()
	assert(pp._multi_undo_stack.size() == 1, "Multi undo stack must have 1 entry")
	var step: Array = pp._multi_undo_stack[0]
	assert(step.size() == 2, "Undo step must snapshot both targets")

	# Check image overlay across multiple targets
	var ov_img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	ov_img.fill(Color(0.0, 1.0, 0.0, 1.0))
	pp._start_overlay(ov_img, 32, 32, "test.png")
	pp._overlay_scale_all = 4.0 # Large scale covering both shapes
	pp._update_overlay_render()

	# Verify both target images received non-zero alpha pixels from the overlay
	var img0: Image = pp._targets[0]["img"]
	var img1: Image = pp._targets[1]["img"]
	var has_painted_0 := false
	var has_painted_1 := false
	for y in range(img0.get_height()):
		for x in range(img0.get_width()):
			if img0.get_pixel(x, y).a > 0.05:
				has_painted_0 = true
				break
		if has_painted_0:
			break
	for y in range(img1.get_height()):
		for x in range(img1.get_width()):
			if img1.get_pixel(x, y).a > 0.05:
				has_painted_1 = true
				break
		if has_painted_1:
			break

	assert(has_painted_0, "Target 0 must receive pixels from multi-object overlay")
	assert(has_painted_1, "Target 1 must receive pixels from multi-object overlay")
	print("✅ Test 4 PASS: Multi-object overlay successfully rendered across both objects simultaneously")

	# --- Test 4b: Mosaic / Tiling Feature (Замостить) ---
	print("\n--- Test 4b: Mosaic Tiling across entire object surface ---")
	pp._toggle_overlay_tile()
	assert(pp._overlay_tile == true, "Overlay tile should be enabled")
	assert(pp._btn_overlay_tile != null and pp._btn_overlay_tile.button_pressed == true, "Tile button must be pressed")
	assert("ВКЛ" in pp._btn_overlay_tile.text, "Tile button must show ВКЛ when active")

	# Test scale change
	pp._overlay_scale_all = 0.25 # 4x tiling
	pp._overlay_offset = Vector2(0.5, 0.5) # Test offset shift
	pp._overlay_rot = 45.0 # Test rotation
	pp._update_overlay_render()

	# Count painted pixels across target 0
	var tiled_pixels := 0
	for y in range(img0.get_height()):
		for x in range(img0.get_width()):
			if img0.get_pixel(x, y).a > 0.05:
				tiled_pixels += 1
	assert(tiled_pixels > 0, "Tiled mosaic must paint pixels onto target 0")

	# Toggle tiling off and check reversion
	pp._toggle_overlay_tile()
	assert(pp._overlay_tile == false, "Overlay tile should be disabled")
	assert("ВЫКЛ" in pp._btn_overlay_tile.text, "Tile button must show ВЫКЛ when inactive")

	# Re-enable and bake
	pp._toggle_overlay_tile()
	pp._bake_overlay()
	assert(pp._overlay_active == false, "Overlay should be inactive after bake")
	assert(pp._overlay_tile == false, "Overlay tile should be reset after bake")
	print("✅ Test 4b PASS: Mosaic tiling toggle, scaling, rotation, and baking verified successfully")

	# --- Test 5: Template Child(0) MeshInstance3D & CollisionShape3D validation ---
	print("\n--- Test 5: Template Child(0) & CollisionShape3D validation ---")
	var tpl_node: Node3D = IO.build_object(baked_obj, true, false, false, false)
	assert(tpl_node != null, "Template node must be valid")
	assert(tpl_node.get_child_count() > 0, "Template node must have children")
	assert(tpl_node.get_child(0) is MeshInstance3D, "Template node's child(0) MUST be MeshInstance3D")
	var tpl_mesh := (tpl_node.get_child(0) as MeshInstance3D).mesh
	assert(tpl_mesh != null, "Template node child(0) mesh must not be null")
	var tpl_aabb := tpl_mesh.get_aabb()
	assert(tpl_aabb.size.x >= 2.0, "Template AABB must span composite size")
	var coll_count := 0
	for ch in tpl_node.get_children():
		if ch is CollisionShape3D:
			coll_count += 1
	assert(coll_count >= 1, "Template node must have CollisionShape3D children for ray picking (found %d)" % coll_count)
	tpl_node.queue_free()

	# Verify map_editor.gd has no _iso_ isolation mode code
	var me_script = load("res://scripts/maps/map_editor.gd")
	assert(me_script != null, "map_editor.gd must load")
	var me_source := (me_script as Script).source_code
	assert(me_source.find("_iso_") < 0, "map_editor.gd must not have any _iso_ isolation references")
	print("✅ Test 5 PASS: Template child(0) MeshInstance3D, CollisionShape3D, and no _iso_ mode verified")

	pp.queue_free()
	n1.queue_free()
	n2.queue_free()

	print("\n" + "=".repeat(60))
	print("   ALL TESTS PASSED SUCCESSFULLY!")
	print("=".repeat(60) + "\n")
	quit(0)
