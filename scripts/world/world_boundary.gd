class_name WorldBoundary
extends Node3D

## The edge of the world: a high cliff all the way round it, with a lip of rock hanging over, and
## the open sea wherever the beach faces out.
##
## The cliff stands just outside the map, wandering a little, on a strip of ground that carries
## each edge chunk's own ground out to its foot. Its top follows the ground below it -- a highland's
## cliff stands higher than a plain's -- and runs back as a plateau to an outer face down to the
## sea, which goes on to the horizon in every direction.
##
## Behind all of it are invisible walls, the only thing at the sea's edge.

## How tall the walls stand: well over the summit, so even the dragon's knockback off the top
## of the mountain cannot throw anyone over them.
const HEIGHT := 120.0
## Where they start, below the sea bed, so there is no gap underneath at any edge chunk.
const FLOOR := -10.0
const THICKNESS := 4.0

## The cliff's height over the ground at its foot, and how much its top rises and falls.
const CLIFF := 15.0
const CLIFF_VARY := 1.3
## How far outside the map its face stands, in metres, at least and at most. Never far enough in
## for anyone to be off the map by much.
const FACE := Vector2(0.4, 2.2)
## Its lip: how far it hangs out over the face, how deep it is, and the rise of its crown.
const LIP_OUT := 1.1
const LIP_DEEP := 0.9
const LIP_UNDER := 1.0
const LIP_RISE := 0.5
const LIP_BACK := 1.6
## How far back the plateau on top runs, and where its outer face ends.
const PLATEAU := 36.0
const ROOT := -9.0
## Metres between samples along the edge, and samples to a mesh.
const STEP := 2.0
const PIECE := 32
## The sea's bed past the map: how far out it slopes away, and down to what.
const BED_REACH := 32.0
## How far the sea goes: past the cameras' far plane.
const HORIZON := 4200.0
## The render layer the open sea is drawn on.
const SEA_LAYER := 1 << 9

var _layout: Array = []
var _terrains: Array[TerrainData] = []
var _noise := FastNoiseLite.new()


func build(layout: Array = [], terrains: Array[TerrainData] = [], shape_seed: int = 0) -> void:
	name = "WorldBoundary"
	_layout = layout
	_terrains = terrains
	_noise.seed = shape_seed + 7717
	_noise.frequency = 0.035
	_build_walls()
	if layout.is_empty():
		return
	for run: Array in _runs():
		_build_cliff(run)
	_build_sea()


## The top of the walls, in world metres.
static func top() -> float:
	return FLOOR + HEIGHT


# --- the edge --------------------------------------------------------------------------------

## The map's edge is walked anticlockwise seen from above, so what is outside is on the same hand
## all the way: north (x falling), west, south, east. One number, 0 to 4 spans, is a place on it.

static func span() -> float:
	return WorldGenerator.GRID * WorldGenerator.CHUNK_SIZE


## [the point on the edge, the way out of the map there].
static func edge_at(s: float) -> Array:
	var whole := span()
	s = fposmod(s, whole * 4.0)
	var t := fmod(s, whole)
	match int(s / whole):
		0: return [Vector2(whole - t, 0.0), Vector2(0.0, -1.0)]
		1: return [Vector2(0.0, t), Vector2(-1.0, 0.0)]
		2: return [Vector2(t, whole), Vector2(0.0, 1.0)]
	return [Vector2(whole, whole - t), Vector2(1.0, 0.0)]


## The chunk along a stretch of the edge, one of the sixteen.
static func edge_cell(stretch: int) -> int:
	var at := edge_at((posmod(stretch, WorldGenerator.GRID * 4) + 0.5) * WorldGenerator.CHUNK_SIZE)
	var inside: Vector2 = at[0] - at[1]
	return floori(inside.y / WorldGenerator.CHUNK_SIZE) * WorldGenerator.GRID \
			+ floori(inside.x / WorldGenerator.CHUNK_SIZE)


## Whether a stretch of the edge is open sea.
func _is_sea(stretch: int) -> bool:
	return not _layout.is_empty() and _layout[edge_cell(stretch)] == &"beach"


