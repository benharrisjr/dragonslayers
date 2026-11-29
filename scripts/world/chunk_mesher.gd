class_name ChunkMesher
extends RefCounted

## Turns a chunk's integer heightmap into one vertex-coloured mesh plus its collider.
##
## Terrain is deliberately stepped rather than smooth. Links-Awakening-style ground reads as a
## few crisp plateaus with vertical cliffs between them, and that shape is also what makes the
## knockback mechanic legible: you can see exactly where the edge is before something shoves
## you over it. Cliff faces are real geometry in the collider, not decoration, for the same reason.
## The plateaus are joined by ramps and shores -- tiles whose corners sit at different heights --
## because a player without the feather cannot hop even one step.

## One tile is 2 m, so a 64x64 chunk is 128 m across and a 4x4 map is 512 m.
const TILE_SIZE := 2.0
## One step is a comfortable hop (jump apex is ~2.3 m) but two stacked steps are not, which is
## what gives the plateaus their shape without needing explicit level design.
const STEP_HEIGHT := 1.5
## Sentinel height meaning "no floor here" -- the pits players fall into.
const HOLE := -999

## How far a pit's walls drop before the void cap closes it off. Deep enough that the bottom is
## never in frame from a normal camera angle, so a pit reads as bottomless.
const VOID_DEPTH := -8

## The colour of the river's bed.
const RIVER_BED := Color(0.33, 0.3, 0.26)

## Side order used by both the mesher and the chunk's placement checks: +x, +z, -x, -z.
const NEIGHBOUR_DX: Array[int] = [1, 0, -1, 0]
const NEIGHBOUR_DZ: Array[int] = [0, 1, 0, -1]


static func height_to_world(level: int) -> float:
	return float(level) * STEP_HEIGHT


## Builds the terrain surface from a chunk's baked TerrainData.
##
## Smoothed: flat ground beside any change in it is drawn from TerrainData's smoothed outline --
## lattice cells cut into flat pieces, a cliff face along every line the outline runs -- so cliffs
## come out in curves rather than tile steps. Ramps, shores, the river and the rest are drawn as
## they stand, with walls along every half of a tile's edge that drops. Tiles in the middle of a
## flat stretch stay one quad, which keeps the mesh and its collider small.
##
## Each vertex carries what terrain.gdshader needs to texture it:
##  - COLOR: its own colour, alpha marking ground that keeps tracks (1 snow, 0.5 sand).
##  - CUSTOM0: the colour on the other side of the nearest edge -- on a wall, the ground above
##    it (for the grass hanging over the lip); on the ground, the biome's rock (for the rim).
##  - UV: on a wall, metres along it and height above its foot; on the ground, 1 where the
##    vertex is on a cliff's lip (x) or at a cliff's foot (y), 0 a quadrant away.
##  - UV2: on a wall, depth below its lip and y = 1; on the ground, x = 1 on a ramp.
##
## `ledges`, if given, is filled with the cliff tops that carry a ledge, for build_ledges and
## ledge_shape: [from, to (chunk-local x, z), height, inward (towards the high side)].
static func build(terrain: TerrainData, biome: BiomeData, rng: RandomNumberGenerator,
		ledges: Array = []) -> ArrayMesh:
	return commit(gather(terrain, biome, rng, ledges), terrain.paint)


## The mesh that gather() listed, once anything that cuts into it (cut_arch) has.
static func commit(parts: Array, paint: GroundPaint = null) -> ArrayMesh:
	return mesh_from(commit_arrays(parts, paint))


## The mesh's arrays alone: all of the working out, and nothing that has to be done on the main
## thread, so every chunk's can be worked out at once (GameWorld.build).
static func commit_arrays(parts: Array, paint: GroundPaint = null) -> Array:
	return _commit_arrays(parts[0], parts[1], paint)


## The mesh of `arrays`, or null if there are none (an *_arrays function with nothing to build).
static func mesh_or_null(arrays: Array) -> ArrayMesh:
	return null if arrays.is_empty() else mesh_from(arrays)


static func mesh_from(arrays: Array) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {},
			Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return mesh


## How many straight pieces a doorway's arch is cut in, at even angles round it. Whatever is
## built to fit the hole (DungeonEntrance.arch_outline) has to turn at the same points.
const ARCH_STEPS := 14


## Cuts an arched doorway through the cliff face in `walls` (gather()'s second list): straight
## sides `straight` high and `half_width` either side of `at` (chunk-local x, z, on the foot of
## the wall), under a half-circle. `outward` is the way the face looks. Only a plain, level
## stretch of cliff tall enough to hold it is cut; returns whether the whole width was.
static func cut_arch(walls: Array, at: Vector2, outward: Vector3, half_width: float,
		straight: float) -> bool:
	var lateral := Vector2(-outward.z, outward.x)
	var out := Vector2(outward.x, outward.z)
	var found: Array[int] = []
	var covered := 0.0
	for index in walls.size():
		var wall: Array = walls[index]
		if wall.size() > 10 or (wall[6] as Vector3).distance_squared_to(outward) > 0.01:
			continue
		var a: Vector2 = wall[0]
		var b: Vector2 = wall[1]
		if absf((a - at).dot(out)) > 0.01 or absf((b - at).dot(out)) > 0.01:
			continue
		var low := minf((a - at).dot(lateral), (b - at).dot(lateral))
		var high := maxf((a - at).dot(lateral), (b - at).dot(lateral))
		if low >= half_width - 0.001 or high <= -half_width + 0.001:
			continue
		## It has to stand level, top and foot, and clear the arch with rock to spare.
		if absf(wall[2] - wall[3]) > 0.01 or absf(wall[4] - wall[5]) > 0.01 \
				or wall[2] - wall[4] < straight + half_width + 0.3:
			return false
		found.append(index)
		covered += minf(high, half_width) - maxf(low, -half_width)
	if covered < half_width * 2.0 - 0.01:
		return false
	for index in found:
		var wall: Array = walls[index].duplicate()
		var a: Vector2 = wall[0]
		var b: Vector2 = wall[1]
		var from := (a - at).dot(lateral)
		var to := (b - at).dot(lateral)
		var way := 1.0 if to > from else -1.0
		var top: float = wall[2]
		var foot: float = wall[4]
		var stops: Array[float] = [from, to]
		for step in ARCH_STEPS + 1:
			var stop := half_width * cos(PI * step / ARCH_STEPS)
			if stop > minf(from, to) + 0.001 and stop < maxf(from, to) - 0.001:
				stops.append(stop)
		stops.sort()
		## The face in strips from the arch (or the foot, beside it) up to the top. Each point
		## is how far along the wall from its start, and how high.
		var triangles: Array = []
		for step in stops.size() - 1:
			var t0 := stops[step]
			var t1 := stops[step + 1]
			var under := absf((t0 + t1) * 0.5) < half_width
			var y0 := foot
			var y1 := foot
			if under:
				y0 += straight + sqrt(maxf(half_width * half_width - t0 * t0, 0.0))
				y1 += straight + sqrt(maxf(half_width * half_width - t1 * t1, 0.0))
			var s0 := (t0 - from) * way
			var s1 := (t1 - from) * way
			triangles.append([Vector2(s0, y0), Vector2(s1, y1), Vector2(s1, top)])
			triangles.append([Vector2(s0, y0), Vector2(s1, top), Vector2(s0, top)])
		if wall.size() < 10:
			wall.append(a.dot((b - a).normalized()))
		wall.append(triangles)
		walls[index] = wall
	return true


