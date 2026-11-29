class_name DungeonEntrance
extends Node3D

## The way into one of the eight dungeons, standing somewhere on the map.
##
## Each is built by its chunk, last, from the seed (Entrance_<dungeon id>), so it is the same node
## on every machine. Some are there to be walked into from the start -- the town well, the two
## temples' buildings, the cave in the heart of a forest grove, and the portal on the lake bed --
## and three are secrets: a marked rock in the desert hides a stairwell (lift it), a great tree
## in the fields has a door in its trunk (hit it), and a cracked wall in the plains gives way to a
## bomb. Revealing one is the host's call, sent to everyone and kept in a saved world.
##
## The node faces its door down local +z: the door is at `door_local`, and someone leaving the
## dungeon comes out at `exit_local`, a few steps in front of it. Nothing is pressed to go in:
## walking into the doorway is going through it (walked_into).

## CAVE is not one of the eight: a door in a cliff, to a small room (CaveRoom). See place_caves.
## HOUSE neither: the house in town, whose door leads to its inside (HouseRoom). See place_house.
## STORE is the shop in town, the same building under a blue roof with a sign over the door,
## whose inside is the shopkeeper's (ShopRoom).
enum Kind { WELL, ROCK, TREE, WALL, BUILDING, GROVE, LAKE, CAVE, HOUSE, STORE }

const GROUP := &"dungeon_entrances"
## Which kind of entrance each dungeon has.
const KINDS: Dictionary = {
	&"well": Kind.WELL, &"desert": Kind.ROCK, &"fields": Kind.TREE, &"plains": Kind.WALL,
	&"forest": Kind.GROVE, &"temple_low": Kind.BUILDING, &"temple_high": Kind.BUILDING,
	&"lake": Kind.LAKE,
}
## How close to the lake portal a diver has to get, across and above it.
const PORTAL_REACH := 2.8
const PORTAL_ABOVE := 1.8
## The town well: how deep its shaft goes below the ground, the shaft's radius, how far out
## and how high its wall stands, and how far down the shaft someone has to have dropped to be
## through the portal at the bottom.
const WELL_DEPTH := 4.0
const WELL_INNER := 1.0
const WELL_OUTER := 1.5
const WELL_WALL := 1.0
const WELL_DROP := 1.5
## How far off a blow or a blast still finds the tree trunk or the cracked wall.
const TRUNK_RADIUS := 1.6
const WALL_REACH := 2.4
## How far out from the wall entrance's middle the cracked masonry's face stands.
const WALL_FACE := 4.3

const ART := "res://art/"
const CRYPT := ART + "kenney_graveyard-kit_5/Models/GLB format/crypt-large.glb"
const CRYPT_DOOR := ART + "kenney_graveyard-kit_5/Models/GLB format/crypt-large-door.glb"
const CRYPT_ROOF := ART + "kenney_graveyard-kit_5/Models/GLB format/crypt-large-roof.glb"
const OBELISK := ART + "kenney_graveyard-kit_5/Models/GLB format/pillar-obelisk.glb"
const COLUMN := ART + "kenney_graveyard-kit_5/Models/GLB format/column-large.glb"
const GREAT_TREE := ART + "kenney_fantasy-town-kit_2/Models/GLB format/tree-high-round.glb"
const MOUND := ART + "kenney_fantasy-town-kit_2/Models/GLB format/rock-large.glb"
const CRACKED_WALL := ART + "kenney_graveyard-kit_5/Models/GLB format/stone-wall-damaged.glb"
const GROVE_TREE := ART + "kenney_survival-kit/Models/GLB format/tree-tall.glb"
const CAVE_MOUTH := ART + "kenney_modular-cave-kit_1/Models/GLB format/gate-rock.glb"
const SAND_ROCK := ART + "kenney_survival-kit/Models/GLB format/rock-sand-a.glb"
const DOOR_GATE := ART + "kenney_modular-dungeon-kit_1/Models/GLB format/gate-door.glb"

const STONE := Color(0.58, 0.56, 0.52)
const DARK := Color(0.03, 0.03, 0.05)
const WOOD := Color(0.42, 0.28, 0.16)
const PORTAL_GLOW := Color(0.35, 0.95, 1.0)

## Footprint, in tiles from the centre, that each kind keeps clear around itself.
const FOOTPRINT: Dictionary = {
	Kind.WELL: 2, Kind.TREE: 3, Kind.WALL: 5, Kind.BUILDING: 5, Kind.GROVE: 7, Kind.HOUSE: 4,
	Kind.STORE: 4,
}
## The house in town: how wide, how high to the eaves and how deep it stands, how much higher
## its ridge is, and how far its roof overhangs. Three of the restaurant kit's walls across the
## front and two down each side.
const HOUSE_SIZE := Vector3(12.0, 4.0, 8.0)
const HOUSE_RIDGE := 3.0
const HOUSE_EAVES := 0.7
## How far the house keeps from the well and from any door in a cliff, in metres.
const HOUSE_APART := 16.0
const HOUSE_FRONT: Array[String] = ["wall_window_closed_curtains_red", "wall_doorway",
		"wall_window_closed_curtains_red"]
const HOUSE_BACK: Array[String] = ["wall", "wall_window_closed", "wall"]
const HOUSE_SIDE: Array[String] = ["wall_window_closed", "wall"]
const PLASTER := Color(0.86, 0.8, 0.68)
const ROOF := Color(0.6, 0.25, 0.2)
## The shop's front and roof, and how far it keeps from the house.
const STORE_FRONT: Array[String] = ["wall_window_closed_curtains_green", "wall_doorway",
		"wall_window_closed_curtains_green"]
const STORE_ROOF := Color(0.22, 0.38, 0.55)
const STORE_APART := 20.0

## A door in a cliff: how many a chunk has at most, how far apart they keep (in tiles), how tall
## the cliff has to stand (in steps), and the doorway's shape -- an arch, straight sides this
## far either side of the middle and this high under a half-circle, cut this deep into the rock.
## Walking this far into it is going through it; nothing has to be pressed.
const CAVES_PER_CHUNK := 1
const CAVE_APART := 9
const CAVE_CLIFF_STEPS := 2
const CAVE_HALF_WIDTH := 0.85
const CAVE_STRAIGHT := 1.35
const CAVE_DEPTH := 1.7
const CAVE_STEP_IN := 0.55
## How far proud of the rock the cracked stone over a hidden one stands (and the doorway
## itself, on a cliff that could not be cut).
const CAVE_PROUD := 0.05
## One door in three is hidden behind cracked rock, as well as every heart and every shop.
const CAVE_HIDDEN_SHARE := 0.34
## How far from a cracked door a bomb still opens it.
const CAVE_BLAST_REACH := 1.6
const CRACK_TEXTURE_SIZE := 128

## The cracked rock's picture. Kept as an image, not a texture: nothing static holds a rendering
## resource past shutdown.
static var _crack_image: Image

var dungeon_id: StringName = &""
var kind: Kind = Kind.WELL
var revealed: bool = false
## Something to be found: hidden until it is revealed, and a saved world remembers that it was.
var secret: bool = false
## For a cave: what is behind the door (CaveRoom.Kind), and which of its chunk's doors it is.
var cave_kind: int = -1
var cave_number: int = 0
## For a cave: whether the doorway is cut into the cliff, with a way in behind it. If the cliff
## could not be cut it is a dark arch on the rock's face instead. For the well: whether the
## ground under it is cut away for its shaft.
var carved: bool = false
var door_local := Vector3.ZERO
var exit_local := Vector3(0.0, 0.0, 3.0)
## Going in is walking in: anyone whose feet come within `walk_radius` of `walk_local` (measured
## on the flat) goes through. It is set so that takes walking right up to the doorway, and so
## that `exit_local`, where they come back out, is well clear of it. (A cave's doorway has a
## shape of its own: mouth_at.)
var walk_local := Vector3.ZERO
var walk_radius := 0.8
## How far below and above `walk_local` still counts.
var walk_below := 1.0
var walk_above := 2.5