## The stretches of cliff, each [from, to] along the edge, the whole way round being one.
func _runs() -> Array:
	var count := WorldGenerator.GRID * 4
	var start := -1
	for stretch in count:
		if _is_sea(stretch - 1) and not _is_sea(stretch):
			start = stretch
			break
	if start < 0:
		return [] if _is_sea(0) else [[0, count]]
	var runs: Array = []
	var from := -1
	for i in count + 1:
		var land := i < count and not _is_sea(start + i)
		if land and from < 0:
			from = start + i
		elif not land and from >= 0:
			runs.append([from, start + i])
			from = -1
	return runs


## The ground's height at a place on the edge, in metres.
func _ground_at(s: float) -> float:
	var at := edge_at(s)
	var inside: Vector2 = at[0] - at[1] * 0.05
	inside = inside.clamp(Vector2.ONE * 0.05, Vector2.ONE * (span() - 0.05))
	var cell := Vector2i((inside / WorldGenerator.CHUNK_SIZE).floor())
	var terrain := _terrains[cell.y * WorldGenerator.GRID + cell.x]
	var local := (inside - Vector2(cell) * WorldGenerator.CHUNK_SIZE) / ChunkMesher.TILE_SIZE
	return terrain.surface_at(local.x, local.y) * ChunkMesher.STEP_HEIGHT


## The [ground, rock] colours at a place on the edge, one chunk's running into the next's.
func _colors_at(s: float) -> Array:
	var size := WorldGenerator.CHUNK_SIZE
	var stretch := floori(s / size)
	var t := s / size - stretch
	var mine := _palette(stretch)
	var near := stretch + (1 if t > 0.5 else -1)
	if _is_sea(near):
		return mine
	var theirs := _palette(near)
	var share := 0.5 * (1.0 - smoothstep(0.0, 14.0 / size, minf(t, 1.0 - t)))
	return [(mine[0] as Color).lerp(theirs[0], share), (mine[1] as Color).lerp(theirs[1], share)]


func _palette(stretch: int) -> Array:
	var biome := BiomeLibrary.get_biome(_layout[edge_cell(stretch)])
	var ground := Season.ground_color(biome.id, biome.ground_color)
	var rock := Season.cliff_color(biome.id, biome.cliff_color)
	ground.a = 0.0
	rock.a = 0.0
	return [ground, rock]


# --- the cliff -------------------------------------------------------------------------------

func _build_cliff(run: Array) -> void:
	var size := WorldGenerator.CHUNK_SIZE
	var whole := span()
	var round_map: bool = run[1] - run[0] >= WorldGenerator.GRID * 4
	var first: float = run[0] * size
	var last: float = run[1] * size
	var count := roundi((last - first) / STEP)
	## The chunks' ground levels, smoothed along the edge: what the top follows.
	var tops := PackedFloat32Array()
	for i in count + 1:
		var s := first + i * STEP
		var total := 0.0
		for k in range(-8, 9):
			var there := clampf(s + k * 4.0, first + 0.5, last - 0.5) if not round_map else s + k * 4.0
			total += _base_of(floori(there / size))
		tops.append(total / 17.0)
	## Each point: {"at" on the cliff's line, "foot", "top", "edge" of the map, "back" of the
	## plateau, "colors"}. The line turns a corner through points of its own.
	var points: Array[Dictionary] = []
	for i in count + 1:
		var s := first + i * STEP
		var at := edge_at(minf(s, last - 0.001) if i == count else s + 0.001)
		var out: Vector2 = at[1]
		var edge: Vector2 = edge_at(s)[0]
		var away := lerpf(FACE.x, FACE.y, clampf(_noise.get_noise_2d(edge.x, edge.y) * 1.3 + 0.5, 0.0, 1.0))
		var top := tops[i] + CLIFF + _noise.get_noise_2d(edge.x * 1.7 + 900.0, edge.y * 1.7) * CLIFF_VARY * 2.0
		var foot := _ground_at(minf(s + 0.001, last - 0.001))
		## At a corner of the map both sides stand the same distance out.
		var t := fmod(s, whole)
		var corner := minf(t, whole - t)
		away = lerpf(FACE.y, away, smoothstep(0.0, 10.0, corner))
		var colors := _colors_at(clampf(s, first + 0.01, last - 0.01))
		var is_corner := corner < 0.01
		if is_corner and (i > 0 or round_map):
			## The end of the side just walked, then the corner itself.
			var before: Vector2 = edge_at(s - 0.01)[1]
			points.append({"at": edge + before * away, "foot": foot, "top": top, "edge": edge,
					"back": edge + before * PLATEAU, "colors": colors})
			if i < count or round_map:
				points.append({"at": edge + (before + out).sign() * away, "foot": foot, "top": top,
						"edge": edge, "back": edge + (before + out).sign() * PLATEAU, "colors": colors})
		if not (is_corner and i == count):
			points.append({"at": edge + out * away, "foot": foot, "top": top, "edge": edge,
					"back": edge + out * PLATEAU, "colors": colors})
	if not round_map:
		points = _end(points, true) + points + _end(points, false)
	_mesh_cliff(points)


