class_name LootArea
extends Node3D

## A stretch of the world that hands out loot: a chunk of the map, or a dungeon. Gems, hearts and
## gear are spawned here by the host and replicated, unlike the rest of the area: where a coin
## lands depends on when something died, which is not derivable from the seed. Pickups are this
## node's children, named by a running serial so the host can address them on every machine.

## A liftable prop has been taken out of the ground (on every peer, as part of the lift).
signal prop_lifted(index: int)

## Every prop placed, in placement order -- the same order on every peer, so a prop's index
## names it across the network. Each: {"node", "body", "burnable", "burnt", "liftable", "taken",
## "radius"}, and "crate" for one anybody can lift (no glove) that breaks open when thrown. A
## chunk's rocks, trees and crates; a dungeon's pots.
var _props: Array[Dictionary] = []

var _pickup_serial: int = 0
## Scatters coins round where they drop. Host only, and only for where the coins land, which is
## replicated -- so it needs no seed.
var _loot_rng := RandomNumberGenerator.new()


## The dungeon or the chunk of the map that `at` is in, or null nowhere at all.
static func at_point(tree: SceneTree, at: Vector3) -> LootArea:
	var dungeon := Dungeon.containing(tree, at)
	if dungeon != null:
		return dungeon
	return Chunk.containing(tree, at)


func _on_monster_died(monster: Monster) -> void:
	if not NetworkManager.is_host():
		return
	## Its last footing, not its final resting place: a skeleton shoved off a cliff still owes
	## the party its gold, and coins spawned in mid-air over a pit are coins nobody can collect.
	_spawn_loot(monster.last_grounded_position, monster.data.gold, monster.data.is_rare)


## How far in front of a chest its loot lands, from its middle (scaled up for a large chest),
## and how far round from straight ahead the spill fans out either way (radians).
const SPILL_NEAR := 2.4
const SPILL_FAR := 3.4
const SPILL_FAN := 1.9


func _on_chest_opened(chest: TreasureChest) -> void:
	if not NetworkManager.is_host():
		return
	## A chest with an item in it holds that and nothing else, and its opener has already taken
	## it out (TreasureChest._net_open). The rest are gems -- and now and then a heart -- flung
	## out from inside the open lid and fanned out in front, so nothing is left lying in the chest
	## where nobody can reach it.
	if chest.item_id == &"":
		var mouth := chest.mouth_position()
		var values := Gem.split(chest.gold_value)
		var count := values.size() + (1 if chest.holds_heart else 0)
		for index in values.size():
			_net_spawn_pickup(Pickup.Kind.GOLD, values[index], _spill_spot(chest, index, count),
					0, mouth)
		if chest.holds_heart:
			_net_spawn_pickup(Pickup.Kind.HEART, Combatant.POINTS_PER_HEART,
					_spill_spot(chest, count - 1, count), 0, mouth)
	## A saved world writes the open chest down straight away (and the item with its new owner).
	var world := GameWorld.of(self)
	if world != null:
		world.save_progress.call_deferred()


## Where the `index`th of `count` things spilled from `chest` lands: spread evenly across the fan
## in front of it, each at its own distance, on the ground.
func _spill_spot(chest: TreasureChest, index: int, count: int) -> Vector3:
	var reach := 1.3 if chest.is_large else 1.0
	var share := 0.5 if count <= 1 else float(index) / float(count - 1)
	var angle := lerpf(-SPILL_FAN * 0.5, SPILL_FAN * 0.5, share) + _loot_rng.randf_range(-0.12, 0.12)
	var out := chest.global_basis.z.rotated(Vector3.UP, angle)
	out.y = 0.0
	var distance := _loot_rng.randf_range(SPILL_NEAR, SPILL_FAR) * reach
	## Into a wall or up onto a ledge is somewhere nobody can get it: drawn back toward the chest
	## until it lands on ground about level with it.
	for attempt in 4:
		var spot := _ground_at(chest.global_position + out.normalized() * distance)
		if absf(spot.y - chest.global_position.y) < 1.0:
			return spot
		distance = lerpf(distance, 1.6 * reach, 0.5)
	return chest.global_position + out.normalized() * 1.6 * reach


