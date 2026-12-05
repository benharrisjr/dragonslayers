class_name Dungeon
extends LootArea

## One of the eight dungeons: a hand-built scene (scenes/dungeons/<id>.tscn), not generated.
##
## Each is laid out in the editor with plain nodes -- CSG boxes for floors and walls, lights and
## props for dressing -- plus markers for what lives there: MonsterSpots, ChestSpots, one of each
## marked as the guardian and the big chest, an Entry marker where you arrive and a DoorSpot that
## is the way out. GameWorld instances all eight on every machine, off the edge of the map, and
## build() swaps the markers for real monsters and chests, named by scene order so they are the
## same nodes everywhere and a saved world can remember which chests are open.
##
## The big chest holds `reward_item` and is locked until the guardian falls.

const GROUP := &"dungeons"
## Every dungeon, in the order they are laid out beside the map.
const IDS: Array[StringName] = [&"well", &"fields", &"desert", &"plains", &"forest",
		&"temple_low", &"temple_high", &"lake"]
const SCENE_DIR := "res://scenes/dungeons/"
## Off the edge of the map (which is 512 m across), well apart from one another: further than
## anything is drawn or anything is simulated, so a dungeon never sees another, or the map.
const ORIGIN := Vector3(1400.0, 0.0, 256.0)
const SPACING := 320.0
## Space round the floors still counted as inside, and how far above and below.
const BOUNDS_MARGIN := 6.0
## The lamps over each room (_light_up): how far apart, how high, how far each reaches, how
## bright, and their colour underground and in a house.
const LAMP_APART := 11.0
const LAMP_HEIGHT := 5.0
const LAMP_REACH := 15.0
const LAMP_ENERGY := 2.2
const LAMP_COLOR := Color(1.0, 0.86, 0.68)
const LAMP_HOME := Color(1.0, 0.9, 0.76)
## How much of their light a dark room's lamps give until its torches are all lit: enough to
## make out the floor and what moves on it, no more. And their colour, a cold blue.
const DARK_SHARE := 0.12
const DARK_COLOR := Color(0.55, 0.62, 0.9)

@export var dungeon_id: StringName = &""
@export var display_name: String = ""
## What the big chest holds (an ItemDB id).
@export var reward_item: StringName = &"heart"

## A room behind a door in a cliff (CaveRoom), not one of the eight: built in code, and kept in
## a row of its own.
var cave: bool = false
var cave_kind: int = -1
## Somebody's house (HouseRoom): in the caves' row, but lit like a home, not like underground.
var home: bool = false

var boss: Monster
var big_chest: TreasureChest
var monsters: Array[Monster] = []
var chests: Array[TreasureChest] = []
## The space this dungeon takes up, in world coordinates.
var bounds := AABB()

## Its rooms, each a rectangle of floor in the dungeon's own space (x, z), in scene order. The camera keeps to the one its player is in (PlayerCamera), and the map draws the
## ones that have been walked into (DungeonMap).
##
## How rooms are laid out (the tests hold every dungeon to it): a room is one or more cells,
## each a floor box under Geometry. A room of one cell is named Room<n>; a bigger room is cells
## named Room<n>_0, Room<n>_1 and so on, side by side with no wall between them, which together
## make one rectangle. Each cell has at most one doorway out on each of its four sides -- north,
## east, south and west -- so a big room has at most one doorway in each stretch of its outside
## wall that is one cell long. There are no corridors: rooms are laid against one another, a
## wall between them, and a doorway is a gap in that wall (a door in it, _hang_doors).
var areas: Array[Rect2] = []
## The cells each area is made of (see areas): one rectangle for a room of one cell.
var area_cells: Array = []
## How high each area's floor is over the dungeon's ground floor: 0, or a tier up a flight of
## stairs (StairSpot, DungeonKit.TIER) for a room laid out that way.
var area_floor: Array[float] = []
## The doorways between them: {"a", "b" (areas), "at" (the middle of the doorway, x and z),
## "across_x" (whether it is crossed going east-west), "width", "door" (its DungeonDoor)}.
var links: Array[Dictionary] = []
## The areas a player on this machine has been in.
var visited: Dictionary = {}
## How far the walls stand out past the floor they go round, in metres: what the camera's mask
## leaves showing round a room.
var wall_reach: float = 0.12
## Every door, one in each doorway out of a room (_hang_doors), and the ones of them that are
## locked (_lock_up).
var doors: Array[DungeonDoor] = []
var locks: Array[DungeonDoor] = []
## The chests with a key in them, one for each locked door.
var key_chests: Array[TreasureChest] = []
## What each room with a small chest asks before it gives the chest up (RoomPuzzle), and the
## rooms left dark for it (no lamps: lit by their own torches).
var puzzles: Array[RoomPuzzle] = []
## The rooms whose floor is not all floor (RoomFloor): a pit, water or a chasm in them.
var floors: Array[RoomFloor] = []
var dark_areas: Dictionary = {}
## A dark room's lamps, by area, turned down to DARK_SHARE until it is solved (brighten).
var _dim_lamps: Dictionary = {}
## The walls, as rectangles of the floor plan (x, z), for finding where a doorway's door goes.
var _walls: Array[Rect2] = []

var _entry: Node3D
var _exit: DoorSpot


static func scene_path(id: StringName) -> String:
	return SCENE_DIR + String(id) + ".tscn"


