extends Node2D
## All screens and the HUD: title, HQ (contracts, terminal, gear, pack, tapes, archive, records),
## settings, pause, map, trade, notes, debrief, endings, and the bodycam overlay in game.

const W := 640.0
const H := 360.0
const YEL := Color("e8d77a")
const DIM := Color("8a8270")
const RED := Color("ff4a4a")

var screen := "title"
var rows: Array = []
var sel := 0
var scroll := 0
var stack: Array = []            # screens to go back to
var toasts: Array = []
var t := 0.0
var fade_a := 0.0
var glitch_t := 0.0
var note_text := ""
var tape_i := 0
var tape_t := 0.0
var trade_ent: Node = null
var debrief: Dictionary = {}
var debrief_t := 0.0
var ending_kind := ""
var ending_t := 0.0
var touch_seen := false
var boot_t := 0.0
var boot_cb: Callable
var title_t := 0.0
var hover_row := -1
var list_r := Rect2(24, 64, 300, 270)
var row_h := 17.0
var touch_buttons := {}          # name -> Rect2
var held_buttons := {}           # name -> finger
var menu_title := ""
var menu_sub := ""
var confirm_t := 0.0


func _ready() -> void:
	G.ui = self
	process_mode = Node.PROCESS_MODE_ALWAYS


func blocking() -> bool:
	return screen != "" and screen != "hud"


func touch_on() -> bool:
	var s := int(G.settings.get("touch", 0))
	if s == 2:
		return false
	return s == 1 or touch_seen or G.is_mobile_device()


func toast(s: String, c: Color = Color.WHITE) -> void:
	toasts.append({"s": s, "c": c, "t": 4.0})
	if toasts.size() > 4:
		toasts.pop_front()


func fade_out(d: float) -> void:
	var tw := create_tween()
	tw.tween_property(self, "fade_a", 1.0, d)
	await tw.finished


func fade_in(d: float) -> void:
	var tw := create_tween()
	tw.tween_property(self, "fade_a", 0.0, d)


func flash_glitch() -> void:
	glitch_t = 0.5


# ================================================================== screen switching
func go(s: String, push: bool = true) -> void:
	if push and screen != s and screen != "" and screen != "hud":
		stack.append(screen)
	screen = s
	sel = 0
	scroll = 0
	_build()


func back() -> void:
	Sfx.play("click", 0.8)
	if screen == "pause_settings" or screen == "pause_map" or screen == "pause_controls":
		go("pause", false)
		return
	if stack.is_empty():
		if G.mode == "play":
			close()
		return
	go(stack.pop_back(), false)


var closed_frame := -1
var _stick_last := 0


func close() -> void:
	closed_frame = Engine.get_process_frames()
	screen = "hud"
	stack = []
	rows = []


func _row(label: String, value: String, desc: String, f: Callable, on: bool = true, extra: Dictionary = {}) -> void:
	var r := {"t": label, "v": value, "d": desc, "f": f, "on": on}
	for k in extra:
		r[k] = extra[k]
	rows.append(r)


func _build() -> void:
	rows = []
	menu_title = ""
	menu_sub = ""
	list_r = Rect2(24, 70, 300, 262)
	match screen:
		"title": _b_title()
		"hq": _b_hq()
		"deploy": _b_deploy()
		"contracts": _b_contracts()
		"shop": _b_shop()
		"gear": _b_gear()
		"pack": _b_pack()
		"tapes": _b_tapes()
		"archive": _b_archive()
		"records": _b_records()
		"settings", "pause_settings": _b_settings()
		"pause": _b_pause()
		"trade": _b_trade()
		"ending": _b_ending()
		"confirm_new": _b_confirm_new()
	sel = clampi(sel, 0, maxi(0, rows.size() - 1))


func _b_title() -> void:
	list_r = Rect2(W / 2 - 110, 200, 220, 140)
	if G.has_save():
		_row("Continue", "", "", func(): G.main.continue_game())
		_row("New Career", "", "", func(): go("confirm_new"))
	else:
		_row("Start", "", "", func(): G.main.new_game())
	_row("Settings", "", "", func(): go("settings"))
	if not OS.has_feature("web"):
		_row("Quit", "", "", func(): get_tree().quit())


func _b_confirm_new() -> void:
	list_r = Rect2(W / 2 - 140, 200, 280, 80)
	menu_title = "Start over? Your old career will be replaced."
	_row("Yes, new career", "", "", func(): G.main.new_game())
	_row("No, go back", "", "", func(): back())


func _b_hq() -> void:
	menu_title = "TRC FIELD OFFICE"
	if not G.run.is_empty() and G.run.get("mode", "") != "home":
		_row("RESUME DEPLOYMENT", "Level " + str(G.lv(int(G.run.level)).num), "You're still out there. Pick up where you left off (start of the level).", func(): G.main.resume_run())
		_row("Abandon deployment", "", "Give up on it. Your pack is lost and you get only 30% of the pay.", func():
			var res := G.finish_run("dead")
			G.main.show_debrief(res))
	else:
		_row("DEPLOY", "", "Get inserted into the Backrooms. Pick a mode, then go.", func(): go("deploy"))
	_row("Contracts", "1 active" if not (G.data.contract as Dictionary).is_empty() else "none", "Take one job per deployment for bonus chits and XP.", func(): go("contracts"))
	_row("Supply Terminal", "", "Spend chits on supplies. They go to your storage.", func(): go("shop"))
	_row("Gear Locker", "", "Permanent upgrades: flashlight, battery, camcorder, shoes, vest, backpack, nerves.", func(): go("gear"))
	_row("Pack", "%d/%d" % [(G.data.loadout as Array).size(), G.pack_slots()], "Choose what you carry in. What's in your pack is lost if you die.", func(): go("pack"))
	_row("VHS Tapes", "%d/12" % G.tapes_found(), "Tapes you've recovered. Find all 12 to learn what TRC really wants.", func(): go("tapes"))
	_row("Entity Archive", "%d/%d" % [G.filmed_kinds(), G.filmable_count()], "Everything you've caught on camera, with tips.", func(): go("archive"))
	_row("Records", "", "Your stats and commendations.", func(): go("records"))
	_row("Settings", "", "", func(): go("settings"))
	_row("Main Menu", "", "Your career is saved.", func():
		G.save_game()
		G.main.to_title())


func _b_deploy() -> void:
	menu_title = "DEPLOYMENT"
	var c: Dictionary = G.data.contract
	_row("Career deployment", "Level 0", "Start at Level 0 and go as deep as you dare. Extract at a ringing phone, or die and lose your pack.\nContract: " + (str(c.text) if not c.is_empty() else "none (take one at Contracts)"), func(): G.main.deploy("career"))
	var night_ok := int(G.data.stats.deepest) >= G.L_POOL or int(G.data.stats.escapes) > 0
	_row("Night Shift", "best %d" % int(G.data.stats.night_best) if night_ok else "LOCKED",
		"Endless random levels that get harder. How deep can you go?" if night_ok else "Reach the Poolrooms to unlock.", func(): G.main.deploy("night"), night_ok)
	var daily_ok := int(G.data.stats.extractions) > 0
	var today_best := int(G.data.daily.get("best", 0)) if str(G.data.daily.get("date", "")) == G.today() else 0
	_row("Daily Deployment", ("today %d" % today_best) if daily_ok else "LOCKED",
		"Everyone gets the same levels today. Go deep." if daily_ok else "Extract once to unlock.", func(): G.main.deploy("daily"), daily_ok)
	_row("Back", "", "", func(): back())


func _b_contracts() -> void:
	menu_title = "CONTRACTS"
	if (G.data.offers as Array).is_empty():
		G.make_offers()
	var cur: Dictionary = G.data.contract
	menu_sub = "Active: " + (str(cur.text) if not cur.is_empty() else "none")
	var b := G.bulletin()
	var bulletin_done := str(G.data.get("bulletin_day", "")) == G.today()
	_row("TRC BULLETIN: " + str(b.text), "%dc" % int(b.chits) if not bulletin_done else "DONE", "Today's bulletin pays double. One per day.", func():
		if bulletin_done:
			Sfx.play("error")
			return
		G.data.contract = b
		G.data.bulletin_day = G.today()
		Sfx.play("buy")
		toast("Contract accepted.", YEL)
		_build(), not bulletin_done)
	for c in G.data.offers:
		var cc: Dictionary = c
		_row(str(cc.text), "%dc %dxp" % [int(cc.chits), int(cc.xp)], "Accept this contract. It counts on your next deployment.", func():
			G.data.contract = cc
			G.data.offers.erase(cc)
			Sfx.play("buy")
			toast("Contract accepted.", YEL)
			_build())
	_row("New offers", "10c", "Ask the office for different contracts.", func():
		if int(G.data.chits) < 10:
			Sfx.play("error")
			return
		G.add_chits(-10)
		G.make_offers()
		_build())
	_row("Back", "", "", func(): back())


