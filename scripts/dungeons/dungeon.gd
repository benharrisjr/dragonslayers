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

## Its rooms and halls, each a rectangle of floor in the dungeon's own space (x, z): one for
## every floor box under Geometry, in scene order. The camera keeps to the one its player is in
## (PlayerCamera), and the map draws the ones that have been walked into (DungeonMap).
var areas: Array[Rect2] = []
## Which of them are halls, which the map draws as lines between rooms.
var halls: Array[bool] = []
## The doorways between them: {"a", "b" (areas), "at" (the middle of the doorway, x and z),
## "across_x" (whether it is crossed going east-west), "width", "door" (a LockedDoor, or null)}.
var links: Array[Dictionary] = []
## The areas a player on this machine has been in.
var visited: Dictionary = {}
## How far the walls stand out past the floor they go round, in metres: what the camera's mask
## leaves showing round a room.
var wall_reach: float = 0.12
var doors: Array[LockedDoor] = []
## The chests with a key in them, one for each locked door.
var key_chests: Array[TreasureChest] = []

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
	bounds = _measure()
	_plan()
	if not cave and boss != null:
		_lock_up()
	## Stone over the boxes it is laid out with, and things in its rooms. A house has its own.
	if not home:
		DungeonKit.skin(self)
		DungeonKit.dress(self)
	_light_up()


## Lamps over every room and hall, a few metres apart: with the braziers and whatever else burns
## down here, the only light there is -- no sun reaches a dungeon, a cliff room or a house, and
## the dark has none of its own (make_environment).
func _light_up() -> void:
	var lamps := Node3D.new()
	lamps.name = "Lamps"
	add_child(lamps)
	for area in areas:
		var across := maxi(1, roundi(area.size.x / LAMP_APART))
		var deep := maxi(1, roundi(area.size.y / LAMP_APART))
		for z in deep:
			for x in across:
				var lamp := OmniLight3D.new()
				lamp.light_color = LAMP_HOME if home else LAMP_COLOR
				lamp.light_energy = LAMP_ENERGY
				lamp.omni_range = LAMP_REACH
				lamp.omni_attenuation = 0.7
				lamp.position = Vector3(area.position.x + (x + 0.5) * area.size.x / across,
						LAMP_HEIGHT, area.position.y + (z + 0.5) * area.size.y / deep)
				lamps.add_child(lamp)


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

## Works out the rooms and halls from the floor boxes, and the doorways from where two of them
## meet with no wall between.
func _plan() -> void:
	var geometry := get_node_or_null("Geometry") as Node3D
	if geometry == null:
		return
	var walls: Array[Rect2] = []
	for node in geometry.get_children():
		var box := node as CSGBox3D
		if box == null:
			continue
		var at: Vector3 = geometry.transform * box.position
		var rect := Rect2(at.x - box.size.x * 0.5, at.z - box.size.z * 0.5, box.size.x, box.size.z)
		if box.size.y > DungeonKit.FLOOR_HEIGHT:
			walls.append(rect)
		else:
			areas.append(rect)
			halls.append(String(box.name).begins_with("Hall"))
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
	## Or one runs into the other (a hall let into the side of a room, two halls crossing):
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
			var link := links[index]
			var door := LockedDoor.new()
			door.name = "Door_D%s_%d" % [dungeon_id, doors.size()]
			door.link = index
			add_child(door)
			var at: Vector2 = link["at"]
			door.position = Vector3(at.x, 0, at.y)
			door.rotation.y = PI * 0.5 if link["across_x"] else 0.0
			door.setup(self, link["width"], DungeonKit.WALL_SHOWN)
			link["door"] = door
			doors.append(door)
		return


## The keys the party holds for this dungeon: one for each key chest opened, less one for each
## door unlocked. Worked out from those, which every machine and a saved world already know.
func keys_held() -> int:
	var held := 0
	for chest in key_chests:
		if chest.is_open:
			held += 1
	for door in doors:
		if door.is_open:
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