static func origin_for(index: int) -> Vector3:
	return ORIGIN + Vector3(SPACING * index, 0.0, 0.0)


## Places this dungeon at its spot beside the map and fills it in. Every peer, at world build.
func build(index: int) -> void:
	name = "Dungeon_%s" % dungeon_id
	position = CaveRoom.origin_for(index) if cave else origin_for(index)
	add_to_group(GROUP)
	_entry = find_child("Entry", true, false) as Node3D
	var monster_root := Node3D.new()
	monster_root.name = "Monsters"
	add_child(monster_root)
	var chest_root := Node3D.new()
	chest_root.name = "Chests"
	add_child(chest_root)
	var monster_count := 0
	var chest_count := 0
	for node in _walk(self):
		if node is MonsterSpot:
			var spot := node as MonsterSpot
			var monster := _spawn_monster(spot, monster_root,
					"Boss_D%s" % dungeon_id if spot.boss else "Monster_D%s_%02d" % [dungeon_id, monster_count])
			if monster == null:
				continue
			if spot.boss:
				boss = monster
				monster.loot_dropped.connect(_on_boss_down)
			else:
				monster_count += 1
		elif node is ChestSpot:
			var spot := node as ChestSpot
			var chest := TreasureChest.new()
			chest.name = "BigChest_D%s" % dungeon_id if spot.big else "Chest_D%s_%02d" % [dungeon_id, chest_count]
			chest_root.add_child(chest)
			chest.global_transform = Transform3D(Basis(Vector3.UP, spot.global_rotation.y), spot.global_position)
			## The big chest holds the dungeon's reward and nothing else, and is a large chest; the
			## rest hold gems, the larger of them a heart as well, and are small.
			if spot.big:
				chest.item_id = reward_item
			chest.setup(chest.item_id != &"", spot.gold)
			chest.holds_heart = spot.large and not spot.big
			chest.opened.connect(_on_chest_opened)
			if spot.big:
				big_chest = chest
			else:
				chest_count += 1
			chests.append(chest)
		elif node is DoorSpot:
			_exit = node
	if big_chest != null and boss != null:
		big_chest.lock()
	if not home:
		DungeonKit.raise_walls(self)
	bounds = _measure()
	_plan()
	if not cave and not home:
		_hang_doors()
		_centre_chests()
	if not cave and boss != null:
		_lock_up()
	if not cave and not home:
		_set_puzzles()
	## Each monster walks a round of the room it is in, and keeps to it.
	for monster in monsters:
		var area := area_at(monster.global_position)
		if area >= 0:
			var rect := areas[area]
			var room_floor := floor_at(rect.get_center())
			if room_floor != null and room_floor.near.has_area():
				rect = room_floor.near
			monster.plan_patrol(Rect2(global_position.x + rect.position.x,
					global_position.z + rect.position.y, rect.size.x, rect.size.y))
	## Stone over the boxes it is laid out with, and things in its rooms. A house has its own.
	if not home:
		DungeonKit.skin(self)
		DungeonKit.dress(self)
	_light_up()


## Lamps over every room, a few metres apart: with the braziers and whatever else burns
## down here, the only light there is -- no sun reaches a dungeon, a cliff room or a house, and
## the dark has none of its own (make_environment).
func _light_up() -> void:
	var lamps := Node3D.new()
	lamps.name = "Lamps"
	add_child(lamps)
	for index in areas.size():
		var dark := dark_areas.has(index) and not _solved(index)
		var area := areas[index]
		var across := maxi(1, roundi(area.size.x / LAMP_APART))
		var deep := maxi(1, roundi(area.size.y / LAMP_APART))
		for z in deep:
			for x in across:
				var lamp := OmniLight3D.new()
				lamp.light_color = DARK_COLOR if dark else (LAMP_HOME if home else LAMP_COLOR)
				lamp.light_energy = LAMP_ENERGY * (DARK_SHARE if dark else 1.0)
				if dark_areas.has(index):
					if not _dim_lamps.has(index):
						_dim_lamps[index] = []
					(_dim_lamps[index] as Array).append(lamp)
				lamp.omni_range = LAMP_REACH
				lamp.omni_attenuation = 0.7
				lamp.position = Vector3(area.position.x + (x + 0.5) * area.size.x / across,
						area_floor[index] + LAMP_HEIGHT, area.position.y + (z + 0.5) * area.size.y / deep)
				lamps.add_child(lamp)


func _solved(area: int) -> bool:
	for puzzle in puzzles:
		if puzzle.area == area:
			return puzzle.solved
	return true


## A dark room's lamps come up to full once its torches are all lit (RoomPuzzle).
func brighten(area: int, quickly: bool = false) -> void:
	for lamp: OmniLight3D in _dim_lamps.get(area, []):
		if not is_instance_valid(lamp):
			continue
		lamp.light_color = LAMP_COLOR
		if quickly or not lamp.is_inside_tree():
			lamp.light_energy = LAMP_ENERGY
		else:
			lamp.create_tween().tween_property(lamp, "light_energy", LAMP_ENERGY, 1.5)


