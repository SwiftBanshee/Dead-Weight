class_name WeakHold
extends AnimatableBody2D
## A sheared bolt or a rotten beam in the Chimney. It holds, but not for long: hang on it
## (or stand on a beam) and it starts to creak, shake and glow along its cracks. It tears
## out after a second or so, and the strain stays in it after you let go, so a second
## grab doesn't get the full time back. Rebuilt a few seconds after it falls.

enum Kind { BOLT, BEAM }

const HOLD_BOLT := 1.0
const HOLD_BEAM := 1.5
const RECOVER := 0.12          # strain lost per second once nobody is on it
const RESPAWN_TIME := 6.0

var kind := Kind.BOLT
var size := Vector2(24, 24)
var hold_time := HOLD_BOLT
var _strain := 0.0
var _fallen := false
var _fall_t := 0.0
var _respawn := 0.0
var _shape: CollisionShape2D
var _rng := RandomNumberGenerator.new()
var _seed := 0
var _warned := false


## A bolt centred on c, or a beam whose rect is r.
func setup_bolt(c: Vector2) -> WeakHold:
	kind = Kind.BOLT
	size = Vector2(24, 24)
	hold_time = HOLD_BOLT
	position = c
	return self


func setup_beam(r: Rect2) -> WeakHold:
	kind = Kind.BEAM
	size = r.size
	hold_time = HOLD_BEAM
	position = r.get_center()
	return self


func can_grapple() -> bool:
	return not _fallen


func _ready() -> void:
	material = FX.surface_material()
	_seed = int(position.x * 13.0 + position.y * 7.0)
	sync_to_physics = true
	collision_layer = 1
	collision_mask = 0
	set_meta("grapple", true)
	_shape = CollisionShape2D.new()
	var rs := RectangleShape2D.new()
	rs.size = size
	_shape.shape = rs
	add_child(_shape)


func _physics_process(delta: float) -> void:
	if _fallen:
		_fall_t += delta
		_respawn -= delta
		if _respawn <= 0.0:
			_fallen = false
			_strain = 0.0
			_warned = false
			_shape.set_deferred("disabled", false)
			Sfx.play_at("clank_small", global_position, -10.0)
		self_modulate.a = 1.0 - _respawn if _respawn < 1.0 else clampf(1.5 - _fall_t, 0.0, 1.0)
		queue_redraw()
		return
	self_modulate.a = 1.0
	var on := false
	var top := Rect2(-size.x * 0.5 - 4.0, -size.y * 0.5 - 16.0, size.x + 8.0, 14.0)
	for p in get_tree().get_nodes_in_group("player"):
		if p.hook_state == Player.Hook.ATTACHED and p.anchor_body == self:
			on = true
		elif kind == Kind.BEAM and top.has_point(to_local(p.global_position)):
			on = true
	if on:
		var before := _strain
		_strain += delta
		if fmod(_strain, 0.3) < fmod(before, 0.3):
			Sfx.play_at("clank_small", global_position, -14.0, 0.5 + _strain / hold_time * 0.4)
		if not _warned and _strain > hold_time * 0.5:
			_warned = true
			get_tree().call_group("inner_voice", "event", "crumble")
	else:
		_strain = maxf(0.0, _strain - delta * RECOVER)
	if _strain >= hold_time:
		_break()
	queue_redraw()


func _break() -> void:
	_fallen = true
	_fall_t = 0.0
	_respawn = RESPAWN_TIME
	_shape.set_deferred("disabled", true)
	Sfx.play_at("miss", global_position, -2.0, 0.6)
	Sfx.play_at("crumble", global_position, -6.0, 1.3)
	get_tree().call_group("fx", "sparks", global_position, Vector2.DOWN, Color(1.0, 0.6, 0.3), 12)
	get_tree().call_group("fx", "dust_burst", global_position, Color(0.42, 0.36, 0.3), 10)


func _draw() -> void:
	var off := Vector2.ZERO
	var rot := 0.0
	var k := clampf(_strain / hold_time, 0.0, 1.0)
	if _fallen:
		if _respawn < 1.0:
			pass                         # being bolted back on: fades in
		else:
			off = Vector2(0, 0.5 * 900.0 * _fall_t * _fall_t)
			rot = _fall_t * (2.5 if kind == Kind.BOLT else 1.2)
			if _fall_t > 1.5:
				return
		k = 0.0
	elif k > 0.0:
		off = Vector2(_rng.randf_range(-1.5, 1.5) * k, _rng.randf_range(-0.5, 1.5) * k)
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var r := Rect2(Vector2.ZERO, size)
	var t := Tris.new()
	if kind == Kind.BOLT:
		Block._draw_bolt(t, r)
	else:
		Block._draw_steel(t, r, rng)
	# cracks: always there (it reads as weak), glowing hotter as it strains
	var crack := Color(0.8, 0.36, 0.1, 0.85).lerp(Color(1.0, 0.75, 0.3), k)
	if kind == Kind.BOLT:
		# rust eating the plate, and a split right through the eye
		t.circle(Vector2(16, 17), 8.0, Color(0.45, 0.2, 0.07, 0.75), 10)
		t.line(Vector2(1, 2), Vector2(11, 12), crack, 2.4)
		t.line(Vector2(11, 12), Vector2(8, 23), crack, 2.0)
		t.line(Vector2(11, 12), Vector2(23, 16), crack, 1.8)
	else:
		var x := rng.randf_range(10.0, 24.0)
		while x < size.x - 8.0:
			t.line(Vector2(x, 0), Vector2(x - 3.0, size.y * 0.6), crack, 2.2)
			t.line(Vector2(x - 3.0, size.y * 0.6), Vector2(x + 2.0, size.y), crack, 1.8)
			x += rng.randf_range(28.0, 44.0)
		# rust bleeding out of the cracks
		t.rect(Rect2(0, size.y - 3.0, size.x, 3.0), Color(0.5, 0.22, 0.08, 0.6))
	if k > 0.0:
		t.rect(r.grow(2.0), Color(1.0, 0.4, 0.1, 0.25 * k))
	draw_set_transform(off - (size * 0.5).rotated(rot), rot, Vector2.ONE)
	t.flush(self)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
