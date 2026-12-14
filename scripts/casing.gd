class_name Casing
extends Node3D
## A spent case or shell: arcs out of the port, tumbles, bounces, vanishes.

var velocity := Vector3.ZERO
var kind := "pistol"          # pistol, rifle, shell
var _spin := Vector3.ZERO
var _age := 0.0
var _bounces := 0
var _radius := 0.006

static var _meshes := {}

static func _cylinder(radius: float, height: float, color: Color, metallic: float, rough: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 10
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = rough
	c.material = m
	return c

## [mesh, offset along the case] pairs
static func _parts(k: String) -> Array:
	if not _meshes.has(k):
		var brass := Color(0.85, 0.62, 0.22)
		match k:
			"shell":   # red plastic hull on a brass head
				_meshes[k] = [[_cylinder(0.0078, 0.031, Color(0.5, 0.04, 0.025), 0.0, 0.45), 0.007],
					[_cylinder(0.0085, 0.011, brass, 0.9, 0.3), -0.0135]]
			"rifle":
				_meshes[k] = [[_cylinder(0.0055, 0.021, brass, 0.9, 0.3), 0.0]]
			_:
				_meshes[k] = [[_cylinder(0.0048, 0.019, brass, 0.9, 0.3), 0.0]]
	return _meshes[k]

## from: the ejection port, with +X pointing the way the case is thrown
func setup(from: Transform3D, inherit: Vector3, p_kind: String) -> void:
	kind = p_kind
	for part in _parts(kind):
		var mi := MeshInstance3D.new()
		mi.mesh = part[0]
		mi.rotation.x = -PI / 2.0
		mi.position.z = -part[1]
		add_child(mi)
	global_transform = from.orthonormalized()
	var right := global_basis.x
	var up := global_basis.y
	var back := global_basis.z
	if kind == "shell":
		_radius = 0.0085
		velocity = right * randf_range(0.9, 1.15) + up * randf_range(0.95, 1.25) + back * randf_range(0.25, 0.45) + inherit
		# mostly end over end, like a hull flicked off the bolt
		_spin = Vector3(randf_range(-3, 3), randf_range(-14, -10), randf_range(-3, 3))
	else:
		velocity = right * randf_range(1.2, 1.9) + up * randf_range(0.8, 1.4) + back * randf_range(-0.1, 0.4) + inherit
		_spin = Vector3(randf_range(-18, 18), randf_range(-25, 25), randf_range(-18, 18))

# Tiny brass cylinders obeying the law. The only citizens who do.
func _physics_process(delta: float) -> void:
	_age += delta
	if _age > (10.0 if kind == "shell" else 5.0):
		queue_free()
		return
	if _bounces >= 3:
		return
	velocity.y -= 9.8 * delta
	var next := global_position + velocity * delta
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(global_position, next + velocity.normalized() * _radius, Defs.L_WORLD))
	if hit:
		velocity = velocity.bounce(hit.normal) * 0.35
		_spin *= 0.5
		_bounces += 1
		next = hit.position + hit.normal * _radius
		if _bounces == 1:
			Sfx.play_at("shell_drop" if kind == "shell" else "casing", next, -8.0, randf_range(0.85, 1.2))
		if _bounces >= 3:
			rotation = Vector3(0, rotation.y, 0)
	global_position = next
	rotation += _spin * delta
