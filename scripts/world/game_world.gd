class_name GameWorld
extends Node3D

## Builds the whole map from the seed and puts everybody in it.
##
## No geometry is ever sent between peers. The host broadcasts one integer; each machine runs
## the same generator and ends up with byte-identical terrain, the same monsters in the same
## places with the same node names, and the same chests. Node paths therefore match everywhere,
## which is what lets combat RPCs address objects directly.

signal world_built

## Whether build() has finished: the map is all there. A staged build takes many frames to get
## there.
var built: bool = false
## Whether the party is in it too (_populate), which is when world_built is emitted.
var populated: bool = false
## The seed it is built from, and the pacer of a staged build (null for one built all at once).
var seed_built: int = 0
var pacer: BuildPacer

## Parked: built (or still being built) but with nobody in it, waiting to be claimed.
var _held: bool = false
## Being moved to another parent (parked, or claimed), which is not the world going away.
var _moving: bool = false
## Not wanted after all, while still being built: the build frees it at its next step, once
## nothing on a worker thread is using it (discard_parked).
var _discarded: bool = false
## The worker task a staged build is waiting on, as [id, whether it is a group task].
var _working: Array = []

## The world the title screen was showing, kept when the menu is left so that a match in the same
## world does not have to build it all again (park, claim). Under a node of its own below the
## root, hidden and still.
static var _parked: GameWorld
## The world whose noise and paths the shared ground material is showing: the only one that
## clears them when it goes (a parked world can be freed after the next one has been built).
static var _ground_owner: GameWorld
const PARKING := "ParkedWorld"

## Radius of the ring the party spawns in. Kept under one tile so that a spawn point cleared by
## Chunk.ground_spawn stays clear for everyone standing around it.
const PLAYER_SPAWN_SPREAD := 1.8
## How many worker threads build() shares its working out between (see _spread).
const SPREAD := 3
## The colour grade laid over the scene (1.0 = untouched).

var chunks: Array[Chunk] = []
var layout: Array[StringName] = []
## Tier of each chunk (WorldGenerator.Tier), row-major like the layout.
var tiers: PackedInt32Array
var dragon: Dragon
## The eight dungeons, beside the map, in Dungeon.IDS order.
var dungeons: Array[Dungeon] = []
## The rooms behind the doors in the cliffs (CaveRoom), in the order the chunks hold the doors.
var caves: Array[Dungeon] = []
## The inside of the house in town (HouseRoom), and of the shop (ShopRoom).
var houses: Array[Dungeon] = []
## The river's plan (WorldGenerator._plan_river): which chunks it runs through, and how.
var river: Dictionary = {}
## The time of day, and everything that goes with it.
var day_night: DayNight
## The season's weather: the fall's wind (Wind), and spring's rain or winter's snow (Weather).
var wind: Wind
var weather: Weather
## The rubber ducks floating down the river now and then.
var ducks: RiverDucks
var _wind_check := 0.0
const WIND_CHECK := 0.2
## The worn paths joining the map's slopes.
var paths: PathNetwork

var _players_root: Node3D
## Only the chunks near the players on this machine are drawn, plus the mountain, which is
## always there on the horizon. True draws everything (the overview capture).
var draw_all: bool = false
## Every dungeon drawn, with nobody down in it: while the dungeon map's pictures are taken.
var draw_dungeons: bool = false
var _drawn: Dictionary = {}


## Where short-lived world effects (projectiles, fire patches) are parented. The match's root
## node joins this group; the fallback keeps scenes run on their own (the tests) working.
const EFFECTS_GROUP := &"effects_root"

## The GameWorld a node is part of, however deep it sits; null outside one.
static func of(node: Node) -> GameWorld:
	var at := node.get_parent()
	while at != null and not at is GameWorld:
		at = at.get_parent()
	return at as GameWorld


static func effects_root(tree: SceneTree) -> Node:
	var found := tree.get_first_node_in_group(EFFECTS_GROUP)
	return found if found != null else tree.current_scene


