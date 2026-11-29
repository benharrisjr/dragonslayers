class_name BroadTree
extends RefCounted

## The trees that are not pines, made in code as the pines are (PineTree) and drawn with the same
## shader (pine.gdshader), so they sway, take snow and fall into the comic bands alike:
##
## - ROUND: a broadleaf -- a bark trunk with a few limbs and a crown of leafy lumps, each edged
##   with rows of hanging leaves cut out like the pines' fringes, so the outline is leaves.
## - PALM: a curving ringed trunk and a crown of drooping fronds, each two strips of leaflets
##   cut out of the frond texture, folded down either side of the midrib.
##
## They stand where the biome tables name "procedural/tree-round" or "procedural/tree-palm".
## Everything is shared the way the pines share theirs: one Kit, kept alive by the trees using it.

enum Kind { ROUND, PALM }

const SHAPES := 4
const TEXTURE_SEED := 5303
const KIT := "procedural"

## The biome tables' name for each, and how tall it stands before the prop's own scale.
const STANDS_FOR: Dictionary = {
	"procedural/tree-round": [Kind.ROUND, 1.25],
	"procedural/tree-palm": [Kind.PALM, 1.55],
}

## Each look's leaves in shade and at their tips, how much snow lies on them, and the bark's.
const LOOKS := {
	Kind.ROUND: [
		[Color(0.05, 0.17, 0.05), Color(0.36, 0.6, 0.14), 0.0],
		[Color(0.3, 0.12, 0.02), Color(0.98, 0.72, 0.16), 0.0],
		[Color(0.05, 0.12, 0.08), Color(0.26, 0.4, 0.2), 1.0],
	],
	Kind.PALM: [
		[Color(0.07, 0.2, 0.05), Color(0.48, 0.66, 0.16), 0.0],
		[Color(0.12, 0.2, 0.04), Color(0.62, 0.66, 0.2), 0.0],
		[Color(0.06, 0.15, 0.07), Color(0.34, 0.48, 0.2), 0.6],
	],
}
const BARK := {
	Kind.ROUND: [Color(0.1, 0.07, 0.05), Color(0.42, 0.33, 0.24)],
	Kind.PALM: [Color(0.2, 0.14, 0.08), Color(0.66, 0.54, 0.38)],
}

static var _kit: WeakRef


class Kit extends RefCounted:
	## [Kind][shape]
	var meshes := {}
	## [Kind][PineTree.Look]
	var materials := {}


static func _key(path: String) -> String:
	return path.trim_prefix(BiomeLibrary.PROP_ROOT).get_slice("/", 0) + "/" + path.get_file().get_basename()


## Whether a prop of the biome tables is one of these.
static func is_broad(path: String) -> bool:
	return STANDS_FOR.has(_key(path))


static func kind_of(path: String) -> Kind:
	return STANDS_FOR[_key(path)][0]


## How tall a prop's tree is before the prop's own scale.
static func height_of(path: String) -> float:
	return STANDS_FOR[_key(path)][1]


## Broadleaves turn gold in the fall; palms keep their green. Both are snowed on in winter.
static func look_of(kind: Kind, season: Season.Kind = Season.current) -> PineTree.Look:
	if season == Season.Kind.WINTER:
		return PineTree.Look.SNOW
	if season == Season.Kind.FALL and kind == Kind.ROUND:
		return PineTree.Look.GOLD
	return PineTree.Look.GREEN


## A tree about one unit tall, rooted at its origin. `pick` is any number; it decides which one.
static func make(kind: Kind, look: PineTree.Look, pick: int) -> MeshInstance3D:
	var kit := _shared()
	var node := MeshInstance3D.new()
	node.name = "Palm" if kind == Kind.PALM else "Broadleaf"
	node.mesh = kit.meshes[kind][posmod(pick, SHAPES)]
	node.material_override = kit.materials[kind][look]
	node.set_meta("kit", kit)
	node.set_meta("kind", kind)
	return node


