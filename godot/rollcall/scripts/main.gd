extends Control
## The whole game screen: home, match HUD, arena and the action tray.
## The interface is built in code so the project has no hand-edited scene files to keep in sync.

const INK := Color("24121c")
const GOLD := Color("ffbb2e")
const IVORY := Color("fff8e6")
const MUTED := Color("d8d2f7")
const TRAY_H := 376.0
const HUD_H := 58.0
const Die := preload("res://scripts/die.gd")
const UnitBar := preload("res://scripts/unit_bar.gd")

var font_title: FontFile
var font_body: FontFile

var state: MatchState
var battle: Battle
var speed := 1.0
var _acc := 0.0
var _fighting := false

var hud: Control
var arena: Control
var backdrop: TextureRect
var unit_layer: Node2D
var fx_layer: Node2D
var banner: Label
var tray: PanelContainer
var tray_box: VBoxContainer
var home: Control
var hearts := {"p": [], "e": []}
var round_label: Label
var name_e: Label

var views := {}          # "side:uid:k" -> {node, bar, tag, home}
var dice: Array = [0, 0, 0, 0, 0]
var held: Array = [false, false, false, false, false]
var rolls_left := 0
var picks_left := 0
var rival_picks_left := 0
var offer: Array = []
var chosen_code := ""
var bar_p: ProgressBar
var bar_e: ProgressBar
var left_p: Label
var left_e: Label


func _ready() -> void:
	font_title = load("res://fonts/GermaniaOne.woff2")
	font_body = load("res://fonts/Nunito-ExtraBold.woff2")
	var th := Theme.new()
	th.default_font = font_body
	th.default_font_size = 15
	theme = th
	_build_layout()
	_show_home()
	resized.connect(_relayout)


# ------------------------------------------------------------------ building blocks

func _box(col: Color, radius := 16, border := 0, border_col := INK) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(radius)
	s.set_border_width_all(border)
	s.border_color = border_col
	s.set_content_margin_all(8)
	return s


func _label(text: String, size := 15, col := IVORY, title := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if title:
		l.add_theme_font_override("font", font_title)
		l.add_theme_color_override("font_outline_color", Color("1f1850"))
		l.add_theme_constant_override("outline_size", 5)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _button(text: String, kind := "gold", size := 22) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", font_title if kind != "ghost" else font_body)
	b.add_theme_font_size_override("font_size", size)
	var top := Color("ffd45a")
	var edge := Color("4a2408")
	var ink := Color("3d1c05")
	if kind == "red":
		top = Color("ff5a70")
		edge = Color("4a0814")
		ink = Color.WHITE
	elif kind == "ghost":
		top = Color("6a59cf")
		edge = Color("28205b")
		ink = IVORY
	for st in ["normal", "hover", "pressed", "disabled"]:
		var s := _box(top, 16, 3, edge)
		s.border_width_bottom = 3 if st == "pressed" else 7
		s.content_margin_top = 10
		s.content_margin_bottom = 10
		if st == "disabled":
			s.bg_color = Color("4a3f8c")
			s.border_color = Color("28205b")
		b.add_theme_stylebox_override(st, s)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, ink)
	b.add_theme_color_override("font_disabled_color", Color("8f86c9"))
	return b


func _clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


# ------------------------------------------------------------------ layout