func build(world_seed: int, build_pacer: BuildPacer = null) -> void:
	LoadTimer.begin()
	seed_built = world_seed
	pacer = build_pacer
	if pacer != null:
		## Nothing half-built thinks or moves while frames go by.
		process_mode = Node.PROCESS_MODE_DISABLED
		pacer.stage(0.0, "Surveying the land")
	var plan := WorldGenerator.plan(world_seed)
	river = plan["river"]
	layout.assign(plan["biomes"])
	tiers = plan["tiers"]
	## Before any chunk is built: the season decides their colours, trees and ground cover.
	Season.current = Season.roll(world_seed)
	_build_environment()
	LoadTimer.mark("plan, sky")

	## Every chunk's ground first, then the paths over all of it, then what stands on it.
	var contexts: Array[Dictionary] = []
	var generators: Array[RandomNumberGenerator] = []
	var terrains: Array[TerrainData] = []
	var biomes: Array[BiomeData] = []
	for index in layout.size():
		var ctx := WorldGenerator.context(tiers, index, plan["river"], plan["entrances"],
				plan["shape_seed"])
		## The whole map's biomes, so the ground's colours can blend across the borders.
		ctx["layout"] = layout
		contexts.append(ctx)
		generators.append(GameState.chunk_rng(index))
		biomes.append(BiomeLibrary.get_biome(layout[index]))
	## Each chunk's ground is its own sum, from its own generator: all sixteen at once.
	TerrainData.warm()
	await _spread(func(index: int) -> void:
		contexts[index]["terrain"] = WorldGenerator.heightmap(biomes[index], generators[index],
				contexts[index]), layout.size())
	if _abandoned():
		return
	for ctx in contexts:
		terrains.append(ctx["terrain"])
	LoadTimer.mark("heightmaps")
	if pacer != null:
		pacer.stage(0.14, "Wearing in the paths")
	## The paths and the ground's noise are sums too, and touch nothing but their own numbers:
	## worked out on a worker thread when frames are being drawn meanwhile.
	var laid := {}
	await _aside(func() -> void:
		var network := PathNetwork.lay(terrains, layout, plan["shape_seed"])
		laid["paths"] = network
		laid["torches"] = network.torches()
		laid["image"] = network.image()
		GroundNoise.prepare())
	if _abandoned():
		return
	paths = laid["paths"]
	var torches: Dictionary = laid["torches"]
	LoadTimer.mark("paths, ground noise")
	var ground := ChunkMesher.make_material()
	GroundNoise.apply(ground)
	ground.set_shader_parameter("paths", ImageTexture.create_from_image(laid["image"]))
	_ground_owner = self
	LoadTimer.mark("ground textures")
	if pacer != null:
		pacer.stage(0.27, "Raising the cliffs")
		await pacer.breathe()
		if _abandoned():
			return

	var made: Array[Chunk] = []
	for index in layout.size():
		var chunk := Chunk.new()
		add_child(chunk)
		contexts[index]["torches"] = torches.get(index, [])
		chunk.prepare(index, layout[index], generators[index], contexts[index])
		made.append(chunk)
	await _spread(func(index: int) -> void: made[index].gather_terrain(), made.size())
	if _abandoned():
		return
	LoadTimer.mark("chunks: terrain gathered")
	for index in made.size():
		if pacer != null:
			pacer.stage(0.4 + 0.36 * index / made.size(), "Planting the %s" % layout[index])
		await made[index].place(contexts[index], pacer)
		if _abandoned():
			return
		chunks.append(made[index])
	if pacer != null:
		pacer.stage(0.76, "Laying the ground")
	await _spread(func(index: int) -> void: made[index].commit_terrain(), made.size())
	if _abandoned():
		return
	LoadTimer.mark("chunks: mesh worked out")
	for chunk in made:
		chunk.finish()
		if pacer != null:
			await pacer.breathe()
			if _abandoned():
				return

	if pacer != null:
		pacer.stage(0.95, "Digging the dungeons")
	_build_weather()
	_place_dragon()
	LoadTimer.mark("weather, dragon")
	await _build_dungeons()
	LoadTimer.mark("dungeons")
	_build_caves()
	LoadTimer.mark("caves")
	if pacer != null:
		await pacer.breathe()
	if _abandoned():
		return

	## Built after the chunks; its cliffs stand against the outer rims, whatever tier they are.
	var boundary := WorldBoundary.new()
	add_child(boundary)
	boundary.build(layout, terrains, plan["shape_seed"])
	day_night.settle()

	_start_season()
	LoadTimer.mark("boundary, season")
	if pacer != null:
		pacer.stage(0.98, "Waking the monsters")
		await pacer.breathe()
		if _abandoned():
			return
		pacer.stage(1.0, "")
	built = true
	LoadTimer.report("world built")
	## A parked world waits for whoever claims it to say who is playing (reset_for_play).
	if not _held:
		_populate()


## Puts the party in a built world and sets it going.
func _populate() -> void:
	_prewarm_effects()
	_players_root = Node3D.new()
	_players_root.name = "Players"
	add_child(_players_root)
	## Before the party, so nobody new to the world is stood where a statue already is.
	_raise_saved_statues()
	_spawn_players()
	_resume_progress()
	process_mode = Node.PROCESS_MODE_INHERIT
	populated = true
	world_built.emit()
	if "--world-hash" in OS.get_cmdline_user_args():
		fingerprint()


# --- handed over from the title screen ------------------------------------------------------

## Keeps `world` for a match that may be about to start in it, instead of freeing it with the
## title screen: the hero the menu was showing leaves, and the world waits under the root, hidden
## and still. One still being built in stages carries on being built there.
static func park(world: GameWorld) -> void:
	discard_parked()
	if world == null or not world.is_inside_tree():
		return
	world._held = true
	if world._players_root != null:
		world.teardown()
		world.remove_child(world._players_root)
		world._players_root.queue_free()
		world._players_root = null
		world.populated = false
	world.process_mode = Node.PROCESS_MODE_DISABLED
	world.visible = false
	var root := world.get_tree().root
	var parking := root.get_node_or_null(PARKING)
	if parking == null:
		parking = Node.new()
		parking.name = PARKING
		root.add_child(parking)
	world._move_to(parking)
	_parked = world


## The seed of the world that is parked, or 0 if none is.
static func parked_seed() -> int:
	return _parked.seed_built if is_instance_valid(_parked) else 0


## Takes the parked world, if it is the one built from `world_seed`, and puts it under `parent`.
## Anything else that was parked is freed. The caller waits for `built` if it is still being
## built, then calls reset_for_play().
static func claim(world_seed: int, parent: Node) -> GameWorld:
	if world_seed == 0 or parked_seed() != world_seed:
		discard_parked()
		return null
	var world := _parked
	_parked = null
	world._move_to(parent)
	world.visible = true
	return world


static func discard_parked() -> void:
	if is_instance_valid(_parked):
		if _parked.built:
			_parked.queue_free()
		else:
			## Still being built, perhaps on worker threads this moment: it frees itself at the
			## build's next step (_abandoned).
			_parked._discarded = true
	_parked = null


func _move_to(parent: Node) -> void:
	_moving = true
	reparent(parent, false)
	_moving = false


## Makes a claimed world as good as one just built, and puts the party in it. The title
## screen's hero fought in it: the monsters are put back as they were placed, the grass it cut
## grows back, and the day starts where this match's should.
func reset_for_play() -> void:
	for chunk in chunks:
		chunk.respawn_monsters()
	for node in get_tree().get_nodes_in_group(GrassField.GROUP):
		if is_ancestor_of(node):
			(node as GrassField).regrow()
	if ducks != null:
		ducks.clear()
	day_night.restart()
	_held = false
	_populate()


## Does `work` on a worker thread while frames are drawn, or there and then with no pacer.
func _aside(work: Callable) -> void:
	if pacer == null:
		work.call()
		return
	var task := WorkerThreadPool.add_task(work, true)
	_working = [task, false]
	var tree := get_tree()
	while not WorkerThreadPool.is_task_completed(task):
		await tree.process_frame
	_finish_work()
	pacer.rested()


