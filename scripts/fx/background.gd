class_name Background
extends Node2D
## Screen-space parallax silhouettes of the colossal machine.
## Three depth layers; far layers are drowned in the zone's fog color.
## Lives on a CanvasLayer behind the world and is redrawn every frame from the camera.

## Kept far back and low in contrast so the climbable world in front always reads clearly.
const LAYERS := [
	{"f": 0.1, "scale": 0.55, "fog": 0.85, "spacing": 560.0},
	{"f": 0.2, "scale": 0.75, "fog": 0.7, "spacing": 480.0},
]
const PUSH_BACK := 0.45   # dark wash over the background, behind the world

var cam_pos := Vector2.ZERO
var cam_zoom := 1.0
var time := 0.0
var dawn := 0.0      # 0 night .. 1 sunrise, driven by the ending cutscene
var _elements: Array = []   # per layer: Array of Dictionary


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	for li in LAYERS.size():
		var L: Dictionary = LAYERS[li]
		var els := []
		var f: float = L.f
		var y := 600.0 * f
		var top := (Zones.SUMMIT_Y - 500.0) * f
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
	var t := Tris.new()   # the whole background is one draw call
	# sky gradient
	var top_c: Color = Zones.blend(y - 300.0, "sky_top")
	var bot_c: Color = Zones.blend(y + 300.0, "sky_bottom")
	t.vgrad(Rect2(Vector2.ZERO, vp), top_c, bot_c)
	var fog: Color = Zones.blend(y, "fog")
	var accent: Color = Zones.blend(y, "accent")
	# distant light bloom
	var glow_c := Color(accent.r, accent.g, accent.b, 0.08)
	t.circle(center + Vector2(0, vp.y * 0.6), vp.x * 0.55, glow_c, 40)
	# the core's heartbeat at the very top
	if y < -10000.0:
		var k := clampf((-10000.0 - y) / 2500.0, 0.0, 1.0)
		var beat := 0.5 + 0.5 * pow(absf(sin(time * 1.3)), 6.0)
		var core_screen := center + (Vector2(800, -19400) - cam_pos) * 0.08
		t.circle(core_screen, 320.0, Color(1.0, 0.55, 0.25, 0.05 * k * (0.6 + beat)), 32)
		t.circle(core_screen, 160.0, Color(1.0, 0.75, 0.4, 0.07 * k * (0.6 + beat)), 24)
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
			_draw_element(t, e, sp, col, float(e.s) * cam_zoom, accent)
		# fog band between layers
		t.rect(Rect2(Vector2.ZERO, vp), Color(fog.r, fog.g, fog.b, 0.06))
		if li == 0:
			_draw_rays(t, vp, accent)
	# push the whole background back so it never competes with the holds
	t.rect(Rect2(Vector2.ZERO, vp), Color(top_c.darkened(0.5), PUSH_BACK))
	t.flush(self)
	var out_k := clampf((Zones.SUMMIT_Y + 50.0 - cam_pos.y) / 250.0, 0.0, 1.0)
	if out_k > 0.0:
		_draw_outside(vp, center, out_k)


