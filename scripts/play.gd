extends Node2D
## Runs a deployment: builds levels, spawns entities, handles sanity, filming, items,
## extraction, blackouts, the boss, Nightmares and the endings.

const GenScript := preload("res://scripts/gen.gd")
const EntScript := preload("res://scripts/ent.gd")
const LevelScript := preload("res://scripts/level.gd")
const PlayerScript := preload("res://scripts/player.gd")

var lvl: Node2D
var player: Node2D
var cam: Camera2D
var ent_layer: Node2D
var fx_layer: Node2D
var ents: Array = []
var level_i := 0
var noises: Array = []
var flares: Array = []          # {p, t}
var lures: Array = []           # noise makers {p, t}
var glows: Array = []           # dropped glowsticks
var bulb_t := 0.0
var phantoms: Array = []        # hallucinations {p, t, kind}
var shake := 0.0
var t := 0.0
var touch_film := false
var title_t := 0.0
var event_t := 60.0
var halluc_t := 10.0
var burst_t := 20.0
var phone_obj: Dictionary = {}
var phone_t := 0.0
var beacon_t := 0.0
var film_targets := {}           # obj -> progress
var home_t := 0.0
var grabs := 0
var boss: Node2D = null
var pump_hold := 0.0
var scare_t := 0.0
var scare_kind := ""
var level_flash := false
var whisper := ""
var whisper_t := 0.0
var arrival_lock := 0.0
var dead_t := 0.0
var ending := ""
var survey_done := false
var watcher_t := {}
var fear := 0.0
var lvl_seed := 0

const NOTES := [
	"DAY 4. THE HUM CHANGED KEY. I THINK THAT MEANS SOMETHING.",
	"don't open the crates that move. don't open the crates that move.",
	"If the EXIT sign is breathing, it isn't an exit.",
	"Turned my light off and the grin came closer. Turned it on and it left. Batteries: 2.",
	"Dale says the phones are TRC. Dale also says the phones are not TRC.",
	"I sat in the chair for an hour and felt fine. That's the scariest part.",
	"The dogs can't see. Walk. Don't run. WALK.",
	"Something was filming me from the end of the hall. I only saw it through my camera.",
	"Crouch against the wall long enough and you go through. You don't get to pick where.",
	"Payroll says footage of the Door pays more than everything else combined. Why?",
	"Party guest asked me to stay. I almost said yes.",
	"There's a lump under the carpet. It stopped when I stopped. Keep walking.",
	"Kade went through. That's all anyone will say.",
	"Hall Monitor caught me running. I hid in a locker for an hour. It waited.",
	"Lights out in sector 4. Something was standing where the lights used to be.",
	"Almond Water tastes like the first day of summer. Don't think about why.",
	"The mannequins moved when the lights flickered. I KNOW they did.",
	"Specimens go for light. Go dark. Go quiet. Go slow.",
]


func _ready() -> void:
	G.play = self
	ent_layer = Node2D.new()
	fx_layer = Node2D.new()
	fx_layer.z_index = 6
	fx_layer.draw.connect(_draw_fx)
	cam = Camera2D.new()
	cam.position_smoothing_enabled = false
	add_child(cam)


func paused() -> bool:
	return G.ui != null and (G.ui.blocking() or G.ui.closed_frame == Engine.get_process_frames())


func level_key() -> String:
	return str(G.lv(level_i).key)


# ================================================================== starting levels
func start_level(i: int) -> void:
	level_i = i
	G.run.level = i
	var L: Dictionary = G.lv(i)
	if lvl:
		lvl.queue_free()
	for e in ents:
		if is_instance_valid(e):
			e.queue_free()
	ents = []
	noises = []
	flares = []
	lures = []
	glows = []
	phantoms = []
	film_targets = {}
	phone_obj = {}
	phone_t = 0.0
	beacon_t = 0.0
	boss = null
	survey_done = false
	watcher_t = {}
	level_flash = false
	ending = ""
	grabs = 0 if i != G.L_HOME else grabs
	lvl_seed = int(G.run.seed) + int(G.run.depth) * 7919 + i * 31
	var ex := {}
	var tape := _tape_for(i)
	if tape >= 0 and not (G.data.tapes as Array).has(tape):
		ex.tape = tape
	var c: Dictionary = G.run.get("contract", {})
	if not c.is_empty() and not G.run.contract_done and int(c.get("level", -1)) == i:
		if c.kind == "recover":
			ex.blackbox = true
		if c.kind == "rescue":
			ex.rescue = true
	var gen := GenScript.new()
	var data := gen.make(i, lvl_seed, ex)
	lvl = LevelScript.new()
	add_child(lvl)
	move_child(lvl, 0)
	lvl.build(data)
	lvl.attach_layers(self)
	if ent_layer.get_parent() == null:
		add_child(ent_layer)
		add_child(fx_layer)
	if player == null:
		player = PlayerScript.new()
		add_child(player)
	player.lvl = lvl
	player.spawn_at(lvl.center(data.spawn))
	player.flash = true
	if i == G.L_END or i == G.L_POOL:
		player.flash = false
	move_child(player, get_child_count() - 1)
	move_child(fx_layer, get_child_count() - 1)
	cam.position = player.position
	cam.limit_left = -32
	cam.limit_top = -32
	cam.limit_right = lvl.w * 16 + 32
	cam.limit_bottom = lvl.h * 16 + 32
	cam.reset_smoothing()
	_spawn_ents(L, data)
	title_t = 4.5
	arrival_lock = 0.6
	event_t = randf_range(70.0, 130.0)
	burst_t = randf_range(14.0, 26.0)
	halluc_t = randf_range(6.0, 14.0)
	G.run.lvl_time = 0.0
	# survey pay / records
	if i != G.L_HOME:
		if not (G.run.levels as Array).has(i) or G.run.mode != "career":
			G.run.levels.append(i)
		if G.run.mode == "career":
			if i < G.ORDER:
				G.data.stats.deepest = maxi(int(G.data.stats.deepest), i)
			if not (G.data.seen_levels as Array).has(i):
				G.data.seen_levels.append(i)
		G.check_contract()
		_level_awards(i)
		G.save_game()
	Sfx.want(_song_for(i))
	Sfx.want_ambience(str(L.sound))


