class_name Duck
extends Pickup

## A rubber duck bobbing down the river (RiverDucks sends one now and then). It rides the
## current from tile to tile, kept off the banks, turns to face the way it is going, rocks on
## the water and drops down a waterfall with it. Anyone who reaches it -- from the bank, on a
## raft, or by fetching it with the boomerang or the hookshot -- takes it, for a few gems' worth.
##
## Like every pickup the host decides it was taken and tells everyone (Pickup._collect). Each
## machine floats its own copy down the same river from the same place, so the copies keep
## together closely enough; only the host's is checked for reaching anyone. Ducks are not saved.

const GROUP := &"ducks"
const MODEL := "res://art/duck/duck.glb"
const TEXTURE := "res://art/duck/texture.png"
## The model is about two metres tall; drawn this much of that (about 0.8 m, to be seen from
## the high view).
const SCALE := 0.38
## How fast the current carries it (metres a second), against the raft's 2.5.
const DRIFT := 1.6
## How hard it is drawn back towards the middle of the tile it is on, across the flow.
const CENTRING := 0.7
## How quickly it takes up the current, and settles to the water's height (per second).
const EASE := 1.5
const SETTLE := 5.0
## Near enough to take it: further than a coin, since it is out on the water.
const REACH := 2.6
## Its worth, in gold.
const WORTH := 10
## How long it floats before it is gone, and how long it lasts once it is out of the water
## (set down on the bank by a boomerang, say, or run aground) if nobody takes it.
const FLOATS := 240.0
const ASHORE := 2.5

var velocity := Vector3.ZERO
var _ashore := 0.0
var _model: Node3D


## Puts it on the water at `at`.
func launch(at: Vector3) -> void:
	add_to_group(GROUP)
	kind = Kind.DUCK
	amount = WORTH
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_position = at
	_base_height = at.y
	_build_visual()


func _process(delta: float) -> void:
	if _collected:
		return
	_time += delta
	if is_carried():
		_follow_carrier()
	else:
		float_on(delta)
		if _time > FLOATS or _ashore > ASHORE:
			queue_free()
			return
	if _model != null:
		## Rocking on the ripples.
		_model.rotation.z = sin(_time * 2.1) * 0.09
		_model.rotation.x = sin(_time * 1.6 + 0.8) * 0.06
	if not NetworkManager.is_host():
		return
	_check_timer -= delta
	if _check_timer > 0.0:
		return
	_check_timer = COLLECT_INTERVAL
	for body in PlayerRegistry.living_bodies():
		var off: Vector3 = (body as Node3D).global_position - global_position
		if Vector2(off.x, off.z).length() <= REACH and absf(off.y) < 3.0:
			_collect(body)
			return


## Moves it on by `delta` with the river under it: along the flow, drawn to the middle of the
## channel, never up onto a bank, and down to the water's height.
func float_on(delta: float) -> void:
	var tree := get_tree()
	var water := Chunk.water_under(tree, global_position)
	if water.is_empty():
		_ashore += delta
		return
	_ashore = 0.0
	var flow: Vector3 = water["flow"]
	var wanted := Vector3.ZERO
	if flow.length_squared() > 0.0001:
		flow = flow.normalized()
		wanted = flow * DRIFT
		var tile := ChunkMesher.TILE_SIZE
		var middle := Vector3((floor(global_position.x / tile) + 0.5) * tile, 0.0,
				(floor(global_position.z / tile) + 0.5) * tile)
		var off := middle - global_position
		off.y = 0.0
		off -= flow * off.dot(flow)
		wanted += off * CENTRING
	velocity = velocity.lerp(wanted, 1.0 - exp(-EASE * delta))
	var step := velocity * delta
	var next := global_position + step
	if Chunk.water_under(tree, next).is_empty():
		## The bank: slide along it rather than up it, or stop.
		if not Chunk.water_under(tree, global_position + Vector3(step.x, 0.0, 0.0)).is_empty():
			next = global_position + Vector3(step.x, 0.0, 0.0)
			velocity.z *= 0.3
		elif not Chunk.water_under(tree, global_position + Vector3(0.0, 0.0, step.z)).is_empty():
			next = global_position + Vector3(0.0, 0.0, step.z)
			velocity.x *= 0.3
		else:
			next = global_position
			velocity *= 0.5
	var surface := float(Chunk.water_under(tree, next).get("surface", water["surface"]))
	next.y = lerpf(global_position.y, surface, 1.0 - exp(-SETTLE * delta))
	global_position = next
	_base_height = next.y
	if Vector2(velocity.x, velocity.z).length() > 0.15:
		rotation.y = lerp_angle(rotation.y, atan2(velocity.x, velocity.z), 1.0 - exp(-3.0 * delta))


func _build_visual() -> void:
	var packed := load(MODEL) as PackedScene
	if packed == null:
		return
	_model = Node3D.new()
	_model.name = "Bob"
	add_child(_model)
	var duck := packed.instantiate() as Node3D
	duck.scale = Vector3.ONE * SCALE
	## Sitting in the water, not on it.
	duck.position.y = -0.38 * SCALE
	_model.add_child(duck)
	var paint := StandardMaterial3D.new()
	paint.albedo_texture = load(TEXTURE)
	paint.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	paint.roughness = 0.35
	for mesh in Culling.meshes_under(duck):
		mesh.material_override = paint
