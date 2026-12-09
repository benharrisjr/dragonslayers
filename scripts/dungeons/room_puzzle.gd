class_name RoomPuzzle
extends Node3D

## What a dungeon room asks of the party before it gives up its small chest, which stands in the
## middle of the room (Dungeon._centre_chests). Every room with a small chest has one, chosen
## when the dungeon is built (Dungeon._set_puzzles), from the dungeon's name, so it is the same
## on every machine:
##
## - OPEN: the chest is there from the start.
## - FIGHT: the chest appears once every monster that lives in the room is beaten. While a
##   player is in the room with them, its doors are barred (DungeonDoor.set_barred): nobody
##   comes or goes until the fight is over, and then they swing open.
## - TORCHES: the room is dark -- its lamps turned right down (Dungeon.DARK_SHARE) -- and its
##   braziers cold (DungeonTorch). Light every one of them and the chest appears, and the room
##   is lit.
## - SWITCH: a plate in the floor (FloorSwitch), hidden under one of a few crates that anybody
##   can pick up and throw (a rock in the woods), or under a stone block to be pushed off it
##   (PushBlock). It shows once it is uncovered; step on it.
## - GAP, WATER, WIND: the chest is there from the start, but across something (RoomFloor): a
##   pit to dash-jump or hookshot over, deep water with a winding path through it, or a chasm
##   with a bridge over it that the wind blows a walker off.
##
## The host watches for each and tells every machine when a room is solved. A solved room stays
## solved: its name goes in with the unlocked chests, so a saved world and anyone joining know
## it too (solved_names, solve_named).

enum Kind { OPEN, FIGHT, TORCHES, SWITCH, GAP, WATER, WIND }

const GROUP := &"room_puzzles"
const KIND_NAMES := ["open", "fight", "torches", "switch", "gap", "water", "wind"]
## The kinds whose chest is there from the start: nothing to solve.
const FROM_THE_START: Array[Kind] = [Kind.OPEN, Kind.GAP, Kind.WATER, Kind.WIND]
## How often the host looks to see whether a room is solved, in seconds.
const CHECK_EVERY := 0.2
## How far in from its doorways a player has to be before a fight room bars them in.
const BAR_CLEAR := 2.6
## The pots a switch may hide under: how many, and how far apart.
const POTS := Vector2i(3, 5)
const POT_APART := 2.0
const POT_RADIUS := 0.6

var dungeon: Dungeon
## Which of the dungeon's areas it is (Dungeon.areas).
var area: int = -1
var kind: Kind = Kind.OPEN
var solved: bool = false
## Its doors are barred for a fight.
var barred: bool = false
var chests: Array[TreasureChest] = []
## The monsters that live in the room (a FIGHT).
var monsters: Array[Monster] = []
var torches: Array[DungeonTorch] = []
var switch: FloorSwitch
## What covers the switch: one of the dungeon's pots (its index in the dungeon's props), or a
## block.
var cover_pot: int = -1
var cover_block: PushBlock
## The pots and blocks in the room, all of them.
var pots: Array[int] = []
var blocks: Array[PushBlock] = []
## The floor of a room whose chest is across something (GAP, WATER, WIND).
var room_floor: RoomFloor

var _check_left: float = 0.0


func _init() -> void:
	add_to_group(GROUP)


## The middle of its room, in the world, on its floor.
func areas_middle() -> Vector3:
	var middle := dungeon.areas[area].get_center()
	return dungeon.to_global(Vector3(middle.x, dungeon.area_floor[area], middle.y))


## The room's doors: one in each doorway out of it.
func doors() -> Array[DungeonDoor]:
	var found: Array[DungeonDoor] = []
	for link: Dictionary in dungeon.links:
		if (link["a"] == area or link["b"] == area) and link["door"] != null:
			found.append(link["door"])
	return found


## Hides the chests until it is solved (every kind but those whose chest is there from the
## start, which are solved already).
func begin() -> void:
	if FROM_THE_START.has(kind):
		solved = true
		return
	for chest in chests:
		chest.conceal()


# --- the host watching -------------------------------------------------------------------------

## Every machine: the switch shows once whatever hid it has been moved (the lift and the push
## both reach every machine).
func _process(_delta: float) -> void:
	if switch != null:
		switch.visible = solved or uncovered()

func _physics_process(delta: float) -> void:
	if solved and not barred:
		return
	if not NetworkManager.is_host() or dungeon == null:
		return
	_check_left -= delta
	if _check_left > 0.0:
		return
	_check_left = CHECK_EVERY
	match kind:
		Kind.FIGHT:
			_watch_fight()
		Kind.TORCHES:
			var all_lit := true
			for torch in torches:
				all_lit = all_lit and torch.lit
			if all_lit:
				solve()
		Kind.SWITCH:
			if uncovered():
				for pid: int in PlayerRegistry.bodies:
					var body := PlayerRegistry.body_of(pid) as PlayerCharacter
					if body != null and not body.is_dead and switch.under(body.global_position):
						solve()
						break
				## A statue shoved onto it holds it down as well as anybody standing there.
				for node in get_tree().get_nodes_in_group(PlayerStatue.GROUP):
					if not solved and switch.under((node as Node3D).global_position):
						solve()


