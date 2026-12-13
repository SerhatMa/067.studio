extends Node
## Screenshots of the dice tray in each state, for checking its layout:
##   godot --path . --rendering-driver opengl3 res://tests/tray_shots.tscn -- /tmp/tray
## Uses its own save file, so your progress is untouched.

var out_dir := "user://tray"
var main: Control


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	Save.file_path = "user://tray_save.json"
	if FileAccess.file_exists(Save.file_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Save.file_path))
	Save.load_game()
	Save.d.sound = false
	UI.auto = true
	main = load("res://main.tscn").instantiate()
	add_child(main)
	await _wait(0.6)
	main.start_mode("endless")
	await _wait(2.6)
	var st = main.state
	st.sq.p.clear()
	for spec in [["knight", 0.8, 1, 1], ["pyro", 1.0, 1, 1], ["trey", 0.9, 1, 1], ["archer", 1.0, 1, 1]]:
		st.sq.p.append({"id": spec[0], "star": spec[2], "lv": spec[3], "uid": 900 + st.sq.p.size(), "hpf": spec[1]})
	st.used.p = {"fh": true, "ss": true} if st.used.p is Dictionary else st.used.p
	_set_used(["fh", "ss"])
	main.picks_left = 0
	main.offer = []
	main._refresh_board()
	main._update_hud()
	main._start_dice()
	await _wait(0.4)
	await _shot("fresh")
	main.dice = [4, 4, 5, 4, 3]
	main.rolls_left = 1
	main._tray_dice()
	await _wait(0.3)
	await _shot("rolled")
	main.held = [true, true, false, true, false]
	main._tray_dice()
	await _wait(0.3)
	await _shot("held")
	main._choose_combo("3k")
	await _wait(0.4)
	await _shot("infuse-4")
	main._tray_dice()
	st.sq.p.append({"id": "cleric", "star": 1, "lv": 1, "uid": 905, "hpf": 0.6})
	st.sq.p.append({"id": "berserker", "star": 2, "lv": 2, "uid": 906, "hpf": 1.0})
	_set_used(["ss"])
	main._refresh_board()
	main._update_hud()
	main.dice = [3, 3, 3, 5, 5]
	main.held = [false, false, false, false, false]
	main.rolls_left = 2
	main._tray_dice()
	await _wait(0.4)
	await _shot("six")
	main._choose_combo("fh")
	await _wait(0.4)
	await _shot("infuse-6")
	main._tray_dice()
	main.dice = [2, 3, 4, 5, 6]
	main.rolls_left = 0
	_set_used(["fh"])
	main._tray_dice()
	await _wait(0.3)
	await _shot("straight-out")
	main._choose_combo("n3")
	await _wait(0.3)
	main._infuse(902)
	await _wait(0.4)
	await _shot("infusing")
	print("tray shots done")
	get_tree().quit()


func _set_used(codes: Array) -> void:
	var u = main.state.used.p
	u.clear()
	for c in codes:
		if u is Dictionary:
			u[c] = true
		else:
			u.append(c)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _shot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out_dir, tag])
