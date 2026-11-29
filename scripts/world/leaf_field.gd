class_name LeafField
extends Node3D

## A chunk's fallen leaves, in the fall: heaped piles here and there and a litter of loose ones.
##
## Every leaf is an instance in a MultiMesh (one per 8x8-tile block, so blocks out of sight are
## culled together): a cupped sheet with one of fifty photographed dry leaves on it -- birch,
## aspen, lime, dogwood; yellow, green, red and brown -- cut to that leaf's outline, with its
## own normal and roughness maps (art/leaves, packed by tools/pack_leaves.py).
## leaves.gdshader draws them, and makes them flutter as anything passes.
## Walking through them kicks them up: a kicked leaf is flung out and up, tumbles, drifts and
## settles somewhere new -- so a pile someone has run through stays run through. A sword swing
## or a fan's gust scatters them the same way, harder; fire burns them away.
##
## Like the grass, none of this is sent between machines. Every peer lays the same leaves from
## the seed and sees the same bodies move through them, so each scatters its own copy.

const GROUP := &"leaf_fields"
const BLOCK_TILES := 8
## Piles per chunk, and leaves to a pile.
const PILES := Vector2i(6, 11)
const PILE_LEAVES := 110
const PILE_RADIUS := 1.2
const PILE_HEIGHT := 0.6
## The ring of leaves round a broadleaf tree: how many are dropped for it; how far out its
## middle lies and how far the band reaches either side of that, as shares of the tree's
## height (so it lies under the edge of the crown); and how deep it is at its deepest.
const RING_LEAVES := 800
const RING_REACH := 0.45
const RING_WIDTH := 0.2
const RING_HEIGHT := 0.5
## Loose leaves: the chance an open tile has some, and how many.
const LITTER_CHANCE := 0.3
const LITTER_LEAVES := Vector2i(2, 5)
const LEAF_SCALE := Vector2(1.6, 2.4)
const DRAW_DISTANCE := 75.0
## Bodies moving slower than this are standing, and kick nothing.
const KICK_SPEED := 1.5
## How far round a body leaves are kicked, beyond its own width.
const KICK_REACH := 0.55
const GRAVITY := 5.5
const DRAG := 1.6
## Bodies further than this from every player on this machine kick nothing: nobody is looking.
const KICK_DISTANCE := 35.0
## The photographs have their own colours. Each leaf is tinted a little on top, so two of the
## same leaf side by side are not the same: paler, warmer, redder, browner.
const TINTS: Array[Color] = [
	Color(1.0, 1.0, 1.0), Color(1.08, 0.98, 0.84), Color(1.1, 0.88, 0.8),
	Color(0.84, 0.76, 0.66), Color(1.0, 1.04, 0.9), Color(0.92, 0.9, 0.86),
]

## The atlas (see tools/pack_leaves.py): how many leaves, how many of them are broad and so
## take two slots, and the slots across and down.
const LEAVES := 50
const BROAD := 20
const ATLAS_SLOTS := Vector2i(16, 5)
const ALBEDO := "res://art/leaves/leaves_albedo.png"
const DETAIL := "res://art/leaves/leaves_detail.png"
## A leaf's sheet, in metres, before it is scaled.
const SHEET := 0.26

static var _leaf_mesh: ArrayMesh
static var _material: ShaderMaterial

## Each: {"multimesh", "positions" (chunk-local), "floor" (ground height under each leaf),
## "basis" (Array[Basis]), "burnt" (PackedByteArray), "bounds" (Rect2)}
var _blocks: Array[Dictionary] = []
## Leaves in the air: [block index, leaf index, velocity, spin axis, spin rate].
var _flying: Array[Array] = []
## The same leaves, by block * 65536 + index, so a kick can skip one already in the air.
var _airborne: Dictionary = {}
## How many of the leaves lie in rings round trees.
var ringed := 0
var _rustle_wait: float = 0.0
var _time: float = 0.0
var _chunk: Chunk
## Leaves the wind may have in the air at once in one chunk (Wind): it would rather leave
## some on the ground than take the frame rate with it. A kick still lifts what it hits.
const WIND_FLYING := 450
## How hard a vortex's lift pulls a leaf up against its weight.
const WIND_LIFT := 2.6


