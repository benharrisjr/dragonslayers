class_name DecorField
extends Node3D

## What a chunk is dressed with after everything the seed places: boulders and rocks to lift,
## bushes and pebbles underfoot, and a stack or two of logs, stone or ore somebody left there.
## All KayKit's (the forest pack and the resource bits), at their own size.
##
## From a generator of its own and last of all, so none of it moves a tree, a chest or a
## skeleton that was already placed from the seed. What stands solid goes on the end of the
## chunk's props, in the same order on every peer; what is only underfoot (bushes, pebbles,
## tufts) has no collider and is drawn as MultiMeshes, a few to a chunk.

const GROUP := &"decor_fields"
## Tiles to a side of the squares the ground cover is batched in.
const BLOCK := 32
const DRAW_DISTANCE := 85.0
## How much of a rock's width is solid.
const ROCK_SOLID := 0.38
## A stack somebody left is this much bigger than the kit made it: the kit's crates come to a
## hero's knee.
const GOODS_SCALE := 1.25
const LIFT_SCALE := 1.8

const BOULDERS: Array[String] = ["Rock_1_J", "Rock_1_K", "Rock_1_L", "Rock_1_M", "Rock_2_E",
		"Rock_2_F", "Rock_2_G", "Rock_2_H"]
## Half in the ground as the kit made them.
const OUTCROPS: Array[String] = ["Rock_3_M", "Rock_3_N", "Rock_3_O", "Rock_3_P", "Rock_3_K",
		"Rock_3_L"]
const SPIRES: Array[String] = ["Rock_1_N", "Rock_1_O", "Rock_1_P", "Rock_1_Q", "Rock_4_E",
		"Rock_4_F", "Rock_4_G", "Rock_4_H"]
const LIFTABLE: Array[String] = ["Rock_1_D", "Rock_1_E", "Rock_1_F", "Rock_2_C"]
const PEBBLES: Array[String] = ["Rock_5_B", "Rock_5_C", "Rock_6_A", "Rock_6_B", "Rock_1_A",
		"Rock_2_A"]
const BUSHES: Array[String] = ["Bush_1_B", "Bush_1_C", "Bush_2_B", "Bush_2_D", "Bush_3_A",
		"Bush_4_B", "Bush_4_D"]
const TUFTS: Array[String] = ["Grass_1_A", "Grass_1_B", "Grass_2_A", "Grass_2_B"]
const BONES: Array[String] = ["bone_A", "bone_B", "bone_C", "skull"]

