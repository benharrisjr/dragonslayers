class_name Graveyard
extends Node3D

## The cemetery in the graveyard chunk: an iron fence round rows of graves, a path from its
## arch to a crypt at the back. Scenery only -- nothing in it opens or is picked up.
##
## Built from KayKit's Halloween kit at its own size: the kit is made on a 2-unit grid, and a
## fence panel is two tiles long. Placed like a dungeon's way in (DungeonEntrance.place): from a
## generator of its own, after everything the seed places, on a flat square it clears for itself.

const GROUP := &"graveyards"
## Half the square it stands on, in tiles: the biggest that fits, off the paths.
const REACHES: Array[int] = [8, 6, 5]
const PANEL := 4.0
const FENCE_HEIGHT := 2.2
## How often a panel or a pillar is one of the broken ones.
const BROKEN_SHARE := 0.15
## Between one grave and the next, across a row and from row to row.
const GRAVE_PITCH := Vector2(3.5, 4.5)
const GRAVE_SHARE := 0.85
## What stands at the head of a grave, and how often: [model, weight].
const HEADSTONES: Array = [
	["grave_A", 2.0], ["grave_B", 2.0], ["gravestone", 2.5], ["gravemarker_A", 1.2],
	["gravemarker_B", 1.2], ["grave_A_destroyed", 0.8], ["shrine", 0.5], ["shrine_candles", 0.4],
]
const OFFERINGS: Array[String] = ["candle", "candle_melted", "candle_thin", "candle_triple",
		"skull", "skull_candle", "bone_A", "bone_B"]
const PATHS: Array[String] = ["path_A", "path_B", "path_C", "path_D"]
const LANTERN_GLOW := Color(1.0, 0.72, 0.32)

## Half the fenced square's side, in metres.
var half := 0.0
## The graves, each the headstone's node: for the tests, and anything that wants to haunt one.
var graves: Array[Node3D] = []


## Builds the cemetery in `chunk`, on the biggest clear square near its middle, its gate towards
## the middle. Null where no square is clear of the paths.
static func place(chunk: Chunk) -> Graveyard:
	var rng := GameState.chunk_rng(chunk.index + 9700)
	var spot := Vector2i(-1, -1)
	var reach := 0
	for radius in REACHES:
		spot = _find_spot(chunk, radius)
		if spot.x >= 0:
			reach = radius
			break
	if spot.x < 0:
		return null
	var yard := Graveyard.new()
	yard.name = "Graveyard"
	yard.add_to_group(GROUP)
	chunk.add_child(yard)
	yard.position = chunk.tile_surface(spot.x, spot.y)
	## The gate faces the middle of the chunk, where the paths cross.
	var middle := WorldGenerator.CHUNK_TILES / 2
	var toward := Vector2i(middle - spot.x, middle - spot.y)
	if toward == Vector2i.ZERO:
		toward = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)][rng.randi_range(0, 3)]
	if absi(toward.x) > absi(toward.y):
		yard.rotation.y = PI * 0.5 * signf(toward.x)
	else:
		yard.rotation.y = 0.0 if toward.y > 0 else PI
	chunk.clear_props_within(spot, reach + 1)
	## And the way up to the gate: a pine stood in the arch is a gate nobody finds.
	var out := Vector2i(roundi(sin(yard.rotation.y)), roundi(cos(yard.rotation.y)))
	chunk.clear_props_within(spot + out * (reach + 3), 2)
	for child in chunk.get_children():
		if child is Torch and (child as Torch).position.distance_to(yard.position) \
				< (reach + 1.5) * ChunkMesher.TILE_SIZE:
			child.free()
	chunk._mark_occupied(spot.x, spot.y, reach + 1)
	yard._build(reach, rng)
	return yard


## The nearest tile to the middle of `chunk` with flat, open ground `radius` tiles every way and
## no path across it: a fence over a path would shut the way through.
static func _find_spot(chunk: Chunk, radius: int) -> Vector2i:
	var tiles := WorldGenerator.CHUNK_TILES
	var start := Vector2i(tiles / 2, tiles / 2)
	for ring in range(0, tiles / 2):
		for dz in range(-ring, ring + 1):
			for dx in range(-ring, ring + 1):
				if maxi(absi(dx), absi(dz)) != ring:
					continue
				var at := start + Vector2i(dx, dz)
				if DungeonEntrance._fits(chunk, at, radius, true):
					return at
	return Vector2i(-1, -1)


## Everything, in the yard's own space: the gate at +z, the crypt at -z.
func _build(reach: int, rng: RandomNumberGenerator) -> void:
	## An odd number of panels a side, so the arch takes the place of the middle one.
	var panels := reach if reach % 2 == 1 else reach - 1
	half = panels * PANEL * 0.5
	_fence(panels, rng)
	_crypt()
	_path(rng)
	_graves(rng)
	_corners(rng)
	if Season.current == Season.Kind.FALL:
		_harvest(rng)


