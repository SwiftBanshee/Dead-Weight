class_name Menus
extends Control
## Main menu, settings, pause, restart confirmation and the ending screen.

signal continue_pressed
signal new_climb_pressed
signal resume_pressed
signal restart_confirmed
signal main_menu_pressed
signal quit_pressed
signal save_pressed
signal achievements_pressed

var _main: Control
var _settings: Control
var _pause: Control
var _confirm: Control
var _ending: Control
var _achievements: Control
var _ach_list: VBoxContainer
var _ending_earned: Label
var _confirm_title: Label
var _confirm_body: Label
var _confirm_from: Control         # where CANCEL goes back to
var _new_needs_confirm := false
var _continue_btn: Button
var _ending_stats: Label
var _pause_stats: Label
var _save_note: Label
var _best_label: Label
var _settings_return: Control
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UITheme.theme()
	_font = UITheme.font()
	_build_main()
	_build_settings()
	_build_pause()
	_build_confirm()
	_build_ending()
	_build_achievements()
	hide_all()


## ---------------------------------------------------------------- public

func hide_all() -> void:
	for c in [_main, _settings, _pause, _confirm, _ending, _achievements]:
		c.visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_main(has_save: bool, best: float) -> void:
	hide_all()
	_main.visible = true
	_continue_btn.visible = has_save
	_new_needs_confirm = has_save or best > 0.5
	_best_label.text = "PERSONAL BEST  %d m" % int(best) if best > 0.5 else ""
	mouse_filter = Control.MOUSE_FILTER_STOP
	(_continue_btn if has_save else _main.get_meta("first_btn")).grab_focus()


func show_pause(stats: String) -> void:
	hide_all()
	_pause_stats.text = stats
	_save_note.text = "climb autosaves" if Settings.autosave else "autosave is off: save before you leave"
	_save_note.modulate = Color(1, 1, 1, 0.6)
	_pause.visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	(_pause.get_meta("first_btn") as Button).grab_focus()


func show_ending(stats: String, earned: Array = []) -> void:
	hide_all()
	_ending_stats.text = stats
	_ending_earned.text = ("ACHIEVEMENTS EARNED:  " + "   /   ".join(earned)) if not earned.is_empty() else ""
	_ending.visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP


func is_open() -> bool:
	return _main.visible or _settings.visible or _pause.visible or _confirm.visible or _ending.visible or _achievements.visible


func handle_back() -> bool:
	## Esc inside menus. Returns true if handled.
	if _settings.visible:
		_close_settings()
		return true
	if _confirm.visible:
		_cancel_confirm()
		return true
	if _achievements.visible:
		_close_achievements()
		return true
	if _pause.visible:
		resume_pressed.emit()
		return true
	return false


## ---------------------------------------------------------------- builders

func _center_box(parent_name: String) -> VBoxContainer:
	var root := Control.new()
	root.name = parent_name
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	root.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 10)
	center.add_child(box)
	box.set_meta("root", root)
	return box


func _label(text: String, size: int, col := Color(0.85, 0.82, 0.76)) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(300, 46)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(func():
		Sfx.play("clank_small", -10.0, 1.4)
		cb.call())
	b.mouse_entered.connect(func(): Sfx.play("tick", -16.0, 1.3))
	parent.add_child(b)
	return b


func _spacer(parent: Control, h: float) -> void:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	parent.add_child(c)


func _build_main() -> void:
	var box := _center_box("Main")
	_main = box.get_meta("root")
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.35)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_main.add_child(shade)
	_main.move_child(shade, 0)
	box.add_child(_label("DEAD WEIGHT", 86, Color(0.95, 0.9, 0.82)))
	box.add_child(_label("A CLIMB THROUGH THE HOLLOW", 18, Color(1.0, 0.6, 0.25, 0.85)))
	_spacer(box, 36)
	_continue_btn = _button(box, "CONTINUE", func(): continue_pressed.emit())
	var first := _button(box, "NEW CLIMB", func():
		if _new_needs_confirm:
			_ask_confirm(_main, "START A NEW CLIMB?", "Your saved climb and your personal best will be wiped.\nAchievements are kept.")
		else:
			new_climb_pressed.emit())
	_main.set_meta("first_btn", first)
	_button(box, "ACHIEVEMENTS", func(): achievements_pressed.emit())
	_button(box, "SETTINGS", func(): _open_settings(_main))
	_button(box, "QUIT", func(): quit_pressed.emit())
	_spacer(box, 20)
	_best_label = _label("", 16, Color(1.0, 0.65, 0.3, 0.8))
	box.add_child(_best_label)
	box.add_child(_label("no checkpoints. no jumping. only the rope.", 14, Color(0.6, 0.6, 0.6, 0.7)))


