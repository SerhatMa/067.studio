extends Node
## Plays the whole game through the real screens and saves screenshots: every hub tab and sheet,
## then a Battle match, a Ranked match and an Endless run. Needs a display (or xvfb):
##   godot --path . --rendering-driver opengl3 res://tests/autoplay.tscn -- /tmp/shots [quick]
## It uses its own save file, so your progress is untouched.

var out_dir := "user://shots"
var n := 0
var main: Control
var quick := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	quick = args.has("quick")
	DirAccess.make_dir_recursive_absolute(out_dir)
	Save.file_path = "user://autoplay_save.json"
	if FileAccess.file_exists(Save.file_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Save.file_path))
	Save.load_game()
	Save.d.sound = false
	UI.auto = true
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _wait(0.6)
	await _tap_test()
	await _hub_tour("fresh")
	# Battle
	main.start_mode("battle")
	await _play_match("battle")
	await _shot("battle-end")
	main.close_overlays()
	main._go_home()
	await _wait(0.3)
	# make the account look lived-in, then tour again
	Save.d.tr = 340
	Save.d.trpk = 340
	Save.d.pass.xp = 460
	Save.d.gems = 400
	Save.d.gold = 3000
	for i in 8:
		Save.open_chest(true)
	for i in 3:
		Save.quest_add("play")
		Save.quest_add("wake")
	Save.d.wk.pts = 7
	Save.d.rk.r = 1295
	Save.d.rk.pk = 1310
	Save.d.rk.fl = 1210
	Save.d.rk.w = 14
	Save.d.rk.l = 9
	Save.d.rk.n = 23
	Save.d.heroes.knight.m = 300
	Save.save_game()
	await _hub_tour("later")
	# Ranked
	main.start_mode("ranked")
	await _wait(0.2)
	await _shot("ranked-vs")
	await _play_match("ranked")
	await _shot("ranked-end")
	main.close_overlays()
	main._go_home()
	await _wait(0.3)
	# Endless
	main.start_mode("endless")
	await _play_endless()
	await _shot("endless-end")
	main.close_overlays()
	main._go_home()
	await _wait(0.3)
	await _shot("home-after")
	print("autoplay finished: ", n, " screenshots in ", out_dir)
	print("save after run: trophies ", Save.d.tr, " gold ", Save.d.gold, " rating ", Save.d.rk.r, " endless best ", Save.d.end.best)
	get_tree().quit()


