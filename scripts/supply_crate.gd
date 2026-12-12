class_name SupplyCrate
extends Interactable
## Resistance salvage crate: pay, wait, get a random weapon.

const COST := 950
var state := "closed"   # closed, rolling, ready
var offer := ""
var _anim: AnimationPlayer
var _display: Node3D
var _label: Label3D
var _t := 0.0
var _next := 0.0

func build() -> void:
	var m: Node3D = level.model("supplycrate", Vector3.ZERO, 0.0, self)
	_anim = m.find_children("*", "AnimationPlayer", true, false)[0]
	_anim.play("closed")
	solid(Vector3(1.7, 0.85, 0.75))
	_label = label("SALVAGE CRATE\n%d" % COST, Vector3(0, 2.0, 0), Color(0.45, 0.9, 1.0))
	level.omni(position + Vector3(0, 1.6, 0.8), Color(0.3, 0.8, 1.0), 1.0, 4.5)

func prompt(player) -> String:
	if state == "closed":
		return "Press E to open the salvage crate  [%d]" % COST
	if state == "ready":
		return "Press E to take the %s" % Defs.WEAPONS[offer].name
	return ""

func use(player) -> void:
	if state == "closed" and player.spend(COST):
		state = "rolling"
		_t = 0.0
		_next = 0.0
		_anim.play("open")
		Sfx.play_at("crate", global_position + Vector3(0, 1, 0), 3.0)
	elif state == "ready":
		player.give_weapon(offer)
		_close()

func _show(w: String) -> void:
	if _display:
		_display.queue_free()
	_display = level.model(Defs.WEAPONS[w].model, Vector3(0, 1.1, 0), 90.0, self)
	for mi in _display.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_material(s).resource_name in ["glove", "sleeve"]:
				var hidden := StandardMaterial3D.new()
				hidden.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				hidden.albedo_color = Color(0, 0, 0, 0)
				mi.set_surface_override_material(s, hidden)
	_label.text = Defs.WEAPONS[w].name

func _close() -> void:
	state = "closed"
	if _display:
		_display.queue_free()
		_display = null
	_label.text = "SALVAGE CRATE\n%d" % COST
	_anim.play("close")

func _process(delta: float) -> void:
	if state == "closed":
		return
	_t += delta
	if _display:
		_display.position.y = minf(1.35, 0.8 + _t * 0.3)
	if state == "rolling":
		_next -= delta
		if _next <= 0:
			_next = 0.08 + _t * 0.07
			_show(Defs.WEAPONS.keys().pick_random())
		if _t > 2.6:
			var pool := []
			for e in [["shotgun", 35], ["smg", 40], ["hk433", 30], ["ssg", 20], ["arc", 22], ["pistol", 8]]:
				if not game.player.has_weapon(e[0]):
					for i in e[1]:
						pool.append(e[0])
			offer = pool.pick_random() if pool else "arc"
			_show(offer)
			state = "ready"
			_t = 0.0
	elif _t > 9.0:
		_close()