var _chunk: Chunk
## Shown once revealed (the doorway in the trunk, the hole in the wall).
var _secret_parts: Array[Node3D] = []
## Gone once revealed (the cracked wall, the lid over the stairwell), with their colliders.
var _cover_parts: Array[Node] = []
## The desert's marked rock: its index among the chunk's props, so the glove can lift it.
var _rock_index: int = -1


# --- placing ---------------------------------------------------------------------------------

## Builds the entrance to dungeon `id` in `chunk`, somewhere fitting, and returns it; null if
## nowhere was found (the tests make sure that never happens).
static func place(chunk: Chunk, id: StringName) -> DungeonEntrance:
	var entrance := DungeonEntrance.new()
	entrance.name = "Entrance_%s" % id
	entrance.dungeon_id = id
	entrance.kind = KINDS.get(id, Kind.WELL)
	entrance._chunk = chunk
	var rng := GameState.chunk_rng(chunk.index + 9000)
	match entrance.kind:
		Kind.ROCK:
			var well := chunk.terrain.stairwell
			if well.size == Vector2i.ZERO:
				return null
			chunk.add_child(entrance)
			## At the stairwell's far wall, facing back up it (-z).
			var tile := ChunkMesher.TILE_SIZE
			entrance.position = Vector3((well.position.x + well.size.x * 0.5) * tile,
					ChunkMesher.height_to_world(chunk.terrain.base_level - WorldGenerator.STAIRWELL_DEPTH),
					(well.position.y + well.size.y) * tile)
			entrance.rotation.y = PI
		Kind.LAKE:
			var half := WorldGenerator.CHUNK_TILES / 2
			chunk.add_child(entrance)
			entrance.position = chunk.tile_surface(half, half)
		_:
			var spot := _find_spot(chunk, entrance.kind, id, rng)
			if spot.x < 0:
				entrance.free()
				return null
			chunk.add_child(entrance)
			entrance.position = chunk.tile_surface(spot.x, spot.y)
			entrance.rotation.y = rng.randi_range(0, 3) * PI * 0.5
			var radius: int = FOOTPRINT[entrance.kind]
			chunk.clear_props_within(spot, radius + 1)
			for child in chunk.get_children():
				if child is Torch and (child as Torch).position.distance_to(chunk.tile_surface(spot.x, spot.y)) \
						< (radius + 1.5) * ChunkMesher.TILE_SIZE:
					child.free()
			chunk._mark_occupied(spot.x, spot.y, radius + 1)
			## The well stands over a shaft, sunk through the tile under it.
			if entrance.kind == Kind.WELL:
				entrance.carved = chunk.cut_hole(spot)
	entrance.secret = entrance.kind in [Kind.ROCK, Kind.TREE, Kind.WALL]
	entrance.add_to_group(GROUP)
	entrance._build()
	return entrance


