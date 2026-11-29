class_name DungeonKit
extends RefCounted

## Builds a dungeon out of the KayKit dungeon pack: stone walls, flagged floors and pillars over
## the plain boxes it is laid out with, and things standing about in its rooms.
##
## A dungeon -- one of the eight scenes, or a room behind a door in a cliff (CaveRoom) -- is
## laid out as CSG boxes under a node called Geometry: flat ones for floors, tall ones for
## walls, cylinders for pillars. Those stay, unseen, as what is walked on and into; skin() puts
## the kit's pieces where each one is, stretched a little to fit (the kit is on a 4 m grid and
## the layouts are not quite), and tinted with the box's own colour so each dungeon keeps its
## look. dress() then stands barrels, crates, bookcases and the like against the walls of the
## rooms and hangs banners on them, by a theme for each dungeon, clear of the doorways and of
## everything the layout marks (monsters, chests, braziers, the way in and out).
##
## All of it from the dungeon's name, so it is the same on every machine: the things on the
## floor are solid.

## The kit's wall piece: how long, how high and how thick it is.
const WALL_SPAN := 4.0
const WALL_HEIGHT := 4.0
const WALL_DEPTH := 1.0
## How high a dungeon's walls stand above its floor: what the camera looks over.
const WALL_SHOWN := 3.2
## A wall's piece is this much thicker than the box it stands for, up to the kit's own.
const WALL_FATTEN := 1.25
const TILE := 2.0
## How proud of its origin a floor tile's top is.
const TILE_TOP := 0.05
## A box no taller than this is a floor.
const FLOOR_HEIGHT := 1.5
const PILLAR_WIDTH := 1.5
## How far a dungeon's own colour goes over the kit's grey.
const TINT := 0.55

## Wall pieces between a wall's two ends, by how often: mostly plain.
const WALLS := {"wall": 60, "wall_cracked": 7, "wall_pillar": 12, "wall_arched": 8,
		"wall_inset": 6, "wall_window_closed": 4, "wall_archedwindow_gated": 3}
const FLOORS := {"floor_tile_small": 76, "floor_tile_small_broken_A": 7,
		"floor_tile_small_broken_B": 7, "floor_tile_small_weeds_A": 5, "floor_tile_small_weeds_B": 5}
const FLOORS_OVERGROWN := {"floor_tile_small": 40, "floor_tile_small_broken_A": 10,
		"floor_tile_small_broken_B": 10, "floor_tile_small_weeds_A": 20,
		"floor_tile_small_weeds_B": 20}
const FLOOR_LARGE := "floor_tile_large"
## How often four small tiles are one large one instead.
const LARGE_SHARE := 0.55

