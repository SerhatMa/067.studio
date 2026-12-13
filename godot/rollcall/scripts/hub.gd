class_name Hub
extends Control
## Everything outside a match: Home, Heroes, Shop, Ranked and Pass tabs,
## plus the quest, trophy road, profile and help sheets. Emits `play` with the chosen mode.

signal play(mode: String)

const TABS := [["shop", "Shop"], ["heroes", "Heroes"], ["home", "Play"], ["ranked", "Ranked"], ["pass", "Pass"]]
const SCENES := ["glade", "court", "bazaar", "pond", "forge"]
const MODE_NAMES := {"battle": "Battle", "ranked": "Ranked", "endless": "Endless"}
const Die := preload("res://scripts/die.gd")

var tab := "home"
var _top: HBoxContainer
var _content: MarginContainer
var _nav: HBoxContainer
var _scroll: ScrollContainer
var _dirty := false
var _busy := false         # a chest or other overlay is running; hold refreshes until it is done


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = UI.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var v := UI.vbox(0)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(v)
	# A wrapping label can ask for a lot of height for one frame while it has no width yet.
	# A plain Control grows to fit and never shrinks again, so pull the frame back to the screen.
	v.resized.connect(func():
		if v.size != size:
			v.set_deferred("size", size))
	var top_panel := UI.panel(Color("5546b8"), 0, 0, UI.INK, 8)
	_top = UI.hbox(8)
	top_panel.add_child(_top)
	v.add_child(top_panel)
	_content = MarginContainer.new()
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		_content.add_theme_constant_override("margin_" + side, 12)
	v.add_child(_content)
	var nav_panel := UI.panel(Color("362b8a"), 0, 0, UI.INK, 6)
	_nav = UI.hbox(6)
	nav_panel.add_child(_nav)
	v.add_child(nav_panel)
	Save.changed.connect(_on_changed)
	visibility_changed.connect(func():
		if visible:
			refresh())
	refresh()


func _on_changed() -> void:
	if _dirty or not is_visible_in_tree():
		return
	_dirty = true
	_refresh_later.call_deferred()


func _refresh_later() -> void:
	_dirty = false
	if not _busy:
		refresh()


func show_tab(t: String) -> void:
	tab = t
	_scroll = null
	refresh()


static func scene_for(mode: String) -> String:
	if mode == "endless":
		return "grave"
	if mode == "ranked":
		return SCENES[min(4, Save.rk_info(Save.d.rk.r).lg)]
	return SCENES[min(4, Save.arena_idx())]


# ------------------------------------------------------------------ frame

func refresh() -> void:
	Save.roll_day()
	Save.roll_week()
	Save.roll_season()
	var keep := _scroll.scroll_vertical if (_scroll != null and is_instance_valid(_scroll)) else 0
	_build_top()
	_build_nav()
	UI.clear(_content)
	_scroll = null
	match tab:
		"home":
			_tab_home()
		"heroes":
			_tab_heroes()
		"shop":
			_tab_shop()
		"ranked":
			_tab_ranked()
		"pass":
			_tab_pass()
	if _scroll != null and keep > 0:
		var sc := _scroll
		(func():
			if is_instance_valid(sc):
				sc.scroll_vertical = keep).call_deferred()


func _pill(kind: String, amount: int) -> Control:
	var p := UI.panel(Color("2a2168"), 14, 2, Color("1a1440"), 5)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var h := UI.hbox(4)
	h.add_child(UI.icon(kind, 20))
	h.add_child(UI.line(str(amount), 16))
	p.add_child(h)
	return p


func _build_top() -> void:
	UI.clear(_top)
	var d: Dictionary = Save.d
	var prof := Button.new()
	prof.flat = true
	prof.focus_mode = Control.FOCUS_NONE
	prof.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prof.custom_minimum_size = Vector2(0, 44)
	var h := UI.hbox(8)
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if d.av != null and d.heroes.has(d.av):
		h.add_child(UI.portrait(d.av, 42))
	else:
		h.add_child(UI.badge(d.rk.r, 38))
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(UI.fit(d.name, 17))
	v.add_child(UI.fit(d.title, 12, UI.MUTED))
	h.add_child(v)
	prof.add_child(h)
	prof.pressed.connect(func():
		Sfx.play("tap")
		_sheet_profile())
	_top.add_child(prof)
	_top.add_child(_pill("gold", d.gold))
	_top.add_child(_pill("gems", d.gems))


func _dot() -> Control:
	var p := Panel.new()
	p.custom_minimum_size = Vector2(12, 12)
	p.add_theme_stylebox_override("panel", UI.box(UI.RED, 6, 2, UI.INK, 0))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return p


func _tab_has_news(id: String) -> bool:
	var d: Dictionary = Save.d
	match id:
		"heroes":
			return d.heroes.keys().any(func(h): return Save.can_upgrade(h))
		"shop":
			return not d.daily
		"ranked":
			if d.rk.pend != null:
				return true
			for i in range(1, Save.m.LGR.size()):
				if Save.league_reward_ready(i):
					return true
		"pass":
			for i in Save.m.PF.size():
				if Save.pass_level() > i and (not d.pass.f.has(i) or (d.pass.prem and not d.pass.p.has(i))):
					return true
	return false


