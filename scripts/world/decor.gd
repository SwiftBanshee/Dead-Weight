class_name Decor
extends Node2D
## Non-colliding world detail: pipes, cables, scrap heaps, painted signage.
## Drawn just behind the playable geometry to add density and scale.

var items: Array = []
var _font: Font


func _ready() -> void:
	material = FX.surface_material()
	z_index = -1
	modulate = Color(0.72, 0.72, 0.75)   # scenery sits back; the blocks you can use stay bright
	_font = UITheme.font()


func pipe(a: Vector2, b: Vector2, w: float, col := Color(0.16, 0.12, 0.1)) -> void:
	items.append({"t": "pipe", "a": a, "b": b, "w": w, "c": col})


func cable(a: Vector2, b: Vector2, sag: float) -> void:
	items.append({"t": "cable", "a": a, "b": b, "s": sag})


func heap(center: Vector2, w: float, h: float, seed_v: int) -> void:
	items.append({"t": "heap", "p": center, "w": w, "h": h, "seed": seed_v})


func sign_text(pos: Vector2, text: String, size := 28, col := Color(0.75, 0.6, 0.25, 0.5)) -> void:
	items.append({"t": "sign", "p": pos, "text": text, "size": size, "c": col})


func _draw() -> void:
	for it in items:
		match it.t:
			"pipe":
				_draw_pipe(it.a, it.b, it.w, it.c)
			"cable":
				_draw_cable(it.a, it.b, it.s)
			"heap":
				_draw_heap(it.p, it.w, it.h, it.seed)
			"sign":
				draw_string(_font, it.p, it.text, HORIZONTAL_ALIGNMENT_LEFT, -1, it.size, it.c)


func _draw_pipe(a: Vector2, b: Vector2, w: float, col: Color) -> void:
	draw_line(a, b, col, w)
	var dir := (b - a).normalized()
	var perp := dir.orthogonal()
	draw_line(a + perp * w * 0.3, b + perp * w * 0.3, Color(col.r * 1.8, col.g * 1.8, col.b * 1.9, 0.5), maxf(1.0, w * 0.12))
	var d := 0.0
	var total := a.distance_to(b)
	while d < total:
		var p := a + dir * d
		draw_line(p - perp * w * 0.6, p + perp * w * 0.6, Color(col.r * 0.6, col.g * 0.6, col.b * 0.6), 4.0)
		d += 140.0


func _draw_cable(a: Vector2, b: Vector2, sag: float) -> void:
	var prev := a
	for i in range(1, 17):
		var t := float(i) / 16.0
		var p := a.lerp(b, t)
		p.y += sin(t * PI) * sag
		draw_line(prev, p, Color(0.07, 0.06, 0.06), 2.0, true)
		prev = p


func _draw_heap(c: Vector2, w: float, h: float, seed_v: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	for i in 18:
		var x := rng.randf_range(-w * 0.5, w * 0.5)
		var k := 1.0 - absf(x) / (w * 0.5)
		var y := -rng.randf_range(0.0, h * k)
		var s := rng.randf_range(6.0, 18.0)
		var pts := PackedVector2Array()
		var n := rng.randi_range(3, 5)
		var rot := rng.randf() * TAU
		for j in n:
			var a := rot + TAU * float(j) / n
			pts.append(c + Vector2(x, y) + Vector2(cos(a), sin(a)) * s * rng.randf_range(0.6, 1.0))
		var shade := rng.randf_range(0.08, 0.2)
		draw_colored_polygon(pts, Color(shade * 1.4, shade * 0.85, shade * 0.6))
