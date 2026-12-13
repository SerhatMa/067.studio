extends Control
## The match screen (HUD, arena, action tray) for Battle, Ranked and Endless, with the hub on top between matches.
## The interface is built in code so the project has no hand-edited scene files to keep in sync.

const TRAY_H := 376.0
const HUD_H := 58.0
const Die := preload("res://scripts/die.gd")
const UnitBar := preload("res://scripts/unit_bar.gd")
const Parts := preload("res://scripts/tray_parts.gd")
const BOT_LV := [1, 1, 2, 3, 3]

var hub: Hub
var state: MatchState
var battle: Battle
var mode := "battle"
var speed := 1.0
var _acc := 0.0
var _fighting := false
var _run := 0            # goes up whenever a match starts or is left; async steps check it and stop if it changed
var _plan := {}          # the rival's dice turn for this round
var _reveal_e := false   # the rival's boost is hidden until their dice have been shown
var _paid := false

var hud: Control
var arena: Control
var backdrop: TextureRect
var unit_layer: Node2D
var fx: Fx
var float_layer: Node2D
var banner: Label
var banner_sub: Label
var tray: PanelContainer
var tray_box: VBoxContainer
var hearts := {"p": [], "e": []}
var heart_rows := {}
var info_labels := {}
var name_labels := {}
var round_label: Label

var views := {}          # "side:uid:k" -> {node, bar, unit, home, m}
var dice: Array = [0, 0, 0, 0, 0]
var held: Array = [false, false, false, false, false]
var rolls_left := 0
var picks_left := 0
var rival_picks_left := 0
var offer: Array = []
var chosen_code := ""
var _rolling := false
var _picking := false      # a score is chosen and the player is picking the hero to infuse
var _hero_cards := {}      # uid -> card button while picking
var _back_btn: Button
var bar_p: ProgressBar
var bar_e: ProgressBar
var left_p: Label
var left_e: Label


func _ready() -> void:
	theme = UI.theme
	UI.host = self
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_apply_safe_area()
	get_tree().root.size_changed.connect(_apply_safe_area)
	_build_layout()
	hub = Hub.new()
	add_child(hub)
	hub.play.connect(start_mode)
	resized.connect(_relayout)


## Keeps the interface clear of notches and gesture bars on phones.
func _apply_safe_area() -> void:
	if not OS.has_feature("mobile"):
		return
	var win := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if win.y <= 0 or safe.size.y <= 0:
		return
	var k := get_viewport_rect().size.y / float(win.y)
	offset_top = max(0, safe.position.y) * k
	offset_bottom = -max(0, win.y - safe.end.y) * k


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_back()


## The phone's back button: close the top sheet, else offer to leave the match, else quit from the hub.
func _back() -> void:
	for i in range(get_child_count() - 1, -1, -1):
		var c := get_child(i)
		if c is Control and c.z_index >= 20 and not c.is_queued_for_deletion():
			if c.z_index == 20:
				c.queue_free()
			return
	if state != null:
		_ask_leave()
	else:
		get_tree().quit()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


# ------------------------------------------------------------------ layout

func _build_layout() -> void:
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	arena = Control.new()
	arena.clip_contents = true
	arena.gui_input.connect(_arena_input)
	add_child(arena)
	backdrop = TextureRect.new()
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.texture = Data.tex("res://art/scenes/glade.png")
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arena.add_child(backdrop)
	unit_layer = Node2D.new()
	unit_layer.y_sort_enabled = true
	arena.add_child(unit_layer)
	fx = Fx.new()
	arena.add_child(fx)
	float_layer = Node2D.new()
	arena.add_child(float_layer)
	var bv := UI.vbox(0)
	bv.set_anchors_preset(Control.PRESET_FULL_RECT)
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arena.add_child(bv)
	banner = UI.label("", 50, Color("ffe08a"), true)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_constant_override("outline_size", 12)
	bv.add_child(banner)
	banner_sub = UI.label("", 17, UI.IVORY)
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub.add_theme_color_override("font_outline_color", Color("1f1850"))
	banner_sub.add_theme_constant_override("outline_size", 6)
	bv.add_child(banner_sub)
	banner.modulate.a = 0.0
	banner_sub.modulate.a = 0.0

	hud = UI.panel(Color("5546b8"), 0, 0, UI.INK, 8)
	add_child(hud)
	var row := UI.hbox(8)
	hud.add_child(row)
	row.add_child(_hud_side("p"))
	round_label = UI.line("Round 1", 21, Color("3d1c05"))
	round_label.add_theme_font_override("font", UI.font_title)
	var pill := UI.panel(UI.GOLD, 12, 3, Color("4a2408"), 6)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.add_child(round_label)
	row.add_child(pill)
	row.add_child(_hud_side("e"))
	var quit := UI.button("Quit", "ghost", 13)
	quit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	quit.pressed.connect(_ask_leave)
	row.add_child(quit)

	tray = PanelContainer.new()
	var ts := UI.box(UI.PANEL, 24, 0, UI.INK, 14)
	ts.corner_radius_bottom_left = 0
	ts.corner_radius_bottom_right = 0
	tray.add_theme_stylebox_override("panel", ts)
	add_child(tray)
	tray_box = UI.vbox(10)
	tray.add_child(tray_box)
	# keep the tray at its fixed height even if its content asks for more for a frame
	tray.resized.connect(func():
		var want := Vector2(size.x, TRAY_H)
		if tray.size != want:
			tray.set_deferred("size", want)
			tray.set_deferred("position", Vector2(0, size.y - TRAY_H)))
	_relayout()


