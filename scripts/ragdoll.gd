class_name Ragdoll
## Builds a jointed physics body (Jolt) on a dead infected's skeleton.

# bone: [length, radius, mass, swing degrees, twist degrees]
const BONES := {
	"hips": [0.16, 0.13, 12.0, 0.0, 0.0],
	"spine": [0.22, 0.13, 10.0, 25.0, 20.0],
	"chest": [0.24, 0.16, 15.0, 20.0, 15.0],
	"head": [0.24, 0.11, 5.0, 40.0, 30.0],
	"upperarm": [0.30, 0.055, 3.0, 85.0, 40.0],
	"forearm": [0.36, 0.045, 2.5, 65.0, 10.0],
	"thigh": [0.43, 0.08, 8.0, 55.0, 15.0],
	"shin": [0.46, 0.06, 5.0, 55.0, 8.0],
}

var simulator: PhysicalBoneSimulator3D
var bodies: Array = []

# Turns a zombie into a bag of bones with opinions about gravity.
func start(_owner: Node, model: Node3D, velocity: Vector3, hit_bone: String, cut := false) -> void:
	var skeleton: Skeleton3D = model.find_children("*", "Skeleton3D", true, false)[0]
	if skeleton.find_bone("head") < 0:
		_start_mite(skeleton, velocity)
		return
	var size := 1.2 if skeleton.get_bone_global_rest(skeleton.find_bone("head")).origin.y > 1.75 else 1.0
	simulator = PhysicalBoneSimulator3D.new()
	skeleton.add_child(simulator)
	var struck: PhysicalBone3D
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i)
		var key := bone.split(".")[0].split("_")[0]
		if not BONES.has(key):
			continue
		var d: Array = BONES[key]
		var length: float = d[0] * size
		var pb := PhysicalBone3D.new()
		pb.name = "pb_" + bone.replace(".", "_")
		pb.bone_name = bone
		pb.collision_layer = Defs.L_RAGDOLL
		pb.collision_mask = Defs.L_WORLD | Defs.L_PROP
		pb.mass = d[2] * size
		pb.friction = 0.9
		pb.linear_damp = 0.15
		pb.angular_damp = 2.0
		var shape := CapsuleShape3D.new()
		shape.radius = d[1] * size
		shape.height = maxf(length, shape.radius * 2.0 + 0.01)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		pb.add_child(cs)
		# bones run along their local +Y; the joint sits at the bone's head
		pb.body_offset = Transform3D(Basis(), Vector3(0, length / 2.0, 0))
		if cut and key == "spine":   # sliced through the middle: the upper half is simply not attached
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_NONE
		elif d[3] > 0.0:
			pb.joint_offset = Transform3D(Basis(Vector3(0, 0, 1), PI / 2.0), Vector3(0, -length / 2.0, 0))
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
			pb.set("joint_constraints/swing_span", d[3])
			pb.set("joint_constraints/twist_span", d[4])
		simulator.add_child(pb)
		pb.add_to_group("ragdoll_bones")
		bodies.append(pb)
		if bone == hit_bone:
			struck = pb
	simulator.physical_bones_start_simulation()
	for pb in bodies:
		pb.linear_velocity = velocity
	if struck:
		struck.linear_velocity = velocity * 2.2

## The parasite: a round body with six loosely jointed legs.
func _start_mite(skeleton: Skeleton3D, velocity: Vector3) -> void:
	simulator = PhysicalBoneSimulator3D.new()
	skeleton.add_child(simulator)
	for i in skeleton.get_bone_count():
		var bone := skeleton.get_bone_name(i)
		if bone != "body" and not bone.begins_with("leg"):
			continue
		var rest := skeleton.get_bone_global_rest(i)
		var shape: Shape3D
		var offset := Transform3D()
		var pb := PhysicalBone3D.new()
		pb.name = "pb_" + bone
		pb.bone_name = bone
		if bone == "body":
			var ball := SphereShape3D.new()
			ball.radius = 0.12
			shape = ball
			pb.mass = 3.0
		else:
			# the capsule runs from the hip out to the foot (bone space)
			var side := 1.0 if rest.origin.x > 0.0 else -1.0
			var foot := Vector3(side * 0.37, 0.0, rest.origin.z * 2.1)
			var along := rest.basis.inverse() * (foot - rest.origin)
			var length := along.length()
			var capsule := CapsuleShape3D.new()
			capsule.radius = 0.028
			capsule.height = length
			shape = capsule
			var turn := Basis(Quaternion(Vector3.UP, along.normalized()))
			offset = Transform3D(turn, along * 0.5)
			pb.mass = 0.35
		pb.collision_layer = Defs.L_RAGDOLL
		pb.collision_mask = Defs.L_WORLD | Defs.L_PROP
		pb.friction = 0.9
		pb.angular_damp = 1.5
		var cs := CollisionShape3D.new()
		cs.shape = shape
		pb.add_child(cs)
		pb.body_offset = offset
		if bone != "body":
			var half: float = (shape as CapsuleShape3D).height / 2.0
			pb.joint_offset = Transform3D(Basis(Vector3(0, 0, 1), PI / 2.0), Vector3(0, -half, 0))
			pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
			pb.set("joint_constraints/swing_span", 55.0)
			pb.set("joint_constraints/twist_span", 20.0)
		simulator.add_child(pb)
		pb.add_to_group("ragdoll_bones")
		bodies.append(pb)
	simulator.physical_bones_start_simulation()
	for pb in bodies:
		pb.linear_velocity = velocity
		pb.angular_velocity = Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9))