func _base_of(stretch: int) -> float:
	var terrain := _terrains[edge_cell(stretch)]
	return terrain.base_level * ChunkMesher.STEP_HEIGHT


## Where a run stops at the sea: the cliff turns and follows the plateau's end out, bulging over
## the water, down to the sea bed.
func _end(points: Array[Dictionary], starts: bool) -> Array[Dictionary]:
	var tip: Dictionary = points[0] if starts else points[-1]
	var from: Vector2 = tip["at"]
	var to: Vector2 = tip["back"]
	var along: Vector2 = (points[0]["at"] - points[1]["at"] if starts
			else points[-1]["at"] - points[-2]["at"])
	along = along.normalized()
	var out := (to - from).normalized()
	## Straight along the map's edge, whichever way the line happened to be wandering.
	along = (along - out * along.dot(out)).normalized()
	var made: Array[Dictionary] = []
	var steps := 14
	for i in range(1, steps + 1):
		var t := float(i) / steps
		var bulge := sin(t * PI) * 5.0 + _noise.get_noise_2d(from.x + t * 90.0, from.y) * 4.0 * sin(t * PI)
		var at := from.lerp(to, t) + along * bulge
		var colors: Array = tip["colors"]
		made.append({"at": at, "foot": ROOT, "top": tip["top"], "edge": null,
				"back": to, "colors": colors})
	if starts:
		made.reverse()
	return made


func _mesh_cliff(points: Array[Dictionary]) -> void:
	var line := PackedVector2Array()
	for point in points:
		line.append(point["at"])
	var ways := PackedVector2Array()
	for i in line.size():
		var way := line[mini(i + 1, line.size() - 1)] - line[maxi(i - 1, 0)]
		## The way out of the map: the map is on the other hand all the way round.
		ways.append(Vector2(way.y, -way.x).normalized() * -1.0)
	## How far along the cliff each point is, so the rock's pattern runs on unbroken.
	var gone := 0.0
	for i in points.size():
		if i > 0:
			gone += line[i].distance_to(line[i - 1])
		points[i]["along"] = gone
	var start := 0
	while start < points.size() - 1:
		var finish := mini(start + PIECE, points.size() - 1)
		_piece(points, line, ways, start, finish)
		start = finish