## Takes the ground of one tile out of `ground` (gather()'s first list), leaving a square hole
## for something to be sunk into: the town well's shaft. Returns whether there was any.
static func cut_tile(ground: Array, tile: Vector2i) -> bool:
	var low := Vector2(tile) * TILE_SIZE
	var kept: Array = []
	for triangle: Array in ground:
		var middle := ((triangle[0] as Vector3) + (triangle[1] as Vector3) + (triangle[2] as Vector3)) / 3.0
		if middle.x > low.x and middle.x < low.x + TILE_SIZE and middle.z > low.y \
				and middle.z < low.y + TILE_SIZE:
			continue
		kept.append(triangle)
	var cut := kept.size() < ground.size()
	ground.assign(kept)
	return cut


## Everything build() draws, as lists still open to change: [ground triangles, wall quads].
static func gather(terrain: TerrainData, biome: BiomeData, rng: RandomNumberGenerator,
		ledges: Array = []) -> Array:
	var size := terrain.size
	var snowy := Season.snows_on(biome.id)
	var cliff := Season.cliff_color(biome.id, biome.cliff_color)
	cliff.a = 0.0
	var ground: Array = []
	var walls: Array = []
	## The biome's two ground colours, looked up once rather than per tile.
	var palette := {"ground": Season.ground_color(biome.id, biome.ground_color),
		"low": Season.ground_color(biome.id, biome.low_color), "base": terrain.base_level}

	for z in size:
		for x in size:
			var level := terrain.level(x, z)
			if level == HOLE:
				continue
			var index := z * size + x
			if _plain(terrain, x, z):
				## Flat ground with the same flat ground all round: one quad, no walls, and no
				## random number but the tile's own (the old mesher drew none for its sides).
				## The random number is still drawn, as it always was, since the rest of the chunk is
				## placed from the same generator -- but no longer used: shading each tile on its
				## own showed the grid up across every field. The shader's noise does that now.
				rng.randf_range(-0.06, 0.06)
				var plain_shade := 1.0
				var plain := (palette["ground"] if level >= terrain.base_level else palette["low"]) as Color
				plain *= plain_shade
				if terrain.deep[index] == 1:
					plain = plain.darkened(0.16 * maxf(terrain.base_level - level, 0.0))
				plain.a = 1.0 if snowy else (0.5 if Season.sandy(biome.id)
						and level >= terrain.base_level and terrain.deep[index] != 1 else 0.0)
				var y := level * STEP_HEIGHT
				var x0 := x * TILE_SIZE
				var z0 := z * TILE_SIZE
				var p0 := Vector3(x0, y, z0)
				var p2 := Vector3(x0 + TILE_SIZE, y, z0 + TILE_SIZE)
				## Already wound to face up; nothing of it touches an edge.
				ground.append([p0, Vector3(x0 + TILE_SIZE, y, z0), p2, plain, cliff, false, true])
				ground.append([p0, p2, Vector3(x0, y, z0 + TILE_SIZE), plain, cliff, false, true])
				continue
			## A little per-tile colour jitter stops a large flat plateau reading as a single
			## slab. The random numbers are drawn in exactly the order they always were (one a
			## tile, then one per side the old square walls stood on), since the rest of the
			## chunk is placed from the same generator.
			rng.randf_range(-0.06, 0.06)
			var shade := 1.0
			var side_shade: Array[float] = [1.0, 1.0, 1.0, 1.0]
			## Sides against flat ground at the same level have no wall, then or now.
			var open_side: Array[bool] = [false, false, false, false]
			for side in 4:
				open_side[side] = _level_with(terrain, x, z, side)
				if not open_side[side] and _old_wall_on(terrain, x, z, side):
					rng.randf_range(-0.05, 0.05)
			var wet := terrain.water[index] == 1
			var ramp := terrain.is_slope(x, z) and terrain.slopes[index] != TerrainData.Slope.SMOOTH
			var tile := {"shade": shade, "wet": wet, "ramp": ramp, "deep": terrain.deep[index] == 1,
				"palette": palette}
			var color := _ground_color(terrain, biome, tile, float(level), snowy)

			var smooth := terrain.smooths(x, z)
			if smooth:
				_smoothed(terrain, biome, tile, x, z, snowy, cliff, ground, walls)
			else:
				var c := _corner_points(terrain, x, z)
				ground.append([c[0], c[1], c[2], color, cliff, ramp])
				ground.append([c[0], c[2], c[3], color, cliff, ramp])

			## A wall along each half of the tile's edge that stands above what is beyond it.
			var ends := _corner_points(terrain, x, z)
			var own_sink := terrain.sink_at(x, z)
			for side in 4:
				if open_side[side]:
					continue
				## Between two smoothed tiles the cliff is part of the smoothed outline, drawn above.
				if smooth and terrain.smooths(x + NEIGHBOUR_DX[side], z + NEIGHBOUR_DZ[side]):
					continue
				var left_end: Vector3 = ends[(side + 1) % 4]
				var right_end: Vector3 = ends[(side + 2) % 4]
				for half in 2:
					var levels := terrain.half_edge(x, z, side, half)
					var mine := levels * STEP_HEIGHT - Vector2.ONE * own_sink
					var beyond: Variant = _beyond(terrain, x, z, side, half)
					if beyond == null:
						continue
					var far := beyond as Vector2
					if mine.x <= far.x + 0.01 and mine.y <= far.y + 0.01:
						continue
					var a := Vector2(left_end.x, left_end.z)
					var b := Vector2(right_end.x, right_end.z)
					var middle := (a + b) * 0.5
					var from := a if half == 0 else middle
					var to := middle if half == 0 else b
					var top := _ground_color(terrain, biome, tile, maxf(levels.x, levels.y), snowy)
					var face := cliff * side_shade[side]
					face.a = 0.0
					walls.append([from, to, mine.x, mine.y, minf(mine.x, far.x), minf(mine.y, far.y),
							Vector3(NEIGHBOUR_DX[side], 0.0, NEIGHBOUR_DZ[side]), face, top])

	ledges.append_array(_ledge_segments(terrain, walls))
	return [ground, walls]


## The ground colour of a tile, or of a reshaped corner of it, at `level`.
static func _ground_color(terrain: TerrainData, biome: BiomeData, tile: Dictionary, level: float,
		snowy: bool) -> Color:
	var palette: Dictionary = tile["palette"]
	var color: Color = palette["ground"]
	if level < terrain.base_level:
		color = palette["low"]
	if tile["deep"]:
		## Deep water's bed darkens with each step down, so the drop reads through the water
		## before anyone walks off it.
		color = color.darkened(0.16 * maxf(terrain.base_level - level, 0.0))
	if tile["wet"]:
		## The river bed: dark, wet stone, whatever the season.
		color = RIVER_BED
	color *= float(tile["shade"])
	## Alpha marks ground that keeps tracks for the terrain shader: 1 snow, 0.5 dry sand (see
	## terrain.gdshader and GroundTrails).
	color.a = 0.0
	if not tile["wet"]:
		if snowy:
			color.a = 1.0
		elif Season.sandy(biome.id) and level >= terrain.base_level and not tile["deep"]:
			color.a = 0.5
	return color


