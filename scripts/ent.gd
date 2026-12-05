extends Node2D
## Every entity in the Backrooms. One script, behaviour picked by `kind`.

var kind := "stalker"
var lvl: Node2D
var pl: Node2D
var t := 0.0
var state := "idle"
var st := 0.0                    # state timer
var vel := Vector2.ZERO
var dir := 0.0
var path: Array = []
var path_t := 0.0
var goal := Vector2.ZERO
var hit_cd := 0.0
var stun := 0.0
var alpha := 1.0
var hp := 1.0
var home := Vector2.ZERO
var seen_t := 0.0                # how long it's been seen/lit
var filmed_progress := 0.0
var data := {}
var glow_node: Node2D
var gone := false
var blink_t := 0.0
var bubble := ""
var bubble_t := 0.0


func setup(k: String, p: Vector2, level: Node2D, player: Node2D) -> void:
	kind = k
	position = p
	home = p
	lvl = level
	pl = player
	z_index = 4
	glow_node = Node2D.new()
	glow_node.z_index = 41
	glow_node.draw.connect(_glow)
	add_child(glow_node)
	match kind:
		"nightmare":
			hp = 5 + int(G.data.stats.escapes)
		"deep_end":
			hp = 100.0
			state = "submerged"
			st = 3.0
		"monitor":
			state = "patrol"
		"wanderer", "wanderer_mimic":
			state = "idle"
		"contractor":
			state = "waiting"
			hp = 3
		"hollow":
			state = "wait"
			st = 2.5
	t = randf() * 10.0


func ghost() -> bool:
	return kind == "smiler" or kind == "camera_man" or kind == "crawler" or kind == "hollow" or kind == "deep_end"


func filmable() -> bool:
	if kind == "contractor" or kind == "nightmare":
		return false
	if kind == "crawler" and state != "burst":
		return state == "lurk" and pl.position.distance_to(position) < 90
	if kind == "deep_end":
		return state != "submerged"
	return alpha > 0.3


func talkable() -> bool:
	return ((kind == "wanderer" or kind == "wanderer_mimic") and state == "idle") or kind == "kitten"


func talk_prompt() -> String:
	if kind == "kitten":
		return "Pet the kitten"
	return "Trade with the Wanderer"


func talk() -> void:
	if kind == "kitten":
		if hit_cd <= 0.0:
			hit_cd = 4.0
			G.run.sanity = minf(100.0, float(G.run.sanity) + 15.0)
			say("purr~")
		Sfx.play_at("meow", position, randf_range(0.9, 1.2))
		return
	if kind == "wanderer":
		G.ui.open_trade(self)
	elif kind == "wanderer_mimic":
		say("...")
		Sfx.play_at("scream", position)
		G.play.jumpscare("wanderer_mimic")
		G.play.hurt(30.0, kind)
		state = "hunt"
		st = 10.0


func say(s: String, dur: float = 2.5) -> void:
	bubble = s
	bubble_t = dur


# ================================================================== helpers
func dist() -> float:
	return position.distance_to(pl.position)


func sees_player(r: float) -> bool:
	if pl.is_hidden():
		return false
	return dist() < r and lvl.los(position, pl.position)


## Can the player see this thing right now? (on screen, lit, line of sight)
func player_sees() -> bool:
	if dist() > 340.0:
		return false
	var lit: float = lvl.light_at(position)
	if lit < 0.22 and dist() > 22.0:
		return false
	return lvl.los(pl.position, position)


func in_beam() -> bool:
	if not pl.has_light():
		return false
	var d: Vector2 = position - pl.position
	if d.length() > pl.flash_range() * 0.95:
		return false
	var ang := absf(wrapf(d.angle() - pl.aim, -PI, PI))
	return ang < pl.flash_cone() + 0.08 and lvl.los(pl.position, position)


func _step_to(target: Vector2, spd: float, delta: float) -> void:
	var d := target - position
	if d.length() < 1.0:
		return
	var mv := d.normalized() * minf(spd * delta, d.length())
	dir = lerp_angle(dir, mv.angle(), clampf(delta * 10.0, 0.0, 1.0))
	if ghost():
		position += mv
		return
	var old := position
	position.x += mv.x
	if _blocked():
		position.x = old.x
	position.y += mv.y
	if _blocked():
		position.y = old.y


func _blocked() -> bool:
	for c in [Vector2(-4, -3), Vector2(4, -3), Vector2(-4, 4), Vector2(4, 4)]:
		if lvl.solid_px(position + c):
			return true
	return false


