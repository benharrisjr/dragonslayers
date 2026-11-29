class_name Weather
extends Node3D

## Spring's rain and winter's snow, falling in the world round each player on this machine.
##
## Each player has a column of air round them that is always full: drops (or flakes) fall
## through it, and one that falls out of it -- because it landed, or because the player walked
## on -- starts again at the top somewhere else in it. Each knows the height of the ground (or
## the water) it will land on, worked out when it starts, so landing costs nothing to find.
##
##   Rain  a streak falling fast and a little aslant. Where it lands, a ring spreads on the
##         ground or the water and a few droplets jump up out of it (precipitation.gdshader).
##   Snow  a flake drifting down, swaying, and blown about by the winter's wind (Wind): the
##         breeze carries it, a gust drives it sideways and a whirlwind spins it round and up
##         in a flurry. Each flake has its own way of going and is turned by the wind a little
##         at a time, so the snow streams and swirls rather than jumping. Where it lands it
##         stays, lying on the ground for a while -- so the ground round anyone standing in it
##         gathers a scatter of fresh flakes -- and then fades away.
##
## Snow comes and goes: its `intensity` swings between a few flakes and a heavy fall and back
## every few minutes, and the wind blows harder as it thickens. A flake falls only while its
## place in the column is under the intensity: when that drops, the ones over it finish
## falling and do not start again; when it rises, they start again at the top.
##
## Drawn from MultiMeshes moved every frame. None of it is sent between machines, and it stops
## for a player who has gone underground.

enum Kind { RAIN, SNOW }

const SHADER := "res://scripts/world/precipitation.gdshader"

## `--no-weather` turns the seasons' weather off (this and Wind), to compare without it.
static var enabled := true
## `--snow=<0..1>` holds the snow at that intensity; below 0, it swings as it would.
static var pinned := -1.0

## How many fall round each player, how far out the column reaches either way and how far up
## it starts, how fast they fall (metres a second), and how far aslant the wind sets them.
const RAIN_DROPS := 520
const SNOW_FLAKES := 650
const REACH := Vector2(20.0, 18.0)
const HEIGHT := Vector2(16.0, 12.0)
const SPEED := Vector2(17.0, 1.25)
const SLANT := Vector2(0.12, 0.35)
## Rings and splashes on the go at once round a player, and how long each lasts.
const SPLASHES := 220
const SPLASH_TIME := 0.55
## Flakes lying on the ground at once round a player, and how long each lies (seconds).
const SETTLED := 1100
const SETTLE_TIME := Vector2(7.0, 14.0)
## Whatever lands below this is off the map or in a pit: no splash, and no flake left lying.
const NOWHERE := -500.0
## How quickly a flake takes up the wind's speed (per second): lower lags more.
const FLAKE_DRAG := 2.5
## The wind is looked up for one flake in this many each frame, in turn; the flakes' lag
## hides that each is a frame or two behind.
const WIND_STRIDE := 3
## How far a flake goes on the flat before the ground it will land on is looked up again, and
## how near the ground it has to be for that to matter.
const REFLOOR := 1.5
const REFLOOR_HEIGHT := 4.0
## The snow's swing from light to heavy and back (seconds), the least of it, and how hard the
## wind blows at the lightest and the heaviest.
const SNOW_CYCLE := 150.0
const SNOW_LEAST := 0.12
const SNOW_WIND := Vector2(0.6, 1.7)

var kind := Kind.RAIN
## How much snow is falling now, SNOW_LEAST to 1; and whether it swings over time (tests pin it).
var intensity := 1.0
var cycling := true
## The wind that blows the snow about: the world's own when there is one.
var wind: Wind
## pid -> {"drops": PackedVector3Array, "floors": PackedFloat32Array, "centre": Vector3,
## "falling", "landing", "splashing" (MultiMeshInstance3D), "next": int}
var _columns := {}
var _materials := {}
var _time := 0.0
var _rng := RandomNumberGenerator.new()
## The way the drops lean: down, and a little with the breeze.
var _fall := Vector3.DOWN
## Where this snow is in its swing from light to heavy, so no two worlds keep step.
var _phase := 0.0


func _ready() -> void:
	_rng.randomize()
	for part: String in ["falling", "ring", "splash", "settled"]:
		var material := ShaderMaterial.new()
		material.shader = load(SHADER)
		material.set_shader_parameter("part", ["falling", "ring", "splash", "settled"].find(part))
		material.set_shader_parameter("snow", kind == Kind.SNOW)
		_materials[part] = material
	var slant := SLANT.y if kind == Kind.SNOW else SLANT.x
	var lean := Vector3(_rng.randf_range(-1, 1), 0.0, _rng.randf_range(-1, 1)).normalized() * slant
	_fall = (Vector3.DOWN + lean).normalized() * (SPEED.y if kind == Kind.SNOW else SPEED.x)
	_phase = _rng.randf()