func _b_shop() -> void:
	menu_title = "SUPPLY TERMINAL"
	menu_sub = "Bought supplies go to storage. Pack them before you deploy."
	for id in G.SHOP_ORDER:
		var it: Dictionary = G.ITEMS[id]
		var ok := G.rank() >= int(it.rank)
		var iid: String = id
		_row(str(it.name), ("%dc" % int(it.price)) if ok else "RANK: " + G.rank_name(int(it.rank)),
			"%s\nIn storage: %d" % [it.desc, G.store_count(id)], func():
				if int(G.data.chits) < int(G.ITEMS[iid].price):
					Sfx.play("error")
					toast("Not enough chits.", RED)
					return
				G.add_chits(-int(G.ITEMS[iid].price))
				G.add_store(iid, 1)
				if iid == "dreamcatcher":
					G.data.dreamcatcher = true
				Sfx.play("buy")
				G.save_game()
				_build(), ok, {"icon": id})
	_row("Back", "", "", func(): back())


func _b_gear() -> void:
	menu_title = "GEAR LOCKER"
	for k in G.GEAR_ORDER:
		var gd: Dictionary = G.GEAR[k]
		var tier := G.gear(k)
		var kk: String = k
		var maxed := tier >= 3
		var need := int(gd.rank[tier]) if not maxed else 0
		var ok := not maxed and G.rank() >= need
		var val := "MAX" if maxed else ("%dc" % int(gd.cost[tier]) if ok else "RANK: " + G.rank_name(need))
		_row("%s: %s" % [gd.name, gd.tiers[tier]], val, "%s\nNext: %s" % [gd.desc, gd.tiers[tier + 1] if not maxed else "-"], func():
			var cost := int(G.GEAR[kk].cost[G.gear(kk)])
			if int(G.data.chits) < cost:
				Sfx.play("error")
				toast("Not enough chits.", RED)
				return
			G.add_chits(-cost)
			G.data.gear[kk] = G.gear(kk) + 1
			Sfx.play("fanfare")
			G.save_game()
			_build(), ok)
	_row("Back", "", "", func(): back())


func _b_pack() -> void:
	menu_title = "PACK  %d/%d slots" % [(G.data.loadout as Array).size(), G.pack_slots()]
	menu_sub = "ENTER/tap = pack one.  LEFT = take one out."
	for id in G.SHOP_ORDER:
		if id == "dreamcatcher":
			continue
		var packed := 0
		for e in G.data.loadout:
			if e.id == id:
				packed += int(e.n)
		if G.store_count(id) == 0 and packed == 0:
			continue
		var iid: String = id
		_row(str(G.ITEMS[id].name), "packed %d / stored %d" % [packed, G.store_count(id)], str(G.ITEMS[id].desc), func(): _pack_add(iid), true, {"icon": id, "left": func(): _pack_remove(iid)})
	_row("Unpack everything", "", "", func():
		for e in G.data.loadout:
			G.add_store(str(e.id), int(e.n))
		G.data.loadout = []
		_build())
	_row("Back", "", "", func(): back())


func _pack_add(id: String) -> void:
	if G.store_count(id) <= 0:
		Sfx.play("error")
		return
	var lo: Array = G.data.loadout
	for e in lo:
		if e.id == id and int(e.n) < int(G.ITEMS[id].stack):
			e.n = int(e.n) + 1
			G.add_store(id, -1)
			Sfx.play("click")
			_build()
			return
	if lo.size() >= G.pack_slots():
		Sfx.play("error")
		toast("Pack is full.", RED)
		return
	lo.append({"id": id, "n": 1})
	G.add_store(id, -1)
	Sfx.play("click")
	_build()


func _pack_remove(id: String) -> void:
	var lo: Array = G.data.loadout
	for i in range(lo.size() - 1, -1, -1):
		if lo[i].id == id:
			lo[i].n = int(lo[i].n) - 1
			G.add_store(id, 1)
			if int(lo[i].n) <= 0:
				lo.remove_at(i)
			Sfx.play("click", 0.8)
			_build()
			return


func _b_tapes() -> void:
	menu_title = "VHS TAPES  %d/12" % G.tapes_found()
	for i in G.TAPES.size():
		var have := (G.data.tapes as Array).has(i)
		var ii: int = i
		var where := "Level " + (str(G.LEVELS[i].num) if i <= 9 else ("?" if i == 10 else "!"))
		_row(("TAPE %02d: " % (i + 1)) + (str(G.TAPES[i][0]) if have else "??????"), "" if have else where, "Press ENTER to play." if have else "Not found yet. It's somewhere on " + where + ".", func():
			if have:
				tape_i = ii
				tape_t = 0.0
				Sfx.play("tape")
				go("tape_view"), have)
	_row("Back", "", "", func(): back())


func _b_archive() -> void:
	menu_title = "ENTITY ARCHIVE  %d/%d" % [G.filmed_kinds(), G.filmable_count()]
	for k in G.ENTS:
		if k == "contractor" or k == "nightmare":
			continue
		var n := int(G.data.filmed.get(k, 0))
		var e: Dictionary = G.ENTS[k]
		_row(str(e.name) if n > 0 else "??????", ("filmed x%d" % n) if n > 0 else "", ("%s\n\nTIP: %s\nFootage pays %dc." % [e.info, e.tip, int(e.pay)]) if n > 0 else "Not on tape yet.", func(): pass, true, {"ent": k if n > 0 else ""})
	_row("Back", "", "", func(): back())


func _b_records() -> void:
	menu_title = "RECORDS"
	var s: Dictionary = G.data.stats
	var lines := [
		["Rank", G.rank_name()], ["XP", str(int(G.data.xp))], ["Chits earned", str(int(s.earned))],
		["Deployments", str(int(s.deploys))], ["Extractions", str(int(s.extractions))], ["Deaths", str(int(s.deaths))],
		["Deepest level", str(G.LEVELS[int(s.deepest)].name)], ["Escapes through the Door", str(int(s.escapes))],
		["Nightmares survived", str(int(s.nightmares))], ["Contractors rescued", str(int(s.rescues))],
		["Night Shift best", str(int(s.night_best))], ["Time in the Backrooms", "%d min" % int(float(s.time) / 60.0)],
	]
	for l in lines:
		_row(str(l[0]), str(l[1]), "", func(): pass)
	_row("--- COMMENDATIONS %d/%d ---" % [(G.data.ach as Dictionary).size(), G.ACH.size()], "", "", func(): pass)
	for k in G.ACH:
		var got := (G.data.ach as Dictionary).has(k)
		_row(("★ " if got else "  ") + str(G.ACH[k][0]), "" if got else "locked", str(G.ACH[k][1]), func(): pass)
	_row("Back", "", "", func(): back())


func _cycle(key: String, opts: Array, dirn: int) -> void:
	var cur = G.settings.get(key)
	var i := opts.find(cur)
	if i < 0:
		for j in opts.size():
			if typeof(opts[j]) == TYPE_FLOAT and typeof(cur) in [TYPE_FLOAT, TYPE_INT] and absf(float(opts[j]) - float(cur)) < 0.01:
				i = j
	i = (maxi(i, 0) + dirn + opts.size()) % opts.size()
	G.settings[key] = opts[i]
	G.save_settings()
	Sfx.play("click")
	_build()


func _b_settings() -> void:
	menu_title = "SETTINGS"
	var s := G.settings
	var vols := [0.0, 0.1, 0.2, 0.3, 0.4, 0.5, 0.6, 0.7, 0.8, 0.9, 1.0]
	for pair in [["master", "Master volume"], ["music", "Music"], ["sfx", "Sound effects"]]:
		var key: String = pair[0]
		_row(pair[1], "%d%%" % int(float(s[key]) * 100), "LEFT/RIGHT to change.", func(): _cycle(key, vols, 1), true, {"left": func(): _cycle(key, vols, -1)})
	_row("Difficulty", ["Easy", "Normal", "Hardcore"][int(s.difficulty)], "Easy: less damage, slower sanity drain, fewer entities. Hardcore: more of everything.", func(): _cycle("difficulty", [0, 1, 2], 1), true, {"left": func(): _cycle("difficulty", [0, 1, 2], -1)})
	if not OS.has_feature("web"):
		_row("Fullscreen", "On" if s.fullscreen else "Off", "", func(): _cycle("fullscreen", [false, true], 1))
	_row("Bodycam overlay", "On" if s.bodycam else "Off", "REC dot, timestamp, battery readout.", func(): _cycle("bodycam", [true, false], 1))
	_row("Camera filter", "On" if s.filter else "Off", "Scanlines, tracking glitches, vignette.", func(): _cycle("filter", [true, false], 1))
	_row("Camera static", "On" if s.static else "Off", "Static that grows near threats.", func(): _cycle("static", [true, false], 1))
	_row("Camera shake", str(s.shake), "Handheld shake. 0 = off.", func(): _cycle("shake", [0.0, 0.5, 1.0, 2.0, 3.0], 1), true, {"left": func(): _cycle("shake", [0.0, 0.5, 1.0, 2.0, 3.0], -1)})
	_row("Jumpscares", "On" if s.jumpscares else "Off", "Full-screen jumpscare images (sounds still play).", func(): _cycle("jumpscares", [true, false], 1))
	_row("Minimap", "On" if s.get("minimap", true) else "Off", "A small map in the corner while you play.", func(): _cycle("minimap", [true, false], 1))
	_row("Aim", ["Auto", "Mouse", "Movement"][int(s.aim)], "Auto: the mouse aims when you move it; otherwise you aim where you walk.", func(): _cycle("aim", [0, 1, 2], 1))
	_row("Touch controls", ["Auto", "On", "Off"][int(s.touch)], "On-screen buttons for phones and tablets.", func(): _cycle("touch", [0, 1, 2], 1))
	_row("Mobile mode", ["Auto", "On", "Off"][int(s.mobile)], "Closer camera and bigger buttons.", func(): _cycle("mobile", [0, 1, 2], 1))
	_row("Back", "", "", func(): back())