func _piece(points: Array[Dictionary], line: PackedVector2Array, ways: PackedVector2Array,
		start: int, finish: int) -> void:
	var ground: Array = []
	var walls: Array = []
	var solid := PackedVector3Array()
	for i in range(start, finish):
		var a := points[i]
		var b := points[i + 1]
		var facing := b["at"] - a["at"] as Vector2
		if facing.length() < 0.001:
			continue
		var out := (ways[i] + ways[i + 1]).normalized()
		var out3 := Vector3(out.x, 0.0, out.y)
		var green: Color = (a["colors"][0] as Color).lerp(b["colors"][0], 0.5)
		var rock: Color = (a["colors"][1] as Color).lerp(b["colors"][1], 0.5)
		var lip_rock := rock * 0.94
		lip_rock.a = 0.0
		var ring: Array = []
		for k in 2:
			var p := points[i + k]
			var at := line[i + k]
			var way := ways[i + k]
			var top: float = p["top"]
			## The lip hangs further out here than there.
			var hang := LIP_OUT * (1.0 + 0.35 * sin(at.x * 0.17 + at.y * 0.23) + 0.12 * sin((at.x - at.y) * 0.5))
			var front := at - way * hang
			ring.append({
				"foot": Vector3(at.x, p["foot"], at.y),
				"under": Vector3(at.x, top - LIP_DEEP - LIP_UNDER, at.y),
				"low": Vector3(front.x, top - LIP_DEEP, front.y),
				"brim": Vector3(front.x, top, front.y),
				"crown": Vector3(at.x, top + LIP_RISE, at.y),
				"behind": Vector3(at.x + way.x * LIP_BACK, top, at.y + way.y * LIP_BACK),
				"back": Vector3((p["back"] as Vector2).x, top, (p["back"] as Vector2).y),
				"front2": front, "at2": at, "top": top,
			})
		var m: Dictionary = ring[0]
		var n: Dictionary = ring[1]
		## The ground out to its foot.
		if a["edge"] != null and b["edge"] != null:
			var ea := Vector3(a["edge"].x, a["foot"], a["edge"].y)
			var eb := Vector3(b["edge"].x, b["foot"], b["edge"].y)
			if ea.distance_to(eb) > 0.001:
				ground.append([ea, eb, n["foot"], green, rock, false])
				solid.append_array([ea, eb, n["foot"]])
			ground.append([ea, n["foot"], m["foot"], green, rock, false])
			solid.append_array([ea, n["foot"], m["foot"]])
		## Its face, the lip's underside, its edge, its crown, and the plateau behind.
		walls.append([m["at2"], n["at2"], m["under"].y, n["under"].y, m["foot"].y, n["foot"].y, -out3, rock, rock, a["along"]])
		_strip(ground, m["under"], n["under"], n["low"], m["low"], lip_rock * Color(0.7, 0.7, 0.7, 0.0), rock,
				Vector3.DOWN - out3 * 0.4)
		walls.append([m["front2"], n["front2"], m["brim"].y, n["brim"].y, m["low"].y, n["low"].y, -out3, lip_rock, green, a["along"]])
		_strip(ground, m["brim"], n["brim"], n["crown"], m["crown"], lip_rock, rock, Vector3.UP)
		_strip(ground, m["crown"], n["crown"], n["behind"], m["behind"], green, rock, Vector3.UP)
		_strip(ground, m["behind"], n["behind"], n["back"], m["back"], green, rock, Vector3.UP)
		solid.append_array([m["foot"], n["foot"], n["under"], m["foot"], n["under"], m["under"],
				m["under"], n["under"], n["low"], m["under"], n["low"], m["low"],
				m["low"], n["low"], n["brim"], m["low"], n["brim"], m["brim"]])
		## The outer face, down to the sea.
		var back_a: Vector2 = a["back"]
		var back_b: Vector2 = b["back"]
		if back_a.distance_to(back_b) > 0.01:
			walls.append([back_a, back_b, m["top"], n["top"], ROOT, ROOT, out3, rock, green, a["along"]])
	var instance := MeshInstance3D.new()
	instance.name = "Cliff_%d" % get_child_count()
	instance.mesh = ChunkMesher._commit(ground, walls)
	instance.material_override = ChunkMesher.make_material()
	add_child(instance)
	var body := StaticBody3D.new()
	body.name = "CliffBody_%d" % get_child_count()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(solid)
	shape.backface_collision = true
	var holder := CollisionShape3D.new()
	holder.shape = shape
	body.add_child(holder)
	add_child(body)


static func _strip(ground: Array, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color,
		other: Color, facing: Vector3) -> void:
	if (b - a).cross(c - a).length_squared() > 0.0001:
		ground.append([a, b, c, color, other, false, facing])
	if (c - a).cross(d - a).length_squared() > 0.0001:
		ground.append([a, c, d, color, other, false, facing])


# --- the sea ---------------------------------------------------------------------------------

