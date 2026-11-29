class_name PineTree
extends RefCounted

## Pine trees made in code: a bark trunk and one to three layers of boughs, with needle and bark
## textures and their normal maps drawn here too (no image files). They stand wherever the biome
## tables ask for one of the kits' conifers (see is_pine).
##
## A layer is a drooping, lobed skirt rather than a cone, and rows of needle fringe -- strips with
## the needles cut out of them -- grow out of it and past its rim, so the outline is needles.
##
## Everything is shared: one Kit holds the meshes, textures and materials, and is kept alive by the
## trees that use it, so nothing is left over when the last one goes.

enum Look { GREEN, GOLD, SNOW }

const LAYERS_MAX := 3
## Different meshes for each number of layers.
const SHAPES := 3
const SEGMENTS := 20
const ROWS := 3
## How far down a layer its skirt is solid. The rest is cut out, like the fringes.
const SKIRT := 0.8
const TEXTURE_SIZE := 256
const TEXTURE_SEED := 4171

## The kits' conifers, and how tall each stands in its own units: a pine in its place is the same.
const STANDS_FOR: Dictionary = {
	"kenney_survival-kit/tree": 1.41,
	"kenney_survival-kit/tree-tall": 1.71,
	"kenney_survival-kit/tree-autumn": 1.41,
	"kenney_survival-kit/tree-autumn-tall": 1.71,
	"kenney_platformer-kit-2/tree-pine-snow": 2.0,
	"kenney_fantasy-town-kit_2/tree": 2.41,
}

static var _kit: WeakRef


## The meshes, textures and materials every pine shares.
class Kit extends RefCounted:
	var meshes: Array = []
	## One for each Look.
	var materials: Array[ShaderMaterial] = []


static func _key(path: String) -> String:
	return path.trim_prefix(BiomeLibrary.PROP_ROOT).get_slice("/", 0) + "/" + path.get_file().get_basename()


## Whether a prop of the biome tables is one of the conifers these replace.
static func is_pine(path: String) -> bool:
	return STANDS_FOR.has(_key(path))


## How tall a prop's pine is before the prop's own scale.
static func height_of(path: String) -> float:
	return STANDS_FOR[_key(path)]


static func look_of(path: String, season: Season.Kind = Season.current) -> Look:
	var key := _key(path)
	if key.contains("snow") or season == Season.Kind.WINTER:
		return Look.SNOW
	if key.contains("autumn") or season == Season.Kind.FALL:
		return Look.GOLD
	return Look.GREEN


## A pine one unit tall, rooted at its origin. `pick` is any number; it decides which one.
static func make(look: Look, pick: int) -> MeshInstance3D:
	var kit := _shared()
	var node := MeshInstance3D.new()
	node.name = "Pine"
	## More than one layer is commoner than one.
	var layers: int = [1, 2, 2, 3, 3, 3][posmod(pick, 6)]
	node.mesh = kit.meshes[(layers - 1) * SHAPES + posmod(pick / 6, SHAPES)]
	node.material_override = kit.materials[look]
	node.set_meta("kit", kit)
	node.set_meta("layers", layers)
	return node


## A prop's pine, as tall as the kit's own tree times its scale.
static func stand_in(path: String, scale: float, pick: int) -> MeshInstance3D:
	var node := make(look_of(path), pick)
	node.scale = Vector3.ONE * scale * height_of(path)
	return node


static func _shared() -> Kit:
	var kit: Kit = _kit.get_ref() if _kit != null else null
	if kit != null:
		return kit
	kit = Kit.new()
	for layers in range(1, LAYERS_MAX + 1):
		for shape in SHAPES:
			kit.meshes.append(build_mesh(layers, shape))
	var needles := draw_needles(false)
	var fringe := draw_needles(true)
	var bark := draw_bark()
	## Each look's needles in shade and at their tips, and how much snow lies on it.
	var looks := [
		[Color(0.05, 0.16, 0.1), Color(0.24, 0.45, 0.18), 0.0],
		[Color(0.2, 0.07, 0.02), Color(0.86, 0.46, 0.1), 0.0],
		[Color(0.04, 0.11, 0.1), Color(0.2, 0.36, 0.22), 1.0],
	]
	for look: Array in looks:
		var material := ShaderMaterial.new()
		material.shader = ComicLook.shader_for(preload("res://scripts/world/pine.gdshader"))
		for maps: Array in [["mat", needles], ["fringe", fringe], ["bark", bark]]:
			material.set_shader_parameter(maps[0] + "_map", maps[1][0])
			material.set_shader_parameter(maps[0] + "_normal_map", maps[1][1])
		material.set_shader_parameter("dark_color", look[0])
		material.set_shader_parameter("light_color", look[1])
		material.set_shader_parameter("snow", look[2])
		if ComicLook.enabled:
			material.set_shader_parameter("rim_strength_comic", 0.0)
			material.set_shader_parameter("relief_is_normal", false)
			ComicLook.embolden(material)
			## Less of the needles' relief in each tone, or it drowns out the bands.
			material.set_shader_parameter("relief_shade", 0.4)
			material.set_shader_parameter("shade_steps", 3.0)
		kit.materials.append(material)
	_kit = weakref(kit)
	return kit


