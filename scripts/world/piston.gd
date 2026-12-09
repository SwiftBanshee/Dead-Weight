class_name Piston
extends Node2D
## Hydraulic ram: waits, slams out fast, holds, retracts slowly.
## The steel head is grappleable, so a retracting piston can yank you along.

var dir := Vector2.DOWN
var stroke := 200.0
var head_size := Vector2(100, 30)  # x = across the stroke, y = along it
var wait_time := 1.6
var hold_time := 0.7
var phase := 0.0
var head: AnimatableBody2D
var _t := 0.0
var _ext := 0.0
var _slammed := false

const OUT_TIME := 0.16
const RETRACT_TIME := 1.3


func setup(base: Vector2, direction: Vector2, length: float, head_w: float, wait: float, hold: float, ph := 0.0) -> Piston:
	position = base
	dir = direction.normalized()
	stroke = length
	head_size = Vector2(head_w, 30)
	wait_time = wait
	hold_time = hold
	phase = ph
	return self


func cycle_length() -> float:
	return wait_time + OUT_TIME + hold_time + RETRACT_TIME


func _ready() -> void:
	material = FX.surface_material()
	head = AnimatableBody2D.new()
	head.sync_to_physics = true
	head.collision_layer = 1
	head.collision_mask = 0
	head.set_meta("grapple", true)
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	var horizontal := absf(dir.x) > 0.5
	rs.size = Vector2(head_size.y, head_size.x) if horizontal else Vector2(head_size.x, head_size.y)
	cs.shape = rs
	head.add_child(cs)
	_t = phase * cycle_length()
	_update(0.0)
	add_child(head)


func _physics_process(delta: float) -> void:
	_update(delta)


func _update(delta: float) -> void:
	_t = fmod(_t + delta, cycle_length())
	var t := _t
	var ext := 0.0
	if t < wait_time:
		ext = 0.0
		_slammed = false
	elif t < wait_time + OUT_TIME:
		var k := (t - wait_time) / OUT_TIME
		ext = k * k
	elif t < wait_time + OUT_TIME + hold_time:
		ext = 1.0
		if not _slammed:
			_slammed = true
			Sfx.play_at("piston", global_position + dir * stroke, -3.0)
			get_tree().call_group("camera_rig", "add_trauma_at", global_position + dir * stroke, 0.35)
	else:
		var k2 := (t - wait_time - OUT_TIME - hold_time) / RETRACT_TIME
		ext = 1.0 - (k2 * k2 * (3.0 - 2.0 * k2))
	_ext = ext
	head.position = dir * (head_size.y * 0.5 + 18.0 + stroke * ext)
	queue_redraw()


func _draw() -> void:
	var horizontal := absf(dir.x) > 0.5
	var perp := Vector2(-dir.y, dir.x)
	# housing
	var hw := head_size.x * 0.75
	var housing := PackedVector2Array([perp * hw * 0.5, perp * -hw * 0.5,
		perp * -hw * 0.5 + dir * 22.0, perp * hw * 0.5 + dir * 22.0])
	draw_colored_polygon(housing, Color(0.16, 0.12, 0.1))
	draw_polyline(PackedVector2Array([housing[0], housing[1], housing[2], housing[3], housing[0]]), Color(0.35, 0.25, 0.18), 1.5)
	# shaft
	var tip := head.position
	draw_line(dir * 18.0, tip, Color(0.12, 0.12, 0.13), 14.0)
	draw_line(dir * 18.0, tip, Color(0.72, 0.76, 0.8), 9.0)
	draw_line(dir * 18.0 + perp * 2.5, tip + perp * 2.5, Color(0.92, 0.95, 1.0, 0.6), 1.5)
	# head
	var hs := Vector2(head_size.y, head_size.x) if horizontal else Vector2(head_size.x, head_size.y)
	var hr := Rect2(tip - hs * 0.5, hs)
	draw_rect(hr, Color(0.26, 0.31, 0.36))
	var stripe_c := Color(0.85, 0.62, 0.1, 0.85)
	var front := tip + dir * (head_size.y * 0.5 - 4.0)
	draw_line(front - perp * head_size.x * 0.5, front + perp * head_size.x * 0.5, stripe_c, 6.0)
	draw_rect(hr, Color(0.55, 0.92, 1.0, 0.8), false, 1.2)
	if _ext > 0.95:
		draw_rect(hr.grow(2.0), Color(1.0, 0.6, 0.3, 0.25), false, 2.0)
