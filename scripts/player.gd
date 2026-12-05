extends Node2D
## You. Walking, sprinting, crouching, the flashlight, the camcorder, hiding, sitting, items.

const R := 5.0
var lvl: Node2D
var vel := Vector2.ZERO
var aim := 0.0
var flash := true
var filming := false
var film_t := 0.0                 # how long the camera has been up (boot animation)
var crouch := false
var sprinting := false
var stamina := 100.0
var hidden_in: Dictionary = {}
var seated: Dictionary = {}
var t := 0.0
var step_t := 0.0
var still_t := 0.0
var wall_push := 0.0              # crouch-leaning into a wall: noclip
var hurt_flash := 0.0
var shove_cd := 0.0
var moving := false
var last_mouse := Vector2.ZERO
var mouse_aim_t := 0.0
var prompt := ""
var target: Dictionary = {}
var target_ent: Node = null
var pills_t := 0.0
var locator_t := 0.0
var grabbed := 0.0                # stuck (Ceiling Watcher, Nightmare)
var speed_mult := 1.0
var dead := false
var no_input := false


func _ready() -> void:
	z_index = 5


func spawn_at(p: Vector2) -> void:
	position = p
	vel = Vector2.ZERO
	hidden_in = {}
	seated = {}
	grabbed = 0.0
	dead = false
	wall_push = 0.0


func flash_range() -> float:
	return [150.0, 185.0, 215.0, 250.0][G.gear("flash")]


func flash_cone() -> float:
	return [0.42, 0.46, 0.58, 0.62][G.gear("flash")]


func lens_range() -> float:
	return [120.0, 155.0, 185.0, 210.0][G.gear("lens")]


func has_light() -> bool:
	return flash and float(G.run.battery) > 0.0 and hidden_in.is_empty()


func stam_max() -> float:
	return 100.0 + 25.0 * G.gear("shoes")


func _process(delta: float) -> void:
	t += delta
	hurt_flash = maxf(0.0, hurt_flash - delta * 2.0)
	shove_cd = maxf(0.0, shove_cd - delta)
	pills_t = maxf(0.0, pills_t - delta)
	locator_t = maxf(0.0, locator_t - delta)
	queue_redraw()
	if G.mode != "play" or dead or G.play.paused():
		return
	_aim(delta)
	if no_input:
		vel = Vector2.ZERO
		return
	if not hidden_in.is_empty() or not seated.is_empty():
		vel = Vector2.ZERO
		if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("up") or Input.is_action_just_pressed("down") or Input.is_action_just_pressed("left") or Input.is_action_just_pressed("right"):
			leave_spot()
		_battery(delta)
		return
	var mv := Vector2(Input.get_axis("left", "right"), Input.get_axis("up", "down"))
	if mv.length() > 1.0:
		mv = mv.normalized()
	crouch = Input.is_action_pressed("crouch")
	var want_sprint := Input.is_action_pressed("sprint") and mv.length() > 0.1 and not crouch
	var run_lvl: bool = G.play.level_key() == "run"
	if want_sprint and stamina > 0.0:
		sprinting = true
		stamina = maxf(0.0, stamina - delta * (5.0 if run_lvl else 22.0))
	else:
		sprinting = false
		stamina = minf(stam_max(), stamina + delta * (16.0 + 4.0 * G.gear("shoes")) * (0.5 if mv.length() > 0.1 else 1.0))
	var spd := 72.0
	if sprinting:
		spd = 128.0
	elif crouch:
		spd = 38.0
	if run_lvl and not crouch:
		spd = 136.0 if sprinting else 96.0   # adrenaline
	if filming:
		spd *= 0.6
	var here: int = lvl.tile(int(floor(position.x / 16)), int(floor(position.y / 16)))
	if here == 4:
		spd *= 0.7
	elif here == 8:
		spd *= 0.45
	if grabbed > 0.0:
		grabbed -= delta
		spd = 0.0
	spd *= speed_mult
	vel = vel.lerp(mv * spd, clampf(delta * 14.0, 0.0, 1.0))
	moving = vel.length() > 8.0
	var before := position
	_move(vel * delta)
	# crouch against a wall long enough and you noclip through
	if crouch and mv.length() > 0.5 and position.distance_to(before) < 0.15 and G.play.can_noclip():
		wall_push += delta
		if wall_push > 2.6:
			wall_push = 0.0
			G.play.noclip("wall")
			return
	else:
		wall_push = maxf(0.0, wall_push - delta * 2.0)
	if moving:
		still_t = 0.0
		step_t -= delta * (vel.length() / 70.0)
		if step_t <= 0.0:
			step_t = 0.42
			var wet := here == 4 or here == 8
			Sfx.play_at("splash" if wet else "step", position, 1.0, 0.25 if crouch else (0.9 if sprinting else 0.5))
			if sprinting:
				G.play.noise(position, 150.0)
			elif wet and not crouch:
				G.play.noise(position, 110.0)
			elif not crouch:
				G.play.noise(position, 45.0)
	else:
		still_t += delta
	# falling through a hole
	if here == 5:
		G.play.fall()
		return
	# controls
	if Input.is_action_just_pressed("light"):
		toggle_light()
	filming = Input.is_action_pressed("film") or G.play.touch_film
	if filming:
		film_t += delta
	else:
		film_t = 0.0
	if Input.is_action_just_pressed("shove"):
		shove()
	for i in 8:
		if Input.is_action_just_pressed("item%d" % (i + 1)):
			G.play.use_item(i)
	_battery(delta)
	_find_target()
	if Input.is_action_just_pressed("interact"):
		interact()