func _hud_side(side: String) -> Control:
	var v := UI.vbox(2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var n := UI.fit("", 14)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if side == "p" else HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(n)
	name_labels[side] = n
	var hb := UI.hbox(5)
	hb.alignment = BoxContainer.ALIGNMENT_BEGIN if side == "p" else BoxContainer.ALIGNMENT_END
	for i in 3:
		var ic := UI.icon("heart", 17)
		hb.add_child(ic)
		hearts[side].append(ic)
	v.add_child(hb)
	heart_rows[side] = hb
	var info := UI.fit("", 12, UI.MUTED)
	info.horizontal_alignment = n.horizontal_alignment
	info.visible = false
	v.add_child(info)
	info_labels[side] = info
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
	name_labels.p.text = state.names.p
	name_labels.e.text = state.names.e
	if state.endless:
		round_label.text = ("Boss wave %d" if state.end.boss else "Wave %d") % max(1, state.round_no)
		var fallen: int = state.end.fallen.size()
		info_labels.p.text = "%d in squad%s" % [state.sq.p.size(), ", %d lost" % fallen if fallen > 0 else ""]
		info_labels.e.text = "%d %s" % [state.sq.e.size(), "foe" if state.sq.e.size() == 1 else "foes"]
	else:
		round_label.text = "Showdown" if state.showdown else "Round %d" % max(1, state.round_no)
	for side in ["p", "e"]:
		heart_rows[side].visible = not state.endless
		info_labels[side].visible = state.endless
		for i in 3:
			hearts[side][i].modulate = Color.WHITE if i < state.lives[side] else Color(0.15, 0.12, 0.35, 0.9)


func _show_banner(text: String, sub := "", col := Color("ffe08a")) -> void:
	banner.text = text
	banner_sub.text = sub
	banner.add_theme_color_override("font_color", col)
	for l in [banner, banner_sub]:
		l.modulate.a = 1.0
		var tw: Tween = l.create_tween()
		tw.tween_interval(0.95)
		tw.tween_property(l, "modulate:a", 0.0, 0.3)
	banner.pivot_offset = banner.size / 2.0
	banner.scale = Vector2(0.6, 0.6)
	var pop := banner.create_tween()
	pop.tween_property(banner, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _shake(amount := 6.0) -> void:
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(int(amount * 5.0))
	var tw := create_tween()
	var base := Vector2(0, HUD_H)
	for i in 4:
		tw.tween_property(arena, "position", base + Vector2(randf_range(-amount, amount), randf_range(-amount, amount)), 0.04)
	tw.tween_property(arena, "position", base, 0.04)


# ------------------------------------------------------------------ starting and leaving

func _levels() -> Dictionary:
	var out := {}
	for id in Save.d.heroes:
		out[id] = int(Save.d.heroes[id].l)
	return out


## Starts a match in "battle", "ranked" or "endless".
func start_mode(md: String) -> void:
	_run += 1
	var run := _run
	mode = md
	hub.visible = false
	_fighting = false
	_paid = false
	battle = null
	state = MatchState.new()
	state.names.p = Save.d.name
	backdrop.texture = Data.tex("res://art/scenes/%s.png" % Hub.scene_for(md))
	UI.clear(tray_box)
	if md == "endless":
		state.setup_endless(Save.d.heroes.keys(), _levels())
		_refresh_board()
		_next_wave()
		return
	var ai := Save.arena_idx()
	var pool: Array
	var skill := 0.0
	var rival_name := ""
	if md == "ranked":
		Save.roll_season()
		var rv := Save.make_rival()
		state.rk = rv
		skill = clamp((rv.rr - 1000) / 900.0, 0.0, 1.0)
		pool = Data.start_deck.duplicate()
		for k in min(4, 1 + int((rv.rr - 1000) / 180)):
			pool.append_array(Save.m.ARENAS[k].un)
		state.bot_lv = rv.lv
		rival_name = rv.n
	else:
		skill = ai * 0.2
		pool = Save.pool()
		state.bot_lv = BOT_LV[ai]
		var bots: Array = Save.m.ARENAS[ai].bots
		rival_name = bots[randi() % bots.size()]
	pool.shuffle()
	state.setup(Save.d.deck, pool.slice(0, 6), skill, rival_name)
	state.mode = md
	state.levels = _levels()
	_update_hud()
	_refresh_board()
	await _vs_intro()
	if run != _run:
		return
	_next_round()


func _vs_intro() -> void:
	var o := UI.overlay(Color(0.1, 0.07, 0.3, 0.94))
	var body: VBoxContainer = o.body
	var ranked := state.rk != null
	var who := func(nm: String, rating: int, col: Color) -> Control:
		var p := UI.panel(col, 16, 3, UI.INK, 12)
		var h := UI.hbox(10)
		if ranked:
			h.add_child(UI.badge(rating, 44))
		var v := UI.vbox(0)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_child(UI.fit(nm, 26, UI.IVORY, true))
		if ranked:
			v.add_child(UI.line("%s  ·  %d" % [Save.rk_info(rating).name, rating], 13))
		h.add_child(v)
		p.add_child(h)
		return p
	body.add_child(who.call(state.names.e, state.rk.rr if ranked else 0, Color("c0364a")))
	var vs := UI.label("VS", 64, Color("ffe08a"), true)
	vs.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(vs)
	body.add_child(who.call(state.names.p, Save.d.rk.r, Color("2f6fd0")))
	var tag := ""
	if ranked:
		var gap: int = state.rk.rr - Save.d.rk.r
		tag = "Underdog match: big bonus if you win" if gap >= 60 else ("Fair fight: bonus rating and gold" if gap >= 0 else "You are favoured: smaller gain")
		if state.rk.lv > 1:
			tag += "\nTheir heroes are level %d." % state.rk.lv
	else:
		tag = Save.arena().n
	var tl := UI.label(tag, 15, UI.MUTED)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(tl)
	Sfx.play("horn")
	await _wait(0.5 if UI.auto else (2.0 if ranked else 1.5))
	UI.close(o.root)


func _ask_leave() -> void:
	if state == null:
		return
	var s := UI.sheet("Leave the match?", 0.3)
	var note := "The run ends here and you keep what you earned." if state.endless else ("Leaving a ranked match counts as a loss." if mode == "ranked" else "You get no rewards for an unfinished match.")
	s.body.add_child(UI.label(note, 15, UI.MUTED))
	var row := UI.hbox(8)
	var stay := UI.button("Keep playing", "gold", 18)
	stay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stay.pressed.connect(func(): UI.close(s.root))
	row.add_child(stay)
	var go := UI.button("Leave", "ghost", 18)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.pressed.connect(func():
		UI.close(s.root)
		_run += 1
		_fighting = false
		if state.endless:
			_finish_run()
		elif mode == "ranked" and not _paid:
			state.lives.p = 0
			_finish_match()
		else:
			_go_home())
	row.add_child(go)
	s.body.add_child(row)


## Removes every sheet and overlay. Used when leaving a screen from code (and by the tests).
func close_overlays() -> void:
	for c in get_children():
		if c is Control and c.z_index >= 20:
			c.queue_free()


func _go_home() -> void:
	_run += 1
	_fighting = false
	UI.clear(unit_layer)
	UI.clear(float_layer)
	views.clear()
	state = null
	battle = null
	hub.visible = true


# ------------------------------------------------------------------ round flow

func _next_round() -> void:
	if state.endless:
		_next_wave()
		return
	var run := _run
	_fighting = false
	_reveal_e = false
	state.start_round()
	_update_hud()
	_refresh_board()
	var sub := "Two picks, every card counts double" if state.showdown else ("Comeback: one extra pick" if state.lost.p else "Recruit your squad")
	_tray_message("Showdown!" if state.showdown else "Round %d" % state.round_no, sub + ".")
	_show_banner("Showdown!" if state.showdown else "Round %d" % state.round_no, sub)
	Sfx.play("horn")
	picks_left = state.picks_for("p")
	rival_picks_left = state.picks_for("e")
	await _wait(1.0)
	if run != _run:
		return
	_next_offer([])


func _next_wave() -> void:
	var run := _run
	_fighting = false
	_reveal_e = true
	state.wave_setup()
	var w := state.round_no
	_update_hud()
	_refresh_board()
	var sub: String = "Fallen heroes stay down. Pick three to start" if w == 1 else str(state.names.e) + (", scorecard refreshed" if w % 5 == 1 else "")
	_tray_message("Boss wave %d" % w if state.end.boss else "Wave %d" % w, sub + ".")
	_show_banner("Boss wave %d" % w if state.end.boss else "Wave %d" % w, sub, Color("ffb3bc") if state.end.boss else Color("ffe08a"))
	Sfx.play("horn")
	if state.end.boss:
		_shake(8.0)
	picks_left = state.wave_picks()
	rival_picks_left = 0
	await _wait(1.0)
	if run != _run:
		return
	_next_offer([])


func _next_offer(avoid: Array) -> void:
	var run := _run
	if picks_left > 0:
		offer = state.end_offer(avoid) if state.endless else state.offer_for("p", avoid)
	if picks_left <= 0 or offer.is_empty():
		picks_left = 0
		await _rival_catch_up()
		if run != _run:
			return
		if state.sq.p.is_empty():
			# nobody left to field: the wave walks through
			_endless_lost()
			return
		_start_dice()
		return
	_tray_draft()


func _rival_catch_up() -> void:
	var run := _run
	while rival_picks_left > 0 and run == _run:
		rival_picks_left -= 1
		if state.ai_pick() != null:
			_refresh_board()
			Sfx.play("card")
			await _wait(0.35)


func _take_card(i: int) -> void:
	if i < 0 or i >= offer.size() or picks_left <= 0:
		return
	var run := _run
	var o: Dictionary = offer[i]
	var note := ""
	if o.t == "mend":
		state.mend()
		note = "The squad patches itself up."
	else:
		if state.apply_card("p", o.id, o.t) == null:
			return
		var nm: String = Data.heroes[o.id].name
		note = "%s joins the squad." % nm if o.t == "new" else ("%s calls in reinforcements." % nm if o.t == "x2" else "%s levels up." % nm)
	picks_left -= 1
	offer = []
	Sfx.play("pick")
	if rival_picks_left > 0:
		rival_picks_left -= 1
		state.ai_pick()
	_refresh_board()
	_update_hud()
	if o.t == "mend":
		Sfx.play("heal")
		for key in views:
			if key.begins_with("p:"):
				fx.pillar(views[key].node.position, Color("9dffb0"), 110.0 * views[key].node.scale.y, 36.0)
	elif o.t == "new":
		var m = state.find("p", o.id)
		var v: Dictionary = views.get("p:%d:0" % m.uid, {})
		if not v.is_empty():
			fx.ring(v.node.position, Color("fff8e6"), 44.0, 0.35)
	_tray_message("Recruit a hero", note)
	await _wait(0.55)
	if run != _run:
		return
	_next_offer([])


func _start_dice() -> void:
	dice = [0, 0, 0, 0, 0]
	held = [false, false, false, false, false]
	rolls_left = 3 + (1 if state.has_lou("p") else 0)
	chosen_code = ""
	_plan = {} if state.endless else state.ai_plan()
	_tray_dice()


func _roll() -> void:
	if rolls_left <= 0 or _rolling:
		return
	var run := _run
	rolls_left -= 1
	_rolling = true
	Sfx.play("roll")
	var final := dice.duplicate()
	for i in 5:
		if not held[i] or dice[i] == 0:
			final[i] = randi() % 6 + 1
	if not UI.auto:
		for frame in 5:
			for i in 5:
				if not held[i] or final[i] != dice[i] or dice[i] == 0:
					dice[i] = randi() % 6 + 1 if (not held[i] or dice[i] == 0) else dice[i]
			_tray_dice()
			await _wait(0.06)
			if run != _run:
				_rolling = false
				return
	dice = final
	_rolling = false
	Sfx.play("clack")
	_tray_dice()


func _choose_combo(code: String) -> void:
	chosen_code = code
	_picking = true
	_tray_infuse()


func _infuse(uid: int) -> void:
	if not _picking:
		return
	_picking = false
	var run := _run
	state.player_infuse(uid, chosen_code, dice)
	var m = state.member("p", uid)
	var woke: bool = Data.heroes[m.id].aff == chosen_code
	if woke:
		Save.quest_add("wake")
	_refresh_board()
	Sfx.play("infuse")
	for key in views:
		if key.begins_with("p:%d:" % uid):
			var n: Node2D = views[key].node
			n.play("wake" if woke else "cast2")
			fx.pillar(n.position, UI.CYAN if woke else Color("ffd23f"), 130.0 * n.scale.y, 40.0)
			if woke:
				fx.ring(n.position, UI.CYAN, 60.0, 0.5)
	# keep the cards up: the picked hero lifts, the others fade, the line above says what happened
	for k in _hero_cards:
		var c: Button = _hero_cards[k]
		if is_instance_valid(c):
			c.disabled = true
			c.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if k == uid:
				c.position.y -= 3
			else:
				c.modulate = Color(1, 1, 1, 0.35)
	if is_instance_valid(_back_btn):
		_back_btn.text = "Infusing…"
		_back_btn.disabled = true
	var hl := tray_box.get_child(0) if tray_box.get_child_count() > 0 else null
	if hl is RichTextLabel:
		hl.text = "%s: [b][color=#5ff0ff]+%d%% power[/color][/b]%s" % [Data.heroes[m.id].name, Data.bp(chosen_code, Data.score(chosen_code, dice)), (", [b][color=#5ff0ff]%s[/color][/b] awake" % Data.heroes[m.id].skill) if woke else ""]
	await _wait(0.9)
	if run != _run:
		return
	_tray_ready()


func _fight() -> void:
	_reveal_e = true
	battle = Battle.new()
	battle.setup(state)
	battle.event.connect(_on_battle_event)
	_refresh_board(true)
	battle.start()
	_show_banner("Fight!", "", Color("ffb3bc"))
	Sfx.play("horn")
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
	var run := _run
	_update_meters()
	var w = battle.winner
	for key in views:
		var v: Dictionary = views[key]
		if v.unit != null and v.unit.alive and v.unit.side == w:
			v.node.play("win", true)
	if state.endless:
		if w == "p":
			_endless_won()
		else:
			_endless_lost()
		return
	_show_banner("Round won!" if w == "p" else ("Round lost" if w == "e" else "Draw!"), "", Color("ffe08a") if w == "p" else Color("ffb3bc"))
	Sfx.play("win" if w == "p" else "lose")
	if w == "p":
		fx.confetti(40, arena.size)
	await _wait(0.9)
	if run != _run:
		return
	state.settle(w)
	_update_hud()
	if state.is_over():
		await _wait(0.5)
		if run != _run:
			return
		_finish_match()
	else:
		_tray_result(w)


# ------------------------------------------------------------------ endless results

func _mvp(side: String):
	var best = null
	for u in battle.units:
		if u.side == side and (best == null or u.dealt > best.dealt):
			best = u
	return best


func _endless_won() -> void:
	var run := _run
	var wave := state.round_no
	var boss: bool = state.end.boss
	var lost: Array = state.wave_settle(battle.units)
	var pay := Save.finish_wave(wave, boss)
	state.end.gold += pay.gold
	state.end.gems += pay.gems
	if pay.new_best:
		state.end.nb = true
	_update_hud()
	var names: Array = lost.map(func(id): return Data.heroes[id].name)
	_show_banner("Boss down!" if boss else "Wave cleared", ", ".join(names) + " fell" if names.size() > 0 else "")
	Sfx.play("win")
	fx.confetti(100 if boss else 40, arena.size)
	var sub := "%s fell and %s out for this run." % [", ".join(names), "are" if names.size() > 1 else "is"] if names.size() > 0 else "Everyone made it. Health carries into the next wave."
	if boss:
		sub += " Scorecard refreshed, one more redeal."
	_tray_head("Wave %d cleared" % wave, sub)
	var rw := UI.hbox(14)
	rw.add_child(UI.reward_chip({"t": "gold", "n": pay.gold}, 17))
	if pay.gems > 0:
		rw.add_child(UI.reward_chip({"t": "gems", "n": pay.gems}, 17))
	if boss:
		rw.add_child(UI.reward_chip({"t": "chest", "big": 1 if wave % 10 == 0 else 0}, 17))
	tray_box.add_child(rw)
	if pay.first:
		tray_box.add_child(UI.label("First time past wave %d." % wave, 14, UI.GOLD))
	var mvp = _mvp("p")
	if mvp != null:
		tray_box.add_child(_mvp_row(mvp, "MVP"))
	var nx := UI.button("Face the boss" if (wave + 1) % 5 == 0 else "Next wave", "gold", 26)
	nx.pressed.connect(_next_wave)
	tray_box.add_child(nx)
	if boss:
		await _wait(1.0)
		if run != _run:
			return
		await UI.open_chest(wave % 10 == 0, "Boss chest")


func _endless_lost() -> void:
	state.wave_lost()
	_update_hud()
	_show_banner("Overrun", "The horde broke through", Color("ffb3bc"))
	Sfx.play("lose")
	var n: int = state.end.cleared
	_tray_head("Run over", "Your squad held for %d wave%s." % [n, "" if n == 1 else "s"] if n > 0 else "The first wave got through.")
	var b := UI.button("See results", "gold", 26)
	b.pressed.connect(_finish_run)
	tray_box.add_child(b)


func _mvp_row(u, title: String) -> Control:
	var p := UI.panel(UI.DEEP, 12, 0, UI.INK, 8)
	var h := UI.hbox(10)
	h.add_child(UI.portrait(u.id, 44))
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UI.fit("%s: %s" % [title, u.h.name], 15))
	v.add_child(UI.fit("%d damage dealt%s" % [u.dealt, ", %s awake" % u.h.skill if u.skill else ""], 12, UI.MUTED))
	h.add_child(v)
	p.add_child(h)
	return p


# ------------------------------------------------------------------ end of match

func _end_screen(title: String, good: bool, sub: String, squad: Array, stats: Array) -> VBoxContainer:
	var o := UI.overlay(Color(0.1, 0.07, 0.3, 1.0))
	var body: VBoxContainer = o.body
	var t := UI.label(title, 60, Color("ffe08a") if good else Color("ffb3bc"), true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.add_theme_constant_override("outline_size", 12)
	body.add_child(t)
	var s := UI.label(sub, 15, UI.MUTED)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.add_child(s)
	if squad.size() > 0:
		var row := UI.hbox(6)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		for id in squad.slice(0, 6):
			row.add_child(UI.portrait(id, 50, not good))
		body.add_child(row)
	var sg := UI.hbox(8)
	for pair in stats:
		var p := UI.panel(UI.DEEP, 12, 0, UI.INK, 8)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := UI.vbox(0)
		var n := UI.line(str(pair[0]), 24, UI.IVORY, true)
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(n)
		var l := UI.line(pair[1], 11, UI.MUTED)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		p.add_child(v)
		sg.add_child(p)
	body.add_child(sg)
	body.set_meta("root", o.root)
	if good:
		var conf := Fx.new()
		o.root.add_child(conf)
		conf.confetti(120, size)
	return body


func _end_buttons(body: VBoxContainer, again_text: String) -> void:
	var root: Control = body.get_meta("root")
	var again := UI.button(again_text, "gold", 28)
	again.pressed.connect(func():
		UI.close(root)
		start_mode(mode))
	body.add_child(again)
	var home := UI.button("Home", "ghost", 18)
	home.pressed.connect(func():
		UI.close(root)
		_go_home())
	body.add_child(home)


func _mastery_chips(body: VBoxContainer, mastery: Array) -> void:
	for x in mastery:
		var l := UI.label("%s mastery %d: %s" % [Data.heroes[x.id].name, x.l, Save.reward_text(x.r)], 14, Color("d9b3ff"))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(l)


func _reward_row(body: VBoxContainer, rewards: Array) -> void:
	var rw := UI.hbox(16)
	rw.alignment = BoxContainer.ALIGNMENT_CENTER
	for r in rewards:
		rw.add_child(UI.reward_chip(r, 18))
	body.add_child(rw)


func _finish_match() -> void:
	if _paid:
		return
	_paid = true
	_run += 1
	var run := _run
	_fighting = false
	var win: bool = state.lives.e <= 0 and state.lives.p > 0
	var ids: Array = state.sq.p.map(func(m): return m.id)
	var stats := [[state.round_no, "Rounds"], [state.st.won, "Won"], ["+%d%%" % state.st.best if state.st.best > 0 else "-", "Best roll"]]
	var sub: String = "%s is out of hearts." % state.names.e if win else "You are out of hearts."
	Sfx.play("win" if win else "lose")
	var body := _end_screen("Victory!" if win else "Defeat", win, sub, ids, stats)
	if mode == "ranked":
		var res := Save.finish_ranked(win, state.rk.rr, ids, state.mb)
		var card := UI.panel(UI.DEEP, 16, 0, UI.INK, 12)
		var h := UI.hbox(12)
		h.add_child(UI.badge(res.to, 64))
		var v := UI.vbox(2)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var delta := UI.line("%s%d" % ["+" if res.d >= 0 else "", res.d], 34, Color("8dffab") if res.d >= 0 else Color("ffb3bc"), true)
		v.add_child(delta)
		v.add_child(UI.line("%s  ·  %d" % [res.i1.name, res.to], 14))
		v.add_child(UI.bar(Save.rk_pct(res.to) / 100.0, Color(Save.m.LG[res.i1.lg].c), 12))
		h.add_child(v)
		card.add_child(h)
		body.add_child(card)
		var parts: Array = res.parts.map(func(p): return "%s %s%d" % [p[0], "+" if p[1] > 0 else "", p[1]] if p[1] != 0 else str(p[0]))
		var pl := UI.label("  ·  ".join(parts), 13, UI.MUTED)
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		body.add_child(pl)
		if res.move != 0:
			var mv := UI.label("%s %s" % ["Promoted to" if res.move > 0 else "Dropped to", res.i1.name], 20, Color("ffe08a") if res.move > 0 else Color("ffb3bc"), true)
			mv.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			body.add_child(mv)
		_reward_row(body, [{"t": "gold", "n": res.gold}, {"t": "xp", "n": res.xp}])
		_mastery_chips(body, res.mastery)
	else:
		var out := Save.finish_battle(win, ids, state.mb)
		var rw := UI.hbox(16)
		rw.alignment = BoxContainer.ALIGNMENT_CENTER
		var tr := UI.hbox(4)
		tr.add_child(UI.icon("tr", 25))
		tr.add_child(UI.line("%s%d" % ["+" if out.trophies >= 0 else "", out.trophies], 18))
		rw.add_child(tr)
		rw.add_child(UI.reward_chip({"t": "gold", "n": out.gold}, 18))
		rw.add_child(UI.reward_chip({"t": "xp", "n": out.xp}, 18))
		body.add_child(rw)
		if out.new_arena != "":
			var na := UI.label("New arena: %s" % out.new_arena, 22, Color("ffe08a"), true)
			na.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			body.add_child(na)
		_mastery_chips(body, out.mastery)
	_end_buttons(body, "Play again")
	if win:
		await _wait(0.4 if UI.auto else 1.3)
		if run != _run:
			return
		await UI.open_chest(false, "Victory chest")


func _finish_run() -> void:
	if _paid:
		return
	_paid = true
	_run += 1
	_fighting = false
	var n: int = state.end.cleared
	var best: bool = state.end.nb and n > 0
	var fielded: Array = state.end.field.keys()
	var out := Save.finish_run(n, fielded, state.mb)
	Sfx.play("win" if best else "lose")
	var sub := "You cleared %d wave%s before the horde got through." % [n, "" if n == 1 else "s"] if n > 0 else "The horde got through on the first wave."
	var body := _end_screen("New best!" if best else "Run over", best, sub, fielded, [[n, "Waves"], [Save.d.end.best, "Best"], ["+%d%%" % state.st.best if state.st.best > 0 else "-", "Best roll"]])
	var rewards := [{"t": "gold", "n": state.end.gold}]
	if state.end.gems > 0:
		rewards.append({"t": "gems", "n": state.end.gems})
	rewards.append({"t": "xp", "n": out.xp})
	_reward_row(body, rewards)
	_mastery_chips(body, out.mastery)
	_end_buttons(body, "New run")


# ------------------------------------------------------------------ board

func _refresh_board(in_battle := false) -> void:
	UI.clear(unit_layer)
	UI.clear(float_layer)
	views.clear()
	var lays := {"p": Battle.layout(state.sq.p, "p"), "e": Battle.layout(state.sq.e, "e")}
	var rows: int = max(lays.p.rows, lays.e.rows)
	var widest: int = max(lays.p.widest, lays.e.widest)
	var f := _floor()
	var cs: float = clamp(min(f.size.y * 0.38 * 0.86 / rows * 1.12, f.size.x * 0.86 / widest * 1.4), 26.0, 112.0)
	var sc := cs * 1.12 / 112.0
	if in_battle:
		for u in battle.units:
			_add_view(u.side, state.member(u.side, u.uid), u.k, u.x, u.y, sc, u)
	else:
		for side in ["p", "e"]:
			for s in lays[side].slots:
				_add_view(side, s.m, s.k, s.x, s.y, sc, null)


func _add_view(side: String, m: Dictionary, k: int, x: float, y: float, sc: float, unit) -> void:
	var id: String = m.id
	var c := Character.new()
	unit_layer.add_child(c)
	c.build(id, side)
	c.scale = Vector2(sc, sc)
	c.position = _to_px(x, y) + Vector2(0, 34.0 * sc)
	var b = state.boost[side] if (side == "p" or _reveal_e) else null
	var boosted: bool = b != null and b.uid == m.uid
	c.awake = boosted and b.code == Data.heroes[id].aff if unit == null else unit.skill
	c.queue_redraw()
	var bar := UnitBar.new()
	bar.side = side
	bar.level = m.lv
	bar.show_bar = unit != null or (state.endless and side == "p" and float(m.get("hpf", 1.0)) < 0.999)
	bar.top = -124.0 * float(Data.rigs[id].scale)
	c.add_child(bar)
	var tag_panel: Control = null
	if c.awake and k == 0:
		var tag := UI.line(Data.heroes[id].skill, 15, Color("062b30"))
		var pc := UI.panel(UI.CYAN, 8, 2, UI.INK, 3)
		tag_panel = pc
		pc.add_child(tag)
		pc.position = Vector2(-40, 18)
		pc.scale = Vector2(1.0, 1.0) / max(0.5, sc) * 0.72
		pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.add_child(pc)
	views["%s:%d:%d" % [side, m.uid, k]] = {"node": c, "bar": bar, "unit": unit, "home": c.position, "m": m, "side": side, "tag": tag_panel}
	if unit != null:
		bar.set_values(unit.hp / unit.maxhp, unit.sh / unit.maxhp)
	elif bar.show_bar:
		bar.set_values(float(m.get("hpf", 1.0)), 0.0)


## Tapping a hero or monster on the field opens its details.
func _arena_input(ev: InputEvent) -> void:
	if state == null or _fighting or not (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT):
		return
	var best := {}
	var best_d := 1e9
	for key in views:
		var v: Dictionary = views[key]
		var n: Node2D = v.node
		var centre: Vector2 = n.position + Vector2(0, -50.0 * n.scale.y)
		var dist: float = centre.distance_to(ev.position)
		if dist < 62.0 * n.scale.y and dist < best_d:
			best_d = dist
			best = v
	if best.is_empty():
		return
	Sfx.play("tap")
	if _picking and best.side == "p":
		_infuse(best.m.uid)
		return
	UI.hero_sheet(best.m.id, best.m.star, best.m.lv, state.level_mul(best.side, best.m.id))


func _view(u) -> Dictionary:
	return views.get("%s:%d:%d" % [u.side, u.uid, u.k], {})


func _float(u, text: String, cls: String) -> void:
	var v := _view(u)
	if v.is_empty():
		return
	var col := Color.WHITE
	var px := 20
	match cls:
		"crit":
			col = Color("ffd23f")
			px = 28
		"heal":
			col = Color("8dffab")
		"sk":
			col = UI.CYAN
			px = 18
		"sh":
			col = Color("bfe6ff")
			px = 16
	var l := UI.line(text, px, col, true)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", UI.INK)
	float_layer.add_child(l)
	var node: Node2D = v.node
	l.position = node.position + Vector2(randf_range(-22, 6), -110.0 * node.scale.y)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 34.0, 0.7 / speed).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.7 / speed).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(l.queue_free)