## A prop's tree, at its height times the prop's scale, in the season's look.
static func stand_in(path: String, scale: float, pick: int) -> MeshInstance3D:
	var kind := kind_of(path)
	var node := make(kind, look_of(kind), pick)
	node.scale = Vector3.ONE * scale * height_of(path)
	return node


static func _shared() -> Kit:
	var kit: Kit = _kit.get_ref() if _kit != null else null
	if kit != null:
		return kit
	kit = Kit.new()
	for kind: Kind in [Kind.ROUND, Kind.PALM]:
		var meshes: Array[ArrayMesh] = []
		for shape in SHAPES:
			meshes.append(_round_mesh(shape) if kind == Kind.ROUND else _palm_mesh(shape))
		kit.meshes[kind] = meshes
	var leaves := draw_leaves(false)
	var hanging := draw_leaves(true)
	var fronds := draw_frond()
	var bark := PineTree.draw_bark()
	var rings := draw_palm_bark()
	for kind: Kind in [Kind.ROUND, Kind.PALM]:
		var maps := [["mat", leaves], ["fringe", hanging if kind == Kind.ROUND else fronds],
				["bark", bark if kind == Kind.ROUND else rings]]
		var materials: Array[ShaderMaterial] = []
		for look: Array in LOOKS[kind]:
			var material := ShaderMaterial.new()
			material.shader = ComicLook.shader_for(preload("res://scripts/world/pine.gdshader"))
			for map: Array in maps:
				material.set_shader_parameter(map[0] + "_map", map[1][0])
				material.set_shader_parameter(map[0] + "_normal_map", map[1][1])
			material.set_shader_parameter("dark_color", look[0])
			material.set_shader_parameter("light_color", look[1])
			material.set_shader_parameter("snow", look[2])
			material.set_shader_parameter("bark_dark", BARK[kind][0])
			material.set_shader_parameter("bark_light", BARK[kind][1])
			if kind == Kind.PALM:
				## Long fronds: a little more give at their ends.
				material.set_shader_parameter("sway", 0.016)
			if ComicLook.enabled:
				material.set_shader_parameter("rim_strength_comic", 0.0)
				material.set_shader_parameter("relief_is_normal", false)
				ComicLook.embolden(material)
				material.set_shader_parameter("relief_shade", 0.4)
				material.set_shader_parameter("shade_steps", 3.0)
			materials.append(material)
		kit.materials[kind] = materials
	_kit = weakref(kit)
	return kit


# --- meshes ----------------------------------------------------------------------------------
## As the pines': COLOR.r how far out in the tree (0 deep inside, 1 out at the tips), COLOR.g
## each part's own shade, UV2.x 0 on a solid surface, 1 on a cut-out one, 2 on bark.

static func _put(tool: SurfaceTool, at: Vector3, normal: Vector3, uv: Vector2, kind: float,
		deep: float, shade: float) -> void:
	tool.set_color(Color(clampf(deep, 0.0, 1.0), shade, 0.0))
	tool.set_normal(normal)
	tool.set_uv(uv)
	tool.set_uv2(Vector2(kind, 0.0))
	tool.add_vertex(at)


## A quad of four [position, normal, uv, deep] corners.
static func _quad(tool: SurfaceTool, corners: Array, kind: float, shade: float) -> void:
	for i in [0, 1, 2, 0, 2, 3]:
		var c: Array = corners[i]
		_put(tool, c[0], c[1], c[2], kind, c[3], shade)


static func _finish(tool: SurfaceTool) -> ArrayMesh:
	tool.index()
	tool.generate_tangents()
	var mesh := tool.commit()
	## Room for the sway.
	mesh.custom_aabb = mesh.get_aabb().grow(0.05)
	return mesh