static func material() -> ShaderMaterial:
	if _material == null:
		_material = ShaderMaterial.new()
		_material.shader = ComicLook.shader_for(preload("res://scripts/world/leaves.gdshader"))
		_material.set_shader_parameter("leaf_albedo", load(ALBEDO))
		_material.set_shader_parameter("leaf_detail", load(DETAIL))
		_material.set_shader_parameter("leaf_count", float(LEAVES))
		_material.set_shader_parameter("broad_count", float(BROAD))
		_material.set_shader_parameter("atlas_slots", Vector2(ATLAS_SLOTS))
		_material.set_shader_parameter("sheet", SHEET)
	return _material


static func apply_pushers(found: PackedVector4Array) -> void:
	GrassField.apply_pushers(material(), found)


## Lays piles and loose leaves across `chunk`'s open ground. Returns how many leaves.
func grow(chunk: Chunk, rng: RandomNumberGenerator) -> int:
	name = "Leaves"
	_chunk = chunk
	add_to_group(GROUP)
	var by_block := {}
	var total := 0
	var tiles := WorldGenerator.CHUNK_TILES
	## Piles first: a mound of leaves, deepest in the middle.
	var piles := rng.randi_range(PILES.x, PILES.y)
	var placed := 0
	for _attempt in piles * 20:
		if placed >= piles:
			break
		var x := rng.randi_range(2, tiles - 3)
		var z := rng.randi_range(2, tiles - 3)
		if not chunk.is_open_ground(x, z):
			continue
		placed += 1
		var centre := chunk.tile_surface(x, z)
		for _leaf in PILE_LEAVES:
			var reach := sqrt(rng.randf()) * PILE_RADIUS
			var angle := rng.randf() * TAU
			var mound := PILE_HEIGHT * (1.0 - (reach / PILE_RADIUS) * (reach / PILE_RADIUS))
			var at := centre + Vector3(cos(angle) * reach, mound * rng.randf_range(0.5, 1.0) + 0.02,
					sin(angle) * reach)
			## On the ground under the leaf, which a rounded-off corner may have lowered.
			var floor_y := chunk.ground_y(at)
			at.y += floor_y - centre.y
			_add(by_block, at, floor_y, _leaf_basis(rng, 0.7), rng)
			total += 1
	## Then the litter: a few loose leaves on a good share of the open ground.
	for z in tiles:
		for x in tiles:
			if rng.randf() >= LITTER_CHANCE or not chunk.is_open_ground(x, z):
				continue
			var centre := chunk.tile_surface(x, z)
			for _leaf in rng.randi_range(LITTER_LEAVES.x, LITTER_LEAVES.y):
				var at := centre + Vector3(rng.randf_range(-1.0, 1.0), 0.02 + rng.randf() * 0.02,
						rng.randf_range(-1.0, 1.0))
				var floor_y := chunk.ground_y(at)
				at.y += floor_y - centre.y
				_add(by_block, at, floor_y, _leaf_basis(rng, 0.2), rng)
				total += 1
	## And a ring round every broadleaf tree, of what it has dropped: a low bank under the edge
	## of its crown, thin by the trunk and ragged round the outside, heavier on one side.
	for tree: Array in chunk.broadleaves:
		var foot: Vector3 = tree[0]
		var ring := float(tree[1]) * RING_REACH
		var width := float(tree[1]) * RING_WIDTH
		var heavy := rng.randf() * TAU
		for _leaf in RING_LEAVES:
			var angle := rng.randf() * TAU
			## Up to half are thinned out on the light side, so no ring is an even hoop.
			var share := 0.72 + 0.28 * cos(angle - heavy)
			var across := rng.randf() + rng.randf() - 1.0
			var lift := rng.randf_range(0.4, 1.0)
			if rng.randf() > share:
				continue
			var reach := ring + across * width * (1.3 if across > 0.0 else 0.8)
			var at := foot + Vector3(cos(angle) * reach, 0.0, sin(angle) * reach)
			if not chunk.is_level_ground(at, foot.y):
				continue
			var floor_y := chunk.ground_y(at)
			at.y = floor_y + 0.02 + RING_HEIGHT * share * (1.0 - across * across) * lift
			_add(by_block, at, floor_y, _leaf_basis(rng, 0.5), rng)
			ringed += 1
			total += 1
	for key: Vector2i in by_block:
		_build_block(by_block[key])
	return total


