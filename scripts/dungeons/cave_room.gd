class_name CaveRoom
extends RefCounted

## The room behind a door in a cliff (DungeonEntrance.Kind.CAVE): one small chamber holding one
## thing -- a chest, a heart container, a fairy pond, a nest of skeletons guarding a chest, or a
## shop nobody advertises.
##
## Each is a Dungeon like the eight big ones, so going in and out, the dark, the loot, the saved
## chests and the map all work the same way; but it is put together here in code, from the same
## kinds of node a dungeon scene is laid out with (CSG boxes, MonsterSpots, ChestSpots, an Entry
## and a DoorSpot), rather than drawn in the editor. GameWorld builds one for every cave door,
## on every machine, in a row of their own beyond the dungeons.

enum Kind { CHEST, MONSTERS, FAIRY, HEART, SHOP }

## What the doors lead to, in turn (see kind_for): mostly chests and fights, the odd pond, and
## now and then a heart or a shop -- which are always behind a cracked wall.
const CYCLE: Array[Kind] = [Kind.CHEST, Kind.MONSTERS, Kind.FAIRY, Kind.CHEST, Kind.HEART,
		Kind.MONSTERS, Kind.SHOP, Kind.CHEST, Kind.FAIRY, Kind.MONSTERS]
## What the chest rooms' chests hold, in turn: the better swords and shields, mostly.
const CHEST_ITEMS: Array[StringName] = [ItemDB.SHIELD_UP, ItemDB.SWORD_UP, ItemDB.BOMB,
		ItemDB.SHIELD_UP, ItemDB.SWORD_UP, ItemDB.ARMOR, ItemDB.SHIELD_UP]
## Who is at home in a monster room, the first of them the one whose fall unlocks the chest.
const NESTS: Array = [
	[&"skeleton_warrior", &"skeleton_minion", &"skeleton_minion"],
	[&"skeleton_warrior", &"skeleton_rogue", &"skeleton_minion", &"skeleton_minion"],
	[&"skeleton_mage", &"skeleton_warrior", &"skeleton_rogue"],
]

## Carrying on along the dungeons' row (Dungeon.ORIGIN), past the last of them, far enough
## apart that none sees another.
const ORIGIN := Vector3(4200.0, 0.0, 256.0)
const SPACING := 70.0
## The chamber, in metres: across, deep, and how high its walls stand -- no higher than the
## dungeons' own, so the camera looks over them at someone backed against one.
const SIZE := Vector3(14.0, 3.2, 16.0)

const FLOOR := Color(0.36, 0.33, 0.3)
const WALL := Color(0.25, 0.23, 0.22)
const RUG := {Kind.CHEST: Color(0.5, 0.36, 0.14), Kind.HEART: Color(0.55, 0.12, 0.16),
		Kind.SHOP: Color(0.2, 0.42, 0.24), Kind.MONSTERS: Color(0.22, 0.2, 0.26)}
const GLOW := {Kind.CHEST: Color(1.0, 0.75, 0.4), Kind.HEART: Color(1.0, 0.5, 0.5),
		Kind.SHOP: Color(0.7, 1.0, 0.6), Kind.MONSTERS: Color(0.75, 0.6, 1.0),
		Kind.FAIRY: Color(0.6, 0.9, 1.0)}


static func cave_id(chunk_index: int, number: int) -> StringName:
	return StringName("cave_%d_%d" % [chunk_index, number])


static func is_cave(id: StringName) -> bool:
	return String(id).begins_with("cave_")


## What is behind the `number`th door of a chunk.
static func kind_for(chunk_index: int, number: int) -> Kind:
	return CYCLE[(chunk_index + number * 5) % CYCLE.size()]


static func chest_item(chunk_index: int, number: int) -> StringName:
	## Chests come round every third chunk or so (CYCLE), so this steps through the list.
	return CHEST_ITEMS[(chunk_index / 3 + number) % CHEST_ITEMS.size()]


