class_name FirePatch
extends Node3D

## A patch of burning ground: left behind by the dragon's breath, or dropped from a lantern.
##
## The two differ only in what they burn. The dragon's fire burns the party. A lantern's burns
## monsters and flammable scenery -- trees, grass, anything wooden. It does not hurt the party,
## but any player other than the one who dropped it who stands in it catches light and runs
## about in a panic for a few seconds, which is exactly as useful and as funny as it sounds.
##
## What turns the breath from a dodgeable cone into an area-denial tool: the arena is only 28 m
## across, and a party that keeps rolling to the same safe spot eventually finds it on fire.
## Like projectiles, these run on every peer from identical parameters and only the host's copy
## deals damage.

## Long enough to force the party to move, short enough that the arena is never entirely denied.
const LIFETIME := 7.0
## Gap between ticks. Standing in fire should hurt repeatedly but not shred a 12-point player
## in the time it takes to walk out.
const TICK_INTERVAL := 0.8
const DAMAGE := 1
## A gentle upward shove, so being burned nudges you out rather than pinning you in place.
const KNOCKBACK := 4.0
## The lantern's single flame (Vfx.flame), and the smallest of the dragon's.
const FLAME_SIZE := 0.9
## The dragon's fire burns as a heap of flames of three sizes: a few tall ones near the middle,
## more middling ones round them and small licks scattered out to the edge. Each size is its own
## Vfx flame kit (their pictures ignore node scale), so these are all the sizes there are.
const FLAME_SIZES: Array[float] = [FLAME_SIZE, 1.5, 2.2]
## How many of each size (small, middling, large) to a metre of radius.
const FLAMES_PER_METRE: Array[float] = [1.6, 1.2, 0.5]
## How far out from the middle (as a share of the radius) each size may stand.
const FLAME_REACH: Array[float] = [0.85, 0.6, 0.3]
## The flames catch one after another over this long, spreading outward from the middle.
const CATCHING := 0.45
## Seconds before it goes out that its flames stop catching, so they die down with it. The
## biggest go first, so a dying fire shrinks to a few small licks before it is gone.
const DYING := 1.0
const DYING_BY_SIZE: Array[float] = [DYING, 1.8, 2.6]
## Small and middling flames now and then die down for a moment and flare up again, so the fire's
## outline keeps changing as it burns.
const FLICKER_GAP := Vector2(0.6, 1.8)
const FLICKER_OUT := Vector2(0.25, 0.6)

var radius: float = 2.6
## Which side this fire hurts.
var burns_faction: Combatant.Faction = Combatant.Faction.PLAYER
## Whether it sets light to flammable props.
var burns_scenery: bool = false
## The player who dropped this fire, if it came from a lantern. Their own fire never lights them.
var owner_pid: int = 0

var _age: float = 0.0
var _tick: float = 0.0
var _flames: Array[Node3D] = []
## Per flame, in step with _flames: {size: index into FLAME_SIZES, lit_at, out_at, burning,
## next: when it next dies down or flares up}.
var _states: Array[Dictionary] = []


func ignite(at: Vector3, patch_radius: float,
		faction: Combatant.Faction = Combatant.Faction.PLAYER, scenery: bool = false,
		from_pid: int = 0) -> void:
	burns_faction = faction
	burns_scenery = scenery
	owner_pid = from_pid
	## A lantern's fire catches quickly: the first tick lands a moment after it is dropped
	## rather than most of a second later.
	if from_pid != 0:
		_tick = TICK_INTERVAL - 0.15
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_position = at
	radius = patch_radius
	_build_visual()
	## Fire burns long grass, flowers and leaves where it lands and melts the snow, on every
	## machine (each runs its own copy).
	LeafField.burn_all(get_tree(), at, radius)
	GrassField.burn_all(get_tree(), at, radius)
	GroundTrails.melt_all(get_tree(), at, radius)


func _process(delta: float) -> void:
	_age += delta
	if _age >= LIFETIME:
		queue_free()
		return

	_burn_flames()

	if not NetworkManager.is_host():
		return
	_tick += delta
	if _tick < TICK_INTERVAL:
		return
	_tick = 0.0
	burn_once()


