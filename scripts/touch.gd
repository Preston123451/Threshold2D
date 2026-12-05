extends Node2D
## Phone/tablet controls in game: a floating joystick on the left half of the screen and the
## buttons that ui.gd draws (USE, LIGHT, CAM, SHOVE, RUN, SNEAK, pause, map, item slots).

var fingers := {}         # index -> {kind, acts, start}
var held := {}            # action -> count
var pad_vec := Vector2.ZERO
var pad_origin := Vector2(80, 280)
var pad_active := false
var _release_next: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func pad_center() -> Vector2:
	return pad_origin if pad_active else Vector2(80, 280)


func active() -> bool:
	return G.ui != null and G.ui.touch_on() and G.mode == "play" and not G.ui.blocking()


func _input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		if ev.pressed:
			if active():
				_press(ev.index, ev.position)
		else:
			_release(ev.index)
	elif ev is InputEventScreenDrag:
		if fingers.has(ev.index) and fingers[ev.index].kind == "pad":
			_set_pad(ev.index, ev.position)


func _press(i: int, p: Vector2) -> void:
	var b: Dictionary = G.ui.touch_buttons
	for k in b:
		var r: Rect2 = b[k]
		if not r.grow(4).has_point(p):
			continue
		get_viewport().set_input_as_handled()
		match k:
			"use":
				fingers[i] = {"kind": "btn", "acts": ["interact"], "name": "use"}
				_tap("interact")
				G.ui.held_buttons["use"] = i
			"light":
				G.play.player.toggle_light()
			"cam":
				fingers[i] = {"kind": "btn", "acts": [], "name": "cam"}
				G.play.touch_film = true
				G.ui.held_buttons["cam"] = i
			"shove":
				_tap("shove")
			"run":
				fingers[i] = {"kind": "btn", "acts": ["sprint"], "name": "run"}
				_hold("sprint", 1)
				G.ui.held_buttons["run"] = i
			"crouch":
				if int(held.get("crouch", 0)) > 0:
					_hold("crouch", -1)
				else:
					_hold("crouch", 1)
			"pause":
				G.ui.open_pause()
			"map":
				G.ui.stack = []
				G.ui.go("pause_map", false)
			"slots":
				var slot := int((p.x - r.position.x) / 26.0)
				G.play.use_item(slot)
		return
	if p.x < 320:
		pad_origin = p
		pad_active = true
		fingers[i] = {"kind": "pad", "acts": []}
		_set_pad(i, p)
		get_viewport().set_input_as_handled()


func _tap(a: String) -> void:
	Input.action_press(a)
	_release_next.append([a, 2])


func _set_pad(i: int, p: Vector2) -> void:
	var v := p - pad_origin
	if v.length() > 46.0:
		pad_origin += v.normalized() * (v.length() - 46.0)
		v = p - pad_origin
	var acts := []
	if v.length() > 10.0:
		var n := v.normalized()
		if n.x > 0.38:
			acts.append("right")
		elif n.x < -0.38:
			acts.append("left")
		if n.y > 0.38:
			acts.append("down")
		elif n.y < -0.38:
			acts.append("up")
	pad_vec = v.limit_length(40.0)
	var old: Array = fingers[i].acts
	for a in old:
		if not acts.has(a):
			_hold(a, -1)
	for a in acts:
		if not old.has(a):
			_hold(a, 1)
	fingers[i].acts = acts
	# analog strength: walk slowly with a small push
	for a in ["left", "right", "up", "down"]:
		if acts.has(a):
			Input.action_press(a, clampf(v.length() / 40.0, 0.3, 1.0))


func _release(i: int) -> void:
	if not fingers.has(i):
		return
	var f: Dictionary = fingers[i]
	for a in f.acts:
		_hold(a, -1)
	if f.kind == "pad":
		pad_vec = Vector2.ZERO
		pad_active = false
	if f.get("name", "") == "cam" and G.play:
		G.play.touch_film = false
	if f.has("name"):
		G.ui.held_buttons.erase(f.name)
	fingers.erase(i)


func _hold(a: String, d: int) -> void:
	held[a] = maxi(0, int(held.get(a, 0)) + d)
	if held[a] > 0:
		Input.action_press(a)
	else:
		Input.action_release(a)


func release_all() -> void:
	for i in fingers.keys():
		_release(i)
	if int(held.get("crouch", 0)) > 0:
		held["crouch"] = 0
		Input.action_release("crouch")


func _process(_d: float) -> void:
	for r in _release_next.duplicate():
		r[1] -= 1
		if r[1] <= 0:
			if int(held.get(r[0], 0)) == 0:
				Input.action_release(r[0])
			_release_next.erase(r)
	if not active() and (not fingers.is_empty() or int(held.get("crouch", 0)) > 0):
		release_all()
		if G.play:
			G.play.touch_film = false
		G.ui.held_buttons.clear()
