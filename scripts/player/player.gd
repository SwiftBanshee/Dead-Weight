class_name Player
extends RigidBody2D
## The maintenance worker. No jumping: all vertical progress comes from the grappling hook,
## swinging, reeling, environmental forces and throwing loads.
##
## Movement uses a custom integrator so gravity, the rope constraint and external forces
## are applied in one predictable place every physics tick.

signal impact(strength: float, pos: Vector2, normal: Vector2)
signal hook_fired
signal hook_attached(pos: Vector2)
signal hook_missed(pos: Vector2)
signal hook_released
signal picked_up(crate: Node)
signal thrown(crate: Node)
signal brake_ripped(pos: Vector2)

const GRAVITY := 900.0
const BASE_MASS := 2.0
const RADIUS := 9.0
const MAX_ROPE := 340.0
const MIN_ROPE := 20.0
const HOOK_SPEED := 2700.0
const HOOK_RETRACT_SPEED := 3200.0
const REEL_IN_SPEED := 230.0
const REEL_OUT_SPEED := 260.0
const PUMP_ACCEL := 270.0
const WALK_ACCEL := 900.0
const WALK_SPEED := 95.0
const AIR_CONTROL := 30.0
const DRAG := 0.00038          # quadratic air drag -> terminal velocity ~1540 px/s
const ROPE_STIFFNESS := 0.35   # Baumgarte factor for rope length correction
const PICKUP_RANGE := 40.0
const THROW_IMPULSE := 620.0
const BRAKE_DECEL := 3200.0    # most a stone-wall hook can slow you per second (px/s^2)
const BRAKE_DAMP := 5.0        # stone hooks kill swinging
const BRAKE_RIP := MAX_ROPE + 260.0
## aim assist: if the crosshair is a hair off a hold, these extra rays find it
const ASSIST_DEG := [1.5, -1.5, 3.0, -3.0, 4.5, -4.5, 6.0, -6.0]

const MASK_GRAPPLE := 1 | 4    # world + props (props block but cannot be hooked)
const MASK_WRAP := 8           # static geometry only

enum Hook { IDLE, FLYING, ATTACHED, RETRACTING }

var hook_state := Hook.IDLE
var hook_pos := Vector2.ZERO
var hook_target_body: Node2D = null
var hook_target_local := Vector2.ZERO
var hook_target_point := Vector2.ZERO
var hook_target_valid := false
var hook_target_brake := false
var anchor_brake := false       # hooked into stone: brakes a fall, no swinging, no reeling in
var brake_slip := 0.0           # px/s the line is skidding right now
var _brake_rip := false

var anchor_body: Node2D = null
var anchor_local := Vector2.ZERO
var anchor_world := Vector2.ZERO
var anchor_vel := Vector2.ZERO
var _anchor_prev := Vector2.ZERO
var wraps: Array = []   # Array of Dictionary {p: Vector2, s: float}
var rope_len := 0.0
var rope_tension := 0.0
var rope_taut := false
var _reel_accum := 0.0

var carried = null
var load_mass := 0.0

var grounded := false
var ground_body: Object = null
var ground_normal := Vector2.UP
var aim_world := Vector2.ZERO
var controls_enabled := true
var scripted_walk := 0.0        # cutscene: -1..1 walk input while controls are off
var sitting := false            # cutscene pose
var _external_force := Vector2.ZERO
var _prev_vel := Vector2.ZERO
var _grapple_held := false
var _impact_cooldown := 0.0

# visual state (read by the drawing code)
var lean := 0.0
var wind_lean := 0.0          # -1..1 gust felt this frame (set by main), decays on its own
var leg_swing := 0.0
var _leg_vel := 0.0
var walk_phase := 0.0
var facing := 1.0
var _lamp: PointLight2D
var _beam: Node2D


func _ready() -> void:
	custom_integrator = true
	lock_rotation = true
	can_sleep = false
	contact_monitor = true
	max_contacts_reported = 8
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	mass = BASE_MASS
	collision_layer = 2
	collision_mask = 1 | 4
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	pm.bounce = 0.05
	physics_material_override = pm
	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = RADIUS
	shape.shape = circle
	add_child(shape)
	z_index = 5
	# headlamp: small warm pool of light that follows the aim
	_lamp = FX.make_light(Color(1.0, 0.9, 0.7), 120.0, 0.7)
	add_child(_lamp)
	_beam = Node2D.new()
	var bm := CanvasItemMaterial.new()
	bm.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_beam.material = bm
	_beam.z_index = -1
	add_child(_beam)
	_beam.draw.connect(_draw_beam)