func _build_nav() -> void:
	UI.clear(_nav)
	for t in TABS:
		var id: String = t[0]
		var on := id == tab
		var b := Button.new()
		b.text = t[1]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 50)
		b.add_theme_font_override("font", UI.font_title)
		b.add_theme_font_size_override("font_size", 19 if on else 16)
		var s := UI.box(UI.GOLD if on else Color("4a3fa6"), 12, 3, Color("4a2408") if on else Color("28205b"), 4)
		s.border_width_bottom = 6
		for st in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(st, s)
		for c in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(c, Color("3d1c05") if on else UI.MUTED)
		b.pressed.connect(func():
			Sfx.play("tap")
			show_tab(id))
		if _tab_has_news(id):
			var dot := _dot()
			dot.position = Vector2(6, 4)
			b.add_child(dot)
		_nav.add_child(b)


func _scroller() -> VBoxContainer:
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_content.add_child(_scroll)
	var v := UI.vbox(10)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(v)
	return v


func _section(parent: Control, title: String, sub := "") -> void:
	var v := UI.vbox(0)
	v.add_child(UI.line(title, 22, UI.IVORY, true))
	if sub != "":
		v.add_child(UI.label(sub, 13, UI.MUTED))
	parent.add_child(v)


## A list row: picture, title and detail on the left, one control on the right.
func _row(pic: Control, title: String, sub: String, right: Control, col := UI.DEEP) -> PanelContainer:
	var p := UI.panel(col, 14, 0, UI.INK, 10)
	var h := UI.hbox(10)
	p.add_child(h)
	if pic != null:
		h.add_child(pic)
	var v := UI.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(UI.fit(title, 16))
	if sub != "":
		v.add_child(UI.label(sub, 12, UI.MUTED))
	h.add_child(v)
	if right != null:
		right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(right)
	return p


## The right-hand control for something claimable: a Claim button, a tick, or what is still missing.
func _claim(state: String, missing: String, cb: Callable) -> Control:
	if state == "ready":
		var b := UI.button("Claim", "green", 16)
		b.pressed.connect(cb)
		return b
	if state == "done":
		return UI.icon("check", 26)
	var l := UI.line(missing, 13, UI.MUTED)
	return l


## Pays a claimed reward that may be a chest, with the right feedback.
func _took(r: Dictionary, chest_title: String) -> void:
	if r.is_empty():
		return
	if r.t == "chest":
		_busy = true
		await UI.open_chest(r.get("big", 0) != 0, chest_title)
		_busy = false
		refresh()
	else:
		Sfx.play("coin")
		UI.toast(Save.reward_text(r))


func _chest(big: bool, title: String) -> void:
	_busy = true
	await UI.open_chest(big, title)
	_busy = false
	refresh()


# ------------------------------------------------------------------ home

