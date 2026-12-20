extends SceneTree

# ==============================================================================
# test_editor_scripts_compile.gd: Проверка компиляции всей цепочки редактора карт
# ==============================================================================

const EDITOR_SCRIPTS := [
	"res://scripts/maps/editor/editor_base.gd",
	"res://scripts/maps/editor/editor_sel.gd",
	"res://scripts/maps/editor/editor_layers.gd",
	"res://scripts/maps/editor/editor_tpl.gd",
	"res://scripts/maps/editor/editor_ui_misc.gd",
	"res://scripts/maps/editor/editor_giz.gd",
	"res://scripts/maps/editor/editor_xf.gd",
	"res://scripts/maps/editor/editor_ui_build.gd",
	"res://scripts/maps/map_editor.gd",
]

func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	quit(1)

func _init() -> void:
	print("\n" + "=".repeat(50))
	print("   TESTING EDITOR SCRIPTS COMPILATION")
	print("=".repeat(50))

	for path in EDITOR_SCRIPTS:
		var res := ResourceLoader.load(path, "GDScript", ResourceLoader.CACHE_MODE_IGNORE)
		if res == null or not (res is GDScript):
			_fail("Failed to load GDScript: " + path)
			return
		var scr := res as GDScript
		if not scr.can_instantiate():
			_fail("Script failed compilation (can_instantiate == false): " + path)
			return
		print("  ✅ OK: %s" % path)

	print("✅ ALL %d EDITOR SCRIPTS COMPILED CLEANLY!" % EDITOR_SCRIPTS.size())
	quit(0)
