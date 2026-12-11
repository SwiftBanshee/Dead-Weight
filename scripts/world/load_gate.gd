class_name LoadGate
extends Node2D
## A load cell and the shutter it controls. Put a crate (or a drum) on the plate and the
## shutter in the barrier above slides open; take the load off and it closes again.
## The worker alone is too light to trip it.

const NEEDED := 1.4          # a crate (1.5) or a drum (3.0); the worker counts for nothing
const SPEED := 1.4           # shutter travel per second, 0..1

var plate := Rect2()         # the plate surface (its top edge is the floor you set the load on)
var shutter_rect := Rect2()  # closed position
var open_k := 0.0
var is_open := false
var _shutter: AnimatableBody2D
var _was_moving := false
var _light_t := 0.0


func setup(plate_rect: Rect2, shut: Rect2) -> LoadGate:
	plate = plate_rect
	shutter_rect = shut
	return self


func _ready() -> void:
	add_to_group("load_gate")
	z_index = 2
	_shutter = AnimatableBody2D.new()
	_shutter.sync_to_physics = true
	_shutter.collision_layer = 1        # blocks the worker, loads and the hook (but not the rope-wrap layer)
	_shutter.collision_mask = 0
	_shutter.set_meta("grapple", false)
	_shutter.position = shutter_rect.position
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = shutter_rect.size
	cs.shape = rs
	cs.position = shutter_rect.size * 0.5
	_shutter.add_child(cs)
	add_child(_shutter)
	# the plate itself is a thin steel slab you can stand on
	var slab := StaticBody2D.new()
	slab.collision_layer = 1 | 8
	slab.collision_mask = 0
	slab.set_meta("grapple", false)
	var ps := CollisionShape2D.new()
	var pr := RectangleShape2D.new()
	pr.size = plate.size
	ps.shape = pr
	ps.position = plate.get_center()
	slab.add_child(ps)
	add_child(slab)


func load_on_plate() -> float:
	var zone := Rect2(plate.position.x - 4.0, plate.position.y - 30.0, plate.size.x + 8.0, 32.0)
	var m := 0.0
	for c in get_tree().get_nodes_in_group("crate"):
		if not c.carried and zone.has_point(c.global_position):
			m += c.load_mass
			c.pin_to_plate()
	return m


func _physics_process(delta: float) -> void:
	_light_t += delta
	is_open = load_on_plate() >= NEEDED
	var before := open_k
	open_k = move_toward(open_k, 1.0 if is_open else 0.0, delta * SPEED)
	var moving := open_k != before
	if moving and not _was_moving:
		Sfx.play_at("piston", shutter_rect.get_center(), -8.0, 0.7)
	elif not moving and _was_moving:
		Sfx.play_at("lift_stop", shutter_rect.get_center(), -4.0)
		get_tree().call_group("camera_rig", "add_trauma_at", shutter_rect.get_center(), 0.12)
	_was_moving = moving
	# the shutter slides sideways into the barrier
	_shutter.position = shutter_rect.position + Vector2(-shutter_rect.size.x * open_k, 0)
	queue_redraw()


func _draw() -> void:
	# shutter: heavy riveted plate with hazard edge
	var sr := Rect2(_shutter.position, shutter_rect.size).intersection(shutter_rect)   # the rest is inside the barrier
	if sr.size.x < 1.0:
		sr = Rect2()
	draw_rect(sr, Color(0.22, 0.2, 0.19))
	var x := sr.position.x + 10.0
	while x < sr.end.x - 4.0:
		draw_circle(Vector2(x, sr.position.y + 6.0), 1.4, Color(0.5, 0.48, 0.45))
		draw_circle(Vector2(x, sr.end.y - 6.0), 1.4, Color(0.5, 0.48, 0.45))
		x += 16.0
	var stripe := sr.end.x - 10.0
	draw_rect(Rect2(stripe, sr.position.y, 10.0, sr.size.y), Color(0.85, 0.62, 0.1, 0.85))
	# plate: steel slab with a status lamp and a cable up to the shutter
	var lit := Color(0.4, 1.0, 0.5) if is_open else Color(1.0, 0.3, 0.2)
	draw_rect(plate, Color(0.3, 0.33, 0.36))
	draw_rect(Rect2(plate.position, Vector2(plate.size.x, 3)), Color(0.6, 0.65, 0.68))
	for k in int(plate.size.x / 14.0):
		var sx := plate.position.x + 4.0 + k * 14.0
		draw_line(Vector2(sx, plate.end.y - 2.0), Vector2(sx + 7.0, plate.position.y + 3.0), Color(0.85, 0.62, 0.1, 0.6), 2.0)
	var lamp := Vector2(plate.end.x + 10.0, plate.position.y - 22.0)
	draw_line(Vector2(plate.end.x + 10.0, plate.position.y), lamp, Color(0.2, 0.2, 0.22), 2.0)
	var pulse := 0.6 + 0.4 * sin(_light_t * (2.0 if is_open else 6.0))
	draw_circle(lamp, 9.0, Color(lit, 0.18 * pulse))
	draw_circle(lamp, 3.5, Color(lit, 0.95))
	var top := Vector2(shutter_rect.get_center().x, shutter_rect.end.y)
	draw_line(lamp, Vector2(lamp.x, top.y + 6.0), Color(0.15, 0.14, 0.13, 0.8), 1.5)
	draw_line(Vector2(lamp.x, top.y + 6.0), top + Vector2(0, 6.0), Color(0.15, 0.14, 0.13, 0.8), 1.5)
	draw_circle(top + Vector2(0, 8.0), 5.0, Color(lit, 0.85))
