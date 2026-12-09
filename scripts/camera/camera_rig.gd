class_name CameraRig
extends Camera2D
## Follows the worker with look-ahead toward velocity and aim, frames more space above
## (you are climbing), pulls back during big falls, and shakes on heavy impacts.

var target: Player
var aim_screen := Vector2.ZERO
var trauma := 0.0
var free_mode := false          # menu fly-through
var free_target := Vector2.ZERO
var free_zoom := 0.9
var free_speed := 1.2
var _noise := FastNoiseLite.new()
var _t := 0.0
var _smoothed := Vector2.ZERO
var _zoom := 1.0
var _ambient: CPUParticles2D
var _embers: CPUParticles2D


func _ready() -> void:
	add_to_group("camera_rig")
	ignore_rotation = false
	_noise.seed = 7
	_noise.frequency = 2.0
	_ambient = _make_ambient(90, Color(0.75, 0.75, 0.8, 0.35), Vector2(0, 8), 2.5)
	_embers = _make_ambient(110, Color(1.0, 0.55, 0.2, 0.9), Vector2(0, -40), 1.6)
	_embers.initial_velocity_min = 20.0
	_embers.initial_velocity_max = 70.0
	_embers.direction = Vector2.UP
	_embers.spread = 35.0


func _make_ambient(amount: int, col: Color, grav: Vector2, size: float) -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = amount
	p.lifetime = 6.0
	p.preprocess = 6.0
	p.local_coords = false
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(900, 560)
	p.gravity = grav
	p.direction = Vector2(1, 0)
	p.spread = 180.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 14.0
	p.scale_amount_min = size * 0.4
	p.scale_amount_max = size
	var g := Gradient.new()
	g.set_color(0, Color(col.r, col.g, col.b, 0.0))
	g.set_color(1, Color(col.r, col.g, col.b, 0.0))
	g.add_point(0.2, col)
	g.add_point(0.8, col)
	p.color_ramp = g
	p.z_index = 7
	FX.soften(p)
	add_child(p)
	return p


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount * Settings.screen_shake, 0.0, 1.0)


func add_trauma_at(pos: Vector2, amount: float) -> void:
	var d := pos.distance_to(global_position)
	add_trauma(amount * clampf(1.0 - d / 900.0, 0.0, 1.0))


func snap_to(pos: Vector2) -> void:
	_smoothed = pos
	global_position = pos


func _process(delta: float) -> void:
	_t += delta
	var goal := Vector2.ZERO
	var want_zoom := 1.0
	if free_mode or target == null:
		goal = free_target
		want_zoom = free_zoom
		_smoothed = _smoothed.lerp(goal, 1.0 - exp(-free_speed * delta))
	else:
		var p := target.global_position
		var v := target.linear_velocity
		var look := (v * 0.22).limit_length(170.0)
		var vp := get_viewport_rect().size
		var aim_off := ((aim_screen - vp * 0.5) * 0.18).limit_length(110.0)
		goal = p + look + aim_off + Vector2(0, -70)
		var falling := clampf((v.y - 450.0) / 700.0, 0.0, 1.0)
		goal.y += falling * 160.0
		want_zoom = 1.0 - falling * 0.22 - clampf((v.length() - 500.0) / 2000.0, 0.0, 0.08)
		_smoothed = _smoothed.lerp(goal, 1.0 - exp(-5.5 * delta))
	_zoom = lerpf(_zoom, want_zoom, 1.0 - exp(-2.5 * delta))
	zoom = Vector2.ONE * _zoom
	# trauma-based shake
	trauma = maxf(0.0, trauma - delta * 1.4)
	var shake := trauma * trauma
	var off := Vector2(_noise.get_noise_2d(_t * 40.0, 0.0), _noise.get_noise_2d(0.0, _t * 40.0)) * 18.0 * shake
	rotation = _noise.get_noise_2d(_t * 30.0, 99.0) * 0.035 * shake
	global_position = _smoothed + off
	limit_left = 0
	limit_right = 1600
	# ambience follows the camera; mix depends on zone
	var y := global_position.y
	var ember: float = Zones.blend(y, "ember")
	var dust: float = Zones.blend(y, "dust")
	_embers.emitting = ember > 0.05
	_embers.modulate.a = ember
	_ambient.emitting = dust > 0.05
	_ambient.modulate.a = dust
	if y < -7800.0 and y > -10800.0:
		_ambient.gravity = Vector2(0, 40)   # ash falling down the shaft
	else:
		_ambient.gravity = Vector2(0, 6)