func _chest_pos(v: Dictionary) -> Vector2:
	return v.node.position + Vector2(0, -52.0 * v.node.scale.y)


func _on_battle_event(kind: String, a: Array) -> void:
	var many: bool = battle.units.size() > 16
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
			var tw := n.create_tween()
			tw.tween_property(n, "position", to, 0.13 / speed).set_ease(Tween.EASE_IN)
			tw.tween_property(n, "position", v.home, 0.2 / speed).set_ease(Tween.EASE_OUT)
			Sfx.play("swish")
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
				fx.ring(_chest_pos(t), Color("bfe6ff"), 30.0 * t.node.scale.y, 0.25, 4.0)
			elif a[3]:
				_float(unit, "%d!" % a[2], "crit")
				fx.burst(_chest_pos(t), Color("ffd23f"), 10, 190.0, 5.0)
				fx.ring(_chest_pos(t), Color("ffd23f"), 40.0 * t.node.scale.y, 0.3)
			else:
				if a[2] >= 8 and not many:
					_float(unit, str(a[2]), "dm")
				fx.burst(_chest_pos(t), Color("fff8e6"), 3 if many else 5, 120.0, 3.5, 0.25)
			Sfx.play("crit" if a[3] else "hit")
			var n: Node2D = t.node
			n.modulate = Color(2.2, 2.2, 2.2)
			var tw := n.create_tween()
			tw.tween_property(n, "modulate", _tint(unit), 0.16 / speed)
		"heal":
			var t := _view(a[0])
			if t.is_empty():
				return
			var unit: Battle.Unit = a[0]
			t.bar.set_values(unit.hp / unit.maxhp, unit.sh / unit.maxhp)
			if not a[2]:
				if a[1] > 0:
					_float(unit, "+%d" % a[1], "heal")
				fx.pillar(t.node.position, Color("9dffb0"), 100.0 * t.node.scale.y, 30.0, 0.45)
				Sfx.play("heal")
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
			if t.tag != null:
				t.tag.visible = false
			fx.burst(_chest_pos(t), Color(a[0].h.color), 8, 150.0, 5.0, 0.45)
			Sfx.play("die")
			var tw := n.create_tween()
			tw.set_parallel(true)
			tw.tween_property(n, "rotation", deg_to_rad(82.0), 0.4 / speed).set_ease(Tween.EASE_IN)
			tw.tween_property(n, "modulate", Color(0.6, 0.6, 0.6, 0.4), 0.5 / speed)
		"float":
			_float(a[0], a[1], a[2])
			if a[2] == "sk":
				var v := _view(a[0])
				if not v.is_empty():
					fx.ring(_chest_pos(v), UI.CYAN, 50.0 * v.node.scale.y, 0.4)
		"status":
			var t := _view(a[0])
			if t.is_empty():
				return
			var unit: Battle.Unit = a[0]
			t.node.modulate = _tint(unit)
			t.node.awake = unit.skill
			t.node.queue_redraw()
			t.bar.set_values(unit.hp / unit.maxhp, unit.sh / unit.maxhp)
			if unit.frozen > 0.0 and not unit.stunned:
				Sfx.play("ice")
		"boom":
			var t := _view(a[0])
			if not t.is_empty():
				fx.burst(_chest_pos(t), Color("ff7a2c"), 14, 230.0, 6.0, 0.45)
				fx.ring(_chest_pos(t), Color("ffb347"), (120.0 if a[1] else 70.0) * t.node.scale.y, 0.4, 7.0)
			Sfx.play("boom")
			_shake(6.0 if a[1] else 4.0)
		"shake":
			_shake(a[0])
			Sfx.play("thud")
		"storm":
			var v := _view(a[0])
			if not v.is_empty():
				fx.ring(_chest_pos(v), Color("c77dff"), 150.0 * v.node.scale.y, 0.5, 7.0)
			Sfx.play("infuse")
		"overtime":
			_show_banner("Overtime", "Damage keeps rising", Color("ffb3bc"))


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
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", UI.box(Color(cols.get(kind, "ffffff")), int(r), 2, UI.INK, 0))
	float_layer.add_child(p)
	var from: Vector2 = a.node.position + Vector2(10, -60.0 * a.node.scale.y)
	var to: Vector2 = b.node.position + Vector2(0, -50.0 * b.node.scale.y)
	p.position = from
	var tw := p.create_tween()
	if kind == "bomb":
		# lobbed: rise and fall on the way
		var mid := (from + to) / 2.0 - Vector2(0, 60)
		tw.tween_property(p, "position", mid, dur / speed / 2.0).set_ease(Tween.EASE_OUT)
		tw.tween_property(p, "position", to, dur / speed / 2.0).set_ease(Tween.EASE_IN)
	else:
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
	UI.clear(tray_box)
	tray_box.add_child(UI.line(title, 30, UI.IVORY, true))
	if sub != "":
		tray_box.add_child(UI.label(sub, 14, UI.MUTED))


