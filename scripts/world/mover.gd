class_name Mover
extends AnimatableBody2D
## Steel platform shuttling between two points with eased motion. Grappleable.
## Styles: PLATFORM (a service cage), TROLLEY (a crane hook hanging from an overhead rail),
## LADLE (a foundry ladle hanging from its track: grab the hanger, mind the glow).

enum Style { PLATFORM, TROLLEY, LADLE }
const DROP := 70.0          # how far the hook / ladle hangs below its rail

var a := Vector2.ZERO
var b := Vector2.ZERO
var size := Vector2(140, 18)
var period := 6.0
var phase := 0.0
var style := Style.PLATFORM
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
	if style != Style.PLATFORM:
		_draw_hanging()
		return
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


func _draw_hanging() -> void:
	var r := Rect2(-size * 0.5, size)
	var carriage := Vector2(0, -DROP)
	# rail carriage + wheels
	draw_rect(Rect2(carriage + Vector2(-22, -8), Vector2(44, 12)), Color(0.2, 0.2, 0.21))
	draw_circle(carriage + Vector2(-13, -8), 5.0, Color(0.4, 0.42, 0.45))
	draw_circle(carriage + Vector2(13, -8), 5.0, Color(0.4, 0.42, 0.45))
	# hanging cables
	draw_line(carriage + Vector2(-10, 4), r.position + Vector2(6, 0), Color(0.55, 0.55, 0.5), 1.6, true)
	draw_line(carriage + Vector2(10, 4), Vector2(r.end.x - 6, r.position.y), Color(0.55, 0.55, 0.5), 1.6, true)
	# the grab bar (the hold)
	draw_rect(r, Color(0.26, 0.31, 0.36))
	draw_rect(Rect2(r.position, Vector2(size.x, 4)), Color(0.47, 0.56, 0.63))
	draw_rect(r, Color(0.55, 0.92, 1.0, 0.8), false, 1.2)
	if style == Style.TROLLEY:
		# crane hook under the bar
		draw_line(Vector2(0, r.end.y), Vector2(0, r.end.y + 10), Color(0.5, 0.52, 0.55), 3.0)
		draw_arc(Vector2(-6, r.end.y + 16), 7.0, -0.3, PI * 1.05, 10, Color(0.85, 0.62, 0.1), 3.5, true)
	else:
		# ladle bucket of molten metal: decoration, it glows and drips
		var top := r.end.y + 6.0
		var bucket := PackedVector2Array([Vector2(-34, top), Vector2(34, top), Vector2(26, top + 44), Vector2(-26, top + 44)])
		draw_colored_polygon(bucket, Color(0.18, 0.12, 0.1))
		draw_line(Vector2(-34, top), Vector2(34, top), Color(0.35, 0.25, 0.2), 3.0)
		var glow := 0.75 + 0.25 * sin(_t * 5.0)
		draw_rect(Rect2(-30, top + 2, 60, 6), Color(1.0, 0.55, 0.15, glow))
		draw_circle(Vector2(0, top + 4), 40.0, Color(1.0, 0.45, 0.1, 0.06 * glow))
		var drip := fmod(_t * 1.3, 1.0)
		draw_circle(Vector2(18, top + 46 + drip * 60.0), 2.5 * (1.0 - drip), Color(1.0, 0.6, 0.2, 1.0 - drip))