extends Node2D
## Draws a level (baked into big textures), runs its lights (ceiling fixtures, flicker,
## blackouts, flashlight, flares) and answers questions: is this solid, can A see B, how lit is it.

const T := 16
const FLOOR := 0
const WALL := 1
const LOW := 2
const HIGH := 3
const WATER := 4
const HOLE := 5
const VOID := 6
const GLASS := 7
const DEEP := 8
const CELL := 8          # light map resolution (px)

var L: Dictionary = {}
var w := 0
var h := 0
var grid := PackedByteArray()
var deco := PackedByteArray()
var style := "rooms"
var info: Dictionary = {}
var chunks: Array = []
var base := PackedFloat32Array()     # baked fixture light per tile
var dom := PackedInt32Array()        # which fixture lights this tile
var skyl := PackedFloat32Array()
var fix_on := PackedFloat32Array()   # current brightness of each fixture 0..1
var fix_flick := PackedFloat32Array()
var explored := PackedByteArray()
var walk_total := 1
var explored_n := 0
var astar: AStarGrid2D
var prop_at := {}                    # tile index -> prop
var t := 0.0
var blackouts: Array = []            # {c: Vector2, r: float, t: float}
var dim_spots: Array = []            # {c, r} from Flickers, this frame
var flicker_burst := 0.0             # Closing Time: lights stutter, mannequins move

# light map for the visible area
var cx0 := 0
var cy0 := 0
var cw := 0
var ch := 0
var light := PackedFloat32Array()
var dark_img: Image
var dark_tex: ImageTexture
var dark_sprite: Sprite2D
var dark_bytes := PackedByteArray()
var amb := 0.05
var dark_col := Color.BLACK
var ceiling: Node2D
var glow: Node2D

const STY := {
	"rooms": {"f": {0: ["carpet", "8a7a3e"], 1: ["carpet", "6c5c28"], 2: ["carpet", "a08e4a"], 3: ["carpet", "6a6658"]},
		"face": ["wallpaper", "c9b45a"], "top": "4a4220", "water": "6a7048"},
	"warehouse": {"f": {0: ["concrete", "5c5e60"], 1: ["concrete", "44464a"], 3: ["vline", "5c5e60", "b8a030"]},
		"face": ["block", "6a6c70"], "top": "2a2c30", "water": "3a4a58"},
	"tunnels": {"f": {0: ["grate", "4c3e34"], 1: ["grate", "5a3a24"], 5: ["tile", "5a5048"]},
		"face": ["pipes", "6a4a30"], "top": "24160e", "water": "4a3a30"},
	"garage": {"f": {0: ["asphalt", "4a4844"], 1: ["asphalt", "38362f"], 3: ["vline", "4a4844", "c8c4b4"]},
		"face": ["block", "6e685c"], "top": "2a2824", "water": "3a3a38"},
	"hotel": {"f": {0: ["carpet", "5a1a20"], 2: ["marble", "c8bca8"], 4: ["runner", "6a1820"], 6: ["carpet", "8a7a68"]},
		"face": ["damask", "6a2228"], "top": "240a0c", "water": "4a3038"},
	"office": {"f": {0: ["ctile", "4a5258"], 1: ["ctile", "3a4248"], 2: ["wood", "6a5038"]},
		"face": ["panel", "b8b8a8"], "top": "38383a", "water": "4a5a60"},
	"mall": {"f": {0: ["tile", "b0a490"], 2: ["tile", "c8bca8"], 6: ["wood", "6a4a38"]},
		"face": ["store", "7a6a8a"], "top": "241e2c", "water": "4a90a8"},
	"school": {"f": {0: ["lino", "6a7888"], 3: ["checker", "7a8898"], 6: ["wood", "7a5a3a"], 7: ["grass", "3a5a3a"]},
		"face": ["cinder", "8a98b0"], "top": "1e2638", "water": "3a5070"},
	"facility": {"f": {0: ["tile", "7a8484"], 2: ["tile", "9aa4a4"], 3: ["tile", "6a7878"], 5: ["grate", "3a4444"]},
		"face": ["lab", "aab6b6"], "top": "1a2424", "water": "3a6870"},
	"pool": {"f": {0: ["ptile", "d4e0e2"], 1: ["ptile", "c4d2d4"]},
		"face": ["ptile", "c4d6da"], "top": "7a949c", "water": "62c4d4"},
	"drained": {"f": {0: ["ptile", "a8b6b6"], 2: ["ptile", "c0cccc"], 5: ["ptile", "7a9090"], 8: ["ptile", "4a6262"], 9: ["ptile", "2a4a6a"]},
		"face": ["ptile", "9aaaaa"], "top": "3a4a4c", "water": "3a7a8a"},
	"run": {"f": {0: ["concrete", "4a1814"], 3: ["concrete", "52201a"]},
		"face": ["block", "5a1a16"], "top": "1a0606", "water": "3a1010"},
	"threshold": {"f": {0: ["stone", "c0a088"], 2: ["stone", "d8bca0"], 4: ["stone", "b08878"]},
		"face": ["stone", "c8a890"], "top": "8a6a60", "water": "4a3050"},
	"lightsout": {"f": {0: ["carpet", "3a3a36"], 1: ["carpet", "2a2a26"]},
		"face": ["panel", "5a5a56"], "top": "141414", "water": "2a2a30"},
	"kitty": {"f": {0: ["carpet", "e8b8d0"], 4: ["carpet", "d0a0e0"]},
		"face": ["home", "f0c8dc"], "top": "8a5a7a", "water": "a0d0f0"},
	"home": {"f": {0: ["wood", "5a4030"], 2: ["tile", "a8a8a0"], 4: ["carpet", "5a5a70"], 6: ["carpet", "4a5060"]},
		"face": ["home", "8a8a9a"], "top": "202028", "water": "4a5060"},
}


func _ready() -> void:
	ceiling = Node2D.new()
	ceiling.z_index = 3
	ceiling.draw.connect(_draw_ceiling)
	dark_sprite = Sprite2D.new()
	dark_sprite.centered = false
	dark_sprite.z_index = 30
	dark_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	glow = Node2D.new()
	glow.z_index = 40
	glow.draw.connect(_draw_glow)


func attach_layers(parent: Node) -> void:
	for n in [ceiling, dark_sprite, glow]:
		if n.get_parent():
			n.get_parent().remove_child(n)
		parent.add_child(n)


# ================================================================== build
func build(data: Dictionary) -> void:
	L = data
	w = int(data.w)
	h = int(data.h)
	grid = data.grid
	deco = data.deco
	style = str(data.gen)
	info = G.LEVELS[int(data.level)]
	amb = float(info.amb)
	dark_col = info.dark
	for c in chunks:
		c.queue_free()
	chunks = []
	prop_at = {}
	for p in data.props:
		for yy in range(int(p.y), int(p.y) + int(p.h)):
			for xx in range(int(p.x), int(p.x) + int(p.w)):
				prop_at[yy * w + xx] = p
	_bake_image()
	_bake_light()
	explored = PackedByteArray()
	explored.resize(w * h)
	explored_n = 0
	walk_total = 0
	for i in w * h:
		if _walk(grid[i]):
			walk_total += 1
	walk_total = maxi(1, walk_total)
	astar = AStarGrid2D.new()
	astar.region = Rect2i(0, 0, w, h)
	astar.cell_size = Vector2(1, 1)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.update()
	for i in w * h:
		if not _walk(grid[i]):
			astar.set_point_solid(Vector2i(i % w, i / w), true)
		elif grid[i] == WATER or grid[i] == DEEP:
			astar.set_point_weight_scale(Vector2i(i % w, i / w), 2.0)
	blackouts = []
	t = 0.0
	queue_redraw()