func _b_pause() -> void:
	list_r = Rect2(W / 2 - 120, 90, 240, 200)
	menu_title = "PAUSED"
	_row("Resume", "", "", func(): close())
	_row("Map", "", "", func(): go("pause_map"))
	_row("Controls", "", "", func(): go("pause_controls"))
	_row("Take a photo", "F12", "Saves a bodycam still (with the overlay burned in).", func():
		close()
		take_photo())
	_row("Settings", "", "", func(): go("pause_settings"))
	if G.run.get("mode", "") != "home":
		_row("Save & quit to title", "", "Your deployment is saved at the start of this level.", func():
			G.save_game()
			G.main.to_title())
		_row("Abandon deployment", "", "Your pack is lost and you get 30% pay.", func():
			var res := G.finish_run("dead")
			G.main.show_debrief(res))
	else:
		_row("Quit to title", "", "", func(): G.main.to_title())


func _b_trade() -> void:
	menu_title = "WANDERER"
	menu_sub = "\"Chits work. Don't ask how.\"   You have %dc" % int(G.data.chits)
	list_r = Rect2(W / 2 - 150, 80, 300, 220)
	for id in ["almond", "battery", "medkit", "flare", "pills", "noise", "locator"]:
		var price := int(G.ITEMS[id].price * 1.5)
		var iid: String = id
		_row(str(G.ITEMS[id].name), "%dc" % price, str(G.ITEMS[id].desc), func():
			if int(G.data.chits) < price:
				Sfx.play("error")
				toast("Not enough chits.", RED)
				return
			if G.play._gain(iid):
				G.add_chits(-price)
				Sfx.play("buy")
			_build(), true, {"icon": id})
	_row("Leave", "", "", func(): close())


func _b_ending() -> void:
	list_r = Rect2(W / 2 - 150, 230, 300, 60)
	_row("Walk through the Door", "", "", func():
		ending_kind = "escape"
		ending_t = 0.0
		Sfx.play("door_open")
		go("ending_text", false))
	_row("Film the Door for TRC", "", "", func():
		ending_kind = "film"
		ending_t = 0.0
		Sfx.play("rec")
		go("ending_text", false))


var photo_flash := 0.0


func take_photo() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var name := "threshold_%s.png" % stamp
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(img.save_png_to_buffer(), name, "image/png")
		toast("Photo saved to your downloads.", YEL)
	else:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://photos"))
		var path := "user://photos/" + name
		img.save_png(path)
		toast("Photo saved: " + ProjectSettings.globalize_path(path), YEL)
	photo_flash = 0.25
	Sfx.play("shutter")
	G.award("photo")


func open_trade(e: Node) -> void:
	trade_ent = e
	go("trade")


func show_note(s: String) -> void:
	note_text = s
	Sfx.play("door", 2.4, 0.4)
	go("note")


func open_ending() -> void:
	go("ending")


func open_pause() -> void:
	if screen == "hud" and G.mode == "play":
		Sfx.play("click")
		stack = []
		go("pause", false)


func show_debrief(res: Dictionary) -> void:
	debrief = res
	debrief_t = 0.0
	stack = []
	go("debrief", false)


func boot(cb: Callable, long: bool) -> void:
	boot_cb = cb
	boot_t = 0.0 if long else 2.0
	stack = []
	go("boot", false)


# ================================================================== input
func _input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch or ev is InputEventScreenDrag:
		touch_seen = true
	if screen == "hud" or screen == "":
		if ev.is_action_pressed("pause") or (ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_ESCAPE):
			open_pause()
			get_viewport().set_input_as_handled()
		elif ev.is_action_pressed("photo") and G.mode == "play":
			take_photo()
		elif ev.is_action_pressed("map") and G.mode == "play":
			stack = []
			go("pause_map", false)
		return
	if screen == "boot":
		if ev.is_action_pressed("accept") or (ev is InputEventMouseButton and ev.pressed):
			boot_t = maxf(boot_t, 3.2)
		return
	if screen in ["note", "tape_view", "pause_map", "pause_controls", "debrief", "ending_text"]:
		var go_on: bool = ev.is_action_pressed("accept") or ev.is_action_pressed("back") or ev.is_action_pressed("map") or (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed)
		if go_on:
			get_viewport().set_input_as_handled()
			_dismiss()
		return
	if ev is InputEventJoypadMotion:
		# sticks send a stream of events: only step once per push, with a slow repeat
		var now := Time.get_ticks_msec()
		if absf(ev.axis_value) < 0.5:
			_stick_last = 0
			return
		if now - _stick_last < 220:
			return
		_stick_last = now
	if ev.is_action_pressed("up", true):
		_move_sel(-1)
	elif ev.is_action_pressed("down", true):
		_move_sel(1)
	elif ev.is_action_pressed("left", true):
		if sel < rows.size() and rows[sel].has("left"):
			rows[sel].left.call()
	elif ev.is_action_pressed("right", true):
		if sel < rows.size() and rows[sel].has("left"):
			_activate(sel)
	elif ev.is_action_pressed("accept"):
		_activate(sel)
	elif ev.is_action_pressed("back") or ev.is_action_pressed("pause"):
		if screen == "title":
			return
		if screen == "ending":
			return
		if screen == "pause" or screen == "trade":
			close()
			return
		back()
	elif ev is InputEventMouseMotion:
		var i := _row_at(ev.position)
		if i >= 0 and i != sel:
			sel = i
	elif ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			scroll = maxi(0, scroll - 1)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			scroll = mini(maxi(0, rows.size() - _visible_rows()), scroll + 1)
		elif ev.button_index == MOUSE_BUTTON_LEFT:
			var i := _row_at(ev.position)
			if i >= 0:
				sel = i
				_activate(i)
		elif ev.button_index == MOUSE_BUTTON_RIGHT:
			if screen != "title":
				back()
	elif ev is InputEventScreenTouch and ev.pressed:
		var i := _row_at(ev.position)
		if i >= 0:
			sel = i
			_activate(i)
		elif ev.position.x > W - 60 and ev.position.y < 40 and screen != "title":
			back()


func _dismiss() -> void:
	match screen:
		"pause_controls":
			go("pause", false)
		"note", "pause_map":
			if screen == "pause_map" and not stack.is_empty():
				back()
			else:
				close()
		"tape_view":
			if tape_t < 1.0:
				tape_t = 99.0
				return
			back()
		"debrief":
			if debrief_t < 1.0:
				debrief_t = 9.0
				return
			G.main.after_debrief(debrief)
		"ending_text":
			if ending_t < 3.0:
				return
			G.main.finish_ending(ending_kind)


func _move_sel(d: int) -> void:
	if rows.is_empty():
		return
	sel = (sel + d + rows.size()) % rows.size()
	if sel < scroll:
		scroll = sel
	elif sel >= scroll + _visible_rows():
		scroll = sel - _visible_rows() + 1
	Sfx.play("click", 1.2, 0.5)


func _visible_rows() -> int:
	return maxi(1, int(list_r.size.y / _rh()))


func _rh() -> float:
	return 22.0 if G.mobile() else row_h


func _row_at(p: Vector2) -> int:
	if not list_r.has_point(p):
		return -1
	var i := int((p.y - list_r.position.y) / _rh()) + scroll
	return i if i >= 0 and i < rows.size() else -1


func _activate(i: int) -> void:
	if i < 0 or i >= rows.size():
		return
	var r: Dictionary = rows[i]
	if not r.on:
		Sfx.play("error")
		return
	Sfx.play("click")
	r.f.call()


func touch_use_held() -> bool:
	return held_buttons.has("use")


# ================================================================== update
func _process(delta: float) -> void:
	t += delta
	title_t += delta
	glitch_t = maxf(0.0, glitch_t - delta)
	photo_flash = maxf(0.0, photo_flash - delta)
	tape_t += delta
	debrief_t += delta
	ending_t += delta
	for ts in toasts.duplicate():
		ts.t -= delta
		if ts.t <= 0.0:
			toasts.erase(ts)
	if screen == "boot":
		boot_t += delta
		if boot_t > 3.6:
			close()
			if boot_cb.is_valid():
				boot_cb.call()
	if screen == "trade" and (trade_ent == null or not is_instance_valid(trade_ent)):
		close()
	queue_redraw()


