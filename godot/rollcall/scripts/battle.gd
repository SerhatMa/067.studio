class_name Battle
extends RefCounted
## The auto-battle simulation. It knows nothing about drawing: it emits `event` and the screen reacts.
## Positions are percentages of the arena (x 0..100 left to right, y 0..100 top to bottom; you are at the bottom).

signal event(kind: String, args: Array)

const STEP := 1.0 / 60.0


class Unit:
	extends RefCounted
	var side := "p"
	var id := ""
	var h := {}
	var uid := 0
	var k := 0            # which copy of the member this is
	var star := 1
	var lv := 1
	var x := 50.0
	var y := 50.0
	var row := "f"        # "f" front (melee) or "b" back (ranged)
	var maxhp := 1
	var hp := 1.0
	var atk := 1.0
	var spd := 1.0
	var cd := 0.5
	var sh := 0.0         # shield points
	var alive := true
	var boosted := false
	var skill := false    # its skill is awake this round
	var frozen := 0.0
	var slow := 0.0
	var burn := 0.0
	var burn_t := 0.0
	var burn_dps := 0.0
	var burn_src: Unit = null
	var taunt := 0.0
	var thorn := 0.0
	var noheal := 0.0
	var vuln := 1.0
	var dealt := 0
	var charged := false  # Tusk has used his opening strike
	var overclock := 0
	var rites := false    # Sexton has spent Last Rites
	var stunned := false
	var casts := 0        # the Lich counts spells towards a bone storm


var units: Array = []
var time := 0.0
var winner = null        # "p", "e" or null for a draw
var over := false
var overtime := false
var rng := RandomNumberGenerator.new()
var _queue: Array = []


## Where every copy of a squad stands. Melee in front, ranged behind, wrapped into rows when crowded.
static func layout(squad: Array, side: String) -> Dictionary:
	var mel := []
	var rngd := []
	for m in squad:
		for c in Data.CNT[m.star]:
			if Data.heroes[m.id].range == "melee":
				mel.append({"m": m, "k": c})
			else:
				rngd.append({"m": m, "k": c})
	var tot := mel.size() + rngd.size()
	var cap := 7 if tot > 18 else (6 if tot > 10 else (5 if tot > 4 else 3))
	var rows := []
	for i in range(0, mel.size(), cap):
		rows.append({"row": "f", "a": mel.slice(i, i + cap)})
	for i in range(0, rngd.size(), cap):
		rows.append({"row": "b", "a": rngd.slice(i, i + cap)})
	var r := rows.size()
	var out := []
	var widest := 1
	for i in r:
		var rw: Dictionary = rows[i]
		var d: float = (16.0 if rw.row == "f" else 30.0) if r == 1 else 8.0 + (i + 0.5) * 38.0 / r
		var py := 50.0 + d if side == "p" else 50.0 - d
		var n: int = rw.a.size()
		widest = max(widest, n)
		var stp: float = min(30.0, 86.0 / n)
		for j in n:
			out.append({"m": rw.a[j].m, "k": rw.a[j].k, "row": rw.row, "x": 50.0 + (j - (n - 1) / 2.0) * stp, "y": py})
	return {"slots": out, "rows": max(1, r), "widest": widest}


func setup(state: MatchState) -> void:
	units.clear()
	for side in ["p", "e"]:
		var lay := layout(state.sq[side], side)
		var b = state.boost[side]
		for s in lay.slots:
			var m: Dictionary = s.m
			var h: Dictionary = Data.heroes[m.id]
			var sm: float = Data.PM[m.star] * Data.LM[m.lv] * state.level_mul(side, m.id)
			var is_b: bool = b != null and b.uid == m.uid
			var mul := 1.0 + Data.bp(b.code, b.score) / 100.0 if is_b else 1.0
			var u := Unit.new()
			u.side = side
			u.id = m.id
			u.h = h
			u.uid = m.uid
			u.k = s.k
			u.star = m.star
			u.lv = m.lv
			u.x = s.x
			u.y = s.y
			u.row = s.row
			u.maxhp = int(round(h.hp * sm * mul))
			u.hp = max(1.0, round(u.maxhp * float(m.get("hpf", 1.0)))) if (state.endless and side == "p") else float(u.maxhp)
			u.atk = h.atk * sm * mul
			u.spd = h.spd
			u.cd = 0.25 + rng.randf() * 0.6
			u.boosted = is_b
			u.skill = is_b and b.code == h.aff
			units.append(u)