## A tapered bark tube from `from` to `to`.
static func _limb(tool: SurfaceTool, from: Vector3, to: Vector3, r0: float, r1: float, sides: int,
		deep: float) -> void:
	var axis := (to - from).normalized()
	var across := axis.cross(Vector3.FORWARD if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	var other := axis.cross(across)
	var length := from.distance_to(to)
	for side in sides:
		var corners := []
		for c: Array in [[0, side], [0, side + 1], [1, side + 1], [1, side]]:
			var angle: float = TAU * c[1] / sides
			var out := across * cos(angle) + other * sin(angle)
			var r: float = r0 if c[0] == 0 else r1
			corners.append([(from if c[0] == 0 else to) + out * r, out,
					Vector2(c[1] * 2.0 / sides, -length * c[0] * 8.0), deep])
		_quad(tool, corners, 2.0, 0.5)


## A small closed ball: the palms' nuts and the knot their fronds grow from.
static func _ball(tool: SurfaceTool, centre: Vector3, radius: float, kind: float, deep: float,
		shade: float) -> void:
	var rings := 4
	var segments := 6
	for ring in rings:
		for segment in segments:
			var corners := []
			for c: Array in [[ring, segment], [ring, segment + 1], [ring + 1, segment + 1], [ring + 1, segment]]:
				var lat: float = PI * c[0] / rings
				var lon: float = TAU * c[1] / segments
				var out := Vector3(sin(lat) * cos(lon), cos(lat), sin(lat) * sin(lon))
				corners.append([centre + out * radius, out, Vector2(float(c[1]) / segments, float(c[0]) / rings), deep])
			_quad(tool, corners, kind, shade)


## A broadleaf: a short trunk, limbs up into the crown, and the crown a cluster of leafy lumps
## lit as one round mass -- their normals lean away from its middle -- so it shades in big flat
## tones under the comic light rather than lump by lump.
static func _round_mesh(shape: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(shape, 77)) ^ 0x5EED
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lean := Vector3(rng.randf_range(-0.04, 0.04), 0.0, rng.randf_range(-0.04, 0.04))
	var crown := rng.randf_range(0.6, 0.65)
	var spread := rng.randf_range(0.26, 0.32)
	## [centre, radius] of each lump: one in the middle, a ring round it, one on top.
	var blobs: Array = [[Vector3(0.0, crown + 0.06, 0.0), rng.randf_range(0.21, 0.24)]]
	var ring := rng.randi_range(4, 6)
	var turn := rng.randf() * TAU
	for i in ring:
		var angle := turn + TAU * i / ring + rng.randf_range(-0.35, 0.35)
		var out := spread * rng.randf_range(0.6, 0.8)
		blobs.append([Vector3(cos(angle) * out, crown + rng.randf_range(-0.09, 0.05), sin(angle) * out),
				rng.randf_range(0.15, 0.2)])
	blobs.append([Vector3(rng.randf_range(-0.05, 0.05), crown + 0.2, rng.randf_range(-0.05, 0.05)),
			rng.randf_range(0.15, 0.18)])
	for blob: Array in blobs:
		blob[0] += lean * (blob[0] as Vector3).y * 1.4
	var middle := Vector3(0.0, crown + 0.07, 0.0) + lean * crown * 1.4
	var reach := spread + 0.22
	for index in blobs.size():
		_lump(tool, rng, blobs, index, middle, reach)
	## The trunk, its foot spread, and limbs out to the ring of lumps.
	var fork := Vector3(0.0, crown - 0.16, 0.0) + lean * (crown - 0.16) * 1.4
	_limb(tool, Vector3(0.0, -0.06, 0.0), Vector3(0.0, 0.05, 0.0), 0.065, 0.042, 9, 0.6)
	_limb(tool, Vector3(0.0, 0.05, 0.0), fork, 0.042, 0.03, 9, 0.6)
	_limb(tool, fork, middle, 0.03, 0.018, 7, 0.4)
	for index in range(1, mini(blobs.size() - 1, 5)):
		var to: Vector3 = blobs[index][0]
		_limb(tool, fork, fork.lerp(to, 0.85), 0.02, 0.01, 6, 0.4)
	return _finish(tool)


## One lump of the crown, and the rows of hanging leaves round it. Faces inside another lump are
## left out: nobody sees them.
static func _lump(tool: SurfaceTool, rng: RandomNumberGenerator, blobs: Array, index: int,
		middle: Vector3, reach: float) -> void:
	var centre: Vector3 = blobs[index][0]
	var radius: float = blobs[index][1]
	var shade := rng.randf()
	var bumps := Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)
	var rings := 7
	var segments := 12
	var hidden := func(p: Vector3) -> bool:
		for other in blobs.size():
			if other != index and p.distance_to(blobs[other][0]) < float(blobs[other][1]) * 0.9:
				return true
		return false
	var point := func(lat: float, lon: float) -> Vector3:
		var out := Vector3(sin(lat) * cos(lon), cos(lat), sin(lat) * sin(lon))
		var lump := 1.0 + 0.1 * sin(3.0 * lon + bumps.x) * sin(2.0 * lat + bumps.y) \
				+ 0.05 * sin(5.0 * lon + bumps.z)
		if out.y < 0.0:
			out.y *= 0.75
		return centre + out * radius * lump
	var normal := func(lat: float, lon: float) -> Vector3:
		var out := Vector3(sin(lat) * cos(lon), cos(lat), sin(lat) * sin(lon))
		var p: Vector3 = point.call(lat, lon)
		return (out * 0.4 + (p - middle).normalized() * 0.6).normalized()
	var deep := func(p: Vector3, n: Vector3) -> float:
		return (0.3 + 0.7 * clampf(p.distance_to(middle) / reach, 0.0, 1.0)) \
				* lerpf(0.5, 1.0, smoothstep(-0.6, 0.4, n.y))
	var repeats := maxi(2, roundi(radius * 16.0))
	var corner := func(lat: float, lon: float) -> Array:
		var p: Vector3 = point.call(lat, lon)
		var n: Vector3 = normal.call(lat, lon)
		return [p, n, Vector2(lon / TAU * repeats, lat / PI * repeats * 0.5), deep.call(p, n)]
	for r in rings:
		for s in segments:
			var lat0 := PI * r / rings
			var lat1 := PI * (r + 1) / rings
			var lon0 := TAU * s / segments
			var lon1 := TAU * (s + 1) / segments
			var corners := [corner.call(lat0, lon0), corner.call(lat0, lon1), corner.call(lat1, lon1),
					corner.call(lat1, lon0)]
			var all_hidden := true
			for c: Array in corners:
				all_hidden = all_hidden and hidden.call(c[0])
			if not all_hidden:
				_quad(tool, corners, 0.0, shade)
	## Hanging leaves, shingled down the lump from above its middle to under it.
	for lat: float in [0.3 * PI, 0.48 * PI, 0.64 * PI, 0.8 * PI]:
		var count := segments
		var slide := rng.randf()
		var leaf_repeats := maxi(2, roundi(radius * 14.0))
		var tips: Array[float] = []
		for _i in count:
			tips.append(rng.randf_range(0.75, 1.2))
		for i in count:
			var lon0 := TAU * i / count
			var lon1 := TAU * (i + 1) / count
			var root0: Vector3 = point.call(lat, lon0)
			var root1: Vector3 = point.call(lat, lon1)
			if hidden.call(root0) and hidden.call(root1):
				continue
			var corners := []
			for c: Array in [[lon0, root0, 0.0, i], [lon1, root1, 0.0, i + 1], [lon1, root1, 1.0, i + 1],
					[lon0, root0, 1.0, i]]:
				var n: Vector3 = normal.call(lat, c[0])
				var p: Vector3 = c[1]
				var u := float(c[3]) / count * leaf_repeats + slide
				if c[2] == 0.0:
					corners.append([p - n * radius * 0.04, n, Vector2(u, 0.0), deep.call(p, n) * 0.85])
					continue
				var down: Vector3 = (point.call(lat + 0.15, c[0]) as Vector3) - p
				var way := (down.normalized() + n * 0.55).normalized()
				var tip := p + way * radius * 0.42 * tips[int(c[3]) % count]
				corners.append([tip, n, Vector2(u, 1.0), deep.call(tip, n)])
			_quad(tool, corners, 1.0, shade)