## ------------------------------------------------------------------ public helpers

func total_mass() -> float:
	return BASE_MASS + load_mass


func add_external_force(f: Vector2) -> void:
	_external_force += f


func current_pivot() -> Vector2:
	if wraps.size() > 0:
		return wraps[wraps.size() - 1].p
	return anchor_world


func rope_points() -> PackedVector2Array:
	var pts := PackedVector2Array()
	if hook_state == Hook.ATTACHED:
		pts.append(anchor_world)
		for w in wraps:
			pts.append(w.p)
	return pts


func teleport(pos: Vector2, vel := Vector2.ZERO) -> void:
	detach(false)
	if carried:
		_drop_carried_in_place()
	var t := Transform2D(0.0, pos)
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_TRANSFORM, t)
	PhysicsServer2D.body_set_state(get_rid(), PhysicsServer2D.BODY_STATE_LINEAR_VELOCITY, vel)
	global_position = pos
	linear_velocity = vel
	_prev_vel = vel
	hook_state = Hook.IDLE


## Raycast used both for firing and for the aim indicator.
## Returns {point, valid, brake, assisted, body, normal, hit}
## valid + brake = stone wall (holds as a brake only).
func probe_aim(space: PhysicsDirectSpaceState2D = null) -> Dictionary:
	if space == null:
		space = get_world_2d().direct_space_state
	var from := global_position
	var dir := aim_world - from
	if dir.length() < 1.0:
		dir = Vector2.UP
	dir = dir.normalized()
	var main := _cast(space, from, dir)
	if main.valid and not main.brake:
		return main
	# a near miss on a real hold beats a direct hit on stone
	for a: float in ASSIST_DEG:
		var r := _cast(space, from, dir.rotated(deg_to_rad(a)))
		if r.valid and not r.brake:
			r.assisted = true
			return r
	return main


func _cast(space: PhysicsDirectSpaceState2D, from: Vector2, dir: Vector2) -> Dictionary:
	var to := from + dir * MAX_ROPE
	var q := PhysicsRayQueryParameters2D.create(from, to, MASK_GRAPPLE, [get_rid()])
	var res := space.intersect_ray(q)
	if res.is_empty():
		return {"point": to, "valid": false, "brake": false, "assisted": false, "body": null, "normal": Vector2.ZERO, "hit": false}
	var body = res.collider
	var valid: bool = body != null and body.has_meta("grapple") and bool(body.get_meta("grapple"))
	if valid and body is Node and (body as Node).has_method("can_grapple"):
		valid = bool(body.call("can_grapple"))
	var brake := false
	if not valid and body != null and body.has_meta("brake"):
		valid = true
		brake = true
	return {"point": res.position, "valid": valid, "brake": brake, "assisted": false, "body": body, "normal": res.normal, "hit": true}


## ------------------------------------------------------------------ input / per-frame logic

func _physics_process(delta: float) -> void:
	_impact_cooldown = maxf(0.0, _impact_cooldown - delta)
	if _brake_rip:
		_brake_rip = false
		var at := anchor_world
		detach(false)
		brake_ripped.emit(at)
	var want_grapple := controls_enabled and Input.is_action_pressed("grapple")
	if want_grapple and not _grapple_held:
		_fire_hook()
	elif not want_grapple and _grapple_held:
		if hook_state == Hook.ATTACHED:
			detach()
		elif hook_state == Hook.FLYING:
			hook_state = Hook.RETRACTING
	_grapple_held = want_grapple

	if controls_enabled and Input.is_action_just_pressed("interact"):
		if carried:
			throw_carried()
		else:
			try_pickup()

	_update_hook_projectile(delta)
	if hook_state == Hook.ATTACHED:
		_update_reel(delta)
	if carried:
		carried.global_position = global_position + Vector2(-facing * 7.0, 2.0)
	_update_visual_state(delta)


func _unhandled_input(event: InputEvent) -> void:
	if not controls_enabled or hook_state != Hook.ATTACHED:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and not anchor_brake:
			rope_len = maxf(_min_len(), rope_len - 14.0)
			Sfx.play("tick", -12.0, 1.2)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			rope_len = maxf(rope_len, minf(MAX_ROPE, rope_len + 14.0))
			Sfx.play("tick", -12.0, 0.8)


