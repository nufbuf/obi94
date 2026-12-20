extends SceneTree

# ==============================================================================
# test_stage5_avatar_crop.gd: Проверка Этапа 5 — интерактивное кадрирование
# аватарок (AvatarService crop math & bounds, AvatarCropDialog pan/zoom/reset/
# cancel/apply и интеграция с AvatarSettingsPanel).
# ==============================================================================

const AvatarServiceScript := preload("res://scripts/core/avatar_service.gd")
const AvatarCropDialogScript := preload("res://scripts/ui/avatar_crop_dialog.gd")
const AvatarSettingsPanelScript := preload("res://scripts/ui/avatar_settings_panel.gd")
const SettingsServiceScript := preload("res://scripts/autoload/settings_service.gd")

const TMP_STRIPE_PNG: String = "user://tmp_stage5_stripes.png"
const TMP_QUAD_PNG: String = "user://tmp_stage5_quads.png"
const TMP_SMALL_PNG: String = "user://tmp_stage5_small.png"
const TMP_OUT_WEBP: String = "user://tmp_stage5_out.webp"

var _cleanup_nodes: Array[Node] = []
var _had_real_local_avatar: bool = false
var _real_local_avatar_backup: PackedByteArray = PackedByteArray()


func _backup_real_local_avatar() -> void:
	if FileAccess.file_exists(AvatarServiceScript.LOCAL_AVATAR_PATH):
		var fa := FileAccess.open(AvatarServiceScript.LOCAL_AVATAR_PATH, FileAccess.READ)
		if fa != null:
			_had_real_local_avatar = true
			_real_local_avatar_backup = fa.get_buffer(fa.get_length())
			fa.close()


func _restore_real_local_avatar() -> void:
	if _had_real_local_avatar and not _real_local_avatar_backup.is_empty():
		var fa := FileAccess.open(AvatarServiceScript.LOCAL_AVATAR_PATH, FileAccess.WRITE)
		if fa != null:
			fa.store_buffer(_real_local_avatar_backup)
			fa.close()
	else:
		AvatarServiceScript.clear_local_avatar(AvatarServiceScript.LOCAL_AVATAR_PATH)
	AvatarServiceScript._local_loaded = false
	AvatarServiceScript.ensure_local_loaded()


func _cleanup_all() -> void:
	for n in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_cleanup_nodes.clear()
	for p: String in [TMP_STRIPE_PNG, TMP_QUAD_PNG, TMP_SMALL_PNG, TMP_OUT_WEBP]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	_restore_real_local_avatar()


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup_all()
	quit(1)


func _make_three_stripe_image() -> Image:
	# 300x100: [0..99]=RED, [100..199]=GREEN, [200..299]=BLUE
	var img := Image.create(300, 100, false, Image.FORMAT_RGBA8)
	for y: int in range(100):
		for x: int in range(300):
			if x < 100:
				img.set_pixel(x, y, Color(0.95, 0.10, 0.10, 1.0))
			elif x < 200:
				img.set_pixel(x, y, Color(0.10, 0.92, 0.18, 1.0))
			else:
				img.set_pixel(x, y, Color(0.10, 0.25, 0.96, 1.0))
	return img


