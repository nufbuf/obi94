class_name UIIcons
extends RefCounted

## Единый реестр встроенных SVG-иконок в стиле Acid Volt (без системных эмодзи ОС).

const ICONS_DIR: String = "res://ui/icons/"
const I18nScript = preload("res://scripts/core/i18n.gd")

static var _cache: Dictionary = {}
static var _mode_badge_cache: Dictionary = {}

const EMOJI_TO_ICON: Dictionary = {
	"⚽": "ball",
	"🏆": "trophy",
	"🏁": "flag_finish",
	"🎯": "target",
	"💀": "skull",
	"🔥": "fire",
	"🤝": "handshake",
	"👑": "crown",
	"🛡": "shield",
	"⚔": "sword",
	"🏃": "runner",
	"💥": "explosion",
	"🔵": "dot_blue",
	"🔹": "dot_blue",
	"🟠": "dot_orange",
	"🟢": "dot_green",
	"🔴": "dot_red",
	"🟡": "dot_yellow",
	"⚪": "dot_gray",
	"🟦": "square_blue",
	"🟧": "square_orange",
	"🛸": "drone",
	"⚡": "bolt",
	"🚀": "rocket",
	"🎮": "gamepad",
	"🕹": "gamepad",
	"⌨": "keyboard",
	"📊": "chart",
	"📈": "chart",
	"⚙": "settings",
	"🛠": "tools",
	"⚖": "balance",
	"✨": "sparkles",
	"🎉": "sparkles",
	"☕": "coffee",
	"🏎": "racecar",
	"🎬": "clapper",
	"🪶": "feather",
	"🤫": "mute",
	"🪖": "helmet",
	"☯": "yin_yang",
	"⚠": "warning",
	"ℹ": "info",
	"❓": "question",
	"✅": "check",
	"☑": "check",
	"✓": "check",
	"✔": "check",
	"❌": "close",
	"✕": "close",
	"✖": "close",
	"🗑": "trash",
	"♻": "recycle",
	"📁": "folder",
	"📂": "folder",
	"📋": "clipboard",
	"💾": "save",
	"🔄": "refresh",
	"↻": "refresh",
	"⏳": "hourglass",
	"⏱": "timer",
	"🚪": "door",
	"🔒": "lock",
	"🔑": "key",
	"🔍": "search",
	"➕": "plus",
	"✏": "edit",
	"✎": "edit",
	"📥": "download",
	"⬇": "download",
	"🔗": "link",
	"🖧": "network",
	"🗺": "globe",
	"🎟": "ticket",
	"🏠": "home",
	"📖": "book",
	"👁": "eye",
	"📷": "camera",
	"🎥": "camera",
	"⏸": "pause",
	"⏹": "stop",
	"▶": "play",
	"🤖": "bot",
	"👤": "user",
	"👥": "users",
	"💡": "bulb",
	"🎨": "palette",
	"📦": "box",
	"📏": "ruler",
	"📐": "ruler",
	"🐌": "snail",
	"✂": "scissors",
	"⭐": "star",
	"🌟": "star",
	"🖼": "image",
	"🖌": "brush",
	"🧹": "eraser",
	"💧": "drop",
	"🧱": "brick",
	"↶": "undo",
	"↷": "redo",
	"⇄": "flip_h",
	"⇅": "flip_v",
	"▦": "grid",
	"⭕": "circle_outline",
	"⬤": "circle_filled",
	"●": "circle_filled",
	"🔲": "square_outline",
	"⬛": "square_filled",
	"◆": "diamond",
	"🔺": "triangle_up",
	"━": "line",
	"∅": "empty_set",
}


static func get_icon_path(icon_name: String) -> String:
	var resolved: String = EMOJI_TO_ICON.get(icon_name, icon_name)
	return ICONS_DIR + resolved + ".svg"