# ================================================================== drawing
func _draw() -> void:
	if G.mode == "play" and G.play and G.play.lvl:
		_hud()
	match screen:
		"title", "confirm_new":
			_d_title()
		"hq", "deploy", "contracts", "shop", "gear", "pack", "tapes", "archive", "records", "settings":
			_d_hq_bg()
			_d_list()
			_d_info()
		"pause", "pause_settings", "trade":
			draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.7))
			if screen == "pause_settings":
				list_r = Rect2(24, 70, 300, 262)
				_d_list()
				_d_info()
			else:
				_d_list()
				if screen == "trade" and sel < rows.size():
					Art.text(self, Vector2(W / 2, 320), str(rows[sel].d), 9, DIM, 1)
		"pause_map":
			_d_map()
		"pause_controls":
			draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.85))
			_d_controls(Rect2(W / 2 - 150, 50, 300, 260), true)
		"note":
			_d_note()
		"tape_view":
			_d_tape()
		"debrief":
			_d_debrief()
		"ending":
			_d_ending_choice()
		"ending_text":
			_d_ending_text()
		"boot":
			_d_boot()
	if fade_a > 0.0:
		draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, fade_a))
	if photo_flash > 0.0:
		draw_rect(Rect2(0, 0, W, H), Color(1, 1, 1, photo_flash * 3.0))
	if glitch_t > 0.0:
		for i in 14:
			var y := randf() * H
			draw_rect(Rect2(randf_range(-40, 40), y, W, randf_range(2, 14)), Color(randf(), randf() * 0.5, randf(), 0.35))
	_d_toasts()


func _d_toasts() -> void:
	var y := 78.0 if screen == "hud" else 14.0
	for ts in toasts:
		var a := clampf(float(ts.t), 0.0, 1.0)
		var lines: Array = Art.wrap(ts.s, 440, 10)
		for line in lines:
			var tw := Art.width(line, 10) + 16
			draw_rect(Rect2(W / 2 - tw / 2, y - 11, tw, 15), Color(0, 0, 0, 0.6 * a))
			Art.text(self, Vector2(W / 2, y), line, 10, Color(ts.c.r, ts.c.g, ts.c.b, a), 1)
			y += 15
		y += 2


func _scanlines(a: float) -> void:
	for y in range(0, int(H), 3):
		draw_rect(Rect2(0, y, W, 1), Color(0, 0, 0, a))


func _d_title() -> void:
	draw_rect(Rect2(0, 0, W, H), Color("0d0b05"))
	# a hallway that goes on forever
	var vp := Vector2(W / 2, 150)
	for i in 14:
		var k := fmod(i + title_t * 0.35, 14.0) / 14.0
		var s := pow(k, 2.2)
		var rw := lerpf(18, 900, s)
		var rh := lerpf(10, 520, s)
		var c := Color("c9b45a").darkened(0.85 - s * 0.6)
		draw_rect(Rect2(vp.x - rw / 2, vp.y - rh / 2, rw, rh), c, false, maxf(1.0, s * 6.0))
		if i % 3 == 0:
			draw_rect(Rect2(vp.x - rw * 0.12, vp.y - rh / 2 + 2, rw * 0.24, maxf(1.0, s * 5.0)), Color(1, 1, 0.8, 0.25 + s * 0.5) if fmod(title_t * 3.0 + i, 9.0) > 0.3 else Color(0.2, 0.2, 0.1))
	draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.35))
	var jx := randf_range(-1.5, 1.5) if fmod(title_t, 4.0) < 0.15 else 0.0
	Art.text(self, Vector2(W / 2 + 2 + jx, 92), "THRESHOLD", 48, Color(1, 0.2, 0.2, 0.35), 1, false, true)
	Art.text(self, Vector2(W / 2 + jx, 90), "THRESHOLD", 48, YEL, 1, true, true)
	Art.text(self, Vector2(W / 2, 114), "Threshold Recovery Corp. is hiring.", 11, Color(0.9, 0.88, 0.8), 1)
	Art.text(self, Vector2(W / 2, 130), "Get footage. Get out. Get paid.", 10, DIM, 1)
	if menu_title != "":
		Art.text(self, Vector2(W / 2, 186), menu_title, 10, Color("ff9080"), 1)
	_d_list(true)
	Art.text(self, Vector2(W - 6, H - 6), "v" + G.VERSION, 8, Color(1, 1, 1, 0.35), 2)
	_rec_frame(true)
	if G.settings.get("filter", true):
		_scanlines(0.12)


func _rec_frame(title: bool) -> void:
	if fmod(t, 1.0) < 0.6:
		draw_circle(Vector2(20, 20), 5, RED)
	Art.text(self, Vector2(30, 24), "REC", 11, Color.WHITE, 0, true, true)
	var c := Color(1, 1, 1, 0.6)
	for p in [[Vector2(8, 8), Vector2(1, 1)], [Vector2(W - 8, 8), Vector2(-1, 1)], [Vector2(8, H - 8), Vector2(1, -1)], [Vector2(W - 8, H - 8), Vector2(-1, -1)]]:
		var o: Vector2 = p[0]
		var d: Vector2 = p[1]
		draw_line(o, o + Vector2(d.x * 18, 0), c, 1.5)
		draw_line(o, o + Vector2(0, d.y * 18), c, 1.5)
	if title:
		Art.text(self, Vector2(W - 20, 24), _stamp(), 9, Color(1, 1, 1, 0.7), 2)


func _stamp() -> String:
	var secs := int(G.run.get("time", 0.0)) if not G.run.is_empty() else int(t)
	var hh := (3 + secs / 3600) % 12
	return "DEC 04 1996  %02d:%02d:%02d AM" % [hh if hh > 0 else 12, (12 + secs / 60) % 60, secs % 60]


func _d_hq_bg() -> void:
	draw_rect(Rect2(0, 0, W, H), Color("14120c"))
	# office backdrop: wall, desk, the terminal glow
	draw_rect(Rect2(0, 0, W, 40), Color("1c1a12"))
	draw_rect(Rect2(0, 40, W, 2), Color("3a3420"))
	Art.text(self, Vector2(24, 26), "THRESHOLD RECOVERY CORP.", 14, YEL, 0, true, true)
	Art.text(self, Vector2(24 + Art.width("THRESHOLD RECOVERY CORP.", 14, true) + 10, 26), menu_title if menu_title != "TRC FIELD OFFICE" else "FIELD OFFICE", 10, DIM)
	var rk := G.rank_name()
	Art.text(self, Vector2(W - 16, 18), "%dc" % int(G.data.chits), 14, Color("ffd860"), 2, true, true)
	Art.text(self, Vector2(W - 16, 33), rk, 9, Color("a0e0a0"), 2)
	var nx := G.next_rank_xp()
	if nx > 0:
		var prev := int(G.RANKS[G.rank()].xp)
		Art.bar(self, Rect2(W - 120, 36, 104, 3), float(int(G.data.xp) - prev) / float(nx - prev), Color("a0e0a0"))
	if menu_sub != "":
		Art.text(self, Vector2(24, 58), menu_sub, 9, DIM)
	if G.settings.get("filter", true):
		_scanlines(0.08)


func _d_list(centered: bool = false) -> void:
	var rh := _rh()
	var n := _visible_rows()
	if sel < scroll:
		scroll = sel
	if sel >= scroll + n:
		scroll = sel - n + 1
	var fs := 12 if G.mobile() else 10
	for vi in n:
		var i := vi + scroll
		if i >= rows.size():
			break
		var r: Dictionary = rows[i]
		var y := list_r.position.y + vi * rh
		var on: bool = r.on
		var is_sel := i == sel
		if is_sel:
			draw_rect(Rect2(list_r.position.x - 4, y, list_r.size.x + 8, rh - 2), Color(0.91, 0.84, 0.48, 0.16))
			draw_rect(Rect2(list_r.position.x - 4, y, 2, rh - 2), YEL)
		var col := YEL if is_sel else (Color(0.92, 0.9, 0.84) if on else Color(0.5, 0.48, 0.42))
		var tx := list_r.position.x + (14 if r.has("icon") else 2)
		if r.has("icon"):
			Art.item(self, str(r.icon), Vector2(list_r.position.x + 5, y + rh / 2 - 1), 0.7)
		if centered:
			Art.text(self, Vector2(list_r.position.x + list_r.size.x / 2, y + rh - 5), str(r.t), fs + 2, col, 1, true, is_sel)
		else:
			Art.text(self, Vector2(tx, y + rh - 5), str(r.t), fs, col, 0, true, is_sel)
			if str(r.v) != "":
				Art.text(self, Vector2(list_r.end.x, y + rh - 5), str(r.v), fs - 1, Color("ffd860") if on else Color(0.55, 0.5, 0.4), 2)
	if rows.size() > n:
		var fr := float(scroll) / maxf(1.0, rows.size() - n)
		draw_rect(Rect2(list_r.end.x + 8, list_r.position.y, 2, list_r.size.y), Color(1, 1, 1, 0.1))
		draw_rect(Rect2(list_r.end.x + 8, list_r.position.y + fr * (list_r.size.y - 20), 2, 20), YEL)


