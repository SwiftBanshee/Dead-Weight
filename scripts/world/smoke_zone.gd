class_name SmokeZone
extends Node
## The Governor's brakes vent thick smoke on a cycle. While it is thick you can only see
## a small pool around your headlamp. A hiss warns you a couple of seconds before.
## main.gd reads `density_at(pos)` and hands it to the overlay.

enum Phase { CALM, WARN, THICK, CLEAR }

var rect := Rect2()
var phase := Phase.CALM
var density := 0.0
var _t := 0.0
var _rng := RandomNumberGenerator.new()


func setup(r: Rect2, seed_v := 909) -> SmokeZone:
	rect = r
	add_to_group("smoke_zone")
	_rng.seed = seed_v
	_t = _rng.randf_range(6.0, 10.0)
	return self


func density_at(p: Vector2) -> float:
	return density if rect.has_point(p) else 0.0


func warning_at(p: Vector2) -> bool:
	return phase == Phase.WARN and rect.has_point(p)


func _physics_process(delta: float) -> void:
	_t -= delta
	match phase:
		Phase.CALM:
			density = move_toward(density, 0.0, delta)
			if _t <= 0.0:
				phase = Phase.WARN
				_t = 1.8
		Phase.WARN:
			density = move_toward(density, 0.25, delta * 0.4)
			if _t <= 0.0:
				phase = Phase.THICK
				_t = _rng.randf_range(3.5, 5.0)
		Phase.THICK:
			density = move_toward(density, 1.0, delta * 1.6)
			if _t <= 0.0:
				phase = Phase.CLEAR
				_t = 2.0
		Phase.CLEAR:
			density = move_toward(density, 0.0, delta * 0.55)
			if _t <= 0.0:
				phase = Phase.CALM
				_t = _rng.randf_range(10.0, 16.0)
