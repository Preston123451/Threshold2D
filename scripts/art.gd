extends Node
## Text drawing, panels, item icons and people. Everything is drawn in code.

var font: Font
var bold: FontVariation
var mono: SystemFont


func _ready() -> void:
	font = ThemeDB.fallback_font
	bold = FontVariation.new()
	bold.base_font = font
	bold.variation_embolden = 0.9


func text(ci: CanvasItem, pos: Vector2, s: String, size: int = 10, col: Color = Color.WHITE, align: int = 0, outline: bool = true, heavy: bool = false) -> void:
	var f: Font = bold if heavy else font
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := pos
	if align == 1:
		p.x -= w / 2.0
	elif align == 2:
		p.x -= w
	p = p.round()
	if outline:
		ci.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, maxi(2, size / 4), Color(0, 0, 0, 0.85 * col.a))
	ci.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)


func width(s: String, size: int = 10, heavy: bool = false) -> float:
	var f: Font = bold if heavy else font
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


func wrap(s: String, max_w: float, size: int = 10) -> Array:
	var out := []
	for para in s.split("\n"):
		var line := ""
		for word in para.split(" "):
			var test := word if line == "" else line + " " + word
			if width(test, size) > max_w and line != "":
				out.append(line)
				line = word
			else:
				line = test
		out.append(line)
	return out


func panel(ci: CanvasItem, r: Rect2, col: Color = Color("15130c"), edge: Color = Color("c8b45a")) -> void:
	ci.draw_rect(r.grow(2), Color(0, 0, 0, 0.55))
	ci.draw_rect(r, col)
	ci.draw_rect(r, edge, false, 1.0)
	ci.draw_rect(Rect2(r.position + Vector2(1, 1), Vector2(r.size.x - 2, 2)), Color(1, 1, 1, 0.05))


func bar(ci: CanvasItem, r: Rect2, frac: float, col: Color, back: Color = Color(0, 0, 0, 0.55)) -> void:
	ci.draw_rect(r, back)
	ci.draw_rect(Rect2(r.position, Vector2(r.size.x * clampf(frac, 0.0, 1.0), r.size.y)), col)
	ci.draw_rect(r, Color(1, 1, 1, 0.25), false, 1.0)


# ------------------------------------------------------------------ item icons (about 14x14)
func item(ci: CanvasItem, id: String, c: Vector2, s: float = 1.0) -> void:
	match id:
		"almond":
			ci.draw_rect(Rect2(c + Vector2(-3, -5) * s, Vector2(6, 11) * s), Color("e8e0c8"))
			ci.draw_rect(Rect2(c + Vector2(-3, -1) * s, Vector2(6, 4) * s), Color("c89a50"))
			ci.draw_rect(Rect2(c + Vector2(-2, -7) * s, Vector2(4, 2) * s), Color("4a7ac8"))
		"golden":
			ci.draw_rect(Rect2(c + Vector2(-3, -5) * s, Vector2(6, 11) * s), Color("ffd84a"))
			ci.draw_rect(Rect2(c + Vector2(-3, -1) * s, Vector2(6, 4) * s), Color("fff4b0"))
			ci.draw_rect(Rect2(c + Vector2(-2, -7) * s, Vector2(4, 2) * s), Color("c89a20"))
			ci.draw_circle(c + Vector2(4, -5) * s, 1.2 * s, Color(1, 1, 1, 0.8))
		"battery":
			ci.draw_rect(Rect2(c + Vector2(-3, -5) * s, Vector2(6, 11) * s), Color("303030"))
			ci.draw_rect(Rect2(c + Vector2(-3, -5) * s, Vector2(6, 4) * s), Color("d8a020"))
			ci.draw_rect(Rect2(c + Vector2(-1, -7) * s, Vector2(2, 2) * s), Color("c0c0c0"))
		"medkit":
			ci.draw_rect(Rect2(c + Vector2(-6, -4) * s, Vector2(12, 9) * s), Color("e8e8e8"))
			ci.draw_rect(Rect2(c + Vector2(-1, -3) * s, Vector2(2, 7) * s), Color("d02828"))
			ci.draw_rect(Rect2(c + Vector2(-3.5, -0.5) * s, Vector2(7, 2) * s), Color("d02828"))
		"flare":
			ci.draw_rect(Rect2(c + Vector2(-1.5, -5) * s, Vector2(3, 11) * s), Color("c82020"))
			ci.draw_circle(c + Vector2(0, -6) * s, 2 * s, Color("ffd060"))
		"pills":
			ci.draw_rect(Rect2(c + Vector2(-3, -4) * s, Vector2(6, 10) * s), Color("e0a020"))
			ci.draw_rect(Rect2(c + Vector2(-3.5, -6) * s, Vector2(7, 2.5) * s), Color("f0f0f0"))
			ci.draw_rect(Rect2(c + Vector2(-2, -1) * s, Vector2(4, 3) * s), Color("f8f0d8"))
		"noise":
			ci.draw_circle(c, 4.5 * s, Color("50b050"))
			ci.draw_circle(c, 2 * s, Color("c8f0a0"))
			ci.draw_arc(c, 6.5 * s, -0.6, 0.6, 6, Color(1, 1, 1, 0.7), 1.0)
		"locator":
			ci.draw_rect(Rect2(c + Vector2(-4, -6) * s, Vector2(8, 12) * s), Color("3a3a40"))
			ci.draw_rect(Rect2(c + Vector2(-3, -5) * s, Vector2(6, 5) * s), Color("40e060"))
			ci.draw_line(c + Vector2(0, -2.5) * s, c + Vector2(2, -4.5) * s, Color("103010"), 1.0)
		"beacon":
			ci.draw_rect(Rect2(c + Vector2(-3, -2) * s, Vector2(6, 8) * s), Color("505058"))
			ci.draw_circle(c + Vector2(0, -3) * s, 3 * s, Color("ff4040"))
			ci.draw_line(c + Vector2(2, -2) * s, c + Vector2(5, -7) * s, Color("c0c0c0"), 1.0)
		"noclip":
			ci.draw_circle(c, 5 * s, Color("6040c0"))
			ci.draw_circle(c, 3 * s, Color("c0a0ff"))
			ci.draw_circle(c, 1.3 * s, Color.WHITE)
		"dreamcatcher":
			ci.draw_arc(c + Vector2(0, -2) * s, 4.5 * s, 0, TAU, 12, Color("c8a070"), 1.2)
			ci.draw_line(c + Vector2(-3, -5) * s, c + Vector2(3, 1) * s, Color("e8d8b0"), 0.8)
			ci.draw_line(c + Vector2(3, -5) * s, c + Vector2(-3, 1) * s, Color("e8d8b0"), 0.8)
			ci.draw_line(c + Vector2(-2, 2) * s, c + Vector2(-3, 6) * s, Color("a08060"), 1.0)
			ci.draw_line(c + Vector2(2, 2) * s, c + Vector2(3, 6) * s, Color("a08060"), 1.0)
		"glowstick":
			ci.draw_circle(c, 5 * s, Color(0.3, 1, 0.4, 0.25))
			ci.draw_line(c + Vector2(-3, 4) * s, c + Vector2(3, -4) * s, Color("60ff80"), 2.5 * s)
			ci.draw_line(c + Vector2(-3, 4) * s, c + Vector2(-2, 2.5) * s, Color("208040"), 2.5 * s)
		"flashbulb":
			ci.draw_rect(Rect2(c + Vector2(-5, -2) * s, Vector2(10, 7) * s), Color("2a2a2a"))
			ci.draw_rect(Rect2(c + Vector2(-3, -6) * s, Vector2(6, 4) * s), Color("e8e8f0"))
			ci.draw_circle(c + Vector2(0, -4) * s, 1.5 * s, Color.WHITE)
		"tape":
			ci.draw_rect(Rect2(c + Vector2(-6, -4) * s, Vector2(12, 8) * s), Color("181818"))
			ci.draw_rect(Rect2(c + Vector2(-4, -2) * s, Vector2(8, 3) * s), Color("e8e0d0"))
			ci.draw_circle(c + Vector2(-2.5, 1.5) * s, 1.3 * s, Color("606060"))
			ci.draw_circle(c + Vector2(2.5, 1.5) * s, 1.3 * s, Color("606060"))
		"salvage":
			ci.draw_rect(Rect2(c + Vector2(-5, -3) * s, Vector2(10, 7) * s), Color("6a5a40"))
			ci.draw_rect(Rect2(c + Vector2(-3, -5) * s, Vector2(4, 3) * s), Color("a0a0a8"))
			ci.draw_circle(c + Vector2(3, 0) * s, 1.5 * s, Color("e0c040"))
		"blackbox":
			ci.draw_rect(Rect2(c + Vector2(-5, -4) * s, Vector2(10, 8) * s), Color("e06010"))
			ci.draw_rect(Rect2(c + Vector2(-3, -2) * s, Vector2(6, 4) * s), Color("202020"))
		_:
			ci.draw_circle(c, 4 * s, Color.MAGENTA)


