extends Node
## DEAD WEIGHT - game controller.
## Builds the scene graph, runs the menu / intro / play / pause / ending states, tracks height,
## falls and personal best, drives adaptive audio, and saves the climb.

enum State { MENU, INTRO, PLAYING, PAUSED, ENDING }

var SAVE_PATH := "user://climb.cfg"

var state := State.MENU
var world: Node2D
var level: Level
var player: Player
var rope_view: Node2D
var fx: FX
var cam: CameraRig
var background: Background
var overlay: Overlay
var hud: HUD
var menus: Menus
var voice: InnerVoice

var cursor := Vector2(640, 300)
var best_m := 0.0
var run_time := 0.0
var falls := 0
var fallen_m := 0.0
var _zone := -1
var _last_stable_y := 0.0
var _stable_t := 0.0
var _save_t := 0.0
var _menu_t := 0.0
var _hints := true
var _was_fast_fall := false
var _summit_reached := false
var _autotest := false
var _no_cull := false          # tests that teleport the worker around keep every machine awake
var _grit_t := 0.0
var _spark_t := 0.0
var _was_warn := false
var _cine_id := 0
var _cine_skip := false
var _cine_on := false
const W_ROOF := 1600.0
const LAYOUT_VERSION := 3      # bump whenever the level layout changes, so old saved climbs aren't resumed
const ENDING_LINES := [
	"Air. Actual air.",
	"Seventeen hundred metres of rust, and the sky was right here the whole time.",
	"Down there, the Hollow keeps turning. It doesn't need me.",
	"Maybe it never did.",
	"Shift's over.",
]
var _smoke_warned := false
var _miss_times: Array[float] = []
var _said := {}                # one-off lines already spoken this run
var _run_start_best := 0.0
var _recover_to := 0.0         # height (m) to climb back to after a big fall
var unlocked := {}             # achievement id -> true, kept forever
var tags_best := 0             # most crew tags found in one climb
var _new_unlocks: Array[String] = []   # earned during this climb, listed on the ending card


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	for a in ["--selftest", "--shots", "--flowtest", "--routecheck", "--perftest", "--workershots"]:
		if a in args:
			SAVE_PATH = "user://climb_test.cfg"   # test runs never touch the real save
	_build_scene()
	_load_best()
	_no_cull = "--selftest" in args or "--routecheck" in args
	if "--selftest" in args:
		_selftest()
		return
	if "--shots" in args:
		_screenshots()
		return
	if "--flowtest" in args:
		_flowtest()
		return
	if "--routecheck" in args:
		_routecheck()
		return
	if "--perftest" in args:
		_perftest()
		return
	if "--workershots" in args:
		_workershots()
		return
	_enter_menu()


## ---------------------------------------------------------------- scene

func _build_scene() -> void:
	var bg_layer := CanvasLayer.new()
	bg_layer.layer = -10
	add_child(bg_layer)
	background = Background.new()
	bg_layer.add_child(background)

	world = Node2D.new()
	world.name = "World"
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)

	fx = FX.new()
	cam = CameraRig.new()
	_build_level()

	var ov_layer := CanvasLayer.new()
	ov_layer.layer = 3
	add_child(ov_layer)
	overlay = Overlay.new()
	ov_layer.add_child(overlay)

	var ui := CanvasLayer.new()
	ui.layer = 10
	ui.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ui)
	hud = HUD.new()
	ui.add_child(hud)
	menus = Menus.new()
	ui.add_child(menus)
	menus.continue_pressed.connect(_on_continue)
	menus.new_climb_pressed.connect(_on_new_climb)
	menus.resume_pressed.connect(_resume)
	menus.restart_confirmed.connect(_on_restart)
	menus.main_menu_pressed.connect(_on_main_menu)
	menus.quit_pressed.connect(_on_quit)
	menus.save_pressed.connect(_on_save_pressed)
	menus.achievements_pressed.connect(func(): menus.show_achievements(_achievement_rows()))
	voice = InnerVoice.new()
	voice.process_mode = Node.PROCESS_MODE_PAUSABLE
	voice.hud = hud
	add_child(voice)


func _build_level() -> void:
	if level:
		world.remove_child(level)
		level.queue_free()
	level = Level.new()
	level.name = "Level"
	world.add_child(level)
	level.build()
	world.move_child(level, 0)
	if player == null:
		player = Player.new()
		player.add_to_group("player")
		world.add_child(player)
		player.impact.connect(_on_impact)
		player.hook_fired.connect(func(): Sfx.play("fire", -6.0))
		player.hook_attached.connect(_on_hook_attached)
		player.hook_missed.connect(_on_hook_missed)
		player.hook_released.connect(func(): Sfx.play("tick", -8.0, 0.7))
		player.brake_ripped.connect(_on_brake_ripped)
		rope_view = preload("res://scripts/player/rope_view.gd").new()
		rope_view.player = player
		world.add_child(rope_view)
		world.add_child(fx)
		world.add_child(cam)
		cam.target = player
	player.global_position = level.start_pos


## ---------------------------------------------------------------- states

func _enter_menu() -> void:
	state = State.MENU
	_reset_cine()
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.controls_enabled = false
	cam.free_mode = true
	cam.snap_to(Vector2(800, -200))
	_menu_t = 0.0
	hud.visible = false
	voice.clear()
	Sfx.silence_loops(true)
	menus.show_main(_has_saved_run(), best_m)


func _start_playing() -> void:
	state = State.PLAYING
	get_tree().paused = false
	menus.hide_all()
	hud.visible = true
	cam.free_mode = false
	player.controls_enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	cursor = get_viewport().get_visible_rect().size * Vector2(0.5, 0.3)
	_zone = -1
	_last_stable_y = player.global_position.y


func _on_new_climb() -> void:
	_wipe_best()
	_reset_run()
	_play_intro()


## Starting over wipes the personal best too: every climb is judged from zero.
func _wipe_best() -> void:
	best_m = 0.0
	_run_start_best = 0.0
	hud.best_m = 0.0
	_save_best()


func _on_continue() -> void:
	if not _load_run():
		_reset_run()
	_start_playing()
	cam.snap_to(player.global_position + Vector2(0, -70))
	voice.event("continue")


func _reset_run() -> void:
	_build_level()
	player.teleport(level.start_pos)
	run_time = 0.0
	falls = 0
	fallen_m = 0.0
	_hints = true
	_summit_reached = false
	_new_unlocks.clear()
	hud.tags = 0
	hud._toasts.clear()
	_reset_cine()
	_new_run_voice()
	_clear_saved_run()


func _pause() -> void:
	if state != State.PLAYING:
		return
	state = State.PAUSED
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.silence_loops(true)
	voice.clear()
	if Settings.autosave:
		_save_run()
	overlay.smoke = 0.0
	menus.show_pause(_stats_text())


func _resume() -> void:
	if state != State.PAUSED:
		return
	_start_playing()


func _on_restart() -> void:
	get_tree().paused = false
	_on_new_climb()


func _on_save_pressed() -> void:
	_save_run()
	menus.show_saved(Zones.height_m(player.global_position.y))


func _on_main_menu() -> void:
	if (state == State.PAUSED or state == State.PLAYING) and Settings.autosave:
		_save_run()
	if state == State.ENDING:
		_reset_run()
	_enter_menu()


func _on_quit() -> void:
	if (state == State.PLAYING or state == State.PAUSED) and Settings.autosave:
		_save_run()
	get_tree().quit()


func _reach_summit() -> void:
	_summit_reached = true
	state = State.ENDING
	player.controls_enabled = false
	player.detach(false)
	best_m = maxf(best_m, Zones.height_m(Zones.SUMMIT_Y))
	_save_best()
	_clear_saved_run()
	_unlock("out")
	if falls == 0:
		_unlock("clean")
	if run_time < Achievements.UNDER_TIME:
		_unlock("early")
	_play_ending()


