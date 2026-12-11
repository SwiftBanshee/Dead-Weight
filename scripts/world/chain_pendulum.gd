class_name ChainPendulum
extends AnimatableBody2D
## Giant hanging chain with a steel lock at the end, driven by the machine in a steady swing.
## The chain itself can't be hooked (the links are too thin to catch); the lock can, and it
## carries you through its arc. Its swing will also knock you off your line.

var length := 300.0
var amplitude := 0.55
var period := 4.0
var phase := 0.0
var _t := 0.0


func setup(pivot: Vector2, len_px: float, amp: float, per: float, ph := 0.0) -> ChainPendulum:
	position = pivot
	length = len_px
	amplitude = amp
	period = per
	phase = ph
	_t = phase * period
	rotation = _angle(_t)
	return self


func _ready() -> void:
	material = FX.surface_material()
	sync_to_physics = true
	collision_layer = 1
	collision_mask = 0
	set_meta("grapple", true)     # only the lock has a collider, so only the lock takes the hook
	var weight := CollisionShape2D.new()
	var ws := RectangleShape2D.new()
	ws.size = Vector2(34, 26)
	weight.shape = ws
	weight.position = Vector2(0, length + 6.0)
	add_child(weight)
	Sfx.make_loop_player_2d("chain_creak", self, -16.0, 600.0)


func _angle(t: float) -> float:
	return amplitude * sin(TAU * t / period)


func _physics_process(delta: float) -> void:
	_t += delta
	rotation = _angle(_t)


func _draw() -> void:
	# mount
	draw_circle(Vector2.ZERO, 9.0, Color(0.18, 0.16, 0.15))
	draw_circle(Vector2.ZERO, 4.0, Color(0.5, 0.55, 0.6))
	# links
	var y := 8.0
	var i := 0
	while y < length - 4.0:
		var c := Color(0.36, 0.38, 0.4) if i % 2 == 0 else Color(0.28, 0.3, 0.32)
		if i % 2 == 0:
			draw_arc(Vector2(0, y + 6.0), 5.0, 0, TAU, 12, c, 2.6, true)
		else:
			draw_line(Vector2(0, y), Vector2(0, y + 12.0), c, 3.0, true)
		y += 10.0
		i += 1

	# weight + hook
	# the lock: a heavy steel padlock (the hold)
	var w := Rect2(Vector2(-17, length - 7.0), Vector2(34, 26))
	draw_arc(Vector2(0, length - 7.0), 10.0, PI, TAU, 12, Color(0.45, 0.5, 0.55), 4.0, true)
	draw_rect(w, Color(0.26, 0.31, 0.36))
	draw_rect(Rect2(w.position, Vector2(34, 4)), Color(0.47, 0.56, 0.63))
	draw_circle(w.get_center() + Vector2(0, 1), 4.0, Color(0.1, 0.1, 0.12))
	draw_line(w.get_center() + Vector2(0, 2), w.get_center() + Vector2(0, 9), Color(0.1, 0.1, 0.12), 2.5)
	draw_rect(w, Color(0.55, 0.92, 1.0, 0.8), false, 1.2)