## A palm: a ringed trunk curving up out of the sand, and a crown of long fronds, the higher ones
## reaching up and out, the lower drooping, with a few nuts under them.
static func _palm_mesh(shape: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(shape, 31)) ^ 0xA1A
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var height := rng.randf_range(0.78, 0.84)
	var bend_way := rng.randf() * TAU
	var bend := Vector3(cos(bend_way), 0.0, sin(bend_way)) * rng.randf_range(0.1, 0.2)
	var spine := func(s: float) -> Vector3:
		return bend * s * s + Vector3(0.0, lerpf(-0.06, height, s), 0.0)
	var rings := 12
	var sides := 8
	for ring in rings:
		for side in sides:
			var corners := []
			for c: Array in [[ring, side], [ring, side + 1], [ring + 1, side + 1], [ring + 1, side]]:
				var s := float(c[0]) / rings
				var at: Vector3 = spine.call(s)
				var axis: Vector3 = ((spine.call(s + 0.01) as Vector3) - at).normalized()
				var across := axis.cross(Vector3.FORWARD).normalized()
				var other := axis.cross(across)
				var angle: float = TAU * c[1] / sides
				var out := across * cos(angle) + other * sin(angle)
				## Swollen at the foot, slimmer up towards the crown.
				var r := lerpf(0.032, 0.022, s) + 0.02 * exp(-s / 0.05)
				corners.append([at + out * r, out, Vector2(float(c[1]) * 2.0 / sides, -s * height * 9.0),
						lerpf(0.5, 0.8, s)])
			_quad(tool, corners, 2.0, 0.5)
	var crown: Vector3 = spine.call(1.0)
	_ball(tool, crown + Vector3.UP * 0.01, 0.03, 2.0, 0.55, 0.3)
	for i in 3:
		var angle := TAU * i / 3.0 + rng.randf() * 0.5
		_ball(tool, crown + Vector3(cos(angle) * 0.028, -0.03, sin(angle) * 0.028), 0.021, 2.0, 0.15, 0.2)
	var fronds := rng.randi_range(8, 10)
	var turn := rng.randf() * TAU
	for i in fronds:
		var angle := turn + TAU * i / fronds + rng.randf_range(-0.2, 0.2)
		## Every other one higher, so the crown has an upper and a lower tier.
		var rise := rng.randf_range(0.55, 0.85) if i % 2 == 0 else rng.randf_range(0.1, 0.35)
		var length := rng.randf_range(0.36, 0.46)
		var droop := rng.randf_range(0.9, 1.3)
		_frond(tool, crown, angle, rise, length, droop, rng.randf())
	return _finish(tool)


