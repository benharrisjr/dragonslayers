class_name RoomFloor
extends Node3D

## The floor of a room that is not all floor: a room whose small chest is across something
## (RoomPuzzle.Kind GAP, WATER and WIND). The room's floor box is put away (`hollow` on it,
## so the kit neither tiles it nor dresses the room) and the floor is laid again in cells of
## about a tile (CELL), some of them left open:
##
## - GAP: a pit between the doorways' side of the room and a ledge with the chest on it, too
##   wide for a running jump (GAP_ACROSS). A dash, jumped off the lip, carries over it; or a
##   hookshot into the post on the ledge (or the wall behind it) pulls you across.
## - WATER: the open cells are deep water, with a winding path of stones through it to the
##   chest. Off the path is into the water, and back to where you stepped off it.
## - WIND: a chasm a storey deep crossed by a narrow bridge, with a wind blowing across it
##   (WIND_SPEED, faster than anyone walks) that blows a walker off. A dash is not blown about,
##   and nor is anyone in iron boots (ItemDB.IRON_BOOTS).
##
## Two shapes, whichever fits the room: a band across it, the ledge against a wall with no
## doorway in it and the rest of the room on the near side; or a ring round an island in the
## middle, with a rim of floor round the walls. Every doorway is on the near side, and they are
## all joined up without crossing anything, so a room like this is never in the way of going
## on through the dungeon. The cells are chosen from the dungeon's own numbers, so they are the
## same on every machine.
##
## A body that drops into a pit (Dungeon.fallen) or into the water (Dungeon.water_at) is put
## back where it last stood clear of every open cell (Dungeon.safe_at), a heart down.

enum Cell { FLOOR, PIT, WATER, BRIDGE }

## About how big a cell is; the room is split into a whole number of them each way.
const CELL := 2.0
## How deep the ledge with the chest on it is.
const LEDGE := 3.6
## How far across a gap is: a running jump with the feather goes about 6 m (7 m/s for 0.9 s),
## and a few more with the grace given for leaving the lip late; a dash jump 9 to 11.
const GAP_ACROSS := 7.6
## How far across the water and the chasm are, at the least: the water as wide as the room
## lets it be (up to WATER_WIDER cells more), a chasm a few strides over.
const WATER_ACROSS := 3.5
const WATER_WIDER := 8
const CHASM_ACROSS := 5.5
## The near side of a band has at least this much floor (room for a run-up).
const REST_ACROSS := 3.6
## How far from a doorway the floor is kept.
const DOOR_KEEP := 1.5
const PIT_DEPTH := 6.0
const WATER_DEPTH := 2.2
## The water's surface, under the floor.
const WATER_DOWN := 0.3
## How far under its floor a body in a pit has gone for good.
const FALLEN := 2.5
const BRIDGE_WIDTH := 1.3
const BRIDGE_THICK := 0.6
## The wind over the chasm, in metres a second: more than a walk (ArchetypeData.move_speed).
const WIND_SPEED := 9.0
## How high over the chasm's lip the wind blows.
const WIND_HIGH := 4.0
const POST_HEIGHT := 2.6
const POST_RADIUS := 0.22
## What is kept from falling down the middle: the most cells a path is let wander over.
const PATH_BUDGET := 6000

var dungeon: Dungeon
var area: int = -1
var kind: int = RoomPuzzle.Kind.OPEN
## The room's floor plan (x, z, the dungeon's space) and how high its floor is.
var rect := Rect2()
var level: float = 0.0
var cols: int = 1
var rows: int = 1
var cell_size := Vector2(CELL, CELL)
## Cell by cell, row by row (Cell).
var cells := PackedByteArray()
## Cells of the far side, the chest's.
var island := PackedByteArray()
## The bridge runs along x (else along z).
var bridge_along_x: bool = false
## Which way the wind blows (flat, unit), over the chasm; zero for none.
var wind := Vector3.ZERO
## Where the chest goes, and the way it faces (flat), in the dungeon's space.
var chest_at := Vector2.ZERO
var chest_facing := Vector2(0, 1)
## Where the hookshot post stands, for a gap; INF for none.
var post_at := Vector2.INF
## Where anything living in the room keeps to (the floor plan): a band's near side, a flooded
## room's island. Empty for a ring, which nothing may live in.
var near := Rect2()

