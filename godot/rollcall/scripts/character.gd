class_name Character
extends Node2D
## A rigged hero or monster built from the exported part images.
## The node's origin is the feet. One sprite unit is one pixel before scaling.
##
## Skeleton (same as the web build):
##   rig > leg_l, leg_r, up > (bk, arm_b, torso, head, arm_f)
##   each arm > upper, forearm (pivot: elbow) > wrist (pivot: hand, holds the weapon)

const RIG_PIVOT := Vector2(50, 108)

var hero_id := ""
var side := "p"
var ring_color := Color("4aa3ff")
var awake := false
var dead := false

var _n := {}            # part name -> Node2D
var _home := {}         # part name -> resting position
var _body_scale := 1.0
var _anim := {}         # current animation set
var _t := 0.0
var _dur := 0.0
var _loop := false
var _idle := 0.0
var _has_arms := {"f": false, "b": false}


func build(id: String, team: String) -> void:
	hero_id = id
	side = team
	ring_color = Color("4aa3ff") if team == "p" else Color("ff5066")
	var rig: Dictionary = Data.rigs[id]
	var piv: Dictionary = rig.pivots
	_body_scale = float(rig.scale)
	var v := func(a) -> Vector2: return Vector2(a[0], a[1])
	var root := _node("rig", self, Vector2.ZERO)
	for leg in ["leg_l", "leg_r"]:
		if rig.parts.has(leg) and piv.get(leg) != null:
			var n := _node(leg, root, v.call(piv[leg]) - RIG_PIVOT)
			_sprite(n, leg, v.call(piv[leg]))
	var up_abs: Vector2 = v.call(piv.up)
	var up := _node("up", root, up_abs - RIG_PIVOT)
	if rig.parts.has("bk"):
		_sprite(up, "bk", up_abs)
	_arm("b", up, up_abs, rig, piv)
	if rig.parts.has("torso"):
		_sprite(up, "torso", up_abs)
	var head_abs: Vector2 = v.call(piv.head)
	var head := _node("head", up, head_abs - up_abs)
	if rig.parts.has("head"):
		_sprite(head, "head", head_abs)
	_arm("f", up, up_abs, rig, piv)
	_idle = randf() * 6.0
	_apply()


func _node(nm: String, parent: Node, pos: Vector2) -> Node2D:
	var n := Node2D.new()
	n.name = nm
	n.position = pos
	parent.add_child(n)
	_n[nm] = n
	_home[nm] = pos
	return n


func _sprite(parent: Node2D, part: String, parent_abs: Vector2) -> void:
	var r: Array = Data.rigs[hero_id].parts[part]
	var s := Sprite2D.new()
	s.texture = Data.tex("res://art/chars/%s/%s.png" % [hero_id, part])
	s.centered = false
	s.scale = Vector2.ONE / Data.px_per_unit
	s.position = Vector2(r[0], r[1]) - parent_abs
	parent.add_child(s)


func _arm(k: String, up: Node2D, up_abs: Vector2, rig: Dictionary, piv: Dictionary) -> void:
	var key := "arm_" + k
	if not rig.parts.has(key + "_up_fill") or piv.get(key) == null:
		return
	_has_arms[k] = true
	var sh := Vector2(piv[key][0], piv[key][1])
	var el := Vector2(piv[key + "_elbow"][0], piv[key + "_elbow"][1])
	var hd := Vector2(piv[key + "_hand"][0], piv[key + "_hand"][1])
	var arm := _node(key, up, sh - up_abs)
	# ink first, then fills, with the forearm split in two so the elbow never shows a seam
	_sprite(arm, key + "_up_ink", sh)
	var fa1 := _node(key + "_fa1", arm, el - sh)
	_sprite(fa1, key + "_fa_ink", el)
	_sprite(arm, key + "_up_fill", sh)
	var fa2 := _node(key + "_fa2", arm, el - sh)
	_sprite(fa2, key + "_fa_fill", el)
	if rig.parts.has(key + "_wr"):
		var wr := _node(key + "_wr", fa2, hd - el)
		_sprite(wr, key + "_wr", hd)


## Plays a named animation: "atk", "wake", "win", or a shared style such as "cast2".
func play(anim_name: String, loop := false, rate := 1.0) -> void:
	var set_ = null
	if Data.anims.has(hero_id) and Data.anims[hero_id].has(anim_name):
		set_ = Data.anims[hero_id][anim_name]
	elif Data.generic_anims.has(anim_name):
		set_ = Data.generic_anims[anim_name]
	elif anim_name == "atk" and Data.attack_style.has(hero_id):
		set_ = Data.generic_anims.get(Data.attack_style[hero_id])
	elif anim_name == "win":
		set_ = {"d": 560, "rig": [[0, 0, 0, 1.07, 0.92], [0.45, 0, -13, 0.96, 1.06], [1, 0, 0, 1.07, 0.92]], "f": [[0, -8], [0.45, -34, -10], [1, -8]], "b": [[0, 8], [0.45, 34, -10], [1, 8]]}
	if set_ == null:
		return
	_anim = set_
	_t = 0.0
	_dur = float(set_.d) / 1000.0 / max(0.1, rate)
	_loop = loop


func stop() -> void:
	_anim = {}