# --- mesh ------------------------------------------------------------------------------------

## Vertices carry COLOR.r: how deep in the tree (0 under the layer above, 1 out at the tips),
## COLOR.g: each bough's own shade, UV2.x: 0 on a skirt, 1 on fringe, 2 on the trunk.
## All one surface, so a tree is one draw call.
static func build_mesh(layers: int, shape: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(layers, shape)) ^ 0x91E5
	var lean := Vector3(rng.randf_range(-0.02, 0.02), 0.0, rng.randf_range(-0.02, 0.02))
	var leaves := SurfaceTool.new()
	leaves.begin(Mesh.PRIMITIVE_TRIANGLES)
	var clear := rng.randf_range(0.16, 0.22)
	var widest: float = [0.2, 0.22, 0.24][layers - 1] * rng.randf_range(0.92, 1.1)
	## The layers sit well down over one another: each runs on up inside the next, so that where the
	## next one's rim hangs it is still broad, and the tree reads as one shape with breaks in it.
	var span := 1.0 - clear
	var rise: float = [0.0, 0.36, 0.27][layers - 1]
	for layer in layers:
		var bottom := clear + span * rise * layer
		var top: float = 1.0 if layer == layers - 1 else clear + span * [0.0, 0.84, 0.72 + 0.17 * layer][layers - 1]
		var radius := widest * (1.0 - 0.78 * rise * layer)
		var covered := 1.0 if layer == layers - 1 else bottom + span * rise
		_layer(leaves, rng, bottom, top, radius, lean, covered)
	_trunk(leaves, rng, clear + 0.22, lean)
	leaves.index()
	leaves.generate_tangents()
	var mesh := leaves.commit()
	## Room for the sway.
	mesh.custom_aabb = mesh.get_aabb().grow(0.04)
	return mesh


static func _trunk(tool: SurfaceTool, rng: RandomNumberGenerator, top: float, lean: Vector3) -> void:
	var sides := 10
	var rings: Array[float] = [-0.06, 0.0, 0.03, 0.08, 0.16, top]
	var turn := rng.randf() * TAU
	var place := func(ring: int, side: int) -> Array:
		var y: float = rings[ring]
		var angle := TAU * side / sides
		## Roots spread where it meets the ground.
		var flare := 0.026 * exp(-maxf(y, 0.0) / 0.03)
		var radius := lerpf(0.034, 0.018, clampf(y / top, 0.0, 1.0)) \
				+ flare * (0.65 + 0.35 * sin(angle * 4.0 + turn))
		var out := Vector3(cos(angle), 0.0, sin(angle))
		return [out * radius + Vector3(0.0, y, 0.0) + lean * y * y,
				(out + Vector3.UP * flare * 12.0).normalized(),
				Vector2(side * 3.0 / sides, -y * 8.0)]
	for ring in rings.size() - 1:
		for side in sides:
			var corners := [place.call(ring, side), place.call(ring, side + 1),
					place.call(ring + 1, side + 1), place.call(ring + 1, side)]
			for i in [0, 1, 2, 0, 2, 3]:
				tool.set_color(Color(1.0 - 0.6 * smoothstep(0.1, top, rings[ring]), 0.5, 0.0))
				_vertex(tool, corners[i], 2.0)


static func _vertex(tool: SurfaceTool, corner: Array, kind: float) -> void:
	tool.set_normal(corner[1])
	tool.set_uv(corner[2])
	tool.set_uv2(Vector2(kind, 0.0))
	tool.add_vertex(corner[0])


