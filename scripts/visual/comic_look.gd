class_name ComicLook
extends Node

## Comic cel shading (comic.gdshaderinc) over everything in the world. `--no-comic` turns it off:
## then nothing here runs and no material is touched.

const SHADER := "res://scripts/visual/comic_cell.gdshader"

## Bolder bands for the trees, the dragon and the monsters. Seen from overhead, nearly all of
## a figure faces the sun, so with the ground's bands it would sit in the lit tone and hardly
## look drawn at all. Raising the line between the tones puts their flanks in the middle tone,
## and the sides turned away in the shaded one.
const BOLD := {"between_transfer": 0.68, "between_size": 0.18,
		"tone_between": Color(0.42, 0.34, 0.33)}

static var enabled := false

## The one at work, which keeps the converted materials (nothing static holds any).
static var _current: ComicLook
var _converted := {}


static func start(main: Node) -> void:
	enabled = true
	## Already at work under something else (the title screen's demo, as a match starts): it
	## moves over rather than a second one starting beside it.
	if is_instance_valid(_current) and not _current.is_queued_for_deletion():
		var comic := _current
		_current = null
		comic.get_parent().remove_child(comic)
		main.add_child(comic)
		_current = comic
		enabled = true
		return
	_current = ComicLook.new()
	_current.name = "ComicLook"
	main.add_child(_current)


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	## Only the one at work turns the look off. The title screen's goes a moment after the match's
	## has started (a freed scene leaves at the end of the frame), and used to turn it off for the
	## whole match on its way out.
	if _current == self:
		enabled = false
		_current = null


func _on_node_added(node: Node) -> void:
	if node is MeshInstance3D or node is CSGPrimitive3D:
		## Once whatever made it has finished giving it its materials.
		_consider.call_deferred(node.get_instance_id())


func _consider(id: int) -> void:
	var node := instance_from_id(id) as Node
	if node == null or not node.is_inside_tree():
		return
	if node is MeshInstance3D:
		apply(node as MeshInstance3D)
	elif node.get("material") is Material:
		node.set("material", convert_material(node.get("material")))


## Whether a node is part of a monster or the dragon, which get BOLD bands.
static func is_creature(node: Node) -> bool:
	while node != null:
		if node is Monster or node is Dragon:
			return true
		node = node.get_parent()
	return false


## Gives a comic material BOLD bands.
static func embolden(material: ShaderMaterial) -> void:
	for key: String in BOLD:
		material.set_shader_parameter(key, BOLD[key])


## Puts the comic version of each of a mesh's ordinary materials on it, with BOLD bands if `bold`
## or it is part of a creature.
static func apply(mesh: MeshInstance3D, bold := false) -> void:
	if not enabled or mesh.mesh == null:
		return
	bold = bold or is_creature(mesh)
	if mesh.material_override != null:
		mesh.material_override = convert_material(mesh.material_override, bold)
		return
	for surface in mesh.mesh.get_surface_count():
		var material := mesh.get_active_material(surface)
		var comic := convert_material(material, bold)
		if comic != material:
			mesh.set_surface_override_material(surface, comic)


## The comic version of a material, or the material itself where it is not one to convert: glows
## (unshaded, but not the dragon, which is unshaded and textured), see-through things and anything with a shader of its own (see shader_for).
static func convert_material(material: Material, bold := false) -> Material:
	var standard := material as BaseMaterial3D
	if not enabled or _current == null or standard == null:
		return material
	if standard.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED \
			or (standard.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
			and standard.albedo_texture == null):
		## Left as it is -- and its shader kept, so the next bolt or blast does not compile it again.
		ShaderKeep.hold(standard)
		return material
	var key := [standard, bold]
	if _current._converted.has(key):
		return _current._converted[key]
	var comic := ShaderMaterial.new()
	comic.shader = load(SHADER)
	if standard.albedo_texture != null:
		comic.set_shader_parameter("albedo_texture", standard.albedo_texture)
	comic.set_shader_parameter("albedo_color", standard.albedo_color)
	comic.set_shader_parameter("use_vertex_color", standard.vertex_color_use_as_albedo)
	comic.set_shader_parameter("uv_scale", Vector2(standard.uv1_scale.x, standard.uv1_scale.y))
	comic.set_shader_parameter("uv_offset", Vector2(standard.uv1_offset.x, standard.uv1_offset.y))
	if standard.emission_enabled and standard.emission_texture == null:
		comic.set_shader_parameter("emission_color", standard.emission * standard.emission_energy_multiplier)
	if bold:
		embolden(comic)
	_current._converted[key] = comic
	return comic


## The comic version of a shader of the game's own -- the same shader, lit by comic.gdshaderinc.
static func shader_for(shader: Shader) -> Shader:
	if not enabled or _current == null:
		return shader
	## Kept for as long as the game runs (ShaderKeep): a new copy for every match, or one for the
	## title screen and another for the match, was compiled all over again each time.
	var keep := ShaderKeep.keeper()
	if keep != null and keep.comic.has(shader):
		return keep.comic[shader]
	var comic := Shader.new()
	comic.code = shader.code.replace("diffuse_burley", "diffuse_lambert") \
			+ "\n#include \"res://scripts/visual/comic.gdshaderinc\"\n"
	if keep != null:
		keep.comic[shader] = comic
	return comic
