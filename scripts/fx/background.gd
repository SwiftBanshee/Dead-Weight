class_name Background
extends Node2D
## Screen-space parallax silhouettes of the colossal machine.
## Three depth layers; far layers are drowned in the zone's fog color.
## Lives on a CanvasLayer behind the world and is redrawn every frame from the camera.

const LAYERS := [
	{"f": 0.12, "scale": 0.55, "fog": 0.78, "spacing": 520.0},
	{"f": 0.28, "scale": 0.8, "fog": 0.55, "spacing": 430.0},
	{"f": 0.5, "scale": 1.1, "fog": 0.3, "spacing": 380.0},
]

var cam_pos := Vector2.ZERO
var cam_zoom := 1.0
var time := 0.0
var _elements: Array = []   # per layer: Array of Dictionary


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	for li in LAYERS.size():
		var L: Dictionary = LAYERS[li]
		var els := []
		var f: float = L.f
		var y := 600.0 * f
		var top := -14000.0 * f
		while y > top:
			var world_y := y / f
			var zone := Zones.index_at(world_y)
			var count := rng.randi_range(1, 3)
			for k in count:
				els.append(_make_element(rng, zone, Vector2(rng.randf_range(-900, 900), y), float(L.scale)))
			y -= float(L.spacing) * rng.randf_range(0.7, 1.3)
		_elements.append(els)


func _make_element(rng: RandomNumberGenerator, zone: int, pos: Vector2, s: float) -> Dictionary:
	var kinds := ["pillar", "gear", "pipes", "truss", "chain"]
	match zone:
		1: kinds = ["chimney", "gear", "pipes", "pillar", "chimney"]
		2: kinds = ["gear", "gear", "piston", "truss", "chain"]
		3: kinds = ["pillar", "truss", "pipes", "chain", "fan"]
		4: kinds = ["ring", "gear", "pillar", "ring", "chain"]
	return {
		"kind": kinds[rng.randi_range(0, kinds.size() - 1)],
		"pos": pos, "s": s * rng.randf_range(0.7, 1.4),
		"spin": rng.randf_range(-0.15, 0.15), "seed": rng.randi(),
	}


func _process(delta: float) -> void:
	time += delta
	queue_redraw()


func _draw() -> void:
	var vp := get_viewport_rect().size
	var center := vp * 0.5
	var y := cam_pos.y
	# sky gradient
	var top_c: Color = Zones.blend(y - 300.0, "sky_top")
	var bot_c: Color = Zones.blend(y + 300.0, "sky_bottom")
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(vp.x, 0), vp, Vector2(0, vp.y)]),
		PackedColorArray([top_c, top_c, bot_c, bot_c]))
	var fog: Color = Zones.blend(y, "fog")
	var accent: Color = Zones.blend(y, "accent")
	# distant light bloom
	var glow_c := Color(accent.r, accent.g, accent.b, 0.08)
	draw_circle(center + Vector2(0, vp.y * 0.6), vp.x * 0.55, glow_c)
	# the core's heartbeat at the very top
	if y < -10000.0:
		var k := clampf((-10000.0 - y) / 2500.0, 0.0, 1.0)
		var beat := 0.5 + 0.5 * pow(absf(sin(time * 1.3)), 6.0)
		var core_screen := center + (Vector2(800, -13400) - cam_pos) * 0.08
		draw_circle(core_screen, 320.0, Color(1.0, 0.55, 0.25, 0.05 * k * (0.6 + beat)))
		draw_circle(core_screen, 160.0, Color(1.0, 0.75, 0.4, 0.07 * k * (0.6 + beat)))
	for li in LAYERS.size():
		var L: Dictionary = LAYERS[li]
		var f: float = L.f
		var col := fog.darkened(1.0 - float(L.fog)).lerp(fog, float(L.fog) * 0.6)
		col = col.darkened(0.25)
		var origin := center - Vector2((cam_pos.x - 800.0) * f, cam_pos.y * f) * cam_zoom
		for e in _elements[li]:
			var sp: Vector2 = origin + (e.pos as Vector2) * cam_zoom
			if sp.y < -700 or sp.y > vp.y + 700 or sp.x < -900 or sp.x > vp.x + 900:
				continue
			_draw_element(e, sp, col, float(e.s) * cam_zoom, accent)
		# fog band between layers
		draw_rect(Rect2(Vector2.ZERO, vp), Color(fog.r, fog.g, fog.b, 0.06))
		if li == 0:
			_draw_rays(vp, accent)


func _draw_rays(vp: Vector2, accent: Color) -> void:
	# slanted shafts of light falling through gaps in the machine far above
	for i in 5:
		var x := fmod(i * 397.0 - cam_pos.x * 0.15 + 4000.0, vp.x + 700.0) - 350.0
		var w := 50.0 + float(i % 3) * 45.0
		var sway := sin(time * 0.15 + i * 1.7) * 40.0
		var a := 0.035 + 0.02 * sin(time * 0.4 + i)
		var top := Color(accent.r, accent.g, accent.b, a)
		var bottom := Color(accent.r, accent.g, accent.b, 0.0)
		draw_polygon(PackedVector2Array([Vector2(x, -20), Vector2(x + w, -20),
			Vector2(x + w * 2.4 + 260 + sway, vp.y + 20), Vector2(x + 260 + sway, vp.y + 20)]),
			PackedColorArray([top, top, bottom, bottom]))


