class_name GroundTrails
extends Node

## The tracks left in soft ground: footprints in winter's snow, and in the sand of the beach and
## the desert all year round.
##
## Anything walking on the ground near a player on this machine leaves prints behind it, left
## foot then right, each an oval pressed in along the way it is heading with a ridge of what it
## pushed aside round it; in snow it also ploughs a shallow trough between them. Fire melts snow
## down to the wet ground beneath. terrain.gdshader draws all of it: see `trail` there.
##
## The ground is covered in tiles TILE_PIXELS - 1 pixels across, PIXEL metres to the pixel (each
## shares its last row and column with the next, so the card can smooth between pixels without
## looking outside a tile). Only tiles with something on them are kept: each has a layer in one
## array texture (POOL of them), and a small map says which layer each tile is on.
##
## Nothing here fades a mark, pixel by pixel. A layer's pixels hold how deep each mark would have
## been when the layer was first used, had it been made then: its depth, plus how far marks have
## filled in since. The shader takes how far that is now from what it reads, which leaves how
## deep the mark is today. So prints fill back in smoothly and cost nothing while they do. A
## byte only reaches so far, so a tile trodden for AGE_MOST gets a fresh layer, and the old one
## is drawn under it until the last of its marks has gone. See _write.
##
## Like the grass, this is not sent anywhere: every machine draws the tracks of the bodies it
## can see, which are the same bodies, and every machine sees the same fires.

enum Surface { NONE, SNOW, SAND }

## Metres the map covers, from its corner at the origin.
const SPAN := WorldGenerator.GRID * WorldGenerator.CHUNK_SIZE
const TILE_PIXELS := 256
const PIXEL := 0.0625
## Pixels from one tile to the next: one fewer than it has, the last being the next one's first.
const PITCH := TILE_PIXELS - 1
const TILES := int(ceil(SPAN / (PITCH * PIXEL)))
## Tiles that can hold marks at once. A print lasts a minute, so only those round the players
## are ever in use.
const POOL := 64
## Bytes a pixel: how trodden (0), how melted (1), how heaped up at a print's edge (2).
const CHANNELS := 3
const TRODDEN := 0
const MELTED := 1
const HEAPED := 2
## How long a layer is marked for before its tile is given a fresh one, in the time a print takes
## to fill in; and what a byte counts in, with room for a full mark made at the end of that.
const AGE_MOST := 3.0
const LEVELS := 255.0 / (1.0 + AGE_MOST)
## How long a full-depth print takes to fill back in, and melted snow to come back, in seconds.
const REFILL_TIME := 60.0
const MELT_TIME := 180.0
const GROUP := &"ground_trails"
## How far past a fire's own edge the snow melts.
const MELT_MARGIN := 0.8
## How often the textures are sent to the graphics card, at most.
const UPLOAD_INTERVAL := 0.08
## Bodies are looked at for their next step every this many physics frames.
const STEP_FRAMES := 2
## Bodies further than this from every player on this machine leave no prints.
const PRINT_DISTANCE := 70.0
## A foot, by its body's width: how long and wide its print is, how far out from the body's
## middle it lands, and how far apart two steps are.
const FOOT_LENGTH := 0.85
const FOOT_WIDTH := 0.46
const FOOT_APART := 0.42
const STRIDE := 1.0
## How wide the trough ploughed through snow is, by the body's width, and how deep (of 1).
const TROUGH_WIDTH := 0.8
const TROUGH_DEPTH := 0.45
## How far out from a print's edge the ridge round it reaches, by the print's width.
const RIDGE := 0.55

var texture: Texture2DArray
var tile_map: ImageTexture

## What each chunk's ground is (Surface), by its index. Empty: snow everywhere (for tests).
var surfaces := PackedByteArray()

