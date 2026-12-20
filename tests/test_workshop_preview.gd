extends SceneTree

func _init() -> void:
	print("--- Running Test for Workshop Custom Preview ---")

	var ws_script = load("res://scripts/ui/workshop_screen.gd")
	assert(ws_script != null, "workshop_screen.gd must load")
	var ws = ws_script.new()
	assert(ws != null, "WorkshopScreen must instantiate")
	root.add_child(ws)
	await process_frame

	# Create a dummy image
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color.RED)
	var test_img_path: String = "user://test_map_temp_preview.png"
	var err := img.save_png(test_img_path)
	assert(err == OK, "Saving test png must succeed")

	var dummy_meta: Dictionary = {
		"path": "user://test_map_temp.obimap",
		"name": "TestMapTemp"
	}

	# Test finding custom preview
	var found: PackedStringArray = ws._find_custom_previews(dummy_meta)
	assert(found.size() == 1, "Should find 1 custom preview image")
	assert(found[0] == test_img_path, "Found path must match test image path")
	assert(ws._has_custom_preview(dummy_meta) == true, "Must return true for _has_custom_preview")

	# Test loading custom preview texture
	var textures: Array = ws._load_custom_preview_textures(dummy_meta)
	assert(textures.size() == 1, "Must load 1 texture")
	assert(textures[0] is Texture2D, "Loaded item must be Texture2D")

	# Test deleting custom preview
	ws._delete_custom_preview_files(dummy_meta)
	assert(ws._has_custom_preview(dummy_meta) == false, "Must return false after delete")
	assert(not FileAccess.file_exists(test_img_path), "File must be removed from disk")

	# Test selecting multiple preview files
	var img2 := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img2.fill(Color.BLUE)
	var p1: String = "user://src_1.png"
	var p2: String = "user://src_2.jpg"
	img.save_png(p1)
	img2.save_jpg(p2)

	var base: String = ws._get_map_base_path(dummy_meta)
	var dst1: String = base + "_preview_1.png"
	var dst2: String = base + "_preview_2.jpg"
	DirAccess.copy_absolute(p1, dst1)
	DirAccess.copy_absolute(p2, dst2)

	var multi_found: PackedStringArray = ws._find_custom_previews(dummy_meta)
	assert(multi_found.size() == 2, "Should find 2 custom preview images")

	var multi_texs: Array = ws._load_custom_preview_textures(dummy_meta)
	assert(multi_texs.size() == 2, "Should load 2 textures")

	# Cleanup
	ws._delete_custom_preview_files(dummy_meta)
	DirAccess.remove_absolute(p1)
	DirAccess.remove_absolute(p2)

	# --- Stage 2 checks: unified content_sha cache key, 5 shots cache, lazy tile loading ---
	var full_sha := "A1B2C3D4E5F6071899887766554433221100AABBCCDDEEFF0011223344556677"
	var map_meta_sha := {
		"path": "user://some_folder/map_v1.obimap",
		"content_sha": full_sha,
		"name": "TestShaMap",
		"count": 12,
		"file_size": 1024,
	}
	var demo_meta_sha := {
		"map_path": "user://another_place/old_copy.obimap",
		"map_code": "A1B2-C3D4",
		"map_name": "TestShaMap",
	}
	var key_map: String = ws._disk_key_for_map(map_meta_sha)
	var key_demo: String = PreviewTrashHelper.cache_key_for_map(demo_meta_sha)
	assert(key_map == "sha_A1B2C3D4", "Key must use normalized 8-char content_sha prefix, got: %s" % key_map)
	assert(key_map == key_demo, "Workshop map and Demo replay with same code must share cache key")

	var key_builtin: String = PreviewTrashHelper.cache_key_for_map({"builtin": true, "path": "builtin"})
	assert(key_builtin == "sha_OBIFPV", "Builtin arena must use sha_OBIFPV key, got: %s" % key_builtin)

	var old_meta_no_sha := {"path": "user://legacy_map.obimap", "mtime": 12345, "file_size": 777}
	var key_fallback: String = PreviewTrashHelper.cache_key_for_map(old_meta_no_sha)
	assert(not key_fallback.is_empty() and not key_fallback.begins_with("sha_"), "Fallback key without content_sha must use md5")

	# 5 shots (960x540) + 5 thumbs (480x270) save & load
	var test_cache_key := "sha_TEST5SHT"
	PreviewTrashHelper.invalidate_cache_key(test_cache_key)
	var shot_imgs: Array = []
	for s_i in range(5):
		var s_img := Image.create(960, 540, false, Image.FORMAT_RGB8)
		s_img.fill(Color(0.2 * s_i, 0.5, 0.8))
		shot_imgs.append(s_img)
	PreviewTrashHelper.save_cached_shots(test_cache_key, shot_imgs)
	assert(PreviewTrashHelper.has_all_cached_shots(test_cache_key), "All 5 shots and thumbs must exist on disk")

	var loaded_full: Array = PreviewTrashHelper.load_cached_shots(test_cache_key)
	assert(loaded_full.size() == 5, "Must load 5 full 960x540 shots")

	# Clear RAM cache to verify disk lazy loading
	PreviewTrashHelper.invalidate_cache_key(test_cache_key)
	var ds_script = load("res://scripts/ui/demos_screen.gd")
	var ds = ds_script.new()
	root.add_child(ds)
	await process_frame
	var dkey_from_demo: String = ds._disk_key_for_demo({"map_code": "TEST-5SHT", "map_name": "LazyTile"})
	assert(dkey_from_demo == test_cache_key, "DemosScreen must resolve identical sha_TEST5SHT cache key from map_code")
	ds.queue_free()

	var tile_meta := {
		"path": "user://tile_lazy_test.obimap",
		"content_sha": "TEST5SHTAABBCCDD",
		"name": "LazyTile",
		"count": 10,
		"file_size": 512,
	}
	var tile: Control = ws._create_map_tile(tile_meta)
	assert(bool(tile.get_meta("shots_loaded", true)) == false, "Catalog tile must load only 1st shot initially")
	var initial_shots: Array = tile.get_meta("thumb_shots", [])
	assert(initial_shots.size() == 1, "Initial thumb_shots must contain only 1st angle, got %d" % initial_shots.size())

	var lazy_shots: Array = ws._lazy_load_tile_shots(tile)
	assert(lazy_shots.size() == 5, "Lazy load on hover must load all 5 thumb angles, got %d" % lazy_shots.size())
	assert(bool(tile.get_meta("shots_loaded", false)) == true, "shots_loaded flag must become true after lazy load")
	tile.queue_free()

	# Clean up generated test cache files
	var cache_dir_g := ProjectSettings.globalize_path(PreviewTrashHelper.PREVIEW_CACHE_DIR)
	for s_i in range(5):
		var f_full := cache_dir_g.path_join("%s_%d.jpg" % [test_cache_key, s_i])
		var f_th := cache_dir_g.path_join("%s_thumb_%d.jpg" % [test_cache_key, s_i])
		if FileAccess.file_exists(f_full): DirAccess.remove_absolute(f_full)
		if FileAccess.file_exists(f_th): DirAccess.remove_absolute(f_th)
	var f_th0 := cache_dir_g.path_join("%s_thumb.jpg" % test_cache_key)
	if FileAccess.file_exists(f_th0): DirAccess.remove_absolute(f_th0)
	PreviewTrashHelper.invalidate_cache_key(test_cache_key)

	# --- Stage 2 (Tasks 2.2-2.6): legacy cache pickup, preview_only build, async slice, fast JSON meta ---
	var io_s = load("res://scripts/maps/custom_map_io.gd")
	assert(io_s != null, "custom_map_io.gd must load")

	# 1. Legacy cache pickup by path+mtime+size when content_sha key has no files yet
	var leg_map_p := "user://legacy_cache_probe.obimap"
	var lf := FileAccess.open(leg_map_p, FileAccess.WRITE)
	assert(lf != null, "Must create dummy legacy map file")
	lf.store_string("{\"name\":\"LegProbe\",\"creator\":\"Tester\",\"objects\":[]}")
	lf.close()
	var l_mtime: int = FileAccess.get_modified_time(leg_map_p)
	var l_fsize: int = 0
	var lf_r := FileAccess.open(leg_map_p, FileAccess.READ)
	if lf_r:
		l_fsize = lf_r.get_length()
		lf_r.close()
	var old_leg_key: String = PreviewTrashHelper.cache_key(leg_map_p, l_mtime, l_fsize)
	var leg_img := Image.create(480, 270, false, Image.FORMAT_RGB8)
	leg_img.fill(Color(0.1, 0.8, 0.3))
	PreviewTrashHelper.save_cached_thumb(old_leg_key, leg_img, 0)
	var new_sha_key: String = PreviewTrashHelper.cache_key_for_map({
		"path": leg_map_p,
		"content_sha": "LEG99887",
		"mtime": l_mtime,
		"file_size": l_fsize
	})
	assert(new_sha_key == "sha_LEG99887", "Must resolve new sha key, got: %s" % new_sha_key)
	assert(PreviewTrashHelper.has_cached_thumb(new_sha_key), "has_cached_thumb must pick up legacy cache key")
	assert(PreviewTrashHelper.load_cached_thumb(new_sha_key, 0) != null, "load_cached_thumb must load texture from legacy cache key")
	PreviewTrashHelper.invalidate_cache_key(new_sha_key)
	PreviewTrashHelper.invalidate_cache_key(old_leg_key)
	for suf in ["_thumb.jpg", "_thumb_0.jpg"]:
		var gp := cache_dir_g.path_join(old_leg_key + suf)
		if FileAccess.file_exists(gp): DirAccess.remove_absolute(gp)
	if FileAccess.file_exists(leg_map_p): DirAccess.remove_absolute(ProjectSettings.globalize_path(leg_map_p))

	# 2. preview_only mode: no StaticBody3D / CollisionShape3D / OccluderInstance3D, only visuals
	var pv_objs: Array = [
		{"type": "block", "pos": [0.0, 2.0, 0.0], "scale": [5.0, 3.0, 5.0], "rot": [0.0, 0.0, 0.0], "color": [0.8, 0.8, 0.8, 1.0]},
		{"type": "carved", "pos": [8.0, 2.0, 0.0], "scale": [1.0, 1.0, 1.0], "rot": [0.0, 0.0, 0.0], "color": [0.4, 0.7, 1.0, 1.0], "v": [0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0]},
		{"type": "gate_sq", "pos": [-8.0, 4.0, 0.0], "scale": [1.0, 1.0, 1.0], "rot": [0.0, 0.0, 0.0], "color": [0.5, 0.9, 0.2, 1.0]},
	]
	var pv_host := Node3D.new()
	root.add_child(pv_host)
	io_s.build_all(pv_host, pv_objs, false, true)
	var stack_n: Array = [pv_host]
	var mesh_cnt := 0
	var bad_cnt := 0
	while not stack_n.is_empty():
		var cur := stack_n.pop_back() as Node
		if cur is StaticBody3D or cur is CollisionShape3D or cur is OccluderInstance3D:
			bad_cnt += 1
		if cur is MeshInstance3D:
			mesh_cnt += 1
		for ch in cur.get_children():
			stack_n.append(ch)
	assert(bad_cnt == 0, "preview_only build_all must create 0 StaticBody3D/CollisionShape3D/OccluderInstance3D, got %d" % bad_cnt)
	assert(mesh_cnt > 0, "preview_only build_all must create visual MeshInstance3D nodes")
	pv_host.queue_free()

	var pv_host_async := Node3D.new()
	root.add_child(pv_host_async)
	var async_ok: bool = await io_s.build_all_preview_async(pv_host_async, pv_objs, self)
	assert(async_ok, "build_all_preview_async must return true")
	var stack_a: Array = [pv_host_async]
	var bad_a := 0
	var mesh_a := 0
	while not stack_a.is_empty():
		var cur_a := stack_a.pop_back() as Node
		if cur_a is StaticBody3D or cur_a is CollisionShape3D or cur_a is OccluderInstance3D:
			bad_a += 1
		if cur_a is MeshInstance3D:
			mesh_a += 1
		for ch in cur_a.get_children():
			stack_a.append(ch)
	assert(bad_a == 0, "build_all_preview_async must create 0 physics/occluder nodes, got %d" % bad_a)
	assert(mesh_a > 0, "build_all_preview_async must create visual meshes")
	pv_host_async.queue_free()

	# 3. Fast JSON metadata parser on >64KB JSON map without full JSON.parse_string
	var big_json_p := "user://big_legacy_json_test.obimap"
	var dummy_objs: Array = []
	for oi in range(350):
		dummy_objs.append({"type": "block", "pos": [float(oi), 1.0, 0.0], "scale": [1.0, 1.0, 1.0], "rot": [0.0, 0.0, 0.0], "color": [1.0, 1.0, 1.0, 1.0], "comment_pad": "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"})
	var big_txt := JSON.stringify({
		"name": "BigJsonMap",
		"creator": "LegacyAuthor",
		"map_type": "duel",
		"created": 1700000123,
		"description": "Fast meta header test",
		"protected": false,
		"objects": dummy_objs
	})
	var bf := FileAccess.open(big_json_p, FileAccess.WRITE)
	assert(bf != null and big_txt.length() > 65536, "Big JSON test file must exceed 64KB")
	bf.store_string(big_txt)
	bf.close()
	var bf_r := FileAccess.open(big_json_p, FileAccess.READ)
	var b_sz: int = bf_r.get_length() if bf_r else 0
	if bf_r: bf_r.close()
	var fast_meta: Dictionary = io_s._read_json_map_meta_fast(big_json_p, "big_legacy_json_test.obimap", b_sz)
	assert(str(fast_meta.get("name", "")) == "BigJsonMap", "Fast JSON meta must parse map name")
	assert(str(fast_meta.get("creator", "")) == "LegacyAuthor", "Fast JSON meta must parse creator")
	assert(str(fast_meta.get("map_type", "")) == "duel", "Fast JSON meta must parse map_type")
	assert(int(fast_meta.get("count", 0)) == 350, "Fast JSON meta must count 350 objects, got %d" % int(fast_meta.get("count", 0)))
	assert(not str(fast_meta.get("content_sha", "")).is_empty(), "Fast JSON meta must compute fallback content_sha")
	assert(not str(fast_meta.get("author_id", "")).is_empty(), "Fast JSON meta must compute fallback author_id")
	if FileAccess.file_exists(big_json_p): DirAccess.remove_absolute(ProjectSettings.globalize_path(big_json_p))

	print("✓ All Workshop Custom Preview tests PASSED successfully!")
	ws.queue_free()
	quit(0)