## Does `work` for every index below `count` on the worker threads, all at once. With a pacer,
## frames are drawn while it runs; without, this waits for it there and then.
func _spread(work: Callable, count: int) -> void:
	## High priority, or the pool keeps the task to under a third of its threads; and no more than
	## SPREAD of them. Scripts on many threads get in each other's way: measured on eight cores,
	## three threads built the map fastest, and eight were slower than two.
	var task := WorkerThreadPool.add_group_task(work, count, SPREAD, true)
	_working = [task, true]
	if pacer != null:
		await pacer.wait_for(task)
	_finish_work()


## Waits for whatever is being worked out on worker threads, and lets the pool forget it. The
## threads are working on this world's chunks: it must not be freed under them.
func _finish_work() -> void:
	if _working.is_empty():
		return
	var task: int = _working[0]
	var group: bool = _working[1]
	_working = []
	if group:
		WorkerThreadPool.wait_for_group_task_completion(task)
	else:
		WorkerThreadPool.wait_for_task_completion(task)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_finish_work()


## Whether the world went away while a staged build was letting a frame go by (the menu it was
## the backdrop of was left): there is nothing more to build.
func _abandoned() -> bool:
	if _discarded and not is_queued_for_deletion():
		queue_free()
	return _discarded or not is_inside_tree() or is_queued_for_deletion()


## A number that is the same for two worlds built alike: every node's place in the tree, where it
## stands, and the terrain's own vertices. `--world-hash` prints it, to check that a change to
## how the world is built (in stages, on threads, handed over from the title screen) has not
## changed what is built. The players and the prewarm's specks are left out.
func fingerprint() -> int:
	var total := 0
	var count := 0
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node == _players_root or node.name == &"Prewarm" or node.is_queued_for_deletion():
			continue
		var label := String(node.name)
		if label.begins_with("@") or label.begins_with("_"):
			label = node.get_class()
		var entry := [label, node.get_child_count()]
		if node is Node3D:
			entry.append((node as Node3D).transform.origin.snappedf(0.01))
		if node is MeshInstance3D and (node as MeshInstance3D).mesh is ArrayMesh \
				and node.name == &"Terrain":
			entry.append(((node as MeshInstance3D).mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX])
		if node is Combatant:
			entry.append((node as Combatant).health)
		total = hash([total, entry])
		count += 1
		for child in node.get_children():
			stack.append(child)
	print("[world] fingerprint %d over %d nodes" % [total, count])
	return total


## A spot beside one of the river's sights, for --goto and the captures: the first "bridge", the
## highest "waterfall", the "pond" at its source, a stretch of open "river" (on the water itself)
## or the "bank" beside one. Upstream first, in the order the river runs. Vector3.INF if there is no river.
func river_landmark(kind: String) -> Vector3:
	var cells: Array = river.get("cells", [])
	var best := Vector3.INF
	var best_tile := Vector2i.ZERO
	var best_chunk: Chunk = null
	for cell: int in cells:
		var chunk := chunks[cell]
		## Open river is lowland river: on the mountain it is all ponds and falls between
		## narrow terraces, with nowhere level to stand and watch it from.
		if (kind == "river" or kind == "bank") and layout[cell] == &"mountain":
			continue
		var terrain := chunk.terrain
		var size := terrain.size
		match kind:
			"bridge":
				if not terrain.bridges.is_empty():
					var spec: Dictionary = terrain.bridges[0]
					var from: Vector2i = spec["from"]
					return chunk.global_position + Vector3(from.x * 2.0 - 3.0,
							int(spec["level"]) * ChunkMesher.STEP_HEIGHT, from.y * 2.0 - 3.0)
			"pond":
				var pond: Vector2 = (river["parts"][cell] as Dictionary).get("pond", Vector2.INF)
				if pond != Vector2.INF:
					return _dry_beside(chunk, Vector2i(pond))
			_:
				for z in size:
					for x in size:
						if not terrain.is_water(x, z) or terrain.is_bridge(x, z):
							continue
						var wanted := terrain.level(x, z) == terrain.base_level - 1
						if kind == "waterfall":
							wanted = RiverBuilder.is_below_fall(terrain, x, z)
						elif kind == "bigfall":
							## The foot of a fall of five levels or more: a cliff between tiers.
							wanted = false
							for side in 4:
								var above := RiverBuilder.bed_beyond(terrain, x, z, side)
								wanted = wanted or (not is_nan(above) and above - terrain.level(x, z) >= 5)
						if not wanted:
							continue
						var at := chunk.global_position + Vector3((x + 0.5) * 2.0,
								(terrain.level(x, z) + 1) * ChunkMesher.STEP_HEIGHT, (z + 0.5) * 2.0)
						if kind == "river":
							return at
						if kind == "bank":
							return _dry_beside(chunk, Vector2i(x, z))
						if best == Vector3.INF or at.y > best.y:
							best = at
							best_tile = Vector2i(x, z)
							best_chunk = chunk
	## Somewhere dry to stand and look at it from, not the water itself.
	return _dry_beside(best_chunk, best_tile) if best_chunk != null else best


## The nearest dry, flat tile to `tile` in `chunk`, on top of it.
func _dry_beside(chunk: Chunk, tile: Vector2i) -> Vector3:
	var terrain := chunk.terrain
	for reach in range(1, 10):
		for dz in range(-reach, reach + 1):
			for dx in range(-reach, reach + 1):
				var x := tile.x + dx
				var z := tile.y + dz
				if terrain.in_bounds(x, z) and not terrain.is_water(x, z) \
						and not terrain.is_hole(x, z) and not terrain.is_slope(x, z):
					return chunk.global_position + Vector3((x + 0.5) * 2.0,
							terrain.level(x, z) * ChunkMesher.STEP_HEIGHT, (z + 0.5) * 2.0)
	return Vector3.INF