func _tray_message(title: String, sub: String) -> void:
	_tray_head(title, sub)


func _tray_draft() -> void:
	_tray_head("Recruit a hero", "Tap a card. %d pick%s left." % [picks_left, "" if picks_left == 1 else "s"])
	var row := UI.hbox(8)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tray_box.add_child(row)
	for i in offer.size():
		row.add_child(_card(offer[i], i))
	if state.rerolls > 0:
		var rr := UI.button("Deal three new cards (%d left)" % state.rerolls, "ghost", 14)
		rr.pressed.connect(func():
			state.rerolls -= 1
			Sfx.play("card")
			_next_offer(offer.map(func(o): return o.id)))
		tray_box.add_child(rr)


func _card(o: Dictionary, i: int) -> Control:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 186)
	for st in ["normal", "hover", "pressed"]:
		var s := UI.box(UI.CREAM, 14, 3, Color("261e60"))
		s.border_width_bottom = 3 if st == "pressed" else 7
		b.add_theme_stylebox_override(st, s)
	b.pressed.connect(func(): _take_card(i))
	var v := UI.vbox(1)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 5
	v.offset_right = -5
	v.offset_top = 5
	v.offset_bottom = -9
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var text := func(s: String, px: int, col: Color, title := false) -> Label:
		var l := UI.fit(s, px, col)
		if title:
			l.add_theme_font_override("font", UI.font_title)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		return l
	if o.t == "mend":
		var art := UI.panel(Color("2f8f5e"), 10, 2, Color(0, 0, 0, 0.25), 14)
		art.size_flags_vertical = Control.SIZE_EXPAND_FILL
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := UI.icon("mend", 60)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		art.add_child(ic)
		v.add_child(art)
		v.add_child(text.call("Mend", 19, Color("362b6e"), true))
		v.add_child(text.call("Heal the squad", 11, Color("7a6a9a")))
		v.add_child(text.call("+%d%% health each" % int(float(Save.m.MEND) * 100.0), 11, Color("0d7a3f")))
		return b
	var h: Dictionary = Data.heroes[o.id]
	var art := UI.panel(Color(h.color).darkened(0.1), 10, 2, Color(0, 0, 0, 0.25), 0)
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
	var badge := "New"
	if o.t == "lv":
		badge = "Level %d" % min(3, m.lv + (2 if state.showdown else 1))
	elif o.t == "x2":
		badge = "%d copies" % Data.CNT[min(3, m.star + 1)]
	elif Save.hero_level(o.id) > 1:
		badge = "New, lv %d" % Save.hero_level(o.id)
	v.add_child(text.call(h.name, 19, Color("362b6e"), true))
	v.add_child(text.call("%s · %s" % [badge, h.role], 11, Color("7a6a9a")))
	v.add_child(text.call("%s: %s" % [Data.combos[h.aff].s, h.skill], 11, Color("0a5560")))
	return b


