extends RefCounted
## Level generator. make(level_index, seed, extras) returns a level dictionary:
##   w, h, grid (tile types), deco (floor detail per tile), props (baked furniture),
##   fixtures (ceiling lights), objs (interactive things), spawn, spots (entity spawn tiles),
##   sky (open-sky rects), style.

const FLOOR := 0
const WALL := 1
const LOW := 2
const HIGH := 3
const WATER := 4
const HOLE := 5
const VOID := 6
const GLASS := 7
const DEEP := 8

var r := RandomNumberGenerator.new()
var w := 0
var h := 0
var g := PackedByteArray()
var deco := PackedByteArray()
var props: Array = []
var fixtures: Array = []
var objs: Array = []
var sky: Array = []
var spawn := Vector2i(2, 2)
var taken := {}          # tile index -> true (objects/props reserved)
var no_fix := {}         # tiles where fixtures shouldn't go
var lvl := 0
var extras := {}


func make(level: int, seed_v: int, ex: Dictionary = {}) -> Dictionary:
	r.seed = seed_v
	lvl = level
	extras = ex
	var L: Dictionary = G.LEVELS[level]
	w = int(L.w)
	h = int(L.h)
	g = PackedByteArray()
	g.resize(w * h)
	deco = PackedByteArray()
	deco.resize(w * h)
	props = []
	fixtures = []
	objs = []
	sky = []
	taken = {}
	no_fix = {}
	pick_dist = PackedInt32Array()
	match str(L.gen):
		"rooms": _rooms()
		"warehouse": _warehouse()
		"tunnels": _tunnels()
		"garage": _garage()
		"hotel": _hotel()
		"office": _office()
		"mall": _mall()
		"school": _school()
		"facility": _facility()
		"pool": _pool()
		"drained": _drained()
		"run": _run()
		"threshold": _threshold()
		"home": _home()
		"lightsout": _lightsout()
		"kitty": _kitty()
	var special: bool = ["run", "threshold", "home", "drained"].has(str(L.gen))
	if not special:
		_border()
		_connect()
		_cleanup()
		_common(L)
	var reach := _flood(spawn)
	var spots := []
	var far := 0
	for i in w * h:
		if reach[i] > far:
			far = reach[i]
	for i in w * h:
		if reach[i] > maxi(14, far / 4) and g[i] == FLOOR and not taken.has(i):
			spots.append(Vector2i(i % w, i / w))
	return {"w": w, "h": h, "grid": g, "deco": deco, "props": props, "fixtures": fixtures, "objs": objs,
		"spawn": spawn, "spots": spots, "sky": sky, "gen": str(L.gen), "level": level, "dist": reach}


