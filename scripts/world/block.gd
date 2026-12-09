class_name Block
extends StaticBody2D
## Static level geometry with a procedural industrial look.
## Material decides grapple-ability, friction and appearance.

enum Mat { RUST, STEEL, OIL, HOT, STONE, BOLT, BRASS }

var mat: Mat = Mat.RUST
var size := Vector2(64, 64)
var _seed := 0


static func create(rect: Rect2, material: Mat) -> Block:
	var b := Block.new()
	b.mat = material
	b.size = rect.size
	b.position = rect.position
	return b


func _ready() -> void:
	material = FX.surface_material()
	_seed = int(position.x * 13.0 + position.y * 7.0)
	collision_layer = 1 | 8
	collision_mask = 0
	var shape := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = size
	shape.shape = rs
	shape.position = size * 0.5
	add_child(shape)
	var pm := PhysicsMaterial.new()
	match mat:
		Mat.OIL:
			pm.friction = 0.0
			set_meta("slippery", true)
		Mat.STEEL, Mat.BOLT:
			pm.friction = 0.7
		_:
			pm.friction = 0.85
	physics_material_override = pm
	set_meta("grapple", mat == Mat.STEEL or mat == Mat.BOLT)
	if mat == Mat.STONE:
		set_meta("brake", true)   # the hook bites into masonry just enough to slow a fall


func world_corners() -> PackedVector2Array:
	var p := global_position
	return PackedVector2Array([p, p + Vector2(size.x, 0), p + size, p + Vector2(0, size.y)])


func _draw() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var r := Rect2(Vector2.ZERO, size)
	match mat:
		Mat.RUST: _draw_rust(r, rng, Color(0.2, 0.115, 0.08))
		Mat.HOT: _draw_hot(r, rng)
		Mat.STEEL: _draw_steel(r, rng)
		Mat.OIL: _draw_oil(r, rng)
		Mat.STONE: _draw_stone(r, rng)
		Mat.BOLT: _draw_bolt(r)
		Mat.BRASS: _draw_brass(r, rng)


## Vertical shading: lit from above (cold skylight), darker and sooty toward the bottom.
func _shade(r: Rect2, top_a: float, bottom_a: float) -> void:
	var h := minf(r.size.y, 160.0)
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y),
		Vector2(r.end.x, r.position.y + h), Vector2(r.position.x, r.position.y + h)]),
		PackedColorArray([Color(0.6, 0.7, 0.85, top_a), Color(0.6, 0.7, 0.85, top_a), Color(0.6, 0.7, 0.85, 0.0), Color(0.6, 0.7, 0.85, 0.0)]))
	var bh := minf(r.size.y, 60.0)
	draw_polygon(PackedVector2Array([Vector2(r.position.x, r.end.y - bh), Vector2(r.end.x, r.end.y - bh), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, bottom_a), Color(0, 0, 0, bottom_a)]))


func _bevel(r: Rect2, light: Color, dark: Color) -> void:
	draw_line(Vector2(r.position.x, r.position.y + 1.0), Vector2(r.end.x, r.position.y + 1.0), light, 2.0)
	draw_line(Vector2(r.position.x + 1.0, r.position.y), Vector2(r.position.x + 1.0, r.end.y), Color(light, light.a * 0.5), 1.0)
	draw_line(Vector2(r.end.x - 1.0, r.position.y), Vector2(r.end.x - 1.0, r.end.y), dark, 2.0)
	draw_line(Vector2(r.position.x, r.end.y - 1.0), Vector2(r.end.x, r.end.y - 1.0), dark, 2.0)


func _draw_rust(r: Rect2, rng: RandomNumberGenerator, base: Color) -> void:
	draw_rect(r, base)
	# riveted plates with recessed seams and a highlight lip on each plate
	var pw := 96.0 if r.size.x > 140 else maxf(24.0, r.size.x)
	var ph := 64.0
	var y := 0.0
	var row := 0
	while y < r.size.y:
		var h := minf(ph, r.size.y - y)
		var x := -(pw * 0.5 if row % 2 == 1 else 0.0)
		while x < r.size.x:
			var x0 := maxf(x, 0.0)
			var pr := Rect2(x0, y, minf(x + pw, r.size.x) - x0, h)
			var tint := rng.randf_range(-0.03, 0.03)
			var c := Color(base.r + tint + 0.01, base.g + tint * 0.7, base.b + tint * 0.5)
			draw_rect(pr.grow(-1.5), c)
			if pr.size.x > 10.0 and pr.size.y > 10.0:
				draw_line(pr.position + Vector2(2, 2.5), Vector2(pr.end.x - 2, pr.position.y + 2.5), Color(1, 0.8, 0.6, 0.06), 1.0)
				draw_line(Vector2(pr.position.x + 2, pr.end.y - 2), pr.end - Vector2(2, 2), Color(0, 0, 0, 0.25), 1.0)
			if pr.size.x > 20 and pr.size.y > 20:
				for corner: Vector2 in [pr.position + Vector2(5, 6), Vector2(pr.end.x - 5, pr.position.y + 6),
						Vector2(pr.position.x + 5, pr.end.y - 5), pr.end - Vector2(5, 5)]:
					draw_circle(corner + Vector2(0.6, 0.8), 1.7, Color(0, 0, 0, 0.45))
					draw_circle(corner, 1.5, Color(0.36, 0.24, 0.17))
					draw_circle(corner - Vector2(0.4, 0.5), 0.6, Color(0.7, 0.55, 0.45, 0.6))
			x += pw
		y += ph
		row += 1
	# rust runs from seams
	var streaks := int(r.size.x / 34.0) + 1
	for i in streaks:
		var sx := rng.randf_range(3.0, r.size.x - 3.0)
		var sy := floorf(rng.randf_range(0.0, r.size.y) / ph) * ph
		var sl := rng.randf_range(12.0, 70.0)
		draw_line(Vector2(sx, sy + 2), Vector2(sx, minf(sy + sl, r.size.y)), Color(0.55, 0.26, 0.08, 0.22), rng.randf_range(1.0, 2.5))
	_shade(r, 0.08, 0.45)
	_bevel(r, Color(0.62, 0.7, 0.82, 0.5), Color(0, 0, 0, 0.55))