func _tape_for(i: int) -> int:
	if i <= 9:
		return i
	if i == G.L_DRAINED:
		return 10
	if i == G.L_RUN:
		return 11
	return -1


func _song_for(i: int) -> String:
	match G.lv(i).sound:
		"muzak": return "muzak"
		"run": return "run"
		"end": return "end"
		"drained": return "boss"
		"home": return "nightmare"
	return ""


func _level_awards(i: int) -> void:
	if i >= 5 and i < G.ORDER:
		G.award("level_5")
	if i == G.L_POOL:
		G.award("poolrooms")
	if i == G.L_END:
		G.award("threshold")
	if i == G.L_DRAINED:
		G.award("drained")
	if i == G.L_DARK:
		G.award("lights_out")
	if i == G.L_KITTY:
		G.award("kitty")


func _spawn_ents(L: Dictionary, data: Dictionary) -> void:
	var counts: Dictionary = (L.ents as Dictionary).duplicate()
	var mult: float = [0.7, 1.0, 1.5][G.diff()]
	if G.run.mode != "career":
		mult += float(G.run.depth) * 0.08
	var spots: Array = (data.spots as Array).duplicate()
	spots.shuffle()
	var objs: Array = data.objs
	for k in counts:
		var n := int(round(float(counts[k]) * mult))
		if int(counts[k]) > 0:
			n = maxi(1, n)
		if k == "wanderer" or k == "wanderer_mimic" or k == "hollow" or k == "nightmare":
			n = int(counts[k])
		if k == "watcher" or k == "crate_mimic":
			continue
		if k == "wanderer" and randf() < 0.35:
			continue
		for j in n:
			var p := Vector2.ZERO
			if k == "specimen":
				var cells := objs.filter(func(o): return o.k == "cell")
				if not cells.is_empty():
					var c: Dictionary = cells[randi() % cells.size()]
					p = lvl.center(Vector2i(int(c.x), int(c.y)))
			elif k == "mannequin":
				var stores := objs.filter(func(o): return o.k == "store")
				if not stores.is_empty():
					var s: Dictionary = stores[randi() % stores.size()]
					p = lvl.center(Vector2i(int(s.x) + randi_range(-1, 1), int(s.y)))
			elif k == "hollow":
				p = lvl.center(Vector2i(1, 6))
			elif k == "nightmare":
				p = lvl.center(Vector2i(28, 18))
			if p == Vector2.ZERO:
				if spots.is_empty():
					break
				p = lvl.center(spots.pop_back())
			spawn_ent(k, p)
			if k == "hound" and j == 0 and n > 1 and not spots.is_empty():
				pass
	# lost contractor
	for o in objs:
		if o.k == "rescue_spot":
			spawn_ent("contractor", lvl.center(Vector2i(int(o.x), int(o.y))))
	if level_key() == "drained":
		boss = spawn_ent("deep_end", lvl.center(Vector2i(lvl.w / 2, lvl.h - 14)))


func spawn_ent(k: String, p: Vector2) -> Node2D:
	var e: Node2D = EntScript.new()
	e.setup(k, p, lvl, player)
	ent_layer.add_child(e)
	ents.append(e)
	return e


# ================================================================== per frame
func _process(delta: float) -> void:
	t += delta
	queue_redraw()
	fx_layer.queue_redraw()
	if G.mode != "play" or lvl == null:
		return
	ents = ents.filter(func(e): return is_instance_valid(e) and not e.gone)
	var pause := paused()
	_camera(delta)
	_update_lights()
	if pause:
		return
	if player.dead:
		dead_t += delta
		return
	arrival_lock = maxf(0.0, arrival_lock - delta)
	bulb_t = maxf(0.0, bulb_t - delta)
	title_t = maxf(0.0, title_t - delta)
	scare_t = maxf(0.0, scare_t - delta)
	whisper_t = maxf(0.0, whisper_t - delta)
	shake = maxf(0.0, shake - delta * 2.5)
	G.run.time = float(G.run.time) + delta
	G.run.lvl_time = float(G.run.lvl_time) + delta
	G.data.stats.time = float(G.data.stats.time) + delta
	if player.has_light():
		level_flash = true
	for n in noises.duplicate():
		n.t -= delta
		if n.t <= 0.0:
			noises.erase(n)
	_flares(delta)
	_sanity(delta)
	_film(delta)
	_watchers(delta)
	_events(delta)
	_halluc(delta)
	_phone(delta)
	_survey()
	if fmod(t, 0.5) < delta:
		_hints()
	if level_i == G.L_HOME:
		_home(delta)
	if level_key() == "drained" and boss != null and is_instance_valid(boss):
		_pumps(delta)
	if float(G.run.hp) <= 0.0:
		_die()
	# fear drives the heartbeat and camera static
	var near := 999.0
	for e in ents:
		if e.kind in ["wanderer", "contractor", "kitten"] or (e.kind == "camera_man" and not player.filming):
			continue
		near = minf(near, e.position.distance_to(player.position))
	fear = clampf(1.0 - (near - 30.0) / 170.0, 0.0, 1.0)
	if float(G.run.sanity) < 25.0:
		fear = maxf(fear, 0.4)
	Sfx.heartbeat(fear, delta)
	var st := fear * 0.7
	if level_key() == "run":
		st = maxf(st, 0.25)
	Sfx.set_static(st if G.settings.get("static", true) else 0.0)