func _spawn_monster(spot: MonsterSpot, parent: Node3D, monster_name: String) -> Monster:
	var data := MonsterDB.get_monster(spot.monster_id)
	if data == null:
		push_warning("%s: no monster called %s" % [name, spot.monster_id])
		return null
	var monster := Monster.new()
	monster.name = monster_name
	Chunk._add_body_shape(monster, 0.45 * data.scale, 1.7 * data.scale)
	parent.add_child(monster)
	monster.global_position = spot.global_position + Vector3.UP * 0.4
	monster.reset_physics_interpolation()
	monster.configure(data)
	monster.loot_dropped.connect(_on_monster_died)
	monsters.append(monster)
	return monster


## Host: the guardian is down; the big chest opens up, on every peer.
func _on_boss_down(_monster: Monster) -> void:
	if big_chest != null and NetworkManager.is_host():
		big_chest.unlock()


## Every node under `root`, depth first, in scene order.
static func _walk(root: Node) -> Array[Node]:
	var out: Array[Node] = []
	for child in root.get_children():
		out.append(child)
		out.append_array(_walk(child))
	return out


## The floors and walls, plus a margin: what counts as being in here.
func _measure() -> AABB:
	var box := AABB()
	var first := true
	for node in _walk(self):
		if not node is CSGBox3D:
			continue
		var csg := node as CSGBox3D
		var size := csg.size * csg.global_basis.get_scale().abs()
		var piece := AABB(csg.global_position - size * 0.5, size)
		box = piece if first else box.merge(piece)
		first = false
	if first:
		box = AABB(global_position - Vector3(40, 10, 40), Vector3(80, 20, 80))
	return box.grow(BOUNDS_MARGIN)


# --- rooms, doors and keys -------------------------------------------------------------------

## Works out the rooms from the floor boxes, and the doorways from where two of them
## meet with no wall between.
func _plan() -> void:
	var geometry := get_node_or_null("Geometry") as Node3D
	if geometry == null:
		return
	var walls: Array[Rect2] = []
	var grouped := {}
	for node in geometry.get_children():
		var box := node as CSGBox3D
		if box == null:
			continue
		var at: Vector3 = geometry.transform * box.position
		var rect := Rect2(at.x - box.size.x * 0.5, at.z - box.size.z * 0.5, box.size.x, box.size.z)
		if box.size.y > DungeonKit.FLOOR_HEIGHT:
			walls.append(rect)
			continue
		## The cells of one room (Room<n>_<cell>) are one area.
		var room := String(box.name).get_slice("_", 0)
		if grouped.has(room):
			var index: int = grouped[room]
			areas[index] = areas[index].merge(rect)
			(area_cells[index] as Array).append(rect)
			continue
		grouped[room] = areas.size()
		areas.append(rect)
		area_cells.append([rect])
		area_floor.append(at.y + box.size.y * 0.5)
	_walls = walls
	for a in areas.size():
		for b in range(a + 1, areas.size()):
			var link := _doorway(areas[a], areas[b], walls)
			if not link.is_empty():
				link["a"] = a
				link["b"] = b
				link["door"] = null
				links.append(link)


## The doorway between two areas, if they share an edge with a gap in the walls along it.
static func _doorway(one: Rect2, two: Rect2, walls: Array[Rect2]) -> Dictionary:
	for across_x: bool in [true, false]:
		## Along the edge is z for areas side by side (crossed going east-west), else x.
		var line := INF
		var one_low := one.position.x if across_x else one.position.y
		var one_high := one.end.x if across_x else one.end.y
		var two_low := two.position.x if across_x else two.position.y
		var two_high := two.end.x if across_x else two.end.y
		if absf(one_high - two_low) < 0.1:
			line = one_high
		elif absf(two_high - one_low) < 0.1:
			line = two_high
		if line == INF:
			continue
		var from := maxf(one.position.y, two.position.y) if across_x else maxf(one.position.x, two.position.x)
		var to := minf(one.end.y, two.end.y) if across_x else minf(one.end.x, two.end.x)
		if to - from < 1.0:
			continue
		## The longest stretch of the shared edge with no wall standing on it.
		var best_from := 0.0
		var best := 0.0
		var run_from := from
		var step := 0.25
		var along := from + step * 0.5
		while along < to + step:
			var point := Vector2(line, along) if across_x else Vector2(along, line)
			var walled := along >= to
			for wall in walls:
				walled = walled or wall.grow(0.05).has_point(point)
			if walled:
				var run := along - step * 0.5 - run_from
				if run > best:
					best = run
					best_from = run_from
				run_from = along + step * 0.5
			along += step
		if best < 1.5:
			continue
		var middle := best_from + best * 0.5
		return {"at": Vector2(line, middle) if across_x else Vector2(middle, line),
				"across_x": across_x, "width": best}
	## Or one runs into the other (a room laid into the side of another):
	## the doorway is where they overlap, crossed the short way.
	var shared := one.intersection(two)
	if shared.size.x < 0.5 or shared.size.y < 0.5:
		return {}
	var across := shared.size.x < shared.size.y
	if is_equal_approx(shared.size.x, shared.size.y):
		var apart := two.get_center() - one.get_center()
		across = absf(apart.x) > absf(apart.y)
	var length := shared.size.y if across else shared.size.x
	var depth := shared.size.x if across else shared.size.y
	var longest := 0.0
	var longest_from := 0.0
	var start := 0.0
	var at := 0.125
	while at < length + 0.25:
		var clear := false
		var over := 0.125
		while over < depth and at < length:
			var point := shared.position + (Vector2(over, at) if across else Vector2(at, over))
			var walled := false
			for wall in walls:
				walled = walled or wall.grow(0.05).has_point(point)
			clear = clear or not walled
			over += 0.25
		if not clear:
			if at - 0.125 - start > longest:
				longest = at - 0.125 - start
				longest_from = start
			start = at + 0.125
		at += 0.25
	if longest < 1.5:
		return {}
	var middle_of := longest_from + longest * 0.5
	return {"at": shared.position + (Vector2(depth * 0.5, middle_of) if across else Vector2(middle_of, depth * 0.5)),
			"across_x": across, "width": longest}


