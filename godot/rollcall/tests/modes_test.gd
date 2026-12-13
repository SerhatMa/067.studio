extends Node
## Headless checks for Endless waves and collection levels.
var fails := 0

func ok(c: bool, what: String) -> void:
	if not c:
		fails += 1
		print("FAIL ", what)

func _play_wave(s: MatchState) -> String:
	s.wave_setup()
	var picks := s.wave_picks()
	while picks > 0:
		picks -= 1
		var o := s.end_offer()
		if o.is_empty():
			break
		var pk: Dictionary = o[0]
		for x in o:
			if x.t == "mend":
				pk = x
		if pk.t == "mend":
			s.mend()
		else:
			s.apply_card("p", pk.id, pk.t)
	if s.sq.p.is_empty():
		return "e"
	var d := []
	for i in 5:
		d.append(randi() % 6 + 1)
	var code := "ch"
	var best := Data.bp("ch", Data.score("ch", d))
	for c in Data.order:
		if c != "ch" and not s.used.p.has(c) and Data.bp(c, Data.score(c, d)) > best:
			best = Data.bp(c, Data.score(c, d))
			code = c
	s.player_infuse(s.sq.p[0].uid, code, d)
	var b := Battle.new()
	b.setup(s)
	b.run_to_end()
	if b.winner == "p":
		s.wave_settle(b.units)
		return "p"
	s.wave_lost()
	return "e"

func _ready() -> void:
	Save.file_path = "user://test_modes.json"
	Save.d = Save.fresh()
	var lv := {}
	for id in Data.hero_ids:
		lv[id] = 1
	var waves := []
	var saw_boss := false
	for run in 12:
		var s := MatchState.new()
		s.setup_endless(Data.hero_ids, lv)
		var w := 0
		while w < 40:
			var res := _play_wave(s)
			ok(s.sq.e.size() >= 1 and s.sq.e.size() <= 13, "wave size in bounds")
			ok(s.sq.e.all(func(m): return Data.heroes[m.id].has("mon")), "waves are monsters")
			if s.round_no % 5 == 0:
				saw_boss = saw_boss or Data.heroes[s.sq.e[0].id].has("boss")
				ok(Data.heroes[s.sq.e[0].id].has("boss"), "boss on every fifth wave")
			for m in s.sq.p:
				ok(float(m.get("hpf", 1.0)) > 0.0 and float(m.get("hpf", 1.0)) <= 1.0, "carried health is a fraction")
				ok(not s.end.fallen.has(m.id), "fallen heroes are not in the squad")
			if res != "p":
				break
			w += 1
		ok(s.end.cleared == w, "cleared count")
		for id in s.end.fallen:
			ok(not s.end_offer().any(func(o): return o.id == id), "fallen heroes are never offered again")
		waves.append(w)
	waves.sort()
	print("endless: waves cleared per run ", waves, "  median ", waves[6], "  boss seen ", saw_boss)
	ok(waves[11] >= 4, "some runs get past wave 4")
	# collection levels
	var s2 := MatchState.new()
	s2.setup(["knight"], ["knight"], 0.5, "Test")
	s2.levels = {"knight": 3}
	s2.bot_lv = 2
	s2.apply_card("p", "knight", "new")
	s2.apply_card("e", "knight", "new")
	var b2 := Battle.new()
	b2.setup(s2)
	var hp := int(Data.heroes.knight.hp)
	ok(b2.units[0].maxhp == int(round(hp * 1.2)) and b2.units[1].maxhp == int(round(hp * 1.1)), "collection levels scale health")
	print("modes_test: ", "ALL PASSED" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(1 if fails > 0 else 0)