## A person seen from above: used for you, lost contractors and mimics.
## dir = facing angle. jacket = jacket colour.
func person(ci: CanvasItem, p: Vector2, dir: float, jacket: Color, t: float, moving: bool, light: bool = true, crouch: bool = false) -> void:
	var fw := Vector2.from_angle(dir)
	var side := Vector2(-fw.y, fw.x)
	var bob := sin(t * 12.0) * 1.4 if moving else 0.0
	var s := 0.85 if crouch else 1.0
	ci.draw_circle(p + Vector2(1, 2), 6.0 * s, Color(0, 0, 0, 0.35))
	# legs
	ci.draw_circle(p + side * 2.5 * s + fw * bob, 2.2 * s, Color("26242a"))
	ci.draw_circle(p - side * 2.5 * s - fw * bob, 2.2 * s, Color("26242a"))
	# body
	ci.draw_circle(p, 5.0 * s, jacket)
	ci.draw_circle(p - fw * 1.0, 3.8 * s, jacket.darkened(0.18))
	# reflective stripe
	ci.draw_line(p + side * 4.6 * s - fw * 0.5, p - side * 4.6 * s - fw * 0.5, Color(0.9, 0.9, 0.75, 0.75), 1.0)
	# arms + flashlight
	if light:
		ci.draw_line(p + side * 3.5 * s, p + side * 2 * s + fw * 7 * s, jacket.darkened(0.1), 2.0)
		ci.draw_rect(Rect2(p + side * 2 * s + fw * 6 * s - Vector2(1.5, 1.5), Vector2(3, 3)), Color("2a2a2a"))
	else:
		ci.draw_line(p + side * 4 * s, p + side * 3 * s + fw * 4 * s, jacket.darkened(0.1), 2.0)
	ci.draw_line(p - side * 4 * s, p - side * 3 * s + fw * 4 * s, jacket.darkened(0.1), 2.0)
	# head
	ci.draw_circle(p + fw * 0.8, 3.0 * s, Color("e0b890"))
	ci.draw_circle(p - fw * 0.4, 3.0 * s, Color("3a2a1c"))
	# bodycam
	ci.draw_rect(Rect2(p + fw * 3.2 - side * 1.5 - Vector2(1, 1), Vector2(2, 2)), Color("ff3030"))