## The area a point (in the world) is in. Someone already in `current` stays in it until they
## are well into the next, so standing in a doorway does not flicker between the two. -1 if the
## dungeon has no areas.
func area_at(at: Vector3, current: int = -1) -> int:
	var local := to_local(at)
	var point := Vector2(local.x, local.z)
	if current >= 0 and current < areas.size() and areas[current].grow(0.7).has_point(point):
		return current
	var nearest := -1
	var nearest_distance := INF
	for index in areas.size():
		var rect := areas[index]
		if rect.has_point(point):
			return index
		var distance := point.distance_to(point.clamp(rect.position, rect.end))
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = index
	return nearest


## How many doorways each area is from `from`, not going through any of `without` (links, by
## index). Areas that cannot be reached are left out.
func steps_from(from: int, without: Array = []) -> Dictionary:
	var steps := {from: 0}
	var queue: Array[int] = [from]
	while not queue.is_empty():
		var here: int = queue.pop_front()
		for index in links.size():
			if without.has(index):
				continue
			var link := links[index]
			var next := -1
			if link["a"] == here:
				next = link["b"]
			elif link["b"] == here:
				next = link["a"]
			if next >= 0 and not steps.has(next):
				steps[next] = int(steps[here]) + 1
				queue.append(next)
	return steps


## Locks the way to the guardian: the last doorway on the way there that there is no way round
## and that leaves a chest on this side of it to hold the key -- the furthest such chest from
## the way in. Where the guardian's room has more than one way in, every one of them is locked,
## with a key for each if there are chests enough (and one key at least: any one door will do).
func _lock_up() -> void:
	if areas.is_empty() or _entry == null:
		return
	var start := area_at(_entry.global_position)
	var goal := area_at(boss.global_position)
	var open := steps_from(start)
	if start == goal or not open.has(goal):
		return
	## The doorways on the way, nearest the guardian first.
	var way: Array[int] = []
	var here := goal
	while here != start:
		for index in links.size():
			var link := links[index]
			var other: int = link["b"] if link["a"] == here else (link["a"] if link["b"] == here else -1)
			if other >= 0 and open.has(other) and int(open[other]) == int(open[here]) - 1:
				way.append(index)
				here = other
				break
	var choices: Array = []
	for index in way:
		choices.append([index])
	var round: Array = []
	for index in links.size():
		if links[index]["a"] == goal or links[index]["b"] == goal:
			round.append(index)
	choices.append(round)
	for shut: Array in choices:
		var near := steps_from(start, shut)
		if near.has(goal):
			continue
		## The chests on this side, furthest from the way in first.
		var holders: Array[TreasureChest] = []
		for chest in chests:
			if chest != big_chest and near.has(area_at(chest.global_position)):
				holders.append(chest)
		holders.sort_custom(func(one: TreasureChest, two: TreasureChest) -> bool:
			var far_one := int(near[area_at(one.global_position)])
			var far_two := int(near[area_at(two.global_position)])
			return far_one > far_two or (far_one == far_two and chests.find(one) < chests.find(two)))
		if holders.is_empty():
			continue
		for holder in holders.slice(0, shut.size()):
			holder.holds_key = true
			holder.opened.connect(_on_key_found)
			key_chests.append(holder)
		for index: int in shut:
			var door := _door_for(index)
			door.lock()
			locks.append(door)
		return


## A door in every doorway between two rooms (DungeonDoor).
func _hang_doors() -> void:
	for index in links.size():
		_door_for(index)


## The door in the doorway of links[index], hung there now if it has none yet: in the middle of
## the wall it is in, level with the higher of the two floors it is between, with the wall
## carried on over it to the top, and down under it to the lower floor if the two are not level
## (the room a flight of stairs leads up to).
func _door_for(index: int) -> DungeonDoor:
	var link := links[index]
	if link["door"] != null:
		return link["door"]
	var at := _door_place(link)
	var level := maxf(area_floor[link["a"]], area_floor[link["b"]])
	var below := level - minf(area_floor[link["a"]], area_floor[link["b"]])
	var door := DungeonDoor.new()
	door.name = "Door_D%s_%d" % [dungeon_id, doors.size()]
	door.link = index
	add_child(door)
	door.position = Vector3(at.x, level, at.y)
	door.rotation.y = PI * 0.5 if link["across_x"] else 0.0
	var tint := _wall_tint()
	var woods: bool = DungeonKit.theme_of(self).get("woods", false)
	door.setup(self, link["width"], DungeonKit.TIER,
			DungeonKit.WALL_SHOWN - level - DungeonKit.TIER, tint, woods, below)
	link["door"] = door
	doors.append(door)
	return door