func _camera(delta: float) -> void:
	var look := Vector2.from_angle(player.aim) * 26.0 if player.filming else Vector2.from_angle(player.aim) * 10.0
	var target: Vector2 = player.position + look
	cam.position = cam.position.lerp(target, clampf(delta * 7.0, 0.0, 1.0))
	var z := 1.65 if G.mobile() else 1.4
	if player.filming:
		z *= 1.0 + minf(player.film_t * 2.0, 1.0) * 0.18
	cam.zoom = cam.zoom.lerp(Vector2(z, z), clampf(delta * 6.0, 0.0, 1.0))
	var sk := float(G.settings.get("shake", 1.0))
	var hand := Vector2(sin(t * 1.3) * 0.6 + sin(t * 2.9) * 0.3, cos(t * 1.1) * 0.5) * sk
	cam.offset = hand + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * shake * 5.0 * sk


func view_rect() -> Rect2:
	var sz := get_viewport_rect().size / cam.zoom
	return Rect2(cam.get_screen_center_position() - sz / 2.0, sz)


func _update_lights() -> void:
	var lights := []
	if player.has_light():
		var b := float(G.run.battery)
		var weak := 1.0 if b > 15.0 else (0.45 + 0.55 * b / 15.0) * (0.6 + 0.4 * absf(sin(t * 17.0)))
		lights.append({"p": player.position, "r": player.flash_range(), "i": 1.2 * weak, "cone": player.flash_cone(), "dir": player.aim})
	lights.append({"p": player.position, "r": 40.0, "i": 0.3})
	for gs in glows:
		lights.append({"p": gs, "r": 52.0, "i": 0.5})
	if bulb_t > 0.0:
		lights.append({"p": player.position, "r": 170.0, "i": bulb_t * 8.0, "cone": 0.8, "dir": player.aim})
	for f in flares:
		lights.append({"p": f.p, "r": 120.0, "i": 0.95 * clampf(f.t / 3.0, 0.2, 1.0) * (0.9 + 0.1 * sin(t * 30.0))})
	for e in ents:
		if e.kind == "wanderer":
			lights.append({"p": e.position, "r": 70.0, "i": 0.7})
		elif e.kind == "monitor":
			lights.append({"p": e.position, "r": 150.0, "i": 0.75, "cone": 0.55, "dir": e.dir})
		elif e.kind == "hollow" and e.state != "wait":
			pass
	if not phone_obj.is_empty():
		lights.append({"p": lvl.center(Vector2i(int(phone_obj.x), int(phone_obj.y) + 1)), "r": 50.0, "i": 0.5})
	if level_key() == "end":
		for o in lvl.L.objs:
			if o.k == "the_door":
				lights.append({"p": lvl.center(Vector2i(int(o.x), int(o.y))) + Vector2(8, 16), "r": 130.0, "i": 0.6})
	lvl.update_light(view_rect(), lights)
	lvl.mark_explored(player.position, 7)


# ================================================================== sanity
func _sanity(delta: float) -> void:
	var s := float(G.run.sanity)
	var lit: float = lvl.light_at(player.position)
	var drain := 0.22
	if lit < 0.28:
		drain += 0.85
	for e in ents:
		if e.kind in ["wanderer", "contractor", "camera_man", "kitten"]:
			continue
		if e.position.distance_to(player.position) < 100.0 and e.alpha > 0.3:
			drain += 1.2
			break
	if player.is_hidden():
		drain += 0.3
	drain *= G.drain_mult()
	var regen := 0.0
	if lit > 0.65:
		regen += 0.35
	if not player.seated.is_empty():
		regen += 3.0
	match level_key():
		"l9", "kitty":
			regen += 1.6
			drain = 0.0
		"end":
			regen += 3.0
			drain = 0.0
		"home":
			drain *= 0.5
	if player.pills_t > 0.0:
		drain = 0.0
	s = clampf(s - drain * delta + regen * delta, 0.0, 100.0)
	G.run.sanity = s
	if s <= 0.0:
		G.run.hp = float(G.run.hp) - 2.0 * delta
		if randf() < delta * 0.5:
			player.hurt_flash = 0.6
	if not player.seated.is_empty() and randf() < delta * 0.5:
		G.run.hp = minf(G.max_hp(), float(G.run.hp) + 1.0)


func sanity_hit(v: float) -> void:
	if player.pills_t > 0.0:
		v *= 0.3
	G.run.sanity = maxf(0.0, float(G.run.sanity) - v * G.drain_mult())


func hurt(dmg: float, src: String) -> void:
	if player.dead or arrival_lock > 0.0:
		return
	dmg *= [0.7, 1.0, 1.35][G.diff()]
	G.run.hp = float(G.run.hp) - dmg
	player.hurt_flash = 1.0
	shake = 1.0
	Sfx.play("hurt")
	sanity_hit(dmg * 0.3)
	if G.is_mobile_device() and OS.has_feature("web"):
		JavaScriptBridge.eval("window.sprBuzz && sprBuzz(60)")
	if src != "":
		pass


func jumpscare(kind: String) -> void:
	if not G.settings.get("jumpscares", true):
		Sfx.play("stinger")
		return
	scare_t = 0.55
	scare_kind = kind
	Sfx.play("scream", randf_range(0.85, 1.15))
	shake = 1.5


