extends Control
## One tappable die. Shows pips, lifts and glows cyan while held.

signal tapped

const PIPS := {1: [4], 2: [0, 8], 3: [0, 4, 8], 4: [0, 2, 6, 8], 5: [0, 2, 4, 6, 8], 6: [0, 2, 3, 5, 6, 8]}

var value := 0: set = set_value
var held := false: set = set_held
var enabled := true
var skin := ""           # dice skin id; empty uses the one the player has chosen


func _init() -> void:
	custom_minimum_size = Vector2(54, 54)
	mouse_filter = Control.MOUSE_FILTER_STOP


func set_value(v: int) -> void:
	value = v
	queue_redraw()


func set_held(v: bool) -> void:
	held = v
	queue_redraw()


func _gui_input(ev: InputEvent) -> void:
	if enabled and ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		tapped.emit()
		accept_event()


func _draw() -> void:
	var s: float = min(size.x, size.y)
	var off := Vector2((size.x - s) / 2.0, -6.0 if held else 0.0)
	var id: String = skin if skin != "" else str(Save.d.get("skin", "ivory"))
	var c: Array = Save.m.SKINS.get(id, Save.m.SKINS.ivory).c
	var box := StyleBoxFlat.new()
	box.bg_color = Color(c[0]) if value > 0 else Color(c[1]).lerp(Color("8a80b8"), 0.5)
	box.set_corner_radius_all(int(s * 0.22))
	box.set_border_width_all(3)
	box.border_width_bottom = 5
	box.border_color = Color("5ff0ff") if held else Color(c[2]).darkened(0.45)
	box.shadow_color = Color(0, 0, 0, 0.35)
	box.shadow_size = 3
	box.shadow_offset = Vector2(0, 3)
	draw_style_box(box, Rect2(off, Vector2(s, s)))
	if value <= 0:
		return
	var cell := s / 4.0
	for i in PIPS[value]:
		var pc := off + Vector2(cell * (1 + i % 3), cell * (1 + int(i / 3)) - 1.0)
		draw_circle(pc, s * 0.075, Color(c[3]))