func _draw_element(e: Dictionary, p: Vector2, col: Color, s: float, accent: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = e.seed
	# distant work lights give the silhouettes scale
	if e.kind in ["pillar", "chimney", "truss", "pipes"]:
		for i in rng.randi_range(1, 4):
			var lp := p + Vector2(rng.randf_range(-40, 40), rng.randf_range(-500, 500)) * s
			var blink := 0.6 + 0.4 * sin(time * rng.randf_range(0.5, 2.0) + i)
			draw_circle(lp, 7.0 * s, Color(accent.r, accent.g, accent.b, 0.07 * blink))
			draw_circle(lp, 1.8 * s, Color(accent.r, accent.g, accent.b, 0.55 * blink))
	match e.kind:
		"pillar":
			var w := 90.0 * s
			draw_rect(Rect2(p.x - w * 0.5, p.y - 900 * s, w, 1800 * s), col)
			var yy := -900.0 * s
			while yy < 900.0 * s:
				draw_rect(Rect2(p.x - w * 0.6, p.y + yy, w * 1.2, 10 * s), col.darkened(0.2))
				yy += 140.0 * s
		"gear":
			var r := 160.0 * s
			var rot := time * float(e.spin)
			var pts := PackedVector2Array()
			var teeth := 16
			for i in teeth * 2:
				var a := rot + TAU * float(i) / (teeth * 2)
				var rr := r if i % 2 == 0 else r * 0.86
				pts.append(p + Vector2(cos(a), sin(a)) * rr)
			draw_colored_polygon(pts, col)
			draw_circle(p, r * 0.3, col.lightened(0.04))
			for i in 5:
				var a2 := rot + TAU * i / 5.0
				draw_circle(p + Vector2(cos(a2), sin(a2)) * r * 0.58, r * 0.16, col.darkened(0.35))
		"pipes":
			for i in 3:
				var x := p.x + (i - 1) * 34.0 * s
				draw_line(Vector2(x, p.y - 700 * s), Vector2(x, p.y + 700 * s), col, 22.0 * s)
			draw_line(Vector2(p.x - 50 * s, p.y), Vector2(p.x + 400 * s, p.y), col, 22.0 * s)
		"truss":
			var w2 := 600.0 * s
			var h := 50.0 * s
			draw_line(Vector2(p.x - w2 * 0.5, p.y), Vector2(p.x + w2 * 0.5, p.y), col, 5.0 * s)
			draw_line(Vector2(p.x - w2 * 0.5, p.y + h), Vector2(p.x + w2 * 0.5, p.y + h), col, 5.0 * s)
			var x2 := -w2 * 0.5
			while x2 < w2 * 0.5:
				draw_line(Vector2(p.x + x2, p.y), Vector2(p.x + x2 + h, p.y + h), col, 3.0 * s)
				draw_line(Vector2(p.x + x2 + h, p.y), Vector2(p.x + x2, p.y + h), col, 3.0 * s)
				x2 += h
		"chain":
			var sway := sin(time * 0.4 + float(e.seed % 100)) * 20.0 * s
			var end := p + Vector2(sway, 700 * s)
			draw_line(p - Vector2(0, 300 * s), end, col, 6.0 * s)
			draw_circle(end, 26.0 * s, col)
		"chimney":
			var w3 := 140.0 * s
			draw_rect(Rect2(p.x - w3 * 0.5, p.y - 400 * s, w3, 1400 * s), col)
			draw_rect(Rect2(p.x - w3 * 0.6, p.y - 420 * s, w3 * 1.2, 30 * s), col.darkened(0.2))
			draw_circle(Vector2(p.x, p.y + 200 * s), w3 * 0.35, Color(1.0, 0.45, 0.12, 0.18))
		"piston":
			var ext := (0.5 + 0.5 * sin(time * 1.2 + float(e.seed % 7))) * 200.0 * s
			draw_rect(Rect2(p.x - 40 * s, p.y - 300 * s, 80 * s, 200 * s), col)
			draw_line(Vector2(p.x, p.y - 100 * s), Vector2(p.x, p.y - 100 * s + ext), col.lightened(0.05), 22 * s)
			draw_rect(Rect2(p.x - 60 * s, p.y - 100 * s + ext, 120 * s, 40 * s), col)
		"fan":
			var r2 := 130.0 * s
			draw_arc(p, r2, 0, TAU, 32, col, 10 * s)
			for i in 4:
				var a3 := time * 0.8 + TAU * i / 4.0
				draw_line(p, p + Vector2(cos(a3), sin(a3)) * r2 * 0.95, col, 26 * s)
		"ring":
			var r3 := 300.0 * s
			var rot3 := time * float(e.spin) * 2.0
			draw_arc(p, r3, rot3, rot3 + TAU * 0.8, 48, col, 18 * s)
			draw_arc(p, r3 * 0.7, -rot3, -rot3 + TAU * 0.6, 40, col, 12 * s)
			draw_arc(p, r3 * 0.7, -rot3, -rot3 + TAU * 0.6, 40, Color(accent.r, accent.g, accent.b, 0.08), 3 * s)