## Stacks of goods: each thing is [model, where from the middle (x, z), turned by]. "h:" in
## front of a model's name takes it from the Halloween kit rather than the resource bits.
const CAMPS: Dictionary = {
	&"wood": [["Wood_Log_Stack", Vector2(0, 0), 0.0], ["Wood_Log_A", Vector2(1.9, 0.5), 0.6],
			["Wood_Planks_Stack_Small", Vector2(-1.8, 0.9), 1.2], ["Wood_Log_B", Vector2(0.4, -1.8), 2.0]],
	&"planks": [["Wood_Planks_Stack_Medium", Vector2(0, 0), 0.0], ["Wood_Plank_A", Vector2(1.7, 0.3), 0.4],
			["Wood_Plank_C", Vector2(1.9, -0.5), 0.9], ["Wood_Log_A", Vector2(-1.7, 0.4), 1.4]],
	&"stone": [["Stone_Chunks_Large", Vector2(0, 0), 0.0], ["Stone_Chunks_Small", Vector2(1.7, 0.6), 0.8],
			["Stone_Bricks_Stack_Small", Vector2(-1.6, -0.6), 0.3]],
	&"ore": [["Stone_Chunks_Large", Vector2(0, 0), 0.0], ["Iron_Nuggets", Vector2(1.5, 0.5), 0.5],
			["Copper_Nuggets", Vector2(-1.4, 0.8), 1.9], ["Silver_Nuggets", Vector2(0.3, -1.5), 3.0]],
	&"hay": [["h:haybale", Vector2(0, 0), 0.0], ["h:haybale", Vector2(0.4, 1.5), 0.5],
			["Food_Basket_A_Empty", Vector2(-1.6, 0.2), 0.0]],
	&"bricks": [["Stone_Bricks_Stack_Medium", Vector2(0, 0), 0.0], ["Stone_Brick", Vector2(1.6, 0.4), 0.7],
			["Stone_Brick", Vector2(1.5, -0.4), 2.1], ["Textiles_B", Vector2(-1.7, 0.2), 0.3]],
	## Either side of the shop.
	&"larder": [["Food_Barrel_Fish", Vector2(0, 0), 0.0], ["Food_Barrel_Empty", Vector2(-0.2, -1.6), 0.0],
			["Food_Crate_Large_Apples", Vector2(-0.3, 1.5), 0.2], ["Food_Basket_A_Berries", Vector2(-1.4, 0.9), 0.0],
			["Food_Cheese", Vector2(-1.5, -0.4), 0.9]],
	&"stores": [["Wood_Planks_Stack_Medium", Vector2(0.4, 0), PI * 0.5], ["Textiles_A", Vector2(0.2, 1.9), 0.3],
			["Food_Flour", Vector2(1.6, 1.3), 0.0], ["Food_Basket_B_Berries", Vector2(0.3, -1.8), 0.0]],
}
## Goods a lantern's fire burns away, by the start of the model's name.
const BURNS: Array[String] = ["Wood_", "h:haybale", "Textiles_", "Food_"]

## What each biome gets. "big": [models, how many] stood solid; "lift": rocks to pick up;
## "bushes", "pebbles", "tufts", "bones": patches of each; "camps": [kinds, at most how many];
## "rock" and "bush": which of the forest pack's eight colours (rocks: 1 grey, 5 sand; bushes:
## 1 green, 5 withered).
const TABLES: Dictionary = {
	&"town": {"bushes": 14, "pebbles": 8, "camps": [[&"bricks", &"wood"], 2]},
	&"plains": {"big": [BOULDERS, 3], "lift": 4, "bushes": 26, "pebbles": 22,
			"camps": [[&"stone", &"wood"], 1]},
	&"fields": {"big": [BOULDERS, 1], "lift": 3, "bushes": 20, "pebbles": 12,
			"camps": [[&"hay", &"hay", &"planks"], 2]},
	&"forest": {"big": [OUTCROPS, 4], "lift": 3, "bushes": 38, "pebbles": 16,
			"camps": [[&"wood", &"planks"], 2]},
	&"lake": {"big": [BOULDERS, 2], "lift": 2, "bushes": 18, "pebbles": 18},
	&"desert": {"big": [SPIRES, 3], "pebbles": 26, "rock": 5, "camps": [[&"ore"], 1]},
	&"temple": {"big": [SPIRES, 4], "lift": 2, "pebbles": 26, "tufts": 30,
			"camps": [[&"stone", &"ore"], 1]},
	&"mountain": {"big": [SPIRES, 4], "pebbles": 30, "tufts": 16, "camps": [[&"ore"], 1]},
	&"beach": {"pebbles": 16, "rock": 5},
	&"graveyard": {"big": [OUTCROPS, 2], "bushes": 16, "bush": 5, "pebbles": 24, "tufts": 34,
			"bones": 12},
}

var _chunk: Chunk
var _rng: RandomNumberGenerator
## Ground cover waiting to be batched: {[model path, block]: [Transform3D, ...]}.
var _cover: Dictionary = {}
## How many of each sort went down, for the tests and the perf probe.
var counts: Dictionary = {"big": 0, "lift": 0, "camps": 0, "cover": 0}