func _walk(v: int) -> bool:
	return v == FLOOR or v == WATER or v == DEEP


func tile(x: int, y: int) -> int:
	if x < 0 or y < 0 or x >= w or y >= h:
		return WALL
	return grid[y * w + x]


func solid_px(p: Vector2) -> bool:
	var v := tile(int(floor(p.x / T)), int(floor(p.y / T)))
	return not (v == FLOOR or v == WATER or v == DEEP or v == HOLE)


func opaque(x: int, y: int) -> bool:
	var v := tile(x, y)
	return v == WALL or v == HIGH


func tile_of(p: Vector2) -> Vector2i:
	return Vector2i(int(floor(p.x / T)), int(floor(p.y / T)))


func center(tl: Vector2i) -> Vector2:
	return Vector2(tl.x * T + T * 0.5, tl.y * T + T * 0.5)


## Line of sight between two points (walls and tall things block it).
func los(a: Vector2, b: Vector2) -> bool:
	var d := b - a
	var n := int(ceil(d.length() / 6.0))
	if n <= 1:
		return true
	var ta := tile_of(a)
	var tb := tile_of(b)
	for i in range(1, n):
		var p := a + d * (float(i) / n)
		var tl := tile_of(p)
		if tl != ta and tl != tb and opaque(tl.x, tl.y):
			return false
	return true


## Path for chasers (tile coords). Empty if none.
func path(from: Vector2, to: Vector2) -> Array:
	var a := tile_of(from)
	var b := tile_of(to)
	if not astar.region.has_point(a) or not astar.region.has_point(b):
		return []
	if astar.is_point_solid(b):
		b = _near_open(b)
	if astar.is_point_solid(a):
		a = _near_open(a)
	var ids := astar.get_id_path(a, b, true)
	var out := []
	for p in ids:
		out.append(center(p))
	return out


func _near_open(p: Vector2i) -> Vector2i:
	for rr in range(1, 4):
		for dy in range(-rr, rr + 1):
			for dx in range(-rr, rr + 1):
				var q := p + Vector2i(dx, dy)
				if astar.region.has_point(q) and not astar.is_point_solid(q):
					return q
	return p


# ================================================================== baking the picture
var _cache := {}
var _rng := RandomNumberGenerator.new()


func _bake_image() -> void:
	_cache = {}
	var img := Image.create(w * T, h * T, false, Image.FORMAT_RGBA8)
	var s: Dictionary = STY.get(style, STY.rooms)
	for y in h:
		for x in w:
			var v := grid[y * w + x]
			var d := deco[y * w + x]
			var px := Vector2i(x * T, y * T)
			var vi := (x * 7 + y * 13 + (x * y) % 5) % 4
			match v:
				WALL:
					var below := tile(x, y + 1)
					if below != WALL:
						img.blit_rect(_face(s, vi, y), Rect2i(0, 0, T, T), px)
					else:
						img.blit_rect(_top(s), Rect2i(0, 0, T, T), px)
				HOLE:
					img.blit_rect(_floor(s, d, vi), Rect2i(0, 0, T, T), px)
					img.fill_rect(Rect2i(px.x + 1, px.y + 1, 14, 14), Color(0.02, 0.02, 0.02))
					img.fill_rect(Rect2i(px.x + 1, px.y + 1, 14, 2), Color(0.15, 0.12, 0.1))
				VOID:
					img.blit_rect(_void(x, y), Rect2i(0, 0, T, T), px)
				WATER, DEEP:
					img.blit_rect(_water(s, v == DEEP, vi), Rect2i(0, 0, T, T), px)
				_:
					img.blit_rect(_floor(s, d, vi), Rect2i(0, 0, T, T), px)
					if v == GLASS:
						img.fill_rect(Rect2i(px.x, px.y + 6, T, 4), Color(0.55, 0.75, 0.85))
						img.fill_rect(Rect2i(px.x, px.y + 6, T, 1), Color(0.85, 0.95, 1.0))
	# soft shadows under walls (ambient occlusion)
	for y in range(1, h):
		for x in w:
			if grid[y * w + x] != WALL and tile(x, y - 1) == WALL:
				var c := img.get_pixel(x * T, y * T)
				img.fill_rect(Rect2i(x * T, y * T, T, 3), c.darkened(0.35))
	_rng.seed = hash(L.get("level", 0)) + w
	for p in L.props:
		_prop(img, p)
	# split into textures (big single textures break some phones)
	var cs := 512
	for oy in range(0, h * T, cs):
		for ox in range(0, w * T, cs):
			var rw := mini(cs, w * T - ox)
			var rh := mini(cs, h * T - oy)
			var sub := img.get_region(Rect2i(ox, oy, rw, rh))
			var sp := Sprite2D.new()
			sp.texture = ImageTexture.create_from_image(sub)
			sp.centered = false
			sp.position = Vector2(ox, oy)
			sp.z_index = -10
			add_child(sp)
			chunks.append(sp)


func _hex(s: String) -> Color:
	return Color("#" + s)


func _noise_img(base: Color, amt: float, seed_v: int) -> Image:
	var im := Image.create(T, T, false, Image.FORMAT_RGBA8)
	var r := RandomNumberGenerator.new()
	r.seed = seed_v
	for y in T:
		for x in T:
			var k := r.randf_range(-amt, amt)
			im.set_pixel(x, y, Color(base.r + k, base.g + k, base.b + k * 0.8))
	return im