## The colour of its stone: its first wall's.
func _wall_tint() -> Color:
	var geometry := get_node_or_null("Geometry")
	if geometry != null:
		for node in geometry.get_children():
			if node is CSGBox3D and (node as CSGBox3D).size.y > DungeonKit.FLOOR_HEIGHT:
				return DungeonKit._tint((node as CSGBox3D).material)
	return Color.WHITE


## Where in the floor plan a doorway's door stands: across the doorway from `at`, the middle of
## the wall it is let into (a wall running the doorway's way at either end of it, all the way
## through), or `at` itself if no wall is there.
func _door_place(link: Dictionary) -> Vector2:
	var at: Vector2 = link["at"]
	var across_x: bool = link["across_x"]
	var half: float = link["width"] * 0.5 + 0.3
	var along := Vector2(0, half) if across_x else Vector2(half, 0)
	var runs: Array = []
	var offset := -2.5
	while offset <= 2.5:
		var centre := at + (Vector2(offset, 0) if across_x else Vector2(0, offset))
		if _walled(centre + along, not across_x) and _walled(centre - along, not across_x):
			if runs.is_empty() or offset - float((runs.back() as Array)[1]) > 0.06:
				runs.append([offset, offset])
			else:
				(runs.back() as Array)[1] = offset
		offset += 0.05
	var best := INF
	for run: Array in runs:
		var middle := (float(run[0]) + float(run[1])) * 0.5
		if absf(middle) < absf(best):
			best = middle
	if best == INF:
		return at
	return at + (Vector2(best, 0) if across_x else Vector2(0, best))


## Whether `point` is in a wall that runs east-west (`run_x`) or north-south.
func _walled(point: Vector2, run_x: bool) -> bool:
	for wall in _walls:
		if (wall.size.x >= wall.size.y) == run_x and wall.grow(0.02).has_point(point):
			return true
	return false


# --- the rooms' chests and what they ask ------------------------------------------------------

## How far apart the small chests of one room stand, and how far a chest keeps from a flight
## of stairs.
const CHEST_APART := 3.0
const CHEST_FROM_STAIRS := 2.4
## Where a puzzle's switch or pots may go: how far in from the walls, how far from the chest
## and from a doorway, and the grid they are looked for on.
const PUZZLE_INSET := 2.6
const PUZZLE_FROM_CHEST := 3.4
const PUZZLE_FROM_DOOR := 3.6
const PUZZLE_GRID := 1.0


## The flights of stairs, as rectangles of the floor plan (x, z), each grown by `grow`.
func stair_flights(grow: float) -> Array[Rect2]:
	var flights: Array[Rect2] = []
	for node in _walk(self):
		var stairs := node as StairSpot
		if stairs == null:
			continue
		var foot := to_local(stairs.global_position)
		var top := to_local(stairs.to_global(Vector3(0, 0, -stairs.run)))
		flights.append(Rect2(Vector2(foot.x, foot.z), Vector2.ZERO).expand(Vector2(top.x, top.z))
				.grow(stairs.width * 0.5 + grow))
	return flights


## Every small chest stands in the middle of its room (side by side, if a room has more than
## one), clear of any flight of stairs, facing south.
func _centre_chests() -> void:
	var held := {}
	for chest in chests:
		if chest == big_chest:
			continue
		var room := area_at(chest.global_position)
		if room < 0:
			continue
		if not held.has(room):
			held[room] = []
		(held[room] as Array).append(chest)
	var flights := stair_flights(CHEST_FROM_STAIRS)
	for room: int in held:
		var list: Array = held[room]
		var rect := areas[room]
		for order in list.size():
			var home := rect.get_center() + Vector2((order - (list.size() - 1) * 0.5) * CHEST_APART, 0)
			var at := home
			## Off the stairs and out of the doorways: the nearest place to the middle that is.
			if not _chest_fits(at, flights):
				var inner := rect.grow(-2.0)
				var best := INF
				var z := inner.position.y
				while z <= inner.end.y:
					var x := inner.position.x
					while x <= inner.end.x:
						var spot := Vector2(x, z)
						if spot.distance_to(home) < best and _chest_fits(spot, flights):
							best = spot.distance_to(home)
							at = spot
						x += 0.5
					z += 0.5
			var chest := list[order] as TreasureChest
			chest.global_transform = Transform3D(global_basis, to_global(Vector3(at.x, area_floor[room], at.y)))


func _chest_fits(at: Vector2, flights: Array[Rect2]) -> bool:
	if _in_any(flights, at):
		return false
	for link: Dictionary in links:
		if (link["at"] as Vector2).distance_to(at) < PUZZLE_FROM_DOOR:
			return false
	return true


static func _in_any(rects: Array[Rect2], point: Vector2) -> bool:
	for rect in rects:
		if rect.has_point(point):
			return true
	return false


## In the order of kinds (_set_puzzles): a switch hidden under pots rather than a block.
const SWITCH_UNDER_POTS := 100
## Each dungeon's own room with something to cross in it (_crossings): the wind down the well
## and through the high temple, water where there is water, a gap elsewhere.
const CROSSINGS := {&"well": RoomPuzzle.Kind.WIND, &"fields": RoomPuzzle.Kind.GAP,
	&"desert": RoomPuzzle.Kind.GAP, &"plains": RoomPuzzle.Kind.WATER, &"forest": RoomPuzzle.Kind.GAP,
	&"temple_low": RoomPuzzle.Kind.WATER, &"temple_high": RoomPuzzle.Kind.WIND,
	&"lake": RoomPuzzle.Kind.WATER}


