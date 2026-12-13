extends Node
## The player's saved progress and every rule that changes it: currencies, hero cards, chests,
## quests, the pass, trophies and arenas, rating and seasons, mastery, Endless records.
## Autoloaded as `Save`. The tables come from data/meta.json (exported from the web build).

signal changed

const PATH := "user://rollcall_save.json"
const MODES := ["battle", "ranked", "endless"]
const ROMAN := ["", "I", "II", "III"]

var m := {}       # meta tables
var d := {}       # the save itself
var file_path := PATH


func _ready() -> void:
	var f := FileAccess.open("res://data/meta.json", FileAccess.READ)
	m = JSON.parse_string(f.get_as_text())
	load_game()


# ------------------------------------------------------------------ dates

func _now() -> Dictionary:
	return Time.get_datetime_dict_from_system()


func today() -> int:
	var t := _now()
	return int(t.year) * 10000 + int(t.month) * 100 + int(t.day)


func season_id() -> int:
	var t := _now()
	return int(t.year) * 12 + int(t.month) - 1


func _days_in_month(y: int, mo: int) -> int:
	if mo == 2:
		return 29 if (y % 4 == 0 and (y % 100 != 0 or y % 400 == 0)) else 28
	return 30 if mo in [4, 6, 9, 11] else 31


func season_left() -> int:
	var t := _now()
	return max(1, _days_in_month(t.year, t.month) - int(t.day) + 1)


func season_frac() -> float:
	var t := _now()
	return (int(t.day) - 1 + int(t.hour) / 24.0) / _days_in_month(t.year, t.month)


func _week_day() -> int:
	var bias: int = Time.get_time_zone_from_system().bias
	return int(floor((Time.get_unix_time_from_system() + bias * 60.0) / 86400.0)) + 3


func week_id() -> int:
	return int(floor(_week_day() / 7.0))


func week_left() -> int:
	return 7 - _week_day() % 7


# ------------------------------------------------------------------ save file

func _fresh_rank() -> Dictionary:
	return {"s": season_id(), "sn": 1, "r": int(m.RK0), "pk": int(m.RK0), "fl": int(m.RK0), "w": 0, "l": 0, "st": 0, "n": 0, "got": [], "pend": null}


func _fresh_week() -> Dictionary:
	return {"id": week_id(), "pts": 0, "q": {}, "qc": [], "got": []}


func fresh() -> Dictionary:
	var heroes := {}
	for id in Data.start_deck:
		heroes[id] = {"l": 1, "c": 0, "m": 0, "g": 0}
	return {"v": 1, "tr": 0, "gold": 150, "gems": 30, "heroes": heroes, "deck": Data.start_deck.duplicate(), "skin": "ivory", "skins": ["ivory"],
		"pass": {"xp": 0, "prem": false, "f": [], "p": []}, "day": 0, "daily": false, "ads": 0, "q": {}, "qc": [], "deals": [], "games": 0, "wins": 0,
		"rk": _fresh_rank(), "trpk": 0, "trc": [], "wk": _fresh_week(), "name": "You", "title": "Newcomer", "av": null, "best_lg": 0,
		"end": {"best": 0, "runs": 0, "ms": []}, "mode": "battle", "sound": true}


func load_game() -> void:
	d = fresh()
	if FileAccess.file_exists(file_path):
		var f := FileAccess.open(file_path, FileAccess.READ)
		var js := JSON.new()
		var r = js.data if (f != null and js.parse(f.get_as_text(), true) == OK) else null
		if typeof(r) == TYPE_DICTIONARY and r.get("v") == 1 and typeof(r.get("heroes")) == TYPE_DICTIONARY and typeof(r.get("deck")) == TYPE_ARRAY:
			for k in r:
				d[k] = r[k]
	_normalise()
	roll_day()
	roll_week()
	roll_season()