func _die() -> void:
	# Golden Almond Water saves you once
	for i in G.run.inv.size():
		if G.run.inv[i].id == "golden":
			_take(i)
			G.run.hp = G.max_hp()
			G.run.sanity = 100.0
			G.ui.toast("The Golden Almond Water pulled you back.", Color("ffd860"))
			Sfx.play("fanfare")
			for e in ents:
				if e.position.distance_to(player.position) < 100.0 and e.kind != "contractor":
					e.teleport_away()
			return
	player.dead = true
	dead_t = 0.0
	Sfx.play("stinger", 0.7)
	Sfx.set_static(1.0)
	await get_tree().create_timer(2.2).timeout
	Sfx.set_static(0.0)
	if level_i == G.L_HOME:
		return
	var res := G.finish_run("dead")
	G.main.show_debrief(res)


# ================================================================== filming
func _film(delta: float) -> void:
	if not player.filming or player.film_t < 0.35 or float(G.run.battery) <= 0.0:
		for e in ents:
			e.filmed_progress = maxf(0.0, e.filmed_progress - delta)
		return
	var rng: float = player.lens_range()
	var speed := 1.0 / (1.4 - 0.2 * G.gear("lens"))
	var nv := G.gear("lens") >= 3
	for e in ents:
		if not e.filmable() or e.kind == "wanderer" and (G.run.filmed as Dictionary).has("wanderer"):
			e.filmed_progress = 0.0
			continue
		var d: Vector2 = e.position - player.position
		var ok: bool = d.length() < rng and absf(wrapf(d.angle() - player.aim, -PI, PI)) < 0.5 and lvl.los(player.position, e.position)
		if ok and not nv and not ["smiler", "camera_man", "nightmare", "deep_end"].has(e.kind):
			ok = lvl.light_at(e.position) > 0.2 or d.length() < 28.0
		if ok and not (G.run.filmed as Dictionary).has(e.kind):
			e.filmed_progress += delta * speed
			if e.filmed_progress >= 1.0:
				_filmed(e.kind, e.position)
				if e.kind == "camera_man":
					e.state = "filmed"
					e.st = 1.0
		else:
			e.filmed_progress = maxf(0.0, e.filmed_progress - delta * 0.5)
	# mimic objects and ceiling watchers
	for o in lvl.L.objs:
		var kind := ""
		if o.k == "exit" and o.get("mimic", false):
			kind = "door_mimic"
		elif o.k == "crate" and o.get("mimic", false) and not o.open:
			kind = "crate_mimic"
		elif o.k == "ceil_hole" and o.get("live", false):
			kind = "watcher"
		if kind == "" or (G.run.filmed as Dictionary).has(kind):
			continue
		var p: Vector2 = lvl.center(Vector2i(int(o.x), int(o.y)))
		var d: Vector2 = p - player.position
		if d.length() < rng and absf(wrapf(d.angle() - player.aim, -PI, PI)) < 0.5 and (lvl.light_at(p) > 0.2 or nv) and lvl.los(player.position, p + Vector2(0, 10)):
			var pr: float = film_targets.get(o, 0.0) + delta * speed * 0.8
			film_targets[o] = pr
			if pr >= 1.0:
				_filmed(kind, p)


func _filmed(kind: String, p: Vector2) -> void:
	if (G.run.filmed as Dictionary).has(kind):
		return
	var first := int(G.data.filmed.get(kind, 0)) == 0
	G.data.filmed[kind] = int(G.data.filmed.get(kind, 0)) + 1
	G.run.filmed[kind] = first
	var pay := int(G.ENTS[kind].pay) * (2 if first else 1)
	G.ui.toast("FOOTAGE: %s  +%dc%s" % [G.ENTS[kind].name, pay, "  NEW!" if first else ""], Color("ff6060"))
	Sfx.play("shutter")
	Sfx.play("rec", 0.8)
	if kind.ends_with("mimic"):
		G.award("mimic")
	if G.filmed_kinds() >= 10:
		G.award("film_10")
	if G.filmed_kinds() >= G.filmable_count():
		G.award("film_all")
	G.check_contract()


func _hints() -> void:
	for e in ents:
		if e.position.distance_to(player.position) > 220.0:
			continue
		if e.kind in ["wanderer", "kitten", "contractor"]:
			if e.kind == "wanderer" and e.player_sees():
				G.hint("wanderer", "A Wanderer. Friendly ones trade (E). Check that its lantern actually lights the room.")
			continue
		if e.kind == "camera_man":
			continue
		if e.player_sees():
			G.hint("film", "Something's there. Hold RIGHT-CLICK (or Q / CAM) to film it. Footage = pay.")
			if e.kind == "stalker":
				G.hint("stalker", "Stalkers only move when you can't see them. Keep it in your light and back away.")
			elif e.kind == "smiler":
				G.hint("smiler", "Smilers hate light. Point your flashlight at it.")
			elif e.kind == "hound":
				G.hint("hound", "Hounds are blind but hear everything. Don't sprint. Sneak (CTRL).")
			break
	for o in lvl.L.objs:
		var p: Vector2 = lvl.center(Vector2i(int(o.x), int(o.y)))
		if p.distance_to(player.position) > 150.0 or lvl.light_at(p + Vector2(0, 16)) < 0.25:
			continue
		match str(o.k):
			"phone":
				G.hint("phone", "A payphone. Answer it (E) to call extraction and cash out. Or keep going deeper for more pay.")
			"exit":
				if not o.get("hidden", false):
					G.hint("exit", "An Exit Door: it takes you one level deeper. If its sign pulses like a heartbeat, it's a mimic.")
			"crate":
				G.hint("crate", "Supply crate. Open it (E). Watch it for a second first: some of them breathe.")
			"chair":
				G.hint("chair", "Sitting down (E) calms your nerves. Low sanity makes you see things.")
			"hide":
				G.hint("hide", "You can hide in there (E). Chasers lose track of you.")
	if float(G.run.battery) < 25.0:
		G.hint("battery", "Battery's getting low. Use a Battery from your pack (number keys), or turn the light off (F) in lit areas.")
	if float(G.run.sanity) < 45.0:
		G.hint("sanity", "Your sanity is slipping. Light, chairs and Almond Water bring it back.")