## Each layer's pixels, CHANNELS bytes each; empty until the layer is first used.
var _data: Array[PackedByteArray] = []
## Which tile each layer holds (-1: none), when it was first used and when the last mark on it
## will have gone.
var _tile_of := PackedInt32Array()
var _born := PackedFloat64Array()
var _expires := PackedFloat64Array()
## Two bytes a tile: the layer it is being marked on, and the one it was marked on before that,
## each plus one (0 for none). What tile_map is made from.
var _layer_of := PackedByteArray()
## Each body's last step, by instance id: [where, which foot (1 or -1)].
var _steps: Dictionary = {}
var _dirty: Dictionary = {}
var _map_dirty := false
var _time := 0.0
var _since_upload := 0.0
var _frame := 0


func _init() -> void:
	name = "GroundTrails"
	add_to_group(GROUP)
	_data.resize(POOL)
	_tile_of.resize(POOL)
	_tile_of.fill(-1)
	_born.resize(POOL)
	_expires.resize(POOL)
	_layer_of.resize(TILES * TILES * 2)


## Points the shared terrain material at the tracks. `layout`: the biome of every chunk.
func attach(material: ShaderMaterial, layout: Array[StringName] = []) -> void:
	surfaces.resize(layout.size())
	for index in layout.size():
		surfaces[index] = surface_of(layout[index])
	var blank := Image.create_empty(TILE_PIXELS, TILE_PIXELS, false, Image.FORMAT_RGB8)
	var layers: Array[Image] = []
	for _layer in POOL:
		layers.append(blank)
	texture = Texture2DArray.new()
	texture.create_from_images(layers)
	tile_map = ImageTexture.create_from_image(_map_image())
	material.set_shader_parameter("trails_on", true)
	material.set_shader_parameter("trails", texture)
	material.set_shader_parameter("trail_tiles", tile_map)
	material.set_shader_parameter("trail_age", _ages())


## Takes the tracks off the material again, which outlives the match.
static func detach(material: ShaderMaterial) -> void:
	material.set_shader_parameter("trails_on", false)
	material.set_shader_parameter("trails", null)
	material.set_shader_parameter("trail_tiles", null)


## What a biome's ground takes prints as, this season.
static func surface_of(biome_id: StringName) -> Surface:
	if Season.snows_on(biome_id):
		return Surface.SNOW
	return Surface.SAND if Season.sandy(biome_id) else Surface.NONE


## What the ground at a world position takes prints as.
func surface_at(at: Vector3) -> Surface:
	if surfaces.is_empty():
		return Surface.SNOW
	var x := int(floorf(at.x / WorldGenerator.CHUNK_SIZE))
	var z := int(floorf(at.z / WorldGenerator.CHUNK_SIZE))
	if x < 0 or z < 0 or x >= WorldGenerator.GRID or z >= WorldGenerator.GRID:
		return Surface.NONE
	return surfaces[z * WorldGenerator.GRID + x] as Surface


## How deep the ground is trodden at a world position, 0 (untouched) to 1.
func depth_at(at: Vector3) -> float:
	return _read(at, TRODDEN)


## How far the snow at a world position has melted, 0 (snow) to 1 (bare ground).
func melt_at(at: Vector3) -> float:
	return _read(at, MELTED)


## How high what a print pushed aside is heaped at a world position, 0 to 1.
func ridge_at(at: Vector3) -> float:
	return _read(at, HEAPED)


## How many layers have marks on them.
func layers_in_use() -> int:
	return POOL - _tile_of.count(-1)


## Melts the snow in a circle `radius` metres across, down to the ground.
func melt(at: Vector3, radius: float) -> void:
	if surface_at(at) != Surface.NONE:
		_press(at, radius, MELTED, 1.0, 0.3)


## Melts snow round a fire in every field of tracks in the match (there is only ever one).
static func melt_all(tree: SceneTree, at: Vector3, radius: float) -> void:
	for node in tree.get_nodes_in_group(GROUP):
		(node as GroundTrails).melt(at, radius + MELT_MARGIN)


## Presses a round mark `radius` metres across into the ground at `at`.
func stamp(at: Vector3, radius: float, depth: float = 1.0) -> void:
	_press(at, radius, TRODDEN, depth, PIXEL * 1.5)


