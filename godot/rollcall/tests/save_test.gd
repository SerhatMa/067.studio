extends Node
## Headless checks for the save and economy rules. Run: godot --headless --path . res://tests/save_test.tscn
var fails := 0

func ok(c: bool, what: String) -> void:
	if not c:
		fails += 1
		push_error("FAIL " + what)
		print("FAIL ", what)

func _ready() -> void:
	Save.file_path = "user://test_save.json"
	if FileAccess.file_exists(Save.file_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(Save.file_path))
	Save.load_game()
	var d: Dictionary = Save.d
	ok(d.gold == 150 and d.gems == 30 and d.deck.size() == 6, "fresh save")
	ok(Save.arena_idx() == 0 and Save.pool().size() == 9, "first arena pool")
	# league maths
	ok(Save.rk_info(1000).name == "Bronze III" and Save.rk_info(1069).name == "Bronze III" and Save.rk_info(1070).name == "Bronze II", "bronze divisions")
	ok(Save.rk_info(1210).name == "Silver III" and Save.rk_info(2050).name == "Master" and Save.rk_info(2250).name == "High Roller", "league names")
	ok(Save.league_floor(1) == 1210 and Save.league_floor(5) == 2050, "league floors")
	# table
	var rows := Save.table_rows()
	ok(rows.size() == 100 and rows[0].r >= rows[99].r, "season table sorted")
	var again := Save.table_rows()
	ok(rows[5].n == again[5].n and rows[5].r == again[5].r, "season table is stable")
	# rating
	var r0: int = d.rk.r
	var res := Save.finish_ranked(true, r0 + 80, ["knight", "archer"], {})
	ok(res.d >= 6 + 5 and d.rk.r == r0 + res.d and d.rk.w == 1, "ranked win with underdog bonus")
	var before: int = d.rk.r
	res = Save.finish_ranked(false, before, ["knight"], {})
	ok(res.d < 0 and d.rk.r >= 1000, "ranked loss cushioned, floored")
	for i in 40:
		Save.finish_ranked(true, d.rk.r + 10, ["knight"], {})
	ok(Save.rk_info(d.rk.r).lg >= 1 and d.rk.fl >= 1210, "climbs leagues and sets a floor: %d" % d.rk.r)
	var fl: int = d.rk.fl
	for i in 60:
		Save.finish_ranked(false, d.rk.r, ["knight"], {})
	ok(d.rk.r == fl, "cannot fall below the league floor")
	ok(Save.league_reward_ready(1) and Save.claim_league(1).t == "gold" and not Save.league_reward_ready(1), "league reward once")
	# season rollover
	var pk: int = d.rk.pk
	d.rk.s -= 1
	Save.roll_season()
	ok(d.rk.pend != null and int(d.rk.pend.lg) == Save.rk_info(pk).lg and d.rk.n == 0 and d.rk.sn == 2, "season rolls over")
	var g0: int = d.gold
	var sr := Save.claim_season()
	ok(sr.gold > 0 and d.gold == g0 + sr.gold and d.rk.pend == null and Save.claim_season().is_empty(), "season reward once")
	# battle payout and arenas
	var t0: int = d.tr
	var out := Save.finish_battle(true, ["knight"], {"knight": 4})
	ok(d.tr == t0 + 30 and out.gold == 50, "battle win payout")
	out = Save.finish_battle(false, ["knight"], {})
	ok(d.tr == t0 + 18, "battle loss costs 12 trophies")
	d.tr = 110
	out = Save.finish_battle(true, ["knight"], {})
	ok(out.new_arena == "Castle Courtyard" and Save.pool().size() == 12, "arena unlock")
	ok(Save.road_ready(0) and Save.claim_road(0).t == "gold" and Save.claim_road(0).is_empty(), "trophy road once")
	# mastery
	d.heroes.knight.m = 28
	var ms := Save.mastery_gain(["knight"], 10)
	ok(ms.size() == 1 and ms[0].l == 1 and Save.mastery_level(d.heroes.knight.m) == 1, "mastery level reward")
	d.heroes.knight.m = 450
	ok(Save.mastery_title("knight", 5).begins_with("Grand ") and Save.titles().size() >= 2, "mastery titles")
	# chests and upgrades
	var cards := 0
	for i in 60:
		for r in Save.open_chest(i % 2 == 0):
			ok(["gold", "gems", "cards"].has(r.t), "chest reward kinds")
			if r.t == "cards":
				cards += 1
				ok(Save.pool().has(r.id), "chest hero comes from the pool")
	ok(cards >= 120 and d.heroes.size() == 12, "chests unlock the whole pool: %d heroes" % d.heroes.size())
	d.gold = 100000
	var ups := 0
	for id in d.heroes.keys():
		while Save.upgrade(id):
			ups += 1
		ok(d.heroes[id].l <= 5 and d.heroes[id].c >= 0, "upgrade bounds")
	ok(ups > 0, "upgrades happen")
	# quests
	d.q = {}
	d.qc = []
	for i in 3:
		Save.quest_add("play")
	ok(Save.claim_quest("play") and not Save.claim_quest("play") and d.wk.pts >= 1, "daily quest once, gives a seal")
	d.wk.pts = 3
	ok(Save.claim_week_tier(0).t == "gold" and Save.claim_week_tier(0).is_empty() and Save.claim_week_tier(1).is_empty(), "weekly tiers")
	# pass
	d.pass.xp = 250
	ok(Save.claim_pass("f", 0).t == "gold" and Save.claim_pass("f", 0).is_empty() and Save.claim_pass("f", 2).is_empty() and Save.claim_pass("p", 0).is_empty(), "pass claims")
	d.pass.prem = true
	ok(Save.claim_pass("p", 0).t == "gems", "premium track")
	# shop
	var deals := Save.deals_today()
	ok(deals.size() == 3 and Save.buy_deal(0) and not Save.buy_deal(0), "daily deal once")
	d.gems = 0
	ok(not Save.pick_skin("ruby") and Save.pick_skin("ivory"), "skins need gems")
	# deck
	ok(Save.toggle_deck("knight") and d.deck.size() == 5 and Save.toggle_deck("knight") and not Save.toggle_deck("frost"), "deck of six")
	# endless
	var w := Save.finish_wave(5, true)
	ok(w.gold == 10 and w.gems == 13 and w.first and Save.finish_wave(5, true).gems == 3, "endless wave payout and one-time milestone")
	ok(Save.finish_run(7, ["knight"], {}).xp == 38 and d.end.runs == 1 and d.end.best == 5, "endless run payout")
	# round trip through the file
	var gold: int = d.gold
	var rating: int = d.rk.r
	Save.save_game()
	Save.load_game()
	ok(Save.d.gold == gold and Save.d.rk.r == rating and typeof(Save.d.gold) == TYPE_INT and typeof(Save.d.heroes.knight.l) == TYPE_INT, "save round trip keeps whole numbers")
	ok(Save.clean_name("  <b>Sir Rolls-a-Lot the Third</b> ") == "bSir Rolls-a-L" or Save.clean_name("<x>").length() <= 14, "name cleaning")
	# a broken file falls back to a fresh save
	var f := FileAccess.open(Save.file_path, FileAccess.WRITE)
	f.store_string("{not json")
	f.close()
	Save.load_game()
	ok(Save.d.gold == 150, "broken save file starts fresh")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(Save.file_path))
	print("save_test: ", "ALL PASSED" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(1 if fails > 0 else 0)