## Dresses `chunk`. Always returns the field, empty where the biome has nothing.
static func grow(chunk: Chunk) -> DecorField:
	var field := DecorField.new()
	field.name = "Decor"
	field.add_to_group(GROUP)
	field._chunk = chunk
	field._rng = GameState.chunk_rng(chunk.index + 9800)
	chunk.add_child(field)
	var table: Dictionary = TABLES.get(chunk.biome.id, {})
	if table.is_empty():
		return field
	var rock: int = table.get("rock", 1)
	if chunk.biome.id == &"town" and chunk.shop != null:
		field._dress_shop()
	field._mark_caves()
	## Solid things first, so the ground cover grows round them rather than under them.
	var camps: Array = table.get("camps", [[], 0])
	field._camps(camps[0], camps[1])
	var big: Array = table.get("big", [[], 0])
	field._stand(KayKit.paths(KayKit.forest.bind(rock), big[0]), big[1], false)
	field._stand(KayKit.paths(KayKit.forest.bind(rock), LIFTABLE), table.get("lift", 0), true)
	field._patches(KayKit.paths(KayKit.forest.bind(table.get("bush", 1)), BUSHES),
			table.get("bushes", 0), Vector2i(1, 3), Vector2(0.8, 1.25))
	field._patches(KayKit.paths(KayKit.forest.bind(rock), PEBBLES),
			table.get("pebbles", 0), Vector2i(2, 5), Vector2(0.7, 1.4))
	field._patches(KayKit.paths(KayKit.forest.bind(table.get("bush", 1)), TUFTS),
			table.get("tufts", 0), Vector2i(2, 5), Vector2(0.8, 1.3))
	field._patches(KayKit.paths(KayKit.halloween, BONES),
			table.get("bones", 0), Vector2i(1, 2), Vector2(0.9, 1.1), 0.14)
	field._batch()
	return field


# --- rocks -----------------------------------------------------------------------------------

## Stands `count` of `models` about the chunk, each solid and each a prop of the chunk's. Rocks
## to lift go only where somebody can walk to them.
func _stand(models: Array[String], count: int, liftable: bool) -> void:
	if models.is_empty() or count <= 0:
		return
	var tiles := WorldGenerator.CHUNK_TILES
	var made := 0
	for _attempt in count * 12:
		if made >= count:
			break
		var x := _rng.randi_range(WorldGenerator.BORDER + 2, tiles - WorldGenerator.BORDER - 3)
		var z := _rng.randi_range(WorldGenerator.BORDER + 2, tiles - WorldGenerator.BORDER - 3)
		var path := models[_rng.randi_range(0, models.size() - 1)]
		## A rock to lift is the size of the others the glove lifts: an armful, not a pebble.
		var scale := _rng.randf_range(0.9, 1.2) * (LIFT_SCALE if liftable else 1.0)
		var turn := _rng.randf() * TAU
		var size := KayKit.bounds_of(path).size * scale
		var width := maxf(size.x, size.z)
		var reach := 1 if width < 2.0 else 2
		if not _room(x, z, reach) or (liftable and _chunk.terrain.reach[z * tiles + x] == 0):
			continue
		var at := _chunk.tile_surface(x, z)
		var node := KayKit.put(self, path, at, turn, scale)
		if node == null:
			continue
		var solid := width * ROCK_SOLID
		Culling.apply_prop_range(node, width * 0.5)
		var body := StaticBody3D.new()
		body.collision_layer = Combatant.LAYER_SCENERY
		body.collision_mask = 0
		var shape := CollisionShape3D.new()
		var cylinder := CylinderShape3D.new()
		cylinder.radius = solid
		cylinder.height = size.y + Chunk.COLLIDER_ROOT
		shape.shape = cylinder
		shape.position.y = (size.y - Chunk.COLLIDER_ROOT) * 0.5
		body.add_child(shape)
		body.position = at
		add_child(body)
		## `radius` as the chunk's own props have it: COLLIDER_FRACTION of it is how far out the
		## rock is reached from, which for these is their whole half-width.
		_chunk._props.append({"node": node, "body": body, "burnt": false, "burnable": false,
				"liftable": liftable, "taken": false,
				"radius": width * 0.5 / Chunk.COLLIDER_FRACTION})
		_chunk._mark_occupied(x, z, reach)
		counts["lift" if liftable else "big"] += 1
		made += 1


