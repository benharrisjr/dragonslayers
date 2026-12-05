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
## A dungeon's walls are the kit's wall piece stood TIER high, WALL_TIERS of them one over
## another: too high to see over from the floor, and high enough for a room up a flight of
## stairs (StairSpot) to have walls of its own. WALL_SHOWN is the height of the whole wall over
## the ground floor, which is what the camera's dark over the other rooms lies just above.
const TIER := 3.2
const WALL_TIERS := 3
const WALL_SHOWN := TIER * WALL_TIERS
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

## A woods dungeon (a theme with "woods"): the forest pack's trees, made as tall as the walls
## they stand for, so the view over them is the same as over stone; how far apart along a wall,
## and how far either side of its line, they stand. Bushes fill in round their feet, and a
## pillar is one tree, a little bigger. The floor is the map's grass, this many metres to a
## repeat of its picture, with tufts of the pack's grass about it, this many to a square metre.
const WOODS_TREES := ["Tree_1_A", "Tree_2_A", "Tree_3_A", "Tree_5_A", "Tree_6_A", "Tree_4_A"]
const WOODS_BUSHES := ["Bush_1_F", "Bush_2_E", "Bush_4_E", "Bush_3_C", "Bush_1_E"]
const WOODS_TUFTS := ["Grass_1_A", "Grass_1_B", "Grass_2_A", "Grass_2_B", "Grass_1_C"]
const WOODS_HEIGHT := Vector2(7.2, 9.4)
const WOODS_STEP := 1.45
const WOODS_SPREAD := 0.35
## How far in from a wall's ends its first and last trees stand, and how wide across a tree's
## leaves may be: a doorway between two walls keeps most of its width.
const WOODS_END := 0.7
const WOODS_WIDEST := 3.4
## Behind the trees, along every wall, a thicket too dense to see through: from the floor, the
## other clearings are not glimpsed between the trunks.
const WOODS_THICKET := Color(0.05, 0.09, 0.05)
const WOODS_THICKET_DEPTH := 0.35
const WOODS_GRASS := "res://art/ground/grass.png"
const WOODS_GRASS_REPEAT := 4.0
const WOODS_TUFT_SHARE := 0.22
const WOODS_FLOOR_TINT := Color(0.62, 0.78, 0.5)

## Wall pieces between a wall's two ends, by how often: mostly plain.
const WALLS := {"wall": 60, "wall_cracked": 7, "wall_pillar": 12, "wall_arched": 8,
		"wall_inset": 6, "wall_window_closed": 4, "wall_archedwindow_gated": 3}
## And over them, where nobody's hand reaches: plainer.
const WALLS_HIGH := {"wall": 80, "wall_cracked": 10, "wall_window_closed": 4, "wall_inset": 6}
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
	## Not stone at all: grass underfoot and thick trees for walls (_woods), with rocks and bushes
	## of the forest pack about the clearings and nothing hung on the trees.
	&"forest": {"banner": "green", "woods": true, "floor": {"Rock_1_A": 3, "Rock_1_E": 3,
			"Rock_3_B": 3, "Bush_2_C": 4, "Bush_4_C": 4, "Bush_1_D": 3}, "wall": {}},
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
## How far the things of a room keep from a doorway, and from what the layout marks.
const DRESS_DOORWAY := 2.4
const CLEAR := 2.6
const CLEAR_SMALL := 1.3
## How high on a wall a shelf or a shield hangs.
const HANG_HEIGHT := 1.9
## Wall hangings are made for the kit's 4 m wall; ours are lower.
const HANG_SCALE := 0.8


# --- walls, floors, pillars --------------------------------------------------------------------