func leaf_count() -> int:
	var count := 0
	for block in _blocks:
		count += (block["positions"] as PackedVector3Array).size()
	return count


func flying_count() -> int:
	return _flying.size()


func burnt_count() -> int:
	var count := 0
	for block in _blocks:
		count += (block["burnt"] as PackedByteArray).count(1)
	return count


## The highest any leaf in the field lies, chunk-local: the top of the tallest pile.
func highest_leaf() -> float:
	var top := -INF
	for block in _blocks:
		for at: Vector3 in block["positions"]:
			top = maxf(top, at.y)
	return top


## Flings the leaves within `reach` of `origin` (world space): outwards from it, along
## `direction`, and up, harder for a bigger `strength`. Returns how many were kicked.
func kick(origin: Vector3, reach: float, direction: Vector3, strength: float) -> int:
	var local := origin - global_position
	var flat_direction := Vector3(direction.x, 0.0, direction.z)
	if flat_direction.length_squared() > 0.0001:
		flat_direction = flat_direction.normalized()
	var count := 0
	for block_index in _blocks.size():
		var block: Dictionary = _blocks[block_index]
		if not (block["bounds"] as Rect2).grow(reach + 0.5).has_point(Vector2(local.x, local.z)):
			continue
		var positions: PackedVector3Array = block["positions"]
		var burnt: PackedByteArray = block["burnt"]
		for index in positions.size():
			if burnt[index] == 1:
				continue
			var offset := positions[index] - local
			if absf(offset.y) > 2.0:
				continue
			var flat := Vector3(offset.x, 0.0, offset.z)
			var distance := flat.length()
			if distance > reach:
				continue
			if _airborne.has(block_index * 65536 + index):
				continue
			var outward := flat / distance if distance > 0.001 else flat_direction
			var power := strength * (1.0 - distance / reach * 0.5) * randf_range(0.6, 1.2)
			var velocity := (outward * 0.9 + flat_direction * 0.6) * power \
					+ Vector3.UP * randf_range(0.5, 0.9) * power
			_airborne[block_index * 65536 + index] = true
			_flying.append([block_index, index, velocity,
					Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(),
					randf_range(6.0, 14.0)])
			count += 1
	if count > 4 and _rustle_wait <= 0.0:
		GameSfx.play_at(&"leaves", origin)
		_rustle_wait = 0.3
	return count