func foes(u: Unit) -> Array:
	return units.filter(func(v): return v.alive and v.side != u.side)


func allies(u: Unit) -> Array:
	return units.filter(func(v): return v.alive and v.side == u.side)


func _later(dt: float, f: Callable) -> void:
	_queue.append({"t": time + dt, "f": f})


func _front_target(u: Unit):
	var f := foes(u)
	var fr := f.filter(func(v): return v.row == "f")
	var pool := fr if fr.size() > 0 else f
	if pool.is_empty():
		return null
	pool.sort_custom(func(a, b): return abs(a.x - u.x) < abs(b.x - u.x))
	return pool[0]


## Opening effects: melee step up, then skills that fire once when the fight starts.
func start() -> void:
	time = 0.0
	_queue.clear()
	over = false
	overtime = false
	for u in units:
		if u.h.range == "melee":
			u.y = min(u.y, 59.0) if u.side == "p" else max(u.y, 41.0)
	event.emit("start", [])
	# Jinx switches off the skills the other side woke
	for j in units.filter(func(u): return u.skill and u.id == "jinx"):
		for v in foes(j):
			if v.skill and v.id != "jinx":
				v.skill = false
				v.atk *= 0.8
				event.emit("status", [v])
				_later(0.25, func(): event.emit("float", [v, "Jinxed", "sk"]))
	# Fife speeds up his whole side, more when awake
	for sd in ["p", "e"]:
		var ff := units.filter(func(u): return u.side == sd and u.id == "fife")
		if ff.is_empty():
			continue
		var awake = null
		for u in ff:
			if u.skill:
				awake = u
		var kf := 1.35 if awake != null else 1.12
		for a in units:
			if a.side == sd:
				a.spd *= kf
		if awake != null:
			_later(0.3, func():
				event.emit("float", [awake, "High Five!", "sk"])
				event.emit("anim", [awake, "play"]))
	for u in units:
		if u.skill and u.id == "trey":
			u.taunt = 6.0
			u.thorn = 0.3
			event.emit("status", [u])
			if u.k == 0:
				_later(0.3, func(): event.emit("float", [u, "Hold the Line!", "sk"]))
	for u in units:
		if u.skill and u.id == "knight" and u.k == 0:
			_later(0.35, func():
				event.emit("float", [u, "Aegis!", "sk"])
				event.emit("anim", [u, "cast2"])
				for a in allies(u):
					a.sh += round(a.maxhp * 0.3)
					event.emit("status", [a]))


## Advances the fight. Returns true once one side is gone.
func step(dt: float) -> bool:
	if over:
		return true
	time += dt
	_queue.sort_custom(func(a, b): return a.t < b.t)
	while _queue.size() > 0 and _queue[0].t <= time:
		var q: Dictionary = _queue.pop_front()
		q.f.call()
	for u in units:
		if not u.alive:
			continue
		if u.taunt > 0.0:
			u.taunt -= dt
			if u.taunt <= 0.0:
				event.emit("status", [u])
		if u.noheal > 0.0:
			u.noheal -= dt
			if u.noheal <= 0.0:
				event.emit("status", [u])
		if u.slow > 0.0:
			u.slow -= dt
			if u.slow <= 0.0:
				event.emit("status", [u])
		if u.burn > 0.0:
			u.burn -= dt
			u.burn_t += dt
			if u.burn_t >= 0.5:
				u.burn_t -= 0.5
				hit(u.burn_src, u, u.burn_dps * 0.5, false, true)
				if not u.alive:
					continue
			if u.burn <= 0.0:
				event.emit("status", [u])
		if u.frozen > 0.0:
			u.frozen -= dt
			if u.frozen <= 0.0:
				u.stunned = false
				event.emit("status", [u])
			continue
		var sp: float = u.spd
		if u.slow > 0.0:
			sp *= 0.75
		if u.skill and u.id == "berserker":
			sp *= 1.0 + 1.5 * (1.0 - u.hp / u.maxhp)
		u.cd -= dt * sp
		if u.cd <= 0.0:
			u.cd = 1.0
			_act(u)
	if time > 25.0 and not overtime:
		overtime = true
		event.emit("overtime", [])
	var pa := units.any(func(u): return u.side == "p" and u.alive)
	var ea := units.any(func(u): return u.side == "e" and u.alive)
	if not pa or not ea:
		over = true
		winner = "p" if (pa and not ea) else ("e" if (ea and not pa) else null)
		_queue.clear()
		for u in units:
			u.burn_src = null
		event.emit("end", [winner])
		return true
	return false