func _tab_home() -> void:
	var d: Dictionary = Save.d
	var v := UI.vbox(10)
	_content.add_child(v)
	# arena and trophy road
	var ai := Save.arena_idx()
	var arena: Dictionary = Save.m.ARENAS[ai]
	var road := Button.new()
	road.focus_mode = Control.FOCUS_NONE
	road.custom_minimum_size = Vector2(0, 62)
	for st in ["normal", "hover", "pressed"]:
		road.add_theme_stylebox_override(st, UI.box(UI.DEEP, 14, 0, UI.INK, 10))
	var rh := UI.hbox(10)
	rh.set_anchors_preset(Control.PRESET_FULL_RECT)
	rh.offset_left = 10
	rh.offset_right = -10
	rh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rh.add_child(UI.icon("tr", 34))
	var rv := UI.vbox(2)
	rv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	rv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rv.add_child(UI.fit("%s  ·  %d trophies" % [arena.n, d.tr], 16))
	if ai + 1 < Save.m.ARENAS.size():
		var nx: Dictionary = Save.m.ARENAS[ai + 1]
		rv.add_child(UI.bar(float(d.tr - int(arena.t)) / (int(nx.t) - int(arena.t)), UI.GOLD, 12))
		rv.add_child(UI.fit("%s opens at %d" % [nx.n, int(nx.t)], 11, UI.MUTED))
	else:
		rv.add_child(UI.line("The last arena. Hold your ground.", 11, UI.MUTED))
	rh.add_child(rv)
	var ready_road := false
	for i in Save.m.TRD.size():
		ready_road = ready_road or Save.road_ready(i)
	if ready_road:
		rh.add_child(_dot())
	rh.add_child(UI.line("Road", 14, UI.GOLD))
	road.add_child(rh)
	road.pressed.connect(func():
		Sfx.play("tap")
		_sheet_road())
	v.add_child(road)
	# the deck on show in the scene of the chosen mode
	var stage := Control.new()
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.custom_minimum_size = Vector2(0, 160)
	stage.clip_contents = true
	v.add_child(stage)
	var pic := TextureRect.new()
	pic.texture = Data.tex("res://art/scenes/%s.png" % scene_for(d.mode))
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	stage.add_child(pic)
	var lineup := Node2D.new()
	stage.add_child(lineup)
	var deck: Array = d.deck
	var place := func():
		if lineup == null or stage == null:
			return
		UI.clear(lineup)
		for i in deck.size():
			var c := Character.new()
			lineup.add_child(c)
			c.build(deck[i], "p")
			var s: float = min(stage.size.x / (max(4, deck.size()) * 62.0), stage.size.y / 190.0)
			c.scale = Vector2(s, s)
			var back := i % 2 == 1
			c.position = Vector2(stage.size.x * (i + 0.5) / deck.size(), stage.size.y * (0.7 if back else 0.9))
			c.z_index = 0 if back else 1
	stage.resized.connect(place)
	var scene_tag := UI.panel(Color(0.1, 0.07, 0.3, 0.8), 10, 0, UI.INK, 6)
	scene_tag.add_child(UI.line(Data.scenes[scene_for(d.mode)], 13))
	scene_tag.position = Vector2(8, 8)
	stage.add_child(scene_tag)
	# quests, daily chest, help
	var quick := UI.hbox(8)
	var qb := UI.button("Quests", "ghost", 15)
	qb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qb.pressed.connect(_sheet_quests)
	if Save.anything_to_claim():
		var dot := _dot()
		dot.position = Vector2(6, 4)
		qb.add_child(dot)
	quick.add_child(qb)
	var db := UI.button("Daily chest" if not d.daily else "Chest tomorrow", "green" if not d.daily else "ghost", 15)
	db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	db.disabled = d.daily
	db.pressed.connect(func():
		Save.d.daily = true
		Save.save_game()
		_chest(true, "Daily chest"))
	quick.add_child(db)
	var hb := UI.button("How to play", "ghost", 15)
	hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.pressed.connect(_sheet_how)
	quick.add_child(hb)
	v.add_child(quick)
	# mode and play
	var modes := UI.hbox(6)
	for md in Save.MODES:
		var on: bool = d.mode == md
		var mb := Button.new()
		mb.text = MODE_NAMES[md]
		mb.focus_mode = Control.FOCUS_NONE
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mb.add_theme_font_override("font", UI.font_title)
		mb.add_theme_font_size_override("font_size", 18)
		var s := UI.box(UI.CYAN if on else UI.WELL, 12, 3, Color("0a4a55") if on else Color("28205b"), 8)
		for st in ["normal", "hover", "pressed"]:
			mb.add_theme_stylebox_override(st, s)
		for c in ["font_color", "font_hover_color", "font_pressed_color"]:
			mb.add_theme_color_override(c, Color("062b30") if on else UI.MUTED)
		mb.pressed.connect(func():
			Sfx.play("tap")
			Save.d.mode = md
			Save.save_game())
		modes.add_child(mb)
	v.add_child(modes)
	var sub := ""
	match d.mode:
		"battle":
			sub = "First to take three hearts. Win trophies to reach new arenas."
		"ranked":
			sub = "%s  ·  rating %d  ·  season ends in %d days" % [Save.rk_info(d.rk.r).name, d.rk.r, Save.season_left()]
		"endless":
			sub = "Hold the gate. Fallen heroes stay down. Best: wave %d" % d.end.best
	var sl := UI.label(sub, 13, UI.MUTED)
	sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sl)
	var pb := UI.button({"battle": "Battle", "ranked": "Play ranked", "endless": "Start a run"}[d.mode], "gold", 34)
	pb.custom_minimum_size = Vector2(0, 72)
	pb.pressed.connect(func(): _play(Save.d.mode))
	v.add_child(pb)


func _play(mode: String) -> void:
	if mode != "endless" and Save.d.deck.size() < 6:
		show_tab("heroes")
		UI.toast("Pick 6 heroes for your deck first")
		return
	Sfx.play("pick")
	play.emit(mode)


# ------------------------------------------------------------------ heroes

func _tab_heroes() -> void:
	var d: Dictionary = Save.d
	var v := _scroller()
	_section(v, "Your deck  %d/6" % d.deck.size(), "These six are offered to you in Battle and Ranked. Endless drafts from every hero you own.")
	var deck_row := UI.hbox(6)
	for i in 6:
		if i < d.deck.size():
			var id: String = d.deck[i]
			var b := _tile_button(UI.portrait(id, 52))
			b.pressed.connect(func(): _sheet_hero(id))
			deck_row.add_child(b)
		else:
			var empty := UI.panel(UI.WELL, 10, 2, Color("28205b"), 0)
			empty.custom_minimum_size = Vector2(52, 52)
			deck_row.add_child(empty)
	v.add_child(deck_row)
	_section(v, "Heroes", "Collect cards from chests, then spend gold to level a hero up.")
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	var ids: Array = Data.hero_ids.duplicate()
	ids.sort_custom(func(a, b):
		var oa: bool = d.heroes.has(a)
		var ob: bool = d.heroes.has(b)
		if oa != ob:
			return oa
		return Save.hero_arena(a) < Save.hero_arena(b))
	for id in ids:
		grid.add_child(_hero_tile(id))


func _tile_button(inner: Control) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = inner.custom_minimum_size
	inner.set_anchors_preset(Control.PRESET_FULL_RECT)
	b.add_child(inner)
	b.pressed.connect(func(): Sfx.play("tap"))
	return b


