extends Node
## Persistent player settings, input map setup and audio bus volumes.

signal changed

const PATH := "user://settings.cfg"

var mouse_sensitivity := 1.0
var master_volume := 0.8
var music_volume := 0.6
var sfx_volume := 0.9
var screen_shake := 1.0
var fullscreen := false
var monologue := true
var autosave := true
var voice_volume := 0.8


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	_setup_input()
	load_settings()
	apply()


func _setup_buses() -> void:
	for bus_name in ["Music", "SFX", "Voice"]:
		if AudioServer.get_bus_index(bus_name) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, bus_name)
			AudioServer.set_bus_send(idx, "Master")


func _add_key(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func _add_mouse(action: String, button: MouseButton) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	InputMap.action_add_event(action, ev)


func _setup_input() -> void:
	_add_mouse("grapple", MOUSE_BUTTON_LEFT)
	_add_key("reel_in", [KEY_W, KEY_SPACE, KEY_UP])
	_add_key("reel_out", [KEY_S, KEY_SHIFT, KEY_DOWN])
	_add_key("swing_left", [KEY_A, KEY_LEFT])
	_add_key("swing_right", [KEY_D, KEY_RIGHT])
	_add_key("interact", [KEY_E, KEY_F])
	_add_mouse("interact", MOUSE_BUTTON_RIGHT)
	_add_key("pause", [KEY_ESCAPE, KEY_P])


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	mouse_sensitivity = float(cfg.get_value("input", "mouse_sensitivity", mouse_sensitivity))
	master_volume = float(cfg.get_value("audio", "master", master_volume))
	music_volume = float(cfg.get_value("audio", "music", music_volume))
	sfx_volume = float(cfg.get_value("audio", "sfx", sfx_volume))
	screen_shake = float(cfg.get_value("video", "screen_shake", screen_shake))
	fullscreen = bool(cfg.get_value("video", "fullscreen", fullscreen))
	monologue = bool(cfg.get_value("audio", "monologue", monologue))
	autosave = bool(cfg.get_value("game", "autosave", autosave))
	voice_volume = float(cfg.get_value("audio", "voice", voice_volume))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("audio", "music", music_volume)
	cfg.set_value("audio", "sfx", sfx_volume)
	cfg.set_value("video", "screen_shake", screen_shake)
	cfg.set_value("video", "fullscreen", fullscreen)
	cfg.set_value("audio", "monologue", monologue)
	cfg.set_value("game", "autosave", autosave)
	cfg.set_value("audio", "voice", voice_volume)
	cfg.save(PATH)


func apply() -> void:
	_set_bus("Master", master_volume)
	_set_bus("Music", music_volume)
	_set_bus("SFX", sfx_volume)
	_set_bus("Voice", voice_volume)
	if DisplayServer.get_name() != "headless":
		var cur := DisplayServer.window_get_mode()
		var is_fs := cur == DisplayServer.WINDOW_MODE_FULLSCREEN or cur == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		if fullscreen and not is_fs:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif not fullscreen and is_fs:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
	changed.emit()


func _set_bus(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	AudioServer.set_bus_mute(idx, linear <= 0.001)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.001)))