func _d_info() -> void:
	if sel >= rows.size():
		return
	var r: Dictionary = rows[sel]
	var x := 350.0
	var box := Rect2(x, 70, 266, 262)
	Art.panel(self, box, Color(0.06, 0.055, 0.035, 0.9), Color("5a5030"))
	var y := 88.0
	if r.has("icon"):
		Art.item(self, str(r.icon), Vector2(x + 24, y + 6), 2.0)
		y += 30
	if r.has("ent") and str(r.ent) != "":
		_ent_portrait(str(r.ent), Vector2(x + 133, y + 30))
		y += 66
	Art.text(self, Vector2(x + 10, y), str(r.t), 11, YEL, 0, true, true)
	y += 16
	for line in Art.wrap(str(r.d), 246, 9):
		Art.text(self, Vector2(x + 10, y), line, 9, Color(0.85, 0.83, 0.76))
		y += 12
	if screen == "hq":
		y = maxf(y + 10, 250)
		var b := G.bulletin()
		Art.text(self, Vector2(x + 10, y), "TODAY'S TRC BULLETIN (pays double):", 8, Color("ff9080"))
		var ly := y + 12
		for line in Art.wrap(str(b.text), 246, 8):
			Art.text(self, Vector2(x + 10, ly), line, 8, DIM)
			ly += 10
		if G.data.get("haunted", false):
			Art.text(self, Vector2(x + 10, 326), "You sleep badly. Something followed you home.", 8, Color("a090ff"))


func _ent_portrait(k: String, c: Vector2) -> void:
	draw_rect(Rect2(c - Vector2(40, 30), Vector2(80, 60)), Color(0.02, 0.02, 0.02))
	draw_set_transform(c, 0, Vector2(3, 3))
	match k:
		"smiler":
			draw_arc(Vector2.ZERO, 7, 0.25, PI - 0.25, 12, Color(1, 1, 0.9), 2.0)
			draw_circle(Vector2(-4, -4), 1.6, Color(1, 1, 0.9))
			draw_circle(Vector2(4, -4), 1.6, Color(1, 1, 0.9))
		"door_mimic":
			draw_rect(Rect2(-6, -8, 12, 16), Color("7a5430"))
			draw_rect(Rect2(-6, -12, 12, 4), Color(0.1, 0.9, 0.35))
			draw_circle(Vector2(-3, 0), 1, Color("d8c060"))
		"crate_mimic":
			draw_rect(Rect2(-6, -5, 12, 11), Color("7a5a2a"))
			draw_line(Vector2(-5, 0), Vector2(5, 0), Color("c02020"), 1.5)
		"watcher":
			draw_rect(Rect2(-7, -7, 14, 14), Color(0.05, 0.05, 0.05))
			draw_circle(Vector2(-2, -1), 1, Color(1, 1, 1))
			draw_circle(Vector2(2, -1), 1, Color(1, 1, 1))
		_:
			var col: Color = G.ENTS[k].col
			draw_circle(Vector2.ZERO, 6, col)
			draw_circle(Vector2(0, -2), 3.5, col.lightened(0.2))
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE)


func controls_lines() -> Array:
	if touch_on():
		return [["Left side", "move (drag)"], ["RUN", "sprint (Hounds hear it)"], ["SNEAK", "crouch-walk, quiet"], ["LIGHT", "flashlight on/off"],
			["CAM (hold)", "film entities = pay"], ["USE", "doors, crates, phones, hide"], ["SHOVE", "push things away"], ["item slots", "tap to use"], ["MAP / II", "map / pause"]]
	return [["WASD", "move"], ["SHIFT", "sprint (Hounds hear it)"], ["CTRL / C", "sneak. Push into a wall to noclip"], ["F", "flashlight on/off"],
		["RIGHT-CLICK / Q", "hold to film entities = pay"], ["MOUSE", "aim your light"], ["E", "doors, crates, phones, hide, sit"], ["SPACE", "shove"],
		["1-8", "use items"], ["TAB / M", "map"], ["ESC", "pause"]]


func _d_controls(r: Rect2, full: bool) -> void:
	Art.panel(self, r, Color(0.05, 0.045, 0.03, 0.85), Color("5a5030"))
	Art.text(self, r.position + Vector2(r.size.x / 2, 16), "CONTROLS" if full else "FIELD BRIEFING", 11, YEL, 1, true, true)
	var y := r.position.y + 32
	for l in controls_lines():
		Art.text(self, Vector2(r.position.x + 10, y), str(l[0]), 9, Color("ffd860"))
		Art.text(self, Vector2(r.position.x + (110 if full else 90), y), str(l[1]), 9, Color(0.9, 0.88, 0.8))
		y += 13
	if full:
		y += 8
		for line in Art.wrap("Find an Exit Door to go deeper (watch for mimics). Answer a ringing phone to extract with your pay. Film everything. Don't die: you lose your pack.", r.size.x - 20, 9):
			Art.text(self, Vector2(r.position.x + 10, y), line, 9, DIM)
			y += 12


func _d_note() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.6))
	var r := Rect2(W / 2 - 150, 90, 300, 170)
	draw_rect(r, Color("e8e0c8"))
	draw_rect(r, Color("8a8060"), false, 1.0)
	for y in range(int(r.position.y) + 30, int(r.end.y) - 10, 14):
		draw_line(Vector2(r.position.x + 10, y), Vector2(r.end.x - 10, y), Color(0.5, 0.6, 0.8, 0.4), 1.0)
	Art.text(self, Vector2(r.position.x + 14, r.position.y + 20), "A note, scrawled in pencil:", 9, Color("6a6050"), 0, false)
	var y := r.position.y + 42
	for line in Art.wrap(note_text, 270, 10):
		Art.text(self, Vector2(r.position.x + 14, y), line, 10, Color("2a2418"), 0, false)
		y += 14
	Art.text(self, Vector2(W / 2, r.end.y + 18), "press any key", 8, DIM, 1)


func _d_tape() -> void:
	draw_rect(Rect2(0, 0, W, H), Color("05060a"))
	var tape: Array = G.TAPES[tape_i]
	Art.text(self, Vector2(30, 40), "▶ PLAY", 14, Color.WHITE, 0, true, true)
	Art.text(self, Vector2(W - 30, 40), "TAPE %02d" % (tape_i + 1), 12, Color.WHITE, 2)
	Art.text(self, Vector2(W / 2, 90), str(tape[0]), 16, Color("e0e0ff"), 1, true, true)
	var full: String = tape[1]
	var shown := full.substr(0, int(tape_t * 40.0))
	var y := 125.0
	for line in Art.wrap(shown, 520, 11):
		Art.text(self, Vector2(60, y), line, 11, Color(0.85, 0.85, 0.95))
		y += 16
	for i in 3:
		var by := fmod(t * 60.0 + i * 120.0, H)
		draw_rect(Rect2(0, by, W, 3 + i), Color(1, 1, 1, 0.05))
	_scanlines(0.18)
	Art.text(self, Vector2(W / 2, H - 20), "press any key", 8, DIM, 1)


func _d_map() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.88))
	var lv: Node2D = G.play.lvl
	if lv == null:
		return
	var sc := minf(600.0 / lv.w, 300.0 / lv.h)
	sc = minf(sc, 6.0)
	var ox: float = W / 2 - lv.w * sc / 2
	var oy: float = 40 + 150 - lv.h * sc / 2
	for y in lv.h:
		for x in lv.w:
			var i: int = y * lv.w + x
			if lv.explored[i] == 0:
				continue
			var v: int = lv.grid[i]
			var c := Color(0.7, 0.66, 0.45)
			if v == 1 or v == 3:
				c = Color(0.25, 0.23, 0.15)
			elif v == 4 or v == 8:
				c = Color(0.3, 0.5, 0.7)
			elif v == 2 or v == 7:
				c = Color(0.45, 0.42, 0.3)
			elif v == 5:
				c = Color(0.05, 0.05, 0.05)
			draw_rect(Rect2(ox + x * sc, oy + y * sc, ceilf(sc), ceilf(sc)), c)
	for o in lv.L.objs:
		var i: int = int(o.y) * lv.w + int(o.x)
		var seen: bool = lv.explored[i] == 1 or (int(o.y) + 1 < lv.h and lv.explored[i + lv.w] == 1)
		if not seen:
			continue
		var p := Vector2(ox + (int(o.x) + 0.5) * sc, oy + (int(o.y) + 0.5) * sc)
		match str(o.k):
			"exit":
				if not o.get("hidden", false):
					draw_rect(Rect2(p - Vector2(2.5, 2.5), Vector2(5, 5)), Color(0.2, 1, 0.4))
			"phone":
				draw_rect(Rect2(p - Vector2(2.5, 2.5), Vector2(5, 5)), Color(0.4, 0.7, 1))
			"tape":
				draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color(0.9, 0.6, 1))
	var pp: Vector2 = G.play.player.position / 16.0
	draw_circle(Vector2(ox, oy) + pp * sc, 3, RED)
	Art.text(self, Vector2(W / 2, 24), "%s  -  %d%% surveyed" % [G.lv(G.play.level_i).name, int(lv.survey_frac() * 100)], 12, YEL, 1, true, true)
	Art.text(self, Vector2(W / 2, H - 12), "green = exit door (maybe)   blue = phone   purple = tape", 8, DIM, 1)