## The ground under `at` (the world's own surfaces, not the bodies on it), or `at` if none is
## found within a few metres.
func _ground_at(at: Vector3) -> Vector3:
	if not is_inside_tree():
		return at
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at + Vector3.DOWN * 4.0)
	query.collision_mask = Combatant.LAYER_WORLD
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit["collider"] is TreasureChest:
		return at
	return hit["position"]


func _spawn_loot(at: Vector3, gold: int, generous: bool) -> void:
	for value in Gem.split(gold):
		var offset := Vector3(_loot_rng.randf_range(-1.0, 1.0), 0.0, _loot_rng.randf_range(-1.0, 1.0))
		_net_spawn_pickup(Pickup.Kind.GOLD, value, at + offset)
	if generous:
		_net_spawn_pickup(Pickup.Kind.HEART, Combatant.POINTS_PER_HEART, at + Vector3.RIGHT)


## `launch_from`, when given, is where it is flung from to land at `at` (a chest spilling open).
func _net_spawn_pickup(kind: Pickup.Kind, value: int, at: Vector3, from_pid: int = 0,
		launch_from: Vector3 = Vector3.INF) -> void:
	_pickup_serial += 1
	if NetworkManager.is_networked():
		_spawn_pickup.rpc(int(kind), value, at, from_pid, _pickup_serial, launch_from)
	else:
		_spawn_pickup(int(kind), value, at, from_pid, _pickup_serial, launch_from)


## `serial` is the host's running count for this area and becomes the pickup's name. The host
## later tells everyone a pickup was collected by addressing that node, so its name has to be
## the same on every machine -- which an automatically generated one is not.
@rpc("authority", "call_local", "reliable")
func _spawn_pickup(kind: int, value: int, at: Vector3, from_pid: int = 0, serial: int = 0,
		launch_from: Vector3 = Vector3.INF) -> void:
	var pickup := Pickup.new()
	if serial > 0:
		pickup.name = "Pickup_%d" % serial
	add_child(pickup)
	pickup.setup(kind as Pickup.Kind, value, at)
	pickup.dropped_by = from_pid
	if launch_from != Vector3.INF:
		pickup.launch(launch_from)


## Host only: puts a piece of gear on the ground here. `from_pid` is the player who dropped it,
## if it was dropped rather than found -- they have to wait a moment before taking it back.
func drop_item(id: StringName, at: Vector3, from_pid: int = 0) -> void:
	var number := ItemDB.ORDER.find(id)
	if number >= 0:
		_net_spawn_pickup(Pickup.Kind.ITEM, number, at, from_pid)


## Host only: what a broken crate held -- now and then a heart, often a gem or a few, sometimes
## nothing at all. Rolled here and sent to everyone as pickups, like a monster's loot.
func spawn_crate_loot(at: Vector3) -> void:
	var roll := _loot_rng.randf()
	if roll < 0.25:
		return
	if roll < 0.45:
		_net_spawn_pickup(Pickup.Kind.HEART, Combatant.POINTS_PER_HEART, at)
		return
	for i in _loot_rng.randi_range(1, 3):
		var pick := _loot_rng.randf()
		var value := 1
		if pick > 0.98:
			value = 25
		elif pick > 0.9:
			value = 10
		elif pick > 0.75:
			value = 5
		elif pick > 0.45:
			value = 2
		var offset := Vector3(_loot_rng.randf_range(-0.8, 0.8), 0.0, _loot_rng.randf_range(-0.8, 0.8))
		_net_spawn_pickup(Pickup.Kind.GOLD, value, at + offset)


# --- things to lift ----------------------------------------------------------------------------

func is_crate(index: int) -> bool:
	return index >= 0 and index < _props.size() and _props[index].get("crate", false)


func can_lift(index: int) -> bool:
	if index < 0 or index >= _props.size():
		return false
	var record := _props[index]
	return record["liftable"] and not record["taken"] and not record["burnt"]


## Takes a rock out of the ground on this peer and hands its model over, collider gone. The
## caller decides what becomes of it. Null if it was already taken.
func lift_prop(index: int) -> Node3D:
	if not can_lift(index):
		return null
	var record := _props[index]
	record["taken"] = true
	var body := record["body"] as Node
	if body != null:
		body.queue_free()
		record["body"] = null
	var node := record["node"] as Node3D
	node.get_parent().remove_child(node)
	prop_lifted.emit(index)
	return node