## Cuts doors into `chunk`'s cliffs, where there are cliffs fit for them, and returns them: up to
## CAVES_PER_CHUNK, each a black half-circle at the foot of a straight stretch of cliff two steps
## high or more, with level ground in front. From a generator of their own, and after everything
## else in the chunk, so they move nothing that was already placed.
static func place_caves(chunk: Chunk) -> Array[DungeonEntrance]:
	var made: Array[DungeonEntrance] = []
	var rng := GameState.chunk_rng(chunk.index + 9500)
	var spots := cave_spots(chunk)
	## Shuffled by the seed, so which cliffs get doors differs from world to world.
	for index in range(spots.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var held: Array = spots[index]
		spots[index] = spots[other]
		spots[other] = held
	var taken: Array[Vector2i] = []
	for spot: Array in spots:
		if made.size() >= CAVES_PER_CHUNK:
			break
		var tile: Vector2i = spot[0]
		var into: Vector2i = spot[1]
		var near := false
		for other in taken:
			near = near or maxi(absi(other.x - tile.x), absi(other.y - tile.y)) < CAVE_APART
		if near:
			continue
		taken.append(tile)
		var number := made.size()
		var entrance := DungeonEntrance.new()
		entrance.dungeon_id = CaveRoom.cave_id(chunk.index, number)
		entrance.name = "Entrance_%s" % entrance.dungeon_id
		entrance.kind = Kind.CAVE
		entrance.cave_number = number
		entrance.cave_kind = CaveRoom.kind_for(chunk.index, number)
		entrance.secret = entrance.cave_kind in [CaveRoom.Kind.HEART, CaveRoom.Kind.SHOP] \
				or rng.randf() < CAVE_HIDDEN_SHARE
		entrance._chunk = chunk
		chunk.add_child(entrance)
		## On the foot of the cliff, in the middle of the tile's edge, facing out from the rock.
		var tile_size := ChunkMesher.TILE_SIZE
		entrance.position = Vector3((tile.x + 0.5 + into.x * 0.5) * tile_size,
				ChunkMesher.height_to_world(chunk.terrain.level(tile.x, tile.y)),
				(tile.y + 0.5 + into.y * 0.5) * tile_size)
		entrance.rotation.y = atan2(-float(into.x), -float(into.y))
		chunk.clear_props_within(tile, 1)
		for child in chunk.get_children():
			if child is Torch and (child as Torch).position.distance_to(entrance.position) < 3.0:
				child.free()
		chunk._mark_occupied(tile.x, tile.y, 1)
		entrance.add_to_group(GROUP)
		entrance.carved = chunk.cut_doorway(Vector2(entrance.position.x, entrance.position.z),
				Vector3(-into.x, 0.0, -into.y), CAVE_HALF_WIDTH, CAVE_STRAIGHT)
		entrance._build()
		made.append(entrance)
	return made


## Builds the house in town, facing south so its door is seen from where the camera sits, and
## returns it; null if there is nowhere flat enough. From a generator of its own and after
## everything the seed places, like the caves.
##
## `store` builds the shop instead (Kind.STORE): the same, from another generator, and clear of
## the house as well.
static func place_house(chunk: Chunk, store: bool = false) -> DungeonEntrance:
	var rng := GameState.chunk_rng(chunk.index + (9950 if store else 9900))
	var tiles := WorldGenerator.CHUNK_TILES
	var radius: int = FOOTPRINT[Kind.HOUSE]
	var start := Vector2i(tiles / 2 + rng.randi_range(-8, 8), tiles / 2 + rng.randi_range(-8, 8))
	var spot := Vector2i(-1, -1)
	## Off the paths if it can be, and well clear of the well and of any door in a cliff.
	for off_paths: bool in [true, false]:
		for ring in range(0, tiles / 2):
			for dz in range(-ring, ring + 1):
				for dx in range(-ring, ring + 1):
					if spot.x >= 0 or maxi(absi(dx), absi(dz)) != ring:
						continue
					var at := start + Vector2i(dx, dz)
					if not _fits(chunk, at, radius, off_paths):
						continue
					var here := chunk.tile_surface(at.x, at.y)
					var clear := chunk.entrance == null \
							or here.distance_to(chunk.entrance.position) > HOUSE_APART
					for door in chunk.caves:
						clear = clear and here.distance_to(door.position) > HOUSE_APART
					if store and chunk.house != null:
						clear = clear and here.distance_to(chunk.house.position) > STORE_APART
					if clear:
						spot = at
	if spot.x < 0:
		return null
	var entrance := DungeonEntrance.new()
	entrance.dungeon_id = ShopRoom.store_id(chunk.index) if store else HouseRoom.house_id(chunk.index)
	entrance.name = "Entrance_%s" % entrance.dungeon_id
	entrance.kind = Kind.STORE if store else Kind.HOUSE
	entrance._chunk = chunk
	chunk.add_child(entrance)
	entrance.position = chunk.tile_surface(spot.x, spot.y)
	chunk.clear_props_within(spot, radius + 1)
	for child in chunk.get_children():
		if child is Torch and (child as Torch).position.distance_to(entrance.position) \
				< (radius + 1.5) * ChunkMesher.TILE_SIZE:
			child.free()
	chunk._mark_occupied(spot.x, spot.y, radius + 1)
	entrance.add_to_group(GROUP)
	entrance._build()
	return entrance


## Every place in `chunk` a cave door could go: [the tile to stand on, the step into the cliff].
static func cave_spots(chunk: Chunk) -> Array:
	var found: Array = []
	var terrain := chunk.terrain
	for z in terrain.size:
		for x in terrain.size:
			for into: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				if _cave_fits(chunk, Vector2i(x, z), into):
					found.append([Vector2i(x, z), into])
	return found


## Whether the cliff `into` from `tile` can take a door: three tiles of it in a row, all flat and
## at least CAVE_CLIFF_STEPS above three tiles of flat, dry, open ground you can walk to, with
## two more tiles of the same ground behind you as you face it.
static func _cave_fits(chunk: Chunk, tile: Vector2i, into: Vector2i) -> bool:
	var terrain := chunk.terrain
	if not terrain.in_bounds(tile.x, tile.y) or terrain.reach[tile.y * terrain.size + tile.x] == 0:
		return false
	var level := terrain.level(tile.x, tile.y)
	if level < terrain.base_level:
		return false
	var along := Vector2i(into.y, into.x)
	for side in [-1, 0, 1]:
		for back in [0, 1, 2]:
			var low: Vector2i = tile + along * side - into * back
			if not _cave_ground(chunk, low, level):
				return false
		var high: Vector2i = tile + along * side + into
		if not terrain.in_bounds(high.x, high.y) or terrain.is_hole(high.x, high.y) \
				or terrain.slopes[high.y * terrain.size + high.x] != 0 \
				or terrain.level(high.x, high.y) < level + CAVE_CLIFF_STEPS:
			return false
	for chest in chunk.chests:
		var at := Vector2i((chest.position / ChunkMesher.TILE_SIZE).x, (chest.position / ChunkMesher.TILE_SIZE).z)
		if maxi(absi(at.x - tile.x), absi(at.y - tile.y)) <= 2:
			return false
	if chunk.shop != null and chunk.shop.position.distance_to(chunk.tile_surface(tile.x, tile.y)) < 9.0:
		return false
	if chunk.entrance != null \
			and chunk.entrance.position.distance_to(chunk.tile_surface(tile.x, tile.y)) < 14.0:
		return false
	return true


static func _cave_ground(chunk: Chunk, tile: Vector2i, level: int) -> bool:
	var terrain := chunk.terrain
	if not terrain.in_bounds(tile.x, tile.y) or terrain.rim(tile.x, tile.y) < WorldGenerator.BORDER:
		return false
	var index := tile.y * terrain.size + tile.x
	return terrain.heights[index] == level and terrain.slopes[index] == 0 \
			and terrain.reserved[index] == 0 and terrain.water[index] == 0 \
			and not chunk.is_arena_tile(tile.x, tile.y)


## Flat, open ground at the chunk's own level, clear of ramps, water, chests and the rim, with the
## whole footprint around it; scenery standing there is cleared away. The well goes beside the
## shop, everything else near the middle of its chunk.
static func _find_spot(chunk: Chunk, which: Kind, id: StringName, rng: RandomNumberGenerator) -> Vector2i:
	var tiles := WorldGenerator.CHUNK_TILES
	var radius: int = FOOTPRINT[which]
	var start := Vector2i(tiles / 2 + rng.randi_range(-10, 10), tiles / 2 + rng.randi_range(-10, 10))
	if id == &"well" and chunk.shop != null:
		start = Vector2i((chunk.shop.position / ChunkMesher.TILE_SIZE).x,
				(chunk.shop.position / ChunkMesher.TILE_SIZE).z)
	## Off the paths if it can be.
	for off_paths in [true, false]:
		for ring in range(0, tiles / 2):
			for dz in range(-ring, ring + 1):
				for dx in range(-ring, ring + 1):
					if maxi(absi(dx), absi(dz)) != ring:
						continue
					var at := start + Vector2i(dx, dz)
					if _fits(chunk, at, radius, off_paths):
						return at
	return Vector2i(-1, -1)


static func _fits(chunk: Chunk, at: Vector2i, radius: int, off_paths: bool = false) -> bool:
	var terrain := chunk.terrain
	if not terrain.in_bounds(at.x, at.y) or terrain.reach[at.y * terrain.size + at.x] == 0:
		return false
	for z in range(at.y - radius, at.y + radius + 1):
		for x in range(at.x - radius, at.x + radius + 1):
			if not terrain.in_bounds(x, z) or terrain.rim(x, z) < WorldGenerator.BORDER:
				return false
			var index := z * terrain.size + x
			if terrain.heights[index] != terrain.base_level or terrain.slopes[index] != 0 \
					or terrain.reserved[index] != 0 or terrain.water[index] != 0 \
					or chunk.is_arena_tile(x, z):
				return false
			if off_paths and terrain.path[index] != 0:
				return false
	## Clear of the shop, which is not scenery to be swept aside.
	if chunk.shop != null:
		var middle := Vector2((at.x + 0.5) * ChunkMesher.TILE_SIZE, (at.y + 0.5) * ChunkMesher.TILE_SIZE)
		if middle.distance_to(Vector2(chunk.shop.position.x, chunk.shop.position.z)) \
				< 6.0 + radius * ChunkMesher.TILE_SIZE:
			return false
	for chest in chunk.chests:
		var tile := Vector2i((chest.position / ChunkMesher.TILE_SIZE).x, (chest.position / ChunkMesher.TILE_SIZE).z)
		if absi(tile.x - at.x) <= radius + 1 and absi(tile.y - at.y) <= radius + 1:
			return false
	return true


# --- building --------------------------------------------------------------------------------

func _build() -> void:
	match kind:
		Kind.WELL:
			_build_well()
		Kind.ROCK:
			_build_stairwell()
		Kind.TREE:
			_build_tree()
		Kind.WALL:
			_build_wall()
		Kind.BUILDING:
			if dungeon_id == &"temple_high":
				_build_tower()
			else:
				_build_crypt()
		Kind.GROVE:
			_build_grove()
		Kind.LAKE:
			_build_portal()
		Kind.CAVE:
			_build_cave()
		Kind.HOUSE, Kind.STORE:
			_build_house()
	if kind in [Kind.WELL, Kind.BUILDING, Kind.GROVE, Kind.LAKE, Kind.HOUSE, Kind.STORE] \
			or (kind == Kind.CAVE and not secret):
		_apply_reveal(false)


## The town well: a ring of stone under a little roof, over a shaft sunk through the ground
## with a portal glowing at the bottom. Jumping in is going through it.
func _build_well() -> void:
	for side in [-1.0, 1.0]:
		var post := BoxMesh.new()
		post.size = Vector3(0.22, 3.2, 0.22)
		_part(post, WOOD, Vector3(side * 1.3, 2.5, 0))
	## High enough to jump in under.
	var roof := PrismMesh.new()
	roof.size = Vector3(3.4, 1.0, 2.2)
	_part(roof, Color(0.55, 0.25, 0.2), Vector3(0, 4.5, 0)).rotation.y = PI * 0.5
	var beam := CylinderMesh.new()
	beam.top_radius = 0.08
	beam.bottom_radius = 0.08
	beam.height = 2.6
	_part(beam, WOOD, Vector3(0, 3.7, 0)).rotation.z = PI * 0.5
	door_local = Vector3(0, 0.6, 0)
	exit_local = Vector3(0, 0, 2.8)
	if not carved:
		## No shaft could be sunk here: a well with water in it, gone into by walking up to it.
		var ring := CylinderMesh.new()
		ring.top_radius = WELL_OUTER - 0.1
		ring.bottom_radius = WELL_OUTER
		ring.height = WELL_WALL
		ring.radial_segments = 16
		_part(ring, STONE, Vector3(0, WELL_WALL * 0.5, 0))
		var water := CylinderMesh.new()
		water.top_radius = WELL_INNER
		water.bottom_radius = WELL_INNER
		water.height = 0.04
		water.radial_segments = 16
		_part(water, DARK, Vector3(0, WELL_WALL - 0.01, 0), true)
		_solid(_cylinder_shape(WELL_OUTER, WELL_WALL), Vector3(0, WELL_WALL * 0.5, 0))
		walk_local = Vector3.ZERO
		walk_radius = WELL_OUTER + 0.6
		return
	## The wall, lit like any stone, and the shaft under it, which goes down into the dark.
	var wall := MeshInstance3D.new()
	wall.name = "Wall"
	wall.mesh = well_wall()
	var stone := StandardMaterial3D.new()
	stone.vertex_color_use_as_albedo = true
	stone.vertex_color_is_srgb = PostProcess.linear_light()
	wall.material_override = stone
	add_child(wall)
	var shaft := MeshInstance3D.new()
	shaft.name = "Shaft"
	shaft.mesh = well_shaft()
	var unlit := StandardMaterial3D.new()
	unlit.vertex_color_use_as_albedo = true
	unlit.vertex_color_is_srgb = PostProcess.linear_light()
	unlit.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shaft.material_override = unlit
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shaft)
	## The portal on the shaft's floor.
	var ring := TorusMesh.new()
	ring.inner_radius = WELL_INNER * 0.62
	ring.outer_radius = WELL_INNER * 0.86
	ring.rings = 20
	_part(ring, PORTAL_GLOW, Vector3(0, -WELL_DEPTH + 0.12, 0), true).name = "Portal"
	var swirl := CylinderMesh.new()
	swirl.top_radius = WELL_INNER * 0.66
	swirl.bottom_radius = WELL_INNER * 0.66
	swirl.height = 0.05
	swirl.radial_segments = 20
	_part(swirl, Color(0.1, 0.3, 0.55), Vector3(0, -WELL_DEPTH + 0.08, 0), true)
	var light := OmniLight3D.new()
	light.light_color = PORTAL_GLOW
	light.light_energy = 1.6
	light.omni_range = WELL_DEPTH + 1.0
	light.position = Vector3(0, -WELL_DEPTH + 0.8, 0)
	add_child(light)
	## Stone all the way round, from the shaft's floor to the top of the wall, and a floor: the
	## ground itself is a skin with a hole in it.
	var sides := 8
	var thick := WELL_OUTER - WELL_INNER
	var tall := WELL_DEPTH + WELL_WALL
	for index in sides:
		var angle := TAU * index / sides
		var body := _solid(_box_shape(Vector3((WELL_OUTER + 0.1) * 2.0 * tan(PI / sides), tall, thick)),
				Vector3(sin(angle), 0.0, cos(angle)) * (WELL_INNER + thick * 0.5)
				+ Vector3.UP * (WELL_WALL - tall * 0.5))
		body.rotation.y = angle
	_solid(_cylinder_shape(WELL_OUTER, 0.5), Vector3(0, -WELL_DEPTH - 0.25, 0))
	walk_local = Vector3(0, -WELL_DEPTH, 0)
	walk_radius = WELL_INNER + 0.3
	walk_above = WELL_DEPTH - WELL_DROP