func toggle_light() -> void:
	flash = not flash
	Sfx.play("click")
	if flash:
		G.run.flash_used = true


func _battery(delta: float) -> void:
	var drain := 0.0
	if has_light():
		drain += 0.62
	if filming:
		drain += 0.35
	drain /= (1.0 + 0.3 * G.gear("cell"))
	G.run.battery = maxf(0.0, float(G.run.battery) - drain * delta)


func _aim(delta: float) -> void:
	var mp := get_global_mouse_position()
	var vp_mouse := get_viewport().get_mouse_position()
	if vp_mouse.distance_to(last_mouse) > 1.5:
		mouse_aim_t = 3.0
		last_mouse = vp_mouse
	mouse_aim_t -= delta
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	var mode := int(G.settings.get("aim", 0))
	if stick.length() > 0.35:
		aim = lerp_angle(aim, stick.angle(), clampf(delta * 14.0, 0.0, 1.0))
	elif (mode == 1 or (mode == 0 and mouse_aim_t > 0.0)) and not G.ui.touch_on():
		aim = (mp - position).angle()
	elif vel.length() > 10.0:
		aim = lerp_angle(aim, vel.angle(), clampf(delta * 10.0, 0.0, 1.0))


func _move(d: Vector2) -> void:
	if d.x != 0.0:
		position.x += d.x
		if _hits():
			position.x -= d.x
			_bump(Vector2(signf(d.x), 0))
	if d.y != 0.0:
		position.y += d.y
		if _hits():
			position.y -= d.y
			_bump(Vector2(0, signf(d.y)))


func _hits() -> bool:
	for c in [Vector2(-R, -R + 2), Vector2(R, -R + 2), Vector2(-R, R), Vector2(R, R)]:
		if lvl.solid_px(position + c):
			return true
	return false


func _bump(dir: Vector2) -> void:
	if not sprinting:
		return
	var tl: Vector2i = lvl.tile_of(position + dir * (R + 3))
	var p = lvl.prop_at.get(tl.y * lvl.w + tl.x)
	if p != null and p.k == "car" and p.get("alarm", false):
		p.alarm = false
		G.play.car_alarm(lvl.center(tl))


func _find_target() -> void:
	prompt = ""
	target = {}
	target_ent = null
	var best := 22.0
	var ptile: Vector2i = lvl.tile_of(position)
	for o in lvl.L.objs:
		var op := Vector2(int(o.x) * 16 + 8, int(o.y) * 16 + 8)
		var d := op.distance_to(position)
		var wall_obj: bool = ["exit", "phone", "fake_door", "the_door", "front_door"].has(str(o.k))
		if wall_obj:
			# doors sit in walls: stand in front of them (below)
			if o.get("side", false):
				d = op.distance_to(position) - 6
			else:
				d = (op + Vector2(0, 12)).distance_to(position)
				if str(o.k) == "the_door":
					d = (op + Vector2(8, 16)).distance_to(position)
		if d < best and _usable(o):
			best = d
			target = o
	for e in G.play.ents:
		if is_instance_valid(e) and e.talkable() and e.position.distance_to(position) < 24.0:
			target_ent = e
			target = {}
			prompt = e.talk_prompt()
			return
	if not target.is_empty():
		prompt = _prompt_for(target)
	if ptile == Vector2i(-99, -99):
		pass