## The wind takes leaves within `reach` of `origin` off the ground, each with this `chance`:
## off they go with the wind where they lie, and a little up. Returns how many.
func lift(origin: Vector3, reach: float, chance: float, wind: Wind) -> int:
	var local := origin - global_position
	var count := 0
	for block_index in _blocks.size():
		if _flying.size() >= WIND_FLYING:
			break
		var block: Dictionary = _blocks[block_index]
		if not (block["bounds"] as Rect2).grow(reach + 0.5).has_point(Vector2(local.x, local.z)):
			continue
		var positions: PackedVector3Array = block["positions"]
		var burnt: PackedByteArray = block["burnt"]
		for index in positions.size():
			if burnt[index] == 1 or randf() > chance:
				continue
			var offset := positions[index] - local
			if absf(offset.y) > 3.0 or Vector2(offset.x, offset.z).length() > reach:
				continue
			if _airborne.has(block_index * 65536 + index):
				continue
			var blowing := wind.velocity_at(global_position + positions[index])
			var velocity := Vector3(blowing.x, 0.0, blowing.z) * randf_range(0.5, 0.9) \
					+ Vector3.UP * randf_range(1.2, 2.6)
			_airborne[block_index * 65536 + index] = true
			_flying.append([block_index, index, velocity,
					Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized(),
					randf_range(4.0, 10.0)])
			count += 1
			if _flying.size() >= WIND_FLYING:
				break
	return count


## The wind lifts leaves in every field near what it is lifting. Called a few times a second
## by GameWorld in the fall, round the players on this machine only.
static func lift_all(tree: SceneTree, wind: Wind, watchers: Array[Vector3]) -> int:
	var count := 0
	for spot: Array in wind.lifting():
		var at: Vector3 = spot[0]
		var near := false
		for watcher in watchers:
			near = near or Vector2(watcher.x - at.x, watcher.z - at.z).length() < KICK_DISTANCE
		if not near or float(spot[2]) <= 0.001:
			continue
		for field in _fields_near(tree, at, spot[1]):
			count += field.lift(at, spot[1], spot[2], wind)
	return count


## Burns the leaves within `reach` of `origin` away for good.
func burn(origin: Vector3, reach: float) -> int:
	var local := origin - global_position
	var count := 0
	for block in _blocks:
		if not (block["bounds"] as Rect2).grow(reach).has_point(Vector2(local.x, local.z)):
			continue
		var positions: PackedVector3Array = block["positions"]
		var burnt: PackedByteArray = block["burnt"]
		var multimesh: MultiMesh = block["multimesh"]
		for index in positions.size():
			if burnt[index] == 1:
				continue
			var offset := positions[index] - local
			if Vector2(offset.x, offset.z).length() > reach or absf(offset.y) > 2.5:
				continue
			burnt[index] = 1
			multimesh.set_instance_transform(index, Transform3D(Basis().scaled(Vector3.ZERO),
					positions[index]))
			count += 1
		block["burnt"] = burnt
	return count


## Kicks leaves in every field near `origin`. See kick().
static func kick_all(tree: SceneTree, origin: Vector3, reach: float, direction: Vector3,
		strength: float) -> int:
	var count := 0
	for field in _fields_near(tree, origin, reach):
		count += field.kick(origin, reach, direction, strength)
	return count


static func burn_all(tree: SceneTree, origin: Vector3, reach: float) -> int:
	var count := 0
	for field in _fields_near(tree, origin, reach):
		count += field.burn(origin, reach)
	return count


## Every moving body near a player on this machine kicks the leaves around its feet. Called once
## a physics frame by GameWorld in the fall.
static func kick_from_bodies(tree: SceneTree) -> void:
	if tree.get_first_node_in_group(GROUP) == null:
		return
	var watchers: Array[Vector3] = []
	for pid in PlayerRegistry.local_pids():
		var body := PlayerRegistry.body_of(pid) as Node3D
		if body != null:
			watchers.append(body.global_position)
	for node in tree.get_nodes_in_group("combatants"):
		var body := node as Combatant
		if body == null or body.is_dead:
			continue
		var planar := Vector3(body.velocity.x, 0.0, body.velocity.z)
		if planar.length() < KICK_SPEED:
			continue
		var near := false
		for at in watchers:
			if at.distance_squared_to(body.global_position) < KICK_DISTANCE * KICK_DISTANCE:
				near = true
				break
		if near:
			kick_all(tree, body.global_position, body.hit_radius + KICK_REACH, planar,
					clampf(planar.length() * 0.45, 1.5, 6.0))