## The sea from the map's edge to the horizon: sheets like the beach's own beside it, so the swell
## joins up, and flat ones further out. Not under the map itself, where pits would show it.
func _build_sea() -> void:
	var size := WorldGenerator.CHUNK_SIZE
	var grid := WorldGenerator.GRID
	var open := Chunk.sea_material()
	_deepen(open, _flat_depth())
	for z in range(-1, grid + 1):
		for x in range(-1, grid + 1):
			if x >= 0 and z >= 0 and x < grid and z < grid:
				continue
			var beside := _beach_beside(x, z)
			var material := open
			if beside >= 0:
				material = Chunk.sea_material()
				_deepen(material, _depth_beside(x, z, beside))
				material.set_shader_parameter("depth_origin", Vector2(x, z) * size)
				material.set_shader_parameter("depth_map_size", size)
			_sheet(Rect2(Vector2(x, z) * size, Vector2(size, size)), material, 31)
	var near := Rect2(-size, -size, size * (grid + 2), size * (grid + 2))
	var flat := Chunk.sea_material()
	_deepen(flat, _flat_depth())
	## The swell would lift only these corners: they lie level, as it is on average.
	flat.set_shader_parameter("displacement_amount", 0.0)
	var far := near.grow(HORIZON)
	_sheet(Rect2(far.position, Vector2(far.size.x, HORIZON)), flat, 0)
	_sheet(Rect2(Vector2(far.position.x, near.end.y), Vector2(far.size.x, HORIZON)), flat, 0)
	_sheet(Rect2(Vector2(far.position.x, near.position.y), Vector2(HORIZON, near.size.y)), flat, 0)
	_sheet(Rect2(Vector2(near.end.x, near.position.y), Vector2(HORIZON, near.size.y)), flat, 0)
	for stretch in grid * 4:
		if _is_sea(stretch):
			_build_bed(stretch)


func _sheet(rect: Rect2, material: ShaderMaterial, cuts: int) -> void:
	var plane := PlaneMesh.new()
	plane.size = rect.size
	plane.subdivide_width = cuts
	plane.subdivide_depth = cuts
	plane.material = material
	var sheet := MeshInstance3D.new()
	sheet.name = "Sea_%d" % get_child_count()
	sheet.mesh = plane
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	## On a layer of its own: it reaches the horizon, which is past where the dungeons are kept,
	## and a camera down in one leaves it out (PlayerCamera._update_underground).
	sheet.layers = SEA_LAYER
	var middle := rect.get_center()
	sheet.position = Vector3(middle.x, WorldGenerator.SEA_SURFACE, middle.y)
	add_child(sheet)


func _deepen(material: ShaderMaterial, map: ImageTexture) -> void:
	material.set_shader_parameter("use_depth_map", true)
	material.set_shader_parameter("depth_map", map)


static func _flat_depth() -> ImageTexture:
	var image := Image.create(2, 2, false, Image.FORMAT_R8)
	image.fill(Color.WHITE)
	return ImageTexture.create_from_image(image)


## The side (Chunk side order) of the cell at (x, z), off the map, that a beach lies on; -1 for none.
func _beach_beside(x: int, z: int) -> int:
	var grid := WorldGenerator.GRID
	for side in 4:
		var nx := x + ChunkMesher.NEIGHBOUR_DX[side]
		var nz := z + ChunkMesher.NEIGHBOUR_DZ[side]
		if nx >= 0 and nz >= 0 and nx < grid and nz < grid and _layout[nz * grid + nx] == &"beach":
			return side
	return -1


