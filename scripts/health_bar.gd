class_name HealthBar
extends Control
## Lower left read-out: health as a number and a bar, red when it is running out.

const SIZE := Vector2(330, 46)
const WIDE := 190.0

var health := 100.0
var max_health := 100.0
var _t := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func show_health(p_health: float, p_max: float, delta: float) -> void:
	health = p_health
	max_health = p_max
	_t += delta
	queue_redraw()

func low() -> bool:
	return health <= max_health * 0.35

func _draw() -> void:
	var color := Color(1.0, 0.78, 0.28)
	if low():
		color = Color(1.0, 0.22, 0.16).lerp(Color(1.0, 0.6, 0.5), 0.5 + 0.5 * sin(_t * 9.0))
	var back := Color(0, 0, 0, 0.45)
	draw_rect(Rect2(Vector2.ZERO, SIZE), back)
	# medical cross
	draw_rect(Rect2(12, 18, 22, 8), color)
	draw_rect(Rect2(19, 11, 8, 22), color)
	var font := get_theme_default_font()
	draw_string(font, Vector2(44, 35), str(ceili(maxf(0.0, health))), HORIZONTAL_ALIGNMENT_LEFT, -1, 34, color)
	var bar := Rect2(122, 15, WIDE, 16)
	draw_rect(bar, Color(color, 0.18))
	draw_rect(Rect2(bar.position, Vector2(WIDE * clampf(health / max_health, 0.0, 1.0), bar.size.y)), color)
	# a notch every 25 points, so the vest's longer bar reads as more health
	for i in range(1, int(max_health / 25.0)):
		var x := bar.position.x + WIDE * i * 25.0 / max_health
		draw_rect(Rect2(x - 1, bar.position.y, 2, bar.size.y), back)