func _build_layout() -> void:
	var bg := ColorRect.new()
	bg.color = Color("4b3ea6")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	arena = Control.new()
	arena.clip_contents = true
	add_child(arena)
	backdrop = TextureRect.new()
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.texture = Data.tex("res://art/scenes/glade.png")
	arena.add_child(backdrop)
	unit_layer = Node2D.new()
	unit_layer.y_sort_enabled = true
	arena.add_child(unit_layer)
	fx_layer = Node2D.new()
	arena.add_child(fx_layer)
	banner = _label("", 52, Color("ffe08a"), true)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	banner.add_theme_constant_override("outline_size", 12)
	banner.set_anchors_preset(Control.PRESET_FULL_RECT)
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.modulate.a = 0.0
	arena.add_child(banner)

	hud = PanelContainer.new()
	hud.add_theme_stylebox_override("panel", _box(Color("5546b8"), 0))
	add_child(hud)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	hud.add_child(row)
	row.add_child(_hud_side("p", "You"))
	round_label = _label("Round 1", 22, Color("3d1c05"))
	round_label.add_theme_font_override("font", font_title)
	round_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", _box(GOLD, 12, 3, Color("4a2408")))
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.add_child(round_label)
	row.add_child(pill)
	row.add_child(_hud_side("e", "Rival"))

	tray = PanelContainer.new()
	var ts := _box(Color("5142b2"), 24, 0)
	ts.corner_radius_bottom_left = 0
	ts.corner_radius_bottom_right = 0
	ts.set_content_margin_all(14)
	tray.add_theme_stylebox_override("panel", ts)
	add_child(tray)
	tray_box = VBoxContainer.new()
	tray_box.add_theme_constant_override("separation", 10)
	tray.add_child(tray_box)

	home = Control.new()
	home.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(home)
	_relayout()


func _hud_side(side: String, who: String) -> Control:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	var n := _label(who, 14)
	n.autowrap_mode = TextServer.AUTOWRAP_OFF
	n.clip_text = true
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if side == "p" else HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(n)
	if side == "e":
		name_e = n
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_BEGIN if side == "p" else BoxContainer.ALIGNMENT_END
	hb.add_theme_constant_override("separation", 5)
	for i in 3:
		var p := Panel.new()
		p.custom_minimum_size = Vector2(15, 15)
		hb.add_child(p)
		hearts[side].append(p)
	v.add_child(hb)
	return v


func _relayout() -> void:
	var w := size.x
	var h := size.y
	hud.position = Vector2.ZERO
	hud.size = Vector2(w, HUD_H)
	tray.position = Vector2(0, h - TRAY_H)
	tray.size = Vector2(w, TRAY_H)
	arena.position = Vector2(0, HUD_H)
	arena.size = Vector2(w, h - HUD_H - TRAY_H)
	if state != null and not _fighting:
		_refresh_board()


func _floor() -> Rect2:
	# the backdrop image has a frame around the playable floor
	var s := arena.size
	return Rect2(s.x * 0.045, s.y * 0.022, s.x * 0.91, s.y * 0.954)


func _to_px(x: float, y: float) -> Vector2:
	var f := _floor()
	var vy := 50.0 + (y - 50.0) * 0.86
	return f.position + Vector2(x / 100.0 * f.size.x, vy / 100.0 * f.size.y)


func _update_hud() -> void:
	round_label.text = "Showdown" if state.showdown else "Round %d" % max(1, state.round_no)
	name_e.text = state.names.e
	for side in ["p", "e"]:
		for i in 3:
			var on: bool = i < state.lives[side]
			var col := (Color("4aa3ff") if side == "p" else Color("ff5066")) if on else Color("2a2168")
			hearts[side][i].add_theme_stylebox_override("panel", _box(col, 8, 2, INK))


func _show_banner(text: String, col := Color("ffe08a")) -> void:
	banner.text = text
	banner.add_theme_color_override("font_color", col)
	banner.pivot_offset = arena.size / 2.0
	banner.scale = Vector2(0.6, 0.6)
	banner.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_property(banner, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.7)
	tw.tween_property(banner, "modulate:a", 0.0, 0.3)


# ------------------------------------------------------------------ home