static func origin_for(index: int) -> Vector3:
	return ORIGIN + Vector3(SPACING * index, 0.0, 0.0)


## The room for a door: laid out, but not yet filled in (Dungeon.build does that, once it is in
## the tree). `index` is its place in the row.
static func make(id: StringName, kind: Kind, chunk_index: int, number: int) -> Dungeon:
	var room := Dungeon.new()
	room.dungeon_id = id
	room.cave = true
	room.wall_reach = 1.05
	room.cave_kind = kind
	room.display_name = ["Treasure Cave", "Skeleton Den", "Fairy Pond", "Heart Cave",
			"Secret Shop"][kind]
	room.reward_item = &""
	var geometry := Node3D.new()
	geometry.name = "Geometry"
	room.add_child(geometry)
	var half := SIZE * 0.5
	_box(geometry, "Floor", Vector3(SIZE.x, 1.0, SIZE.z), Vector3(0, -0.5, 0), FLOOR)
	_box(geometry, "WallN", Vector3(SIZE.x + 2.0, SIZE.y, 1.0), Vector3(0, half.y, -half.z - 0.5), WALL)
	_box(geometry, "WallS", Vector3(SIZE.x + 2.0, SIZE.y, 1.0), Vector3(0, half.y, half.z + 0.5), WALL)
	_box(geometry, "WallW", Vector3(1.0, SIZE.y, SIZE.z), Vector3(-half.x - 0.5, half.y, 0), WALL)
	_box(geometry, "WallE", Vector3(1.0, SIZE.y, SIZE.z), Vector3(half.x + 0.5, half.y, 0), WALL)

	## In by the south wall, and the way out beside where you come in.
	var entry := Marker3D.new()
	entry.name = "Entry"
	entry.position = Vector3(0, 0.3, half.z - 2.6)
	room.add_child(entry)
	var door := DoorSpot.new()
	door.name = "Exit"
	door.position = Vector3(0, 0, half.z - 0.05)
	door.rotation.y = PI
	room.add_child(door)

	var glow: Color = GLOW[kind]
	for side in [-1.0, 1.0]:
		_brazier(room, Vector3(side * (half.x - 1.2), 0, -half.z + 1.2), glow)
		_brazier(room, Vector3(side * (half.x - 1.2), 0, half.z - 1.2), glow)
	if RUG.has(kind):
		var rug := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(5.0, 9.0)
		var cloth := StandardMaterial3D.new()
		cloth.albedo_color = RUG[kind]
		plane.material = cloth
		rug.mesh = plane
		rug.position = Vector3(0, 0.02, 0.2)
		room.add_child(rug)

	match kind:
		Kind.CHEST:
			room.reward_item = chest_item(chunk_index, number)
			_chest(room, Vector3(0, 0, -half.z + 2.4), 40, true)
			_hoard(room, HOARD, chunk_index + number)
		Kind.HEART:
			room.reward_item = ItemDB.HEART
			_chest(room, Vector3(0, 0, -half.z + 2.4), 10, true)
			_hoard(room, HOARD.slice(0, 4), chunk_index + number)
		Kind.MONSTERS:
			var nest: Array = NESTS[(chunk_index + number) % NESTS.size()]
			for index in nest.size():
				var spot := MonsterSpot.new()
				spot.name = "Monster%d" % index
				spot.monster_id = nest[index]
				spot.boss = index == 0
				var across := (index - (nest.size() - 1) * 0.5) * 2.6
				## At the far end, so there is a moment to raise a shield on the way in.
				spot.position = Vector3(across, 0, -half.z + (4.2 if index == 0 else 5.6))
				room.add_child(spot)
			## Locked until the first of them falls.
			_chest(room, Vector3(0, 0, -half.z + 2.0), 60, true)
			_hoard(room, HOARD.slice(4), chunk_index + number)
		Kind.FAIRY:
			var pond := FairyPond.new()
			pond.name = "FairyPond"
			pond.position = Vector3(0, 0, -1.4)
			room.add_child(pond)
		Kind.SHOP:
			var shop := Shop.new()
			shop.name = "SecretShop"
			## Its counter runs from wall to wall, with the shelves against the far one.
			shop.position = Vector3(0, 0, -half.z + 3.8)
			room.add_child(shop)
			shop.setup(Shop.Kind.STORE, "Secret Shop", SIZE.x - 0.1)
	return room