## The tracks in snow and sand, and summer's grass bending round whoever walks through it, are
## driven from here, every frame. The ground material is shared between matches, so the tracks
## are taken off it again as well as put on.
var trails: GroundTrails


## The ground's material outlives the match: it must not keep this one's paths.
func _exit_tree() -> void:
	if _moving:
		return
	_finish_work()
	if _ground_owner != self:
		return
	_ground_owner = null
	ChunkMesher.make_material().set_shader_parameter("paths", null)
	GroundTrails.detach(ChunkMesher.make_material())
	GroundNoise.clear(ChunkMesher.make_material())


func _start_season() -> void:
	var ground := ChunkMesher.make_material()
	ground.set_shader_parameter("snowy", Season.current == Season.Kind.WINTER)
	GroundTrails.detach(ground)
	## Only where there is snow or sand for anything to leave tracks in.
	for biome_id in layout:
		if GroundTrails.surface_of(biome_id) != GroundTrails.Surface.NONE:
			trails = GroundTrails.new()
			add_child(trails)
			trails.attach(ground, layout)
			break


func _process(delta: float) -> void:
	if not is_inside_tree():
		return
	_tick_autosave(delta)
	_update_drawn_chunks()
	match Season.current:
		Season.Kind.SUMMER:
			GrassField.apply_pushers(GrassField.material(), GrassField.collect_pushers(get_tree()))
		Season.Kind.FALL:
			LeafField.apply_pushers(GrassField.collect_pushers(get_tree()))


func _physics_process(delta: float) -> void:
	if Season.current == Season.Kind.FALL and is_inside_tree():
		LeafField.kick_from_bodies(get_tree())
		## The wind picks leaves up a few times a second, round this machine's players.
		_wind_check -= delta
		if wind != null and _wind_check <= 0.0:
			_wind_check = WIND_CHECK
			LeafField.lift_all(get_tree(), wind, wind._watchers())


## Called before this world is freed. queue_free() is deferred, so without this the registry
## still reports the old bodies as valid while the new world is deciding what to spawn.
func teardown() -> void:
	if SaveManager.world_flush == save_progress:
		SaveManager.world_flush = Callable()
	if PlayerRegistry.roster_changed.is_connected(reconcile_players):
		PlayerRegistry.roster_changed.disconnect(reconcile_players)
	for pid in PlayerRegistry.all_pids():
		PlayerRegistry.despawn(pid)
	PlayerRegistry.bodies.clear()


# --- saved worlds -------------------------------------------------------------------------

## Seconds between autosaves of a saved world.
const AUTOSAVE_EVERY := 120.0
var _autosave_left: float = AUTOSAVE_EVERY
## Saved kits that arrived for a player whose body this machine has not built yet (the roster
## and the world can reach a client in either order); applied when the body is spawned.
var _pending_restore: Dictionary = {}


## The chunk whose square of the map `point` lies in, or null off the map.
func chunk_containing(point: Vector3) -> Chunk:
	var cell := Vector2i((Vector2(point.x, point.z) / WorldGenerator.CHUNK_SIZE).floor())
	if cell.x < 0 or cell.y < 0 or cell.x >= WorldGenerator.GRID or cell.y >= WorldGenerator.GRID:
		return null
	var index := cell.y * WorldGenerator.GRID + cell.x
	return chunks[index] if index < chunks.size() else null


# --- statues ----------------------------------------------------------------------------------

## The statue called `key` (PlayerStatue): "Statue_<hero>" for a hero nobody is playing,
## "Statue_P<pid>" for a player who has turned into theirs.
func statue(key: String) -> PlayerStatue:
	if _players_root == null:
		return null
	var found := _players_root.get_node_or_null("Statues/" + key) as PlayerStatue
	return found if found != null and not found.is_queued_for_deletion() else null


static func statue_key(hero: StringName) -> String:
	return "Statue_%s" % hero


static func live_statue_key(pid: int) -> String:
	return "Statue_P%d" % pid


## On this machine: stands a statue of `hero` at `at`, facing `yaw`. Called with the same
## things on every machine, so it is the same statue in the same place on each. One already
## there under that name is moved instead.
func raise_statue(key: String, hero: StringName, state: Dictionary, at: Vector3, yaw: float,
		pose: int, pid: int = -1) -> PlayerStatue:
	if _players_root == null or not at.is_finite():
		return null
	var root := _players_root.get_node_or_null("Statues") as Node3D
	if root == null:
		root = Node3D.new()
		root.name = "Statues"
		_players_root.add_child(root)
	var standing := statue(key)
	if standing == null:
		standing = PlayerStatue.new()
		standing.name = key
		standing.raise(hero, state, pose, pid)
		root.add_child(standing)
	standing.global_position = at
	standing.rotation.y = yaw
	standing.reset_physics_interpolation()
	return standing


## On this machine: takes the statue called `key` away.
func drop_statue(key: String) -> void:
	var standing := statue(key)
	if standing != null:
		standing.get_parent().remove_child(standing)
		standing.queue_free()


## Host: a statue for every machine, in a puff of smoke if anyone is there to see it appear.
func _broadcast_statue(key: String, hero: StringName, state: Dictionary, at: Vector3,
		yaw: float, smoke: bool) -> void:
	var pose := randi()
	if NetworkManager.is_networked():
		_net_raise_statue.rpc(key, hero, state, at, yaw, pose, -1, smoke)
	_net_raise_statue(key, hero, state, at, yaw, pose, -1, smoke)


@rpc("authority", "call_remote", "reliable")
func _net_raise_statue(key: String, hero: StringName, state: Dictionary, at: Vector3,
		yaw: float, pose: int, pid: int = -1, smoke: bool = false) -> void:
	var standing := raise_statue(key, hero, state, at, yaw, pose, pid)
	if standing == null:
		return
	## Onto the ground under it, once the ground is there to be found.
	_settle_statue(standing)
	if smoke:
		PlayerStatue.puff(get_tree(), at)


