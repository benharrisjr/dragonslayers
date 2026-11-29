class_name Wind
extends Node

## The fall's wind: what blows the fallen leaves about (LeafField).
##
## Three layers, all on the flat but the last:
##   a breeze   a gentle drift over the whole map, its heading slowly swinging round
##   gusts      stronger blows a few metres across, each going its own way -- up to sixty
##              degrees either side of the breeze -- that sweep in past the players and on
##   vortices   where two gusts cross at a wide enough angle the air between them is set
##              turning: a little whirlwind that wanders with them, spinning the leaves it
##              catches round and up into a column, and lets them go as it dies away
##
## Winter has the same wind, blowing the falling snow about (Weather): the breeze drifts it,
## gusts drive it sideways and whirlwinds spin it up into flurries. There `force` rises and falls
## with the snow, so a heavy fall comes with a harder wind.
##
## Nothing here is sent between machines: like the leaves themselves, each peer has its own
## weather, born round its own players.

## The breeze, metres a second, and how fast its heading swings (radians a second at most).
const BREEZE := 0.7
const BREEZE_SWING := 0.05
## Gusts alive at once, how fast they travel and blow, and how far across they reach.
const GUSTS := 4
const GUST_SPEED := Vector2(6.0, 9.0)
const GUST_RADIUS := Vector2(5.0, 8.0)
## How far off a gust is born, and how far it travels before it is gone.
const GUST_FROM := 26.0
const GUST_TRAVEL := 54.0
## A vortex: at most this many at once; born where two gusts overlap this much at an angle
## wider than this; this wide, turning this fast at its edge, lifting this hard in its core,
## for this long. If none has formed for VORTEX_DROUGHT seconds, a gust near a player twists
## into one on its own.
const VORTICES := 2
const VORTEX_OVERLAP := 0.75
const VORTEX_ANGLE := deg_to_rad(50.0)
const VORTEX_RADIUS := Vector2(3.0, 4.5)
const VORTEX_SPIN := 6.5
const VORTEX_LIFT := 3.6
const VORTEX_LIFE := Vector2(6.0, 10.0)
const VORTEX_DROUGHT := 30.0
## How high above the ground a vortex still lifts, fading out over the last half of it.
const VORTEX_TOP := 6.0

static var current: Wind

var heading := 0.0
## How hard the breeze and the gusts blow, against how they blow in the fall.
var force := 1.0
var gusts: Array[Dictionary] = []
var vortices: Array[Dictionary] = []
var _time := 0.0
var _since_vortex := 0.0
var _check := 0.0
var _rng := RandomNumberGenerator.new()


func _enter_tree() -> void:
	current = self
	_rng.randomize()
	heading = _rng.randf() * TAU


func _exit_tree() -> void:
	if current == self:
		current = null


## The way the breeze blows now.
func breeze() -> Vector3:
	return Vector3(cos(heading), 0.0, sin(heading))


## The wind at `at`: metres a second, with y the lift a vortex gives (none anywhere else).
func velocity_at(at: Vector3, ground: float = -INF) -> Vector3:
	return _velocity_among(at, ground, gusts, vortices)


## The gusts and the vortices that reach anywhere within `reach` of `centre` (on the flat), as
## [gusts, vortices]: all `sample` needs to look at for anything in there.
func near(centre: Vector3, reach: float) -> Array:
	var out := [[] as Array[Dictionary], [] as Array[Dictionary]]
	for pair: Array in [[gusts, 1.0], [vortices, 2.0]]:
		for thing: Dictionary in pair[0]:
			var far := reach + float(thing["radius"]) * float(pair[1])
			if Vector2(thing["at"].x - centre.x, thing["at"].z - centre.z).length_squared() <= far * far:
				(out[int(pair[1]) - 1] as Array[Dictionary]).append(thing)
	return out