## Walks along an A* path to `to`, re-planning now and then.
func _chase(to: Vector2, spd: float, delta: float) -> void:
	path_t -= delta
	if path_t <= 0.0 or path.is_empty():
		path_t = 0.45 + randf() * 0.2
		path = lvl.path(position, to)
		if path.size() > 0:
			path.pop_front()
	if path.is_empty():
		_step_to(to, spd, delta)
		return
	var nxt: Vector2 = path[0]
	if position.distance_to(nxt) < 4.0:
		path.pop_front()
		if path.is_empty():
			return
		nxt = path[0]
	if path.size() <= 1 and lvl.los(position, to):
		nxt = to
	_step_to(nxt, spd, delta)


var step_acc := 0.0


## Footsteps you can hear (quietly, from where it is).
func _steps(every: float, vol: float, delta: float) -> void:
	step_acc += delta
	if step_acc >= every and dist() < 260.0:
		step_acc = 0.0
		Sfx.play_at("step", position, 0.75, vol)


func _wander(spd: float, delta: float) -> void:
	if goal == Vector2.ZERO or position.distance_to(goal) < 8.0 or st <= 0.0:
		st = randf_range(4.0, 9.0)
		var spots: Array = lvl.L.spots
		if spots.is_empty():
			goal = position
		else:
			var tries := 0
			while tries < 8:
				tries += 1
				var s: Vector2i = spots[randi() % spots.size()]
				var c: Vector2 = lvl.center(s)
				if c.distance_to(position) < 300.0:
					goal = c
					break
			path = []
	_chase(goal, spd, delta)


func _touch(dmg: float, cd: float = 1.2, scare := false) -> bool:
	if hit_cd > 0.0 or pl.is_hidden() or dist() > 11.0:
		return false
	hit_cd = cd
	if scare:
		G.play.jumpscare(kind)
	G.play.hurt(dmg, kind)
	return true


func shoved(d: Vector2) -> void:
	match kind:
		"party", "faceling", "player_mimic", "hound", "stalker", "specimen", "mannequin", "wanderer_mimic", "monitor", "flicker":
			stun = 2.5
			vel = d * 220.0
			Sfx.play_at("thump", position)
			if kind == "party":
				say("Rude!! :(")
		"nightmare":
			stun = 1.2
			vel = d * 240.0
			hp -= 1
			Sfx.play_at("thump", position)
			Sfx.play_at("growl", position, 1.4)
			if hp <= 0:
				G.play.nightmare_beaten()
				gone = true
				queue_free()


func teleport_away(min_d: float = 220.0) -> void:
	var spots: Array = lvl.L.spots
	for i in 20:
		if spots.is_empty():
			break
		var c: Vector2 = lvl.center(spots[randi() % spots.size()])
		if c.distance_to(pl.position) > min_d and not lvl.los(c, pl.position):
			position = c
			path = []
			return


# ================================================================== behaviour
func _process(delta: float) -> void:
	t += delta
	hit_cd = maxf(0.0, hit_cd - delta)
	bubble_t = maxf(0.0, bubble_t - delta)
	queue_redraw()
	glow_node.queue_redraw()
	if G.mode != "play" or G.play.paused() or gone:
		return
	st -= delta
	if stun > 0.0:
		stun -= delta
		vel = vel.lerp(Vector2.ZERO, clampf(delta * 6.0, 0.0, 1.0))
		_step_to(position + vel * delta * 4.0, vel.length(), delta)
		return
	match kind:
		"stalker": _stalker(delta)
		"smiler": _smiler(delta)
		"hound": _hound(delta)
		"lurker": _lurker(delta)
		"party": _party(delta)
		"hollow": _hollow(delta)
		"wanderer": _wanderer(delta)
		"wanderer_mimic": _wanderer_mimic(delta)
		"player_mimic": _player_mimic(delta)
		"camera_man": _camera_man(delta)
		"faceling": _faceling(delta)
		"crawler": _crawler(delta)
		"flicker": _flicker(delta)
		"mannequin": _mannequin(delta)
		"monitor": _monitor(delta)
		"specimen": _specimen(delta)
		"nightmare": _nightmare(delta)
		"deep_end": _deep_end(delta)
		"contractor": _contractor(delta)
		"kitten": _kitten(delta)


func _stalker(delta: float) -> void:
	if state == "retreat":
		if st <= 0.0:
			state = "idle"
		return
	var seen := player_sees()
	if seen:
		seen_t += delta
		return
	seen_t = 0.0
	if dist() < 420.0 and not pl.is_hidden():
		_chase(pl.position, 98.0, delta)
		_steps(0.33, 0.55, delta)
		if _touch(28.0, 1.5, true):
			state = "retreat"
			st = 6.0
			teleport_away()
	else:
		_wander(40.0, delta)


