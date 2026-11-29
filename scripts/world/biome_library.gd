class_name BiomeLibrary
extends RefCounted

## The ten terrain types the 16 chunks are drawn from.
##
## Terrain colour lives here rather than in the Kenney block meshes because those only ship in
## grass and snow, and every one of them samples a single shared `colormap` atlas -- eight
## biomes would need eight repainted atlases. Generating the ground as vertex-coloured geometry
## gives any palette for free; the kits are still used for everything standing on top of it.

const PROP_ROOT := "res://art/"

static var _biomes: Dictionary = {}


static func get_biome(id: StringName) -> BiomeData:
	if _biomes.is_empty():
		_build()
	return _biomes.get(id)


static func all_ids() -> Array:
	if _biomes.is_empty():
		_build()
	return _biomes.keys()


static func _build() -> void:
	_add(&"town", "Town", Color(0.46, 0.55, 0.34), Color(0.55, 0.5, 0.42), {
		"height_levels": 0, "mesa_threshold": 1.0, "prop_density": 0.01,
		"monster_ids": [], "monster_count": 0, "chest_count": 1,
		"props": [
			_prop("kenney_fantasy-town-kit_2", "tree", 1.0, 1.4, 1.2),
			_prop(BroadTree.KIT, "tree-round", 1.2, 2.0, 1.2),
		],
	})
	_add(&"plains", "Plains", Color(0.42, 0.66, 0.28), Color(0.5, 0.42, 0.3), {
		"height_levels": 2, "mesa_threshold": 0.68, "prop_density": 0.023,
		"monster_ids": [&"skeleton_minion", &"skeleton_rogue"], "monster_count": 16,
		"chest_count": 1,
		"props": [
			_prop("kenney_survival-kit", "tree", 1.0, 2.4, 1.1),
			_prop(BroadTree.KIT, "tree-round", 1.0, 2.2, 1.2),
			_prop("kenney_survival-kit", "rock-a", 1.2, 2.2, 0.9),
			_prop("kenney_survival-kit", "rock-b", 1.0, 2.2, 0.9),
		],
	})
	_add(&"fields", "Fields", Color(0.62, 0.68, 0.26), Color(0.52, 0.44, 0.3), {
		"height_levels": 1, "mesa_threshold": 0.74, "prop_density": 0.008,
		"monster_ids": [&"skeleton_minion"], "monster_count": 11, "chest_count": 2,
		"props": [
			_prop("kenney_survival-kit", "tree-autumn", 1.0, 2.2, 1.1),
			_prop(BroadTree.KIT, "tree-round", 1.0, 2.1, 1.2),
		],
	})
	_add(&"forest", "Forest", Color(0.24, 0.48, 0.24), Color(0.38, 0.32, 0.24), {
		"height_levels": 2, "mesa_threshold": 0.66, "prop_density": 0.118,
		"monster_ids": [&"skeleton_rogue", &"skeleton_minion"], "monster_count": 20,
		"chest_count": 2,
		"props": [
			_prop("kenney_survival-kit", "tree-tall", 3.0, 2.6, 1.2),
			_prop("kenney_survival-kit", "tree", 2.6, 2.4, 1.1),
			_prop("kenney_survival-kit", "tree-autumn-tall", 1.4, 2.4, 1.2),
			_prop(BroadTree.KIT, "tree-round", 1.0, 2.3, 1.2),
			_prop("kenney_survival-kit", "rock-c", 0.8, 2.2, 0.9),
		],
	})
	_add(&"desert", "Desert", Color(0.82, 0.72, 0.42), Color(0.7, 0.56, 0.34), {
		"height_levels": 2, "mesa_threshold": 0.66, "pit_count": 1, "prop_density": 0.026,
		"monster_ids": [&"skeleton_warrior", &"skeleton_minion"], "monster_count": 18,
		"chest_count": 2,
		"props": [
			_prop("kenney_survival-kit", "rock-sand-a", 1.6, 2.4, 1.0),
			_prop("kenney_survival-kit", "rock-sand-b", 1.4, 2.4, 1.0),
			_prop("kenney_survival-kit", "rock-sand-c", 1.2, 2.4, 1.0),
		],
	})
	_add(&"lake", "Lake", Color(0.46, 0.62, 0.36), Color(0.44, 0.4, 0.34), {
		"height_levels": 1, "mesa_threshold": 0.76, "water_level": 0, "prop_density": 0.043,
		"monster_ids": [&"skeleton_minion"], "monster_count": 11, "chest_count": 2,
		"props": [
			_prop("kenney_survival-kit", "tree", 0.8, 2.3, 1.1),
			_prop(BroadTree.KIT, "tree-round", 1.0, 2.2, 1.2),
		],
	})
	_add(&"temple", "Temple", Color(0.55, 0.53, 0.48), Color(0.48, 0.46, 0.44), {
		"height_levels": 2, "mesa_threshold": 0.7, "pit_count": 2, "prop_density": 0.07,
		"monster_ids": [&"skeleton_warrior", &"skeleton_mage", &"skeleton_rogue"],
		"monster_count": 20, "chest_count": 3,
		"props": [
		],
	})
	## Sea level: dry sand on the landward side, sloping under the water towards the open sea.
	## Deliberately quiet -- a few rocks, a handful of skeletons -- so it reads as
	## somewhere to arrive at rather than another field to fight across.
	_add(&"beach", "Beach", Color(0.74, 0.65, 0.42), Color(0.6, 0.5, 0.32), {
		"height_levels": 0, "mesa_threshold": 1.0, "prop_density": 0.011,
		"low_color": Color(0.5, 0.5, 0.36),
		"monster_ids": [&"skeleton_minion"], "monster_count": 6, "chest_count": 2,
		"props": [
			_prop(BroadTree.KIT, "tree-palm", 2.0, 2.3, 0.6),
			_prop("kenney_survival-kit", "rock-sand-a", 1.2, 2.2, 1.0),
			_prop("kenney_survival-kit", "rock-sand-b", 1.0, 2.2, 1.0),
		],
	})
	## Dead trees and autumn pines over thin grey grass, with a fenced cemetery somewhere in it
	## (Graveyard). Its scenery is KayKit's, put down at its own size.
	_add(&"graveyard", "Graveyard", Color(0.37, 0.42, 0.33), Color(0.4, 0.39, 0.42), {
		"height_levels": 1, "mesa_threshold": 0.74, "prop_density": 0.03,
		"monster_ids": [&"skeleton_minion", &"skeleton_warrior", &"skeleton_mage"],
		"monster_count": 18, "chest_count": 2,
		"props": [
			_raw_prop(KayKit.halloween("tree_dead_large"), 1.6, 1.5, 0.9, {"burnable": true}),
			_raw_prop(KayKit.halloween("tree_dead_medium"), 1.4, 1.5, 0.8, {"burnable": true}),
			_raw_prop(KayKit.halloween("tree_dead_small"), 1.0, 1.5, 0.7, {"burnable": true}),
			_raw_prop(KayKit.forest("Tree_Bare_1_C", 2), 0.8, 1.3, 0.9, {"burnable": true}),
			_raw_prop(KayKit.forest("Tree_Bare_2_C", 2), 0.8, 1.2, 0.8, {"burnable": true}),
			_raw_prop(KayKit.halloween("tree_pine_orange_large"), 1.0, 1.3, 1.3, {"burnable": true}),
			_raw_prop(KayKit.halloween("tree_pine_orange_medium"), 0.8, 1.3, 1.1, {"burnable": true}),
			_raw_prop(KayKit.halloween("tree_pine_yellow_medium"), 0.8, 1.3, 1.1, {"burnable": true}),
			_raw_prop(KayKit.halloween("gravemarker_A"), 0.5, 1.2, 0.6),
			_raw_prop(KayKit.halloween("gravemarker_B"), 0.5, 1.2, 0.6),
			_raw_prop(KayKit.forest("Rock_1_E"), 0.8, 1.2, 1.2, {"liftable": true}),
		],
	})
	## The mountain is terraces round a summit platform, and it is where the dragon waits.
	_add(&"mountain", "Mountain", Color(0.52, 0.5, 0.46), Color(0.4, 0.38, 0.36), {
		## Terraces too tall to hop, and one ramp to the top. Its shape comes from
		## WorldGenerator, not from mesas, so the mesa settings here are switched off.
		"height_levels": 0, "mesa_threshold": 1.0, "prop_density": 0.02,
		"monster_ids": [&"skeleton_warrior"], "monster_count": 14, "chest_count": 2,
		"props": [
			_prop("kenney_platformer-kit-2", "tree-pine-snow", 1.2, 1.4, 1.0),
			_prop("kenney_survival-kit", "rock-c", 2.0, 2.6, 1.0),
			_prop("kenney_survival-kit", "rock-b", 1.6, 2.6, 1.0),
		],
	})