## ---------------------------------------------------------------- cutscenes
## Two short films around the climb, in letterbox, with the worker's lines typed out.
## Opening (New Climb): night over the Hollow, then the camera falls down the whole tower to
## the warehouse floor, where the worker sits by the lift car that just came down.
## Ending: out of the hatch in slow motion, a breath, a walk to the edge of the roof, sitting
## down for the sunrise as the camera pulls away into the sky, then the title.
## Hold any key or button to skip either one (a stray click from the climb never skips it).

const INTRO_LINES := [
	"They called it the Hollow. A machine the size of a mountain.",
	"Nobody remembers what it makes. It never stopped making it.",
	"The crews left years ago. Somebody still has to keep it turning.",
]
const INTRO_BOTTOM_LINES := [
	"Night shift. Bottom floor. And the lift just came down without its cable.",
	"No stairs. No radio. One way out: the roof hatch, seventeen hundred metres up.",
]
const SKIP_GRACE := 1.2        # seconds before a held key starts to count
const SKIP_HOLD := 0.9         # how long to hold it

var _skip_down := false
var _skip_hold := 0.0
var _cine_age := 0.0
var _cine_tick := 0
var _cdt := 0.0                # real seconds since the last cutscene frame (ignores slow motion)
var _cine_tween: Tween


func _begin_cine() -> int:
	_cine_id += 1
	_cine_skip = false
	_cine_on = true
	_skip_down = false
	_skip_hold = 0.0
	_cine_age = 0.0
	_cine_tick = Time.get_ticks_usec()
	voice.clear()
	overlay.smoke = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Sfx.silence_loops(true)
	return _cine_id


## ---- the opening