## The hint line at the top of the dice tray. Text in [b]...[/b] shows in cyan.
func _tray_hint(text: String) -> void:
	UI.clear(tray_box)
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("normal_font", UI.font_body)
	l.add_theme_font_override("bold_font", UI.font_black)
	l.add_theme_font_size_override("normal_font_size", 15)
	l.add_theme_font_size_override("bold_font_size", 15)
	l.add_theme_color_override("default_color", UI.IVORY)
	l.text = text.replace("[b]", "[b][color=#5ff0ff]").replace("[/b]", "[/color][/b]")
	tray_box.add_child(l)


## Hint, scorecard, dice, roll button: the scorecard sits next to the heroes it feeds and the
## dice and roll button sit under the thumb.
func _tray_dice() -> void:
	_picking = false
	var rolled: bool = dice[0] != 0
	var live := rolled and not _rolling
	var owners := {}
	for m in state.sq.p:
		var a: String = Data.heroes[m.id].aff
		if not owners.has(a):
			owners[a] = []
		owners[a].append(m.id)
	var can_wake := false
	for code in owners:
		if not state.used.p.has(code) and Data.score(code, dice) > 0:
			can_wake = true
	var hint := "Roll up to %d times to build a score." % rolls_left
	if rolled:
		if rolls_left <= 0:
			hint = "Out of rolls. Lock a score."
		elif can_wake:
			hint = "[b]Glowing scores[/b] wake a hero skill."
		else:
			hint = "Tap dice to hold them, then roll again."
	_tray_hint(hint)
	var card := _slot()
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 12)
	card.add_child(grid)
	for code in Data.order:
		if code == "ch":
			continue
		grid.add_child(_combo_cell(code, live, owners.get(code, [])))
	card.add_child(_combo_cell("ch", live, owners.get("ch", [])))
	_dice_row(live and rolls_left > 0)
	var label := "Roll the dice" if not rolled else ("Roll again" if rolls_left > 0 else "Lock a score above")
	# the button keeps its words (tests and screen readers find it by them) but draws them itself,
	# next to the rolls-left pips
	var rb := UI.button(label, "gold", 22)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		rb.add_theme_color_override(c, Color(0, 0, 0, 0))
	rb.custom_minimum_size = Vector2(0, 56)
	rb.disabled = rolls_left <= 0 or _rolling
	rb.pressed.connect(_roll)
	var inner := UI.hbox(10)
	inner.alignment = BoxContainer.ALIGNMENT_CENTER
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	inner.offset_bottom = -4
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rb.add_child(inner)
	var t := UI.line(label, 26, Color("3d1c05") if rolls_left > 0 else Color("9a91d6"), true)
	t.remove_theme_constant_override("outline_size")
	inner.add_child(t)
	if rolls_left > 0:
		inner.add_child(Parts.Pips.new(rolls_max(), rolls_left))
	tray_box.add_child(rb)