var _rest := PackedByteArray()
var _open := PackedByteArray()
var _budget: int = 0


# --- laying it out -----------------------------------------------------------------------------

## Works out the cells of `room` of `owner_dungeon` for `room_kind`. False if the room cannot
## have one: too small, or with a doorway, a flight of stairs or a pillar where it would go.
## `band_only` for a room with something living in it, which needs somewhere to keep to (near).
func plan(owner_dungeon: Dungeon, room: int, room_kind: int, rng: RandomNumberGenerator,
		band_only: bool = false) -> bool:
	dungeon = owner_dungeon
	area = room
	kind = room_kind
	rect = dungeon.areas[room]
	level = dungeon.area_floor[room]
	## One box of floor, or boxes that fill the rectangle.
	var filled := 0.0
	for cell: Rect2 in dungeon.area_cells[room]:
		filled += cell.get_area()
	if absf(filled - rect.get_area()) > 0.5:
		return false
	cols = maxi(1, roundi(rect.size.x / CELL))
	rows = maxi(1, roundi(rect.size.y / CELL))
	cell_size = rect.size / Vector2(cols, rows)
	var count := cols * rows
	var keep := PackedByteArray()
	keep.resize(count)
	var doorway := PackedByteArray()
	doorway.resize(count)
	var flights := dungeon.stair_flights(0.6)
	var pillars := _pillars()
	for index in count:
		var box := cell_rect(index)
		for link: Dictionary in dungeon.links:
			if link["a"] != room and link["b"] != room:
				continue
			var at: Vector2 = link["at"]
			var off := at.distance_to(at.clamp(box.position, box.end))
			if off < DOOR_KEEP:
				keep[index] = 1
			if off < 0.3:
				doorway[index] = 1
		for flight in flights:
			if flight.intersects(box):
				keep[index] = 1
		for pillar in pillars:
			if box.grow(0.6).has_point(pillar):
				keep[index] = 1
	var need: float = {RoomPuzzle.Kind.GAP: GAP_ACROSS, RoomPuzzle.Kind.WATER: WATER_ACROSS}.get(kind,
			CHASM_ACROSS)
	## Water fills the whole room if it can, with paths through it.
	if kind == RoomPuzzle.Kind.WATER and _flood_room(keep, doorway, rng):
		return true
	var shapes: Array = [0, 1, 2, 3, -1]
	for index in range(shapes.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var kept: Variant = shapes[index]
		shapes[index] = shapes[other]
		shapes[other] = kept
	for shape: int in shapes:
		if shape < 0 and band_only:
			continue
		var laid := false
		## Water as wide as it goes, for the path to wind through.
		for wider in range(WATER_WIDER if kind == RoomPuzzle.Kind.WATER and shape >= 0 else 0, -1, -1):
			if _try(shape, need, keep, doorway, rng, wider):
				laid = true
				break
		if laid:
			near = Rect2()
			if shape >= 0:
				for index in count:
					if _rest[index] != 0:
						near = cell_rect(index) if not near.has_area() else near.merge(cell_rect(index))
			return true
	return false


## One shape: a band against side `shape` (0 north, 1 south, 2 west, 3 east), or the ring (-1).
func _try(shape: int, need: float, keep: PackedByteArray, doorway: PackedByteArray,
		rng: RandomNumberGenerator, wider: int = 0) -> bool:
	var count := cols * rows
	_rest = PackedByteArray()
	_rest.resize(count)
	island = PackedByteArray()
	island.resize(count)
	_open = PackedByteArray()
	_open.resize(count)
	var wall_out := Vector2.ZERO
	if shape >= 0:
		## Rows (or columns) counted in from the wall.
		var along_rows := shape <= 1
		var deep := rows if along_rows else cols
		var step := cell_size.y if along_rows else cell_size.x
		var ledge := ceili(LEDGE / step - 0.05)
		var open := ceili(need / step - 0.05) + wider
		if (deep - ledge - open) * step < REST_ACROSS - 0.05:
			return false
		wall_out = [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)][shape]
		for index in count:
			var i := index % cols
			var j := index / cols
			var depth: int = [j, rows - 1 - j, i, cols - 1 - i][shape]
			if depth < ledge:
				island[index] = 1
			elif depth < ledge + open:
				_open[index] = 1
			else:
				_rest[index] = 1
	else:
		var middle := rect.get_center()
		for index in count:
			var i := index % cols
			var j := index / cols
			var centre := cell_rect(index).get_center()
			if i == 0 or j == 0 or i == cols - 1 or j == rows - 1 or keep[index] != 0:
				_rest[index] = 1
			elif absf(centre.x - middle.x) <= 2.01 and absf(centre.y - middle.y) <= 2.01:
				island[index] = 1
			else:
				_open[index] = 1
	for index in count:
		if keep[index] != 0 and _rest[index] == 0:
			return false
	if not island.has(1) or not _open.has(1):
		return false
	## Far enough across, everywhere.
	for a in count:
		if island[a] == 0:
			continue
		for b in count:
			if _rest[b] != 0 and _apart(cell_rect(a), cell_rect(b)) < need - 0.05:
				return false
	## Every doorway joined to every other on the near side.
	var first := doorway.find(1)
	if first < 0:
		return false
	var reached := _flood(first, _rest)
	for index in count:
		if doorway[index] != 0 and reached[index] == 0:
			return false
	## The open cells, and the way over them.
	cells = PackedByteArray()
	cells.resize(count)
	var open_kind := Cell.WATER if kind == RoomPuzzle.Kind.WATER else Cell.PIT
	for index in count:
		if _open[index] != 0:
			cells[index] = open_kind
	if kind == RoomPuzzle.Kind.WATER and not _lay_path(rng):
		return false
	if kind == RoomPuzzle.Kind.WIND and not _lay_bridge(rng):
		return false
	## The chest in the middle of the far side, facing out over the open cells.
	var far := Rect2()
	var found := false
	for index in count:
		if island[index] != 0:
			far = cell_rect(index) if not found else far.merge(cell_rect(index))
			found = true
	chest_at = far.get_center()
	if shape >= 0:
		chest_facing = -wall_out
		## A little back towards the wall, leaving room to stand in front of it.
		chest_at += wall_out * (far.size.y if shape <= 1 else far.size.x) * 0.1
	else:
		chest_facing = Vector2(0, 1)
		if kind == RoomPuzzle.Kind.WIND:
			chest_facing = _toward_bridge()
	if kind == RoomPuzzle.Kind.GAP:
		var side := Vector2(-chest_facing.y, chest_facing.x)
		var reach := minf(2.2, (absf(side.x) * far.size.x + absf(side.y) * far.size.y) * 0.5 - 0.6)
		post_at = chest_at + side * reach
	return true