func _make_quad_image() -> Image:
	# 256x256: TL=RED, TR=GREEN, BL=BLUE, BR=YELLOW
	var img := Image.create(256, 256, false, Image.FORMAT_RGBA8)
	for y: int in range(256):
		for x: int in range(256):
			var c: Color
			if y < 128 and x < 128:
				c = Color(0.95, 0.10, 0.10, 1.0)
			elif y < 128 and x >= 128:
				c = Color(0.10, 0.92, 0.18, 1.0)
			elif y >= 128 and x < 128:
				c = Color(0.10, 0.25, 0.96, 1.0)
			else:
				c = Color(0.96, 0.92, 0.10, 1.0)
			img.set_pixel(x, y, c)
	return img


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	await process_frame
	_backup_real_local_avatar()
	print("\n" + "=".repeat(58))
	print("   TESTING STAGE 5: INTERACTIVE AVATAR CROP (PAN & ZOOM)")
	print("=".repeat(58))

	# --------------------------------------------------------------------------
	# 1. Математика compute_crop_rect и clamp_crop_center_uv
	# --------------------------------------------------------------------------
	var r_center: Rect2i = AvatarServiceScript.compute_crop_rect(Vector2i(400, 200), 1.0, Vector2(0.5, 0.5))
	if r_center != Rect2i(100, 0, 200, 200):
		_fail("Expected center crop Rect2i(100, 0, 200, 200), got %s" % str(r_center))
		return

	var r_clamped_min: Rect2i = AvatarServiceScript.compute_crop_rect(Vector2i(400, 200), 0.2, Vector2(-10.0, -5.0))
	if r_clamped_min != Rect2i(0, 0, 200, 200):
		_fail("Out-of-bounds min clamp failed: %s" % str(r_clamped_min))
		return

	var r_clamped_max: Rect2i = AvatarServiceScript.compute_crop_rect(Vector2i(400, 200), 10.0, Vector2(10.0, 10.0))
	# zoom 10.0 clamps to 4.0 -> side = 200 / 4 = 50 -> max ox = 350, oy = 150
	if r_clamped_max != Rect2i(350, 150, 50, 50):
		_fail("Out-of-bounds max zoom/center clamp failed: %s" % str(r_clamped_max))
		return

	var uv_clamped: Vector2 = AvatarServiceScript.clamp_crop_center_uv(Vector2i(400, 200), 1.0, Vector2(0.0, 1.0))
	# side=200 -> half_u = 100/400 = 0.25, half_v = 100/200 = 0.5
	if not is_equal_approx(uv_clamped.x, 0.25) or not is_equal_approx(uv_clamped.y, 0.5):
		_fail("Expected clamp_crop_center_uv=(0.25, 0.5), got %s" % str(uv_clamped))
		return

	print("✅ Test 1 PASS: Crop rect math & boundary clamping")

	# --------------------------------------------------------------------------
	# 2. Загрузка исходника и точная вырезка пользовательской области
	# --------------------------------------------------------------------------
	var stripes := _make_three_stripe_image()
	stripes.save_png(TMP_STRIPE_PNG)
	var quads := _make_quad_image()
	quads.save_png(TMP_QUAD_PNG)
	var tiny := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	tiny.save_png(TMP_SMALL_PNG)

	if bool(AvatarServiceScript.load_source_image_for_crop(TMP_SMALL_PNG).get("ok", false)):
		_fail("load_source_image_for_crop must reject < 32x32 image")
		return

	var src_stripes_res: Dictionary = AvatarServiceScript.load_source_image_for_crop(TMP_STRIPE_PNG)
	if not bool(src_stripes_res.get("ok", false)):
		_fail("load_source_image_for_crop failed for valid 300x100 PNG")
		return
	var src_stripes_img: Image = src_stripes_res.get("image") as Image

	# По умолчанию (Rect2i()) -> центральная зелёная полоса
	var def_res: Dictionary = AvatarServiceScript.load_and_save_local_avatar(TMP_STRIPE_PNG, TMP_OUT_WEBP)
	if not bool(def_res.get("ok", false)):
		_fail("Default center crop failed")
		return
	var def_px: Color = (def_res["texture"] as ImageTexture).get_image().get_pixel(64, 64)
	if def_px.g < 0.7 or def_px.r > 0.3:
		_fail("Default crop must stay GREEN center, got %s" % str(def_px))
		return

	# Смещение влево -> красная полоса
	var left_res: Dictionary = AvatarServiceScript.save_cropped_local_image(src_stripes_img, Rect2i(0, 0, 100, 100), TMP_OUT_WEBP)
	if not bool(left_res.get("ok", false)):
		_fail("Left crop failed")
		return
	var left_tex: ImageTexture = left_res["texture"] as ImageTexture
	var left_px: Color = left_tex.get_image().get_pixel(64, 64)
	if left_tex.get_width() != 128 or left_tex.get_height() != 128 or left_px.r < 0.7 or left_px.b > 0.3:
		_fail("Left crop must be 128x128 RED, got %dx%d px=%s" % [left_tex.get_width(), left_tex.get_height(), str(left_px)])
		return

	# Проверка защиты границ при передаче кривого Rect2i напрямую в save_cropped_local_image
	var oob_res: Dictionary = AvatarServiceScript.save_cropped_local_image(src_stripes_img, Rect2i(999, -50, 100, 100), TMP_OUT_WEBP)
	if not bool(oob_res.get("ok", false)):
		_fail("Out-of-bounds crop_rect must clamp safely instead of failing")
		return
	var oob_px: Color = (oob_res["texture"] as ImageTexture).get_image().get_pixel(64, 64)
	if oob_px.b < 0.7 or oob_px.r > 0.3:
		_fail("Clamped right-edge crop must be BLUE, got %s" % str(oob_px))
		return

	# Проверка зума 2.0x в правый нижний квадрант (YELLOW)
	var src_quad_res: Dictionary = AvatarServiceScript.load_source_image_for_crop(TMP_QUAD_PNG)
	var src_quad_img: Image = src_quad_res["image"] as Image
	var br_rect: Rect2i = AvatarServiceScript.compute_crop_rect(Vector2i(256, 256), 2.0, Vector2(0.75, 0.75))
	if br_rect != Rect2i(128, 128, 128, 128):
		_fail("Expected bottom-right 2x rect (128,128,128,128), got %s" % str(br_rect))
		return
	var br_res: Dictionary = AvatarServiceScript.save_cropped_local_image(src_quad_img, br_rect, TMP_OUT_WEBP)
	var br_px: Color = (br_res["texture"] as ImageTexture).get_image().get_pixel(64, 64)
	if br_px.r < 0.7 or br_px.g < 0.7 or br_px.b > 0.3:
		_fail("Zoomed bottom-right quadrant must be YELLOW, got %s" % str(br_px))
		return

	print("✅ Test 2 PASS: Accurate cropped output (default center, panned, zoomed & clamped)")

	# --------------------------------------------------------------------------
	# 3. AvatarCropDialog: пан, зум, сброс, отмена и интеграция с AvatarSettingsPanel
	# --------------------------------------------------------------------------
	var ss: Node = root.get_node_or_null("SettingsService")
	if ss == null:
		ss = SettingsServiceScript.new()
		ss.name = "SettingsService"
		root.add_child(ss)
		_cleanup_nodes.append(ss)

	var av_panel := AvatarSettingsPanelScript.new()
	root.add_child(av_panel)
	_cleanup_nodes.append(av_panel)
	await process_frame

	# Сначала проверяем открытие диалога через выбор файла
	av_panel._on_file_selected(TMP_QUAD_PNG)
	await process_frame
	var dlg := av_panel._crop_dialog
	if dlg == null or not dlg.is_dialog_open() or not dlg.is_in_group(AvatarCropDialogScript.GROUP_OPEN):
		_fail("AvatarCropDialog must open and join open group on file select")
		return

	# Проверяем отмену (не должна менять текущую локальную аватарку)
	var hash_before_cancel: String = AvatarServiceScript.get_local_hash()
	var cancelled_flag: Array[bool] = [false]
	dlg.crop_cancelled.connect(func() -> void: cancelled_flag[0] = true)
	dlg.cancel_crop()
	if not cancelled_flag[0] or dlg.is_dialog_open() or dlg.is_in_group(AvatarCropDialogScript.GROUP_OPEN):
		_fail("cancel_crop must emit crop_cancelled, close dialog, and leave open group")
		return
	if AvatarServiceScript.get_local_hash() != hash_before_cancel:
		_fail("Cancelling crop dialog must not modify local avatar")
		return

	# Повторно открываем и тестируем зум + перетаскивание + сброс + применение
	av_panel._on_file_selected(TMP_QUAD_PNG)
	await process_frame
	dlg.zoom_by_factor(2.0) # zoom = 2.0
	if not is_equal_approx(dlg.get_zoom(), 2.0):
		_fail("Expected zoom=2.0 after zoom_by_factor(2.0), got %.2f" % dlg.get_zoom())
		return
	# Сдвигаем картинку влево и вверх (отрицательный relative -> окно смещается вправо-вниз в YELLOW квадрант)
	dlg.pan_by_pixels(Vector2(-5000.0, -5000.0))
	var clamped_rect: Rect2i = dlg.get_crop_rect()
	if clamped_rect != Rect2i(128, 128, 128, 128):
		_fail("Extreme pan must clamp to bottom-right Rect2i(128,128,128,128), got %s" % str(clamped_rect))
		return

	# Сброс вида
	dlg.reset_view()
	if not is_equal_approx(dlg.get_zoom(), 1.0) or dlg.get_crop_rect() != Rect2i(0, 0, 256, 256):
		_fail("reset_view must restore 1.0x centered crop")
		return

	# Теперь выбираем левый верхний RED квадрант (2x, pan +5000,+5000 -> TL) и жмём «Применить»
	dlg.zoom_by_factor(2.0)
	dlg.pan_by_pixels(Vector2(5000.0, 5000.0))
	if dlg.get_crop_rect() != Rect2i(0, 0, 128, 128):
		_fail("Expected top-left crop (0,0,128,128), got %s" % str(dlg.get_crop_rect()))
		return
	dlg.apply_crop()
	if dlg.is_dialog_open() or dlg.is_in_group(AvatarCropDialogScript.GROUP_OPEN):
		_fail("apply_crop must close dialog and leave open group")
		return

	var applied_tex: ImageTexture = AvatarServiceScript.get_local_texture()
	var applied_px: Color = applied_tex.get_image().get_pixel(64, 64)
	if applied_px.r < 0.7 or applied_px.g > 0.3 or applied_px.b > 0.3:
		_fail("Applied top-left crop must save RED avatar, got %s" % str(applied_px))
		return
	var applied_net: PackedByteArray = AvatarServiceScript.get_local_net_bytes()
	if applied_net.is_empty() or applied_net.size() > AvatarServiceScript.NET_MAX_BYTES:
		_fail("Applied avatar net bytes out of 16KB bounds: %d" % applied_net.size())
		return

	print("✅ Test 3 PASS: AvatarCropDialog pan/zoom/reset/cancel/apply & AvatarSettingsPanel integration")

	_cleanup_all()
	print("🎉 ALL STAGE 5 AVATAR CROP TESTS PASSED!")
	quit(0)
