extends Node
## Headless checks:  godot --headless --path . -- --autotest
## Uses the TEST_ONLY save (G.test_mode), never the real one.

const GenScript := preload("res://scripts/gen.gd")
var fails := 0
var passes := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passes += 1
	else:
		fails += 1
		print("FAIL: ", what)


func _ready() -> void:
	await get_tree().process_frame
	G.delete_test_save()
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7)
	if only == "" or only == "gen":
		_gen_tests()
	if only == "" or only == "data":
		_data_tests()
	if only == "" or only == "play":
		await _play_tests()
	print("TESTS: %d passed, %d failed" % [passes, fails])
	G.delete_test_save()
	get_tree().quit(1 if fails > 0 else 0)


func _gen_tests() -> void:
	var t0 := Time.get_ticks_msec()
	for li in G.LEVELS.size():
		var seeds := [1, 2, 3, 77, 4242]
		if OS.get_cmdline_user_args().has("--many"):
			seeds = range(100, 140)
		for s in seeds:
			var g := GenScript.new()
			var d := g.make(li, s, {"tape": 0, "blackbox": true, "rescue": true})
			var w: int = d.w
			var grid: PackedByteArray = d.grid
			var dist: PackedInt32Array = d.dist
			var sp: Vector2i = d.spawn
			var name := "%s seed %d" % [G.LEVELS[li].key, s]
			ok(grid[sp.y * w + sp.x] == 0, name + ": spawn is floor")
			var exits := 0
			for o in d.objs:
				var below: int = (int(o.y) + 1) * w + int(o.x)
				var here: int = int(o.y) * w + int(o.x)
				match str(o.k):
					"exit":
						if o.get("side", false):
							ok(dist[here - 1] >= 0, name + ": side exit reachable")
						elif not o.get("hidden", false) or true:
							ok(dist[below] >= 0 or dist[here] >= 0, name + ": exit reachable at %d,%d" % [o.x, o.y])
						if not o.get("mimic", false):
							exits += 1
					"phone":
						ok(dist[below] >= 0, name + ": phone reachable")
					"tape", "blackbox", "item", "crate", "rescue_spot":
						ok(dist[here] >= 0, name + ": %s reachable" % o.k)
					"the_door":
						ok(dist[below] >= 0 or dist[below + 1] >= 0, name + ": the Door reachable")
			if li != G.L_HOME and li != G.L_END and li != G.L_POOL:
				ok(exits >= 1, name + ": has a real exit")
			if li < G.ORDER and li != G.L_RUN and li != G.L_END:
				ok((d.spots as Array).size() > 20, name + ": has entity spawn spots (%d)" % (d.spots as Array).size())
	print("gen: %d ms" % (Time.get_ticks_msec() - t0))
	# poolrooms always has a drain, and it's reachable (swimming)
	for s in [1, 2, 3]:
		var d := GenScript.new().make(G.L_POOL, s)
		var found := false
		for o in d.objs:
			if o.k == "drain":
				found = d.dist[int(o.y) * int(d.w) + int(o.x)] >= 0
		ok(found, "poolrooms drain reachable seed %d" % s)