func _settle_statue(standing: PlayerStatue) -> void:
	for _frame in 2:
		await get_tree().physics_frame
	if is_instance_valid(standing):
		standing.settle()


@rpc("authority", "call_remote", "reliable")
func _net_drop_statue(key: String, smoke: bool = false) -> void:
	var standing := statue(key)
	if standing != null and smoke:
		PlayerStatue.puff(get_tree(), standing.global_position)
	drop_statue(key)


func _broadcast_drop_statue(key: String, smoke: bool) -> void:
	if NetworkManager.is_networked():
		_net_drop_statue.rpc(key, smoke)
	_net_drop_statue(key, smoke)


## Host, as a saved world opens: every hero it knows that nobody is playing this session stands
## as a statue where they were left.
func _raise_saved_statues() -> void:
	if GameState.world == null or not NetworkManager.is_host():
		return
	var playing: Array[StringName] = []
	for pid in PlayerRegistry.all_pids():
		playing.append(PlayerRegistry.archetype_of(pid))
	for hero_name: String in GameState.world.characters:
		var hero := StringName(hero_name)
		var state: Variant = GameState.world.characters[hero_name]
		if playing.has(hero) or not state is Dictionary or ArchetypeDB.get_archetype(hero) == null:
			continue
		var at: Variant = (state as Dictionary).get("position", null)
		if not at is Vector3 or not PlayerCharacter.is_resumable(get_tree(), at):
			continue
		var view: Variant = (state as Dictionary).get("view", null)
		var yaw: float = (view as Vector3).x + PI if view is Vector3 else 0.0
		_broadcast_statue(statue_key(hero), hero, state, at, yaw, false)


## Host: `body`'s player has left a match that is carrying on. What they had is kept (in the save,
## if there is one), and they stand as a statue where they were.
func _leave_statue(body: PlayerCharacter) -> void:
	if body == null or body.archetype == null or body.is_dead:
		return
	var hero := body.archetype.id
	var at := body.resume_position if body.resume_position.is_finite() else body.global_position
	var as_statue := statue(live_statue_key(body.pid))
	if as_statue != null:
		at = as_statue.global_position
		_broadcast_drop_statue(String(as_statue.name), false)
	var state := body.save_state()
	state["position"] = at
	if GameState.world != null:
		GameState.world.characters[String(hero)] = state
	_broadcast_statue(statue_key(hero), hero, state, at, body.rotation.y, true)


## Picks up where the world left off. The host lays its save (if this is a saved world) over the
## fresh build; a client asks the host what has changed so far -- which is also how someone
## joining mid-match sees the chests already opened, the party's gold and everyone's kit.
func _resume_progress() -> void:
	if NetworkManager.is_host():
		if GameState.world != null:
			WorldPersistence.apply_world(self, GameState.world)
			SaveManager.world_flush = save_progress
	else:
		_request_catch_up.rpc_id(1)


## Host: writes the match into its save and the save to disk. A no-op in an unsaved match.
func save_progress() -> void:
	if not NetworkManager.is_host() or GameState.world == null or not is_inside_tree():
		return
	WorldPersistence.capture(self, GameState.world)
	SaveManager.save_world(GameState.world)
	_autosave_left = AUTOSAVE_EVERY


func _tick_autosave(delta: float) -> void:
	if GameState.world == null or not NetworkManager.is_host() \
			or GameState.phase != GameState.Phase.PLAYING or get_tree().paused:
		return
	GameState.world.play_time_seconds += delta
	_autosave_left -= delta
	if _autosave_left <= 0.0:
		save_progress()


@rpc("any_peer", "call_remote", "reliable")
func _request_catch_up() -> void:
	if not NetworkManager.is_host():
		return
	var peer := multiplayer.get_remote_sender_id()
	var opened := PackedStringArray()
	for node in get_tree().get_nodes_in_group("chests"):
		var chest := node as TreasureChest
		if chest != null and chest.is_open:
			opened.append(String(chest.name))
	_net_catch_up.rpc_id(peer, opened, GameState.gold, DungeonEntrance.revealed_names(get_tree()),
			unlocked_chests(), day_night.time)
	for pid: int in PlayerRegistry.bodies:
		var body := PlayerRegistry.body_of(pid) as PlayerCharacter
		if body != null:
			_net_restore_player.rpc_id(peer, pid, body.save_state())
	for node in get_tree().get_nodes_in_group(PlayerStatue.GROUP):
		var standing := node as PlayerStatue
		if standing != null and not standing.is_queued_for_deletion():
			_net_raise_statue.rpc_id(peer, String(standing.name), standing.hero, standing.state,
					standing.global_position, standing.rotation.y, standing.pose_seed,
					standing.owner_pid)


@rpc("authority", "call_remote", "reliable")
func _net_catch_up(opened: PackedStringArray, gold: int, revealed: PackedStringArray = [],
		unlocked: PackedStringArray = [], time_of_day: float = DayNight.MORNING) -> void:
	day_night.time = time_of_day
	WorldPersistence.open_chests(get_tree(), opened)
	GameState.gold = gold
	DungeonEntrance.reveal_named(get_tree(), revealed)
	WorldPersistence.unlock_chests(get_tree(), unlocked)


## Big chests whose guardian has been beaten but which are still shut.
func unlocked_chests() -> PackedStringArray:
	var names := PackedStringArray()
	for dungeon in Dungeon.all(get_tree()):
		if dungeon.big_chest != null and not dungeon.big_chest.locked and not dungeon.big_chest.is_open:
			names.append(String(dungeon.big_chest.name))
	## And the locked doors that have been opened, which are remembered the same way.
	names.append_array(DungeonDoor.unlocked_names(get_tree()))
	## And the rooms whose chests have been given up (RoomPuzzle).
	names.append_array(RoomPuzzle.solved_names(get_tree()))
	return names


## Host: someone has just appeared whose hero this world remembers. Sent once the roster that
## brings them has gone out, so the other machines have built the body it is addressed to.
func _broadcast_restore(pid: int, state: Dictionary) -> void:
	if not is_inside_tree():
		return
	if NetworkManager.is_networked():
		_net_restore_player.rpc(pid, state)
	_net_restore_player(pid, state)