## Presses a footprint into the ground at `at`: an oval `length` by `width` metres, lying along
## `heading`, with a ridge of what it pushed aside round it.
func footprint(at: Vector3, heading: Vector2, length: float, width: float, depth: float = 1.0) -> void:
	var along := heading.normalized() if heading.length_squared() > 0.0001 else Vector2(0.0, 1.0)
	var across := Vector2(-along.y, along.x)
	var half := Vector2(maxf(length, PIXEL * 3.0), maxf(width, PIXEL * 2.0)) * 0.5
	var ridge_width := maxf(half.y * 2.0 * RIDGE, PIXEL * 1.5)
	var centre := Vector2(at.x, at.z)
	var reach := half.x * 1.2 + ridge_width + PIXEL
	var low := Vector2i(((centre - Vector2.ONE * reach) / PIXEL).floor())
	var high := Vector2i(((centre + Vector2.ONE * reach) / PIXEL).ceil())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var offset := Vector2(x + 0.5, y + 0.5) * PIXEL - centre
			var forward := offset.dot(along) / half.x
			## Broader at the toe than the heel.
			var sideways := offset.dot(across) / (half.y * (1.0 + 0.18 * forward))
			var out := sqrt(forward * forward + sideways * sideways)
			if out < 1.0:
				## Its edge a short slope down to the sole.
				_mark(x, y, TRODDEN, depth * smoothstep(1.0, 0.55, out))
				continue
			## Metres out from the print's edge.
			var ridge := offset.length() * (1.0 - 1.0 / out) / ridge_width
			## More of it thrown up ahead of the toe than behind the heel.
			_mark(x, y, HEAPED, depth * sin(ridge * PI) * (1.0 - ridge * 0.4)
					* (0.75 + 0.25 * forward / out) if ridge < 1.0 else 0.0)


## A trough from `from` to `to`, `radius` wide either side of the line, `depth` down its middle
## and sloping up over the outer `edge` metres.
func trough(from: Vector3, to: Vector3, radius: float, depth: float, edge: float) -> void:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var low := Vector2i(((a.min(b) - Vector2.ONE * (radius + PIXEL)) / PIXEL).floor())
	var high := Vector2i(((a.max(b) + Vector2.ONE * (radius + PIXEL)) / PIXEL).ceil())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var point := Vector2(x + 0.5, y + 0.5) * PIXEL
			var distance := point.distance_to(Geometry2D.get_closest_point_to_segment(point, a, b))
			_mark(x, y, TRODDEN, depth * clampf((radius - distance) / edge, 0.0, 1.0))


## A soft round mark: full `depth` in the middle, sloping away over the last `edge` metres.
func _press(at: Vector3, radius: float, channel: int, depth: float, edge: float) -> void:
	var centre := Vector2(at.x, at.z)
	var reach := radius + edge * 0.5 + PIXEL
	var low := Vector2i(((centre - Vector2.ONE * reach) / PIXEL).floor())
	var high := Vector2i(((centre + Vector2.ONE * reach) / PIXEL).ceil())
	for y in range(low.y, high.y + 1):
		for x in range(low.x, high.x + 1):
			var distance := (Vector2(x + 0.5, y + 0.5) * PIXEL).distance_to(centre)
			_mark(x, y, channel, depth * clampf((radius - distance) / edge + 0.5, 0.0, 1.0))


## Leaves `amount` (0 to 1) of a mark on one pixel of the whole map, if that is more than is
## there already. With `amount` 0 it marks nothing, but lets the pixel fade in step with marks
## made beside it, so the card smooths between them truly: every stamp does that all round itself.
func _mark(x: int, y: int, channel: int, amount: float) -> void:
	var most := TILES * PITCH
	if x < 0 or y < 0 or x >= most or y >= most:
		return
	var tile_x := x / PITCH
	var tile_y := y / PITCH
	var in_x := x % PITCH
	var in_y := y % PITCH
	_write(tile_x, tile_y, in_x, in_y, channel, amount)
	## The first row and column are the last of the tiles before.
	if in_x == 0 and tile_x > 0:
		_write(tile_x - 1, tile_y, PITCH, in_y, channel, amount)
		if in_y == 0 and tile_y > 0:
			_write(tile_x - 1, tile_y - 1, PITCH, PITCH, channel, amount)
	if in_y == 0 and tile_y > 0:
		_write(tile_x, tile_y - 1, in_x, PITCH, channel, amount)