# JSON turns every number into a float and can drop fields added later; put the save back into shape.
func _normalise() -> void:
	var base := fresh()
	for k in ["tr", "gold", "gems", "day", "ads", "games", "wins", "trpk", "best_lg"]:
		d[k] = int(d.get(k, base[k]))
	for id in d.heroes.keys():
		if not Data.heroes.has(id) or Data.heroes[id].has("mon"):
			d.heroes.erase(id)
			continue
		var h: Dictionary = d.heroes[id]
		h.l = clampi(int(h.get("l", 1)), 1, 5)
		h.c = max(0, int(h.get("c", 0)))
		h.m = max(0, int(h.get("m", 0)))
		h.g = max(0, int(h.get("g", 0)))
	d.deck = d.deck.filter(func(id): return d.heroes.has(id)).slice(0, 6)
	for part in ["pass", "rk", "wk", "end"]:
		if typeof(d.get(part)) != TYPE_DICTIONARY:
			d[part] = base[part]
		for k in base[part]:
			if not d[part].has(k):
				d[part][k] = base[part][k]
	d.pass.xp = int(d.pass.xp)
	d.pass.f = d.pass.f.map(func(x): return int(x))
	d.pass.p = d.pass.p.map(func(x): return int(x))
	for k in ["s", "sn", "r", "pk", "fl", "w", "l", "st", "n"]:
		d.rk[k] = int(d.rk[k])
	d.rk.got = d.rk.got.map(func(x): return int(x))
	d.wk.id = int(d.wk.id)
	d.wk.pts = int(d.wk.pts)
	d.wk.got = d.wk.got.map(func(x): return int(x))
	d.trc = d.trc.map(func(x): return int(x))
	d.deals = d.deals.map(func(x): return int(x))
	d.end.best = int(d.end.best)
	d.end.runs = int(d.end.runs)
	d.end.ms = d.end.ms.map(func(x): return int(x))
	if not MODES.has(d.get("mode")):
		d.mode = "battle"
	d.name = clean_name(str(d.get("name", "You")))
	if not titles().has(d.get("title")):
		d.title = "Newcomer"
	if d.get("av") != null and not d.heroes.has(d.av):
		d.av = null


func save_game() -> void:
	var f := FileAccess.open(file_path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(d))
	changed.emit()


func clean_name(s: String) -> String:
	var out := ""
	for ch in s.strip_edges():
		if not ch in "<>&\"'`":
			out += ch
	out = out.substr(0, 14).strip_edges()
	return out if out != "" else "You"


func roll_day() -> void:
	var t := today()
	if d.day != t:
		d.day = t
		d.daily = false
		d.ads = 0
		d.q = {}
		d.qc = []
		d.deals = []
		save_game()


func roll_week() -> void:
	if d.wk.id != week_id():
		d.wk = _fresh_week()
		save_game()


# ------------------------------------------------------------------ arenas and heroes

func arena_idx() -> int:
	var i := 0
	for k in m.ARENAS.size():
		if d.tr >= int(m.ARENAS[k].t):
			i = k
	return i


func arena() -> Dictionary:
	return m.ARENAS[arena_idx()]


## Heroes that can currently drop from chests: the starters plus everything unlocked up to this arena.
func pool() -> Array:
	var out: Array = Data.start_deck.duplicate()
	for k in arena_idx() + 1:
		out.append_array(m.ARENAS[k].un)
	return out


func hero_arena(id: String) -> int:
	for k in m.ARENAS.size():
		if m.ARENAS[k].un.has(id):
			return k
	return -1


func hero_level(id: String) -> int:
	return int(d.heroes[id].l) if d.heroes.has(id) else 1


func can_upgrade(id: String) -> bool:
	if not d.heroes.has(id):
		return false
	var h: Dictionary = d.heroes[id]
	var need := int(m.NEED[h.l])
	return need > 0 and h.c >= need and d.gold >= int(m.COST[h.l])


func upgrade(id: String) -> bool:
	if not can_upgrade(id):
		return false
	var h: Dictionary = d.heroes[id]
	h.c -= int(m.NEED[h.l])
	d.gold -= int(m.COST[h.l])
	h.l += 1
	save_game()
	return true


func toggle_deck(id: String) -> bool:
	if d.deck.has(id):
		d.deck.erase(id)
	elif d.deck.size() < 6 and d.heroes.has(id):
		d.deck.append(id)
	else:
		return false
	save_game()
	return true


# ------------------------------------------------------------------ rewards and chests

func spend(cur: String, n: int) -> bool:
	if d[cur] < n:
		return false
	d[cur] -= n
	return true


## Pays one reward. Hero cards for a hero you do not own unlock it; the reward is then marked `is_new`.
func grant(r: Dictionary) -> void:
	match r.t:
		"gold":
			d.gold += int(r.n)
		"gems":
			d.gems += int(r.n)
		"xp":
			d.pass.xp += int(r.n)
		"skin":
			if not d.skins.has(r.id):
				d.skins.append(r.id)
		"cards":
			if d.heroes.has(r.id):
				d.heroes[r.id].c += int(r.n)
			else:
				d.heroes[r.id] = {"l": 1, "c": max(0, int(r.n) - 1), "m": 0, "g": 0}
				r["is_new"] = true


