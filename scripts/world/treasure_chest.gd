class_name TreasureChest
extends StaticBody3D

## A chest. Walk up, press interact, get paid.
##
## Two sorts, told apart by size. A small chest holds gems (and now and then a heart), which fly
## out in front of it when it is opened. A large chest holds one item (`item_id`) and nothing
## else: the one who opens it takes it out and holds it up (PlayerCharacter.receive_from_chest).
## Someone who already has that item cannot take it -- the chest shows it to them and shuts again
## with it still inside, for a friend.

signal opened(chest: TreasureChest)

## KayKit's dungeon chests: a wooden one, and a bigger gold-banded one for the gear chests. Each
## is a body with its lid as a child node, pivoted on the hinge at the back.
const MODEL := "chest"
const LARGE_MODEL := "chest_large_gold"
## Twice the kit's natural fit for this world, so a chest reads from across a chunk.
const SIZE := 2.0
## The kit's chest is 1.6 m across; this makes it the 2 m (SIZE) the chests have always been.
const MODEL_SCALE := 1.25
## Its large chest is 2.1 m across; this makes it 1.4 times the small one, as before.
const LARGE_MODEL_SCALE := 1.33
const INTERACT_RADIUS := 3.8
## How far the lid swings back on its hinge when opened (degrees), and how long it takes.
const LID_OPEN := -110.0
const LID_TIME := 0.5

@export var is_large: bool = false

var gold_value: int = 20
## The piece of gear inside, or &"" for a chest that only holds gold.
var item_id: StringName = &""
var is_open: bool = false
## A dungeon's big chest stays locked until its guardian is beaten (Dungeon). Opened chests are
## never locked.
var locked: bool = false
## It has a dungeon's key in it as well (Dungeon._lock_up).
var holds_key: bool = false
## A small chest with a heart in it besides the gems (a dungeon's side chests).
var holds_heart: bool = false
## While it is open to show its item to someone who cannot take it, before it shuts again.
var _showing: bool = false
## Not there yet: a dungeon room's chest that appears once the room's puzzle is solved
## (RoomPuzzle). Unseen and not solid until then, and nobody can open it.
var concealed: bool = false
var _layer: int = 1

var _lid: Node3D
var _model: Node3D
var _padlock: Node3D
var _prompt: Node3D


## `large` is for a chest holding an item: set `item_id` as well, before or after.
func setup(large: bool, value: int) -> void:
	is_large = large
	gold_value = value
	add_to_group("chests")
	_build_visual()

	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.0, 0.7, 0.8) * SIZE * (1.4 if large else 1.0)
	shape.shape = box
	shape.position.y = box.size.y * 0.5
	add_child(shape)


## Called by a player standing close enough and pressing interact. Host-authoritative so two
## players cannot both open the same chest on the same frame.
func try_open(player: PlayerCharacter) -> bool:
	if is_open or _showing or concealed or player == null:
		return false
	if locked:
		GameSfx.play_at(&"door", global_position)
		return false
	if player.global_position.distance_to(global_position) > INTERACT_RADIUS:
		return false
	if not NetworkManager.is_host():
		_request_open.rpc_id(1, player.pid)
		return true
	_request_open(player.pid)
	return true


## Host: `pid` asks to open it. An item goes to them if they can take it; if they cannot, the
## chest only shows it to them and stays shut.
@rpc("any_peer", "call_local", "reliable")
func _request_open(pid: int) -> void:
	if not NetworkManager.is_host() or is_open or locked or _showing or concealed:
		return
	if item_id != &"":
		var opener := PlayerRegistry.body_of(pid) as PlayerCharacter
		if opener == null or opener.is_dead:
			return
		if not opener.can_take(item_id):
			if NetworkManager.is_networked():
				_net_show_item.rpc(pid)
			else:
				_net_show_item(pid)
			return
	if NetworkManager.is_networked():
		_net_open.rpc(pid)
	else:
		_net_open(pid)


## Opened by `pid`, on every peer. A chest's item goes straight into their hands.
@rpc("authority", "call_local", "reliable")
func _net_open(pid: int = 0) -> void:
	if is_open:
		return
	is_open = true
	GameSfx.play_at(&"chest", global_position)
	_play_open()
	if _prompt != null:
		_prompt.visible = false
	if item_id != &"":
		var opener := PlayerRegistry.body_of(pid) as PlayerCharacter
		if opener != null:
			opener.receive_from_chest(item_id, self)
	opened.emit(self)


## How long a chest stays open showing its item to someone who already has one, before it shuts.
const SHOW_TIME := 2.6


## On every peer: the lid opens, the item rises into view and sinks back, and the lid shuts on
## it. Nobody takes it; it is there for the next to open the chest. The one who tried is told why.
@rpc("authority", "call_local", "reliable")
func _net_show_item(pid: int) -> void:
	if is_open or _showing:
		return
	_showing = true
	GameSfx.play_at(&"chest", global_position)
	_play_open()
	var shown := ItemDB.build_model(item_id)
	shown.scale = Vector3.ONE * 1.2
	shown.position = Vector3(0.0, 0.4 * _scale(), 0.0)
	add_child(shown)
	var spin := shown.create_tween()
	spin.tween_property(shown, "rotation:y", TAU, SHOW_TIME)
	var rise := create_tween()
	rise.tween_property(shown, "position:y", 1.5 * _scale(), 0.5) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	rise.tween_interval(SHOW_TIME - 1.1)
	rise.tween_property(shown, "position:y", 0.3 * _scale(), 0.35) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	rise.tween_callback(func() -> void:
		shown.queue_free()
		_play_close())
	var opener := PlayerRegistry.body_of(pid) as PlayerCharacter
	if opener != null and opener.is_local_player():
		opener.announce(PackedStringArray([
				"You already have this but maybe one of your friends can use it."]),
				SHOW_TIME + 0.4)