func _smiler(delta: float) -> void:
	var lit: float = lvl.light_at(position)
	var beam := in_beam()
	if beam:
		alpha = maxf(0.15, alpha - delta * 1.5)
		var away: Vector2 = (position - pl.position).normalized()
		_step_to(position + away * 30.0, 70.0, delta)
		return
	alpha = minf(1.0, alpha + delta)
	if lit > 0.55 and dist() > 40.0:
		alpha = maxf(0.0, alpha - delta * 3.0)
		_wander(20.0, delta)
		return
	if dist() < 300.0 and not pl.is_hidden():
		_step_to(pl.position, 38.0 if pl.has_light() else 62.0, delta)
		if dist() < 14.0 and _touch(35.0, 2.0, true):
			teleport_away()
			Sfx.play_at("giggle", position)
	else:
		_wander(25.0, delta)
	if randf() < delta * 0.08 and dist() < 260.0:
		Sfx.play_at("giggle", position, 0.8, 0.6)


func _hound(delta: float) -> void:
	var n: Dictionary = G.play.loudest_noise(position, 1.0)
	match state:
		"idle", "wander":
			_wander(45.0, delta)
			if not n.is_empty():
				state = "hunt"
				goal = n.p
				path = []
				st = 8.0
				if randf() < 0.6:
					Sfx.play_at("bark", position)
			elif dist() < 40.0 and pl.moving and not pl.crouch and not pl.is_hidden():
				state = "hunt"
				goal = pl.position
				st = 5.0
		"hunt":
			if not n.is_empty():
				goal = n.p
			if dist() < 50.0 and pl.moving and not pl.crouch and not pl.is_hidden():
				goal = pl.position
			_chase(goal, 112.0, delta)
			if _touch(20.0, 1.3, false):
				Sfx.play_at("growl", position)
				state = "wander"
				st = 3.0
				stun = 1.0
				vel = (position - pl.position).normalized() * 120.0
			if position.distance_to(goal) < 10.0 and n.is_empty() or st <= 0.0:
				state = "wander"
				if pl.is_hidden() and dist() < 80.0:
					G.award("hide")
	if randf() < delta * 0.1 and dist() < 260.0:
		Sfx.play_at("growl", position, 1.0, 0.5)


func _lurker(delta: float) -> void:
	var seen := player_sees()
	if seen:
		G.play.sanity_hit(5.5 * delta)
		seen_t += delta
		if seen_t > 0.4 and randf() < delta * 0.3:
			Sfx.play("whisper", 0.8, 0.6)
		return
	seen_t = 0.0
	if dist() < 360.0 and not pl.is_hidden():
		_chase(pl.position, 30.0, delta)
		if dist() < 26.0:
			G.play.sanity_hit(25.0)
			G.play.jumpscare("lurker")
			Sfx.play("scream", 0.7)
			teleport_away(260.0)


func _party(delta: float) -> void:
	match state:
		"idle":
			_wander(35.0, delta)
			if sees_player(200.0) and lvl.light_at(position) > 0.1:
				state = "approach"
				say(["Hi!! :)", "Party time!", "Stay a while :)", "We've been waiting!"][randi() % 4])
				Sfx.play_at("party", position)
		"approach":
			_chase(pl.position, 64.0, delta)
			_steps(0.4, 0.5, delta)
			if dist() < 26.0:
				seen_t += delta
				if seen_t > 1.4:
					if _touch(30.0, 2.0, true):
						say("PARTY!! :D")
						Sfx.play_at("party", position, 0.7)
						seen_t = 0.0
						state = "idle"
						st = 4.0
			else:
				seen_t = maxf(0.0, seen_t - delta)
			if dist() > 300.0 or pl.is_hidden():
				state = "idle"


func _hollow(delta: float) -> void:
	if state == "wait":
		if st <= 0.0:
			state = "chase"
			Sfx.play("roar")
			Sfx.play("scream", 0.5, 0.7)
		return
	var d := dist()
	var spd := 110.0 + clampf((d - 150.0) * 0.5, 0.0, 120.0)
	if pl.is_hidden():
		spd = 60.0
		if d < 30.0 and st <= 0.0:
			st = 2.0
			pl.leave_spot()
			Sfx.play_at("slam", position)
	_step_to(pl.position, spd, delta)
	if _touch(32.0, 1.6, true):
		vel = Vector2.ZERO
		position -= (pl.position - position).normalized() * 70.0
	if randf() < delta * 0.4:
		Sfx.play_at("growl", position, 0.6)


func _wanderer(delta: float) -> void:
	blink_t -= delta
	if blink_t < -0.15:
		blink_t = randf_range(2.0, 4.0)
	if dist() > 60.0 and st <= 0.0:
		st = randf_range(3.0, 7.0)
	if dist() < 70.0:
		dir = (pl.position - position).angle()
		if state == "idle" and randf() < delta * 0.2 and bubble_t <= 0.0:
			say(["Got almond water. Got batteries.", "Trade? Press E.", "Don't trust the doors that breathe.", "Keep your light on, friend."][randi() % 4], 3.0)