## Real pointer events, to prove the buttons can be pressed (everything else here calls functions directly).
func _tap(pos: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = pos
		ev.global_position = pos
		Input.parse_input_event(ev)
		await _wait(0.08)


func _find_button(root: Node, text: String) -> Button:
	for c in root.get_children():
		if c is Button and c.text == text and c.is_visible_in_tree():
			return c
		var r := _find_button(c, text)
		if r != null:
			return r
	return null


func _tap_button(text: String) -> bool:
	var b := _find_button(main, text)
	if b == null:
		print("TAP TEST: no button '", text, "'")
		return false
	await _tap(b.get_global_rect().get_center())
	await _wait(0.25)
	return true


func _tap_test() -> void:
	var ok := true
	await _tap_button("Heroes")
	ok = ok and main.hub.tab == "heroes"
	await _tap_button("Play")
	ok = ok and main.hub.tab == "home"
	await _tap_button("Quests")
	ok = ok and _find_button(main, "Close") != null
	await _tap_button("Close")
	ok = ok and _find_button(main, "Close") == null
	await _tap_button("Endless")
	ok = ok and Save.d.mode == "endless"
	await _tap_button("Battle")
	ok = ok and Save.d.mode == "battle"
	await _wait(0.2)
	# the big play button now also reads "Battle": take the lower one
	var play: Button = null
	for b in _all_buttons(main):
		if b.text == "Battle" and b.is_visible_in_tree() and (play == null or b.global_position.y > play.global_position.y):
			play = b
	await _tap(play.get_global_rect().get_center())
	await _wait(2.6)
	ok = ok and not main.hub.visible and main.state != null
	await _wait(1.2)
	# take a card by tapping it, roll by tapping, hold a die by tapping
	var before: int = main.picks_left
	var cards: Array = []
	for b in _all_buttons(main.tray_box):
		if b.custom_minimum_size.y >= 180:
			cards.append(b)
	if cards.size() > 0:
		await _tap(cards[0].get_global_rect().get_center())
		await _wait(0.9)
	ok = ok and main.picks_left == before - 1
	while main.picks_left > 0 and main.offer.size() > 0:
		main._take_card(0)
		await _wait(0.9)
	await _wait(0.8)
	await _tap_button("Roll the dice")
	await _wait(0.3)
	ok = ok and main.dice[0] != 0
	var die: Control = null
	for c in main.tray_box.get_child(2).get_children():
		die = c
		break
	if die != null:
		await _tap(die.get_global_rect().get_center())
	ok = ok and main.held[0]
	# tap a hero on the field: its sheet opens
	var any: Dictionary = main.views.values()[0]
	await _tap(main.arena.global_position + any.node.position + Vector2(0, -40.0 * any.node.scale.y))
	await _wait(0.3)
	ok = ok and _find_button(main, "Close") != null
	main.close_overlays()
	await _wait(0.1)
	await _tap_button("Quit")
	await _shot("leave-sheet")
	ok = ok and _find_button(main, "Leave") != null
	await _tap_button("Leave")
	await _wait(0.3)
	ok = ok and main.hub.visible and main.state == null
	print("TAP TEST: ", "passed" if ok else "FAILED")


func _all_buttons(root: Node) -> Array:
	var out := []
	for c in root.get_children():
		if c is Button:
			out.append(c)
		out.append_array(_all_buttons(c))
	return out


func _hub_tour(tag: String) -> void:
	var hub: Hub = main.hub
	for t in ["home", "heroes", "shop", "ranked", "pass"]:
		hub.show_tab(t)
		await _wait(0.25)
		await _shot("%s-tab-%s" % [tag, t])
	if tag == "later":
		for t in ["shop", "ranked", "pass"]:
			hub.show_tab(t)
			await _wait(0.1)
			hub._scroll.scroll_vertical = 520
			await _wait(0.2)
			await _shot("%s-tab-%s-scrolled" % [tag, t])
	hub.show_tab("home")
	for sh in ["_sheet_quests", "_sheet_road", "_sheet_profile", "_sheet_how"]:
		hub.call(sh)
		await _wait(0.3)
		await _shot("%s%s" % [tag, sh.replace("_", "-")])
		main.close_overlays()
		await _wait(0.1)
	hub._sheet_hero("knight")
	await _wait(0.3)
	await _shot("%s-sheet-hero" % tag)
	main.close_overlays()
	hub._sheet_hero("golem")
	await _wait(0.3)
	await _shot("%s-sheet-hero-locked" % tag)
	main.close_overlays()
	if tag == "later":
		await hub._chest(true, "Lucky chest")
		hub.show_tab("heroes")
		for id in Save.d.heroes:
			if Save.can_upgrade(id):
				Save.upgrade(id)
				UI.level_up(id, Save.hero_level(id))
				await _wait(0.4)
				await _shot("later-level-up")
				break
		await _wait(1.6)
		hub.show_tab("home")
	await _wait(0.2)


func _best_code() -> Array:
	var code := "ch"
	var best := -1
	var affs := {}
	for m in main.state.sq.p:
		affs[Data.heroes[m.id].aff] = m.uid
	for c in Data.order:
		var sc := Data.score(c, main.dice)
		if main.state.used.p.has(c) or (sc <= 0 and c != "ch"):
			continue
		var v := Data.bp(c, sc) + (60 if affs.has(c) else 0)
		if v > best:
			best = v
			code = c
	return [code, affs.get(code, main.state.sq.p[0].uid)]


## Drafts, rolls and infuses for one round, then starts the fight and waits for it to finish.
func _play_round(tag: String, shots: bool) -> void:
	await _wait(1.5)
	if shots:
		await _shot(tag + "-draft")
	var guard := 0
	while main.picks_left > 0 and main.offer.size() > 0 and guard < 8:
		guard += 1
		var pick := 0
		for i in main.offer.size():
			if main.offer[i].t == "mend":
				pick = i
		main._take_card(pick)
		await _wait(0.9)
	await _wait(0.8)
	if main.state == null or main.state.sq.p.is_empty():
		return
	if shots:
		await _shot(tag + "-dice-start")
	main._roll()
	await _wait(0.2)
	main.held[0] = true
	main._roll()
	await _wait(0.2)
	if shots:
		await _shot(tag + "-dice-rolled")
	var pick: Array = _best_code()
	main._choose_combo(pick[0])
	await _wait(0.15)
	if shots:
		await _shot(tag + "-infuse")
	main._infuse(pick[1])
	await _wait(0.5)
	if shots:
		await _shot(tag + "-awakening")
	await _wait(1.6)
	if shots:
		await _shot(tag + "-ready")
	main.speed = 3.0
	main._fight()
	await _wait(0.9)
	if shots:
		await _shot(tag + "-battle")
	var limit := 0
	while main._fighting and limit < 600:
		limit += 1
		await _wait(0.1)
	await _wait(1.8)


func _play_match(tag: String) -> void:
	var rounds := 0
	while rounds < 12 and main.state != null and not main.state.is_over():
		rounds += 1
		await _play_round(tag, rounds == 1 and not (quick and tag != "battle"))
		if main.state.is_over():
			break
		if rounds == 1:
			await _shot(tag + "-round-result")
		main._next_round()
	await _wait(1.6)


func _play_endless() -> void:
	var waves := 0
	while waves < 14 and main.state != null and not main._paid:
		waves += 1
		await _play_round("endless", waves == 1 or main.state.end.boss)
		if main.state.sq.p.is_empty():
			break
		if waves <= 2 or main.state.end.boss:
			await _shot("endless-wave-result")
		await _wait(1.2)
		main._next_wave()
	if not main._paid:
		main._finish_run()
	await _wait(0.8)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	n += 1
	get_viewport().get_texture().get_image().save_png("%s/%02d-%s.png" % [out_dir, n, tag])
