extends Node
## Procedural sound design for DEAD WEIGHT.
## Every sound is synthesized at startup on a worker thread (no audio assets needed),
## then played through small pools of one-shot players and a set of named loops.

signal ready_to_play

const SR := 22050
const WT_SIZE := 2048

var streams: Dictionary = {}
var audio_ready := false

var _thread: Thread
var _pool: Array[AudioStreamPlayer] = []
var _pool2d: Array[AudioStreamPlayer2D] = []
var _pool_i := 0
var _pool2d_i := 0
var _loops: Dictionary = {}   # name -> AudioStreamPlayer
var _loop_target: Dictionary = {}  # name -> linear volume target
var _rng := RandomNumberGenerator.new()
var _saw_table := PackedFloat32Array()
var _pending_2d: Array = []   # WeakRefs to positional loop players created before audio was ready
var _voice: Array[AudioStreamPlayer] = []
var _voice_i := 0
## vowel formants (F1, F2) for the worker's mumbled voice: a e i o u
const VOWELS := [[730.0, 1090.0], [530.0, 1840.0], [300.0, 2200.0], [570.0, 840.0], [320.0, 870.0]]

const LOOP_DEFS := {
	"music_pad": "Music", "music_pulse": "Music", "music_high": "Music",
	"machine": "SFX", "wind": "SFX", "whoosh": "SFX", "creak": "SFX", "scrape": "SFX",
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in 24:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	for i in 24:
		var p2 := AudioStreamPlayer2D.new()
		p2.bus = "SFX"
		p2.max_distance = 1400.0
		p2.attenuation = 1.6
		add_child(p2)
		_pool2d.append(p2)
	for i in 3:
		var vp := AudioStreamPlayer.new()
		vp.bus = "Voice"
		add_child(vp)
		_voice.append(vp)
	for loop_name in LOOP_DEFS:
		var lp := AudioStreamPlayer.new()
		lp.bus = LOOP_DEFS[loop_name]
		lp.volume_db = -80.0
		add_child(lp)
		_loops[loop_name] = lp
		_loop_target[loop_name] = 0.0
	_thread = Thread.new()
	_thread.start(_generate_all)


func _exit_tree() -> void:
	if _thread and _thread.is_started():
		_thread.wait_to_finish()


func _process(delta: float) -> void:
	if not audio_ready:
		return
	for loop_name in _loops:
		var lp: AudioStreamPlayer = _loops[loop_name]
		var target: float = _loop_target[loop_name]
		var cur := db_to_linear(lp.volume_db) if lp.volume_db > -79.0 else 0.0
		cur = move_toward(cur, target, delta * 1.5)
		lp.volume_db = linear_to_db(cur) if cur > 0.0005 else -80.0


## --------------------------------------------------------------- public API

func play(sound: String, volume_db := 0.0, pitch := 1.0, pitch_jitter := 0.06) -> void:
	if not audio_ready or not streams.has(sound):
		return
	var p := _pool[_pool_i]
	_pool_i = (_pool_i + 1) % _pool.size()
	p.stream = streams[sound]
	p.volume_db = volume_db
	p.pitch_scale = maxf(0.05, pitch * (1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)))
	p.play()


func play_at(sound: String, pos: Vector2, volume_db := 0.0, pitch := 1.0, pitch_jitter := 0.08) -> void:
	if not audio_ready or not streams.has(sound):
		return
	var p := _pool2d[_pool2d_i]
	_pool2d_i = (_pool2d_i + 1) % _pool2d.size()
	p.global_position = pos
	p.stream = streams[sound]
	p.volume_db = volume_db
	p.pitch_scale = maxf(0.05, pitch * (1.0 + _rng.randf_range(-pitch_jitter, pitch_jitter)))
	p.play()


