extends SceneTree
## Автотест Этапа 3.1 (P13): архитектура i18n, переключатель языка и живое обновление SettingsScreen.

const I18nScript = preload("res://scripts/core/i18n.gd")
const SettingsServiceScript = preload("res://scripts/autoload/settings_service.gd")
const SettingsScreenScript = preload("res://ui/settings/settings_screen.gd")

const TEST_FILES: Array[String] = [
	"user://test_i18n_stage1_missing.cfg",
	"user://test_i18n_stage1_persist.cfg",
	"user://test_i18n_stage1_v3.cfg",
]

var _cleanup_nodes: Array[Node] = []


func _fail(msg: String) -> void:
	printerr("❌ FAIL: " + msg)
	_cleanup()
	quit(1)


func _check(cond: bool, msg: String) -> bool:
	if not cond:
		_fail(msg)
		return false
	return true


func _cleanup() -> void:
	for n: Node in _cleanup_nodes:
		if n != null and is_instance_valid(n):
			if n.get_parent() != null:
				n.get_parent().remove_child(n)
			n.free()
	_cleanup_nodes.clear()
	for p: String in TEST_FILES:
		var abs_path: String = ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(abs_path):
			DirAccess.remove_absolute(abs_path)
	I18nScript.apply_locale("en")


func _new_ss(cfg_path: String) -> Node:
	var ss: Node = SettingsServiceScript.new()
	ss.save_path = cfg_path
	root.add_child(ss)
	_cleanup_nodes.append(ss)
	return ss


func _find_label_with_text(node: Node, target: String) -> Label:
	if node is Label and (node as Label).text == target:
		return node as Label
	for ch: Node in node.get_children():
		var found: Label = _find_label_with_text(ch, target)
		if found != null:
			return found
	return null