## The well's wall: sloping stone outside, a flat top to stand on, and the inside face down to
## the ground.
static func well_wall() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 20
	for step in steps:
		var a := Vector3(sin(TAU * step / steps), 0.0, cos(TAU * step / steps))
		var b := Vector3(sin(TAU * (step + 1) / steps), 0.0, cos(TAU * (step + 1) / steps))
		var out := (a + b).normalized()
		var top := Vector3.UP * WELL_WALL
		var lip := WELL_OUTER - 0.1
		_cave_quad(surface, [a * WELL_OUTER, b * WELL_OUTER, b * lip + top, a * lip + top],
				[STONE, STONE, STONE, STONE], out)
		_cave_quad(surface, [a * lip + top, b * lip + top, b * WELL_INNER + top, a * WELL_INNER + top],
				[STONE, STONE, STONE.darkened(0.1), STONE.darkened(0.1)], Vector3.UP)
		_cave_quad(surface, [a * WELL_INNER + top, b * WELL_INNER + top, b * WELL_INNER, a * WELL_INNER],
				[STONE.darkened(0.25), STONE.darkened(0.25), STONE.darkened(0.5), STONE.darkened(0.5)], -out)
	return surface.commit()


## The well's shaft, from the ground down: stone going to black, and a black floor.
static func well_shaft() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var steps := 20
	var dim := STONE.darkened(0.5)
	var down := Vector3.DOWN * WELL_DEPTH
	var fade := Vector3.DOWN * WELL_DEPTH * 0.7
	for step in steps:
		var a := Vector3(sin(TAU * step / steps), 0.0, cos(TAU * step / steps)) * WELL_INNER
		var b := Vector3(sin(TAU * (step + 1) / steps), 0.0, cos(TAU * (step + 1) / steps)) * WELL_INNER
		var inward := -(a + b).normalized()
		_cave_quad(surface, [a, b, b + fade, a + fade], [dim, dim, DARK, DARK], inward)
		_cave_quad(surface, [a + fade, b + fade, b + down, a + down], [DARK, DARK, DARK, DARK], inward)
		_cave_quad(surface, [down, a + down, b + down, b + down], [DARK, DARK, DARK, DARK], Vector3.UP)
	return surface.commit()


func _build_crypt() -> void:
	var scale := 4.0
	_model(CRYPT, scale, Vector3.ZERO)
	_model(CRYPT_DOOR, scale, Vector3(0, 0, 1.2 * scale))
	_model(CRYPT_ROOF, scale, Vector3(0, 1.0 * scale, 0))
	_solid(_box_shape(Vector3(1.85, 1.0, 2.4) * scale), Vector3(0, 0.5 * scale, 0))
	door_local = Vector3(0, 1.4, 1.2 * scale + 0.4)
	exit_local = Vector3(0, 0, 1.2 * scale + 3.0)
	walk_local = Vector3(0, 0, 1.2 * scale + 0.3)
	walk_radius = 0.85


