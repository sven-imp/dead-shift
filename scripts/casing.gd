class_name Casing
extends Node3D
## A spent brass case: arcs out of the port, bounces, tinkles, vanishes.

var velocity := Vector3.ZERO
var _spin := Vector3.ZERO
var _age := 0.0
var _bounces := 0
var _radius := 0.006

static var _meshes := {}

static func _mesh(small: bool) -> Mesh:
	if not _meshes.has(small):
		var c := CylinderMesh.new()
		c.top_radius = 0.0048 if small else 0.0055
		c.bottom_radius = c.top_radius
		c.height = 0.019 if small else 0.021
		c.radial_segments = 8
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.85, 0.62, 0.22)
		m.metallic = 0.9
		m.roughness = 0.3
		c.material = m
		_meshes[small] = c
	return _meshes[small]

## from: the ejection port, with +X pointing the way the case is thrown
func setup(from: Transform3D, inherit: Vector3, small: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _mesh(small)
	mi.rotation.x = PI / 2.0
	add_child(mi)
	global_transform = from.orthonormalized()
	var right := global_basis.x
	var up := global_basis.y
	velocity = right * randf_range(1.2, 1.9) + up * randf_range(0.8, 1.4) + global_basis.z * randf_range(-0.1, 0.4) + inherit
	_spin = Vector3(randf_range(-18, 18), randf_range(-25, 25), randf_range(-18, 18))

func _physics_process(delta: float) -> void:
	_age += delta
	if _age > 5.0:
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
			Sfx.play_at("casing", next, -8.0, randf_range(0.85, 1.2))
		if _bounces >= 3:
			rotation = Vector3(0, rotation.y, 0)
	global_position = next
	rotation += _spin * delta