func _d_debrief() -> void:
	draw_rect(Rect2(0, 0, W, H), Color("0c0b07"))
	var dead: bool = debrief.how == "dead"
	var head := "DEBRIEF"
	if dead:
		head = "SIGNAL LOST"
	elif debrief.how == "escape":
		head = "CLOCKED OUT"
	elif debrief.how == "door_film":
		head = "CONTRACT RENEWED"
	Art.text(self, Vector2(W / 2, 40), head, 22, RED if dead else YEL, 1, true, true)
	if dead:
		Art.text(self, Vector2(W / 2, 58), "Your bodycam was recovered. You were not. TRC pays 30% for the footage.", 9, DIM, 1)
	elif debrief.mode in ["night", "daily"]:
		Art.text(self, Vector2(W / 2, 58), "Depth reached: %d" % int(debrief.depth), 10, DIM, 1)
	var y := 84.0
	var lines: Array = debrief.lines
	var shown := int(debrief_t * 6.0)
	for i in mini(lines.size(), mini(shown, 13)):
		var l: Array = lines[i]
		Art.text(self, Vector2(150, y), str(l[0]), 10, Color(0.88, 0.86, 0.8))
		Art.text(self, Vector2(490, y), "%dc" % int(l[1]), 10, Color("ffd860"), 2)
		y += 15
	if lines.size() > 13:
		Art.text(self, Vector2(150, y), "...and %d more" % (lines.size() - 13), 9, DIM)
	if lines.is_empty():
		Art.text(self, Vector2(W / 2, y), "Nothing worth paying for.", 10, DIM, 1)
	if debrief_t > float(mini(lines.size(), 13)) / 6.0 + 0.3:
		draw_line(Vector2(150, 300), Vector2(490, 300), Color(1, 1, 1, 0.3), 1.0)
		Art.text(self, Vector2(150, 318), "TOTAL" + ("  (x0.3)" if dead else ""), 13, YEL, 0, true, true)
		Art.text(self, Vector2(490, 318), "%dc   +%d XP" % [int(debrief.total), int(debrief.xp)], 13, Color("ffd860"), 2, true, true)
		Art.text(self, Vector2(W / 2, 345), "press any key", 8, DIM, 1)
	_scanlines(0.08)


func _d_ending_choice() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.15, 0.06, 0.05, 0.75))
	Art.text(self, Vector2(W / 2, 80), "THE DOOR", 26, Color("ffe0b0"), 1, true, true)
	var lines := ["It's warm. It's always been warm.", "Your bodycam is still recording.", "TRC would pay anything for this footage.", "The last tape said: just walk through."]
	for i in lines.size():
		Art.text(self, Vector2(W / 2, 120 + i * 18), lines[i], 11, Color(1, 0.92, 0.85), 1)
	_d_list(true)


func _d_ending_text() -> void:
	var a := clampf(ending_t / 2.0, 0.0, 1.0)
	if ending_kind == "escape":
		draw_rect(Rect2(0, 0, W, H), Color(1, 0.96, 0.88).lerp(Color("f0d8b0"), 0.5))
		var lines := ["You walk through.", "", "No hum. No carpet. No camera.", "Just a warm evening, and somewhere to be.", "", "Threshold Recovery Corp. will list you as", "MISSING, CONTRACT ENDED.", "", "You are never paged again.", "", "THE END"]
		for i in lines.size():
			var la := clampf((ending_t - i * 0.8) / 1.0, 0.0, 1.0)
			Art.text(self, Vector2(W / 2, 70 + i * 22), lines[i], 13 if i < 10 else 20, Color(0.25, 0.18, 0.12, la), 1, false, i == 10)
		if ending_t > 10.0:
			Art.text(self, Vector2(W / 2, 340), "You've been promoted to DIRECTOR. The Nightmares stop. Night Shift is open.  (press a key)", 9, Color(0.4, 0.3, 0.2), 1, false)
	else:
		draw_rect(Rect2(0, 0, W, H), Color(0.02, 0.02, 0.02))
		var lines := ["You raise the camera.", "", "The Door is beautiful on tape.", "Behind you, the sun finishes setting.", "", "TRC licenses the footage worldwide.", "Your bonus is the biggest in company history.", "", "Next week, they send you back in.", "", "CONTRACT RENEWED"]
		for i in lines.size():
			var la := clampf((ending_t - i * 0.8) / 1.0, 0.0, 1.0)
			Art.text(self, Vector2(W / 2, 70 + i * 22), lines[i], 13 if i < 10 else 20, Color(0.9, 0.85, 0.75, la) if i < 10 else Color(1, 0.3, 0.3, la), 1, false, i == 10)
		_rec_frame(false)
		_scanlines(0.15)
		if ending_t > 10.0:
			Art.text(self, Vector2(W / 2, 340), "+2500c. The haunting continues. You can always go back for the other ending.  (press a key)", 9, DIM, 1, false)
	if a < 1.0:
		draw_rect(Rect2(0, 0, W, H), Color(1, 1, 1, 1.0 - a) if ending_kind == "escape" else Color(0, 0, 0, 1.0 - a))


func _d_boot() -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0.01, 0.01, 0.01))
	var lines := ["TRC BODYCAM v2.3", "(c) THRESHOLD RECOVERY CORP. 1996", "", "MEMORY CHECK .......... OK", "BATTERY ............... OK", "LENS .................. OK",
		"FLASHLIGHT LINK ....... OK", "PAGER SYNC ............ OK", "", "CONTRACTOR: TRC-%04d" % (hash(G.VERSION) % 9000 + 1000), "RANK: " + G.rank_name().to_upper(), "", "INSERTION IN 3... 2... 1..."]
	var n := int(boot_t * 5.0)
	for i in mini(n, lines.size()):
		Art.text(self, Vector2(40, 40 + i * 18), lines[i], 11, Color(0.75, 1, 0.75), 0, false)
	if fmod(t, 0.6) < 0.3:
		draw_rect(Rect2(40, 40 + mini(n, lines.size()) * 18 - 10, 8, 12), Color(0.75, 1, 0.75))
	if boot_t > 2.8:
		draw_rect(Rect2(0, 0, W, H), Color(1, 1, 1, (boot_t - 2.8) * 1.2))
	_scanlines(0.15)