## velocity_at for many places at once, cheaply: for every `stride`th of `points` from
## `first`, the wind there (over the ground in `grounds`) goes into the same place in `into`.
## Only the gusts and vortices reaching within `reach` of `centre` are looked at; the sums are
## velocity_at's, worked through flat arrays rather than a call and dictionaries a point.
func sample(points: PackedVector3Array, grounds: PackedFloat32Array, into: PackedVector3Array,
		centre: Vector3, reach: float, first: int, stride: int) -> void:
	var near_ones := near(centre, reach)
	## Each gust as x, z, radius, and its blow (already weighed by force and envelope).
	var g := PackedFloat32Array()
	for gust: Dictionary in near_ones[0]:
		var blow := (gust["direction"] as Vector3) * float(gust["speed"]) * force * _envelope(gust)
		g.append_array([gust["at"].x, gust["at"].z, float(gust["radius"]), blow.x, blow.z])
	## Each vortex as x, z, radius, spin, strength.
	var v := PackedFloat32Array()
	for vortex: Dictionary in near_ones[1]:
		v.append_array([vortex["at"].x, vortex["at"].z, float(vortex["radius"]), float(vortex["spin"]),
			_envelope(vortex)])
	var base := breeze() * BREEZE * force
	var gusts_n := g.size()
	var vortices_n := v.size()
	var index := first
	while index < points.size():
		var at := points[index]
		var out := base
		var k := 0
		while k < gusts_n:
			var dx := at.x - g[k]
			var dz := at.z - g[k + 1]
			var reach_g := g[k + 2]
			var d2 := dx * dx + dz * dz
			if d2 <= reach_g * reach_g:
				var fall := 1.0 - smoothstep(0.0, reach_g, sqrt(d2))
				out.x += g[k + 3] * fall
				out.z += g[k + 4] * fall
			k += 5
		k = 0
		while k < vortices_n:
			var ox := at.x - v[k]
			var oz := at.z - v[k + 1]
			var reach_v := v[k + 2]
			var d := sqrt(ox * ox + oz * oz)
			if d <= reach_v * 2.0 and d >= 0.001:
				var strength := v[k + 4]
				var turning := smoothstep(0.0, reach_v * 0.6, d) * (1.0 - smoothstep(reach_v, reach_v * 2.0, d))
				var spin := v[k + 3] * VORTEX_SPIN * turning * strength / d
				var pull := 1.6 * turning * strength / d
				out.x += -oz * spin - ox * pull
				out.z += ox * spin - oz * pull
				var core := 1.0 - smoothstep(0.0, reach_v, d)
				var height := at.y - grounds[index]
				out.y += VORTEX_LIFT * core * strength * (1.0 - smoothstep(VORTEX_TOP * 0.5, VORTEX_TOP, height))
			k += 5
		into[index] = out
		index += stride


func _velocity_among(at: Vector3, ground: float, some_gusts: Array[Dictionary],
		some_vortices: Array[Dictionary]) -> Vector3:
	var out := breeze() * BREEZE * force
	for gust in some_gusts:
		var off := Vector2(at.x - gust["at"].x, at.z - gust["at"].z)
		var reach: float = gust["radius"]
		var d2 := off.length_squared()
		if d2 > reach * reach:
			continue
		var fall := 1.0 - smoothstep(0.0, reach, sqrt(d2))
		out += (gust["direction"] as Vector3) * float(gust["speed"]) * force * fall * _envelope(gust)
	for vortex in some_vortices:
		var off := Vector3(at.x - vortex["at"].x, 0.0, at.z - vortex["at"].z)
		var reach: float = vortex["radius"]
		var d := off.length()
		if d > reach * 2.0 or d < 0.001:
			continue
		var strength := _envelope(vortex)
		## Turning fastest a little inside its edge, slower towards the still middle and dying
		## away outside.
		var turning := smoothstep(0.0, reach * 0.6, d) * (1.0 - smoothstep(reach, reach * 2.0, d))
		var around := Vector3(-off.z, 0.0, off.x) / d * float(vortex["spin"])
		out += around * VORTEX_SPIN * turning * strength
		## Drawn in towards the middle, and lifted there.
		out -= off / d * 1.6 * turning * strength
		var core := 1.0 - smoothstep(0.0, reach, d)
		var height := at.y - ground if ground > -INF else 0.0
		out.y += VORTEX_LIFT * core * strength * (1.0 - smoothstep(VORTEX_TOP * 0.5, VORTEX_TOP, height))
	return out


## The places that pick leaves up off the ground, for LeafField.lift_all: [where, how far
## round, the chance a leaf there is taken each time they are looked at].
func lifting() -> Array:
	var out: Array = []
	for gust in gusts:
		out.append([gust["at"], float(gust["radius"]) * 0.7, 0.05 * _envelope(gust)])
	for vortex in vortices:
		out.append([vortex["at"], float(vortex["radius"]) * 1.2, 0.3 * _envelope(vortex)])
	return out


