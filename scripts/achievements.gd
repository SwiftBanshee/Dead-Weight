class_name Achievements
## The short list of things worth bragging about. Unlocks are kept forever (a new climb
## doesn't wipe them); main.gd decides when each one is earned.

const UNDER_TIME := 600.0       # seconds, for CLOCKED OUT EARLY
const LONG_FALL_M := 300.0      # metres in one drop, for LONG WAY DOWN
const TAG_COUNT := 5

const LIST := [
	{"id": "out", "name": "OUT OF THE HOLLOW", "desc": "Reach the roof."},
	{"id": "clean", "name": "CLEAN SHIFT", "desc": "Reach the roof without a single fall."},
	{"id": "early", "name": "CLOCKED OUT EARLY", "desc": "Reach the roof in under 10 minutes."},
	{"id": "roll_call", "name": "ROLL CALL", "desc": "Find all five lost crew tags in one climb."},
	{"id": "long_way", "name": "LONG WAY DOWN", "desc": "Survive a single fall of 300 m or more."},
]


static func info(id: String) -> Dictionary:
	for a in LIST:
		if a.id == id:
			return a
	return {}
