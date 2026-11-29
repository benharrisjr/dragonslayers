class_name HouseRoom
extends RefCounted

## The inside of the house in town (DungeonEntrance.Kind.HOUSE): one room somebody lives in --
## a bed, a corner to sit in, a table laid for four and a stove -- with the restaurant kit's
## walls round a board floor, and the furniture kit's furniture.
##
## Like a room behind a door in a cliff (CaveRoom) it is a Dungeon put together in code, kept in
## the same row off the edge of the map, so going in and out, its chest and the map all work
## the way they do everywhere else. It is `home`, which is to say lit like a house and not like
## a hole in the ground (make_environment), and DungeonKit leaves it alone.

## The room, in metres: across, how high its walls stand (the kit's are 4 m; these are cut down
## to what the camera looks over, like a dungeon's) and deep. Three of the kit's walls a side.
const SIZE := Vector3(12.0, 3.2, 12.0)
const WALL_SPAN := 4.0
const WALL_HEIGHT := 4.0
const WALL_THICK := 0.5

## Round the walls from the far left corner: north (the far wall), east, south (the door in the
## middle of it) and west.
const WALLS := {
	"north": ["wall_window_closed_curtains_red", "wall", "wall_window_closed_curtains_red"],
	"east": ["wall", "wall_window_closed", "wall"],
	"south": ["wall", "wall_doorway", "wall"],
	"west": ["wall", "wall_window_closed_curtains_green", "wall"],
}

## Everything in it: [kit, model, x, z, turned by (degrees), stood this high]. "f" is the
## furniture kit, "r" the restaurant's, "d" the dungeon's. x runs from -6 (west) to 6, z from
## -6 (the far wall) to 6 (the door). A model's front is down its +z.
const THINGS: Array = [
	## The bed, head to the far wall, a cabinet and a lamp beside it.
	["f", "bed_double_A", -3.9, -4.2, 0, 0.0],
	["f", "cabinet_small", -1.6, -5.2, 0, 0.0],
	["f", "lamp_table", -1.6, -5.2, 0, 1.0],
	["f", "rug_rectangle_stripes_A", -3.9, -1.3, 0, 0.0],
	["f", "pictureframe_large_B", 0.0, -5.72, 0, 2.1],
	## Somewhere to sit, along the west wall.
	["f", "couch_pillows", -4.9, 2.6, 90, 0.0],
	["f", "table_low", -2.6, 2.6, 90, 0.0],
	["f", "book_set", -2.6, 2.2, 70, 0.75],
	["f", "mug_B", -2.7, 3.2, 0, 0.5],
	["f", "armchair_pillows", -2.6, 4.7, 180, 0.0],
	["f", "rug_oval_A", -2.9, 2.7, 90, 0.0],
	["f", "lamp_standing", -5.2, 0.4, 0, 0.0],
	["f", "pictureframe_medium", -5.72, 3.0, 90, 2.1],
	["f", "pictureframe_small_A", -5.72, 4.3, 90, 2.2],
	## The table, laid.
	["f", "table_medium_long", 2.6, 1.6, 0, 0.0],
	["f", "chair_A_wood", 1.7, 0.2, 0, 0.0],
	["f", "chair_A_wood", 3.5, 0.2, 0, 0.0],
	["f", "chair_A_wood", 1.7, 3.0, 180, 0.0],
	["f", "chair_A_wood", 3.5, 3.0, 180, 0.0],
	["r", "food_stew", 2.0, 1.6, 0, 1.0],
	["r", "plate", 3.3, 1.2, 0, 1.0],
	["f", "mug_A", 3.0, 2.0, 40, 1.0],
	["f", "rug_rectangle_A", 2.6, 1.6, 0, 0.0],
	## The kitchen, along the far wall.
	["r", "kitchencounter_straight_B", 1.4, -4.9, 0, 0.0],
	["r", "stove_single", 3.4, -4.9, 0, 0.0],
	["r", "pot_A_stew", 3.4, -4.9, 0, 1.21],
	["r", "kitchencounter_sink", 5.0, -3.0, -90, 0.0],
	["r", "crate_carrots", 5.0, -1.0, -90, 0.0],
	## Books and bits by the door.
	["f", "cabinet_medium_decorated", 5.2, 4.8, -90, 0.0],
	["f", "shelf_B_large_decorated", 5.72, 2.9, -90, 2.0],
	["d", "barrel_small", -5.2, 5.2, 0, 0.0],
	["f", "cactus_medium_A", 2.0, 5.3, 0, 0.0],
]
## Too low or too slight to walk into.
const SOFT := ["rug_", "pictureframe_", "shelf_", "food_", "plate", "mug_", "lamp_table", "pot_",
		"book_"]