## Water from wall to wall, with a winding path of stones from every doorway to an island in
## the middle with the chest on it. Anything living in the room stands guard on the island.
func _flood_room(keep: PackedByteArray, doorway: PackedByteArray, rng: RandomNumberGenerator) -> bool:
	var count := cols * rows
	if cols < 5 or rows < 5:
		return false
	island = PackedByteArray()
	island.resize(count)
	cells = PackedByteArray()
	cells.resize(count)
	## The island: the block of two by two cells nearest the middle that is clear of the stairs,
	## the doorways and the walls.
	var flights := dungeon.stair_flights(Dungeon.CHEST_FROM_STAIRS)
	var middle := rect.get_center()
	var best := -1
	var best_off := INF
	for j in range(1, rows - 2):
		for i in range(1, cols - 2):
			var block := cell_rect(j * cols + i).merge(cell_rect((j + 1) * cols + i + 1))
			var clear := true
			for index: int in [j * cols + i, j * cols + i + 1, (j + 1) * cols + i, (j + 1) * cols + i + 1]:
				clear = clear and keep[index] == 0
			for flight in flights:
				clear = clear and not flight.intersects(block)
			for link: Dictionary in dungeon.links:
				clear = clear and (link["at"] as Vector2).distance_to(block.get_center()) >= Dungeon.PUZZLE_FROM_DOOR
			if clear and block.get_center().distance_to(middle) < best_off:
				best_off = block.get_center().distance_to(middle)
				best = j * cols + i
	if best < 0:
		return false
	for index in count:
		if keep[index] == 0:
			cells[index] = Cell.WATER
	for index: int in [best, best + 1, best + cols, best + cols + 1]:
		island[index] = 1
		cells[index] = Cell.FLOOR
	## Every cell its own cost to cross, so the shortest way is a winding one.
	var cost := PackedFloat32Array()
	cost.resize(count)
	for index in count:
		cost[index] = 1.0 + rng.randf() * 6.0
	var reached := island.duplicate()
	var doors: Array[int] = []
	for index in count:
		if doorway[index] != 0:
			doors.append(index)
	if doors.is_empty():
		return false
	for door in doors:
		if reached[door] != 0:
			continue
		var path := _cheapest(door, reached, cost)
		if path.is_empty():
			return false
		for index in path:
			cells[index] = Cell.FLOOR
			reached[index] = 1
		## Whatever is kept as floor beside the way is joined to it.
		for index in count:
			if keep[index] != 0 and _touches(index, reached):
				reached[index] = 1
	var wet := cells.count(Cell.WATER)
	if wet < count * 0.4:
		return false
	_rest = PackedByteArray()
	_rest.resize(count)
	_open = PackedByteArray()
	_open.resize(count)
	for index in count:
		_open[index] = 1 if cells[index] == Cell.WATER else 0
	var far := Rect2()
	var found := false
	for index in count:
		if island[index] != 0:
			far = cell_rect(index) if not found else far.merge(cell_rect(index))
			found = true
	chest_at = far.get_center()
	chest_facing = Vector2(0, 1)
	near = far
	return true