func _show_home() -> void:
	_clear(home)
	home.visible = true
	var bg := ColorRect.new()
	bg.color = Color("4b3ea6")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	home.add_child(bg)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 22
	v.offset_right = -22
	v.offset_top = 70
	v.offset_bottom = -40
	v.add_theme_constant_override("separation", 16)
	home.add_child(v)
	var title := _label("Roll Call", 76, IVORY, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_constant_override("outline_size", 14)
	v.add_child(title)
	var sub := _label("Draft heroes, roll the dice, win the brawl.", 16, MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	# the starting squad on show
	var stage := Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.custom_minimum_size = Vector2(0, 220)
	stage.clip_contents = true
	v.add_child(stage)
	var pic := TextureRect.new()
	pic.texture = Data.tex("res://art/scenes/glade.png")
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage.add_child(pic)
	var line := Node2D.new()
	stage.add_child(line)
	var deck: Array = Data.start_deck
	stage.resized.connect(func():
		_clear(line)
		for i in deck.size():
			var c := Character.new()
			line.add_child(c)
			c.build(deck[i], "p")
			var s: float = min(stage.size.x / (deck.size() * 62.0), 1.0)
			c.scale = Vector2(s, s)
			c.position = Vector2(stage.size.x * (i + 0.5) / deck.size(), stage.size.y * 0.82))
	var play := _button("Battle", "gold", 36)
	play.custom_minimum_size = Vector2(0, 76)
	play.pressed.connect(_start_match)
	v.add_child(play)
	var note := _label("Godot port, first milestone: one Battle match against the rival.", 12, MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)


# ------------------------------------------------------------------ match flow

func _start_match() -> void:
	home.visible = false
	state = MatchState.new()
	var pool: Array = Data.hero_ids.duplicate()
	pool.shuffle()
	state.setup(Data.start_deck, pool.slice(0, 6), 0.5, Data.rivals[randi() % Data.rivals.size()])
	speed = 1.0
	_next_round()


func _next_round() -> void:
	_fighting = false
	state.start_round()
	_update_hud()
	_refresh_board()
	_tray_message("Round %d" % state.round_no if not state.showdown else "Showdown!", "Two picks, every card counts double." if state.showdown else ("Comeback: one extra pick." if state.lost.p else "Recruit your squad."))
	_show_banner("Showdown!" if state.showdown else "Round %d" % state.round_no)
	picks_left = state.picks_for("p")
	rival_picks_left = state.picks_for("e")
	await _wait(1.0)
	_next_offer([])


func _next_offer(avoid: Array) -> void:
	if picks_left <= 0:
		await _rival_catch_up()
		_start_dice()
		return
	offer = state.offer_for("p", avoid)
	if offer.is_empty():
		picks_left = 0
		await _rival_catch_up()
		_start_dice()
		return
	_tray_draft()


func _rival_catch_up() -> void:
	while rival_picks_left > 0:
		rival_picks_left -= 1
		if state.ai_pick() != null:
			_refresh_board()
			await _wait(0.35)


func _take_card(i: int) -> void:
	var o: Dictionary = offer[i]
	if state.apply_card("p", o.id, o.t) == null:
		return
	picks_left -= 1
	if rival_picks_left > 0:
		rival_picks_left -= 1
		state.ai_pick()
	_refresh_board()
	_tray_message("Recruit a hero", "%s joins the squad." % Data.heroes[o.id].name if o.t == "new" else "%s levels up." % Data.heroes[o.id].name)
	await _wait(0.55)
	_next_offer([])


func _start_dice() -> void:
	dice = [0, 0, 0, 0, 0]
	held = [false, false, false, false, false]
	rolls_left = 3 + (1 if state.has_lou("p") else 0)
	chosen_code = ""
	state.ai_plan()
	_tray_dice()


func _roll() -> void:
	if rolls_left <= 0:
		return
	rolls_left -= 1
	for i in 5:
		if not held[i] or dice[i] == 0:
			dice[i] = randi() % 6 + 1
	_tray_dice()


func _choose_combo(code: String) -> void:
	chosen_code = code
	_tray_infuse()


func _infuse(uid: int) -> void:
	state.player_infuse(uid, chosen_code, dice)
	_refresh_board()
	var m = state.member("p", uid)
	var key := "p:%d:0" % uid
	if views.has(key):
		views[key].node.play("wake" if Data.heroes[m.id].aff == chosen_code else "cast2")
	await _wait(0.9)
	_tray_ready()


func _fight() -> void:
	battle = Battle.new()
	battle.setup(state)
	battle.event.connect(_on_battle_event)
	_refresh_board(true)
	battle.start()
	_show_banner("Fight!", Color("ffb3bc"))
	_tray_battle()
	_acc = 0.0
	_fighting = true


func _process(delta: float) -> void:
	if not _fighting:
		return
	_acc += delta * speed
	var guard := 0
	while _acc >= Battle.STEP and guard < 30:
		_acc -= Battle.STEP
		guard += 1
		if battle.step(Battle.STEP):
			_fighting = false
			_after_battle()
			return
	_update_meters()


func _after_battle() -> void:
	_update_meters()
	var w = battle.winner
	for key in views:
		var v: Dictionary = views[key]
		if v.unit.alive and v.unit.side == w:
			v.node.play("win", true)
	_show_banner("Round won!" if w == "p" else ("Round lost" if w == "e" else "Draw!"), Color("ffe08a") if w == "p" else Color("ffb3bc"))
	await _wait(0.9)
	state.settle(w)
	_update_hud()
	_tray_result(w)


# ------------------------------------------------------------------ board

func _refresh_board(in_battle := false) -> void:
	_clear(unit_layer)
	_clear(fx_layer)
	views.clear()
	var lays := {"p": Battle.layout(state.sq.p, "p"), "e": Battle.layout(state.sq.e, "e")}
	var rows: int = max(lays.p.rows, lays.e.rows)
	var widest: int = max(lays.p.widest, lays.e.widest)
	var f := _floor()
	var cs: float = clamp(min(f.size.y * 0.38 * 0.86 / rows * 1.12, f.size.x * 0.86 / widest * 1.4), 26.0, 112.0)
	var sc := cs * 1.12 / 112.0
	if in_battle:
		for u in battle.units:
			_add_view(u.side, u.id, u.uid, u.k, u.lv, u.x, u.y, sc, u)
	else:
		for side in ["p", "e"]:
			for s in lays[side].slots:
				_add_view(side, s.m.id, s.m.uid, s.k, s.m.lv, s.x, s.y, sc, null)


func _add_view(side: String, id: String, uid: int, k: int, lv: int, x: float, y: float, sc: float, unit) -> void:
	var c := Character.new()
	unit_layer.add_child(c)
	c.build(id, side)
	c.scale = Vector2(sc, sc)
	c.position = _to_px(x, y) + Vector2(0, 34.0 * sc)
	var b = state.boost[side]
	var boosted: bool = b != null and b.uid == uid
	c.awake = boosted and b.code == Data.heroes[id].aff if unit == null else unit.skill
	c.queue_redraw()
	var bar := UnitBar.new()
	bar.side = side
	bar.level = lv
	bar.show_bar = unit != null
	bar.top = -124.0 * float(Data.rigs[id].scale)
	c.add_child(bar)
	var tag: Label = null
	if c.awake:
		tag = _label(Data.heroes[id].skill, 15, Color("062b30"))
		tag.autowrap_mode = TextServer.AUTOWRAP_OFF
		var pc := PanelContainer.new()
		var sb := _box(Color("5ff0ff"), 8, 2, INK)
		sb.set_content_margin_all(3)
		pc.add_theme_stylebox_override("panel", sb)
		pc.add_child(tag)
		pc.position = Vector2(-40, 18)
		pc.scale = Vector2(1.0, 1.0) / max(0.5, sc) * 0.72
		c.add_child(pc)
	views["%s:%d:%d" % [side, uid, k]] = {"node": c, "bar": bar, "unit": unit, "home": c.position}
	if unit != null:
		bar.set_values(unit.hp / unit.maxhp, unit.sh / unit.maxhp)


func _view(u) -> Dictionary:
	return views.get("%s:%d:%d" % [u.side, u.uid, u.k], {})


func _float(u, text: String, cls: String) -> void:
	var v := _view(u)
	if v.is_empty():
		return
	var col := Color.WHITE
	var size := 20
	match cls:
		"crit":
			col = Color("ffd23f")
			size = 28
		"heal":
			col = Color("8dffab")
		"sk":
			col = Color("5ff0ff")
			size = 18
		"sh":
			col = Color("bfe6ff")
			size = 16
	var l := _label(text, size, col, true)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", INK)
	fx_layer.add_child(l)
	var node: Node2D = v.node
	l.position = node.position + Vector2(randf_range(-22, 6), -110.0 * node.scale.y)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 34.0, 0.7 / speed).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.7 / speed).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(l.queue_free)


