class_name Water
extends MeshInstance3D
## A rippling water surface. Anything wading through it leaves rings.

const MAX_RINGS := 12

var game
var area := Vector2.ONE       # width and depth in metres
var _mat: ShaderMaterial
var _rings := PackedVector4Array()
var _next := 0
var _tick := 0.0
var _clock := 0.0
var _ragged := 0.0

func setup(p_game, p_area: Vector2, ragged: float, depth_color: Color) -> void:
	game = p_game
	area = p_area
	_ragged = ragged
	var plane := PlaneMesh.new()
	plane.size = p_area
	mesh = plane
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/water.gdshader")
	_mat.set_shader_parameter("noise_tex", load("res://textures/noise.png"))
	_mat.set_shader_parameter("area", p_area)
	_mat.set_shader_parameter("ragged", ragged)
	_mat.set_shader_parameter("deep", depth_color)
	_rings.resize(MAX_RINGS)
	_rings.fill(Vector4(0, 0, -100, 0))
	_mat.set_shader_parameter("rings", _rings)
	material_override = _mat

func contains(p: Vector3) -> bool:
	var d := p - global_position
	return absf(d.x) < area.x * 0.45 and absf(d.z) < area.y * 0.45 and d.y < 0.4

## Is there visible water at this spot? Puddles have ragged, inset edges.
func surface_at(p: Vector3) -> bool:
	var d := p - global_position
	var inset := 0.7 if _ragged > 0.0 else 0.0
	return absf(d.x) < area.x * 0.5 - inset and absf(d.z) < area.y * 0.5 - inset

func closest(p: Vector3) -> Vector3:
	var half := area * 0.4
	return Vector3(clampf(p.x, global_position.x - half.x, global_position.x + half.x), global_position.y,
		clampf(p.z, global_position.z - half.y, global_position.z + half.y))

func ring(p: Vector3, strength: float) -> void:
	_rings[_next] = Vector4(p.x, p.z, _clock, strength)
	_next = (_next + 1) % MAX_RINGS
	_mat.set_shader_parameter("rings", _rings)

func _process(delta: float) -> void:
	_clock += delta
	_mat.set_shader_parameter("clock", _clock)
	_tick -= delta
	if _tick > 0:
		return
	_tick = 0.28
	var player = game.player
	if player and contains(player.global_position) and Vector2(player.velocity.x, player.velocity.z).length() > 1.0:
		ring(player.global_position, 1.0)
		Sfx.play("splash", -9.0, randf_range(0.85, 1.2))
	var count := 0
	for z in get_tree().get_nodes_in_group("zombies"):
		if count < 3 and contains(z.global_position):
			ring(z.global_position, 0.6)
			count += 1
