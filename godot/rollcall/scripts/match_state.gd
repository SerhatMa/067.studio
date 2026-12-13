class_name MatchState
extends RefCounted
## Rules of one match against the rival: rounds, hearts, drafting, dice scoring and the rival's decisions.
## Sides are "p" (you) and "e" (rival). No rendering happens here.

var lives := {"p": 3, "e": 3}
var sq := {"p": [], "e": []}          # squad members: {id, star, lv, uid}
var used := {"p": {}, "e": {}}        # combos already spent this match
var lost := {"p": false, "e": false}  # who lost the last round (they get a comeback pick)
var boost := {"p": null, "e": null}   # {uid, code, score, dice}
var decks := {"p": [], "e": []}
var names := {"p": "You", "e": "Rival"}
var round_no := 0
var showdown := false
var ai_skill := 0.5
var rerolls := 1
var wakes := 0
var boost_hist := {}
var mode := "battle"                  # "battle", "ranked" or "endless"
var bot_lv := 1                       # collection level of the rival's heroes
var levels := {}                      # your collection level per hero id
var rk = null                         # ranked rival: {n, rr, lv}
var endless := false
var end := {}                         # endless run: fallen, field, mul, gold, gems, cleared, boss, th, nb
var owned: Array = []                 # endless drafts from every hero you own
var mb := {}                          # mastery bonus earned by waking skills, per hero id
var st := {"won": 0, "best": 0, "wakes": 0}
var _uid := 1


func setup(player_deck: Array, rival_deck: Array, skill: float, rival_name: String) -> void:
	decks.p = player_deck.duplicate()
	decks.e = rival_deck.duplicate()
	ai_skill = skill
	names.e = rival_name


## Power from collection levels: +10% a level. Endless monsters use the wave's strength instead.
func level_mul(side: String, id: String) -> float:
	if endless and side == "e":
		return float(end.mul)
	return 1.0 + 0.1 * ((int(levels.get(id, 1)) if side == "p" else bot_lv) - 1)


func base_picks() -> int:
	return 2 if showdown else 3


func picks_for(side: String) -> int:
	return base_picks() + (1 if lost[side] else 0)


func start_round() -> void:
	round_no += 1
	showdown = lives.p == 1 and lives.e == 1
	boost = {"p": null, "e": null}


func find(side: String, id: String):
	for m in sq[side]:
		if m.id == id:
			return m
	return null


func member(side: String, uid: int):
	for m in sq[side]:
		if m.uid == uid:
			return m
	return null


func has_lou(side: String) -> bool:
	return find(side, "gambler") != null


## Up to three cards the side can take now: new heroes while there is room, upgrades for heroes already fielded.
func offer_for(side: String, avoid: Array = []) -> Array:
	var squad: Array = sq[side]
	var full := squad.size() >= Data.CAP
	var c := []
	for id in decks[side]:
		var m = find(side, id)
		if m == null:
			if not full:
				c.append({"id": id, "t": "new"})
		elif m.lv < 3:
			c.append({"id": id, "t": "lv"})
	if avoid.size() > 0:
		var fresh := c.filter(func(o): return not avoid.has(o.id))
		if fresh.size() >= min(3, c.size()):
			c = fresh
		else:
			var again := c.filter(func(o): return avoid.has(o.id))
			fresh.shuffle()
			again.shuffle()
			c = (fresh + again).slice(0, max(3, fresh.size()))
	else:
		c.shuffle()
	var out := []
	var rest := []
	for o in c:
		if out.size() < 3 and not out.any(func(x): return x.id == o.id):
			out.append(o)
		else:
			rest.append(o)
	while out.size() < 3 and rest.size() > 0:
		out.append(rest.pop_front())
	return out


## Takes a card. Returns {m, from} where `from` is how many copies stood on the field before, or null if there is no room.
func apply_card(side: String, id: String, t: String):
	var reps := 2 if showdown else 1
	var m = find(side, id)
	var from: int = Data.CNT[m.star] if m != null else 0
	if m == null:
		if sq[side].size() >= Data.CAP:
			return null
		m = {"id": id, "star": 1, "lv": 2 if showdown else 1, "uid": _uid}
		_uid += 1
		sq[side].append(m)
	elif t == "lv":
		m.lv = min(3, m.lv + reps)
	else:
		m.star = min(3, m.star + reps)
	if endless and side == "p":
		if t == "new":
			end.field[id] = true
		else:
			m["hpf"] = min(1.0, float(m.get("hpf", 1.0)) + 0.2)
	return {"m": m, "from": from}


func settle(winner) -> void:
	if winner == "p":
		st.won += 1
		lives.e -= 1
		lost = {"p": false, "e": true}
	elif winner == "e":
		lives.p -= 1
		lost = {"p": true, "e": false}
	else:
		lost = {"p": false, "e": false}