func _draw_hot(r: Rect2, rng: RandomNumberGenerator) -> void:
	_draw_rust(r, rng, Color(0.15, 0.07, 0.045))
	var n := int(r.size.x / 26.0) + 1
	for i in n:
		var x := rng.randf_range(0, r.size.x)
		var seam := rng.randf_range(6.0, minf(26.0, r.size.y))
		draw_line(Vector2(x, 1), Vector2(x + rng.randf_range(-4, 4), seam), Color(1.0, 0.5, 0.12, 0.75), 1.5)
	# incandescent top edge with heat bleeding down
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(r.size.x, 0), Vector2(r.size.x, minf(14.0, r.size.y)), Vector2(0, minf(14.0, r.size.y))]),
		PackedColorArray([Color(1.0, 0.45, 0.1, 0.55), Color(1.0, 0.45, 0.1, 0.55), Color(1.0, 0.3, 0.05, 0.0), Color(1.0, 0.3, 0.05, 0.0)]))
	draw_line(Vector2(0, 1), Vector2(r.size.x, 1), Color(1.0, 0.8, 0.45, 0.9), 2.0)


func _draw_steel(r: Rect2, rng: RandomNumberGenerator) -> void:
	# I-beam: lit top flange, shadowed web with truss cut-outs, dark lower flange
	var fl := minf(4.0, r.size.y * 0.25)
	draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, 0), r.end, Vector2(0, r.end.y)]),
		PackedColorArray([Color(0.3, 0.36, 0.42), Color(0.3, 0.36, 0.42), Color(0.17, 0.2, 0.24), Color(0.17, 0.2, 0.24)]))
	draw_rect(Rect2(0, 0, r.size.x, fl), Color(0.52, 0.62, 0.7))
	draw_rect(Rect2(0, r.size.y - fl, r.size.x, fl), Color(0.2, 0.24, 0.28))
	if r.size.y >= 14.0 and r.size.x >= 30.0:
		var step := r.size.y * 1.4
		var x := 0.0
		var wc := Color(0.1, 0.12, 0.15)
		while x + step <= r.size.x + 0.1:
			var tri := PackedVector2Array([Vector2(x + 3, fl + 1.5), Vector2(x + step - 3, fl + 1.5), Vector2(x + step * 0.5, r.size.y - fl - 1.5)])
			draw_colored_polygon(tri, wc)
			x += step
	elif r.size.x < 30.0 and r.size.y > 40.0:
		var y := 0.0
		while y < r.size.y:
			draw_line(Vector2(0, y), Vector2(r.size.x, y + r.size.x), Color(0.12, 0.14, 0.17), 1.4)
			y += r.size.x * 1.4
	var rx := 6.0
	while rx < r.size.x - 3.0:
		draw_circle(Vector2(rx, fl * 0.5 + 0.5), 1.0, Color(0.8, 0.88, 0.92))
		rx += 12.0
	for end_x in [0.0, r.size.x - 7.0]:
		if r.size.x > 50.0:
			for k in 3:
				draw_line(Vector2(end_x, fl + k * 4.0), Vector2(end_x + 7.0, fl + k * 4.0 + 4.0), Color(0.85, 0.62, 0.1, 0.7), 2.0)
	if rng.randf() < 0.6:
		draw_circle(Vector2(rng.randf_range(0, r.size.x), r.size.y * 0.6), rng.randf_range(2, 5), Color(0.45, 0.22, 0.1, 0.4))
	# the "grabbable" signature: a cold cyan rim
	draw_line(Vector2(0, 0.5), Vector2(r.size.x, 0.5), Color(0.6, 0.95, 1.0, 0.95), 1.5)
	draw_line(Vector2(0, r.size.y - 0.5), Vector2(r.size.x, r.size.y - 0.5), Color(0.45, 0.8, 0.95, 0.6), 1.0)
	draw_line(Vector2(0.5, 0), Vector2(0.5, r.size.y), Color(0.45, 0.8, 0.95, 0.55), 1.0)
	draw_line(Vector2(r.size.x - 0.5, 0), Vector2(r.size.x - 0.5, r.size.y), Color(0.45, 0.8, 0.95, 0.55), 1.0)