## The highlands temple's shrine: the crypt kit's building, smaller, between two tall obelisks
## and behind a pair of columns, so it is not mistaken for the crypt down on the ground.
func _build_tower() -> void:
	var scale := 3.4
	_model(CRYPT, scale, Vector3.ZERO)
	_model(CRYPT_DOOR, scale, Vector3(0, 0, 1.2 * scale))
	_model(CRYPT_ROOF, scale, Vector3(0, 1.0 * scale, 0))
	_solid(_box_shape(Vector3(1.85, 1.0, 2.4) * scale), Vector3(0, 0.5 * scale, 0))
	for side in [-1.0, 1.0]:
		_model(OBELISK, 5.0, Vector3(side * 4.6, 0, 1.6))
		_solid(_cylinder_shape(0.9, 6.0), Vector3(side * 4.6, 3.0, 1.6))
		_model(COLUMN, 3.6, Vector3(side * 2.4, 0, 1.2 * scale + 2.4))
		_solid(_cylinder_shape(0.6, 4.0), Vector3(side * 2.4, 2.0, 1.2 * scale + 2.4))
	door_local = Vector3(0, 1.4, 1.2 * scale + 0.4)
	exit_local = Vector3(0, 0, 1.2 * scale + 3.6)
	walk_local = Vector3(0, 0, 1.2 * scale + 0.3)
	walk_radius = 0.85


func _build_tree() -> void:
	_model(GREAT_TREE, 6.0, Vector3.ZERO)
	var trunk := CylinderMesh.new()
	trunk.top_radius = 1.0
	trunk.bottom_radius = 1.5
	trunk.height = 6.0
	trunk.radial_segments = 14
	_part(trunk, Color(0.4, 0.27, 0.17), Vector3(0, 3.0, 0))
	var body := _solid(_cylinder_shape(TRUNK_RADIUS, 8.0), Vector3(0, 4.0, 0))
	body.collision_layer = Combatant.LAYER_SCENERY
	## The door in the trunk, hidden until the tree is struck.
	var doorway := BoxMesh.new()
	doorway.size = Vector3(1.3, 2.3, 0.3)
	_secret_parts.append(_part(doorway, DARK, Vector3(0, 1.15, 1.32), true))
	var frame := BoxMesh.new()
	frame.size = Vector3(1.6, 2.55, 0.2)
	_secret_parts.append(_part(frame, WOOD.darkened(0.3), Vector3(0, 1.27, 1.26)))
	for part in _secret_parts:
		part.visible = false
	door_local = Vector3(0, 1.0, 1.6)
	exit_local = Vector3(0, 0, 3.6)
	walk_local = Vector3(0, 0, TRUNK_RADIUS)
	walk_radius = 0.85


func _build_wall() -> void:
	## A boulder mound with a stretch of cracked masonry standing against its face. The kit's
	## wall sits behind its own origin (z -0.5..-0.3), so it is placed by where its face lands.
	_model(MOUND, 5.0, Vector3(0, 0, -1.5))
	_solid(_box_shape(Vector3(7.6, 5.0, 6.6)), Vector3(0, 2.5, -1.5))
	var doorway := BoxMesh.new()
	doorway.size = Vector3(2.4, 2.8, 0.4)
	var hole := _part(doorway, DARK, Vector3(0, 1.4, 2.4), true)
	hole.visible = false
	_secret_parts.append(hole)
	var depth := 4.4 * 1.6
	var wall := _model(CRACKED_WALL, 4.4, Vector3(0, 0, WALL_FACE + 0.3 * depth))
	wall.scale.z = depth
	_cover_parts.append(wall)
	_cover_parts.append(_solid(_box_shape(Vector3(4.4, 3.2, 1.4)), Vector3(0, 1.6, WALL_FACE - 0.7)))
	door_local = Vector3(0, 1.2, WALL_FACE + 0.4)
	exit_local = Vector3(0, 0, WALL_FACE + 2.8)
	## The hole in the mound behind where the masonry stood.
	walk_local = Vector3(0, 0, 2.6)
	walk_radius = 0.8


## A door in a cliff: an arched way in, cut into the rock and running back into the dark. A
## secret one is stopped up with cracked rock, which a bomb blows in.
func _build_cave() -> void:
	var rock := Season.cliff_color(_chunk.biome.id, _chunk.biome.cliff_color)
	var half := CAVE_HALF_WIDTH
	var top := CAVE_STRAIGHT + half
	if carved:
		var inside := MeshInstance3D.new()
		inside.name = "Inside"
		inside.mesh = cave_inside(rock.darkened(0.55),
				Season.ground_color(_chunk.biome.id, _chunk.biome.ground_color).darkened(0.6))
		## Unlit: out of the sun, and not tinted by the sky the way a shaded vault would be.
		var material := StandardMaterial3D.new()
		material.vertex_color_use_as_albedo = true
		material.vertex_color_is_srgb = PostProcess.linear_light()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		inside.material_override = material
		inside.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(inside)
		## Rock to walk on and between: the cliff itself is a skin with nothing behind it.
		var deep := CAVE_DEPTH + 0.4
		_solid(_box_shape(Vector3(half * 2.0 + 0.8, 0.5, deep)), Vector3(0, -0.25, -deep * 0.5))
		_solid(_box_shape(Vector3(half * 2.0 + 0.8, 0.4, deep)), Vector3(0, top + 0.2, -deep * 0.5))
		_solid(_box_shape(Vector3(half * 2.0 + 0.8, top, 0.4)), Vector3(0, top * 0.5, -CAVE_DEPTH - 0.2))
		for side in [-1.0, 1.0]:
			_solid(_box_shape(Vector3(0.4, top, deep)), Vector3(side * (half + 0.2), top * 0.5, -deep * 0.5))
	else:
		var door := _part(arch_face(half, CAVE_STRAIGHT), DARK, Vector3(0, 0, CAVE_PROUD), true)
		if secret:
			door.visible = false
			_secret_parts.append(door)
	if secret:
		var cracked := _part(arch_face(half, CAVE_STRAIGHT), rock.darkened(0.12),
				Vector3(0, 0, CAVE_PROUD + 0.01))
		(cracked.material_override as StandardMaterial3D).albedo_texture = crack_texture()
		_cover_parts.append(cracked)
		if carved:
			_cover_parts.append(_solid(_box_shape(Vector3(half * 2.0, top, 0.5)),
					Vector3(0, top * 0.5, -0.25)))
	door_local = Vector3(0, 1.0, 0.9)
	exit_local = Vector3(0, 0, 2.2)
	walk_local = Vector3(0, 0, -0.8)