# ================================================================== HUD
func _hud() -> void:
	var pl: Node2D = G.play.player
	var run: Dictionary = G.run
	if run.is_empty():
		return
	var s := G.settings
	var sanity := float(run.sanity)
	# filming: viewfinder
	if pl.filming:
		var nv := G.gear("lens") >= 3
		if nv:
			draw_rect(Rect2(0, 0, W, H), Color(0.1, 0.6, 0.15, 0.18))
		var m := 34.0
		var c := Color(1, 1, 1, 0.8)
		for p in [[Vector2(m, m), Vector2(1, 1)], [Vector2(W - m, m), Vector2(-1, 1)], [Vector2(m, H - m), Vector2(1, -1)], [Vector2(W - m, H - m), Vector2(-1, -1)]]:
			var o: Vector2 = p[0]
			var d: Vector2 = p[1]
			draw_line(o, o + Vector2(d.x * 26, 0), c, 2.0)
			draw_line(o, o + Vector2(0, d.y * 26), c, 2.0)
		draw_line(Vector2(W / 2 - 8, H / 2), Vector2(W / 2 + 8, H / 2), Color(1, 1, 1, 0.5), 1.0)
		draw_line(Vector2(W / 2, H / 2 - 8), Vector2(W / 2, H / 2 + 8), Color(1, 1, 1, 0.5), 1.0)
		Art.text(self, Vector2(W - m - 4, H - m - 6), "x%.1f" % (1.0 + minf(pl.film_t * 2.0, 1.0) * 0.18), 10, Color.WHITE, 2)
		if nv:
			Art.text(self, Vector2(m + 4, H - m - 6), "NIGHT VISION", 9, Color(0.6, 1, 0.6), 0)
	# filter: vignette, scanlines, tracking
	if s.get("filter", true):
		var vig := 0.25 + (1.0 - sanity / 100.0) * 0.45
		for i in 6:
			var g := float(i) * 10.0
			draw_rect(Rect2(g, g, W - g * 2, H - g * 2), Color(0, 0, 0, vig * 0.12), false, 10.0)
		_scanlines(0.06)
		var glitch: float = G.play.fear * 0.5 + (1.0 - sanity / 100.0) * 0.3
		if randf() < glitch * 0.15:
			var y := randf() * H
			draw_rect(Rect2(0, y, W, randf_range(2, 10)), Color(1, 1, 1, 0.06 + glitch * 0.1))
	if s.get("static", true) and G.play.fear > 0.15:
		var a: float = (G.play.fear - 0.15) * 0.5
		for i in int(a * 400):
			draw_rect(Rect2(randf() * W, randf() * H, 2, 1), Color(1, 1, 1, randf() * a))
	if pl.hurt_flash > 0.0:
		for i in 4:
			draw_rect(Rect2(i * 6, i * 6, W - i * 12, H - i * 12), Color(0.8, 0, 0, pl.hurt_flash * 0.15), false, 8.0)
	# bodycam overlay
	if s.get("bodycam", true):
		_rec_frame(false)
		Art.text(self, Vector2(W - 20, 24), _stamp(), 9, Color(1, 1, 1, 0.75), 2)
	var bat := float(run.battery)
	var bx := W - 48.0
	var by := 32.0
	draw_rect(Rect2(bx, by, 26, 10), Color(1, 1, 1, 0.7), false, 1.0)
	draw_rect(Rect2(bx + 26, by + 3, 2, 4), Color(1, 1, 1, 0.7))
	var bc := Color(0.6, 1, 0.5) if bat > 30 else (Color(1, 0.85, 0.3) if bat > 12 else RED)
	draw_rect(Rect2(bx + 2, by + 2, 22 * bat / 100.0, 6), bc)
	Art.text(self, Vector2(bx - 5, by + 9), "%d%%" % int(bat), 9, bc, 2)
	if not pl.flash:
		Art.text(self, Vector2(W - 104, by + 9), "LIGHT OFF", 8, DIM, 2)
	if s.get("minimap", true) and G.play.level_i != G.L_END:
		_minimap(pl)
	# level
	var L: Dictionary = G.lv(G.play.level_i)
	var lname := ("LEVEL %s  " % L.num if str(L.num) != "" else "") + str(L.name).to_upper()
	if run.mode == "night" or run.mode == "daily":
		lname += "   DEPTH %d" % int(run.depth)
	Art.text(self, Vector2(20, H - 14), lname, 9, Color(1, 1, 1, 0.75))
	# contract
	var c: Dictionary = run.get("contract", {})
	if not c.is_empty():
		var done: bool = run.contract_done
		var ctext := "CONTRACT: " + str(c.text)
		var pr := G.contract_progress()
		if pr != "":
			ctext += "  (" + pr + ")"
		if c.kind == "survey" and int(c.level) == G.play.level_i and not done:
			ctext += "  (%d%%)" % int(G.play.lvl.survey_frac() * 100)
		Art.text(self, Vector2(20, 42), ctext, 8, Color("8ef0a0") if done else Color(1, 1, 1, 0.7))
	Art.text(self, Vector2(20, 54), "PAY SO FAR: %dc" % int(G.run_pay().total), 8, Color(1, 0.85, 0.4, 0.7))
	# bars
	var hp := float(run.hp)
	var y0 := H - 52.0
	Art.text(self, Vector2(20, y0 + 7), "HP", 8, Color(1, 1, 1, 0.7))
	Art.bar(self, Rect2(40, y0, 90, 7), hp / G.max_hp(), Color("e04848"))
	Art.text(self, Vector2(20, y0 + 19), "SAN", 8, Color(1, 1, 1, 0.7))
	var sc := Color("8a7aff")
	if pl.pills_t > 0.0:
		sc = Color("e0c060")
	Art.bar(self, Rect2(40, y0 + 12, 90, 7), sanity / 100.0, sc)
	if pl.stamina < pl.stam_max() - 1.0:
		Art.bar(self, Rect2(40, y0 + 22, 90, 3), pl.stamina / pl.stam_max(), Color("c8c8c8"))
	# hotbar
	var inv: Array = run.inv
	var slots := G.pack_slots()
	var sw := 26.0
	var hx := W / 2 - slots * sw / 2
	var hy := H - 34.0
	touch_buttons.erase("slot")
	for i in slots:
		var r := Rect2(hx + i * sw, hy, sw - 3, sw - 3)
		draw_rect(r, Color(0, 0, 0, 0.5))
		draw_rect(r, Color(1, 1, 1, 0.25), false, 1.0)
		if i < inv.size():
			Art.item(self, str(inv[i].id), r.get_center() + Vector2(0, -1), 0.9)
			if int(inv[i].n) > 1:
				Art.text(self, r.end - Vector2(2, 2), str(int(inv[i].n)), 8, Color.WHITE, 2)
		if not touch_on():
			Art.text(self, r.position + Vector2(2, 8), str(i + 1), 7, Color(1, 1, 1, 0.5))
	# prompt
	if pl.prompt != "" and not G.play.player.no_input:
		var key := "TAP USE" if touch_on() else "E"
		var ptext: String = "[%s] %s" % [key, pl.prompt]
		if pl.is_hidden() or not pl.seated.is_empty():
			ptext = ""
		if ptext != "":
			Art.text(self, Vector2(W / 2, H - 46), ptext, 10, YEL, 1)
	if pl.is_hidden():
		Art.text(self, Vector2(W / 2, H - 46), "Hiding...  [%s] to come out" % ("USE" if touch_on() else "E"), 10, Color(0.7, 0.8, 1), 1)
	elif not pl.seated.is_empty():
		Art.text(self, Vector2(W / 2, H - 46), "Sitting. Your nerves settle.  [%s] to get up" % ("USE" if touch_on() else "E"), 10, Color(0.7, 1, 0.8), 1)
	if pl.wall_push > 0.3:
		Art.text(self, Vector2(W / 2, H / 2 + 40), "the wall feels thin..." if pl.wall_push < 1.8 else "you're slipping through...", 10, Color(0.8, 0.7, 1, 0.8), 1)
	# phone / beacon countdowns
	if not G.play.phone_obj.is_empty():
		Art.text(self, Vector2(W / 2, 80), "EXTRACTION IN %d" % int(ceilf(G.play.phone_t)), 18, Color("80d0ff"), 1, true, true)
		Art.text(self, Vector2(W / 2, 95), "stay near the phone", 9, DIM, 1)
	if G.play.beacon_t > 0.0:
		Art.text(self, Vector2(W / 2, 80), "BEACON: EXTRACTION IN %d" % int(ceilf(G.play.beacon_t)), 16, Color("80d0ff"), 1, true, true)
	# locator arrow
	if pl.locator_t > 0.0:
		var best := Vector2.ZERO
		var bd := 1e9
		for o in G.play.lvl.L.objs:
			if o.k == "exit" and not o.get("hidden", false):
				var p: Vector2 = G.play.lvl.center(Vector2i(int(o.x), int(o.y)))
				var d: float = p.distance_to(pl.position)
				if d < bd:
					bd = d
					best = p
		if bd < 1e9:
			var ang := (best - pl.position).angle()
			var c0 := Vector2(W / 2, H / 2)
			var tip := c0 + Vector2.from_angle(ang) * 60
			draw_colored_polygon(PackedVector2Array([tip, c0 + Vector2.from_angle(ang + 0.15) * 48, c0 + Vector2.from_angle(ang - 0.15) * 48]), Color(0.3, 1, 0.4, 0.7))
			Art.text(self, tip + Vector2(0, -8), "%dm" % int(bd / 16.0), 8, Color(0.5, 1, 0.5), 1)
	# boss / home timers
	if G.play.boss != null and is_instance_valid(G.play.boss):
		Art.text(self, Vector2(W / 2, 60), "THE DEEP END", 11, Color("8ef0ff"), 1, true, true)
		Art.bar(self, Rect2(W / 2 - 100, 64, 200, 6), G.play.boss.hp / 100.0, Color("40c0d0"))
		var pumps := 0
		for o in G.play.lvl.L.objs:
			if o.k == "pump" and o.on:
				pumps += 1
		Art.text(self, Vector2(W / 2, 82), "pumps on: %d/4  (hold USE at a pump)" % pumps, 8, DIM, 1)
	if G.play.level_i == G.L_HOME:
		var left := maxi(0, int(G.play.home_t))
		Art.text(self, Vector2(W / 2, 60), "DAWN IN %d:%02d" % [left / 60, left % 60], 14, Color("a0a0ff"), 1, true, true)
		Art.text(self, Vector2(W / 2, 74), "shove it (SPACE) to fight back  -  grabs: %d/3" % G.play.grabs, 8, DIM, 1)
	# whispers
	if G.play.whisper_t > 0.0:
		var a: float = minf(1.0, G.play.whisper_t)
		Art.text(self, Vector2(W / 2 + randf_range(-1, 1), H / 2 - 50), G.play.whisper, 12, Color(0.8, 0.7, 0.9, a * 0.8), 1)
	# first deployments: show the controls for a bit
	if int(G.data.stats.deploys) <= 2 and G.play.level_i == 0 and float(run.lvl_time) < 45.0 and G.play.title_t <= 0.0 and not pl.filming:
		_d_controls(Rect2(W - 286, 116, 270, 32 + controls_lines().size() * 13), false)
	# title card
	if G.play.title_t > 0.0:
		var a: float = clampf(minf(G.play.title_t, 4.5 - G.play.title_t) * 1.5, 0.0, 1.0)
		if str(L.num) != "":
			Art.text(self, Vector2(W / 2, 120), "LEVEL " + str(L.num), 14, Color(1, 1, 1, a * 0.8), 1)
		Art.text(self, Vector2(W / 2, 148), str(L.name).to_upper(), 24, Color(YEL.r, YEL.g, YEL.b, a), 1, true, true)
		Art.text(self, Vector2(W / 2, 166), str(L.blurb), 9, Color(0.85, 0.85, 0.8, a), 1)
	# jumpscare
	if G.play.scare_t > 0.0:
		_scare(G.play.scare_kind, G.play.scare_t / 0.55)
	if pl.dead:
		var a: float = clampf(G.play.dead_t, 0.0, 1.0)
		draw_rect(Rect2(0, 0, W, H), Color(0.1, 0, 0, a * 0.7))
		for i in int(a * 600):
			draw_rect(Rect2(randf() * W, randf() * H, 2, 1), Color(1, 1, 1, randf() * a))
		Art.text(self, Vector2(W / 2, H / 2), "SIGNAL LOST", 26, Color(1, 1, 1, a), 1, true, true)
	_touch_hud()


