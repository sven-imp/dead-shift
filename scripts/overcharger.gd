class_name Overcharger
extends Interactable

const COST := 5000

func build() -> void:
	level.model("overcharger", Vector3.ZERO, 0.0, self)
	solid(Vector3(1.6, 1.0, 0.9))
	label("OVERCHARGER\n%d" % COST, Vector3(0, 2.35, 0), Color(0.5, 0.9, 1.0))
	level.omni(position + basis.z * 0.8 + Vector3(0, 1.8, 0), Color(0.2, 0.7, 1.0), 1.0, 4.0)

func prompt(player) -> String:
	if not game.power:
		return "Overcharger - needs power (generator in the Workshop)"
	var w = player.current()
	if w == null or w.upgraded:
		return "This weapon is already overcharged"
	return "Press E to overcharge the %s  [%d]" % [Defs.WEAPONS[w.id].name, COST]

func use(player) -> void:
	var w = player.current()
	if not game.power or w == null or w.upgraded:
		Sfx.play("deny")
		return
	if player.spend(COST):
		player.upgrade_current()
		Sfx.play("power", -4.0, 1.8)