## 0 to 1 over a gust's or a vortex's life: in, held, and out.
static func _envelope(thing: Dictionary) -> float:
	var t := clampf(float(thing["age"]) / float(thing["life"]), 0.0, 1.0)
	return smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.75, 1.0, t))


func _physics_process(delta: float) -> void:
	step(delta, _watchers())


## Moves everything on by `delta`, with new gusts born round `around` (world positions).
func step(delta: float, around: Array[Vector3]) -> void:
	_time += delta
	heading += sin(_time * 0.11) * BREEZE_SWING * delta
	for list: Array[Dictionary] in [gusts, vortices]:
		for index in range(list.size() - 1, -1, -1):
			var thing := list[index]
			thing["age"] = float(thing["age"]) + delta
			thing["at"] = (thing["at"] as Vector3) + (thing["drift"] as Vector3) * delta
			if float(thing["age"]) >= float(thing["life"]):
				list.remove_at(index)
	if not around.is_empty():
		while gusts.size() < GUSTS:
			gusts.append(_new_gust(around[_rng.randi() % around.size()]))
	_since_vortex += delta
	_check -= delta
	if _check <= 0.0:
		_check = 0.25
		_twist(around)


func _new_gust(near: Vector3) -> Dictionary:
	var direction := breeze().rotated(Vector3.UP, _rng.randf_range(-1.05, 1.05))
	var side := Vector3(-direction.z, 0.0, direction.x)
	var speed := _rng.randf_range(GUST_SPEED.x, GUST_SPEED.y)
	var start := near - direction * GUST_FROM * _rng.randf_range(0.6, 1.0) \
			+ side * _rng.randf_range(-14.0, 14.0)
	return {"at": Vector3(start.x, near.y, start.z), "direction": direction, "speed": speed,
		"drift": direction * speed, "radius": _rng.randf_range(GUST_RADIUS.x, GUST_RADIUS.y),
		"age": 0.0, "life": GUST_TRAVEL / speed}


## Sets the air turning where two gusts cross at a wide angle -- or, after a long while with
## none, where a gust passes a player.
func _twist(around: Array[Vector3]) -> void:
	if vortices.size() >= VORTICES:
		return
	for a in gusts.size():
		for b in range(a + 1, gusts.size()):
			var one := gusts[a]
			var two := gusts[b]
			var apart := Vector2(one["at"].x - two["at"].x, one["at"].z - two["at"].z).length()
			if apart > (float(one["radius"]) + float(two["radius"])) * VORTEX_OVERLAP:
				continue
			var d1: Vector3 = one["direction"]
			var d2: Vector3 = two["direction"]
			if d1.angle_to(d2) < VORTEX_ANGLE:
				continue
			## Turning the way the one gust swings into the other.
			spawn_vortex(((one["at"] as Vector3) + (two["at"] as Vector3)) * 0.5,
					signf(d1.cross(d2).y), (d1 * float(one["speed"]) + d2 * float(two["speed"])) * 0.12)
			return
	if _since_vortex > VORTEX_DROUGHT and not around.is_empty() and not gusts.is_empty():
		var gust := gusts[_rng.randi() % gusts.size()]
		var near := around[0]
		if Vector2(gust["at"].x - near.x, gust["at"].z - near.z).length() < 18.0:
			spawn_vortex(gust["at"], 1.0 if _rng.randf() < 0.5 else -1.0,
					(gust["direction"] as Vector3) * 1.2)


func spawn_vortex(at: Vector3, spin: float, drift: Vector3) -> void:
	_since_vortex = 0.0
	vortices.append({"at": at, "spin": spin if spin != 0.0 else 1.0, "drift": drift,
		"radius": _rng.randf_range(VORTEX_RADIUS.x, VORTEX_RADIUS.y), "age": 0.0,
		"life": _rng.randf_range(VORTEX_LIFE.x, VORTEX_LIFE.y)})


func _watchers() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for pid in PlayerRegistry.local_pids():
		var body := PlayerRegistry.body_of(pid) as Node3D
		if body != null and Dungeon.containing(get_tree(), body.global_position) == null:
			out.append(body.global_position)
	return out