# ================================================================== world events
func noise(p: Vector2, r: float) -> void:
	noises.append({"p": p, "r": r, "t": 0.5})


## The loudest noise a listener at `at` can hear (scaled by `ears`).
func loudest_noise(at: Vector2, ears: float) -> Dictionary:
	var best := {}
	var bv := 0.0
	for n in noises:
		var d: float = at.distance_to(n.p)
		var v: float = n.r * ears - d
		if v > bv:
			bv = v
			best = n
	return best


func car_alarm(p: Vector2) -> void:
	Sfx.play_at("alarm", p, 1.0, 1.2)
	G.ui.toast("You set off a car alarm!", Color("ffb060"))
	for i in 6:
		get_tree().create_timer(i * 0.25).timeout.connect(func(): noise(p, 700.0))


func _flares(delta: float) -> void:
	for f in flares.duplicate():
		f.t -= delta
		if f.t <= 0.0:
			flares.erase(f)
			continue
		for e in ents:
			if e.position.distance_to(f.p) < 110.0:
				if e.kind == "smiler":
					e.alpha = maxf(0.0, e.alpha - delta * 2.0)
					e._step_to(e.position + (e.position - f.p).normalized() * 40.0, 80.0, delta)
				elif e.kind == "flicker":
					e.stun = 0.2
	for l in lures.duplicate():
		l.t -= delta
		if fmod(l.t, 1.0) < delta:
			noise(l.p, 520.0)
			Sfx.play_at("beep", l.p)
		if l.t <= 0.0:
			lures.erase(l)


func _watchers(delta: float) -> void:
	for o in lvl.L.objs:
		if o.k != "ceil_hole" or not o.get("live", false):
			continue
		var p: Vector2 = lvl.center(Vector2i(int(o.x), int(o.y)))
		var cd: float = o.get("cd", 0.0)
		if cd > 0.0:
			o.cd = cd - delta
			continue
		if player.position.distance_to(p) < 18.0 and not player.moving and not player.is_hidden():
			var tt: float = watcher_t.get(o, 0.0) + delta
			watcher_t[o] = tt
			if tt > 1.7:
				watcher_t[o] = 0.0
				o.cd = 20.0
				jumpscare("watcher")
				Sfx.play_at("thump", p)
				hurt(30.0, "watcher")
				player.grabbed = 0.8
		else:
			watcher_t[o] = 0.0


func _events(delta: float) -> void:
	var k := level_key()
	if ["l9", "end", "run", "home", "drained", "dark", "kitty"].has(k):
		return
	event_t -= delta
	if event_t <= 0.0:
		event_t = randf_range(80.0, 150.0)
		lvl.blackout(player.position, 260.0, randf_range(16.0, 26.0))
		G.ui.toast("The power's out.", Color("a0a0c0"))
		# something comes in the dark
		var kinds := []
		for e in G.lv(level_i).ents:
			if e in ["smiler", "flicker", "stalker"]:
				kinds.append(e)
		if not kinds.is_empty():
			var spots: Array = lvl.L.spots
			for i in 12:
				if spots.is_empty():
					break
				var p: Vector2 = lvl.center(spots[randi() % spots.size()])
				if p.distance_to(player.position) > 160.0 and p.distance_to(player.position) < 400.0:
					spawn_ent(kinds[randi() % kinds.size()], p)
					break
	if k == "l6":
		burst_t -= delta
		if burst_t <= 0.0:
			burst_t = randf_range(14.0, 28.0)
			lvl.flicker_burst = 1.4
			Sfx.play("buzz", 0.8)
			Sfx.play("power_down", 1.6, 0.5)


func _halluc(delta: float) -> void:
	for ph in phantoms.duplicate():
		ph.t -= delta
		if ph.t <= 0.0:
			phantoms.erase(ph)
	var s := float(G.run.sanity)
	if s > 55.0:
		return
	halluc_t -= delta * (2.0 if s < 25.0 else 1.0)
	if halluc_t > 0.0:
		return
	halluc_t = randf_range(5.0, 12.0)
	var roll := randi() % 5
	var behind: Vector2 = player.position - Vector2.from_angle(player.aim) * randf_range(60, 120)
	match roll:
		0:
			for i in 4:
				get_tree().create_timer(i * 0.4).timeout.connect(func(): Sfx.play_at("step", behind, 0.8, 0.9))
		1:
			Sfx.play("whisper", randf_range(0.7, 1.1))
			whisper = ["turn around", "they're filming you", "it's right behind you", "you never left level 0", "stop walking", "we can see you", "your light is dying"][randi() % 7]
			whisper_t = 3.0
		2:
			var side: Vector2 = player.position + Vector2.from_angle(player.aim + randf_range(-0.4, 0.4)) * randf_range(90, 140)
			phantoms.append({"p": side, "t": 0.6, "kind": ["stalker", "smiler", "hound"][randi() % 3]})
		3:
			Sfx.play_at(["giggle", "growl", "bark", "slam"][randi() % 4], behind, 0.9)
		4:
			if s < 25.0:
				shake = 0.8
				Sfx.play("static", 0.7)
				player.hurt_flash = 0.4