func _write(tile_x: int, tile_y: int, in_x: int, in_y: int, channel: int, amount: float) -> void:
	var tile := tile_y * TILES + tile_x
	var layer := _layer_of[tile * 2] - 1
	if layer < 0 or (_time - _born[layer]) / REFILL_TIME >= AGE_MOST:
		if amount <= 0.0:
			return
		layer = _take_layer(tile)
	var lasts := MELT_TIME if channel == MELTED else REFILL_TIME
	## What the mark would have been when the layer was first used, to be this much now.
	var level := (amount + (_time - _born[layer]) / lasts) * LEVELS
	var value := int(ceilf(level)) if amount > 0.0 else int(level)
	var data := _data[layer]
	var index := (in_y * TILE_PIXELS + in_x) * CHANNELS + channel
	if value <= data[index]:
		return
	data[index] = value
	_dirty[layer] = true
	_expires[layer] = maxf(_expires[layer], _time + amount * lasts)


func _read(at: Vector3, channel: int) -> float:
	var x := int(floorf(at.x / PIXEL))
	var y := int(floorf(at.z / PIXEL))
	if x < 0 or y < 0 or x >= TILES * PITCH or y >= TILES * PITCH:
		return 0.0
	var tile := (y / PITCH) * TILES + x / PITCH
	var index := ((y % PITCH) * TILE_PIXELS + x % PITCH) * CHANNELS + channel
	var lasts := MELT_TIME if channel == MELTED else REFILL_TIME
	var most := 0.0
	for which in 2:
		var layer := _layer_of[tile * 2 + which] - 1
		if layer >= 0:
			most = maxf(most, _data[layer][index] / LEVELS - (_time - _born[layer]) / lasts)
	return minf(most, 1.0)


## A fresh layer for a tile to be marked on. The one it was on (if any) is kept under it until
## its marks have gone. Failing a free layer, the one whose marks will be gone soonest is taken.
func _take_layer(tile: int) -> int:
	var was := _layer_of[tile * 2] - 1
	var before := _layer_of[tile * 2 + 1] - 1
	if was < 0:
		## The layer it was on has gone already; any still under that one stays there.
		was = before
	elif before >= 0:
		## As old as `was` is, every mark on the one before it has long gone.
		_drop_layer(before)
	var layer := _tile_of.find(-1)
	if layer < 0:
		layer = 0 if was != 0 else 1
		for other in POOL:
			if other != was and _expires[other] < _expires[layer]:
				layer = other
		_drop_layer(layer)
	var data := _data[layer]
	data.resize(TILE_PIXELS * TILE_PIXELS * CHANNELS)
	data.fill(0)
	_data[layer] = data
	_tile_of[layer] = tile
	_born[layer] = _time
	_expires[layer] = _time
	_layer_of[tile * 2] = layer + 1
	_layer_of[tile * 2 + 1] = was + 1
	_dirty[layer] = true
	_map_dirty = true
	return layer


func _drop_layer(layer: int) -> void:
	var tile := _tile_of[layer]
	if _layer_of[tile * 2] == layer + 1:
		## The one under it, if there is one, is all the tile has now -- and is not to be
		## marked again, being as old as it is: the next mark takes a fresh layer.
		_layer_of[tile * 2] = 0
	if _layer_of[tile * 2 + 1] == layer + 1:
		_layer_of[tile * 2 + 1] = 0
	_tile_of[layer] = -1
	_dirty.erase(layer)
	_map_dirty = true


func _physics_process(delta: float) -> void:
	tick(delta)
	_frame += 1
	if _frame % STEP_FRAMES == 0:
		_print_bodies()