## A tile's four corners in chunk-local metres, as TerrainData bakes them.
static func _corner_points(terrain: TerrainData, x: int, z: int) -> Array[Vector3]:
	var x0 := x * TILE_SIZE
	var z0 := z * TILE_SIZE
	## The river's bed, where it runs deeper than its level says.
	var sink := terrain.sink_at(x, z)
	return [Vector3(x0, terrain.corner(x, z, 0) * STEP_HEIGHT - sink, z0),
		Vector3(x0 + TILE_SIZE, terrain.corner(x, z, 1) * STEP_HEIGHT - sink, z0),
		Vector3(x0 + TILE_SIZE, terrain.corner(x, z, 2) * STEP_HEIGHT - sink, z0 + TILE_SIZE),
		Vector3(x0, terrain.corner(x, z, 3) * STEP_HEIGHT - sink, z0 + TILE_SIZE)]


## Whether a tile is plain flat ground in the middle of more of the same: nothing round it
## differs, so it needs no quadrants and has no walls.
static func _plain(terrain: TerrainData, x: int, z: int) -> bool:
	if terrain.rim(x, z) == 0:
		return false
	var size := terrain.size
	var index := z * size + x
	var own := terrain.heights[index]
	if own == HOLE:
		return false
	for at in [index - size - 1, index - size, index - size + 1, index - 1, index, index + 1,
			index + size - 1, index + size, index + size + 1]:
		if terrain.heights[at] != own or terrain.slopes[at] != 0 or terrain.water[at] != 0:
			return false
	return true


## Draws a smoothing tile from TerrainData's smoothed outline: its lattice cells, each cut into
## flat pieces at their levels, with a cliff face along every line a cliff runs in it. A tile the
## outline does not cross is one quad.
static func _smoothed(terrain: TerrainData, biome: BiomeData, tile: Dictionary, x: int, z: int,
		snowy: bool, cliff: Color, ground: Array, walls: Array) -> void:
	var sub := TerrainData.SUB
	var levels := PackedInt32Array()
	var uniform := true
	for j in sub + 1:
		for i in sub + 1:
			var level := terrain.lattice_level_at(x * sub + i, z * sub + j)
			levels.append(level)
			if level != levels[0]:
				uniform = false
	var face := cliff
	face.a = 0.0
	var colors := {}
	var step := TILE_SIZE / sub
	var x0 := x * TILE_SIZE
	var z0 := z * TILE_SIZE
	if uniform:
		_flat_strip(ground, Vector2(x0, z0), Vector2(x0 + TILE_SIZE, z0 + TILE_SIZE), levels[0],
				_ground_color(terrain, biome, tile, float(levels[0]), snowy), cliff)
		return
	for j in sub:
		## Runs of flat cells along the row are drawn as one strip.
		var run_start := -1
		var run_level := 0
		for i in sub + 1:
			var flat := false
			var level := 0
			if i < sub:
				level = levels[j * (sub + 1) + i]
				flat = levels[j * (sub + 1) + i + 1] == level and levels[(j + 1) * (sub + 1) + i] == level \
						and levels[(j + 1) * (sub + 1) + i + 1] == level
			if run_start >= 0 and (not flat or level != run_level):
				if not colors.has(run_level):
					colors[run_level] = _ground_color(terrain, biome, tile, float(run_level), snowy)
				_flat_strip(ground, Vector2(x0 + run_start * step, z0 + j * step),
						Vector2(x0 + i * step, z0 + (j + 1) * step), run_level, colors[run_level], cliff)
				run_start = -1
			if i == sub:
				break
			if flat:
				if run_start < 0:
					run_start = i
					run_level = level
				continue
			var cx := x * sub + i
			var cz := z * sub + j
			var cell := terrain.cell_at(cx, cz)
			var shape := TerrainData.cell_shape(cell[0], cell[1])
			for piece: Array in shape["faces"]:
				var polygon: PackedVector2Array = piece[0]
				var piece_level: int = piece[1]
				if not colors.has(piece_level):
					colors[piece_level] = _ground_color(terrain, biome, tile, float(piece_level), snowy)
				var y := piece_level * STEP_HEIGHT
				var a := Vector3(polygon[0].x * TILE_SIZE, y, polygon[0].y * TILE_SIZE)
				for k in range(1, polygon.size() - 1):
					ground.append([a, Vector3(polygon[k].x * TILE_SIZE, y, polygon[k].y * TILE_SIZE),
							Vector3(polygon[k + 1].x * TILE_SIZE, y, polygon[k + 1].y * TILE_SIZE),
							colors[piece_level], cliff, false])
			for line: Array in shape["cliffs"]:
				var top: int = line[2]
				var below: int = line[3]
				if not colors.has(top):
					colors[top] = _ground_color(terrain, biome, tile, float(top), snowy)
				var out: Vector2 = line[4]
				walls.append([(line[0] as Vector2) * TILE_SIZE, (line[1] as Vector2) * TILE_SIZE,
						top * STEP_HEIGHT, top * STEP_HEIGHT, below * STEP_HEIGHT, below * STEP_HEIGHT,
						Vector3(out.x, 0.0, out.y), face, colors[top]])


## A flat rectangle of ground from `from` to `to` (metres, x and z) at `level`.
static func _flat_strip(ground: Array, from: Vector2, to: Vector2, level: int, color: Color,
		cliff: Color) -> void:
	var y := level * STEP_HEIGHT
	var p0 := Vector3(from.x, y, from.y)
	var p2 := Vector3(to.x, y, to.y)
	ground.append([p0, Vector3(to.x, y, from.y), p2, color, cliff, false])
	ground.append([p0, p2, Vector3(from.x, y, to.y), color, cliff, false])


## The heights beyond half of a tile's edge, at its two ends, in metres -- or null where nothing
## needs a wall (the edge of the map, which the boundary cliffs stand against).
static func _beyond(terrain: TerrainData, x: int, z: int, side: int, half: int) -> Variant:
	var nx := x + NEIGHBOUR_DX[side]
	var nz := z + NEIGHBOUR_DZ[side]
	if not terrain.in_bounds(nx, nz):
		if terrain.side_levels[side] == TerrainData.MAP_EDGE:
			return null
		var beyond := terrain.edge_level(side, TerrainData.lane_of(side, x, z)) * STEP_HEIGHT
		## Where the river crosses into the next chunk, what lies beyond is its bed, a level
		## below that chunk's ground (and deeper still where the river is cut deep there).
		if terrain.water[z * terrain.size + x] == 1:
			beyond -= STEP_HEIGHT + terrain.side_sink[side]
		return Vector2(beyond, beyond)
	if terrain.is_hole(nx, nz):
		## A hole is bottomless: the wall drops far enough that no camera angle reveals the
		## underside of the world.
		return Vector2(VOID_DEPTH, VOID_DEPTH) * STEP_HEIGHT
	## The neighbour walks its edge the other way round, so its other half lies against this
	## one, and its right end against this one's left.
	var theirs := terrain.half_edge(nx, nz, (side + 2) % 4, 1 - half) * STEP_HEIGHT \
			- Vector2.ONE * terrain.sink_at(nx, nz)
	return Vector2(theirs.y, theirs.x)