func _on_battle_event(kind: String, a: Array) -> void:
	match kind:
		"attack":
			var v := _view(a[0])
			if not v.is_empty():
				v.node.play("atk", false, speed)
		"anim":
			var v := _view(a[0])
			if not v.is_empty():
				v.node.play(a[1], false, speed)
		"lunge":
			var v := _view(a[0])
			var t := _view(a[1])
			if v.is_empty() or t.is_empty():
				return
			var n: Node2D = v.node
			var to: Vector2 = v.home.lerp(t.home, 0.55)
			var tw := create_tween()
			tw.tween_property(n, "position", to, 0.13 / speed).set_ease(Tween.EASE_IN)
			tw.tween_property(n, "position", v.home, 0.2 / speed).set_ease(Tween.EASE_OUT)
		"proj":
			_projectile(a[0], a[1], a[2], a[3])
		"hit":
			var t := _view(a[1])
			if t.is_empty():
				return
			var unit: Battle.Unit = a[1]
			t.bar.set_values(unit.hp / unit.maxhp, unit.sh / unit.maxhp)
			if a[4]:
				return
			if a[5]:
				_float(unit, "Blocked", "sh")
			elif a[3]:
				_float(unit, "%d!" % a[2], "crit")
			elif a[2] >= 8 and battle.units.size() <= 16:
				_float(unit, str(a[2]), "dm")
			var n: Node2D = t.node
			n.modulate = Color(2.2, 2.2, 2.2)
			var tw := create_tween()
			tw.tween_property(n, "modulate", _tint(unit), 0.16 / speed)
		"heal":
			var t := _view(a[0])
			if t.is_empty():
				return
			var unit: Battle.Unit = a[0]
			t.bar.set_values(unit.hp / unit.maxhp, unit.sh / unit.maxhp)
			if not a[2] and a[1] > 0:
				_float(unit, "+%d" % a[1], "heal")
		"die":
			var t := _view(a[0])
			if t.is_empty():
				return
			var n: Node2D = t.node
			n.stop()
			n.dead = true
			n.queue_redraw()
			t.bar.show_bar = false
			t.bar.queue_redraw()
			var tw := create_tween()
			tw.set_parallel(true)
			tw.tween_property(n, "rotation", deg_to_rad(82.0), 0.4 / speed).set_ease(Tween.EASE_IN)
			tw.tween_property(n, "modulate", Color(0.6, 0.6, 0.6, 0.4), 0.5 / speed)
		"float":
			_float(a[0], a[1], a[2])
		"status":
			var t := _view(a[0])
			if t.is_empty():
				return
			var unit: Battle.Unit = a[0]
			t.node.modulate = _tint(unit)
			t.node.awake = unit.skill
			t.node.queue_redraw()
			t.bar.set_values(unit.hp / unit.maxhp, unit.sh / unit.maxhp)
		"boom":
			var tw := create_tween()
			var base := arena.position
			for i in 4:
				tw.tween_property(arena, "position", base + Vector2(randf_range(-6, 6), randf_range(-6, 6)), 0.04)
			tw.tween_property(arena, "position", base, 0.04)