@rpc("authority", "call_remote", "reliable")
func _net_restore_player(pid: int, state: Dictionary) -> void:
	var body := PlayerRegistry.body_of(pid) as PlayerCharacter
	if body == null:
		_pending_restore[pid] = state
		return
	body.restore_state(state)


## Every dungeon scene, instanced on every machine and placed off the edge of the map.
func _build_dungeons() -> void:
	var root := Node3D.new()
	root.name = "Dungeons"
	add_child(root)
	for index in Dungeon.IDS.size():
		var id := Dungeon.IDS[index]
		var packed := load(Dungeon.scene_path(id)) as PackedScene
		if packed == null:
			push_warning("No dungeon scene for %s" % id)
			continue
		var dungeon := packed.instantiate() as Dungeon
		if dungeon == null:
			push_warning("%s is not a Dungeon scene" % Dungeon.scene_path(id))
			continue
		dungeon.dungeon_id = id
		root.add_child(dungeon)
		dungeon.build(index)
		dungeons.append(dungeon)
		if pacer != null:
			await pacer.breathe()
			if _abandoned():
				return


## The room behind every door in a cliff (CaveRoom), on every machine, in a row beyond the
## dungeons, in the order the chunks hold their doors.
func _build_caves() -> void:
	var root := Node3D.new()
	root.name = "Caves"
	add_child(root)
	for chunk in chunks:
		for door in chunk.caves:
			var room := CaveRoom.make(door.dungeon_id, door.cave_kind as CaveRoom.Kind, chunk.index,
					door.cave_number)
			root.add_child(room)
			room.build(caves.size())
			caves.append(room)
	## And the insides of the house and the shop in town, carrying on along the same row.
	for chunk in chunks:
		if chunk.house != null:
			var room := HouseRoom.make(chunk.house.dungeon_id)
			root.add_child(room)
			room.build(caves.size() + houses.size())
			houses.append(room)
		if chunk.store != null:
			var room := ShopRoom.make(chunk.store.dungeon_id)
			root.add_child(room)
			room.build(caves.size() + houses.size())
			houses.append(room)


## World position of the foot of the mountain's road up, on the rim walkway.
func ascent_foot() -> Vector3:
	var mountain := chunk_of_biome(&"mountain")
	if mountain == null:
		return Vector3.ZERO
	var side: int = WorldGenerator.context(tiers, mountain.index)["ascent_side"]
	var foot := WorldGenerator.ascent_foot_tile(side, WorldGenerator.CHUNK_TILES)
	var tile := WorldGenerator._from_side(WorldGenerator.CHUNK_TILES, side, foot.z, foot.y)
	return mountain.global_position + mountain._tile_centre(tile.x, tile.y)


## Unit vector pointing up the ascent ramp, from the rim towards the summit.
func ascent_direction() -> Vector3:
	var mountain := chunk_of_biome(&"mountain")
	if mountain == null:
		return Vector3.FORWARD
	var side: int = WorldGenerator.context(tiers, mountain.index)["ascent_side"]
	return -Vector3(ChunkMesher.NEIGHBOUR_DX[side], 0.0, ChunkMesher.NEIGHBOUR_DZ[side])


## Draws the chunk each local player stands in and the eight round it, and the mountain; the
## rest of the map is not drawn at all. A chunk is 128 m across, further than the camera sees
## on the ground, so the next ring out is never in view -- except the mountain, which stands
## tall enough to be seen from anywhere and is the thing everyone is heading for.
## Only drawing: everything in a hidden chunk keeps running, and its skeletons stay drawn (they
## can follow a player out of it).
func _update_drawn_chunks() -> void:
	var wanted := {}
	var mountain := layout.find(&"mountain")
	if mountain >= 0:
		wanted[mountain] = true
	var anyone := false
	for pid in PlayerRegistry.local_pids():
		var body := PlayerRegistry.body_of(pid) as Node3D
		if body == null:
			continue
		anyone = true
		var cell := Vector2i((Vector2(body.global_position.x, body.global_position.z)
				/ WorldGenerator.CHUNK_SIZE).floor())
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var at := cell + Vector2i(dx, dz)
				if at.x >= 0 and at.y >= 0 and at.x < WorldGenerator.GRID and at.y < WorldGenerator.GRID:
					wanted[at.y * WorldGenerator.GRID + at.x] = true
	for index in chunks.size():
		var on := draw_all or not anyone or wanted.has(index)
		if _drawn.get(index, not on) != on:
			_drawn[index] = on
			chunks[index].set_drawn(on)
	## A dungeon is drawn, lights and all, only while someone here is down in it.
	for dungeon in dungeons:
		var inside := draw_all or draw_dungeons
		for pid in PlayerRegistry.local_pids():
			var body := PlayerRegistry.body_of(pid) as Node3D
			if body != null and dungeon.bounds.has_point(body.global_position):
				inside = true
		if dungeon.visible != inside:
			dungeon.visible = inside


## How many chunks are being drawn right now.
func drawn_chunk_count() -> int:
	var count := 0
	for index in chunks.size():
		if _drawn.get(index, true):
			count += 1
	return count


func chunk_of_biome(biome_id: StringName) -> Chunk:
	for chunk in chunks:
		if chunk.biome.id == biome_id:
			return chunk
	return null


## The dragon stands on the highest tile of the mountain chunk, which is also where the arena
## and the long fall back down will go in Milestone 4.
func _place_dragon() -> void:
	var mountain := chunk_of_biome(&"mountain")
	if mountain == null:
		return
	## The centre of the flat summit platform, not merely the highest tile: the arena is carved
	## by the generator and the whole fight -- engagement, reset, where fire lands -- is measured
	## from its middle.
	var centre := mountain.centre_tile_position()
	dragon = Dragon.new()
	add_child(dragon)
	dragon.global_position = centre + Vector3.UP * 0.5
	dragon.configure(centre, WorldGenerator.arena_radius())
	## Facing the middle of the map, so it is looking at the party as they climb.
	dragon.look_at_from_position(dragon.global_position,
			Vector3(WorldGenerator.map_centre().x, dragon.global_position.y,
					WorldGenerator.map_centre().z), Vector3.UP)
	dragon.reset_physics_interpolation()
	dragon.defeated.connect(_on_dragon_defeated)