## What stands in each dungeon's rooms and hangs on their walls. "floor" and "wall" are models
## by how often; "banner" the colour of its banners; "much" how full the rooms are (1 is usual).
const BARRELS := {"barrel_large": 4, "barrel_small": 5, "barrel_small_stack": 3, "keg": 3}
const THEMES := {
	&"well": {"banner": "blue", "floor": {"barrel_large": 5, "barrel_small": 5,
			"barrel_small_stack": 4, "keg": 4, "bucket": 4, "crate_small": 2, "box_small": 2},
			"wall": {"shelf_small": 2, "shelf_large": 2}},
	&"fields": {"banner": "yellow", "floor": {"crate_large": 4, "crate_small": 4,
			"crates_stacked": 3, "box_large": 3, "box_small": 3, "barrel_small": 3,
			"bucket_pickaxes": 2, "bucket": 2, "trunk_medium_A": 1},
			"wall": {"shelf_large": 2, "pickaxe": 1}},
	&"desert": {"banner": "brown", "floor": {"trunk_large_B": 3, "trunk_medium_B": 3,
			"trunk_small_B": 2, "rocks_small": 4, "rocks": 2, "table_small_decorated_C": 2,
			"box_small": 2, "candle_triple": 2},
			"wall": {"sword_shield_gold": 1}},
	&"plains": {"banner": "red", "floor": {"crate_large": 3, "barrel_large": 3, "barrel_small": 3,
			"table_medium_broken": 2, "bench": 2, "stool": 2, "box_large": 2, "rocks_small": 2,
			"trunk_large_A": 1},
			"wall": {"sword_shield": 2, "sword_shield_broken": 1}},
	&"forest": {"banner": "green", "overgrown": true, "floor": {"rocks": 4, "rocks_small": 5,
			"barrel_small": 2, "crate_small": 2, "box_small": 2, "trunk_medium_C": 1},
			"wall": {"shelf_small": 1}},
	&"temple_low": {"banner": "white", "floor": {"bookcase_single": 4, "bookcase_double": 2,
			"bookcase_single_decoratedA": 2, "table_small_decorated_A": 2, "candle_triple": 3,
			"trunk_large_C": 2, "bench": 2, "box_small": 1},
			"wall": {"shelf_small_candles": 2, "shelf_small_books": 2}},
	&"temple_high": {"banner": "yellow", "floor": {"bookcase_double": 3,
			"bookcase_double_decoratedA": 2, "bookcase_single_decoratedB": 3,
			"table_small_decorated_B": 2, "candle_triple": 3, "bench": 3, "trunk_large_A": 1},
			"wall": {"shelf_small_candles": 2, "sword_shield_gold": 2}},
	&"lake": {"banner": "blue", "overgrown": true, "floor": {"barrel_large": 3, "barrel_small": 4,
			"keg": 3, "rocks_small": 4, "trunk_medium_A": 2, "bucket": 2, "box_small": 2},
			"wall": {"shelf_small": 1}},
}
## And in the rooms behind the doors in the cliffs, by what each holds (CaveRoom.Kind).
const CAVE_THEMES := {
	CaveRoom.Kind.CHEST: {"banner": "yellow", "floor": {"trunk_large_A": 3, "trunk_medium_B": 3,
			"barrel_small": 3, "crate_small": 2, "box_small": 2},
			"wall": {"sword_shield": 1, "shelf_small": 1}},
	CaveRoom.Kind.MONSTERS: {"banner": "brown", "floor": {"rocks_small": 4,
			"table_medium_broken": 2, "barrel_small": 3, "bed_floor": 3, "stool": 2, "box_small": 2},
			"wall": {"sword_shield_broken": 2}},
	CaveRoom.Kind.FAIRY: {"banner": "green", "overgrown": true, "much": 0.5,
			"floor": {"rocks_small": 3, "rocks": 1}, "wall": {}},
	CaveRoom.Kind.HEART: {"banner": "red", "floor": {"candle_triple": 4, "trunk_small_A": 1,
			"table_small_decorated_B": 2}, "wall": {"shelf_small_candles": 2}},
	CaveRoom.Kind.SHOP: {"banner": "green", "much": 1.5, "floor": {"crates_stacked": 3,
			"crate_large_decorated": 3, "barrel_large": 3, "barrel_small_stack": 3,
			"box_large": 3, "keg": 2, "box_small_decorated": 2},
			"wall": {"shelf_large": 3, "shelf_small_books": 1}},
}
const PLAIN_THEME := {"banner": "red", "floor": BARRELS, "wall": {}}
const BANNERS := ["banner_%s", "banner_patternA_%s", "banner_patternB_%s", "banner_patternC_%s",
		"banner_thin_%s"]
## Hung where the guardian waits.
const BOSS_BANNERS := ["banner_shield_%s", "banner_triple_%s"]

## Along a room's walls: how far apart the places things can go are, how far they keep from a
## corner, and how many of them get something to stand there or something to hang.
const DRESS_STEP := 2.2
const DRESS_CORNER := 1.4
const DRESS_FLOOR := 0.24
const DRESS_WALL := 0.13
## How far the things of a room keep from a hall's mouth, and from what the layout marks.
const DRESS_DOORWAY := 2.4
const CLEAR := 2.6
const CLEAR_SMALL := 1.3
## How high on a wall a shelf or a shield hangs.
const HANG_HEIGHT := 1.9
## Wall hangings are made for the kit's 4 m wall; ours are lower.
const HANG_SCALE := 0.8


# --- walls, floors, pillars --------------------------------------------------------------------

## Stands the kit's pieces over `dungeon`'s boxes, and hides the boxes (they go on being solid).
static func skin(dungeon: Dungeon) -> void:
	var geometry := dungeon.get_node_or_null("Geometry") as Node3D
	if geometry == null:
		return
	var kit := Node3D.new()
	kit.name = "Kit"
	dungeon.add_child(kit)
	var rng := _rng(dungeon, 1)
	var theme := theme_of(dungeon)
	var floors: Dictionary = FLOORS_OVERGROWN if theme.get("overgrown", false) else FLOORS
	var kept := {}
	for node in geometry.get_children():
		var places := {}
		var tint := Color.WHITE
		if node is CSGBox3D:
			var box := node as CSGBox3D
			tint = _tint(box.material)
			if box.size.y <= FLOOR_HEIGHT:
				_floor(box, geometry.transform * box.position, floors, rng, places)
			else:
				_wall(box, geometry.transform * box.position, rng, places)
		elif node is CSGCylinder3D:
			var post := node as CSGCylinder3D
			tint = _tint(post.material)
			var width := post.radius * 2.0 * 1.1 / PILLAR_WIDTH
			var foot: Vector3 = geometry.transform * post.position - Vector3(0, post.height * 0.5, 0)
			places["pillar"] = [Transform3D(Basis.from_scale(
					Vector3(width, post.height / WALL_HEIGHT, width)), foot)]
		else:
			continue
		(node as Node3D).visible = false
		for model: String in places:
			var path := KayKit.dungeon(model)
			var spots: Array[Transform3D] = []
			spots.assign(places[model])
			var batch := KayKit.batch(kit, path, spots, KayKit.tinted(path, tint, kept))
			if batch != null:
				batch.name = "%s_%s" % [node.name, model]