func _tint(u: Battle.Unit) -> Color:
	if not u.alive:
		return Color(0.6, 0.6, 0.6, 0.4)
	if u.frozen > 0.0:
		return Color(1.0, 0.9, 0.6) if u.stunned else Color(0.6, 0.85, 1.25)
	if u.burn > 0.0:
		return Color(1.25, 0.8, 0.6)
	if u.vuln > 1.0:
		return Color(0.85, 0.75, 1.1)
	if u.slow > 0.0:
		return Color(0.8, 0.92, 1.1)
	return Color.WHITE


func _projectile(u, t, kind: String, dur: float) -> void:
	var a := _view(u)
	var b := _view(t)
	if a.is_empty() or b.is_empty():
		return
	var cols := {"arrow": "e8c48a", "bomb": "2b2630", "ice": "8fe9ff", "coin": "ffd23f", "heal": "8dffab", "hex": "9dff7a", "fire": "ff7a2c", "card": "fff8e6", "dark": "b56cff", "note": "ffd23f"}
	var p := Panel.new()
	var r := 13.0 if kind == "bomb" else 9.0
	p.size = Vector2(r, r)
	p.add_theme_stylebox_override("panel", _box(Color(cols.get(kind, "ffffff")), int(r), 2, INK))
	fx_layer.add_child(p)
	var from: Vector2 = a.node.position + Vector2(10, -60.0 * a.node.scale.y)
	var to: Vector2 = b.node.position + Vector2(0, -50.0 * b.node.scale.y)
	p.position = from
	var tw := create_tween()
	tw.tween_property(p, "position", to, dur / speed)
	tw.tween_callback(p.queue_free)


