extends Node
## Headless check: plays full matches with the rules and battle code only.
## Run: godot --headless --path . res://tests/sim.tscn

func _ready() -> void:
	var games := 40
	var wins := {"p": 0, "e": 0}
	var rounds := 0
	var draws := 0
	var longest := 0.0
	for g in games:
		var m := MatchState.new()
		var all: Array = Data.hero_ids.duplicate()
		all.shuffle()
		var rd: Array = Data.hero_ids.duplicate()
		rd.shuffle()
		m.setup(all.slice(0, 6), rd.slice(0, 6), 1.0, "Sim")
		var guard := 0
		while not m.is_over() and guard < 40:
			guard += 1
			m.start_round()
			var pn := m.picks_for("p")
			var en := m.picks_for("e")
			for i in max(pn, en):
				if i < pn:
					var o := m.offer_for("p")
					if o.size() > 0:
						var c: Dictionary = o[randi() % o.size()]
						m.apply_card("p", c.id, c.t)
				if i < en:
					m.ai_pick()
			# player: roll once, take the best-scoring unused combo, infuse a matching hero if any
			var d := []
			for i in 5:
				d.append(randi() % 6 + 1)
			var code := "ch"
			var best := Data.bp("ch", Data.score("ch", d))
			for c in Data.order:
				if c != "ch" and not m.used.p.has(c) and Data.bp(c, Data.score(c, d)) > best:
					best = Data.bp(c, Data.score(c, d))
					code = c
			var tgt: Dictionary = m.sq.p[0]
			for mm in m.sq.p:
				if Data.heroes[mm.id].aff == code:
					tgt = mm
			m.player_infuse(tgt.uid, code, d)
			m.ai_plan()
			var b := Battle.new()
			b.setup(m)
			b.run_to_end()
			assert(b.over, "battle did not finish")
			longest = max(longest, b.time)
			rounds += 1
			if b.winner == null:
				draws += 1
			m.settle(b.winner)
		wins["p" if m.lives.e <= 0 else "e"] += 1
	print("matches %d  random player %d  rival %d  rounds %d  draws %d  longest fight %.1fs" % [games, wins.p, wins.e, rounds, draws, longest])
	# scoring spot checks
	assert(Data.score("fh", [2, 2, 3, 3, 3]) == 25)
	assert(Data.score("ss", [1, 2, 3, 4, 6]) == 30)
	assert(Data.score("ls", [2, 3, 4, 5, 6]) == 40)
	assert(Data.score("yz", [4, 4, 4, 4, 4]) == 50)
	assert(Data.score("3k", [5, 5, 5, 1, 2]) == 18)
	assert(Data.score("n6", [6, 6, 1, 2, 6]) == 18)
	assert(Data.bp("n6", 18) == 30 and Data.bp("ch", 20) == 30 and Data.bp("fh", 25) == 50)
	print("scoring checks passed")
	get_tree().quit()