## One tick of burning, host side: everything of the right faction standing in the fire, and
## any flammable scenery it has reached.
func burn_once() -> void:
	var group := "players" if burns_faction == Combatant.Faction.PLAYER else "monsters"
	for node in get_tree().get_nodes_in_group(group):
		var body := node as Combatant
		if body == null or body.is_dead:
			continue
		var offset := body.global_position - global_position
		offset.y = 0.0
		## Vertical slack so a patch still burns someone standing on it, but not someone on the
		## terrace below after being knocked off the edge.
		if offset.length() <= radius + body.hit_radius \
				and absf(body.global_position.y - global_position.y) < 3.0:
			body.take_damage(DAMAGE, global_position, KNOCKBACK, 0.25)
	if owner_pid != 0:
		for node in get_tree().get_nodes_in_group("players"):
			var player := node as PlayerCharacter
			if player == null or player.is_dead or player.pid == owner_pid or player.is_alight():
				continue
			var gap := player.global_position - global_position
			gap.y = 0.0
			if gap.length() <= radius + player.hit_radius \
					and absf(player.global_position.y - global_position.y) < 3.0:
				player.set_alight(PlayerCharacter.ALIGHT_TIME)
	if burns_scenery:
		var chunk := Chunk.containing(get_tree(), global_position)
		if chunk != null:
			chunk.burn_near(global_position, radius)
		## And a cold torch down a dungeon catches from it.
		DungeonTorch.light_near(get_tree(), global_position, radius)


func _build_visual() -> void:
	## A lantern drops a single flame and nothing else. Its burning reach (the lantern's radius)
	## is sized to match that one flame.
	if owner_pid != 0:
		_add_flame(0, Vector3.ZERO, 0.0)
		return
	## The dragon's: no disc under it, just flames of mixed sizes scattered over the ground it
	## burns, each placed and timed a little at random so no two patches burn alike. The same on
	## every machine is not needed: they only show.
	for size in range(FLAME_SIZES.size() - 1, -1, -1):
		var count := maxi(1, roundi(radius * FLAMES_PER_METRE[size]))
		var turn := randf() * TAU
		for index in count:
			## Spread round evenly with a little jitter, and out at a random distance (the square
			## root keeps them from bunching in the middle).
			var angle := turn + TAU * (index + randf_range(-0.3, 0.3)) / count
			var out := radius * FLAME_REACH[size] * sqrt(randf_range(0.15, 1.0))
			if size == FLAME_SIZES.size() - 1 and index == 0:
				out = radius * 0.1
			var at := Vector3(cos(angle), 0.0, sin(angle)) * out
			## Fire spreads outward: flames near the middle catch first.
			var lit_at := CATCHING * (out / maxf(radius, 0.1)) + randf_range(0.0, 0.1)
			_add_flame(size, at, lit_at)


## One flame of FLAME_SIZES[size] at `at` (on the ground below the patch's middle), catching
## `lit_at` seconds in.
func _add_flame(size: int, at: Vector3, lit_at: float) -> void:
	var flame_size := FLAME_SIZES[size]
	var flame := Vfx.flame(flame_size)
	## Standing on the ground rather than half sunk in it: the flame's steady core is centred.
	flame.position = at + Vector3(0.0, flame_size * 0.3, 0.0)
	add_child(flame)
	var burning := lit_at <= 0.0
	if not burning:
		Vfx.set_burning(flame, false)
	_flames.append(flame)
	_states.append({"size": size, "lit_at": lit_at, "burning": burning,
			"out_at": LIFETIME - DYING_BY_SIZE[size] - randf_range(0.0, 0.4),
			"next": lit_at + randf_range(FLICKER_GAP.x, FLICKER_GAP.y)})


## Catches, flickers and lets die each flame by its own times.
func _burn_flames() -> void:
	for index in _flames.size():
		var flame := _flames[index]
		var state := _states[index]
		if state.get("done", false):
			continue
		if _age >= float(state["out_at"]):
			Vfx.quench(flame)
			state["done"] = true
			continue
		if _age < float(state["lit_at"]):
			continue
		if not state.has("caught"):
			state["caught"] = true
			state["burning"] = true
			Vfx.set_burning(flame, true)
			continue
		## The lantern's lone flame and the biggest ones burn steadily: they are the fire's heart.
		if owner_pid != 0 or int(state["size"]) == FLAME_SIZES.size() - 1:
			continue
		if _age < float(state["next"]):
			continue
		if state["burning"]:
			Vfx.quench(flame)
			state["next"] = _age + randf_range(FLICKER_OUT.x, FLICKER_OUT.y)
		else:
			Vfx.rekindle(flame)
			state["next"] = _age + randf_range(FLICKER_GAP.x, FLICKER_GAP.y)
		state["burning"] = not state["burning"]