## The cheapest way (Dijkstra, over `cost`) from `from` to any cell of `goal`, through any cell;
## the cells of it, `from` included, the goal's left out. Empty if there is none.
func _cheapest(from: int, goal: PackedByteArray, cost: PackedFloat32Array) -> Array[int]:
	var count := cols * rows
	var best := PackedFloat32Array()
	best.resize(count)
	best.fill(INF)
	var came := PackedInt32Array()
	came.resize(count)
	came.fill(-1)
	best[from] = 0.0
	var open: Array[int] = [from]
	while not open.is_empty():
		var pick := 0
		for index in open.size():
			if best[open[index]] < best[open[pick]]:
				pick = index
		var here: int = open[pick]
		open.remove_at(pick)
		if goal[here] != 0:
			var path: Array[int] = []
			var back := came[here]
			while back >= 0:
				path.append(back)
				back = came[back]
			return path
		for beside in _neighbours(here):
			var through := best[here] + (0.0 if goal[beside] != 0 else cost[beside])
			if through < best[beside]:
				best[beside] = through
				came[beside] = here
				if not open.has(beside):
					open.append(beside)
	return []


## The way from the chest to where the bridge lands on the island.
func _toward_bridge() -> Vector2:
	var middle := Vector2.ZERO
	var many := 0
	for index in cells.size():
		if cells[index] == Cell.BRIDGE:
			middle += cell_rect(index).get_center()
			many += 1
	if many == 0:
		return Vector2(0, 1)
	var way := middle / many - chest_at
	if absf(way.x) > absf(way.y):
		return Vector2(signf(way.x), 0)
	return Vector2(0, signf(way.y))


