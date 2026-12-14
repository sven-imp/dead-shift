class_name PerkMachine
extends Interactable

var perk := ""

static func make(p: String) -> PerkMachine:
	var m := PerkMachine.new()
	m.perk = p
	return m

func build() -> void:
	var d: Dictionary = Defs.PERKS[perk]
	var m: Node3D = level.model("vending", Vector3.ZERO, 0.0, self)
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src: StandardMaterial3D = mi.mesh.surface_get_material(s)
			if src.resource_name == "white":
				var tinted: StandardMaterial3D = PBR.material(src).duplicate()
				tinted.albedo_color = d.color.darkened(0.45)
				mi.set_surface_override_material(s, tinted)
	solid(Vector3(1.05, 2.1, 0.72))
	label("%s\n%d" % [d.name.to_upper(), d.cost], Vector3(0, 2.45, 0.2), d.color.lightened(0.4))
	level.omni(position + basis.z * 0.9 + Vector3(0, 1.9, 0), d.color, 1.1, 4.0)

func prompt(player) -> String:
	var d: Dictionary = Defs.PERKS[perk]
	if player.perks.has(perk):
		return ""
	if d.power and not game.power:
		return "%s - needs power (generator in the Workshop)" % d.name
	return "Press E for %s: %s  [%d]" % [d.name, d.desc, d.cost]

# Insert points, receive superpowers. The vending machine of dreams.
func use(player) -> void:
	var d: Dictionary = Defs.PERKS[perk]
	if player.perks.has(perk):
		return
	if d.power and not game.power:
		Sfx.play("deny")
		return
	if player.spend(d.cost):
		player.add_perk(perk)
