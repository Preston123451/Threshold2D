extends Node2D
## Builds the scene and runs the big flows: title, HQ, deploying, debriefs, nightmares, endings.

var play: Node2D
var ui: Node2D
var touch: Node2D
var updater: Node2D


func _ready() -> void:
	G.main = self
	get_tree().auto_accept_quit = false
	play = Node2D.new()
	play.set_script(load("res://scripts/play.gd"))
	add_child(play)
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	ui = Node2D.new()
	ui.set_script(load("res://scripts/ui.gd"))
	layer.add_child(ui)
	touch = Node2D.new()
	touch.set_script(load("res://scripts/touch.gd"))
	layer.add_child(touch)
	updater = Node2D.new()
	updater.set_script(load("res://scripts/updater.gd"))
	layer.add_child(updater)
	G.load_settings()
	if G.test_mode:
		var tnode := Node.new()
		tnode.set_script(load("res://tests/test.gd"))
		add_child(tnode)
		return
	var tour := _tour_arg()
	if tour >= 0:
		G.test_mode = true   # never touch the real save
		_tour(tour)
		return
	to_title()
	if updater.just_updated != "":
		ui.toast(updater.just_updated, Color("8ef04a"))
	_title_update_check()


func _title_update_check() -> void:
	await get_tree().process_frame
	await updater.run_title_flow()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if not G.test_mode and G.mode != "title":
			G.save_game()
		get_tree().quit()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if G.mode == "play" and ui.screen == "hud":
			ui.open_pause()
		if not G.test_mode and G.mode != "title":
			G.save_game()


func _set_world(v: bool) -> void:
	play.visible = v
	play.process_mode = Node.PROCESS_MODE_INHERIT if v else Node.PROCESS_MODE_DISABLED


func to_title() -> void:
	G.mode = "title"
	_set_world(false)
	Sfx.stop_all()
	Sfx.want_ambience("")
	Sfx.want("title")
	Sfx.prebuild_all()
	ui.stack = []
	ui.go("title", false)
	ui.fade_a = 0.0
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.sprAwake && sprAwake(false)")


func new_game() -> void:
	G.new_data()
	G.run = {}
	G.save_game()
	to_hq()


func continue_game() -> void:
	if not G.load_game():
		ui.toast("Couldn't read the save.", Color.RED)
		return
	to_hq()


func to_hq() -> void:
	G.mode = "hq"
	_set_world(false)
	Sfx.stop_all()
	Sfx.want_ambience("")
	Sfx.want("hq")
	if (G.data.offers as Array).is_empty():
		G.make_offers()
	ui.stack = []
	ui.go("hq", false)
	ui.fade_in(0.4)
	if int(G.data.stats.deploys) == 0:
		ui.toast("New hire? Take a contract, check your pack, then DEPLOY.", Color("e8d77a"))


func deploy(mode: String) -> void:
	# an empty pack gets the standard issue: whatever Almond Water and batteries you have
	if (G.data.loadout as Array).is_empty():
		var issued := []
		for id in ["almond", "battery", "medkit", "flare"]:
			var n := mini(G.store_count(id), int(G.ITEMS[id].stack))
			if n > 0 and issued.size() < G.pack_slots():
				G.add_store(id, -n)
				G.data.loadout.append({"id": id, "n": n})
				issued.append(id)
		if not issued.is_empty():
			ui.toast("Your pack was empty, so TRC packed the basics for you.", Color("e8d77a"))
	G.new_run(mode)
	G.save_game()
	var long: bool = not G.data.get("intro", false)
	G.data.intro = true
	Sfx.want("")
	ui.boot(func(): _enter(0), long)


func resume_run() -> void:
	if G.run.is_empty():
		return
	Sfx.want("")
	ui.boot(func(): _enter(int(G.run.level)), false)


func _enter(level: int) -> void:
	G.mode = "play"
	_set_world(true)
	ui.close()
	play.start_level(level)
	ui.fade_a = 1.0
	ui.fade_in(0.8)
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.sprAwake && sprAwake(true)")