## Gives each room with a small chest its puzzle (RoomPuzzle). One room has something to cross
## (RoomFloor: a gap, water or a windy chasm) if any is big enough; the rest take the other
## kinds in an order of the dungeon's own, room by room, each the next kind it can have -- a
## fight where monsters live, torches where there are braziers, a switch where there is floor.
func _set_puzzles() -> void:
	var held := {}
	var rooms: Array[int] = []
	for chest in chests:
		if chest == big_chest:
			continue
		var room := area_at(chest.global_position)
		if room < 0:
			continue
		if not held.has(room):
			held[room] = []
			rooms.append(room)
		(held[room] as Array).append(chest)
	rooms.sort()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("puzzles:%s" % dungeon_id)
	## A switch under a block and one under the pots take a turn each.
	var order: Array[int] = [RoomPuzzle.Kind.FIGHT, RoomPuzzle.Kind.TORCHES, RoomPuzzle.Kind.SWITCH,
			SWITCH_UNDER_POTS, RoomPuzzle.Kind.OPEN]
	for index in range(order.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var kept := order[index]
		order[index] = order[other]
		order[other] = kept
	var made: Array[RoomPuzzle] = []
	for room in rooms:
		var puzzle := RoomPuzzle.new()
		puzzle.name = "Puzzle_D%s_%d" % [dungeon_id, room]
		puzzle.dungeon = self
		puzzle.area = room
		add_child(puzzle)
		puzzle.chests.assign(held[room])
		made.append(puzzle)
	## One room with something to cross, the first that can have the dungeon's own kind (or,
	## failing that, another).
	var crossing: RoomPuzzle = null
	for kind in _crossings():
		for puzzle in made:
			if _make_puzzle(puzzle, kind, rng):
				crossing = puzzle
				break
		if crossing != null:
			break
	var number := 0
	for puzzle in made:
		if puzzle != crossing:
			for step in order.size():
				var pick := order[(number + step) % order.size()]
				var pots := pick == SWITCH_UNDER_POTS
				if _make_puzzle(puzzle, RoomPuzzle.Kind.SWITCH if pots else pick as RoomPuzzle.Kind, rng, pots):
					break
			number += 1
		puzzle.begin()
		puzzles.append(puzzle)


## The kinds of room with something to cross (RoomFloor) this dungeon tries, its own first.
func _crossings() -> Array[RoomPuzzle.Kind]:
	var own: RoomPuzzle.Kind = CROSSINGS.get(dungeon_id, RoomPuzzle.Kind.GAP)
	var kinds: Array[RoomPuzzle.Kind] = [own]
	for kind: RoomPuzzle.Kind in [RoomPuzzle.Kind.GAP, RoomPuzzle.Kind.WIND, RoomPuzzle.Kind.WATER]:
		if kind != own:
			kinds.append(kind)
	return kinds


## Makes `puzzle` one of `kind`, if its room can have one. False if it cannot.
## A switch is under a block if there is room to push one, unless `pots`.
func _make_puzzle(puzzle: RoomPuzzle, kind: RoomPuzzle.Kind, rng: RandomNumberGenerator,
		pots: bool = false) -> bool:
	var room := puzzle.area
	var level := area_floor[room]
	match kind:
		RoomPuzzle.Kind.FIGHT:
			for monster in monsters:
				if monster != boss and area_at(monster.global_position) == room:
					puzzle.monsters.append(monster)
			if puzzle.monsters.is_empty():
				return false
		RoomPuzzle.Kind.TORCHES:
			var braziers: Array[Node3D] = []
			var decor := get_node_or_null("Decor")
			if decor != null:
				for node in decor.get_children():
					if String(node.name).begins_with("Brazier") and node.get_node_or_null("Light") != null:
						var at := to_local((node as Node3D).global_position)
						if areas[room].has_point(Vector2(at.x, at.z)):
							braziers.append(node)
			if braziers.is_empty():
				return false
			puzzle.make_dark(braziers, rng.randi_range(1, braziers.size()))
			dark_areas[room] = true
		RoomPuzzle.Kind.SWITCH:
			var spots := _puzzle_spots(room)
			if spots.is_empty():
				return false
			var woods: bool = DungeonKit.theme_of(self).get("woods", false)
			## A block wants somewhere to be pushed to: a spot with another a block's length off.
			var pushable: Array[Vector2] = []
			for spot in spots:
				for way: Vector2 in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
					if spots.has(spot + way * PushBlock.STEP):
						pushable.append(spot)
						break
			if not pushable.is_empty() and not pots:
				var at := pushable[rng.randi_range(0, pushable.size() - 1)]
				puzzle.hide_under_block(Vector3(at.x, level, at.y), areas[room].grow(-0.35), _wall_tint())
			else:
				var first := spots[rng.randi_range(0, spots.size() - 1)]
				var chosen: Array[Vector3] = [Vector3(first.x, level, first.y)]
				var near: Array[Vector2] = []
				for spot in spots:
					if spot.distance_to(first) < 6.0:
						near.append(spot)
				var wanted := rng.randi_range(RoomPuzzle.POTS.x, RoomPuzzle.POTS.y)
				for _attempt in 40:
					if chosen.size() >= wanted or near.is_empty():
						break
					var pick := near[rng.randi_range(0, near.size() - 1)]
					var apart := true
					for other in chosen:
						apart = apart and Vector2(other.x, other.z).distance_to(pick) >= RoomPuzzle.POT_APART
					if apart:
						chosen.append(Vector3(pick.x, level, pick.y))
				puzzle.hide_under_pots(chosen, woods)
		RoomPuzzle.Kind.GAP, RoomPuzzle.Kind.WATER, RoomPuzzle.Kind.WIND:
			## Whatever lives here keeps to the near side of a band (and may be knocked in); a
			## ring has no near side to keep to, and the guardian's room is left as it is.
			var living: Array[Monster] = []
			for monster in monsters:
				if area_at(monster.global_position) == room:
					if monster == boss:
						return false
					living.append(monster)
			## A key nobody could reach without the boots or the hookshot would shut the way on.
			if kind != RoomPuzzle.Kind.WATER:
				for chest in puzzle.chests:
					if key_chests.has(chest):
						return false
			var room_floor := RoomFloor.new()
			if not room_floor.plan(self, room, kind, rng, not living.is_empty()):
				room_floor.free()
				return false
			var keep_to := room_floor.near.grow(-1.2)
			for monster in living:
				var at := to_local(monster.global_position)
				var flat := Vector2(at.x, at.z).clamp(keep_to.position, keep_to.end)
				monster.global_position = to_global(Vector3(flat.x, at.y, flat.y))
				monster.home_position = monster.global_position
				monster.reset_physics_interpolation()
			puzzle.add_child(room_floor)
			room_floor.build()
			puzzle.room_floor = room_floor
			floors.append(room_floor)
			## The chests on the far side, side by side, facing over the gap.
			var facing := room_floor.chest_facing
			var side := Vector2(-facing.y, facing.x)
			var turn := Basis(Vector3.UP, atan2(facing.x, facing.y))
			for order in puzzle.chests.size():
				var at := room_floor.chest_at + side * (order - (puzzle.chests.size() - 1) * 0.5) * CHEST_APART
				puzzle.chests[order].global_transform = Transform3D(global_basis * turn,
						to_global(Vector3(at.x, level, at.y)))
	puzzle.kind = kind
	return true


## The places in `room` (the floor plan, x and z) a switch or a pot may go: in from the walls,
## off the stairs, out of the doorways, and clear of the chest and everything else laid out there.
func _puzzle_spots(room: int) -> Array[Vector2]:
	var rect := areas[room].grow(-PUZZLE_INSET)
	var flights := stair_flights(2.0)
	var marked := DungeonKit._marked(self)
	var spots: Array[Vector2] = []
	var z := rect.position.y
	while z <= rect.end.y + 0.01:
		var x := rect.position.x
		while x <= rect.end.x + 0.01:
			var spot := Vector2(x, z)
			var free := not _in_any(flights, spot)
			for chest in chests:
				var at := to_local(chest.global_position)
				free = free and Vector2(at.x, at.z).distance_to(spot) >= PUZZLE_FROM_CHEST
			for link: Dictionary in links:
				free = free and (link["at"] as Vector2).distance_to(spot) >= PUZZLE_FROM_DOOR
			for mark: Vector3 in marked:
				free = free and Vector2(mark.x, mark.z).distance_to(spot) >= mark.y * 0.6 + 1.0
			if free:
				spots.append(spot)
			x += PUZZLE_GRID
		z += PUZZLE_GRID
	return spots


## Adds a pot (any `path` of a model) anybody can lift and throw at `at`, under `parent`, which
## is at the dungeon's origin. Returns its index among the dungeon's props. Every peer, in the
## same order.
func add_pot(parent: Node3D, at: Vector3, radius: float, path: String) -> int:
	var node := Node3D.new()
	node.name = "Pot%d" % _props.size()
	node.set_meta("crate", true)
	node.set_meta("dress_keep", 1.8)
	parent.add_child(node)
	node.position = at
	var model := KayKit.put(node, path, Vector3.ZERO)
	if model != null:
		var bounds := AABB()
		var first := true
		for mesh in Culling.meshes_under(model):
			var box := mesh.transform * mesh.get_aabb()
			bounds = box if first else bounds.merge(box)
			first = false
		var largest := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
		if largest > 0.0:
			model.scale = Vector3.ONE * radius * 2.0 / largest
			model.position = -Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z) \
					* model.scale.x
	var body := StaticBody3D.new()
	body.collision_layer = Combatant.LAYER_SCENERY
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var solid := CylinderShape3D.new()
	solid.radius = radius * 0.9
	solid.height = radius * 2.0
	shape.shape = solid
	shape.position.y = radius
	body.add_child(shape)
	parent.add_child(body)
	body.position = at
	_props.append({"node": node, "body": body, "burnt": false, "burnable": false,
			"liftable": true, "taken": false, "radius": radius * 2.0, "crate": true})
	return _props.size() - 1


