class_name Pickup
extends Node3D
## Floating power-up dropped by the infected.

const KINDS := {
	"ammo": ["MAX AMMO", Color(0.4, 1.0, 0.4)],
	"instakill": ["INSTANT KILL", Color(1.0, 0.25, 0.2)],
	"double": ["DOUBLE POINTS", Color(1.0, 0.85, 0.2)],
	"nuke": ["PURGE", Color(0.5, 0.8, 1.0)],
}
var game
var kind := ""
var _t := 0.0
var _core: MeshInstance3D

func setup(p_game, p_kind: String, pos: Vector3) -> void:
	game = p_game
	kind = p_kind
	position = pos + Vector3(0, 0.9, 0)

func _ready() -> void:
	add_to_group("pickups")
	var color: Color = KINDS[kind][1]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.6
	var prism := BoxMesh.new()
	prism.size = Vector3.ONE * 0.3
	prism.material = mat
	_core = MeshInstance3D.new()
	_core.mesh = prism
	add_child(_core)
	var l := Label3D.new()
	l.text = KINDS[kind][0]
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 48
	l.pixel_size = 0.004
	l.modulate = color
	l.position.y = 0.45
	add_child(l)
	var light := OmniLight3D.new()
	light.light_color = color
	light.omni_range = 3.5
	light.light_energy = 1.5
	add_child(light)

# Spins and bobs. Pickups have nothing else to do and no health insurance.
func _process(delta: float) -> void:
	_t += delta
	_core.rotation = Vector3(_t * 1.3, _t * 2.1, 0.6)
	visible = _t < 20.0 or fmod(_t, 0.3) < 0.2
	var d: Vector3 = game.player.global_position + Vector3(0, 0.9, 0) - global_position
	if d.length() < 1.2:
		game.collect(kind)
		queue_free()
	elif _t > 28.0:
		queue_free()