func rolls_max() -> int:
	return 3 + (1 if state.has_lou("p") else 0)


## The fixed-height box the scorecard and the hero cards take turns in, so the tray never jumps.
func _slot() -> VBoxContainer:
	var v := UI.vbox(8)
	v.custom_minimum_size = Vector2(0, 168)
	v.add_theme_constant_override("separation", 10)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_top", 6)
	pad.add_child(v)
	tray_box.add_child(pad)
	return v


func _dice_row(enabled: bool, faded := false) -> void:
	var row := UI.hbox(8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	tray_box.add_child(row)
	for i in 5:
		var d := Die.new()
		d.value = dice[i]
		d.held = held[i] and not faded
		d.enabled = enabled
		if faded:
			d.modulate = Color(0.82, 0.8, 0.9)
		d.tapped.connect(func():
			held[i] = not held[i]
			d.held = held[i]
			Sfx.play("hold"))
		row.add_child(d)


## One scorecard cell: icon over value, every cell the same shape. Heroes who wake on it sit on
## its top edge.
func _combo_cell(code: String, live: bool, ids: Array) -> Control:
	var sc := Data.score(code, dice) if live else 0
	var spent: bool = state.used.p.has(code)
	var ok: bool = live and not spent and (sc > 0 or code == "ch")
	var wake: bool = ok and not ids.is_empty()
	var wide := code == "ch"
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 38 if wide else 50)
	var bg := Color("28205b")
	if ok:
		bg = Color("c9f5fa") if wake else Color("f6dfac")
	for st in ["normal", "hover", "pressed", "disabled"]:
		var s := UI.box(bg, 11, 0, Color("463795"), 0)
		if ok:
			s.set_border_width_all(2)
			s.border_width_bottom = 2 if st == "pressed" else 4
		b.add_theme_stylebox_override(st, s)
	b.disabled = not ok
	if spent:
		b.modulate = Color(1, 1, 1, 0.5)
	b.pressed.connect(func():
		Sfx.play("tap")
		_choose_combo(code))
	var ink := Color("0b6470") if wake else (Color("a3470d") if ok else Color(1, 1, 1, 0.25))
	var val: Control
	if spent:
		val = Parts.Check.new(Color("b9a9ee"), 13)
	else:
		var vl := UI.line(("+%d%%" % Data.bp(code, sc)) if ok else "–", 15 if wide else 13, ink)
		vl.add_theme_font_override("font", UI.font_black)
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		val = vl
	var ic := Parts.ComboIcon.new(code, 20 if wide else 22)
	ic.set_dim(not ok)
	if wide:
		var row := UI.hbox(8)
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 14
		row.offset_right = -14
		row.offset_bottom = -2
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(ic)
		var name := UI.line("Chance", 15, Color("49399a") if ok else Color("b9a9ee"))
		name.add_theme_font_override("font", UI.font_black)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name)
		row.add_child(val)
		b.add_child(row)
	else:
		var col := UI.vbox(0)
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.set_anchors_preset(Control.PRESET_FULL_RECT)
		col.offset_top = 5
		col.offset_bottom = -1
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(ic)
		col.add_child(val)
		b.add_child(col)
	if wake:
		var glow := Panel.new()
		var gs := UI.box(Color(0, 0, 0, 0), 13, 2, UI.CYAN, 0)
		gs.shadow_color = Color(0.37, 0.94, 1.0, 0.45)
		gs.shadow_size = 6
		glow.add_theme_stylebox_override("panel", gs)
		glow.set_anchors_preset(Control.PRESET_FULL_RECT)
		glow.offset_left = -2
		glow.offset_top = -2
		glow.offset_right = 2
		glow.offset_bottom = 2
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glow.show_behind_parent = true
		b.add_child(glow)
		var tw := glow.create_tween().set_loops()
		tw.tween_property(glow, "modulate:a", 0.45, 0.6).set_trans(Tween.TRANS_SINE)
		tw.tween_property(glow, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)
	for i in ids.size():
		var d := Parts.HeadDisc.new(ids[i], 19, Color("3a2e89"), 2.0)
		d.position = Vector2(3 + i * 11, -11)
		d.set_grey(spent)
		d.z_index = 1
		b.add_child(d)
	return b


