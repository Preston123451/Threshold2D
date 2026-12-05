extends Node
## Tiny synth: every sound, ambience loop and song is generated at runtime. Songs and loops
## are built a little each frame so the game never freezes while it's generating them.

const RATE := 16000
var sounds := {}
var players: Array = []
var players2d: Array = []
var music: AudioStreamPlayer
var amb: AudioStreamPlayer
var stat: AudioStreamPlayer      # camera static
var beat: AudioStreamPlayer      # heartbeat
var sfx_vol := 0.8
var music_vol := 0.5
var songs := {}
var want_song := ""
var want_amb := ""
var building := {}
var next_player := 0
var next_2d := 0
var static_level := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	music = AudioStreamPlayer.new()
	add_child(music)
	amb = AudioStreamPlayer.new()
	add_child(amb)
	stat = AudioStreamPlayer.new()
	add_child(stat)
	beat = AudioStreamPlayer.new()
	add_child(beat)
	for i in 10:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	for i in 10:
		var p := AudioStreamPlayer2D.new()
		p.max_distance = 520.0
		p.attenuation = 1.6
		p.panning_strength = 1.2
		add_child(p)
		players2d.append(p)
	_make_sounds()


func set_volumes(m: float, s: float) -> void:
	music_vol = m
	sfx_vol = s
	music.volume_db = linear_to_db(maxf(0.0001, m * 0.55))
	amb.volume_db = linear_to_db(maxf(0.0001, s * 0.5))
	for p in players:
		p.volume_db = linear_to_db(maxf(0.0001, s * 0.75))
	for p in players2d:
		p.volume_db = linear_to_db(maxf(0.0001, s * 0.95))
	set_static(static_level)


func play(name: String, pitch: float = 1.0, vol: float = 1.0) -> void:
	if not sounds.has(name) or sfx_vol <= 0.001:
		return
	var p: AudioStreamPlayer = players[next_player]
	next_player = (next_player + 1) % players.size()
	p.stream = sounds[name]
	p.pitch_scale = pitch * randf_range(0.96, 1.04)
	p.volume_db = linear_to_db(maxf(0.0001, sfx_vol * 0.75 * vol))
	p.play()


## A sound that comes from somewhere in the world (gets quieter with distance, pans left/right).
func play_at(name: String, pos: Vector2, pitch: float = 1.0, vol: float = 1.0) -> void:
	if not sounds.has(name) or sfx_vol <= 0.001:
		return
	var p: AudioStreamPlayer2D = players2d[next_2d]
	next_2d = (next_2d + 1) % players2d.size()
	p.stream = sounds[name]
	p.global_position = pos
	p.pitch_scale = pitch * randf_range(0.95, 1.05)
	p.volume_db = linear_to_db(maxf(0.0001, sfx_vol * 0.95 * vol))
	p.play()


func set_static(v: float) -> void:
	static_level = v
	if not sounds.has("static_loop"):
		return
	if v <= 0.02 or sfx_vol <= 0.001:
		if stat.playing:
			stat.stop()
		return
	stat.volume_db = linear_to_db(maxf(0.0001, sfx_vol * 0.35 * v))
	if not stat.playing:
		stat.stream = sounds["static_loop"]
		stat.play()


var _beat_t := 0.0
## Heartbeat that speeds up as fear rises (0..1).
func heartbeat(fear: float, delta: float) -> void:
	if fear < 0.25:
		_beat_t = 0.0
		return
	_beat_t -= delta
	if _beat_t <= 0.0:
		_beat_t = lerpf(1.1, 0.38, fear)
		beat.stream = sounds["heartbeat"]
		beat.volume_db = linear_to_db(maxf(0.0001, sfx_vol * lerpf(0.25, 0.9, fear)))
		beat.play()


func stop_all() -> void:
	for p in players + players2d:
		p.stop()
	stat.stop()