## Whether a flat tile and its neighbour on `side` are flat dry ground at the same level, in
## which case no corner along their shared edge is reshaped and no wall stands on it.
static func _level_with(terrain: TerrainData, x: int, z: int, side: int) -> bool:
	var nx := x + NEIGHBOUR_DX[side]
	var nz := z + NEIGHBOUR_DZ[side]
	if not terrain.in_bounds(nx, nz):
		return false
	var mine := z * terrain.size + x
	var theirs := nz * terrain.size + nx
	return terrain.heights[mine] == terrain.heights[theirs] and terrain.heights[mine] != HOLE \
			and terrain.slopes[mine] == 0 and terrain.slopes[theirs] == 0 \
			and terrain.water[mine] == 0 and terrain.water[theirs] == 0


## Whether the old square mesher stood a wall on this side of the tile -- kept only so the
## random numbers are drawn exactly as before.
static func _old_wall_on(terrain: TerrainData, x: int, z: int, side: int) -> bool:
	var mine := terrain.edge(x, z, side)
	var nx := x + NEIGHBOUR_DX[side]
	var nz := z + NEIGHBOUR_DZ[side]
	var beyond_left := 0.0
	var beyond_right := 0.0
	if not terrain.in_bounds(nx, nz):
		if terrain.side_levels[side] == TerrainData.MAP_EDGE:
			return false
		var beyond := terrain.edge_level(side, TerrainData.lane_of(side, x, z))
		if terrain.water[z * terrain.size + x] == 1:
			beyond -= 1
		beyond_left = beyond
		beyond_right = beyond
	elif terrain.is_hole(nx, nz):
		beyond_left = VOID_DEPTH
		beyond_right = VOID_DEPTH
	else:
		var theirs := terrain.edge(nx, nz, (side + 2) % 4)
		beyond_left = theirs.y
		beyond_right = theirs.x
	return not (mine.x <= beyond_left + 0.01 and mine.y <= beyond_right + 0.01)


## The ledged stretches of cliff top among `walls`: every full-height drop whose top belongs to
## a ledged tile and whose foot is ground anyone can walk to. Found by looking either side of
## each wall, so the rounded and chamfered corners carry the ledge round with them.
static func _ledge_segments(terrain: TerrainData, walls: Array) -> Array:
	var found: Array = []
	if not terrain.ledge.has(1):
		return found
	for wall: Array in walls:
		var top: float = wall[2]
		var foot: float = wall[4]
		if not is_equal_approx(top, wall[3]) or not is_equal_approx(foot, wall[5]) \
				or top - foot < STEP_HEIGHT - 0.01:
			continue
		var a: Vector2 = wall[0]
		var b: Vector2 = wall[1]
		var outward := Vector2((wall[6] as Vector3).x, (wall[6] as Vector3).z)
		var middle := (a + b) * 0.5
		var high := _owner(terrain, (middle - outward * 0.1) / TILE_SIZE, roundi(top / STEP_HEIGHT))
		var low := _owner(terrain, (middle + outward * 0.1) / TILE_SIZE, roundi(foot / STEP_HEIGHT))
		if high < 0 or low < 0 or terrain.ledge[high] == 0:
			continue
		if terrain.reach[low] == 0 or terrain.deep[low] == 1 or terrain.water[low] == 1:
			continue
		found.append([a, b, top, -outward])
	return found


## The tile at a point (in tiles) whose ground is at `level` -- the tile itself, or, where the
## point is in a reshaped corner, the neighbour whose level that corner took. -1 if none.
static func _owner(terrain: TerrainData, at: Vector2, level: int) -> int:
	var x := floori(at.x)
	var z := floori(at.y)
	if not terrain.in_bounds(x, z):
		return -1
	if terrain.heights[z * terrain.size + x] == level:
		return z * terrain.size + x
	for side in 4:
		var nx := x + NEIGHBOUR_DX[side]
		var nz := z + NEIGHBOUR_DZ[side]
		if terrain.in_bounds(nx, nz) and terrain.heights[nz * terrain.size + nx] == level:
			return nz * terrain.size + nx
	return -1


## How far in from the cliff's edge a ledge's lip runs, and its width.
const LEDGE_INSET := 0.06
const LEDGE_WIDTH := 0.34
## How tall a lip stands, give or take LEDGE_RISE_VARY, and how much lower its rounded top's
## edges are than its crown.
const LEDGE_RISE := 0.36
const LEDGE_RISE_VARY := 0.07
const LEDGE_BEVEL := 0.07
## Rounds of corner cutting that smooth a lip's path (each doubles its points), and how much an
## open end tapers down over its last metre.
const LEDGE_SMOOTHING := 3
const LEDGE_TAPER := 0.3
## Height of the invisible wall over a lip: well over any jump or knockback's rise.
const LEDGE_WALL := 4.5


## The ledges' paths: the cliff-edge segments joined end to end into runs, each smoothed into a
## curve so a lip bends round a corner instead of being boxes overlapping there. Each path is
## [points: PackedVector2Array along the cliff's edge, in metres; normals: PackedVector2Array
## pointing inward, off the drop; y: float; closed: bool].
##
## With `smooth` off the path keeps to the cliff's edge exactly, as a bullnose has to, with a
## point every NOSE_STEP along it; and a fifth entry is whatever the path's first segment had
## as its own fifth (the colours of the ground and the rock there).
static func ledge_paths(segments: Array, smooth: bool = true) -> Array:
	var paths: Array = []
	if segments.is_empty():
		return paths
	## Every segment turned to run with the plateau on its left, so runs join head to tail.
	var runs: Array = []
	var starting := {}
	for segment: Array in segments:
		var a: Vector2 = segment[0]
		var b: Vector2 = segment[1]
		var y: float = segment[2]
		var inward: Vector2 = segment[3]
		var along := b - a
		if Vector2(-along.y, along.x).dot(inward) < 0.0:
			var swap := a
			a = b
			b = swap
		starting[_key(Vector3(a.x, y, a.y))] = runs.size()
		runs.append([a, b, y, segment[4] if segment.size() > 4 else null])
	var used := PackedByteArray()
	used.resize(runs.size())
	var ending := {}
	for index in runs.size():
		var run: Array = runs[index]
		ending[_key(Vector3((run[1] as Vector2).x, run[2], (run[1] as Vector2).y))] = index
	for first in runs.size():
		if used[first] == 1:
			continue
		## Walk back to where this run starts (or all the way round a loop), then forward.
		var start := first
		var steps := 0
		while steps < runs.size():
			var run: Array = runs[start]
			var key := _key(Vector3((run[0] as Vector2).x, run[2], (run[0] as Vector2).y))
			if not ending.has(key) or used[ending[key]] == 1 or ending[key] == first:
				break
			start = ending[key]
			steps += 1
		var y: float = runs[start][2]
		var points := PackedVector2Array([runs[start][0]])
		var closed := false
		var at := start
		while true:
			used[at] = 1
			var end: Vector2 = runs[at][1]
			var key := _key(Vector3(end.x, y, end.y))
			var next: int = starting.get(key, -1)
			if next == start and points.size() > 2:
				closed = true
				break
			points.append(end)
			if next < 0 or used[next] == 1:
				break
			at = next
		points = _drop_straight(points, closed)
		points = _smooth_path(points, closed) if smooth else _stepped(points, closed, NOSE_STEP)
		if points.size() < 2:
			continue
		paths.append([points, _path_normals(points, closed), y, closed, runs[start][3]])
	return paths