func _shoot(u: Unit, t: Unit, kind: String, cb: Callable) -> void:
	var dur := 0.42 if kind == "bomb" else 0.27
	event.emit("attack", [u])
	event.emit("proj", [u, t, kind, dur])
	_later(dur, cb)


## Monsters use simple traits from their data instead of hero skills.
func _act_mon(u: Unit) -> void:
	var h: Dictionary = u.h
	if h.has("heal"):
		var hurt := allies(u).filter(func(a): return a != u and a.hp < a.maxhp * 0.85)
		if hurt.size() > 0:
			hurt.sort_custom(func(a, b): return a.hp / a.maxhp < b.hp / b.maxhp)
			var first: Unit = hurt[0]
			_shoot(u, first, "heal", func(): heal(first, u.atk * 2.6, false))
			return
	var t = _front_target(u)
	for v in foes(u):
		if v.taunt > 0.0:
			t = v
			break
	if t == null:
		return
	var tgt: Unit = t
	var dmg: float = u.atk
	var crit := false
	if h.has("crit") and rng.randf() < float(h.crit):
		dmg *= 2.0
		crit = true
	if h.range == "melee":
		event.emit("attack", [u])
		event.emit("lunge", [u, tgt])
		_later(0.15, func():
			hit(u, tgt, dmg, crit, false)
			if h.has("cleave"):
				event.emit("shake", [7.0])
				for v in foes(u):
					if v != tgt and v.row == tgt.row and abs(v.x - tgt.x) < 34.0:
						hit(u, v, dmg * float(h.cleave), false, false)
			if h.has("slow") and tgt.alive:
				tgt.slow = 2.0
				event.emit("status", [tgt])
			if h.has("stun") and tgt.alive and rng.randf() < float(h.stun):
				tgt.frozen = 0.9
				tgt.stunned = true
				event.emit("status", [tgt])
				event.emit("float", [tgt, "Stunned", "sk"]))
		return
	if h.has("storm"):
		u.casts += 1
		if u.casts % 3 == 0:
			event.emit("float", [u, "Bone storm", "sk"])
			event.emit("anim", [u, "cast2"])
			event.emit("storm", [u])
			for v in foes(u):
				var other: Unit = v
				event.emit("proj", [u, other, "dark", 0.3])
				_later(0.3, func():
					var d := hit(u, other, dmg * 0.55, false, false)
					if d > 0:
						heal(u, d * 0.6, true))
			return
	_shoot(u, tgt, str(h.get("pj", "arrow")), func():
		hit(u, tgt, dmg, crit, false)
		if h.has("splash"):
			event.emit("boom", [tgt, false])
			for v in foes(u):
				if v != tgt:
					hit(u, v, dmg * float(h.splash), false, false))


