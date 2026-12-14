class_name HUD
extends Control
## Minimal in-game UI: height, personal best, a slim altitude rail,
## zone titles, fall notices, context prompts and the crosshair.

var height_m := 0.0
var best_m := 0.0
var cursor := Vector2.ZERO
var cursor_state := 0       # 0 none, 1 valid, 2 invalid surface, 3 out of range, 4 stone (brake only)
var voice_text := ""
var voice_full := ""
var voice_alpha := 0.0
var voice_pos := Vector2.ZERO
var show_cursor := true
var prompt := ""
var prompt_pos := Vector2.ZERO
var hints_alpha := 0.0
var _zone_title := ""
var _zone_sub := ""
var _zone_t := 0.0
var _fall_text := ""
var _fall_t := 0.0
var _font: Font
var _time := 0.0
var tags := 0                 # crew tags found this climb
var _toasts: Array[Dictionary] = []   # {title, sub, gold}; the front one shows
var _toast_t := 0.0
const TOAST_TIME := 4.5


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = UITheme.font()


func show_zone(title: String, sub: String) -> void:
	_zone_title = title
	_zone_sub = sub
	_zone_t = 4.5


## A notice slid in at the top right: a crew tag found, an achievement earned.
func show_toast(title: String, sub: String, gold := false) -> void:
	_toasts.append({"title": title, "sub": sub, "gold": gold})
	if _toasts.size() == 1:
		_toast_t = TOAST_TIME


func show_fall(meters: float) -> void:
	_fall_text = "-%d m" % int(meters)
	_fall_t = 3.0


func _process(delta: float) -> void:
	_time += delta
	_zone_t = maxf(0.0, _zone_t - delta)
	_fall_t = maxf(0.0, _fall_t - delta)
	if not _toasts.is_empty():
		_toast_t -= delta
		if _toast_t <= 0.0:
			_toasts.pop_front()
			_toast_t = TOAST_TIME
	queue_redraw()


