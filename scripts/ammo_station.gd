class_name AmmoStation
extends Interactable
## Ammunition chest: pay once to top up the reserves of every gun you carry.

const COST := 500

func build() -> void:
	level.model("ammocrate", Vector3.ZERO, 0.0, self)
	solid(Vector3(1.2, 0.9, 0.62))
	label("AMMO RESUPPLY\n%d" % COST, Vector3(0, 1.75, 0), Color(1.0, 0.85, 0.35))
	level.omni(position + basis.z * 0.8 + Vector3(0, 1.7, 0), Color(1.0, 0.82, 0.45), 0.8, 3.5)

func prompt(player) -> String:
	if player.reserves_full():
		return "Your ammo is full"
	return "Press E to resupply ammo  [%d]" % COST

# Free-ish bullets. The vending machine of freedom.
func use(player) -> void:
	if player.reserves_full():
		Sfx.play("deny")
	elif player.spend(COST):
		player.resupply()
		Sfx.play("mag_in")