## One mumbled syllable of the inner monologue (vowel 0..4).
func play_syllable(vowel: int, pitch := 1.0, volume_db := -9.0) -> void:
	var key := "syl_%d" % clampi(vowel, 0, VOWELS.size() - 1)
	if not audio_ready or not streams.has(key):
		return
	var p := _voice[_voice_i]
	_voice_i = (_voice_i + 1) % _voice.size()
	p.stream = streams[key]
	p.volume_db = volume_db
	p.pitch_scale = pitch * (1.0 + _rng.randf_range(-0.05, 0.05))
	p.play()


func set_loop(loop_name: String, linear: float, pitch := -1.0) -> void:
	if not _loops.has(loop_name):
		return
	_loop_target[loop_name] = clampf(linear, 0.0, 1.5)
	if pitch > 0.0:
		_loops[loop_name].pitch_scale = pitch


func silence_loops(except_music := false) -> void:
	for loop_name in _loop_target:
		if except_music and String(loop_name).begins_with("music"):
			continue
		_loop_target[loop_name] = 0.0


## Makes a looping positional player (gears, vents...). Returns null until audio is audio_ready.
func make_loop_player_2d(sound: String, parent: Node, volume_db := -6.0, max_dist := 700.0) -> AudioStreamPlayer2D:
	var p := AudioStreamPlayer2D.new()
	p.bus = "SFX"
	p.volume_db = volume_db
	p.max_distance = max_dist
	p.attenuation = 2.0
	parent.add_child(p)
	if audio_ready and streams.has(sound):
		p.stream = streams[sound]
		p.play()
	else:
		p.set_meta("pending_sound", sound)
		_pending_2d.append(weakref(p))
	return p


## --------------------------------------------------------------- generation

func _generate_all() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1337
	_saw_table = _build_saw_table()
	var s := {}
	s["clank"] = _wav(_metal(0.9, 310.0, 7.0, 0.5, rng), false)
	s["clank_small"] = _wav(_metal(0.35, 820.0, 16.0, 0.35, rng), false)
	s["attach"] = _wav(_attach(rng), false)
	s["miss"] = _wav(_metal(0.25, 1650.0, 26.0, 0.25, rng), false)
	s["fire"] = _wav(_fire(rng), false)
	s["impact_heavy"] = _wav(_thud(0.9, 46.0, 120.0, 0.9, rng), false)
	s["impact_light"] = _wav(_thud(0.25, 90.0, 140.0, 0.5, rng), false)
	s["tick"] = _wav(_tick(rng), false)
	s["piston"] = _wav(_piston(rng), false)
	s["hiss"] = _wav(_hiss(0.9, rng), false)
	s["crumble"] = _wav(_crumble(rng), false)
	s["pickup"] = _wav(_thud(0.18, 140.0, 90.0, 0.4, rng), false)
	s["throw"] = _wav(_swoosh(0.3, 900.0, rng), false)
	s["rattle"] = _wav(_rattle(rng), false)
	s["summit"] = _wav(_summit(), false)
	s["lift_stop"] = _wav(_metal(0.6, 180.0, 9.0, 0.6, rng), false)
	s["fall_whistle"] = _wav(_swoosh(1.0, 400.0, rng), false)
	s["grind"] = _wav(_grind(rng), true)
	s["roar"] = _wav(_roar(rng), true)
	s["chain_creak"] = _wav(_creak(rng, 3.0, 0.45), true)
	# loops
	s["machine"] = _wav(_machine(rng), true)
	s["wind"] = _wav(_wind(rng), true)
	s["whoosh"] = _wav(_whoosh(rng), true)
	s["creak"] = _wav(_creak(rng, 1.5, 1.0), true)
	s["scrape"] = _wav(_scrape(rng), true)
	for v in VOWELS.size():
		s["syl_%d" % v] = _wav(_syllable(VOWELS[v][0], VOWELS[v][1], rng), false)
	s["music_pad"] = _wav(_music_pad(), true)
	s["music_pulse"] = _wav(_music_pulse(rng), true)
	s["music_high"] = _wav(_music_high(), true)
	call_deferred("_on_generated", s)