## Step two: the scorecard turns into the squad. The boost is the same for every hero, so the
## line above says it once; each card shows what differs.
func _tray_infuse() -> void:
	var sc := Data.score(chosen_code, dice)
	var pc := Data.bp(chosen_code, sc)
	_tray_hint("%s: tap a hero for [b]+%d%% power[/b]%s" % [Data.combos[chosen_code].n, pc, ". Wakes no skill." if chosen_code == "ch" else ""])
	var slot := _slot()
	_hero_cards = {}
	var squad: Array = state.sq.p.duplicate()
	squad.sort_custom(func(a, b): return (Data.heroes[a.id].range == "melee") and not (Data.heroes[b.id].range == "melee"))
	var many := squad.size() > 4
	var rows: Array = []
	if many:
		rows = [squad.slice(0, 3), squad.slice(3)]
	else:
		rows = [squad]
	slot.add_theme_constant_override("separation", 8)
	for r in rows:
		var row := UI.hbox(6)
		row.size_flags_vertical = Control.SIZE_EXPAND_FILL
		if not many:
			row.alignment = BoxContainer.ALIGNMENT_CENTER
		slot.add_child(row)
		for m in r:
			row.add_child(_hero_card(m, pc, many))
		if many:
			for i in 3 - r.size():
				var gap := Control.new()
				gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				gap.size_flags_stretch_ratio = 1.0
				row.add_child(gap)
	_dice_row(false, true)
	var back := UI.button("Change score", "ghost", 17)
	_back_btn = back
	back.custom_minimum_size = Vector2(0, 56)
	back.pressed.connect(_tray_dice)
	tray_box.add_child(back)


func _hero_card(m: Dictionary, pc: int, wide: bool) -> Control:
	var h: Dictionary = Data.heroes[m.id]
	var wakes: bool = h.aff == chosen_code
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if not wide:
		b.custom_minimum_size = Vector2(0, 0)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var s := UI.box(Color("c9f5fa") if wakes else Color("f6dfac"), 13, 2, Color("463795"), 0)
		s.border_width_bottom = 2 if st == "pressed" else 5
		b.add_theme_stylebox_override(st, s)
	var uid: int = m.uid
	b.pressed.connect(func(): _infuse(uid))
	_hero_cards[uid] = b
	if wakes:
		var glow := Panel.new()
		var gs := UI.box(Color(0, 0, 0, 0), 15, 2, UI.CYAN, 0)
		gs.shadow_color = Color(0.37, 0.94, 1.0, 0.45)
		gs.shadow_size = 7
		glow.add_theme_stylebox_override("panel", gs)
		glow.set_anchors_preset(Control.PRESET_FULL_RECT)
		glow.offset_left = -2
		glow.offset_top = -2
		glow.offset_right = 2
		glow.offset_bottom = 2
		glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		glow.show_behind_parent = true
		b.add_child(glow)
		var tw := glow.create_tween().set_loops()
		tw.tween_property(glow, "modulate:a", 0.45, 0.6).set_trans(Tween.TRANS_SINE)
		tw.tween_property(glow, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)
	var name_col := Color("49399a")
	var disc := Control.new()
	var dpx := 44.0 if wide else 60.0
	disc.custom_minimum_size = Vector2(dpx, dpx)
	disc.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	disc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	disc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	disc.add_child(Parts.HeadDisc.new(m.id, dpx, Color(0, 0, 0, 0.2), 2.0))
	if Data.CNT[m.star] > 1:
		var x := UI.panel(Color("49399a"), 6, 2, Color("f6dfac"), 2)
		x.position = Vector2(-6, -3)
		var xl := UI.line("×%d" % Data.CNT[m.star], 11, UI.IVORY)
		xl.add_theme_font_override("font", UI.font_black)
		x.add_child(xl)
		disc.add_child(x)
	if int(m.lv) > 1:
		var stars := UI.line("★".repeat(int(m.lv)), 12, Color("ffd84a"))
		stars.add_theme_color_override("font_outline_color", UI.INK)
		stars.add_theme_constant_override("outline_size", 5)
		stars.position = Vector2(dpx / 2.0 - 6.0 * int(m.lv), dpx - 12)
		disc.add_child(stars)
	var name := UI.label(h.name, 12, name_col)
	name.add_theme_font_override("font", UI.font_black)
	name.add_theme_constant_override("line_spacing", -3)
	var hp: Control = null
	if state.endless:
		hp = UI.bar(float(m.get("hpf", 1.0)), Color("58d68d"), 7)
		hp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var skill: Control = null
	if wakes:
		var sk := UI.hbox(3)
		sk.alignment = BoxContainer.ALIGNMENT_CENTER
		sk.add_child(Parts.Sparkle.new(Color("0b6470"), 11))
		var sl := UI.line(h.skill, 11.5 if not wide else 11, Color("0b6470"))
		sl.add_theme_font_override("font", UI.font_black)
		sk.add_child(sl)
		skill = sk
	var body: Container
	if wide:
		var v := UI.vbox(3)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		var top := UI.hbox(8)
		top.add_child(disc)
		var info := UI.vbox(5)
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name.max_lines_visible = 2
		info.add_child(name)
		if hp != null:
			info.add_child(hp)
		top.add_child(info)
		v.add_child(top)
		if skill != null:
			v.add_child(skill)
		body = v
	else:
		var v := UI.vbox(5)
		v.alignment = BoxContainer.ALIGNMENT_BEGIN
		var tp := Control.new()
		tp.custom_minimum_size = Vector2(0, 4)
		v.add_child(tp)
		v.add_child(disc)
		name.autowrap_mode = TextServer.AUTOWRAP_OFF
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name.clip_text = true
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.add_child(name)
		if hp != null:
			var hb := MarginContainer.new()
			hb.add_theme_constant_override("margin_left", 8)
			hb.add_theme_constant_override("margin_right", 8)
			hb.add_child(hp)
			v.add_child(hb)
		var pl := UI.line("+%d%%" % pc, 18, Color("0b6470") if wakes else Color("a3470d"))
		pl.add_theme_font_override("font", UI.font_black)
		pl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(pl)
		if skill != null:
			v.add_child(skill)
		body = v
	body.set_anchors_preset(Control.PRESET_FULL_RECT)
	body.offset_left = 6
	body.offset_right = -6
	body.offset_top = 4
	body.offset_bottom = -7
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(body)
	return b