## One frond: a midrib arching out from the crown and drooping at its end, with a strip of
## leaflets folded down either side of it.
static func _frond(tool: SurfaceTool, crown: Vector3, angle: float, rise: float, length: float,
		droop: float, shade: float) -> void:
	var way := Vector3(cos(angle), 0.0, sin(angle))
	var rib := func(s: float) -> Vector3:
		return crown + way * length * s * cos(rise * 0.5) \
				+ Vector3.UP * length * (s * sin(rise) - s * s * (sin(rise) * 0.6 + 0.35 * droop))
	var steps := 8
	var wide := length * 0.3
	var fold := 0.5
	for side: float in [-1.0, 1.0]:
		for j in steps:
			var corners := []
			for c: Array in [[j, 0.0], [j + 1, 0.0], [j + 1, 1.0], [j, 1.0]]:
				var s := float(c[0]) / steps
				var at: Vector3 = rib.call(s)
				var along: Vector3 = ((rib.call(minf(s + 0.02, 1.0)) as Vector3) - (rib.call(maxf(s - 0.02, 0.0)) as Vector3)).normalized()
				var flat := along.cross(Vector3.UP).normalized() * side
				var w := wide * pow(sin(PI * minf(0.06 + s * 0.96, 1.0)), 0.7)
				var tip := at + flat * w * cos(fold) - Vector3.UP * w * sin(fold)
				var n := along.cross(tip - at).normalized() if w > 0.0001 else Vector3.UP
				if n.y < 0.0:
					n = -n
				n = n.lerp(Vector3.UP, 0.3).normalized()
				var p: Vector3 = at if c[1] == 0.0 else tip
				## Toward the tip the strip narrows by cutting the leaflets short, not by squeezing them
				## (squeezed, they bunch into a chevron at the end).
				corners.append([p, n, Vector2(s * 1.5, float(c[1]) * w / wide), lerpf(0.5, 1.0, s) * (0.85 + 0.15 * float(c[1]))])
			_quad(tool, corners, 1.0, shade)