func is_over() -> bool:
	return lives.p <= 0 or lives.e <= 0


# ---------------------------------------------------------------- rival: drafting

## What one card is worth to the rival, given both squads.
func ai_val(o: Dictionary) -> float:
	var h: Dictionary = Data.heroes[o.id]
	var mine: Array = sq.e
	var foe: Array = sq.p
	var n := mine.size()
	var mel := mine.filter(func(m): return Data.heroes[m.id].range == "melee").size()
	var has := func(id): return foe.any(func(m): return m.id == id)
	var v := 0.0
	if o.t == "new":
		v = Data.hero_power(o.id) * (1.25 if n < 4 else 1.0)
		if h.range == "melee":
			if mel < ceil((n + 1) * 0.4):
				v *= 1.5
			elif mel >= n * 0.7 and n >= 3:
				v *= 0.75
		else:
			if mel == 0:
				v *= 0.6
			elif n - mel == 0:
				v *= 1.3
		if not used.e.has(h.aff):
			v *= 0.92 if mine.any(func(m): return Data.heroes[m.id].aff == h.aff) else 1.18
		else:
			v *= 0.85
		var foe_back := foe.filter(func(m): return Data.heroes[m.id].range != "melee").size()
		if o.id == "morrigan" and (has.call("cleric") or has.call("knight") or has.call("sexton")):
			v *= 1.4
		if (o.id == "bomber" or o.id == "pyro" or o.id == "archer") and foe.size() >= 4:
			v *= 1.25
		if o.id == "assassin" and foe_back >= 2:
			v *= 1.3
		if o.id == "hexer" and (has.call("golem") or has.call("knight") or has.call("trey") or has.call("berserker")):
			v *= 1.2
		if o.id == "jinx" and wakes >= max(1, round_no - 1) * 0.6:
			v *= 1.35
		if o.id == "frost" and (has.call("berserker") or has.call("assassin") or has.call("deuce")):
			v *= 1.2
		if (o.id == "cleric" or o.id == "fife") and n >= 3:
			v *= 1.25
		if o.id == "trey" and n - mel >= 2:
			v *= 1.25
		if o.id == "sexton" and n >= 3:
			v *= 1.15
	else:
		var m = find("e", o.id)
		var to: int = min(3, m.lv + (2 if showdown else 1))
		v = Data.hero_power(o.id) * (Data.LM[to] - Data.LM[m.lv]) * (1.2 if n >= 4 else 0.9)
		if boost_hist.has(m.uid):
			v *= 1.15
	return v


## The rival takes one card. Returns {o, r} or null when nothing is on offer.
func ai_pick():
	var o := offer_for("e")
	if o.is_empty():
		return null
	var pk: Dictionary
	if randf() < 0.3 + 0.7 * ai_skill:
		var best_v := -1.0
		for x in o:
			var v := ai_val(x) * (1.0 + (randf() - 0.5) * 0.3 * (1.0 - ai_skill))
			if v > best_v:
				best_v = v
				pk = x
	else:
		var ups := o.filter(func(x): return x.t != "new")
		pk = ups[0] if (ups.size() > 0 and randf() < 0.5) else o[randi() % o.size()]
	return {"o": pk, "r": apply_card("e", pk.id, pk.t)}


# ---------------------------------------------------------------- rival: dice

func _r6() -> int:
	return randi() % 6 + 1


## Best use of these dice for the rival: boost percent plus the worth of waking a matching hero.
func ai_best(d: Array) -> Dictionary:
	var s := Data.score("ch", d)
	var best := {"c": "ch", "s": s, "u": float(Data.bp("ch", s)), "tgt": null}
	for c in Data.order:
		if c == "ch" or used.e.has(c):
			continue
		var sc := Data.score(c, d)
		if sc <= 0:
			continue
		var u := float(Data.bp(c, sc))
		var tgt = null
		var w := 0.0
		for m in sq.e:
			if Data.heroes[m.id].aff == c:
				var x := float(Data.ai_weights.get(m.id, 40))
				if m.id == "fife" or m.id == "cleric":
					x *= min(1.3, sq.e.size() / 3.5)
				x *= 0.8 + 0.2 * Data.LM[m.lv]
				if x > w:
					w = x
					tgt = m
		u += w
		if u > best.u:
			best = {"c": c, "s": sc, "u": u, "tgt": tgt}
	return best


