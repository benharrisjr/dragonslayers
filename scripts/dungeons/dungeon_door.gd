class_name DungeonDoor
extends StaticBody3D

## A door in a doorway out of a dungeon room: the kit's doorway, with the wall carried on over it
## to the top (DungeonKit.WALL_SHOWN), so a shut one hides the next room from the floor. Every
## room's doorways have one (Dungeon._hang_doors); halls meeting halls do not.
##
## A player opens one with the interact button, standing at it; it swings shut again by itself
## once nobody is near it or standing in it (CLOSE_AFTER). Monsters cannot open doors, so a shut
## one is the end of a chase: what a monster cannot see it soon forgets (Monster.FORGET_TIME).
##
## A door can be barred for a while as well: a portcullis drops in front of it while a fight goes
## on in a room it opens from (RoomPuzzle), and lifts once the room's monsters are beaten.
##
## The doors on the way to the guardian are locked as well (Dungeon._lock_up, a padlock on each
## face): one opens for the party's key (Dungeon.keys_held), which is spent on it, for good and
## for everyone. Without one it rattles. The host decides, tells every machine, and a saved world
## remembers which were unlocked (their names go in with the unlocked chests).

const GROUP := &"dungeon_doors"
const MODEL := "wall_doorway"
## The kit's piece: how wide and high it is, and how wide the door in the middle of it.
const SPAN := 4.0
const HEIGHT := 4.0
const DOOR_WIDTH := 2.0
## How near (on the flat) someone has to stand to open it.
const REACH := 2.6
## How far from it everybody has to be, and for how long, before it swings shut.
const KEEP_OPEN := 3.4
const CLOSE_AFTER := 2.0
## How long the door takes to swing, and how far round it goes.
const SWING_TIME := 0.35
const SWUNG := 105.0
const GOLD := Color(0.95, 0.75, 0.25)

var dungeon: Dungeon
## Which of the dungeon's links (Dungeon.links) it stands in.
var link: int = -1
var is_open: bool = false
## Locked when the dungeon was built, and whether its key has been spent on it since.
var locked: bool = false
var unlocked: bool = false
## Barred shut for now (set_barred): nobody can open it.
var barred: bool = false
## How wide and high the doorway is.
var width: float = 0.0
var height: float = 0.0

var _leaf: Node3D
var _bar: CollisionShape3D
var _padlocks: Array[Node3D] = []
var _bars: Node3D
var _drop: Tween
var _clear_for: float = 0.0
var _swing: Tween


## Stands it in a doorway `doorway_width` wide and `doorway_height` high. It runs along its own x;
## turn it for a doorway in a wall running north-south. `above` is how much wall there is to
## carry on over it, in `tint` (DungeonKit._tint); the woods' is their thicket instead. `below`
## is how far the floor on its lower side is under it (it stands at the top of a flight of
## stairs): the wall carries on down under it to there as well.
func setup(owner_dungeon: Dungeon, doorway_width: float, doorway_height: float, above: float,
		tint: Color = Color.WHITE, woods: bool = false, below: float = 0.0) -> void:
	dungeon = owner_dungeon
	width = doorway_width
	height = doorway_height
	add_to_group(GROUP)
	collision_layer = Combatant.LAYER_WORLD
	collision_mask = 0
	var stretch := Vector3(width / SPAN, height / HEIGHT, 0.75)
	var kept := {}
	var path := KayKit.dungeon(MODEL)
	var model := KayKit.put(self, path, Vector3.ZERO)
	if model != null:
		model.scale = stretch
		var material := KayKit.tinted(path, tint, kept)
		for mesh in Culling.meshes_under(model):
			if material != null and not woods:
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
	if above > 0.1:
		_carry_wall(above, tint, woods, kept)
	if below > 0.1:
		_fill_below(below, tint, kept)


## The wall over the doorway, a tier at a time, and solid (the camera keeps inside it).
func _carry_wall(above: float, tint: Color, woods: bool, kept: Dictionary) -> void:
	var thick := DungeonKit.WALL_DEPTH * 0.75
	_shape(Vector3(width, above, thick), Vector3(0, height + above * 0.5, 0))
	if woods:
		var thicket := DungeonKit.thicket(Vector3(0, height, 0), Vector3(width, 0, 0), true)
		(thicket.mesh as BoxMesh).size.y = above
		thicket.position.y = height + above * 0.5
		add_child(thicket)
		return
	var tiers := maxi(1, roundi(above / DungeonKit.TIER))
	var piece := above / tiers
	var path := KayKit.dungeon("wall")
	for tier in tiers:
		var wall := KayKit.put(self, path, Vector3(0, height + piece * tier, 0))
		if wall == null:
			continue
		wall.name = "Over%d" % tier
		wall.scale = Vector3(width / DungeonKit.WALL_SPAN, piece / DungeonKit.WALL_HEIGHT, 0.75)
		var material := KayKit.tinted(path, tint, kept)
		if material != null:
			for mesh in Culling.meshes_under(wall):
				mesh.material_override = material