func _play_intro() -> void:
	state = State.INTRO
	var id := _begin_cine()
	hud.visible = false
	menus.hide_all()
	player.controls_enabled = false
	player.facing = -1.0
	player.sitting = true
	player.aim_world = player.global_position + Vector2(-80, 12)
	background.dawn = 0.0
	overlay.black = 1.0
	overlay.black_to = 0.0
	overlay.black_rate = 0.5
	var high := Vector2(840, Zones.SUMMIT_Y - 220.0)
	cam.free_mode = true
	cam.free_speed = 1.5
	cam.free_zoom = 0.85
	cam.snap_to(high)
	cam.free_target = high
	# night over the Hollow, from the roof
	if not await _cine_wait(id, 1.2):
		_cine_cleanup(id)
		return
	if not await _cine_caption(id, INTRO_LINES[0]):
		_cine_cleanup(id)
		return
	# then all the way down the tower, while the story goes on
	cam.free_speed = 6.0
	cam.free_zoom = 1.0
	_cine_tween = create_tween()
	_cine_tween.tween_property(cam, "free_target", Vector2(780, Zones.SUMMIT_Y + 1400.0), 3.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_cine_tween.tween_property(cam, "free_target", Vector2(420, -260.0), 9.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for i in range(1, INTRO_LINES.size()):
		if not await _cine_caption(id, INTRO_LINES[i]):
			_cine_cleanup(id)
			return
	while _cine_tween and _cine_tween.is_running():
		if not await _cine_frame(id):
			_cine_cleanup(id)
			return
	# the bottom: the worker, sat by the wreck of the lift car
	cam.free_speed = 1.4
	cam.free_zoom = 2.5
	cam.free_target = player.global_position + Vector2(-85, -45)
	if not await _cine_wait(id, 1.0):
		_cine_cleanup(id)
		return
	for line in INTRO_BOTTOM_LINES:
		if not await _cine_caption(id, line):
			_cine_cleanup(id)
			return
	# on your feet
	player.sitting = false
	Sfx.play_at("impact_light", player.global_position, -8.0)
	if not await _cine_wait(id, 0.7):
		_cine_cleanup(id)
		return
	player.facing = 1.0
	player.aim_world = player.global_position + Vector2(60, -120)
	cam.free_zoom = 1.1
	cam.free_target = player.global_position + Vector2(40, -160)
	overlay.title_sub = "seventeen hundred metres. no way down but falling."
	overlay.title_to = 1.0
	if not await _cine_wait(id, 3.0):
		_cine_cleanup(id)
		return
	overlay.title_to = 0.0
	if not await _cine_wait(id, 0.8):
		_cine_cleanup(id)
		return
	_cine_cleanup(id)


## ---- the ending

func _play_ending() -> void:
	var id := _begin_cine()
	hud.visible = false
	Sfx.play("summit", -4.0, 1.0, 0.0)
	cam.free_mode = true
	background.dawn = 0.0
	# 1. out of the hatch in slow motion, into a flash of open air
	overlay.flash_color = Color(1.0, 0.93, 0.82)
	overlay.flash = 0.8
	Engine.time_scale = 0.3
	cam.snap_to(player.global_position + Vector2(0, -20))
	cam.free_speed = 5.0 / Engine.time_scale
	cam.free_zoom = 1.8
	var t := 0.0
	while t < 1.2:
		if not await _cine_frame(id):
			_cine_cleanup(id)
			return
		t += _cdt
		cam.snap_to(player.global_position + Vector2(0, -20))
		cam.free_target = player.global_position + Vector2(0, -20)
		_keep_on_roof()
	Engine.time_scale = 1.0
	# 2. down onto the roof, and a breath
	t = 0.0
	while not player.grounded and t < 2.5:
		if not await _cine_frame(id):
			_cine_cleanup(id)
			return
		t += _cdt
		_keep_on_roof()
		cam.free_target = player.global_position + Vector2(0, -30)
	_keep_on_roof(true)
	player.aim_world = player.global_position + Vector2(player.facing * 50.0, -60.0)
	cam.free_speed = 2.0
	cam.free_zoom = 2.2
	cam.free_target = player.global_position + Vector2(0, -30)
	if not await _cine_wait(id, 0.9):
		_cine_cleanup(id)
		return
	if not await _cine_caption(id, ENDING_LINES[0]):
		_cine_cleanup(id)
		return
	# 3. walk away from the hatch to the nearer edge of the roof
	var edge_x := 1380.0 if player.global_position.x > 840.0 else 300.0
	var dir := signf(edge_x - player.global_position.x)
	player.scripted_walk = dir
	cam.free_zoom = 1.7
	t = 0.0
	while absf(player.global_position.x - edge_x) > 12.0 and t < 8.0:
		if not await _cine_frame(id):
			_cine_cleanup(id)
			return
		t += _cdt
		cam.free_target = player.global_position + Vector2(dir * 90.0, -40)
	player.scripted_walk = 0.0
	player.facing = 1.0 if edge_x > 800.0 else -1.0
	player.aim_world = player.global_position + Vector2(player.facing * 80.0, -20.0)
	if not await _cine_wait(id, 0.6):
		_cine_cleanup(id)
		return
	player.sitting = true
	# 4. pull back for the sunrise, the worker sat on the edge in the corner of the frame
	cam.free_speed = 0.5
	cam.free_zoom = 1.7
	cam.free_target = Vector2(lerpf(player.global_position.x, 840.0, 0.35), Zones.SUMMIT_Y - 120.0)
	for i in range(1, ENDING_LINES.size()):
		if i == 3:
			# and wider, the whole roof and the sky over it
			cam.free_speed = 0.3
			cam.free_zoom = 1.0
			cam.free_target = Vector2(840, Zones.SUMMIT_Y - 240.0)
		if not await _cine_caption(id, ENDING_LINES[i]):
			_cine_cleanup(id)
			return
	# 5. up into the sky, to black, and the title
	cam.free_speed = 0.3
	cam.free_zoom = 0.75
	cam.free_target = Vector2(840, Zones.SUMMIT_Y - 900.0)
	overlay.black_rate = 0.35
	overlay.black_to = 1.0
	if not await _cine_wait(id, 3.2):
		_cine_cleanup(id)
		return
	overlay.title_sub = "shift's over."
	overlay.title_to = 1.0
	if not await _cine_wait(id, 3.5):
		_cine_cleanup(id)
		return
	_cine_cleanup(id)


## During the ending the worker must stay on the roof, whatever speed they came out at.
func _keep_on_roof(require_ground := false) -> void:
	var p := player.global_position
	var off := p.x < 75.0 or p.x > W_ROOF - 75.0 or p.y > Zones.SUMMIT_Y + 6.0 or p.y < Zones.SUMMIT_Y - 2500.0
	var over_hole := p.x > 730.0 and p.x < 950.0 and p.y > Zones.SUMMIT_Y - 60.0
	if off or over_hole or (require_ground and not player.grounded):
		player.teleport(Vector2(1100.0 if p.x > 840.0 else 560.0, Zones.SUMMIT_Y - 12.0))


## ---- shared

## One frame of a cutscene. Returns false if it was skipped or cancelled.
func _cine_frame(id: int) -> bool:
	await get_tree().process_frame
	if id != _cine_id or not (state == State.ENDING or state == State.INTRO):
		return false
	var now := Time.get_ticks_usec()
	_cdt = clampf(float(now - _cine_tick) / 1000000.0, 0.0, 0.1)
	_cine_tick = now
	_cine_age += _cdt
	overlay.cine = move_toward(overlay.cine, 1.0, _cdt * 0.8)
	if state == State.ENDING:
		if player.sitting:
			background.dawn = move_toward(background.dawn, 1.0, _cdt / 16.0)
		Sfx.set_loop("wind", 0.35)
		Sfx.set_loop("machine", 0.08)
	else:
		Sfx.set_loop("machine", 0.3)
	# hold to skip
	if _skip_down and _cine_age > SKIP_GRACE:
		_skip_hold += _cdt
	else:
		_skip_hold = maxf(0.0, _skip_hold - _cdt * 2.0)
	overlay.skip_k = clampf(_skip_hold / SKIP_HOLD, 0.0, 1.0)
	overlay.skip_hint = clampf((_cine_age - SKIP_GRACE) * 1.5, 0.0, 1.0)
	if _skip_hold >= SKIP_HOLD:
		_cine_skip = true
	return not _cine_skip


func _cine_wait(id: int, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if not await _cine_frame(id):
			return false
		t += _cdt
	return true


## Type a line out with the worker's mumbled voice, hold it, fade it.
func _cine_caption(id: int, line: String) -> bool:
	overlay.caption = ""
	overlay.caption_alpha = 1.0
	var shown := 0.0
	var spoken := 0
	while int(shown) < line.length():
		if not await _cine_frame(id):
			return false
		shown = minf(line.length(), shown + 26.0 * _cdt)
		overlay.caption = line.substr(0, int(shown))
		while spoken < int(shown):
			var c := line[spoken].to_lower()
			spoken += 1
			var v := "aeiou".find(c)
			if v >= 0 and spoken % 2 == 0:
				Sfx.play_syllable(v, 0.95)
	if not await _cine_wait(id, 1.6 + line.length() * 0.035):
		return false
	var t := 0.0
	while t < 0.6:
		if not await _cine_frame(id):
			return false
		t += _cdt
		overlay.caption_alpha = 1.0 - t / 0.6
	return true


func _cine_cleanup(id: int) -> void:
	if id != _cine_id:
		return
	_cine_on = false
	Engine.time_scale = 1.0
	if _cine_tween:
		_cine_tween.kill()
		_cine_tween = null
	overlay.caption = ""
	overlay.skip_k = 0.0
	overlay.skip_hint = 0.0
	overlay.title_to = 0.0
	overlay.black_rate = 1.2
	overlay.black_to = 0.0
	if state == State.INTRO:
		# into the climb, wherever the film got to
		player.sitting = false
		player.facing = 1.0
		overlay.cine = 0.0
		overlay.title_alpha = 0.0
		cam.free_speed = 1.2
		cam.free_zoom = 0.9
		_start_playing()
		cam.snap_to(player.global_position + Vector2(0, -70))
		voice.event("start")
		return
	if state != State.ENDING:
		return
	# skipped or finished: land on the sunrise with the ending card
	player.sitting = true
	player.scripted_walk = 0.0
	_keep_on_roof(true)
	background.dawn = 1.0
	overlay.cine = 0.0
	overlay.title_alpha = 0.0
	cam.free_speed = 0.6
	cam.free_zoom = 0.85
	cam.free_target = Vector2(840, Zones.SUMMIT_Y - 260.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var earned := []
	for key in _new_unlocks:
		earned.append(Achievements.info(key).name)
	menus.show_ending(_stats_text(), earned)


func _reset_cine() -> void:
	_cine_id += 1
	_cine_on = false
	Engine.time_scale = 1.0
	if _cine_tween:
		_cine_tween.kill()
		_cine_tween = null
	player.sitting = false
	player.scripted_walk = 0.0
	background.dawn = 0.0
	overlay.cine = 0.0
	overlay.caption = ""
	overlay.title_alpha = 0.0
	overlay.title_to = 0.0
	overlay.black = 0.0
	overlay.black_to = 0.0
	overlay.skip_k = 0.0
	overlay.skip_hint = 0.0
	cam.free_speed = 1.2
	cam.free_zoom = 0.9


func _stats_text() -> String:
	var t := int(run_time)
	return "time %d:%02d:%02d     falls %d     metres fallen %d     best %d m     crew tags %d / %d" % [
		t / 3600, (t / 60) % 60, t % 60, falls, int(fallen_m), int(best_m), _tag_count(), Achievements.TAG_COUNT]


## ---------------------------------------------------------------- input

func _input(event: InputEvent) -> void:
	if (state == State.ENDING or state == State.INTRO) and _cine_on:
		# hold any key or button to skip; releasing it lets the bar run back down
		if (event is InputEventKey or event is InputEventMouseButton) and not event.is_echo():
			_skip_down = event.is_pressed()
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		if state == State.PLAYING:
			_pause()
			get_viewport().set_input_as_handled()
		elif state == State.PAUSED:
			if not menus.handle_back():
				_resume()
			get_viewport().set_input_as_handled()
		elif state == State.MENU:
			menus.handle_back()
		return
	if state == State.PLAYING and event is InputEventMouseMotion:
		var vp := get_viewport().get_visible_rect().size
		cursor += event.relative * Settings.mouse_sensitivity
		cursor = cursor.clamp(Vector2(4, 4), vp - Vector2(4, 4))
	if state == State.PLAYING and event is InputEventMouseButton and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == State.PLAYING:
		_pause()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		if (state == State.PLAYING or state == State.PAUSED) and Settings.autosave:
			_save_run()


## ---------------------------------------------------------------- per frame

func _process(delta: float) -> void:
	var cam_pos := cam.get_screen_center_position()
	background.cam_pos = cam_pos
	background.cam_zoom = cam.zoom.x
	overlay.cam_pos = cam_pos
	overlay.cam_zoom = cam.zoom.x
	if not _no_cull:
		level.cull(cam_pos.y, delta)

	match state:
		State.MENU:
			_menu_t += delta
			# slow fly-through of the whole machine behind the title
			var k := 0.5 - 0.5 * cos(_menu_t * 0.02)
			cam.free_target = Vector2(800 + sin(_menu_t * 0.1) * 200.0, lerpf(-250.0, Zones.SUMMIT_Y + 400.0, k))
			_update_music(cam.free_target.y, 0.7)
		State.PLAYING:
			_update_play(delta)
		State.INTRO:
			_update_music(cam.get_screen_center_position().y, 0.7)
		State.ENDING:
			_update_music(Zones.SUMMIT_Y, 1.0)


func _update_play(delta: float) -> void:
	run_time += delta
	var p := player.global_position
	var canvas := get_viewport().get_canvas_transform()
	if not _autotest:
		player.aim_world = canvas.affine_inverse() * cursor
	cam.aim_screen = cursor
	hud.cursor = cursor

	# crosshair state from the same probe the rope view uses
	var probe: Dictionary = rope_view._probe
	if player.hook_state == Player.Hook.ATTACHED or probe.is_empty():
		hud.cursor_state = 0
	elif probe.get("brake", false):
		hud.cursor_state = 4
	elif probe.valid:
		hud.cursor_state = 1
	elif probe.hit:
		hud.cursor_state = 2
	else:
		hud.cursor_state = 3

	# height & best
	var h := Zones.height_m(p.y)
	hud.height_m = h
	if h > best_m:
		best_m = h
	hud.best_m = best_m

	# zone banner
	var z := Zones.index_at(p.y)
	if z != _zone:
		if _zone != -1 and z > _zone:
			hud.show_zone(Zones.LIST[z].name, Zones.LIST[z].sub)
			_say_once("zone_%d" % z)
		elif _zone == -1 and run_time < 1.0:
			hud.show_zone(Zones.LIST[z].name, Zones.LIST[z].sub)
		_zone = z

	# control hints fade out once the climb is underway
	if _hints and (h > 25.0 or run_time > 90.0):
		_hints = false
	hud.hints_alpha = move_toward(hud.hints_alpha, 1.0 if _hints else 0.0, delta * 0.8)

	hud.prompt = ""
	_check_tags(p)
	_track_falls(delta)
	_update_audio(delta)
	_update_smoke(delta)
	_update_voice(delta, h, z)

	# summit
	if not _summit_reached and not _autotest and p.y < Zones.SUMMIT_Y - 4.0:
		_reach_summit()

	# safety net: anything that escapes the machine is returned to the floor
	# (anything above the roof line counts as escaping, so there is no upper bound here)
	if p.y > 500.0 or p.x < -100.0 or p.x > 1700.0:
		player.teleport(level.start_pos)

	_save_t += delta
	if _save_t > 5.0 and Settings.autosave:
		_save_t = 0.0
		_save_run()


func _track_falls(delta: float) -> void:
	var p := player.global_position
	var v := player.linear_velocity
	var stable := player.hook_state == Player.Hook.ATTACHED or (player.grounded and v.length() < 60.0)
	if stable:
		_stable_t += delta
	else:
		_stable_t = 0.0
	if _stable_t > 0.25:
		var drop := p.y - _last_stable_y
		if drop > 400.0:
			falls += 1
			fallen_m += drop / Zones.PX_PER_M
			hud.show_fall(drop / Zones.PX_PER_M)
			if drop / Zones.PX_PER_M >= Achievements.LONG_FALL_M:
				_unlock("long_way")
			if drop / Zones.PX_PER_M > 70.0:
				voice.event("fall_big")
				_recover_to = maxf(_recover_to, Zones.height_m(_last_stable_y))
			else:
				voice.event("fall_small")
		_last_stable_y = p.y
	# whistle as a long fall picks up speed
	var fast := v.y > 900.0 and player.hook_state != Player.Hook.ATTACHED
	if fast and not _was_fast_fall:
		Sfx.play("fall_whistle", -10.0, 0.8)
	_was_fast_fall = fast


## ---------------------------------------------------------------- audio mix

func _update_audio(_delta: float) -> void:
	var p := player.global_position
	var v := player.linear_velocity
	var spd := v.length()
	var h01 := clampf(-p.y / -Zones.SUMMIT_Y, 0.0, 1.0)
	var attached := player.hook_state == Player.Hook.ATTACHED
	Sfx.set_loop("whoosh", clampf((spd - 260.0) / 900.0, 0.0, 1.0) * 0.8, 0.7 + clampf(spd / 1500.0, 0.0, 0.8))
	var creak := 0.0
	if attached and player.rope_taut:
		creak = clampf(player.rope_tension / 2500.0, 0.0, 1.0) * clampf(spd / 300.0, 0.25, 1.0)
	Sfx.set_loop("creak", creak * 0.7, 0.9 + clampf(player.total_mass() / 10.0, 0.0, 0.3) * -1.0 + 0.1)
	var wind := clampf((h01 - 0.35) / 0.5, 0.0, 1.0) * 0.8
	for wz in get_tree().get_nodes_in_group("wind_zone"):
		if wz.rect.has_point(p):
			wind = maxf(wind, 0.45 + absf(wz.gust) * 0.9)
			# a strong gust tugs at the worker: shake, grit, a lean in the wind's direction
			if absf(wz.gust) > 0.6:
				cam.add_trauma(0.012 * absf(wz.gust))
				_grit_t -= get_physics_process_delta_time()
				if _grit_t <= 0.0:
					_grit_t = 0.08
					fx.sparks(p + Vector2(-signf(wz.gust) * 30.0, randf_range(-30.0, 10.0)), Vector2(signf(wz.gust), -0.1), Color(0.75, 0.7, 0.6), 2)
			player.wind_lean = wz.gust
	Sfx.set_loop("wind", wind, 0.8 + absf(player.wind_lean) * 0.5)
	# machine hum: a bed under everything, never the loudest thing; fades in over the first seconds of a climb
	Sfx.set_loop("machine", lerpf(0.28, 0.12, h01) * clampf(run_time / 6.0, 0.0, 1.0))
	Sfx.set_loop("scrape", clampf(player.brake_slip / 500.0, 0.0, 1.0), 0.8 + clampf(player.brake_slip / 1500.0, 0.0, 0.5))
	_update_music(p.y, 1.0)


func _update_music(y: float, k: float) -> void:
	var h01 := clampf(-y / -Zones.SUMMIT_Y, 0.0, 1.0)
	Sfx.set_loop("music_pad", (0.35 + h01 * 0.4) * k)
	Sfx.set_loop("music_pulse", clampf((h01 - 0.18) / 0.3, 0.0, 1.0) * 0.7 * k)
	Sfx.set_loop("music_high", clampf((h01 - 0.5) / 0.35, 0.0, 1.0) * 0.6 * k)


## ---------------------------------------------------------------- feedback

func _on_impact(strength: float, pos: Vector2, normal: Vector2) -> void:
	if state != State.PLAYING:
		return
	var k := clampf((strength - 330.0) / 1100.0, 0.0, 1.0)
	if k > 0.45:
		Sfx.play_at("impact_heavy", pos, linear_to_db(0.5 + k * 0.5))
		Sfx.play_at("clank", pos, -8.0 + k * 6.0, 0.7)
	else:
		Sfx.play_at("impact_light", pos, linear_to_db(0.35 + k))
	cam.add_trauma(0.12 + k * 0.6)
	fx.dust_burst(pos, Color(0.45, 0.4, 0.36), int(6 + k * 26), normal)
	if k > 0.6:
		fx.sparks(pos, normal, Color(1.0, 0.6, 0.3), 10)
	if k > 0.55 and player.hook_state != Player.Hook.ATTACHED:
		voice.event("impact")


func _on_hook_attached(pos: Vector2) -> void:
	if player.anchor_brake:
		Sfx.play_at("clank_small", pos, -4.0, 0.6)
		fx.sparks(pos, (player.global_position - pos).normalized(), Color(1.0, 0.7, 0.35), 8)
		fx.dust_burst(pos, Color(0.4, 0.38, 0.36), 6, (player.global_position - pos).normalized())
		_say_once("first_brake")
		return
	Sfx.play_at("attach", pos, -1.0)
	fx.sparks(pos, (player.global_position - pos).normalized(), Color(0.7, 0.95, 1.0), 12)
	rope_view.flash()
	cam.add_trauma(0.07)
	_say_once("first_steel")


func _on_hook_missed(pos: Vector2) -> void:
	var probe_hit := player.global_position.distance_to(pos) < Player.MAX_ROPE - 2.0
	if probe_hit:
		Sfx.play_at("miss", pos, -6.0)
		fx.sparks(pos, (player.global_position - pos).normalized(), Color(1.0, 0.5, 0.3), 5)
	_miss_times.append(run_time)
	while _miss_times.size() > 0 and run_time - _miss_times[0] > 8.0:
		_miss_times.pop_front()
	if _miss_times.size() >= 3:
		_miss_times.clear()
		voice.event("miss")


func _on_brake_ripped(pos: Vector2) -> void:
	Sfx.play_at("miss", pos, -4.0, 0.7)
	fx.sparks(pos, (player.global_position - pos).normalized(), Color(1.0, 0.7, 0.35), 10)
	fx.dust_burst(pos, Color(0.4, 0.38, 0.36), 10, Vector2.RIGHT if pos.x < 800.0 else Vector2.LEFT)
	voice.event("brake_rip")


## ---------------------------------------------------------------- inner monologue

func _update_smoke(delta: float) -> void:
	var p := player.global_position
	var dens := 0.0
	var warn := false
	for sz in get_tree().get_nodes_in_group("smoke_zone"):
		dens = maxf(dens, sz.density_at(p))
		warn = warn or sz.warning_at(p)
	if warn and not _was_warn:
		Sfx.play("hiss", -2.0, 0.6)
		Sfx.play("hiss", -6.0, 0.45)
	_was_warn = warn
	if warn:
		_smoke_warned = true
	overlay.smoke = move_toward(overlay.smoke, dens, delta * 2.0)
	overlay.smoke_center = get_viewport().get_canvas_transform() * (p + Vector2(0, -6))


func _new_run_voice() -> void:
	voice.reset()
	_said.clear()
	_miss_times.clear()
	_run_start_best = best_m
	_recover_to = 0.0


func _say_once(key: String) -> void:
	if _said.has(key) or _autotest:
		return
	_said[key] = true
	voice.event(key)


func _update_voice(delta: float, h: float, z: int) -> void:
	if _autotest:
		return
	voice.tick(delta, z, player)
	if _recover_to > 0.0 and h >= _recover_to:
		_recover_to = 0.0
		voice.event("recover")
	if _run_start_best > 30.0 and h > _run_start_best + 2.0:
		_say_once("new_best")
	if h > Zones.height_m(Zones.SUMMIT_Y) - 40.0:
		_say_once("summit")
	if _smoke_warned:
		_say_once("smoke")
	# sparks while a stone hook skids
	_spark_t -= delta
	if player.brake_slip > 60.0 and _spark_t <= 0.0:
		_spark_t = 0.05
		fx.sparks(player.anchor_world, (player.global_position - player.anchor_world).normalized(), Color(1.0, 0.65, 0.3), 3)
		cam.add_trauma(0.03)


## ---------------------------------------------------------------- persistence

func _load_best() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_m = float(cfg.get_value("best", "height", 0.0))
		tags_best = int(cfg.get_value("achievements", "tags_best", 0))
		for id in cfg.get_value("achievements", "unlocked", []):
			unlocked[String(id)] = true


func _save_achievements() -> void:
	if _autotest:
		return
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("achievements", "unlocked", unlocked.keys())
	cfg.set_value("achievements", "tags_best", tags_best)
	cfg.save(SAVE_PATH)


## ---------------------------------------------------------------- crew tags & achievements

func _tag_count() -> int:
	var n := 0
	for tg: CrewTag in level.tags:
		if tg.taken:
			n += 1
	return n


func _check_tags(p: Vector2) -> void:
	for tg: CrewTag in level.tags:
		if not tg.taken and p.distance_to(tg.grab_point()) < CrewTag.PICK_RADIUS:
			_take_tag(tg)


func _take_tag(tg: CrewTag) -> void:
	tg.set_taken(true, true)
	var n := _tag_count()
	Sfx.play_at("clank_small", tg.global_position, -2.0, 2.2)
	Sfx.play_at("pickup", tg.global_position, -4.0, 1.6)
	fx.sparks(tg.grab_point(), Vector2.UP, Color(1.0, 0.85, 0.45), 14)
	hud.tags = n
	hud.show_toast("CREW TAG  %d / %d" % [n, Achievements.TAG_COUNT], tg.crew_name)
	if n > tags_best:
		tags_best = n
		_save_achievements()
	if n >= Achievements.TAG_COUNT:
		voice.event("tag_all")
		_unlock("roll_call")
	else:
		voice.event("tag")
	if Settings.autosave:
		_save_run()


func _unlock(id: String) -> void:
	if unlocked.has(id) or Achievements.info(id).is_empty():
		return
	unlocked[id] = true
	_new_unlocks.append(id)
	_save_achievements()
	if state == State.PLAYING:
		var a := Achievements.info(id)
		hud.show_toast("ACHIEVEMENT  /  " + String(a.name), String(a.desc), true)
		Sfx.play("summit", -14.0, 1.5)


func _achievement_rows() -> Array:
	var rows := []
	for a in Achievements.LIST:
		var note := ""
		if a.id == "roll_call" and not unlocked.has(a.id):
			note = "best climb: %d / %d" % [tags_best, Achievements.TAG_COUNT]
		rows.append({"name": a.name, "desc": a.desc, "done": unlocked.has(a.id), "note": note})
	return rows


func _save_best() -> void:
	if _autotest:
		return
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("best", "height", best_m)
	cfg.save(SAVE_PATH)


func _save_run() -> void:
	if _summit_reached or _autotest:
		return
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("best", "height", best_m)
	cfg.set_value("run", "active", true)
	cfg.set_value("run", "layout", LAYOUT_VERSION)
	cfg.set_value("run", "pos", player.global_position)
	cfg.set_value("run", "vel", player.linear_velocity)
	cfg.set_value("run", "time", run_time)
	cfg.set_value("run", "falls", falls)
	cfg.set_value("run", "fallen", fallen_m)
	var taken := []
	for tg: CrewTag in level.tags:
		if tg.taken:
			taken.append(tg.index)
	cfg.set_value("run", "tags", taken)
	cfg.save(SAVE_PATH)


func _has_saved_run() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return false
	# a climb saved in an older version of the level can't be resumed in this one
	return bool(cfg.get_value("run", "active", false)) and int(cfg.get_value("run", "layout", 1)) == LAYOUT_VERSION


func _load_run() -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK or not _has_saved_run():
		return false
	_build_level()
	var pos: Vector2 = cfg.get_value("run", "pos", level.start_pos)
	var vel: Vector2 = cfg.get_value("run", "vel", Vector2.ZERO)
	player.teleport(pos, vel)
	run_time = float(cfg.get_value("run", "time", 0.0))
	falls = int(cfg.get_value("run", "falls", 0))
	fallen_m = float(cfg.get_value("run", "fallen", 0.0))
	for i in cfg.get_value("run", "tags", []):
		if int(i) >= 0 and int(i) < level.tags.size():
			level.tags[int(i)].set_taken(true)
	hud.tags = _tag_count()
	_new_unlocks.clear()
	_hints = Zones.height_m(pos.y) < 25.0
	_summit_reached = false
	return true


func _clear_saved_run() -> void:
	if _autotest:
		return
	var cfg := ConfigFile.new()
	cfg.load(SAVE_PATH)
	cfg.set_value("run", "active", false)
	cfg.save(SAVE_PATH)


## ---------------------------------------------------------------- automated checks

func _selftest() -> void:
	print("[selftest] building level")
	state = State.PLAYING
	_autotest = true
	player.controls_enabled = true
	await get_tree().create_timer(0.5).timeout
	print("[selftest] start y=%.1f grounded=%s" % [player.global_position.y, player.grounded])
	# Aim at the first girder and hang on.
	player.aim_world = Vector2(380, -240)
	Input.action_press("grapple")
	await get_tree().create_timer(0.4).timeout
	print("[selftest] hook state=%d rope=%.1f" % [player.hook_state, player.rope_len])
	Input.action_press("reel_in")
	await get_tree().create_timer(1.2).timeout
	Input.action_release("reel_in")
	print("[selftest] after reel y=%.1f (should be near -230)" % player.global_position.y)
	# pump a swing
	for i in 6:
		Input.action_press("swing_right")
		await get_tree().create_timer(0.55).timeout
		Input.action_release("swing_right")
		Input.action_press("swing_left")
		await get_tree().create_timer(0.55).timeout
		Input.action_release("swing_left")
	print("[selftest] swinging pos=%s vel=%s" % [player.global_position, player.linear_velocity])
	Input.action_release("grapple")
	await get_tree().create_timer(2.0).timeout
	print("[selftest] after release pos=%s grounded=%s" % [player.global_position, player.grounded])
	# a sideways vent shoves the worker
	player.teleport(Vector2(1400, -6150))
	var x0 := player.global_position.x
	for i in 300:
		await get_tree().physics_frame
		player.teleport(Vector2(player.global_position.x, -6150), Vector2(player.linear_velocity.x, 0))   # hold it in the jet's height
	print("[selftest] side vent: moved %.0f px left over 2.5 s" % (x0 - player.global_position.x))
	# vent test
	player.teleport(Vector2(1195, -5580))
	var min_y := player.global_position.y
	for i in 400:
		await get_tree().physics_frame
		min_y = minf(min_y, player.global_position.y)
	print("[selftest] vent: lowest y reached %.1f (start -5580)" % min_y)
	# stone wall brake: falling fast beside the outer wall, hook the wall
	player.teleport(Vector2(140, -3300), Vector2(0, 1100))
	player.aim_world = Vector2(40, -3520)
	Input.action_press("grapple")
	await get_tree().create_timer(0.25).timeout
	print("[selftest] brake: attached=%s brake=%s rope=%.0f" % [player.hook_state == Player.Hook.ATTACHED, player.anchor_brake, player.rope_len])
	var y0 := player.global_position.y
	for i in 6:
		await get_tree().create_timer(0.25).timeout
		print("   t=%.2f rope=%.0f v=%.0f slip=%.0f att=%s" % [0.25 * (i + 1), player.rope_len, player.linear_velocity.length(), player.brake_slip, player.hook_state == Player.Hook.ATTACHED])
	print("[selftest] brake: dropped %.0f px in 1.5 s, speed %.0f, still attached=%s (free fall would be ~2700 px)" % [
		player.global_position.y - y0, player.linear_velocity.length(), player.hook_state == Player.Hook.ATTACHED])
	Input.action_press("reel_in")
	var y1 := player.global_position.y
	await get_tree().create_timer(1.0).timeout
	Input.action_release("reel_in")
	print("[selftest] brake: reel-in moved %.0f px (should be ~0)" % (y1 - player.global_position.y))
	Input.action_release("grapple")
	# warehouse crane: from the crane landing, hook it as it passes
	var crane: Mover = null
	for n in level.get_children():
		if n is Mover and (n as Mover).style == Mover.Style.TROLLEY and n.global_position.y > -2600.0:
			crane = n
	var hooked := 0
	for tries in 3:
		player.teleport(level.crane_test_spot)
		var waited := 0.0
		while crane.global_position.distance_to(player.global_position) > 300.0 and waited < 10.0:
			await get_tree().physics_frame
			waited += 1.0 / 60.0
		player.aim_world = crane.global_position
		await get_tree().physics_frame
		await get_tree().physics_frame
		var pr0 := player.probe_aim()
		Input.action_press("grapple")
		await get_tree().create_timer(0.5).timeout
		if player.hook_state == Player.Hook.ATTACHED:
			hooked += 1
		else:
			print("   crane miss: crane=%s player=%s probe valid=%s hit=%s body=%s" % [crane.global_position, player.global_position, pr0.valid, pr0.point, pr0.body])
		Input.action_release("grapple")
		await get_tree().create_timer(2.0).timeout
	print("[selftest] crane: hooked %d of 3" % hooked)
	# a sheared Chimney bolt: tears out about a second after you hook it, then comes back
	var weak: WeakHold = null
	for ch in level.get_children():
		if ch is WeakHold and (ch as WeakHold).kind == WeakHold.Kind.BOLT and ch.position.distance_to(Vector2(760, -23620)) < 2.0:
			weak = ch
	player.teleport(weak.position + Vector2(0, 200))
	player.aim_world = weak.position
	await get_tree().physics_frame
	Input.action_press("grapple")
	var held := 0.0
	var caught := false
	while held < 4.0:
		await get_tree().physics_frame
		held += 1.0 / Engine.physics_ticks_per_second
		if player.hook_state == Player.Hook.ATTACHED:
			caught = true
		elif caught:
			break
	Input.action_release("grapple")
	await get_tree().create_timer(WeakHold.RESPAWN_TIME + 0.5).timeout
	print("[selftest] weak bolt: hooked=%s tore out after %.2f s, back after respawn=%s" % [caught, held, weak.can_grapple()])
	# aim assist: aim a little beside a shaft bolt
	player.teleport(Vector2(800, -8900))
	player.aim_world = Vector2(800 + 30, -9140)
	await get_tree().physics_frame
	var pr := player.probe_aim()
	print("[selftest] assist: valid=%s assisted=%s point=%s" % [pr.valid, pr.assisted, pr.point])
	print("[selftest] done")
	get_tree().quit()


func _routecheck() -> void:
	_autotest = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	var t0 := Time.get_ticks_msec()
	var space := world.get_world_2d().direct_space_state
	var rc := RouteCheck.new(level, space)
	var res := rc.run(level.start_pos + Vector2(0, -2), Zones.SUMMIT_Y - 8.0, true)
	print("[route] ok=%s best=%s (%.0f m)  stands=%d anchors=%d  %d ms" % [res.ok, res.best_p, Zones.height_m(res.best_y),
		rc.stands.size(), rc.anchors.size(), Time.get_ticks_msec() - t0])
	# group stuck spots into platforms so the report stays short
	var spots := {}
	for s: Vector2 in res.stuck:
		var k := Vector2i(int(s.y), int(s.x / 150.0))
		spots[k] = s
	print("[route] stuck stands: %d" % res.stuck.size())
	for k in spots:
		print("[route]   stuck near %s" % spots[k])
	# crew tags: each must be reachable, and off the main route (a detour, not a freebie)
	for tg: CrewTag in level.tags:
		var gp := tg.grab_point()
		var r := rc.reach_point(level.start_pos + Vector2(0, -2), gp)
		var near := INF
		for n in res.path:
			var np: Vector2 = rc.stands[n] if n >= 0 else rc.anchors[-n - 1]
			near = minf(near, np.distance_to(gp))
		print("[route] tag %d %-30s reachable=%s via %s (%.0f px)  nearest route node %.0f px" % [
			tg.index + 1, tg.crew_name, r.ok, r.via, r.dist, near])
	# every place the worker can come to rest
	var t1 := Time.get_ticks_msec()
	var fast := OS.has_environment("DW_FAST")
	var rests: Array[Vector2] = []
	if not fast:
		rests = rc.rest_spots()
	var pk := rc.pockets(rests)
	print("[route] resting-place traps (no way on up): %d" % pk.size())
	for q: Vector2 in pk:
		print("[route]   trap at %s" % q)
	print("[route] wedge spots (a foot jams in a seam): %d" % rc.wedges.size())
	for q: Vector2 in rc.wedges:
		print("[route]   wedge at %s" % q)
	# the hook rule: from every spot, a real hook shot reaches a fixed hold above
	var nh: Array[Vector2] = []
	if not fast:
		nh = rc.no_hold_spots(rests)
	var nh_groups := {}
	for q: Vector2 in nh:
		nh_groups[Vector2i(int(q.y), int(q.x / 120.0))] = q
	print("[route] spots with no hold in reach above: %d  (%d ms)" % [nh.size(), Time.get_ticks_msec() - t1])
	for k in nh_groups:
		print("[route]   no hold above %s" % nh_groups[k])
	# one way up: no stage has a second route that avoids the main route's holds
	var path: Array[int] = res.path
	var used_all := {}
	for zi in Zones.LIST.size() - 1:
		var z: Dictionary = Zones.LIST[zi]
		var entry := 0
		var found := false
		for n in path:
			var np: Vector2 = rc.stands[n] if n >= 0 else rc.anchors[-n - 1]
			if np.y <= z.bottom and np.y > z.top:
				entry = n
				found = true
				break
		if not found:
			print("[route] stage %s: route never stands in it" % z.name)
			continue
		var two := rc.two_routes(entry, float(z.top))
		if two.a:
			used_all.merge(two.owners)
		print("[route] stage %-14s one way only: %s%s" % [z.name, not two.b, "" if not two.b else "  (a second way exists)"])
		if two.b and two.a:
			var pts := []
			for q: Vector2 in two.a_path:
				pts.append("(%d,%d)" % [q.x, q.y])
			print("[route]     route A: %s" % " ".join(pts))
			pts.clear()
			for q: Vector2 in two.b_path:
				pts.append("(%d,%d)" % [q.x, q.y])
			print("[route]     route B: %s" % " ".join(pts))
	if OS.has_environment("DW_UNUSED"):
		for hi in level.static_holds.size():
			if not used_all.has(hi):
				var r: Rect2 = level.static_holds[hi]
				print("[route] unused hold %s" % [r])
	get_tree().quit()


func _flowtest() -> void:
	print("[flow] fresh boot: best=%.0f has save=%s continue shown=%s" % [best_m, _has_saved_run(), menus._continue_btn.visible])
	_enter_menu()
	print("[flow] menu on boot: continue shown=%s best label='%s'" % [menus._continue_btn.visible, menus._best_label.text])
	await get_tree().create_timer(1.0).timeout
	_on_new_climb()
	await get_tree().create_timer(3.0).timeout
	print("[flow] intro state=%d cine=%.2f cam_y=%.0f" % [state, overlay.cine, cam.get_screen_center_position().y])
	_skip_down = true          # hold a key to skip it
	await get_tree().create_timer(1.5).timeout
	_skip_down = false
	print("[flow] intro skipped: state=%d controls=%s pos=%s" % [state, player.controls_enabled, player.global_position])
	await get_tree().create_timer(1.0).timeout
	_pause()
	print("[flow] paused=%s state=%d" % [get_tree().paused, state])
	_resume()
	print("[flow] resumed paused=%s" % get_tree().paused)
	player.teleport(Vector2(1000, -3000))
	await get_tree().create_timer(3.0).timeout
	print("[flow] falls=%d fallen=%.0f" % [falls, fallen_m])
	# crew tags: grab two by touching them, then the save keeps them
	if "--tagshots" in OS.get_cmdline_user_args():
		for i in level.tags.size():
			player.teleport(level.tags[i].global_position + Vector2(-150, 60))
			player.freeze = true
			cam.snap_to(level.tags[i].global_position + Vector2(-60, 0))
			await get_tree().create_timer(0.8).timeout
			get_viewport().get_texture().get_image().save_png("user://shot_tag_%d.png" % i)
			player.freeze = false
	for i in 2:
		player.teleport(level.tags[i].grab_point() + Vector2(0, 8))
		await get_tree().process_frame
		await get_tree().process_frame
	if "--tagshots" in OS.get_cmdline_user_args():
		await get_tree().create_timer(0.4).timeout
		get_viewport().get_texture().get_image().save_png("user://shot_toast.png")
	print("[flow] tags taken=%d hud=%d toast=%s best tags=%d" % [_tag_count(), hud.tags, hud._toasts.size() > 0, tags_best])
	player.teleport(Vector2(1000, -3000))
	await get_tree().create_timer(1.0).timeout
	# a long drop: pretend the last solid footing was 5000 px up
	player.teleport(level.start_pos)
	await get_tree().create_timer(0.5).timeout
	_last_stable_y = level.start_pos.y - 5000.0
	_stable_t = 0.0
	await get_tree().create_timer(0.6).timeout
	print("[flow] long fall: falls=%d long_way=%s" % [falls, unlocked.has("long_way")])
	_on_main_menu()
	print("[flow] menu, has save=%s" % _has_saved_run())
	menus._main.get_meta("first_btn").pressed.emit()
	print("[flow] new climb asks first: confirm=%s title='%s'" % [menus._confirm.visible, menus._confirm_title.text])
	if "--tagshots" in OS.get_cmdline_user_args():
		await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("user://shot_confirm.png")
	menus._cancel_confirm()
	print("[flow] cancelled: main=%s state=%d" % [menus._main.visible, state])
	menus.achievements_pressed.emit()
	print("[flow] achievements screen=%s rows=%d" % [menus._achievements.visible, _achievement_rows().size()])
	if "--tagshots" in OS.get_cmdline_user_args():
		await get_tree().process_frame
		await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("user://shot_ach.png")
	menus._close_achievements()
	_on_continue()
	print("[flow] continued at %s tags=%d" % [player.global_position, _tag_count()])
	# fly out of the hatch far too fast (this used to send you back to the start)
	player.teleport(Vector2(840, Zones.SUMMIT_Y + 170.0), Vector2(150, -2600))
	await get_tree().create_timer(0.6).timeout
	print("[flow] launched: pos=%s summit=%s" % [player.global_position, _summit_reached])
	await get_tree().create_timer(5.4).timeout
	print("[flow] ending cutscene running=%s sitting=%s cine=%.2f dawn=%.2f pos=%s" % [_cine_on, player.sitting, overlay.cine, background.dawn, player.global_position])
	_skip_down = true
	await get_tree().create_timer(1.5).timeout
	_skip_down = false
	if "--tagshots" in OS.get_cmdline_user_args():
		await get_tree().create_timer(0.5).timeout
		get_viewport().get_texture().get_image().save_png("user://shot_card.png")
	print("[flow] ending state=%d best=%.0f card=%s earned='%s' unlocked=%s" % [state, best_m, menus.is_open(), menus._ending_earned.text, unlocked.keys()])
	_on_restart()
	var saved := ConfigFile.new()
	saved.load(SAVE_PATH)
	print("[flow] restarted pos=%s state=%d (intro=%d) best=%.0f saved best=%.0f hud best=%.0f" % [player.global_position, state,
		State.INTRO, best_m, float(saved.get_value("best", "height", -1.0)), hud.best_m])
	# restart from the pause menu, mid-climb
	_skip_down = true
	await get_tree().create_timer(2.5).timeout
	_skip_down = false
	player.teleport(Vector2(1000, -3000))
	await get_tree().create_timer(1.0).timeout
	_pause()
	print("[flow] paused mid-climb best=%.0f" % best_m)
	_on_restart()
	await get_tree().create_timer(0.5).timeout
	print("[flow] restart from pause: paused=%s state=%d best=%.0f has save=%s" % [get_tree().paused, state, best_m, _has_saved_run()])
	get_tree().quit()


## Frame cost through the whole climb, uncapped: where the game gets slow.
func _perftest() -> void:
	_autotest = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	menus.hide_all()
	cam.free_mode = false
	hud.visible = true
	state = State.PLAYING
	player.controls_enabled = true
	print("[perf] nodes=%d" % get_tree().get_node_count())
	var worst := 0.0
	var y := -20.0
	while y > Zones.SUMMIT_Y:
		var spot := Vector2(800, y)
		player.teleport(spot)
		player.freeze = true
		cam.snap_to(spot)
		await get_tree().create_timer(0.3).timeout
		var frames := 0
		var t0 := Time.get_ticks_usec()
		var slowest := 0.0
		var last := t0
		while Time.get_ticks_usec() - t0 < 700000:
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			slowest = maxf(slowest, (now - last) / 1000.0)
			last = now
			frames += 1
		var avg := (Time.get_ticks_usec() - t0) / 1000.0 / frames
		worst = maxf(worst, avg)
		print("[perf] y=%6d %-14s avg %5.2f ms (%4d fps) slowest %5.1f ms  proc %.2f phys %.2f draw calls %d objs %d bodies %d" % [y, Zones.LIST[Zones.index_at(y)].name, avg, int(1000.0 / avg), slowest,
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
			Performance.get_monitor(Performance.PHYSICS_2D_ACTIVE_OBJECTS)])
		y -= 1200.0
	# what costs the most, at the slowest spot
	var spot2 := Vector2(800, -10820)
	player.teleport(spot2)
	cam.snap_to(spot2)
	var parts := {"background": [background], "overlay": [overlay], "hud": [hud], "lamps": [], "blocks": [], "decor": [], "lights only": []}
	for ch in level.get_children():
		if ch is Lamp:
			parts.lamps.append(ch)
			parts["lights only"].append(ch._light)
		elif ch is Block:
			parts.blocks.append(ch)
		elif ch is Decor:
			parts.decor.append(ch)
	for key in ["none"] + parts.keys():
		var hidden: Array = [] if key == "none" else parts[key]
		for n in hidden:
			n.visible = false
		await get_tree().create_timer(0.3).timeout
		var fr := 0
		var t1 := Time.get_ticks_usec()
		while Time.get_ticks_usec() - t1 < 600000:
			await get_tree().process_frame
			fr += 1
		print("[perf]   without %-12s avg %5.2f ms  draw calls %d" % [key, (Time.get_ticks_usec() - t1) / 1000.0 / fr, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
		for n in hidden:
			n.visible = true
	player.freeze = false
	print("[perf] worst avg %.2f ms" % worst)
	get_tree().quit()


func _screenshots() -> void:
	_autotest = true
	_enter_menu()
	await get_tree().create_timer(2.5).timeout
	get_viewport().get_texture().get_image().save_png("user://shot_menu.png")
	print("[shots] menu, window=%s" % DisplayServer.window_get_size())
	menus.hide_all()
	cam.free_mode = false
	hud.visible = true
	state = State.PLAYING
	player.controls_enabled = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var spots := [Vector2(330, -20), Vector2(1100, -815), Vector2(900, -2712), Vector2(700, -3815),
		Vector2(830, -5815), Vector2(1480, -8580), Vector2(900, -9375), Vector2(1300, -12575), Vector2(800, -15115),
		Vector2(1350, -18165), Vector2(1300, -21010), Vector2(840, -25410), Vector2(830, -26415), Vector2(840, Zones.SUMMIT_Y - 30.0)]
	for i in spots.size():
		player.teleport(spots[i])
		cam.snap_to(spots[i] + Vector2(0, -70))
		cursor = Vector2(700, 200)
		await get_tree().create_timer(1.2).timeout
		player.teleport(spots[i])
		if i == 6:
			voice._say("Just stone and bolts. Small bolts.")
			voice._shown = 99.0
			voice._alpha = 1.0
		await get_tree().process_frame
		if i == 10:
			overlay.smoke = 0.95
		voice._push(player)
		await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		img.save_png("user://shot_%d.png" % i)
		print("[shots] saved %d" % i)
	# both films, a frame every few seconds (real time: the ending starts in slow motion)
	_autotest = false
	_reset_run()
	_play_intro()
	for k in 9:
		await get_tree().create_timer(4.5, true, false, true).timeout
		get_viewport().get_texture().get_image().save_png("user://shot_intro_%d.png" % k)
	_skip_down = true
	await get_tree().create_timer(1.5, true, false, true).timeout
	_skip_down = false
	player.teleport(Vector2(840, Zones.SUMMIT_Y + 170.0), Vector2(150, -2600))
	await get_tree().create_timer(0.15, true, false, true).timeout
	for k in 10:
		await get_tree().create_timer(0.6 if k == 0 else 4.3, true, false, true).timeout
		get_viewport().get_texture().get_image().save_png("user://shot_end_%d.png" % k)
	get_viewport().get_texture().get_image().save_png("user://shot_cine.png")
	print("[shots] cine sitting=%s dawn=%.2f" % [player.sitting, background.dawn])
	get_tree().quit()


## Close-ups of the worker in each pose (dev check of the character art).
func _workershots() -> void:
	_autotest = true
	state = State.PLAYING
	player.controls_enabled = true
	hud.visible = false
	cam.free_mode = true
	cam.free_zoom = 3.2
	var k := 0
	var poses := [["stand", Vector2(1, 0)], ["walk", Vector2.ZERO], ["hang", Vector2.ZERO], ["swing", Vector2.ZERO], ["fly", Vector2.ZERO], ["sit", Vector2.ZERO]]
	for pose in poses:
		match pose[0]:
			"stand":
				player.aim_world = player.global_position + Vector2(120, -40)
				await get_tree().create_timer(0.6).timeout
			"walk":
				Input.action_press("swing_right")
				await get_tree().create_timer(0.45).timeout
			"hang":
				Input.action_release("swing_right")
				player.teleport(Vector2(380, -10))
				await get_tree().create_timer(0.3).timeout
				player.aim_world = Vector2(380, -240)
				Input.action_press("grapple")
				await get_tree().create_timer(0.3).timeout
				Input.action_press("reel_in")
				await get_tree().create_timer(0.8).timeout
				Input.action_release("reel_in")
				await get_tree().create_timer(0.8).timeout
			"swing":
				for i in 3:
					Input.action_press("swing_right")
					await get_tree().create_timer(0.55).timeout
					Input.action_release("swing_right")
					Input.action_press("swing_left")
					await get_tree().create_timer(0.55).timeout
					Input.action_release("swing_left")
				Input.action_press("swing_right")
				await get_tree().create_timer(0.3).timeout
				Input.action_release("swing_right")
			"fly":
				Input.action_release("grapple")
				await get_tree().create_timer(0.15).timeout
			"sit":
				player.teleport(Vector2(600, -10))
				await get_tree().create_timer(0.5).timeout
				player.sitting = true
				player.facing = 1.0
				await get_tree().create_timer(0.2).timeout
		cam.snap_to(player.global_position + Vector2(0, -12))
		cam.free_target = player.global_position + Vector2(0, -12)
		await get_tree().process_frame
		await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("user://shot_w_%d.png" % k)
		k += 1
	get_tree().quit()