func _physics_process(delta: float) -> void:
	_time += delta
	_rustle_wait = maxf(0.0, _rustle_wait - delta)
	if _flying.is_empty():
		return
	var landed: Array[int] = []
	var wind := Wind.current
	var size := WorldGenerator.CHUNK_SIZE
	for slot in _flying.size():
		var leaf: Array = _flying[slot]
		var block: Dictionary = _blocks[leaf[0]]
		var index: int = leaf[1]
		var velocity: Vector3 = leaf[2]
		velocity.y -= GRAVITY * delta
		## Leaves fall slowly and sideways: strong drag, and a flutter back and forth.
		velocity.x -= velocity.x * DRAG * delta
		velocity.z -= velocity.z * DRAG * delta
		velocity.y = maxf(velocity.y, -2.2)
		var flutter := Vector3(sin(_time * 7.0 + index), 0.0, cos(_time * 6.0 + index * 1.7)) * 0.5
		var positions: PackedVector3Array = block["positions"]
		var floors: PackedFloat32Array = block["floor"]
		if wind != null:
			## Carried by the wind rather than slowed to a stop: dragged towards its speed, and
			## lifted where a vortex lifts.
			var blowing := wind.velocity_at(global_position + positions[index],
					global_position.y + floors[index])
			velocity.x += blowing.x * DRAG * delta
			velocity.z += blowing.z * DRAG * delta
			velocity.y += blowing.y * WIND_LIFT * delta
			velocity.y = minf(velocity.y, 4.0)
		var at := positions[index] + (velocity + flutter) * delta
		if wind != null and _chunk != null:
			## Kept to its own chunk, on the ground that is under it now.
			at.x = clampf(at.x, 0.05, size - 0.05)
			at.z = clampf(at.z, 0.05, size - 0.05)
			floors[index] = _chunk.ground_y(Vector3(at.x, 0.0, at.z))
			block["floor"] = floors
		var basis: Basis = (block["basis"] as Array)[index]
		basis = basis.rotated(leaf[3], float(leaf[4]) * delta).orthonormalized()
		if at.y <= floors[index] + 0.02 and velocity.y < 0.0:
			## Down. It lies flat where it fell, a little scattered.
			at.y = floors[index] + 0.02 + randf() * 0.03
			basis = Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * basis.get_scale().x)
			landed.append(slot)
		leaf[2] = velocity
		positions[index] = at
		block["positions"] = positions
		(block["basis"] as Array)[index] = basis
		(block["multimesh"] as MultiMesh).set_instance_transform(index, Transform3D(basis, at))
	landed.reverse()
	for slot in landed:
		var leaf: Array = _flying[slot]
		_airborne.erase(int(leaf[0]) * 65536 + int(leaf[1]))
		_flying.remove_at(slot)


static func _fields_near(tree: SceneTree, origin: Vector3, reach: float) -> Array[LeafField]:
	var out: Array[LeafField] = []
	for node in tree.get_nodes_in_group(GROUP):
		var field := node as LeafField
		var middle := field.global_position + Vector3.ONE * WorldGenerator.CHUNK_SIZE * 0.5
		if Vector2(middle.x - origin.x, middle.z - origin.z).length() \
				<= WorldGenerator.CHUNK_SIZE * 0.75 + reach:
			out.append(field)
	return out


func _leaf_basis(rng: RandomNumberGenerator, tilt: float) -> Basis:
	var basis := Basis(Vector3.UP, rng.randf() * TAU)
	basis = basis.rotated(Vector3(rng.randf_range(-1, 1), 0.0, rng.randf_range(-1, 1)).normalized(),
			rng.randf_range(-tilt, tilt))
	return basis.scaled(Vector3.ONE * rng.randf_range(LEAF_SCALE.x, LEAF_SCALE.y))