func _fence(panels: int, rng: RandomNumberGenerator) -> void:
	## Each side: where it starts, which way it runs, and how its panels are turned.
	var sides: Array = [
		[Vector3(-half, 0, half), Vector3.RIGHT, 0.0],
		[Vector3(-half, 0, -half), Vector3.RIGHT, 0.0],
		[Vector3(-half, 0, -half), Vector3.BACK, PI * 0.5],
		[Vector3(half, 0, -half), Vector3.BACK, PI * 0.5],
	]
	var gate := (panels - 1) / 2
	for number in sides.size():
		var side: Array = sides[number]
		var start: Vector3 = side[0]
		var along: Vector3 = side[1]
		for panel in panels:
			if number == 0 and panel == gate:
				continue
			var model := "fence_broken" if rng.randf() < BROKEN_SHARE else "fence"
			_put(model, start + along * (panel + 0.5) * PANEL, side[2], 2.0)
		for post in range(1, panels):
			if number == 0 and (post == gate or post == gate + 1):
				continue
			var model := "fence_pillar_broken" if rng.randf() < BROKEN_SHARE else "fence_pillar"
			_put(model, start + along * post * PANEL, 0.0, 0.5)
	for corner: Vector3 in [Vector3(-half, 0, -half), Vector3(half, 0, -half),
			Vector3(-half, 0, half), Vector3(half, 0, half)]:
		_put("fence_pillar", corner, 0.0, 0.5)
	_put("arch", Vector3(0, 0, half), 0.0, 4.0)
	## Solid all the way round but for the arch.
	var length := half * 2.0
	KayKit.solid(self, Vector3(length, FENCE_HEIGHT, 0.4), Vector3(0, 0, -half))
	KayKit.solid(self, Vector3(0.4, FENCE_HEIGHT, length), Vector3(-half, 0, 0))
	KayKit.solid(self, Vector3(0.4, FENCE_HEIGHT, length), Vector3(half, 0, 0))
	var wing := half - PANEL * 0.5
	for sign: float in [-1.0, 1.0]:
		KayKit.solid(self, Vector3(wing, FENCE_HEIGHT, 0.4),
				Vector3(sign * (PANEL * 0.5 + wing * 0.5), 0, half))
		KayKit.solid(self, Vector3(0.7, 4.0, 0.76), Vector3(sign * 1.75, 0, half))
		## A lantern on a post either side of the way in, its arm over the path.
		var post := _put("post_lantern", Vector3(sign * 3.4, 0, half + 1.2), -sign * PI * 0.5, 1.2)
		if post != null:
			_glow(post, Vector3(0, 2.35, 1.0))


func _crypt() -> void:
	var at := Vector3(0, 0, -half + 5.0)
	_put("crypt", at, 0.0, 5.0)
	KayKit.solid(self, Vector3(5.6, 6.0, 7.6), at)
	for sign: float in [-1.0, 1.0]:
		var lantern := _put("lantern_standing", at + Vector3(sign * 2.2, 0, 4.6), 0.0, 0.4)
		if lantern != null:
			_glow(lantern, Vector3(0, 0.45, 0))
	var coffin := _put("coffin", at + Vector3(-4.9, 0, 0.5), 0.25, 1.5)
	if coffin != null:
		KayKit.solid(self, Vector3(1.8, 1.2, 2.8), coffin.position, coffin.rotation.y)
	_put("plaque_candles", at + Vector3(4.9, 0, 0.5), 0.0, 1.0)


## Cobbles from just outside the arch to the crypt's door.
func _path(rng: RandomNumberGenerator) -> void:
	var z := half + 1.6
	while z > -half + 9.6:
		_put(PATHS[rng.randi_range(0, PATHS.size() - 1)], Vector3(rng.randf_range(-0.12, 0.12), 0.01, z),
				rng.randi_range(0, 3) * PI * 0.5, 0.5)
		z -= 1.9


## Rows of graves either side of the path, heads away from the gate.
func _graves(rng: RandomNumberGenerator) -> void:
	var total := 0.0
	for entry: Array in HEADSTONES:
		total += entry[1]
	var z := half - 4.5
	while z >= -half + 3.0:
		var x := 4.0
		while x <= half - 2.5:
			for sign: float in [-1.0, 1.0]:
				## Not in the crypt, nor against its walls.
				if x < 6.5 and z < -half + 10.5:
					continue
				if rng.randf() > GRAVE_SHARE:
					continue
				_grave(Vector3(sign * x, 0, z), _pick(HEADSTONES, total, rng), rng)
			x += GRAVE_PITCH.x
		z -= GRAVE_PITCH.y


