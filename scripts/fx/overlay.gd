class_name Overlay
extends Node2D
## Screen-space atmosphere above the world: drifting fog bands, heat tint, vignette,
## and dark foreground silhouettes that slide past faster than the world (depth).

var cam_pos := Vector2.ZERO
var cam_zoom := 1.0
var time := 0.0
var flash := 0.0
var flash_color := Color(1, 1, 1)
var _fg: Array = []


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var y := 400.0
	while y > -14500.0:
		_fg.append({"x": rng.randf_range(-200, 1800), "y": y, "w": rng.randf_range(40, 110),
			"kind": rng.randi_range(0, 1)})
		y -= rng.randf_range(700, 1300)


func _process(delta: float) -> void:
	time += delta
	flash = maxf(0.0, flash - delta * 1.2)
	queue_redraw()


func _draw() -> void:
	var vp := get_viewport_rect().size
	var fog: Color = Zones.blend(cam_pos.y, "fog")
	var accent: Color = Zones.blend(cam_pos.y, "accent")
	# foreground silhouettes (parallax 1.35)
	var f := 1.35
	var center := vp * 0.5
	for e in _fg:
		var sp := center + (Vector2(e.x, e.y) - cam_pos) * f * cam_zoom
		if sp.x < -300 or sp.x > vp.x + 300:
			continue
		var w: float = float(e.w) * cam_zoom
		var c := Color(0.01, 0.01, 0.015, 0.7)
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
		var a := 0.035 + 0.015 * sin(time * 0.3 + i)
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
	if flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, vp), Color(flash_color.r, flash_color.g, flash_color.b, flash * 0.6))


func _quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, outer: Color, inner: Color, inner_first_mid := false) -> void:
	# a,b on the outer edge; c,d on the inner edge (order chosen so the quad is not self-intersecting)
	var cols := PackedColorArray([outer, outer, inner, inner])
	if inner_first_mid:
		cols = PackedColorArray([outer, inner, inner, outer])
	draw_polygon(PackedVector2Array([a, b, c, d]), cols)