## A box's own colour as a tint over the kit's grey stone: its hue, and some of how light or
## dark it is.
static func _tint(material: Material) -> Color:
	var standard := material as BaseMaterial3D
	if standard == null:
		return Color.WHITE
	var colour := standard.albedo_color
	var peak := maxf(colour.r, maxf(colour.g, colour.b))
	if peak <= 0.0:
		return Color.WHITE
	var shade := clampf(0.72 + peak * 0.5, 0.8, 1.15)
	var hue := Color.WHITE.lerp(Color(colour.r / peak, colour.g / peak, colour.b / peak), TINT)
	return Color(hue.r * shade, hue.g * shade, hue.b * shade)


## Tiles over a floor box: large ones and small ones, the odd one broken or grown over.
static func _floor(box: CSGBox3D, at: Vector3, small: Dictionary, rng: RandomNumberGenerator,
		places: Dictionary) -> void:
	var across := maxi(1, roundi(box.size.x / TILE))
	var deep := maxi(1, roundi(box.size.z / TILE))
	var stretch := Vector3(box.size.x / (across * TILE), 1.0, box.size.z / (deep * TILE))
	var top := at.y + box.size.y * 0.5 - TILE_TOP
	var used := PackedByteArray()
	used.resize(across * deep)
	for z in deep:
		for x in across:
			if used[z * across + x] != 0:
				continue
			var span := 1
			var model := _pick(small, rng)
			if x + 1 < across and z + 1 < deep and used[z * across + x + 1] == 0 \
					and rng.randf() < LARGE_SHARE:
				span = 2
				model = FLOOR_LARGE
				used[z * across + x + 1] = 1
				used[(z + 1) * across + x] = 1
				used[(z + 1) * across + x + 1] = 1
			var centre := Vector3(at.x + (x + span * 0.5 - across * 0.5) * TILE * stretch.x, top,
					at.z + (z + span * 0.5 - deep * 0.5) * TILE * stretch.z)
			var basis := Basis.from_scale(stretch) * Basis(Vector3.UP, rng.randi_range(0, 3) * PI * 0.5)
			if not places.has(model):
				places[model] = []
			places[model].append(Transform3D(basis, centre))


## Wall pieces end to end along a wall box, stretched to its length and squashed to its height.
static func _wall(box: CSGBox3D, at: Vector3, rng: RandomNumberGenerator, places: Dictionary) -> void:
	var along_x := box.size.x >= box.size.z
	var length := maxf(box.size.x, box.size.z)
	var thick := minf(box.size.x, box.size.z)
	var count := maxi(1, roundi(length / WALL_SPAN))
	var stretch := length / (count * WALL_SPAN)
	var base := maxf(at.y - box.size.y * 0.5, 0.0)
	var height := at.y + box.size.y * 0.5 - base
	## Walls meet at the corners, one through the other: those one way stand a hair taller, so
	## their tops are not in the same plane, flickering.
	var scale := Vector3(stretch, height / WALL_HEIGHT * (1.0 if along_x else 1.004),
			minf(thick * WALL_FATTEN, WALL_DEPTH) / WALL_DEPTH)
	var run := Vector3.RIGHT if along_x else Vector3.BACK
	for index in count:
		var model := "wall"
		if index > 0 and index < count - 1:
			model = _pick(WALLS, rng)
		var turn := (0.0 if along_x else PI * 0.5) + (PI if rng.randf() < 0.5 else 0.0)
		var centre := Vector3(at.x, base, at.z) + run * ((index + 0.5 - count * 0.5) * WALL_SPAN * stretch)
		if not places.has(model):
			places[model] = []
		places[model].append(Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(scale), centre))