## Whether the tiles `reach` every way from one are all free, flat and level with it.
func _room(x: int, z: int, reach: int) -> bool:
	var terrain := _chunk.terrain
	for dz in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			if not terrain.in_bounds(x + dx, z + dz) or not _chunk._is_free(x + dx, z + dz) \
					or terrain.level(x + dx, z + dz) != terrain.level(x, z):
				return false
	return _chunk._dry_around(x, z, reach + 1)


# --- goods -----------------------------------------------------------------------------------

## Up to `most` stacks of goods, each one of `kinds`, on open ground somebody can walk to.
func _camps(kinds: Array, most: int) -> void:
	if kinds.is_empty() or most <= 0:
		return
	var tiles := WorldGenerator.CHUNK_TILES
	var wanted := _rng.randi_range(maxi(most - 1, 0), most)
	var made := 0
	for _attempt in 40:
		if made >= wanted:
			break
		var x := _rng.randi_range(WorldGenerator.BORDER + 3, tiles - WorldGenerator.BORDER - 4)
		var z := _rng.randi_range(WorldGenerator.BORDER + 3, tiles - WorldGenerator.BORDER - 4)
		var kind: StringName = kinds[_rng.randi_range(0, kinds.size() - 1)]
		var turn := _rng.randf() * TAU
		if not _room(x, z, 2) or _chunk.terrain.reach[z * tiles + x] == 0:
			continue
		_camp(kind, _chunk.tile_surface(x, z), turn)
		_chunk._mark_occupied(x, z, 2)
		made += 1


## Ore spilt beside each cave door that is not a secret: something dug it out.
func _mark_caves() -> void:
	var ores: Array[String] = ["Iron_Nuggets", "Copper_Nuggets", "Silver_Nuggets", "Stone_Chunks_Small"]
	for cave in _chunk.caves:
		var path := KayKit.resource(ores[_rng.randi_range(0, ores.size() - 1)])
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var turn := _rng.randf() * TAU
		if cave.secret:
			continue
		var at := cave.position + cave.basis \
				* Vector3(side * (DungeonEntrance.CAVE_HALF_WIDTH + 1.0), 0, 0.8)
		var node := KayKit.put(self, path, at, turn, GOODS_SCALE)
		if node != null:
			Culling.apply_prop_range(node, 0.6)


## The town's shop has its stock stood either side of it.
func _dress_shop() -> void:
	var shop := _chunk.shop.position
	_camp(&"larder", shop + Vector3(-3.3, 0, 0.2), 0.0, true)
	_camp(&"stores", shop + Vector3(3.1, 0, 0.2), 0.0, true)


## One stack of goods round `at`, turned as a whole. `checked`: each thing only where the ground
## under it is level with `at` and no path runs.
func _camp(kind: StringName, at: Vector3, turn: float, checked: bool = false) -> void:
	var basis := Basis(Vector3.UP, turn)
	for thing: Array in CAMPS[kind]:
		var model: String = thing[0]
		var path := KayKit.halloween(model.trim_prefix("h:")) if model.begins_with("h:") \
				else KayKit.resource(model)
		var offset: Vector2 = thing[1]
		var spot := at + basis * Vector3(offset.x, 0, offset.y) * GOODS_SCALE
		if checked and not _clear(spot, at.y):
			continue
		var bounds := KayKit.bounds_of(path)
		## Some lie with their middle on the ground as the kit made them: stood on it instead.
		spot.y = at.y - minf(bounds.position.y, 0.0) * GOODS_SCALE
		var node := KayKit.put(self, path, spot, turn + float(thing[2]), GOODS_SCALE)
		if node == null:
			continue
		var size := bounds.size * GOODS_SCALE
		Culling.apply_prop_range(node, maxf(size.x, size.z) * 0.5)
		var body: StaticBody3D = null
		## Anything big enough to trip over is solid; a nugget or a cheese is not.
		if maxf(size.x, maxf(size.y, size.z)) > 0.9:
			body = KayKit.solid(self, size * 0.9, Vector3(spot.x, at.y, spot.z), node.rotation.y)
		var burns := false
		for prefix in BURNS:
			burns = burns or model.begins_with(prefix)
		if body != null or burns:
			_chunk._props.append({"node": node, "body": body, "burnt": false, "burnable": burns,
					"liftable": false, "taken": false, "radius": maxf(size.x, size.z) * 0.5,
					"decor": true})
	counts["camps"] += 1