# ================================================================== helpers
func at(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= w or y >= h:
		return WALL
	return g[y * w + x]


func put(x: int, y: int, v: int) -> void:
	if x >= 0 and y >= 0 and x < w and y < h:
		g[y * w + x] = v


func rect(x: int, y: int, rw: int, rh: int, v: int) -> void:
	for yy in range(y, y + rh):
		for xx in range(x, x + rw):
			put(xx, yy, v)


func drect(x: int, y: int, rw: int, rh: int, v: int) -> void:
	for yy in range(y, y + rh):
		for xx in range(x, x + rw):
			if xx >= 0 and yy >= 0 and xx < w and yy < h:
				deco[yy * w + xx] = v


func walls_box(x: int, y: int, rw: int, rh: int, v: int = WALL) -> void:
	for xx in range(x, x + rw):
		put(xx, y, v)
		put(xx, y + rh - 1, v)
	for yy in range(y, y + rh):
		put(x, yy, v)
		put(x + rw - 1, yy, v)


func walkable(v: int) -> bool:
	return v == FLOOR or v == WATER or v == DEEP


func prop(k: String, x: int, y: int, pw: int, ph: int, solid: int = LOW, extra: Dictionary = {}) -> void:
	var p := {"k": k, "x": x, "y": y, "w": pw, "h": ph}
	for key in extra:
		p[key] = extra[key]
	props.append(p)
	for yy in range(y, y + ph):
		for xx in range(x, x + pw):
			if solid >= 0:
				put(xx, yy, solid)
			taken[yy * w + xx] = true


func free_rect(x: int, y: int, rw: int, rh: int) -> bool:
	for yy in range(y, y + rh):
		for xx in range(x, x + rw):
			if at(xx, yy) != FLOOR or taken.has(yy * w + xx):
				return false
	return true


func obj(k: String, x: int, y: int, extra: Dictionary = {}) -> Dictionary:
	var o := {"k": k, "x": x, "y": y}
	for key in extra:
		o[key] = extra[key]
	objs.append(o)
	taken[y * w + x] = true
	return o


func _border() -> void:
	for x in w:
		put(x, 0, WALL)
		put(x, h - 1, WALL)
	for y in h:
		put(0, y, WALL)
		put(w - 1, y, WALL)


## BFS distances over walkable tiles. -1 = unreachable.
func _flood(from: Vector2i) -> PackedInt32Array:
	var dist := PackedInt32Array()
	dist.resize(w * h)
	dist.fill(-1)
	if not walkable(at(from.x, from.y)):
		return dist
	var q := PackedInt32Array([from.y * w + from.x])
	dist[from.y * w + from.x] = 0
	var head := 0
	while head < q.size():
		var i := q[head]
		head += 1
		var x := i % w
		var y := i / w
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = x + d.x
			var ny: int = y + d.y
			if nx < 0 or ny < 0 or nx >= w or ny >= h:
				continue
			var ni := ny * w + nx
			if dist[ni] < 0 and walkable(g[ni]):
				dist[ni] = dist[i] + 1
				q.append(ni)
	return dist


## Carves tunnels so every big walkable region joins the spawn's region.
func _connect() -> void:
	for _pass in 30:
		var dist := _flood(spawn)
		var lone := -1
		# find an unreachable walkable tile
		for i in w * h:
			if dist[i] < 0 and walkable(g[i]):
				lone = i
				break
		if lone < 0:
			return
		# BFS from that tile through anything (except the border) to the nearest reachable tile
		var prev := PackedInt32Array()
		prev.resize(w * h)
		prev.fill(-2)
		var q := PackedInt32Array([lone])
		prev[lone] = -1
		var head := 0
		var hit := -1
		while head < q.size():
			var i := q[head]
			head += 1
			if dist[i] >= 0:
				hit = i
				break
			var x := i % w
			var y := i / w
			var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
			for d in dirs:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx < 1 or ny < 1 or nx >= w - 1 or ny >= h - 1:
					continue
				var ni := ny * w + nx
				if prev[ni] == -2 and g[ni] != VOID:
					prev[ni] = i
					q.append(ni)
		if hit < 0:
			# can't connect: wall it off
			var comp := _region(lone)
			for i in comp:
				g[i] = WALL
			continue
		var c := hit
		while c >= 0:
			if not walkable(g[c]):
				g[c] = FLOOR
				taken.erase(c)
				# don't leave a half prop: remove props covering this tile
				_unprop(c % w, c / w)
			c = prev[c]


func _unprop(x: int, y: int) -> void:
	for p in props.duplicate():
		if x >= p.x and y >= p.y and x < p.x + p.w and y < p.y + p.h:
			for yy in range(p.y, p.y + p.h):
				for xx in range(p.x, p.x + p.w):
					if at(xx, yy) == LOW or at(xx, yy) == HIGH or at(xx, yy) == GLASS:
						put(xx, yy, FLOOR)
					taken.erase(yy * w + xx)
			props.erase(p)


func _region(start: int) -> Array:
	var out := [start]
	var seen := {start: true}
	var head := 0
	while head < out.size():
		var i: int = out[head]
		head += 1
		for d in [1, -1, w, -w]:
			var ni: int = i + d
			if ni >= 0 and ni < w * h and not seen.has(ni) and walkable(g[ni]):
				seen[ni] = true
				out.append(ni)
	return out


## Unreachable bits of floor become wall (so nothing spawns where you can't get).
func _cleanup() -> void:
	var dist := _flood(spawn)
	for i in w * h:
		if dist[i] < 0 and walkable(g[i]):
			g[i] = WALL


func _fixture_grid(step: int, off: int, broken: float, need_floor: bool = true) -> void:
	# whole dark zones (power's been out there for years) plus scattered dead tubes
	var zones := []
	var nz := int(broken * 12.0) + 1
	for i in nz:
		zones.append([Vector2(r.randi_range(0, w), r.randi_range(0, h)), r.randf_range(7.0, 15.0)])
	for y in range(off, h, step):
		for x in range(off, w, step):
			if no_fix.has(y * w + x):
				continue
			if need_floor and not walkable(at(x, y)) and at(x, y) != LOW:
				continue
			var on := r.randf() > broken * 0.5
			for z in zones:
				if Vector2(x, y).distance_to(z[0]) < z[1] and Vector2(x, y).distance_to(Vector2(spawn)) > 6.0:
					on = false
			fixtures.append({"x": x, "y": y, "on": on})


## Picks a reachable free floor tile, preferring far away ones. min_d/max_d are fractions of the farthest distance.
var pick_dist := PackedInt32Array()
var pick_far := 1


func pick(min_f: float, max_f: float, need_wall_n: bool = false) -> Vector2i:
	if pick_dist.size() != w * h:
		pick_dist = _flood(spawn)
		pick_far = 1
		for i in w * h:
			pick_far = maxi(pick_far, pick_dist[i])
	var dist := pick_dist
	var far := pick_far
	var cands := []
	for i in w * h:
		if dist[i] < 0 or g[i] != FLOOR or taken.has(i):
			continue
		var f := float(dist[i]) / far
		if f < min_f or f > max_f:
			continue
		var x := i % w
		var y := i / w
		if need_wall_n and not (at(x, y - 1) == WALL and at(x, y - 2) == WALL and not _has_obj(x, y - 1)):
			continue
		cands.append(Vector2i(x, y))
	if cands.is_empty():
		if need_wall_n:
			return pick(min_f * 0.5, 1.0, false) if min_f > 0.05 else pick(0.0, 1.0, false)
		for i in w * h:
			if dist[i] > 2 and g[i] == FLOOR and not taken.has(i):
				return Vector2i(i % w, i / w)
		return spawn + Vector2i(1, 0)
	return cands[r.randi() % cands.size()]


## Doors and phones sit in the wall above a floor tile (you use them from the floor tile).
func _wall_obj(k: String, p: Vector2i, extra: Dictionary) -> void:
	if not (at(p.x, p.y - 1) == WALL and p.y - 1 > 0):
		# find any reachable floor tile with a wall above it
		if pick_dist.size() != w * h:
			pick(0.0, 1.0)
		var cands := []
		for i in w * h:
			var x := i % w
			var y := i / w
			if pick_dist[i] > 3 and g[i] == FLOOR and not taken.has(i) and y > 1 and at(x, y - 1) == WALL and not _has_obj(x, y - 1):
				cands.append(Vector2i(x, y))
		if not cands.is_empty():
			p = cands[r.randi() % cands.size()]
	if at(p.x, p.y - 1) == WALL and p.y - 1 > 0 and not _has_obj(p.x, p.y - 1):
		obj(k, p.x, p.y - 1, extra)
		taken[p.y * w + p.x] = true
	else:
		# no wall there: stand the door up on its own
		put(p.x, p.y, WALL)
		var o := obj(k, p.x, p.y, extra)
		o.free_standing = true
		pick_dist = PackedInt32Array()


func _has_obj(x: int, y: int) -> bool:
	for o in objs:
		if int(o.x) == x and int(o.y) == y:
			return true
	return false


## Things every normal level gets: exits, mimic doors, phone, crates, items, tape, contract bits.
func _common(L: Dictionary) -> void:
	pick_dist = PackedInt32Array()
	var ents: Dictionary = L.ents
	# exit doors sit in a wall with floor below them
	var n_real := 1 if r.randf() < 0.6 else 2
	for i in n_real:
		var p := pick(0.6, 1.0, true)
		_wall_obj("exit", p, {"mimic": false})
	if lvl >= 1 and lvl <= 8 and r.randf() < 0.14:
		var p := pick(0.3, 1.0, true)
		_wall_obj("exit", p, {"mimic": false, "kitty": true})
	var n_mimic := 0
	if lvl >= 1 and lvl != G.L_KITTY:
		n_mimic = 1 + (1 if r.randf() < 0.25 + lvl * 0.04 else 0)
	if G.diff() == 2:
		n_mimic += 1
	for i in n_mimic:
		var p := pick(0.35, 1.0, true)
		_wall_obj("exit", p, {"mimic": true})
	if L.get("phone", false):
		var p := pick(0.45, 0.85, true)
		_wall_obj("phone", p, {})
	# crates
	var n_crates := 7 + r.randi_range(0, 5)
	var n_cm := int(ents.get("crate_mimic", 0)) + (1 if lvl >= 3 and lvl <= 9 and r.randf() < 0.5 else 0)
	for i in n_crates + n_cm:
		var p := pick(0.08, 1.0)
		obj("crate", p.x, p.y, {"mimic": i >= n_crates, "open": false})
	# loose items
	var pool := ["almond", "almond", "battery", "battery", "battery", "medkit", "flare", "noise", "pills", "salvage", "salvage", "glowstick", "flashbulb"]
	for i in 4 + r.randi_range(0, 3):
		var p := pick(0.1, 1.0)
		obj("item", p.x, p.y, {"id": pool[r.randi() % pool.size()]})
	if r.randf() < 0.12 + lvl * 0.02:
		var p := pick(0.5, 1.0)
		obj("item", p.x, p.y, {"id": ["beacon", "noclip", "golden", "locator"][r.randi() % 4]})
	# tape for this level (if you don't have it yet)
	var tape_i: int = extras.get("tape", -1)
	if tape_i >= 0:
		var p := pick(0.55, 1.0)
		obj("tape", p.x, p.y, {"tape": tape_i})
	if extras.get("blackbox", false):
		var p := pick(0.6, 1.0)
		obj("blackbox", p.x, p.y)
	if extras.get("rescue", false):
		var p := pick(0.6, 1.0)
		obj("rescue_spot", p.x, p.y)
	# ceiling holes for watchers
	for i in int(ents.get("watcher", 0)) * 2 + 1:
		var p := pick(0.15, 1.0)
		obj("ceil_hole", p.x, p.y, {"live": i < int(ents.get("watcher", 0))})
	# make sure the spawn tile itself is clear
	put(spawn.x, spawn.y, FLOOR)


# ================================================================== LEVEL 0: the yellow rooms
func _rooms() -> void:
	rect(0, 0, w, h, FLOOR)
	var cs := 7
	# boundary walls with doorways
	for cy in range(0, h / cs + 1):
		for cx in range(0, w / cs + 1):
			var x0 := cx * cs
			var y0 := cy * cs
			if r.randf() < 0.62:
				_seg(x0, y0, cs, true)
			if r.randf() < 0.62:
				_seg(x0, y0, cs, false)
			if r.randf() < 0.12:
				put(x0 + r.randi_range(2, 5), y0 + r.randi_range(2, 5), WALL)
	# carpet stains
	for i in 60:
		var x := r.randi_range(1, w - 4)
		var y := r.randi_range(1, h - 4)
		drect(x, y, r.randi_range(1, 3), r.randi_range(1, 3), 1)
	# landmarks
	var spots := [Vector2i(8, 8), Vector2i(w - 26, 8), Vector2i(8, h - 26), Vector2i(w - 26, h - 26), Vector2i(w / 2 - 9, h / 2 - 9)]
	spots.shuffle()
	_atrium(spots[0].x, spots[0].y)
	_flooded(spots[1].x, spots[1].y)
	_cubicles(spots[2].x, spots[2].y)
	_office_room(spots[3].x, spots[3].y)
	spawn = Vector2i(w / 2, h / 2)
	rect(spawn.x - 1, spawn.y - 1, 3, 3, FLOOR)
	# lone chairs
	for i in 5:
		var x := r.randi_range(3, w - 4)
		var y := r.randi_range(3, h - 4)
		if at(x, y) == FLOOR:
			obj("chair", x, y)
	_fixture_grid(4, 2, 0.3)


func _seg(x0: int, y0: int, len_: int, horiz: bool) -> void:
	var gap := r.randi_range(1, len_ - 2)
	var gap_w := r.randi_range(1, 2)
	var gap2 := -9
	if r.randf() < 0.3:
		gap2 = r.randi_range(1, len_ - 1)
	for i in len_ + 1:
		if (i >= gap and i < gap + gap_w) or i == gap2:
			continue
		if horiz:
			put(x0 + i, y0, WALL)
		else:
			put(x0, y0 + i, WALL)


func _atrium(x: int, y: int) -> void:
	rect(x, y, 18, 18, FLOOR)
	for yy in range(y + 2, y + 18, 4):
		for xx in range(x + 2, x + 18, 4):
			put(xx, yy, WALL)
	drect(x, y, 18, 18, 2)
	sky.append(Rect2i(x + 1, y + 1, 16, 16))


func _flooded(x: int, y: int) -> void:
	rect(x, y, 14, 12, FLOOR)
	walls_box(x, y, 14, 12)
	put(x + 6, y, FLOOR); put(x + 7, y, FLOOR)
	put(x, y + 5, FLOOR); put(x + 13, y + 6, FLOOR); put(x + 7, y + 11, FLOOR)
	for yy in range(y + 1, y + 11):
		for xx in range(x + 1, x + 13):
			if r.randf() < 0.85:
				put(xx, yy, WATER)


func _cubicles(x: int, y: int) -> void:
	rect(x, y, 18, 16, FLOOR)
	for cy in 3:
		for cx in 4:
			var px := x + 1 + cx * 4
			var py := y + 1 + cy * 5
			# U-shaped partition
			prop("partition", px, py, 3, 1, LOW)
			prop("partition", px, py + 1, 1, 2, LOW)
			if r.randf() < 0.7:
				obj("chair", px + 1, py + 2)
	drect(x, y, 18, 16, 3)


func _office_room(x: int, y: int) -> void:
	rect(x, y, 12, 10, FLOOR)
	walls_box(x, y, 12, 10)
	put(x + 5, y + 9, FLOOR); put(x + 6, y + 9, FLOOR)
	put(x, y + 4, FLOOR)
	prop("desk", x + 2, y + 2, 3, 1, LOW)
	prop("desk", x + 7, y + 2, 3, 1, LOW)
	prop("crt", x + 3, y + 2, 1, 1, -1)
	obj("chair", x + 3, y + 3)
	obj("chair", x + 8, y + 3)
	obj("cabinet", x + 1, y + 1, {"open": false})
	obj("cabinet", x + 10, y + 1, {"open": false})
	obj("cabinet", x + 10, y + 6, {"open": false})
	drect(x + 1, y + 1, 10, 8, 3)


# ================================================================== LEVEL 1: warehouse
func _warehouse() -> void:
	rect(0, 0, w, h, FLOOR)
	# partitions into halls
	var px := r.randi_range(w / 3, w / 2)
	for y in h:
		put(px, y, WALL)
	for i in 4:
		var gy := r.randi_range(3, h - 6)
		rect(px, gy, 1, 3, FLOOR)
	var py := r.randi_range(h / 3, h * 2 / 3)
	for x in range(px, w):
		put(x, py, WALL)
	for i in 3:
		var gx := r.randi_range(px + 3, w - 6)
		rect(gx, py, 3, 1, FLOOR)
	# shelving aisles in the left hall
	for x in range(4, px - 3, 4):
		var y := 3
		while y < h - 6:
			var ln := r.randi_range(6, 13)
			if y + ln > h - 3:
				ln = h - 3 - y
			if ln >= 3:
				prop("shelf", x, y, 1, ln, HIGH)
			y += ln + r.randi_range(2, 4)
	# container yard top-right
	for i in 10:
		var cx := r.randi_range(px + 3, w - 10)
		var cy := r.randi_range(3, py - 6)
		var horiz := r.randf() < 0.5
		var cw := 6 if horiz else 3
		var ch := 3 if horiz else 6
		if free_rect(cx - 1, cy - 1, cw + 2, ch + 2):
			prop("container", cx, cy, cw, ch, HIGH, {"c": r.randi() % 4})
	# bottom-right: loading bay with pallets
	for i in 18:
		var x := r.randi_range(px + 2, w - 4)
		var y := r.randi_range(py + 2, h - 4)
		if free_rect(x - 1, y - 1, 4, 4):
			prop("pallet", x, y, 2, 2, LOW)
	# puddles
	for i in 14:
		var x := r.randi_range(2, w - 5)
		var y := r.randi_range(2, h - 5)
		for yy in range(y, y + r.randi_range(1, 3)):
			for xx in range(x, x + r.randi_range(2, 4)):
				if at(xx, yy) == FLOOR and not taken.has(yy * w + xx):
					put(xx, yy, WATER)
	# floor markings
	for x in range(2, px - 1, 4):
		for y in range(2, h - 2):
			if at(x + 2, y) == FLOOR:
				deco[y * w + x + 2] = 3 if y % 2 == 0 else 0
	for i in 40:
		drect(r.randi_range(1, w - 3), r.randi_range(1, h - 3), 2, 1, 1)
	spawn = Vector2i(2, h / 2)
	rect(1, h / 2 - 1, 3, 3, FLOOR)
	_fixture_grid(6, 3, 0.4)


# ================================================================== LEVEL 2: pipe tunnels
func _tunnels() -> void:
	rect(0, 0, w, h, WALL)
	var cs := 4
	var cw := (w - 2) / cs
	var ch := (h - 2) / cs
	var seen := {}
	var stack := [Vector2i(0, 0)]
	seen[Vector2i(0, 0)] = true
	_carve_cell(0, 0, cs)
	while not stack.is_empty():
		var c: Vector2i = stack.back()
		var nb := []
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n.x >= 0 and n.y >= 0 and n.x < cw and n.y < ch and not seen.has(n):
				nb.append(n)
		if nb.is_empty():
			stack.pop_back()
			continue
		var n: Vector2i = nb[r.randi() % nb.size()]
		seen[n] = true
		_carve_cell(n.x, n.y, cs)
		_carve_between(c, n, cs)
		stack.append(n)
	# extra loops
	for i in cw * ch / 6:
		var a := Vector2i(r.randi_range(0, cw - 2), r.randi_range(0, ch - 2))
		var b: Vector2i = a + ([Vector2i(1, 0), Vector2i(0, 1)][r.randi() % 2])
		_carve_between(a, b, cs)
	# boiler room
	var bx := r.randi_range(w / 2, w - 22)
	var by := r.randi_range(4, h - 20)
	rect(bx, by, 18, 14, FLOOR)
	for i in 4:
		prop("boiler", bx + 2 + i * 4, by + 3, 3, 3, HIGH)
	prop("boiler", bx + 4, by + 9, 3, 3, HIGH)
	prop("boiler", bx + 11, by + 9, 3, 3, HIGH)
	drect(bx, by, 18, 14, 5)
	# holes and steam vents along corridors
	var holes := 0
	var tries := 0
	while holes < 7 and tries < 400:
		tries += 1
		var x := r.randi_range(4, w - 5)
		var y := r.randi_range(4, h - 5)
		if at(x, y) == FLOOR and at(x + 1, y) == FLOOR and absi(x - 3) + absi(y - 3) > 25:
			put(x, y, HOLE)
			taken[y * w + x] = true
			holes += 1
	for i in 16:
		var x := r.randi_range(2, w - 3)
		var y := r.randi_range(2, h - 3)
		if at(x, y) == FLOOR and not taken.has(y * w + x) and absi(x - 3) + absi(y - 3) > 10:
			obj("vent", x, y, {"t": r.randf() * 5.0})
	for i in 80:
		drect(r.randi_range(1, w - 3), r.randi_range(1, h - 3), 1, 1, 1)
	spawn = Vector2i(2, 2)
	_fixture_grid(6, 2, 0.5)


func _carve_cell(cx: int, cy: int, cs: int) -> void:
	rect(1 + cx * cs, 1 + cy * cs, 2, 2, FLOOR)


func _carve_between(a: Vector2i, b: Vector2i, cs: int) -> void:
	var x0 := 1 + mini(a.x, b.x) * cs
	var y0 := 1 + mini(a.y, b.y) * cs
	if a.x != b.x:
		rect(x0, y0, cs + 2, 2, FLOOR)
	else:
		rect(x0, y0, 2, cs + 2, FLOOR)


# ================================================================== LEVEL 3: parking deep
func _garage() -> void:
	rect(0, 0, w, h, FLOOR)
	# pillars
	for y in range(6, h - 2, 9):
		for x in range(6, w - 2, 10):
			rect(x, y, 2, 2, WALL)
	# parking rows: cars between drive lanes
	for row in range(3, h - 8, 9):
		for x in range(2, w - 4, 3):
			if r.randf() < 0.42 and free_rect(x, row + 1, 2, 3) and at(x, row) != WALL:
				prop("car", x, row + 1, 2, 3, LOW, {"c": r.randi() % 6, "alarm": r.randf() < 0.5})
			drect(x, row + 1, 1, 3, 3)
	# low dividers (concrete barriers)
	for i in 10:
		var x := r.randi_range(3, w - 14)
		var y := r.randi_range(3, h - 4)
		if free_rect(x, y, 8, 1):
			prop("barrier", x, y, 8, 1, LOW)
	# stairwells to nowhere
	for i in 4:
		var x := r.randi_range(3, w - 9)
		var y := r.randi_range(3, h - 9)
		if free_rect(x - 1, y - 1, 7, 7):
			walls_box(x, y, 5, 5)
			put(x + 2, y + 4, FLOOR)
			prop("stairs", x + 1, y + 1, 3, 3, LOW)
	# collapsed ceiling: rubble with light coming through
	for i in 3:
		var x := r.randi_range(4, w - 12)
		var y := r.randi_range(4, h - 12)
		sky.append(Rect2i(x, y, 7, 6))
		for k in 7:
			var rx := x + r.randi_range(0, 6)
			var ry := y + r.randi_range(0, 5)
			if free_rect(rx, ry, 1, 1):
				prop("rubble", rx, ry, 1, 1, LOW)
	for i in 50:
		drect(r.randi_range(1, w - 3), r.randi_range(1, h - 3), 2, 1, 1)
	spawn = Vector2i(w / 2, 4)
	rect(spawn.x - 1, spawn.y - 1, 3, 3, FLOOR)
	_fixture_grid(7, 3, 0.45)


# ================================================================== LEVEL 4: hotel vacancy
func _hotel() -> void:
	rect(0, 0, w, h, WALL)
	var cor_rows := []
	var cor_cols := []
	for y in range(4, h - 4, 13):
		cor_rows.append(y)
		rect(1, y, w - 2, 3, FLOOR)
		drect(1, y, w - 2, 3, 4)
	for x in range(5, w - 4, 18):
		cor_cols.append(x)
		rect(x, 1, 3, h - 2, FLOOR)
		drect(x, 1, 3, h - 2, 4)
	# rooms off the corridors
	for y in cor_rows:
		for x in range(2, w - 8, 7):
			for side in [-1, 1]:
				var ry: int = y - 6 if side < 0 else y + 4
				if ry < 1 or ry + 5 > h - 1:
					continue
				if not _all(x, ry, 6, 5, WALL):
					continue
				rect(x + 1, ry + 1, 4, 3, FLOOR)
				var door_x := x + 2 + r.randi_range(0, 1)
				var dy: int = ry + 4 if side < 0 else ry
				if r.randf() < 0.8:
					put(door_x, dy, FLOOR)
					drect(x + 1, ry + 1, 4, 3, 6)
					if r.randf() < 0.6:
						prop("bed", x + 1, ry + 1 if side > 0 else ry + 2, 2, 2, LOW)
					if r.randf() < 0.5:
						obj("hide", x + 4, ry + (1 if side < 0 else 3), {"style": "wardrobe"})
				elif side < 0:
					# a door that doesn't lead anywhere
					obj("fake_door", door_x, dy)
	# grand lobby
	var lx := r.randi_range(10, w - 34)
	var ly := r.randi_range(10, h - 28)
	rect(lx, ly, 26, 18, FLOOR)
	drect(lx, ly, 26, 18, 2)
	drect(lx + 8, ly + 5, 10, 8, 4)
	prop("desk", lx + 9, ly + 2, 8, 1, LOW, {"style": "front"})
	for yy in range(ly + 3, ly + 17, 5):
		put(lx + 3, yy, WALL)
		put(lx + 22, yy, WALL)
	prop("sofa", lx + 5, ly + 13, 3, 1, LOW)
	prop("sofa", lx + 18, ly + 13, 3, 1, LOW)
	prop("plant", lx + 1, ly + 1, 1, 1, LOW)
	prop("plant", lx + 24, ly + 1, 1, 1, LOW)
	spawn = Vector2i(cor_cols[0] + 1, cor_rows[0] + 1)
	# sconces along corridors
	for y in cor_rows:
		for x in range(3, w - 3, 5):
			fixtures.append({"x": x, "y": y + 1, "on": r.randf() > 0.25})
	for x in cor_cols:
		for y in range(3, h - 3, 6):
			fixtures.append({"x": x + 1, "y": y, "on": r.randf() > 0.25})
	for yy in range(ly + 2, ly + 17, 5):
		for xx in range(lx + 3, lx + 25, 6):
			fixtures.append({"x": xx, "y": yy, "on": true})


func _all(x: int, y: int, rw: int, rh: int, v: int) -> bool:
	for yy in range(y, y + rh):
		for xx in range(x, x + rw):
			if at(xx, yy) != v:
				return false
	return true


# ================================================================== LEVEL 5: static office
func _office() -> void:
	rect(0, 0, w, h, FLOOR)
	# structural walls
	for i in 6:
		var horiz := r.randf() < 0.5
		var x := r.randi_range(10, w - 20)
		var y := r.randi_range(10, h - 20)
		var ln := r.randi_range(10, 24)
		for k in ln:
			if k % 9 == 4 or k % 9 == 5:
				continue
			if horiz:
				put(x + k, y, WALL)
			else:
				put(x, y + k, WALL)
	# glass conference rooms
	for i in 4:
		var x := r.randi_range(3, w - 14)
		var y := r.randi_range(3, h - 11)
		if free_rect(x - 1, y - 1, 12, 9):
			walls_box(x, y, 10, 7, GLASS)
			put(x + 4, y + 6, FLOOR)
			put(x + 5, y + 6, FLOOR)
			prop("table", x + 2, y + 2, 6, 2, LOW)
			drect(x + 1, y + 1, 8, 5, 2)
			for k in 3:
				obj("chair", x + 2 + k * 2, y + 1)
	# cubicle clusters
	for i in 30:
		var x := r.randi_range(3, w - 12)
		var y := r.randi_range(3, h - 10)
		if not free_rect(x - 1, y - 1, 11, 9):
			continue
		for cy in 2:
			for cx in 3:
				var px := x + cx * 3
				var py := y + cy * 4
				prop("partition", px, py, 3, 1, LOW)
				prop("partition", px, py + 1, 1, 2, LOW)
				prop("desk", px + 1, py + 1, 2, 1, LOW)
				prop("crt", px + 2, py + 1, 1, 1, -1)
				if r.randf() < 0.35:
					obj("hide", px + 1, py + 1, {"style": "desk"})
				elif r.randf() < 0.5:
					obj("chair", px + 1, py + 2)
	for i in 12:
		var x := r.randi_range(2, w - 3)
		var y := r.randi_range(2, h - 3)
		if at(x, y - 1) == WALL and at(x, y) == FLOOR and not taken.has(y * w + x):
			obj("cabinet", x, y, {"open": false})
	for i in 50:
		drect(r.randi_range(1, w - 3), r.randi_range(1, h - 3), 2, 2, 1)
	spawn = Vector2i(3, 3)
	rect(1, 1, 4, 4, FLOOR)
	_fixture_grid(4, 2, 0.3)


# ================================================================== LEVEL 6: closing time (mall)
func _mall() -> void:
	rect(0, 0, w, h, WALL)
	var c1 := h / 3 - 3
	var c2 := h * 2 / 3 - 3
	rect(1, c1, w - 2, 7, FLOOR)
	rect(1, c2, w - 2, 7, FLOOR)
	var vx := [w / 4, w / 2, w * 3 / 4]
	for x in vx:
		rect(x - 3, 1, 7, h - 2, FLOOR)
	for y in [c1, c2]:
		drect(1, y, w - 2, 7, 2)
		sky.append(Rect2i(4, y + 2, w - 8, 3))
	for x in vx:
		drect(x - 3, 1, 7, h - 2, 2)
	# storefronts on both sides of the concourses
	for y in [c1, c2]:
		for side in [-1, 1]:
			var x := 2
			while x < w - 10:
				var sw := r.randi_range(7, 10)
				var sy: int = y - 8 if side < 0 else y + 7
				if sy < 1 or sy + 8 > h - 1 or not _all(x, sy, sw, 8, WALL):
					x += 2
					continue
				rect(x + 1, sy + 1, sw - 2, 6, FLOOR)
				drect(x + 1, sy + 1, sw - 2, 6, 6)
				var fy: int = sy + 7 if side < 0 else sy
				for xx in range(x + 1, x + sw - 1):
					put(xx, fy, GLASS)
				put(x + sw / 2, fy, FLOOR)
				put(x + sw / 2 - 1, fy, FLOOR)
				prop("sign", x + 1, fy, sw - 2, 1, -1, {"c": r.randi() % 6})
				obj("store", x + sw / 2, sy + 3, {"w": sw})
				if r.randf() < 0.6:
					prop("rack", x + 2, sy + (2 if side > 0 else 4), sw - 4, 1, LOW)
				x += sw
	# fountains at crossings
	for x in vx:
		for y in [c1, c2]:
			if r.randf() < 0.7:
				prop("fountain_rim", x - 2, y + 2, 5, 3, LOW)
				put(x, y + 3, DEEP)
				put(x - 1, y + 3, DEEP)
				put(x + 1, y + 3, DEEP)
				put(x, y + 3, LOW)
	# benches, planters, escalators
	for i in 24:
		var x := r.randi_range(2, w - 4)
		var y: int = [c1 + 1, c1 + 5, c2 + 1, c2 + 5][r.randi() % 4]
		if free_rect(x - 1, y, 4, 1):
			prop(["bench", "planter"][r.randi() % 2], x, y, 2, 1, LOW)
	for x in vx:
		var y := r.randi_range(4, h - 10)
		if free_rect(x - 1, y, 2, 5):
			prop("escalator", x - 1, y, 2, 5, LOW)
	spawn = Vector2i(3, c1 + 3)
	_fixture_grid(5, 2, 0.35)


# ================================================================== LEVEL 7: blue hour (school)
func _school() -> void:
	rect(0, 0, w, h, WALL)
	var rows := []
	var cols := []
	for y in range(3, h - 5, 16):
		rows.append(y)
		rect(1, y, w - 2, 4, FLOOR)
	for x in range(3, w - 5, 22):
		cols.append(x)
		rect(x, 1, 4, h - 2, FLOOR)
	for y in rows:
		drect(1, y, w - 2, 4, 3)
	for x in cols:
		drect(x, 1, 4, h - 2, 3)
	# classrooms between halls
	for ri in rows.size() - 1:
		var y0: int = rows[ri] + 5
		var y1: int = rows[ri + 1] - 1
		for ci in cols.size():
			var x0: int = cols[ci] + 5
			var x1: int = cols[ci + 1] - 1 if ci + 1 < cols.size() else w - 2
			if x1 - x0 < 8 or y1 - y0 < 6:
				continue
			if r.randf() < 0.18:
				# courtyard
				rect(x0, y0, x1 - x0, y1 - y0, FLOOR)
				drect(x0, y0, x1 - x0, y1 - y0, 7)
				sky.append(Rect2i(x0, y0, x1 - x0, y1 - y0))
				prop("tree", (x0 + x1) / 2, (y0 + y1) / 2, 1, 1, HIGH)
				put(x0 + 2, y0 - 1, FLOOR)
				put(x0 + 3, y0 - 1, FLOOR)
				continue
			rect(x0, y0, x1 - x0, y1 - y0, FLOOR)
			drect(x0, y0, x1 - x0, y1 - y0, 6)
			put(x0 + 2, y0 - 1, FLOOR)
			if r.randf() < 0.5:
				put(x1 - 3, y1, FLOOR)
			prop("chalkboard", x0 + 2, y0, x1 - x0 - 4, 1, -1)
			for yy in range(y0 + 3, y1 - 1, 2):
				for xx in range(x0 + 2, x1 - 2, 3):
					prop("sdesk", xx, yy, 1, 1, LOW)
	# lockers along hallway walls (some you can hide in)
	for y in rows:
		for x in range(2, w - 2):
			for side in [-1, 4]:
				var ly: int = y + (0 if side < 0 else 3)
				var wy: int = y - 1 if side < 0 else y + 4
				if at(x, wy) == WALL and at(x, ly) == FLOOR and not taken.has(ly * w + x) and x % 7 != 0 and r.randf() < 0.55:
					if r.randf() < 0.18:
						obj("hide", x, ly, {"style": "locker"})
						put(x, ly, LOW)
					else:
						prop("locker", x, ly, 1, 1, LOW)
	spawn = Vector2i(cols[0] + 1, rows[0] + 1)
	rect(spawn.x - 1, spawn.y - 1, 3, 3, FLOOR)
	_fixture_grid(5, 2, 0.35)


# ================================================================== LEVEL 8: research facility
func _facility() -> void:
	rect(0, 0, w, h, WALL)
	var rows := []
	var cols := []
	for y in range(3, h - 4, 14):
		rows.append(y)
		rect(1, y, w - 2, 3, FLOOR)
		drect(1, y, w - 2, 3, 3)
	for x in range(3, w - 4, 20):
		cols.append(x)
		rect(x, 1, 3, h - 2, FLOOR)
		drect(x, 1, 3, h - 2, 3)
	var kinds := ["lab", "server", "cells", "archive", "lab", "cells"]
	for ri in rows.size() - 1:
		for ci in cols.size():
			var x0: int = cols[ci] + 4
			var x1: int = cols[ci + 1] - 1 if ci + 1 < cols.size() else w - 2
			var y0: int = rows[ri] + 4
			var y1: int = rows[ri + 1] - 1
			if x1 - x0 < 8 or y1 - y0 < 6:
				continue
			var k: String = kinds[r.randi() % kinds.size()]
			rect(x0, y0, x1 - x0, y1 - y0, FLOOR)
			drect(x0, y0, x1 - x0, y1 - y0, 2)
			put(x0 + 2, y0 - 1, FLOOR)
			put(x0 + 3, y0 - 1, FLOOR)
			if r.randf() < 0.6:
				put(x1 - 3, y1, FLOOR)
			match k:
				"lab":
					for yy in range(y0 + 2, y1 - 1, 3):
						prop("bench", x0 + 2, yy, x1 - x0 - 4, 1, LOW, {"lab": true})
					obj("cabinet", x1 - 1, y0, {"open": false})
				"server":
					for xx in range(x0 + 1, x1 - 1, 3):
						prop("server", xx, y0 + 1, 1, y1 - y0 - 3, HIGH)
				"archive":
					for xx in range(x0 + 1, x1 - 1, 3):
						prop("shelf", xx, y0 + 1, 1, y1 - y0 - 3, HIGH)
					obj("cabinet", x0, y1 - 1, {"open": false})
				"cells":
					var n := (x1 - x0) / 5
					for i in n:
						var cx: int = x0 + i * 5
						walls_box(cx, y0, 5, 5)
						for xx in range(cx + 1, cx + 4):
							put(xx, y0 + 4, GLASS)
						put(cx + 2, y0 + 4, FLOOR if r.randf() < 0.5 else GLASS)
						drect(cx + 1, y0 + 1, 3, 3, 5)
						obj("cell", cx + 2, y0 + 2)
	spawn = Vector2i(cols[0] + 1, rows[0] + 1)
	_fixture_grid(4, 2, 0.45)


# ================================================================== LEVEL 9: the poolrooms
func _pool() -> void:
	rect(0, 0, w, h, FLOOR)
	# vaulted tunnels: walls with arches
	for i in 10:
		var horiz := r.randf() < 0.5
		var x := r.randi_range(6, w - 26)
		var y := r.randi_range(6, h - 26)
		var ln := r.randi_range(12, 22)
		for k in ln:
			if horiz:
				put(x + k, y, WALL)
				put(x + k, y + 4, WALL)
			else:
				put(x, y + k, WALL)
				put(x + 4, y + k, WALL)
		if horiz:
			rect(x + ln / 2, y, 2, 1, FLOOR)
		else:
			rect(x, y + ln / 2, 1, 2, FLOOR)
	# pillar pools
	for i in 9:
		var x := r.randi_range(3, w - 14)
		var y := r.randi_range(3, h - 12)
		var pw := r.randi_range(6, 11)
		var ph := r.randi_range(5, 8)
		rect(x, y, pw, ph, WATER)
		rect(x + 1, y + 1, pw - 2, ph - 2, DEEP)
		for yy in range(y, y + ph, 3):
			put(x, yy, WALL)
			put(x + pw - 1, yy, WALL)
	# grand natatorium
	var nx := r.randi_range(w / 2 - 18, w / 2 - 8)
	var ny := r.randi_range(h / 2 - 16, h / 2 - 6)
	rect(nx, ny, 30, 26, FLOOR)
	walls_box(nx, ny, 30, 26)
	put(nx + 14, ny, FLOOR); put(nx + 15, ny, FLOOR)
	put(nx, ny + 12, FLOOR); put(nx, ny + 13, FLOOR)
	put(nx + 29, ny + 12, FLOOR); put(nx + 15, ny + 25, FLOOR)
	rect(nx + 4, ny + 4, 22, 18, WATER)
	rect(nx + 5, ny + 5, 20, 16, DEEP)
	for yy in range(ny + 3, ny + 23, 4):
		put(nx + 2, yy, WALL)
		put(nx + 27, yy, WALL)
	obj("drain", nx + 15, ny + 13)
	sky.append(Rect2i(nx + 1, ny + 1, 28, 24))
	for i in 10:
		sky.append(Rect2i(r.randi_range(2, w - 12), r.randi_range(2, h - 10), r.randi_range(4, 9), r.randi_range(3, 6)))
	spawn = Vector2i(3, 3)
	rect(1, 1, 5, 5, FLOOR)
	_fixture_grid(5, 2, 0.05, false)
	# a calm place: lots of almond water
	for i in 5:
		var p := Vector2i(r.randi_range(2, w - 3), r.randi_range(2, h - 3))
		if at(p.x, p.y) == FLOOR:
			obj("item", p.x, p.y, {"id": "almond"})


# ================================================================== secret: drained
func _drained() -> void:
	rect(0, 0, w, h, WALL)
	rect(2, 2, w - 4, h - 4, FLOOR)
	# the pool basin (lower floor, tile pattern)
	drect(6, 8, w - 12, h - 14, 5)
	drect(6, h - 20, w - 12, 14, 8)   # the deep end
	# lane lines
	for x in range(10, w - 8, 6):
		drect(x, 10, 1, h - 18, 9)
	# ladders/rim
	drect(2, 2, w - 4, 5, 2)
	for i in 4:
		var p: Vector2i = [Vector2i(5, 5), Vector2i(w - 6, 5), Vector2i(4, h / 2), Vector2i(w - 5, h / 2)][i]
		obj("pump", p.x, p.y, {"on": false, "i": i})
	for x in range(4, w - 4, 8):
		put(x, 7, WALL)
	spawn = Vector2i(w / 2, 4)
	obj("exit", w / 2, 1, {"mimic": false, "hidden": true})
	_fixture_grid(7, 3, 0.3, false)
	var tape_i: int = extras.get("tape", -1)
	if tape_i >= 0:
		obj("tape", w - 8, h - 6, {"tape": tape_i})
	obj("item", 8, 4, {"id": "battery"})
	obj("item", w - 9, 4, {"id": "flare"})
	obj("item", w / 2 + 3, 4, {"id": "almond"})


# ================================================================== level !: run
func _run() -> void:
	rect(0, 0, w, h, WALL)
	rect(1, 2, w - 2, 9, FLOOR)
	drect(1, 2, w - 2, 9, 3)
	for x in range(10, w - 6, 20):
		put(x, 2, WALL); put(x, 10, WALL)
		put(x + 1, 2, WALL); put(x + 1, 10, WALL)
	# alcoves
	for x in range(25, w - 10, 33):
		var top := r.randf() < 0.5
		rect(x, 0 if top else 11, 3, 2, FLOOR)
		put(x + 1, 0 if top else 12, WALL)
		if top:
			put(x, 0, WALL); put(x + 2, 0, WALL)
		else:
			put(x, 12, WALL); put(x + 2, 12, WALL)
	# debris to dodge
	var x := 22
	while x < w - 12:
		var y := r.randi_range(3, 9)
		var dl := r.randi_range(1, 3)
		for k in dl:
			if at(x, y + k) == FLOOR and y + k <= 9:
				prop("rubble", x, y + k, 1, 1, LOW)
		x += r.randi_range(5, 10)
	spawn = Vector2i(4, 6)
	var tape_i: int = extras.get("tape", -1)
	if tape_i >= 0:
		obj("tape", 25 + 33 * 3 + 1, 1 if at(25 + 33 * 3 + 1, 1) == FLOOR else 11, {"tape": tape_i})
	obj("exit", w - 2, 6, {"mimic": false, "side": true})
	put(w - 2, 6, WALL)
	for xx in range(3, w - 2, 5):
		fixtures.append({"x": xx, "y": 6, "on": true})


# ================================================================== the threshold
func _threshold() -> void:
	rect(0, 0, w, h, VOID)
	var cx := w / 2
	rect(cx - 4, 18, 8, h - 20, FLOOR)
	drect(cx - 4, 18, 8, h - 20, 2)
	# plaza at the top
	rect(cx - 14, 4, 28, 16, FLOOR)
	drect(cx - 14, 4, 28, 16, 4)
	drect(cx - 3, 6, 6, 12, 2)
	# colossal arches
	for y in range(26, h - 6, 14):
		put(cx - 5, y, WALL)
		put(cx + 4, y, WALL)
	for y in [6, 10, 14]:
		put(cx - 12, y, WALL)
		put(cx + 11, y, WALL)
	# the Door
	rect(cx - 1, 5, 2, 1, WALL)
	obj("the_door", cx - 1, 5)
	spawn = Vector2i(cx, h - 4)
	obj("item", cx + 2, h - 30, {"id": "almond"})


# ================================================================== home (nightmares)
func _home() -> void:
	rect(0, 0, w, h, WALL)
	# bedroom
	rect(2, 2, 10, 8, FLOOR)
	# living room
	rect(14, 2, 18, 12, FLOOR)
	# kitchen
	rect(2, 12, 10, 10, FLOOR)
	# hallway / bathroom
	rect(14, 16, 18, 6, FLOOR)
	put(12, 5, FLOOR); put(13, 5, FLOOR)
	put(6, 10, FLOOR); put(6, 11, FLOOR)
	put(12, 18, FLOOR); put(13, 18, FLOOR)
	put(22, 14, FLOOR); put(22, 15, FLOOR); put(23, 14, FLOOR); put(23, 15, FLOOR)
	drect(2, 2, 10, 8, 6)
	drect(14, 2, 18, 12, 4)
	drect(2, 12, 10, 10, 2)
	drect(14, 16, 18, 6, 2)
	prop("bed", 3, 3, 3, 4, LOW)
	prop("sofa", 18, 10, 6, 1, LOW)
	prop("tv", 19, 3, 4, 1, LOW)
	prop("counter", 2, 12, 10, 1, LOW)
	prop("table", 5, 16, 3, 2, LOW)
	prop("tub", 27, 18, 4, 3, LOW)
	obj("hide", 10, 3, {"style": "wardrobe"})
	obj("front_door", 30, 13)
	spawn = Vector2i(7, 5)
	for p in [Vector2i(7, 6), Vector2i(23, 7), Vector2i(7, 17), Vector2i(20, 18)]:
		fixtures.append({"x": p.x, "y": p.y, "on": r.randf() < 0.5})


# ================================================================== secret: lights out
func _lightsout() -> void:
	_rooms_base()
	for i in 40:
		drect(r.randi_range(1, w - 4), r.randi_range(1, h - 4), r.randi_range(1, 3), r.randi_range(1, 3), 1)
	spawn = Vector2i(w / 2, h / 2)
	rect(spawn.x - 1, spawn.y - 1, 3, 3, FLOOR)
	for i in 8:
		var p := Vector2i(r.randi_range(3, w - 4), r.randi_range(3, h - 4))
		if at(p.x, p.y) == FLOOR:
			obj("item", p.x, p.y, {"id": "battery" if i % 2 == 0 else "glowstick"})


func _rooms_base() -> void:
	rect(0, 0, w, h, FLOOR)
	var cs := 6
	for cy in range(0, h / cs + 1):
		for cx in range(0, w / cs + 1):
			if r.randf() < 0.66:
				_seg(cx * cs, cy * cs, cs, true)
			if r.randf() < 0.66:
				_seg(cx * cs, cy * cs, cs, false)


# ================================================================== secret: level 974
func _kitty() -> void:
	rect(0, 0, w, h, WALL)
	for i in 9:
		var x := r.randi_range(2, w - 16)
		var y := r.randi_range(2, h - 13)
		rect(x, y, r.randi_range(8, 14), r.randi_range(6, 11), FLOOR)
	for i in 14:
		var a := Vector2i(r.randi_range(3, w - 4), r.randi_range(3, h - 4))
		var b := Vector2i(r.randi_range(3, w - 4), r.randi_range(3, h - 4))
		rect(mini(a.x, b.x), a.y, absi(a.x - b.x) + 1, 2, FLOOR)
		rect(b.x, mini(a.y, b.y), 2, absi(a.y - b.y) + 1, FLOOR)
	for i in 60:
		drect(r.randi_range(1, w - 3), r.randi_range(1, h - 3), 2, 2, 4)
	for i in 10:
		var x := r.randi_range(2, w - 4)
		var y := r.randi_range(2, h - 4)
		if free_rect(x, y, 2, 2):
			prop("catbed", x, y, 2, 2, LOW)
	for i in 8:
		var x := r.randi_range(2, w - 3)
		var y := r.randi_range(2, h - 3)
		if at(x, y) == FLOOR:
			obj("item", x, y, {"id": "almond"})
	spawn = Vector2i(2, 2)
	for y in range(1, h - 1):
		for x in range(1, w - 1):
			if at(x, y) == FLOOR:
				spawn = Vector2i(x, y)
				break
		if at(spawn.x, spawn.y) == FLOOR and spawn != Vector2i(2, 2):
			break
	_fixture_grid(5, 2, 0.0)