## How deep the sea is beside a beach (see Chunk._with_depth): as deep at the border as the beach
## is there, deepening away from it.
func _depth_beside(x: int, z: int, side: int) -> ImageTexture:
	var grid := WorldGenerator.GRID
	var tiles := WorldGenerator.CHUNK_TILES
	var beach := _terrains[(z + ChunkMesher.NEIGHBOUR_DZ[side]) * grid + x + ChunkMesher.NEIGHBOUR_DX[side]]
	var image := Image.create(tiles, tiles, false, Image.FORMAT_R8)
	for pz in tiles:
		for px in tiles:
			## The beach's tile across the border, and how far from the border this one is.
			var at := Vector2i(px, pz)
			var away := 0
			match side:
				0:
					at.x = 0
					away = tiles - 1 - px
				1:
					at.y = 0
					away = tiles - 1 - pz
				2:
					at.x = tiles - 1
					away = px
				3:
					at.y = tiles - 1
					away = pz
			var value := Chunk.depth_value(beach, at.x, at.y)
			image.set_pixel(px, pz, Color(lerpf(value, 1.0, smoothstep(0.0, 10.0, away + 1.0)), 0.0, 0.0))
	return ImageTexture.create_from_image(image)


## The sea bed, carried on out from a beach's edge and down out of sight.
func _build_bed(stretch: int) -> void:
	var ground: Array = []
	var walls: Array = []
	var first := stretch * WorldGenerator.CHUNK_SIZE
	var biome := BiomeLibrary.get_biome(&"beach")
	var sand := Season.ground_color(biome.id, biome.low_color)
	sand.a = 0.0
	var rock := Season.cliff_color(biome.id, biome.cliff_color)
	rock.a = 0.0
	var steps := roundi(WorldGenerator.CHUNK_SIZE)
	for i in steps:
		var ends: Array = []
		var tops: Array[float] = []
		for k in 2:
			var s := first + clampf(i + k, 0.01, WorldGenerator.CHUNK_SIZE - 0.01)
			var at := edge_at(s)
			var p: Vector2 = at[0]
			var far: Vector2 = p + at[1] * BED_REACH
			var y := _ground_at(s)
			tops.append(y)
			ends.append([Vector3(p.x, minf(y, WorldGenerator.SEA_SURFACE - 1.0), p.y), Vector3(far.x, ROOT, far.y)])
		_strip(ground, ends[0][0], ends[1][0], ends[1][1], ends[0][1], sand, rock, Vector3.UP)
		## Ground standing out of the water at the edge -- a higher chunk's, spilling over -- ends in
		## a cliff into the sea, level with it.
		var top := maxf(tops[0], tops[1])
		if top > WorldGenerator.SEA_SURFACE:
			var out: Vector2 = edge_at(first + i + 0.5)[1]
			var beside := _palette(stretch if top < 2.5 * ChunkMesher.STEP_HEIGHT else _land_near(stretch, i))
			walls.append([Vector2(ends[0][0].x, ends[0][0].z), Vector2(ends[1][0].x, ends[1][0].z),
					tops[0], tops[1], ROOT, ROOT, Vector3(out.x, 0.0, out.y), beside[1], beside[0], float(i)])
	var instance := MeshInstance3D.new()
	instance.name = "Bed_%d" % stretch
	instance.mesh = ChunkMesher._commit(ground, walls)
	instance.material_override = ChunkMesher.make_material()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


## The stretch beside a beach's that is nearest to a place along it.
static func _land_near(stretch: int, along: int) -> int:
	return stretch + (1 if along > WorldGenerator.CHUNK_SIZE * 0.5 else -1)


# --- the walls -------------------------------------------------------------------------------

## Invisible slabs, one to each edge chunk: at the edge itself where it is open sea, and behind the
## cliff's face elsewhere. Each overlaps the next, so there is no seam to slip through.
func _build_walls() -> void:
	var body := StaticBody3D.new()
	body.name = "Walls"
	add_child(body)
	for stretch in WorldGenerator.GRID * 4:
		var at := edge_at((stretch + 0.5) * WorldGenerator.CHUNK_SIZE)
		var out: Vector2 = at[1]
		var away := 0.0 if _layout.is_empty() or _is_sea(stretch) else FACE.y + 0.2
		var middle: Vector2 = at[0] + out * (away + THICKNESS * 0.5)
		var long := WorldGenerator.CHUNK_SIZE + THICKNESS * 2.0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(THICKNESS if out.x != 0.0 else long, HEIGHT, THICKNESS if out.y != 0.0 else long)
		shape.shape = box
		shape.position = Vector3(middle.x, FLOOR + HEIGHT * 0.5, middle.y)
		body.add_child(shape)
