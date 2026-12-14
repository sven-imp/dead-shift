class_name Grenade
extends RigidBody3D
## Frag grenade, thrown with G. Bounces around, beeps faster as the fuse burns, then goes off.

const FUSE := 3.0
const RADIUS := 7.0
const DAMAGE := 400.0

var game
var _t := FUSE
var _beep := 0.0
var _lamp: OmniLight3D
var _glow: MeshInstance3D
var _glow_mat: StandardMaterial3D

func setup(p_game, from: Vector3, velocity_: Vector3) -> void:
	game = p_game
	position = from
	linear_velocity = velocity_
	angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))
	collision_layer = 0
	collision_mask = Defs.L_WORLD | Defs.L_PROP
	continuous_cd = true
	mass = 0.6
	var mat := PhysicsMaterial.new()
	mat.bounce = 0.35
	mat.friction = 0.8
	physics_material_override = mat
	var cs := CollisionShape3D.new()
	var shape := SphereShape3D.new()
	shape.radius = 0.055
	cs.shape = shape
	add_child(cs)
	# olive egg body, dark spoon lever and a pin ring, like the one in Half-Life 2
	var olive := StandardMaterial3D.new()
	olive.albedo_color = Color(0.22, 0.27, 0.13)
	olive.roughness = 0.6
	olive.metallic = 0.3
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.45, 0.45, 0.42)
	steel.metallic = 0.8
	steel.roughness = 0.35
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.042
	cap.height = 0.115
	cap.material = olive
	body.mesh = cap
	add_child(body)
	var top := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.016
	cyl.bottom_radius = 0.02
	cyl.height = 0.03
	cyl.material = steel
	top.mesh = cyl
	top.position.y = 0.068
	add_child(top)
	var lever := MeshInstance3D.new()
	var lb := BoxMesh.new()
	lb.size = Vector3(0.014, 0.07, 0.008)
	lb.material = steel
	lever.mesh = lb
	lever.position = Vector3(0.036, 0.04, 0)
	lever.rotation_degrees.z = -6
	add_child(lever)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.012
	tm.outer_radius = 0.02
	tm.material = steel
	ring.mesh = tm
	ring.position = Vector3(0.0, 0.088, 0)
	ring.rotation_degrees.x = 90
	add_child(ring)
	for i in 2:
		var band := MeshInstance3D.new()
		var bm := CylinderMesh.new()
		bm.top_radius = 0.0435
		bm.bottom_radius = 0.0435
		bm.height = 0.006
		bm.material = steel
		band.mesh = bm
		band.position.y = -0.016 + i * 0.032
		add_child(band)
	_glow = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.012
	sm.height = 0.024
	_glow_mat = StandardMaterial3D.new()
	_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow_mat.albedo_color = Color(1.0, 0.1, 0.05)
	sm.material = _glow_mat
	_glow.mesh = sm
	_glow.position = Vector3(0, 0.0, 0.043)
	_glow.visible = false
	add_child(_glow)
	_lamp = OmniLight3D.new()
	_lamp.light_color = Color(1.0, 0.15, 0.05)
	_lamp.omni_range = 3.0
	_lamp.light_energy = 0.0
	add_child(_lamp)
	add_to_group("grenades")

# Counts down from 3 and beeps faster to remind you that you made a decision.
func _physics_process(delta: float) -> void:
	_t -= delta
	_beep -= delta
	if _beep <= 0.0:
		var rate := clampf(_t / FUSE, 0.0, 1.0)
		_beep = lerpf(0.12, 0.6, rate)
		Sfx.play_at("empty", global_position, -2.0, lerpf(2.6, 1.8, rate))
		_glow.visible = true
		_lamp.light_energy = 1.6
		get_tree().create_timer(0.07, false).timeout.connect(func():
			if is_instance_valid(_glow):
				_glow.visible = false
				_lamp.light_energy = 0.0)
	if _t <= 0.0:
		detonate()

# The part everyone has been waiting for. Contents may shatter on arrival.
func detonate() -> void:
	if not is_inside_tree():
		return
	set_physics_process(false)
	game.explosion(global_position, RADIUS, DAMAGE, true)
	queue_free()