func _act(u: Unit) -> void:
	if u.h.has("mon"):
		_act_mon(u)
		return
	if u.id == "cleric":
		var hurt := allies(u).filter(func(a): return a.hp < a.maxhp)
		if hurt.size() > 0:
			hurt.sort_custom(func(a, b): return a.hp / a.maxhp < b.hp / b.maxhp)
			var first: Unit = hurt[0]
			_shoot(u, first, "heal", func(): heal(first, u.atk * 2.1, false))
			if u.skill:
				for a in hurt:
					if a != first:
						var other: Unit = a
						_shoot(u, other, "heal", func(): heal(other, u.atk * 1.05, true))
			return
	var t = null
	if u.id == "assassin":
		var f := foes(u)
		var back := f.filter(func(v): return v.row == "b")
		var pool := back if back.size() > 0 else f
		if pool.size() > 0:
			pool.sort_custom(func(a, c): return a.hp < c.hp)
			t = pool[0]
	else:
		t = _front_target(u)
	for v in foes(u):
		if v.taunt > 0.0:
			t = v
			break
	if t == null:
		return
	var tgt: Unit = t
	var dmg: float = u.atk
	var crit := false
	var stun := 0.0
	if u.id == "assassin" and u.skill:
		dmg *= 2.2
		crit = true
	if u.id == "morrigan":
		if tgt.hp < tgt.maxhp * 0.5:
			dmg *= 1.5
		if u.skill:
			dmg *= 1.25
	if u.id == "gambler" and (u.skill or rng.randf() < 0.2):
		dmg *= 2.0
		crit = true
	if u.id == "lancer" and not u.charged:
		u.charged = true
		dmg *= 5.0 if u.skill else 2.0
		crit = true
		if u.skill:
			stun = 2.5
	if u.id == "golem" and u.skill and u.overclock < 10:
		u.overclock += 1
		u.atk *= 1.1
		u.spd *= 1.06
	if u.h.range == "melee":
		event.emit("attack", [u])
		event.emit("lunge", [u, tgt])
		_later(0.15, func():
			var d := hit(u, tgt, dmg, crit, false)
			if u.id == "deuce" and u.skill:
				_later(0.18, func(): hit(u, tgt, dmg * 0.7, crit, false))
			if stun > 0.0 and tgt.alive:
				tgt.frozen = stun
				tgt.stunned = true
				event.emit("status", [tgt])
				event.emit("float", [tgt, "Stunned", "sk"])
			if u.id == "berserker" and u.skill and d > 0:
				heal(u, d * 0.2, true))
		return
	var kind: String = Data.projectile.get(u.id, "arrow")
	_shoot(u, tgt, kind, func():
		hit(u, tgt, dmg, crit, false)
		if u.id == "frost" and tgt.alive:
			tgt.slow = 2.0
			if u.skill:
				tgt.frozen = 0.8
				tgt.stunned = false
			event.emit("status", [tgt])
		if u.id == "morrigan" and u.skill and tgt.alive:
			tgt.sh = 0.0
			tgt.noheal = 5.0
			event.emit("status", [tgt])
		if u.id == "hexer" and u.skill and tgt.alive and tgt.vuln <= 1.0:
			tgt.vuln = 1.4
			event.emit("status", [tgt])
			event.emit("float", [tgt, "Cursed", "sk"])
		if u.id == "pyro":
			var burning := foes(u) if u.skill else [tgt]
			for v in burning:
				if v.alive:
					v.burn = 3.0
					v.burn_dps = u.atk * 0.45
					v.burn_src = u
					event.emit("status", [v])
		if u.id == "bomber":
			event.emit("boom", [tgt, u.skill])
			if u.skill:
				for v in foes(u):
					if v != tgt:
						hit(u, v, dmg * 0.4, false, false))
	if u.id == "archer" and u.skill:
		var extra := foes(u).filter(func(v): return v != tgt).slice(0, 2)
		for v in extra:
			var other: Unit = v
			_shoot(u, other, "arrow", func(): hit(u, other, dmg * 0.6, false, false))
	if u.id == "gambler" and u.skill:
		for v in foes(u):
			if v != tgt:
				var other: Unit = v
				_shoot(u, other, "coin", func(): hit(u, other, dmg * 0.6, true, false))


## Deals damage. `quiet` hits (burn, thorns) skip the random spread and the hit reaction. Returns damage dealt.
func hit(u: Unit, t: Unit, dmg: float, crit: bool, quiet: bool) -> int:
	if not t.alive:
		return 0
	var ot := 1.0 + (time - 25.0) * 0.15 if time > 25.0 else 1.0
	var spread := 1.0 if quiet else 0.88 + rng.randf() * 0.24
	var d := int(round(dmg * ot * t.vuln * spread))
	var rest := float(d)
	var blocked := false
	if t.sh > 0.0:
		var a: float = min(t.sh, rest)
		t.sh -= a
		rest -= a
		blocked = rest <= 0.0
	t.hp -= rest
	if u != null:
		u.dealt += d
	if t.thorn > 0.0 and not quiet and u != null and u.alive and u != t:
		hit(t, u, d * t.thorn, false, true)
	event.emit("hit", [u, t, d, crit, quiet, blocked])
	if t.hp <= 0.0:
		var saver = null
		for a in units:
			if a.alive and a.side == t.side and a.id == "sexton" and a.skill and not a.rites:
				saver = a
				break
		if saver != null:
			saver.rites = true
			t.hp = round(t.maxhp * 0.5)
			event.emit("float", [t, "Last Rites", "sk"])
			event.emit("heal", [t, 0, true])
			return d
		t.hp = 0.0
		t.alive = false
		event.emit("die", [t])
	return d


func heal(t: Unit, amt: float, quiet: bool) -> void:
	if not t.alive or t.noheal > 0.0:
		return
	var a := int(round(amt))
	t.hp = min(float(t.maxhp), t.hp + a)
	event.emit("heal", [t, a, quiet])


## Runs the whole fight with no rendering. Used by the tests and for balance checks.
func run_to_end(max_seconds := 180.0) -> void:
	start()
	var guard := int(max_seconds / STEP)
	while guard > 0 and not step(STEP):
		guard -= 1