func _fire_hook() -> void:
	if hook_state == Hook.ATTACHED:
		detach()
	var probe := probe_aim()
	hook_target_valid = probe.valid
	hook_target_brake = probe.brake
	hook_target_body = null
	if probe.body is Node2D:
		hook_target_body = probe.body
		hook_target_local = hook_target_body.to_local(probe.point + probe.normal * 1.5)
	hook_target_point = probe.point + probe.normal * 1.5
	hook_pos = global_position
	hook_state = Hook.FLYING
	hook_fired.emit()


func _hook_target_world() -> Vector2:
	if hook_target_body and is_instance_valid(hook_target_body):
		return hook_target_body.to_global(hook_target_local)
	return hook_target_point


func _update_hook_projectile(delta: float) -> void:
	match hook_state:
		Hook.FLYING:
			var target := _hook_target_world()
			hook_pos = hook_pos.move_toward(target, HOOK_SPEED * delta)
			if hook_pos.distance_to(target) < 0.5:
				if hook_target_valid and hook_target_body and is_instance_valid(hook_target_body) \
						and global_position.distance_to(target) <= MAX_ROPE + 12.0 and _target_still_grappable():
					_attach(target)
				else:
					hook_state = Hook.RETRACTING
					hook_missed.emit(target)
			elif global_position.distance_to(hook_pos) > MAX_ROPE + 30.0:
				hook_state = Hook.RETRACTING
		Hook.RETRACTING:
			hook_pos = hook_pos.move_toward(global_position, HOOK_RETRACT_SPEED * delta)
			if hook_pos.distance_to(global_position) < 10.0:
				hook_state = Hook.IDLE
		Hook.ATTACHED:
			hook_pos = anchor_world
			if anchor_body == null or not is_instance_valid(anchor_body) or not _anchor_still_grappable():
				detach()
		Hook.IDLE:
			hook_pos = global_position


func _target_still_grappable() -> bool:
	if hook_target_body.has_method("can_grapple"):
		return bool(hook_target_body.call("can_grapple"))
	return true


func _anchor_still_grappable() -> bool:
	if anchor_body.has_method("can_grapple"):
		return bool(anchor_body.call("can_grapple"))
	return true


func _attach(point: Vector2) -> void:
	anchor_body = hook_target_body
	anchor_local = hook_target_local
	anchor_world = point
	_anchor_prev = point
	anchor_vel = Vector2.ZERO
	anchor_brake = hook_target_brake
	wraps.clear()
	rope_len = clampf(global_position.distance_to(point), MIN_ROPE, MAX_ROPE)
	hook_state = Hook.ATTACHED
	hook_attached.emit(point)


func detach(play_sound := true) -> void:
	if hook_state == Hook.ATTACHED:
		hook_state = Hook.RETRACTING
		hook_pos = anchor_world
		if play_sound:
			hook_released.emit()
	anchor_body = null
	anchor_brake = false
	brake_slip = 0.0
	wraps.clear()
	rope_taut = false
	rope_tension = 0.0


func _min_len() -> float:
	return MIN_ROPE + _wrap_fixed_length()


func _update_reel(delta: float) -> void:
	if not controls_enabled:
		return
	var heavy := sqrt(BASE_MASS / total_mass())
	var before := rope_len
	if Input.is_action_pressed("reel_in") and not anchor_brake:
		var slack_now := (rope_len - _wrap_fixed_length()) - global_position.distance_to(current_pivot())
		var spd := REEL_IN_SPEED * heavy
		if slack_now > 6.0:
			spd *= 3.0  # take up slack quickly
		rope_len = maxf(_min_len(), rope_len - spd * delta)
	elif Input.is_action_pressed("reel_out"):
		rope_len = maxf(rope_len, minf(MAX_ROPE, rope_len + REEL_OUT_SPEED * delta))
	_reel_accum += absf(rope_len - before)
	if _reel_accum > 22.0:
		_reel_accum = 0.0
		Sfx.play("tick", -14.0, 1.15 if rope_len < before else 0.85)


func _wrap_fixed_length() -> float:
	if wraps.is_empty():
		return 0.0
	var total := 0.0
	var prev := anchor_world
	for w in wraps:
		total += prev.distance_to(w.p)
		prev = w.p
	return total