func _hero_tile(id: String) -> Control:
	var d: Dictionary = Save.d
	var h: Dictionary = Data.heroes[id]
	var owned: bool = d.heroes.has(id)
	var can := Save.can_upgrade(id)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 166)
	var s := UI.box(UI.CREAM if owned else UI.WELL, 14, 3, Color("0d7a3f") if can else Color("261e60"), 6)
	s.border_width_bottom = 6
	for st in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(st, s)
	var v := UI.vbox(2)
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 6
	v.offset_right = -6
	v.offset_top = 6
	v.offset_bottom = -9
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	v.add_child(UI.portrait(id, 76, not owned))
	var nm := UI.fit(h.name, 17, Color("362b6e") if owned else UI.MUTED)
	nm.add_theme_font_override("font", UI.font_title)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(nm)
	if owned:
		var o: Dictionary = d.heroes[id]
		var need := int(Save.m.NEED[o.l])
		var txt := "Level %d" % o.l
		if d.deck.has(id):
			txt += "  ·  in deck"
		var l := UI.fit(txt, 11, Color("7a6a9a"))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
		if need > 0:
			v.add_child(UI.bar(float(o.c) / need, UI.GREEN if can else UI.BLUE, 10))
			var cl := UI.fit("Upgrade ready" if can else "%d/%d cards" % [o.c, need], 10, Color("0d7a3f") if can else Color("7a6a9a"))
			cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(cl)
		else:
			var mx := UI.line("Top level", 10, Color("7a6a9a"))
			mx.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(mx)
	else:
		var ar := Save.hero_arena(id)
		var where := UI.label("Found in chests from %s" % Save.m.ARENAS[ar].n if ar >= 0 else "Found in chests", 10, UI.MUTED)
		where.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(where)
	b.pressed.connect(func():
		Sfx.play("tap")
		_sheet_hero(id))
	return b


func _sheet_hero(id: String) -> void:
	var d: Dictionary = Save.d
	var h: Dictionary = Data.heroes[id]
	var owned: bool = d.heroes.has(id)
	var lv := Save.hero_level(id)
	var mul := 1.0 + 0.1 * (lv - 1)
	var s := UI.sheet(h.name, 0.8)
	var body: VBoxContainer = s.body
	var top := UI.hbox(12)
	top.add_child(UI.portrait(id, 104, not owned))
	var info := UI.vbox(4)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(UI.fit("%s  ·  %s" % [h.role, "level %d" % lv if owned else "not found yet"], 14, UI.MUTED))
	var stats := UI.hbox(14)
	for pair in [[str(int(round(h.hp * mul))), "HP"], [str(int(round(h.atk * mul))), "Attack"], [str(h.spd), "Hits a second"]]:
		var sv := UI.vbox(0)
		sv.add_child(UI.line(pair[0], 22, UI.IVORY, true))
		sv.add_child(UI.line(pair[1], 11, UI.MUTED))
		stats.add_child(sv)
	info.add_child(stats)
	info.add_child(UI.line("Fights up close" if h.range == "melee" else "Fights from the back row", 13, UI.MUTED))
	top.add_child(info)
	body.add_child(top)
	body.add_child(UI.label(str(h.base) + (" " + str(h.passive) if h.has("passive") else ""), 14, UI.MUTED))
	var sk := UI.panel(UI.DEEP, 12, 2, UI.CYAN, 10)
	var skv := UI.vbox(2)
	skv.add_child(UI.label("%s, wakes with %s" % [h.skill, Data.combos[h.aff].n], 16, UI.CYAN))
	skv.add_child(UI.label(h.sdesc, 14))
	sk.add_child(skv)
	body.add_child(sk)
	if not owned:
		var ar := Save.hero_arena(id)
		body.add_child(UI.label("Open chests in %s or later to find this hero." % Save.m.ARENAS[max(0, ar)].n, 14, UI.GOLD))
		return
	var o: Dictionary = d.heroes[id]
	# upgrade
	var need := int(Save.m.NEED[o.l])
	if need > 0:
		var cost := int(Save.m.COST[o.l])
		var up := UI.button("Level up for %d gold" % cost, "green", 18)
		up.disabled = not Save.can_upgrade(id)
		up.pressed.connect(func():
			if Save.upgrade(id):
				UI.close(s.root)
				UI.level_up(id, Save.hero_level(id)))
		var why := "Ready: +10% health and attack." if Save.can_upgrade(id) else ("Not enough gold." if o.c >= need else "Chests and daily deals give cards.")
		body.add_child(_row(null, "Cards %d/%d" % [o.c, need], why, up))
	else:
		body.add_child(_row(null, "Top level", "This hero cannot be levelled further.", null))
	# mastery
	var ml := Save.mastery_level(o.m)
	var title := Save.mastery_title(id, ml)
	var mp := UI.panel(UI.DEEP, 14, 0, UI.INK, 10)
	var mv := UI.vbox(4)
	mv.add_child(UI.line("Mastery %d%s" % [ml, "  ·  " + title if title != "" else ""], 16))
	if ml < 5:
		var lo := int(Save.m.MX[ml])
		var hi := int(Save.m.MX[ml + 1])
		mv.add_child(UI.bar(float(o.m - lo) / (hi - lo), Color("c98bff"), 12))
		var nxt: Dictionary = Save.m.MR[ml + 1]
		mv.add_child(UI.fit("%d/%d to level %d: %s" % [o.m - lo, hi - lo, ml + 1, Save.reward_text(nxt)], 12, UI.MUTED))
	else:
		mv.add_child(UI.line("Fully mastered after %d matches." % o.g, 12, UI.MUTED))
	mv.add_child(UI.label("Play matches with this hero to earn mastery. Waking the skill earns more.", 12, UI.MUTED))
	mp.add_child(mv)
	body.add_child(mp)
	# deck and avatar
	var row := UI.hbox(8)
	var in_deck: bool = d.deck.has(id)
	var db := UI.button("Remove from deck" if in_deck else "Add to deck", "ghost" if in_deck else "gold", 16)
	db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	db.disabled = not in_deck and d.deck.size() >= 6
	db.pressed.connect(func():
		Save.toggle_deck(id)
		UI.close(s.root))
	row.add_child(db)
	var ab := UI.button("Use as picture", "ghost", 16)
	ab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ab.disabled = d.av == id
	ab.pressed.connect(func():
		Save.d.av = id
		Save.save_game()
		UI.close(s.root))
	row.add_child(ab)
	body.add_child(row)
	if not in_deck and d.deck.size() >= 6:
		body.add_child(UI.label("Your deck is full. Remove a hero first.", 12, UI.MUTED))


