class_name Overlay
extends Node2D
## Screen-space atmosphere above the world: faint fog bands, heat tint and a vignette.
## Nothing solid is drawn in front of the world: it made the climb hard to read.

var cam_pos := Vector2.ZERO
var cam_zoom := 1.0
var time := 0.0
var flash := 0.0
var flash_color := Color(1, 1, 1)
var smoke := 0.0                 # 0..1 brake smoke
var cine := 0.0                  # letterbox bars for the cutscenes
var caption := ""
var caption_alpha := 0.0
var title_alpha := 0.0
var title_to := 0.0              # the title fades toward this
var title_sub := ""
var black := 0.0                 # fade to black, 0..1
var black_to := 0.0
var black_rate := 0.5            # per second
var skip_k := 0.0                # 0..1 how far a held skip has got
var skip_hint := 0.0             # alpha of the "hold to skip" hint
var _font: Font
var smoke_center := Vector2.ZERO # screen position of the worker (the headlamp keeps a small pocket clear)
var _fg: Array = []


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var y := 400.0
	while y > Zones.SUMMIT_Y - 500.0:
		_fg.append({"x": rng.randf_range(-200, 1800), "y": y, "w": rng.randf_range(40, 110),
			"kind": rng.randi_range(0, 1)})
		y -= rng.randf_range(700, 1300)


func _enter_tree() -> void:
	_font = UITheme.font()


func _process(delta: float) -> void:
	delta /= maxf(Engine.time_scale, 0.05)    # fades run in real time, even in slow motion
	time += delta
	flash = maxf(0.0, flash - delta * 1.2)
	black = move_toward(black, black_to, delta * black_rate)
	title_alpha = move_toward(title_alpha, title_to, delta * 0.8)
	queue_redraw()


func _draw() -> void:
	var vp := get_viewport_rect().size
	var fog: Color = Zones.blend(cam_pos.y, "fog")
	var accent: Color = Zones.blend(cam_pos.y, "accent")
	# foreground silhouettes (parallax 1.35)
	var f := 1.35
	var center := vp * 0.5
	var inside := clampf((cam_pos.y - Zones.SUMMIT_Y - 50.0) / 250.0, 0.0, 1.0)   # no machine silhouettes out under the sky
	inside = 0.0   # foreground silhouettes are off
	for e in _fg:
		if inside <= 0.0:
			break
		var sp := center + (Vector2(e.x, e.y) - cam_pos) * f * cam_zoom
		if sp.x < -300 or sp.x > vp.x + 300:
			continue
		var w: float = float(e.w) * cam_zoom
		var c := Color(0.01, 0.01, 0.015, 0.7 * inside)
		match int(e.kind):
			0:  # pillar
				draw_rect(Rect2(sp.x - w * 0.25, -10, w * 0.5, vp.y + 20), Color(c, 0.22))
			1:  # hanging chain
				var sway := sin(time * 0.6 + float(e.y)) * 12.0
				draw_line(Vector2(sp.x, -10), Vector2(sp.x + sway, sp.y), c, 10.0 * cam_zoom)
				draw_circle(Vector2(sp.x + sway, sp.y), w * 0.4, c)
			2:  # short hanging hook block
				var hy: float = minf(sp.y, vp.y * 0.35)
				draw_line(Vector2(sp.x, -10), Vector2(sp.x, hy), c, 4.0 * cam_zoom)
				draw_rect(Rect2(sp.x - w * 0.3, hy, w * 0.6, w * 0.4), c)
	# drifting fog bands
	for i in 4:
		var by := fmod(i * 260.0 - cam_pos.y * (0.15 + i * 0.05) + time * (6.0 + i * 3.0), vp.y + 400.0) - 200.0
		var band_h := 140.0 + i * 30.0
		var a := 0.015 + 0.006 * sin(time * 0.3 + i)
		var c0 := Color(fog.r, fog.g, fog.b, 0.0)
		var c1 := Color(fog.r, fog.g, fog.b, a)
		draw_polygon(PackedVector2Array([Vector2(0, by), Vector2(vp.x, by), Vector2(vp.x, by + band_h * 0.5), Vector2(0, by + band_h * 0.5)]),
			PackedColorArray([c0, c0, c1, c1]))
		draw_polygon(PackedVector2Array([Vector2(0, by + band_h * 0.5), Vector2(vp.x, by + band_h * 0.5), Vector2(vp.x, by + band_h), Vector2(0, by + band_h)]),
			PackedColorArray([c1, c1, c0, c0]))
	# low haze from below (heat / depth)
	var haze := Color(accent.r, accent.g * 0.8, accent.b * 0.7, 0.07)
	draw_polygon(PackedVector2Array([Vector2(0, vp.y * 0.6), Vector2(vp.x, vp.y * 0.6), vp, Vector2(0, vp.y)]),
		PackedColorArray([Color(haze, 0.0), Color(haze, 0.0), haze, haze]))
	# vignette
	var edge := Color(0, 0, 0, 0.62)
	var clear := Color(0, 0, 0, 0)
	var m := minf(vp.x, vp.y) * 0.34
	_quad(Vector2.ZERO, Vector2(vp.x, 0), Vector2(vp.x - m, m), Vector2(m, m), edge, clear)
	_quad(Vector2(0, vp.y), Vector2(m, vp.y - m), Vector2(vp.x - m, vp.y - m), vp, edge, clear, true)
	_quad(Vector2.ZERO, Vector2(m, m), Vector2(m, vp.y - m), Vector2(0, vp.y), edge, clear, true)
	_quad(Vector2(vp.x, 0), Vector2(vp.x, vp.y), Vector2(vp.x - m, vp.y - m), Vector2(vp.x - m, m), edge, clear)
	if smoke > 0.01:
		_draw_smoke(vp)
	if cine > 0.001:
		var bar := vp.y * 0.12 * cine
		draw_rect(Rect2(0, 0, vp.x, bar), Color.BLACK)
		draw_rect(Rect2(0, vp.y - bar, vp.x, bar), Color.BLACK)
	if black > 0.001:
		draw_rect(Rect2(Vector2.ZERO, vp), Color(0, 0, 0, black))
	if caption_alpha > 0.01 and caption != "":
		var cs := _font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
		draw_string(_font, Vector2((vp.x - cs.x) * 0.5, vp.y - vp.y * 0.06 * cine + 8.0), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.95, 0.91, 0.84, caption_alpha))
	if title_alpha > 0.01:
		var ts := _font.get_string_size("DEAD WEIGHT", HORIZONTAL_ALIGNMENT_LEFT, -1, 72)
		draw_string(_font, Vector2((vp.x - ts.x) * 0.5, vp.y * 0.42), "DEAD WEIGHT", HORIZONTAL_ALIGNMENT_LEFT, -1, 72, Color(0.97, 0.92, 0.84, title_alpha))
		if title_sub != "":
			var ss := _font.get_string_size(title_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 22)
			draw_string(_font, Vector2((vp.x - ss.x) * 0.5, vp.y * 0.42 + 46.0), title_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.85, 0.78, 0.68, title_alpha * 0.85))
	if skip_hint > 0.01 and cine > 0.5:
		var hint := "HOLD ANY KEY TO SKIP"
		var hs := _font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		var rc := Vector2(vp.x - 44.0, vp.y - vp.y * 0.06 * cine)
		draw_string(_font, rc + Vector2(-26.0 - hs.x, 5.0), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.8, 0.78, 0.74, 0.45 * skip_hint))
		draw_arc(rc, 12.0, 0.0, TAU, 28, Color(0.8, 0.78, 0.74, 0.25 * skip_hint), 2.0, true)
		if skip_k > 0.0:
			draw_arc(rc, 12.0, -PI * 0.5, -PI * 0.5 + TAU * skip_k, 28, Color(0.97, 0.92, 0.84, 0.9), 2.5, true)
	if flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, vp), Color(flash_color.r, flash_color.g, flash_color.b, flash * 0.6))