func _process(delta: float) -> void:
	_time += delta
	var world := GameWorld.of(self)
	var light := 1.0
	if world != null and world.day_night != null:
		light = lerpf(0.3, 1.0, DayNight.daylight(world.day_night.time))
	for material: ShaderMaterial in _materials.values():
		material.set_shader_parameter("now", _time)
		material.set_shader_parameter("brightness", light)
	if kind == Kind.SNOW:
		if wind == null and world != null:
			wind = world.wind
		if pinned >= 0.0:
			intensity = pinned
		elif cycling:
			intensity = intensity_at(_time / SNOW_CYCLE + _phase)
		if wind != null:
			wind.force = lerpf(SNOW_WIND.x, SNOW_WIND.y, intensity)
	var seen := {}
	for pid in PlayerRegistry.local_pids():
		var body := PlayerRegistry.body_of(pid) as Node3D
		if body == null or not is_instance_valid(body):
			continue
		seen[pid] = true
		var outside := Dungeon.containing(get_tree(), body.global_position) == null
		if not _columns.has(pid):
			if not outside:
				continue
			_columns[pid] = _make_column(body.global_position)
		var column: Dictionary = _columns[pid]
		for part: String in ["falling", "landing", "splashing"]:
			if column.has(part):
				(column[part] as Node3D).visible = outside
		if outside:
			step(column, body.global_position, delta)
	for pid: int in _columns.keys():
		if not seen.has(pid):
			_drop_column(pid)


## How heavily the snow falls at `turn` swings through its cycle: SNOW_LEAST to 1, mostly
## easing between the two, with a smaller, quicker swell on top so no two cycles look alike.
static func intensity_at(turn: float) -> float:
	var swell := 0.5 - 0.5 * cos(turn * TAU)
	swell = swell * swell * (3.0 - 2.0 * swell)
	swell += 0.12 * sin(turn * TAU * 5.3 + 1.7)
	return clampf(lerpf(SNOW_LEAST, 1.0, swell), SNOW_LEAST, 1.0)


## How many fall round a player.
func count() -> int:
	var many := SNOW_FLAKES if kind == Kind.SNOW else RAIN_DROPS
	return many / 2 if GraphicsQuality.is_low() else many


func _make_column(centre: Vector3) -> Dictionary:
	var column := {"drops": PackedVector3Array(), "floors": PackedFloat32Array(), "centre": centre,
		"next": 0, "landed": 0}
	var many := count()
	var drops := PackedVector3Array()
	var floors := PackedFloat32Array()
	drops.resize(many)
	floors.resize(many)
	for index in many:
		var at := _somewhere(centre, true)
		drops[index] = at
		floors[index] = ground_at(at)
	column["drops"] = drops
	column["floors"] = floors
	if kind == Kind.SNOW:
		## Each flake's own way of going, and where the ground under it was last looked up.
		var going := PackedVector3Array()
		going.resize(many)
		going.fill(_fall)
		var floored := PackedVector2Array()
		floored.resize(many)
		for index in many:
			floored[index] = Vector2(drops[index].x, drops[index].z)
		column["going"] = going
		column["floored"] = floored
		## The wind where each flake was last looked at.
		var blowing := PackedVector3Array()
		blowing.resize(many)
		blowing.fill(Vector3(_fall.x, 0.0, _fall.z))
		column["blowing"] = blowing
		column["turn"] = 0
	var falling_mesh := QuadMesh.new()
	falling_mesh.size = Vector2(0.045, 0.8) if kind == Kind.RAIN else Vector2(0.11, 0.11)
	column["falling"] = _multimesh("Falling", falling_mesh, many, false, _materials["falling"])
	if kind == Kind.RAIN:
		var ring := QuadMesh.new()
		ring.size = Vector2(0.9, 0.9)
		ring.orientation = PlaneMesh.FACE_Y
		column["landing"] = _multimesh("Ripples", ring, SPLASHES, true, _materials["ring"])
		var splash := QuadMesh.new()
		splash.size = Vector2(0.4, 0.4)
		column["splashing"] = _multimesh("Splashes", splash, SPLASHES, true, _materials["splash"])
	else:
		var flake := QuadMesh.new()
		flake.size = Vector2(0.13, 0.13)
		flake.orientation = PlaneMesh.FACE_Y
		column["landing"] = _multimesh("Settled", flake, SETTLED, true, _materials["settled"])
	return column