# --- things in the rooms -----------------------------------------------------------------------

static func theme_of(dungeon: Dungeon) -> Dictionary:
	if dungeon.cave:
		return CAVE_THEMES.get(dungeon.cave_kind, PLAIN_THEME)
	return THEMES.get(dungeon.dungeon_id, PLAIN_THEME)


## Stands things against the walls of `dungeon`'s rooms and hangs things on them. Returns how
## many of each: {"floor", "wall"}.
static func dress(dungeon: Dungeon) -> Dictionary:
	var counts := {"floor": 0, "wall": 0}
	var geometry := dungeon.get_node_or_null("Geometry") as Node3D
	if geometry == null:
		return counts
	var theme := theme_of(dungeon)
	var rng := _rng(dungeon, 2)
	var rooms: Array[Rect2] = []
	var halls: Array[Rect2] = []
	var walls: Array[Rect2] = []
	for node in geometry.get_children():
		var box := node as CSGBox3D
		if box == null:
			continue
		var at: Vector3 = geometry.transform * box.position
		var rect := Rect2(at.x - box.size.x * 0.5, at.z - box.size.z * 0.5, box.size.x, box.size.z)
		if box.size.y > FLOOR_HEIGHT:
			walls.append(rect)
		elif String(box.name).begins_with("Hall"):
			halls.append(rect)
		else:
			rooms.append(rect)
	var marked := _marked(dungeon)
	var boss_at := Vector2.INF
	for node in Dungeon._walk(dungeon):
		if node is MonsterSpot and (node as MonsterSpot).boss:
			var spot: Vector3 = dungeon.to_local((node as Node3D).global_position)
			boss_at = Vector2(spot.x, spot.z)
	var decor := Node3D.new()
	decor.name = "KitDecor"
	dungeon.add_child(decor)
	var much: float = theme.get("much", 1.0)
	var banner: String = theme.get("banner", "red")
	for room in rooms:
		var grand := room.has_point(boss_at)
		for place: Array in _wall_places(room, walls):
			var spot: Vector2 = place[0]
			var out: Vector2 = place[1]
			var face: float = place[2]
			## Not in a hall's mouth, nor on top of anything the layout put there.
			var blocked := false
			for hall in halls:
				blocked = blocked or hall.grow(DRESS_DOORWAY).has_point(spot)
			for mark: Vector3 in marked:
				blocked = blocked or Vector2(mark.x, mark.z).distance_to(spot) < mark.y
			var roll := rng.randf()
			var pick := rng.randf()
			var turn := rng.randf()
			if blocked:
				continue
			## Facing into the room: a model's front is down its +z.
			var facing := atan2(-out.x, -out.y)
			var wall_at := spot + out * (DRESS_CORNER - face)
			if roll < DRESS_FLOOR * much and not (theme["floor"] as Dictionary).is_empty():
				var path := KayKit.dungeon(_pick(theme["floor"], pick))
				var bounds := KayKit.bounds_of(path)
				## Its back to the wall, a little off it, and a little askew.
				var back := -bounds.position.z + 0.12
				if bounds.size.x <= 1.2 and bounds.size.z <= 1.2:
					back += turn * 0.5
					facing += (turn - 0.5) * 1.2
				var stand := wall_at - out * back
				var node := KayKit.put(decor, path, Vector3(stand.x, 0, stand.y), facing)
				if node == null:
					continue
				counts["floor"] += 1
				if maxf(bounds.size.x, bounds.size.z) > 0.6:
					var solid := Vector3(bounds.size.x * 0.9, bounds.size.y, bounds.size.z * 0.9)
					var middle := Vector2(bounds.get_center().x, bounds.get_center().z).rotated(-facing)
					KayKit.solid(decor, solid, Vector3(stand.x + middle.x, 0, stand.y + middle.y), facing)
			elif roll > 1.0 - (DRESS_WALL * (2.0 if grand else 1.0)):
				var model := ""
				var hung: Dictionary = theme["wall"]
				if not hung.is_empty() and pick < 0.4 and not grand:
					model = _pick(hung, turn)
				else:
					var kinds: Array = BOSS_BANNERS if grand and turn < 0.6 else BANNERS
					model = String(kinds[int(pick * 997.0) % kinds.size()]) % banner
				var path := KayKit.dungeon(model)
				var bounds := KayKit.bounds_of(path)
				## A banner hangs from the floor up, and is made standing proud of the wall's
				## middle; a shelf or a shield is hung by its own middle, its back to the stone.
				var is_banner := model.begins_with("banner")
				var size := HANG_SCALE
				var hang := wall_at + out * (bounds.position.z * size - 0.02)
				var height := 0.0 if is_banner else HANG_HEIGHT - (bounds.position.y + bounds.size.y * 0.5) * size
				if KayKit.put(decor, path, Vector3(hang.x, height, hang.y), facing, size) != null:
					counts["wall"] += 1
	return counts