## Makes every wall and pillar of `dungeon` (the boxes it is laid out with, which the scenes
## draw a storey high) reach WALL_SHOWN over its ground floor. A pillar stood on a floor up a
## flight of stairs reaches as high as the rest, from where it stands.
static func raise_walls(dungeon: Dungeon) -> void:
	var geometry := dungeon.get_node_or_null("Geometry") as Node3D
	if geometry == null:
		return
	var top := WALL_SHOWN - geometry.position.y
	for node in geometry.get_children():
		if node is CSGBox3D and (node as CSGBox3D).size.y > FLOOR_HEIGHT:
			var box := node as CSGBox3D
			var bottom := box.position.y - box.size.y * 0.5
			var high := maxf(box.position.y + box.size.y * 0.5, top)
			box.size.y = high - bottom
			box.position.y = (high + bottom) * 0.5
		elif node is CSGCylinder3D:
			var post := node as CSGCylinder3D
			var foot := post.position.y - post.height * 0.5
			var reach := maxf(post.position.y + post.height * 0.5, top)
			post.height = reach - foot
			post.position.y = (reach + foot) * 0.5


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
	if theme.get("woods", false):
		_woods(dungeon, geometry, kit, rng)
		return
	var kept := {}
	for node in _pieces(dungeon, geometry):
		var places := {}
		var tint := Color.WHITE
		if node is CSGBox3D:
			var box := node as CSGBox3D
			tint = _tint(box.material)
			if box.size.y <= FLOOR_HEIGHT:
				_floor(box, _at(geometry, box), floors, rng, places)
			else:
				_wall(box, geometry.transform * box.position, rng, places)
		elif node is CSGCylinder3D:
			var post := node as CSGCylinder3D
			tint = _tint(post.material)
			var width := post.radius * 2.0 * 1.1 / PILLAR_WIDTH
			var foot: Vector3 = geometry.transform * post.position - Vector3(0, post.height * 0.5, 0)
			## One piece a tier, one on another, as the walls are.
			var tiers := maxi(1, roundi(post.height / TIER))
			var piece := post.height / tiers
			places["pillar"] = []
			for tier in tiers:
				places["pillar"].append(Transform3D(Basis.from_scale(
						Vector3(width, piece / WALL_HEIGHT, width)), foot + Vector3.UP * piece * tier))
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


## What there is to skin: the boxes it is laid out with, but for any floor put away for one
## laid again (RoomFloor), and the pieces of that.
static func _pieces(dungeon: Dungeon, geometry: Node3D) -> Array[Node]:
	var found: Array[Node] = []
	for node in geometry.get_children():
		if not node.has_meta("hollow"):
			found.append(node)
	for room_floor in dungeon.floors:
		for node in room_floor.get_children():
			if node is CSGBox3D:
				found.append(node)
	return found


## Where a box is in the dungeon's space: a piece of a laid floor is in it already.
static func _at(geometry: Node3D, box: Node3D) -> Vector3:
	return geometry.transform * box.position if box.get_parent() == geometry else box.position


## The woods' way of skinning (see WOODS_TREES): grass over every floor box, trees and bushes
## along every wall box, a tree at every pillar. The boxes are hidden and stay solid, so the
## trees cannot be walked through.
static func _woods(dungeon: Dungeon, geometry: Node3D, kit: Node3D, rng: RandomNumberGenerator) -> void:
	var grass := StandardMaterial3D.new()
	grass.albedo_texture = load(WOODS_GRASS) as Texture2D
	grass.albedo_color = WOODS_FLOOR_TINT
	grass.roughness = 1.0
	var places := {}
	for node in _pieces(dungeon, geometry):
		if node is CSGBox3D:
			var box := node as CSGBox3D
			var at: Vector3 = _at(geometry, box)
			if box.size.y <= FLOOR_HEIGHT:
				var plane := PlaneMesh.new()
				plane.size = Vector2(box.size.x, box.size.z)
				var floor_material := grass.duplicate() as StandardMaterial3D
				floor_material.uv1_scale = Vector3(box.size.x / WOODS_GRASS_REPEAT,
						box.size.z / WOODS_GRASS_REPEAT, 1.0)
				var ground := MeshInstance3D.new()
				ground.name = "%s_grass" % node.name
				ground.mesh = plane
				ground.material_override = floor_material
				## A hair over the box, clear of its top face.
				ground.position = Vector3(at.x, at.y + box.size.y * 0.5 + 0.01, at.z)
				kit.add_child(ground)
				var tufts := int(box.size.x * box.size.z * WOODS_TUFT_SHARE)
				for index in tufts:
					var spot := Vector3(at.x + (rng.randf() - 0.5) * (box.size.x - 0.6),
							ground.position.y, at.z + (rng.randf() - 0.5) * (box.size.z - 0.6))
					_woods_place(places, KayKit.forest(WOODS_TUFTS[rng.randi() % WOODS_TUFTS.size()],
							1 + rng.randi() % 3), spot, rng.randf() * TAU, 0.7 + rng.randf() * 0.6)
			else:
				var along_x := box.size.x >= box.size.z
				var length := maxf(box.size.x, box.size.z)
				var run := Vector3.RIGHT if along_x else Vector3.BACK
				var across := Vector3.BACK if along_x else Vector3.RIGHT
				kit.add_child(thicket(Vector3(at.x, 0.0, at.z), box.size, along_x))
				## Kept within the wall's own length, so a doorway between two walls stays open.
				var inside := maxf(length - WOODS_END * 2.0, 0.0)
				var count := maxi(1, roundi(inside / WOODS_STEP))
				var base := Vector3(at.x, maxf(at.y - box.size.y * 0.5, 0.0), at.z)
				for index in count + 1:
					var step := (float(index) / count - 0.5) * inside
					var side := WOODS_SPREAD * (1.0 if index % 2 == 0 else -1.0)
					var spot := base + run * (step + (rng.randf() - 0.5) * 0.2) \
							+ across * (side + (rng.randf() - 0.5) * 0.2)
					_woods_tree(places, spot, rng, 1.0)
					## And a bush either side of the line, between the trunks.
					if index == count:
						continue
					for way: float in [-1.0, 1.0]:
						var bush: Vector3 = base + run * (step + inside / count * 0.5) + across * way * 0.55
						_woods_place(places, KayKit.forest(WOODS_BUSHES[rng.randi() % WOODS_BUSHES.size()],
								1 + rng.randi() % 4), bush, rng.randf() * TAU, 0.75 + rng.randf() * 0.35)
		elif node is CSGCylinder3D:
			var post := node as CSGCylinder3D
			var foot: Vector3 = geometry.transform * post.position - Vector3(0, post.height * 0.5, 0)
			_woods_tree(places, Vector3(foot.x, maxf(foot.y, 0.0), foot.z), rng, 1.0)
		else:
			continue
		(node as Node3D).visible = false
	for path: String in places:
		var spots: Array[Transform3D] = []
		spots.assign(places[path])
		var batch := KayKit.batch(kit, path, spots)
		if batch != null:
			batch.name = path.get_file().get_basename()


