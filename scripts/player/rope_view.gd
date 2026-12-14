extends Node2D
## Draws the cable, the hook head, and the aim indicator (world space).

var player: Player
var show_aim := true
var _time := 0.0
var _attach_flash := 0.0
var _probe := {}


func _ready() -> void:
	z_index = 6


func flash() -> void:
	_attach_flash = 1.0


func _process(delta: float) -> void:
	_time += delta
	_attach_flash = maxf(0.0, _attach_flash - delta * 3.0)
	if player and show_aim and player.controls_enabled:
		_probe = player.probe_aim()
	else:
		_probe = {}
	queue_redraw()


func _draw() -> void:
	if player == null:
		return
	var hand := player.global_position + player.hand_offset
	_draw_aim(hand)
	match player.hook_state:
		Player.Hook.ATTACHED:
			var pts := player.rope_points()
			pts.append(hand)
			# slack sag on the free segment
			var pivot := pts[pts.size() - 2]
			var free_len := player.rope_len - player._wrap_fixed_length()
			var dist := pivot.distance_to(hand)
			var slack := maxf(0.0, free_len - dist)
			var tension_k := clampf(player.rope_tension / 4000.0, 0.0, 1.0)
			var col := Color(0.78, 0.74, 0.66).lerp(Color(1.0, 0.85, 0.6), tension_k * 0.6 + _attach_flash * 0.4)
			for i in pts.size() - 2:
				_cable(pts[i], pts[i + 1], col)
			if slack > 2.0:
				var segs := 14
				var prev := pivot
				for s in range(1, segs + 1):
					var t := float(s) / segs
					var p := pivot.lerp(hand, t)
					p.y += sin(t * PI) * minf(slack * 0.55, 90.0)
					_cable(prev, p, col)
					prev = p
			else:
				# subtle vibration right after attaching
				if _attach_flash > 0.01:
					var mid := pivot.lerp(hand, 0.5)
					var perp := (hand - pivot).orthogonal().normalized()
					mid += perp * sin(_time * 90.0) * 3.0 * _attach_flash
					_cable(pivot, mid, col)
					_cable(mid, hand, col)
				else:
					_cable(pivot, hand, col)
			for w in player.wraps:
				draw_circle(w.p, 1.6, Color(0.6, 0.6, 0.6))
			_draw_hook(pts[0], (pts[0] - pts[1]).normalized(), true)
		Player.Hook.FLYING, Player.Hook.RETRACTING:
			var hp := player.hook_pos
			_cable(hp, hand, Color(0.78, 0.74, 0.66, 0.9))
			var dir := (hp - hand).normalized() if hp.distance_to(hand) > 1.0 else Vector2.UP
			_draw_hook(hp, dir, false)


func _cable(a: Vector2, b: Vector2, col: Color) -> void:
	draw_line(a, b, Color(0.05, 0.04, 0.04, 0.7), 3.2, true)
	draw_line(a, b, col, 1.6, true)


func _draw_hook(pos: Vector2, dir: Vector2, is_set: bool) -> void:
	var perp := dir.orthogonal()
	var steel := Color(0.72, 0.78, 0.84)
	draw_line(pos - dir * 5.0, pos, steel, 2.4, true)
	var spread := 0.6 if is_set else 1.0
	draw_line(pos, pos + (dir + perp * spread).normalized() * 4.5, steel, 2.0, true)
	draw_line(pos, pos + (dir - perp * spread).normalized() * 4.5, steel, 2.0, true)
	if is_set and _attach_flash > 0.0:
		draw_circle(pos, 10.0 * _attach_flash, Color(0.6, 0.95, 1.0, 0.35 * _attach_flash))


func _draw_aim(hand: Vector2) -> void:
	if _probe.is_empty() or player.hook_state == Player.Hook.ATTACHED:
		return
	var point: Vector2 = _probe.point
	var valid: bool = _probe.valid
	var hit: bool = _probe.hit
	var brake: bool = _probe.get("brake", false)
	var col := Color(0.55, 0.95, 1.0, 0.55) if valid else (Color(1.0, 0.35, 0.25, 0.45) if hit else Color(0.8, 0.8, 0.8, 0.18))
	if brake:
		col = Color(1.0, 0.72, 0.3, 0.55)
	# dashed guide line
	var d := point - hand
	var length := d.length()
	if length > 1.0:
		var dir := d / length
		var t := fmod(_time * 60.0, 14.0)
		while t < length:
			var a := hand + dir * t
			var b := hand + dir * minf(t + 6.0, length)
			draw_line(a, b, Color(col.r, col.g, col.b, col.a * 0.6), 1.0, true)
			t += 14.0
	if brake:
		# a bracket: "this will hold, but only as a brake"
		draw_line(point + Vector2(-6, -6), point + Vector2(-6, 6), col, 1.6, true)
		draw_line(point + Vector2(6, -6), point + Vector2(6, 6), col, 1.6, true)
		draw_line(point + Vector2(-6, 0), point + Vector2(6, 0), Color(col, col.a * 0.6), 1.0, true)
	elif valid:
		var pulse := 0.5 + 0.5 * sin(_time * 8.0)
		var r := 6.0 + pulse * 2.0
		draw_arc(point, r, 0.0, TAU, 20, col, 1.5, true)
		for i in 4:
			var a := PI * 0.25 + i * PI * 0.5
			var o := Vector2(cos(a), sin(a))
			draw_line(point + o * (r + 1.5), point + o * (r + 5.0), col, 1.5, true)
		draw_circle(point, 1.8, Color(0.8, 1.0, 1.0, 0.9))
	elif hit:
		draw_line(point + Vector2(-4, -4), point + Vector2(4, 4), col, 1.6, true)
		draw_line(point + Vector2(-4, 4), point + Vector2(4, -4), col, 1.6, true)
	else:
		draw_arc(point, 4.0, 0.0, TAU, 12, col, 1.0, true)