## ------------------------------------------------------------------ carrying

func try_pickup() -> bool:
	var best = null
	var best_d := PICKUP_RANGE
	for c in get_tree().get_nodes_in_group("crate"):
		if c.carried:
			continue
		var d: float = c.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = c
	if best == null:
		return false
	carried = best
	load_mass = best.load_mass
	mass = total_mass()
	best.set_carried(true, self)
	picked_up.emit(best)
	return true


func throw_carried() -> void:
	if carried == null:
		return
	var c = carried
	var dir := aim_world - global_position
	var gentle := dir.length() < 50.0
	dir = dir.normalized() if dir.length() > 0.1 else Vector2(facing, -0.3).normalized()
	var impulse := THROW_IMPULSE * (0.25 if gentle else 1.0)
	var release_pos := global_position + dir * 14.0
	if not _point_free(release_pos, 8.0):
		release_pos = global_position
	carried = null
	load_mass = 0.0
	mass = total_mass()
	var crate_vel: Vector2 = linear_velocity + dir * (impulse / c.load_mass)
	# throwing toward a hoist hopper close by lobs the crate on an arc that drops it in
	var lob := _hopper_lob(release_pos, dir, c)
	if lob != Vector2.INF:
		crate_vel = lob
		impulse = lob.length() * c.load_mass
	# conservation of momentum: the worker recoils away from the throw
	var recoil := -dir * (impulse / BASE_MASS)
	_external_impulse_vel += recoil
	c.set_carried(false, self)
	c.release(release_pos, crate_vel, self)
	thrown.emit(c)


## A throw aimed roughly at a nearby hopper: the launch velocity that lands the crate in it.
func _hopper_lob(from: Vector2, dir: Vector2, c) -> Vector2:
	var g: float = float(ProjectSettings.get_setting("physics/2d/default_gravity", 980.0)) * c.gravity_scale
	var best := Vector2.INF
	var best_d := 240.0
	for l in get_tree().get_nodes_in_group("lift"):
		var mouth: Vector2 = l.basket.global_position + Vector2(l.basket_rect.size.x * 0.5, 14.0)
		var to: Vector2 = mouth - from
		if to.length() > best_d or to.length() < 8.0:
			continue
		if dir.dot(to.normalized()) < 0.6:          # within about 50 degrees of the hopper
			continue
		var t := clampf(to.length() / 260.0, 0.3, 0.6)
		best = Vector2(to.x / t, (to.y - 0.5 * g * t * t) / t)
		best_d = to.length()
	return best


func _drop_carried_in_place() -> void:
	var c = carried
	carried = null
	load_mass = 0.0
	mass = total_mass()
	c.set_carried(false, self)
	c.release(global_position, linear_velocity, self)


func _point_free(p: Vector2, r: float) -> bool:
	var q := PhysicsShapeQueryParameters2D.new()
	var s := CircleShape2D.new()
	s.radius = r
	q.shape = s
	q.transform = Transform2D(0.0, p)
	q.collision_mask = 1
	return get_world_2d().direct_space_state.intersect_shape(q, 1).is_empty()


var _external_impulse_vel := Vector2.ZERO


## ------------------------------------------------------------------ physics