func _usable(o: Dictionary) -> bool:
	match str(o.k):
		"crate", "cabinet":
			return not o.get("open", false)
		"exit":
			return not o.get("hidden", false)
		"item", "tape", "blackbox", "phone", "chair", "hide", "fake_door", "drain", "the_door", "front_door":
			return true
		"pump":
			return not o.on
	return false


func _prompt_for(o: Dictionary) -> String:
	match str(o.k):
		"crate": return "Open crate"
		"cabinet": return "Search filing cabinet"
		"exit": return "Go through the Exit Door"
		"item": return "Pick up " + (G.ITEMS[o.id].name if G.ITEMS.has(o.id) else ("salvage" if o.id == "salvage" else str(o.id)))
		"tape": return "Pick up VHS tape"
		"blackbox": return "Recover the black box"
		"phone": return "Answer the phone (call extraction)" if not o.get("ringing", false) else "Extraction is coming... survive!"
		"chair": return "Sit down (calms you)"
		"hide": return "Hide in the " + str(o.style) if o.style != "desk" else "Hide under the desk"
		"fake_door": return "Open the door"
		"drain": return "Go down the drain"
		"the_door": return "THE DOOR"
		"pump": return "Turn on the pump"
		"front_door": return "Front door"
	return ""


func interact() -> void:
	if target_ent != null and is_instance_valid(target_ent):
		target_ent.talk()
		return
	if target.is_empty():
		return
	G.play.use_obj(target)


func hide_in(o: Dictionary) -> void:
	hidden_in = o
	position = Vector2(int(o.x) * 16 + 8, int(o.y) * 16 + 8)
	Sfx.play("door", 1.4, 0.6)


func sit(o: Dictionary) -> void:
	seated = o
	position = Vector2(int(o.x) * 16 + 8, int(o.y) * 16 + 8)
	Sfx.play("sit")


func leave_spot() -> void:
	if not hidden_in.is_empty():
		var o := hidden_in
		hidden_in = {}
		Sfx.play("door", 1.4, 0.6)
		# step out to a free tile
		for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(1, 1), Vector2i(-1, 1)]:
			var q: Vector2i = Vector2i(int(o.x), int(o.y)) + d
			if not lvl.solid_px(lvl.center(q)):
				position = lvl.center(q)
				break
	seated = {}


func shove() -> void:
	if shove_cd > 0.0 or stamina < 15.0:
		return
	shove_cd = 0.7
	stamina -= 15.0
	Sfx.play("shove")
	G.play.noise(position, 90.0)
	var fw := Vector2.from_angle(aim)
	for e in G.play.ents:
		if not is_instance_valid(e):
			continue
		var d: Vector2 = e.position - position
		if d.length() < 30.0 and (d.length() < 10.0 or fw.dot(d.normalized()) > 0.2):
			e.shoved(d.normalized() if d.length() > 0.1 else fw)


func is_hidden() -> bool:
	return not hidden_in.is_empty()


func _draw() -> void:
	if not hidden_in.is_empty():
		return
	var jacket := Color("d0901c")
	if hurt_flash > 0.0:
		jacket = jacket.lerp(Color.RED, hurt_flash)
	Art.person(self, Vector2.ZERO, aim, jacket, t, moving, true, crouch or not seated.is_empty())
	if filming:
		var fw := Vector2.from_angle(aim)
		draw_rect(Rect2(fw * 6 - Vector2(3, 3), Vector2(6, 6)), Color("1a1a1a"))
		draw_circle(fw * 9, 1.5, Color(1, 0.2, 0.2) if fmod(t, 1.0) < 0.5 else Color(0.3, 0.05, 0.05))
	if wall_push > 0.3:
		var a := wall_push / 2.6
		for i in 5:
			var o := Vector2(randf_range(-7, 7), randf_range(-7, 7)) * a
			draw_circle(o, 1.0 + a * 2, Color(0.6, 0.4, 1.0, 0.4 * a))
