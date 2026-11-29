class_name ShaderKeep
extends Node

## Keeps shaders that have been compiled from being thrown away and compiled again.
##
## A shader is compiled the first time something drawn with it reaches the screen, and that is a
## stall: a tenth of a second or more each, seconds for a whole world's worth. The renderer drops
## a shader as soon as nothing uses it -- when the title screen's world goes and the match's is
## about to be built, or when the only fire bolt in the air lands -- and the next use pays again.
## Holding one reference to each here means each is compiled once for as long as the game runs.
##
## A node under the root rather than anything static: nothing static may hold a rendering
## resource past shutdown, and this is freed with the tree, before the renderer goes.

const NODE := "ShaderKeep"
## Shaders loaded by path where they are used, so nothing else holds them between worlds.
const LOADED: Array[String] = [
	"res://scripts/visual/comic_cell.gdshader",
	"res://scripts/visual/depth_of_field.gdshader",
	"res://scripts/visual/lens_flare.gdshader",
	"res://scripts/world/gem.gdshader",
	"res://scripts/world/sparkle.gdshader",
	"res://scripts/world/precipitation.gdshader",
	"res://scripts/world/sky.gdshader",
]

## The comic version of each of the game's own shaders (ComicLook.shader_for), by the original.
var comic: Dictionary = {}
## Shaders written out in code (a shrine's beam), by name.
var coded: Dictionary = {}
## One material of each kind of glow and see-through thing: those are ordinary materials, whose
## shader the engine makes from their settings and frees with the last material that has them.
## By those settings (_kind_of).
var materials: Dictionary = {}
## Pictures that take a while to make and are the same in every world (the sky's noise), and
## the effects' scenes and the materials made from them (Vfx), by name.
var textures: Dictionary = {}
var _loaded: Array[Shader] = []


## The one keeper, made the first time it is asked for. Null only if there is no scene tree.
static func keeper() -> ShaderKeep:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var found := tree.root.get_node_or_null(NODE) as ShaderKeep
	if found == null and is_instance_valid(_pending):
		found = _pending
	if found == null:
		found = ShaderKeep.new()
		found.name = NODE
		for path in LOADED:
			found._loaded.append(load(path) as Shader)
		## The root may be in the middle of adding children when this is first asked for.
		tree.root.add_child.call_deferred(found)
		_pending = found
	return found


## The keeper between being made and being in the tree (a deferred add), so that a second call
## in the same frame finds it rather than making another.
static var _pending: ShaderKeep


func _enter_tree() -> void:
	_pending = null


## A shader made from `code`, the same one every time it is asked for by `key`.
static func from_code(key: StringName, code: String) -> Shader:
	var keep := keeper()
	if keep != null and keep.coded.has(key):
		return keep.coded[key]
	var shader := Shader.new()
	shader.code = code
	if keep != null:
		keep.coded[key] = shader
	return shader


## Holds on to `material` if it is the first seen of its kind.
static func hold(material: BaseMaterial3D) -> void:
	var keep := keeper()
	if keep == null:
		return
	var kind := _kind_of(material)
	if not keep.materials.has(kind):
		keep.materials[kind] = material


## The settings that decide which shader an ordinary material gets, by class.
static var _switches: Dictionary = {}


## What kind of material it is: every on/off and pick-one setting it has. Colours, strengths
## and pictures are not part of it -- those are handed to the shader, not built into it.
static func _kind_of(material: BaseMaterial3D) -> Array:
	var type := material.get_class()
	if not _switches.has(type):
		var names: Array[StringName] = []
		for property: Dictionary in material.get_property_list():
			if (property["usage"] & PROPERTY_USAGE_STORAGE) != 0 \
					and (property["type"] == TYPE_BOOL or property["type"] == TYPE_INT):
				names.append(StringName(property["name"]))
		_switches[type] = names
	var kind: Array = [type]
	for setting: StringName in _switches[type]:
		kind.append(material.get(setting))
	return kind


## The texture kept under `key`, made by `make` the first time it is asked for.
static func texture(key: StringName, make: Callable) -> Texture2D:
	return resource(key, make) as Texture2D


## Any resource kept under `key` (a picture, an effect's scene or one of its materials), made by
## `make` the first time it is asked for.
static func resource(key: StringName, make: Callable) -> Resource:
	var keep := keeper()
	if keep != null and keep.textures.has(key):
		return keep.textures[key]
	var made: Resource = make.call()
	if keep != null:
		keep.textures[key] = made
	return made