func _phone(delta: float) -> void:
	if not phone_obj.is_empty():
		var pp: Vector2 = lvl.center(Vector2i(int(phone_obj.x), int(phone_obj.y) + 1))
		if player.position.distance_to(pp) > 90.0:
			phone_obj.ringing = false
			phone_obj = {}
			G.ui.toast("You left the phone. The call dropped.", Color("ff8080"))
			return
		phone_t -= delta
		if fmod(phone_t, 1.0) < delta:
			noise(pp, 380.0)
			Sfx.play_at("ring", pp, 1.0, 0.7)
		if phone_t <= 0.0:
			phone_obj.ringing = false
			phone_obj = {}
			extract()
	if beacon_t > 0.0:
		beacon_t -= delta
		if fmod(beacon_t, 1.0) < delta:
			noise(player.position, 300.0)
			Sfx.play("beep", 1.3)
		if beacon_t <= 0.0:
			extract()


func _survey() -> void:
	if survey_done:
		return
	var c: Dictionary = G.run.get("contract", {})
	if c.is_empty() or c.kind != "survey" or int(c.level) != level_i:
		return
	if lvl.survey_frac() >= 0.55:
		survey_done = true
		G.run.surveyed = true
		G.check_contract()


# ================================================================== using things
func use_obj(o: Dictionary) -> void:
	match str(o.k):
		"crate":
			o.open = true
			if o.mimic:
				Sfx.play_at("bite", player.position)
				jumpscare("crate_mimic")
				hurt(18.0, "crate_mimic")
				G.ui.toast("The crate BIT you. A Crate Mimic.", Color("ff8060"))
				lvl.L.objs.erase(o)
				return
			Sfx.play("crate")
			var roll := randf()
			if roll < 0.55:
				_gain(["almond", "battery", "battery", "flare", "medkit", "noise", "pills", "almond", "glowstick", "glowstick", "flashbulb"][randi() % 11])
			elif roll < 0.85:
				_gain("salvage")
			else:
				G.ui.toast("Empty.", Color("a0a0a0"))
		"cabinet":
			o.open = true
			Sfx.play("door", 2.0, 0.5)
			var roll := randf()
			if roll < 0.45:
				_gain("salvage")
			elif roll < 0.7:
				_gain(["battery", "almond", "pills"][randi() % 3])
			else:
				G.ui.show_note(NOTES[randi() % NOTES.size()])
		"item":
			if _gain(str(o.id)):
				lvl.L.objs.erase(o)
		"tape":
			var ti := int(o.tape)
			if not (G.data.tapes as Array).has(ti):
				G.data.tapes.append(ti)
				G.run.tapes.append(ti)
			lvl.L.objs.erase(o)
			Sfx.play("tape")
			G.ui.toast("VHS TAPE: \"%s\"  (+100c bounty)" % G.TAPES[ti][0], Color("e0c0ff"))
			if G.tapes_found() >= G.TAPES.size():
				G.award("tapes_all")
			G.check_contract()
		"blackbox":
			G.run.recovered = true
			lvl.L.objs.erase(o)
			Sfx.play("pickup")
			G.check_contract()
		"chair":
			player.sit(o)
		"hide":
			player.hide_in(o)
		"phone":
			if o.get("ringing", false):
				return
			o.ringing = true
			phone_obj = o
			phone_t = 12.0
			Sfx.play("beep")
			G.ui.toast("TRC: \"Extraction team inbound. Stay by the phone. 12 seconds.\"", Color("80d0ff"))
		"exit":
			take_exit(o)
		"fake_door":
			Sfx.play("door", 0.8)
			var r := randi() % 3
			if r == 0:
				G.ui.toast("It's locked. Something on the other side knocks back.", Color("c0a0a0"))
				for i in 3:
					get_tree().create_timer(0.5 + i * 0.35).timeout.connect(func(): Sfx.play_at("thump", lvl.center(Vector2i(int(o.x), int(o.y)))))
			elif r == 1:
				G.ui.toast("Behind the door is a brick wall.", Color("c0a0a0"))
			else:
				G.ui.toast("Room 0. Your name is on the door. It won't open.", Color("ffb0b0"))
				sanity_hit(8.0)
		"drain":
			Sfx.play("splash")
			G.ui.toast("You squeeze down the drain...", Color("8ef0ff"))
			transition(G.L_DRAINED, "drain")
		"the_door":
			G.ui.open_ending()
		"pump":
			pass
		"front_door":
			G.ui.toast("Locked. Deadbolt, chain, chair under the handle. You did that. You don't remember doing that.", Color("b0b0d0"))


## Adds an item (or salvage) to your pack. Returns false if it didn't fit.
func _gain(id: String) -> bool:
	if id == "salvage":
		G.run.salvage = int(G.run.salvage) + 1
		Sfx.play("pickup")
		G.ui.toast("Salvage (+15c)", Color("e0d080"))
		G.check_contract()
		return true
	var inv: Array = G.run.inv
	var st := int(G.ITEMS[id].stack)
	for e in inv:
		if e.id == id and int(e.n) < st:
			e.n = int(e.n) + 1
			Sfx.play("pickup")
			G.ui.toast("+1 " + G.ITEMS[id].name, Color("d0f0d0"))
			return true
	if inv.size() < G.pack_slots():
		inv.append({"id": id, "n": 1})
		Sfx.play("pickup")
		G.ui.toast("+1 " + G.ITEMS[id].name, Color("d0f0d0"))
		return true
	G.ui.toast("Your pack is full.", Color("ff9090"))
	Sfx.play("error")
	return false


func _take(i: int) -> void:
	var inv: Array = G.run.inv
	inv[i].n = int(inv[i].n) - 1
	if int(inv[i].n) <= 0:
		inv.remove_at(i)


