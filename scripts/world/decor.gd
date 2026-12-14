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


## A lattice girder from a to b (two chords and a zigzag web), part of the building's frame.
func girder(a: Vector2, b: Vector2, w: float, col := Color(0.27, 0.26, 0.26)) -> void:
	items.append({"t": "girder", "a": a, "b": b, "w": w, "c": col})


## A flat steel plate (gusset, base plate, wall plate).
func plate(r: Rect2, col := Color(0.28, 0.27, 0.27)) -> void:
	items.append({"t": "plate", "r": r, "c": col})


func heap(center: Vector2, w: float, h: float, seed_v: int) -> void:
	items.append({"t": "heap", "p": center, "w": w, "h": h, "seed": seed_v})


func sign_text(pos: Vector2, text: String, size := 28, col := Color(0.75, 0.6, 0.25, 0.5)) -> void:
	items.append({"t": "sign", "p": pos, "text": text, "size": size, "c": col})


func _draw() -> void:
	var t := Tris.new()
	for it in items:
		match it.t:
			"pipe":
				_draw_pipe(t, it.a, it.b, it.w, it.c)
			"cable":
				_draw_cable(t, it.a, it.b, it.s)
			"heap":
				_draw_heap(t, it.p, it.w, it.h, it.seed)
			"girder":
				_draw_girder(t, it.a, it.b, it.w, it.c)
			"plate":
				_draw_plate(t, it.r, it.c)
	t.flush(self)
	for it in items:
		if it.t == "sign":
			draw_string(_font, it.p, it.text, HORIZONTAL_ALIGNMENT_LEFT, -1, it.size, it.c)


func _draw_pipe(t: Tris, a: Vector2, b: Vector2, w: float, col: Color) -> void:
	t.line(a, b, col, w)
	var dir := (b - a).normalized()
	var perp := dir.orthogonal()
	t.line(a + perp * w * 0.3, b + perp * w * 0.3, Color(col.r * 1.8, col.g * 1.8, col.b * 1.9, 0.5), maxf(1.0, w * 0.12))
	var d := 0.0
	var total := a.distance_to(b)
	while d < total:
		var p := a + dir * d
		t.line(p - perp * w * 0.6, p + perp * w * 0.6, Color(col.r * 0.6, col.g * 0.6, col.b * 0.6), 4.0)
		d += 140.0


func _draw_girder(t: Tris, a: Vector2, b: Vector2, w: float, col: Color) -> void:
	var dir := (b - a).normalized()
	var perp := dir.orthogonal() * (w * 0.5)
	var dark := col.darkened(0.35)
	var lit := col.lightened(0.18)
	# chords
	t.line(a + perp, b + perp, lit, maxf(2.0, w * 0.16))
	t.line(a - perp, b - perp, col, maxf(2.0, w * 0.16))
	# zigzag web
	var total := a.distance_to(b)
	var d := 0.0
	var side := 1.0
	while d < total:
		var d2 := minf(d + w, total)
		t.line(a + dir * d + perp * side, a + dir * d2 - perp * side, dark, maxf(1.2, w * 0.09))
		side = -side
		d = d2
	# a batten plate every so often
	d = 0.0
	while d < total:
		var p := a + dir * d
		t.line(p - perp * 1.15, p + perp * 1.15, col, maxf(3.0, w * 0.28))
		d += 240.0


func _draw_plate(t: Tris, r: Rect2, col: Color) -> void:
	t.rect(r, col)
	t.rect(Rect2(r.position, Vector2(r.size.x, 1.0)), col.lightened(0.2))
	t.rect(Rect2(r.position.x, r.end.y - 1.0, r.size.x, 1.0), col.darkened(0.4))
	if r.size.x > 12.0 and r.size.y > 12.0:
		for p: Vector2 in [r.position + Vector2(4, 4), Vector2(r.end.x - 4, r.position.y + 4), Vector2(r.position.x + 4, r.end.y - 4), r.end - Vector2(4, 4)]:
			t.rect(Rect2(p - Vector2(1.3, 1.3), Vector2(2.6, 2.6)), col.lightened(0.3))


func _draw_cable(t: Tris, a: Vector2, b: Vector2, sag: float) -> void:
	var prev := a
	for i in range(1, 17):
		var k := float(i) / 16.0
		var p := a.lerp(b, k)
		p.y += sin(k * PI) * sag
		t.line(prev, p, Color(0.07, 0.06, 0.06), 2.0)
		prev = p


func _draw_heap(t: Tris, c: Vector2, w: float, h: float, seed_v: int) -> void:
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
		t.fan(pts, Color(shade * 1.4, shade * 0.85, shade * 0.6))