func _wanderer_mimic(delta: float) -> void:
	if state == "hunt":
		_chase(pl.position, 82.0, delta)
		_touch(25.0, 1.5)
		if st <= 0.0:
			gone = true
			queue_free()
		return
	if dist() < 70.0:
		dir = (pl.position - position).angle()
		if randf() < delta * 0.15 and bubble_t <= 0.0:
			say(["Trade? Press E.", "Come closer, friend.", "Got almond water."][randi() % 3], 3.0)


func _player_mimic(delta: float) -> void:
	match state:
		"idle":
			_wander(48.0, delta)
			if sees_player(52.0):
				state = "hunt"
				st = 9.0
				Sfx.play_at("scream", position, 1.3, 0.6)
				say("...help m e")
			elif sees_player(150.0) and randf() < delta * 0.3 and bubble_t <= 0.0:
				say(["hey! over here!", "is that TRC?", "i found an exit", "wait up"][randi() % 4])
		"hunt":
			_chase(pl.position, 104.0, delta)
			_steps(0.25, 0.8, delta)
			if _touch(30.0, 1.5, true) or st <= 0.0 or pl.is_hidden():
				state = "idle"
				st = 4.0
				if pl.is_hidden():
					G.award("hide")


func _camera_man(delta: float) -> void:
	alpha = 1.0 if pl.filming else 0.0
	var d := dist()
	if d < 140.0:
		G.play.sanity_hit(1.6 * delta)
	if state == "filmed":
		if st <= 0.0:
			teleport_away(300.0)
			state = "idle"
		return
	if d > 110.0:
		_step_to(pl.position, 70.0, delta)
	elif d < 70.0:
		_step_to(position + (position - pl.position).normalized() * 20.0, 30.0, delta)
	dir = (pl.position - position).angle()


func _faceling(delta: float) -> void:
	match state:
		"idle":
			_wander(28.0, delta)
			if in_beam() and dist() < 110.0:
				seen_t += delta
				if seen_t > 1.6:
					state = "hunt"
					st = 8.0
					Sfx.play_at("scream", position, 0.9, 0.7)
			else:
				seen_t = maxf(0.0, seen_t - delta)
		"hunt":
			_chase(pl.position, 92.0, delta)
			if _touch(22.0, 1.5, true) or st <= 0.0:
				state = "idle"
				seen_t = 0.0


func _crawler(delta: float) -> void:
	match state:
		"idle", "lurk":
			if dist() < 200.0:
				state = "lurk"
				_step_to(pl.position, 34.0, delta)
				if dist() < 40.0 and pl.still_t > 1.3 and not pl.is_hidden():
					state = "burst"
					st = 1.2
					Sfx.play_at("bite", position)
					_touch(26.0, 2.0, true)
			else:
				state = "idle"
				_wander(30.0, delta)
		"burst":
			if st <= 0.0:
				state = "idle"
				teleport_away(120.0)


func _flicker(delta: float) -> void:
	lvl.dim_spots.append({"c": position, "r": 90.0})
	if in_beam():
		seen_t += delta
		if randf() < delta * 2.0:
			Sfx.play_at("buzz", position, 1.0, 0.5)
		return
	seen_t = 0.0
	if dist() < 400.0 and not pl.is_hidden():
		_chase(pl.position, 50.0, delta)
		if lvl.light_at(pl.position) < 0.45 and _touch(26.0, 1.6, true):
			teleport_away()
	else:
		_wander(30.0, delta)


func _mannequin(delta: float) -> void:
	if lvl.flicker_burst > 0.0 and not pl.is_hidden() and dist() < 260.0:
		_chase(pl.position, 150.0, delta)
		_steps(0.18, 0.7, delta)
		_touch(25.0, 1.5, true)
	elif lvl.flicker_burst <= 0.0 and not player_sees() and dist() < 160.0 and randf() < 0.5:
		# tiny creep when nobody's looking
		_chase(pl.position, 12.0, delta)


func _monitor(delta: float) -> void:
	var fw := Vector2.from_angle(dir)
	var spotted := false
	if not pl.is_hidden():
		var d: Vector2 = pl.position - position
		var rng := 120.0 if (pl.crouch and lvl.light_at(pl.position) < 0.3) else 175.0
		if d.length() < rng and absf(wrapf(d.angle() - dir, -PI, PI)) < 0.62 and lvl.los(position, pl.position):
			spotted = true
		elif d.length() < 22.0:
			spotted = true
	match state:
		"patrol":
			var n: Dictionary = G.play.loudest_noise(position, 0.7)
			if not n.is_empty():
				goal = n.p
				st = 6.0
				path = []
			_wander(46.0, delta)
			if spotted:
				state = "alarm"
				st = 7.0
				Sfx.play("bell")
				say("NO RUNNING IN THE HALLS")
				G.play.noise(position, 900.0)
		"alarm":
			if spotted:
				st = 6.0
				goal = pl.position
			_chase(goal, 108.0, delta)
			_steps(0.28, 0.8, delta)
			if _touch(30.0, 1.6, true):
				state = "patrol"
				st = 3.0
				stun = 2.0
			if st <= 0.0 or (pl.is_hidden() and position.distance_to(goal) < 12.0):
				state = "patrol"
				if pl.is_hidden():
					G.award("hide")
				say("...")