func _update_meters() -> void:
	if bar_p == null or not is_instance_valid(bar_p) or battle == null:
		return
	var tot := {"p": [0.0, 0.0, 0], "e": [0.0, 0.0, 0]}
	for u in battle.units:
		tot[u.side][0] += max(0.0, u.hp)
		tot[u.side][1] += u.maxhp
		if u.alive:
			tot[u.side][2] += 1
	bar_p.value = 100.0 * tot.p[0] / max(1.0, tot.p[1])
	bar_e.value = 100.0 * tot.e[0] / max(1.0, tot.e[1])
	left_p.text = "%d left" % tot.p[2]
	left_e.text = "%d left" % tot.e[2]


# ------------------------------------------------------------------ tray screens

func _tray_head(title: String, sub: String) -> void:
	_clear(tray_box)
	var t := _label(title, 30, IVORY, true)
	tray_box.add_child(t)
	if sub != "":
		tray_box.add_child(_label(sub, 14, MUTED))


func _tray_message(title: String, sub: String) -> void:
	_tray_head(title, sub)


func _tray_draft() -> void:
	_tray_head("Recruit a hero", "Tap a card. %d pick%s left." % [picks_left, "" if picks_left == 1 else "s"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tray_box.add_child(row)
	for i in offer.size():
		row.add_child(_card(offer[i], i))
	if state.rerolls > 0:
		var rr := _button("Deal three new cards (once a match)", "ghost", 14)
		rr.pressed.connect(func():
			state.rerolls -= 1
			_next_offer(offer.map(func(o): return o.id)))
		tray_box.add_child(rr)


func _card(o: Dictionary, i: int) -> Control:
	var h: Dictionary = Data.heroes[o.id]
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 186)
	for st in ["normal", "hover", "pressed"]:
		var s := _box(Color("fbe8bf"), 14, 3, Color("261e60"))
		s.border_width_bottom = 3 if st == "pressed" else 7
		b.add_theme_stylebox_override(st, s)
	b.pressed.connect(func(): _take_card(i))
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 5
	v.offset_right = -5
	v.offset_top = 5
	v.offset_bottom = -9
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var art := PanelContainer.new()
	var ab := _box(Color(h.color).darkened(0.1), 10, 2, Color(0, 0, 0, 0.25))
	ab.set_content_margin_all(0)
	art.add_theme_stylebox_override("panel", ab)
	art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic := TextureRect.new()
	pic.texture = Data.tex("res://art/chars/%s/full.png" % o.id)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art.add_child(pic)
	v.add_child(art)
	var m = state.find("p", o.id)
	var badge := "New" if o.t == "new" else "Level %d" % min(3, m.lv + (2 if state.showdown else 1))
	var nm := _label(h.name, 19, Color("362b6e"))
	nm.add_theme_font_override("font", font_title)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.autowrap_mode = TextServer.AUTOWRAP_OFF
	nm.clip_text = true
	v.add_child(nm)
	var role := _label("%s · %s" % [badge, h.role], 11, Color("7a6a9a"))
	role.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	role.autowrap_mode = TextServer.AUTOWRAP_OFF
	role.clip_text = true
	v.add_child(role)
	var combo := _label("%s: %s" % [Data.combos[h.aff].s, h.skill], 11, Color("0a5560"))
	combo.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	combo.autowrap_mode = TextServer.AUTOWRAP_OFF
	combo.clip_text = true
	v.add_child(combo)
	return b


func _tray_dice() -> void:
	var rolled: bool = dice[0] != 0
	_tray_head("Roll the dice" if not rolled else "Build a combo", "Tap dice to hold them, then pick a score." if rolled else "Up to %d rolls. Outlined scores wake a skill." % rolls_left)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	tray_box.add_child(row)
	for i in 5:
		var d := Die.new()
		d.value = dice[i]
		d.held = held[i]
		d.enabled = rolled and rolls_left > 0
		d.tapped.connect(func():
			held[i] = not held[i]
			d.held = held[i])
		row.add_child(d)
	var rb := _button("Roll the dice" if not rolled else ("Roll again (%d left)" % rolls_left if rolls_left > 0 else "No rolls left"), "gold", 22)
	rb.disabled = rolls_left <= 0
	rb.pressed.connect(_roll)
	tray_box.add_child(rb)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	tray_box.add_child(grid)
	var affs := {}
	for m in state.sq.p:
		affs[Data.heroes[m.id].aff] = true
	for code in Data.order:
		var sc := Data.score(code, dice) if rolled else 0
		var spent: bool = state.used.p.has(code)
		var ok: bool = rolled and not spent and (sc > 0 or code == "ch")
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 38)
		b.text = "%s\n%s" % [Data.combos[code].s, ("+%d%%" % Data.bp(code, sc)) if ok else ("used" if spent else "-")]
		b.add_theme_font_size_override("font_size", 11)
		b.disabled = not ok
		var wake: bool = affs.has(code)
		var s := _box(Color("fbe8bf") if ok else Color("3b2f8a"), 9, 2, Color("5ff0ff") if (wake and not spent) else Color("261e60"))
		s.set_content_margin_all(2)
		for st in ["normal", "hover", "pressed", "disabled"]:
			b.add_theme_stylebox_override(st, s)
		b.add_theme_color_override("font_color", Color("362b6e"))
		b.add_theme_color_override("font_hover_color", Color("362b6e"))
		b.add_theme_color_override("font_pressed_color", Color("362b6e"))
		b.add_theme_color_override("font_disabled_color", Color("a99fe0"))
		b.pressed.connect(func(): _choose_combo(code))
		grid.add_child(b)