## The house in town: the restaurant kit's walls under a tiled roof, on a stone footing, with a
## door standing open in the middle of its front. Walking in at the door is going in.
func _build_house() -> void:
	var half := HOUSE_SIZE * 0.5
	var footing := BoxMesh.new()
	footing.size = Vector3(HOUSE_SIZE.x + 0.8, 0.5, HOUSE_SIZE.z + 0.8)
	_part(footing, STONE.darkened(0.15), Vector3(0, -0.13, 0))
	## Each wall's outside is its -z side: the kit's walls are plastered for a room on their +z.
	var store := kind == Kind.STORE
	var roof := STORE_ROOF if store else ROOF
	var sides := [[STORE_FRONT if store else HOUSE_FRONT, Vector3(0, 0, half.z), PI], [HOUSE_BACK, Vector3(0, 0, -half.z), 0.0],
			[HOUSE_SIDE, Vector3(half.x, 0, 0), PI * 0.5], [HOUSE_SIDE, Vector3(-half.x, 0, 0), -PI * 0.5]]
	for side: Array in sides:
		var models: Array[String] = side[0]
		var basis := Basis(Vector3.UP, side[2])
		for index in models.size():
			var along := (index - (models.size() - 1) * 0.5) * 4.0
			KayKit.put(self, KayKit.restaurant(models[index]), side[1] + basis.x * along, side[2])
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			KayKit.put(self, KayKit.restaurant("pillar_B"), Vector3(x * half.x, 0, z * half.z))
	## The gable ends, and a roof of two slopes over them.
	var gable := PrismMesh.new()
	gable.size = Vector3(HOUSE_SIZE.x, HOUSE_RIDGE, HOUSE_SIZE.z + 0.3)
	_part(gable, PLASTER, Vector3(0, HOUSE_SIZE.y + HOUSE_RIDGE * 0.5, 0))
	var run := half.x + HOUSE_EAVES
	var pitch := atan2(HOUSE_RIDGE, half.x)
	var slope := BoxMesh.new()
	slope.size = Vector3(run / cos(pitch) + 0.2, 0.3, HOUSE_SIZE.z + HOUSE_EAVES * 2.0)
	for way in [-1.0, 1.0]:
		var middle := run * 0.5
		var tiles := _part(slope, roof, Vector3(way * middle,
				HOUSE_SIZE.y + HOUSE_RIDGE - middle * tan(pitch) + 0.2, 0))
		tiles.rotation.z = -way * pitch
	var ridge := BoxMesh.new()
	ridge.size = Vector3(0.6, 0.3, HOUSE_SIZE.z + HOUSE_EAVES * 2.0 + 0.2)
	_part(ridge, roof.darkened(0.25), Vector3(0, HOUSE_SIZE.y + HOUSE_RIDGE + 0.3, 0))
	var stack := BoxMesh.new()
	stack.size = Vector3(1.1, 3.0, 1.1)
	_part(stack, STONE, Vector3(half.x * 0.55, HOUSE_SIZE.y + HOUSE_RIDGE * 0.6, -half.z * 0.4))
	## Dark behind the doorway, and the door swung back against the wall beside it.
	var inside := BoxMesh.new()
	inside.size = Vector3(1.9, 3.0, 0.1)
	_part(inside, DARK, Vector3(0, 1.5, half.z - 0.3), true)
	KayKit.put(self, KayKit.restaurant("door_A"), Vector3(0.8, 0, half.z + 0.1), -PI * 0.5 - 0.6)
	if store:
		## A board over the door, hung out from the wall, saying what it is.
		var board := BoxMesh.new()
		board.size = Vector3(3.0, 1.0, 0.14)
		_part(board, WOOD, Vector3(0, 3.5, half.z + 0.3))
		var words := Label3D.new()
		words.name = "Sign"
		words.text = "SHOP"
		words.font_size = 128
		words.pixel_size = 0.0055
		words.outline_size = 24
		words.modulate = Color(1.0, 0.9, 0.6)
		words.position = Vector3(0, 3.5, half.z + 0.39)
		add_child(words)
	var body := _solid(_box_shape(Vector3(HOUSE_SIZE.x + 0.5, HOUSE_SIZE.y + HOUSE_RIDGE, HOUSE_SIZE.z + 0.5)),
			Vector3(0, (HOUSE_SIZE.y + HOUSE_RIDGE) * 0.5, 0))
	body.collision_layer = Combatant.LAYER_SCENERY
	door_local = Vector3(0, 1.2, half.z + 0.5)
	exit_local = Vector3(0, 0, half.z + 3.0)
	walk_local = Vector3(0, 0, half.z + 0.35)
	walk_radius = 0.8


## The outline of a cave's doorway, as seen from in front: up one side, over the arch and down
## the other, from (half_width, 0) to (-half_width, 0).
static func arch_outline(half_width: float, straight: float) -> PackedVector2Array:
	var points := PackedVector2Array([Vector2(half_width, 0.0)])
	for step in ChunkMesher.ARCH_STEPS + 1:
		var angle := PI * step / ChunkMesher.ARCH_STEPS
		points.append(Vector2(cos(angle) * half_width, straight + sin(angle) * half_width))
	points.append(Vector2(-half_width, 0.0))
	return points


## A doorway's shape as a flat face looking down +z: straight sides under a half-circle.
static func arch_face(half_width: float, straight: float) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outline := arch_outline(half_width, straight)
	var height := straight + half_width
	for index in outline.size() - 1:
		## Clockwise as seen from in front, which is the side Godot draws.
		for point: Vector2 in [Vector2.ZERO, outline[index + 1], outline[index]]:
			surface.set_normal(Vector3.BACK)
			surface.set_uv(Vector2(point.x / (half_width * 2.0) + 0.5, 1.0 - point.y / height))
			surface.add_vertex(Vector3(point.x, point.y, 0.0))
	return surface.commit()


## The inside of a carved doorway, from its mouth at z = 0 back to CAVE_DEPTH: walls and vault
## in `rock` and a floor in `ground`, both going to black on the way in, and black at the end.
static func cave_inside(rock: Color, ground: Color) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outline := arch_outline(CAVE_HALF_WIDTH, CAVE_STRAIGHT)
	var back := Vector3(0.0, 0.0, -CAVE_DEPTH)
	## Black from a little short of the end, so the end itself cannot be made out.
	var fade := Vector3(0.0, 0.0, -CAVE_DEPTH * 0.8)
	var middle := Vector2(0.0, CAVE_STRAIGHT * 0.6)
	for index in outline.size() - 1:
		var a := Vector3(outline[index].x, outline[index].y, 0.0)
		var b := Vector3(outline[index + 1].x, outline[index + 1].y, 0.0)
		var along := outline[index + 1] - outline[index]
		var inward := Vector3(-along.y, along.x, 0.0).normalized()
		if inward.dot(Vector3(middle.x - a.x, middle.y - a.y, 0.0)) < 0.0:
			inward = -inward
		_cave_quad(surface, [a, b, b + fade, a + fade], [rock, rock, DARK, DARK], inward)
		_cave_quad(surface, [a + fade, b + fade, b + back, a + back], [DARK, DARK, DARK, DARK], inward)
		_cave_quad(surface, [back, a + back, b + back, b + back], [DARK, DARK, DARK, DARK],
				Vector3.BACK)
	var left := Vector3(-CAVE_HALF_WIDTH, 0.0, 0.0)
	var right := Vector3(CAVE_HALF_WIDTH, 0.0, 0.0)
	_cave_quad(surface, [left, right, right + fade, left + fade], [ground, ground, DARK, DARK], Vector3.UP)
	_cave_quad(surface, [left + fade, right + fade, right + back, left + back],
			[DARK, DARK, DARK, DARK], Vector3.UP)
	return surface.commit()


## A four-cornered face (two triangles; a repeated corner makes it one) seen from the side
## `normal` points to.
static func _cave_quad(surface: SurfaceTool, corners: Array, tints: Array, normal: Vector3) -> void:
	for triangle: Array in [[0, 1, 2], [0, 2, 3]]:
		var picked: Array = triangle
		var first: Vector3 = corners[picked[0]]
		var cross := ((corners[picked[1]] as Vector3) - first).cross((corners[picked[2]] as Vector3) - first)
		if cross.length_squared() < 0.0000001:
			continue
		## Godot draws the clockwise side.
		if cross.dot(normal) > 0.0:
			picked = [picked[0], picked[2], picked[1]]
		for corner: int in picked:
			surface.set_normal(normal)
			surface.set_color(tints[corner])
			surface.add_vertex(corners[corner])