static func get_icon(icon_name: String) -> Texture2D:
	var resolved: String = EMOJI_TO_ICON.get(icon_name, icon_name)
	if _cache.has(resolved):
		return _cache[resolved] as Texture2D
	var path: String = ICONS_DIR + resolved + ".svg"
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	if tex == null and FileAccess.file_exists(path):
		var svg_str: String = FileAccess.get_file_as_string(path)
		if not svg_str.is_empty():
			var img := Image.new()
			if img.load_svg_from_string(svg_str, 2.0) == OK and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	if tex == null:
		push_warning("[UIIcons] Icon not found: " + path)
		return null
	_cache[resolved] = tex
	return tex


static func bbcode(icon_name: String, size_px: int = 16, color_hex: String = "") -> String:
	var path: String = get_icon_path(icon_name)
	if color_hex.is_empty():
		return "[img=%dx%d]%s[/img]" % [size_px, size_px, path]
	return "[img=%dx%d color=%s]%s[/img]" % [size_px, size_px, color_hex, path]


static func set_button_icon(btn: Button, icon_name: String, max_width: int = 18) -> void:
	if not is_instance_valid(btn):
		return
	var tex: Texture2D = get_icon(icon_name)
	if tex == null:
		return
	btn.icon = tex
	btn.expand_icon = true
	btn.add_theme_constant_override("icon_max_width", max_width)


static func make_icon_rect(icon_name: String, size_px: int = 18, tint: Color = Color.WHITE) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = get_icon(icon_name)
	tr.custom_minimum_size = Vector2(size_px, size_px)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.modulate = tint
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func make_sprite_3d(icon_name: String, pixel_size_val: float = 0.015, tint: Color = Color.WHITE, no_depth: bool = true, render_prio: int = 15, fixed_sz: bool = false) -> Sprite3D:
	var sp := Sprite3D.new()
	sp.texture = get_icon(icon_name)
	sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sp.no_depth_test = no_depth
	sp.render_priority = render_prio
	sp.fixed_size = fixed_sz
	sp.pixel_size = pixel_size_val
	sp.modulate = tint
	sp.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	return sp


## Чёткая векторная иконка режима для компактных плиток (Футбол / Дуэль / Заморозка).
static func get_mode_badge_texture(is_duel: bool) -> Texture2D:
	return get_map_mode_badge_texture("duel" if is_duel else "football")