func _tray_infuse() -> void:
	var sc := Data.score(chosen_code, dice)
	_tray_head("Infuse a hero", "%s gives +%d%% power. Pick who gets it." % [Data.combos[chosen_code].n, Data.bp(chosen_code, sc)])
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	tray_box.add_child(grid)
	for m in state.sq.p:
		var h: Dictionary = Data.heroes[m.id]
		var wakes: bool = h.aff == chosen_code
		var b := _button("%s%s" % [h.name, "  wakes %s" % h.skill if wakes else ""], "gold" if wakes else "ghost", 15)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		var uid: int = m.uid
		b.pressed.connect(func(): _infuse(uid))
		grid.add_child(b)
	var back := _button("Back to the scores", "ghost", 14)
	back.pressed.connect(_tray_dice)
	tray_box.add_child(back)


func _boost_line(side: String) -> String:
	var b = state.boost[side]
	var m = state.member(side, b.uid)
	var h: Dictionary = Data.heroes[m.id]
	var txt := "%s on %s, +%d%%" % [Data.combos[b.code].n, h.name, Data.bp(b.code, b.score)]
	if h.aff == b.code:
		txt += ". %s awake" % h.skill
	return txt


func _tray_ready() -> void:
	_tray_head("Squads set", "")
	for side in ["p", "e"]:
		var pc := PanelContainer.new()
		pc.add_theme_stylebox_override("panel", _box(Color("2a2168"), 12, 2, Color("4aa3ff") if side == "p" else Color("ff5066")))
		var d: Array = state.boost[side].dice
		pc.add_child(_label("%s  [%s]\n%s" % [state.names[side], " ".join(d.map(func(x): return str(x))), _boost_line(side)], 14))
		tray_box.add_child(pc)
	var go := _button("Fight!", "red", 30)
	go.pressed.connect(_fight)
	tray_box.add_child(go)


