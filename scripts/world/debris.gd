class_name Debris
extends RigidBody2D
## A falling chunk of scrap. Heavy enough to knock you off a swing.

var fall_limit := 0.0
var chunk_seed := 0
var molten := false
var _poly := PackedVector2Array()
var _life := 12.0
var _last_hit := 0.0


func _ready() -> void:
	material = FX.surface_material()
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	mass = 1.6
	contact_monitor = true
	max_contacts_reported = 2
	continuous_cd = RigidBody2D.CCD_MODE_CAST_RAY
	var rng := RandomNumberGenerator.new()
	rng.seed = chunk_seed
	var n := rng.randi_range(5, 7)
	var r := rng.randf_range(8.0, 13.0)
	for i in n:
		var a := TAU * float(i) / n + rng.randf_range(-0.2, 0.2)
		_poly.append(Vector2(cos(a), sin(a)) * r * rng.randf_range(0.7, 1.15))
	var cp := CollisionPolygon2D.new()
	cp.polygon = _poly
	add_child(cp)
	body_entered.connect(_on_hit)


func _on_hit(body: Node) -> void:
	if _life > 11.85 or Time.get_ticks_msec() / 1000.0 - _last_hit < 0.2:
		return
	_last_hit = Time.get_ticks_msec() / 1000.0
	var spd := linear_velocity.length()
	if spd > 150.0:
		Sfx.play_at("clank_small", global_position, linear_to_db(clampf(spd / 900.0, 0.1, 1.0)) - 4.0, 0.7)
	if body is Player and spd > 250.0:
		get_tree().call_group("camera_rig", "add_trauma", 0.3)


func _physics_process(delta: float) -> void:
	_life -= delta
	if global_position.y > fall_limit or _life <= 0.0:
		queue_free()


func _draw() -> void:
	if molten:
		draw_circle(Vector2.ZERO, 26.0, Color(1.0, 0.45, 0.1, 0.12))
	draw_colored_polygon(_poly, Color(0.95, 0.45, 0.1) if molten else Color(0.22, 0.13, 0.09))
	var loop := _poly.duplicate()
	loop.append(_poly[0])
	draw_polyline(loop, Color(0.4, 0.26, 0.16), 1.2, true)
	draw_line(_poly[0] * 0.4, _poly[2] * 0.4, Color(0.1, 0.06, 0.04), 1.0)