func _process(delta: float) -> void:
	_idle += delta
	if not _anim.is_empty():
		_t += delta
		if _t >= _dur:
			if _loop:
				_t = fmod(_t, _dur)
			else:
				_anim = {}
	_apply()


# Keyframes are [offset, rotate deg, lift y, scale x, scale y, shift x]; missing values use the defaults.
func _sample(track, p: float) -> Array:
	var out := [0.0, 0.0, 1.0, 1.0, 0.0]
	if track == null or track.size() == 0:
		return out
	var a = track[0]
	var b = track[track.size() - 1]
	for i in track.size() - 1:
		if p >= float(track[i][0]) and p <= float(track[i + 1][0]):
			a = track[i]
			b = track[i + 1]
			break
	var span: float = float(b[0]) - float(a[0])
	var f: float = 0.0 if span <= 0.0 else clamp((p - float(a[0])) / span, 0.0, 1.0)
	var g := func(k, i, def): return float(k[i]) if k.size() > i else def
	out[0] = lerp(g.call(a, 1, 0.0), g.call(b, 1, 0.0), f)
	out[1] = lerp(g.call(a, 2, 0.0), g.call(b, 2, 0.0), f)
	out[2] = lerp(g.call(a, 3, 1.0), g.call(b, 3, 1.0), f)
	out[3] = lerp(g.call(a, 4, 1.0), g.call(b, 4, 1.0), f)
	out[4] = lerp(g.call(a, 5, 0.0), g.call(b, 5, 0.0), f)
	return out


func _apply() -> void:
	var p := 0.0
	var playing := not _anim.is_empty()
	if playing:
		var raw: float = clamp(_t / _dur, 0.0, 1.0)
		p = raw * raw * (3.0 - 2.0 * raw) if _loop else 1.0 - pow(1.0 - raw, 1.8)
	# gentle breathing when nothing else is playing
	var breathe := sin(_idle * 3.7)
	var sway := sin(_idle * 1.85)
	var k := func(nm): return _sample(_anim.get(nm), p) if playing and _anim.has(nm) else [0.0, 0.0, 1.0, 1.0, 0.0]
	var r: Array = k.call("rig")
	var rig: Node2D = _n["rig"]
	rig.position = Vector2(r[4], r[1]) * _body_scale
	rig.rotation = deg_to_rad(r[0])
	rig.scale = Vector2(r[2], r[3] * (1.0 + (0.0 if playing else 0.018 * breathe))) * _body_scale
	_part("up", k.call("up"), 0.0 if playing else 0.9 * sway)
	_part("head", k.call("head"), 0.0 if playing else 1.6 * breathe)
	_part("leg_l", k.call("ll"), 0.0)
	_part("leg_r", k.call("lr"), 0.0)
	_arm_pose("f", _anim.get("f") if playing else null, p, 0.0 if playing else 3.5 * breathe)
	_arm_pose("b", _anim.get("b") if playing else null, p, 0.0 if playing else -3.5 * breathe)


func _part(nm: String, v: Array, extra_deg: float) -> void:
	if not _n.has(nm):
		return
	var n: Node2D = _n[nm]
	n.position = _home[nm] + Vector2(v[4], v[1])
	n.rotation = deg_to_rad(v[0] + extra_deg)
	n.scale = Vector2(v[2], v[3])


# Arms stay on the shoulder: a keyframe's lift becomes extra swing, the elbow bends with it,
# and the wrist keeps a raised weapon upright (it locks on a downswing so the weapon follows the arm).
func _arm_pose(k: String, track, p: float, idle_deg: float) -> void:
	if not _has_arms[k]:
		return
	var key := "arm_" + k
	var v := _sample(track, p)
	var rot: float = v[0]
	if v[1] < -3.0:
		rot += (v[1] + 3.0) * 1.3 * (1.0 if k == "f" else -1.0)
	rot += idle_deg
	var fore: float = clamp(rot * 0.42, -52.0, 52.0)
	var total := rot + fore
	var raised := total < 0.0 if k == "f" else total > 0.0
	var wrist: float = clamp(-total * 0.8, -120.0, 120.0) if raised else 0.0
	var arm: Node2D = _n[key]
	arm.rotation = deg_to_rad(rot)
	arm.scale = Vector2(v[2], v[3])
	_n[key + "_fa1"].rotation = deg_to_rad(fore)
	_n[key + "_fa2"].rotation = deg_to_rad(fore)
	if _n.has(key + "_wr"):
		_n[key + "_wr"].rotation = deg_to_rad(wrist)


func _draw() -> void:
	if dead:
		return
	# team ring under the feet
	var w := 43.0
	draw_set_transform(Vector2(0, -2), 0.0, Vector2(1.0, 0.34))
	draw_circle(Vector2.ZERO, w + 2.5, Color(0.04, 0.2, 0.15, 0.9))
	draw_circle(Vector2.ZERO, w, ring_color.darkened(0.35))
	draw_circle(Vector2.ZERO, w * 0.82, ring_color)
	draw_circle(Vector2.ZERO, w * 0.5, ring_color.lightened(0.25))
	if awake:
		draw_arc(Vector2.ZERO, w + 6.0, 0.0, TAU, 40, Color("5ff0ff"), 3.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
