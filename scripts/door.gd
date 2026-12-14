class_name Door
extends Interactable

var cost := 0
var what := ""
var zone_a := ""
var zone_b := ""
var opened := false
var cells: Rect2i
var _body: Node3D

func setup(p_game, p_level, r: Rect2i, p_cost: int, p_what: String, a: String, b: String) -> void:
	game = p_game
	level = p_level
	cells = r
	cost = p_cost
	what = p_what
	zone_a = a
	zone_b = b
	reach = 3.2
	position = Vector3(r.position.x + r.size.x / 2.0, 0, r.position.y + r.size.y / 2.0)
	var size := Vector3(r.size.x, 3.2, 0.5) if r.size.x > r.size.y else Vector3(0.5, 3.2, r.size.y)
	_body = level.box(Vector3(0, 1.6, 0), size, level.material("metal", Color.WHITE, 0.5), Defs.L_WORLD, self)
	var lintel := Vector3(r.size.x, 1.3, 1.0) if r.size.x > r.size.y else Vector3(1.0, 1.3, r.size.y)
	level.box(Vector3(0, 3.85, 0), lintel, level.material("brick", Color(0.92, 0.86, 0.82), 0.45), Defs.L_WORLD, self)
	var along_x := r.size.x > r.size.y
	for s in [-1.0, 1.0]:
		var l := Label3D.new()
		l.text = "CLEAR  %d" % cost
		l.font_size = 80
		l.pixel_size = 0.005
		l.modulate = Color(1.0, 0.82, 0.25)
		l.outline_size = 12
		_body.add_child(l)
		l.position = Vector3(0, 0.2, 0.27 * s) if along_x else Vector3(0.27 * s, 0.2, 0)
		l.rotation_degrees.y = (0.0 if s > 0 else 180.0) if along_x else 90.0 * s

func focus_point() -> Vector3:
	return global_position

func prompt(_player) -> String:
	return "" if opened else "Press E to clear the %s  [%d]" % [what, cost]

# Pay for a door. Capitalism survived the apocalypse. Unfortunately.
func use(player) -> void:
	if opened or not player.spend(cost):
		return
	open()

func open() -> void:
	opened = true
	remove_from_group("interact")
	level.set_solid(cells.position.x, cells.position.y, cells.end.x, cells.end.y, false)
	Sfx.play_at("door", global_position, 4.0)
	for c in _body.get_children():
		if c is CollisionShape3D:
			c.set_deferred("disabled", true)
	var tw := create_tween()
	tw.tween_property(_body, "position:y", 4.8, 1.4).set_trans(Tween.TRANS_SINE)
	tw.tween_callback(_body.queue_free)