func roll_chest(big: bool) -> Array:
	var out := [{"t": "gold", "n": (120 if big else 40) + randi() % (80 if big else 40)}]
	var pl := pool()
	var locked := pl.filter(func(id): return not d.heroes.has(id))
	for i in (3 if big else 2):
		var id: String
		if locked.size() > 0 and randf() < (0.25 if i > 0 else 0.5):
			id = locked.pop_at(randi() % locked.size())
		else:
			id = pl[randi() % pl.size()]
		var ex = null
		for o in out:
			if o.get("id") == id:
				ex = o
		if ex != null:
			ex.n += 2
		else:
			out.append({"t": "cards", "id": id, "n": 1 + randi() % (4 if big else 3)})
	if big or randf() < 0.2:
		out.append({"t": "gems", "n": 10 if big else 5})
	return out


## Rolls a chest, pays it out and returns what was inside.
func open_chest(big: bool) -> Array:
	var rw := roll_chest(big)
	for r in rw:
		grant(r)
	save_game()
	return rw


func reward_text(r: Dictionary) -> String:
	match r.t:
		"gold":
			return "+%d gold" % int(r.n)
		"gems":
			return "+%d gems" % int(r.n)
		"xp":
			return "+%d pass XP" % int(r.n)
		"skin":
			return "%s dice" % m.SKINS[r.id].n
		"cards":
			return "+%d %s" % [int(r.n), Data.heroes[r.id].name]
		"chest":
			return "Big chest" if r.get("big") else "Chest"
	return ""


# ------------------------------------------------------------------ quests

func quest_add(id: String) -> void:
	roll_day()
	roll_week()
	d.q[id] = int(d.q.get(id, 0)) + 1
	if m.WMAP.has(id):
		var w: String = m.WMAP[id]
		d.wk.q[w] = int(d.wk.q.get(w, 0)) + 1
	save_game()


func quest_ready(q: Dictionary) -> bool:
	return int(d.q.get(q.id, 0)) >= int(q.g) and not d.qc.has(q.id)


func claim_quest(id: String) -> bool:
	for q in m.QUESTS:
		if q.id == id and quest_ready(q):
			d.qc.append(id)
			grant(q.r.duplicate())
			d.wk.pts += 1
			save_game()
			return true
	return false


func weekly_ready(q: Dictionary) -> bool:
	return int(d.wk.q.get(q.id, 0)) >= int(q.g) and not d.wk.qc.has(q.id)


func claim_weekly(id: String) -> bool:
	for q in m.WQ:
		if q.id == id and weekly_ready(q):
			d.wk.qc.append(id)
			d.wk.pts += int(q.p)
			save_game()
			return true
	return false


## Claims a weekly seal tier. Returns the reward (a chest reward is returned unopened), or {} if not claimable.
func claim_week_tier(i: int) -> Dictionary:
	if i < 0 or i >= m.WT.size() or d.wk.pts < int(m.WT[i][0]) or d.wk.got.has(i):
		return {}
	d.wk.got.append(i)
	var r: Dictionary = m.WT[i][1].duplicate()
	if r.t != "chest":
		grant(r)
	save_game()
	return r


func anything_to_claim() -> bool:
	for q in m.QUESTS:
		if quest_ready(q):
			return true
	for q in m.WQ:
		if weekly_ready(q):
			return true
	for i in m.WT.size():
		if d.wk.pts >= int(m.WT[i][0]) and not d.wk.got.has(i):
			return true
	return false


# ------------------------------------------------------------------ trophy road, pass, shop

func road_ready(i: int) -> bool:
	return d.trpk >= int(m.TRD[i][0]) and not d.trc.has(i)


func claim_road(i: int) -> Dictionary:
	if i < 0 or i >= m.TRD.size() or not road_ready(i):
		return {}
	d.trc.append(i)
	var r: Dictionary = m.TRD[i][1].duplicate()
	if r.t != "chest":
		grant(r)
	save_game()
	return r


func pass_level() -> int:
	return int(d.pass.xp / 100)