## Somebody's hoard along the far wall, either side of the chest: [model, x, in from the far
## wall, turned by]. Only to look at -- the gold is in the chest.
const HOARD: Array = [
	["Gold_Bars_Stack_Small", -2.6, 1.3, 0.3], ["Money_Coins_Stack_Large", -1.7, 2.2, 0.0],
	["Gems_Pile_Small", 2.5, 1.5, 0.8], ["Money_Coins_Stack_Medium", 1.8, 2.4, 0.0],
	["Gems_Chest", -4.6, 1.5, 0.5], ["Gold_Nuggets", 4.4, 1.6, 1.1],
	["Silver_Bars", -3.8, 3.0, 2.0], ["Gems_Sack", 4.9, 3.2, -0.6],
	["Money_Coins_Stack_Small", -2.2, 2.6, 0.0], ["Gold_Bars", 3.4, 2.8, 2.4],
]
const HOARD_SCALE := 1.2


## Stands `pile` in `room`, mirrored in every other cave so no two are quite alike.
static func _hoard(room: Node3D, pile: Array, turn: int) -> void:
	var side := -1.0 if turn % 2 == 1 else 1.0
	var decor := Node3D.new()
	decor.name = "Hoard"
	room.add_child(decor)
	for thing: Array in pile:
		var path := KayKit.resource(thing[0])
		var bounds := KayKit.bounds_of(path)
		var at := Vector3(side * float(thing[1]), -minf(bounds.position.y, 0.0) * HOARD_SCALE,
				-SIZE.z * 0.5 + float(thing[2]))
		var node := KayKit.put(decor, path, at, side * float(thing[3]), HOARD_SCALE)
		var size := bounds.size * HOARD_SCALE
		if node != null and maxf(size.x, maxf(size.y, size.z)) > 0.9:
			KayKit.solid(decor, size * 0.85, Vector3(at.x, 0, at.z), node.rotation.y)


static func _box(parent: Node3D, box_name: String, size: Vector3, at: Vector3, tint: Color) -> void:
	var box := CSGBox3D.new()
	box.name = box_name
	box.size = size
	box.position = at
	box.use_collision = true
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	box.material = material
	parent.add_child(box)


static func _chest(room: Dungeon, at: Vector3, gold: int, big: bool) -> void:
	var spot := ChestSpot.new()
	spot.name = "Chest"
	spot.big = big
	spot.large = true
	spot.gold = gold
	spot.position = at
	room.add_child(spot)


## A stone bowl of light in a corner.
static func _brazier(room: Node3D, at: Vector3, glow: Color) -> void:
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.2, 0.19, 0.2)
	var stand := CylinderMesh.new()
	stand.top_radius = 0.22
	stand.bottom_radius = 0.34
	stand.height = 1.1
	stand.radial_segments = 8
	stand.material = stone
	var post := MeshInstance3D.new()
	post.mesh = stand
	post.position = at + Vector3(0, 0.55, 0)
	room.add_child(post)
	var fire := StandardMaterial3D.new()
	fire.albedo_color = glow
	fire.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var ball := SphereMesh.new()
	ball.radius = 0.26
	ball.height = 0.6
	ball.radial_segments = 8
	ball.rings = 4
	ball.material = fire
	var flame := MeshInstance3D.new()
	flame.mesh = ball
	flame.position = at + Vector3(0, 1.35, 0)
	room.add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = glow
	light.light_energy = 1.6
	light.omni_range = 9.0
	light.position = at + Vector3(0, 1.8, 0)
	room.add_child(light)