func show_debrief(res: Dictionary) -> void:
	G.mode = "debrief"
	_set_world(false)
	Sfx.stop_all()
	Sfx.want_ambience("")
	Sfx.want("hq")
	ui.fade_a = 0.0
	ui.show_debrief(res)


## After the debrief you go home to sleep. Some nights, a Nightmare comes.
func after_debrief(res: Dictionary) -> void:
	G.make_offers()
	if res.how != "dead" and res.mode != "home" and randf() < G.nightmare_chance():
		if G.store_count("dreamcatcher") > 0:
			G.add_store("dreamcatcher", -1)
			G.save_game()
			to_hq()
			ui.toast("Something scratched at your window all night. The Dreamcatcher held.", Color("c0b0ff"))
			return
		_nightmare_night()
		return
	to_hq()


func _nightmare_night() -> void:
	G.mode = "play"
	_set_world(true)
	ui.close()
	ui.fade_a = 1.0
	play.start_home()
	ui.fade_in(1.2)


func finish_ending(kind: String) -> void:
	var res := G.finish_run("escape" if kind == "escape" else "door_film")
	show_debrief(res)


# ================================================================ screenshot tour (for checking the art; never used in normal play)
func _tour_arg() -> int:
	if OS.has_feature("web"):
		var v = JavaScriptBridge.eval("(new URLSearchParams(location.search)).get('tour') || ''", true)
		if str(v).is_valid_int():
			return int(v)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tour="):
			return int(a.substr(7))
	return -1


func _tour(n: int) -> void:
	G.new_data()
	G.data.chits = 1240
	G.data.xp = 640
	G.data.tapes = [0, 1, 2, 4]
	G.data.filmed = {"stalker": 2, "smiler": 1, "hound": 3, "door_mimic": 1}
	G.data.stats.deepest = 9
	G.make_offers()
	G.data.contract = G.data.offers[0]
	await get_tree().process_frame
	match n:
		0:
			to_title()
		1:
			to_hq()
		20:
			to_hq()
			ui.go("shop")
		21:
			to_hq()
			ui.go("archive")
			ui.sel = 1
		22:
			to_hq()
			ui.tape_i = 1
			ui.go("tape_view")
		_:
			var lv := n - 2 if n < 30 else n - 30
			G.new_run("career")
			G.run.inv = [{"id": "almond", "n": 2}, {"id": "battery", "n": 3}, {"id": "flare", "n": 1}]
			if lv == 13:
				play.start_home()
			else:
				_enter(lv)
			ui.fade_a = 0.0
			await get_tree().process_frame
			play.title_t = 3.0
			play.event_t = 999.0
			play.arrival_lock = 999.0
			# aim the light at something interesting
			play.player.aim = 0.0
			if n >= 30 and n < 50:
				# showcase: stand somewhere dark, light pointing down a hall, entities ahead
				play.title_t = 0.0
				var lvn: Node2D = play.lvl
				var best := Vector2i(-1, -1)
				for k in 4000:
					var c := Vector2i(randi() % lvn.w, randi() % lvn.h)
					var ok := true
					for d in range(0, 6):
						if lvn.tile(c.x + d, c.y) != 0:
							ok = false
					if ok and lvn.static_light(c.x, c.y) < 0.2 and lvn.static_light(c.x + 4, c.y) < 0.25:
						best = c
						break
				if best.x >= 0:
					play.player.position = lvn.center(best)
					play.cam.position = play.player.position
				var kinds: Array = (G.lv(lv).ents as Dictionary).keys()
				for e in play.ents:
					e.queue_free()
				play.ents = []
				var j := 0
				for k in kinds:
					if k in ["watcher", "crate_mimic"]:
						continue
					var e: Node2D = play.spawn_ent(k, play.player.position + Vector2(40 + j * 22, -14 + (j % 3) * 14))
					e.set_process(false)
					e.dir = PI
					e.alpha = 1.0
					e.queue_redraw()
					j += 1
	for i in 40:
		await get_tree().process_frame
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__tour = 1", true)
