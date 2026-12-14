class_name InnerVoice
extends Node
## The worker's inner monologue: short lines typed out above their head with a mumbled
## voice. Driven by game events (falls, zones, loads, misses) plus the occasional idle
## thought, so long climbs aren't just rope creak. Never repeats a line until its pool
## has been used up, and keeps quiet most of the time.

const POOLS := {
	"start": ["Shift starts at the bottom. Always has.", "Right. Up the Hollow. Again.",
		"Hook, gloves, bad knees. Let's go."],
	"continue": ["Where was I. Right. Up.", "Hands remember before I do.", "Still here. Still climbing."],
	"first_steel": ["Steel bites. Rust just spits the hook back."],
	"first_brake": ["Stone won't hold me up. It'll slow me down, though."],
	"brake_rip": ["Tore loose. Still beats hitting the floor.", "Slowed me down, at least.",
		"Stone gives. Steel doesn't."],
	"miss": ["Breathe. Aim. Then fire.", "Blue rim. Look for the blue rim.", "Steady hands. Steady.",
		"Small bolts. Smaller patience."],
	"fall_small": ["Okay. Not so bad.", "Up again. That's the job.", "My knees disagree with that.",
		"Lost a bit. Only a bit.", "Fine. Fine. I'm fine."],
	"fall_big": ["...", "That's a whole shift, gone.", "Don't think about it. Just climb.",
		"The machine always takes something back.", "I've fallen further. Haven't I?",
		"Okay. Again. Slower this time."],
	"recover": ["Back where I was. Don't do that again.", "Caught up with myself."],
	"impact": ["Ow.", "That'll bruise.", "Ribs. Still there.", "Easy. Easy."],
	"pickup": ["Forty kilos of dead weight. Lovely.", "Heavy things have their uses."],
	"pickup_heavy": ["Eighty kilos. My spine files a complaint.", "This drum weighs more than I do."],
	"hang": ["Arms are going numb.", "Can't hang here all shift.", "Swing, you coward.",
		"Pick a hold. Any hold."],
	"new_best": ["Never been this high before.", "New air up here.", "Nobody's been here in years."],
	"summit": ["Is that... daylight? Through the hatch?"],
	"smoke": ["Smoke. Can't see a thing. Hold on and wait.", "Brakes are venting again. Stay put.",
		"Breathe through the sleeve. Wait it out."],
	"zone_1": ["Assembly line. Everything up here gets carried somewhere. Including me."],
	"zone_2": ["Furnace. Keep moving or cook."],
	"zone_3": ["The shaft. Nothing up here but bolts and nerve."],
	"zone_4": ["Boiler room. Watch the needles, not the steam."],
	"zone_5": ["Bucket elevators. Hook a tray and hang on."],
	"zone_6": ["The foundry. Grab the hanger, never the bucket."],
	"zone_7": ["The smokestack. Breathe shallow."],
	"zone_8": ["The chimney. Sky's up there somewhere."],
	"gate": ["Me on the deck, crate in the hopper. Then up.", "Stand on the deck first. Then toss the crate in the hopper."],
	"gate_nocrate": ["The hoist won't move without weight in the hopper.", "No crate. ...I left it down on the assembly line, didn't I."],
	"crumble": ["It's going! Move!", "Don't stop on the rotten ones."],
	"amb_0": ["Somebody built all this. Then everybody left.", "Shelves full of parts nobody ordered.",
		"The cranes stopped years ago. The machine didn't.", "Rust everywhere. Even in my teeth."],
	"amb_1": ["Two crates for one worker. Fair trade.", "The presses never miss. I'd better not either.",
		"Whatever they made here, they made a lot of it.", "Every tray goes up. Then it comes back down."],
	"amb_2": ["Too hot to think. Good. Thinking slows me down.", "The vents breathe like something asleep.",
		"Sweat in my eyes. Steel in my hands.", "Don't touch the orange. Never touch the orange."],
	"amb_3": ["Wind's coming from somewhere up there.", "Just stone and bolts. Small bolts.",
		"Don't look down. ...Okay, I looked.", "Walls are close. Use them if I slip."],
	"amb_4": ["Red line means go. Or means don't. Watch it.", "The pipes are warm. Good grip, though.",
		"Somebody kept these boilers lit for years.", "Every hiss makes me flinch now."],
	"amb_5": ["Everything in here goes round and round. Except me.", "Ride it up. Step off at the top.",
		"Don't get pulled into the pulley.", "Count the trays. Pick one. Go."],
	"amb_6": ["The air shimmers. Don't look at the buckets.", "If one of those tips, I'm done.",
		"Hot drips. Cold sweat.", "They poured the whole machine right here."],
	"amb_7": ["Count the turns. Wait. Then go.", "It's speeding up. Or I'm slowing down.",
		"One clean grab. That's all I need.", "If I miss here, it's a long way down."],
	"amb_8": ["Cold up here. The machine's warmth stops below.", "The wind wants me off this thing.",
		"I can smell outside. Rain. Grass.", "Almost out. Don't get careless now."],
}