func _grave(at: Vector3, model: String, rng: RandomNumberGenerator) -> void:
	var turn := rng.randf_range(-0.14, 0.14)
	var head := at + Vector3(0, 0, -1.3)
	var stone := _put(model, head, turn, 0.8)
	if stone == null:
		return
	graves.append(stone)
	var size := KayKit.bounds_of(KayKit.halloween(model)).size
	KayKit.solid(self, Vector3(size.x * 0.9, size.y * 0.9, maxf(size.z * 0.9, 0.3)), head, turn)
	if rng.randf() < 0.55:
		_put("floor_dirt_small", at + Vector3(0, 0.02, 0.35), turn, 0.5)
	if rng.randf() < 0.35:
		var offering := OFFERINGS[rng.randi_range(0, OFFERINGS.size() - 1)]
		var lift := 0.14 if offering.begins_with("bone") else 0.05
		_put(offering, at + Vector3(rng.randf_range(-0.6, 0.6), lift, rng.randf_range(-0.4, 0.6)),
				rng.randf() * TAU, 0.3)


## A dead tree in each back corner, a bench by the gate, bones here and there.
func _corners(rng: RandomNumberGenerator) -> void:
	for sign: float in [-1.0, 1.0]:
		var at := Vector3(sign * (half - 2.0), 0, -half + 2.0)
		var tree := _put("tree_dead_large" if sign < 0.0 else "tree_dead_medium", at,
				rng.randf() * TAU, 3.0)
		if tree != null:
			tree.scale = Vector3.ONE * 1.5
			KayKit.solid(self, Vector3(0.6, 4.0, 0.6), at)
		_put("post_skull", Vector3(sign * (half - 1.2), 0, half - 1.2), PI + sign * PI * 0.25, 1.2)
	var bench := _put("bench", Vector3(2.4, 0, half - 2.6), PI * 0.5, 0.8)
	if bench != null:
		KayKit.solid(self, Vector3(0.7, 0.5, 1.9), bench.position)
	for _bone in 7:
		var at := Vector3(rng.randf_range(-half + 1.5, half - 1.5), 0, rng.randf_range(-half + 1.5, half - 1.5))
		## Off the path and out of the crypt.
		if absf(at.x) < 1.6 or (absf(at.x) < 4.0 and at.z < -half + 9.5):
			continue
		var model: String = ["bone_A", "bone_B", "bone_C", "skull", "ribcage"][rng.randi_range(0, 4)]
		at.y = {"skull": 0.0, "ribcage": 0.36}.get(model, 0.14)
		_put(model, at, rng.randf() * TAU, 0.3)


## In the fall: pumpkins inside the gate, and a scarecrow keeping watch.
func _harvest(rng: RandomNumberGenerator) -> void:
	var kinds: Array[String] = ["pumpkin_orange", "pumpkin_orange_small", "pumpkin_yellow",
			"pumpkin_yellow_small", "pumpkin_orange_jackolantern", "pumpkin_yellow_jackolantern"]
	for _pumpkin in 6:
		var x := rng.randf_range(2.0, half - 1.5) * (1.0 if rng.randf() < 0.5 else -1.0)
		_put(kinds[rng.randi_range(0, kinds.size() - 1)],
				Vector3(x, 0, half - rng.randf_range(1.2, 2.4)), rng.randf() * TAU, 0.5)
	var crow := _put("scarecrow", Vector3(-(half - 2.6), 0, half - 6.5), 0.4, 1.2)
	if crow != null:
		KayKit.solid(self, Vector3(0.4, 2.2, 0.4), crow.position)


static func _pick(table: Array, total: float, rng: RandomNumberGenerator) -> String:
	var roll := rng.randf() * total
	for entry: Array in table:
		roll -= entry[1]
		if roll <= 0.0:
			return entry[0]
	return table[-1][0]


## One of the kit's models, with a draw distance to suit how big it is.
func _put(model: String, at: Vector3, turn: float, radius: float) -> Node3D:
	var node := KayKit.put(self, KayKit.halloween(model), at, turn)
	if node != null:
		Culling.apply_prop_range(node, radius)
	return node


## A lantern's flame: a small bright ball that needs no light of its own.
static func _glow(lantern: Node3D, at: Vector3) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = LANTERN_GLOW
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ball := SphereMesh.new()
	ball.radius = 0.13
	ball.height = 0.3
	ball.radial_segments = 6
	ball.rings = 3
	ball.material = material
	var flame := MeshInstance3D.new()
	flame.mesh = ball
	flame.position = at
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flame.visibility_range_end = 90.0
	lantern.add_child(flame)