var mm_img: Image
var mm_tex: ImageTexture
var mm_t := 0


func _minimap(pl: Node2D) -> void:
	var lv: Node2D = G.play.lvl
	const MW := 40
	const MH := 30
	if mm_img == null:
		mm_img = Image.create(MW, MH, false, Image.FORMAT_RGBA8)
		mm_tex = ImageTexture.create_from_image(mm_img)
	mm_t += 1
	if mm_t % 6 == 0:
		var c: Vector2i = lv.tile_of(pl.position)
		mm_img.fill(Color(0, 0, 0, 0.45))
		for j in MH:
			for i in MW:
				var x := c.x - MW / 2 + i
				var y := c.y - MH / 2 + j
				if x < 0 or y < 0 or x >= lv.w or y >= lv.h:
					continue
				var k: int = y * lv.w + x
				if lv.explored[k] == 0:
					continue
				var v: int = lv.grid[k]
				var col := Color(0.75, 0.7, 0.45, 0.75)
				if v == 1 or v == 3:
					col = Color(0.25, 0.22, 0.12, 0.9)
				elif v == 4 or v == 8:
					col = Color(0.3, 0.5, 0.75, 0.8)
				elif v == 2 or v == 7:
					col = Color(0.5, 0.46, 0.3, 0.8)
				elif v == 5:
					col = Color(0, 0, 0, 0.9)
				elif v == 6:
					continue
				mm_img.set_pixel(i, j, col)
		for o in lv.L.objs:
			var ox: int = int(o.x) - c.x + MW / 2
			var oy: int = int(o.y) - c.y + MH / 2
			if ox < 0 or oy < 0 or ox >= MW or oy >= MH:
				continue
			var seen: bool = lv.explored[int(o.y) * lv.w + int(o.x)] == 1 or (int(o.y) + 1 < lv.h and lv.explored[(int(o.y) + 1) * lv.w + int(o.x)] == 1)
			if not seen:
				continue
			if o.k == "exit" and not o.get("hidden", false):
				mm_img.set_pixel(ox, oy, Color(0.2, 1, 0.4))
			elif o.k == "phone":
				mm_img.set_pixel(ox, oy, Color(0.4, 0.7, 1))
		mm_tex.update(mm_img)
	var r := Rect2(W - 100, 48, MW * 2, MH * 2)
	draw_texture_rect(mm_tex, r, false)
	draw_rect(r, Color(1, 1, 1, 0.3), false, 1.0)
	draw_circle(r.get_center() + Vector2(1, 1), 2, RED)
	var fw := Vector2.from_angle(pl.aim)
	draw_line(r.get_center() + Vector2(1, 1), r.get_center() + Vector2(1, 1) + fw * 6, Color(1, 1, 0.6, 0.7), 1.0)


func _scare(k: String, a: float) -> void:
	draw_rect(Rect2(0, 0, W, H), Color(0, 0, 0, 0.92 * a))
	var c := Vector2(W / 2 + randf_range(-6, 6), H / 2 + randf_range(-6, 6))
	var s := 1.0 + (1.0 - a) * 0.4
	match k:
		"smiler":
			draw_arc(c + Vector2(0, 10), 110 * s, 0.3, PI - 0.3, 40, Color(1, 1, 0.92, a), 14.0)
			for i in 16:
				var x := -95.0 + i * 12.7
				draw_line(c + Vector2(x, 40) * s, c + Vector2(x, 70 - absf(x) * 0.3) * s, Color(0.1, 0.1, 0.08, a), 3.0)
			draw_circle(c + Vector2(-60, -50) * s, 18 * s, Color(1, 1, 0.9, a))
			draw_circle(c + Vector2(60, -50) * s, 18 * s, Color(1, 1, 0.9, a))
		"party":
			draw_circle(c, 130 * s, Color(0.95, 0.8, 0.35, a))
			draw_circle(c + Vector2(-45, -35) * s, 22 * s, Color(0.1, 0.05, 0, a))
			draw_circle(c + Vector2(45, -35) * s, 22 * s, Color(0.1, 0.05, 0, a))
			draw_arc(c + Vector2(0, 20) * s, 70 * s, 0.2, PI - 0.2, 30, Color(0.1, 0.05, 0, a), 12.0)
		"nightmare", "hound":
			for i in 30:
				draw_circle(c + Vector2(randf_range(-150, 150), randf_range(-100, 100)), randf_range(20, 60), Color(0.02, 0.02, 0.05, 0.5 * a))
			draw_circle(c + Vector2(-50, -20) * s, 12 * s, Color(1, 0.1, 0.1, a))
			draw_circle(c + Vector2(50, -20) * s, 12 * s, Color(1, 0.1, 0.1, a))
			for i in 10:
				var x := -80.0 + i * 17.0
				draw_colored_polygon(PackedVector2Array([c + Vector2(x, 40) * s, c + Vector2(x + 8, 75) * s, c + Vector2(x + 16, 40) * s]), Color(0.9, 0.88, 0.8, a))
		_:
			draw_circle(c, 120 * s, Color(0.75, 0.7, 0.65, a))
			draw_circle(c + Vector2(-42, -25) * s, 24 * s, Color(0, 0, 0, a))
			draw_circle(c + Vector2(42, -25) * s, 24 * s, Color(0, 0, 0, a))
			draw_circle(c + Vector2(0, 55) * s, 34 * s, Color(0, 0, 0, a))
			draw_circle(c + Vector2(-42, -25) * s, 3 * s, Color(1, 1, 1, a))
			draw_circle(c + Vector2(42, -25) * s, 3 * s, Color(1, 1, 1, a))
	for i in int(400 * a):
		draw_rect(Rect2(randf() * W, randf() * H, 3, 1), Color(1, 1, 1, randf() * a * 0.6))


# ================================================================== touch controls (drawn here; touch.gd reads the rects)
func _touch_hud() -> void:
	touch_buttons.clear()
	if not touch_on() or G.play.player.dead:
		return
	var big := G.mobile()
	var r := 22.0 if big else 18.0
	var btns := {
		"use": [Vector2(W - 44, H - 100), "USE"],
		"light": [Vector2(W - 92, H - 66), "LIGHT"],
		"cam": [Vector2(W - 44, H - 52), "CAM"],
		"shove": [Vector2(W - 92, H - 118), "SHOVE"],
		"run": [Vector2(W - 140, H - 40), "RUN"],
		"crouch": [Vector2(W - 140, H - 88), "SNEAK"],
	}
	for k in btns:
		var p: Vector2 = btns[k][0]
		touch_buttons[k] = Rect2(p - Vector2(r, r), Vector2(r, r) * 2)
		var on: bool = held_buttons.has(k) or (k == "crouch" and G.play.player.crouch) or (k == "light" and G.play.player.flash)
		draw_circle(p, r, Color(1, 1, 1, 0.22) if on else Color(0, 0, 0, 0.3))
		draw_arc(p, r, 0, TAU, 24, Color(1, 1, 1, 0.4), 1.5)
		var hl: bool = k == "use" and G.play.player.prompt != ""
		Art.text(self, p + Vector2(0, 3), str(btns[k][1]), 8 if not big else 9, YEL if hl else Color(1, 1, 1, 0.8), 1)
	touch_buttons["pause"] = Rect2(W - 40, 114, 30, 22)
	draw_rect(touch_buttons["pause"], Color(0, 0, 0, 0.35))
	Art.text(self, Vector2(W - 25, 129), "II", 10, Color.WHITE, 1)
	touch_buttons["map"] = Rect2(W - 76, 114, 30, 22)
	draw_rect(touch_buttons["map"], Color(0, 0, 0, 0.35))
	Art.text(self, Vector2(W - 61, 129), "MAP", 8, Color.WHITE, 1)
	var slots := G.pack_slots()
	var sw := 26.0
	touch_buttons["slots"] = Rect2(W / 2 - slots * sw / 2, H - 34, slots * sw, sw)
	# joystick
	var pad: Vector2 = G.main.touch.pad_center()
	draw_circle(pad, 46, Color(0, 0, 0, 0.22))
	draw_arc(pad, 46, 0, TAU, 32, Color(1, 1, 1, 0.3), 1.5)
	draw_circle(pad + G.main.touch.pad_vec, 16, Color(1, 1, 1, 0.3))