## The kit's walls are cut away at their ends (0.1 m), which leaves a groove wherever two meet in
## a row. Each is drawn this much longer, so that they run into one another and into the posts.
const WALL_LAP := 1.06
## The floor: boards laid across the room, made here -- the dungeon kit's wooden floor comes in
## 4 m squares with every row of boards cut at the square's edge, which shows as a seam. Each
## row is this wide, its boards between the two lengths, with a dark crack round every one.
const BOARD_WIDE := 0.5
const BOARD_LONG := Vector2(1.6, 3.6)
const BOARD_CRACK := 0.03
const BOARD_THICK := 0.06
const BOARD_SHADES: Array[Color] = [Color(0.7, 0.36, 0.19), Color(0.64, 0.32, 0.17),
		Color(0.75, 0.4, 0.22)]
const BOARD_UNDER := Color(0.3, 0.14, 0.08)
## Lamps: where, and how warm.
const LIGHTS: Array = [
	[Vector3(-1.6, 2.2, -5.0), Color(1.0, 0.8, 0.55), 0.7, 7.0],
	[Vector3(-5.0, 2.7, 0.4), Color(1.0, 0.85, 0.6), 0.8, 8.0],
]
## What is in the chest at the foot of the bed.
const CHEST_GOLD := 25


static func house_id(chunk_index: int) -> StringName:
	return StringName("house_%d" % chunk_index)


static func is_house(id: StringName) -> bool:
	return String(id).begins_with("house_")


## The room, laid out but not yet filled in (Dungeon.build does that, once it is in the tree).
static func make(id: StringName) -> Dungeon:
	var room := make_shell(id, "House", WALLS)
	furnish(room, THINGS, LIGHTS)
	## Savings, at the foot of the bed.
	var chest := ChestSpot.new()
	chest.name = "Chest"
	chest.gold = CHEST_GOLD
	chest.position = Vector3(-3.9, 0, -1.9)
	room.add_child(chest)
	return room


## An empty room of this kind -- floor, the four `walls` (as WALLS), the door in the south one and
## the way back out through it -- for the house and for the shop in town (ShopRoom).
static func make_shell(id: StringName, title: String, walls: Dictionary) -> Dungeon:
	var room := Dungeon.new()
	room.dungeon_id = id
	room.cave = true
	room.wall_reach = 0.55
	room.home = true
	room.display_name = title
	room.reward_item = &""
	var half := SIZE * 0.5

	## What is walked on and into, unseen (as in the dungeons): a floor and four walls.
	var geometry := Node3D.new()
	geometry.name = "Geometry"
	room.add_child(geometry)
	var reach := half.x + WALL_THICK * 0.5
	_box(geometry, "Floor", Vector3(SIZE.x, 1.0, SIZE.z), Vector3(0, -0.5, 0))
	_box(geometry, "WallN", Vector3(SIZE.x + 1.0, SIZE.y, WALL_THICK), Vector3(0, half.y, -reach))
	_box(geometry, "WallS", Vector3(SIZE.x + 1.0, SIZE.y, WALL_THICK), Vector3(0, half.y, reach))
	_box(geometry, "WallW", Vector3(WALL_THICK, SIZE.y, SIZE.z), Vector3(-reach, half.y, 0))
	_box(geometry, "WallE", Vector3(WALL_THICK, SIZE.y, SIZE.z), Vector3(reach, half.y, 0))

	var shell := Node3D.new()
	shell.name = "Shell"
	room.add_child(shell)
	_lay_boards(shell)
	## Each wall faces into the room (the kit's walls are plastered on their +z side).
	var squash := Vector3(1.0, SIZE.y / WALL_HEIGHT, 1.0)
	var lapped := Vector3(WALL_LAP, squash.y, 1.0)
	var sides := {"north": [Vector3(0, 0, -reach), 0.0], "east": [Vector3(reach, 0, 0), -PI * 0.5],
			"south": [Vector3(0, 0, reach), PI], "west": [Vector3(-reach, 0, 0), PI * 0.5]}
	for side: String in sides:
		var middle: Vector3 = sides[side][0]
		var turn: float = sides[side][1]
		var basis := Basis(Vector3.UP, turn)
		var models: Array = walls[side]
		for index in models.size():
			var along := (index - (models.size() - 1) * 0.5) * WALL_SPAN
			var wall := KayKit.put(shell, KayKit.restaurant(models[index]), middle + basis.x * along, turn)
			if wall != null:
				wall.scale = lapped
	## A post in each corner, where two walls' ends would show.
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var post := KayKit.put(shell, KayKit.restaurant("pillar_A"), Vector3(x * reach, 0, z * reach))
			if post != null:
				post.scale = squash

	## In at the door in the south wall, and back out through it. The doorway is the kit's own,
	## so the way out brings no door of its own.
	var entry := Marker3D.new()
	entry.name = "Entry"
	entry.position = Vector3(0, 0.3, half.z - 2.2)
	room.add_child(entry)
	var door := DoorSpot.new()
	door.name = "Exit"
	door.bare = true
	door.position = Vector3(0, 0, half.z - 0.05)
	door.rotation.y = PI
	room.add_child(door)
	var dark := MeshInstance3D.new()
	var panel := BoxMesh.new()
	panel.size = Vector3(1.9, SIZE.y, 0.1)
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.02, 0.02, 0.03)
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	panel.material = black
	dark.mesh = panel
	dark.position = Vector3(0, half.y, reach + WALL_THICK * 0.5)
	room.add_child(dark)
	KayKit.put(shell, KayKit.restaurant("door_A"), Vector3(-0.8, 0, reach - 0.1), PI * 0.5 + 0.5)
	return room