func use_item(i: int) -> void:
	var inv: Array = G.run.inv
	if i >= inv.size() or player.dead:
		return
	var id: String = inv[i].id
	match id:
		"almond":
			G.run.sanity = minf(100.0, float(G.run.sanity) + 35.0)
			G.run.hp = minf(G.max_hp(), float(G.run.hp) + 10.0)
			Sfx.play("splash", 1.5)
		"golden":
			G.run.sanity = 100.0
			G.run.hp = G.max_hp()
			Sfx.play("fanfare")
		"battery":
			if float(G.run.battery) >= 99.0:
				G.ui.toast("Battery's already full.", Color("a0a0a0"))
				return
			G.run.battery = minf(100.0, float(G.run.battery) + 50.0)
			Sfx.play("click", 0.7)
		"medkit":
			G.run.hp = minf(G.max_hp(), float(G.run.hp) + 50.0)
			Sfx.play("pickup", 0.8)
		"flare":
			flares.append({"p": player.position + Vector2.from_angle(player.aim) * 10.0, "t": 30.0})
			Sfx.play("flare")
		"pills":
			player.pills_t = 45.0
			Sfx.play("pickup", 1.3)
		"noise":
			var p: Vector2 = player.position
			var dirv := Vector2.from_angle(player.aim)
			for k in 12:
				var q: Vector2 = p + dirv * 8.0
				if lvl.solid_px(q):
					break
				p = q
			lures.append({"p": p, "t": 8.0})
			Sfx.play("shove")
		"glowstick":
			glows.append(player.position + Vector2.from_angle(player.aim) * 6.0)
			Sfx.play("click", 0.6)
		"flashbulb":
			_flashbulb()
		"locator":
			player.locator_t = 25.0
			Sfx.play("beep", 0.8)
		"beacon":
			if beacon_t > 0.0 or ["run", "end", "home"].has(level_key()):
				G.ui.toast("No signal here.", Color("ff9090"))
				return
			beacon_t = 8.0
			G.ui.toast("Beacon on! Survive 8 seconds.", Color("80d0ff"))
		"noclip":
			if not can_noclip():
				G.ui.toast("It won't work here.", Color("ff9090"))
				return
			_take(i)
			noclip("charge")
			return
		"dreamcatcher":
			G.ui.toast("Hang this at home. (It works from your HQ storage.)", Color("c0c0e0"))
			return
	_take(i)


func _flashbulb() -> void:
	bulb_t = 0.18
	Sfx.play("shutter", 0.8)
	Sfx.play("zap")
	G.ui.photo_flash = 0.12
	var fw := Vector2.from_angle(player.aim)
	for e in ents:
		var d: Vector2 = e.position - player.position
		if d.length() > 170.0 or (d.length() > 16.0 and fw.dot(d.normalized()) < 0.55) or not lvl.los(player.position, e.position):
			continue
		match e.kind:
			"deep_end":
				if e.state == "up":
					e.state = "stunned"
					e.st = 6.0
			"hollow":
				e.stun = 1.2
			"smiler":
				e.alpha = 0.0
				e.teleport_away()
			"wanderer", "contractor", "kitten":
				pass
			_:
				e.stun = 3.5
				e.vel = Vector2.ZERO


func can_noclip() -> bool:
	return not ["end", "home", "drained"].has(level_key())


func noclip(how: String) -> void:
	Sfx.play("glitch")
	G.award("noclip")
	if how == "wall":
		sanity_hit(15.0)
	G.ui.flash_glitch()
	if level_i < G.L_POOL and level_i != G.L_DARK and randf() < 0.25:
		# you don't get to pick where you land
		G.run.return_to = _next_level()
		transition(G.L_DARK, "noclip")
		return
	transition(_next_level(), "noclip")


func fall() -> void:
	Sfx.play("fall")
	G.ui.flash_glitch()
	hurt(12.0, "")
	transition(_next_level(), "fall")


func take_exit(o: Dictionary) -> void:
	if o.get("mimic", false):
		Sfx.play("bite")
		jumpscare("door_mimic")
		hurt(20.0, "door_mimic")
		G.ui.toast("The door BIT you. A Door Mimic! It throws you back...", Color("ff8060"))
		var back := level_i - 1 if G.run.mode == "career" and level_i > 0 and level_i < G.ORDER else level_i
		transition(back, "mimic")
		return
	if level_key() == "drained":
		transition(G.L_RUN, "door")
		return
	_rescue_check()
	if o.get("kitty", false):
		G.run.return_to = _next_level()
		Sfx.play("door_open")
		transition(G.L_KITTY, "door")
		return
	Sfx.play("door")
	transition(_next_level(), "door")


func _rescue_check() -> void:
	for e in ents:
		if e.kind == "contractor" and e.state == "follow" and e.position.distance_to(player.position) < 90.0:
			G.run.rescued = true
			G.ui.toast("The contractor made it out with you!", Color("8ef0a0"))
			G.check_contract()


func _next_level() -> int:
	if (level_i == G.L_DARK or level_i == G.L_KITTY) and G.run.has("return_to"):
		return int(G.run.return_to)
	if G.run.mode != "career":
		var r := RandomNumberGenerator.new()
		r.seed = int(G.run.seed) + int(G.run.depth) * 101 + 7
		var n := r.randi_range(0, 8)
		if n == level_i:
			n = (n + 1) % 9
		return n
	if level_i >= G.L_END:
		return G.L_END
	if level_i == G.L_DRAINED:
		return G.L_RUN
	return level_i + 1


func transition(to: int, how: String) -> void:
	if G.run.mode != "career" and how != "mimic":
		G.run.depth = int(G.run.depth) + 1
		if G.run.mode == "night" and int(G.run.depth) >= 15:
			G.award("night_shift")
	elif how != "mimic":
		G.run.depth = int(G.run.depth) + 1
	if not level_flash and float(G.run.lvl_time) > 20.0 and level_key() != "l9" and level_key() != "end":
		G.award("no_light")
	if level_key() == "run" and to == G.L_END:
		G.award("run")
	player.no_input = true
	await G.ui.fade_out(0.45)
	player.no_input = false
	start_level(to)
	G.ui.fade_in(0.6)