func _integrate_forces(state: PhysicsDirectBodyState2D) -> void:
	var dt := state.step
	var v := state.linear_velocity
	var p := state.transform.origin
	var m := total_mass()

	# --- contacts: grounding + impacts
	grounded = false
	ground_body = null
	var hit_normal := Vector2.ZERO
	var lip := 0.0          # a low edge in front of the feet (sign = which side it is on)
	for i in state.get_contact_count():
		var n := state.get_contact_local_normal(i)
		var cp := state.get_contact_local_position(i)
		if cp.y - p.y > 3.0 and absf(n.x) > 0.2:
			lip = -signf(n.x)
		if n.y < -0.55:
			grounded = true
			ground_normal = n
			ground_body = state.get_contact_collider_object(i)
		hit_normal += n
	var dv := v - _prev_vel
	var impact_speed := dv.length()
	if impact_speed > 330.0 and state.get_contact_count() > 0 and _impact_cooldown <= 0.0:
		_impact_cooldown = 0.12
		var n2 := hit_normal.normalized() if hit_normal.length() > 0.01 else -dv.normalized()
		impact.emit(impact_speed * sqrt(m / BASE_MASS), p - n2 * RADIUS, n2)

	# --- forces
	v.y += GRAVITY * dt
	v += _external_force / m * dt
	_external_force = Vector2.ZERO
	v += _external_impulse_vel
	_external_impulse_vel = Vector2.ZERO

	var input_x := scripted_walk
	if controls_enabled:
		input_x = Input.get_action_strength("swing_right") - Input.get_action_strength("swing_left")

	# --- rope anchor tracking
	if hook_state == Hook.ATTACHED and anchor_body and is_instance_valid(anchor_body):
		anchor_world = anchor_body.to_global(anchor_local)
		anchor_vel = (anchor_world - _anchor_prev) / dt
		_anchor_prev = anchor_world
		_update_wraps(state.get_space_state(), p)

	var attached := hook_state == Hook.ATTACHED
	var slippery := false
	if ground_body is Node and (ground_body as Node).has_meta("slippery"):
		slippery = true

	# --- player control
	if attached and rope_taut and not grounded:
		if not anchor_brake:
			var n := (p - current_pivot()).normalized()
			var t := Vector2(-n.y, n.x)
			if t.x < 0.0:
				t = -t
			var below := clampf(n.y + 0.45, 0.0, 1.0)
			v += t * input_x * PUMP_ACCEL * (BASE_MASS / m) * below * dt
	elif grounded:
		var load_k := BASE_MASS / m
		var accel := WALK_ACCEL * (0.12 if slippery else 1.0)
		var target := input_x * WALK_SPEED * load_k
		if input_x != 0.0:
			v.x = move_toward(v.x, target, accel * dt)
			# step over a low lip or out of a seam: walking never jams on a small edge
			if lip != 0.0 and signf(input_x) == lip:
				v.y = minf(v.y, -75.0)
	else:
		v.x += input_x * AIR_CONTROL * dt

	# --- drag
	var spd := v.length()
	if spd > 1.0:
		v -= v / spd * minf(spd, DRAG * spd * spd * dt)

	# --- rope constraint (inextensible, slack allowed)
	rope_taut = false
	rope_tension = 0.0
	brake_slip = 0.0
	if attached:
		var pivot := current_pivot()
		var L := maxf(rope_len - _wrap_fixed_length(), 4.0)
		var d := p - pivot
		var dist := d.length()
		if dist > 0.001:
			var n := d / dist
			var pivot_vel := anchor_vel if wraps.is_empty() else Vector2.ZERO
			var rel := v - pivot_vel
			var vr := rel.dot(n)
			var err := L - dist
			if anchor_brake and err < 0.0:
				# the line skidded: pay it out to where the body actually is
				rope_len += -err
				err = 0.0
				if rope_len > BRAKE_RIP:
					_brake_rip = true
			var vr_max := 0.0
			if err < 0.0:
				vr_max = maxf(err * ROPE_STIFFNESS / dt, -700.0)
			else:
				vr_max = err / dt
			if vr > vr_max:
				var dvr := vr - vr_max
				# stone hook: the line can only bleed off so much speed; the rest skids it out
				var hold := BRAKE_DECEL * (BASE_MASS / m) * dt
				if anchor_brake and dvr > hold:
					brake_slip = dvr - hold
					v -= n * hold
					rope_tension = hold / dt
				else:
					v -= n * dvr
					rope_tension = dvr / dt
			rope_taut = dist >= L - 2.0
			if anchor_brake and rope_taut:
				var tn := Vector2(-n.y, n.x)
				var vt := (v - pivot_vel).dot(tn)
				v -= tn * vt * (1.0 - exp(-BRAKE_DAMP * dt))

	state.linear_velocity = v
	_prev_vel = v


func _update_wraps(space: PhysicsDirectSpaceState2D, p: Vector2) -> void:
	# unwrap: the rope swung back past the bend
	while wraps.size() > 0:
		var w: Dictionary = wraps[wraps.size() - 1]
		var prev: Vector2 = wraps[wraps.size() - 2].p if wraps.size() > 1 else anchor_world
		var wp: Vector2 = w.p
		var c := (wp - prev).cross(p - wp)
		if c * float(w.s) < 0.0:
			wraps.pop_back()
		else:
			break
	# wrap: geometry now blocks the line to the pivot
	var pivot := current_pivot()
	var q := PhysicsRayQueryParameters2D.create(p, pivot, MASK_WRAP, [get_rid()])
	var res := space.intersect_ray(q)
	if res.is_empty():
		return
	if (res.position as Vector2).distance_to(pivot) < 4.0:
		return
	var corner := _find_corner(res.collider, res.position, res.normal, p, pivot)
	if corner.distance_to(pivot) < 3.0 or corner.distance_to(p) < 3.0:
		return
	var s := signf((corner - pivot).cross(p - corner))
	if s == 0.0:
		s = 1.0
	wraps.append({"p": corner, "s": s})
	if wraps.size() > 10:
		detach()