## The cave doorway a body at `at` has walked into, or null: an open one, far enough in.
static func mouth_at(tree: SceneTree, at: Vector3) -> DungeonEntrance:
	for entrance in all(tree):
		if entrance.kind != Kind.CAVE or not entrance.revealed \
				or entrance.global_position.distance_squared_to(at) > 16.0:
			continue
		var local := entrance.to_local(at)
		## Into the rock is -z. On a cliff that was not cut, the face of the door is as far as
		## anyone gets.
		var reach := -CAVE_STEP_IN if entrance.carved else 0.6
		if absf(local.x) <= CAVE_HALF_WIDTH and local.z <= reach and local.z > -CAVE_DEPTH - 1.0 \
				and local.y > -0.6 and local.y < CAVE_STRAIGHT + CAVE_HALF_WIDTH:
			return entrance
	return null


## Cracked rock: pale stone with dark cracks running out from a point low in the middle and
## forking as they go. It multiplies the cliff's own colour.
static func crack_texture() -> ImageTexture:
	if _crack_image != null:
		return ImageTexture.create_from_image(_crack_image)
	var size := CRACK_TEXTURE_SIZE
	var image := Image.create(size, size, false, Image.FORMAT_RGB8)
	image.fill(Color(0.92, 0.92, 0.92))
	var rng := RandomNumberGenerator.new()
	rng.seed = 8812
	var heart := Vector2(size * 0.5, size * 0.62)
	var arms: Array = []
	for index in 7:
		arms.append([heart, TAU * index / 7.0 + rng.randf_range(-0.3, 0.3), 1.0])
	while not arms.is_empty():
		var arm: Array = arms.pop_back()
		var at: Vector2 = arm[0]
		var heading: float = arm[1]
		var width: float = arm[2]
		for _step in int(size * 0.5 * width):
			heading += rng.randf_range(-0.35, 0.35)
			at += Vector2(cos(heading), sin(heading))
			if at.x < 1 or at.y < 1 or at.x >= size - 1 or at.y >= size - 1:
				break
			image.set_pixelv(Vector2i(at), Color(0.16, 0.14, 0.14))
			if width > 0.6:
				image.set_pixelv(Vector2i(at) + Vector2i(1, 0), Color(0.3, 0.28, 0.28))
			if rng.randf() < 0.035 and width > 0.35:
				arms.append([at, heading + rng.randf_range(0.5, 1.1) * (1 if rng.randf() < 0.5 else -1),
						width * 0.6])
	image.generate_mipmaps()
	_crack_image = image
	return ImageTexture.create_from_image(image)


func _build_grove() -> void:
	## A ring of tall trees with one gap, round a cave mouth in a boulder.
	var count := 16
	for index in count:
		var angle := TAU * index / count
		var around := Vector3(sin(angle), 0.0, cos(angle))
		if around.z > 0.86:
			continue
		var at := around * 10.0
		var tree := PineTree.stand_in(GROVE_TREE, 5.6 + float(index % 3) * 0.6, index * 5)
		tree.position = at
		add_child(tree)
		tree.rotation.y = angle * 3.0
		_solid(_cylinder_shape(1.0, 8.0), at + Vector3(0, 4.0, 0)).collision_layer = Combatant.LAYER_SCENERY
	_model(MOUND, 3.4, Vector3(0, 0, -2.6))
	_solid(_box_shape(Vector3(5.6, 3.8, 4.6)), Vector3(0, 1.9, -2.8))
	_model(CAVE_MOUTH, 1.0, Vector3(0, 0, 0.2))
	var dark := BoxMesh.new()
	dark.size = Vector3(2.6, 3.0, 0.2)
	_part(dark, DARK, Vector3(0, 1.5, -0.5), true)
	door_local = Vector3(0, 1.2, 0.8)
	exit_local = Vector3(0, 0, 4.0)
	walk_local = Vector3(0, 0, 0.1)
	walk_radius = 0.8


func _build_stairwell() -> void:
	var tile := ChunkMesher.TILE_SIZE
	var width := WorldGenerator.STAIRWELL_WIDTH * tile
	var length := WorldGenerator.STAIRWELL_LENGTH * tile
	var depth := ChunkMesher.height_to_world(WorldGenerator.STAIRWELL_DEPTH)
	## The door, set into the wall at the bottom.
	var gate := _model(DOOR_GATE, 0.6, Vector3(0, 0, -0.42))
	gate.rotation.y = PI
	var dark := BoxMesh.new()
	dark.size = Vector3(1.9, 2.3, 0.1)
	_part(dark, DARK, Vector3(0, 1.15, 0.02), true)
	## The lid: ground-coloured, flush with the sand, across the whole stairwell.
	var lid_mesh := BoxMesh.new()
	lid_mesh.size = Vector3(width + 0.2, 0.3, length + 0.2)
	var sand := Season.ground_color(_chunk.biome.id, _chunk.biome.ground_color)
	var lid_at := Vector3(0, depth - 0.15, length * 0.5)
	_cover_parts.append(_part(lid_mesh, sand, lid_at))
	_cover_parts.append(_solid(_box_shape(lid_mesh.size), lid_at))
	## The marked rock on top: a prop like any other, so the glove can lift it.
	var packed := load(SAND_ROCK) as PackedScene
	if packed != null:
		var rock := packed.instantiate() as Node3D
		rock.name = "MarkedRock"
		rock.scale = Vector3.ONE * 6.0
		add_child(rock)
		rock.position = Vector3(0, depth, length * 0.5)
		var body := _solid(_cylinder_shape(1.4, 4.0), rock.position + Vector3(0, 2.0, 0))
		body.collision_layer = Combatant.LAYER_SCENERY
		_rock_index = _chunk.add_liftable(rock, body, 3.0)
		_chunk.prop_lifted.connect(_on_prop_lifted)
	door_local = Vector3(0, 1.0, 0.6)
	exit_local = Vector3(0, 0, 2.6)
	walk_local = Vector3(0, 0, 0.3)
	walk_radius = 0.75