# ---------------------------------------------------------------- synth helpers
func _wav(buf: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	for i in buf.size():
		data.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = buf.size()
	return w


func _osc(wave: String, ph: float) -> float:
	var p := ph - floorf(ph)
	match wave:
		"square":
			return 1.0 if p < 0.5 else -1.0
		"pulse":
			return 1.0 if p < 0.25 else -1.0
		"tri":
			return 4.0 * absf(p - 0.5) - 1.0
		"saw":
			return 2.0 * p - 1.0
		"noise":
			return randf() * 2.0 - 1.0
	return sin(ph * TAU)


func _tone(buf: PackedFloat32Array, start: float, dur: float, f0: float, f1: float, wave: String, vol: float, decay: float = 4.0, attack: float = 80.0) -> void:
	var s := int(start * RATE)
	var n := int(dur * RATE)
	var ph := 0.0
	for i in n:
		if s + i >= buf.size():
			break
		var k := float(i) / n
		var f := lerpf(f0, f1, k)
		ph += f / RATE
		var env := exp(-k * decay) * minf(1.0, i / attack)
		buf[s + i] += _osc(wave, ph) * vol * env


## low-passed noise (darker, softer than raw noise). a = 0..1 smoothing
func _lnoise(buf: PackedFloat32Array, start: float, dur: float, vol: float, a: float, decay: float = 3.0, swell: bool = false) -> void:
	var s := int(start * RATE)
	var n := int(dur * RATE)
	var y := 0.0
	for i in n:
		if s + i >= buf.size():
			break
		var k := float(i) / n
		y += (randf() * 2.0 - 1.0 - y) * a
		var env := (sin(k * PI) if swell else exp(-k * decay) * minf(1.0, i / 60.0))
		buf[s + i] += y * vol * env * 3.0


func _make(dur: float) -> PackedFloat32Array:
	var b := PackedFloat32Array()
	b.resize(int(dur * RATE))
	return b


func _make_sounds() -> void:
	var b: PackedFloat32Array
	b = _make(0.09); _lnoise(b, 0, 0.09, 0.35, 0.18, 8); _tone(b, 0, 0.06, 90, 60, "sine", 0.3, 6); sounds["step"] = _wav(b, false)
	b = _make(0.2); _lnoise(b, 0, 0.2, 0.4, 0.5, 5); _tone(b, 0, 0.12, 500, 900, "sine", 0.08, 6); sounds["splash"] = _wav(b, false)
	b = _make(0.05); _tone(b, 0, 0.05, 1400, 1300, "square", 0.12, 6); sounds["click"] = _wav(b, false)
	b = _make(0.6); _tone(b, 0, 0.6, 220, 180, "saw", 0.12, 1.5); _tone(b, 0.0, 0.6, 330, 250, "saw", 0.06, 2); _lnoise(b, 0, 0.6, 0.12, 0.1, 2); sounds["door"] = _wav(b, false)
	b = _make(0.35); _lnoise(b, 0, 0.35, 0.8, 0.3, 6); _tone(b, 0, 0.2, 80, 40, "square", 0.4, 5); sounds["slam"] = _wav(b, false)
	b = _make(0.3)
	for i in 3:
		_tone(b, i * 0.06, 0.18, 660 * pow(1.26, i), 660 * pow(1.26, i), "tri", 0.25, 4)
	sounds["pickup"] = _wav(b, false)
	b = _make(0.4); _lnoise(b, 0, 0.15, 0.4, 0.25, 6); _tone(b, 0.05, 0.3, 300, 200, "saw", 0.1, 3); sounds["crate"] = _wav(b, false)
	b = _make(0.5); _lnoise(b, 0, 0.5, 0.9, 0.4, 5); _tone(b, 0, 0.35, 140, 50, "saw", 0.5, 4); _tone(b, 0.0, 0.2, 900, 300, "square", 0.15, 5); sounds["bite"] = _wav(b, false)
	b = _make(0.3); _tone(b, 0, 0.3, 180, 70, "saw", 0.45, 4); _lnoise(b, 0, 0.25, 0.3, 0.4, 5); sounds["hurt"] = _wav(b, false)
	b = _make(0.45); _tone(b, 0, 0.12, 60, 45, "sine", 0.9, 5); _tone(b, 0.17, 0.12, 55, 42, "sine", 0.7, 5); sounds["heartbeat"] = _wav(b, false)
	b = _make(1.4); _lnoise(b, 0, 1.4, 0.35, 0.06, 0, true)
	for i in 6:
		_tone(b, 0.1 + i * 0.19, 0.17, randf_range(180, 260), randf_range(150, 220), "noise", 0.05, 3)
	sounds["whisper"] = _wav(b, false)
	b = _make(0.9)
	for i in 6:
		_tone(b, i * 0.13, 0.12, 880 - i * 40, 700 - i * 40, "tri", 0.22, 5)
	sounds["giggle"] = _wav(b, false)
	b = _make(0.7); _tone(b, 0, 0.7, 110, 70, "saw", 0.4, 2); _tone(b, 0, 0.7, 113, 72, "square", 0.15, 2); _lnoise(b, 0, 0.7, 0.2, 0.15, 2); sounds["growl"] = _wav(b, false)
	b = _make(0.3); _tone(b, 0, 0.12, 400, 250, "saw", 0.5, 3); _lnoise(b, 0, 0.12, 0.4, 0.4, 5); _tone(b, 0.14, 0.12, 380, 230, "saw", 0.4, 3); sounds["bark"] = _wav(b, false)
	b = _make(0.6); _tone(b, 0, 0.6, 440, 470, "square", 0.18, 1.5); _tone(b, 0, 0.6, 554, 590, "square", 0.12, 1.5); sounds["party"] = _wav(b, false)
	b = _make(1.1); _lnoise(b, 0, 1.1, 0.7, 0.7, 3); _tone(b, 0, 1.0, 1200, 400, "saw", 0.35, 2.5); _tone(b, 0, 1.0, 1270, 430, "square", 0.2, 2.5); _tone(b, 0, 0.8, 70, 40, "sine", 0.6, 3); sounds["scream"] = _wav(b, false)
	b = _make(0.4); _lnoise(b, 0, 0.4, 0.6, 0.9, 4); sounds["static"] = _wav(b, false)
	b = _make(2.5)
	for i in 4:
		_tone(b, i * 0.02, 2.4, 1320 + i * 2, 1320 + i * 2, "sine", 0.18, 2.2)
		_tone(b, i * 0.02, 2.4, 2640 * 1.003, 2640, "sine", 0.06, 3)
	sounds["bell"] = _wav(b, false)
	b = _make(1.6)
	for i in 8:
		_tone(b, i * 0.2, 0.2, 900 if i % 2 == 0 else 700, 900 if i % 2 == 0 else 700, "square", 0.2, 0.3)
	sounds["alarm"] = _wav(b, false)
	b = _make(1.2)
	for i in 2:
		for k in 14:
			_tone(b, i * 0.55 + k * 0.025, 0.025, 1050, 1050, "square" if k % 2 == 0 else "sine", 0.18, 0.1)
	sounds["ring"] = _wav(b, false)
	b = _make(0.5); _tone(b, 0, 0.5, 600, 1800, "sine", 0.3, 2); _lnoise(b, 0.1, 0.4, 0.25, 0.5, 2); sounds["flare"] = _wav(b, false)
	b = _make(0.25); _tone(b, 0, 0.1, 1800, 1800, "square", 0.15, 1); _tone(b, 0.13, 0.1, 1800, 1800, "square", 0.15, 1); sounds["beep"] = _wav(b, false)
	b = _make(1.0); _tone(b, 0, 1.0, 80, 2000, "saw", 0.2, 1.5); _lnoise(b, 0, 1.0, 0.4, 0.9, 2); _tone(b, 0, 1.0, 2000, 60, "square", 0.1, 2); sounds["glitch"] = _wav(b, false)
	b = _make(0.8); _tone(b, 0, 0.8, 500, 60, "sine", 0.4, 2); _lnoise(b, 0.55, 0.25, 0.8, 0.3, 4); sounds["fall"] = _wav(b, false)
	b = _make(1.6)
	for f in [146.8, 155.6, 207.7, 311.1]:
		_tone(b, 0, 1.6, f, f * 0.98, "saw", 0.09, 2.2, 400)
	_lnoise(b, 0, 1.0, 0.3, 0.1, 3)
	sounds["stinger"] = _wav(b, false)
	b = _make(0.5); _lnoise(b, 0, 0.5, 0.4, 0.8, 2); _tone(b, 0.1, 0.3, 60, 60, "square", 0.15, 1); sounds["tape"] = _wav(b, false)
	b = _make(0.6); _tone(b, 0, 0.15, 784, 784, "square", 0.18, 2); _tone(b, 0.12, 0.15, 988, 988, "square", 0.18, 2); _tone(b, 0.24, 0.35, 1319, 1319, "square", 0.2, 3); sounds["ach"] = _wav(b, false)
	b = _make(1.2)
	var notes := [392.0, 523.0, 659.0, 784.0, 659.0, 784.0]
	for i in notes.size():
		_tone(b, i * 0.12, 0.35, notes[i], notes[i], "pulse", 0.16, 3)
		_tone(b, i * 0.12, 0.35, notes[i] / 2, notes[i] / 2, "tri", 0.22, 3)
	sounds["fanfare"] = _wav(b, false)
	b = _make(0.35)
	for i in 3:
		_tone(b, i * 0.08, 0.2, 440 * pow(1.26, i), 440 * pow(1.26, i), "pulse", 0.22, 4)
	sounds["buy"] = _wav(b, false)
	b = _make(0.2); _tone(b, 0, 0.2, 130, 120, "square", 0.25, 2); sounds["error"] = _wav(b, false)
	b = _make(0.25); _lnoise(b, 0, 0.25, 0.45, 0.35, 0, true); sounds["shove"] = _wav(b, false)
	b = _make(0.15); _tone(b, 0, 0.15, 1300, 1700, "sine", 0.2, 4); sounds["drip"] = _wav(b, false)
	b = _make(1.2); _lnoise(b, 0, 1.2, 0.35, 0.95, 0, true); sounds["steam"] = _wav(b, false)
	b = _make(0.2); _tone(b, 0, 0.08, 2000, 2000, "sine", 0.2, 1); _tone(b, 0.1, 0.08, 2400, 2400, "sine", 0.2, 1); sounds["rec"] = _wav(b, false)
	b = _make(0.25); _lnoise(b, 0, 0.05, 0.6, 0.9, 8); _tone(b, 0.05, 0.15, 1500, 1500, "sine", 0.15, 4); sounds["shutter"] = _wav(b, false)
	b = _make(1.5); _tone(b, 0, 1.5, 70, 35, "saw", 0.5, 1.5); _tone(b, 0, 1.4, 105, 50, "square", 0.25, 2); _lnoise(b, 0, 1.5, 0.4, 0.15, 1.5); sounds["roar"] = _wav(b, false)
	b = _make(1.0); _tone(b, 0, 1.0, 60, 90, "square", 0.25, 0.5); _lnoise(b, 0, 1.0, 0.3, 0.3, 0.5); sounds["pump"] = _wav(b, false)
	b = _make(0.25); _tone(b, 0, 0.25, 120, 120, "square", 0.12, 1); _lnoise(b, 0, 0.25, 0.25, 0.9, 2); sounds["buzz"] = _wav(b, false)
	b = _make(0.4)
	for i in 7:
		_lnoise(b, i * 0.05, 0.03, 0.4, 0.6, 6)
	sounds["skitter"] = _wav(b, false)
	b = _make(0.7); _tone(b, 0, 0.7, 300, 120, "sine", 0.3, 2); _tone(b, 0, 0.7, 450, 180, "tri", 0.15, 2); sounds["power_down"] = _wav(b, false)
	b = _make(0.7); _tone(b, 0, 0.7, 120, 300, "sine", 0.3, 0.5); _tone(b, 0, 0.7, 180, 450, "tri", 0.15, 0.5); sounds["power_up"] = _wav(b, false)
	b = _make(2.0); _tone(b, 0, 2.0, 220, 220, "sine", 0.2, 1); _tone(b, 0, 2.0, 277, 277, "sine", 0.15, 1); _tone(b, 0, 2.0, 330, 330, "sine", 0.15, 1); _tone(b, 0.5, 1.5, 440, 440, "sine", 0.12, 1.5); sounds["door_open"] = _wav(b, false)
	b = _make(0.6); _tone(b, 0, 0.6, 200, 100, "tri", 0.3, 3); _lnoise(b, 0, 0.3, 0.3, 0.3, 4); sounds["thump"] = _wav(b, false)
	b = _make(0.3); _tone(b, 0, 0.3, 300, 900, "sine", 0.25, 3); sounds["sit"] = _wav(b, false)
	b = _make(0.5); _tone(b, 0, 0.5, 4000, 900, "sine", 0.2, 4); _lnoise(b, 0, 0.3, 0.3, 0.9, 6); sounds["zap"] = _wav(b, false)
	b = _make(0.45); _tone(b, 0, 0.45, 700, 520, "tri", 0.25, 1.5, 300); _tone(b, 0.05, 0.35, 1050, 800, "sine", 0.12, 2, 300); sounds["meow"] = _wav(b, false)
	# loops (short ones made right away; the long ambiences are built in the background)
	b = _make(1.0); _lnoise(b, 0, 1.0, 0.25, 0.85, 0)
	for i in b.size():
		b[i] *= 0.8 + 0.2 * sin(float(i) / RATE * TAU * 7.0)
	sounds["static_loop"] = _wav(b, true)


# ---------------------------------------------------------------- ambience + music
## Ambience loops: hum, drips, pipes... built in the background the first time they're needed.
const AMBS := ["hum", "drip", "pipes", "garage", "hotel", "office", "school", "lab", "pool", "drained", "home", "end", "wind"]

const SONGS := {
	"title": {"bpm": 60, "root": 45, "prog": [0, 0, -4, -4, 1, 1, -2, -5], "scale": [0, 3, 5, 7, 10], "bass": "sine", "lead": "tri", "pad": 0.07, "arp": 0.04},
	"hq": {"bpm": 84, "root": 52, "prog": [0, 5, 3, 4, 0, 5, 7, 4], "scale": [0, 2, 4, 7, 9], "bass": "tri", "lead": "pulse", "pad": 0.04, "arp": 0.045},
	"muzak": {"bpm": 92, "root": 55, "prog": [0, 9, 5, 7, 0, 9, 2, 7], "scale": [0, 2, 4, 7, 9], "bass": "tri", "lead": "sine", "pad": 0.05, "arp": 0.05, "detune": 0.012},
	"run": {"bpm": 168, "root": 40, "prog": [0, 0, 1, 1, 0, 0, -2, -1], "scale": [0, 1, 3, 6, 7], "bass": "saw", "lead": "square", "pad": 0.03, "arp": 0.06, "drums": true},
	"end": {"bpm": 56, "root": 50, "prog": [0, 5, 9, 7, 0, 5, 4, 7], "scale": [0, 2, 4, 7, 9], "bass": "sine", "lead": "sine", "pad": 0.09, "arp": 0.035},
	"boss": {"bpm": 132, "root": 38, "prog": [0, 0, 1, -2, 0, 0, 3, 1], "scale": [0, 1, 3, 5, 7], "bass": "saw", "lead": "square", "pad": 0.03, "arp": 0.05, "drums": true},
	"nightmare": {"bpm": 70, "root": 38, "prog": [0, 1, 0, 1, 0, 6, 5, 1], "scale": [0, 1, 3, 6, 8], "bass": "saw", "lead": "sine", "pad": 0.06, "arp": 0.03},
}


func want(name: String) -> void:
	if name == want_song:
		return
	want_song = name
	if name == "":
		music.stop()
		return
	if songs.has(name):
		_start(name)
	else:
		prebuild(name)


func want_ambience(name: String) -> void:
	if name == want_amb:
		return
	want_amb = name
	if name == "" or not AMBS.has(name):
		amb.stop()
		return
	if songs.has("amb_" + name):
		amb.stream = songs["amb_" + name]
		amb.play()
	else:
		prebuild("amb_" + name)


func prebuild(name: String) -> void:
	if songs.has(name) or building.has(name):
		return
	if name.begins_with("amb_"):
		var buf := PackedFloat32Array()
		buf.resize(int(6.0 * RATE))
		building[name] = {"buf": buf, "i": 0, "amb": name.substr(4), "y": 0.0, "y2": 0.0}
		return
	var spec: Dictionary = SONGS[name]
	var bt := 60.0 / float(spec.bpm)
	var dur: float = bt * 4.0 * spec.prog.size()
	var buf2 := PackedFloat32Array()
	buf2.resize(int(dur * RATE))
	building[name] = {"buf": buf2, "i": 0, "spec": spec, "beat": bt}


func _start(name: String) -> void:
	if music.stream == songs[name] and music.playing:
		return
	music.stream = songs[name]
	music.play()


func _mfreq(n: float) -> float:
	return 440.0 * pow(2.0, (n - 69.0) / 12.0)


## Builds every song and ambience in the background (called from the menus).
func prebuild_all() -> void:
	for a in AMBS:
		prebuild("amb_" + a)
	for k in SONGS:
		prebuild(k)


func ready_all() -> bool:
	return building.is_empty()


func _process(_d: float) -> void:
	if building.is_empty():
		return
	var name: String = building.keys()[0]
	if building.has(want_song):
		name = want_song
	elif building.has("amb_" + want_amb):
		name = "amb_" + want_amb
	var job: Dictionary = building[name]
	var buf: PackedFloat32Array = job.buf
	var i0: int = job.i
	var i1 := mini(buf.size(), i0 + 3500)
	if job.has("amb"):
		_amb_chunk(job, buf, i0, i1)
	else:
		_song_chunk(job, buf, i0, i1)
	job.i = i1
	if i1 >= buf.size():
		for k in 600:
			var f := float(k) / 600.0
			buf[k] *= f
			buf[buf.size() - 1 - k] *= f
		songs[name] = _wav(buf, true)
		building.erase(name)
		if want_song == name:
			_start(name)
		if name == "amb_" + want_amb:
			amb.stream = songs[name]
			amb.play()


func _amb_chunk(job: Dictionary, buf: PackedFloat32Array, i0: int, i1: int) -> void:
	var kind: String = job.amb
	var y: float = job.y
	var y2: float = job.y2
	for i in range(i0, i1):
		var t := float(i) / RATE
		var v := 0.0
		y += (randf() * 2.0 - 1.0 - y) * 0.05
		y2 += (randf() * 2.0 - 1.0 - y2) * 0.4
		match kind:
			"hum":
				v = sin(t * TAU * 120.0) * 0.16 + sin(t * TAU * 240.0) * 0.07 + _osc("saw", t * 120.0) * 0.03 + y2 * 0.025
				v *= 0.85 + 0.15 * sin(t * TAU * 0.5)
				if fmod(t, 2.3) < 0.04:
					v += y2 * 0.2
			"drip":
				v = y * 0.35 + sin(t * TAU * 55.0) * 0.05
				for d in [0.7, 2.1, 3.3, 4.9]:
					var dt: float = t - d
					if dt > 0.0 and dt < 0.12:
						v += sin(dt * TAU * (1400.0 + d * 100.0) * (1.0 + dt * 3.0)) * exp(-dt * 40.0) * 0.25
			"pipes":
				v = y * 0.6 + sin(t * TAU * 42.0) * 0.12 + sin(t * TAU * 63.0) * 0.06
				v += y2 * 0.05 * (0.5 + 0.5 * sin(t * TAU * 0.33))
				if fmod(t, 3.0) > 2.6:
					v += sin(t * TAU * 180.0 + sin(t * 30.0)) * 0.05
			"garage":
				v = sin(t * TAU * 100.0) * 0.07 + _osc("square", t * 100.0) * 0.02 + y * 0.3
			"hotel":
				v = sin(t * TAU * 55.0) * 0.1 + sin(t * TAU * 82.5) * 0.06 * (0.5 + 0.5 * sin(t * TAU * 0.25)) + y * 0.25
			"office":
				v = sin(t * TAU * 60.0) * 0.08 + sin(t * TAU * 3100.0) * 0.012 + y * 0.2
				if fmod(t, 1.5) < 0.01:
					v += y2 * 0.1
			"school":
				v = y * 0.55 * (0.6 + 0.4 * sin(t * TAU * 0.17)) + sin(t * TAU * 73.4) * 0.04
			"lab":
				v = sin(t * TAU * 50.0) * 0.06 + y2 * 0.04 + sin(t * TAU * 880.0) * 0.01 * (0.5 + 0.5 * sin(t * TAU * 0.5))
				v += _osc("saw", t * 25.0) * 0.03
			"pool":
				v = y * 0.45 * (0.6 + 0.4 * sin(t * TAU * 0.33)) + sin(t * TAU * 220.0) * 0.02 * (0.5 + 0.5 * sin(t * TAU * 0.166))
				for d in [1.1, 3.9]:
					var dt: float = t - d
					if dt > 0.0 and dt < 0.2:
						v += sin(dt * TAU * 900.0 * (1.0 + dt * 2.0)) * exp(-dt * 25.0) * 0.15
			"drained":
				v = sin(t * TAU * 36.0) * 0.18 + sin(t * TAU * 36.6) * 0.12 + y * 0.4
			"home":
				v = y * 0.1 + sin(t * TAU * 50.0) * 0.03
				var ft := fmod(t, 1.0)
				if ft < 0.02:
					v += sin(ft * TAU * 2500.0) * (1.0 - ft / 0.02) * 0.2
			"end":
				v = y * 0.5 * (0.5 + 0.5 * sin(t * TAU / 6.0)) + (sin(t * TAU * 146.8) + sin(t * TAU * 220.0) + sin(t * TAU * 277.2)) * 0.025
			"wind":
				v = y * 0.6 * (0.5 + 0.5 * sin(t * TAU / 3.0))
		buf[i] = v * 0.9
	job.y = y
	job.y2 = y2


func _song_chunk(job: Dictionary, buf: PackedFloat32Array, i0: int, i1: int) -> void:
	var spec: Dictionary = job.spec
	var bt: float = job.beat
	var bar_len := bt * 4.0
	var scale: Array = spec.scale
	var det: float = spec.get("detune", 0.0)
	var drums: bool = spec.get("drums", false)
	for i in range(i0, i1):
		var t := float(i) / RATE
		var bar := int(t / bar_len)
		var root := float(spec.root) + float(spec.prog[bar % spec.prog.size()])
		var tb := fmod(t, bar_len)
		var b8 := int(tb / (bt / 2.0))
		var tn := fmod(tb, bt / 2.0)
		var tbeat := fmod(tb, bt)
		var v := 0.0
		v += _osc(spec.bass, t * _mfreq(root - 12.0)) * 0.2 * exp(-tbeat * 2.5)
		var pad: float = spec.pad
		var wob := 1.0 + det * sin(t * TAU * 0.7)
		v += (sin(t * TAU * _mfreq(root) * wob) + sin(t * TAU * _mfreq(root + scale[2]) * wob) + sin(t * TAU * _mfreq(root + scale[3]) * wob)) * pad
		var pattern := [0, 2, 3, 4, 3, 2, 1, 2]
		var deg: int = pattern[(b8 + bar) % pattern.size()]
		var note := root + 12.0 + float(scale[deg % scale.size()])
		v += _osc(spec.lead, t * _mfreq(note) * wob) * float(spec.arp) * exp(-tn * 6.0)
		if drums:
			var beat_i := int(tb / bt)
			if tbeat < 0.12 and beat_i % 2 == 0:
				v += sin(tbeat * TAU * (110.0 - tbeat * 500.0)) * 0.35 * exp(-tbeat * 25.0)
			if tbeat < 0.08 and beat_i % 2 == 1:
				v += (randf() * 2.0 - 1.0) * 0.2 * exp(-tbeat * 40.0)
			if tn < 0.02:
				v += (randf() * 2.0 - 1.0) * 0.05
		buf[i] = v * 0.8
