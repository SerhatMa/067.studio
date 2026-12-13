extends Node
## Game data shared by every screen. Loaded once from data/game.json, which is exported from the web build.

const CAP := 6                       # most heroes in a squad
const LM := [0.0, 1.0, 1.6, 2.5]     # power per card level (stars on the card)
const CNT := [0, 1, 2, 4]            # copies on the field per star rank
const PM := [0.0, 1.0, 0.85, 0.7]    # power per copy at each star rank

var heroes := {}
var combos := {}
var order: Array = []
var anims := {}
var generic_anims := {}
var attack_style := {}
var rigs := {}
var ai_weights := {}
var projectile := {}
var start_deck: Array = []
var rivals: Array = []
var scenes := {}
var px_per_unit := 4.0
var hero_ids: Array = []
var _tex := {}


func _ready() -> void:
	var f := FileAccess.open("res://data/game.json", FileAccess.READ)
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	heroes = d.heroes
	combos = d.combos
	order = d.order
	anims = d.anims
	generic_anims = d.generic_anims
	attack_style = d.attack_style
	rigs = d.rigs
	ai_weights = d.ai_weights
	projectile = d.projectile
	start_deck = d.start_deck
	rivals = d.rivals
	scenes = d.scenes
	px_per_unit = float(d.px_per_unit)
	for id in heroes:
		if not heroes[id].has("mon"):
			hero_ids.append(id)


func tex(path: String) -> Texture2D:
	if not _tex.has(path):
		_tex[path] = load(path) if ResourceLoader.exists(path) else null
	return _tex[path]


## Yahtzee-style score of five dice for one combo code.
func score(code: String, dice: Array) -> int:
	if dice.has(0):
		return 0
	var n := [0, 0, 0, 0, 0, 0, 0]
	var sum := 0
	for v in dice:
		n[int(v)] += 1
		sum += int(v)
	if code[0] == "n":
		var face := int(code[1])
		return n[face] * face
	var mx := 0
	for k in n:
		mx = max(mx, k)
	match code:
		"ch":
			return sum
		"3k":
			return sum if mx >= 3 else 0
		"4k":
			return sum if mx >= 4 else 0
		"fh":
			return 25 if (n.has(3) and n.has(2)) else 0
		"ss":
			return 30 if (_run(n, 1, 4) or _run(n, 2, 5) or _run(n, 3, 6)) else 0
		"ls":
			return 40 if (_run(n, 1, 5) or _run(n, 2, 6)) else 0
		"yz":
			return 50 if mx == 5 else 0
	return 0


func _run(n: Array, a: int, b: int) -> bool:
	for v in range(a, b + 1):
		if n[v] == 0:
			return false
	return true


## Boost percent a scored combo gives the infused hero.
func bp(code: String, sc: int) -> int:
	if code[0] == "n":
		return int(round(float(sc) / float(int(code[1])))) * 10
	if code == "ch":
		return int(round(sc * 1.5))
	return sc * 2


func hero_power(id: String) -> float:
	var h: Dictionary = heroes[id]
	return float(h.hp) * float(h.atk) * float(h.spd) / 9000.0
