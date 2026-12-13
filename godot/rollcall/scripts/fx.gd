class_name Fx
extends Node2D
## Light particle effects drawn in one node: hit sparks, rings, pillars of light and confetti.

var _parts: Array = []


func _ready() -> void:
	set_process(false)


func _add(p: Dictionary) -> void:
	_parts.append(p)
	set_process(true)


## Sparks flying out from a point.
func burst(pos: Vector2, col: Color, count := 8, speed := 150.0, radius := 4.0, life := 0.35) -> void:
	for i in count:
		var a := randf() * TAU
		_add({"k": "dot", "p": pos, "v": Vector2(cos(a), sin(a)) * speed * randf_range(0.4, 1.0), "t": 0.0, "life": life * randf_range(0.7, 1.2), "col": col, "r": radius * randf_range(0.6, 1.2), "g": 240.0})


## An expanding ring.
func ring(pos: Vector2, col: Color, radius := 60.0, life := 0.4, width := 5.0) -> void:
	_add({"k": "ring", "p": pos, "t": 0.0, "life": life, "col": col, "r": radius, "w": width})


## A column of light rising from the ground (heals, awakenings).
func pillar(pos: Vector2, col: Color, height := 120.0, width := 40.0, life := 0.6) -> void:
	_add({"k": "pillar", "p": pos, "t": 0.0, "life": life, "col": col, "h": height, "w": width})
	for i in 6:
		_add({"k": "dot", "p": pos + Vector2(randf_range(-width, width) * 0.5, 0), "v": Vector2(0, -randf_range(60, 150)), "t": 0.0, "life": life, "col": col.lightened(0.3), "r": 3.0, "g": 0.0})


func confetti(count: int, area: Vector2) -> void:
	var cols := [Color("ffd23f"), Color("5ff0ff"), Color("ff5a70"), Color("8dffab"), Color("c98bff")]
	for i in count:
		_add({"k": "conf", "p": Vector2(randf() * area.x, -randf() * 60.0), "v": Vector2(randf_range(-40, 40), randf_range(140, 300)), "t": 0.0, "life": randf_range(1.2, 2.2), "col": cols[i % cols.size()], "r": randf_range(3.0, 6.0), "g": 60.0, "spin": randf_range(-8, 8)})


func _process(delta: float) -> void:
	var keep := []
	for p in _parts:
		p.t += delta
		if p.t >= p.life:
			continue
		if p.has("v"):
			p.v.y += p.g * delta
			p.p += p.v * delta
		keep.append(p)
	_parts = keep
	if _parts.is_empty():
		set_process(false)
	queue_redraw()


func _draw() -> void:
	for p in _parts:
		var k: float = p.t / p.life
		var col: Color = p.col
		match p.k:
			"dot":
				col.a = 1.0 - k
				draw_circle(p.p, p.r * (1.0 - 0.5 * k), col)
			"ring":
				col.a = 1.0 - k
				draw_arc(p.p, p.r * (0.2 + 0.8 * (1.0 - pow(1.0 - k, 2.0))), 0.0, TAU, 32, col, p.w * (1.0 - k) + 1.0, true)
			"pillar":
				col.a = 0.45 * (1.0 - k)
				var w: float = p.w * (1.0 - 0.4 * k)
				draw_rect(Rect2(p.p + Vector2(-w / 2.0, -p.h * (0.4 + 0.6 * k)), Vector2(w, p.h * (0.4 + 0.6 * k))), col)
			"conf":
				col.a = min(1.0, 3.0 * (1.0 - k))
				draw_set_transform(p.p, p.t * p.spin, Vector2.ONE)
				draw_rect(Rect2(-p.r, -p.r * 0.5, p.r * 2.0, p.r), col)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