## Water: a winding path of stones from the near side to the far side, a cell wide, that does
## not touch itself or either side anywhere but at its two ends.
func _lay_path(rng: RandomNumberGenerator) -> bool:
	var starts: Array[int] = []
	for index in cells.size():
		if _open[index] != 0 and _touches(index, _rest):
			starts.append(index)
	for index in range(starts.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var kept := starts[index]
		starts[index] = starts[other]
		starts[other] = kept
	for start in starts:
		if _touches(start, island) or _on_edge(start):
			continue
		var path: Array[int] = [start]
		_budget = PATH_BUDGET
		if _walk(path, rng):
			for index in path:
				cells[index] = Cell.FLOOR
			return true
	return false


func _walk(path: Array[int], rng: RandomNumberGenerator) -> bool:
	_budget -= 1
	if _budget <= 0:
		return false
	var here: int = path.back()
	if path.size() > 1 and _touches(here, island):
		return true
	if path.size() > (cols + rows) * 2:
		return false
	var next := _neighbours(here)
	for index in range(next.size() - 1, 0, -1):
		var other := rng.randi_range(0, index)
		var kept := next[index]
		next[index] = next[other]
		next[other] = kept
	for step in next:
		if _open[step] == 0 or path.has(step) or _touches(step, _rest) or _on_edge(step):
			continue
		var lonely := true
		for beside in _neighbours(step):
			if beside != here and path.has(beside):
				lonely = false
		if not lonely:
			continue
		path.append(step)
		if _walk(path, rng):
			return true
		path.pop_back()
	return false


## Wind: a straight bridge from the far side to the near, over the chasm, with the wind blowing
## across it -- one way or the other.
func _lay_bridge(rng: RandomNumberGenerator) -> bool:
	var runs: Array = []
	for index in cells.size():
		if island[index] == 0:
			continue
		for way: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var run: Array[int] = []
			var i := index % cols + way.x
			var j := index / cols + way.y
			var landed := false
			while i >= 0 and j >= 0 and i < cols and j < rows:
				var at := j * cols + i
				if _open[at] != 0:
					run.append(at)
				else:
					landed = _rest[at] != 0
					break
				i += way.x
				j += way.y
			if landed and run.size() >= 2:
				runs.append([run, way.x != 0])
	if runs.is_empty():
		return false
	## Nearest the middle of the far side.
	var middle := Vector2.ZERO
	var many := 0
	for index in cells.size():
		if island[index] != 0:
			middle += cell_rect(index).get_center()
			many += 1
	middle /= many
	runs.sort_custom(func(one: Array, two: Array) -> bool:
		return _line_off(one, middle) < _line_off(two, middle))
	var best := 1 if runs.size() > 1 and rng.randf() < 0.3 \
			and is_equal_approx(_line_off(runs[0], middle), _line_off(runs[1], middle)) else 0
	var chosen: Array = runs[best]
	for index: int in chosen[0]:
		cells[index] = Cell.BRIDGE
	bridge_along_x = chosen[1]
	var sign := -1.0 if rng.randf() < 0.5 else 1.0
	wind = Vector3(0, 0, sign) if bridge_along_x else Vector3(sign, 0, 0)
	return true


func _line_off(run: Array, middle: Vector2) -> float:
	var first: int = (run[0] as Array)[0]
	var centre := cell_rect(first).get_center()
	return absf(centre.y - middle.y) if run[1] else absf(centre.x - middle.x)


# --- building it -------------------------------------------------------------------------------

## Puts the room's own floor away and lays this one: floor where there is floor, the pit or
## the water under the rest, and the bridge, the post or the wind.
func build() -> void:
	name = "Floor"
	var material: Material = null
	var geometry := dungeon.get_node_or_null("Geometry") as Node3D
	if geometry != null:
		for node in geometry.get_children():
			var box := node as CSGBox3D
			if box == null or box.size.y > DungeonKit.FLOOR_HEIGHT:
				continue
			var at: Vector3 = geometry.transform * box.position
			var top := at.y + box.size.y * 0.5
			if absf(top - level) < 0.05 and rect.grow(0.05).has_point(Vector2(at.x, at.z)):
				material = box.material
				box.use_collision = false
				box.visible = false
				box.set_meta("hollow", true)
	_clear_decor()
	## Floor, a row at a time, cells that run on joined into one box.
	for j in rows:
		var i := 0
		while i < cols:
			if cells[j * cols + i] != Cell.FLOOR:
				i += 1
				continue
			var end := i
			while end + 1 < cols and cells[j * cols + end + 1] == Cell.FLOOR:
				end += 1
			var from := cell_rect(j * cols + i)
			var span := from.merge(cell_rect(j * cols + end))
			_piece(span, 1.0, material)
			i = end + 1
	if kind == RoomPuzzle.Kind.WIND:
		var span := Rect2()
		var first := true
		for index in cells.size():
			if cells[index] == Cell.BRIDGE:
				span = cell_rect(index) if first else span.merge(cell_rect(index))
				first = false
		if bridge_along_x:
			span = Rect2(span.position.x - 0.3, span.get_center().y - BRIDGE_WIDTH * 0.5,
					span.size.x + 0.6, BRIDGE_WIDTH)
		else:
			span = Rect2(span.get_center().x - BRIDGE_WIDTH * 0.5, span.position.y - 0.3,
					BRIDGE_WIDTH, span.size.y + 0.6)
		_piece(span, BRIDGE_THICK, material)
		_add_wind()
	_line_the_open(material)
	if kind == RoomPuzzle.Kind.WATER:
		_add_water()
	if post_at != Vector2.INF:
		_add_post()


func _piece(span: Rect2, thick: float, material: Material) -> void:
	var box := CSGBox3D.new()
	box.name = "Floor%d" % get_child_count()
	box.size = Vector3(span.size.x, thick, span.size.y)
	box.position = Vector3(span.get_center().x, level - thick * 0.5, span.get_center().y)
	box.use_collision = true
	box.material = material
	box.add_to_group(&"room_floor_pieces")
	add_child(box)


## Anything the scene stood over what is now open (a brazier, a rug) is taken away.
func _clear_decor() -> void:
	var decor := dungeon.get_node_or_null("Decor")
	if decor == null:
		return
	for node in decor.get_children():
		var thing := node as Node3D
		if thing == null:
			continue
		var at := dungeon.to_local(thing.global_position) if thing.is_inside_tree() else thing.position
		var spot := Vector2(at.x, at.z)
		var gone := kind_at(spot, false) != Cell.FLOOR
		## A rug reaches further than where it is.
		for child in thing.get_children():
			var mesh := child as MeshInstance3D
			if mesh != null and mesh.mesh is PlaneMesh:
				var half := (mesh.mesh as PlaneMesh).size * 0.5
				for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
					gone = gone or kind_at(spot + half * corner, false) != Cell.FLOOR
		if thing is MeshInstance3D and (thing as MeshInstance3D).mesh is PlaneMesh:
			var half := ((thing as MeshInstance3D).mesh as PlaneMesh).size * 0.5
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				gone = gone or kind_at(spot + half.rotated(-thing.rotation.y) * corner, false) != Cell.FLOOR
		if gone and rect.grow(1.0).has_point(spot):
			decor.remove_child(thing)
			thing.free()


## Stone down the sides of every open cell to the bottom, and the bottom.
func _line_the_open(material: Material) -> void:
	var stone := StandardMaterial3D.new()
	var tint := Color(0.36, 0.33, 0.31)
	var standard := material as BaseMaterial3D
	if standard != null:
		tint = standard.albedo_color
	stone.albedo_color = tint.darkened(0.35)
	stone.roughness = 0.95
	var depth := WATER_DEPTH if kind == RoomPuzzle.Kind.WATER else PIT_DEPTH
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var slab := BoxMesh.new()
	var high := depth - 0.04
	for index in cells.size():
		if cells[index] == Cell.FLOOR:
			continue
		var box := cell_rect(index)
		var i := index % cols
		var j := index / cols
		for way: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var ni := i + way.x
			var nj := j + way.y
			if ni >= 0 and nj >= 0 and ni < cols and nj < rows and cells[nj * cols + ni] != Cell.FLOOR:
				continue
			var edge := box.get_center() + Vector2(way.x * box.size.x, way.y * box.size.y) * 0.5
			var size := Vector3(0.3 if way.x != 0 else box.size.x + 0.3, high,
					0.3 if way.y != 0 else box.size.y + 0.3)
			var centre := Vector3(edge.x + way.x * 0.15, level - 0.04 - high * 0.5, edge.y + way.y * 0.15)
			slab.size = size
			tool.append_from(slab, 0, Transform3D(Basis(), centre))
	var bottom := BoxMesh.new()
	bottom.size = Vector3(rect.size.x, 1.0, rect.size.y)
	var floor_at := Vector3(rect.get_center().x, level - depth - 0.5, rect.get_center().y)
	tool.append_from(bottom, 0, Transform3D(Basis(), floor_at))
	var lining := MeshInstance3D.new()
	lining.name = "Lining"
	lining.mesh = tool.commit()
	lining.material_override = stone
	add_child(lining)
	var body := StaticBody3D.new()
	body.name = "Bottom"
	body.collision_layer = Combatant.LAYER_WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = bottom.size
	shape.shape = solid
	body.add_child(shape)
	body.position = floor_at
	add_child(body)


func _add_water() -> void:
	var material := Chunk.still_water_material()
	for j in rows:
		var i := 0
		while i < cols:
			if cells[j * cols + i] != Cell.WATER:
				i += 1
				continue
			var end := i
			while end + 1 < cols and cells[j * cols + end + 1] == Cell.WATER:
				end += 1
			var span := cell_rect(j * cols + i).merge(cell_rect(j * cols + end))
			var plane := PlaneMesh.new()
			plane.size = span.size
			var water := MeshInstance3D.new()
			water.name = "Water%d" % get_child_count()
			water.mesh = plane
			water.material_override = material
			water.position = Vector3(span.get_center().x, level - WATER_DOWN, span.get_center().y)
			add_child(water)
			i = end + 1


## A wooden post on the ledge to fire the hookshot into.
func _add_post() -> void:
	var post := StaticBody3D.new()
	post.name = "HookPost"
	post.collision_layer = Combatant.LAYER_WORLD
	post.collision_mask = 0
	post.position = Vector3(post_at.x, level, post_at.y)
	post.set_meta("dress_keep", 1.4)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.45, 0.3, 0.18)
	wood.roughness = 0.9
	var pole := CylinderMesh.new()
	pole.top_radius = POST_RADIUS
	pole.bottom_radius = POST_RADIUS * 1.2
	pole.height = POST_HEIGHT
	pole.radial_segments = 10
	pole.material = wood
	var mesh := MeshInstance3D.new()
	mesh.mesh = pole
	mesh.position.y = POST_HEIGHT * 0.5
	post.add_child(mesh)
	## A ring of brass round its top, where the hook bites.
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.95, 0.72, 0.25)
	brass.metallic = 0.6
	brass.roughness = 0.35
	brass.emission_enabled = true
	brass.emission = Color(0.95, 0.6, 0.2)
	brass.emission_energy_multiplier = 0.4
	for rise: float in [POST_HEIGHT - 0.35, POST_HEIGHT - 0.8]:
		var ring := TorusMesh.new()
		ring.inner_radius = POST_RADIUS * 1.05
		ring.outer_radius = POST_RADIUS * 1.6
		ring.material = brass
		var band := MeshInstance3D.new()
		band.mesh = ring
		band.position.y = rise
		post.add_child(band)
	var shape := CollisionShape3D.new()
	var solid := CylinderShape3D.new()
	solid.radius = POST_RADIUS * 1.6
	solid.height = POST_HEIGHT
	shape.shape = solid
	shape.position.y = POST_HEIGHT * 0.5
	post.add_child(shape)
	add_child(post)