func _floor(s: Dictionary, d: int, vi: int) -> Image:
	var key := "f%d_%d" % [d, vi]
	if _cache.has(key):
		return _cache[key]
	var spec: Array = s.f.get(d, s.f[0])
	var pat: String = spec[0]
	var c := _hex(spec[1])
	if pat == "vline":
		pass
	var im := _noise_img(c, 0.03, hash(key + style))
	var r := RandomNumberGenerator.new()
	r.seed = hash(key + style + "x")
	match pat:
		"carpet":
			for i in 22:
				im.set_pixel(r.randi() % T, r.randi() % T, c.darkened(0.15))
			for i in 8:
				im.set_pixel(r.randi() % T, r.randi() % T, c.lightened(0.1))
		"vline":
			im.fill_rect(Rect2i(7, 0, 2, T), _hex(spec[2]))
		"concrete":
			if vi == 1:
				var x := r.randi() % 10 + 3
				for y in range(2, 12):
					im.set_pixel(x + (y / 4), y, c.darkened(0.25))
			if vi == 3:
				im.fill_rect(Rect2i(0, 15, T, 1), c.darkened(0.12))
		"asphalt":
			for i in 30:
				im.set_pixel(r.randi() % T, r.randi() % T, c.lightened(0.12) if r.randf() < 0.5 else c.darkened(0.15))
		"grate":
			for i in range(0, T, 4):
				im.fill_rect(Rect2i(i, 0, 1, T), c.darkened(0.35))
				im.fill_rect(Rect2i(0, i, T, 1), c.darkened(0.25))
		"tile", "ptile":
			var grout := c.darkened(0.18) if pat == "tile" else Color(0.45, 0.65, 0.75)
			im.fill_rect(Rect2i(0, 0, T, 1), grout)
			im.fill_rect(Rect2i(0, 8, T, 1), grout)
			im.fill_rect(Rect2i(0, 0, 1, T), grout)
			im.fill_rect(Rect2i(8, 0, 1, T), grout)
		"ctile":
			im.fill_rect(Rect2i(0, 0, T, 1), c.darkened(0.2))
			im.fill_rect(Rect2i(0, 0, 1, T), c.darkened(0.2))
		"wood":
			for y in range(0, T, 4):
				im.fill_rect(Rect2i(0, y, T, 1), c.darkened(0.25))
				im.set_pixel((y * 5 + vi * 3) % T, y + 2, c.darkened(0.3))
		"marble":
			for i in 3:
				var x := r.randi() % T
				for y in T:
					im.set_pixel((x + y / 3) % T, y, c.darkened(0.08))
			im.fill_rect(Rect2i(0, 0, T, 1), c.darkened(0.12))
		"runner":
			im.set_pixel(8, 8, Color("a08030"))
			im.set_pixel(8, 7, Color("a08030"))
			im.set_pixel(8, 9, Color("a08030"))
			im.set_pixel(0, 0, Color("8a6828"))
			im.set_pixel(7, 7, Color("a08030"))
			im.set_pixel(9, 9, Color("a08030"))
		"lino":
			for i in 14:
				im.set_pixel(r.randi() % T, r.randi() % T, Color(0.85, 0.85, 0.8) if r.randf() < 0.5 else c.darkened(0.3))
		"checker":
			for y in T:
				for x in T:
					if ((x / 8) + (y / 8)) % 2 == 0:
						im.set_pixel(x, y, im.get_pixel(x, y).lightened(0.25))
		"grass":
			for i in 40:
				im.set_pixel(r.randi() % T, r.randi() % T, c.lightened(0.15) if r.randf() < 0.5 else c.darkened(0.2))
		"stone":
			im.fill_rect(Rect2i(0, 0, T, 1), c.darkened(0.2))
			im.fill_rect(Rect2i(0, 0, 1, T), c.darkened(0.15))
			if vi % 2 == 0:
				im.fill_rect(Rect2i(0, 8, T, 1), c.darkened(0.15))
	_cache[key] = im
	return im


func _face(s: Dictionary, vi: int, y: int) -> Image:
	var key := "w%d" % vi
	if _cache.has(key):
		return _cache[key]
	var pat: String = s.face[0]
	var c := _hex(s.face[1])
	var im := _noise_img(c, 0.025, hash(key + style))
	var top := _hex(s.top)
	match pat:
		"wallpaper":
			for x in range(1, T, 4):
				im.fill_rect(Rect2i(x, 2, 1, 13), c.darkened(0.12))
			for yy in range(3, 14, 5):
				for x in range(3, T, 4):
					im.set_pixel(x, yy, c.lightened(0.15))
					im.set_pixel(x - 1, yy + 1, c.lightened(0.1))
			im.fill_rect(Rect2i(0, 14, T, 2), Color("6a5a28"))
		"block":
			im.fill_rect(Rect2i(0, 7, T, 1), c.darkened(0.2))
			im.fill_rect(Rect2i(0 if vi % 2 == 0 else 8, 0, 1, 7), c.darkened(0.2))
			im.fill_rect(Rect2i(4, 8, 1, 8), c.darkened(0.2))
		"pipes":
			im.fill_rect(Rect2i(0, 4, T, 3), Color("8a5a38"))
			im.fill_rect(Rect2i(0, 4, T, 1), Color("b07a50"))
			im.fill_rect(Rect2i(0, 10, T, 2), Color("5a6a6a"))
			if vi == 2:
				im.fill_rect(Rect2i(6, 3, 3, 5), Color("6a4028"))
		"damask":
			for yy in range(3, 13, 4):
				for x in range(2 + (yy % 8) / 2, T, 6):
					im.set_pixel(x, yy, Color("a07a30"))
			im.fill_rect(Rect2i(0, 12, T, 1), Color("a07a30"))
			im.fill_rect(Rect2i(0, 13, T, 3), Color("3a1a10"))
		"panel":
			im.fill_rect(Rect2i(0, 13, T, 3), Color("5a5a58"))
			if vi == 1:
				im.fill_rect(Rect2i(3, 3, 10, 7), c.darkened(0.08))
		"store":
			im.fill_rect(Rect2i(0, 12, T, 4), c.darkened(0.3))
			im.fill_rect(Rect2i(0, 2, T, 1), Color("c0a8d8"))
		"cinder":
			im.fill_rect(Rect2i(0, 9, T, 7), Color("3a5aa0"))
			im.fill_rect(Rect2i(0, 4, T, 1), c.darkened(0.15))
			im.fill_rect(Rect2i(0, 9, T, 1), c.darkened(0.25))
			im.fill_rect(Rect2i(0 if vi % 2 == 0 else 8, 0, 1, 4), c.darkened(0.15))
		"lab":
			im.fill_rect(Rect2i(0, 9, T, 2), Color("2a9a9a"))
			im.fill_rect(Rect2i(vi * 4, 0, 1, T), c.darkened(0.1))
		"ptile":
			for i in range(0, T, 4):
				im.fill_rect(Rect2i(i, 0, 1, T), Color(0.5, 0.68, 0.75))
				im.fill_rect(Rect2i(0, i, T, 1), Color(0.5, 0.68, 0.75))
		"stone":
			im.fill_rect(Rect2i(0, 5, T, 1), c.darkened(0.2))
			im.fill_rect(Rect2i(0, 11, T, 1), c.darkened(0.2))
			im.fill_rect(Rect2i(5 + vi, 0, 1, 5), c.darkened(0.2))
		"home":
			for x in range(2, T, 5):
				im.fill_rect(Rect2i(x, 1, 1, 12), c.lightened(0.06))
			im.fill_rect(Rect2i(0, 13, T, 3), Color("e0e0e0"))
	im.fill_rect(Rect2i(0, 0, T, 2), top)
	_cache[key] = im
	return im


func _top(s: Dictionary) -> Image:
	if _cache.has("top"):
		return _cache.top
	var im := _noise_img(_hex(s.top), 0.015, hash("top" + style))
	_cache.top = im
	return im


func _water(s: Dictionary, deep: bool, vi: int) -> Image:
	var key := "wa%d%d" % [int(deep), vi]
	if _cache.has(key):
		return _cache[key]
	var c := _hex(s.water)
	if deep:
		c = c.darkened(0.3)
	var im := _noise_img(c, 0.02, hash(key + style))
	for i in 3:
		var y := (vi * 5 + i * 6) % T
		im.fill_rect(Rect2i((i * 5 + vi) % 10, y, 5, 1), c.lightened(0.2))
	_cache[key] = im
	return im


func _void(x: int, y: int) -> Image:
	# THE THRESHOLD's sunset sea: sky-orange near the causeway's top, deep purple below
	var f := clampf(float(y) / h, 0.0, 1.0)
	var c := Color("f0a060").lerp(Color("402850"), f * 0.9)
	var key := "v%d" % int(f * 24)
	if _cache.has(key):
		return _cache[key]
	var im := _noise_img(c, 0.015, hash(key))
	for i in 2:
		im.fill_rect(Rect2i((i * 7 + int(f * 24) * 3) % 12, 4 + i * 7, 5, 1), c.lightened(0.15))
	_cache[key] = im
	return im


# ---------------------------------------------------------------- props
func _fr(img: Image, x: int, y: int, rw: int, rh: int, c: Color) -> void:
	img.fill_rect(Rect2i(x, y, rw, rh), c)