## A path with points added along it so none are more than `step` apart.
static func _stepped(points: PackedVector2Array, closed: bool, step: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var count := points.size()
	var spans := count if closed else count - 1
	for i in spans:
		var a := points[i]
		var b := points[(i + 1) % count]
		var pieces := maxi(1, ceili(a.distance_to(b) / step - 0.01))
		for piece in pieces:
			out.append(a.lerp(b, float(piece) / pieces))
	if not closed:
		out.append(points[count - 1])
	return out


## A cliff's top edge is not a square corner but a bullnose: the ground swells a little towards
## the edge and rolls over it in a quarter-round, to tuck back into the face below. How far back
## from the edge the swell starts, the round's radius, how high the swell stands and by how much
## that wanders along the edge (so it is turf and stone, not a worktop), how far the crest sits
## back from the face, and how far apart its cross-sections are.
const NOSE_WIDTH := 0.5
const NOSE_RADIUS := 0.2
const NOSE_RISE := 0.075
const NOSE_RISE_VARY := 0.055
const NOSE_CREST := 0.05
const NOSE_STEP := 0.5
## Cliffs lower than this have no room for one.
const NOSE_MIN_CLIFF := 0.7


## The cliff tops a bullnose runs along, from gather()'s walls: every level top over a drop of
## NOSE_MIN_CLIFF or more, but for those with a ledge's kerb on them already (`ledges`, as
## gather filled it). Each is [from, to, height, inward, [ground colour, rock colour]].
static func edge_segments(walls: Array, ledges: Array = []) -> Array:
	var kerbed := {}
	for ledge: Array in ledges:
		var middle := ((ledge[0] as Vector2) + (ledge[1] as Vector2)) * 0.5
		kerbed[_key(Vector3(middle.x, ledge[2], middle.y))] = true
	var found: Array = []
	for wall: Array in walls:
		var top: float = wall[2]
		if not is_equal_approx(top, wall[3]) or top - maxf(wall[4], wall[5]) < NOSE_MIN_CLIFF:
			continue
		var a: Vector2 = wall[0]
		var b: Vector2 = wall[1]
		if a.distance_squared_to(b) < 0.0001:
			continue
		var middle := (a + b) * 0.5
		if kerbed.has(_key(Vector3(middle.x, top, middle.y))):
			continue
		var outward := Vector2((wall[6] as Vector3).x, (wall[6] as Vector3).z)
		found.append([a, b, top, -outward, [wall[8], wall[7]]])
	return found


## The bullnoses along `paths` (ledge_paths, not smoothed), drawn with the terrain's own
## material as the turf that hangs down the face below (see the shader's bullnose). Nothing is cut away for them: they lie over the
## ground's edge and hang a little over the face, so the terrain and its collider are as they
## were. `origin` is the chunk's place on the map (x, z), so the wander in their height carries
## on from one chunk to the next, and `span` the chunk's width, to know an end at its border
## from an end in the open (which tapers away).
static func build_bullnose(paths: Array, origin: Vector2, span: float,
		paint: GroundPaint = null) -> ArrayMesh:
	return mesh_or_null(bullnose_arrays(paths, origin, span, paint))


## build_bullnose's arrays, with nothing that needs the main thread; empty if there is no edge.
static func bullnose_arrays(paths: Array, origin: Vector2, span: float,
		paint: GroundPaint = null) -> Array:
	if paths.is_empty():
		return []
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var others := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var indices := PackedInt32Array()
	const RING := 7
	for path: Array in paths:
		var points: PackedVector2Array = path[0]
		var inward: PackedVector2Array = path[1]
		var y: float = path[2]
		var closed: bool = path[3]
		var tints: Array = path[4]
		var count := points.size()
		var along := PackedFloat32Array([0.0])
		for i in range(1, count):
			along.append(along[i - 1] + points[i].distance_to(points[i - 1]))
		var length := along[count - 1]
		var first := vertices.size()
		for i in count:
			var p := points[i]
			var w := p + origin
			## The wander: slow swells with quicker ones on them, from where the point is.
			var wave := 0.55 * sin(w.x * 1.31 + w.y * 0.73) + 0.3 * sin(w.x * 2.9 - w.y * 2.3 + 1.7) \
					+ 0.15 * sin(w.x * 6.1 + w.y * 5.3 + 0.4)
			var rise := NOSE_RISE + NOSE_RISE_VARY * wave
			var radius := NOSE_RADIUS * (1.0 + 0.22 * sin(w.x * 0.9 - w.y * 1.6 + 4.0))
			var width := NOSE_WIDTH * (1.0 + 0.2 * sin(w.x * 1.7 + w.y * 1.1 + 2.0))
			if not closed:
				## An end in the open sinks away; one at the chunk's border meets the next chunk's.
				for end: int in [0, count - 1]:
					var tip := points[end]
					var at_border := tip.x < 0.02 or tip.y < 0.02 or tip.x > span - 0.02 or tip.y > span - 0.02
					if not at_border:
						var from_end := along[i] if end == 0 else length - along[i]
						var fade := smoothstep(0.0, 0.8, from_end)
						rise *= fade
						radius *= lerpf(0.35, 1.0, fade)
			var n := inward[i]
			var out := -n.normalized()
			## The section, from the plateau out: (how far out from the face, how far above the
			## ground). The mitred normal keeps it the same width round a corner.
			var section: Array[Vector2] = [
				Vector2(-width, 0.0),
				Vector2(-width * 0.5, rise * 0.72),
				Vector2(-NOSE_CREST, rise),
				Vector2(-NOSE_CREST + radius * 0.5, rise - radius * 0.134),
				Vector2(-NOSE_CREST + radius * 0.866, rise - radius * 0.5),
				Vector2(-NOSE_CREST + radius, rise - radius),
				Vector2(0.0, rise - radius * 1.9),
			]
			var here: Color = tints[0]
			var beside: Color = tints[1]
			if paint != null:
				var onto := p + n * 0.3
				var tile := paint.tile_of(Vector2i(floori(onto.x / TILE_SIZE), floori(onto.y / TILE_SIZE)), y)
				var spot := Vector3(p.x, y, p.y)
				here = paint.tint(here, spot, GroundPaint.Kind.GROUND, tile)
				beside = paint.tint(beside, spot, GroundPaint.Kind.CLIFF, tile)
			for k in RING:
				var at := section[k]
				var flat := p - n * at.x
				vertices.append(Vector3(flat.x, y + at.y, flat.y))
				var slope := section[mini(k + 1, RING - 1)] - section[maxi(k - 1, 0)]
				var facing := Vector2(-slope.y, slope.x).normalized()
				normals.append(Vector3(out.x * facing.x, facing.y, out.y * facing.x).normalized())
				colors.append(here)
				others.append(beside.r)
				others.append(beside.g)
				others.append(beside.b)
				others.append(beside.a)
				## As the ground under it is: on the lip at the edge, less so further back.
				uvs.append(Vector2(0.55 if k == 0 else 1.0, 0.0))
				## How far over it is, for the shader to bring the turf in by: from the ground's
				## own look at the inner edge to the turf that hangs down the face.
				uv2s.append(Vector2(0.0, 0.2 + 0.25 * ([0.0, 0.6, 1.0] as Array[float])[mini(k, 2)]))
		var spans := count if closed else count - 1
		for i in spans:
			var j := (i + 1) % count
			for k in RING - 1:
				var a := first + i * RING + k
				var b := first + j * RING + k
				var c := first + j * RING + k + 1
				var d := first + i * RING + k + 1
				for triangle: Array in [[a, b, c], [a, c, d]]:
					var cross := (vertices[triangle[1]] - vertices[triangle[0]]).cross(
							vertices[triangle[2]] - vertices[triangle[0]])
					## Godot draws the clockwise side: the side the normals are on.
					if cross.dot(normals[triangle[0]] + normals[triangle[1]] + normals[triangle[2]]) > 0.0:
						triangle = [triangle[0], triangle[2], triangle[1]]
					indices.append_array(PackedInt32Array(triangle))
	if indices.is_empty():
		return []
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_CUSTOM0] = others
	arrays[Mesh.ARRAY_INDEX] = indices
	return arrays