func _init() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	print("--- Running test_i18n_stage1.gd ---")
	await process_frame
	_cleanup()

	# 1. Загрузка ru_core.po и перевод строк EN <-> RU
	I18nScript.load_translations(true)
	I18nScript.apply_locale("en")
	if not _check(I18nScript.t("Interface Language") == "Interface Language", "EN locale must return English msgid"):
		return
	I18nScript.apply_locale("ru")
	if not _check(I18nScript.t("Interface Language") == "Язык интерфейса", "RU locale must translate 'Interface Language' from ru_core.po"):
		return
	I18nScript.apply_locale("en")

	# 2. Чистый SettingsService стартует на "en"
	var ss_missing: Node = _new_ss(TEST_FILES[0])
	if not _check(ss_missing.language == "en", "Default language on fresh profile must be 'en'"):
		return
	if not _check(TranslationServer.get_locale().begins_with("en"), "TranslationServer locale must default to 'en'"):
		return

	# 3. Переключение set_language("ru"), сигнал, сохранение и чтение новым экземпляром
	var ss_persist: Node = _new_ss(TEST_FILES[1])
	var emitted_locales: Array[String] = []
	ss_persist.language_changed.connect(func(loc: String) -> void:
		emitted_locales.append(loc)
	)
	ss_persist.set_language("ru", false)
	ss_persist.save_settings(TEST_FILES[1])
	if not _check(emitted_locales.size() == 1 and emitted_locales[0] == "ru", "set_language('ru') must emit language_changed('ru')"):
		return
	if not _check(TranslationServer.get_locale().begins_with("ru"), "TranslationServer locale must switch to 'ru'"):
		return

	I18nScript.apply_locale("en")
	var ss_reloaded: Node = _new_ss(TEST_FILES[1])
	if not _check(ss_reloaded.language == "ru", "Reloaded SettingsService must restore language='ru'"):
		return
	if not _check(TranslationServer.get_locale().begins_with("ru"), "Reloaded SettingsService must apply locale='ru'"):
		return

	# 4. Старый v3 конфиг без [ui] language загружается с "en" и не перезаписывается на диске
	var cfg_v3 := ConfigFile.new()
	cfg_v3.set_value("meta", "schema_version", 3)
	cfg_v3.set_value("game", "player_name", "LegacyPilot")
	cfg_v3.set_value("audio", "audio_calibrated_v4", true)
	if not _check(cfg_v3.save(TEST_FILES[2]) == OK, "Failed to save v3 fixture"):
		return
	var raw_before: String = FileAccess.get_file_as_string(TEST_FILES[2])
	var ss_v3: Node = _new_ss(TEST_FILES[2])
	var raw_after: String = FileAccess.get_file_as_string(TEST_FILES[2])
	if not _check(ss_v3.language == "en", "v3 config without [ui] language must default to 'en'"):
		return
	if not _check(raw_before == raw_after, "load_settings must not rewrite v3 config on disk"):
		return

	# 5. reset_all_settings() возвращает language == "en"
	ss_reloaded.reset_all_settings()
	if not _check(ss_reloaded.language == "en", "reset_all_settings() must reset language to 'en'"):
		return
	if not _check(TranslationServer.get_locale().begins_with("en"), "reset_all_settings() must apply 'en' locale"):
		return

	# 6. SettingsScreen: переключатель в System, живое обновление, сохранение индексов и двуязычный поиск
	var root_ss: Node = root.get_node_or_null("SettingsService")
	var prev_root_lang: String = str(root_ss.get("language")) if root_ss != null and root_ss.get("language") != null else "en"
	if root_ss != null and root_ss.has_method("set_language"):
		root_ss.set_language("en", false)
	else:
		I18nScript.apply_locale("en")

	var scr: Control = SettingsScreenScript.new()
	scr.visible = true
	root.add_child(scr)
	_cleanup_nodes.append(scr)
	await process_frame

	scr.select_section("system")
	scr.set_context(SettingsScreenScript.Context.PAUSE_SOLO)
	await process_frame

	var opt_lang := scr.find_child("LanguageOptionButton", true, false) as OptionButton
	if not _check(opt_lang != null, "System tab must contain LanguageOptionButton"):
		return
	if not _check(opt_lang.item_count == 2 and str(opt_lang.get_item_metadata(0)) == "en" and str(opt_lang.get_item_metadata(1)) == "ru", "LanguageOptionButton must have 'en' and 'ru' items"):
		return
	if not _check(_find_label_with_text(scr, "Interface Language") != null, "SettingsScreen must show English 'Interface Language' initially"):
		return
	if not _check(scr._system_tabs != null and scr._system_tabs.is_tab_hidden(3), "Limits subtab must stay at index 3 and be hidden in PAUSE_SOLO"):
		return

	# Переключение на русский через сигнал выбора в OptionButton
	opt_lang.select(1)
	opt_lang.item_selected.emit(1)
	await process_frame

	if not _check(scr.active_section_id == "system", "Language rebuild must keep active_section_id == 'system'"):
		return
	if not _check(_find_label_with_text(scr, "Язык интерфейса") != null, "Language switch to RU must live-update label to 'Язык интерфейса'"):
		return
	if not _check(scr._system_tabs != null and scr._system_tabs.is_tab_hidden(3), "Limits subtab must remain at index 3 after rebuild"):
		return

	# Проверка двуязычного поиска и open_tab("logs")
	var hits_en: Array[Dictionary] = scr.search_settings("language")
	var hits_ru: Array[Dictionary] = scr.search_settings("язык")
	if not _check(not hits_en.is_empty() and str(hits_en[0].get("id", "")) == "language", "Search for 'language' must find language entry"):
		return
	if not _check(not hits_ru.is_empty() and str(hits_ru[0].get("id", "")) == "language", "Search for 'язык' must find language entry"):
		return

	# Переключение обратно на английский
	var opt_lang_ru := scr.find_child("LanguageOptionButton", true, false) as OptionButton
	if not _check(opt_lang_ru != null and opt_lang_ru.selected == 1, "Rebuilt LanguageOptionButton must reflect selected RU index"):
		return
	opt_lang_ru.select(0)
	opt_lang_ru.item_selected.emit(0)
	await process_frame
	if not _check(_find_label_with_text(scr, "Interface Language") != null, "Language switch back to EN must live-update label to 'Interface Language'"):
		return

	scr.open_tab("logs")
	if not _check(scr.active_section_id == "system" and scr._system_tabs.current_tab == 0, "open_tab('logs') must keep subtab index 0"):
		return

	if root_ss != null and root_ss.has_method("set_language"):
		root_ss.set_language(prev_root_lang, false)

	_cleanup()
	await process_frame
	await process_frame
	print("✅ PASS: test_i18n_stage1.gd")
	quit(0)