## One layer: its skirt, the underside of it, and the fringes growing from it. What is above
## `covered` is inside the layer above, and grows none.
static func _layer(tool: SurfaceTool, rng: RandomNumberGenerator, bottom: float, top: float,
		radius: float, lean: Vector3, covered: float) -> void:
	var tall := top - bottom
	## Its boughs: how far each reaches and droops, around the tree.
	var boughs := rng.randi_range(8, 10)
	var reach: Array[float] = []
	var shade: Array[float] = []
	for _i in boughs:
		reach.append(rng.randf_range(0.82, 1.12))
		shade.append(rng.randf())
	var phase := rng.randf() * TAU
	## The bough at an angle: [how far it reaches, how near its middle (0-1), its shade].
	var bough := func(angle: float) -> Array:
		var at := fposmod(angle + phase, TAU) / TAU * boughs
		var index := int(at) % boughs
		var across := at - floorf(at)
		return [reach[index], sqrt(maxf(sin(across * PI), 0.0)), shade[index]]
	## Where the skirt is, `t` from its tip (0) to its rim (1).
	var at_point := func(angle: float, t: float) -> Vector3:
		var b: Array = bough.call(angle)
		var lobe: float = lerpf(1.0, float(b[0]) * lerpf(0.76, 1.06, b[1]), smoothstep(0.1, 1.0, t))
		## Steep by the trunk, sweeping out towards the rim, where the boughs hang at their tips.
		var r := radius * lerpf(t, t * t, 0.3) * lobe
		var y := top - tall * t * (1.0 - 0.07 * t) - tall * 0.07 * t * t * t * (b[1] as float)
		return Vector3(cos(angle) * r, y, sin(angle) * r) + lean * y * y
	var normal_at := func(angle: float, t: float) -> Vector3:
		var a: Vector3 = at_point.call(angle + 0.06, t) - at_point.call(angle - 0.06, t)
		var d: Vector3 = at_point.call(angle, t + 0.04) - at_point.call(angle, maxf(t - 0.04, 0.0))
		var n := d.cross(a).normalized() if a.length() > 0.0001 else Vector3.UP
		var out := Vector3(cos(angle), 0.55, sin(angle)).normalized()
		if n.dot(out) < 0.0:
			n = -n
		return n.lerp(out, 0.4).normalized()
	var skin := func(angle: float, t: float) -> Array:
		return [at_point.call(angle, t), normal_at.call(angle, t),
				Vector2(angle / TAU * 5.0, t * tall * 5.0)]
	var inside := func(angle: float, t: float) -> Array:
		var p: Vector3 = at_point.call(angle, SKIRT)
		var foot := bottom + tall * 0.12
		p = Vector3(0.0, foot, 0.0).lerp(p, t) + lean * foot * foot * (1.0 - t)
		return [p, Vector3(cos(angle) * 0.4, -0.9, sin(angle) * 0.4), Vector2(angle / TAU * 5.0, t)]
	for s in SEGMENTS:
		var a0 := TAU * s / SEGMENTS
		var a1 := TAU * (s + 1) / SEGMENTS
		for row in ROWS:
			var t0 := SKIRT * row / ROWS
			var t1 := SKIRT * (row + 1) / ROWS
			_quad(tool, [skin.call(a0, t0), skin.call(a1, t0), skin.call(a1, t1), skin.call(a0, t1)],
					[0.3 + t0 * 0.4, 0.3 + t1 * 0.4], bough.call(a0)[2], bough.call(a1)[2], 0.0)
		var edge: Array = []
		for c: Array in [[a0, SKIRT, 0.0], [a1, SKIRT, 0.0], [a1, 1.06, 0.95], [a0, 1.06, 0.95]]:
			edge.append([at_point.call(c[0], c[1]), normal_at.call(c[0], minf(c[1], 1.0)),
					Vector2(c[0] / TAU * 7.0, c[2])])
		_quad(tool, edge, [0.65, 0.9], bough.call(a0)[2], bough.call(a1)[2], 1.0)
		_quad(tool, [inside.call(a0, 0.0), inside.call(a1, 0.0), inside.call(a1, 1.0), inside.call(a0, 1.0)],
				[0.0, 0.22], 0.5, 0.5, 0.0)
	## Fringes: [where it grows from, how long, how much it stands out from the skirt].
	## One every so often all the way down, however tall the layer, and one hanging under its rim.
	var fringes: Array = []
	var rows := clampi(roundi(tall / 0.062), 5, 11)
	for row in rows:
		var t := lerpf(0.06, 0.93, float(row) / (rows - 1))
		if top - tall * t > covered + 0.06:
			continue
		fringes.append([t, lerpf(0.2, 0.3, t), lerpf(0.62, 0.35, t)])
	fringes.append([0.93, 0.24, -0.45])
	for f: Array in fringes:
		var t: float = f[0]
		var count := SEGMENTS
		var slide := rng.randf()
		var repeats := maxi(2, roundi(lerpf(2.0, 7.0, t)))
		var ends: Array[Vector2] = []
		for _i in count:
			ends.append(Vector2(rng.randf_range(0.65, 1.25), rng.randf_range(-0.35, 0.35)))
		var root := func(i: int) -> Array:
			var angle := TAU * i / count
			return [at_point.call(angle, t), normal_at.call(angle, t),
					Vector2(float(i) / count * repeats + slide, 0.0)]
		var tip := func(i: int) -> Array:
			var angle := TAU * i / count
			var p: Vector3 = at_point.call(angle, t)
			var n: Vector3 = normal_at.call(angle, t)
			var down: Vector3 = (at_point.call(angle, t + 0.02) as Vector3) - p
			var end := ends[i % count]
			var way := (down.normalized() + n * (float(f[2]) + end.y)).normalized()
			## Long as the layer allows, and no longer than the boughs are by its tip.
			var long: float = minf(f[1] * tall, 0.085) * end.x * lerpf(0.55, 1.0, t)
			return [p + way * long, n, Vector2(float(i) / count * repeats + slide, 1.0)]
		for i in count:
			var deep: float = 0.15 if f[2] < 0.0 else 0.35 + t * 0.15
			var tips: float = 0.5 if f[2] < 0.0 else 0.8 + t * 0.2
			_quad(tool, [root.call(i), root.call(i + 1), tip.call(i + 1), tip.call(i)], [deep, tips],
					bough.call(TAU * i / count)[2], bough.call(TAU * (i + 1) / count)[2], 1.0)
	## The tip: a little spray of sprigs standing up out of it, so it ends in needles, not a point.
	for i in 4:
		var angle := TAU * i / 4.0 + phase
		var side := Vector3(-sin(angle), 0.0, cos(angle)) * 0.016
		var out := Vector3(cos(angle), 0.0, sin(angle))
		var base := Vector3(0.0, top - tall * 0.04 - 0.012, 0.0) + lean * top * top
		var end := base + Vector3.UP * 0.055 + out * 0.012
		var n := (out + Vector3.UP * 0.6).normalized()
		var u := i * 0.29
		_quad(tool, [[base - side, n, Vector2(u, 0.15)], [base + side, n, Vector2(u + 0.25, 0.15)],
				[end + side * 0.8, n, Vector2(u + 0.25, 0.95)], [end - side * 0.8, n, Vector2(u, 0.95)]],
				[0.6, 1.0], 0.6, 0.6, 1.0)