## Above the roof: open sky, a far horizon, other machines in the distance, and the sun.
func _draw_outside(vp: Vector2, center: Vector2, k: float) -> void:
	var hy := center.y + (Zones.SUMMIT_Y - 60.0 - cam_pos.y) * 0.35 * cam_zoom
	var d := dawn
	var top := Color(0.03, 0.04, 0.1).lerp(Color(0.24, 0.36, 0.6), d)
	var mid := Color(0.08, 0.07, 0.16).lerp(Color(0.62, 0.48, 0.55), d)
	var hor := Color(0.16, 0.1, 0.16).lerp(Color(1.0, 0.62, 0.36), d)
	var my := hy * 0.55
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(vp.x, 0), Vector2(vp.x, my), Vector2(0, my)]),
		PackedColorArray([Color(top, k), Color(top, k), Color(mid, k), Color(mid, k)]))
	draw_polygon(PackedVector2Array([Vector2(0, my), Vector2(vp.x, my), Vector2(vp.x, hy), Vector2(0, hy)]),
		PackedColorArray([Color(mid, k), Color(mid, k), Color(hor, k), Color(hor, k)]))
	draw_rect(Rect2(0, hy, vp.x, vp.y - hy + 10), Color(0.05, 0.04, 0.06, k))
	# stars, fading with the dawn
	var sa := (1.0 - d) * k
	if sa > 0.01:
		for i in 90:
			var sx := fmod(float(i) * 197.3 + 31.0, vp.x)
			var sy := fmod(float(i) * 83.7 + float(i * i) * 0.37, maxf(hy - 20.0, 1.0))
			var tw := 0.5 + 0.5 * sin(time * (1.0 + fmod(float(i), 3.0)) + float(i))
			draw_circle(Vector2(sx, sy), 0.8 + fmod(float(i), 3.0) * 0.4, Color(1, 1, 1, sa * (0.3 + 0.5 * tw)))
	# sun, rising behind the hills
	var sun := Vector2(center.x + vp.x * 0.16, hy + 50.0 - d * vp.y * 0.3)
	for r in [260.0, 170.0, 110.0]:
		draw_circle(sun, r, Color(1.0, 0.7, 0.4, 0.06 * d * k))
	draw_circle(sun, 46.0, Color(1.0, 0.86, 0.62, minf(1.0, d * 1.5) * k))
	# far hills, then nearer hills with the silhouettes of other machines
	var far := PackedVector2Array([Vector2(0, vp.y)])
	var near := PackedVector2Array([Vector2(0, vp.y)])
	var x := 0.0
	while x <= vp.x + 20.0:
		far.append(Vector2(x, hy - 18.0 - 14.0 * sin(x * 0.006 + 1.0) - 9.0 * sin(x * 0.017)))
		near.append(Vector2(x, hy + 6.0 - 8.0 * sin(x * 0.011 + 2.0) - 5.0 * sin(x * 0.031)))
		x += 20.0
	far.append(Vector2(vp.x, vp.y))
	near.append(Vector2(vp.x, vp.y))
	draw_colored_polygon(far, Color(Color(0.1, 0.08, 0.16).lerp(Color(0.5, 0.34, 0.4), d), k))
	var near_c := Color(Color(0.04, 0.03, 0.06).lerp(Color(0.2, 0.13, 0.15), d), k)
	draw_colored_polygon(near, near_c)
	for m in [[0.12, 70.0, 16.0], [0.33, 46.0, 10.0], [0.78, 90.0, 20.0], [0.9, 38.0, 9.0]]:
		var bx: float = vp.x * float(m[0])
		var bh: float = m[1]
		var bw: float = m[2]
		draw_rect(Rect2(bx - bw * 0.5, hy - bh, bw, bh + 10.0), near_c)
		draw_rect(Rect2(bx - bw, hy - bh * 0.4, bw * 2.0, bh * 0.4 + 10.0), near_c)
		var blink := 0.5 + 0.5 * sin(time * 2.0 + bx)
		draw_circle(Vector2(bx, hy - bh - 3.0), 2.0, Color(1.0, 0.3, 0.2, k * blink * (1.0 - d * 0.6)))
		# the other machines are still smoking
		var puff_c := near_c.lerp(Color(0.55, 0.47, 0.5), 0.35 + d * 0.3)
		for j in 6:
			var age := fmod(time * 0.12 + float(j) / 6.0 + bx * 0.0013, 1.0)
			var pp := Vector2(bx + age * 70.0 + sin(age * 5.0 + bx) * 6.0, hy - bh - 6.0 - age * 110.0)
			draw_circle(pp, 4.0 + age * 18.0, Color(puff_c, k * 0.4 * (1.0 - age)))
	# birds, once it's light enough to see them
	if d > 0.2:
		var ba := clampf((d - 0.2) * 1.5, 0.0, 1.0) * k
		var lead_x := fmod(time * 38.0, vp.x + 400.0) - 200.0
		var lead := Vector2(lead_x, hy - vp.y * 0.28 + sin(time * 0.4) * 20.0)
		for b in 9:
			var rank := floorf((b + 1) * 0.5)
			var side := -1.0 if b % 2 == 1 else 1.0
			var bp := lead + Vector2(-rank * 17.0, side * rank * 9.0) + Vector2(sin(time * 1.3 + b) * 2.0, cos(time * 1.1 + b) * 2.0)
			var flap := sin(time * 9.0 + float(b) * 1.7) * 3.5
			var bc := Color(0.07, 0.05, 0.08, ba)
			draw_line(bp + Vector2(-6, -flap), bp, bc, 1.6, true)
			draw_line(bp, bp + Vector2(6, -flap), bc, 1.6, true)


func _draw_rays(t: Tris, vp: Vector2, accent: Color) -> void:
	# slanted shafts of light falling through gaps in the machine far above
	for i in 5:
		var x := fmod(i * 397.0 - cam_pos.x * 0.15 + 4000.0, vp.x + 700.0) - 350.0
		var w := 50.0 + float(i % 3) * 45.0
		var sway := sin(time * 0.15 + i * 1.7) * 40.0
		var a := 0.035 + 0.02 * sin(time * 0.4 + i)
		var top := Color(accent.r, accent.g, accent.b, a)
		var bottom := Color(accent.r, accent.g, accent.b, 0.0)
		t.quad4(Vector2(x, -20), Vector2(x + w, -20), Vector2(x + w * 2.4 + 260 + sway, vp.y + 20), Vector2(x + 260 + sway, vp.y + 20), top, top, bottom, bottom)