## Streaks of air across the chasm, the way the wind blows.
func _add_wind() -> void:
	var over := Rect2()
	var first := true
	for index in cells.size():
		if cells[index] != Cell.FLOOR:
			over = cell_rect(index) if first else over.merge(cell_rect(index))
			first = false
	var streaks := CPUParticles3D.new()
	streaks.name = "Wind"
	var streak := BoxMesh.new()
	streak.size = Vector3(0.025, 1.1, 0.025)
	var air := StandardMaterial3D.new()
	air.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	air.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	air.albedo_color = Color(0.9, 0.95, 1.0, 0.35)
	streak.material = air
	streaks.mesh = streak
	streaks.particle_flag_align_y = true
	streaks.amount = 70
	streaks.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	streaks.emission_box_extents = Vector3(over.size.x * 0.5, 1.6, over.size.y * 0.5)
	streaks.position = Vector3(over.get_center().x, level + 1.4, over.get_center().y)
	streaks.direction = wind
	streaks.spread = 4.0
	streaks.gravity = Vector3.ZERO
	streaks.initial_velocity_min = WIND_SPEED * 1.3
	streaks.initial_velocity_max = WIND_SPEED * 1.8
	var across := absf(wind.x) * over.size.x + absf(wind.z) * over.size.y
	streaks.lifetime = maxf(0.3, across / (WIND_SPEED * 1.5))
	streaks.local_coords = true
	add_child(streaks)