func _boost_line(side: String) -> String:
	var b = state.boost[side]
	var m = state.member(side, b.uid)
	var h: Dictionary = Data.heroes[m.id]
	var txt := "%s on %s, +%d%%" % [Data.combos[b.code].n, h.name, Data.bp(b.code, b.score)]
	if h.aff == b.code:
		txt += ". %s awake" % h.skill
	return txt


func _mini_dice(values: Array, held_mask: Array) -> HBoxContainer:
	var row := UI.hbox(4)
	for i in 5:
		var d := Die.new()
		d.custom_minimum_size = Vector2(28, 28)
		d.enabled = false
		d.mouse_filter = Control.MOUSE_FILTER_IGNORE
		d.value = values[i]
		d.held = held_mask[i]
		row.add_child(d)
	return row


func _side_box(side: String) -> VBoxContainer:
	var pc := UI.panel(UI.DEEP, 12, 2, UI.BLUE if side == "p" else UI.RED, 8)
	var v := UI.vbox(4)
	pc.add_child(v)
	tray_box.add_child(pc)
	return v


func _tray_ready() -> void:
	var run := _run
	_tray_head("Squads set", "")
	var none := [false, false, false, false, false]
	var pv := _side_box("p")
	var ph := UI.hbox(8)
	ph.add_child(_mini_dice(state.boost.p.dice, none))
	ph.add_child(UI.grow(UI.fit(state.names.p, 14)))
	pv.add_child(ph)
	pv.add_child(UI.label(_boost_line("p"), 13, UI.MUTED))
	var go := UI.button("Fight!", "red", 30)
	if state.endless:
		# the horde does not roll: show who is coming instead
		var ev := _side_box("e")
		ev.add_child(UI.fit("%s  ·  tap a monster on the field to see what it does" % state.names.e, 13))
		var counts := {}
		for m in state.sq.e:
			counts[m.id] = int(counts.get(m.id, 0)) + 1
		var horde := UI.hbox(8)
		for id in counts:
			var one := UI.hbox(2)
			one.add_child(UI.portrait(id, 30))
			one.add_child(UI.line("×%d" % counts[id], 14))
			horde.add_child(one)
		ev.add_child(horde)
		go.pressed.connect(_fight)
		tray_box.add_child(go)
		return
	# the rival's dice turn, shown one roll at a time
	var ev2 := _side_box("e")
	var eh := UI.hbox(8)
	var steps: Array = _plan.steps
	var mini := _mini_dice(steps[0].dice, none)
	eh.add_child(mini)
	var who := UI.grow(UI.fit("%s is rolling" % state.names.e, 14))
	eh.add_child(who)
	ev2.add_child(eh)
	var line := UI.label("", 13, UI.MUTED)
	ev2.add_child(line)
	go.pressed.connect(_fight)
	tray_box.add_child(go)
	Sfx.play("roll")
	for si in range(1, steps.size()):
		await _wait(0.12 if UI.auto else 0.45)
		if run != _run or not is_instance_valid(mini):
			return
		for i in 5:
			mini.get_child(i).held = steps[si].held[i]
		await _wait(0.1 if UI.auto else 0.4)
		if run != _run or not is_instance_valid(mini):
			return
		Sfx.play("roll")
		for i in 5:
			mini.get_child(i).value = steps[si].dice[i]
	await _wait(0.1 if UI.auto else 0.4)
	if run != _run or not is_instance_valid(mini) or _fighting:
		return
	for i in 5:
		mini.get_child(i).held = false
	who.text = state.names.e
	line.text = _boost_line("e")
	_reveal_e = true
	_refresh_board()
	var b = state.boost.e
	var m = state.member("e", b.uid)
	var woke: bool = Data.heroes[m.id].aff == b.code
	Sfx.play("infuse")
	for key in views:
		if key.begins_with("e:%d:" % b.uid):
			var n: Node2D = views[key].node
			n.play("wake" if woke else "cast2")
			fx.pillar(n.position, UI.CYAN if woke else Color("ffd23f"), 130.0 * n.scale.y, 40.0)


func _tray_battle() -> void:
	UI.clear(tray_box)
	var top := UI.hbox(8)
	top.add_child(UI.grow(UI.line("Brawl!", 30, UI.IVORY, true)))
	var sb := UI.button("%dx speed" % int(speed), "ghost", 15)
	sb.pressed.connect(func():
		speed = 2.0 if speed == 1.0 else (3.0 if speed == 2.0 else 1.0)
		sb.text = "%dx speed" % int(speed))
	top.add_child(sb)
	tray_box.add_child(top)
	tray_box.add_child(UI.label("The squads fight on their own.", 14, UI.MUTED))
	for side in ["p", "e"]:
		var row := UI.hbox(8)
		var who := UI.fit(state.names[side], 15, Color("9fd2ff") if side == "p" else Color("ffa3ae"))
		who.custom_minimum_size = Vector2(84, 0)
		row.add_child(who)
		var pb := UI.bar(1.0, Color("3d8ff0") if side == "p" else Color("f04a62"), 22)
		row.add_child(pb)
		var left := UI.line("", 16, Color.WHITE)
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
	var title := "Round won" if w == "p" else ("Round lost" if w == "e" else "Draw")
	var sub := "No hearts lost."
	if w == "p":
		sub = "%s loses a heart and gets an extra pick next round." % state.names.e
	elif w == "e":
		sub = "You lose a heart and get an extra pick next round."
	_tray_head(title, sub)
	var mvp = _mvp("e" if w == "e" else "p")
	if mvp != null:
		tray_box.add_child(_mvp_row(mvp, "Your MVP" if mvp.side == "p" else "%s's MVP" % state.names.e))
	var nx := UI.button("Showdown!" if (state.lives.p == 1 and state.lives.e == 1) else "Next round", "gold", 26)
	nx.pressed.connect(_next_round)
	tray_box.add_child(nx)