## Drops the points in the middle of a straight stretch, which smoothing would only multiply.
static func _drop_straight(points: PackedVector2Array, closed: bool) -> PackedVector2Array:
	var kept := PackedVector2Array()
	var count := points.size()
	for i in count:
		if (i == 0 or i == count - 1) and not closed:
			kept.append(points[i])
			continue
		var before := points[(i - 1 + count) % count]
		var after := points[(i + 1) % count]
		var turn := (points[i] - before).normalized().cross((after - points[i]).normalized())
		if absf(turn) > 0.01 or (points[i] - before).dot(after - points[i]) < 0.0:
			kept.append(points[i])
	return kept if kept.size() >= 2 else points


## Chaikin's corner cutting, which converges on a quadratic B-spline through the path. An open
## path keeps its two ends where they were so it still meets its gaps.
static func _smooth_path(points: PackedVector2Array, closed: bool) -> PackedVector2Array:
	## Long straight stretches would be cut back too far from their corners: split them first.
	var even := PackedVector2Array()
	var count := points.size()
	var spans := count if closed else count - 1
	for i in spans:
		var a := points[i]
		var b := points[(i + 1) % count]
		var pieces := maxi(1, ceili(a.distance_to(b) / 1.0))
		for piece in pieces:
			even.append(a.lerp(b, float(piece) / pieces))
	if not closed:
		even.append(points[count - 1])
	for round in LEDGE_SMOOTHING:
		var cut := PackedVector2Array()
		count = even.size()
		if not closed:
			cut.append(even[0])
		spans = count if closed else count - 1
		for i in spans:
			var a := even[i]
			var b := even[(i + 1) % count]
			cut.append(a.lerp(b, 0.25))
			cut.append(a.lerp(b, 0.75))
		if not closed:
			cut.append(even[count - 1])
		even = cut
	return even


## The inward normal at each point of a path: the plateau side, averaged across each bend.
static func _path_normals(points: PackedVector2Array, closed: bool) -> PackedVector2Array:
	var normals := PackedVector2Array()
	var count := points.size()
	for i in count:
		var before := points[i] - points[(i - 1 + count) % count] if closed or i > 0 else Vector2.ZERO
		var after := points[(i + 1) % count] - points[i] if closed or i < count - 1 else Vector2.ZERO
		var normal := Vector2.ZERO
		if before != Vector2.ZERO:
			normal += Vector2(-before.y, before.x).normalized()
		if after != Vector2.ZERO:
			normal += Vector2(-after.y, after.x).normalized()
		normal = normal.normalized()
		## Pushed out at a bend so the offset edges stay parallel to the path.
		var single := Vector2(-after.y, after.x).normalized() if after != Vector2.ZERO \
				else Vector2(-before.y, before.x).normalized()
		normals.append(normal / maxf(0.5, normal.dot(single)))
	return normals


## The lips along the ledges: low stone kerbs following the cliff's edge in smooth curves,
## drawn with the terrain's own material (rock on their sides, the rim's dirt on top).
static func build_ledges(paths: Array, biome: BiomeData) -> ArrayMesh:
	return mesh_or_null(ledge_arrays(paths, biome))


## build_ledges' arrays; empty if there are no ledges.
static func ledge_arrays(paths: Array, biome: BiomeData) -> Array:
	if paths.is_empty():
		return []
	var rock := Season.cliff_color(biome.id, biome.cliff_color)
	rock.a = 0.0
	var ground: Array = []
	var walls: Array = []
	for path: Array in paths:
		var points: PackedVector2Array = path[0]
		var normals: PackedVector2Array = path[1]
		var y: float = path[2]
		var closed: bool = path[3]
		var count := points.size()
		## Distance along the path at each point, for the height's wander and the end's taper.
		var along := PackedFloat32Array([0.0])
		for i in range(1, count):
			along.append(along[i - 1] + points[i].distance_to(points[i - 1]))
		var length := along[count - 1]
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		var rises := PackedFloat32Array()
		for i in count:
			outer.append(points[i] + normals[i] * LEDGE_INSET)
			inner.append(points[i] + normals[i] * (LEDGE_INSET + LEDGE_WIDTH))
			var s := along[i]
			var rise := LEDGE_RISE + LEDGE_RISE_VARY * (sin(s * 1.7 + points[0].x) * 0.6 + sin(s * 4.3 + y) * 0.4)
			if not closed:
				var from_end := minf(s, length - s)
				rise *= lerpf(1.0 - LEDGE_TAPER, 1.0, smoothstep(0.0, 1.0, from_end))
			rises.append(rise)
		var shade := rock * (0.92 + 0.08 * absf(sin(points[0].x * 4.1 + points[0].y * 9.7)))
		shade.a = 0.0
		var spans := count if closed else count - 1
		for i in spans:
			var j := (i + 1) % count
			var crown_i := (outer[i] + inner[i]) * 0.5
			var crown_j := (outer[j] + inner[j]) * 0.5
			var top_i := y + rises[i]
			var top_j := y + rises[j]
			var edge_i := top_i - LEDGE_BEVEL
			var edge_j := top_j - LEDGE_BEVEL
			## The rounded top: two strips sloping up from each side to the crown.
			for side: Array in [[outer[i], outer[j]], [inner[i], inner[j]]]:
				var e_i := Vector3((side[0] as Vector2).x, edge_i, (side[0] as Vector2).y)
				var e_j := Vector3((side[1] as Vector2).x, edge_j, (side[1] as Vector2).y)
				var c_i := Vector3(crown_i.x, top_i, crown_i.y)
				var c_j := Vector3(crown_j.x, top_j, crown_j.y)
				ground.append([e_i, e_j, c_j, shade, rock, false])
				ground.append([e_i, c_j, c_i, shade, rock, false])
			var facing := points[j] - points[i]
			var out := Vector2(facing.y, -facing.x).normalized()
			var out3 := Vector3(out.x, 0.0, out.y)
			walls.append([outer[i], outer[j], edge_i, edge_j, y, y, out3, shade, shade])
			walls.append([inner[j], inner[i], edge_j, edge_i, y, y, -out3, shade, shade])
		if not closed:
			for end: int in [0, count - 1]:
				var tip := (points[1] - points[0]) if end == 0 else (points[end - 1] - points[end])
				var cap := -tip.normalized()
				var top := y + rises[end]
				var crown := (outer[end] + inner[end]) * 0.5
				var a := outer[end] if end == 0 else inner[end]
				var b := inner[end] if end == 0 else outer[end]
				walls.append([a, crown, top - LEDGE_BEVEL, top, y, y, Vector3(cap.x, 0.0, cap.y), shade, shade])
				walls.append([crown, b, top, top - LEDGE_BEVEL, y, y, Vector3(cap.x, 0.0, cap.y), shade, shade])
	return _commit_arrays(ground, walls)