## Tries every way of holding dice and keeps the one with the best expected outcome. Returns null to stand pat.
func ai_hold_smart(d: Array, left: int):
	var best_mask := 31
	var best_e: float = ai_best(d).u
	var tries := 26 if left > 1 else 34
	for mask in 31:
		var e := 0.0
		for k in tries:
			var r := []
			for i in 5:
				r.append(d[i] if (mask >> i) & 1 else _r6())
			var u: float = ai_best(r).u
			if left > 1:
				var n := [0, 0, 0, 0, 0, 0, 0]
				for v in r:
					n[v] += 1
				var mx := 0
				var top := 0
				for v in range(1, 7):
					if n[v] >= mx:
						mx = n[v]
						top = v
				var r2 := []
				for x in r:
					r2.append(x if x == top else _r6())
				u = max(u, ai_best(r2).u * 0.9 + u * 0.1)
			e += u
		e /= tries
		if e > best_e + 0.5:
			best_e = e
			best_mask = mask
	if best_mask == 31:
		return null
	var held := []
	for i in 5:
		held.append(bool((best_mask >> i) & 1))
	return held


func ai_hold_basic(d: Array):
	var n := [0, 0, 0, 0, 0, 0, 0]
	for v in d:
		n[v] += 1
	var mx := 0
	var top := 0
	for v in range(1, 7):
		if n[v] >= mx:
			mx = n[v]
			top = v
	if mx == 5 or (Data.score("ls", d) > 0 and not used.e.has("ls")):
		return null
	var uq := []
	for v in range(1, 7):
		if n[v] > 0:
			uq.append(v)
	var run := [uq[0]]
	var best := [uq[0]]
	for k in range(1, uq.size()):
		if uq[k] == uq[k - 1] + 1:
			run.append(uq[k])
		else:
			run = [uq[k]]
		if run.size() > best.size():
			best = run.duplicate()
	if (not used.e.has("ls") or not used.e.has("ss")) and mx < 3 and best.size() >= 3:
		var seen := {}
		var held := []
		for v in d:
			if best.has(v) and not seen.has(v):
				seen[v] = true
				held.append(true)
			else:
				held.append(false)
		return held
	return d.map(func(x): return x == top)


## The rival's whole dice turn. Returns {steps: [{dice, held, left}], pick: {uid, code, score, dice}}.
func ai_plan() -> Dictionary:
	var d := []
	for i in 5:
		d.append(_r6())
	var smart := randf() < 0.25 + 0.75 * ai_skill
	var rolls := 3 + (1 if has_lou("e") else 0)
	var steps := [{"dice": d.duplicate(), "held": [false, false, false, false, false], "left": rolls - 1}]
	for r in range(1, rolls):
		var mask = ai_hold_smart(d, rolls - r) if smart else ai_hold_basic(d)
		if mask == null:
			break
		for i in 5:
			if not mask[i]:
				d[i] = _r6()
		steps.append({"dice": d.duplicate(), "held": mask, "left": rolls - 1 - r})
	var code := "ch"
	var sc := 0
	var tgt = null
	if smart:
		var b := ai_best(d)
		code = b.c
		sc = b.s
		tgt = b.tgt
	else:
		var affs := {}
		for m in sq.e:
			affs[Data.heroes[m.id].aff] = true
		var opts := []
		for c in Data.order:
			if c == "ch" or used.e.has(c):
				continue
			var s := Data.score(c, d)
			if s > 0:
				opts.append({"c": c, "s": s})
		opts.sort_custom(func(x, y): return Data.bp(x.c, x.s) > Data.bp(y.c, y.s))
		var chs := Data.score("ch", d)
		var pick = null
		for o in opts:
			if affs.has(o.c):
				pick = o
				break
		if pick == null:
			if opts.size() > 0 and Data.bp(opts[0].c, opts[0].s) > chs * 1.5 * 1.15:
				pick = opts[0]
			else:
				pick = {"c": "ch", "s": chs}
		code = pick.c
		sc = pick.s
		for m in sq.e:
			if Data.heroes[m.id].aff == code:
				tgt = m
				break
	if tgt == null:
		# nothing to wake: boost whoever turns it into the most damage and staying power
		var bv := -1.0
		for m in sq.e:
			var v: float = Data.hero_power(m.id) * Data.LM[m.lv]
			if v > bv:
				bv = v
				tgt = m
	boost_hist[tgt.uid] = true
	if code != "ch":
		used.e[code] = true
	boost.e = {"uid": tgt.uid, "code": code, "score": sc, "dice": d}
	return {"steps": steps, "pick": boost.e}


## The player commits a scored combo to one of their heroes.
func player_infuse(uid: int, code: String, dice: Array) -> void:
	var sc := Data.score(code, dice)
	if code != "ch":
		used.p[code] = true
	boost.p = {"uid": uid, "code": code, "score": sc, "dice": dice.duplicate()}
	st.best = max(st.best, Data.bp(code, sc))
	var m = member("p", uid)
	if m != null and Data.heroes[m.id].aff == code:
		wakes += 1
		st.wakes += 1
		mb[m.id] = int(mb.get(m.id, 0)) + 2


# ---------------------------------------------------------------- endless