func extract() -> void:
	_rescue_check()
	Sfx.play("fanfare")
	player.no_input = true
	await G.ui.fade_out(0.6)
	player.no_input = false
	var res := G.finish_run("extract")
	G.main.show_debrief(res)


# ================================================================== the deep end
func _pumps(delta: float) -> void:
	var near: Dictionary = {}
	for o in lvl.L.objs:
		if o.k == "pump" and not o.on and player.position.distance_to(lvl.center(Vector2i(int(o.x), int(o.y)))) < 22.0:
			near = o
	if near.is_empty() or not Input.is_action_pressed("interact") and not G.ui.touch_use_held():
		pump_hold = maxf(0.0, pump_hold - delta * 2.0)
		return
	pump_hold += delta
	if fmod(pump_hold, 0.5) < delta:
		Sfx.play("click", 0.6)
	if pump_hold >= 2.2:
		pump_hold = 0.0
		near.on = true
		Sfx.play("pump")
		G.ui.toast("Pump on! Water's coming in.", Color("8ef0ff"))
		if is_instance_valid(boss):
			boss.damage_boss(25.0)


func boss_beaten() -> void:
	Sfx.play("fanfare")
	G.award("deep_end")
	G.ui.toast("THE DEEP END is drowned. A door opens at the top of the pool.", Color("8ef0ff"))
	for o in lvl.L.objs:
		if o.k == "exit":
			o.hidden = false
	G.run.salvage = int(G.run.salvage) + 5
	boss = null


# ================================================================== home / nightmares
func start_home() -> void:
	G.run = {"mode": "home", "level": G.L_HOME, "seed": randi(), "depth": 0, "hp": G.max_hp(), "sanity": 70.0, "battery": 60.0,
		"inv": [], "time": 0.0, "lvl_time": 0.0, "levels": [], "filmed": {}, "salvage": 0, "tapes": [], "contract": {},
		"contract_done": false, "rescued": false, "recovered": false, "flash_used": false}
	grabs = 0
	home_t = 75.0
	start_level(G.L_HOME)
	G.ui.toast("3:12 AM. Something is in the apartment. Survive until dawn.", Color("a0a0ff"))


func _home(delta: float) -> void:
	home_t -= delta
	if home_t <= 0.0 and not player.no_input:
		_wake(true)


func nightmare_grab() -> void:
	grabs += 1
	Sfx.play("scream", 0.6)
	jumpscare("nightmare")
	player.grabbed = 1.0
	G.ui.toast("It grabbed you! (%d/3)" % grabs, Color("ff6060"))
	if grabs >= 3:
		player.no_input = true
		G.ui.toast("It drags you down... back into the Backrooms.", Color("ff4040"))
		await G.ui.fade_out(1.2)
		player.no_input = false
		G.run = {}
		G.new_run("career")
		G.run.inv = []
		G.run.dragged = true
		G.mode = "play"
		start_level(0)
		G.ui.fade_in(1.0)
		G.ui.toast("You wake up on moist carpet. No kit. No contract. Find a way out.", Color("ffd860"))


func nightmare_beaten() -> void:
	G.ui.toast("The Nightmare comes apart in your hands.", Color("8ef0a0"))
	_wake(true)


func _wake(ok: bool) -> void:
	player.no_input = true
	if ok:
		G.data.stats.nightmares = int(G.data.stats.nightmares) + 1
		G.award("nightmare")
		G.add_xp(40)
	await G.ui.fade_out(1.0)
	player.no_input = false
	G.run = {}
	G.data.run = {}
	G.save_game()
	G.ui.toast("Dawn. You survived the night.", Color("ffe0a0"))
	G.main.to_hq()


# ================================================================== drawing
func _draw_fx() -> void:
	if lvl == null:
		return
	for f in flares:
		fx_layer.draw_circle(f.p, 3, Color(1, 0.3, 0.2))
		fx_layer.draw_circle(f.p, 6 + sin(t * 30.0), Color(1, 0.5, 0.3, 0.3))
	for gs in glows:
		fx_layer.draw_line(gs + Vector2(-3, 2), gs + Vector2(3, -2), Color("60ff80"), 2.0)
	for l in lures:
		fx_layer.draw_circle(l.p, 3, Color("50b050"))
		if fmod(l.t, 1.0) > 0.7:
			fx_layer.draw_arc(l.p, 6 + (1.0 - fmod(l.t, 1.0)) * 20, 0, TAU, 16, Color(0.6, 1, 0.6, 0.5), 1.0)
	for ph in phantoms:
		var a: float = ph.t / 0.6
		fx_layer.draw_circle(ph.p, 6, Color(0.05, 0.05, 0.05, 0.7 * a))
		fx_layer.draw_circle(ph.p + Vector2(-2, -2), 1, Color(1, 1, 1, a))
		fx_layer.draw_circle(ph.p + Vector2(2, -2), 1, Color(1, 1, 1, a))
	if not phone_obj.is_empty():
		var pp: Vector2 = lvl.center(Vector2i(int(phone_obj.x), int(phone_obj.y) + 1))
		fx_layer.draw_arc(pp, 90, 0, TAU, 48, Color(0.5, 0.8, 1, 0.25), 1.0)
	if pump_hold > 0.0:
		fx_layer.draw_arc(player.position, 14, -PI / 2, -PI / 2 + TAU * pump_hold / 2.2, 20, Color(0.5, 1, 1), 2.0)