func _watch_fight() -> void:
	var standing := 0
	var in_room := true
	for monster in monsters:
		if is_instance_valid(monster) and not monster.is_dead:
			standing += 1
			in_room = in_room and dungeon.area_at(monster.global_position) == area
	if standing == 0:
		if not solved:
			solve()
		_bar(false, true)
		return
	## Players in the room, well clear of its doorways: shut them in with what lives there.
	var inside := 0
	var clear := true
	for pid: int in PlayerRegistry.bodies:
		var body := PlayerRegistry.body_of(pid) as PlayerCharacter
		if body == null or body.is_dead or dungeon.area_at(body.global_position) != area:
			continue
		inside += 1
		for door in doors():
			var offset := body.global_position - door.global_position
			clear = clear and Vector2(offset.x, offset.z).length() > BAR_CLEAR
	if inside == 0:
		_bar(false, false)
	elif clear and in_room and not barred:
		_bar(true, false)


## Bars its doors or lifts the bars, opening them after a fight that is won. A door shared with
## another room that is barring it stays barred.
func _bar(on: bool, won: bool) -> void:
	if on == barred:
		return
	barred = on
	for door in doors():
		if not on and _barred_elsewhere(door):
			continue
		door.set_barred(on)
		if won:
			door.set_open(true)


func _barred_elsewhere(door: DungeonDoor) -> bool:
	for node in get_tree().get_nodes_in_group(GROUP):
		var other := node as RoomPuzzle
		if other != null and other != self and other.barred and other.doors().has(door):
			return true
	return false


## Whether the switch is uncovered: its pot picked up, its block pushed off it.
func uncovered() -> bool:
	if switch == null:
		return false
	if cover_pot >= 0 and dungeon.can_lift(cover_pot):
		return false
	if cover_block != null:
		var offset := cover_block.position - switch.position
		if Vector2(offset.x, offset.z).length() < PushBlock.SIZE * 0.5 + FloorSwitch.SIZE * 0.5 - 0.2:
			return false
	return true


## Host: it is solved, on every peer.
func solve() -> void:
	if solved or not NetworkManager.is_host():
		return
	if NetworkManager.is_networked():
		_net_solve.rpc()
	else:
		_net_solve()


@rpc("authority", "call_local", "reliable")
func _net_solve() -> void:
	solve_quietly(false)


## Solved, with a chime as the chest appears, or `quietly` (a saved world, someone joining).
func solve_quietly(quietly: bool = true) -> void:
	if solved:
		return
	solved = true
	for torch in torches:
		torch.light_quietly()
	if kind == Kind.TORCHES and dungeon != null:
		dungeon.brighten(area, quietly)
	if switch != null:
		switch.press(quietly)
	for chest in chests:
		chest.reveal(quietly)


## The solved rooms that had something to solve, by name (saved with the unlocked chests).
static func solved_names(tree: SceneTree) -> PackedStringArray:
	var names := PackedStringArray()
	for node in tree.get_nodes_in_group(GROUP):
		var puzzle := node as RoomPuzzle
		if puzzle != null and not FROM_THE_START.has(puzzle.kind) and puzzle.solved:
			names.append(String(puzzle.name))
	return names


static func solve_named(tree: SceneTree, names: PackedStringArray) -> void:
	for node in tree.get_nodes_in_group(GROUP):
		var puzzle := node as RoomPuzzle
		if puzzle != null and names.has(String(puzzle.name)):
			puzzle.solve_quietly()


# --- building one ------------------------------------------------------------------------------

## Takes over the room's braziers: `count` of them become cold torches, the rest are taken away.
func make_dark(braziers: Array[Node3D], count: int) -> void:
	for index in braziers.size():
		if index < count:
			torches.append(DungeonTorch.on_brazier(braziers[index]))
		else:
			braziers[index].get_parent().remove_child(braziers[index])
			braziers[index].free()


## Hides a switch at `at` (the dungeon's space) under a block, which can be pushed anywhere in
## `keep_to`.
func hide_under_block(at: Vector3, keep_to: Rect2, tint: Color) -> void:
	_add_switch(at)
	var block := PushBlock.new()
	block.name = "Block%d" % blocks.size()
	add_child(block)
	block.setup(dungeon, keep_to, tint)
	block.position = at
	blocks.append(block)
	cover_block = block


## Hides a switch at the first of `spots` under a pot, with more pots on the rest.
func hide_under_pots(spots: Array[Vector3], woods: bool) -> void:
	_add_switch(spots[0])
	for index in spots.size():
		## The crates anybody can pick up on the map, or a rock among the trees.
		var pot := dungeon.add_pot(self, spots[index], POT_RADIUS,
				KayKit.forest("Rock_1_A") if woods else Chunk.CRATE_MODEL)
		pots.append(pot)
		if index == 0:
			cover_pot = pot


func _add_switch(at: Vector3) -> void:
	switch = FloorSwitch.new()
	add_child(switch)
	switch.position = at