func claim_pass(track: String, i: int) -> Dictionary:
	var table: Array = m.PF if track == "f" else m.PP
	if i < 0 or i >= table.size() or pass_level() <= i or d.pass[track].has(i) or (track == "p" and not d.pass.prem):
		return {}
	d.pass[track].append(i)
	var r: Dictionary = table[i].duplicate()
	if r.t != "chest":
		grant(r)
		if r.t == "skin":
			d.skin = r.id
	save_game()
	return r


func deals_today() -> Array:
	var rnd := _mulberry(d.day)
	var own: Array = d.heroes.keys()
	var b0 := int(floor(rnd.call() * own.size()))
	var out := []
	for i in 3:
		var n := 3 + int(floor(rnd.call() * 4))
		out.append({"i": i, "id": own[(b0 + i * 2 + 1) % own.size()], "n": n, "price": n * 18})
	return out


func buy_deal(i: int) -> bool:
	var deals := deals_today()
	if i < 0 or i >= deals.size() or d.deals.has(i) or not spend("gold", deals[i].price):
		return false
	d.deals.append(i)
	grant({"t": "cards", "id": deals[i].id, "n": deals[i].n})
	save_game()
	return true


func pick_skin(id: String) -> bool:
	if not m.SKINS.has(id):
		return false
	if d.skins.has(id):
		d.skin = id
	elif int(m.SKINS[id].p) > 0 and spend("gems", int(m.SKINS[id].p)):
		d.skins.append(id)
		d.skin = id
	else:
		return false
	save_game()
	return true


# ------------------------------------------------------------------ mastery and profile

func mastery_level(points: int) -> int:
	var l := 0
	while l < 5 and points >= int(m.MX[l + 1]):
		l += 1
	return l


func mastery_title(id: String, l: int) -> String:
	if l >= 5:
		return "Grand " + Data.heroes[id].role
	return Data.heroes[id].role if l >= 3 else ""


## Every hero that fought earns mastery; rewards for new levels are paid at once. Returns [{id, l, r}].
func mastery_gain(ids: Array, amount: int, bonus := {}) -> Array:
	var out := []
	for id in ids:
		if not d.heroes.has(id):
			continue
		var h: Dictionary = d.heroes[id]
		var before := mastery_level(h.m)
		h.m += amount + int(bonus.get(id, 0))
		h.g += 1
		for l in range(before + 1, mastery_level(h.m) + 1):
			var r: Dictionary = m.MR[l].duplicate()
			grant(r)
			out.append({"id": id, "l": l, "r": r})
	return out


func titles() -> Array:
	var out := ["Newcomer"]
	for i in range(1, int(d.get("best_lg", 0)) + 1):
		out.append(m.LG[i].n + " League")
	for id in d.heroes:
		var t := mastery_title(id, mastery_level(int(d.heroes[id].get("m", 0))))
		if t != "" and not out.has(t):
			out.append(t)
	return out


# ------------------------------------------------------------------ battle mode payout

## Pays out a finished Battle match. Returns what changed, for the end screen.
func finish_battle(win: bool, squad_ids: Array, wake_bonus: Dictionary) -> Dictionary:
	quest_add("play")
	var mastery := mastery_gain(squad_ids, 10 if win else 3, wake_bonus)
	var a0 := arena_idx()
	var dt: int = 30 if win else -min(d.tr, 12)
	var g := 50 if win else 15
	var xp := 40 if win else 20
	d.tr += dt
	d.trpk = max(d.trpk, d.tr)
	d.gold += g
	d.pass.xp += xp
	d.games += 1
	if win:
		d.wins += 1
		quest_add("win")
	save_game()
	return {"trophies": dt, "gold": g, "xp": xp, "mastery": mastery, "new_arena": m.ARENAS[arena_idx()].n if arena_idx() > a0 else ""}


# ------------------------------------------------------------------ ranked

func rk_info(r: int) -> Dictionary:
	r = max(int(m.RK0), r)
	if r >= int(m.RKH):
		return {"lg": 6, "dv": 0, "lo": int(m.RKH), "hi": 0, "name": "High Roller"}
	if r >= int(m.RKM):
		return {"lg": 5, "dv": 0, "lo": int(m.RKM), "hi": int(m.RKH), "name": "Master"}
	var w := int(m.DIVW)
	var i := int((r - int(m.RK0)) / w)
	var lg := int(i / 3)
	var dv := 3 - i % 3
	return {"lg": lg, "dv": dv, "lo": int(m.RK0) + i * w, "hi": int(m.RK0) + (i + 1) * w, "name": "%s %s" % [m.LG[lg].n, ROMAN[dv]]}