func _clear(local: Vector3, height: float) -> bool:
	var x := int(floor(local.x / ChunkMesher.TILE_SIZE))
	var z := int(floor(local.z / ChunkMesher.TILE_SIZE))
	return _chunk.is_level_ground(local, height) \
			and _chunk.terrain.path[z * WorldGenerator.CHUNK_TILES + x] == 0


# --- ground cover ----------------------------------------------------------------------------

## `count` patches of `models` on open ground, each a few of one model close together.
func _patches(models: Array[String], count: int, each: Vector2i, scales: Vector2,
		lift: float = 0.0) -> void:
	if models.is_empty() or count <= 0:
		return
	var tiles := WorldGenerator.CHUNK_TILES
	for _patch in count:
		var x := _rng.randi_range(WorldGenerator.BORDER, tiles - WorldGenerator.BORDER - 1)
		var z := _rng.randi_range(WorldGenerator.BORDER, tiles - WorldGenerator.BORDER - 1)
		var path := models[_rng.randi_range(0, models.size() - 1)]
		var number := _rng.randi_range(each.x, each.y)
		var open := _chunk.is_open_ground(x, z)
		var middle := _chunk.tile_surface(x, z)
		for _one in number:
			## Drawn whether or not it is kept, so one patch's luck does not move the next.
			var at := middle + Vector3(_rng.randf_range(-1.7, 1.7), 0, _rng.randf_range(-1.7, 1.7))
			var basis := Basis(Vector3.UP, _rng.randf() * TAU) \
					.scaled(Vector3.ONE * _rng.randf_range(scales.x, scales.y))
			if not open or not _clear(at, middle.y):
				continue
			var tile := Vector2i(floori(at.x / ChunkMesher.TILE_SIZE), floori(at.z / ChunkMesher.TILE_SIZE))
			if tile != Vector2i(x, z) and not _chunk.is_open_ground(tile.x, tile.y):
				continue
			at.y = _chunk.ground_y(at) + lift
			var key := [path, Vector2i(x / BLOCK, z / BLOCK)]
			if not _cover.has(key):
				_cover[key] = []
			(_cover[key] as Array).append(Transform3D(basis, at))
			counts["cover"] += 1


## One MultiMesh for each model in each block that has any.
func _batch() -> void:
	for key: Array in _cover:
		var mesh := KayKit.mesh_of(key[0])
		if mesh == null:
			continue
		var places: Array = _cover[key]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = mesh
		multimesh.instance_count = places.size()
		for index in places.size():
			multimesh.set_instance_transform(index, places[index])
		var instance := MultiMeshInstance3D.new()
		instance.multimesh = multimesh
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		## From the middle of what it draws, which may be most of a block across.
		instance.visibility_range_end = DRAW_DISTANCE + BLOCK * ChunkMesher.TILE_SIZE * 0.5
		## ComicLook only finds single meshes for itself.
		instance.material_override = ComicLook.convert_material(mesh.surface_get_material(0))
		add_child(instance)
	_cover.clear()