# --- textures ----------------------------------------------------------------------------------
## In the pines' format (PineTree._maps): red how light, green how high, alpha where there is leaf.

## A pointed leaf, widest in its middle, with a darker midrib.
static func _leaf(heights: PackedFloat32Array, lights: PackedFloat32Array, from: Vector2, to: Vector2,
		width: float, lift: float, light: float, wrap_down: bool) -> void:
	var size := PineTree.TEXTURE_SIZE
	var along := to - from
	var squared := maxf(along.length_squared(), 0.01)
	var low := Vector2i((from.min(to) - Vector2.ONE * width).floor())
	var high := Vector2i((from.max(to) + Vector2.ONE * width).ceil())
	for y in range(low.y, high.y + 1):
		if not wrap_down and (y < 0 or y >= size):
			continue
		for x in range(low.x, high.x + 1):
			var p := Vector2(x, y) - from
			var t := p.dot(along) / squared
			if t <= 0.0 or t >= 1.0:
				continue
			var half := width * pow(sin(PI * t), 0.7)
			var off := (p - along * t).length()
			if off >= half:
				continue
			var across := off / half
			var height := lift * 0.7 + (1.0 - across * across) * 0.3
			var index := posmod(y, size) * size + posmod(x, size)
			if height > heights[index]:
				heights[index] = height
				var shine := light * (0.7 + 0.3 * t) * (0.8 + 0.2 * (1.0 - across))
				lights[index] = clampf(shine * (0.75 if off < 0.8 else 1.0), 0.02, 1.0)


## Leaves: a solid mat of them overlapping (repeating both ways), or, `hanging`, sprigs of them
## hanging from the top edge with gaps between, for the edges of a crown.
static func draw_leaves(hanging: bool) -> Array:
	var size := PineTree.TEXTURE_SIZE
	var rng := RandomNumberGenerator.new()
	rng.seed = TEXTURE_SEED + (1 if hanging else 0)
	var heights := PackedFloat32Array()
	heights.resize(size * size)
	var lights := PackedFloat32Array()
	lights.resize(size * size)
	if not hanging:
		for _i in 170:
			var from := Vector2(rng.randf(), rng.randf()) * size
			var heading := Vector2.DOWN.rotated(rng.randf_range(-1.2, 1.2))
			var long := size * rng.randf_range(0.11, 0.16)
			_leaf(heights, lights, from, from + heading * long, long * rng.randf_range(0.26, 0.34),
					rng.randf(), rng.randf_range(0.4, 0.95), true)
		return PineTree._maps(heights, lights, false, 6.0)
	var sprigs := 11
	for i in sprigs:
		var start := Vector2((i + rng.randf_range(-0.3, 0.3)) * size / float(sprigs), rng.randf_range(-0.04, 0.06) * size)
		var heading := Vector2(rng.randf_range(-0.3, 0.3), 1.0).normalized()
		var long := size * rng.randf_range(0.45, 0.7)
		var lift := rng.randf_range(0.35, 0.6)
		PineTree._stroke(heights, lights, start, start + heading * long, 1.6, lift * 0.8, 0.25, false)
		var leaves := int(long / 22.0) + 1
		for k in leaves:
			var along := (k + 0.6) / leaves
			var base := start + heading * long * along
			for side: float in [-1.0, 1.0]:
				var leaf_way := heading.rotated(side * rng.randf_range(0.5, 0.95))
				var leaf_long := size * rng.randf_range(0.13, 0.18)
				var end := base + leaf_way * leaf_long
				if end.y > size - 4:
					continue
				_leaf(heights, lights, base, end, leaf_long * 0.3, lift + rng.randf_range(0.05, 0.35),
						rng.randf_range(0.45, 0.95), false)
		var end := start + heading * (long + size * 0.12)
		if end.y < size - 4:
			_leaf(heights, lights, start + heading * long, end, size * 0.045, lift + 0.3,
					rng.randf_range(0.5, 0.95), false)
	return PineTree._maps(heights, lights, true, 6.0)


