class_name BucketBelt
extends Node2D
## A paternoster / bucket elevator: a belt looped over two pulleys with steel trays bolted to
## it. Hook a tray (or stand in one) and it carries you along the loop: up one side, over the
## top pulley, down the other. Drive belts in the Belt Room are the same thing tilted.

const TRAY := Vector2(40, 12)

var a := Vector2.ZERO        # first pulley (trays rise from here on the right-hand run)
var b := Vector2.ZERO        # second pulley
var radius := 34.0
var count := 6
var speed := 70.0
var _s := 0.0
var _trays: Array[AnimatableBody2D] = []
var _len := 0.0


func setup(from: Vector2, to: Vector2, n: int, spd: float, r := 34.0) -> BucketBelt:
	a = from
	b = to
	count = n
	speed = spd
	radius = r
	return self


func _ready() -> void:
	material = FX.surface_material()
	z_index = 1
	var straight := a.distance_to(b)
	_len = 2.0 * straight + TAU * radius
	for i in count:
		var t := AnimatableBody2D.new()
		t.sync_to_physics = true
		t.collision_layer = 1
		t.collision_mask = 0
		t.set_meta("grapple", true)
		var pm := PhysicsMaterial.new()
		pm.friction = 1.0
		t.physics_material_override = pm
		var cs := CollisionShape2D.new()
		var rs := RectangleShape2D.new()
		rs.size = TRAY
		cs.shape = rs
		t.add_child(cs)
		t.position = _point(float(i) / count * _len)
		add_child(t)
		_trays.append(t)
	Sfx.make_loop_player_2d("chain_creak", self, -18.0, 500.0)


## Point at distance s along the loop. Outbound run is on the right of a->b, return on the left.
func _point(s: float) -> Vector2:
	s = fposmod(s, _len)
	var d := (b - a).normalized()
	var side := -Vector2(-d.y, d.x)          # the outbound run (moving a -> b); on top for a belt going right
	var rot := signf(side.cross(d))
	var straight := a.distance_to(b)
	var half := PI * radius
	if s < straight:
		return a + side * radius + d * s
	s -= straight
	if s < half:
		var ang0 := side.angle()
		return b + Vector2.from_angle(ang0 + rot * s / radius) * radius
	s -= half
	if s < straight:
		return b - side * radius - d * s
	s -= straight
	var ang1 := (-side).angle()
	return a + Vector2.from_angle(ang1 + rot * s / radius) * radius


func _physics_process(delta: float) -> void:
	_s = fposmod(_s + speed * delta, _len)
	for i in _trays.size():
		_trays[i].position = _point(_s + float(i) / count * _len)
	queue_redraw()


## Envelope of everything the trays sweep, for the route checker.
func envelope() -> Rect2:
	return Rect2(a, Vector2.ZERO).expand(b).grow(radius + TRAY.x * 0.5)


func _draw() -> void:
	var d := (b - a).normalized()
	var side := -Vector2(-d.y, d.x)
	var belt := Color(0.12, 0.11, 0.1)
	# frame between the pulleys
	draw_line(a, b, Color(0.16, 0.15, 0.14), 10.0)
	# belt runs
	draw_line(a + side * radius, b + side * radius, belt, 5.0)
	draw_line(a - side * radius, b - side * radius, belt, 5.0)
	for p: Vector2 in [a, b]:
		draw_arc(p, radius, 0, TAU, 28, belt, 5.0)
		draw_circle(p, radius * 0.75, Color(0.22, 0.21, 0.2))
		draw_circle(p, 6.0, Color(0.55, 0.58, 0.6))
		for k in 3:
			var ang := _s / radius + k * TAU / 3.0
			draw_line(p, p + Vector2.from_angle(ang) * radius * 0.7, Color(0.34, 0.34, 0.33), 3.0)
	# trays
	for t in _trays:
		var r := Rect2(t.position - TRAY * 0.5, TRAY)
		draw_rect(r, Color(0.26, 0.31, 0.36))
		draw_rect(Rect2(r.position, Vector2(TRAY.x, 3)), Color(0.47, 0.56, 0.63))
		draw_rect(r, Color(0.55, 0.92, 1.0, 0.8), false, 1.2)
		draw_rect(Rect2(r.position.x - 3, r.position.y - 6, 3, TRAY.y + 6), Color(0.3, 0.34, 0.38))
		draw_rect(Rect2(r.end.x, r.position.y - 6, 3, TRAY.y + 6), Color(0.3, 0.34, 0.38))
	# direction arrows on the frame
	var mid := (a + b) * 0.5
	for k: float in [-1.0, 1.0]:
		var c := mid + side * radius * k
		var dir := d * (1.0 if k > 0.0 else -1.0)
		draw_line(c - dir * 8.0 + dir.orthogonal() * 5.0, c, Color(0.9, 0.66, 0.12, 0.7), 2.0)
		draw_line(c - dir * 8.0 - dir.orthogonal() * 5.0, c, Color(0.9, 0.66, 0.12, 0.7), 2.0)