func league_floor(lg: int) -> int:
	if lg >= 6:
		return int(m.RKH)
	return int(m.RKM) if lg == 5 else int(m.RK0) + lg * 3 * int(m.DIVW)


func rk_pct(r: int) -> int:
	var k := rk_info(r)
	return max(4, int(round(float(r - k.lo) / (k.hi - k.lo) * 100.0))) if k.hi > 0 else 100


func _mulberry(seed_value: int) -> Callable:
	var st := [seed_value & 0xFFFFFFFF]
	return func() -> float:
		st[0] = (st[0] + 0x6D2B79F5) & 0xFFFFFFFF
		var a: int = st[0]
		var t: int = ((a ^ (a >> 15)) * (1 | a)) & 0xFFFFFFFF
		t = ((t + (((t ^ (t >> 7)) * (61 | t)) & 0xFFFFFFFF)) & 0xFFFFFFFF) ^ t
		return float((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296.0


## The season table: 99 simulated house rivals whose ratings rise through the month, plus you.
func table_rows(frac := -1.0, sid := -1, mine := -1) -> Array:
	if frac < 0.0:
		frac = season_frac()
	if sid < 0:
		sid = d.rk.s
	if mine < 0:
		mine = d.rk.r
	var rnd := _mulberry(sid * 7919 + 13)
	var o0 := int(floor(rnd.call() * 400))
	var day := int(floor(frac * 31))
	var out := []
	for i in 99:
		var c: float = rnd.call()
		var ni := (o0 + i * 37) % 400
		var top: float = int(m.RK0) + 1380.0 * pow(1.0 - i / 98.0, 1.7)
		var pace: float = 0.3 + 0.7 * min(1.0, frac * (0.8 + c * 0.5))
		var wob: float = (_mulberry(sid * 31 + i * 977 + day).call() - 0.5) * 44.0
		out.append({"n": "%s %s" % [m.TN1[ni % 20], m.TN2[int(ni / 20)]], "r": max(int(m.RK0), int(round(int(m.RK0) + (top - int(m.RK0)) * pace + wob))), "me": false})
	out.append({"n": d.name, "r": mine, "me": true})
	out.sort_custom(func(x, y): return x.r > y.r if x.r != y.r else (x.me and not y.me))
	for i in out.size():
		out[i]["pl"] = i + 1
	return out


func my_place() -> int:
	for row in table_rows():
		if row.me:
			return row.pl
	return 100


## Picks a rival near your rating from the table. Returns {n, rr, lv}.
func make_rival() -> Dictionary:
	var k: Dictionary = d.rk
	var want: int = k.r + int(round((randf() + randf() - 1.0) * 100.0 + 10.0 + min(40, max(0, k.st) * 12)))
	var near := table_rows().filter(func(x): return not x.me)
	near.sort_custom(func(a, b): return abs(a.r - want) < abs(b.r - want))
	var pick: Dictionary = near[randi() % min(5, near.size())]
	var rr: int = max(int(m.RK0) - 60, min(k.r + 160, max(k.r - 140, pick.r)))
	return {"n": pick.n, "rr": rr, "lv": clampi(1 + int((rr - int(m.RK0)) / 260), 1, 5)}


## Applies a ranked result. Returns the rating change and the parts it is made of.
func rank_result(win: bool, rival_rating: int) -> Dictionary:
	var k: Dictionary = d.rk
	var r0: int = k.r
	var i0 := rk_info(r0)
	var expect := 1.0 / (1.0 + pow(10.0, (rival_rating - r0) / 400.0))
	var kf := 32 if k.n < 8 else 24
	var parts := []
	var delta := 0
	var fair := false
	if win:
		delta = max(6, int(round(kf * (1.0 - expect))))
		parts.append(["Win", delta])
		var gap := rival_rating - r0
		if gap >= 60:
			parts.append(["Underdog", 5])
			delta += 5
			fair = true
		elif gap >= 0:
			parts.append(["Fair fight", 2])
			delta += 2
			fair = true
		k.st = k.st + 1 if k.st > 0 else 1
		if k.st >= 3:
			var sb: int = min(6, 2 * (k.st - 2))
			parts.append(["%d wins in a row" % k.st, sb])
			delta += sb
		k.w += 1
	else:
		var cushion: float = [0.5, 0.75, 1.0, 1.0, 1.0, 1.0, 1.0][i0.lg]
		delta = -max(3, int(round(kf * expect * cushion)))
		parts.append(["Loss", delta])
		if cushion < 1.0:
			parts.append([m.LG[i0.lg].n + " cushion", 0])
		k.st = k.st - 1 if k.st < 0 else -1
		k.l += 1
	k.n += 1
	k.r = max(k.fl, r0 + delta)
	if k.r == k.fl and r0 + delta < k.fl:
		parts.append(["League floor", 0])
	k.pk = max(k.pk, k.r)
	var i1 := rk_info(k.r)
	k.fl = max(k.fl, league_floor(i1.lg))
	return {"d": k.r - r0, "parts": parts, "from": r0, "to": k.r, "i0": i0, "i1": i1, "fair": fair, "move": 1 if i1.lo > i0.lo else (-1 if i1.lo < i0.lo else 0)}


func finish_ranked(win: bool, rival_rating: int, squad_ids: Array, wake_bonus: Dictionary) -> Dictionary:
	quest_add("play")
	quest_add("rk")
	var mastery := mastery_gain(squad_ids, 10 if win else 3, wake_bonus)
	var res := rank_result(win, rival_rating)
	d.best_lg = max(d.best_lg, res.i1.lg)
	var g := (45 + (10 if res.fair else 0)) if win else 15
	var xp := 45 if win else 20
	d.gold += g
	d.pass.xp += xp
	d.games += 1
	if win:
		d.wins += 1
		quest_add("win")
	save_game()
	res["gold"] = g
	res["xp"] = xp
	res["mastery"] = mastery
	return res


func roll_season() -> void:
	var k: Dictionary = d.rk
	var cur := season_id()
	if k.s == cur:
		return
	if k.n > 0:
		var pk := rk_info(k.pk)
		var place := 100
		for row in table_rows(1.0, k.s, k.r):
			if row.me:
				place = row.pl
		k.pend = {"sn": k.sn, "lg": pk.lg, "name": pk.name, "pl": place}
	k.r = int(m.RK0) + int(round((k.r - int(m.RK0)) * 0.5))
	k.pk = k.r
	k.fl = league_floor(rk_info(k.r).lg)
	k.w = 0
	k.l = 0
	k.st = 0
	k.n = 0
	k.got = []
	k.s = cur
	k.sn += 1
	save_game()


func league_reward_ready(i: int) -> bool:
	return i >= 1 and i < m.LGR.size() and not d.rk.got.has(i) and rk_info(d.rk.pk).lg >= i


func claim_league(i: int) -> Dictionary:
	if not league_reward_ready(i):
		return {}
	d.rk.got.append(i)
	var r: Dictionary = m.LGR[i].duplicate()
	if r.t != "chest":
		grant(r)
	save_game()
	return r


## Claims last season's rewards. Returns {gold, gems, chest} or {} when nothing is pending.
func claim_season() -> Dictionary:
	var p = d.rk.pend
	if p == null:
		return {}
	var lg := int(p.lg)
	var g := int(m.SEAS.gold[lg]) + (500 if int(p.pl) <= 10 else (200 if int(p.pl) <= 30 else 0))
	var gm := int(m.SEAS.gems[lg])
	d.gold += g
	d.gems += gm
	d.rk.pend = null
	save_game()
	return {"gold": g, "gems": gm, "chest": lg >= 2}


# ------------------------------------------------------------------ endless

## Pays out one cleared Endless wave. Returns {gold, gems, first, new_best}.
func finish_wave(wave: int, boss: bool) -> Dictionary:
	var g := 5 + wave
	var key := str(wave)
	var first: bool = m.EMS.has(key) and not d.end.ms.has(wave)
	var gm := ((5 if wave % 10 == 0 else 3) if boss else 0) + (int(m.EMS[key]) if first else 0)
	if first:
		d.end.ms.append(wave)
	d.gold += g
	d.gems += gm
	var best: bool = wave > d.end.best
	if best:
		d.end.best = wave
	save_game()
	return {"gold": g, "gems": gm, "first": first, "new_best": best}


func finish_run(cleared: int, fielded: Array, wake_bonus: Dictionary) -> Dictionary:
	quest_add("play")
	var mastery := mastery_gain(fielded, min(20, 2 + cleared), wake_bonus)
	var xp: int = min(80, 10 + 4 * cleared)
	d.pass.xp += xp
	d.end.runs += 1
	save_game()
	return {"xp": xp, "mastery": mastery}