## The thicket behind a line of the woods' trees (WOODS_THICKET), along a wall box `size` across
## (x and z) whose foot is at `at`: as high as the walls, and thinner than the trees in front.
static func thicket(at: Vector3, size: Vector3, along_x: bool) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(size.x if along_x else WOODS_THICKET_DEPTH, WALL_SHOWN,
			WOODS_THICKET_DEPTH if along_x else size.z)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = WOODS_THICKET
	dark.roughness = 1.0
	mesh.material = dark
	var block := MeshInstance3D.new()
	block.name = "Thicket"
	block.mesh = mesh
	block.position = at + Vector3.UP * WALL_SHOWN * 0.5
	return block


## One of the woods' trees at `spot`, as tall as the walls (times `bigger`, still under the dark
## laid over the walls' tops), and no wider across than WOODS_WIDEST: a tall tree is drawn
## taller than it is wide, not just bigger.
static func _woods_tree(places: Dictionary, spot: Vector3, rng: RandomNumberGenerator,
		bigger: float) -> void:
	var path := KayKit.forest(WOODS_TREES[rng.randi() % WOODS_TREES.size()], 1 + rng.randi() % 4)
	var bounds := KayKit.bounds_of(path)
	if bounds.size.y <= 0.0:
		return
	var height := minf(lerpf(WOODS_HEIGHT.x, WOODS_HEIGHT.y, rng.randf()) * bigger, WOODS_HEIGHT.y)
	var wide := maxf(bounds.size.x, bounds.size.z)
	var up := height / bounds.size.y
	_woods_place(places, path, spot, rng.randf() * TAU, minf(up, WOODS_WIDEST * bigger / wide), up)


