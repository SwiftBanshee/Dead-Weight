class_name Mover
extends AnimatableBody2D
## Steel platform shuttling between two points with eased motion. Grappleable.

var a := Vector2.ZERO
var b := Vector2.ZERO
var size := Vector2(140, 18)
var period := 6.0
var phase := 0.0
var _t := 0.0


func setup(from: Vector2, to: Vector2, sz: Vector2, per: float, ph := 0.0) -> Mover:
	a = from
	b = to
	size = sz
	period = per
	phase = ph
	_t = phase * period
	position = _pos_at(_t)
	return self


func _ready() -> void:
	material = FX.surface_material()
	sync_to_physics = true
	collision_layer = 1
	collision_mask = 0
	set_meta("grapple", true)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	physics_material_override = pm
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = size
	cs.shape = rs
	add_child(cs)


func _pos_at(t: float) -> Vector2:
	var k := 0.5 - 0.5 * cos(TAU * t / period)
	return a.lerp(b, k)


func _physics_process(delta: float) -> void:
	_t += delta
	position = _pos_at(_t)


func _draw() -> void:
	var r := Rect2(-size * 0.5, size)
	draw_rect(r, Color(0.26, 0.31, 0.36))
	draw_rect(Rect2(r.position, Vector2(size.x, 4)), Color(0.47, 0.56, 0.63))
	draw_rect(Rect2(r.position + Vector2(0, size.y - 4), Vector2(size.x, 4)), Color(0.18, 0.21, 0.25))
	var x := r.position.x + 8.0
	while x < r.end.x - 4.0:
		draw_circle(Vector2(x, r.position.y + 2.0), 0.9, Color(0.7, 0.78, 0.84))
		x += 12.0
	# warning stripes underneath
	var sx := r.position.x
	var stripe := 0
	while sx < r.end.x:
		if stripe % 2 == 0:
			draw_rect(Rect2(sx, r.end.y - 4.0, minf(8.0, r.end.x - sx), 4.0), Color(0.8, 0.6, 0.1, 0.8))
		sx += 8.0
		stripe += 1
	draw_rect(r, Color(0.55, 0.92, 1.0, 0.8), false, 1.2)
	# guide cables to the rail ends (drawn in local space)
	draw_line(Vector2(0, r.position.y), Vector2(0, r.position.y - 6), Color(0.4, 0.42, 0.45), 2.0)