func _multimesh(label: String, mesh: Mesh, many: int, custom: bool,
		material: ShaderMaterial) -> MultiMeshInstance3D:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = custom
	multimesh.mesh = mesh
	multimesh.instance_count = many
	if custom:
		## Nothing showing until it is used: started long ago, and long since faded.
		for index in many:
			multimesh.set_instance_transform(index, Transform3D(Basis(), Vector3(0, NOWHERE, 0)))
			multimesh.set_instance_custom_data(index, Color(-1000.0, 1.0, 0.0, 0.0))
	var instance := MultiMeshInstance3D.new()
	instance.name = label
	instance.multimesh = multimesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	## Everything in it is placed in the world: never culled by the box of where it was made.
	instance.custom_aabb = AABB(Vector3(-2000, -1000, -2000), Vector3(4000, 2000, 4000))
	add_child(instance)
	return instance


func _drop_column(pid: int) -> void:
	var column: Dictionary = _columns[pid]
	for part: String in ["falling", "landing", "splashing"]:
		if column.has(part):
			(column[part] as Node).queue_free()
	_columns.erase(pid)


## A place in the column round `centre` to start from: at the top, or anywhere up it at first.
func _somewhere(centre: Vector3, anywhere_up: bool) -> Vector3:
	var reach := REACH.y if kind == Kind.SNOW else REACH.x
	var height := HEIGHT.y if kind == Kind.SNOW else HEIGHT.x
	var up := _rng.randf_range(0.0, height) if anywhere_up else height * _rng.randf_range(0.85, 1.0)
	## Started upwind, so what is falling aslant (or blown along) still lands round the player.
	var drift := Vector3(_fall.x, 0.0, _fall.z)
	if kind == Kind.SNOW and wind != null:
		drift = wind.breeze() * Wind.BREEZE * wind.force
	## (No further than keeps it inside the column, however hard it blows.)
	var lean := (drift / maxf(absf(_fall.y), 0.01) * up).limit_length(reach * 0.3)
	return centre + Vector3(_rng.randf_range(-reach, reach), up, _rng.randf_range(-reach, reach)) - lean


## The height of the ground at `at` -- or of the water, where there is water over it.
func ground_at(at: Vector3) -> float:
	var chunk := Chunk.containing(get_tree(), at)
	if chunk == null:
		return NOWHERE
	var ground := chunk.global_position.y + chunk.ground_y(at - chunk.global_position)
	var water := chunk.water_at(at)
	if water.has("surface"):
		ground = maxf(ground, float(water["surface"]))
	return ground


## Moves a player's column on by `delta`, landing whatever reaches the ground.
func step(column: Dictionary, centre: Vector3, delta: float) -> void:
	column["centre"] = centre
	if kind == Kind.SNOW:
		_step_snow(column, centre, delta)
		return
	var drops: PackedVector3Array = column["drops"]
	var floors: PackedFloat32Array = column["floors"]
	var reach := REACH.x
	var height := HEIGHT.x
	var many := drops.size()
	var buffer := PackedFloat32Array()
	buffer.resize(many * 12)
	for index in many:
		var at := drops[index] + _fall * delta
		var landed := at.y <= floors[index]
		if landed and floors[index] > NOWHERE + 1.0:
			_land(column, Vector3(at.x, floors[index], at.z))
		## Landed, or out of the column -- below it, or left behind by the player.
		if landed or at.y < centre.y - height or absf(at.x - centre.x) > reach * 1.3 \
				or absf(at.z - centre.z) > reach * 1.3:
			at = _somewhere(centre, false)
			floors[index] = ground_at(at)
		drops[index] = at
		_place(buffer, index, at)
	column["drops"] = drops
	column["floors"] = floors
	(column["falling"] as MultiMeshInstance3D).multimesh.buffer = buffer