## The floor laid in a room that is not all floor, under a point of the floor plan, or null.
func floor_at(at: Vector2) -> RoomFloor:
	for room_floor in floors:
		if room_floor.rect.has_point(at):
			return room_floor
	return null


## Whether a body at `at` (the world) has dropped into a pit (RoomFloor) for good.
static func fallen(tree: SceneTree, at: Vector3) -> bool:
	var dungeon := containing(tree, at)
	if dungeon == null or dungeon.floors.is_empty():
		return false
	var local := dungeon.to_local(at)
	var room_floor := dungeon.floor_at(Vector2(local.x, local.z))
	return room_floor != null and local.y < room_floor.level - RoomFloor.FALLEN \
			and room_floor.kind_at(Vector2(local.x, local.z)) == RoomFloor.Cell.PIT


## The deep water under `at` (the world), as Chunk.water_at gives it, or empty. Too deep and
## cold to swim in, flippers or not: whoever goes in is put back on the path.
static func water_at(tree: SceneTree, at: Vector3) -> Dictionary:
	var dungeon := containing(tree, at)
	if dungeon == null or dungeon.floors.is_empty():
		return {}
	var local := dungeon.to_local(at)
	var room_floor := dungeon.floor_at(Vector2(local.x, local.z))
	if room_floor == null or room_floor.kind_at(Vector2(local.x, local.z)) != RoomFloor.Cell.WATER:
		return {}
	var bank := dungeon.global_position.y + room_floor.level
	return {"surface": bank - RoomFloor.WATER_DOWN, "bank": bank, "flow": Vector3.ZERO,
			"bridge": false, "still": false}