## events that may cut the idle-thought queue and speak soon after another line
const IMPORTANT := ["start", "continue", "first_steel", "first_brake", "fall_big", "fall_small",
	"recover", "summit", "zone_1", "zone_2", "zone_3", "zone_4", "zone_5", "zone_6", "zone_7", "zone_8", "gate", "gate_nocrate", "crumble", "smoke", "new_best", "brake_rip", "pickup_heavy"]

const CHARS_PER_S := 34.0

var hud: HUD
var _bags := {}
var _line := ""
var _shown := 0.0
var _hold := 0.0
var _alpha := 0.0
var _since_end := 100.0
var _queued := ""
var _ambient_t := 0.0
var _hang_t := 0.0
var _hang_cd := 0.0
var _last_vowel := 0
var _syl_acc := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group("inner_voice")
	_rng.randomize()
	reset()


func reset() -> void:
	_line = ""
	_queued = ""
	_alpha = 0.0
	_since_end = 100.0
	_ambient_t = _rng.randf_range(35.0, 55.0)
	_hang_t = 0.0
	_hang_cd = 0.0
	_push()


func clear() -> void:
	_line = ""
	_queued = ""
	_alpha = 0.0
	_push()


func speaking() -> bool:
	return _line != ""


## Ask the worker to react to something. Unimportant lines are dropped if busy.
func event(key: String) -> void:
	if not Settings.monologue or not POOLS.has(key):
		return
	var important := key in IMPORTANT
	if speaking():
		if important:
			_queued = key
		return
	if not important and _since_end < 8.0:
		return
	if important and _since_end < 0.6:
		_queued = key
		return
	_say(_pick(key))


func _pick(key: String) -> String:
	var bag: Array = _bags.get(key, [])
	if bag.is_empty():
		bag = range(POOLS[key].size())
		bag.shuffle()
		_bags[key] = bag
	return POOLS[key][bag.pop_back()]


func _say(line: String) -> void:
	_line = line
	_shown = 0.0
	_hold = 1.6 + line.length() * 0.045
	_syl_acc = 0.0


## Called every frame while playing.
func tick(delta: float, zone: int, player: Player) -> void:
	_since_end += delta
	_hang_cd = maxf(0.0, _hang_cd - delta)
	if speaking():
		var before := int(_shown)
		_shown = minf(_line.length(), _shown + CHARS_PER_S * delta)
		for i in range(before, int(_shown)):
			_voice_char(_line[i], i)
		if int(_shown) >= _line.length():
			_hold -= delta
			if _hold <= 0.0:
				_line = ""
				_since_end = 0.0
		_alpha = move_toward(_alpha, 1.0 if _line != "" else 0.0, delta * 5.0)
	else:
		_alpha = move_toward(_alpha, 0.0, delta * 3.0)
		if _queued != "" and _since_end > 0.6:
			var q := _queued
			_queued = ""
			event(q)
	# idle thoughts break up long stretches of rope and wind
	_ambient_t -= delta
	if _ambient_t <= 0.0:
		_ambient_t = _rng.randf_range(50.0, 85.0)
		event("amb_%d" % clampi(zone, 0, Zones.LIST.size() - 1))
	# dangling without doing anything
	var still := player.hook_state == Player.Hook.ATTACHED and player.linear_velocity.length() < 40.0
	_hang_t = _hang_t + delta if still else 0.0
	if _hang_t > 14.0 and _hang_cd <= 0.0:
		_hang_cd = 70.0
		event("hang")
	_push(player)


func _voice_char(c: String, idx: int) -> void:
	var lc := c.to_lower()
	var v := "aeiou".find(lc)
	if lc == "y":
		v = 2
	if v >= 0:
		_last_vowel = v
	if not (lc >= "a" and lc <= "z"):
		return
	_syl_acc += 1.0
	if _syl_acc < 2.6:
		return
	_syl_acc = 0.0
	var end_drop := 0.9 if idx > _line.length() - 4 else 1.0
	var question := 1.12 if _line.ends_with("?") and idx > _line.length() - 6 else 1.0
	Sfx.play_syllable(_last_vowel if v < 0 else v, _rng.randf_range(0.94, 1.08) * end_drop * question)


func _push(player: Player = null) -> void:
	if hud == null:
		return
	hud.voice_full = _line if _line != "" else hud.voice_full
	hud.voice_text = _line.substr(0, int(_shown)) if _line != "" else hud.voice_text
	hud.voice_alpha = _alpha
	if player:
		hud.voice_pos = player.get_viewport().get_canvas_transform() * (player.global_position + Vector2(0, -34))