func _find_corner(collider, hit: Vector2, normal: Vector2, p: Vector2, pivot: Vector2) -> Vector2:
	if collider is Node and (collider as Node).has_method("world_corners"):
		var corners: PackedVector2Array = collider.world_corners()
		var center := Vector2.ZERO
		for c in corners:
			center += c
		center /= maxf(1.0, corners.size())
		var best := hit
		var best_d := INF
		for c in corners:
			var on_seg := Geometry2D.get_closest_point_to_segment(c, p, pivot)
			var d := on_seg.distance_to(c)
			if d < best_d:
				best_d = d
				best = c
		return best + (best - center).normalized() * 3.0
	return hit + normal * 3.0


## ------------------------------------------------------------------ visuals

## Ending pose: sat on the roof, legs out, looking at the sunrise.
func _draw_sitting() -> void:
	var f := facing
	var hip := Vector2(0, 7)
	var neck := hip + Vector2(-f * 1.5, -10)
	var head := neck + Vector2(0, -4)
	var suit := Color(0.22, 0.25, 0.3)
	var dark := Color(0.12, 0.1, 0.1)
	for k: float in [0.0, 1.5]:
		var knee := hip + Vector2(f * 5.0, -3.0 + k)
		var foot := knee + Vector2(f * 4.5, 3.0)
		draw_line(hip, knee, suit, 2.6, true)
		draw_line(knee, foot, suit, 2.4, true)
		draw_line(foot, foot + Vector2(f * 2.0, 0), dark, 2.4, true)
	draw_colored_polygon(PackedVector2Array([hip + Vector2(-3.4, 0), hip + Vector2(3.4, 0), neck + Vector2(3.8, 0), neck + Vector2(-3.8, 0)]), Color(0.93, 0.45, 0.12))
	draw_line(neck + Vector2(0, 1), hip + Vector2(f * 6.0, -4.0), suit, 2.2, true)   # arm resting on knee
	draw_line(neck + Vector2(0, 1), hip + Vector2(-f * 5.0, 1.0), suit, 2.2, true)   # leaning back on a hand
	draw_circle(head, 3.6, Color(0.86, 0.68, 0.52))
	var helmet := PackedVector2Array()
	for i in 9:
		var a := -PI + PI * float(i) / 8.0
		helmet.append(head + Vector2(cos(a), sin(a)) * 4.4)
	draw_colored_polygon(helmet, Color(0.95, 0.76, 0.15))
	draw_circle(head + Vector2(f * 3.2, -1.6), 1.3, Color(1.0, 0.97, 0.8))


func _process(_delta: float) -> void:
	var aim := (aim_world - global_position)
	_lamp.position = aim.limit_length(40.0) if aim.length() > 1.0 else Vector2.ZERO
	_beam.queue_redraw()
	queue_redraw()


func _draw_beam() -> void:
	var dir := (aim_world - global_position)
	if dir.length() < 1.0:
		return
	dir = dir.normalized()
	var o := Vector2(sin(lean), -cos(lean)) * 14.0 + Vector2(0, 3)
	var length := 190.0
	var a := 0.28
	var warm := Color(1.0, 0.88, 0.65, 0.13)
	var clear := Color(1.0, 0.88, 0.65, 0.0)
	var pts := PackedVector2Array([o])
	var cols := PackedColorArray([warm])
	for i in 7:
		var t := -a + 2.0 * a * float(i) / 6.0
		pts.append(o + dir.rotated(t) * length)
		cols.append(clear)
	_beam.draw_polygon(pts, cols)