func _slider_row(parent: Control, title: String, min_v: float, max_v: float, step: float, value: float, fmt: String, cb: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var l := Label.new()
	l.text = title
	l.custom_minimum_size = Vector2(210, 0)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(260, 24)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	var v := Label.new()
	v.custom_minimum_size = Vector2(70, 0)
	v.text = _fmt(fmt, value)
	row.add_child(v)
	s.value_changed.connect(func(x: float):
		v.text = _fmt(fmt, x)
		cb.call(x))
	parent.add_child(row)
	return s


func _fmt(fmt: String, x: float) -> String:
	if fmt == "pct":
		return "%d%%" % int(round(x * 100.0))
	return fmt % x


func _build_settings() -> void:
	var box := _center_box("Settings")
	_settings = box.get_meta("root")
	var panel := PanelContainer.new()
	box.add_child(panel)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 14)
	panel.add_child(inner)
	inner.add_child(_label("SETTINGS", 34))
	_spacer(inner, 6)
	_slider_row(inner, "Mouse sensitivity", 0.2, 3.0, 0.05, Settings.mouse_sensitivity, "%.2fx",
		func(x): Settings.mouse_sensitivity = x)
	_slider_row(inner, "Master volume", 0.0, 1.0, 0.01, Settings.master_volume, "pct",
		func(x):
			Settings.master_volume = x
			Settings.apply())
	_slider_row(inner, "Music volume", 0.0, 1.0, 0.01, Settings.music_volume, "pct",
		func(x):
			Settings.music_volume = x
			Settings.apply())
	_slider_row(inner, "Effects volume", 0.0, 1.0, 0.01, Settings.sfx_volume, "pct",
		func(x):
			Settings.sfx_volume = x
			Settings.apply()
			Sfx.play("clank_small", -8.0))
	_slider_row(inner, "Screen shake", 0.0, 1.5, 0.05, Settings.screen_shake, "%.2fx",
		func(x): Settings.screen_shake = x)
	_slider_row(inner, "Voice volume", 0.0, 1.0, 0.01, Settings.voice_volume, "pct",
		func(x):
			Settings.voice_volume = x
			Settings.apply()
			Sfx.play_syllable(randi() % 5))
	var auto := CheckButton.new()
	auto.text = "Autosave climb"
	auto.button_pressed = Settings.autosave
	auto.toggled.connect(func(on: bool): Settings.autosave = on)
	inner.add_child(auto)
	var mono := CheckButton.new()
	mono.text = "Inner monologue"
	mono.button_pressed = Settings.monologue
	mono.toggled.connect(func(on: bool): Settings.monologue = on)
	inner.add_child(mono)
	var fs := CheckButton.new()
	fs.text = "Fullscreen"
	fs.button_pressed = Settings.fullscreen
	fs.toggled.connect(func(on: bool):
		Settings.fullscreen = on
		Settings.apply())
	inner.add_child(fs)
	_spacer(inner, 6)
	var back := _button(inner, "BACK", _close_settings)
	_settings.set_meta("first_btn", back)


func _open_settings(from: Control) -> void:
	_settings_return = from
	from.visible = false
	_settings.visible = true
	(_settings.get_meta("first_btn") as Button).grab_focus()


func _close_settings() -> void:
	Settings.save_settings()
	_settings.visible = false
	if _settings_return:
		_settings_return.visible = true


func _build_pause() -> void:
	var box := _center_box("Pause")
	_pause = box.get_meta("root")
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pause.add_child(shade)
	_pause.move_child(shade, 0)
	box.add_child(_label("PAUSED", 46))
	_pause_stats = _label("", 16, Color(0.75, 0.72, 0.68))
	box.add_child(_pause_stats)
	_spacer(box, 16)
	var first := _button(box, "RESUME", func(): resume_pressed.emit())
	_pause.set_meta("first_btn", first)
	_button(box, "SAVE CLIMB", func(): save_pressed.emit())
	_button(box, "SETTINGS", func(): _open_settings(_pause))
	_button(box, "RESTART CLIMB", func():
		_ask_confirm(_pause, "RESTART FROM THE BOTTOM?", "Your current climb and your personal best will be wiped.\nAchievements are kept."))
	_button(box, "MAIN MENU", func(): main_menu_pressed.emit())
	_save_note = _label("", 14, Color(0.75, 0.72, 0.68))
	box.add_child(_save_note)


## Feedback after a manual save.
func show_saved(where_m: float) -> void:
	_save_note.text = "climb saved at %d m" % int(where_m)
	_save_note.modulate = Color(0.7, 1.0, 0.8, 1.0)


