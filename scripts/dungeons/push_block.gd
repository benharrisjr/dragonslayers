class_name PushBlock
extends StaticBody3D

## A big stone block a player can shove along the floor (RoomPuzzle.Kind.SWITCH): walk into a
## face of it and keep walking (PUSH_TIME) and it slides a block's length (STEP) the other way,
## if there is room for it -- not into a wall, a doorway, the stairs, a chest, anything else that
## stands on the floor, or anybody. It keeps to its room (`room`). The host decides each push and
## tells every machine where it went, so it is in the same place everywhere.

const SIZE := 1.9
const STEP := 2.0
const PUSH_TIME := 0.45
const SLIDE_TIME := 0.5

## The floor it keeps to, in its dungeon's space (x, z): a little in from the walls.
var room := Rect2()
var dungeon: Dungeon

## How far one push slides it.
var step: float = STEP

var _moving: bool = false


## Builds it, in `tint` (its dungeon's stone).
func setup(owner_dungeon: Dungeon, keep_to: Rect2, tint: Color) -> void:
	dungeon = owner_dungeon
	room = keep_to
	collision_layer = Combatant.LAYER_WORLD
	collision_mask = 0
	var stone := StandardMaterial3D.new()
	stone.albedo_color = tint.darkened(0.15)
	stone.roughness = 0.9
	var box := BoxMesh.new()
	box.size = Vector3.ONE * SIZE
	box.material = stone
	var mesh := MeshInstance3D.new()
	mesh.name = "Stone"
	mesh.mesh = box
	mesh.position.y = SIZE * 0.5
	add_child(mesh)
	## A band of darker stone round it, so it reads as a block made to be moved.
	var band_stone := StandardMaterial3D.new()
	band_stone.albedo_color = tint.darkened(0.45)
	var band := BoxMesh.new()
	band.size = Vector3(SIZE + 0.04, 0.22, SIZE + 0.04)
	band.material = band_stone
	for rise: float in [0.25, SIZE - 0.25]:
		var ring := MeshInstance3D.new()
		ring.mesh = band
		ring.position.y = rise
		add_child(ring)
	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = Vector3.ONE * SIZE
	shape.shape = solid
	shape.position.y = SIZE * 0.5
	add_child(shape)
	set_meta("dress_keep", 3.2)


## Owner side: a player has been walking into it along `way` (a flat axis) for PUSH_TIME.
func request_push(way: Vector3) -> void:
	if _moving:
		return
	if NetworkManager.is_host():
		_request_push(way)
	else:
		_request_push.rpc_id(1, way)


@rpc("any_peer", "call_local", "reliable")
func _request_push(way: Vector3) -> void:
	if not NetworkManager.is_host() or _moving:
		return
	way = PushBlock.axis_of(way)
	if way == Vector3.ZERO:
		return
	var to := position + way * step
	if not _room_for(to):
		return
	to = _landing(to)
	if NetworkManager.is_networked():
		_net_slide.rpc(to)
	else:
		_net_slide(to)


@rpc("authority", "call_local", "reliable")
func _net_slide(to: Vector3) -> void:
	_moving = true
	GameSfx.play_at(&"rock_lift", global_position)
	if not is_inside_tree():
		position = to
		_moving = false
		return
	var slide := create_tween()
	slide.tween_property(self, "position", to, SLIDE_TIME).set_trans(Tween.TRANS_SINE)
	slide.tween_callback(func() -> void: _moving = false)


## Host: where a slide to `to` ends. Here; a block that goes over uneven ground (PlayerStatue)
## comes to rest on it.
func _landing(to: Vector3) -> Vector3:
	return to


## Host: whether it fits at `to` (in its parent's space): on its room's floor, and nothing there.
func _room_for(to: Vector3) -> bool:
	var half := SIZE * 0.5
	var flat := Rect2(to.x - half, to.z - half, SIZE, SIZE)
	if dungeon == null or not room.encloses(flat):
		return false
	for link: Dictionary in dungeon.links:
		var at: Vector2 = link["at"]
		if flat.grow(1.2).has_point(at):
			return false
	## Nor where a chest is to appear.
	for chest in dungeon.chests:
		var spot := dungeon.to_local(chest.global_position)
		if flat.grow(1.4).has_point(Vector2(spot.x, spot.z)):
			return false
	var query := PhysicsShapeQueryParameters3D.new()
	var probe := BoxShape3D.new()
	probe.size = Vector3(SIZE - 0.2, SIZE - 0.4, SIZE - 0.2)
	query.shape = probe
	var parent := get_parent() as Node3D
	var world_at := parent.to_global(to) if parent != null else to
	query.transform = Transform3D(Basis(), world_at + Vector3.UP * SIZE * 0.5)
	query.collision_mask = Combatant.LAYER_WORLD | Combatant.LAYER_SCENERY | Combatant.LAYER_COMBATANT
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## The flat axis nearest `way`: east, west, north or south, or zero for none.
static func axis_of(way: Vector3) -> Vector3:
	way.y = 0.0
	if way.length_squared() < 0.01:
		return Vector3.ZERO
	if absf(way.x) >= absf(way.z):
		return Vector3(signf(way.x), 0, 0)
	return Vector3(0, 0, signf(way.z))