## Killing the dragon is how the game is won, so this is the one death in the game that ends
## the match rather than dropping loot.
func _on_dragon_defeated() -> void:
	GameState.phase = GameState.Phase.VICTORY
	## Counted per save slot; the counter drives the "Veteran Slayer" achievement.
	SaveManager.add_stat(&"dragons_slain")
	Achievements.grant(&"dragon_slain")
	Achievements.evaluate()
	SaveManager.save_game()
	## A saved world remembers the kill; the dragon itself is back on the next load.
	if GameState.world != null and NetworkManager.is_host():
		GameState.world.dragons_slain += 1
		save_progress()


## The party starts together in town: it is the only chunk with no monsters, and starting at the
## shop is the shape the whole run hangs off.
func _spawn_players() -> void:
	reconcile_players()
	## Re-run whenever the roster changes, so someone joining a match already in progress walks
	## into the world instead of watching an empty lobby -- and so a player who quits leaves no
	## body behind.
	PlayerRegistry.roster_changed.connect(reconcile_players)


## Brings the bodies in the world into line with the roster. Idempotent, because it runs on
## every roster change on every peer and most of those changes affect nobody.
func reconcile_players() -> void:
	if _players_root == null:
		return
	for pid in PlayerRegistry.all_pids():
		if PlayerRegistry.body_of(pid) == null:
			_spawn_player(pid)
	for pid: int in PlayerRegistry.bodies.keys():
		if not PlayerRegistry.roster.has(pid):
			var body := PlayerRegistry.body_of(pid)
			if body != null:
				## Someone leaving a match that goes on without them. (Not the match itself
				## ending, when the roster empties.)
				if NetworkManager.is_host() and not PlayerRegistry.roster.is_empty():
					_leave_statue(body as PlayerCharacter)
				body.queue_free()
			PlayerRegistry.despawn(pid)


func _spawn_player(pid: int) -> void:
	var archetype := ArchetypeDB.get_archetype(PlayerRegistry.archetype_of(pid))
	if archetype == null:
		return
	var town := chunk_of_biome(&"town")
	var rng := GameState.chunk_rng(999)
	var origin := town.ground_spawn(rng) if town != null else WorldGenerator.map_centre()

	var player := PlayerCharacter.new()
	player.name = "Player_%d" % pid
	Chunk._add_body_shape(player, 0.42, 1.6)
	_players_root.add_child(player)
	## Spread by slot rather than by arrival order, so the same pid lands in the same spot on
	## every peer even if the roster arrived in a different order.
	## By position in the sorted roster, which every peer agrees on. The pid itself will not do:
	## two machines' first players can share a remainder and land on the same spot.
	var order := PlayerRegistry.all_pids()
	order.sort()
	var angle := TAU * float(maxi(0, order.find(pid))) / 8.0
	var spot := origin + Vector3(
		cos(angle) * PLAYER_SPAWN_SPREAD, 1.0, sin(angle) * PLAYER_SPAWN_SPREAD)
	## Not on the head of a hero left standing there as a statue: a step further out.
	for _try in 6:
		var taken := false
		for node in get_tree().get_nodes_in_group(PlayerStatue.GROUP):
			var gap := (node as Node3D).global_position - spot
			taken = taken or Vector2(gap.x, gap.z).length() < PlayerStatue.BASE + 0.4
		if not taken:
			break
		spot += Vector3(cos(angle), 0.0, sin(angle)) * 1.7
	player.global_position = spot
	player.reset_physics_interpolation()
	player.configure(pid, archetype)
	_add_player_sync(player)
	if _pending_restore.has(pid):
		player.restore_state(_pending_restore[pid])
		_pending_restore.erase(pid)
	elif NetworkManager.is_host():
		var saved := WorldPersistence.character_for(GameState.world, archetype.id)
		## Their statue comes down, and they start from wherever it has been pushed to.
		var standing := statue(statue_key(archetype.id))
		if standing != null:
			saved = (saved if not saved.is_empty() else standing.state).duplicate(true)
			saved["position"] = standing.global_position
			_broadcast_drop_statue(String(standing.name), true)
		if not saved.is_empty():
			_broadcast_restore.call_deferred(pid, saved)


## Position and facing are pushed by whichever peer owns the player. Built in code rather than
## authored in a scene because the players themselves are built in code, and a synchroniser
## configured anywhere else would have to guess at the node path.
func _add_player_sync(player: PlayerCharacter) -> void:
	if not NetworkManager.is_networked():
		return
	var config := SceneReplicationConfig.new()
	## `blocking` rides along because the host is the one that applies a block when a hit lands.
	## `fidget` so a player left exercising is seen exercising everywhere.
	## `charge_level` so everyone sees a charge building -- the tell before a spin or a flurry.
	for property in [".:position", ".:rotation", ".:velocity", ".:blocking", ".:fidget",
			".:charge_level"]:
		config.add_property(NodePath(property))
		config.property_set_replication_mode(NodePath(property),
				SceneReplicationConfig.REPLICATION_MODE_ALWAYS)
	## Where they would be put back next session and how their camera sits, so the host (which
	## writes the save) knows it for every player, not only its own. Rarely changes.
	for property in [".:resume_position", ".:resume_view", ".:is_statue"]:
		config.add_property(NodePath(property))
		config.property_set_replication_mode(NodePath(property),
				SceneReplicationConfig.REPLICATION_MODE_ON_CHANGE)
	var sync := MultiplayerSynchronizer.new()
	sync.name = "Sync"
	sync.replication_config = config
	sync.replication_interval = 0.033
	player.add_child(sync)
	sync.set_multiplayer_authority(PlayerRegistry.peer_of(player.pid))