static func _quad(tool: SurfaceTool, corners: Array, deep: Array, shade0: float, shade1: float,
		fringe: float) -> void:
	for i in [0, 1, 2, 0, 2, 3]:
		tool.set_color(Color(deep[0] if i < 2 else deep[1], shade0 if i == 0 or i == 3 else shade1, 0.0))
		_vertex(tool, corners[i], fringe)


# --- textures --------------------------------------------------------------------------------

## Draws sprigs of needles and gives [surface map, normal map]. The surface map's red is how light
## it is, green its height, alpha where there is needle. A `fringe` hangs from the top edge and is
## see-through between its needles; otherwise it is a solid mat of them. Both repeat across, and
## the mat down as well.
static func draw_needles(fringe: bool) -> Array:
	var size := TEXTURE_SIZE
	var rng := RandomNumberGenerator.new()
	rng.seed = TEXTURE_SEED + (1 if fringe else 0)
	var heights := PackedFloat32Array()
	heights.resize(size * size)
	var lights := PackedFloat32Array()
	lights.resize(size * size)
	## Sprigs: a twig heading down the sheet with needles off both sides of it.
	var sprigs := 17 if fringe else 46
	for i in sprigs:
		var start := Vector2((i + rng.randf_range(-0.4, 0.4)) * size / float(sprigs),
				rng.randf_range(-0.06, 0.12) * size) if fringe \
				else Vector2(rng.randf(), rng.randf()) * size
		var heading := Vector2(rng.randf_range(-0.28, 0.28), 1.0).normalized()
		var long := size * (rng.randf_range(0.42, 0.72) if fringe else rng.randf_range(0.25, 0.4))
		var lift := rng.randf_range(0.35, 0.65)
		var bright := rng.randf_range(0.45, 0.85)
		_stroke(heights, lights, start, start + heading * long, 2.6, lift, bright * 0.5, not fringe)
		var needles := int(long / 4.5)
		for k in needles:
			var along := (k + rng.randf()) / needles
			var base := start + heading * long * along
			for side: float in [-1.0, 1.0]:
				var way := heading.rotated(side * rng.randf_range(0.35, 0.75))
				var reach := size * rng.randf_range(0.09, 0.14) * lerpf(1.0, 0.65, along)
				var end := base + way * reach
				if fringe and end.y > size - 3:
					continue
				_stroke(heights, lights, base, end, 2.1, lift + rng.randf_range(0.05, 0.3),
						bright + rng.randf_range(-0.2, 0.2), not fringe)
	return _maps(heights, lights, fringe, 7.0)


