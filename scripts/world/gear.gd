class_name Gear
extends AnimatableBody2D
## Rotating cog. A hazard, not a hold: the hook skids off its greasy teeth, and the teeth
## shove you off whatever you are hanging from. Painted rust-red with a hazard rim.

var radius := 120.0
var speed := 0.5   # rad/s
var teeth := 14
var _outline := PackedVector2Array()


func setup(center: Vector2, r: float, spd: float) -> Gear:
	position = center
	radius = r
	speed = spd
	teeth = int(clampf(r / 9.0, 8, 20))
	return self


func _ready() -> void:
	material = FX.surface_material()
	sync_to_physics = true
	collision_layer = 1
	collision_mask = 0
	set_meta("grapple", false)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	physics_material_override = pm
	var tooth_h := clampf(radius * 0.13, 9.0, 18.0)
	var inner := radius - tooth_h
	var n := teeth * 4
	for i in n:
		var a := TAU * float(i) / n
		var k := i % 4
		var rr := radius if (k == 1 or k == 2) else inner
		var a2 := a + (TAU / n) * (0.25 if k == 1 else (-0.25 if k == 2 else 0.0))
		_outline.append(Vector2(cos(a2), sin(a2)) * rr)
	# collision: inner disc + teeth as separate convex polygons
	var disc := PackedVector2Array()
	for i in 24:
		var a := TAU * float(i) / 24.0
		disc.append(Vector2(cos(a), sin(a)) * inner)
	var cp := CollisionPolygon2D.new()
	cp.polygon = disc
	add_child(cp)
	for t in teeth:
		var base_i := t * 4
		var tooth := PackedVector2Array([
			_outline[base_i] * 0.97, _outline[base_i + 1], _outline[base_i + 2], _outline[(base_i + 3) % n] * 0.97])
		var tp := CollisionPolygon2D.new()
		tp.polygon = tooth
		add_child(tp)
	Sfx.make_loop_player_2d("grind", self, -14.0 + clampf(radius / 40.0, 0, 4), 650.0)


func _physics_process(delta: float) -> void:
	rotation += speed * delta


func _draw() -> void:
	var body := Color(0.34, 0.15, 0.1)
	draw_colored_polygon(_outline, body)
	var inner := radius * 0.72
	draw_circle(Vector2.ZERO, inner, Color(0.26, 0.11, 0.08))
	# spoke cut-outs
	var holes := 5 if radius > 90 else 4
	for i in holes:
		var a := TAU * float(i) / holes
		draw_circle(Vector2(cos(a), sin(a)) * inner * 0.58, inner * 0.24, Color(0.05, 0.05, 0.06))
	draw_circle(Vector2.ZERO, radius * 0.2, Color(0.45, 0.22, 0.12))
	# hazard chevrons on the rim
	for i in 8:
		var a0 := TAU * float(i) / 8.0
		draw_arc(Vector2.ZERO, inner * 0.92, a0, a0 + 0.22, 6, Color(0.95, 0.7, 0.1, 0.7), 4.0, true)
	draw_circle(Vector2.ZERO, radius * 0.08, Color(0.08, 0.08, 0.09))
	for i in 6:
		var a := TAU * float(i) / 6.0
		draw_circle(Vector2(cos(a), sin(a)) * radius * 0.14, 1.6, Color(0.7, 0.75, 0.8))
	draw_arc(Vector2.ZERO, inner, 0, TAU, 40, Color(0.12, 0.13, 0.15), 2.0, true)
	var loop := _outline.duplicate()
	loop.append(_outline[0])
	draw_polyline(loop, Color(1.0, 0.42, 0.2, 0.7), 1.2, true)
	# rust stain
	draw_circle(Vector2(radius * 0.3, radius * 0.4), radius * 0.12, Color(0.42, 0.2, 0.08, 0.35))