func _add(by_block: Dictionary, at: Vector3, ground: float, basis: Basis,
		rng: RandomNumberGenerator) -> void:
	var key := Vector2i(int(at.x / (BLOCK_TILES * ChunkMesher.TILE_SIZE)),
			int(at.z / (BLOCK_TILES * ChunkMesher.TILE_SIZE)))
	if not by_block.has(key):
		by_block[key] = []
	(by_block[key] as Array).append([at, ground, basis, leaf_look(rng)])


## A leaf's instance data: its tint, and in alpha which leaf of the atlas it is and how it curls
## (see the shader).
static func leaf_look(rng: RandomNumberGenerator) -> Color:
	var look := TINTS[rng.randi_range(0, TINTS.size() - 1)] * rng.randf_range(0.85, 1.1)
	look.a = (rng.randi_range(0, LEAVES - 1) + rng.randf_range(0.05, 0.95)) / LEAVES
	return look


func _build_block(leaves: Array) -> void:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = _leaf()
	multimesh.instance_count = leaves.size()
	var positions := PackedVector3Array()
	var floors := PackedFloat32Array()
	var bases: Array = []
	for index in leaves.size():
		var leaf: Array = leaves[index]
		multimesh.set_instance_transform(index, Transform3D(leaf[2], leaf[0]))
		multimesh.set_instance_custom_data(index, leaf[3])
		positions.append(leaf[0])
		floors.append(leaf[1])
		bases.append(leaf[2])
	var burnt := PackedByteArray()
	burnt.resize(leaves.size())
	_blocks.append({"multimesh": multimesh, "positions": positions, "floor": floors,
			"basis": bases, "burnt": burnt, "bounds": GrassField.bounds_of(positions)})
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.material_override = material()
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.visibility_range_end = DRAW_DISTANCE
	add_child(instance)


## One leaf, lying flat: a sheet SHEET metres square, folded a little along its midrib and
## cupped, tip towards -z. leaves.gdshader lays one leaf of the atlas over it, cuts it to that
## leaf's outline, and narrows the sheet for a narrow leaf.
static func _leaf() -> ArrayMesh:
	if _leaf_mesh != null:
		return _leaf_mesh
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns := 4
	var rows := 4
	var points: Array = []
	for row in rows + 1:
		for column in columns + 1:
			var u := float(column) / columns
			var v := float(row) / rows
			var across := (u - 0.5) * 2.0
			## Folded along the middle, its sides and both ends lifting.
			var lift := 0.014 * (1.0 - absf(across)) + 0.012 * across * across \
					+ 0.016 * (v - 0.45) * (v - 0.45) * 4.0
			points.append([Vector3(across * SHEET * 0.5, lift, (0.5 - v) * SHEET), Vector2(u, v)])
	for row in rows:
		for column in columns:
			var corner := row * (columns + 1) + column
			for index: int in [corner, corner + columns + 1, corner + 1,
					corner + 1, corner + columns + 1, corner + columns + 2]:
				surface.set_uv(points[index][1])
				surface.add_vertex(points[index][0])
	surface.index()
	surface.generate_normals()
	_leaf_mesh = surface.commit()
	return _leaf_mesh


## Where leaf number `leaf` is in the atlas, in pixels of an atlas `size` across and down. The
## broad leaves come first, two slots wide each; the narrow ones after, one slot each. (The
## shader does the same sum.)
static func leaf_region(leaf: int, size: Vector2i) -> Rect2i:
	var narrow := leaf >= BROAD
	var slot := BROAD * 2 + (leaf - BROAD) if narrow else leaf * 2
	var slot_size := Vector2i(size.x / ATLAS_SLOTS.x, size.y / ATLAS_SLOTS.y)
	return Rect2i(Vector2i(slot % ATLAS_SLOTS.x, slot / ATLAS_SLOTS.x) * slot_size,
			Vector2i(slot_size.x * (1 if narrow else 2), slot_size.y))