static func _add(id: StringName, name: String, ground: Color, cliff: Color,
		fields: Dictionary) -> void:
	var biome := BiomeData.new()
	biome.id = id
	biome.display_name = name
	biome.ground_color = ground
	biome.cliff_color = cliff
	biome.low_color = ground
	## The two typed-Array properties are copied element by element. Object.set() will not
	## coerce an untyped Array into an Array[StringName] or Array[Dictionary] -- it drops the
	## value and reports nothing, which silently emptied every biome of props and monsters.
	if fields.has("monster_ids"):
		var monsters: Array[StringName] = []
		for monster_id: StringName in fields["monster_ids"]:
			monsters.append(monster_id)
		biome.monster_ids = monsters
	if fields.has("props"):
		var props: Array[Dictionary] = []
		for prop: Dictionary in fields["props"]:
			props.append(prop)
		biome.props = props
	for key: String in fields:
		if key == "monster_ids" or key == "props":
			continue
		biome.set(key, fields[key])
	_biomes[id] = biome


## Kenney kits are authored on a ~1 unit grid while this world runs at 1 unit = 1 metre, so
## props carry their own scale multiplier rather than being uniformly fudged.
##
## Scenery is trees and rocks only, and both are drawn big: the numbers in the tables above are
## the kits' natural sizes, and TREE_SIZE / ROCK_SIZE are applied on top, to the collider as well.
const TREE_SIZE := 2.4
const ROCK_SIZE := 2.5


static func _prop(kit: String, model: String, weight: float, scale: float,
		radius: float) -> Dictionary:
	var size := TREE_SIZE if model.begins_with("tree") else ROCK_SIZE
	return {
		"path": "%s%s/Models/GLB format/%s.glb" % [PROP_ROOT, kit, model],
		"weight": weight,
		"scale": scale * size,
		"radius": radius * size,
		"size": size,
	}


## A prop from a kit that is already at this world's scale (KayKit's scenery packs): `path` is
## the model's own, `scale` and `radius` are in metres as they stand. `flags` may say "burnable"
## or "liftable" outright, for models whose file names the chunk does not know by their start.
static func _raw_prop(path: String, weight: float, scale: float, radius: float,
		flags: Dictionary = {}) -> Dictionary:
	var prop := {"path": path, "weight": weight, "scale": scale, "radius": radius, "size": 1.0}
	prop.merge(flags)
	return prop
