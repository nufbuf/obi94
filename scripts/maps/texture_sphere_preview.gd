class_name TextureSpherePreview
extends RefCounted

const TextureLib = preload("res://scripts/maps/texture_lib.gd")

const PREVIEW_DIR := "user://textures_preview"
const PREVIEW_SIZE := 128
const SOFTWARE_SIZE := 64
const CACHE_VER := 1

static var _mem_cache: Dictionary = {}
static var _vp: SubViewport = null
static var _mesh_inst: MeshInstance3D = null
static var _queue: Array = []
static var _pending_cbs: Dictionary = {}
static var _busy: bool = false


static func cache_key_for(rec: Dictionary) -> String:
	var sha: String = str(rec.get("content_sha", "")).strip_edges().to_lower()
	if sha.is_empty():
		var b := TextureLib.extract_bytes(rec)
		if not b.is_empty():
			sha = TextureLib.ObiContainer.hash_bytes(b).to_lower()
	if sha.is_empty():
		sha = str(rec.get("id", "unknown")).strip_edges().to_lower()
	return "%s_v%d" % [sha.substr(0, 16), CACHE_VER]


static func _disk_path(cache_key: String) -> String:
	return PREVIEW_DIR.path_join(cache_key + ".png")


static func _save_disk_png(cache_key: String, img: Image) -> void:
	if img == null or img.is_empty() or cache_key.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(PREVIEW_DIR))
	img.save_png(_disk_path(cache_key))


static func get_cached(rec: Dictionary) -> ImageTexture:
	if rec.is_empty():
		return null
	var ckey := cache_key_for(rec)
	if _mem_cache.has(ckey):
		var c = _mem_cache[ckey]
		if c is ImageTexture and is_instance_valid(c):
			return c as ImageTexture
	var dp := _disk_path(ckey)
	if FileAccess.file_exists(dp):
		var img := Image.load_from_file(dp)
		if img != null and not img.is_empty():
			var tex := ImageTexture.create_from_image(img)
			if tex != null:
				_mem_cache[ckey] = tex
				return tex
	return null


static func render_sphere_software(rec: Dictionary, out_size: int = SOFTWARE_SIZE) -> ImageTexture:
	var ckey := cache_key_for(rec)
	var cached := get_cached(rec)
	if cached != null:
		return cached
	var src_img := TextureLib.decode_image(rec)
	if src_img == null or src_img.is_empty():
		return null
	if src_img.get_width() > 128 or src_img.get_height() > 128:
		src_img.resize(128, 128, Image.INTERPOLATE_BILINEAR)
	if src_img.get_format() != Image.FORMAT_RGBA8:
		src_img.convert(Image.FORMAT_RGBA8)

	var sw: int = src_img.get_width()
	var sh: int = src_img.get_height()
	var sdata: PackedByteArray = src_img.get_data()
	var sz: int = clampi(out_size, 32, PREVIEW_SIZE)
	var out_bytes := PackedByteArray()
	out_bytes.resize(sz * sz * 4)

	var l_main := Vector3(0.55, 0.65, 0.52).normalized()
	var l_rim := Vector3(-0.65, 0.25, -0.71).normalized()
	var view_dir := Vector3(0.0, 0.0, 1.0)
	var half_vec := (l_main + view_dir).normalized()
	var half_f := float(sz) * 0.5
	var inv_rad := 1.0 / maxf(half_f - 2.0, 1.0)

	for py in range(sz):
		var ny: float = -(float(py) + 0.5 - half_f) * inv_rad
		for px in range(sz):
			var nx: float = (float(px) + 0.5 - half_f) * inv_rad
			var r2: float = nx * nx + ny * ny
			var dst_off: int = (py * sz + px) * 4
			if r2 > 1.0:
				out_bytes[dst_off] = 0
				out_bytes[dst_off + 1] = 0
				out_bytes[dst_off + 2] = 0
				out_bytes[dst_off + 3] = 0
				continue
			var r: float = sqrt(r2)
			var nz: float = sqrt(maxf(0.0, 1.0 - r2))
			var nrm := Vector3(nx, ny, nz)
			var u: float = fposmod(atan2(nx, nz) / TAU + 0.5, 1.0)
			var v: float = clampf(acos(clampf(ny, -1.0, 1.0)) / PI, 0.0, 0.9999)
			var tx: int = clampi(int(u * float(sw)), 0, sw - 1)
			var ty: int = clampi(int(v * float(sh)), 0, sh - 1)
			var src_off: int = (ty * sw + tx) * 4
			var cr: float = float(sdata[src_off]) / 255.0
			var cg: float = float(sdata[src_off + 1]) / 255.0
			var cb: float = float(sdata[src_off + 2]) / 255.0

			var ndl: float = maxf(nrm.dot(l_main), 0.0)
			var rim: float = maxf(nrm.dot(l_rim), 0.0) * 0.25
			var spec: float = pow(maxf(nrm.dot(half_vec), 0.0), 28.0) * 0.35
			var lit_r: float = clampf(cr * (0.28 + ndl * 0.85) + cr * rim * 0.7 + spec, 0.0, 1.0)
			var lit_g: float = clampf(cg * (0.29 + ndl * 0.85) + cg * rim * 0.8 + spec, 0.0, 1.0)
			var lit_b: float = clampf(cb * (0.32 + ndl * 0.82) + cb * rim * 1.0 + spec, 0.0, 1.0)
			var edge_a: float = clampf((1.0 - r) * (half_f * 0.7), 0.0, 1.0)
			out_bytes[dst_off] = roundi(lit_r * 255.0)
			out_bytes[dst_off + 1] = roundi(lit_g * 255.0)
			out_bytes[dst_off + 2] = roundi(lit_b * 255.0)
			out_bytes[dst_off + 3] = roundi(edge_a * 255.0)

	var out_img := Image.create_from_data(sz, sz, false, Image.FORMAT_RGBA8, out_bytes)
	_save_disk_png(ckey, out_img)
	var tex := ImageTexture.create_from_image(out_img)
	if tex != null:
		_mem_cache[ckey] = tex
	return tex