func _prop(img: Image, p: Dictionary) -> void:
	var x: int = int(p.x) * T
	var y: int = int(p.y) * T
	var pw: int = int(p.w) * T
	var ph: int = int(p.h) * T
	var k: String = p.k
	match k:
		"partition":
			_fr(img, x, y + 2, pw, ph - 2, Color("6a6a70"))
			_fr(img, x, y + 2, pw, 2, Color("8a8a92"))
			_fr(img, x + 1, y + 4, pw - 2, ph - 6, Color("5a6078"))
		"desk", "table", "counter":
			var c := Color("7a5a3a") if k != "counter" else Color("a0a098")
			if style == "office" and k == "desk":
				c = Color("8a8070")
			_fr(img, x + 1, y + 3, pw - 2, ph - 4, c.darkened(0.3))
			_fr(img, x + 1, y + 1, pw - 2, ph - 4, c)
			_fr(img, x + 1, y + 1, pw - 2, 1, c.lightened(0.2))
			if p.get("style", "") == "front":
				_fr(img, x + 4, y + 4, 6, 3, Color("d0c080"))
		"crt":
			_fr(img, x + 3, y + 1, 10, 9, Color("c8c0a8"))
			_fr(img, x + 5, y + 2, 6, 5, Color("2a4a3a"))
			_fr(img, x + 6, y + 3, 2, 1, Color("6af0a0"))
		"shelf":
			_fr(img, x + 1, y, pw - 2, ph, Color("3a4a6a"))
			for yy in range(y + 2, y + ph - 2, 5):
				_fr(img, x + 2, yy, pw - 4, 3, [Color("8a6a40"), Color("6a7a50"), Color("a08860"), Color("5a5a68")][(yy / 5 + x) % 4])
			_fr(img, x + 1, y, 1, ph, Color("2a3450"))
		"container":
			var cc: Color = [Color("8a2a20"), Color("2a5a8a"), Color("3a7a3a"), Color("a07a20")][int(p.get("c", 0))]
			_fr(img, x, y, pw, ph, cc)
			if pw > ph:
				for xx in range(x + 3, x + pw, 4):
					_fr(img, xx, y + 1, 1, ph - 2, cc.darkened(0.3))
			else:
				for yy in range(y + 3, y + ph, 4):
					_fr(img, x + 1, yy, pw - 2, 1, cc.darkened(0.3))
			_fr(img, x, y, pw, 2, cc.lightened(0.2))
		"pallet":
			_fr(img, x + 1, y + 1, pw - 2, ph - 2, Color("8a6a40"))
			for yy in range(y + 2, y + ph - 2, 4):
				_fr(img, x + 1, yy, pw - 2, 1, Color("5a4428"))
			_fr(img, x + 4, y + 3, pw - 8, ph - 8, Color("b0a080"))
		"boiler":
			_fr(img, x + 2, y + 2, pw - 4, ph - 4, Color("6a3a20"))
			_fr(img, x + 4, y + 4, pw - 8, ph - 8, Color("8a5030"))
			_fr(img, x + pw / 2 - 3, y + ph / 2 - 3, 6, 6, Color("e06020"))
			_fr(img, x, y + ph / 2, pw, 2, Color("5a5a5a"))
		"car":
			var cc: Color = [Color("8a2020"), Color("2a4a8a"), Color("c8c8c0"), Color("3a3a3a"), Color("6a8a4a"), Color("a08030")][int(p.get("c", 0))]
			_fr(img, x + 3, y + 2, pw - 6, ph - 4, cc)
			_fr(img, x + 5, y + 10, pw - 10, 8, Color("1a2a3a"))
			_fr(img, x + 5, y + ph - 16, pw - 10, 6, Color("1a2a3a"))
			_fr(img, x + 4, y + 2, 4, 2, Color("f0f0c0"))
			_fr(img, x + pw - 8, y + 2, 4, 2, Color("f0f0c0"))
			_fr(img, x + 2, y + 6, 2, 6, Color("1a1a1a"))
			_fr(img, x + pw - 4, y + 6, 2, 6, Color("1a1a1a"))
			_fr(img, x + 2, y + ph - 12, 2, 6, Color("1a1a1a"))
			_fr(img, x + pw - 4, y + ph - 12, 2, 6, Color("1a1a1a"))
		"barrier":
			_fr(img, x, y + 4, pw, 8, Color("a8a49a"))
			for xx in range(x, x + pw, 8):
				_fr(img, xx, y + 4, 4, 8, Color("c8a020"))
		"stairs":
			for i in 6:
				_fr(img, x, y + i * 8, pw, 7, Color("5a5850").darkened(i * 0.1))
		"rubble":
			_fr(img, x + 2, y + 5, 10, 8, Color("6a6458"))
			_fr(img, x + 6, y + 2, 7, 6, Color("8a8478"))
			_fr(img, x + 3, y + 9, 3, 3, Color("4a4840"))
		"bed":
			_fr(img, x + 1, y + 1, pw - 2, ph - 2, Color("e0d8c8"))
			_fr(img, x + 1, y + ph / 3, pw - 2, ph * 2 / 3 - 1, Color("8a2a3a") if style == "hotel" else Color("3a4a7a"))
			_fr(img, x + 3, y + 2, pw - 6, 5, Color("f0f0f0"))
		"sofa":
			_fr(img, x, y + 2, pw, ph - 2, Color("5a3a4a"))
			_fr(img, x, y + 2, pw, 4, Color("7a4a5a"))
		"plant", "planter", "tree":
			_fr(img, x + 4, y + 9, 8, 6, Color("6a4a30"))
			for i in 6:
				_fr(img, x + 2 + (i * 5) % 10, y + 1 + (i * 3) % 8, 5, 5, Color("2a6a2a").lightened(i * 0.04))
		"sign":
			var cc: Color = [Color("e04060"), Color("40a0e0"), Color("e0c040"), Color("60c060"), Color("c060e0"), Color("e08040")][int(p.get("c", 0))]
			_fr(img, x + 4, y + 1, pw - 8, 4, cc.darkened(0.4))
			_fr(img, x + 6, y + 2, pw - 12, 2, cc)
		"rack":
			_fr(img, x, y + 6, pw, 2, Color("9a9aa0"))
			for xx in range(x + 2, x + pw - 2, 4):
				_fr(img, xx, y + 7, 3, 8, [Color("c04040"), Color("4060c0"), Color("e0e0e0"), Color("40a060")][(xx / 4) % 4])
		"fountain_rim":
			_fr(img, x, y, pw, ph, Color("b0a898"))
			_fr(img, x + 3, y + 3, pw - 6, ph - 6, Color("3a80a0"))
			_fr(img, x + pw / 2 - 3, y + ph / 2 - 3, 6, 6, Color("d0d0c8"))
		"bench":
			_fr(img, x, y + 4, pw, 8, Color("6a4a30"))
			_fr(img, x, y + 4, pw, 2, Color("8a6a48"))
		"escalator":
			_fr(img, x, y, pw, ph, Color("4a4a50"))
			for yy in range(y + 2, y + ph, 4):
				_fr(img, x + 3, yy, pw - 6, 2, Color("7a7a80"))
			_fr(img, x, y, 3, ph, Color("2a2a2e"))
			_fr(img, x + pw - 3, y, 3, ph, Color("2a2a2e"))
		"chalkboard":
			_fr(img, x, y, pw, 6, Color("1e3a2a"))
			_fr(img, x, y + 6, pw, 1, Color("8a6a40"))
			for i in pw / 12:
				_fr(img, x + 4 + i * 12, y + 2, 6, 1, Color("c8c8c0"))
		"sdesk":
			_fr(img, x + 2, y + 3, 12, 7, Color("a08860"))
			_fr(img, x + 4, y + 10, 8, 4, Color("3a4a6a"))
		"locker":
			_fr(img, x + 1, y, 14, ph, Color("3a5a8a"))
			_fr(img, x + 1, y, 14, 2, Color("5a7aaa"))
			_fr(img, x + 3, y + 4, 10, 1, Color("2a3a5a"))
			_fr(img, x + 3, y + 6, 10, 1, Color("2a3a5a"))
			_fr(img, x + 11, y + 9, 2, 3, Color("a0a0a0"))
		"server":
			_fr(img, x + 1, y, pw - 2, ph, Color("1e2224"))
			for yy in range(y + 2, y + ph - 2, 3):
				_fr(img, x + 3, yy, pw - 6, 1, Color("3a3e40"))
				if (yy / 3 + x) % 3 == 0:
					_fr(img, x + 4, yy, 1, 1, Color("40ff60"))
		"tv":
			_fr(img, x, y + 2, pw, 8, Color("1a1a1a"))
			_fr(img, x + 2, y + 3, pw - 4, 6, Color("2a2a3a"))
		"catbed":
			_fr(img, x + 2, y + 4, pw - 4, ph - 6, Color("a05a7a"))
			_fr(img, x + 5, y + 7, pw - 10, ph - 12, Color("f0d0e0"))
		"tub":
			_fr(img, x, y, pw, ph, Color("e0e0e0"))
			_fr(img, x + 3, y + 3, pw - 6, ph - 6, Color("a0c0d0"))
	if k == "bench" and p.get("lab", false):
		_fr(img, x, y + 2, pw, 12, Color("c8d0d0"))
		_fr(img, x, y + 2, pw, 2, Color("e8f0f0"))
		for xx in range(x + 6, x + pw - 4, 14):
			_fr(img, xx, y + 5, 3, 5, Color("60c0c0"))