## The wind at `at` (the world): blowing across a chasm (RoomFloor), in metres a second.
static func wind_at(tree: SceneTree, at: Vector3) -> Vector3:
	var dungeon := containing(tree, at)
	if dungeon == null or dungeon.floors.is_empty():
		return Vector3.ZERO
	var local := dungeon.to_local(at)
	var room_floor := dungeon.floor_at(Vector2(local.x, local.z))
	if room_floor == null or not room_floor.windy_at(local):
		return Vector3.ZERO
	return dungeon.global_basis * room_floor.wind * RoomFloor.WIND_SPEED


## Whether `at` (the world) is somewhere to put a body back: clear of every pit, water and
## bridge.
func safe_at(at: Vector3) -> bool:
	var local := to_local(at)
	var room_floor := floor_at(Vector2(local.x, local.z))
	return room_floor == null or room_floor.clear_at(Vector2(local.x, local.z))


## The keys the party holds for this dungeon: one for each key chest opened, less one for each
## door unlocked. Worked out from those, which every machine and a saved world already know.
func keys_held() -> int:
	var held := 0
	for chest in key_chests:
		if chest.is_open:
			held += 1
	for door in locks:
		if door.unlocked:
			held -= 1
	return maxi(held, 0)


## Every peer: a key comes up out of the chest it was in.
func _on_key_found(chest: TreasureChest) -> void:
	var key := KayKit.put(self, KayKit.dungeon("key_gold"), to_local(chest.global_position) + Vector3.UP * 1.4,
			0.0, 2.2)
	if key == null:
		return
	var tween := key.create_tween()
	tween.tween_property(key, "position:y", key.position.y + 1.6, 0.6) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(key, "rotation:y", TAU * 2.0, 1.6)
	tween.tween_interval(0.4)
	tween.tween_callback(key.queue_free)
	GameSfx.play_at(&"secret", chest.global_position)


func entry_position() -> Vector3:
	return _entry.global_position if _entry != null else global_position


func exit_door() -> DoorSpot:
	return _exit


# --- finding ---------------------------------------------------------------------------------

static func all(tree: SceneTree) -> Array[Dungeon]:
	var found: Array[Dungeon] = []
	for node in tree.get_nodes_in_group(GROUP):
		if node is Dungeon:
			found.append(node)
	return found


static func by_id(tree: SceneTree, id: StringName) -> Dungeon:
	for dungeon in all(tree):
		if dungeon.dungeon_id == id:
			return dungeon
	return null


## The dungeon `at` is inside, or null out on the map.
static func containing(tree: SceneTree, at: Vector3) -> Dungeon:
	## Everything on the map is well short of the first dungeon, so most calls stop here.
	if at.x < ORIGIN.x - SPACING * 0.5:
		return null
	for dungeon in all(tree):
		if dungeon.bounds.has_point(at):
			return dungeon
	return null


## The dungeon whose way out a body at `at` has walked into, or null.
static func near_exit(tree: SceneTree, at: Vector3) -> Dungeon:
	var dungeon := containing(tree, at)
	if dungeon != null and dungeon._exit != null and dungeon._exit.walked_into(at):
		return dungeon
	return null


## The look of being underground, for a camera whose player is in a dungeon: a black void beyond
## the walls, fog that swallows the distance, and dim, warm light. A new one each call -- each
## camera keeps its own, and nothing static holds a rendering resource past shutdown.
static func make_environment(homely: bool = false) -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0)
	## No light of its own: only the lamps in the place light it (_light_up).
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.BLACK
	env.ambient_light_energy = 0.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.0, 0.0, 0.0)
	env.fog_density = 0.03
	if homely:
		## Indoors, not underground (HouseRoom): the far wall plain to see.
		env.fog_density = 0.008
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	## The same grade as up on the map, a little less saturated.
	PostProcess.grade(env, 1.15 / PostProcess.saturation)
	return env
