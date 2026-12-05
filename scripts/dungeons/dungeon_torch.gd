class_name DungeonTorch
extends Node3D

## A brazier in a dark room (RoomPuzzle.Kind.TORCHES) that starts out cold: a glow of embers in
## its bowl and no light. A player lights it with the interact button, standing at it, or with a
## lantern's fire dropped beside it (FirePatch). The host decides, and tells every machine; once
## lit it stays lit. Every torch of the room lit gives up the room's chest.
##
## It is built over one of the scene's braziers (Decor/Brazier<n>), whose own flame and light it
## hides until it is lit: it is a child of the brazier, named Torch, so it is the same node on
## every machine.

const GROUP := &"dungeon_torches"
## How near (on the flat) someone has to stand to light it.
const REACH := 2.2
const EMBER := Color(0.9, 0.25, 0.08)

var lit: bool = false

var _flame: Node3D
var _light: Light3D
var _embers: MeshInstance3D


## Takes over `brazier` (a Decor/Brazier<n> node with a Flame and a Light): out until lit.
static func on_brazier(brazier: Node3D) -> DungeonTorch:
	var torch := DungeonTorch.new()
	torch.name = "Torch"
	brazier.add_child(torch)
	torch._flame = brazier.get_node_or_null("Flame") as Node3D
	torch._light = brazier.get_node_or_null("Light") as Light3D
	torch._build()
	torch._show()
	return torch


func _build() -> void:
	add_to_group(GROUP)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = EMBER
	glow.emission_enabled = true
	glow.emission = EMBER
	glow.emission_energy_multiplier = 1.4
	var coals := SphereMesh.new()
	coals.radius = 0.28
	coals.height = 0.16
	coals.radial_segments = 8
	coals.rings = 3
	coals.material = glow
	_embers = MeshInstance3D.new()
	_embers.name = "Embers"
	_embers.mesh = coals
	var bowl := _flame.position if _flame != null else Vector3(0, 1.4, 0)
	_embers.position = Vector3(bowl.x, bowl.y - 0.12, bowl.z)
	add_child(_embers)


func _show() -> void:
	if _flame != null:
		_flame.visible = lit
	if _light != null:
		_light.visible = lit
	if _embers != null:
		_embers.visible = not lit


## Whether a body at `at` is standing where it can light this.
func in_reach(at: Vector3) -> bool:
	var offset := at - global_position
	return absf(offset.y) < 2.0 and Vector2(offset.x, offset.z).length() < REACH


## The unlit torch nearest `at` in reach of it, or null.
static func reachable(tree: SceneTree, at: Vector3) -> DungeonTorch:
	var best: DungeonTorch = null
	var best_distance := INF
	for node in tree.get_nodes_in_group(GROUP):
		var torch := node as DungeonTorch
		if torch == null or torch.lit or not torch.in_reach(at):
			continue
		var distance := torch.global_position.distance_to(at)
		if distance < best_distance:
			best_distance = distance
			best = torch
	return best


## Owner side: `player` pressed interact at it.
func try_light(player: PlayerCharacter) -> bool:
	if lit or player == null or not in_reach(player.global_position):
		return false
	if NetworkManager.is_host():
		_request_light(player.pid)
	else:
		_request_light.rpc_id(1, player.pid)
	return true


@rpc("any_peer", "call_local", "reliable")
func _request_light(pid: int) -> void:
	if not NetworkManager.is_host() or lit:
		return
	var body := PlayerRegistry.body_of(pid) as PlayerCharacter
	if body == null or body.is_dead or not in_reach(body.global_position):
		return
	light()


## Host: lights it on every peer.
func light() -> void:
	if lit or not NetworkManager.is_host():
		return
	if NetworkManager.is_networked():
		_net_light.rpc()
	else:
		_net_light()


@rpc("authority", "call_local", "reliable")
func _net_light() -> void:
	if lit:
		return
	light_quietly()
	GameSfx.play_at(&"lantern", global_position)


## Lit without a sound: its room was solved already (a saved world, someone joining).
func light_quietly() -> void:
	lit = true
	_show()


## Host: a lantern's fire at `at`, `radius` across, lights every torch it reaches.
static func light_near(tree: SceneTree, at: Vector3, radius: float) -> void:
	if not NetworkManager.is_host():
		return
	for node in tree.get_nodes_in_group(GROUP):
		var torch := node as DungeonTorch
		if torch != null and not torch.lit:
			var offset := torch.global_position - at
			if absf(offset.y) < 2.0 and Vector2(offset.x, offset.z).length() < radius + 1.2:
				torch.light()
