class_name DebrisSpawner
extends Node2D
## Loose scrap breaking off the machine overhead. Always telegraphed:
## dust trickles and a rattle play for a second before each chunk drops.

const WARN := 1.1

var interval_min := 3.0
var interval_max := 5.5
var spread := 60.0
var fall_limit := 2600.0
var molten := false
var _timer := 0.0
var _warned := false
var _dust: CPUParticles2D
var _rng := RandomNumberGenerator.new()


func setup(pos: Vector2, imin: float, imax: float) -> DebrisSpawner:
	position = pos
	interval_min = imin
	interval_max = imax
	return self


func _ready() -> void:
	material = FX.surface_material()
	_rng.seed = int(position.x + position.y)
	_timer = _rng.randf_range(interval_min, interval_max)
	_dust = CPUParticles2D.new()
	_dust.amount = 24
	_dust.lifetime = 1.6
	_dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	_dust.emission_rect_extents = Vector2(spread * 0.5, 2)
	_dust.direction = Vector2.DOWN
	_dust.spread = 10.0
	_dust.gravity = Vector2(0, 500)
	_dust.initial_velocity_min = 10.0
	_dust.initial_velocity_max = 40.0
	_dust.scale_amount_min = 1.0
	_dust.scale_amount_max = 2.5
	_dust.color = Color(1.0, 0.55, 0.15, 0.9) if molten else Color(0.55, 0.48, 0.4, 0.8)
	_dust.emitting = false
	FX.soften(_dust)
	add_child(_dust)


func _physics_process(delta: float) -> void:
	_timer -= delta
	if _timer < WARN and not _warned:
		_warned = true
		_dust.emitting = true
		Sfx.play_at("rattle", global_position, -4.0)
	if _timer <= 0.0:
		_dust.emitting = false
		_warned = false
		_timer = _rng.randf_range(interval_min, interval_max)
		_spawn()


func _spawn() -> void:
	var d := Debris.new()
	d.position = global_position + Vector2(_rng.randf_range(-spread * 0.4, spread * 0.4), 10)
	d.fall_limit = global_position.y + fall_limit
	d.chunk_seed = _rng.randi()
	d.molten = molten
	get_parent().add_child(d)
	d.linear_velocity = Vector2(_rng.randf_range(-30, 30), 60)
	d.angular_velocity = _rng.randf_range(-4, 4)


func _draw() -> void:
	# cracked housing the debris breaks out of
	draw_rect(Rect2(-spread * 0.5 - 8, -14, spread + 16, 14), Color(0.14, 0.09, 0.07))
	draw_line(Vector2(-spread * 0.3, -2), Vector2(spread * 0.1, -10), Color(0.02, 0.02, 0.02), 1.5)
	draw_line(Vector2(spread * 0.1, -10), Vector2(spread * 0.35, -3), Color(0.02, 0.02, 0.02), 1.5)
