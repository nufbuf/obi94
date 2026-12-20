class_name I18n
extends RefCounted
## Утилита локализации (EN по умолчанию + RU через модульные .po файлы).

const DEFAULT_LOCALE: String = "en"
const SUPPORTED_LOCALES: PackedStringArray = ["en", "ru"]
const RU_PO_FILES: PackedStringArray = [
	"res://translations/ru/ru_core.po",
	"res://translations/ru/ru_menu.po",
	"res://translations/ru/ru_settings.po",
	"res://translations/ru/ru_net.po",
	"res://translations/ru/ru_gameplay.po",
	"res://translations/ru/ru_workshop.po",
	"res://translations/ru/ru_editor.po",
	"res://translations/ru/ru_painter.po",
]

static var _loaded: bool = false


static func normalize_locale(raw: String) -> String:
	var code: String = raw.strip_edges().to_lower()
	if code == "ru" or code.begins_with("ru_") or code.begins_with("ru-"):
		return "ru"
	return DEFAULT_LOCALE


static func load_translations(force: bool = false) -> void:
	if _loaded and not force:
		return
	for p: String in RU_PO_FILES:
		if not ResourceLoader.exists(p):
			continue
		var res: Resource = ResourceLoader.load(p)
		if res is Translation:
			var tr_res: Translation = res as Translation
			if tr_res.locale.is_empty():
				tr_res.locale = "ru"
			TranslationServer.add_translation(tr_res)
	_loaded = true


static func apply_locale(raw_locale: String) -> String:
	load_translations()
	var norm: String = normalize_locale(raw_locale)
	TranslationServer.set_locale(norm)
	return norm


static func t(msg: String, ctx: StringName = &"") -> String:
	return TranslationServer.translate(msg, ctx)