## The snow's step: each flake turned a little towards the wind where it is, swaying, and
## falling; those over the intensity rest once they are down, and start at the top again when
## it rises past them.
func _step_snow(column: Dictionary, centre: Vector3, delta: float) -> void:
	var drops: PackedVector3Array = column["drops"]
	var floors: PackedFloat32Array = column["floors"]
	var going: PackedVector3Array = column["going"]
	var floored: PackedVector2Array = column["floored"]
	var reach := REACH.y
	var height := HEIGHT.y
	var many := drops.size()
	var falling := int(ceil(many * intensity))
	var buffer := PackedFloat32Array()
	buffer.resize(many * 12)
	var blowing: PackedVector3Array = column["blowing"]
	if wind != null:
		var turn: int = column["turn"]
		wind.sample(drops, floors, blowing, centre, reach * 1.3, turn, WIND_STRIDE)
		column["turn"] = (turn + 1) % WIND_STRIDE
	var take := 1.0 - exp(-FLAKE_DRAG * delta)
	var resting := NOWHERE - 100.0
	for index in many:
		var at := drops[index]
		if at.y <= resting:
			## Resting: back at the top once the snow is heavy enough for it.
			if index >= falling:
				continue
			at = _somewhere(centre, false)
			floors[index] = ground_at(at)
			floored[index] = Vector2(at.x, at.z)
			going[index] = _fall
		## Flakes sway as they come down, each to its own time.
		var phase := _time * 1.3 + index * 0.37
		var sway := Vector3(sin(phase), 0.0, cos(phase * 0.8)) * 0.45
		var wanted := blowing[index] + sway + Vector3(0.0, -SPEED.y, 0.0)
		going[index] = going[index].lerp(wanted, take)
		at += going[index] * delta
		## Blown a way off from where the ground under it was looked up: look again, near the end.
		if at.y - floors[index] < REFLOOR_HEIGHT \
				and Vector2(at.x, at.z).distance_squared_to(floored[index]) > REFLOOR * REFLOOR:
			floors[index] = ground_at(at)
			floored[index] = Vector2(at.x, at.z)
		var landed := at.y <= floors[index]
		if landed and floors[index] > NOWHERE + 1.0:
			_land(column, Vector3(at.x, floors[index], at.z))
		if landed or at.y < centre.y - height or absf(at.x - centre.x) > reach * 1.3 \
				or absf(at.z - centre.z) > reach * 1.3:
			if index >= falling:
				drops[index] = Vector3(at.x, resting, at.z)
				continue
			at = _somewhere(centre, false)
			floors[index] = ground_at(at)
			floored[index] = Vector2(at.x, at.z)
		drops[index] = at
		_place(buffer, index, at)
	column["drops"] = drops
	column["floors"] = floors
	column["going"] = going
	column["floored"] = floored
	column["blowing"] = blowing
	(column["falling"] as MultiMeshInstance3D).multimesh.buffer = buffer


## Writes one falling drop (or flake) into the buffer at `at`; one left out is drawn at no size.
static func _place(buffer: PackedFloat32Array, index: int, at: Vector3) -> void:
	var base := index * 12
	buffer[base] = 1.0
	buffer[base + 3] = at.x
	buffer[base + 5] = 1.0
	buffer[base + 7] = at.y
	buffer[base + 10] = 1.0
	buffer[base + 11] = at.z


## How many flakes are falling round a player now, rather than resting, for the tests.
func falling_count(column: Dictionary) -> int:
	var out := 0
	for at in (column["drops"] as PackedVector3Array):
		if at.y > NOWHERE - 50.0:
			out += 1
	return out


## Something has come down at `at`: a ring and a splash, or a flake that lies there a while.
func _land(column: Dictionary, at: Vector3) -> void:
	var next: int = column["next"]
	column["landed"] = int(column["landed"]) + 1
	if kind == Kind.RAIN:
		for part: String in ["landing", "splashing"]:
			var multimesh := (column[part] as MultiMeshInstance3D).multimesh
			multimesh.set_instance_transform(next, Transform3D(Basis(), at + Vector3.UP * 0.03))
			multimesh.set_instance_custom_data(next, Color(_time, SPLASH_TIME * _rng.randf_range(0.8, 1.2),
					_rng.randf(), 0.0))
		column["next"] = (next + 1) % SPLASHES
	else:
		var multimesh := (column["landing"] as MultiMeshInstance3D).multimesh
		var lying := Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * _rng.randf_range(0.7, 1.3))
		multimesh.set_instance_transform(next, Transform3D(lying, at + Vector3.UP * 0.025))
		multimesh.set_instance_custom_data(next, Color(_time,
				_rng.randf_range(SETTLE_TIME.x, SETTLE_TIME.y), _rng.randf(), 0.0))
		column["next"] = (next + 1) % SETTLED


## How many have come down round any player since the start, for the tests.
func landed_count() -> int:
	var total := 0
	for column: Dictionary in _columns.values():
		total += int(column["landed"])
	return total


func columns() -> Dictionary:
	return _columns
