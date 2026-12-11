class_name Conveyor
extends StaticBody2D
## A powered belt. Anything standing on it (the worker, crates) is carried along at `speed`
## (px/s, + = right). Not a hold: the hook skids off the moving rubber.

var rect := Rect2()
var speed := 60.0
var _scroll := 0.0


func setup(r: Rect2, spd: float) -> Conveyor:
	rect = r
	speed = spd
	position = r.position
	return self


func _ready() -> void:
	material = FX.surface_material()
	collision_layer = 1 | 8
	collision_mask = 0
	set_meta("grapple", false)
	set_meta("conveyor", speed)
	constant_linear_velocity = Vector2(speed, 0)
	var pm := PhysicsMaterial.new()
	pm.friction = 1.0
	physics_material_override = pm
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = rect.size
	cs.shape = rs
	cs.position = rect.size * 0.5
	add_child(cs)
	add_to_group("conveyor")


func _physics_process(delta: float) -> void:
	_scroll = fposmod(_scroll + speed * delta, 24.0)
	queue_redraw()


func _draw() -> void:
	var w := rect.size.x
	var h := rect.size.y
	var r := h * 0.5
	# frame under the belt
	draw_rect(Rect2(r, h * 0.35, w - h, h * 0.65), Color(0.13, 0.12, 0.11))
	# belt surface with moving cleats
	draw_rect(Rect2(r, 0, w - h, 5), Color(0.1, 0.1, 0.1))
	var x := r + _scroll
	while x < w - r:
		draw_line(Vector2(x, 0), Vector2(x, 5), Color(0.32, 0.32, 0.3), 2.0)
		x += 24.0
	# direction chevrons on the side
	var dir := signf(speed)
	var cx := r + fposmod(_scroll * 2.0, 60.0)
	while cx < w - r - 8.0:
		var c := Vector2(cx, h * 0.68)
		draw_line(c - Vector2(dir * 4.0, 3.0), c, Color(0.9, 0.66, 0.12, 0.75), 2.0)
		draw_line(c - Vector2(dir * 4.0, -3.0), c, Color(0.9, 0.66, 0.12, 0.75), 2.0)
		cx += 60.0
	# end rollers
	for ex in [r, w - r]:
		draw_circle(Vector2(ex, r), r, Color(0.2, 0.2, 0.21))
		draw_circle(Vector2(ex, r), r * 0.35, Color(0.55, 0.58, 0.6))
		var a := _scroll / 24.0 * TAU * dir
		draw_line(Vector2(ex, r), Vector2(ex, r) + Vector2(cos(a), sin(a)) * r * 0.8, Color(0.4, 0.42, 0.44), 1.5)