## The invisible walls standing on the ledges' inner faces, for a StaticBody3D on LAYER_LEDGE.
static func ledge_shape(paths: Array) -> ConcavePolygonShape3D:
	if paths.is_empty():
		return null
	var faces := PackedVector3Array()
	for path: Array in paths:
		var points: PackedVector2Array = path[0]
		var normals: PackedVector2Array = path[1]
		var y: float = path[2]
		var count := points.size()
		var spans := count if path[3] else count - 1
		for i in spans:
			var a := points[i] + normals[i] * (LEDGE_INSET + LEDGE_WIDTH)
			var b := points[(i + 1) % count] + normals[(i + 1) % count] * (LEDGE_INSET + LEDGE_WIDTH)
			var low_a := Vector3(a.x, y - 0.5, a.y)
			var low_b := Vector3(b.x, y - 0.5, b.y)
			var high_a := Vector3(a.x, y + LEDGE_WALL, a.y)
			var high_b := Vector3(b.x, y + LEDGE_WALL, b.y)
			faces.append_array([low_a, high_a, high_b, low_a, high_b, low_b])
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	return shape


## Writes out the ground triangles and wall quads, marking each ground vertex that sits on a
## wall's lip or at its foot so the shader can blend the edge.
static func _commit(ground: Array, walls: Array, paint: GroundPaint = null) -> ArrayMesh:
	return mesh_from(_commit_arrays(ground, walls, paint))


static func _commit_arrays(ground: Array, walls: Array, paint: GroundPaint = null) -> Array:
	var lips := {}
	var feet := {}
	for wall: Array in walls:
		for end in 2:
			var at: Vector2 = wall[end]
			var top: float = wall[2 + end]
			var foot: float = wall[4 + end]
			if top - foot < 0.01:
				continue
			lips[_key(Vector3(at.x, top, at.y))] = true
			if foot > VOID_DEPTH * STEP_HEIGHT + 0.01:
				feet[_key(Vector3(at.x, foot, at.y))] = true

	## Straight into arrays rather than through SurfaceTool, which is several times slower at
	## this many vertices.
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var others := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	for tri: Array in ground:
		var color: Color = tri[3]
		var other: Color = tri[4]
		## Which tile's ground the triangle is, for the paint: the one under its middle.
		var tile := Vector2i.ZERO
		if paint != null:
			var middle := ((tri[0] as Vector3) + (tri[1] as Vector3) + (tri[2] as Vector3)) / 3.0
			tile = paint.tile_of(Vector2i(floori(middle.x / TILE_SIZE), floori(middle.z / TILE_SIZE)), middle.y)
		if tri.size() > 6 and tri[6] is bool:
			## A plain tile's quad, already facing up and nowhere near an edge.
			for i in 3:
				vertices.append(tri[i])
				normals.append(Vector3.UP)
				var here := color
				var beside := other
				if paint != null:
					here = paint.tint(color, tri[i], GroundPaint.Kind.GROUND, tile)
					beside = paint.tint(other, tri[i], GroundPaint.Kind.CLIFF, tile)
				colors.append(here)
				others.append(beside.r)
				others.append(beside.g)
				others.append(beside.b)
				others.append(beside.a)
				uvs.append(Vector2.ZERO)
				uv2s.append(Vector2.ZERO)
			continue
		var points: Array[Vector3] = [tri[0], tri[1], tri[2]]
		## Ground faces up, unless it says otherwise (the underside of a land bridge's arch).
		var normal := _wind(points, tri[6] if tri.size() > 6 else Vector3.UP)
		var ramp := Vector2(1.0 if tri[5] else 0.0, 0.0)
		for point in points:
			var key := _key(point)
			vertices.append(point)
			normals.append(normal)
			var here := color
			var beside := other
			if paint != null:
				here = paint.tint(color, point, GroundPaint.Kind.GROUND, tile)
				beside = paint.tint(other, point, GroundPaint.Kind.CLIFF, tile)
			colors.append(here)
			others.append(beside.r)
			others.append(beside.g)
			others.append(beside.b)
			others.append(beside.a)
			uvs.append(Vector2(1.0 if lips.has(key) else 0.0, 1.0 if feet.has(key) else 0.0))
			uv2s.append(ramp)
	for wall: Array in walls:
		var a: Vector2 = wall[0]
		var b: Vector2 = wall[1]
		var outward: Vector3 = wall[6]
		var direction := (b - a).normalized()
		## How far along it each end is: a wall that is one of a long run says so itself.
		var along_a: float = wall[9] if wall.size() > 9 else a.dot(direction)
		var along_b := along_a + a.distance_to(b)
		## Corners: top of a, top of b, foot of b, foot of a. Each carries how far along the wall
		## it is, its height above the foot and its depth below the lip.
		var corners: Array = [
			[Vector3(a.x, wall[2], a.y), along_a, wall[2] - wall[4], 0.0],
			[Vector3(b.x, wall[3], b.y), along_b, wall[3] - wall[5], 0.0],
			[Vector3(b.x, wall[5], b.y), along_b, 0.0, wall[3] - wall[5]],
			[Vector3(a.x, wall[4], a.y), along_a, 0.0, wall[2] - wall[4]],
		]
		var triangles: Array = [[corners[0], corners[1], corners[2]], [corners[0], corners[2], corners[3]]]
		if wall.size() > 10:
			## A face with a doorway cut in it (cut_arch) comes as its own triangles.
			triangles = []
			for cut: Array in wall[10]:
				var made: Array = []
				for point: Vector2 in cut:
					var spot := a + direction * point.x
					made.append([Vector3(spot.x, point.y, spot.y), along_a + point.x,
							point.y - wall[4], wall[2] - point.y])
				triangles.append(made)
		for picked: Array in triangles:
			var p0: Vector3 = picked[0][0]
			var cross := ((picked[1][0] as Vector3) - p0).cross((picked[2][0] as Vector3) - p0)
			if cross.length_squared() < 0.000001:
				continue
			if cross.dot(outward) > 0.0:
				picked = [picked[0], picked[2], picked[1]]
			var face: Color = wall[7]
			var top: Color = wall[8]
			## A cliff is coloured as the ground on top of it.
			var owner := Vector2i.ZERO
			if paint != null:
				var inside := (a + b) * 0.5 - Vector2(outward.x, outward.z) * 0.3
				owner = paint.tile_of(Vector2i(floori(inside.x / TILE_SIZE), floori(inside.y / TILE_SIZE)),
						maxf(wall[2], wall[3]))
			for corner: Array in picked:
				vertices.append(corner[0])
				normals.append(outward)
				var here := face
				var above := top
				if paint != null:
					here = paint.tint(face, corner[0], GroundPaint.Kind.CLIFF, owner)
					var lip := corner[0] as Vector3
					lip.y = maxf(wall[2], wall[3])
					above = paint.tint(top, lip, GroundPaint.Kind.GROUND, owner)
				colors.append(here)
				others.append(above.r)
				others.append(above.g)
				others.append(above.b)
				others.append(above.a)
				uvs.append(Vector2(corner[1], corner[2]))
				uv2s.append(Vector2(corner[3], 1.0))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_CUSTOM0] = others
	return arrays