## Places along the inside of `room`'s walls: [where on the floor (DRESS_CORNER in from the
## room's edge), the way out to the wall, how far in from the room's edge the wall's face is].
## Only where a wall does stand behind.
static func _wall_places(room: Rect2, walls: Array[Rect2]) -> Array:
	var found: Array = []
	var sides := [[Vector2(0, -1), room.size.x], [Vector2(0, 1), room.size.x],
			[Vector2(-1, 0), room.size.y], [Vector2(1, 0), room.size.y]]
	var centre := room.get_center()
	for side: Array in sides:
		var out: Vector2 = side[0]
		var length: float = side[1]
		var count := int((length - DRESS_CORNER * 2.0) / DRESS_STEP) + 1
		if length < DRESS_CORNER * 2.0:
			continue
		var along := Vector2(-out.y, out.x)
		var half := (room.size.y if out.x == 0.0 else room.size.x) * 0.5
		for index in count:
			var offset := (index - (count - 1) * 0.5) * DRESS_STEP
			var edge := centre + out * half + along * offset
			for wall in walls:
				if not wall.grow(0.05).has_point(edge + out * 0.02) \
						and not wall.grow(0.05).has_point(edge - out * 0.25):
					continue
				var thick := minf(wall.size.x, wall.size.y)
				var middle := (wall.get_center() - edge).dot(out)
				var face := minf(thick * WALL_FATTEN, WALL_DEPTH) * 0.5 - middle
				found.append([edge - out * DRESS_CORNER, out, face])
				break
	return found


## What the layout put in `dungeon`, as (x, how far to keep from it, z), in the dungeon's space.
static func _marked(dungeon: Dungeon) -> Array:
	var marked: Array = []
	for node in Dungeon._walk(dungeon):
		var keep := 0.0
		if node is Shop:
			## A counter from wall to wall, and everything behind it: nothing is stood there.
			for back in [0.0, -1.5, -3.0]:
				for across in range(-7, 8):
					var spot: Vector3 = dungeon.to_local((node as Shop).to_global(Vector3(across, 0, back)))
					marked.append(Vector3(spot.x, CLEAR + 0.6, spot.z))
		if node is MonsterSpot or node is DoorSpot or node is FairyPond or node is Shop \
				or node is Monster or node.name == &"Entry":
			keep = CLEAR + 0.6
		elif node is ChestSpot or node is TreasureChest:
			keep = CLEAR
		elif node is OmniLight3D or node is CSGCylinder3D:
			keep = CLEAR_SMALL
		elif node.get_parent().name == &"Hoard" and node is Node3D:
			keep = CLEAR_SMALL + 0.4
		if keep <= 0.0:
			continue
		var at: Vector3 = dungeon.to_local((node as Node3D).global_position)
		marked.append(Vector3(at.x, keep, at.z))
	return marked


# --- helpers -----------------------------------------------------------------------------------

static func _rng(dungeon: Dungeon, salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s/%d" % [dungeon.dungeon_id, salt])
	return rng


## One of `weights`' keys, by its weight. `with` is a generator, or a number from 0 to 1.
static func _pick(weights: Dictionary, with: Variant) -> String:
	var total := 0.0
	for key: String in weights:
		total += float(weights[key])
	var roll: float = (with as RandomNumberGenerator).randf() * total if with is RandomNumberGenerator \
			else float(with) * total
	var last := ""
	for key: String in weights:
		last = key
		roll -= float(weights[key])
		if roll < 0.0:
			return key
	return last


## Every model this can put down, for the tests to make sure of.
static func all_models() -> Array[String]:
	var names := {FLOOR_LARGE: true, "pillar": true}
	for table: Dictionary in [WALLS, FLOORS, FLOORS_OVERGROWN]:
		for key: String in table:
			names[key] = true
	var themes: Array = THEMES.values() + CAVE_THEMES.values() + [PLAIN_THEME]
	for theme: Dictionary in themes:
		for part in ["floor", "wall"]:
			for key: String in theme[part]:
				names[key] = true
		for pattern: String in BANNERS + BOSS_BANNERS:
			names[pattern % theme["banner"]] = true
	var out: Array[String] = []
	for key: String in names:
		out.append(KayKit.dungeon(key))
	return out
