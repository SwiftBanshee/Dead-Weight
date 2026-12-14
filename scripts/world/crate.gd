class_name Crate
extends RigidBody2D
## Liftable load. Carrying it adds its mass to the worker; throwing it gives the worker a
## recoil kick. Tossed into a hoist hopper, its weight lifts the hoist deck.

enum Kind { CRATE, DRUM }

var kind := Kind.CRATE
var load_mass := 1.5
var carried := false
var home := Vector2.ZERO
var half := Vector2(9, 9)
var _idle_far := 0.0
var _plate_t := 0.0
var _hit_cd := 0.0
var _carrier: Node = null


func setup(pos: Vector2, k: Kind) -> Crate:
	position = pos
	home = pos
	kind = k
	if k == Kind.DRUM:
		load_mass = 3.0
		half = Vector2(9, 11)
	return self


func _ready() -> void:
	material = FX.surface_material()
	add_to_group("crate")
	collision_layer = 4
	collision_mask = 1 | 2 | 4 | 16
	mass = load_mass
	can_sleep = true
	contact_monitor = true
	max_contacts_reported = 2
	continuous_cd = RigidBody2D.CCD_MODE_CAST_RAY
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	pm.bounce = 0.05
	physics_material_override = pm
	var cs := CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = half * 2.0
	cs.shape = rs
	add_child(cs)
	freeze_mode = RigidBody2D.FREEZE_MODE_KINEMATIC
	body_entered.connect(_on_body_entered)
	z_index = 4


func set_carried(on: bool, carrier: Node) -> void:
	carried = on
	_carrier = carrier
	if on:
		freeze = true
		collision_layer = 0
		collision_mask = 0
		rotation = 0.0
		z_index = 4
		Sfx.play_at("pickup", global_position, -4.0)
	else:
		collision_layer = 4
		collision_mask = 1 | 2 | 4 | 16


func release(pos: Vector2, vel: Vector2, carrier: Node) -> void:
	freeze = false
	global_position = pos
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(0.0, pos))
	linear_velocity = vel
	angular_velocity = vel.x * 0.01
	if carrier is PhysicsBody2D:
		add_collision_exception_with(carrier)
		get_tree().create_timer(0.3).timeout.connect(func():
			if is_instance_valid(self) and is_instance_valid(carrier):
				remove_collision_exception_with(carrier))
	Sfx.play_at("throw", pos, -6.0)


## Called every tick by a hoist hopper the crate is sitting in: it stays put.
func pin_to_plate() -> void:
	_plate_t = 0.25


func respawn_home() -> void:
	if carried:
		return
	get_tree().call_group("fx", "dust_burst", global_position, Color(0.5, 0.45, 0.4), 10)
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, Transform2D(0.0, home))
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, Vector2.ZERO)
	global_position = home
	linear_velocity = Vector2.ZERO
	angular_velocity = 0.0
	get_tree().call_group("fx", "dust_burst", home, Color(0.5, 0.45, 0.4), 10)


func _physics_process(delta: float) -> void:
	_hit_cd = maxf(0.0, _hit_cd - delta)
	if carried:
		return
	_plate_t = maxf(0.0, _plate_t - delta)
	# A load lying still away from its shelf, with the worker not beside it, goes back to its
	# shelf after a while, so a crate can never be lost somewhere you can't reach. A load in
	# a hopper, or one you are standing next to, is left alone.
	var near_worker := false
	for p in get_tree().get_nodes_in_group("player"):
		if p.global_position.distance_to(global_position) < 200.0:
			near_worker = true
	if _plate_t <= 0.0 and not near_worker and global_position.distance_to(home) > 60.0 and linear_velocity.length() < 20.0:
		_idle_far += delta
		if _idle_far > 12.0:
			_idle_far = 0.0
			respawn_home()
	else:
		_idle_far = 0.0
	if global_position.y > 600.0:
		respawn_home()


func _on_body_entered(_body: Node) -> void:
	var spd := linear_velocity.length()
	if spd > 160.0 and _hit_cd <= 0.0:
		_hit_cd = 0.15
		Sfx.play_at("clank_small" if kind == Kind.DRUM else "impact_light", global_position,
			linear_to_db(clampf(spd / 700.0, 0.15, 1.0)) - 2.0, 0.8 if kind == Kind.DRUM else 1.2)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	var r := Rect2(-half, half * 2.0)
	if kind == Kind.CRATE:
		draw_rect(r, Color(0.36, 0.26, 0.16))
		draw_rect(r, Color(0.2, 0.13, 0.07), false, 2.0)
		draw_line(r.position, r.end, Color(0.22, 0.15, 0.08), 2.0)
		draw_line(Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y), Color(0.22, 0.15, 0.08), 2.0)
		draw_rect(Rect2(-3, -3, 6, 6), Color(0.85, 0.6, 0.1, 0.8))
	else:
		draw_rect(r, Color(0.22, 0.28, 0.24))
		for y in [-7.0, 0.0, 7.0]:
			draw_line(Vector2(-half.x, y), Vector2(half.x, y), Color(0.14, 0.18, 0.15), 2.0)
		draw_rect(Rect2(-half.x, -half.y, half.x * 2.0, 3.0), Color(0.4, 0.48, 0.42))
		# heavy warning mark
		draw_rect(Rect2(-4, -4, 8, 8), Color(0.9, 0.7, 0.1, 0.9))
		draw_line(Vector2(0, -2.5), Vector2(0, 1.0), Color(0.1, 0.1, 0.1), 1.4)
		draw_circle(Vector2(0, 2.6), 0.8, Color(0.1, 0.1, 0.1))