func _specimen(delta: float) -> void:
	var attracted: bool = pl.has_light() and dist() < 240.0 and (lvl.los(position, pl.position) or dist() < 140.0)
	if attracted:
		goal = pl.position
		state = "hunt"
		st = 3.0
	if state == "hunt":
		_chase(goal, 116.0, delta)
		if _touch(25.0, 1.4, true):
			stun = 1.0
			vel = (position - pl.position).normalized() * 150.0
		if st <= 0.0:
			state = "idle"
		if randf() < delta * 1.5:
			Sfx.play_at("skitter", position)
	else:
		_wander(36.0, delta)


func _nightmare(delta: float) -> void:
	var spd := 82.0 + 8.0 * int(G.data.stats.escapes)
	if pl.is_hidden():
		spd = 40.0
		if dist() < 30.0 and randf() < delta * 0.25:
			pl.leave_spot()
			Sfx.play_at("slam", position)
	_chase(pl.position, spd, delta)
	if dist() < 11.0 and hit_cd <= 0.0 and not pl.is_hidden():
		hit_cd = 3.0
		G.play.nightmare_grab()
		teleport_away(150.0)
	if randf() < delta * 0.2:
		Sfx.play_at("growl", position, 0.7)


func _deep_end(delta: float) -> void:
	match state:
		"submerged":
			alpha = 0.0
			_step_to(pl.position + Vector2(sin(t) * 40.0, cos(t * 0.7) * 40.0), 70.0, delta)
			position = position.clamp(Vector2(7 * 16, 9 * 16), Vector2((lvl.w - 7) * 16, (lvl.h - 7) * 16))
			if st <= 0.0:
				state = "rise"
				st = 1.2
				Sfx.play_at("roar", position)
		"rise":
			alpha = 1.0 - st / 1.2
			if st <= 0.0:
				state = "up"
				st = 4.5
				goal = pl.position
		"up":
			alpha = 1.0
			if in_beam():
				seen_t += delta
				if seen_t > 1.4:
					state = "stunned"
					st = 6.0
					seen_t = 0.0
					Sfx.play_at("roar", position, 1.5)
					G.ui.toast("It's stunned! Get to a pump!", Color("8ef0ff"))
			_step_to(goal, 150.0, delta)
			if position.distance_to(goal) < 10.0:
				goal = pl.position
			if _touch(32.0, 1.5, true):
				state = "submerged"
				st = 3.0
			if st <= 0.0:
				state = "submerged"
				st = randf_range(2.0, 4.0)
				if randf() < 0.5:
					G.play.sanity_hit(10.0)
					Sfx.play("roar", 0.7)
		"stunned":
			alpha = 1.0
			if st <= 0.0:
				state = "submerged"
				st = 2.0


func damage_boss(amount: float) -> void:
	hp -= amount
	Sfx.play_at("roar", position, 0.8)
	if hp <= 0.0:
		gone = true
		G.play.boss_beaten()
		queue_free()


func _kitten(delta: float) -> void:
	if dist() < 70.0 and dist() > 18.0:
		_chase(pl.position, 50.0, delta)
	elif dist() >= 70.0:
		_wander(30.0, delta)
	if randf() < delta * 0.08 and dist() < 200.0:
		Sfx.play_at("meow", position, randf_range(0.9, 1.3), 0.6)


func _contractor(delta: float) -> void:
	match state:
		"waiting":
			if dist() < 60.0 and lvl.los(position, pl.position):
				state = "follow"
				say("Oh thank god. TRC? Get me out of here!", 3.5)
				Sfx.play("pickup")
		"follow":
			if dist() > 28.0:
				_chase(pl.position, 82.0 if dist() < 120.0 else 120.0, delta)
			if bubble_t <= 0.0 and randf() < delta * 0.05:
				say(["Stay close.", "Did you hear that?", "My light died days ago.", "Is that a door?"][randi() % 4])
			for e in G.play.ents:
				if is_instance_valid(e) and e != self and e.kind != "wanderer" and e.kind != "camera_man" and e.position.distance_to(position) < 12.0 and hit_cd <= 0.0:
					hit_cd = 2.0
					hp -= 1
					say("AAH!")
					Sfx.play_at("hurt", position, 1.3)
					if hp <= 0:
						G.ui.toast("The lost contractor didn't make it.", Color("ff8080"))
						gone = true
						queue_free()