## Puts `things` (as THINGS) and `lights` (as LIGHTS) in a room.
static func furnish(room: Dungeon, things: Array, lights: Array) -> void:
	var furniture := Node3D.new()
	furniture.name = "Furniture"
	room.add_child(furniture)
	for thing: Array in things:
		var path := path_of(thing)
		var turn := deg_to_rad(float(thing[4]))
		var at := Vector3(float(thing[2]), float(thing[5]), float(thing[3]))
		if KayKit.put(furniture, path, at, turn) == null:
			continue
		var soft := false
		for prefix: String in SOFT:
			soft = soft or String(thing[1]).begins_with(prefix)
		if soft:
			continue
		var bounds := KayKit.bounds_of(path)
		var middle := Vector2(bounds.get_center().x, bounds.get_center().z).rotated(-turn)
		KayKit.solid(furniture, Vector3(bounds.size.x * 0.92, bounds.size.y, bounds.size.z * 0.92),
				Vector3(at.x + middle.x, 0, at.z + middle.y), turn)
	for lamp: Array in lights:
		var light := OmniLight3D.new()
		light.position = lamp[0]
		light.light_color = lamp[1]
		light.light_energy = lamp[2]
		light.omni_range = lamp[3]
		light.omni_attenuation = 1.2
		room.add_child(light)


static func path_of(thing: Array) -> String:
	match String(thing[0]):
		"f":
			return KayKit.furniture(thing[1])
		"r":
			return KayKit.restaurant(thing[1])
	return KayKit.dungeon(thing[1])


## Every model the house is made of, inside and out, for the tests to make sure of.
static func all_models() -> Array[String]:
	var out: Array[String] = [KayKit.restaurant("pillar_A"),
			KayKit.restaurant("pillar_B"), KayKit.restaurant("door_A")]
	for side: String in WALLS:
		out.append_array(KayKit.paths(KayKit.restaurant, WALLS[side]))
	for thing: Array in THINGS:
		out.append(path_of(thing))
	return out


## The floor, from wall to wall: rows of boards of no two lengths alike, their ends never in
## line from one row to the next, over something dark that shows in the cracks. The same every
## time (its own generator), and four things to draw.
static func _lay_boards(parent: Node3D) -> void:
	var half := SIZE * 0.5
	var under := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(SIZE.x + WALL_THICK, 0.1, SIZE.z + WALL_THICK)
	slab.material = _wood(BOARD_UNDER)
	under.mesh = slab
	under.position.y = -BOARD_THICK * 0.5 - 0.05
	parent.add_child(under)

	var rng := RandomNumberGenerator.new()
	rng.seed = 7411
	var places: Array = []
	for shade in BOARD_SHADES.size():
		places.append([])
	var rows := int(SIZE.z / BOARD_WIDE)
	var last := -1
	for row in rows:
		var z := (row + 0.5) * BOARD_WIDE - half.z
		var x := -half.x
		## The first board of a row is cut short by a different amount each time.
		var length := rng.randf_range(BOARD_LONG.x * 0.5, BOARD_LONG.y)
		while x < half.x - 0.01:
			var end := minf(x + length, half.x)
			## No sliver against the far wall.
			if half.x - end < BOARD_LONG.x * 0.5:
				end = half.x
			var shade := rng.randi() % BOARD_SHADES.size()
			if shade == last:
				shade = (shade + 1) % BOARD_SHADES.size()
			last = shade
			var size := Vector3(end - x - BOARD_CRACK, BOARD_THICK, BOARD_WIDE - BOARD_CRACK)
			(places[shade] as Array).append(Transform3D(Basis.from_scale(size),
					Vector3((x + end) * 0.5, -BOARD_THICK * 0.5, z)))
			x = end
			length = rng.randf_range(BOARD_LONG.x, BOARD_LONG.y)
	var board := BoxMesh.new()
	for shade in BOARD_SHADES.size():
		var many := MultiMesh.new()
		many.transform_format = MultiMesh.TRANSFORM_3D
		many.mesh = board
		many.instance_count = (places[shade] as Array).size()
		for index in many.instance_count:
			many.set_instance_transform(index, places[shade][index])
		var instance := MultiMeshInstance3D.new()
		instance.name = "Boards%d" % shade
		instance.multimesh = many
		## ComicLook passes a MultiMesh by (KayKit.batch).
		instance.material_override = ComicLook.convert_material(_wood(BOARD_SHADES[shade]))
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(instance)


static func _wood(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	return material


static func _box(parent: Node3D, box_name: String, size: Vector3, at: Vector3) -> void:
	var box := CSGBox3D.new()
	box.name = box_name
	box.size = size
	box.position = at
	box.use_collision = true
	box.visible = false
	parent.add_child(box)
