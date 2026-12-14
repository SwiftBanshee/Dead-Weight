class_name CrewTag
extends Node2D
## A lost crew member's brass ID tag, hanging off the machine somewhere awkward.
## Touch it (hanging, swinging or standing) to take it. main.gd does the pickup.

const PICK_RADIUS := 30.0

var index := 0
var crew_name := ""
var hang_len := 26.0          # wire from the nail to the tag
var taken := false
var _t := 0.0
var _gone_t := 0.0            # flies up and fades once taken


func setup(i: int, pos: Vector2, who: String, wire := 26.0) -> CrewTag:
	index = i
	crew_name = who
	position = pos
	hang_len = wire
	_t = float(i) * 1.7
	z_index = 2
	return self


func set_taken(on: bool, animate := false) -> void:
	taken = on
	_gone_t = 0.0 if (on and animate) else (1.0 if on else 0.0)
	visible = true
	queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	if taken and _gone_t < 1.0:
		_gone_t = minf(1.0, _gone_t + delta * 1.4)
	queue_redraw()


func _draw() -> void:
	var nail := Vector2(0, -hang_len)
	if taken and _gone_t >= 1.0:
		# just the empty nail and its wire stub
		draw_circle(nail, 2.5, Color(0.35, 0.32, 0.3))
		return
	var sway := sin(_t * 1.9) * 0.18
	var a := 1.0
	var lift := 0.0
	if taken:
		a = 1.0 - _gone_t
		lift = -_gone_t * 60.0
		sway += _gone_t * 3.0
	# glint halo, so a sharp eye can spot it from a distance
	var pulse := 0.5 + 0.5 * sin(_t * 2.6)
	draw_circle(Vector2(0, lift + 8.0), 34.0 + pulse * 8.0, Color(1.0, 0.8, 0.4, (0.06 + 0.07 * pulse) * a))
	draw_circle(Vector2(0, lift + 8.0), 16.0, Color(1.0, 0.85, 0.5, (0.06 + 0.05 * pulse) * a))
	draw_circle(nail, 2.5, Color(0.35, 0.32, 0.3, a))
	var end := nail + Vector2(0, hang_len).rotated(sway) + Vector2(0, lift)
	draw_line(nail, end, Color(0.55, 0.5, 0.42, 0.8 * a), 1.2, true)
	# the tag: a rounded brass plate with a punched hole and stamped lines
	draw_set_transform(end, sway, Vector2(1.4, 1.4))
	var plate := Rect2(-8, 0, 16, 11)
	draw_rect(plate, Color(0.78, 0.6, 0.28, a))
	draw_rect(Rect2(-8, 0, 16, 3), Color(0.95, 0.8, 0.45, a))
	draw_rect(plate, Color(0.4, 0.28, 0.12, a), false, 1.0)
	draw_circle(Vector2(0, 2.0), 1.3, Color(0.2, 0.15, 0.1, a))
	draw_line(Vector2(-5, 6), Vector2(5, 6), Color(0.45, 0.32, 0.14, a), 1.0)
	draw_line(Vector2(-5, 8.5), Vector2(3, 8.5), Color(0.45, 0.32, 0.14, a), 1.0)
	# a sparkle that crosses it now and then
	var s := fmod(_t * 0.7 + float(index) * 0.3, 1.0)
	if s < 0.12:
		var k := sin(s / 0.12 * PI)
		var c := Vector2(lerpf(-6.0, 6.0, s / 0.12), 4.0)
		draw_line(c - Vector2(6, 0) * k, c + Vector2(6, 0) * k, Color(1, 0.95, 0.8, a * k), 1.2)
		draw_line(c - Vector2(0, 6) * k, c + Vector2(0, 6) * k, Color(1, 0.95, 0.8, a * k), 1.2)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Where the player's centre has to come to take it.
func grab_point() -> Vector2:
	return global_position + Vector2(0, 6)