func _build_portal() -> void:
	var ring := TorusMesh.new()
	ring.inner_radius = 1.3
	ring.outer_radius = 1.75
	ring.rings = 24
	_part(ring, PORTAL_GLOW, Vector3(0, 0.12, 0), true)
	var swirl := CylinderMesh.new()
	swirl.top_radius = 1.3
	swirl.bottom_radius = 1.3
	swirl.height = 0.05
	swirl.radial_segments = 24
	_part(swirl, Color(0.1, 0.3, 0.55), Vector3(0, 0.08, 0), true)
	## A pale shaft up to the surface, and a ring on it, so the spot can be found from above.
	var surface := _chunk.terrain.still_surface - position.y
	var shaft := CylinderMesh.new()
	shaft.top_radius = 1.4
	shaft.bottom_radius = 1.4
	shaft.height = surface
	shaft.radial_segments = 16
	shaft.cap_top = false
	shaft.cap_bottom = false
	var beam := _part(shaft, Color(PORTAL_GLOW, 0.18), Vector3(0, surface * 0.5, 0), true)
	(beam.material_override as StandardMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	(beam.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	var marker := TorusMesh.new()
	marker.inner_radius = 1.5
	marker.outer_radius = 1.65
	marker.rings = 24
	_part(marker, PORTAL_GLOW, Vector3(0, surface + 0.03, 0), true)
	var light := OmniLight3D.new()
	light.light_color = PORTAL_GLOW
	light.light_energy = 2.0
	light.omni_range = 6.0
	light.position = Vector3(0, 0.8, 0)
	add_child(light)
	door_local = Vector3.ZERO
	## Back out on the shallows, on the shore side.
	var half := WorldGenerator.CHUNK_TILES / 2
	var shore := half
	var terrain := _chunk.terrain
	while shore < terrain.size - 1 and terrain.level(half, shore) < terrain.base_level - 1:
		shore += 1
	exit_local = _chunk.tile_surface(half, shore) - position


func _model(path: String, scale: float, at: Vector3) -> Node3D:
	var packed := load(path) as PackedScene
	var node: Node3D = packed.instantiate() as Node3D if packed != null else Node3D.new()
	node.scale = Vector3.ONE * scale
	node.position = at
	add_child(node)
	return node


func _part(mesh: Mesh, tint: Color, at: Vector3, glow: bool = false) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	if glow:
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	add_child(instance)
	return instance


func _solid(shape: Shape3D, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)
	body.position = at
	add_child(body)
	return body


static func _box_shape(size: Vector3) -> BoxShape3D:
	var box := BoxShape3D.new()
	box.size = size
	return box


static func _cylinder_shape(radius: float, height: float) -> CylinderShape3D:
	var cylinder := CylinderShape3D.new()
	cylinder.radius = radius
	cylinder.height = height
	return cylinder


# --- revealing -------------------------------------------------------------------------------

## Host: opens the secret, on every peer, and writes it into a saved world.
func reveal() -> void:
	if revealed or not NetworkManager.is_host():
		return
	if NetworkManager.is_networked():
		_net_reveal.rpc()
	else:
		_net_reveal()
	var world := GameWorld.of(self)
	if world != null:
		world.save_progress.call_deferred()


@rpc("authority", "call_local", "reliable")
func _net_reveal() -> void:
	_apply_reveal(true)


## Already open: a saved world loading, or someone joining.
func reveal_quietly() -> void:
	if kind == Kind.ROCK and _rock_index >= 0 and _chunk.can_lift(_rock_index):
		var rock := _chunk.lift_prop(_rock_index)
		if rock != null:
			rock.queue_free()
	_apply_reveal(false)


func _apply_reveal(loud: bool) -> void:
	if revealed:
		return
	revealed = true
	if loud and kind in [Kind.WALL, Kind.CAVE]:
		_crumble()
	for part in _cover_parts:
		if is_instance_valid(part):
			part.queue_free()
	_cover_parts.clear()
	for part in _secret_parts:
		part.visible = true
		if loud:
			part.scale = Vector3(1.0, 0.05, 1.0)
			part.create_tween().tween_property(part, "scale", Vector3.ONE, 0.5) \
					.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if loud:
		GameSfx.play_at(&"secret", global_position + door_local)


## The cracked wall bursts into pieces of itself.
func _crumble() -> void:
	for part in _cover_parts:
		if not part is Node3D or part is StaticBody3D:
			continue
		var meshes := Culling.meshes_under(part as Node3D)
		if meshes.is_empty() or meshes[0].mesh == null:
			continue
		var shards := RockShards.new()
		GameWorld.effects_root(get_tree()).add_child(shards)
		shards.burst(meshes[0], (part as Node3D).global_position + Vector3.UP * 1.4,
				meshes[0].global_transform.basis.get_scale().x)
	GameSfx.play_at(&"rock_shatter", global_position + door_local)


## The marked rock has been lifted (on every peer, as part of the lift): the stairwell opens.
func _on_prop_lifted(index: int) -> void:
	if index != _rock_index or revealed:
		return
	_apply_reveal(true)
	if NetworkManager.is_host():
		var world := GameWorld.of(self)
		if world != null:
			world.save_progress.call_deferred()


# --- finding ---------------------------------------------------------------------------------

func door_position() -> Vector3:
	return to_global(door_local)


func exit_position() -> Vector3:
	return to_global(exit_local)


static func all(tree: SceneTree) -> Array[DungeonEntrance]:
	var found: Array[DungeonEntrance] = []
	for node in tree.get_nodes_in_group(GROUP):
		if node is DungeonEntrance:
			found.append(node)
	return found


static func for_dungeon(tree: SceneTree, id: StringName) -> DungeonEntrance:
	for entrance in all(tree):
		if entrance.dungeon_id == id:
			return entrance
	return null


## A spot just inside the doorway, on the side people come back out of: standing there is
## going through.
func walk_position() -> Vector3:
	if kind == Kind.CAVE:
		return to_global(walk_local)
	if kind == Kind.WELL and carved:
		return to_global(walk_local + Vector3.UP * 0.5)
	var out := exit_local - walk_local
	out.y = 0.0
	return to_global(walk_local + out.normalized() * maxf(walk_radius - 0.2, 0.0))


## The open way in that a body at `at` has walked into, or null. Not the lake's portal, which
## is dived to (portal_near).
static func walked_into(tree: SceneTree, at: Vector3) -> DungeonEntrance:
	for entrance in all(tree):
		if not entrance.revealed or entrance.kind == Kind.LAKE or entrance.kind == Kind.CAVE \
				or entrance.global_position.distance_squared_to(at) > 400.0:
			continue
		var offset := entrance.to_local(at) - entrance.walk_local
		if Vector2(offset.x, offset.z).length() <= entrance.walk_radius \
				and offset.y > -entrance.walk_below and offset.y < entrance.walk_above:
			return entrance
	return mouth_at(tree, at)


## The lake portal, if a diver at `at` is down at it.
static func portal_near(tree: SceneTree, at: Vector3) -> DungeonEntrance:
	for entrance in all(tree):
		if entrance.kind != Kind.LAKE:
			continue
		var offset := at - entrance.global_position
		if Vector2(offset.x, offset.z).length() < PORTAL_REACH and offset.y < PORTAL_ABOVE:
			return entrance
	return null


## Host: something hit hard at `point` -- a blade, an arrow, a bolt, a thrown rock. A great tree
## with a door in it gives the door up.
static func struck(tree: SceneTree, point: Vector3, radius: float) -> void:
	if not NetworkManager.is_host():
		return
	## A crate in reach breaks open too.
	Chunk.struck(tree, point, radius)
	for entrance in all(tree):
		if entrance.kind != Kind.TREE or entrance.revealed:
			continue
		var offset := point - entrance.global_position
		if Vector2(offset.x, offset.z).length() <= radius + TRUNK_RADIUS and offset.y > -2.0 \
				and offset.y < 6.0:
			entrance.reveal()


## Host: a bomb went off at `at`. A cracked wall in reach gives way.
static func blasted(tree: SceneTree, at: Vector3, radius: float) -> void:
	if not NetworkManager.is_host():
		return
	for entrance in all(tree):
		if entrance.kind == Kind.CAVE and entrance.secret and not entrance.revealed \
				and entrance.to_global(Vector3(0, 0.7, 0)).distance_to(at) <= radius + CAVE_BLAST_REACH:
			entrance.reveal()
	for entrance in all(tree):
		if entrance.kind != Kind.WALL or entrance.revealed:
			continue
		var wall := entrance.to_global(Vector3(0, 1.6, WALL_FACE - 0.7))
		if wall.distance_to(at) <= radius + WALL_REACH:
			entrance.reveal()


## Names of the entrances opened so far, for a saved world and for someone joining.
static func revealed_names(tree: SceneTree) -> PackedStringArray:
	var names := PackedStringArray()
	for entrance in all(tree):
		if entrance.revealed and entrance.secret:
			names.append(String(entrance.name))
	return names


static func reveal_named(tree: SceneTree, names: PackedStringArray) -> void:
	for entrance in all(tree):
		if names.has(String(entrance.name)):
			entrance.reveal_quietly()
