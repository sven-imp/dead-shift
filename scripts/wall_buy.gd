class_name WallBuy
extends Interactable

var weapon := ""
var cost := 0

static func make(p_weapon: String, p_cost: int) -> WallBuy:
	var w := WallBuy.new()
	w.weapon = p_weapon
	w.cost = p_cost
	return w

func build() -> void:
	level.box(Vector3(0, 1.45, 0), Vector3(1.7, 0.85, 0.04), level.material("concrete", Color(0.95, 0.92, 0.8), 0.9), 0, self)
	var gun: Node3D = level.model(Defs.WEAPONS[weapon].model, Vector3(0, 1.5, 0.12), 90.0, self)
	gun.scale = Vector3.ONE * 1.15
	# hide the first-person arms on the display copy
	for mi in gun.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s).resource_name in ["glove", "sleeve"]:
				var hidden := StandardMaterial3D.new()
				hidden.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				hidden.albedo_color = Color(0, 0, 0, 0)
				mi.set_surface_override_material(s, hidden)
	label("%s\n%d" % [Defs.WEAPONS[weapon].name, cost], Vector3(0, 2.15, 0.05), Color(0.95, 0.95, 0.85))
	level.omni(position + basis.z * 0.9 + Vector3(0, 2.2, 0), Color(0.8, 0.9, 1.0), 0.8, 3.5)

func prompt(player) -> String:
	var d: Dictionary = Defs.WEAPONS[weapon]
	if player.has_weapon(weapon):
		return "Press E to buy %s ammo  [%d]" % [d.name, cost / 2]
	return "Press E to buy the %s  [%d]" % [d.name, cost]

func use(player) -> void:
	if player.has_weapon(weapon):
		if player.ammo_full(weapon):
			Sfx.play("deny")
		elif player.spend(cost / 2):
			player.refill(weapon)
	elif player.spend(cost):
		player.give_weapon(weapon)
