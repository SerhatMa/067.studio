extends Node2D
## Health and shield bar above a unit, plus level pips at its feet.

var frac := 1.0
var shield := 0.0
var side := "p"
var level := 1
var show_bar := false
var top := -120.0


func set_values(hp_frac: float, sh_frac: float) -> void:
	frac = clamp(hp_frac, 0.0, 1.0)
	shield = clamp(sh_frac, 0.0, 1.0)
	queue_redraw()


func _draw() -> void:
	if level > 1:
		for i in level:
			var c := Vector2((i - (level - 1) / 2.0) * 13.0, 9.0)
			draw_circle(c, 6.0, Color("24121c"))
			draw_circle(c, 4.2, Color("ffd23f"))
	if not show_bar:
		return
	var w := 62.0
	var h := 9.0
	var r := Rect2(-w / 2.0, top, w, h)
	draw_rect(r.grow(2.5), Color("24121c"))
	draw_rect(r, Color("3a1420"))
	var col := Color("5fe08a") if side == "p" else Color("ff6f82")
	draw_rect(Rect2(r.position, Vector2(w * frac, h)), col)
	if shield > 0.0:
		draw_rect(Rect2(r.position + Vector2(0, -4), Vector2(w * shield, 3.5)), Color("bfe6ff"))
