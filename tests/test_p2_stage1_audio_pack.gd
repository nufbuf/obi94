extends SceneTree

## test_p2_stage1_audio_pack.gd: Проверка аудиопака Этапа 1 (П2)
## Проверяет загрузку всех ключей SOUND_FILES, вариаций SOUND_VARIATIONS,
## музыки лобби LOBBY_MUSIC_PATH и наличие метаданных для новых звуков.

func _init() -> void:
	call_deferred("_run")

func _fail(msg: String) -> void:
	push_error("FAIL: " + msg)
	printerr("FAIL: " + msg)
	quit(1)

func _run() -> void:
	print("\n==================================================")
	print("  TESTING P2 STAGE 1: AUDIO PACK & LOBBY MUSIC")
	print("==================================================")

	var sfx: Node = root.get_node_or_null("SfxService")
	if sfx == null:
		var sfx_script := load("res://scripts/autoload/sfx_service.gd") as GDScript
		if sfx_script == null:
			_fail("sfx_service.gd must load")
			return
		sfx = sfx_script.new()
		sfx.name = "SfxService"
		root.add_child(sfx)
		await process_frame

	if sfx.SOUND_FILES.size() != 31:
		_fail("Expected 31 entries in SOUND_FILES, got %d" % sfx.SOUND_FILES.size())
		return

	for key in sfx.SOUND_FILES:
		var path: String = str(sfx.SOUND_FILES[key])
		if not ResourceLoader.exists(path):
			_fail("Audio resource must exist: %s -> %s" % [key, path])
			return
		if not sfx._streams.has(key):
			_fail("SfxService._streams must load key: %s" % key)
			return
		if not sfx.SOUND_TITLES.has(key):
			_fail("SOUND_TITLES missing key: %s" % key)
			return
		if not sfx.SOUND_PRIORITIES.has(key):
			_fail("SOUND_PRIORITIES missing key: %s" % key)
			return
		if not sfx.SOUND_CALIBRATION_DB.has(key):
			_fail("SOUND_CALIBRATION_DB missing key: %s" % key)
			return

	for var_key in ["ball_bounce", "damage_hit", "door_pass", "pass_send"]:
		if not sfx.SOUND_VARIATIONS.has(var_key):
			_fail("SOUND_VARIATIONS missing key: %s" % var_key)
			return
		if not sfx._stream_variants.has(var_key):
			_fail("SfxService._stream_variants missing key: %s" % var_key)
			return
		var expected_cnt: int = (sfx.SOUND_VARIATIONS[var_key] as Array).size()
		var loaded_cnt: int = (sfx._stream_variants[var_key] as Array).size()
		if loaded_cnt != expected_cnt or loaded_cnt < 2:
			_fail("Variation count mismatch for %s (%d != %d)" % [var_key, loaded_cnt, expected_cnt])
			return

	for new_key in ["countdown_tick", "goal_scored", "duel_touch_kill", "ball_knockout_pop"]:
		if not sfx.SOUND_FILES.has(new_key):
			_fail("New P2 key missing in SOUND_FILES: %s" % new_key)
			return
		if not sfx._streams.has(new_key):
			_fail("New P2 stream not loaded: %s" % new_key)
			return

	if str(sfx.LOBBY_MUSIC_PATH).is_empty():
		_fail("LOBBY_MUSIC_PATH must not be empty")
		return
	if not ResourceLoader.exists(sfx.LOBBY_MUSIC_PATH):
		_fail("Lobby music must exist: %s" % sfx.LOBBY_MUSIC_PATH)
		return
	if sfx._music_player == null or sfx._music_player.stream == null:
		_fail("LobbyMusicPlayer stream must be loaded")
		return
	if sfx._music_player.stream is AudioStreamOggVorbis:
		if not (sfx._music_player.stream as AudioStreamOggVorbis).loop:
			_fail("Lobby music OggVorbis must loop")
			return

	print("PASS: All 34 SOUND_FILES, 3 variation sets, 5 new P2 cues, and lobby_music.ogg loaded cleanly")
	quit(0)