func setup_endless(owned_ids: Array, hero_levels: Dictionary) -> void:
	endless = true
	mode = "endless"
	owned = owned_ids.duplicate()
	levels = hero_levels
	names.e = "The Horde"
	bot_lv = 1
	end = {"fallen": [], "field": {}, "mul": 1.0, "gold": 0, "gems": 0, "cleared": 0, "boss": false, "th": null, "nb": false}


func wave_budget(w: int) -> float:
	return float(Save.m.EC.b0) + float(Save.m.EC.b1) * w


func wave_strength(w: int) -> float:
	return (1.0 + float(Save.m.EC.m1) * (w - 1)) * pow(float(Save.m.EC.m2), max(0, w - 10))


func gen_wave(w: int) -> void:
	var boss := w % 5 == 0
	var squad := []
	var add := func(id: String):
		squad.append({"id": id, "star": 1, "lv": 1, "uid": _uid})
		_uid += 1
	var bud := wave_budget(w)
	var th: Dictionary
	if boss:
		var b := "ogre" if (w / 5) % 2 == 1 else "lich"
		add.call(b)
		bud -= float(Data.heroes[b].cost) * 0.6
		th = {"n": "Gorm the Ogre", "u": ["orc", "gob", "gob", "sapper", "shaman"]} if b == "ogre" else {"n": "The Lich", "u": ["skel", "skel", "bowman", "slime"]}
	else:
		var ok: Array = Save.m.ETH.filter(func(t): return int(t.w) <= w and (end.th == null or t.n != end.th.n))
		th = ok[randi() % ok.size()]
		end.th = th
		var mel: Array = th.u.filter(func(id): return Data.heroes[id].range == "melee")
		var first: String = mel[randi() % mel.size()]
		add.call(first)
		bud -= float(Data.heroes[first].cost)
	for g in 60:
		if squad.size() >= int(Save.m.EC.cap):
			break
		var shamans := squad.filter(func(m): return m.id == "shaman").size()
		var c: Array = th.u.filter(func(id): return float(Data.heroes[id].cost) <= bud + 0.25 and (id != "shaman" or shamans < 2))
		if c.is_empty():
			break
		var id: String = c[randi() % c.size()]
		add.call(id)
		bud -= float(Data.heroes[id].cost)
	end.mul = wave_strength(w) * (1.0 + max(0.0, bud) * 0.06)
	end.boss = boss
	sq.e = squad
	names.e = th.n


func wave_setup() -> void:
	round_no += 1
	showdown = false
	boost = {"p": null, "e": null}
	if round_no > 1 and round_no % 5 == 1:
		used.p = {}
		rerolls += 1
	gen_wave(round_no)


func wave_picks() -> int:
	return 3 if round_no == 1 else 1


## Cards for an Endless pick: any owned hero still standing, or a Mend when the squad is hurt.
func end_offer(avoid: Array = []) -> Array:
	var squad: Array = sq.p
	var full := squad.size() >= Data.CAP
	var c := []
	for id in owned:
		if not Data.heroes.has(id) or Data.heroes[id].has("mon") or end.fallen.has(id):
			continue
		var m = find("p", id)
		if m == null:
			if not full:
				c.append({"id": id, "t": "new"})
		elif m.lv < 3:
			c.append({"id": id, "t": "lv"})
		elif m.star < 3:
			c.append({"id": id, "t": "x2"})
	c.shuffle()
	if avoid.size() > 0:
		var fresh := c.filter(func(o): return not avoid.has(o.id))
		c = fresh if fresh.size() >= min(3, c.size()) else fresh + c.filter(func(o): return avoid.has(o.id))
	var out := c.slice(0, 3)
	if round_no > 1 and squad.any(func(m): return float(m.get("hpf", 1.0)) < 0.9):
		var card := {"id": "_mend", "t": "mend"}
		if out.size() < 3:
			out.append(card)
		else:
			out[2] = card
	return out


func mend() -> void:
	for m in sq.p:
		m["hpf"] = min(1.0, float(m.get("hpf", 1.0)) + float(Save.m.MEND))


## After a won wave: carry health over and remove the fallen. Returns the ids that fell.
func wave_settle(units: Array) -> Array:
	var lost_ids := []
	end.cleared = round_no
	st.won += 1
	var keep := []
	for m in sq.p:
		var hp := 0.0
		var mx := 0.0
		for u in units:
			if u.side == "p" and u.uid == m.uid:
				hp += max(0.0, u.hp)
				mx += u.maxhp
		if hp <= 0.0 or mx <= 0.0:
			lost_ids.append(m.id)
			end.fallen.append(m.id)
		else:
			m["hpf"] = hp / mx
			keep.append(m)
	sq.p = keep
	return lost_ids


func wave_lost() -> void:
	for m in sq.p:
		end.fallen.append(m.id)
	sq.p = []
