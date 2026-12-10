class_name PowerSwitch
extends Interactable

var _anim: AnimationPlayer

func build() -> void:
	var m: Node3D = level.model("generator", Vector3.ZERO, 0.0, self)
	_anim = m.find_children("*", "AnimationPlayer", true, false)[0]
	_anim.play("off")
	solid(Vector3(2.0, 1.3, 1.0))
	reach = 2.8

func prompt(_player) -> String:
	return "" if game.power else "Press E to start the generator"

func use(_player) -> void:
	if game.power:
		return
	game.power = true
	_anim.play("on")
	level.power_on()
	Sfx.play("power")
	game.hud.banner("POWER RESTORED", Color(0.5, 1.0, 0.6))