## The wall under the doorway, down to the lower floor and a little past it, so the gap in the
## wall it stands in is closed under the stairs' landing.
func _fill_below(below: float, tint: Color, kept: Dictionary) -> void:
	var deep := below + 1.0
	_shape(Vector3(width, deep, DungeonKit.WALL_DEPTH * 0.75), Vector3(0, -deep * 0.5, 0))
	var tiers := maxi(1, roundi(below / DungeonKit.TIER))
	var piece := below / tiers
	var path := KayKit.dungeon("wall")
	for tier in tiers:
		var wall := KayKit.put(self, path, Vector3(0, -piece * (tier + 1), 0))
		if wall == null:
			continue
		wall.name = "Under%d" % tier
		wall.scale = Vector3(width / DungeonKit.WALL_SPAN, piece / DungeonKit.WALL_HEIGHT, 0.75)
		var material := KayKit.tinted(path, tint, kept)
		if material != null:
			for mesh in Culling.meshes_under(wall):
				mesh.material_override = material


## Padlocks it: shut to all but the party's key.
func lock() -> void:
	locked = true
	unlocked = false
	for face in [-1.0, 1.0]:
		var padlock := _padlock()
		padlock.position = Vector3(0, height * 0.42, face * 0.42)
		add_child(padlock)
		_padlocks.append(padlock)


## Whether it wants a key to open.
func is_locked() -> bool:
	return locked and not unlocked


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


# --- opening ---------------------------------------------------------------------------------

## Whether a body at `at` is standing where it can open this.
func in_reach(at: Vector3) -> bool:
	var offset := at - global_position
	return offset.y > -1.0 and offset.y < 2.5 and Vector2(offset.x, offset.z).length() < REACH


## The shut door nearest `at` that is in reach of it, or null.
static func reachable(tree: SceneTree, at: Vector3) -> DungeonDoor:
	var best: DungeonDoor = null
	var best_distance := INF
	for node in tree.get_nodes_in_group(GROUP):
		var door := node as DungeonDoor
		if door == null or door.is_open or not door.in_reach(at):
			continue
		var distance := door.global_position.distance_to(at)
		if distance < best_distance:
			best_distance = distance
			best = door
	return best


## Owner side: `player` pressed interact at it. A locked door rattles here and now for a party
## with no key; everything else is the host's to decide.
func try_open(player: PlayerCharacter) -> bool:
	if is_open or player == null or not in_reach(player.global_position):
		return false
	if barred:
		GameSfx.play_at(&"door", global_position)
		return false
	if is_locked() and dungeon != null and dungeon.keys_held() <= 0:
		GameSfx.play_at(&"door", global_position)
		return false
	if NetworkManager.is_host():
		_request_open(player.pid)
	else:
		_request_open.rpc_id(1, player.pid)
	return true


## Host: `pid` asks to open it. A locked one spends one of the party's keys.
@rpc("any_peer", "call_local", "reliable")
func _request_open(pid: int) -> void:
	if not NetworkManager.is_host() or is_open or barred:
		return
	var opener := PlayerRegistry.body_of(pid) as PlayerCharacter
	if opener == null or opener.is_dead or not in_reach(opener.global_position):
		return
	if is_locked():
		if dungeon == null or dungeon.keys_held() <= 0:
			return
		unlock()
	set_open(true)


## Host: opens or shuts it, on every peer.
func set_open(open: bool) -> void:
	if open == is_open or not NetworkManager.is_host():
		return
	_clear_for = 0.0
	if NetworkManager.is_networked():
		_net_set_open.rpc(open)
	else:
		_net_set_open(open)


@rpc("authority", "call_local", "reliable")
func _net_set_open(open: bool) -> void:
	if open == is_open or (open and barred):
		return
	is_open = open
	if _bar != null:
		_bar.set_deferred("disabled", open)
	GameSfx.play_at(&"door", global_position)
	_swing_leaf(SWUNG if open else 0.0, SWING_TIME)


## Swung on its hinge, which is where the kit put the door's own origin.
func _swing_leaf(degrees: float, seconds: float) -> void:
	if _leaf == null:
		return
	if _swing != null:
		_swing.kill()
	if seconds <= 0.0 or not is_inside_tree():
		_leaf.rotation.y = deg_to_rad(degrees)
		return
	_swing = create_tween()
	_swing.tween_property(_leaf, "rotation:y", deg_to_rad(degrees), seconds) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# --- barred ----------------------------------------------------------------------------------

## How long the portcullis takes to drop or lift.
const BAR_TIME := 0.4
const BAR_COLOR := Color(0.22, 0.2, 0.2)