# ================================================================== drawing
func _draw() -> void:
	var a := alpha
	match kind:
		"stalker":
			draw_circle(Vector2(1, 3), 6, Color(0, 0, 0, 0.4))
			var fw := Vector2.from_angle(dir)
			draw_circle(Vector2.ZERO, 5.5, Color("1e1a16"))
			draw_circle(fw * 2.0, 3.6, Color("2e2822"))
			draw_line(Vector2(-fw.y, fw.x) * 5, Vector2(-fw.y, fw.x) * 5 + fw * 7, Color("1e1a16"), 1.5)
			draw_line(-Vector2(-fw.y, fw.x) * 5, -Vector2(-fw.y, fw.x) * 5 + fw * 7, Color("1e1a16"), 1.5)
		"smiler":
			pass
		"hound":
			var fw := Vector2.from_angle(dir)
			var side := Vector2(-fw.y, fw.x)
			draw_circle(Vector2(1, 3), 6, Color(0, 0, 0, 0.35))
			draw_circle(-fw * 4, 4.5, Color("3a3026"))
			draw_circle(Vector2.ZERO, 5, Color("4a3e30"))
			draw_circle(fw * 6, 3.5, Color("5a4a38"))
			draw_line(fw * 8, fw * 10, Color("e8e0d0"), 1.0)
			var lg := sin(t * 14.0) * 2.0 if state == "hunt" else 0.0
			for s in [1, -1]:
				draw_line(side * 4 * s + fw * (2 + lg * s), side * 7 * s + fw * (3 + lg * s), Color("2a2018"), 1.5)
				draw_line(side * 4 * s - fw * (4 - lg * s), side * 7 * s - fw * (5 - lg * s), Color("2a2018"), 1.5)
		"lurker":
			draw_circle(Vector2(1, 3), 6, Color(0, 0, 0, 0.4))
			draw_rect(Rect2(-4, -10, 8, 16), Color("0e0e12"))
			draw_circle(Vector2(0, -11), 4, Color("121216"))
		"party":
			draw_circle(Vector2(1, 3), 6, Color(0, 0, 0, 0.35))
			draw_circle(Vector2.ZERO, 6, Color("e8c860"))
			draw_circle(Vector2.ZERO, 4.5, Color("f8e080"))
			draw_arc(Vector2(0, 1), 3, 0.2, PI - 0.2, 8, Color("2a1a10"), 1.2)
			draw_circle(Vector2(-1.8, -1.5), 0.9, Color("2a1a10"))
			draw_circle(Vector2(1.8, -1.5), 0.9, Color("2a1a10"))
			for i in 3:
				var bp := Vector2(-6 + i * 6, -16 - (i % 2) * 3) + Vector2(sin(t * 2.0 + i), 0)
				draw_line(Vector2(-2 + i * 2, -4), bp, Color(1, 1, 1, 0.5), 0.6)
				draw_circle(bp, 3, [Color("e04060"), Color("40a0e0"), Color("60d060")][i])
		"hollow":
			for i in 5:
				draw_circle(Vector2(sin(t * 9.0 + i) * 3, cos(t * 7.0 + i * 2) * 3), 9 - i, Color(0.05, 0.0, 0.0, 0.5))
			draw_circle(Vector2.ZERO, 7, Color("080404"))
		"wanderer", "wanderer_mimic":
			Art.person(self, Vector2.ZERO, dir, Color("6a5a40"), t, false, false)
			var lp := Vector2.from_angle(dir) * 7 + Vector2.from_angle(dir + PI / 2) * 4
			draw_circle(lp, 2.5, Color("4a3a2a"))
			draw_circle(lp, 1.6, Color("ffc860"))
		"player_mimic":
			Art.person(self, Vector2.ZERO, dir, Color("c8901c"), 0.0, false, false)
		"contractor":
			Art.person(self, Vector2.ZERO, dir, Color("d0901c"), t, state == "follow" and dist() > 28.0, false)
		"camera_man":
			if a > 0.5:
				draw_circle(Vector2(1, 3), 6, Color(0, 0, 0, 0.3))
				draw_circle(Vector2.ZERO, 5.5, Color("c8c8c8"))
				var fw := Vector2.from_angle(dir)
				draw_rect(Rect2(fw * 5 - Vector2(4, 4), Vector2(8, 8)), Color("2a2a2a"))
				draw_circle(fw * 9, 2.5, Color("101010"))
		"faceling":
			draw_circle(Vector2(1, 3), 5, Color(0, 0, 0, 0.35))
			draw_circle(Vector2.ZERO, 5, Color("7a6a5a"))
			draw_circle(Vector2.from_angle(dir) * 1.5, 3.4, Color("d8c8b8"))
		"crawler":
			if state == "burst":
				draw_circle(Vector2.ZERO, 7, Color("4a3a18"))
				for i in 6:
					var ang := i * TAU / 6 + t
					draw_line(Vector2.ZERO, Vector2.from_angle(ang) * 11, Color("2a2010"), 2.0)
				draw_circle(Vector2.ZERO, 3, Color("8a1010"))
			elif dist() < 260.0:
				var s := 1.0 + sin(t * 4.0) * 0.15
				draw_circle(Vector2(0, 1), 6 * s, Color(0, 0, 0, 0.2))
				draw_circle(Vector2.ZERO, 5 * s, Color(1, 1, 1, 0.06))
		"flicker":
			for i in 8:
				var o := Vector2(randf_range(-5, 5), randf_range(-7, 7))
				draw_rect(Rect2(o, Vector2(2, 2)), Color(0, 0, 0, 0.7))
			draw_circle(Vector2.ZERO, 5, Color(0.02, 0.02, 0.02, 0.9))
		"mannequin":
			draw_circle(Vector2(1, 3), 5, Color(0, 0, 0, 0.35))
			draw_circle(Vector2.ZERO, 5, Color("d8ccbc"))
			draw_circle(Vector2.from_angle(dir) * 1.0, 3, Color("e8dccc"))
			draw_line(Vector2(-6, 0), Vector2(6, 0), Color("c8bcac"), 2.0)
		"monitor":
			Art.person(self, Vector2.ZERO, dir, Color("2a3a80"), t, true, true)
			draw_rect(Rect2(-3, -9, 6, 3), Color("e0e040"))
		"specimen":
			var fw := Vector2.from_angle(dir)
			var side := Vector2(-fw.y, fw.x)
			draw_circle(Vector2(1, 3), 6, Color(0, 0, 0, 0.35))
			draw_circle(Vector2.ZERO, 5, Color("a8b8a0"))
			draw_circle(fw * 4, 3, Color("c8d8c0"))
			var lg := sin(t * 18.0) * 2.5
			for s in [1, -1]:
				for k in 3:
					draw_line(side * 3 * s + fw * (k * 3 - 3), side * 9 * s + fw * (k * 3 - 3 + lg * s), Color("8a9a82"), 1.0)
		"kitten":
			var fw := Vector2.from_angle(dir)
			var side := Vector2(-fw.y, fw.x)
			var c: Color = [Color("f0a050"), Color("303030"), Color("e8e8e8"), Color("a07050")][int(abs(home.x + home.y)) % 4]
			draw_circle(Vector2(1, 2), 4, Color(0, 0, 0, 0.3))
			draw_circle(-fw * 2, 3.5, c)
			draw_circle(fw * 2.5, 2.8, c)
			draw_colored_polygon(PackedVector2Array([fw * 3.5 + side * 2.6, fw * 5.5 + side * 2.0, fw * 3.0 + side * 0.8]), c)
			draw_colored_polygon(PackedVector2Array([fw * 3.5 - side * 2.6, fw * 5.5 - side * 2.0, fw * 3.0 - side * 0.8]), c)
			draw_line(-fw * 5, -fw * 8 + side * sin(t * 4.0) * 2.0, c, 1.2)
		"nightmare":
			for i in 6:
				draw_circle(Vector2(sin(t * 5.0 + i) * 4, cos(t * 4.0 + i * 2) * 4), 10 - i, Color(0.02, 0.02, 0.06, 0.45))
		"deep_end":
			if state == "submerged":
				draw_circle(Vector2.ZERO, 26, Color(0, 0, 0, 0.25))
				draw_circle(Vector2.ZERO, 18, Color(0, 0, 0, 0.2))
			else:
				var s := a
				draw_circle(Vector2(3, 6), 26 * s, Color(0, 0, 0, 0.4))
				draw_circle(Vector2.ZERO, 24 * s, Color("12303a"))
				draw_circle(Vector2(0, -4), 18 * s, Color("1a4250"))
				for i in 8:
					var ang := i * TAU / 8 + sin(t + i) * 0.2
					draw_line(Vector2.from_angle(ang) * 18 * s, Vector2.from_angle(ang) * 34 * s, Color("12303a"), 4.0)
				if state == "stunned":
					for i in 3:
						draw_circle(Vector2(cos(t * 4 + i * 2) * 14, -26 + sin(t * 4 + i * 2) * 4), 2, Color(1, 1, 0.6))
	if bubble_t > 0.0 and bubble != "" and dist() < 200.0:
		var bw := Art.width(bubble, 8) + 8
		draw_rect(Rect2(-bw / 2, -30, bw, 12), Color(1, 1, 1, 0.85))
		Art.text(self, Vector2(0, -21), bubble, 8, Color(0.1, 0.1, 0.1), 1, false)