func _tray_battle() -> void:
	_clear(tray_box)
	var top := HBoxContainer.new()
	var t := _label("Brawl!", 30, IVORY, true)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	var sb := _button("%dx speed" % int(speed), "ghost", 15)
	sb.pressed.connect(func():
		speed = 2.0 if speed == 1.0 else (3.0 if speed == 2.0 else 1.0)
		sb.text = "%dx speed" % int(speed))
	top.add_child(sb)
	tray_box.add_child(top)
	tray_box.add_child(_label("The squads fight on their own.", 14, MUTED))
	for side in ["p", "e"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var who := _label("You" if side == "p" else "Rival", 15, Color("9fd2ff") if side == "p" else Color("ffa3ae"))
		who.custom_minimum_size = Vector2(54, 0)
		row.add_child(who)
		var pb := ProgressBar.new()
		pb.show_percentage = false
		pb.custom_minimum_size = Vector2(0, 22)
		pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pb.add_theme_stylebox_override("background", _box(Color("1f1850"), 11, 2, Color("1a1440")))
		pb.add_theme_stylebox_override("fill", _box(Color("3d8ff0") if side == "p" else Color("f04a62"), 11))
		pb.value = 100
		row.add_child(pb)
		var left := _label("", 16, Color.WHITE)
		left.custom_minimum_size = Vector2(58, 0)
		left.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(left)
		tray_box.add_child(row)
		if side == "p":
			bar_p = pb
			left_p = left
		else:
			bar_e = pb
			left_e = left
	_update_meters()


func _tray_result(w) -> void:
	var over := state.is_over()
	var title := "Victory" if w == "p" else ("Defeat" if w == "e" else "Draw")
	var sub := "No hearts lost."
	if over:
		sub = "%s is out of hearts." % state.names.e if state.lives.e <= 0 else "You are out of hearts."
	elif w == "p":
		sub = "%s gets an extra pick next round." % state.names.e
	elif w == "e":
		sub = "You get an extra pick next round."
	_tray_head(title, sub)
	var mvp = null
	for u in battle.units:
		if u.side == ("e" if w == "e" else "p") and (mvp == null or u.dealt > mvp.dealt):
			mvp = u
	if mvp != null:
		tray_box.add_child(_label("%s: %s, %d damage dealt" % ["Your MVP" if mvp.side == "p" else "%s's MVP" % state.names.e, mvp.h.name, mvp.dealt], 14, MUTED))
	if over:
		var won: bool = state.lives.e <= 0
		tray_box.add_child(_label("You won the match!" if won else "%s won this match." % state.names.e, 22, Color("ffe08a") if won else Color("ffb3bc"), true))
		var again := _button("Play again", "gold", 26)
		again.pressed.connect(_start_match)
		tray_box.add_child(again)
		var back := _button("Back to home", "ghost", 15)
		back.pressed.connect(func():
			_clear(unit_layer)
			state = null
			_show_home())
		tray_box.add_child(back)
	else:
		var nx := _button("Next round", "gold", 26)
		nx.pressed.connect(_next_round)
		tray_box.add_child(nx)