## Puts a ground triangle's points in the winding Godot draws as the front face when seen from
## the side `facing` points to, and returns its normal.
static func _wind(points: Array[Vector3], facing: Vector3) -> Vector3:
	var cross := (points[1] - points[0]).cross(points[2] - points[0])
	if cross.dot(facing) > 0.0:
		var swap := points[1]
		points[1] = points[2]
		points[2] = swap
		cross = -cross
	return (-cross).normalized()


static func _key(point: Vector3) -> Vector3i:
	return Vector3i(roundi(point.x * 64.0), roundi(point.y * 64.0), roundi(point.z * 64.0))


## Cliff faces down the chunk's own edge, from wherever its rim stands above the next chunk's
## ground level -- the mountain, where it spills across the border -- down to that level. Hidden
## under the next chunk's ground while that is drawn; while it is not (it is too far away), they
## close off what would otherwise be an open edge with the sky showing under it. For a mesh with
## no collider: the next chunk's ground is what is walked on there.
static func build_skirts(terrain: TerrainData, biome: BiomeData) -> ArrayMesh:
	return mesh_or_null(skirt_arrays(terrain, biome))


## build_skirts' arrays; empty if there is no skirt.
static func skirt_arrays(terrain: TerrainData, biome: BiomeData) -> Array:
	var size := terrain.size
	var cliff := Season.cliff_color(biome.id, biome.cliff_color)
	cliff.a = 0.0
	var walls: Array = []
	for side in 4:
		var below: int = terrain.side_levels[side]
		if below == TerrainData.MAP_EDGE:
			continue
		var out := Vector2(NEIGHBOUR_DX[side], NEIGHBOUR_DZ[side])
		var along := Vector2(-out.y, out.x)
		for lane in size:
			var tile := WorldGenerator._from_side(size, side, 0, lane)
			if terrain.is_hole(tile.x, tile.y) or terrain.is_water(tile.x, tile.y):
				continue
			var top := mini(terrain.level(tile.x, tile.y), terrain.edge_level(side, lane))
			if top <= below:
				continue
			var middle := (Vector2(tile) + Vector2(0.5, 0.5) + out * 0.5) * TILE_SIZE
			var a := middle - along * TILE_SIZE * 0.5
			var b := middle + along * TILE_SIZE * 0.5
			walls.append([a, b, top * STEP_HEIGHT, top * STEP_HEIGHT, below * STEP_HEIGHT,
					below * STEP_HEIGHT, Vector3(out.x, 0.0, out.y), cliff, cliff])
	if walls.is_empty():
		return []
	return _commit_arrays([], walls)


## The chunk's ground as it looks from far off: its level every few tiles, joined up, with a skirt
## down to the sea bed all round.
static func build_far_ground(terrain: TerrainData, biome: BiomeData) -> ArrayMesh:
	var step := 4
	var cells := terrain.size / step
	var high := Season.ground_color(biome.id, biome.ground_color)
	var low := Season.ground_color(biome.id, biome.low_color)
	var rock := Season.cliff_color(biome.id, biome.cliff_color)
	high.a = 0.0
	low.a = 0.0
	rock.a = 0.0
	var at := func(x: int, z: int) -> Vector3:
		var level := terrain.level(mini(x * step, terrain.size - 1), mini(z * step, terrain.size - 1))
		if level == HOLE:
			level = terrain.base_level
		return Vector3(x * step * TILE_SIZE, level * STEP_HEIGHT, z * step * TILE_SIZE)
	var ground: Array = []
	var walls: Array = []
	for z in cells:
		for x in cells:
			var p: Array[Vector3] = [at.call(x, z), at.call(x + 1, z), at.call(x + 1, z + 1), at.call(x, z + 1)]
			for corners: Array in [[0, 1, 2], [0, 2, 3]]:
				var a := p[corners[0]]
				var b := p[corners[1]]
				var c := p[corners[2]]
				var rise := maxf(a.y, maxf(b.y, c.y)) - minf(a.y, minf(b.y, c.y))
				var color := high if minf(a.y, minf(b.y, c.y)) >= terrain.base_level * STEP_HEIGHT - 0.01 else low
				ground.append([a, b, c, rock if rise > STEP_HEIGHT * 1.5 else color, rock, false])
	for i in cells:
		for edge: Array in [[at.call(i, 0), at.call(i + 1, 0), Vector3.FORWARD],
				[at.call(i, cells), at.call(i + 1, cells), Vector3.BACK],
				[at.call(0, i), at.call(0, i + 1), Vector3.LEFT],
				[at.call(cells, i), at.call(cells, i + 1), Vector3.RIGHT]]:
			var a: Vector3 = edge[0]
			var b: Vector3 = edge[1]
			var foot := VOID_DEPTH * STEP_HEIGHT * 0.5
			walls.append([Vector2(a.x, a.z), Vector2(b.x, b.z), a.y, b.y, foot, foot, edge[2], rock, high])
	return _commit(ground, walls)


## A black floor sealing the bottom of every pit.
##
## Deliberately built as a *separate* mesh from the terrain rather than another surface on it,
## because the terrain mesh is what the collision shape is generated from -- a floor welded into
## it would be something players land on, and the whole point of a pit is falling through.
## Without it the shaft is open at the bottom and you can see the sky underneath the world.
static func build_void_caps(heights: PackedInt32Array, size: int) -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var found_any := false
	var floor_y := height_to_world(VOID_DEPTH)

	for z in size:
		for x in size:
			if heights[z * size + x] != HOLE:
				continue
			found_any = true
			var origin := Vector3(x * TILE_SIZE, floor_y, z * TILE_SIZE)
			## Wound to face upwards, so it is visible looking down into the shaft.
			_quad(surface, Color.BLACK,
				origin,
				origin + Vector3(TILE_SIZE, 0, 0),
				origin + Vector3(TILE_SIZE, 0, TILE_SIZE),
				origin + Vector3(0, 0, TILE_SIZE))

	if not found_any:
		return null
	surface.generate_normals()
	return surface.commit()


## Unshaded pure black. A lit material would catch the sun and read as a surface at the bottom
## of the pit rather than as nothing at all.
static func make_void_material() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color.BLACK
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	## Visible from below too, so a player falling past it does not see through the world.
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return material


## One material for all the ground in the match, so GroundTrails can hand every chunk the same
## track texture by setting it once.
static var _material: ShaderMaterial


static func make_material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = ComicLook.shader_for(preload("res://scripts/world/terrain.gdshader"))
		if ComicLook.enabled:
			## Flat ground is all rim at a low angle: the rim light is for figures.
			_material.set_shader_parameter("rim_strength_comic", 0.0)
			_material.set_shader_parameter("relief_is_normal", false)
	return _material


static func _quad(surface: SurfaceTool, color: Color, a: Vector3, b: Vector3, c: Vector3,
		d: Vector3) -> void:
	for vertex in [a, b, c, a, c, d]:
		surface.set_color(color)
		surface.add_vertex(vertex)