# ================================================================== lights
func _bake_light() -> void:
	base = PackedFloat32Array()
	base.resize(w * h)
	dom = PackedInt32Array()
	dom.resize(w * h)
	dom.fill(-1)
	skyl = PackedFloat32Array()
	skyl.resize(w * h)
	var fx: Array = L.fixtures
	fix_on = PackedFloat32Array()
	fix_on.resize(fx.size())
	fix_flick = PackedFloat32Array()
	fix_flick.resize(fx.size())
	var strength := float(info.fix)
	var R := 5
	if style == "run":
		R = 4
	for fi in fx.size():
		var f: Dictionary = fx[fi]
		fix_on[fi] = 1.0 if f.on else 0.0
		if not f.on:
			continue
		var fc := center(Vector2i(int(f.x), int(f.y)))
		for dy in range(-R, R + 1):
			for dx in range(-R, R + 1):
				var tx: int = int(f.x) + dx
				var ty: int = int(f.y) + dy
				if tx < 0 or ty < 0 or tx >= w or ty >= h:
					continue
				var dd := sqrt(dx * dx + dy * dy)
				if dd > R:
					continue
				var v := strength * clampf(1.15 - dd / R, 0.0, 1.0)
				var i := ty * w + tx
				if v <= base[i]:
					continue
				var tc := center(Vector2i(tx, ty))
				if not opaque(tx, ty) and not los(fc, tc):
					continue
				if opaque(tx, ty) and not (los(fc, tc + Vector2(0, T * 0.6)) and not opaque(tx, ty + 1)):
					continue
				base[i] = v
				dom[i] = fi
	# opaque tiles (wall tops, shelving) take the light of the open tile next to them
	var nb := PackedFloat32Array(base)
	var nd := PackedInt32Array(dom)
	for y in h:
		for x in w:
			if not opaque(x, y):
				continue
			var i := y * w + x
			for d in [Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 0), Vector2i(-1, 0)]:
				var q: Vector2i = Vector2i(x, y) + d
				if q.x < 0 or q.y < 0 or q.x >= w or q.y >= h or opaque(q.x, q.y):
					continue
				var v := base[q.y * w + q.x] * 0.8
				if v > nb[i]:
					nb[i] = v
					nd[i] = dom[q.y * w + q.x]
	base = nb
	dom = nd
	for rc in L.sky:
		var rr: Rect2i = rc
		for yy in range(rr.position.y - 1, rr.end.y + 1):
			for xx in range(rr.position.x - 1, rr.end.x + 1):
				if xx >= 0 and yy >= 0 and xx < w and yy < h:
					var edge := xx < rr.position.x or yy < rr.position.y or xx >= rr.end.x or yy >= rr.end.y
					skyl[yy * w + xx] = maxf(skyl[yy * w + xx], 0.35 if edge else 0.6)


func blackout(c: Vector2, r: float, dur: float) -> void:
	blackouts.append({"c": c, "r": r, "t": dur})
	Sfx.play_at("power_down", c)


func in_blackout(p: Vector2) -> bool:
	for b in blackouts:
		if p.distance_to(b.c) < b.r:
			return true
	return false


func _process(delta: float) -> void:
	t += delta
	for b in blackouts.duplicate():
		b.t -= delta
		if b.t <= 0.0:
			blackouts.erase(b)
			Sfx.play_at("power_up", b.c)
	flicker_burst = maxf(0.0, flicker_burst - delta)
	var fx: Array = L.get("fixtures", [])
	var flick_chance := 0.0008 if style != "threshold" else 0.0
	for fi in fx.size():
		var f: Dictionary = fx[fi]
		if not f.on:
			fix_on[fi] = 0.0
			continue
		var target := 1.0
		var fp := center(Vector2i(int(f.x), int(f.y)))
		for b in blackouts:
			if fp.distance_to(b.c) < b.r:
				target = 0.0
		for d in dim_spots:
			var dd: float = fp.distance_to(d.c)
			if dd < d.r:
				target = minf(target, clampf(dd / d.r - 0.3, 0.0, 1.0))
		if fix_flick[fi] > 0.0:
			fix_flick[fi] -= delta
			target *= 0.25 if fmod(t * 23.0 + fi, 1.0) < 0.5 else 1.0
		elif randf() < flick_chance:
			fix_flick[fi] = randf_range(0.2, 1.2)
		if flicker_burst > 0.0:
			target *= 0.1 if fmod(t * 15.0 + fi * 0.3, 1.0) < 0.55 else 1.0
		fix_on[fi] = move_toward(fix_on[fi], target, delta * 6.0)
	dim_spots.clear()
	ceiling.queue_redraw()
	glow.queue_redraw()
	queue_redraw()


## Static light at a tile (fixtures + sky + ambient), without flashlights.
func static_light(tx: int, ty: int) -> float:
	if tx < 0 or ty < 0 or tx >= w or ty >= h:
		return amb
	var i := ty * w + tx
	var v := amb + skyl[i]
	var d := dom[i]
	if d >= 0:
		v += base[i] * fix_on[d]
	return v