func _draw_smoke(vp: Vector2) -> void:
	var col := Color(0.07, 0.075, 0.06)
	var a := minf(1.0, smoke * 1.08)
	var r_in := lerpf(380.0, 48.0, smoke)
	var r_out := r_in + 110.0
	var far := vp.length() + 200.0
	var n := 36
	for i in n:
		var t0 := TAU * float(i) / n
		var t1 := TAU * float(i + 1) / n
		var wob0 := 1.0 + 0.08 * sin(t0 * 3.0 + time * 0.9)
		var wob1 := 1.0 + 0.08 * sin(t1 * 3.0 + time * 0.9)
		var d0 := Vector2(cos(t0), sin(t0))
		var d1 := Vector2(cos(t1), sin(t1))
		var c := smoke_center
		draw_polygon(PackedVector2Array([c + d0 * r_in * wob0, c + d1 * r_in * wob1, c + d1 * r_out * wob1, c + d0 * r_out * wob0]),
			PackedColorArray([Color(col, 0.0), Color(col, 0.0), Color(col, a), Color(col, a)]))
		draw_polygon(PackedVector2Array([c + d0 * r_out * wob0, c + d1 * r_out * wob1, c + d1 * far, c + d0 * far]),
			PackedColorArray([Color(col, a), Color(col, a), Color(col, a), Color(col, a)]))
	# billows rolling through
	for k in 10:
		var bx := fmod(k * 197.0 + time * (18.0 + k * 4.0), vp.x + 400.0) - 200.0
		var by := fmod(k * 131.0 - time * (10.0 + k * 2.0), vp.y + 400.0)
		by = by + 400.0 if by < 0.0 else by
		by -= 200.0
		draw_circle(Vector2(bx, by), 120.0 + k * 14.0, Color(0.16, 0.17, 0.13, 0.2 * smoke))


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, outer: Color, inner: Color, inner_first_mid := false) -> void:
	# a,b on the outer edge; c,d on the inner edge (order chosen so the quad is not self-intersecting)
	var cols := PackedColorArray([outer, outer, inner, inner])
	if inner_first_mid:
		cols = PackedColorArray([outer, inner, inner, outer])
	draw_polygon(PackedVector2Array([a, b, c, d]), cols)