# ------------------------------------------------------------------ shop

func _price(kind: String, n: int, style := "gold") -> Button:
	var b := UI.button("  %d" % n, style, 16)
	var ic := UI.icon(kind, 18)
	ic.position = Vector2(8, 8)
	b.add_child(ic)
	b.custom_minimum_size = Vector2(86, 0)
	return b


func _tab_shop() -> void:
	var d: Dictionary = Save.d
	var v := _scroller()
	_section(v, "Free")
	var daily := _claim("ready" if not d.daily else "done", "", func():
		Save.d.daily = true
		Save.save_game()
		_chest(true, "Daily chest"))
	v.add_child(_row(UI.icon("chest", 44, true), "Daily chest", "A big chest, once a day." if not d.daily else "Come back tomorrow.", daily))
	var ad := UI.button("Watch", "ghost", 16)
	ad.disabled = d.ads >= 3
	ad.pressed.connect(_ad_chest)
	v.add_child(_row(UI.icon("chest", 44), "Ad chest", "%d of 3 left today. No real ad plays in this build." % (3 - d.ads), ad))
	_section(v, "Daily deals", "Cards for heroes you own. New deals every day.")
	var deals := UI.hbox(8)
	for deal in Save.deals_today():
		var sold: bool = d.deals.has(deal.i)
		var p := UI.panel(UI.DEEP, 14, 0, UI.INK, 8)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var dv := UI.vbox(4)
		dv.alignment = BoxContainer.ALIGNMENT_CENTER
		dv.add_child(UI.portrait(deal.id, 64))
		var nm := UI.fit("+%d %s" % [deal.n, Data.heroes[deal.id].name], 13)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		dv.add_child(nm)
		if sold:
			dv.add_child(UI.centered(UI.icon("check", 26)))
		else:
			var b := _price("gold", deal.price)
			var idx: int = deal.i
			b.pressed.connect(func():
				if Save.buy_deal(idx):
					Sfx.play("coin")
					UI.toast("+%d %s cards" % [deal.n, Data.heroes[deal.id].name])
				else:
					Sfx.play("bad")
					UI.toast("Not enough gold"))
			dv.add_child(b)
		p.add_child(dv)
		deals.add_child(p)
	v.add_child(deals)
	_section(v, "Chests and gold")
	var lucky := _price("gems", 60)
	lucky.pressed.connect(func():
		if Save.spend("gems", 60):
			Save.save_game()
			_chest(true, "Lucky chest")
		else:
			Sfx.play("bad")
			UI.toast("Not enough gems"))
	v.add_child(_row(UI.icon("chest", 44, true), "Lucky chest", "Three stacks of cards, gold and gems.", lucky))
	var gold := _price("gems", 50)
	gold.pressed.connect(func():
		if Save.spend("gems", 50):
			Save.d.gold += 500
			Save.save_game()
			Sfx.play("coin")
			UI.toast("+500 gold")
		else:
			Sfx.play("bad")
			UI.toast("Not enough gems"))
	v.add_child(_row(UI.icon("gold", 40), "500 gold", "For levelling heroes.", gold))
	_section(v, "Dice", "A new look for your dice. No effect on the rolls.")
	for id in Save.m.SKINS:
		var sk: Dictionary = Save.m.SKINS[id]
		var die := Die.new()
		die.value = 5
		die.skin = id
		die.enabled = false
		die.custom_minimum_size = Vector2(44, 44)
		var right: Control
		if d.skin == id:
			right = UI.line("In use", 14, UI.CYAN)
		elif d.skins.has(id):
			var use := UI.button("Use", "ghost", 16)
			use.pressed.connect(func(): Save.pick_skin(id))
			right = use
		elif int(sk.p) > 0:
			var buy := _price("gems", int(sk.p))
			buy.pressed.connect(func():
				if Save.pick_skin(id):
					Sfx.play("win")
				else:
					Sfx.play("bad")
					UI.toast("Not enough gems"))
			right = buy
		else:
			right = UI.line("Pass reward", 13, UI.MUTED)
		v.add_child(_row(die, "%s dice" % sk.n, "", right))
	_section(v, "Gems", "Purchases are simulated in this build: no money is charged.")
	for i in Save.m.GEMS.size():
		var pack: Array = Save.m.GEMS[i]
		var b := UI.button(str(pack[1]), "gold", 16)
		b.pressed.connect(func():
			Save.d.gems += int(pack[0])
			Save.save_game()
			Sfx.play("coin")
			UI.toast("Simulated purchase: +%d gems" % int(pack[0])))
		v.add_child(_row(UI.icon("gems", 36), "%d gems" % int(pack[0]), "", b))


