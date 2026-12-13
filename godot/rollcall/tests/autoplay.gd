extends Node
## Plays a match through the real screen and saves screenshots. Needs a display (or xvfb):
##   godot --path . --rendering-driver opengl3 res://tests/autoplay.tscn -- /tmp/shots

var out_dir := "user://shots"
var n := 0
var main: Control


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _wait(0.8)
	await _shot("home")
	main._start_match()
	var rounds := 0
	while rounds < 10:
		rounds += 1
		await _wait(1.6)
		if rounds == 1:
			await _shot("draft")
		while main.picks_left > 0 and main.offer.size() > 0:
			main._take_card(0)
			await _wait(1.0)
		await _wait(1.6)
		if rounds == 1:
			await _shot("dice-start")
		main._roll()
		await _wait(0.2)
		main.held[0] = true
		main._roll()
		await _wait(0.2)
		if rounds == 1:
			await _shot("dice-rolled")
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
		main._choose_combo(code)
		await _wait(0.2)
		if rounds == 1:
			await _shot("infuse")
		main._infuse(affs.get(code, main.state.sq.p[0].uid))
		await _wait(0.5)
		if rounds <= 2:
			await _shot("awakening")
		await _wait(0.9)
		if rounds == 1:
			await _shot("ready")
		main._fight()
		await _wait(0.9)
		if rounds <= 2:
			await _shot("battle-a")
		await _wait(1.6)
		if rounds <= 2:
			await _shot("battle-b")
		main.speed = 3.0
		var guard := 0
		while main._fighting and guard < 600:
			guard += 1
			await _wait(0.2)
		await _wait(0.5)
		if rounds <= 2:
			await _shot("round-end")
		await _wait(1.0)
		if rounds == 1 or main.state.is_over():
			await _shot("result")
		if main.state.is_over():
			break
		main._next_round()
	print("autoplay finished: rounds %d, hearts you %d rival %d, shots %d" % [rounds, main.state.lives.p, main.state.lives.e, n])
	get_tree().quit()


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	n += 1
	get_viewport().get_texture().get_image().save_png("%s/%02d-%s.png" % [out_dir, n, label])
