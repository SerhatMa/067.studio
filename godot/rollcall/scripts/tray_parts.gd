extends RefCounted
## Small drawn controls for the dice tray: the scorecard icons, a round hero head and the
## rolls-left pips. The icons are the Yachtzee set in Roll Call's ivory, ink and brass, drawn
## on a 16 x 16 grid like the web build's SVGs.

const INK := Color("24121c")
const CREAM := Color("fff8e6")
const BRASS := Color("f2b84b")
const BRASS_HI := Color("ffe6a3")
const PIP := Color("3a1320")
const PIP_ONE := Color("d81f3a")
const VIOLET := Color("49399a")
const PIPS := {1: [4], 2: [0, 8], 3: [0, 4, 8], 4: [0, 2, 6, 8], 5: [0, 2, 4, 6, 8], 6: [0, 2, 3, 5, 6, 8]}


## One scorecard icon. `code` is a combo code (n1..n6, 3k, 4k, fh, ss, ls, yz, ch).
class ComboIcon:
	extends Control
	var code := "n1"
	var dim := false

	func _init(c: String, px := 23.0) -> void:
		code = c
		custom_minimum_size = Vector2(px * (2.3 if c == "ss" or c == "ls" else 1.0), px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func set_dim(v: bool) -> void:
		dim = v
		# faded and cooled, like the web build's opacity and desaturation
		modulate = Color(0.78, 0.74, 0.95, 0.55) if v else Color.WHITE

	func _rbox(r: Rect2, col: Color, line: float, rad: float) -> void:
		var b := StyleBoxFlat.new()
		b.bg_color = col
		b.set_corner_radius_all(int(round(rad)))
		b.set_border_width_all(int(max(1.0, round(line))))
		b.border_color = INK
		b.anti_aliasing = true
		draw_style_box(b, r)

	func _draw() -> void:
		var px: float = size.y
		var s := px / 16.0
		var o := Vector2((size.x - px) / 2.0, 0.0)
		if code.begins_with("n"):
			var f := int(code.substr(1))
			_rbox(Rect2(o + Vector2(1.3, 1.3) * s, Vector2(13.4, 13.4) * s), CREAM, 1.4 * s, 3.4 * s)
			for k in PIPS[f]:
				var c := o + Vector2(4.6 + (k % 3) * 3.4, 4.6 + int(k / 3) * 3.4) * s
				draw_circle(c, (2.1 if f == 1 else 1.35) * s, PIP_ONE if f == 1 else PIP, true, -1.0, true)
			return
		match code:
			"3k":
				for d in [[1.0, 5.2, -12.0], [5.0, 1.4, 8.0], [8.0, 7.4, -4.0]]:
					var centre := o + Vector2(d[0] + 3.5, d[1] + 3.5) * s
					draw_set_transform(centre, deg_to_rad(d[2]), Vector2.ONE)
					_rbox(Rect2(Vector2(-3.5, -3.5) * s, Vector2(7, 7) * s), CREAM, 1.2 * s, 1.7 * s)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			"4k":
				for d in [[1.0, 1.0], [8.4, 1.0], [1.0, 8.4], [8.4, 8.4]]:
					_rbox(Rect2(o + Vector2(d[0], d[1]) * s, Vector2(6.6, 6.6) * s), CREAM, 1.2 * s, 1.6 * s)
			"fh":
				var pts := PackedVector2Array()
				for p in [[1.6, 8.2], [8.0, 2.2], [14.4, 8.2], [14.4, 14.6], [1.6, 14.6]]:
					pts.append(o + Vector2(p[0], p[1]) * s)
				draw_colored_polygon(pts, BRASS)
				pts.append(pts[0])
				draw_polyline(pts, INK, 1.3 * s, true)
				draw_line(o + Vector2(3.4, 8.1) * s, o + Vector2(8.0, 3.9) * s, BRASS_HI, 1.1 * s, true)
				var door := StyleBoxFlat.new()
				door.bg_color = INK
				door.set_corner_radius_all(int(0.6 * s))
				draw_style_box(door, Rect2(o + Vector2(6.4, 9.9) * s, Vector2(3.2, 4.7) * s))
			"ss", "ls":
				var word := "Small" if code == "ss" else "Large"
				var fs := int(round(px * 0.8))
				var font: Font = UI.font_title
				var w := font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var at := Vector2((size.x - w) / 2.0, px * 0.5 + fs * 0.36)
				draw_string_outline(font, at, word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(max(3.0, px * 0.16)), INK)
				draw_string(font, at, word, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, BRASS)
			"yz":
				# cup: a box with a round bottom
				var cup := PackedVector2Array()
				cup.append(o + Vector2(3, 1.8) * s)
				cup.append(o + Vector2(13, 1.8) * s)
				for i in 13:
					var a := float(i) / 12.0 * PI
					cup.append(o + (Vector2(8, 5.1) + Vector2(cos(a), sin(a)) * 5.0) * s)
				draw_colored_polygon(cup, BRASS)
				cup.append(cup[0])
				draw_polyline(cup, INK, 1.2 * s, true)
				draw_arc(o + Vector2(3.0, 4.6) * s, 1.9 * s, PI * 0.5, PI * 1.5, 10, INK, 1.1 * s, true)
				draw_arc(o + Vector2(13.0, 4.6) * s, 1.9 * s, -PI * 0.5, PI * 0.5, 10, INK, 1.1 * s, true)
				var stem := PackedVector2Array([o + Vector2(6.7, 9.9) * s, o + Vector2(9.3, 9.9) * s, o + Vector2(9.9, 12.3) * s, o + Vector2(6.1, 12.3) * s])
				draw_colored_polygon(stem, BRASS)
				stem.append(stem[0])
				draw_polyline(stem, INK, 1.1 * s, true)
				_rbox(Rect2(o + Vector2(4.6, 12.3) * s, Vector2(6.8, 2.4) * s), BRASS, 1.1 * s, 0.7 * s)
				draw_line(o + Vector2(5.0, 3.4) * s, o + Vector2(5.0, 5.0) * s, BRASS_HI, 1.0 * s, true)
			_:
				draw_circle(o + Vector2(8, 8) * s, 6.6 * s, CREAM, true, -1.0, true)
				draw_circle(o + Vector2(8, 8) * s, 6.6 * s, INK, false, 1.3 * s, true)
				var fs2 := int(round(px * 0.69))
				var q := "?"
				var qw := UI.font_title.get_string_size(q, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2).x
				draw_string(UI.font_title, o + Vector2(8 * s - qw / 2.0, 11.9 * s), q, HORIZONTAL_ALIGNMENT_LEFT, -1, fs2, VIOLET)


## A hero's head in a coloured disc, cut to the circle.
class HeadDisc:
	extends Control
	var hero_id := ""
	var ring := Color("3a2e89")
	var ring_w := 2.0
	var grey := false

	func _init(id: String, px: float, ring_col := Color("3a2e89"), ring_width := 2.0) -> void:
		hero_id = id
		ring = ring_col
		ring_w = ring_width
		custom_minimum_size = Vector2(px, px)
		size = Vector2(px, px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		clip_children = CanvasItem.CLIP_CHILDREN_AND_DRAW
		var t := TextureRect.new()
		t.texture = Data.tex("res://art/chars/%s/head.png" % id)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.set_anchors_preset(Control.PRESET_FULL_RECT)
		# the face sits low in the head art, under hats and horns: zoom in a little and drop it
		t.offset_left = -px * 0.06
		t.offset_right = px * 0.06
		t.offset_top = px * 0.02
		t.offset_bottom = px * 0.16
		add_child(t)
		var r := Ring.new()
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		r.col = ring
		r.w = ring_w
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# the ring is drawn over the clipped picture, outside the clip
		r.top_level = false
		add_child(r)

	func set_grey(v: bool) -> void:
		grey = v
		modulate = Color(0.55, 0.53, 0.65, 0.9) if v else Color.WHITE

	func _draw() -> void:
		var c := size / 2.0
		var base := Color(Data.heroes[hero_id].color)
		draw_circle(c, size.x / 2.0, base.lerp(Color.WHITE, 0.3), true, -1.0, true)


class Ring:
	extends Control
	var col := Color("3a2e89")
	var w := 2.0

	func _draw() -> void:
		draw_circle(size / 2.0, size.x / 2.0 - w / 2.0, col, false, w, true)


## Rolls left as dots on the roll button.
class Pips:
	extends Control
	var total := 3
	var left := 3

	func _init(t: int, l: int) -> void:
		total = t
		left = l
		custom_minimum_size = Vector2(t * 17.0, 16)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		for i in total:
			var c := Vector2(8.0 + i * 17.0, size.y / 2.0)
			if i < left:
				draw_circle(c, 6.0, Color("4a2408"), true, -1.0, true)
			else:
				draw_circle(c, 5.0, Color(0.29, 0.14, 0.03, 0.45), false, 2.0, true)


## A tick for a score already used.
class Check:
	extends Control
	var col := Color("b9a9ee")

	func _init(c := Color("b9a9ee"), px := 13.0) -> void:
		col = c
		custom_minimum_size = Vector2(px, px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var s := size.y / 16.0
		draw_polyline(PackedVector2Array([Vector2(3, 8.5) * s, Vector2(6.3, 11.8) * s, Vector2(13, 4.8) * s]), col, 3.0 * s, true)


## The four-point sparkle in front of a skill name.
class Sparkle:
	extends Control
	var col := Color("0b6470")

	func _init(c := Color("0b6470"), px := 11.0) -> void:
		col = c
		custom_minimum_size = Vector2(px, px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var s := size.y / 12.0
		var pts := PackedVector2Array()
		for p in [[6, 0.4], [7.5, 4.5], [11.6, 6], [7.5, 7.5], [6, 11.6], [4.5, 7.5], [0.4, 6], [4.5, 4.5]]:
			pts.append(Vector2(p[0], p[1]) * s)
		draw_colored_polygon(pts, col)