func _ad_chest() -> void:
	if Save.d.ads >= 3:
		return
	Save.d.ads += 1
	Save.save_game()
	_busy = true
	var o := UI.overlay()
	var t := UI.label("Ad break", 34, UI.IVORY, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	o.body.add_child(t)
	var n := UI.label("A rewarded video would play here.", 15, UI.MUTED)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	o.body.add_child(n)
	await get_tree().create_timer(0.3 if UI.auto else 2.0).timeout
	UI.close(o.root)
	await UI.open_chest(false, "Ad chest")
	_busy = false
	refresh()


# ------------------------------------------------------------------ ranked

func _tab_ranked() -> void:
	var d: Dictionary = Save.d
	var k: Dictionary = d.rk
	var info := Save.rk_info(k.r)
	var v := _scroller()
	var card := UI.panel(UI.DEEP, 16, 0, UI.INK, 12)
	var ch := UI.hbox(12)
	ch.add_child(UI.badge(k.r, 76))
	var cv := UI.vbox(3)
	cv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cv.add_child(UI.fit(info.name, 26, UI.IVORY, true))
	cv.add_child(UI.fit("Rating %d  ·  place %d of 100" % [k.r, Save.my_place()], 14))
	if info.hi > 0:
		cv.add_child(UI.bar(Save.rk_pct(k.r) / 100.0, Color(Save.m.LG[info.lg].c), 12))
		cv.add_child(UI.fit("%d to %s" % [info.hi - k.r, Save.rk_info(info.hi).name], 12, UI.MUTED))
	var streak := ""
	if k.st >= 2:
		streak = "  ·  %d wins in a row" % k.st
	cv.add_child(UI.fit("%d won, %d lost%s" % [k.w, k.l, streak], 12, UI.MUTED))
	ch.add_child(cv)
	card.add_child(ch)
	v.add_child(card)
	if k.pend != null:
		var p: Dictionary = k.pend
		var b := UI.button("Claim", "green", 16)
		b.pressed.connect(_claim_season)
		v.add_child(_row(UI.icon("chest", 40, true), "Season %d rewards" % int(p.sn), "You finished in %s, place %d." % [p.name, int(p.pl)], b, Color("3a2f9a")))
	var play_b := UI.button("Play ranked", "gold", 26)
	play_b.pressed.connect(func(): _play("ranked"))
	v.add_child(play_b)
	v.add_child(UI.label("Season %d ends in %d day%s. Then ratings move halfway back to 1000 and rewards are paid by your best league." % [k.sn, Save.season_left(), "" if Save.season_left() == 1 else "s"], 12, UI.MUTED))
	_section(v, "League rewards", "Reach a league once a season to claim its reward.")
	var peak: int = Save.rk_info(k.pk).lg
	for i in range(1, Save.m.LGR.size()):
		var state := "done" if k.got.has(i) else ("ready" if peak >= i else "locked")
		var idx: int = i
		var right := _claim(state, "Locked", func(): _took(Save.claim_league(idx), "%s chest" % Save.m.LG[idx].n))
		v.add_child(_row(UI.badge(Save.league_floor(i), 34), Save.m.LG[i].n, Save.reward_text(Save.m.LGR[i]), right))
	_section(v, "Season table", "House rivals climb through the month. They are simulated players.")
	var rows := Save.table_rows()
	var mine := Save.my_place()
	var last := 0
	for row in rows:
		var pl: int = row.pl
		if not (pl <= 10 or abs(pl - mine) <= 3 or pl == 100):
			continue
		if pl > last + 1:
			var gap := UI.line("...", 14, UI.MUTED)
			gap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(gap)
		last = pl
		var rp := UI.panel(Color("6a59cf") if row.me else UI.WELL, 10, 2 if row.me else 0, UI.GOLD, 7)
		var rh := UI.hbox(8)
		var place := UI.line(str(pl), 15, UI.GOLD if pl <= 3 else UI.IVORY)
		place.custom_minimum_size = Vector2(28, 0)
		rh.add_child(place)
		rh.add_child(UI.badge(row.r, 24))
		rh.add_child(UI.grow(UI.fit(row.n, 15)))
		var rt := UI.line(str(row.r), 15)
		rh.add_child(rt)
		rp.add_child(rh)
		v.add_child(rp)


func _claim_season() -> void:
	var r := Save.claim_season()
	if r.is_empty():
		return
	Sfx.play("win")
	UI.toast("Season rewards: +%d gold%s" % [r.gold, ", +%d gems" % r.gems if r.gems > 0 else ""])
	if r.chest:
		_chest(true, "Season chest")


# ------------------------------------------------------------------ pass

func _tab_pass() -> void:
	var d: Dictionary = Save.d
	var lv := Save.pass_level()
	var v := _scroller()
	var card := UI.panel(UI.DEEP, 16, 0, UI.INK, 12)
	var cv := UI.vbox(4)
	cv.add_child(UI.fit("Dice Pass  ·  tier %d" % min(lv, 10), 24, UI.IVORY, true))
	if lv < 10:
		cv.add_child(UI.bar((d.pass.xp % 100) / 100.0, Color("c98bff"), 14))
		cv.add_child(UI.fit("%d/100 XP to the next tier. Matches and quests give XP." % (d.pass.xp % 100), 12, UI.MUTED))
	else:
		cv.add_child(UI.line("Every tier reached.", 12, UI.MUTED))
	card.add_child(cv)
	v.add_child(card)
	if not d.pass.prem:
		var pb := UI.button("Unlock", "gold", 16)
		pb.pressed.connect(func():
			Save.d.pass.prem = true
			Save.save_game()
			Sfx.play("win")
			UI.toast("Simulated purchase: premium track unlocked"))
		v.add_child(_row(UI.icon("xp", 36), "Premium track", "A second reward on every tier. Simulated: no money is charged.", pb, Color("3a2f9a")))
	for i in Save.m.PF.size():
		var reached: bool = lv > i
		var p := UI.panel(UI.DEEP if reached else UI.WELL, 14, 0, UI.INK, 8)
		var h := UI.hbox(8)
		var num := UI.line(str(i + 1), 22, UI.GOLD if reached else UI.MUTED, true)
		num.custom_minimum_size = Vector2(30, 0)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		h.add_child(num)
		for track in ["f", "p"]:
			var table: Array = Save.m.PF if track == "f" else Save.m.PP
			var cell := UI.vbox(3)
			cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			cell.add_child(UI.line("Free" if track == "f" else "Premium", 10, UI.MUTED))
			cell.add_child(UI.reward_chip(table[i], 14))
			var state := "locked"
			if d.pass[track].has(i):
				state = "done"
			elif reached and (track == "f" or d.pass.prem):
				state = "ready"
			var idx: int = i
			var tr: String = track
			var ctl := _claim(state, "Tier %d" % (i + 1) if not reached else "Premium", func(): _took(Save.claim_pass(tr, idx), "Pass chest"))
			ctl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			cell.add_child(ctl)
			h.add_child(cell)
		p.add_child(h)
		v.add_child(p)


# ------------------------------------------------------------------ sheets

func _sheet_quests() -> void:
	var d: Dictionary = Save.d
	var s := UI.sheet("Quests", 0.84)
	var body: VBoxContainer = s.body
	var again := func():
		UI.close(s.root)
		_sheet_quests()
	_section(body, "Today", "New quests every day. Each one also gives a weekly seal.")
	for q in Save.m.QUESTS:
		var have: int = min(int(q.g), int(d.q.get(q.id, 0)))
		var state := "done" if d.qc.has(q.id) else ("ready" if Save.quest_ready(q) else "locked")
		var qid: String = q.id
		var right := _claim(state, "%d/%d" % [have, int(q.g)], func():
			if Save.claim_quest(qid):
				Sfx.play("coin")
				UI.toast("Quest reward collected, +1 seal")
				again.call())
		body.add_child(_row(UI.reward_chip(q.r, 14), q.l, "", right))
	_section(body, "This week", "%d day%s left." % [Save.week_left(), "" if Save.week_left() == 1 else "s"])
	for q in Save.m.WQ:
		var have: int = min(int(q.g), int(d.wk.q.get(q.id, 0)))
		var state := "done" if d.wk.qc.has(q.id) else ("ready" if Save.weekly_ready(q) else "locked")
		var qid: String = q.id
		var seals := int(q.p)
		var right := _claim(state, "%d/%d" % [have, int(q.g)], func():
			if Save.claim_weekly(qid):
				Sfx.play("coin")
				UI.toast("+%d seals" % seals)
				again.call())
		var pic := UI.hbox(3)
		pic.add_child(UI.icon("seal", 22))
		pic.add_child(UI.line("+%d" % seals, 14))
		body.add_child(_row(pic, q.l, "", right))
	_section(body, "Weekly seals: %d" % d.wk.pts, "Seals unlock these rewards. They reset each week.")
	for i in Save.m.WT.size():
		var tier: Array = Save.m.WT[i]
		var state := "done" if d.wk.got.has(i) else ("ready" if d.wk.pts >= int(tier[0]) else "locked")
		var idx: int = i
		var right := _claim(state, "%d/%d" % [d.wk.pts, int(tier[0])], func():
			UI.close(s.root)
			_took(Save.claim_week_tier(idx), "Weekly chest"))
		var pic := UI.hbox(3)
		pic.add_child(UI.icon("seal", 22))
		pic.add_child(UI.line(str(int(tier[0])), 14))
		body.add_child(_row(pic, Save.reward_text(tier[1]), "", right))


func _sheet_road() -> void:
	var d: Dictionary = Save.d
	var s := UI.sheet("Trophy road", 0.84)
	var body: VBoxContainer = s.body
	body.add_child(UI.label("You have %d trophies (best %d). Rewards unlock at your best count, so a losing streak never takes them away." % [d.tr, d.trpk], 13, UI.MUTED))
	var stops := []
	for i in Save.m.TRD.size():
		stops.append({"t": int(Save.m.TRD[i][0]), "road": i})
	for a in range(1, Save.m.ARENAS.size()):
		stops.append({"t": int(Save.m.ARENAS[a].t), "arena": a})
	stops.sort_custom(func(x, y): return x.t < y.t or (x.t == y.t and x.has("arena")))
	for st in stops:
		var pic := UI.hbox(3)
		pic.add_child(UI.icon("tr", 22))
		var n := UI.line(str(st.t), 14)
		n.custom_minimum_size = Vector2(34, 0)
		pic.add_child(n)
		if st.has("arena"):
			var a: Dictionary = Save.m.ARENAS[st.arena]
			var names: Array = a.un.map(func(id): return Data.heroes[id].name)
			var reached: bool = d.tr >= st.t
			var sub := "New heroes in chests: %s" % ", ".join(names) if names.size() > 0 else "Tougher rivals, same heroes."
			body.add_child(_row(pic, a.n, sub, UI.icon("check", 26) if reached else UI.line("Arena", 13, UI.GOLD), Color("3a2f9a")))
		else:
			var i: int = st.road
			var state := "done" if d.trc.has(i) else ("ready" if Save.road_ready(i) else "locked")
			var right := _claim(state, "Locked", func():
				UI.close(s.root)
				_took(Save.claim_road(i), "Road chest"))
			body.add_child(_row(pic, Save.reward_text(Save.m.TRD[i][1]), "", right))


func _sheet_profile() -> void:
	var d: Dictionary = Save.d
	var s := UI.sheet("Profile", 0.84)
	var body: VBoxContainer = s.body
	var again := func():
		UI.close(s.root)
		_sheet_profile()
	_section(body, "Name")
	var nr := UI.hbox(8)
	var edit := LineEdit.new()
	edit.text = d.name
	edit.max_length = 14
	edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	edit.add_theme_stylebox_override("normal", UI.box(UI.DEEP, 12, 2, Color("1a1440"), 10))
	edit.add_theme_stylebox_override("focus", UI.box(UI.DEEP, 12, 2, UI.CYAN, 10))
	nr.add_child(edit)
	var sb := UI.button("Save", "gold", 16)
	sb.pressed.connect(func():
		Save.d.name = Save.clean_name(edit.text)
		Save.save_game()
		again.call())
	nr.add_child(sb)
	body.add_child(nr)
	_section(body, "Title", "Earn more from leagues and hero mastery.")
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	for t in Save.titles():
		var b := UI.button(t, "gold" if d.title == t else "ghost", 14)
		var tt: String = t
		b.pressed.connect(func():
			Save.d.title = tt
			Save.save_game()
			again.call())
		flow.add_child(b)
	body.add_child(flow)
	_section(body, "Record")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	var best_lg: String = Save.m.LG[d.best_lg].n
	for pair in [[str(d.games), "Matches played"], [str(d.wins), "Matches won"], [str(d.trpk), "Most trophies"], [best_lg, "Best league"], ["Wave %d" % d.end.best, "Endless best"], [str(d.heroes.size()), "Heroes found"]]:
		var p := UI.panel(UI.DEEP, 12, 0, UI.INK, 8)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pv := UI.vbox(0)
		pv.add_child(UI.line(pair[0], 20, UI.IVORY, true))
		pv.add_child(UI.fit(pair[1], 11, UI.MUTED))
		p.add_child(pv)
		grid.add_child(p)
	body.add_child(grid)
	_section(body, "Sound")
	var snd := UI.button("Sound is on" if d.get("sound", true) else "Sound is off", "ghost", 16)
	snd.pressed.connect(func():
		Save.d.sound = not Save.d.get("sound", true)
		Save.save_game()
		again.call())
	body.add_child(snd)
	body.add_child(UI.label("Pick a hero as your picture from the Heroes tab.", 12, UI.MUTED))


func _sheet_how() -> void:
	var s := UI.sheet("How to play", 0.84)
	var body: VBoxContainer = s.body
	var steps := [
		["Recruit", "Each round you pick cards from your deck. A new card adds a hero; a card for a hero you already have makes it stronger. A squad holds six heroes."],
		["Roll", "Roll five dice up to three times. Tap dice to hold them between rolls, then choose one score. Each score other than Chance can be used once a match."],
		["Infuse", "Give the score to one hero for a power boost that round. If the score matches the hero's own combo, its skill wakes up for the fight."],
		["Brawl", "The squads fight on their own. Win the round to take one of the rival's three hearts. The loser gets an extra pick next round."],
		["Showdown", "At one heart each, picks count double and new heroes arrive stronger."],
		["Ranked", "Wins raise your rating through seven leagues. Beating a stronger rival gives a bonus. A new season starts each month."],
		["Endless", "Hold the gate against waves of monsters. You draft from every hero you own, health carries over, and fallen heroes stay down for the run. A boss comes every fifth wave."],
	]
	for st in steps:
		var p := UI.panel(UI.DEEP, 12, 0, UI.INK, 10)
		var v := UI.vbox(2)
		v.add_child(UI.line(st[0], 18, UI.GOLD, true))
		v.add_child(UI.label(st[1], 14))
		p.add_child(v)
		body.add_child(p)
