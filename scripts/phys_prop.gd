class_name PhysProp
extends RigidBody3D
## Junk the mag-tether can grab and hurl. Sawblades slice, barrels explode.

var game
var kind := ""
var home := Vector3.ZERO
var held := false
var thrown := 0.0
var exploded := false
var _hit := {}
var _prev := Vector3.ZERO

func setup(p_game, p_kind: String, pos: Vector3) -> void:
	game = p_game
	kind = p_kind
	home = pos
	position = pos
	_prev = pos
	add_to_group("props")
	collision_layer = Defs.L_PROP
	collision_mask = Defs.L_WORLD | Defs.L_PROP | Defs.L_PLAYER | Defs.L_ZOMBIE
	continuous_cd = true
	var cs := CollisionShape3D.new()
	match kind:
		"barrel":
			var s := CylinderShape3D.new()
			s.radius = 0.38
			s.height = 1.15
			cs.shape = s
			mass = 25
		"sawblade":
			var s := CylinderShape3D.new()
			s.radius = 0.4
			s.height = 0.08
			cs.shape = s
			mass = 8
		"crate":
			var s := BoxShape3D.new()
			s.size = Vector3.ONE * 0.84
			cs.shape = s
			mass = 15
		_:
			var s := BoxShape3D.new()
			s.size = Vector3(0.55, 0.24, 0.27)
			cs.shape = s
			mass = 12
	add_child(cs)
	add_child(PBR.spawn(kind))

func half_height() -> float:
	return {"barrel": 0.58, "crate": 0.43, "block": 0.14, "sawblade": 0.06}[kind]

func bulk() -> float:
	return {"barrel": 1.0, "crate": 0.8, "block": 0.15, "sawblade": 0.0}[kind]

# Picks up a crate with your mind. Bring a friend, or the Mag-Tether.
func grab() -> void:
	held = true
	thrown = 0.0
	sleeping = false
	gravity_scale = 0.0
	collision_mask = Defs.L_WORLD | Defs.L_PROP
	# carry barrels and crates upright
	if kind != "sawblade":
		rotation = Vector3(0, rotation.y, 0)

func release() -> void:
	held = false
	gravity_scale = 1.0
	collision_mask = Defs.L_WORLD | Defs.L_PROP | Defs.L_PLAYER | Defs.L_ZOMBIE

func launch(velocity: Vector3) -> void:
	held = false
	gravity_scale = 0.35
	thrown = 1.6
	_hit.clear()
	_prev = global_position
	sleeping = false
	collision_mask = Defs.L_WORLD | Defs.L_PROP
	linear_velocity = velocity
	angular_velocity = Vector3(0, 28, 0) if kind == "sawblade" else Vector3(randf(), randf(), randf()) * 8.0
	if kind == "sawblade":
		rotation = Vector3(0, rotation.y, 0)

func _physics_process(delta: float) -> void:
	if global_position.y < -4 or absf(global_position.x) > 40 or absf(global_position.z) > 40:
		_respawn()
		return
	if thrown > 0:
		thrown -= delta
		var speed := linear_velocity.length()
		var now := global_position
		if speed > 6.0:
			for z in get_tree().get_nodes_in_group("zombies"):
				if z.dead or _hit.has(z):
					continue
				var chest: Vector3 = z.global_position + Vector3(0, z.center_height(), 0)
				var near := Geometry3D.get_closest_point_to_segment(chest, _prev, now)
				var d := chest - near
				if Vector2(d.x, d.z).length() < 0.8 and absf(d.y) < 1.1:
					_hit[z] = true
					if kind == "barrel":
						explode()
						return
					var dmg := 100000.0 if kind == "sawblade" else maxf(600.0, Defs.zombie_health(game.round_num) * 0.8)
					if z.kind == "brute":
						dmg = z.max_health * (0.34 if kind == "sawblade" else 0.2)
					z.damage(dmg, "saw" if kind == "sawblade" else "tether", false, linear_velocity.normalized())
					Sfx.play_at("clank", now)
					if kind != "sawblade":
						linear_velocity *= 0.65
		_prev = now
		# barrels also burst on hitting a wall
		if kind == "barrel" and thrown < 1.5 and speed < 11.0:
			explode()
			return
		if thrown <= 0 or speed < 5.0:
			thrown = 0.0
			release()

func hit_by_bullet(direction: Vector3) -> void:
	if kind == "barrel":
		explode()
	else:
		apply_central_impulse(direction * 12.0)

func explode() -> void:
	if exploded:
		return
	exploded = true
	game.explosion(global_position, 5.0, maxf(1500.0, Defs.zombie_health(game.round_num) * 1.5))
	game.fire(Vector3(global_position.x, 0.05, global_position.z))
	visible = false
	collision_layer = 0
	collision_mask = 0
	freeze = true
	thrown = 0.0
	get_tree().create_timer(40.0, false).timeout.connect(_respawn)

func _respawn() -> void:
	exploded = false
	held = false
	thrown = 0.0
	freeze = false
	visible = true
	gravity_scale = 1.0
	collision_layer = Defs.L_PROP
	collision_mask = Defs.L_WORLD | Defs.L_PROP | Defs.L_PLAYER | Defs.L_ZOMBIE
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, Transform3D(Basis(), home + Vector3(0, 0.3, 0)))
	global_position = home + Vector3(0, 0.3, 0)
	_prev = global_position