## Draws one of every runtime-built effect once, out of sight, during the load.
##
## The first time a material reaches the screen its shader is compiled, and that compile is a
## stall of a hundred milliseconds or more. Left to happen naturally it lands on the frame the
## dragon first breathes fire -- a hitch precisely when the fight starts. Paying it here moves
## it into a moment nobody is playing through.
func _prewarm_effects() -> void:
	var hidden := Vector3(0.0, Combatant.KILL_HEIGHT - 200.0, 0.0)

	var fire := FirePatch.new()
	add_child(fire)
	fire.ignite(hidden, 1.0)

	var bolt := MeshInstance3D.new()
	bolt.mesh = BoxMesh.new()
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color.WHITE
	glow.emission_enabled = true
	glow.emission = Color.WHITE
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bolt.material_override = glow
	bolt.position = hidden
	add_child(bolt)

	## Scenery and gear. Every distinct prop model in this map, and every item, drawn once at a
	## speck of its size right where the party is standing. Walking towards a chunk used to
	## stall for a seventh of a second each time a kind of tree or rock came into view for the
	## first time; this pays for all of them during the load instead. Unlike the fire above they
	## have to be in front of a camera to count, so they sit at the spawn, far too small to see.
	var warm := Node3D.new()
	warm.name = "Prewarm"
	add_child(warm)
	var town := chunk_of_biome(&"town")
	warm.global_position = (town.centre_tile_position() if town != null
			else WorldGenerator.map_centre()) + Vector3.UP * 1.0
	var seen := {}
	for biome_id in layout:
		for prop: Dictionary in BiomeLibrary.get_biome(biome_id).props:
			if seen.has(prop["path"]):
				continue
			seen[prop["path"]] = true
			if PineTree.is_pine(prop["path"]):
				var pine := PineTree.make(PineTree.look_of(prop["path"]), seen.size())
				pine.scale = Vector3.ONE * 0.002
				warm.add_child(pine)
				continue
			if BroadTree.is_broad(prop["path"]):
				var tree := BroadTree.stand_in(prop["path"], 0.002, seen.size())
				warm.add_child(tree)
				continue
			var packed := load(prop["path"]) as PackedScene
			if packed != null:
				var model := packed.instantiate() as Node3D
				model.scale = Vector3.ONE * 0.002
				warm.add_child(model)
	## Skeletons too: a skinned model is a different shader from a tree, and the first one to
	## walk into draw range paid for it mid-stride.
	for monster_id: StringName in MonsterDB.all_ids():
		var packed := load(MonsterDB.get_monster(monster_id).model_path) as PackedScene
		if packed != null:
			var model := packed.instantiate() as Node3D
			model.scale = Vector3.ONE * 0.002
			warm.add_child(model)
	for item in ItemDB.ORDER:
		var gear := ItemDB.build_model(item)
		gear.scale = Vector3.ONE * 0.002
		warm.add_child(gear)
	## The effects packs' fire, explosion, ring and bolt, at their own size: their pictures face
	## the camera whatever they are scaled to. Under the loading screen, so nobody sees them.
	Vfx.prewarm(warm)

	## A few frames, so the panes' cameras exist and have drawn everything at least once.
	for _frame in 6:
		await get_tree().process_frame
	fire.queue_free()
	bolt.queue_free()
	warm.queue_free()


## The season's weather, on this machine only (nothing of it is sent): wind in the fall, rain
## in the spring, snow in the winter -- blown about by a wind of its own, as hard as the snow is
## heavy. Summer's heat is in each pane's picture (PostProcess).
func _build_weather() -> void:
	ducks = RiverDucks.new()
	ducks.name = "Ducks"
	add_child(ducks)
	if not Weather.enabled:
		return
	match Season.current:
		Season.Kind.FALL:
			wind = Wind.new()
			wind.name = "Wind"
			add_child(wind)
		Season.Kind.SPRING, Season.Kind.WINTER:
			weather = Weather.new()
			weather.name = "Weather"
			weather.kind = Weather.Kind.SNOW if Season.current == Season.Kind.WINTER \
					else Weather.Kind.RAIN
			if weather.kind == Weather.Kind.SNOW:
				wind = Wind.new()
				wind.name = "Wind"
				add_child(wind)
				weather.wind = wind
			add_child(weather)
			## Rain comes out of a grey sky.
			if weather.kind == Weather.Kind.RAIN and day_night != null:
				day_night.set_overcast(1.0)


func _build_environment() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := DayNight.make_sky()
	sky.sky_material = sky_material
	environment.sky = sky
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	## A flat colour rather than the sky itself: it changes all day long, and reading it off the
	## sky each time would mean working the sky's light out again.
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	## Distant chunks fade rather than popping at the far plane; the map is 256 m across and the
	## camera can see a long way from the mountain.
	environment.fog_enabled = true
	environment.fog_light_color = Color(0.72, 0.8, 0.88)
	## Thinned to match the larger map: at the old density the far side of a 512 m world
	## disappeared into haze entirely, including the mountain the party is walking towards.
	environment.fog_density = DayNight.CLEAR_FOG
	## The haze thins the sky behind it rather than hiding it, or the clouds and stars would be
	## lost in a flat wash of the haze's colour (as the whole sky was before it had any).
	environment.fog_sky_affect = 0.3
	## A colour grade over the whole scene (PostProcess): the art kits' flat palettes read a
	## little washed out under the sky light and haze, so saturation is pushed up, contrast a
	## touch with it, and the whole picture warmed a little. Applied after tonemapping, so it
	## costs one pass and changes no lighting.
	PostProcess.grade(environment)

	var world_environment := WorldEnvironment.new()
	world_environment.name = "WorldEnvironment"
	world_environment.environment = environment
	add_child(world_environment)

	day_night = DayNight.new()
	add_child(day_night)
	day_night.setup(environment, sky_material)