# --- asking about it ---------------------------------------------------------------------------

func cell_rect(index: int) -> Rect2:
	return Rect2(rect.position + Vector2(index % cols * cell_size.x, index / cols * cell_size.y),
			cell_size)


## The cell a point of the floor plan (the dungeon's space) is in, or -1 off it.
func cell_index(at: Vector2) -> int:
	if not rect.has_point(at):
		return -1
	var i := clampi(int((at.x - rect.position.x) / cell_size.x), 0, cols - 1)
	var j := clampi(int((at.y - rect.position.y) / cell_size.y), 0, rows - 1)
	return j * cols + i


## What is underfoot at `at` (the dungeon's floor plan): FLOOR, PIT or WATER -- on the bridge
## itself it is FLOOR, beside it the pit. With `exact` off, the whole of a bridge's cell is
## open (the bridge is not somewhere to put anybody back).
func kind_at(at: Vector2, exact: bool = true) -> int:
	var index := cell_index(at)
	if index < 0 or cells.is_empty():
		return Cell.FLOOR
	var here := cells[index]
	if here != Cell.BRIDGE:
		return here
	if not exact:
		return Cell.PIT
	var centre := cell_rect(index).get_center()
	var off := absf(at.y - centre.y) if bridge_along_x else absf(at.x - centre.x)
	return Cell.FLOOR if off <= BRIDGE_WIDTH * 0.5 + 0.15 else Cell.PIT