func _draw_element(t: Tris, e: Dictionary, p: Vector2, col: Color, s: float, accent: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = e.seed
	# distant work lights give the silhouettes scale
	if e.kind in ["pillar", "chimney", "truss", "pipes"]:
		for i in rng.randi_range(1, 4):
			var lp := p + Vector2(rng.randf_range(-40, 40), rng.randf_range(-500, 500)) * s
			var blink := 0.6 + 0.4 * sin(time * rng.randf_range(0.5, 2.0) + i)
			t.circle(lp, 7.0 * s, Color(accent.r, accent.g, accent.b, 0.07 * blink), 16)
			t.circle(lp, 1.8 * s, Color(accent.r, accent.g, accent.b, 0.55 * blink), 16)
	match e.kind:
		"pillar":
			var w := 90.0 * s
			t.rect(Rect2(p.x - w * 0.5, p.y - 900 * s, w, 1800 * s), col)
			var yy := -900.0 * s
			while yy < 900.0 * s:
				t.rect(Rect2(p.x - w * 0.6, p.y + yy, w * 1.2, 10 * s), col.darkened(0.2))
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
			pts.insert(0, p)
			pts.append(pts[1])
			t.fan(pts, col)
			t.circle(p, r * 0.3, col.lightened(0.04), 16)
			for i in 5:
				var a2 := rot + TAU * i / 5.0
				t.circle(p + Vector2(cos(a2), sin(a2)) * r * 0.58, r * 0.16, col.darkened(0.35), 16)
		"pipes":
			for i in 3:
				var x := p.x + (i - 1) * 34.0 * s
				t.line(Vector2(x, p.y - 700 * s), Vector2(x, p.y + 700 * s), col, 22.0 * s)
			t.line(Vector2(p.x - 50 * s, p.y), Vector2(p.x + 400 * s, p.y), col, 22.0 * s)
		"truss":
			var w2 := 600.0 * s
			var h := 50.0 * s
			t.line(Vector2(p.x - w2 * 0.5, p.y), Vector2(p.x + w2 * 0.5, p.y), col, 5.0 * s)
			t.line(Vector2(p.x - w2 * 0.5, p.y + h), Vector2(p.x + w2 * 0.5, p.y + h), col, 5.0 * s)
			var x2 := -w2 * 0.5
			while x2 < w2 * 0.5:
				t.line(Vector2(p.x + x2, p.y), Vector2(p.x + x2 + h, p.y + h), col, 3.0 * s)
				t.line(Vector2(p.x + x2 + h, p.y), Vector2(p.x + x2, p.y + h), col, 3.0 * s)
				x2 += h
		"chain":
			var sway := sin(time * 0.4 + float(e.seed % 100)) * 20.0 * s
			var end := p + Vector2(sway, 700 * s)
			t.line(p - Vector2(0, 300 * s), end, col, 6.0 * s)
			t.circle(end, 26.0 * s, col, 16)
		"chimney":
			var w3 := 140.0 * s
			t.rect(Rect2(p.x - w3 * 0.5, p.y - 400 * s, w3, 1400 * s), col)
			t.rect(Rect2(p.x - w3 * 0.6, p.y - 420 * s, w3 * 1.2, 30 * s), col.darkened(0.2))
			t.circle(Vector2(p.x, p.y + 200 * s), w3 * 0.35, Color(1.0, 0.45, 0.12, 0.18), 16)
		"piston":
			var ext := (0.5 + 0.5 * sin(time * 1.2 + float(e.seed % 7))) * 200.0 * s
			t.rect(Rect2(p.x - 40 * s, p.y - 300 * s, 80 * s, 200 * s), col)
			t.line(Vector2(p.x, p.y - 100 * s), Vector2(p.x, p.y - 100 * s + ext), col.lightened(0.05), 22 * s)
			t.rect(Rect2(p.x - 60 * s, p.y - 100 * s + ext, 120 * s, 40 * s), col)
		"fan":
			var r2 := 130.0 * s
			t.arc(p, r2, 0, TAU, 32, col, 10 * s)
			for i in 4:
				var a3 := time * 0.8 + TAU * i / 4.0
				t.line(p, p + Vector2(cos(a3), sin(a3)) * r2 * 0.95, col, 26 * s)
		"ring":
			var r3 := 300.0 * s
			var rot3 := time * float(e.spin) * 2.0
			t.arc(p, r3, rot3, rot3 + TAU * 0.8, 48, col, 18 * s)
			t.arc(p, r3 * 0.7, -rot3, -rot3 + TAU * 0.6, 40, col, 12 * s)
			t.arc(p, r3 * 0.7, -rot3, -rot3 + TAU * 0.6, 40, Color(accent.r, accent.g, accent.b, 0.08), 3 * s)