static func _ensure_viewport(host: Node) -> bool:
	if is_instance_valid(_vp) and is_instance_valid(_mesh_inst):
		return true
	if host == null or not host.is_inside_tree():
		return false
	var vp := SubViewport.new()
	vp.size = Vector2i(PREVIEW_SIZE, PREVIEW_SIZE)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	vp.physics_object_picking = false
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	host.add_child(vp)

	var env := Environment.new()
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.36, 0.44)
	env.ambient_light_energy = 0.65
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)

	var key_light := DirectionalLight3D.new()
	key_light.rotation_degrees = Vector3(-38.0, 35.0, 0.0)
	key_light.light_energy = 1.6
	key_light.light_color = Color(1.0, 0.98, 0.94)
	vp.add_child(key_light)

	var rim_light := DirectionalLight3D.new()
	rim_light.rotation_degrees = Vector3(20.0, -145.0, 0.0)
	rim_light.light_energy = 0.55
	rim_light.light_color = Color(0.75, 0.88, 1.0)
	vp.add_child(rim_light)

	var cam := Camera3D.new()
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.fov = 30.0
	cam.position = Vector3(0.0, 0.0, 2.35)
	vp.add_child(cam)

	var mi := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.55
	sp.height = 1.1
	sp.radial_segments = 48
	sp.rings = 24
	mi.mesh = sp
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	vp.add_child(mi)

	_vp = vp
	_mesh_inst = mi
	return true


static func request_preview(host: Node, rec: Dictionary, callback: Callable) -> void:
	if rec.is_empty():
		return
	var cached := get_cached(rec)
	if cached != null:
		if callback.is_valid():
			callback.call(cached)
		return
	if DisplayServer.get_name() == "headless" or host == null or not host.is_inside_tree():
		var sw_tex := render_sphere_software(rec)
		if sw_tex != null and callback.is_valid():
			callback.call(sw_tex)
		return
	var ckey := cache_key_for(rec)
	if _pending_cbs.has(ckey):
		if callback.is_valid():
			(_pending_cbs[ckey] as Array).append(callback)
		return
	var cb_list: Array = []
	if callback.is_valid():
		cb_list.append(callback)
	_pending_cbs[ckey] = cb_list
	_queue.append({"key": ckey, "rec": rec})
	if not _busy:
		_pump_queue(host)


static func _pump_queue(host: Node) -> void:
	if _busy:
		return
	_busy = true
	while not _queue.is_empty():
		if not is_instance_valid(host) or not host.is_inside_tree():
			break
		var item: Dictionary = _queue.pop_front()
		var ckey: String = str(item["key"])
		var rec: Dictionary = item["rec"]
		var tex: ImageTexture = get_cached(rec)
		if tex == null and _ensure_viewport(host):
			var img_tex := TextureLib.get_image_texture_from_rec(rec)
			if img_tex != null and is_instance_valid(_mesh_inst) and is_instance_valid(_vp):
				_mesh_inst.material_override = TextureLib.create_sphere_preview_material(img_tex)
				_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
				var tree := host.get_tree()
				if tree != null:
					await tree.process_frame
					if is_instance_valid(host) and host.is_inside_tree():
						await RenderingServer.frame_post_draw
				if is_instance_valid(_vp) and _vp.get_texture() != null:
					var cap := _vp.get_texture().get_image()
					if cap != null and not cap.is_empty():
						_save_disk_png(ckey, cap)
						tex = ImageTexture.create_from_image(cap)
						if tex != null:
							_mem_cache[ckey] = tex
		if tex == null:
			tex = render_sphere_software(rec)
		var cbs = _pending_cbs.get(ckey, [])
		_pending_cbs.erase(ckey)
		if cbs is Array:
			for cb in (cbs as Array):
				if cb is Callable and (cb as Callable).is_valid() and tex != null:
					(cb as Callable).call(tex)
	_busy = false


static func invalidate(rec_or_sha: Variant) -> void:
	var ckey := ""
	if rec_or_sha is Dictionary:
		ckey = cache_key_for(rec_or_sha as Dictionary)
	elif rec_or_sha is String:
		var s: String = (rec_or_sha as String).strip_edges().to_lower()
		if not s.is_empty():
			ckey = "%s_v%d" % [s.substr(0, 16), CACHE_VER]
	if ckey.is_empty():
		return
	_mem_cache.erase(ckey)
	var dp := _disk_path(ckey)
	if FileAccess.file_exists(dp):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(dp))


static func cleanup() -> void:
	_queue.clear()
	_pending_cbs.clear()
	_busy = false
	if is_instance_valid(_vp):
		_vp.queue_free()
	_vp = null
	_mesh_inst = null


static func clear_mem_cache() -> void:
	_mem_cache.clear()
