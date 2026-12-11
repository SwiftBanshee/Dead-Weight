class_name HeatVent
extends Node2D
## Periodic blast of superheated air, up, sideways or down. Force is fixed, so a heavier
## climber is moved less: drop your load to ride it, carry one to resist it.
## Everything is built in the vent's local frame (local up = blast direction).

const FORCE := 3900.0
const WARN_TIME := 0.8

var width := 100.0
var height := 500.0
var on_time := 1.8
var off_time := 2.4
var phase := 0.0
var dir := Vector2.UP
var boiler := false          # white steam + a pressure gauge that fills before each blast
var _t := 0.0
var blasting := false
var warning := false
var _roar: AudioStreamPlayer2D
var _steam: CPUParticles2D
var _rng := RandomNumberGenerator.new()


func setup(x1: float, x2: float, base_y: float, h: float, on: float, off: float, ph := 0.0) -> HeatVent:
	position = Vector2((x1 + x2) * 0.5, base_y)
	width = x2 - x1
	height = h
	on_time = on
	off_time = off
	phase = ph
	return self


## A vent mounted anywhere, blowing along `direction` for `length` px.
func setup_dir(mount: Vector2, direction: Vector2, w: float, length: float, on: float, off: float, ph := 0.0) -> HeatVent:
	position = mount
	dir = direction.normalized()
	rotation = atan2(dir.x, -dir.y)
	width = w
	height = length
	on_time = on
	off_time = off
	phase = ph
	return self


func _ready() -> void:
	z_index = 3
	_t = phase * (on_time + off_time)
	_roar = Sfx.make_loop_player_2d("roar", self, -80.0, 900.0)
	_steam = CPUParticles2D.new()
	_steam.amount = 70
	_steam.lifetime = 1.4
	_steam.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_steam.emission_rect_extents = Vector2(width * 0.45, 4)
	_steam.direction = Vector2.UP
	_steam.spread = 8.0
	_steam.gravity = Vector2(0, -60) if dir == Vector2.UP else Vector2.ZERO
	_steam.initial_velocity_min = 120.0
	_steam.initial_velocity_max = 260.0
	_steam.scale_amount_min = 3.0
	_steam.scale_amount_max = 9.0
	var g := Gradient.new()
	if boiler:
		g.set_color(0, Color(0.95, 0.95, 1.0, 0.6))
		g.set_color(1, Color(0.8, 0.82, 0.86, 0.0))
	else:
		g.set_color(0, Color(1.0, 0.55, 0.2, 0.55))
		g.set_color(1, Color(0.6, 0.5, 0.45, 0.0))
	_steam.color_ramp = g
	_steam.emitting = false
	FX.soften(_steam)
	add_child(_steam)


func _physics_process(delta: float) -> void:
	var cycle := on_time + off_time
	_t = fmod(_t + delta, cycle)
	var was := blasting
	blasting = _t < on_time
	warning = not blasting and _t > cycle - WARN_TIME
	if blasting and not was:
		Sfx.play_at("hiss", global_position, -2.0)
	_steam.emitting = blasting or (warning and _rng.randf() < 0.3)
	_steam.initial_velocity_max = 520.0 if blasting else 120.0
	if _roar:
		_roar.volume_db = move_toward(_roar.volume_db, -4.0 if blasting else -60.0, delta * 120.0)
	if blasting:
		for p in get_tree().get_nodes_in_group("player"):
			_push(p)
		for c in get_tree().get_nodes_in_group("crate"):
			if not c.carried and _inside(c.global_position) >= 0.0:
				c.apply_central_force(dir * FORCE * 0.7)
	queue_redraw()


## 0..1 how far along the blast a point is, or -1 if outside it.
func _inside(gp: Vector2) -> float:
	var lp := to_local(gp)
	if absf(lp.x) > width * 0.5 or lp.y > 0.0 or lp.y < -height:
		return -1.0
	return -lp.y / height


func _push(p: Player) -> void:
	var h := _inside(p.global_position)
	if h < 0.0:
		return
	# fan-like falloff: weaker at the far end and when already moving fast with the blast
	var falloff := clampf(1.15 - h, 0.0, 1.0)
	var along := clampf(p.linear_velocity.dot(dir) / 750.0, 0.0, 1.0)
	var k := 1.0 if dir == Vector2.UP else 0.75   # sideways / downward blasts shove, not launch
	p.add_external_force(dir * FORCE * k * falloff * (1.0 - along))


func _draw() -> void:
	var w := width
	# nozzle grille
	var g := Rect2(-w * 0.5, -6, w, 8)
	draw_rect(g, Color(0.08, 0.05, 0.04))
	var x := -w * 0.5 + 4.0
	while x < w * 0.5:
		draw_line(Vector2(x, -6), Vector2(x, 2), Color(0.3, 0.2, 0.15), 2.0)
		x += 8.0
	var heat := 1.0 if blasting else (0.45 if warning else 0.15)
	draw_rect(Rect2(-w * 0.5 + 2, -4, w - 4, 3), Color(1.0, 0.45, 0.1, heat))
	if blasting:
		# heat column
		var steps := 10
		for i in steps:
			var k := float(i) / steps
			var a := 0.12 * (1.0 - k)
			var wob := sin(_t * 14.0 + k * 9.0) * 6.0 * k
			draw_rect(Rect2(-w * 0.5 + wob, -height * (k + 0.1), w, height * 0.1), Color(1.0, 0.5, 0.15, a))
	elif warning:
		draw_rect(Rect2(-w * 0.5, -30, w, 24), Color(1.0, 0.4, 0.1, 0.08 + 0.06 * sin(_t * 40.0)))
	if boiler:
		_draw_gauge()
	# danger chevrons on the sides
	for side in [-1.0, 1.0]:
		draw_line(Vector2(side * w * 0.5, -10), Vector2(side * (w * 0.5 + 10.0), 0), Color(0.85, 0.6, 0.1, 0.7), 3.0)


## Pressure dial beside the nozzle: the needle climbs while the valve is shut and hits red
## just as it blows. Read it and time your move.
func _draw_gauge() -> void:
	var c := Vector2(width * 0.5 + 22.0, -14.0)
	var k := 1.0 if blasting else clampf((_t - on_time) / off_time, 0.0, 1.0)
	draw_circle(c, 13.0, Color(0.15, 0.14, 0.13))
	draw_circle(c, 11.0, Color(0.85, 0.82, 0.72))
	draw_arc(c, 9.0, PI * 0.75 + PI * 1.5 * 0.75, PI * 2.25, 8, Color(0.9, 0.2, 0.1), 3.0)
	var ang := PI * 0.75 + PI * 1.5 * k
	draw_line(c, c + Vector2.from_angle(ang) * 9.0, Color(0.1, 0.1, 0.1), 2.0, true)
	draw_circle(c, 2.0, Color(0.1, 0.1, 0.1))
	if k > 0.8 and not blasting and fmod(_t * 8.0, 1.0) < 0.5:
		draw_circle(c, 15.0, Color(1.0, 0.2, 0.1, 0.25))
	draw_line(c + Vector2(-13, 0), Vector2(width * 0.5, -4), Color(0.2, 0.18, 0.16), 3.0)