## Recomputes the light map for the visible area. lights = [{p, r, i, cone, dir}]
func update_light(view: Rect2, lights: Array) -> void:
	var ncx0 := int(floor(view.position.x / CELL)) - 2
	var ncy0 := int(floor(view.position.y / CELL)) - 2
	var ncw := int(ceil(view.size.x / CELL)) + 5
	var nch := int(ceil(view.size.y / CELL)) + 5
	cw = ncw
	ch = nch
	cx0 = ncx0
	cy0 = ncy0
	var tw := (cw + 1) / 2 + 1
	var th := (ch + 1) / 2 + 1
	var tx0 := cx0 >> 1
	var ty0 := cy0 >> 1
	# static light per tile in view
	var tl := PackedFloat32Array()
	tl.resize(tw * th)
	for j in th:
		for i in tw:
			tl[j * tw + i] = static_light(tx0 + i, ty0 + j)
	# dynamic lights: visibility per tile, then add per tile
	for lt in lights:
		_add_light(tl, tx0, ty0, tw, th, lt)
	# darkness texture: one texel per tile, smoothed by the linear filter
	if dark_img == null or dark_img.get_width() != tw or dark_img.get_height() != th:
		dark_img = Image.create(tw, th, false, Image.FORMAT_RGBA8)
		dark_tex = ImageTexture.create_from_image(dark_img)
		dark_sprite.texture = dark_tex
		dark_bytes.resize(tw * th * 4)
	var dr := int(dark_col.r * 255)
	var dg := int(dark_col.g * 255)
	var db := int(dark_col.b * 255)
	var k := 0
	for i in tw * th:
		var a := minf(pow(clampf(1.0 - tl[i] * 1.35, 0.0, 1.0), 1.3), 0.985)
		dark_bytes[k] = dr
		dark_bytes[k + 1] = dg
		dark_bytes[k + 2] = db
		dark_bytes[k + 3] = int(a * 255.0)
		k += 4
	dark_img.set_data(tw, th, false, Image.FORMAT_RGBA8, dark_bytes)
	dark_tex.update(dark_img)
	dark_sprite.position = Vector2(tx0 * T, ty0 * T)
	dark_sprite.scale = Vector2(T, T)
	_tl = tl
	_tx0 = tx0
	_ty0 = ty0
	_tw = tw
	_th = th


var _tl := PackedFloat32Array()
var _tx0 := 0
var _ty0 := 0
var _tw := 0
var _th := 0


func _add_light(tl: PackedFloat32Array, tx0: int, ty0: int, tw: int, th: int, lt: Dictionary) -> void:
	var p: Vector2 = lt.p
	var rad: float = lt.r
	var inten: float = lt.i
	var cone: float = lt.get("cone", -1.0)
	var dir: float = lt.get("dir", 0.0)
	var lp := tile_of(p)
	var R := int(ceil(rad / T))
	var vis := {}
	for dy in range(-R, R + 1):
		for dx in range(-R, R + 1):
			var tx := lp.x + dx
			var ty := lp.y + dy
			var i := tx - tx0
			var j := ty - ty0
			if i < 0 or j < 0 or i >= tw or j >= th:
				continue
			var tc := center(Vector2i(tx, ty))
			var dv := tc - p
			var d := dv.length()
			if d > rad:
				continue
			var f := clampf(1.0 - pow(d / rad, 1.7), 0.0, 1.0)
			if cone > 0.0 and d > 10.0:
				var ang := absf(wrapf(dv.angle() - dir, -PI, PI))
				if ang > cone + 0.2:
					continue
				f *= clampf((cone + 0.2 - ang) / 0.35, 0.0, 1.0)
			elif cone > 0.0:
				f *= 0.6
			if f <= 0.01:
				continue
			var ok := false
			if opaque(tx, ty):
				# a wall is lit if the floor in front of it (toward the light) is visible
				var step := Vector2i(signi(lp.x - tx), signi(lp.y - ty))
				for nb in [Vector2i(step.x, 0), Vector2i(0, step.y), step]:
					if nb == Vector2i.ZERO:
						continue
					var q: Vector2i = Vector2i(tx, ty) + nb
					if not opaque(q.x, q.y) and los(p, center(q)):
						ok = true
						break
			else:
				ok = los(p, tc)
			if ok:
				tl[j * tw + i] += inten * f


## How lit a point is right now (0 = pitch black, 1 = bright).
func light_at(p: Vector2) -> float:
	var tl := tile_of(p)
	var i := tl.x - _tx0
	var j := tl.y - _ty0
	if i >= 0 and j >= 0 and i < _tw and j < _th and _tl.size() == _tw * _th:
		return _tl[j * _tw + i]
	return static_light(tl.x, tl.y)


func mark_explored(p: Vector2, r: int) -> void:
	var c := tile_of(p)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var x := c.x + dx
			var y := c.y + dy
			if x < 0 or y < 0 or x >= w or y >= h:
				continue
			var i := y * w + x
			if explored[i] == 0 and light_at(center(Vector2i(x, y))) > 0.22:
				explored[i] = 1
				if _walk(grid[i]):
					explored_n += 1


func survey_frac() -> float:
	return float(explored_n) / float(walk_total)


# ================================================================== dynamic drawing
func _view() -> Rect2:
	var vp := get_viewport_rect()
	var cam := get_viewport().get_camera_2d()
	var c := cam.get_screen_center_position() if cam else Vector2.ZERO
	var z := cam.zoom if cam else Vector2.ONE
	var sz := vp.size / z
	return Rect2(c - sz / 2.0, sz).grow(T * 2)


func _draw() -> void:
	if L.is_empty():
		return
	var v := _view()
	# animated water shimmer
	if style == "pool" or style == "threshold" or style == "mall" or style == "rooms" or style == "warehouse":
		var x0 := maxi(0, int(v.position.x / T))
		var y0 := maxi(0, int(v.position.y / T))
		var x1 := mini(w, int(v.end.x / T) + 1)
		var y1 := mini(h, int(v.end.y / T) + 1)
		for y in range(y0, y1):
			for x in range(x0, x1):
				var tv := grid[y * w + x]
				if tv == WATER or tv == DEEP or tv == VOID:
					var ph := t * 1.3 + x * 0.7 + y * 1.1
					var off := fmod(ph * 4.0, T)
					draw_line(Vector2(x * T + off, y * T + 5 + (x % 3) * 3), Vector2(x * T + minf(T, off + 5), y * T + 5 + (x % 3) * 3), Color(1, 1, 1, 0.18), 1.0)
	if style == "threshold":
		_draw_sunset(v)
	for o in L.objs:
		var p := Vector2(int(o.x) * T, int(o.y) * T)
		if not v.has_point(p):
			continue
		_draw_obj(o, p)


## THE THRESHOLD: the sun on the horizon and huge cubes floating over the sea.
func _draw_sunset(v: Rect2) -> void:
	var cx := w * T / 2.0
	var sun := Vector2(cx, -40)
	for i in 6:
		draw_circle(sun, 120 - i * 16, Color(1, 0.75 - i * 0.05, 0.45, 0.06 + i * 0.03))
	draw_circle(sun, 40, Color(1, 0.92, 0.7, 0.9))
	# the sun's reflection down the sea
	for i in 40:
		var y := 30.0 + i * 22.0
		var ww := 50.0 - i * 0.9 + sin(t * 2.0 + i) * 6.0
		if ww > 4.0:
			draw_rect(Rect2(cx - ww / 2 + sin(t + i * 0.7) * 10, y, ww, 2), Color(1, 0.8, 0.5, 0.25 - i * 0.005))
	var r := RandomNumberGenerator.new()
	r.seed = 99
	for i in 26:
		var side := -1.0 if i % 2 == 0 else 1.0
		var base := Vector2(cx + side * r.randf_range(110, 330), r.randf_range(40, h * T - 60))
		var bob := sin(t * 0.5 + i) * 6.0
		var sz := r.randf_range(14, 46)
		var p := base + Vector2(0, bob)
		if not v.grow(60).has_point(p):
			continue
		draw_rect(Rect2(p + Vector2(10, 26), Vector2(sz, sz * 0.5)), Color(0.15, 0.05, 0.15, 0.25))
		draw_rect(Rect2(p, Vector2(sz, sz)), Color("e8c8b0"))
		draw_rect(Rect2(p, Vector2(sz, sz * 0.25)), Color("fff0e0"))
		draw_rect(Rect2(p + Vector2(sz * 0.75, 0), Vector2(sz * 0.25, sz)), Color("c8a090"))


