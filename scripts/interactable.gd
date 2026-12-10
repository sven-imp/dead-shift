class_name Interactable
extends Node3D
## Anything the player can press E on. Local +Z is the front.

var game
var level
var reach := 2.4
var hold := false   # true = keeps firing while E is held

func _ready() -> void:
	add_to_group("interact")

func build() -> void:
	pass

func prompt(_player) -> String:
	return ""

func use(_player) -> void:
	pass

func focus_point() -> Vector3:
	return global_position + global_transform.basis.z * 0.6

func solid(size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Defs.L_WORLD
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position.y = size.y / 2
	body.add_child(cs)
	add_child(body)

func label(text: String, pos: Vector3, color: Color, size := 48) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.004
	l.modulate = color
	l.outline_size = 8
	add_child(l)
	l.position = pos
	return l