## A frond's leaflets: long, broad, hanging from the midrib along the top edge and swept
## towards its tip (+u), with gaps between them.
static func draw_frond() -> Array:
	var size := PineTree.TEXTURE_SIZE
	var rng := RandomNumberGenerator.new()
	rng.seed = TEXTURE_SEED + 2
	var heights := PackedFloat32Array()
	heights.resize(size * size)
	var lights := PackedFloat32Array()
	lights.resize(size * size)
	var leaflets := 6
	for i in leaflets:
		var start := Vector2((i + rng.randf_range(-0.2, 0.2)) * size / float(leaflets), rng.randf_range(0.0, 4.0))
		var heading := Vector2(0.55, 1.0).normalized().rotated(rng.randf_range(-0.12, 0.12))
		var long := (size - 6.0 - start.y) / heading.y * rng.randf_range(0.8, 1.0)
		PineTree._stroke(heights, lights, start, start + heading * long, rng.randf_range(17.0, 19.0),
				rng.randf_range(0.4, 0.7), rng.randf_range(0.5, 0.9), false)
	## The midrib along the top.
	for x in size:
		for y in 3:
			heights[y * size + x] = 0.9
			lights[y * size + x] = 0.55
	return PineTree._maps(heights, lights, true, 5.0)


## A palm's trunk: rings of old leaf bases, each a ledge sloping back into the crack under the next.
static func draw_palm_bark() -> Array:
	var size := PineTree.TEXTURE_SIZE
	var heights := PackedFloat32Array()
	heights.resize(size * size)
	var lights := PackedFloat32Array()
	lights.resize(size * size)
	var grain := FastNoiseLite.new()
	grain.seed = TEXTURE_SEED
	grain.frequency = 0.9
	for x in size:
		## Sampled round a circle, so it repeats across.
		var angle := TAU * x / size
		var wobble := grain.get_noise_2d(cos(angle) * 1.2, sin(angle) * 1.2)
		var fibre := grain.get_noise_2d(cos(angle) * 9.0 + 40.0, sin(angle) * 9.0)
		for y in size:
			var ring := float(y) / size * 7.0 + wobble * 0.35 + 0.08 * sin(angle * 3.0)
			var f := ring - floorf(ring)
			var height := 0.15 + 0.75 * smoothstep(0.0, 0.18, f) * (1.0 - 0.55 * f) + fibre * 0.05
			var light := 0.3 + 0.45 * (1.0 - f) + fibre * 0.15
			if f < 0.05:
				height = 0.08
				light = 0.08
			heights[y * size + x] = height
			lights[y * size + x] = clampf(light, 0.03, 1.0)
	return PineTree._maps(heights, lights, false, 5.0)