func _data_tests() -> void:
	G.new_data()
	ok(G.rank() == 0, "starts as Trainee")
	G.add_xp(600)
	ok(G.rank() == 2, "600xp = Recovery Specialist")
	G.make_offers()
	ok((G.data.offers as Array).size() == 3, "three contract offers")
	var b := G.bulletin()
	ok(not b.is_empty() and int(b.chits) > 0, "bulletin has pay")
	# pay math
	G.data.loadout = [{"id": "almond", "n": 2}]
	G.new_run("career")
	ok((G.run.inv as Array).size() == 1, "loadout goes into the pack")
	G.run.levels = [0, 1, 2]
	G.run.filmed = {"smiler": true}
	G.data.filmed = {"smiler": 1}
	G.run.salvage = 2
	var pay := G.run_pay()
	ok(int(pay.total) == 40 + 60 + 80 + 100 + 30, "run pay adds up (%d)" % int(pay.total))
	var before := int(G.data.chits)
	var alm := G.store_count("almond")
	var res := G.finish_run("dead")
	ok(int(res.total) == int(310 * 0.3), "death pays 30%% (%d)" % int(res.total))
	ok(int(G.data.chits) == before + int(res.total), "chits paid")
	ok(G.store_count("almond") == alm, "pack lost on death")
	# extract keeps the pack
	G.data.loadout = [{"id": "battery", "n": 3}]
	var bat := G.store_count("battery")
	G.new_run("career")
	G.finish_run("extract")
	ok(G.store_count("battery") == bat + 3, "pack returns to storage on extraction")
	ok(G.data.haunted, "extracting before escaping makes you haunted")
	ok(G.nightmare_chance() > 0.0, "nightmare chance after extraction")
	G.new_run("career")
	G.finish_run("escape")
	ok(G.data.director and not G.data.haunted, "escaping lifts the haunting and makes you Director")
	ok(G.nightmare_chance() == 0.0, "no nightmares after escaping")
	# save + load round trip
	G.data.chits = 4321
	G.data.tapes = [3, 5]
	G.save_game()
	G.new_data()
	ok(G.load_game(), "load works")
	ok(int(G.data.chits) == 4321 and (G.data.tapes as Array).has(5), "save round trip")
	ok(G.save_path().contains("TEST_ONLY"), "tests use the TEST_ONLY save")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _play_tests() -> void:
	var main: Node = G.main
	G.new_data()
	G.data.loadout = [{"id": "flare", "n": 2}, {"id": "noise", "n": 1}, {"id": "almond", "n": 2}]
	G.make_offers()
	G.data.contract = {"kind": "film", "target": "stalker", "level": 0, "text": "Film a Stalker.", "chits": 100, "xp": 50, "n": 1}
	G.new_run("career")
	main._enter(0)
	await _frames(5)
	var play: Node = G.play
	ok(play.lvl != null and play.player != null, "level 0 started")
	ok(play.ents.size() > 3, "entities spawned on level 0 (%d)" % play.ents.size())
	# walk around, toggle things, use items
	Input.action_press("right")
	Input.action_press("sprint")
	await _frames(40)
	Input.action_release("sprint")
	Input.action_release("right")
	play.use_item(0)
	ok(play.flares.size() == 1, "flare lit")
	play.use_item(1)
	ok(play.lures.size() == 1, "noise maker thrown")
	Input.action_press("film")
	await _frames(30)
	Input.action_release("film")
	ok(float(G.run.battery) < 100.0, "battery drains")
	# filming credit
	play._filmed("stalker", Vector2.ZERO)
	ok((G.run.filmed as Dictionary).has("stalker") and G.run.contract_done, "filming completes a film contract")
	# every level builds and runs
	for li in G.LEVELS.size():
		if li == G.L_HOME:
			continue
		var t0 := Time.get_ticks_msec()
		play.start_level(li)
		var build_ms := Time.get_ticks_msec() - t0
		play.arrival_lock = 0.0
		Input.action_press("down")
		var t1 := Time.get_ticks_msec()
		await _frames(30)
		var frame_ms := (Time.get_ticks_msec() - t1) / 30.0
		Input.action_release("down")
		ok(play.lvl.w > 0, "level %s runs" % G.LEVELS[li].key)
		print("level %-8s build %4d ms   frame %.1f ms   ents %d" % [G.LEVELS[li].key, build_ms, frame_ms, play.ents.size()])
		G.run.hp = 100.0
	# secret levels: a kitty door takes you to Level 974, and its exit takes you on to where you were going
	play.start_level(2)
	await _frames(2)
	play.take_exit({"k": "exit", "mimic": false, "kitty": true, "x": 1, "y": 1})
	await _frames(70)
	ok(play.level_i == G.L_KITTY, "kitty door goes to Level 974")
	ok(play.ents.filter(func(e): return e.kind == "kitten").size() > 0, "kittens in Level 974")
	play.take_exit({"k": "exit", "mimic": false, "x": 1, "y": 1})
	await _frames(70)
	ok(play.level_i == 3, "Level 974's exit goes on to Level 3 (now %d)" % play.level_i)
	G.run.return_to = 5
	play.start_level(G.L_DARK)
	await _frames(2)
	play.take_exit({"k": "exit", "mimic": false, "x": 1, "y": 1})
	await _frames(70)
	ok(play.level_i == 5, "Lights Out returns you to the level you were headed for")
	# exits move you on
	play.start_level(0)
	await _frames(2)
	var real := {}
	for o in play.lvl.L.objs:
		if o.k == "exit" and not o.mimic:
			real = o
	play.take_exit(real)
	await _frames(70)
	ok(play.level_i == 1, "exit door goes to Level 1 (now %d)" % play.level_i)
	ok((G.run.levels as Array).has(1), "level 1 surveyed for pay")
	# mimic door throws you back
	var mim := {"k": "exit", "mimic": true, "x": 1, "y": 1}
	play.take_exit(mim)
	await _frames(70)
	ok(play.level_i == 0, "door mimic throws you back to Level 0 (now %d)" % play.level_i)
	# drain -> drained -> boss
	play.start_level(G.L_DRAINED)
	await _frames(3)
	ok(play.boss != null, "the Deep End spawns")
	for i in 4:
		if is_instance_valid(play.boss):
			play.boss.damage_boss(25.0)
	await _frames(2)
	var shown := false
	for o in play.lvl.L.objs:
		if o.k == "exit":
			shown = not o.get("hidden", false)
	ok(shown, "beating the boss opens the exit")
	# death
	play.start_level(2)
	await _frames(2)
	G.run.inv = []
	G.run.hp = 0.0
	await _frames(5)
	ok(play.player.dead, "you can die")
	await get_tree().create_timer(2.6).timeout
	await _frames(3)
	ok(G.mode == "debrief" and G.ui.screen == "debrief", "death goes to the debrief")
	# golden almond saves you
	G.new_run("career")
	G.run.inv = [{"id": "golden", "n": 1}]
	main._enter(0)
	await _frames(3)
	G.run.hp = 0.0
	await _frames(3)
	ok(not play.player.dead and float(G.run.hp) > 50.0, "Golden Almond Water revives you")
	# nightmare night
	play.start_home()
	await _frames(5)
	var nm: Array = play.ents.filter(func(e): return e.kind == "nightmare")
	ok(nm.size() == 1, "a Nightmare comes home with you")
	# menus build without errors
	G.mode = "hq"
	for s in ["hq", "deploy", "contracts", "shop", "gear", "pack", "tapes", "archive", "records", "settings", "title"]:
		G.ui.go(s, false)
		ok(G.ui.rows.size() > 0, "menu %s has rows" % s)
		await _frames(2)
	# buying
	G.data.chits = 500
	G.ui.go("shop", false)
	G.ui._activate(0)
	ok(G.store_count("almond") >= 1 and int(G.data.chits) == 485, "buy almond water")
	G.ui.go("gear", false)
	G.ui._activate(1)
	ok(G.gear("cell") == 1, "buy a battery upgrade")