func _play_close() -> void:
	if _lid == null:
		_showing = false
		return
	var swing := create_tween()
	swing.tween_property(_lid, "rotation_degrees:x", 0.0, 0.3) \
			.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	swing.tween_callback(func() -> void: _showing = false)
	GameSfx.play_at(&"door", global_position)


## Already opened in an earlier session of a saved world (or before someone joined): shown open,
## with nothing spilling out -- `opened` is not emitted, so no loot is spawned again.
func set_open_quietly() -> void:
	if is_open:
		return
	unlock_quietly()
	## Opened already in a saved world, so its room's puzzle was solved then.
	reveal(true)
	is_open = true
	if _lid != null:
		_lid.rotation_degrees.x = LID_OPEN
	if _prompt != null:
		_prompt.visible = false


## Hides it until its room gives it up (reveal). Every peer, at build time.
func conceal() -> void:
	if concealed or is_open:
		return
	concealed = true
	visible = false
	_layer = collision_layer
	collision_layer = 0


## It appears: with a chime, or `quietly` (a saved world loading, someone joining).
func reveal(quietly: bool = false) -> void:
	if not concealed:
		return
	concealed = false
	visible = true
	collision_layer = _layer
	if not quietly:
		GameSfx.play_at(&"secret", global_position)
		if is_inside_tree():
			scale = Vector3.ONE * 0.2
			create_tween().tween_property(self, "scale", Vector3.ONE, 0.45) \
					.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Locks it, with a padlock on the front to show it. Every peer, at build time.
func lock() -> void:
	if locked or is_open:
		return
	locked = true
	_padlock = Node3D.new()
	_padlock.name = "Padlock"
	var body := BoxMesh.new()
	body.size = Vector3(0.5, 0.45, 0.2)
	var shackle := TorusMesh.new()
	shackle.inner_radius = 0.12
	shackle.outer_radius = 0.18
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.95, 0.75, 0.25)
	gold.metallic = 0.6
	gold.roughness = 0.35
	body.material = gold
	shackle.material = gold
	var block := MeshInstance3D.new()
	block.mesh = body
	_padlock.add_child(block)
	var loop := MeshInstance3D.new()
	loop.mesh = shackle
	loop.rotation_degrees.x = 90.0
	loop.position.y = 0.28
	_padlock.add_child(loop)
	## On the front, over the seam between the body and the lid.
	_padlock.position = Vector3(0.0, 0.58, (0.85 if is_large else 0.65) + 0.08) * _scale()
	add_child(_padlock)


## Host: takes the lock off, on every peer.
func unlock() -> void:
	if not locked or not NetworkManager.is_host():
		return
	if NetworkManager.is_networked():
		_net_unlock.rpc()
	else:
		_net_unlock()


@rpc("authority", "call_local", "reliable")
func _net_unlock() -> void:
	if not locked:
		return
	unlock_quietly()
	GameSfx.play_at(&"secret", global_position)


## Unlocked without a fanfare: a saved world loading, or someone joining.
func unlock_quietly() -> void:
	locked = false
	if _padlock != null:
		_padlock.queue_free()
		_padlock = null


## Where loot leaves from: just inside the open lid, over the middle of the chest.
func mouth_position() -> Vector3:
	return to_global(Vector3(0.0, 0.75 * _scale(), 0.0))


func _scale() -> float:
	return LARGE_MODEL_SCALE if is_large else MODEL_SCALE


## The lid flies open: a quick pop to start, a swing back on its hinge past open that settles,
## and the chest hops and squashes as it goes, so opening one feels like a small event.
func _play_open() -> void:
	if _lid != null:
		var swing := create_tween()
		swing.tween_property(_lid, "rotation_degrees:x", -14.0, 0.08) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		swing.tween_property(_lid, "rotation_degrees:x", LID_OPEN, LID_TIME) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if _model != null:
		var base := _model.scale
		var hop := create_tween()
		hop.tween_property(_model, "scale", base * Vector3(1.08, 0.88, 1.08), 0.08)
		hop.tween_property(_model, "scale", base * Vector3(0.96, 1.1, 0.96), 0.12)
		hop.tween_property(_model, "scale", base, 0.25) \
				.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


func _build_visual() -> void:
	var packed: PackedScene = load(KayKit.dungeon(LARGE_MODEL if is_large else MODEL))
	if packed != null:
		_model = packed.instantiate() as Node3D
		_model.scale = Vector3.ONE * _scale()
		add_child(_model)
		## The lid is its own node, already pivoted on the hinge: swinging it about x opens it.
		for node in _model.find_children("*_lid", "Node3D", true, false):
			_lid = node as Node3D
			break

	## A floating marker so a chest is findable across a 64 m chunk full of trees.
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.25, 0.25, 0.25)
	var material := StandardMaterial3D.new()
	var color := Color(1.0, 0.85, 0.3) if not is_large else Color(0.6, 0.85, 1.0)
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = material
	_prompt = MeshInstance3D.new()
	_prompt.mesh = mesh
	_prompt.position.y = 1.9 * SIZE
	add_child(_prompt)
