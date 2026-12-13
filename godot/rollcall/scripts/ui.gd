extends Node
## Shared look and building blocks: colours, fonts, buttons, icons, league badges,
## and the overlays every screen uses (sheets, toasts, chest opening, hero sheet).
## Autoloaded as `UI`. Overlays are added to `host`, which the main screen sets.

const INK := Color("24121c")
const GOLD := Color("ffbb2e")
const IVORY := Color("fff8e6")
const MUTED := Color("d8d2f7")
const BG := Color("4b3ea6")
const PANEL := Color("5142b2")
const DEEP := Color("2a2168")
const WELL := Color("3b2f8a")
const CYAN := Color("5ff0ff")
const BLUE := Color("4aa3ff")
const RED := Color("ff5066")
const GREEN := Color("58d68d")
const CREAM := Color("fbe8bf")
const PIPS := {1: [4], 2: [0, 8], 3: [0, 4, 8], 4: [0, 2, 6, 8], 5: [0, 2, 4, 6, 8], 6: [0, 2, 3, 5, 6, 8]}

var font_title: FontFile
var font_body: FontFile
var font_black: FontFile
var theme: Theme
var host: Control
var auto := false          # tests set this: overlays then move on by themselves


func _ready() -> void:
	font_title = load("res://fonts/GermaniaOne.woff2")
	font_body = load("res://fonts/Nunito-ExtraBold.woff2")
	font_black = load("res://fonts/Nunito-Black.woff2")
	theme = Theme.new()
	theme.default_font = font_body
	theme.default_font_size = 15
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.25)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 3
	sb.content_margin_right = 3
	theme.set_stylebox("grabber", "VScrollBar", sb)
	theme.set_stylebox("grabber_highlight", "VScrollBar", sb)
	theme.set_stylebox("grabber_pressed", "VScrollBar", sb)
	theme.set_stylebox("scroll", "VScrollBar", StyleBoxEmpty.new())


# ------------------------------------------------------------------ basics

func box(col: Color, radius := 16, border := 0, border_col := INK, margin := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = border_col
	s.set_content_margin_all(margin)
	return s


func label(text: String, size := 15, col := IVORY, title := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if title:
		l.add_theme_font_override("font", font_title)
		l.add_theme_color_override("font_outline_color", Color("1f1850"))
		l.add_theme_constant_override("outline_size", 5)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## A one-line label as wide as its text.
func line(text: String, size := 15, col := IVORY, title := false) -> Label:
	var l := label(text, size, col, title)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


## A one-line label that takes the width it is given and cuts long text off with an ellipsis.
func fit(text: String, size := 15, col := IVORY, title := false) -> Label:
	var l := line(text, size, col, title)
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


## Button kinds: gold (main action), red (fight), green (claim), ghost (secondary), cream (cards).
func button(text: String, kind := "gold", size := 22) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font_title if kind != "ghost" else font_body)
	b.add_theme_font_size_override("font_size", size)
	var top := Color("ffd45a")
	var edge := Color("4a2408")
	var ink := Color("3d1c05")
	match kind:
		"red":
			top = Color("ff5a70")
			edge = Color("4a0814")
			ink = Color.WHITE
		"green":
			top = Color("6fe39a")
			edge = Color("0d4a2a")
			ink = Color("083a1f")
		"ghost":
			top = Color("6a59cf")
			edge = Color("28205b")
			ink = IVORY
		"cream":
			top = CREAM
			edge = Color("261e60")
			ink = Color("362b6e")
	var depth := 7 if size >= 20 else 5
	var pad := 10 if size >= 20 else 6
	for st in ["normal", "hover", "pressed", "disabled"]:
		var s := box(top, 16 if size >= 20 else 12, 3, edge)
		s.border_width_bottom = 3 if st == "pressed" else depth
		s.content_margin_top = pad + (depth - 3 if st == "pressed" else 0)
		s.content_margin_bottom = pad
		if st == "disabled":
			s.bg_color = Color("4a3f8c")
			s.border_color = Color("28205b")
		b.add_theme_stylebox_override(st, s)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, ink)
	b.add_theme_color_override("font_disabled_color", Color("9a91d6"))
	b.pressed.connect(func(): Sfx.play("tap"))
	return b


func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


func panel(col := DEEP, radius := 14, border := 0, border_col := INK, margin := 10) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", box(col, radius, border, border_col, margin))
	return p


