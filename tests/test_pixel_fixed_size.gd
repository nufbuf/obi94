extends SceneTree

const GameRules = preload("res://autoload/game_rules.gd")
const PixelPainter = preload("res://scripts/maps/pixel_painter.gd")
const PixelMeshUnwrap = preload("res://scripts/maps/painter/pixel_mesh_unwrap.gd")

func _init() -> void:
	print("\n============================================================")
	print("   TESTING FIXED PIXEL SIZE & MOSAIC TILING CONSTANTS")
	print("============================================================")

	# 1. GameRules constants
	print("\n--- Test 1: GameRules Pixel Constants ---")
	var expected_px_size: float = GameRules.DRONE_DIAMETER / 10.0
	assert(is_equal_approx(GameRules.PIXEL_SIZE, expected_px_size), "PIXEL_SIZE must be DRONE_DIAMETER / 10.0 (0.035 m)")
	assert(is_equal_approx(GameRules.PIXEL_SIZE, 0.035), "PIXEL_SIZE must be 0.035 m (3.5 cm)")
	assert(is_equal_approx(GameRules.PIXEL_DENSITY, 1.0 / 0.035), "PIXEL_DENSITY must be 1.0 / PIXEL_SIZE (~28.57 px/m)")
	print("✅ Test 1 PASS: Fixed pixel size is 0.035 m (3.5 cm, 1/10 drone diameter)")

	# 2. PixelMeshUnwrap density
	print("\n--- Test 2: PixelMeshUnwrap density matches GameRules ---")
	var layout = PixelMeshUnwrap.calc_uniform_box_layout(Vector3(1.0, 1.0, 1.0))
	assert(is_equal_approx(layout["density"], GameRules.PIXEL_DENSITY), "Mesh layout density must match GameRules.PIXEL_DENSITY")
	# 1 meter should have round(1.0 * 28.5714) = 29 pixels
	assert(layout["rects"][0].size.x == 29, "1 meter face should have 29 pixels at 0.035 m/px")
	print("✅ Test 2 PASS: Object box unwrap correctly uses 0.035 m pixel size")

	# 3. PixelPainter overlay base size
	print("\n--- Test 3: PixelPainter overlay base size based on pixel size ---")
	var pp = PixelPainter.new()
	var test_im := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	pp._start_overlay(test_im, 16, 16, "pattern_16x16.png")

	# A 16x16 image must have natural 3D dimensions of 16 * 0.035 = 0.56 m
	var expected_w: float = 16.0 * GameRules.PIXEL_SIZE
	var expected_h: float = 16.0 * GameRules.PIXEL_SIZE
	assert(is_equal_approx(pp._overlay_base_size.x, expected_w), "Overlay width must be 16 * PIXEL_SIZE (0.56 m), got %f" % pp._overlay_base_size.x)
	assert(is_equal_approx(pp._overlay_base_size.y, expected_h), "Overlay height must be 16 * PIXEL_SIZE (0.56 m), got %f" % pp._overlay_base_size.y)
	print("✅ Test 3 PASS: 16x16 overlay base size is exactly 0.56 m (0.035 m per pixel)")

	# 4. Mosaic tiling maintains 1:1 pixel size
	print("\n--- Test 4: Mosaic tiling uses fixed pixel dimensions ---")
	pp._toggle_overlay_tile()
	assert(pp._overlay_tile == true, "Mosaic tiling must be active")
	var eff_w: float = pp._overlay_base_size.x * pp._overlay_scale_all * pp._overlay_scale_x
	var pixel_size_in_tile: float = eff_w / float(test_im.get_width())
	assert(is_equal_approx(pixel_size_in_tile, GameRules.PIXEL_SIZE), "Mosaic pixel size must remain exactly 0.035 m (3.5 cm)")
	print("✅ Test 4 PASS: Mosaic tiling preserves fixed pixel size 3.5 cm")

	pp.queue_free()
	print("\n============================================================")
	print("   ALL FIXED PIXEL SIZE TESTS PASSED SUCCESSFULLY!")
	print("============================================================\n")
	quit(0)
