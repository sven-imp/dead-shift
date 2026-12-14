class_name Fire
extends Node3D
## A patch of flames left by an exploding barrel. Burns the infected (and you) for a while.

const LIFE := 9.0
const RADIUS := 1.9

var game
var _age := 0.0
var _light: OmniLight3D
var _tick := 0.0

## Looping flames and smoke; also used on burning infected.
static func flames(parent: Node3D, scale := 1.0) -> Node3D:
	var root := Node3D.new()
	parent.add_child(root)
	var tex: Texture2D = load("res://textures/soft.png")
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var fire := _emitter(mat, 36, 0.9, 0.55 * scale, scale, [Color(1.0, 0.75, 0.25, 0.5), Color(1.0, 0.32, 0.05, 0.4), Color(0.5, 0.05, 0.0, 0.0)])
	root.add_child(fire)
	var smoke_mat: StandardMaterial3D = mat.duplicate()
	smoke_mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	var smoke := _emitter(smoke_mat, 12, 2.0, 0.8 * scale, scale, [Color(0.15, 0.14, 0.13, 0.0), Color(0.12, 0.12, 0.12, 0.45), Color(0.1, 0.1, 0.1, 0.0)])
	smoke.position.y = 0.5 * scale
	root.add_child(smoke)
	return root

static func _emitter(mat: Material, amount: int, life: float, size: float, scale: float, colors: Array) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size
	quad.material = mat
	p.mesh = quad
	p.amount = amount
	p.lifetime = life
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.35 * scale
	p.direction = Vector3.UP
	p.spread = 14.0
	p.initial_velocity_min = 0.6 * scale
	p.initial_velocity_max = 1.6 * scale
	p.gravity = Vector3(0, 0.4, 0)
	var curve := Curve.new()
	curve.max_value = 2.0
	curve.add_point(Vector2(0, 1.0))
	curve.add_point(Vector2(1, 0.2))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.4, 1.0])
	ramp.colors = PackedColorArray(colors)
	p.color_ramp = ramp
	return p

# Sets something on fire. It was already having a bad day.
func start(p_game, pos: Vector3) -> void:
	game = p_game
	position = pos
	for i in 5:
		var flame := flames(self, 1.5)
		flame.position = Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * (RADIUS * 0.6)
	_light = OmniLight3D.new()
	_light.light_color = Color(1.0, 0.5, 0.15)
	_light.omni_range = 7.0
	_light.position.y = 0.8
	add_child(_light)
	add_to_group("fires")

func _process(delta: float) -> void:
	_age += delta
	var fade := clampf((LIFE - _age) / 2.0, 0.0, 1.0)
	_light.light_energy = (2.0 + randf() * 1.2) * fade
	if _age >= LIFE:
		queue_free()
		return
	_tick -= delta
	if _tick > 0.0 or not game.running:
		return
	_tick = 0.25
	for z in game.alive():
		var d: Vector3 = z.global_position - global_position
		if Vector2(d.x, d.z).length() < RADIUS:
			z.ignite()
	var d: Vector3 = game.player.global_position - global_position
	if Vector2(d.x, d.z).length() < RADIUS * 0.8 and d.y < 1.0:
		game.player.hurt(7.0, global_position)