## A needle: a stroke that tapers to its end, round across, over whatever it stands higher than.
static func _stroke(heights: PackedFloat32Array, lights: PackedFloat32Array, from: Vector2,
		to: Vector2, width: float, lift: float, light: float, wrap_down: bool) -> void:
	var size := TEXTURE_SIZE
	var along := to - from
	var squared := maxf(along.length_squared(), 0.01)
	var low := Vector2i((from.min(to) - Vector2.ONE * width).floor())
	var high := Vector2i((from.max(to) + Vector2.ONE * width).ceil())
	for y in range(low.y, high.y + 1):
		if not wrap_down and (y < 0 or y >= size):
			continue
		for x in range(low.x, high.x + 1):
			var p := Vector2(x, y) - from
			var t := clampf(p.dot(along) / squared, 0.0, 1.0)
			var half := width * (1.0 - 0.65 * t)
			var off := (p - along * t).length()
			if off >= half:
				continue
			var round := 1.0 - off * off / (half * half)
			var height := lift * 0.75 + round * 0.25
			var index := posmod(y, size) * size + posmod(x, size)
			if height > heights[index]:
				heights[index] = height
				lights[index] = clampf(light * (0.6 + 0.4 * t) * (0.75 + 0.25 * round), 0.02, 1.0)


## Bark: tall plates with deep cracks between them.
static func draw_bark() -> Array:
	var size := TEXTURE_SIZE
	var rng := RandomNumberGenerator.new()
	rng.seed = TEXTURE_SEED + 9
	var heights := PackedFloat32Array()
	heights.resize(size * size)
	var lights := PackedFloat32Array()
	lights.resize(size * size)
	heights.fill(0.12)
	lights.fill(0.1)
	var grain := FastNoiseLite.new()
	grain.seed = TEXTURE_SEED
	grain.frequency = 0.06
	var columns := 9
	for column in columns:
		var y := rng.randf() * size
		var finish := y + size
		while y < finish - 8.0:
			var tall := minf(rng.randf_range(34.0, 80.0), finish - y)
			var middle := Vector2((column + 0.5 + rng.randf_range(-0.15, 0.15)) * size / columns, y + tall * 0.5)
			var half := Vector2(size / float(columns) * rng.randf_range(0.42, 0.58), tall * 0.5 - 1.5)
			var light := rng.randf_range(0.4, 0.8)
			var lift := rng.randf_range(0.5, 0.75)
			for py in range(int(middle.y - half.y), int(middle.y + half.y) + 1):
				for px in range(int(middle.x - half.x) - 2, int(middle.x + half.x) + 3):
					var rough := grain.get_noise_2d(px * 2.0, py * 0.7)
					var d := Vector2((px - middle.x) / half.x, (py - middle.y) / half.y)
					var edge := 1.0 - pow(absf(d.x), 3.0) - pow(absf(d.y), 5.0) + rough * 0.35
					if edge <= 0.0:
						continue
					var height := lift * minf(edge * 2.5, 1.0) + rough * 0.12
					var index := posmod(py, size) * size + posmod(px, size)
					if height > heights[index]:
						heights[index] = height
						lights[index] = clampf(light * (0.5 + 0.5 * minf(edge * 2.0, 1.0)) + rough * 0.25, 0.05, 1.0)
			y += tall
	return _maps(heights, lights, false, 6.0)


static func _maps(heights: PackedFloat32Array, lights: PackedFloat32Array, cut_out: bool,
		depth: float) -> Array:
	var size := TEXTURE_SIZE
	var surface := PackedByteArray()
	surface.resize(size * size * 4)
	var bump := PackedByteArray()
	bump.resize(size * size)
	for index in size * size:
		var height := clampi(int(heights[index] * 255.0), 0, 255)
		surface[index * 4] = clampi(int(lights[index] * 255.0), 0, 255)
		surface[index * 4 + 1] = height
		surface[index * 4 + 3] = 255 if not cut_out or height > 0 else 0
		bump[index] = height
	var image := Image.create_from_data(size, size, false, Image.FORMAT_RGBA8, surface)
	image.generate_mipmaps()
	var normal := Image.create_from_data(size, size, false, Image.FORMAT_L8, bump)
	normal.convert(Image.FORMAT_RGBA8)
	normal.bump_map_to_normal_map(depth)
	normal.generate_mipmaps(true)
	return [ImageTexture.create_from_image(image), ImageTexture.create_from_image(normal)]
