class_name RiverDucks
extends Node3D

## Now and then a rubber duck (Duck) comes floating down the river towards a player.
##
## The host picks when, and where: a stretch of river some way upstream of a player above
## ground, flowing their way, so the duck comes past them. It tells everyone, and each machine
## floats its own copy from there. Ducks are this node's children, named by a running serial so
## the host can address them on every machine (as LootArea does its pickups).

## Seconds between ducks (at random between the two), and how many may be on the river at once.
const EVERY := Vector2(50.0, 110.0)
const MOST := 2
## How far upstream of the player it is put on the water, on the flat.
const UPSTREAM := Vector2(16.0, 40.0)
## Tried again this soon when nobody was near a river.
const RETRY := 12.0

## `--ducks`: the first duck comes within a few seconds, to look at.
static var soon := false

var _serial := 0
var _wait := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_wait = 3.0 if soon else _rng.randf_range(EVERY.x, EVERY.y) * 0.5


func _process(delta: float) -> void:
	if not NetworkManager.is_host() or GameState.phase != GameState.Phase.PLAYING:
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = _rng.randf_range(EVERY.x, EVERY.y)
	if floating() >= MOST:
		return
	var watchers: Array[Vector3] = []
	for body in PlayerRegistry.living_bodies():
		if Dungeon.containing(get_tree(), body.global_position) == null:
			watchers.append(body.global_position)
	var at := find_spot(watchers)
	if at == Vector3.INF:
		_wait = RETRY
		if soon:
			print("ducks: no river within %d m of a player; trying again in %d s" % [UPSTREAM.y, RETRY])
		return
	_serial += 1
	if NetworkManager.is_networked():
		_launch.rpc(at, _serial)
	else:
		_launch(at, _serial)


## How many ducks are on the water now.
func floating() -> int:
	var count := 0
	for child in get_children():
		if child is Duck and not child.is_queued_for_deletion():
			count += 1
	return count


## A place on the river UPSTREAM of one of `watchers`, flowing their way; Vector3.INF if no
## river runs near any of them.
func find_spot(watchers: Array[Vector3]) -> Vector3:
	var world := GameWorld.of(self)
	if world == null or watchers.is_empty():
		return Vector3.INF
	var order := range(watchers.size())
	order.shuffle()
	var tile := ChunkMesher.TILE_SIZE
	for which: int in order:
		var near := watchers[which]
		var spots: Array[Vector3] = []
		for chunk in world.chunks:
			var corner := chunk.global_position
			var size := WorldGenerator.CHUNK_SIZE
			## Chunks nowhere near the player are not looked through.
			if near.x < corner.x - UPSTREAM.y or near.x > corner.x + size + UPSTREAM.y \
					or near.z < corner.z - UPSTREAM.y or near.z > corner.z + size + UPSTREAM.y:
				continue
			var terrain := chunk.terrain
			for z in terrain.size:
				for x in terrain.size:
					if not terrain.is_water(x, z):
						continue
					var flow := terrain.flow[z * terrain.size + x]
					if flow.length_squared() < 0.0001:
						continue
					var at := corner + Vector3((x + 0.5) * tile, 0.0, (z + 0.5) * tile)
					var towards := Vector2(near.x - at.x, near.z - at.z)
					var distance := towards.length()
					if distance < UPSTREAM.x or distance > UPSTREAM.y or flow.dot(towards) <= 0.0:
						continue
					at.y = terrain.water_surface(x, z)
					spots.append(at)
		if not spots.is_empty():
			return spots[_rng.randi() % spots.size()]
	return Vector3.INF


@rpc("authority", "call_local", "reliable")
func _launch(at: Vector3, serial: int) -> void:
	var duck := Duck.new()
	duck.name = "Duck_%d" % serial
	add_child(duck)
	duck.launch(at)
	if soon:
		print("ducks: %s launched at %s" % [duck.name, at])


## Takes every duck off the water (a world being made ready for a match).
func clear() -> void:
	for child in get_children():
		child.queue_free()