static func get_map_mode_badge_texture(map_type: String) -> Texture2D:
	var key := "freeze" if map_type == "freeze" else ("duel" if map_type == "duel" else ("free_flight" if map_type == "free_flight" else "football"))
	if key == "free_flight":
		return get_free_flight_mode_icon()
	if _mode_badge_cache.has(key):
		return _mode_badge_cache[key] as Texture2D
	var svg := ""
	if key == "freeze":
		# Чёткая геометричная ледяная снежинка (голубой неон + белые кристаллы)
		svg = '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 24 24" fill="none" stroke-linecap="round" stroke-linejoin="round">' \
			+ '<path d="M12 2.5V21.5M3.8 7.2L20.2 16.8M20.2 7.2L3.8 16.8" stroke="#42D9FF" stroke-width="2.1"/>' \
			+ '<path d="M9.6 4.8L12 7.2L14.4 4.8M9.6 19.2L12 16.8L14.4 19.2" stroke="#FFFFFF" stroke-width="1.6"/>' \
			+ '<path d="M4.6 10.2L7.8 9.5L7.1 6.2M19.4 13.8L16.2 14.5L16.9 17.8" stroke="#FFFFFF" stroke-width="1.6"/>' \
			+ '<path d="M16.9 6.2L16.2 9.5L19.4 10.2M7.1 17.8L7.8 14.5L4.6 13.8" stroke="#FFFFFF" stroke-width="1.6"/>' \
			+ '<polygon points="12,9.2 14.5,10.6 14.5,13.4 12,14.8 9.5,13.4 9.5,10.6" fill="#42D9FF" fill-opacity="0.32" stroke="#FFFFFF" stroke-width="1.4"/>' \
			+ '</svg>'
	elif key == "duel":
		# Два скрещённых клинка в стиле Acid Volt (оранжевый + белые акценты)
		svg = '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 24 24" fill="none" stroke-linecap="square" stroke-linejoin="miter">' \
			+ '<path d="M5 19L18 6L19.5 4.5L17 4.5L4 17.5Z" fill="#FF9F1C" stroke="#FF9F1C" stroke-width="0.6"/>' \
			+ '<path d="M19 19L6 6L4.5 4.5L7 4.5L20 17.5Z" fill="#FFE0A3" stroke="#FFE0A3" stroke-width="0.6"/>' \
			+ '<path d="M4.5 14.5L9.5 19.5M19.5 14.5L14.5 19.5" stroke="#FFFFFF" stroke-width="2.1"/>' \
			+ '<path d="M3.5 20.5L6.5 17.5M20.5 20.5L17.5 17.5" stroke="#FF9F1C" stroke-width="2.4"/>' \
			+ '</svg>'
	else:
		# Чёткий геометричный футбольный мяч (белый контур + лаймовый центр)
		svg = '<svg xmlns="http://www.w3.org/2000/svg" width="32" height="32" viewBox="0 0 24 24" fill="none" stroke-linecap="round" stroke-linejoin="round">' \
			+ '<circle cx="12" cy="12" r="9.5" stroke="#D4FF00" stroke-width="2.1"/>' \
			+ '<polygon points="12,7.2 16.4,10.4 14.7,15.5 9.3,15.5 7.6,10.4" fill="#FFFFFF" stroke="#FFFFFF" stroke-width="0.6"/>' \
			+ '<path d="M12 2.8V7.2M20.8 9.2L16.4 10.4M17.6 19.6L14.7 15.5M6.4 19.6L9.3 15.5M3.2 9.2L7.6 10.4" stroke="#D4FF00" stroke-width="1.8"/>' \
			+ '</svg>'
	var img := Image.new()
	var err := img.load_svg_from_string(svg, 2.0)
	if err != OK or img.is_empty():
		var fb := get_icon("sword" if key == "duel" else "ball")
		_mode_badge_cache[key] = fb
		return fb
	var tex := ImageTexture.create_from_image(img)
	_mode_badge_cache[key] = tex
	return tex


## Чёткая высококонтрастная SVG-иконка 128x128 для карточки режима «Свободный полёт».
static func get_free_flight_mode_icon() -> Texture2D:
	var key := "free_flight_mode_v2"
	if _mode_badge_cache.has(key):
		return _mode_badge_cache[key] as Texture2D
	var svg: String = '<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 64 64" fill="none" stroke-linecap="round" stroke-linejoin="round">' \
		+ '<path d="M8 46C20 35 44 35 56 46" stroke="#42D9FF" stroke-width="2.4" stroke-opacity="0.85"/>' \
		+ '<path d="M12 52C24 44 40 44 52 52" stroke="#C8FF1A" stroke-width="1.8" stroke-opacity="0.55"/>' \
		+ '<path d="M16 34C22 25 27 21 32 19" stroke="#42D9FF" stroke-width="1.8" stroke-dasharray="3 3" stroke-opacity="0.75"/>' \
		+ '<g transform="translate(32 25) rotate(-14)">' \
		+ '<path d="M-15 -10L-5 -3L0 -6L5 -3L15 -10" stroke="#C8FF1A" stroke-width="3.0"/>' \
		+ '<path d="M-15 10L-5 3L0 6L5 3L15 10" stroke="#C8FF1A" stroke-width="3.0"/>' \
		+ '<polygon points="0,-7 5,0 0,7 -5,0" fill="#C8FF1A" stroke="#F7F7F2" stroke-width="1.6"/>' \
		+ '<ellipse cx="-15" cy="-10" rx="6.5" ry="2.4" fill="#42D9FF" fill-opacity="0.28" stroke="#F7F7F2" stroke-width="1.8"/>' \
		+ '<ellipse cx="15" cy="-10" rx="6.5" ry="2.4" fill="#42D9FF" fill-opacity="0.28" stroke="#F7F7F2" stroke-width="1.8"/>' \
		+ '<ellipse cx="-15" cy="10" rx="6.5" ry="2.4" fill="#42D9FF" fill-opacity="0.28" stroke="#F7F7F2" stroke-width="1.8"/>' \
		+ '<ellipse cx="15" cy="10" rx="6.5" ry="2.4" fill="#42D9FF" fill-opacity="0.28" stroke="#F7F7F2" stroke-width="1.8"/>' \
		+ '</g>' \
		+ '</svg>'
	var img := Image.new()
	var err := img.load_svg_from_string(svg, 2.0)
	if err != OK or img.is_empty():
		var fb := get_icon("globe")
		_mode_badge_cache[key] = fb
		return fb
	var fb_tex := ImageTexture.create_from_image(img)
	_mode_badge_cache[key] = fb_tex
	return fb_tex