func _on_generated(s: Dictionary) -> void:
	streams = s
	audio_ready = true
	for loop_name in _loops:
		var lp: AudioStreamPlayer = _loops[loop_name]
		lp.stream = streams[loop_name]
		lp.play()
	for w in _pending_2d:
		var p = w.get_ref()
		if p != null and is_instance_valid(p) and p.is_inside_tree():
			p.stream = streams.get(p.get_meta("pending_sound"))
			p.play()
	_pending_2d.clear()
	ready_to_play.emit()


func _wav(buf: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i in buf.size():
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = SR
	w.stereo = false
	w.data = bytes
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = buf.size()
	return w


func _new_buf(seconds: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(seconds * SR))
	return b


## Crossfades the tail of a buffer into its head so it loops seamlessly.
func _seamless(buf: PackedFloat32Array, fade_s: float) -> PackedFloat32Array:
	var fade := int(fade_s * SR)
	var n := buf.size() - fade
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = buf[i]
	for i in fade:
		var t := float(i) / fade
		out[i] = buf[i] * t + buf[n + i] * (1.0 - t)
	return out


func _normalize(buf: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var m := 0.0001
	for v in buf:
		m = maxf(m, absf(v))
	var k := peak / m
	for i in buf.size():
		buf[i] *= k
	return buf


func _build_saw_table() -> PackedFloat32Array:
	var t := PackedFloat32Array()
	t.resize(WT_SIZE)
	for i in WT_SIZE:
		var ph := float(i) / WT_SIZE
		var v := 0.0
		for k in range(1, 9):
			v += sin(TAU * ph * k) / k
		t[i] = v * 0.55
	return t


func _saw(phase: float) -> float:
	return _saw_table[int(phase * WT_SIZE) & (WT_SIZE - 1)]


## Inharmonic struck-metal tone (free-bar mode ratios).
func _metal(dur: float, base: float, decay: float, noise_amt: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := _new_buf(dur)
	var ratios := [1.0, 2.76, 5.40, 8.93, 13.34]
	var lp := 0.0
	for i in b.size():
		var t := float(i) / SR
		var v := 0.0
		for k in ratios.size():
			v += sin(TAU * base * ratios[k] * t + k) * exp(-t * decay * (1.0 + k * 0.7)) / (1.0 + k * 0.6)
		var n := rng.randf_range(-1.0, 1.0)
		lp += 0.35 * (n - lp)
		v += lp * noise_amt * exp(-t * 70.0)
		b[i] = v
	return _normalize(b, 0.8)


func _thud(dur: float, f0: float, sweep: float, noise_amt: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := _new_buf(dur)
	var ph := 0.0
	var lp := 0.0
	var lp2 := 0.0
	for i in b.size():
		var t := float(i) / SR
		var f := f0 + sweep * exp(-t * 28.0)
		ph += f / SR
		var env := exp(-t * (5.0 / dur))
		var v := sin(TAU * ph) * env
		var n := rng.randf_range(-1.0, 1.0)
		lp += 0.08 * (n - lp)
		lp2 += 0.08 * (lp - lp2)
		v += lp2 * noise_amt * 6.0 * exp(-t * 18.0)
		b[i] = v
	return _normalize(b, 0.95)


func _attach(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var a := _thud(0.35, 110.0, 200.0, 0.6, rng)
	var m := _metal(0.35, 1240.0, 14.0, 0.4, rng)
	for i in a.size():
		a[i] = a[i] * 0.75 + m[i] * 0.45
	return _normalize(a, 0.9)


func _fire(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := _swoosh(0.28, 2400.0, rng)
	# chain rattle ticks while the line pays out
	for k in 7:
		var start := int((0.02 + k * 0.032) * SR)
		for j in 220:
			if start + j < b.size():
				var t := float(j) / SR
				b[start + j] += sin(TAU * 3100.0 * t) * exp(-t * 300.0) * 0.35
	return _normalize(b, 0.7)


func _swoosh(dur: float, fc: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := _new_buf(dur)
	var low := 0.0
	var band := 0.0
	for i in b.size():
		var t := float(i) / dur / SR
		var f := 2.0 * sin(PI * clampf(fc * (0.4 + t), 60.0, 8000.0) / SR)
		var x := rng.randf_range(-1.0, 1.0)
		low += f * band
		var high := x - low - 0.6 * band
		band += f * high
		b[i] = band * sin(PI * t)
	return _normalize(b, 0.7)


func _tick(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := _new_buf(0.035)
	for i in b.size():
		var t := float(i) / SR
		b[i] = (sin(TAU * 2600.0 * t) * 0.6 + rng.randf_range(-1.0, 1.0) * 0.4) * exp(-t * 180.0)
	return _normalize(b, 0.6)


func _hiss(dur: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := _new_buf(dur)
	var prev := 0.0
	for i in b.size():
		var t := float(i) / SR
		var n := rng.randf_range(-1.0, 1.0)
		b[i] = (n - prev) * exp(-t * 3.5) * minf(1.0, t * 40.0)
		prev = n
	return _normalize(b, 0.55)


func _piston(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var th := _thud(0.7, 52.0, 160.0, 1.0, rng)
	var cl := _metal(0.7, 240.0, 8.0, 0.4, rng)
	var hs := _hiss(0.7, rng)
	for i in th.size():
		th[i] = th[i] * 0.8 + cl[i] * 0.35 + hs[i] * 0.25
	return _normalize(th, 0.95)


func _crumble(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := _new_buf(1.0)
	for k in 26:
		var start := int(rng.randf_range(0.0, 0.8) * SR)
		var f := rng.randf_range(300.0, 1600.0)
		var amp := rng.randf_range(0.2, 0.8)
		for j in int(0.08 * SR):
			if start + j < b.size():
				var t := float(j) / SR
				b[start + j] += (sin(TAU * f * t) * 0.5 + rng.randf_range(-1.0, 1.0) * 0.5) * exp(-t * 60.0) * amp
	var low := _thud(1.0, 60.0, 60.0, 1.2, rng)
	for i in b.size():
		b[i] += low[i] * 0.5
	return _normalize(b, 0.85)


func _rattle(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := _new_buf(0.9)
	for k in 18:
		var start := int(rng.randf_range(0.0, 0.75) * SR)
		var f := rng.randf_range(1200.0, 3400.0)
		for j in int(0.03 * SR):
			if start + j < b.size():
				var t := float(j) / SR
				b[start + j] += sin(TAU * f * t) * exp(-t * 160.0) * rng.randf_range(0.2, 0.6)
	return _normalize(b, 0.6)


func _summit() -> PackedFloat32Array:
	var b := _new_buf(5.0)
	var notes := [220.0, 329.63, 440.0, 554.37, 659.25, 880.0]
	for k in notes.size():
		var start := int(k * 0.18 * SR)
		for j in range(start, b.size()):
			var t := float(j - start) / SR
			var f: float = notes[k]
			b[j] += (sin(TAU * f * t) + 0.3 * sin(TAU * f * 2.76 * t) * exp(-t * 3.0)) * exp(-t * 0.9) * 0.3
	return _normalize(b, 0.8)


func _grind(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := _new_buf(1.1)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / SR
		var n := rng.randf_range(-1.0, 1.0)
		lp += 0.15 * (n - lp)
		var am := 0.55 + 0.45 * sin(TAU * 24.0 * t)
		var tone := sin(TAU * 96.0 * t) * 0.3 + sin(TAU * 265.0 * t) * 0.12
		b[i] = (lp * 2.2 * am + tone * am)
	return _normalize(_seamless(b, 0.1), 0.6)


func _roar(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := _new_buf(2.2)
	var lp := 0.0
	var lp2 := 0.0
	for i in b.size():
		var n := rng.randf_range(-1.0, 1.0)
		lp += 0.22 * (n - lp)
		lp2 += 0.04 * (n - lp2)
		b[i] = lp * 0.6 + lp2 * 2.0
	return _normalize(_seamless(b, 0.2), 0.75)


func _creak(rng: RandomNumberGenerator, dur: float, density: float) -> PackedFloat32Array:
	var b := _new_buf(dur)
	var n := b.size()
	var events := int(10 * dur * density)
	for k in events:
		var start := rng.randi_range(0, n - 1)
		var f := rng.randf_range(260.0, 620.0)
		var length := int(rng.randf_range(0.04, 0.16) * SR)
		var ph := 0.0
		for j in length:
			var t := float(j) / SR
			ph += (f * (1.0 + 0.15 * sin(TAU * 14.0 * t))) / SR
			var pulse := 1.0 if fmod(ph * 0.12, 1.0) < 0.5 else 0.35
			b[(start + j) % n] += sin(TAU * ph) * pulse * sin(PI * float(j) / length) * 0.5
	return _normalize(b, 0.6)


## Hook claws skidding down masonry: gritty band noise with crackle.
func _scrape(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := _new_buf(1.4)
	var low := 0.0
	var band := 0.0
	for i in b.size():
		var t := float(i) / SR
		var fc := 1900.0 + 500.0 * sin(TAU * 3.0 * t)
		var f := 2.0 * sin(PI * fc / SR)
		var x := rng.randf_range(-1.0, 1.0)
		low += f * band
		var high := x - low - 0.5 * band
		band += f * high
		var crackle := 1.0 if rng.randf() < 0.004 else 0.0
		b[i] = band * (0.6 + 0.4 * sin(TAU * 17.0 * t)) + crackle * rng.randf_range(-1.0, 1.0)
	return _normalize(_seamless(b, 0.15), 0.6)


## A short voiced vowel: glottal buzz through two formant resonators.
func _syllable(f1: float, f2: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur := 0.12
	var b := _new_buf(dur)
	var ph := 0.0
	var l1 := 0.0
	var b1 := 0.0
	var l2 := 0.0
	var b2 := 0.0
	var g1 := 2.0 * sin(PI * f1 / SR)
	var g2 := 2.0 * sin(PI * f2 / SR)
	for i in b.size():
		var t := float(i) / SR
		var f0 := 122.0 * (1.0 + 0.04 * sin(TAU * 6.0 * t)) * (1.0 - 0.1 * t / dur)
		ph = fmod(ph + f0 / SR, 1.0)
		var src := _saw(ph) + rng.randf_range(-0.08, 0.08)
		l1 += g1 * b1
		var h1 := src - l1 - 0.2 * b1
		b1 += g1 * h1
		l2 += g2 * b2
		var h2 := src - l2 - 0.25 * b2
		b2 += g2 * h2
		var env := minf(1.0, t * 70.0) * pow(maxf(0.0, 1.0 - t / dur), 1.4)
		b[i] = (b1 + b2 * 0.5) * env
	return _normalize(b, 0.55)


func _machine(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur := 4.0
	var b := _new_buf(dur + 0.25)
	var lp := 0.0
	for i in b.size():
		var t := float(i) / SR
		var n := rng.randf_range(-1.0, 1.0)
		lp += 0.02 * (n - lp)
		b[i] = sin(TAU * 41.0 * t) * 0.35 + sin(TAU * 82.0 * t) * 0.12 + lp * 3.5
	var out := _seamless(b, 0.25)
	# distant rhythmic clanks written modulo loop length
	var m := out.size()
	for hit in [0.0, 1.5, 2.0, 3.25]:
		var start := int(hit * SR)
		for j in int(0.5 * SR):
			var t := float(j) / SR
			var v := (sin(TAU * 180.0 * t) + 0.5 * sin(TAU * 497.0 * t)) * exp(-t * 9.0) * 0.18
			out[(start + j) % m] += v
	return _normalize(out, 0.6)


func _wind(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur := 6.0
	var b := _new_buf(dur + 0.5)
	var low := 0.0
	var band := 0.0
	for i in b.size():
		var t := float(i) / SR
		var fc := 380.0 + 260.0 * sin(TAU * 0.17 * t) + 120.0 * sin(TAU * 0.41 * t + 1.0)
		var f := 2.0 * sin(PI * fc / SR)
		var x := rng.randf_range(-1.0, 1.0)
		low += f * band
		var high := x - low - 0.25 * band
		band += f * high
		var gust := 0.6 + 0.4 * sin(TAU * 0.23 * t)
		b[i] = band * gust
	return _normalize(_seamless(b, 0.5), 0.6)


func _whoosh(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var b := _new_buf(2.2)
	var lp := 0.0
	var lp2 := 0.0
	for i in b.size():
		var n := rng.randf_range(-1.0, 1.0)
		lp += 0.12 * (n - lp)
		lp2 += 0.12 * (lp - lp2)
		b[i] = lp2
	return _normalize(_seamless(b, 0.2), 0.7)


func _music_pad() -> PackedFloat32Array:
	# 8 s loop; every frequency is a multiple of 1/8 Hz so the loop is seamless.
	var dur := 8.0
	var b := _new_buf(dur)
	var freqs := [55.0, 82.375, 110.0, 130.875, 164.875]
	var detune := [0.0, 0.25, -0.125, 0.125, 0.25]
	var phases := []
	for k in freqs.size():
		phases.append([0.0, 0.0])
	var lp := 0.0
	for i in b.size():
		var t := float(i) / SR
		var v := 0.0
		for k in freqs.size():
			var ph: Array = phases[k]
			ph[0] = fmod(ph[0] + freqs[k] / SR, 1.0)
			ph[1] = fmod(ph[1] + (freqs[k] + detune[k]) / SR, 1.0)
			v += (_saw(ph[0]) + _saw(ph[1])) * (0.55 if k < 2 else 0.3)
		var swell := 0.7 + 0.3 * sin(TAU * 0.125 * t)
		var cutoff := 0.035 + 0.02 * sin(TAU * 0.125 * t - 1.0)
		lp += cutoff * (v - lp)
		b[i] = lp * swell
	return _normalize(b, 0.55)


func _music_pulse(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur := 8.0
	var b := _new_buf(dur)
	var n := b.size()
	# heartbeat-like low thumps
	for beat in 8:
		for sub in [0.0, 0.28]:
			var start := int((beat + sub) * SR)
			var ph := 0.0
			for j in int(0.4 * SR):
				var t := float(j) / SR
				ph += (48.0 + 50.0 * exp(-t * 30.0)) / SR
				b[(start + j) % n] += sin(TAU * ph) * exp(-t * 9.0) * (0.8 if sub == 0.0 else 0.5)
	# sparse metallic mallet melody (A minor pentatonic)
	var scale := [220.0, 261.625, 293.625, 329.625, 392.0, 440.0]
	var pattern := [0.0, 1.5, 2.25, 3.0, 4.5, 5.0, 6.0, 7.25]
	for k in pattern.size():
		var f: float = scale[rng.randi_range(0, scale.size() - 1)]
		var start := int(pattern[k] * SR)
		for j in int(1.6 * SR):
			var t := float(j) / SR
			var v := (sin(TAU * f * t) + 0.25 * sin(TAU * f * 2.76 * t) * exp(-t * 4.0)) * exp(-t * 2.2) * 0.3
			b[(start + j) % n] += v
	return _normalize(b, 0.5)


func _music_high() -> PackedFloat32Array:
	var dur := 8.0
	var b := _new_buf(dur)
	var freqs := [440.0, 523.25, 659.25, 880.0, 987.75]
	for i in b.size():
		var t := float(i) / SR
		var v := 0.0
		for k in freqs.size():
			var trem := 0.5 + 0.5 * sin(TAU * 0.25 * t + k * 1.3)
			v += sin(TAU * freqs[k] * t) * trem * (0.25 if k < 3 else 0.12)
		v += sin(TAU * 1760.0 * t) * 0.03 * (0.5 + 0.5 * sin(TAU * 0.5 * t))
		b[i] = v * (0.6 + 0.4 * sin(TAU * 0.125 * t + 2.0))
	return _normalize(b, 0.4)