func hbox(sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


func vbox(sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


func grow(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


func spacer() -> Control:
	var c := Control.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


func bar(value: float, col := GOLD, height := 14) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, height)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pb.add_theme_stylebox_override("background", box(Color("1f1850"), height / 2, 2, Color("1a1440"), 0))
	pb.add_theme_stylebox_override("fill", box(col, height / 2, 2, Color("1a1440"), 0))
	pb.value = clamp(value, 0.0, 1.0) * 100.0
	pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pb


# ------------------------------------------------------------------ icons, badges, portraits

class Icon:
	extends Control
	var kind := "gold"
	var big := false

	func _init(k: String, px: float, is_big := false) -> void:
		kind = k
		big = is_big
		custom_minimum_size = Vector2(px, px)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _poly(pts: Array, s: float, o: Vector2, fill: Color, line := 0.07) -> void:
		var arr := PackedVector2Array()
		for p in pts:
			arr.append(o + Vector2(p[0], p[1]) * s)
		draw_colored_polygon(arr, fill)
		arr.append(arr[0])
		draw_polyline(arr, UI.INK, max(1.2, s * line), true)

	func _draw() -> void:
		var s: float = min(size.x, size.y)
		var o := (size - Vector2(s, s)) / 2.0
		var c := o + Vector2(s, s) / 2.0
		match kind:
			"gold":
				draw_circle(c + Vector2(0, s * 0.03), s * 0.4, Color("a8681c"))
				draw_circle(c - Vector2(0, s * 0.03), s * 0.4, Color("ffcf3f"))
				draw_arc(c - Vector2(0, s * 0.03), s * 0.4, 0, TAU, 28, UI.INK, max(1.2, s * 0.07), true)
				draw_arc(c - Vector2(0, s * 0.03), s * 0.24, 0, TAU, 20, Color("c98a1e"), max(1.0, s * 0.06), true)
			"gems":
				_poly([[0.5, 0.1], [0.9, 0.42], [0.5, 0.92], [0.1, 0.42]], s, o, Color("39c8e0"))
				_poly([[0.5, 0.1], [0.66, 0.42], [0.5, 0.92], [0.34, 0.42]], s, o, Color("9af0ff"), 0.03)
			"tr":
				_poly([[0.26, 0.14], [0.74, 0.14], [0.7, 0.5], [0.57, 0.62], [0.57, 0.74], [0.7, 0.78], [0.7, 0.9], [0.3, 0.9], [0.3, 0.78], [0.43, 0.74], [0.43, 0.62], [0.3, 0.5]], s, o, Color("ffcf3f"))
				draw_arc(o + Vector2(0.24, 0.3) * s, s * 0.13, PI * 0.5, PI * 1.5, 10, UI.INK, max(1.2, s * 0.07))
				draw_arc(o + Vector2(0.76, 0.3) * s, s * 0.13, -PI * 0.5, PI * 0.5, 10, UI.INK, max(1.2, s * 0.07))
			"xp":
				var pts := []
				for i in 10:
					var r := 0.44 if i % 2 == 0 else 0.2
					var a := -PI / 2.0 + i * PI / 5.0
					pts.append([0.5 + cos(a) * r, 0.52 + sin(a) * r])
				_poly(pts, s, o, Color("c98bff"))
			"chest":
				var wood := Color("d9a441") if big else Color("8a5530")
				var band := Color("fff0a8") if big else Color("ffcf3f")
				_poly([[0.1, 0.46], [0.9, 0.46], [0.9, 0.86], [0.1, 0.86]], s, o, wood)
				_poly([[0.1, 0.46], [0.16, 0.2], [0.84, 0.2], [0.9, 0.46]], s, o, wood.lightened(0.15))
				_poly([[0.42, 0.38], [0.58, 0.38], [0.58, 0.6], [0.42, 0.6]], s, o, band)
			"seal":
				var pts2 := []
				for i in 16:
					var r2 := 0.44 if i % 2 == 0 else 0.36
					var a2 := i * TAU / 16.0
					pts2.append([0.5 + cos(a2) * r2, 0.5 + sin(a2) * r2])
				_poly(pts2, s, o, Color("ff7a8a"))
				draw_circle(c, s * 0.16, Color("fff8e6"))
			"lock":
				draw_arc(c - Vector2(0, s * 0.12), s * 0.2, PI, TAU, 12, Color("fff1d0"), max(2.0, s * 0.11))
				_poly([[0.22, 0.42], [0.78, 0.42], [0.78, 0.88], [0.22, 0.88]], s, o, Color("ffcf3f"))
			"heart":
				_poly([[0.5, 0.9], [0.1, 0.48], [0.14, 0.24], [0.32, 0.14], [0.5, 0.28], [0.68, 0.14], [0.86, 0.24], [0.9, 0.48]], s, o, UI.RED)
			"check":
				draw_circle(c, s * 0.42, UI.GREEN)
				draw_arc(c, s * 0.42, 0, TAU, 24, UI.INK, max(1.2, s * 0.07), true)
				draw_polyline(PackedVector2Array([o + Vector2(0.28, 0.52) * s, o + Vector2(0.44, 0.68) * s, o + Vector2(0.74, 0.34) * s]), UI.INK, max(2.0, s * 0.1), true)
			"mend":
				draw_circle(c, s * 0.42, Color("8dffab"))
				draw_arc(c, s * 0.42, 0, TAU, 24, UI.INK, max(1.2, s * 0.07), true)
				draw_rect(Rect2(c - Vector2(s * 0.08, s * 0.26), Vector2(s * 0.16, s * 0.52)), Color("0d4a2a"))
				draw_rect(Rect2(c - Vector2(s * 0.26, s * 0.08), Vector2(s * 0.52, s * 0.16)), Color("0d4a2a"))


func icon(kind: String, px := 20.0, big := false) -> Icon:
	return Icon.new(kind, px, big)


## League badge: a shield carrying a die face, one pip per league, with studs for the division.
class Badge:
	extends Control
	var rating := 1000

	func _init(r: int, px: float) -> void:
		rating = r
		custom_minimum_size = Vector2(px, px * 1.125)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var k: Dictionary = Save.rk_info(rating)
		var lg: Dictionary = Save.m.LG[k.lg]
		var s: float = min(size.x, size.y / 1.125) / 48.0
		var o := Vector2((size.x - 48.0 * s) / 2.0, (size.y - 54.0 * s) / 2.0)
		var shield := PackedVector2Array()
		for p in [[24, 3], [43, 9], [43, 27], [40, 37], [33, 45], [24, 51], [15, 45], [8, 37], [5, 27], [5, 9]]:
			shield.append(o + Vector2(p[0], p[1]) * s)
		draw_colored_polygon(shield, Color(lg.d))
		var inner := PackedVector2Array()
		for p in shield:
			inner.append(o + Vector2(24, 26) * s + (p - o - Vector2(24, 26) * s) * 0.82)
		draw_colored_polygon(inner, Color(lg.c))
		shield.append(shield[0])
		draw_polyline(shield, UI.INK, max(1.5, 2.4 * s), true)
		if k.lg < 6:
			for p in UI.PIPS[k.lg + 1]:
				draw_circle(o + Vector2(18 + (p % 3) * 6, 16 + int(p / 3) * 6) * s, 2.2 * s, Color(lg.d))
		else:
			var star := PackedVector2Array()
			for i in 10:
				var r := 9.0 if i % 2 == 0 else 4.0
				var a := -PI / 2.0 + i * PI / 5.0
				star.append(o + (Vector2(24, 22) + Vector2(cos(a), sin(a)) * r) * s)
			draw_colored_polygon(star, Color("fff8e6"))
		if k.dv > 0:
			var n: int = 4 - k.dv
			for i in n:
				var c := o + Vector2(24 + (i - (n - 1) / 2.0) * 8.0, 40.5) * s
				draw_circle(c, 2.9 * s, UI.INK)
				draw_circle(c, 2.0 * s, Color("fff8e6"))


func badge(rating: int, px := 40.0) -> Badge:
	return Badge.new(rating, px)


## A hero's picture on a rounded tile in the hero's colour.
func portrait(id: String, px := 56.0, dim := false) -> Control:
	var p := panel(Color(Data.heroes[id].color).darkened(0.15), int(px * 0.2), 2, Color(0, 0, 0, 0.35), 0)
	p.custom_minimum_size = Vector2(px, px)
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.clip_contents = true
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := TextureRect.new()
	t.texture = Data.tex("res://art/chars/%s/full.png" % id)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if dim:
		t.modulate = Color(0.25, 0.22, 0.4)
	p.add_child(t)
	return p


## Icon plus amount, for showing what a reward is.
func reward_chip(r: Dictionary, size := 15) -> Control:
	var h := hbox(4)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var px := size + 7.0
	match r.t:
		"gold", "gems", "xp":
			h.add_child(icon(r.t, px))
			h.add_child(line(str(int(r.n)), size))
		"chest":
			h.add_child(icon("chest", px + 4, r.get("big", 0) != 0))
			h.add_child(line("Big chest" if r.get("big") else "Chest", size))
		"skin":
			h.add_child(line("%s dice" % Save.m.SKINS[r.id].n, size))
		"cards":
			h.add_child(portrait(r.id, px + 6))
			h.add_child(line("+%d %s" % [int(r.n), Data.heroes[r.id].name], size))
	return h


# ------------------------------------------------------------------ overlays

func toast(text: String) -> void:
	if host == null:
		return
	var p := panel(Color("1f1850"), 14, 2, GOLD, 10)
	p.add_child(label(text, 15))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.z_index = 50
	host.add_child(p)
	p.reset_size()
	p.position = Vector2((host.size.x - p.size.x) / 2.0, 70)
	var tw := p.create_tween()
	tw.tween_property(p, "position:y", 84.0, 0.2)
	tw.tween_interval(1.5)
	tw.tween_property(p, "modulate:a", 0.0, 0.3)
	tw.tween_callback(p.queue_free)


## Opens a bottom sheet. Returns {root, body}: add content to `body`, call UI.close(root) to dismiss.
func sheet(title: String, frac := 0.78) -> Dictionary:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.z_index = 20
	host.add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.06, 0.04, 0.2, 0.72)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var p := PanelContainer.new()
	var sb := box(PANEL, 24, 3, Color("28205b"), 14)
	sb.corner_radius_bottom_left = 0
	sb.corner_radius_bottom_right = 0
	sb.border_width_bottom = 0
	p.add_theme_stylebox_override("panel", sb)
	p.anchor_left = 0.0
	p.anchor_right = 1.0
	p.anchor_top = 1.0 - frac
	p.anchor_bottom = 1.0
	root.add_child(p)
	var v := vbox(10)
	p.add_child(v)
	var head := hbox(8)
	head.add_child(grow(fit(title, 28, IVORY, true)))
	var x := button("Close", "ghost", 14)
	x.pressed.connect(func(): close(root))
	head.add_child(x)
	v.add_child(head)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var body := vbox(10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(body)
	dim.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed:
			close(root))
	p.position.y += 40
	p.modulate.a = 0.0
	var tw := p.create_tween().set_parallel(true)
	tw.tween_property(p, "modulate:a", 1.0, 0.15)
	return {"root": root, "body": body, "head": head}


func close(root) -> void:
	if root != null and is_instance_valid(root) and not root.is_queued_for_deletion():
		root.queue_free()


## A centred full-screen overlay (chest opening, results). Returns {root, body}.
func overlay(col := Color(0.08, 0.05, 0.25, 0.92)) -> Dictionary:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.z_index = 30
	host.add_child(root)
	var dim := ColorRect.new()
	dim.color = col
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		m.add_theme_constant_override("margin_" + side, 20)
	m.add_theme_constant_override("margin_top", 40)
	m.add_theme_constant_override("margin_bottom", 30)
	root.add_child(m)
	var body := vbox(12)
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	m.add_child(body)
	m.resized.connect(func():
		if m.size != root.size:
			m.set_deferred("size", root.size))
	return {"root": root, "body": body}


func centered(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return c


## Opens a chest: pays it out at once, then shows what was inside. Await it to continue after the player collects.
func open_chest(big: bool, title: String) -> void:
	var rewards := Save.open_chest(big)
	var o := overlay()
	var body: VBoxContainer = o.body
	var t := label(title, 38, Color("ffe08a"), true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(t)
	var chest := Button.new()
	chest.flat = true
	chest.focus_mode = Control.FOCUS_NONE
	chest.custom_minimum_size = Vector2(190, 190)
	var ic := icon("chest", 180, big)
	ic.set_anchors_preset(Control.PRESET_FULL_RECT)
	chest.add_child(ic)
	body.add_child(centered(chest))
	var hint := label("Tap the chest to open it", 15, MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(hint)
	ic.pivot_offset = Vector2(95, 150)
	var wob := ic.create_tween().set_loops()
	wob.tween_property(ic, "rotation", 0.05, 0.35)
	wob.tween_property(ic, "rotation", -0.05, 0.35)
	if auto:
		await get_tree().create_timer(0.3).timeout
	else:
		await chest.pressed
	wob.kill()
	Sfx.play("thud")
	Sfx.play("zap")
	var pop := ic.create_tween()
	pop.tween_property(ic, "scale", Vector2(1.25, 1.25), 0.12)
	pop.tween_property(ic, "scale", Vector2(0.0, 0.0), 0.16)
	await pop.finished
	if not is_instance_valid(o.root):
		return
	chest.queue_free()
	hint.queue_free()
	Sfx.play("win")
	var flow := HFlowContainer.new()
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", 10)
	flow.add_theme_constant_override("v_separation", 10)
	body.add_child(flow)
	for i in rewards.size():
		var r: Dictionary = rewards[i]
		var card := panel(CREAM, 14, 3, Color("261e60"), 8)
		card.custom_minimum_size = Vector2(104, 150)
		var v := vbox(4)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(v)
		if r.t == "cards":
			v.add_child(portrait(r.id, 78))
			var nm := fit(Data.heroes[r.id].name, 17, Color("362b6e"))
			nm.add_theme_font_override("font", font_title)
			nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(nm)
			var sub := fit("New hero!" if r.get("is_new") else "+%d cards" % int(r.n), 13, Color("0a7a4a") if r.get("is_new") else Color("7a6a9a"))
			sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(sub)
		else:
			v.add_child(centered(icon(r.t, 64)))
			var amt := line("+%d" % int(r.n), 24, Color("362b6e"))
			amt.add_theme_font_override("font", font_title)
			amt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(amt)
			var what := line("gold" if r.t == "gold" else "gems", 13, Color("7a6a9a"))
			what.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(what)
		flow.add_child(card)
		card.modulate.a = 0.0
		var tw := card.create_tween()
		tw.tween_interval(i * 0.16)
		tw.tween_callback(func(): Sfx.play("card"))
		tw.tween_property(card, "modulate:a", 1.0, 0.18)
	var done := button("Collect", "green", 24)
	done.custom_minimum_size = Vector2(220, 0)
	body.add_child(centered(done))
	if auto:
		await get_tree().create_timer(0.5).timeout
	else:
		await done.pressed
	close(o.root)


## Details for one hero or monster as it stands on the field.
func hero_sheet(id: String, star := 1, lv := 1, mul := 1.0) -> void:
	var h: Dictionary = Data.heroes[id]
	var sm: float = Data.PM[star] * Data.LM[lv] * mul
	var s := sheet(h.name, 0.56)
	var body: VBoxContainer = s.body
	var top := hbox(12)
	top.add_child(portrait(id, 96))
	var info := vbox(4)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(fit(h.role + ("" if h.has("mon") else "  ·  level %d card" % lv), 14, MUTED))
	var stats := hbox(14)
	for pair in [[str(int(round(h.hp * sm))), "HP"], [str(int(round(h.atk * sm))), "Attack"], [str(h.spd), "Hits a second"]]:
		var v := vbox(0)
		var n := line(pair[0], 22, IVORY, true)
		v.add_child(n)
		v.add_child(line(pair[1], 11, MUTED))
		stats.add_child(v)
	info.add_child(stats)
	if star > 1:
		info.add_child(line("%d copies on the field" % Data.CNT[star], 13, CYAN))
	top.add_child(info)
	body.add_child(top)
	body.add_child(label(str(h.base) + (" " + str(h.passive) if h.has("passive") else ""), 14, MUTED))
	if not h.has("mon"):
		var p := panel(DEEP, 12, 2, CYAN, 10)
		var v2 := vbox(2)
		v2.add_child(label("%s, wakes with %s" % [h.skill, Data.combos[h.aff].n], 16, CYAN))
		v2.add_child(label(h.sdesc, 14))
		p.add_child(v2)
		body.add_child(p)


## A short celebration when a hero levels up.
func level_up(id: String, lv: int) -> void:
	var o := overlay(Color(0.08, 0.05, 0.25, 0.86))
	var body: VBoxContainer = o.body
	var t := label("Level %d!" % lv, 54, Color("ffe08a"), true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(t)
	body.add_child(centered(portrait(id, 170)))
	var nm := label("%s grows stronger: +10%% health and attack" % Data.heroes[id].name, 16)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(nm)
	Sfx.play("win")
	var root: Control = o.root
	var tw := root.create_tween()
	tw.tween_interval(1.4)
	tw.tween_property(root, "modulate:a", 0.0, 0.25)
	tw.tween_callback(root.queue_free)
