class_name KayKit
extends RefCounted

## Where the KayKit scenery packs keep their models, and the few things everything built from
## them wants: a model put down, its mesh on its own (for a MultiMesh), its size, a box to walk
## into.
##
## The three packs are made at 1 unit = 1 metre against KayKit's own characters, and the
## Halloween kit on a 2-unit grid, which is this world's tile -- so they go down at or near
## scale 1, unlike the Kenney kits.

const FOREST := "res://art/KayKit Forest Nature Pack 1.0/Assets/gltf/"
const HALLOWEEN := "res://art/KayKit Halloween Bits 1.0/Assets/gltf/"
const RESOURCE := "res://art/KayKit Resource Bits 1.0/Assets/gltf/"
## Walls, floors and cellar clutter on a 4-unit grid; the same grid for the restaurant's walls.
const DUNGEON := "res://art/KayKit Dungeon Pack 1.1/Assets/gltf/"
const RESTAURANT := "res://art/KayKit Restaurant Bits 1.0/Assets/gltf/"
const FURNITURE := "res://art/KayKit Furniture Bits 1.0/Assets/gltf/"
## Whole buildings, made small for a board of hexagons two units across: see DungeonEntrance's
## TOWN_SCALE for how much bigger they stand here.
const MEDIEVAL := "res://art/KayKit Medieval Hexagon Pack 1.0.1/Assets/gltf/"

static var _meshes: Dictionary = {}
static var _bounds: Dictionary = {}


## A model of the forest pack, which comes in eight colours. Leaves: 1-4 greens, 5-6 orange,
## 7 red, 8 pink. Rocks: 1 grey, 2 rust, 3 tan, 4 slate, 5 sand, 6 dark brown, 7 pale, 8 clay.
## Trunks: 1 orange, 2-4 browns. `model` without the colour on the end ("Rock_1_A").
static func forest(model: String, color: int = 1) -> String:
	return "%sColor%d/%s_Color%d.gltf" % [FOREST, color, model, color]


static func halloween(model: String) -> String:
	return "%s%s.gltf" % [HALLOWEEN, model]


static func resource(model: String) -> String:
	return "%s%s.gltf" % [RESOURCE, model]


static func dungeon(model: String) -> String:
	return "%s%s.gltf" % [DUNGEON, model]


static func restaurant(model: String) -> String:
	return "%s%s.gltf" % [RESTAURANT, model]


static func furniture(model: String) -> String:
	return "%s%s.gltf" % [FURNITURE, model]


## A building of the medieval pack ("home_A", "tavern"), in one of its four colours: "blue",
## "green", "red" or "yellow".
static func building(model: String, color: String = "red") -> String:
	return "%sbuildings/%s/building_%s_%s.gltf" % [MEDIEVAL, color, model, color]


## Each of `models` as a path, by `maker` (one of the three above).
static func paths(maker: Callable, models: Array) -> Array[String]:
	var out: Array[String] = []
	for model: String in models:
		out.append(maker.call(model))
	return out


## The model at `path`, under `parent`. Null if it is not there.
static func put(parent: Node, path: String, at: Vector3, turn: float = 0.0,
		scale: float = 1.0) -> Node3D:
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var node := packed.instantiate() as Node3D
	node.position = at
	node.rotation.y = turn
	node.scale = Vector3.ONE * scale
	parent.add_child(node)
	return node


## The first mesh of the model at `path`, and the space it takes up: every model in these packs
## is one mesh with one material, except a few with a lid or a lantern hung on them.
static func mesh_of(path: String) -> Mesh:
	if not _meshes.has(path):
		_measure(path)
	return _meshes[path]


## The space the whole model at `path` takes up, at scale 1.
static func bounds_of(path: String) -> AABB:
	if not _bounds.has(path):
		_measure(path)
	return _bounds[path]


static func _measure(path: String) -> void:
	_meshes[path] = null
	_bounds[path] = AABB()
	var packed := load(path) as PackedScene
	if packed == null:
		return
	var model := packed.instantiate() as Node3D
	var first := true
	for instance in Culling.meshes_under(model):
		if instance.mesh == null:
			continue
		## Up to the model's root: a part hung on another carries its own offset.
		var xform := instance.transform
		var above := instance.get_parent()
		while above != null and above != model and above is Node3D:
			xform = (above as Node3D).transform * xform
			above = above.get_parent()
		var box := xform * instance.get_aabb()
		if first:
			_meshes[path] = instance.mesh
			_bounds[path] = box
			first = false
		else:
			_bounds[path] = (_bounds[path] as AABB).merge(box)
	model.free()


## The model at `path` many times over, drawn as one: at each of `places`, under `parent`. Only
## its first mesh (see mesh_of), in `material` if one is given (see tinted).
static func batch(parent: Node, path: String, places: Array[Transform3D],
		material: Material = null) -> MultiMeshInstance3D:
	var mesh := mesh_of(path)
	if mesh == null or places.is_empty():
		return null
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = places.size()
	for index in places.size():
		many.set_instance_transform(index, places[index])
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = many
	## ComicLook passes a MultiMesh by, so its material is converted here.
	instance.material_override = ComicLook.convert_material(
			material if material != null else mesh.surface_get_material(0))
	parent.add_child(instance)
	return instance


## The material of the model at `path` with `tint` over it: a copy, kept in `kept` (the
## caller's, for as long as it is building -- nothing static holds a rendering resource), so
## the hundred walls of a dungeon share one.
static func tinted(path: String, tint: Color, kept: Dictionary) -> Material:
	var mesh := mesh_of(path)
	var standard: BaseMaterial3D = mesh.surface_get_material(0) as BaseMaterial3D if mesh != null else null
	if standard == null or tint.is_equal_approx(Color.WHITE):
		return standard
	var key := [standard, tint.to_html()]
	if not kept.has(key):
		var copy := standard.duplicate() as BaseMaterial3D
		copy.albedo_color = standard.albedo_color * tint
		kept[key] = copy
	return kept[key]


## A solid box under `parent`, standing on `at`, that everything on the ground walks into.
static func solid(parent: Node, size: Vector3, at: Vector3, turn: float = 0.0) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Combatant.LAYER_SCENERY
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position.y = size.y * 0.5
	body.add_child(shape)
	body.position = at
	body.rotation.y = turn
	parent.add_child(body)
	return body