func _update_visual_state(delta: float) -> void:
	var v := linear_velocity
	var target_lean := 0.0
	if hook_state == Hook.ATTACHED:
		var d := current_pivot() - global_position
		target_lean = atan2(d.x, -d.y)
		facing = signf(d.x) if absf(d.x) > 4.0 else facing
	else:
		target_lean = clampf(v.x / 900.0, -0.5, 0.5)
		if absf(v.x) > 15.0:
			facing = signf(v.x)
		var aim_dx := aim_world.x - global_position.x
		if grounded and absf(v.x) < 15.0 and absf(aim_dx) > 4.0:
			facing = signf(aim_dx)
	# bend against a gust, and flutter with it
	target_lean -= wind_lean * 0.28 + sin(Time.get_ticks_msec() * 0.03) * 0.04 * absf(wind_lean)
	wind_lean = move_toward(wind_lean, 0.0, delta * 2.0)
	lean = lerp_angle(lean, target_lean, 1.0 - exp(-12.0 * delta))
	# legs: damped spring lagging behind body acceleration
	var accel_push := -v.x / 600.0
	_leg_vel += ((accel_push - leg_swing) * 90.0 - _leg_vel * 9.0) * delta
	leg_swing = clampf(leg_swing + _leg_vel * delta, -1.1, 1.1)
	if grounded and absf(v.x) > 10.0:
		walk_phase += absf(v.x) * delta * 0.25
	else:
		walk_phase = lerpf(walk_phase, roundf(walk_phase / PI) * PI, 1.0 - exp(-8.0 * delta))


func _draw() -> void:
	if sitting:
		_draw_sitting()
		return
	var up := Vector2(sin(lean), -cos(lean))
	var right := Vector2(-up.y, up.x)
	var hip := Vector2(0, 3) - up * 0.0
	var neck := hip + up * 10.0
	var head := neck + up * 4.0
	var vest := Color(0.93, 0.45, 0.12)
	var dark := Color(0.12, 0.1, 0.1)
	var suit := Color(0.22, 0.25, 0.3)
	# legs
	for side: float in [-1.0, 1.0]:
		var swing: float = leg_swing * 0.6 + sin(walk_phase + (0.0 if side < 0 else PI)) * 0.45
		var leg_dir := (-up).rotated(swing * side * 0.5 + leg_swing * 0.4)
		var knee := hip + right * side * 1.8 + leg_dir * 4.5
		var foot := knee + leg_dir.rotated(-0.25 * side) * 4.5
		draw_line(hip + right * side * 1.5, knee, suit, 2.6, true)
		draw_line(knee, foot, suit, 2.4, true)
		draw_line(foot, foot + right * facing * 2.0, dark, 2.4, true)
	# torso
	var torso := PackedVector2Array([
		hip - right * 3.4, hip + right * 3.4, neck + right * 3.8, neck - right * 3.8])
	draw_colored_polygon(torso, vest)
	draw_line(hip + up * 4.5 - right * 3.6, hip + up * 4.5 + right * 3.6, Color(0.95, 0.9, 0.55), 1.4)
	# arms
	var shoulder := neck - up * 1.0
	var hand: Vector2
	if hook_state == Hook.ATTACHED or hook_state == Hook.FLYING:
		var to_hook := (hook_pos - global_position).normalized()
		hand = shoulder + to_hook * 8.0
		draw_line(shoulder, hand, suit, 2.4, true)
		draw_line(shoulder + right * 1.0, shoulder + right * 1.0 + to_hook * 7.0, suit, 2.2, true)
	else:
		var aim := (aim_world - global_position).normalized()
		hand = shoulder + aim * 7.5
		draw_line(shoulder, hand, suit, 2.4, true)
		draw_line(shoulder, shoulder - up * 6.5 + right * facing * 1.5, suit, 2.2, true)
	# launcher on the hand
	draw_circle(hand, 1.8, Color(0.35, 0.38, 0.42))
	# head + helmet + lamp
	draw_circle(head, 3.6, Color(0.86, 0.68, 0.52))
	var helmet := PackedVector2Array()
	for i in 9:
		var a := lean - PI + PI * float(i) / 8.0
		helmet.append(head + Vector2(cos(a), sin(a)) * 4.4)
	draw_colored_polygon(helmet, Color(0.95, 0.76, 0.15))
	draw_line(head - right * 4.8 + up * 0.2, head + right * 4.8 + up * 0.2, Color(0.75, 0.55, 0.1), 1.2)
	var lamp := head + right * facing * 3.2 + up * 1.6
	draw_circle(lamp, 1.3, Color(1.0, 0.97, 0.8))