func _draw_bolt(r: Rect2) -> void:
	var c := r.size * 0.5
	draw_circle(c + Vector2(1, 2), r.size.x * 0.75, Color(0, 0, 0, 0.45))
	draw_rect(r.grow(2.0), Color(0.12, 0.13, 0.15))
	draw_circle(c, r.size.x * 0.62, Color(0.3, 0.36, 0.42))
	draw_arc(c, r.size.x * 0.5, PI * 1.1, PI * 1.9, 8, Color(0.75, 0.85, 0.9, 0.6), 1.2, true)
	draw_arc(c, r.size.x * 0.62, 0.0, TAU, 24, Color(0.6, 0.95, 1.0, 0.95), 1.5, true)
	draw_circle(c, r.size.x * 0.28, Color(0.05, 0.06, 0.07))
	draw_arc(c, r.size.x * 0.28, PI, TAU, 10, Color(0.75, 0.85, 0.9), 1.0, true)


func _draw_oil(r: Rect2, rng: RandomNumberGenerator) -> void:
	draw_rect(r, Color(0.07, 0.065, 0.07))
	var y := 0.0
	while y < r.size.y:
		draw_line(Vector2(0, y), Vector2(r.size.x, y), Color(0.13, 0.12, 0.12), 1.0)
		y += 12.0
	draw_rect(Rect2(0, 0, r.size.x, minf(5.0, r.size.y)), Color(0.015, 0.015, 0.02))
	var sheen := [Color(0.55, 0.35, 0.85, 0.55), Color(0.25, 0.75, 0.65, 0.5), Color(0.85, 0.75, 0.35, 0.45)]
	for i in 3:
		var x0 := rng.randf_range(0.0, r.size.x * 0.6)
		draw_line(Vector2(x0, 1.0 + i), Vector2(x0 + rng.randf_range(20, r.size.x * 0.4), 1.0 + i), sheen[i], 1.0)
	for i in int(r.size.x / 25.0) + 1:
		var dx := rng.randf_range(0.0, r.size.x)
		var dl := rng.randf_range(4.0, minf(30.0, r.size.y))
		draw_line(Vector2(dx, 0), Vector2(dx, dl), Color(0.01, 0.01, 0.01, 0.95), 2.0)
		draw_circle(Vector2(dx, dl), 1.6, Color(0.01, 0.01, 0.01, 0.95))
	draw_line(Vector2(0, 0.5), Vector2(r.size.x, 0.5), Color(0.8, 0.85, 0.95, 0.55), 1.0)


func _draw_stone(r: Rect2, rng: RandomNumberGenerator) -> void:
	var base := Color(0.1, 0.105, 0.13)
	draw_rect(r, Color(0.04, 0.04, 0.05))
	var bh := 28.0
	var y := 0.0
	var row := 0
	while y < r.size.y:
		var bw := 62.0
		var x := -(bw * 0.5 if row % 2 == 1 else 0.0)
		while x < r.size.x:
			var x0 := maxf(x, 0.0)
			var br := Rect2(x0, y, minf(x + bw, r.size.x) - x0, minf(bh, r.size.y - y))
			var t := rng.randf_range(-0.02, 0.03)
			var inner := br.grow(-1.5)
			if inner.size.x > 0.0 and inner.size.y > 0.0:
				draw_rect(inner, Color(base.r + t, base.g + t, base.b + t * 1.4))
				draw_line(inner.position, Vector2(inner.end.x, inner.position.y), Color(0.5, 0.6, 0.75, 0.08), 1.0)
			x += bw
		y += bh
		row += 1
	_shade(r, 0.06, 0.35)
	draw_line(Vector2(0, 0.5), Vector2(r.size.x, 0.5), Color(0.5, 0.6, 0.75, 0.45), 1.5)


func _draw_brass(r: Rect2, rng: RandomNumberGenerator) -> void:
	draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(r.size.x, 0), r.size, Vector2(0, r.size.y)]),
		PackedColorArray([Color(0.62, 0.45, 0.18), Color(0.62, 0.45, 0.18), Color(0.3, 0.2, 0.08), Color(0.3, 0.2, 0.08)]))
	draw_rect(Rect2(0, 0, r.size.x, 4), Color(1.0, 0.85, 0.5))
	var x := 10.0
	while x < r.size.x:
		draw_line(Vector2(x, 6), Vector2(x, r.size.y - 2), Color(0.3, 0.2, 0.08), 1.0)
		x += 22.0 + rng.randf_range(0, 6)