func _draw() -> void:
	var vp := get_viewport_rect().size
	# height + best
	var hcol := Color(0.9, 0.87, 0.8, 0.9)
	draw_string(_font, Vector2(34, vp.y - 50), "%d" % int(height_m), HORIZONTAL_ALIGNMENT_LEFT, -1, 44, hcol)
	var w := _font.get_string_size("%d" % int(height_m), HORIZONTAL_ALIGNMENT_LEFT, -1, 44).x
	draw_string(_font, Vector2(40 + w, vp.y - 50), "m", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(hcol, 0.6))
	draw_string(_font, Vector2(36, vp.y - 24), "BEST  %d m" % int(best_m), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.65, 0.3, 0.75))
	if tags > 0:
		var bw := _font.get_string_size("BEST  %d m" % int(best_m), HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_string(_font, Vector2(36 + bw + 24, vp.y - 24), "TAGS  %d / 5" % tags, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.85, 0.45, 0.75))
	if not _toasts.is_empty():
		_draw_toast(vp)
	if _fall_t > 0.0:
		var a := clampf(_fall_t, 0.0, 1.0)
		draw_string(_font, Vector2(40 + w + 34, vp.y - 50), _fall_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1.0, 0.35, 0.25, a * 0.85))
	# altitude rail
	var rx := vp.x - 26.0
	var rt := 60.0
	var rb := vp.y - 60.0
	draw_line(Vector2(rx, rt), Vector2(rx, rb), Color(1, 1, 1, 0.12), 2.0)
	var total := Zones.height_m(Zones.SUMMIT_Y)
	for z in Zones.LIST:
		var zm := clampf(Zones.height_m(z.bottom) / total, 0.0, 1.0)
		var zy := lerpf(rb, rt, zm)
		draw_line(Vector2(rx - 5, zy), Vector2(rx + 5, zy), Color(1, 1, 1, 0.25), 1.0)
	var by := lerpf(rb, rt, clampf(best_m / total, 0.0, 1.0))
	draw_line(Vector2(rx - 7, by), Vector2(rx + 7, by), Color(1.0, 0.6, 0.25, 0.85), 2.0)
	var py := lerpf(rb, rt, clampf(height_m / total, 0.0, 1.0))
	draw_circle(Vector2(rx, py), 4.0, Color(0.95, 0.95, 0.9, 0.95))
	draw_circle(Vector2(rx, rt), 3.0, Color(1.0, 0.7, 0.4, 0.6 + 0.3 * sin(_time * 3.0)))
	# zone banner
	if _zone_t > 0.0:
		var a2 := clampf(minf(_zone_t, 4.5 - _zone_t) * 1.2, 0.0, 1.0)
		var ts := _font.get_string_size(_zone_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 40)
		draw_string(_font, Vector2((vp.x - ts.x) * 0.5, vp.y * 0.2), _zone_title, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(0.95, 0.9, 0.82, a2 * 0.9))
		var ss := _font.get_string_size(_zone_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 18)
		draw_string(_font, Vector2((vp.x - ss.x) * 0.5, vp.y * 0.2 + 30), _zone_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.8, 0.75, 0.7, a2 * 0.7))
		draw_line(Vector2(vp.x * 0.5 - 80, vp.y * 0.2 + 44), Vector2(vp.x * 0.5 + 80, vp.y * 0.2 + 44), Color(1.0, 0.55, 0.2, a2 * 0.6), 1.0)
	# control hints (only at the very start of a climb)
	if hints_alpha > 0.01:
		var lines := [
			"HOLD LEFT MOUSE  fire & hang on   |   RELEASE  let go",
			"W / SPACE  reel in    S  reel out    WHEEL  fine reel",
			"A / D  pump the swing (shuffle when standing)",
			"STONE WALLS  hook them to slow a fall: no swinging, no reeling in",
		]
		for i in lines.size():
			var s: String = lines[i]
			var sz := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 17)
			draw_string(_font, Vector2((vp.x - sz.x) * 0.5, vp.y - 120 + i * 24), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(0.85, 0.82, 0.75, hints_alpha * 0.75))
	# context prompt (e.g. over a crate)
	if prompt != "":
		var psz := _font.get_string_size(prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
		draw_string(_font, prompt_pos - Vector2(psz.x * 0.5, 0), prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.85, 0.5, 0.85))
	# inner monologue, above the worker
	if voice_alpha > 0.01 and voice_full != "":
		var fs := 16
		var full := _font.get_string_size(voice_full, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var bp := Vector2(voice_pos.x - full.x * 0.5, voice_pos.y - 6.0)
		bp.x = clampf(bp.x, 16.0, vp.x - full.x - 16.0)
		bp.y = clampf(bp.y, 40.0, vp.y - 140.0)
		var box := Rect2(bp + Vector2(-10, -full.y + 2), full + Vector2(20, 8))
		draw_rect(box, Color(0.03, 0.03, 0.04, 0.55 * voice_alpha))
		draw_line(box.position + Vector2(0, box.size.y), box.end, Color(1.0, 0.7, 0.35, 0.35 * voice_alpha), 1.0)
		draw_string(_font, bp, voice_text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.93, 0.9, 0.84, 0.95 * voice_alpha))
	# crosshair
	if show_cursor:
		var c := cursor
		var col := Color(0.9, 0.9, 0.9, 0.8)
		match cursor_state:
			1: col = Color(0.55, 0.95, 1.0, 0.95)
			2: col = Color(1.0, 0.4, 0.3, 0.9)
			3: col = Color(0.7, 0.7, 0.7, 0.5)
			4: col = Color(1.0, 0.72, 0.3, 0.9)
		draw_arc(c, 7.0, 0, TAU, 20, col, 1.4, true)
		for i in 4:
			var a3 := i * PI * 0.5
			var o := Vector2(cos(a3), sin(a3))
			draw_line(c + o * 10.0, c + o * 15.0, col, 1.4, true)
		draw_circle(c, 1.4, col)


func _draw_toast(vp: Vector2) -> void:
	var t: Dictionary = _toasts[0]
	var age := TOAST_TIME - _toast_t
	var a := clampf(minf(age * 3.0, _toast_t * 1.5), 0.0, 1.0)
	var slide := (1.0 - clampf(age * 4.0, 0.0, 1.0)) * 40.0
	var accent := Color(1.0, 0.78, 0.3) if t.gold else Color(0.95, 0.8, 0.5)
	var ts := _font.get_string_size(t.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20)
	var ss := _font.get_string_size(t.sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 15)
	var w := maxf(ts.x, ss.x) + 40.0
	var box := Rect2(vp.x - w - 50.0 + slide, 40.0, w, 62.0)
	draw_rect(box, Color(0.04, 0.035, 0.03, 0.78 * a))
	draw_rect(Rect2(box.position, Vector2(4, box.size.y)), Color(accent, 0.9 * a))
	if t.gold:
		draw_rect(box, Color(accent, 0.35 * a), false, 1.0)
	draw_string(_font, box.position + Vector2(20, 26), t.title, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(accent, a))
	draw_string(_font, box.position + Vector2(20, 49), t.sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(0.85, 0.82, 0.76, 0.85 * a))