static func _woods_place(places: Dictionary, path: String, spot: Vector3, turn: float,
		scale: float, up: float = -1.0) -> void:
	if not places.has(path):
		places[path] = []
	places[path].append(Transform3D(Basis(Vector3.UP, turn) * Basis.from_scale(
			Vector3(scale, up if up > 0.0 else scale, scale)), spot))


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
	var height := minf(at.y + box.size.y * 0.5, WALL_SHOWN) - base
	## A piece a tier high, as many tiers as it takes, the lowest the most varied.
	var tiers := maxi(1, roundi(height / TIER))
	var piece := height / tiers
	## Walls meet at the corners, one through the other: those one way stand a hair taller, so
	## their tops are not in the same plane, flickering.
	var scale := Vector3(stretch, piece / WALL_HEIGHT * (1.0 if along_x else 1.004),
			minf(thick * WALL_FATTEN, WALL_DEPTH) / WALL_DEPTH)
	var run := Vector3.RIGHT if along_x else Vector3.BACK
	for tier in tiers:
		for index in count:
			var model := "wall"
			if index > 0 and index < count - 1:
				model = _pick(WALLS if tier == 0 else WALLS_HIGH, rng)
			var turn := (0.0 if along_x else PI * 0.5) + (PI if rng.randf() < 0.5 else 0.0)
			var centre := Vector3(at.x, base + piece * tier * (1.0 if along_x else 1.004), at.z) \
					+ run * ((index + 0.5 - count * 0.5) * WALL_SPAN * stretch)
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
	## How high each room's floor is (one up a flight of stairs is a tier up).
	var levels: Array[float] = []
	var walls: Array[Rect2] = []
	## Kept clear: every doorway, on both sides, and the foot of every flight of stairs.
	var clear: Array[Rect2] = []
	for link: Dictionary in dungeon.links:
		var at: Vector2 = link["at"]
		var half := float(link["width"]) * 0.5
		var reach := Vector2(DRESS_DOORWAY, half) if link["across_x"] else Vector2(half, DRESS_DOORWAY)
		clear.append(Rect2(at - reach, reach * 2.0).grow(DRESS_DOORWAY * 0.5))
	for node in Dungeon._walk(dungeon):
		var stairs := node as StairSpot
		if stairs != null:
			var foot: Vector3 = dungeon.to_local(stairs.global_position)
			var top: Vector3 = dungeon.to_local(stairs.to_global(Vector3(0, 0, -stairs.run)))
			var flight := Rect2(Vector2(foot.x, foot.z), Vector2.ZERO).expand(Vector2(top.x, top.z))
			clear.append(flight.grow(stairs.width * 0.5 + 1.0))
	for node in geometry.get_children():
		var box := node as CSGBox3D
		if box == null:
			continue
		var at: Vector3 = geometry.transform * box.position
		var rect := Rect2(at.x - box.size.x * 0.5, at.z - box.size.z * 0.5, box.size.x, box.size.z)
		if box.size.y > FLOOR_HEIGHT:
			walls.append(rect)
		elif box.has_meta("hollow"):
			## A room with a pit or water in it (RoomFloor) is left bare: along its walls is
			## the only way round.
			continue
		else:
			rooms.append(rect)
			levels.append(at.y + box.size.y * 0.5)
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
	for order in rooms.size():
		var room := rooms[order]
		var level := levels[order]
		var grand := room.has_point(boss_at)
		for place: Array in _wall_places(room, walls):
			var spot: Vector2 = place[0]
			var out: Vector2 = place[1]
			var face: float = place[2]
			## Not in a doorway or on the stairs, nor on top of anything the layout put there.
			var blocked := false
			for keep in clear:
				blocked = blocked or keep.has_point(spot)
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
				var path := _model_path(theme, _pick(theme["floor"], pick))
				var bounds := KayKit.bounds_of(path)
				## Its back to the wall, a little off it, and a little askew.
				var back := -bounds.position.z + 0.12
				if bounds.size.x <= 1.2 and bounds.size.z <= 1.2:
					back += turn * 0.5
					facing += (turn - 0.5) * 1.2
				var stand := wall_at - out * back
				var node := KayKit.put(decor, path, Vector3(stand.x, level, stand.y), facing)
				if node == null:
					continue
				counts["floor"] += 1
				if maxf(bounds.size.x, bounds.size.z) > 0.6:
					var solid := Vector3(bounds.size.x * 0.9, bounds.size.y, bounds.size.z * 0.9)
					var middle := Vector2(bounds.get_center().x, bounds.get_center().z).rotated(-facing)
					KayKit.solid(decor, solid, Vector3(stand.x + middle.x, level, stand.y + middle.y), facing)
			elif roll > 1.0 - (DRESS_WALL * (2.0 if grand else 1.0)) and not theme.get("woods", false):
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
				var height := level + (0.0 if is_banner else HANG_HEIGHT - (bounds.position.y + bounds.size.y * 0.5) * size)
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
		elif node.has_meta("dress_keep"):
			keep = float(node.get_meta("dress_keep"))
		if keep <= 0.0:
			continue
		var at: Vector3 = dungeon.to_local((node as Node3D).global_position)
		marked.append(Vector3(at.x, keep, at.z))
	return marked


# --- helpers -----------------------------------------------------------------------------------

## Where a theme's model is: the forest pack's for the woods, the dungeon pack's for the rest.
static func _model_path(theme: Dictionary, model: String) -> String:
	return KayKit.forest(model) if theme.get("woods", false) else KayKit.dungeon(model)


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
	var out: Array[String] = []
	for theme: Dictionary in themes:
		if theme.get("woods", false):
			for key: String in theme["floor"]:
				out.append(_model_path(theme, key))
			continue
		for part in ["floor", "wall"]:
			for key: String in theme[part]:
				names[key] = true
		for pattern: String in BANNERS + BOSS_BANNERS:
			names[pattern % theme["banner"]] = true
	for key: String in names:
		out.append(KayKit.dungeon(key))
	for list: Array in [WOODS_TREES, WOODS_BUSHES, WOODS_TUFTS]:
		for model: String in list:
			for color in range(1, 5):
				out.append(KayKit.forest(model, color))
	return out