## Drawn above the darkness: eyes, the grin, the lantern glow.
func _glow() -> void:
	match kind:
		"smiler":
			if alpha <= 0.02:
				return
			var a := alpha
			var flick := 0.85 + 0.15 * sin(t * 13.0)
			glow_node.draw_arc(Vector2(0, 0), 7, 0.25, PI - 0.25, 12, Color(1, 1, 0.92, a * flick), 2.0)
			for i in 6:
				var x := -5.0 + i * 2.0
				glow_node.draw_line(Vector2(x, 2.5 + absf(x) * -0.15), Vector2(x, 5.5 - absf(x) * 0.25), Color(0.2, 0.2, 0.15, a), 0.7)
			glow_node.draw_circle(Vector2(-4, -4), 1.6, Color(1, 1, 0.9, a))
			glow_node.draw_circle(Vector2(4, -4), 1.6, Color(1, 1, 0.9, a))
		"stalker":
			if dist() < 120.0:
				var fw := Vector2.from_angle(dir)
				var side := Vector2(-fw.y, fw.x)
				var a := clampf(1.0 - dist() / 120.0, 0.0, 1.0) * 0.8
				glow_node.draw_circle(fw * 3 + side * 1.4, 0.7, Color(1, 1, 1, a))
				glow_node.draw_circle(fw * 3 - side * 1.4, 0.7, Color(1, 1, 1, a))
		"lurker":
			if dist() < 260.0:
				glow_node.draw_circle(Vector2(-1.5, -11), 0.6, Color(0.8, 0.8, 0.9, 0.5))
				glow_node.draw_circle(Vector2(1.5, -11), 0.6, Color(0.8, 0.8, 0.9, 0.5))
		"hound":
			if state == "hunt":
				var fw := Vector2.from_angle(dir)
				glow_node.draw_circle(fw * 7 + Vector2(-fw.y, fw.x) * 1.5, 0.8, Color(1, 0.3, 0.1, 0.8))
				glow_node.draw_circle(fw * 7 - Vector2(-fw.y, fw.x) * 1.5, 0.8, Color(1, 0.3, 0.1, 0.8))
		"wanderer", "wanderer_mimic":
			var lp := Vector2.from_angle(dir) * 7 + Vector2.from_angle(dir + PI / 2) * 4
			glow_node.draw_circle(lp, 1.6, Color(1, 0.8, 0.4))
			var fw := Vector2.from_angle(dir)
			var side := Vector2(-fw.y, fw.x)
			var open := kind == "wanderer_mimic" or blink_t > 0.0
			if open and dist() < 90.0:
				glow_node.draw_circle(fw * 2.5 + side * 1.2, 0.6, Color(0.9, 0.9, 0.8, 0.8))
				glow_node.draw_circle(fw * 2.5 - side * 1.2, 0.6, Color(0.9, 0.9, 0.8, 0.8))
		"player_mimic":
			if dist() < 200.0 and (lvl.light_at(position) > 0.25 or dist() < 50.0):
				Art.text(glow_node, Vector2(0, -12), "CONTRACTOR", 6, Color(1.0, 0.72, 0.72, 0.75), 1, false)
		"contractor":
			if dist() < 200.0 and (lvl.light_at(position) > 0.25 or dist() < 50.0):
				Art.text(glow_node, Vector2(0, -12), "CONTRACTOR", 6, Color(1, 1, 1, 0.8), 1, false)
		"flicker":
			if in_beam():
				for i in 4:
					glow_node.draw_line(Vector2(randf_range(-8, 8), randf_range(-8, 8)), Vector2(randf_range(-8, 8), randf_range(-8, 8)), Color(1, 1, 1, 0.5), 1.0)
		"monitor":
			pass
		"specimen":
			if state == "hunt":
				var fw := Vector2.from_angle(dir)
				glow_node.draw_circle(fw * 5, 1.0, Color(0.7, 1, 0.6, 0.8))
		"nightmare":
			glow_node.draw_circle(Vector2(-3, -2), 1.4, Color(0.9, 0.1, 0.1))
			glow_node.draw_circle(Vector2(3, -2), 1.4, Color(0.9, 0.1, 0.1))
		"deep_end":
			if state != "submerged":
				glow_node.draw_circle(Vector2(-7, -8), 2.5 * alpha, Color(0.6, 1, 0.9, alpha))
				glow_node.draw_circle(Vector2(7, -8), 2.5 * alpha, Color(0.6, 1, 0.9, alpha))
				glow_node.draw_circle(Vector2(0, -12), 1.8 * alpha, Color(0.6, 1, 0.9, alpha))
		"crawler":
			if state == "burst":
				glow_node.draw_circle(Vector2(-2, -1), 0.8, Color(1, 0.9, 0.2))
				glow_node.draw_circle(Vector2(2, -1), 0.8, Color(1, 0.9, 0.2))
	if filmed_progress > 0.02 and filmed_progress < 1.0:
		glow_node.draw_arc(Vector2.ZERO, 12, -PI / 2, -PI / 2 + TAU * filmed_progress, 20, Color(1, 0.25, 0.25, 0.9), 1.5)
