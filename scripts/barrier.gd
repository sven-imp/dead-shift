class_name Barrier
extends Interactable
## A boarded window. The infected tear boards off; hold E to nail them back.

const MAX_BOARDS := 6

var zone := ""
var inward := Vector3.FORWARD
var center := Vector3.ZERO
var boards: Array = []
var count := MAX_BOARDS
var _cool := 0.0

# A flimsy pile of boards between you and certain doom. Please do not look at the nails.
func setup(p_game, p_level, p_center: Vector3, p_inward: Vector3, p_zone: String) -> void:
	game = p_game
	level = p_level
	center = p_center
	inward = p_inward
	zone = p_zone
	hold = true
	reach = 2.2
	position = p_center
	var rng := RandomNumberGenerator.new()
	rng.seed = int(p_center.x * 31 + p_center.z * 7)
	var mat = level.material("wood", Color(0.95, 0.85, 0.7), 1.2)
	var along := Vector3(-inward.z, 0, inward.x).abs()
	for i in MAX_BOARDS:
		var size := along * 2.35 + Vector3(0, 0.19, 0) + inward.abs() * 0.07
		var b: Node3D = level.box(inward * (0.52 + 0.012 * i) + Vector3(0, 0.98 + i * 0.255, 0), size, mat, 0, self)
		b.basis = Basis(inward.normalized(), deg_to_rad(rng.randf_range(-9, 9)))
		boards.append(b)

func spawn_point() -> Vector3:
	var along := Vector3(-inward.z, 0, inward.x)
	return center - inward * 5.0 + along * randf_range(-2.0, 2.0)

func outside_point() -> Vector3:
	return center - inward * 0.95 + Vector3(-inward.z, 0, inward.x) * randf_range(-0.45, 0.45)

func inside_point() -> Vector3:
	return center + inward * 1.15

func focus_point() -> Vector3:
	return center + inward * 0.6

func tear() -> void:
	if count <= 0:
		return
	count -= 1
	var b: Node3D = boards[count]
	Sfx.play_at("board_break", center + Vector3(0, 1.5, 0))
	b.visible = false

func _process(delta: float) -> void:
	_cool = maxf(0.0, _cool - delta)

func prompt(_player) -> String:
	return "Hold E to board up the window" if count < MAX_BOARDS else ""

func use(player) -> void:
	if _cool > 0 or count >= MAX_BOARDS:
		return
	_cool = 0.55
	boards[count].visible = true
	count += 1
	Sfx.play_at("board_fix", center + Vector3(0, 1.5, 0))
	if game.repair_budget > 0:
		game.repair_budget -= 10
		player.earn(10)