func _draw_obj(o: Dictionary, p: Vector2) -> void:
	var k: String = o.k
	var c := p + Vector2(T, T) * 0.5
	match k:
		"exit":
			if o.get("hidden", false):
				return
			if o.get("side", false):
				draw_rect(Rect2(p + Vector2(2, -4), Vector2(12, 24)), Color("6a4a2a"))
				draw_rect(Rect2(p + Vector2(4, -2), Vector2(8, 20)), Color("8a6038"))
				return
			var breathe := 0.0
			if o.mimic:
				breathe = sin(t * 2.2) * 0.8
			draw_rect(Rect2(p + Vector2(1 - breathe, 1), Vector2(14 + breathe * 2, 15)), Color("3a2818"))
			draw_rect(Rect2(p + Vector2(2.5 - breathe * 0.5, 2.5), Vector2(11 + breathe, 13.5)), Color("7a5430") if not o.get("open", false) else Color("050505"))
			if not o.get("open", false):
				var knob_x := 4.5 if o.mimic else 11.5
				draw_circle(p + Vector2(knob_x, 9.5), 1.0, Color("d8c060"))
		"phone":
			draw_rect(Rect2(p + Vector2(3, 0), Vector2(10, 14)), Color("2a3a4a"))
			draw_rect(Rect2(p + Vector2(4, 2), Vector2(8, 5)), Color("8a9aa0"))
			draw_rect(Rect2(p + Vector2(5, 8), Vector2(3, 5)), Color("101010"))
			if o.get("ringing", false):
				draw_arc(c + Vector2(0, -4), 8 + fmod(t * 20.0, 4.0), -2.5, -0.6, 8, Color(1, 1, 1, 0.5), 1.0)
		"crate":
			var br := 0.0
			if o.mimic and not o.open:
				br = maxf(0.0, sin(t * 2.6)) * 1.0
			if o.open:
				draw_rect(Rect2(p + Vector2(2, 4), Vector2(12, 10)), Color("4a3418"))
				draw_rect(Rect2(p + Vector2(3, 5), Vector2(10, 8)), Color("1a1208"))
			else:
				draw_rect(Rect2(p + Vector2(2 - br, 3 - br), Vector2(12 + br * 2, 11 + br)), Color("7a5a2a"))
				draw_rect(Rect2(p + Vector2(2 - br, 3 - br), Vector2(12 + br * 2, 2)), Color("9a7a40"))
				draw_line(p + Vector2(3, 5), p + Vector2(13, 13), Color("5a4018"), 1.0)
				draw_line(p + Vector2(13, 5), p + Vector2(3, 13), Color("5a4018"), 1.0)
				draw_rect(Rect2(p + Vector2(6, 2), Vector2(4, 2)), Color("e8d040"))
		"cabinet":
			draw_rect(Rect2(p + Vector2(2, 0), Vector2(12, 15)), Color("6a6a60"))
			for i in 3:
				draw_rect(Rect2(p + Vector2(3, 1 + i * 5), Vector2(10, 4)), Color("8a8a80") if not o.open else Color("3a3a34"))
				draw_rect(Rect2(p + Vector2(7, 2.5 + i * 5), Vector2(2, 1)), Color("2a2a2a"))
		"chair":
			draw_circle(c + Vector2(0, 1), 5, Color(0, 0, 0, 0.3))
			draw_rect(Rect2(c + Vector2(-4, -4), Vector2(8, 8)), Color("2a2a30"))
			draw_rect(Rect2(c + Vector2(-4, -6), Vector2(8, 3)), Color("3a3a44"))
		"item":
			var bob := sin(t * 3.0 + p.x) * 1.0
			draw_circle(c + Vector2(0, 4), 4, Color(0, 0, 0, 0.3))
			Art.item(self, str(o.id), c + Vector2(0, bob - 1), 0.85)
		"tape":
			var bob := sin(t * 3.0) * 1.0
			Art.item(self, "tape", c + Vector2(0, bob), 0.9)
		"blackbox":
			Art.item(self, "blackbox", c, 1.0)
		"hide":
			match str(o.style):
				"locker":
					draw_rect(Rect2(p + Vector2(1, 0), Vector2(14, 16)), Color("2a7a5a"))
					draw_rect(Rect2(p + Vector2(1, 0), Vector2(14, 2)), Color("4a9a7a"))
					draw_rect(Rect2(p + Vector2(3, 4), Vector2(10, 1)), Color("1a4a3a"))
					draw_rect(Rect2(p + Vector2(3, 6), Vector2(10, 1)), Color("1a4a3a"))
				"wardrobe":
					draw_rect(Rect2(p + Vector2(1, -2), Vector2(14, 17)), Color("4a2a18"))
					draw_line(p + Vector2(8, -1), p + Vector2(8, 14), Color("2a1808"), 1.0)
					draw_circle(p + Vector2(7, 6), 0.8, Color("c0a040"))
					draw_circle(p + Vector2(9, 6), 0.8, Color("c0a040"))
				"desk":
					draw_rect(Rect2(p + Vector2(3, 12), Vector2(10, 3)), Color(0, 0, 0, 0.4))
		"vent":
			draw_rect(Rect2(p + Vector2(3, 3), Vector2(10, 10)), Color("3a3a3a"))
			for i in 3:
				draw_line(p + Vector2(4, 5 + i * 3), p + Vector2(12, 5 + i * 3), Color("1a1a1a"), 1.0)
			var vt: float = fmod(t + float(o.t), 5.0)
			if vt > 3.8:
				var a := sin((vt - 3.8) / 1.2 * PI)
				for i in 6:
					draw_circle(c + Vector2(sin(i * 2.0 + t * 3.0) * 6, -i * 4 - (vt - 3.8) * 6), 3 + i, Color(0.9, 0.9, 0.9, 0.18 * a))
		"drain":
			draw_circle(c, 7, Color("1a2a30"))
			for i in 4:
				draw_line(c + Vector2.from_angle(i * PI / 4) * 7, c - Vector2.from_angle(i * PI / 4) * 7, Color("6a8a90"), 1.0)
			draw_arc(c, 7, 0, TAU, 16, Color("8aa8b0"), 1.0)
		"pump":
			draw_rect(Rect2(p + Vector2(1, 1), Vector2(14, 14)), Color("4a5a60"))
			draw_rect(Rect2(p + Vector2(4, 4), Vector2(8, 8)), Color("40e060") if o.on else Color("e04040"))
			draw_rect(Rect2(p + Vector2(6, -3), Vector2(4, 4)), Color("6a7a80"))
		"the_door":
			var gl := 0.6 + 0.2 * sin(t * 1.5)
			draw_rect(Rect2(p + Vector2(-2, -18), Vector2(36, 36)), Color(1, 0.85, 0.5, 0.15 * gl))
			draw_rect(Rect2(p + Vector2(2, -14), Vector2(28, 30)), Color("3a2418"))
			draw_rect(Rect2(p + Vector2(5, -11), Vector2(22, 27)), Color("f8e8c0").lerp(Color.WHITE, gl * 0.5) if o.get("open", false) else Color("8a5a30"))
			if not o.get("open", false):
				draw_circle(p + Vector2(23, 3), 1.5, Color("ffd060"))
		"fake_door":
			draw_rect(Rect2(p + Vector2(2, 1), Vector2(12, 15)), Color("4a2418"))
			draw_rect(Rect2(p + Vector2(3, 2), Vector2(10, 13)), Color("6a3420"))
			draw_circle(p + Vector2(11, 9), 0.8, Color("c0a040"))
			draw_rect(Rect2(p + Vector2(6, 4), Vector2(4, 2)), Color("c0a040"))
		"front_door":
			draw_rect(Rect2(p + Vector2(1, -2), Vector2(14, 18)), Color("3a2a20"))
			draw_circle(p + Vector2(4, 7), 1.0, Color("c0c0c0"))