## Whether the wind blows at `at` (the dungeon's space): over the chasm, or on the bridge.
func windy_at(at: Vector3) -> bool:
	if wind == Vector3.ZERO or at.y < level - 1.0 or at.y > level + WIND_HIGH:
		return false
	var index := cell_index(Vector2(at.x, at.z))
	return index >= 0 and cells[index] != Cell.FLOOR


## Whether `at` (the floor plan) is well clear of every open cell: somewhere to put a body back.
func clear_at(at: Vector2) -> bool:
	for dz in [-1.0, 0.0, 1.0]:
		for dx in [-1.0, 0.0, 1.0]:
			if kind_at(at + Vector2(dx, dz) * 0.75, false) != Cell.FLOOR:
				return false
	return true


func _pillars() -> Array[Vector2]:
	var found: Array[Vector2] = []
	var geometry := dungeon.get_node_or_null("Geometry") as Node3D
	if geometry == null:
		return found
	for node in geometry.get_children():
		if node is CSGCylinder3D:
			var at: Vector3 = geometry.transform * (node as Node3D).position
			found.append(Vector2(at.x, at.z))
	return found


func _neighbours(index: int) -> Array[int]:
	var out: Array[int] = []
	var i := index % cols
	var j := index / cols
	if i > 0:
		out.append(index - 1)
	if i < cols - 1:
		out.append(index + 1)
	if j > 0:
		out.append(index - cols)
	if j < rows - 1:
		out.append(index + cols)
	return out


## Against a wall of the room (a path there would only hug it).
func _on_edge(index: int) -> bool:
	var i := index % cols
	var j := index / cols
	return i == 0 or j == 0 or i == cols - 1 or j == rows - 1


func _touches(index: int, marks: PackedByteArray) -> bool:
	for beside in _neighbours(index):
		if marks[beside] != 0:
			return true
	return false


func _flood(from: int, marks: PackedByteArray) -> PackedByteArray:
	var reached := PackedByteArray()
	reached.resize(marks.size())
	reached[from] = 1
	var queue: Array[int] = [from]
	while not queue.is_empty():
		var here: int = queue.pop_back()
		for beside in _neighbours(here):
			if marks[beside] != 0 and reached[beside] == 0:
				reached[beside] = 1
				queue.append(beside)
	return reached


static func _apart(one: Rect2, two: Rect2) -> float:
	var dx := maxf(0.0, maxf(one.position.x - two.end.x, two.position.x - one.end.x))
	var dz := maxf(0.0, maxf(one.position.y - two.end.y, two.position.y - one.end.y))
	return Vector2(dx, dz).length()