func _build_confirm() -> void:
	var box := _center_box("Confirm")
	_confirm = box.get_meta("root")
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.7)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm.add_child(shade)
	_confirm.move_child(shade, 0)
	_confirm_title = _label("", 34)
	box.add_child(_confirm_title)
	_confirm_body = _label("", 16, Color(0.75, 0.72, 0.68))
	box.add_child(_confirm_body)
	_spacer(box, 16)
	var yes := _button(box, "YES, START OVER", func(): restart_confirmed.emit())
	_confirm.set_meta("first_btn", yes)
	_button(box, "CANCEL", _cancel_confirm)


func _ask_confirm(from: Control, title: String, body: String) -> void:
	_confirm_from = from
	_confirm_title.text = title
	_confirm_body.text = body
	from.visible = false
	_confirm.visible = true
	(_confirm.get_meta("first_btn") as Button).grab_focus()


func _cancel_confirm() -> void:
	_confirm.visible = false
	if _confirm_from:
		_confirm_from.visible = true
		var b = _confirm_from.get_meta("first_btn", null)
		if b is Button and (b as Button).is_visible_in_tree():
			(b as Button).grab_focus()


func _build_ending() -> void:
	var box := _center_box("Ending")
	_ending = box.get_meta("root")
	var shade := ColorRect.new()
	shade.color = Color(0.05, 0.02, 0.0, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ending.add_child(shade)
	_ending.move_child(shade, 0)
	box.add_child(_label("OUT OF THE HOLLOW", 48, Color(1.0, 0.85, 0.6)))
	box.add_child(_label("Cold air. Real sky. The machine keeps turning below, without you.", 18, Color(0.85, 0.75, 0.65)))
	_spacer(box, 12)
	_ending_stats = _label("", 18)
	box.add_child(_ending_stats)
	_ending_earned = _label("", 16, Color(1.0, 0.8, 0.35, 0.95))
	box.add_child(_ending_earned)
	_spacer(box, 20)
	_button(box, "CLIMB AGAIN", func(): restart_confirmed.emit())
	_button(box, "MAIN MENU", func(): main_menu_pressed.emit())


## ---------------------------------------------------------------- achievements

func _build_achievements() -> void:
	var box := _center_box("Achievements")
	_achievements = box.get_meta("root")
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_achievements.add_child(shade)
	_achievements.move_child(shade, 0)
	var panel := PanelContainer.new()
	box.add_child(panel)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 12)
	panel.add_child(inner)
	inner.add_child(_label("ACHIEVEMENTS", 34))
	_spacer(inner, 4)
	_ach_list = VBoxContainer.new()
	_ach_list.add_theme_constant_override("separation", 14)
	inner.add_child(_ach_list)
	_spacer(inner, 6)
	var back := _button(inner, "BACK", _close_achievements)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_achievements.set_meta("first_btn", back)


## rows: [{name, desc, done, note}]
func show_achievements(rows: Array) -> void:
	for c in _ach_list.get_children():
		c.queue_free()
	var got := 0
	for r in rows:
		if r.done:
			got += 1
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		var mark := Label.new()
		mark.text = "*" if r.done else "-"
		mark.custom_minimum_size = Vector2(24, 0)
		mark.add_theme_font_size_override("font_size", 26)
		mark.add_theme_color_override("font_color", Color(1.0, 0.78, 0.3) if r.done else Color(0.4, 0.38, 0.36))
		row.add_child(mark)
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		var n := Label.new()
		n.text = r.name
		n.add_theme_font_size_override("font_size", 20)
		n.add_theme_color_override("font_color", Color(1.0, 0.85, 0.55) if r.done else Color(0.6, 0.58, 0.55))
		col.add_child(n)
		var d := Label.new()
		d.text = r.desc + ("     (" + r.note + ")" if r.note != "" else "")
		d.add_theme_font_size_override("font_size", 15)
		d.add_theme_color_override("font_color", Color(0.8, 0.77, 0.72) if r.done else Color(0.55, 0.53, 0.5))
		col.add_child(d)
		row.add_child(col)
		_ach_list.add_child(row)
	var total := Label.new()
	total.text = "%d of %d earned" % [got, rows.size()]
	total.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	total.add_theme_font_size_override("font_size", 14)
	total.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6, 0.8))
	_ach_list.add_child(total)
	_main.visible = false
	_achievements.visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	(_achievements.get_meta("first_btn") as Button).grab_focus()


func _close_achievements() -> void:
	_achievements.visible = false
	_main.visible = true
	(_main.get_meta("first_btn") as Button).grab_focus()