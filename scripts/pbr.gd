class_name PBR
## Dresses the Blender models: each Blender material name becomes either a PBR
## material (normal + roughness detail) or one of the custom shaders.

# name -> [detail map set, normal strength]
const SURFACES := {
	"skin": ["skin", 1.0], "skin_dark": ["skin", 1.2], "blood": ["skin", 0.8], "bone": ["skin", 0.6],
	"shirt": ["cloth", 1.0], "pants": ["cloth", 1.0], "sleeve": ["cloth", 1.0], "glove": ["cloth", 0.7], "boot": ["skin", 0.5],
	"steel": ["scratched", 0.2], "gunmetal": ["scratched", 0.15], "polymer": ["skin", 0.25], "rust": ["concrete", 1.2],
	"red": ["scratched", 0.7], "yellow": ["scratched", 0.7], "olive": ["scratched", 0.7], "teal": ["scratched", 0.6],
	"orange": ["scratched", 0.7], "white": ["scratched", 0.5], "carpaint": ["scratched", 0.5], "stone": ["concrete", 0.8],
	"wood": ["wood", 0.8], "fde": ["skin", 0.3], "medgreen": ["scratched", 0.5], "wood_pale": ["wood", 0.8], "tyre": ["cloth", 1.0],
}
# name -> [shader, parameters]
const SHADED := {
	"growth": ["bloom", {"base": Color(0.36, 0.07, 0.025), "vein": Color(1.0, 0.36, 0.04), "strength": 1.6, "swell": 0.008}],
	"glow": ["bloom", {"base": Color(0.9, 0.3, 0.03), "vein": Color(1.0, 0.65, 0.15), "strength": 4.0, "swell": 0.006}],
	"cyan": ["energy", {"color": Color(0.05, 0.7, 1.0), "strength": 3.0}],
	"arc": ["energy", {"color": Color(0.2, 1.0, 0.3), "strength": 2.8}],
}

const VIEW_DEPTH := 0.12
const VIEW_FOV := 78.0   # the weapon and hands keep this whatever the field of view setting

static var _cache := {}

static func spawn(name: String) -> Node3D:
	var node: Node3D = load("res://models/%s.glb" % name).instantiate()
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			mi.set_surface_override_material(s, material(mi.mesh.surface_get_material(s)))
	return node

static func material(src: Material) -> Material:
	var key := src.resource_name
	if _cache.has(key):
		return _cache[key]
	var out: Material = src
	if SHADED.has(key):
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/%s.gdshader" % SHADED[key][0])
		sm.set_shader_parameter("noise_tex", load("res://textures/noise.png"))
		for p in SHADED[key][1]:
			sm.set_shader_parameter(p, SHADED[key][1][p])
		sm.resource_name = key
		out = sm
	elif SURFACES.has(key):
		var m: StandardMaterial3D = src.duplicate()
		var maps: String = SURFACES[key][0]
		m.normal_enabled = true
		m.normal_texture = load("res://textures/%s_n.png" % maps)
		m.normal_scale = SURFACES[key][1]
		m.roughness_texture = load("res://textures/%s_r.png" % maps)
		m.roughness = clampf(m.roughness * 1.35, 0.0, 1.0)
		m.albedo_texture = load("res://textures/grime.png")
		match key:
			"steel", "gunmetal":
				# clean blued steel: no grime blotches up close in first person
				m.albedo_texture = null
				m.roughness_texture = null
				m.roughness = 0.42
			"skin", "skin_dark":
				m.rim_enabled = true
				m.rim = 0.25
				m.rim_tint = 0.6
			"blood":
				m.roughness = 0.2
			"carpaint":
				m.clearcoat_enabled = true
				m.clearcoat = 0.6
				m.clearcoat_roughness = 0.25
		out = m
	_cache[key] = out
	return out

## First-person models keep their shape but are depth-squashed toward the lens,
## so they never poke into walls, zombies or held junk.
static func viewmodel(node: Node3D) -> void:
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 2.0
		mi.set_layer_mask_value(2, true)
		for s in mi.mesh.get_surface_count():
			var m: Material = mi.get_active_material(s).duplicate()
			if m is BaseMaterial3D:
				m.use_z_clip_scale = true
				m.z_clip_scale = VIEW_DEPTH
				m.use_fov_override = true
				m.fov_override = VIEW_FOV
			elif m is ShaderMaterial:
				m.set_shader_parameter("z_clip", VIEW_DEPTH)
				m.set_shader_parameter("view_fov", VIEW_FOV)
			mi.set_surface_override_material(s, m)

## Swaps every surface for the dissolve shader and returns the new materials.
static func make_dissolvable(node: Node) -> Array:
	var made := []
	var shader: Shader = load("res://shaders/dissolve.gdshader")
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(s)
			var sm := ShaderMaterial.new()
			sm.shader = shader
			sm.set_shader_parameter("noise_tex", load("res://textures/noise.png"))
			if src is BaseMaterial3D:
				sm.set_shader_parameter("albedo", src.albedo_color)
			mi.set_surface_override_material(s, sm)
			made.append(sm)
	return made