## Moves time on: frees the layers whose marks have all gone, and sends what has changed to the
## graphics card.
func tick(delta: float) -> void:
	_time += delta
	for layer in POOL:
		if _tile_of[layer] >= 0 and _time > _expires[layer]:
			_drop_layer(layer)
	_since_upload += delta
	if texture == null:
		return
	if layers_in_use() > 0:
		ChunkMesher.make_material().set_shader_parameter("trail_age", _ages())
	if _since_upload >= UPLOAD_INTERVAL and (_map_dirty or not _dirty.is_empty()):
		_since_upload = 0.0
		for layer: int in _dirty:
			texture.update_layer(Image.create_from_data(TILE_PIXELS, TILE_PIXELS, false,
					Image.FORMAT_RGB8, _data[layer]), layer)
		_dirty.clear()
		## After the layers, so a tile is never shown on a layer still holding another's marks.
		if _map_dirty:
			tile_map.update(_map_image())
			_map_dirty = false


## How long each layer has been in use, in the time a print takes to fill in, for the shader.
func _ages() -> PackedFloat32Array:
	var ages := PackedFloat32Array()
	ages.resize(POOL)
	for layer in POOL:
		if _tile_of[layer] >= 0:
			ages[layer] = (_time - _born[layer]) / REFILL_TIME
	return ages


func _print_bodies() -> void:
	var watchers: Array[Vector3] = []
	for pid in PlayerRegistry.local_pids():
		var body := PlayerRegistry.body_of(pid) as Node3D
		if body != null:
			watchers.append(body.global_position)
	## Nothing to look for where no player is anywhere near snow or sand.
	var soft := false
	for watcher in watchers:
		for corner in 5:
			var reach := Vector3(PRINT_DISTANCE if corner % 2 == 1 else -PRINT_DISTANCE, 0.0,
					PRINT_DISTANCE if corner >= 2 else -PRINT_DISTANCE) if corner < 4 else Vector3.ZERO
			soft = soft or surface_at(watcher + reach) != Surface.NONE
	if not soft:
		return
	for node in get_tree().get_nodes_in_group("combatants"):
		var body := node as Combatant
		if body == null or body.is_dead:
			continue
		var at := body.global_position
		if surface_at(at) == Surface.NONE or not body.is_on_floor():
			continue
		var near := false
		for watcher in watchers:
			if watcher.distance_squared_to(at) < PRINT_DISTANCE * PRINT_DISTANCE:
				near = true
				break
		if near:
			step(body.get_instance_id(), at, body.hit_radius)


## A body `radius` wide, known by `key`, is standing at `at`: leaves its next print if it has
## come a stride since the last. Returns whether it did.
func step(key: int, at: Vector3, radius: float) -> bool:
	var surface := surface_at(at)
	if surface == Surface.NONE:
		return false
	var last: Array = _steps.get(key, [])
	if last.is_empty():
		## Just arrived, or just landed: both feet, side by side.
		_steps[key] = [at, 1.0]
		for side: float in [-1.0, 1.0]:
			footprint(at + Vector3(side * radius * FOOT_APART, 0.0, 0.0), Vector2(0.0, 1.0),
					radius * FOOT_LENGTH, radius * FOOT_WIDTH)
		return true
	var moved := Vector2(at.x - (last[0] as Vector3).x, at.z - (last[0] as Vector3).z)
	if moved.length() < radius * STRIDE:
		return false
	var heading := moved.normalized()
	var side: float = -last[1]
	_steps[key] = [at, side]
	var out := Vector3(-heading.y, 0.0, heading.x) * side * radius * FOOT_APART
	if surface == Surface.SNOW:
		## Snow is deep enough to wade through: a trough the width of the body, all the way
		## from the last step.
		trough(last[0], at, radius * TROUGH_WIDTH, TROUGH_DEPTH, radius * 0.6)
	footprint(at + out, heading, radius * FOOT_LENGTH, radius * FOOT_WIDTH)
	return true


func _map_image() -> Image:
	return Image.create_from_data(TILES, TILES, false, Image.FORMAT_RG8, _layer_of)