## Fixtures (ceiling lights) and ceiling holes, drawn above people.
func _draw_ceiling() -> void:
	if L.is_empty():
		return
	var v := _view()
	var fx: Array = L.fixtures
	var tint: Color = info.tint
	for fi in fx.size():
		var f: Dictionary = fx[fi]
		var p := Vector2(int(f.x) * T, int(f.y) * T)
		if not v.has_point(p):
			continue
		var on: float = fix_on[fi] if fi < fix_on.size() else 0.0
		if style == "hotel" or style == "home":
			ceiling.draw_circle(p + Vector2(8, 8), 3.0, Color(0.25, 0.2, 0.15).lerp(tint, on))
			if on > 0.1:
				ceiling.draw_circle(p + Vector2(8, 8), 6.0, Color(tint.r, tint.g, tint.b, 0.12 * on))
			continue
		var col := Color(0.22, 0.22, 0.2).lerp(tint.lerp(Color.WHITE, 0.6), on)
		ceiling.draw_rect(Rect2(p + Vector2(2, 5), Vector2(12, 6)), Color(0.1, 0.1, 0.1, 0.8))
		ceiling.draw_rect(Rect2(p + Vector2(3, 6), Vector2(10, 4)), col)
		if on > 0.1:
			ceiling.draw_rect(Rect2(p + Vector2(0, 3), Vector2(16, 10)), Color(tint.r, tint.g, tint.b, 0.08 * on))
	for o in L.objs:
		if o.k != "ceil_hole":
			continue
		var p := Vector2(int(o.x) * T, int(o.y) * T)
		if v.has_point(p):
			ceiling.draw_rect(Rect2(p + Vector2(1, 1), Vector2(14, 14)), Color(0.02, 0.02, 0.02, 0.92))
			ceiling.draw_rect(Rect2(p + Vector2(1, 1), Vector2(14, 1)), Color(0.4, 0.4, 0.35, 0.6))
			# something up there is looking back
			if o.get("live", false) and G.play and G.play.player and G.play.player.position.distance_to(p + Vector2(8, 8)) < 70.0 and float(o.get("cd", 0.0)) <= 0.0:
				var blink := fmod(t * 0.7 + float(o.x), 3.0) < 2.85
				if blink:
					ceiling.draw_circle(p + Vector2(5.5, 8), 0.9, Color(0.9, 0.9, 0.8, 0.8))
					ceiling.draw_circle(p + Vector2(10.5, 8), 0.9, Color(0.9, 0.9, 0.8, 0.8))


## Things that glow in the dark: EXIT signs, phones, the Door.
func _draw_glow() -> void:
	if L.is_empty():
		return
	var v := _view()
	if style == "threshold":
		# colossal arches over the causeway (drawn above you)
		var cx := w * T / 2.0
		for y in range(26, h - 6, 14):
			var py := y * T
			if py < v.position.y - 80 or py > v.end.y + 80:
				continue
			var x0 := cx - 5 * T
			var x1 := cx + 5 * T
			# shadow across the causeway, then the arch seen from above (a little see-through)
			glow.draw_rect(Rect2(x0, py + 18, x1 - x0, 10), Color(0.25, 0.1, 0.15, 0.25))
			glow.draw_rect(Rect2(x0 - 8, py - 6, 24, 28), Color(0.85, 0.72, 0.62, 0.9))
			glow.draw_rect(Rect2(x1 - 16, py - 6, 24, 28), Color(0.85, 0.72, 0.62, 0.9))
			glow.draw_rect(Rect2(x0 - 12, py - 2, x1 - x0 + 24, 14), Color(0.92, 0.8, 0.7, 0.55))
			glow.draw_rect(Rect2(x0 - 12, py + 10, x1 - x0 + 24, 3), Color(0.6, 0.4, 0.35, 0.5))
			glow.draw_rect(Rect2(x0 - 8, py - 6, 24, 4), Color(1, 0.95, 0.85, 0.9))
			glow.draw_rect(Rect2(x1 - 16, py - 6, 24, 4), Color(1, 0.95, 0.85, 0.9))
	for o in L.objs:
		var p := Vector2(int(o.x) * T, int(o.y) * T)
		if not v.has_point(p):
			continue
		match str(o.k):
			"exit":
				if o.get("hidden", false) or o.get("side", false):
					if o.get("side", false):
						glow.draw_rect(Rect2(p + Vector2(-2, -12), Vector2(18, 6)), Color("30e060"))
						Art.text(glow, p + Vector2(7, -7), "EXIT", 6, Color.WHITE, 1, false)
					continue
				var a := 1.0
				if o.mimic:
					a = 0.55 + 0.45 * absf(sin(t * 1.8))
				var sc := Color(1.0, 0.45, 0.75) if o.get("kitty", false) else Color(0.1, 0.9, 0.35)
				glow.draw_rect(Rect2(p + Vector2(2, -6), Vector2(12, 5)), Color(sc.r, sc.g, sc.b, a))
				glow.draw_rect(Rect2(p + Vector2(0, -8), Vector2(16, 9)), Color(sc.r, sc.g, sc.b, 0.12 * a))
				Art.text(glow, p + Vector2(8, -2), "EXIT", 5, Color(0.9, 1, 0.9, a), 1, false)
			"phone":
				var ring: bool = o.get("ringing", false)
				glow.draw_rect(Rect2(p + Vector2(4, 2), Vector2(8, 5)), Color(0.4, 0.8, 1.0, 0.9 if ring and fmod(t, 0.5) < 0.25 else 0.5))
			"the_door":
				var gl := 0.5 + 0.2 * sin(t * 1.5)
				for i in 4:
					glow.draw_rect(Rect2(p + Vector2(5 - i * 3, -11 - i * 3), Vector2(22 + i * 6, 27 + i * 6)), Color(1, 0.8, 0.5, 0.06 * gl))
				if o.get("open", false):
					glow.draw_rect(Rect2(p + Vector2(5, -11), Vector2(22, 27)), Color(1, 0.97, 0.85, 0.9))
			"pump":
				glow.draw_rect(Rect2(p + Vector2(5, 5), Vector2(6, 6)), Color(0.2, 1, 0.3, 0.8) if o.on else Color(1, 0.2, 0.2, 0.6))
