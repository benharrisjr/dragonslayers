class_name LockedDoor
extends StaticBody3D

## A locked door across a doorway in a dungeon: the kit's doorway, its door shut and padlocked.
##
## It opens for the party's key (Dungeon.keys_held): whoever walks up to it with one in hand
## unlocks it, for good and for everyone. The host decides, tells every machine, and a saved
## world remembers (its name goes in with the unlocked chests).

const GROUP := &"locked_doors"
const MODEL := "wall_doorway"
## The kit's piece: how wide and high it is, and how wide the door in the middle of it.
const SPAN := 4.0
const HEIGHT := 4.0
const DOOR_WIDTH := 2.0
## How near (on the flat) someone has to come for it to try the key, or to rattle.
const REACH := 1.9
const GOLD := Color(0.95, 0.75, 0.25)

var dungeon: Dungeon
var is_open: bool = false
## Which of the dungeon's links (Dungeon.links) it stands in.
var link: int = -1

var _leaf: Node3D
var _bar: CollisionShape3D
var _padlocks: Array[Node3D] = []
var _rattled: bool = false


## Stands it in a doorway `width` wide and `height` high. It runs along its own x; turn it for
## a doorway in a wall running north-south.
func setup(owner_dungeon: Dungeon, width: float, height: float, material: Material = null) -> void:
	dungeon = owner_dungeon
	add_to_group(GROUP)
	var stretch := Vector3(width / SPAN, height / HEIGHT, 0.75)
	var model := KayKit.put(self, KayKit.dungeon(MODEL), Vector3.ZERO)
	if model != null:
		model.scale = stretch
		for mesh in Culling.meshes_under(model):
			if material != null:
				mesh.material_override = material
			if String(mesh.name).ends_with("_door"):
				_leaf = mesh
	## The posts either side of the door stay; the bar across the middle goes when it opens.
	var opening := DOOR_WIDTH * stretch.x
	var post := (width - opening) * 0.5
	for side in [-1.0, 1.0]:
		if post > 0.05:
			_shape(Vector3(post, height, 0.7), Vector3(side * (opening + post) * 0.5, height * 0.5, 0))
	_bar = _shape(Vector3(opening, height, 0.5), Vector3(0, height * 0.5, 0))
	for face in [-1.0, 1.0]:
		var padlock := _padlock()
		padlock.position = Vector3(0, height * 0.42, face * 0.42)
		add_child(padlock)
		_padlocks.append(padlock)


func _shape(size: Vector3, at: Vector3) -> CollisionShape3D:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = at
	add_child(shape)
	return shape


static func _padlock() -> Node3D:
	var root := Node3D.new()
	root.name = "Padlock"
	var gold := StandardMaterial3D.new()
	gold.albedo_color = GOLD
	gold.emission_enabled = true
	gold.emission = GOLD * 0.35
	var body := BoxMesh.new()
	body.size = Vector3(0.6, 0.5, 0.22)
	body.material = gold
	var block := MeshInstance3D.new()
	block.mesh = body
	root.add_child(block)
	var shackle := TorusMesh.new()
	shackle.inner_radius = 0.14
	shackle.outer_radius = 0.22
	shackle.material = gold
	var loop := MeshInstance3D.new()
	loop.mesh = shackle
	loop.rotation_degrees.x = 90.0
	loop.position.y = 0.32
	root.add_child(loop)
	return root


## Host: anyone at the door with the party holding a key opens it; without one it rattles, once
## for each time somebody walks up.
func _physics_process(_delta: float) -> void:
	if is_open or dungeon == null or not NetworkManager.is_host():
		return
	var someone := false
	for pid: int in PlayerRegistry.bodies:
		var body := PlayerRegistry.body_of(pid) as PlayerCharacter
		if body == null or not is_instance_valid(body) or body.is_dead:
			continue
		var offset := body.global_position - global_position
		if absf(offset.y) < 3.0 and Vector2(offset.x, offset.z).length() < REACH:
			someone = true
	if not someone:
		_rattled = false
		return
	if dungeon.keys_held() > 0:
		unlock()
	elif not _rattled:
		_rattled = true
		GameSfx.play_at(&"door", global_position)


## Host: opens it, on every peer, and writes it into a saved world.
func unlock() -> void:
	if is_open or not NetworkManager.is_host():
		return
	if NetworkManager.is_networked():
		_net_open.rpc()
	else:
		_net_open()
	var world := GameWorld.of(self)
	if world != null:
		world.save_progress.call_deferred()


@rpc("authority", "call_local", "reliable")
func _net_open() -> void:
	if is_open:
		return
	open_quietly()
	GameSfx.play_at(&"secret", global_position)


## Opened without a fanfare: a saved world loading, or someone joining.
func open_quietly() -> void:
	if is_open:
		return
	is_open = true
	if _bar != null:
		_bar.set_deferred("disabled", true)
	for padlock in _padlocks:
		padlock.queue_free()
	_padlocks.clear()
	## Swung back on its hinge, which is where the kit put the door's own origin.
	if _leaf != null:
		_leaf.rotation.y = deg_to_rad(105.0)


## The doors of `names` that are doors, opened quietly (WorldPersistence.unlock_chests).
static func open_named(tree: SceneTree, names: PackedStringArray) -> void:
	for node in tree.get_nodes_in_group(GROUP):
		var door := node as LockedDoor
		if door != null and names.has(String(door.name)):
			door.open_quietly()


static func opened_names(tree: SceneTree) -> PackedStringArray:
	var names := PackedStringArray()
	for node in tree.get_nodes_in_group(GROUP):
		var door := node as LockedDoor
		if door != null and door.is_open:
			names.append(String(door.name))
	return names