## Заполняет OptionButton списком карт, сгруппированным по режимам с иконками и разделителями.
static func populate_map_option_button(
	opt: OptionButton,
	maps: Array,
	map_paths_out: Array[String],
	prev_path: String = "",
	include_builtin: bool = false,
	builtin_path: String = "",
	builtin_label: String = "Standard Arena (Classic)",
	allowed_types: Array = [],
	show_creator: bool = false
) -> void:
	if opt == null:
		return
	opt.clear()
	map_paths_out.clear()

	if include_builtin:
		opt.add_icon_item(get_map_mode_badge_texture("football"), I18nScript.t(builtin_label))
		map_paths_out.append(builtin_path)

	var groups := {
		"freeze": [],
		"duel": [],
		"football": [],
		"free_flight": [],
	}
	for m in maps:
		if not (m is Dictionary):
			continue
		var raw_mt := str(m.get("map_type", "football")).strip_edges().to_lower()
		var mt := "freeze" if raw_mt == "freeze" else ("duel" if raw_mt == "duel" else ("free_flight" if raw_mt == "free_flight" else "football"))
		if not allowed_types.is_empty() and not allowed_types.has(mt):
			continue
		(groups[mt] as Array).append(m)

	var order := [
		["freeze", I18nScript.t("FREEZE TAG")],
		["duel", I18nScript.t("DUEL")],
		["football", I18nScript.t("FOOTBALL")],
		["free_flight", I18nScript.t("FREE FLIGHT")],
	]
	for g_def in order:
		var g_key: String = str(g_def[0])
		var g_title: String = str(g_def[1])
		var arr: Array = groups[g_key]
		if arr.is_empty():
			continue
		opt.add_separator("── %s ──" % g_title)
		map_paths_out.append("__SEP__")
		var icon_tex: Texture2D = get_map_mode_badge_texture(g_key)
		for m in arr:
			var nm := str(m.get("name", I18nScript.t("Untitled")))
			var cr := str(m.get("creator", ""))
			var label := ("%s (%s)" % [nm, cr]) if (show_creator and not cr.is_empty()) else nm
			opt.add_icon_item(icon_tex, label)
			map_paths_out.append(str(m.get("path", "")))

	var popup: PopupMenu = opt.get_popup()
	if popup != null:
		for i in range(popup.item_count):
			if not popup.is_item_separator(i):
				popup.set_item_icon_max_width(i, 18)

	var sel_idx: int = -1
	if not prev_path.is_empty():
		var fi := map_paths_out.find(prev_path)
		if fi >= 0 and map_paths_out[fi] != "__SEP__":
			sel_idx = fi
	if sel_idx < 0:
		for i in range(map_paths_out.size()):
			if map_paths_out[i] != "__SEP__":
				sel_idx = i
				break
	if sel_idx >= 0:
		opt.select(sel_idx)