## Host: bars it shut (it swings shut first if it is open), or lifts the bars, on every peer.
func set_barred(on: bool) -> void:
	if on == barred or not NetworkManager.is_host():
		return
	if NetworkManager.is_networked():
		_net_bar.rpc(on)
	else:
		_net_bar(on)


@rpc("authority", "call_local", "reliable")
func _net_bar(on: bool) -> void:
	if on == barred:
		return
	barred = on
	if on and is_open:
		is_open = false
		if _bar != null:
			_bar.set_deferred("disabled", false)
		_swing_leaf(0.0, SWING_TIME)
	if _bars == null:
		_bars = _portcullis()
		add_child(_bars)
		_bars.visible = false
	GameSfx.play_at(&"door", global_position)
	if _drop != null:
		_drop.kill()
	var down := Vector3.ZERO
	var up := Vector3(0, height, 0)
	if on:
		_bars.visible = true
		_bars.position = up
	if not is_inside_tree():
		_bars.position = down if on else up
		_bars.visible = on
		return
	_drop = create_tween()
	_drop.tween_property(_bars, "position", down if on else up, BAR_TIME) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN if on else Tween.EASE_OUT)
	if not on:
		_drop.tween_callback(func() -> void: _bars.visible = false)


## Iron bars across the doorway, on both faces of the door.
func _portcullis() -> Node3D:
	var root := Node3D.new()
	root.name = "Bars"
	var iron := StandardMaterial3D.new()
	iron.albedo_color = BAR_COLOR
	iron.metallic = 0.7
	iron.roughness = 0.45
	var opening := minf(width, DOOR_WIDTH * width / SPAN + 0.4)
	var count := maxi(3, roundi(opening / 0.4))
	for face: float in [-0.5, 0.5]:
		for index in count:
			var rod := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.05
			mesh.bottom_radius = 0.05
			mesh.height = height
			mesh.radial_segments = 6
			mesh.material = iron
			rod.mesh = mesh
			rod.position = Vector3(lerpf(-opening * 0.5, opening * 0.5, (index + 0.5) / count),
					height * 0.5, face)
			root.add_child(rod)
		for rise: float in [0.3, 0.65]:
			var rail := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = Vector3(opening, 0.12, 0.12)
			box.material = iron
			rail.mesh = box
			rail.position = Vector3(0, height * rise, face)
			root.add_child(rail)
	return root


## Host: shuts it again once nobody has been near it, or in it, for CLOSE_AFTER.
func _physics_process(delta: float) -> void:
	if not is_open or not NetworkManager.is_host():
		return
	if _someone_near():
		_clear_for = 0.0
		return
	_clear_for += delta
	if _clear_for >= CLOSE_AFTER:
		set_open(false)


func _someone_near() -> bool:
	for pid: int in PlayerRegistry.bodies:
		var body := PlayerRegistry.body_of(pid) as PlayerCharacter
		if body == null or not is_instance_valid(body) or body.is_dead:
			continue
		if _near(body.global_position, KEEP_OPEN):
			return true
	## Nor on anything standing in the doorway, which the door would shut into.
	if dungeon != null:
		for monster in dungeon.monsters:
			if is_instance_valid(monster) and not monster.is_dead \
					and _near(monster.global_position, width * 0.5 + 0.6):
				return true
	return false


func _near(at: Vector3, reach: float) -> bool:
	var offset := at - global_position
	return absf(offset.y) < 3.0 and Vector2(offset.x, offset.z).length() < reach


## Host: takes its padlocks off, spending a key, on every peer, and writes it into a saved world.
func unlock() -> void:
	if not is_locked() or not NetworkManager.is_host():
		return
	if NetworkManager.is_networked():
		_net_unlock.rpc()
	else:
		_net_unlock()
	var world := GameWorld.of(self)
	if world != null:
		world.save_progress.call_deferred()


@rpc("authority", "call_local", "reliable")
func _net_unlock() -> void:
	if not is_locked():
		return
	unlock_quietly()
	GameSfx.play_at(&"secret", global_position)


## Unlocked without a fanfare: a saved world loading, or someone joining. It stays shut.
func unlock_quietly() -> void:
	if not is_locked():
		return
	unlocked = true
	for padlock in _padlocks:
		padlock.queue_free()
	_padlocks.clear()


## The doors of `names` unlocked quietly (WorldPersistence.unlock_chests).
static func unlock_named(tree: SceneTree, names: PackedStringArray) -> void:
	for node in tree.get_nodes_in_group(GROUP):
		var door := node as DungeonDoor
		if door != null and names.has(String(door.name)):
			door.unlock_quietly()


static func unlocked_names(tree: SceneTree) -> PackedStringArray:
	var names := PackedStringArray()
	for node in tree.get_nodes_in_group(GROUP):
		var door := node as DungeonDoor
		if door != null and door.locked and door.unlocked:
			names.append(String(door.name))
	return names
