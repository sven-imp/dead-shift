class_name Medkit
extends Node3D
## A first aid case on a stand. Walk up to it hurt to take it; the stand is restocked later.

const HEAL := 50.0
const RESTOCK := 45.0

var game
var level
var _case: Node3D
var _label: Label3D
var _wait := 0.0

func build() -> void:
	add_to_group("medkits")
	level.box(Vector3(0, 0.3, 0), Vector3(0.6, 0.6, 0.42), level.material("concrete", Color(0.6, 0.62, 0.6), 0.9), 0, self)
	_case = level.model("medkit", Vector3(0, 0.6, 0), 0.0, self)
	_label = Label3D.new()
	_label.text = "MEDKIT"
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 40
	_label.pixel_size = 0.004
	_label.modulate = Color(0.55, 1.0, 0.65)
	_label.position.y = 1.15
	add_child(_label)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 1.3, 0)
	light.light_color = Color(0.4, 1.0, 0.55)
	light.light_energy = 0.7
	light.omni_range = 2.5
	add_child(light)

func stocked() -> bool:
	return _wait <= 0.0

# Heals you. Does not heal your pride.
func _process(delta: float) -> void:
	if _wait > 0.0:
		_wait -= delta
		if _wait <= 0.0:
			_case.visible = true
			_label.visible = true
		return
	var p = game.player
	if p.down or p.health >= p.max_health:
		return
	var d: Vector3 = p.global_position - global_position
	if Vector2(d.x, d.z).length() < 1.1 and absf(d.y) < 1.0:
		p.heal(HEAL)
		Sfx.play("powerup", -4.0, 1.3)
		_case.visible = false
		_label.visible = false
		_wait = RESTOCK
