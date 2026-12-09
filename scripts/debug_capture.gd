class_name DebugCapture
extends Node

## Renders the running game for a moment and writes a PNG, so a change can be checked visually
## without a person watching the window.
##
##   Godot --path . -- --solo --slots=2 --capture=/tmp/shot.png --capture-delay=6
##
## Needs a real window: headless has no renderer, so the captured image would be blank.

var path: String = "user://capture.png"
var delay: float = 5.0
var follow_up: int = 0
## `--capture-overview`: photograph the whole map from above instead of through a player's pane.
## The way to see the shape of the world -- tiers, ramps, coast -- in one picture.
var overview: bool = false
## `--capture-overview=mountain`: just the mountain, from closer, to see its terraces and ramps.
var overview_focus: String = ""
## `--capture-overview --capture-annotate`: the whole map straight down, flat (orthographic),
## with the chunk borders ruled over it and a labelled marker at every dungeon's way in.
var annotate: bool = false
## `--capture-gear`: hand every local player the full set of gear and open the first one's gear
## panel before the photograph, to check the panel and the hotkey row without playing to them.
var wheel: bool = false
var gear: bool = false
## `--capture-map`: open the overhead map (the M key) before the photograph.
var map: bool = false
## `--capture-shop`: hand the first player a few bugs and open the shop's list.
var shop: bool = false
## `--capture-shop=store` talks to the shopkeeper instead (`store:<item>` puts the cursor on one).
var shop_view: String = ""
## With `--capture-shop=look`: stand in front of the stall instead of opening its list.
var look_only: bool = false
## `--capture-rock`: give the first player a power glove, stand them by the nearest rock, lift
## it, and throw it a moment before the photograph so the pieces are in the air.
var rock: bool = false
## `--capture-lobby` (without --solo): open the character select with four seats filled --
## different heroes, two of them locked in -- to check the cards and the 3D previews.
var lobby: bool = false
## `--capture-lobby=worlds`: the world page instead. Either way, the most recently played saved
## world (if there is one) is the one the seats are filled for, so their cards show its heroes.
var lobby_view: String = ""
## `--capture-tree`: stand the first player a few steps from the nearest broadleaf tree, to see
## the ring of leaves under it in the fall.
var tree: bool = false
var _at_tree: bool = false
## `--capture-cave`: stand the first player in front of the nearest open door in a cliff, looking
## at it. `=secret` picks one stopped up with cracked rock, `=side` looks from an angle, `=near`
## from close by, `=well` goes to the town well instead (from above), and `=in` stands them in the doorway, which should take them through it.
## `--capture-wind`: a whirlwind (Wind) five metres in front of the first player, in the fall.
## `--capture-sun`: the first player's camera turned to face the sun (with `--time=0.03`, low).
var wind_view: bool = false
var _wind_set: bool = false
var _wind_told: bool = false
var sun_view: bool = false
## `--capture-gems`: one gem of each value lying in a row in front of the first player, close up.
var gems: bool = false
## `--capture-found=<item>`: the first player takes that item out of a chest a moment before the
## photograph, and is caught holding it up, with the camera in close and the message showing.
## `--capture-found-at=<seconds>` is how long before the photograph (default 1.6).
var found_item: String = ""
var found_at: float = 1.6
var _found_done: bool = false
var _gems_laid: bool = false
var cave: bool = false
var cave_view: String = ""
## `--capture-yard`: stand the first player outside the graveyard's gate, looking in. `=in` just
## inside it, `=top` looking down from the gate, `=wild` out among the graveyard's dead trees.
## `--capture-yard=goods` stands them by the nearest stack of goods (DecorField) instead, and
## `=rocks` by the nearest of its boulders.
var yard: bool = false
var yard_view: String = ""
var _at_yard: bool = false
## `--capture-room=<dungeon id>[:x,z[:pitch]]`: stand the first player in a dungeon, at that
## spot of its own space (or where it is come into). `house` is the town's house, `house:out`
## the street in front of it, and `cave:<kind>` the first room of that sort behind a cliff door
## (chest, monsters, fairy, heart, shop).
var room_view: String = ""
var _at_cave: bool = false
## `--capture-walk`: walk the first player in a curve for the last few seconds before the
## photograph, swinging twice on the way -- to see tracks in the snow and grass bending and
## being cut.
var walk: bool = false
## `--capture-armor=N`: every local player at armour level N, stood in a row facing the first
## player's camera, to compare the dyed clothes.
var armor: int = -1
## `--capture-arms` (with --capture-armor): each hero in the row holds the sword and the shield
## of their place in it -- the first the ones they start with, the last the best.
## `--capture-arms=swing` swings the weapons as well, `=charge` holds a full charge and `=block`
## raises the shields, `=back` turns them round (`side` a quarter), `=drink` has each drain their mug and `=bomb` has each set a bomb down. Heroes other than the Knight stand as: nothing found, the weapon, the
## other hand, both.
var arms: bool = false
var arms_view: String = ""
## `--capture-dragon=<clip>@<seconds>`: stand the first player in front of the dragon and hold it
## in one of its attack poses (claw, breath, tail_sweep, wing_flap, roar, death, rest).
## `--capture-dragon=fly@<seconds>`: send it on a flight, stand the player under the route a
## little ahead of it, and photograph it that many seconds into the flight, breathing fire.
var dragon_view: String = ""
## `--capture-breath-at=<seconds>`: with `--capture-dragon=breath@...`, how far into its fire the
## photograph is taken.
var breath_at: float = 0.6
## `--capture-charge=aura`: line the local players up fully charged. `=release`: line them up
## and let every charged attack go a moment before the photograph.
var charge_view: String = ""
## `--capture-raft`: hand the first player a raft and put them on the river, drifting.
var raft: bool = false
## `--capture-dropin`: two seconds before the photograph someone joins on a spare controller,
## to see the screen split again around them.
var drop_in: bool = false
var _dropped: bool = false
var _rafted: bool = false
var _charge_released: bool = false
var _dragon_started: bool = false
## `--capture-dragon=fight@SECONDS`: every local hero, played by a script, fights the dragon on
## its summit, shown in the first player's pane, full screen.
var _fighters: Array[PlayerCharacter] = []
var _fight_side: float = 0.0
var _fight_swing: Dictionary = {}
var _armored: bool = false
var _walk_step: int = 0
var _thrown: bool = false
## `--capture-touch` (with `--touch`): fingers made up by a script work the first pane's touch
## controls before the photograph -- one walks on the stick, another taps the sword and then
## Gear -- and what came of it is printed.
var touch: bool = false
var _touch_step: int = 0
var _touch_from := Vector3.ZERO
## `--capture-statue`: a row of other heroes' statues in front of the first player, who reads a
## plaque, shoves one, knocks one with the sword, and turns into their own and back.
var statues: bool = false
var _statue_step := 0
var statue_back: bool = false
var statue_look: bool = false
var statue_view: String = ""
var _touch_yaw := 0.0
var _touch_chest: TreasureChest
var _geared: bool = false
var _rock_step: int = 0

var _elapsed: float = 0.0
var _shots: int = 0
## Set before the first await. _process keeps running while a coroutine is suspended, so
## without this every subsequent frame starts another capture and the run never ends.
var _busy: bool = false


func _process(delta: float) -> void:
	if _busy:
		return
	_elapsed += delta
	if lobby:
		lobby = false
		_fill_lobby()
	if touch:
		_drive_touch()
	if map and _elapsed > delay - 1.0:
		map = false
		(get_parent() as Main).toggle_map()
	if shop and _elapsed > delay - 1.0:
		shop = false
		var buyer := PlayerRegistry.body_of(PlayerRegistry.local_pids()[0]) as PlayerCharacter
		buyer.bugs = 4
		GameState.gold += 120
		## The Bug Collector's counter in town; with `--capture-shop=store` the shopkeeper's, and
		## with `=cave` a secret shop's. `storelook` and `cavelook` stand back from it instead.
		var counter: Shop = null
		var inside := shop_view.begins_with("store") or shop_view.begins_with("cave")
		for node in get_tree().get_nodes_in_group(Shop.GROUP):
			var found := node as Shop
			if counter != null or (found.kind == Shop.Kind.STORE) != inside:
				continue
			if not inside or ShopRoom.is_store((found.get_parent() as Dungeon).dungeon_id) \
					== shop_view.begins_with("store"):
				counter = found
		look_only = look_only or shop_view.ends_with("look")
		if counter != null:
			var back := (3.0 if inside else 4.5) if look_only else 0.0
			buyer.global_position = counter.talk_position() + Vector3(0.0, 0.4, back)
			buyer.velocity = Vector3.ZERO
			buyer.reset_physics_interpolation()
			if not look_only:
				buyer.set_shop_open(true, counter)
				if shop_view.contains(":"):
					var hud := (get_parent() as Main).split_screen.huds[0] as PlayerHUD
					(hud.get("_shop") as ShopPanel).select(StringName(shop_view.get_slice(":", 1)))
	if rock:
		_drive_rock()
	if statues:
		_drive_statues()
	if tree and not _at_tree and _elapsed > delay - 2.0:
		_at_tree = true
		var hero := PlayerRegistry.body_of(PlayerRegistry.local_pids()[0]) as PlayerCharacter
		var nearest := Vector3.INF
		for node in get_tree().get_nodes_in_group("chunks"):
			for found: Array in (node as Chunk).broadleaves:
				var at: Vector3 = (node as Chunk).global_position + found[0]
				if at.distance_to(hero.global_position) < nearest.distance_to(hero.global_position):
					nearest = at
		if nearest != Vector3.INF:
			hero.global_position = nearest + Vector3(0.0, 0.5, 7.0)
			hero.reset_physics_interpolation()
	if wind_view and not _wind_set and _elapsed > delay - 5.0:
		_wind_set = true
		var world := (get_parent() as Main).world
		var hero := PlayerRegistry.body_of(PlayerRegistry.local_pids()[0]) as PlayerCharacter
		var camera := (get_parent() as Main).split_screen.cameras[0] as PlayerCamera
		if world.wind != null:
			## Over the ring of leaves under the nearest broadleaf, with the player stood off it.
			var spot := hero.global_position + Vector3.FORWARD * 5.0
			var best := INF
			for node in get_tree().get_nodes_in_group("chunks"):
				for found: Array in (node as Chunk).broadleaves:
					var tree_at: Vector3 = (node as Chunk).global_position + found[0]
					var d := tree_at.distance_to(hero.global_position)
					if d < best:
						best = d
						spot = tree_at + Vector3(1, 0, 0) * float(found[1]) * LeafField.RING_REACH
			hero.global_position = spot + Vector3(9.0, 1.0, 0.0)
			hero.reset_physics_interpolation()
			camera.yaw = atan2(9.0, 0.0)
			world.wind.spawn_vortex(spot, 1.0, Vector3.ZERO)
			world.wind.vortices[-1]["life"] = 30.0
			world.wind.vortices[-1]["age"] = 3.0
	if wind_view and _wind_set and _elapsed > delay - 0.2 and not _wind_told:
		_wind_told = true
		var flying := 0
		for field in get_tree().get_nodes_in_group(LeafField.GROUP):
			flying += (field as LeafField).flying_count()
		var world := (get_parent() as Main).world
		print("capture: wind %s, %d gusts, %d vortices, %d leaves flying" % [world.wind != null,
				world.wind.gusts.size() if world.wind else 0,
				world.wind.vortices.size() if world.wind else 0, flying])
	if sun_view and _elapsed > 1.0:
		## Facing the sun, low in the sky.
		var world := (get_parent() as Main).world
		var camera := (get_parent() as Main).split_screen.cameras[0] as PlayerCamera
		var toward := DayNight.sun_direction(world.day_night.time)
		camera.yaw = atan2(-toward.x, -toward.z)
		camera.pitch = 6.0
		if _elapsed > delay - 0.2 and not _wind_told:
			_wind_told = true
			var eye := camera.camera
			var flare := eye.get_node_or_null("LensFlare") as MeshInstance3D
			print("capture: sun %s on screen at %s (behind %s), flare %s visible %s strength %s" % [toward,
					eye.unproject_position(eye.global_position + toward * 100.0),
					eye.is_position_behind(eye.global_position + toward * 100.0), flare != null,
					flare.visible if flare else false,
					flare.material_override.get_shader_parameter("strength") if flare else 0.0])
	if found_item != "" and not _found_done and _elapsed > delay - found_at:
		_found_done = true
		var finder := PlayerRegistry.body_of(PlayerRegistry.local_pids()[0]) as PlayerCharacter
		finder.receive_from_chest(StringName(found_item), null)
	if gems and not _gems_laid and _elapsed > delay - 1.5:
		_gems_laid = true
		_lay_gems()
	if yard and not _at_yard and _elapsed > delay - 2.0:
		_at_yard = true
		_stand_at_yard()
	if room_view != "" and not _at_yard and _elapsed > delay - 2.0:
		_at_yard = true
		_stand_in_room()
	if cave and not _at_cave and _elapsed > delay - 2.0:
		_at_cave = true
		_stand_at_cave()
	if walk:
		_drive_walk()
	if drop_in and not _dropped and _elapsed >= delay - 2.0:
		_dropped = true
		(get_parent() as Main).drop_in(7)
	if dragon_view != "":
		_drive_dragon()
	if raft and not _rafted and _elapsed > delay - 2.5:
		_rafted = true
		var rider := PlayerRegistry.body_of(PlayerRegistry.local_pids()[0]) as PlayerCharacter
		var spot := (get_parent() as Main).world.river_landmark("river")
		if rider != null and spot != Vector3.INF:
			rider.add_item(ItemDB.RAFT)
			rider.global_position = spot + Vector3.UP * 0.6
			rider.reset_physics_interpolation()
	if charge_view != "":
		if armor < 0:
			armor = 0
		if _armored:
			for pid in PlayerRegistry.local_pids():
				var hero := PlayerRegistry.body_of(pid) as PlayerCharacter
				if hero == null:
					continue
				if charge_view == "aura":
					hero.charge_level = 1.0
				elif not _charge_released and _elapsed > delay - 0.3:
					hero.use_charged_attack()
			if charge_view == "release" and _elapsed > delay - 0.3:
				_charge_released = true
	if armor >= 0 and not _armored and _elapsed > delay - 1.5:
		_armored = true
		_line_up_armored()
	if gear and not _geared and _elapsed > delay - 1.0:
		_geared = true
		var first := true
		for pid in PlayerRegistry.local_pids():
			var player := PlayerRegistry.body_of(pid) as PlayerCharacter
			if player == null:
				continue
			for item in ItemDB.ORDER:
				player.add_item(item)
			if first:
				if wheel:
					player.remove_item(ItemDB.FAN)
					player.set_wheel_open(true)
					player.point_wheel(Vector2(1.0, 0.2))
				else:
					player.set_inventory_open(true)
				first = false
	if _elapsed < delay:
		return
	_busy = true
	if overview and _shots == 0:
		_frame_whole_map()
		await get_tree().process_frame
		await get_tree().process_frame
	print("capture: window %s, canvas %s, visible rect %s" % [DisplayServer.window_get_size(),
			get_window().content_scale_size, get_viewport().get_visible_rect().size])
	var main := get_parent() as Main
	if main != null and main.split_screen != null:
		for pane in main.split_screen.panes:
			var viewport := pane.get_child(0) as SubViewport
			print("capture: pane %s renders 3D at %dx%d, msaa %d" % [pane.name, viewport.size.x,
					viewport.size.y, viewport.msaa_3d])
	## One frame has to be fully drawn before the texture holds anything.
	await RenderingServer.frame_post_draw

	var image := get_viewport().get_texture().get_image()
	var target := path if _shots == 0 else path.get_basename() + "_%d.png" % _shots
	image.save_png(target)
	print("capture -> %s (%dx%d)" % [target, image.get_width(), image.get_height()])

	_shots += 1
	if _shots > follow_up:
		get_tree().quit()
		return
	_elapsed = 0.0
	delay = 2.0
	_busy = false


func _drive_rock() -> void:
	var thrower := PlayerRegistry.body_of(PlayerRegistry.local_pids()[0]) as PlayerCharacter
	if thrower == null:
		return
	if _rock_step == 0 and _elapsed > delay - 3.0:
		_rock_step = 1
		thrower.add_item(ItemDB.GLOVE)
		var nearest := Vector3.ZERO
		var best := INF
		for node in get_tree().get_nodes_in_group("chunks"):
			for at in (node as Chunk).liftable_props():
				if at.distance_to(thrower.global_position) < best:
					best = at.distance_to(thrower.global_position)
					nearest = at
		thrower.global_position = nearest + Vector3(0.0, 0.5, 2.6)
		thrower.rotation.y = PI
		thrower.reset_physics_interpolation()
	elif _rock_step == 1 and _elapsed > delay - 2.2:
		_rock_step = 2
		print("capture: lift -> %s" % thrower.lift_rock())
	elif _rock_step == 2 and _elapsed > delay - 0.9 and follow_up == 0:
		_rock_step = 3
		print("capture: throw -> %s" % thrower.throw_rock())


## Hides the split-screen panes and looks down on the map from a camera in the window itself.
## The panes are SubViewports sharing the window's world, so the terrain is already there to see.
func _frame_whole_map() -> void:
	for node in get_parent().get_children():
		if node is SplitScreen:
			(node as SplitScreen).visible = false
	var centre := WorldGenerator.map_centre()
	var offset := Vector3(0.0, 520.0, 330.0)
	var world := (get_parent() as Main).world
	if world != null:
		world.draw_all = true
	var focus := world.chunk_of_biome(StringName(overview_focus)) if not overview_focus.is_empty() \
			and world != null else null
	if focus != null:
		centre = focus.global_position + Vector3(WorldGenerator.CHUNK_SIZE * 0.5,
				ChunkMesher.height_to_world(WorldGenerator.summit_level()) - 8.0,
				WorldGenerator.CHUNK_SIZE * 0.5)
		## Far enough out to take in the terraces where they spill into the chunks round it.
		offset = Vector3(0.0, 210.0, 120.0)
	var camera := Camera3D.new()
	camera.far = 3000.0
	camera.fov = 50.0
	get_parent().add_child(camera)
	if annotate and focus == null:
		var span := WorldGenerator.GRID * WorldGenerator.CHUNK_SIZE
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = span * 1.04
		camera.look_at_from_position(centre + Vector3(0.0, 600.0, 0.001), centre, Vector3.FORWARD)
		_annotate(world)
	else:
		camera.look_at_from_position(centre + offset, centre, Vector3.UP)
	camera.current = true


## The chunk borders, ruled in white over everything, and a marker at each dungeon's way in: a
## pillar in its shrine's colour with its name over it.
func _annotate(world: GameWorld) -> void:
	var root := Node3D.new()
	root.name = "Annotations"
	get_parent().add_child(root)
	var span := WorldGenerator.GRID * WorldGenerator.CHUNK_SIZE
	var line_material := StandardMaterial3D.new()
	line_material.albedo_color = Color(1.0, 1.0, 1.0, 0.85)
	line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in WorldGenerator.GRID + 1:
		for along_x in [true, false]:
			var bar := BoxMesh.new()
			bar.size = Vector3(span, 0.5, 1.6) if along_x else Vector3(1.6, 0.5, span)
			bar.material = line_material
			var line := MeshInstance3D.new()
			line.mesh = bar
			var at := i * WorldGenerator.CHUNK_SIZE
			line.position = Vector3(span * 0.5, 200.0, at) if along_x else Vector3(at, 200.0, span * 0.5)
			root.add_child(line)
	if world == null:
		return
	for entrance in DungeonEntrance.all(get_tree()):
		var id := entrance.dungeon_id
		var colour := MountainShrine.color_for(id)
		var marker_material := StandardMaterial3D.new()
		marker_material.albedo_color = colour
		marker_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var ring := CylinderMesh.new()
		ring.top_radius = 6.0
		ring.bottom_radius = 6.0
		ring.height = 1.0
		ring.material = marker_material
		var marker := MeshInstance3D.new()
		marker.mesh = ring
		marker.position = Vector3(entrance.global_position.x, 210.0, entrance.global_position.z)
		root.add_child(marker)
		var dungeon := Dungeon.by_id(get_tree(), id)
		var label := Label3D.new()
		label.text = dungeon.display_name if dungeon != null else String(id)
		label.font_size = 96
		label.outline_size = 24
		label.pixel_size = 0.08
		label.modulate = Color.WHITE
		label.outline_modulate = Color(0.05, 0.05, 0.08)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.no_depth_test = true
		label.position = marker.position + Vector3(0.0, 5.0, -11.0)
		root.add_child(label)


func _fill_lobby() -> void:
	var screen := (get_parent() as Main).lobby
	screen._choose_mode("offline")
	if lobby_view == "worlds":
		return
	var saved := SaveManager.list_worlds()
	screen._choose_world(saved[0].id if not saved.is_empty() else LobbyScreen.NEW_WORLD)
	## `=default`: the seat step as it opens, one player seated.
	if lobby_view == "default":
		return
	## Seats open to input after a short delay; these are not input, so they go straight in.
	var picks: Array[StringName] = [&"knight", &"mage", &"archer", &"barbarian"]
	var devices: Array[int] = [PlayerBindings.KEYBOARD, 0, 1, 2]
	for seat in devices.size():
		screen.claim_seat(devices[seat])
		while screen.heroes()[seat] != picks[seat]:
			screen.step_hero(devices[seat], 1)
	screen.set_ready(devices[0], true)
	screen.set_ready(devices[2], true)


func _drive_walk() -> void:
	var start := delay - 3.2
	if _walk_step == 0 and _elapsed >= start:
		## A knock first, so the hearts show a half.
		var hero := PlayerRegistry.body_of(PlayerRegistry.local_pids()[0]) as PlayerCharacter
		if hero != null and hero.health == hero.max_health:
			hero.take_damage(1, hero.global_position + Vector3.FORWARD, 0.0, 0.0)
			## In the fall, start beside the nearest leaf pile so the walk goes through it.
			## In summer, beside the nearest long grass, to mow and push through it.
			var pile := _nearest_pile(hero.global_position)
			if pile == Vector3.INF:
				pile = _nearest_grass(hero.global_position)
			if pile != Vector3.INF:
				hero.global_position = pile + Vector3(-2.2, 1.0, 0.6)
				hero.reset_physics_interpolation()
	var plan: Array = [[start, "p0_right", true], [start + 1.0, "p0_up", true],
			[start + 1.2, "p0_item_1", true], [start + 1.3, "p0_item_1", false],
			[start + 1.7, "p0_right", false], [start + 2.0, "p0_item_1", true],
			[start + 2.1, "p0_item_1", false], [start + 2.5, "p0_up", false]]
	if _walk_step == plan.size() and _elapsed >= start + 2.7 and not _thrown:
		## And a boomerang in the air for the photograph.
		_thrown = true
		var thrower := PlayerRegistry.body_of(PlayerRegistry.local_pids()[0]) as PlayerCharacter
		if thrower != null:
			thrower.add_item(ItemDB.BOOMERANG)
			thrower.throw_boomerang()
	while _walk_step < plan.size() and _elapsed >= float(plan[_walk_step][0]):
		var step: Array = plan[_walk_step]
		if step[2]:
			Input.action_press(step[1])
		else:
			Input.action_release(step[1])
		_walk_step += 1


## The middle of the nearest thick patch of long grass: a tuft with plenty more around it.
func _nearest_grass(from: Vector3) -> Vector3:
	var best := Vector3.INF
	for node in get_tree().get_nodes_in_group(GrassField.GROUP):
		var field := node as GrassField
		for block in field._blocks:
			var roots: PackedVector3Array = block["roots"]
			for index in range(0, roots.size(), 25):
				var at := field.global_position + roots[index]
				var around := 0
				for other in roots:
					if other.distance_squared_to(roots[index]) < 9.0:
						around += 1
				if around >= 40 and (best == Vector3.INF
						or at.distance_to(from) < best.distance_to(from)):
					best = at
	return best


func _nearest_pile(from: Vector3) -> Vector3:
	var best := Vector3.INF
	for node in get_tree().get_nodes_in_group(LeafField.GROUP):
		var field := node as LeafField
		for block in field._blocks:
			var positions: PackedVector3Array = block["positions"]
			var floors: PackedFloat32Array = block["floor"]
			for index in positions.size():
				if positions[index].y - floors[index] < 0.45:
					continue
				var at := field.global_position + Vector3(positions[index].x, floors[index],
						positions[index].z)
				if best == Vector3.INF or at.distance_to(from) < best.distance_to(from):
					best = at
	return best


func _lay_gems() -> void:
	var hero := PlayerRegistry.body_of(PlayerRegistry.local_pids()[0]) as PlayerCharacter
	var camera := (get_parent() as Main).split_screen.cameras[0] as PlayerCamera
	var right := Basis(Vector3.UP, camera.yaw) * Vector3.RIGHT
	var ahead := Basis(Vector3.UP, camera.yaw) * Vector3.FORWARD
	for index in Gem.VALUES.size():
		var pickup := Pickup.new()
		pickup.setup(Pickup.Kind.GOLD, Gem.VALUES[index], hero.global_position + ahead * 2.6
				+ right * (index - 2) * 0.9 + Vector3.UP * 0.4)
		GameWorld.effects_root(get_tree()).add_child(pickup)


func _stand_at_yard() -> void:
	var hero := PlayerRegistry.body_of(PlayerRegistry.local_pids()[0]) as PlayerCharacter
	var target := Vector3.INF
	var stand := Vector3(0, 0, 8.0)
	var pitch := 16.0
	if yard_view.contains("goods") or yard_view.contains("rocks"):
		## The nearest thing the decor stood solid: a stack of goods, or a boulder.
		for field in get_tree().get_nodes_in_group(DecorField.GROUP):
			var chunk := (field as Node).get_parent() as Chunk
			for record in chunk._props:
				var node := record["node"] as Node3D
				if node == null or node.get_parent() != field \
						or bool(record.get("decor", false)) != yard_view.contains("goods"):
					continue
				if node.global_position.distance_to(hero.global_position) \
						< target.distance_to(hero.global_position):
					target = node.global_position
		stand = Vector3(4.0, 0, 6.0)
	else:
		var cemetery := get_tree().get_first_node_in_group(Graveyard.GROUP) as Graveyard
		if cemetery != null:
			var out := cemetery.global_transform.basis.z
			target = cemetery.global_position + out * cemetery.half
			stand = out * 9.0
			if yard_view.contains("in"):
				target = cemetery.global_position
				stand = out * (cemetery.half - 3.0)
			elif yard_view.contains("top"):
				stand = out * 14.0
				pitch = 50.0
			elif yard_view.contains("wild"):
				target = cemetery.global_position + out * (cemetery.half + 14.0)
				stand = out * 8.0 + cemetery.global_transform.basis.x * 6.0
	if target == Vector3.INF:
		print("capture: nothing of that sort to stand by")
		return
	print("capture: yard view '%s' at %s" % [yard_view, target])
	hero.global_position = target + stand + Vector3.UP * 0.4
	hero.velocity = Vector3.ZERO
	hero.rotation.y = atan2(-stand.x, -stand.z)
	hero.reset_physics_interpolation()
	var camera := (get_parent() as Main).split_screen.cameras[0] as PlayerCamera
	camera.yaw = atan2(stand.x, stand.z)
	camera.pitch = pitch


func _stand_in_room() -> void:
	var hero := PlayerRegistry.body_of(PlayerRegistry.local_pids()[0]) as PlayerCharacter
	var camera := (get_parent() as Main).split_screen.cameras[0] as PlayerCamera
	var parts := room_view.split(":")
	var room: Dungeon = null
	for dungeon in Dungeon.all(get_tree()):
		if parts[0] == "store" and ShopRoom.is_store(dungeon.dungeon_id):
			room = dungeon
		elif parts[0] == "house" and HouseRoom.is_house(dungeon.dungeon_id):
			room = dungeon
		elif parts[0] == "cave" and dungeon.cave and parts.size() > 1 and room == null \
				and String(CaveRoom.Kind.keys()[dungeon.cave_kind]).to_lower() == parts[1]:
			room = dungeon
		elif String(dungeon.dungeon_id) == parts[0]:
			room = dungeon
	if room == null:
		print("capture: no such room as %s" % room_view)
		return
	if parts[0] in ["house", "store"] and parts.size() > 1 and parts[1] == "out":
		var door := DungeonEntrance.for_dungeon(get_tree(), room.dungeon_id)
		var out := door.global_transform.basis.z
		var back := float(parts[2]) if parts.size() > 2 else 9.0
		hero.global_position = door.global_position + out * back + Vector3.UP * 0.4
		camera.yaw = atan2(out.x, out.z)
		camera.pitch = 24.0
	else:
		var at := room.entry_position()
		var spot := parts[1].split(",") if parts.size() > 1 else PackedStringArray()
		## `<id>:door` stands by its locked door, on the side it is come to from.
		if parts.size() > 1 and parts[1] == "door" and not room.locks.is_empty():
			var door := room.locks[0]
			var link := room.links[door.link]
			var near := room.steps_from(room.area_at(at), [door.link])
			var side: int = link["a"] if near.has(link["a"]) else link["b"]
			var toward := room.areas[side].get_center() - (link["at"] as Vector2)
			toward = toward.normalized() * 2.6
			at = door.global_position + Vector3(toward.x, 0.3, toward.y)
		## With the map up as well, half the dungeon has been walked.
		if map:
			var steps := room.steps_from(room.area_at(room.entry_position()))
			for area: int in steps:
				if int(steps[area]) <= 3:
					room.visited[area] = true
		if spot.size() == 2:
			at = room.to_global(Vector3(float(spot[0]), 0.3, float(spot[1])))
			var area := room.area_at(at)
			if area >= 0:
				at.y += room.area_floor[area]
		hero.global_position = at + Vector3.UP * 0.2
		camera.yaw = 0.0
		if parts.size() > 2 and parts[2].is_valid_float():
			camera.pitch = float(parts[2])
		## Going down drops the view behind the hero (PlayerCamera._go_down): put it back as asked
		## once that has happened.
		if parts.size() > 2 and parts[2].is_valid_float():
			var view := Vector3(camera.yaw, camera.pitch, float(PlayerCamera.Preset.BEHIND))
			get_tree().create_timer(0.3).timeout.connect(func() -> void: camera.restore_view(view))
	print("capture: room %s at %s" % [room.dungeon_id, hero.global_position])
	hero.velocity = Vector3.ZERO
	hero.reset_physics_interpolation()


func _stand_at_cave() -> void:
	var hero := PlayerRegistry.body_of(PlayerRegistry.local_pids()[0]) as PlayerCharacter
	var best: DungeonEntrance = null
	for door in DungeonEntrance.all(get_tree()):
		if door.kind != DungeonEntrance.Kind.CAVE or door.secret != cave_view.contains("secret"):
			continue
		if best == null or door.global_position.distance_to(hero.global_position) \
				< best.global_position.distance_to(hero.global_position):
			best = door
	if cave_view.contains("well"):
		best = DungeonEntrance.for_dungeon(get_tree(), &"well")
	if best == null:
		print("capture: no such cave door")
		return
	print("capture: cave %s carved=%s at %s" % [best.name, best.carved, best.global_position])
	var out := best.global_transform.basis.z
	var across := best.global_transform.basis.x
	var back := 2.0 if cave_view.contains("near") else 4.5
	var stand := out * back + (across * 2.5 if cave_view.contains("side") else Vector3.ZERO)
	if cave_view.contains("in"):
		## Into a cave's mouth, or dropped from over the middle of the well.
		stand = Vector3.UP * 2.2 if cave_view.contains("well") else -out * 0.8
	hero.global_position = best.global_position + stand + Vector3.UP * 0.3
	hero.velocity = Vector3.ZERO
	hero.rotation.y = atan2(-stand.x, -stand.z)
	hero.reset_physics_interpolation()
	var camera := (get_parent() as Main).split_screen.cameras[0] as PlayerCamera
	camera.yaw = atan2(stand.x, stand.z)
	camera.pitch = 48.0 if cave_view.contains("well") else 14.0


func _line_up_armored() -> void:
	var pids := PlayerRegistry.local_pids()
	var first := PlayerRegistry.body_of(pids[0]) as PlayerCharacter
	if first == null:
		return
	var camera := (get_parent() as Main).split_screen.cameras[0] as PlayerCamera
	var right := Basis(Vector3.UP, camera.yaw) * Vector3.RIGHT
	var toward := Basis(Vector3.UP, camera.yaw) * Vector3.BACK
	var start := first.global_position
	for index in pids.size():
		var hero := PlayerRegistry.body_of(pids[index]) as PlayerCharacter
		if hero == null:
			continue
		hero.set_armor_level(armor)
		## Where along the row this hero stands. For the arms the first player -- whose view it
		## is -- stands second, so the row is centred and can be looked at from close.
		var place := index
		var spacing := 1.5
		if arms:
			place = [1, 0, 2, 3][index % 4]
			spacing = 1.15
			((get_parent() as Main).split_screen.cameras[index] as PlayerCamera).camera.fov = 30.0
			if hero.archetype.id == &"knight":
				hero.set_weapon_level(place)
				hero.set_off_hand_level(place)
			else:
				## The others have one upgrade for each hand: neither, either, both.
				hero.set_weapon_level(place & 1)
				hero.set_off_hand_level(place >> 1)
			if arms_view.contains("swing"):
				hero.use_ability(-1)
			if arms_view.contains("charge"):
				hero.charge_level = 1.0
			elif arms_view.contains("block"):
				hero.blocking = true
			elif arms_view.contains("drink"):
				hero.drink()
			elif arms_view.contains("bomb"):
				hero.add_item(ItemDB.BOMB)
				hero.use_bomb()
		hero.global_position = start + right * (place - (pids.size() - 1) * 0.5) * spacing
		hero.rotation.y = atan2(toward.x, toward.z) + (PI if arms and arms_view.contains("back") else 0.0) \
				+ (PI * 0.5 if arms and arms_view.contains("side") else 0.0)
		hero.reset_physics_interpolation()


func _finger(index: int, at: Vector2, pressed: bool, drag: bool = false,
		relative: Vector2 = Vector2.ZERO) -> void:
	## `at` is on the canvas; events arrive in window pixels.
	var where := get_viewport().get_final_transform() * at
	if drag:
		var moved := InputEventScreenDrag.new()
		moved.index = index
		moved.position = where
		moved.relative = relative
		Input.parse_input_event(moved)
		return
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = where
	event.pressed = pressed
	Input.parse_input_event(event)


func _drive_statues() -> void:
	var main := get_parent() as Main
	if main.world == null or PlayerRegistry.local_pids().is_empty():
		return
	var world := main.world
	var hero := PlayerRegistry.body_of(PlayerRegistry.local_pids()[0]) as PlayerCharacter
	if statue_view in ["report", "shove"]:
		## For a saved world played over several runs: says what stands where, shoves each
		## statue a step (`shove`), and saves before the run ends.
		var at: Array[float] = [3.0, 2.0, 0.4]
		if _statue_step >= at.size() or _elapsed < delay - at[_statue_step]:
			return
		var standing: Array[String] = []
		for node in get_tree().get_nodes_in_group(PlayerStatue.GROUP):
			standing.append("%s at %s" % [node.name,
					(node as Node3D).global_position.snapped(Vector3.ONE * 0.1)])
			if _statue_step == 1 and statue_view == "shove":
				var block := node as PlayerStatue
				for way: Vector3 in [Vector3.RIGHT, Vector3.BACK, Vector3.LEFT, Vector3.FORWARD]:
					if block._room_for(block.position + way * block.step):
						block.request_push(way)
						break
		standing.sort()
		print("statue: %s (%s) at %s; standing: %s" % [hero.archetype.id,
				"statue" if hero.is_statue else "walking",
				hero.global_position.snapped(Vector3.ONE * 0.1), "; ".join(PackedStringArray(standing))])
		if _statue_step == 2:
			world.save_progress()
		_statue_step += 1
		return
	var steps: Array[float] = [5.0, 4.0, 3.0, 2.2, 1.2, 0.5]
	if hero == null or _statue_step >= steps.size() or _elapsed < delay - steps[_statue_step]:
		return
	var first := world.statue(GameWorld.statue_key(ArchetypeDB.ORDER[1]))
	match _statue_step:
		0:
			var along := hero.global_position + Vector3(-3.0, 0.0, -4.5)
			var number := 0
			for id: StringName in ArchetypeDB.ORDER:
				if id == hero.archetype.id or number >= 4:
					continue
				var state := hero.save_state()
				state["sword_level"] = number % 3
				state["gear"] = ["hookshot", "boomerang", "lantern"].slice(0, number)
				world._broadcast_statue(GameWorld.statue_key(id), id, state,
						along + Vector3(number * 2.2, 2.0, 0.0), PI if statue_look else 0.0, true)
				number += 1
		1:
			print("statue: %d standing; first at %s, plaque %s" % [
					get_tree().get_nodes_in_group(PlayerStatue.GROUP).size(),
					first.global_position, first.plaque_lines()])
			hero.global_position = first.plaque_position() + Vector3(0.0, 0.3, 1.0)
			if statue_look:
				## Stood back to look at the row of them, and nothing else.
				hero.global_position = first.global_position + Vector3(3.3, 0.3, -4.6)
				_statue_step = steps.size()
			hero.reset_physics_interpolation()
		2:
			print("statue: interact reads %s" % hero.interaction().get("label", ""))
			hero._interact()
			var before := first.global_position
			first.request_push(Vector3.FORWARD)
			get_tree().create_timer(0.7).timeout.connect(func() -> void:
				print("statue: pushed %s" % (first.global_position - before)))
		3:
			var before := first.global_position
			PlayerStatue.struck(get_tree(), first.global_position + Vector3.UP, 1.0,
					first.global_position + Vector3.LEFT * 2.0)
			get_tree().create_timer(0.7).timeout.connect(func() -> void:
				print("statue: struck, moved %s" % (first.global_position - before)))
			hero.global_position += Vector3(2.2, 0.0, 1.5)
			hero.reset_physics_interpolation()
		4:
			hero.toggle_statue()
			print("statue: hero turned %s, hidden %s, own statue %s" % [hero.is_statue,
					not hero.visual.visible,
					world.statue(GameWorld.live_statue_key(hero.pid)) != null])
		5:
			if statue_back:
				hero.toggle_statue()
				print("statue: hero back %s, own statue gone %s" % [not hero.is_statue,
						world.statue(GameWorld.live_statue_key(hero.pid)) == null])
	_statue_step += 1


func _drive_touch() -> void:
	var main := get_parent() as Main
	if main.split_screen == null or main.split_screen.huds.is_empty() or PlayerRegistry.local_pids().is_empty():
		return
	var split := main.split_screen
	var hud := split.huds[0]
	var hero := PlayerRegistry.body_of(PlayerRegistry.local_pids()[0]) as PlayerCharacter
	if hud.touch == null or hero == null:
		return
	var pane := split.panes[0]
	var stick := pane.position + Vector2(220, pane.size.y - 200)
	var steps: Array[float] = [3.6, 3.5, 3.4, 3.0, 2.9, 1.6, 1.5, 1.3, 1.0, 0.9, 0.8, 0.5, 0.15, 0.05]
	var open := pane.position + pane.size * Vector2(0.6, 0.35)
	var camera := split.cameras[0] as PlayerCamera
	if _touch_step >= steps.size() or _elapsed < delay - steps[_touch_step]:
		return
	match _touch_step:
		0:
			_touch_yaw = camera.yaw
			_finger(2, open, true)
		1:
			_finger(2, open + Vector2(300, 40), false, true, Vector2(300, 40))
		2:
			_finger(2, Vector2.ZERO, false)
			print("touch: camera turned %.1f degrees by a drag" % rad_to_deg(camera.yaw - _touch_yaw))
		3:
			_touch_from = hero.global_position
			_finger(0, stick, true)
		4:
			_finger(0, stick + Vector2(120, -60), false, true)
		5:
			print("touch: stick %s, walked %.2f m" % [hud.touch.stick_vector(),
					hero.global_position.distance_to(_touch_from)])
			_finger(1, pane.position + hud.slot_rect(0).get_center() * SplitScreen.HUD_SCALE, true)
		6:
			print("touch: sword button held %s" % Input.is_action_pressed("p%d_item_1" % hero.slot()))
			_finger(1, Vector2.ZERO, false)
		7:
			print("touch: sword button held %s" % Input.is_action_pressed("p%d_item_1" % hero.slot()))
			_finger(1, pane.position + hud.touch.button_rect(2).get_center() * SplitScreen.HUD_SCALE, true)
		8:
			_finger(1, Vector2.ZERO, false)
		9:
			print("touch: gear panel open %s" % hero.inventory_open)
			print("touch: interact button with nothing near: %s" % hud.touch.act_rect().has_area())
		10:
			## The gear panel away again, and the hero beside the nearest shut chest.
			hero.set_inventory_open(false)
			_finger(0, Vector2.ZERO, false)
			var nearest := INF
			for node in get_tree().get_nodes_in_group("chests"):
				var chest := node as TreasureChest
				var gap := chest.global_position.distance_to(hero.global_position)
				if not chest.is_open and not chest.concealed and gap < nearest:
					nearest = gap
					_touch_chest = chest
			hero.global_position = _touch_chest.global_position + Vector3(1.6, 0.5, 1.6)
			hero.reset_physics_interpolation()
		11:
			print("touch: interact button by a chest: %s, reads %s" % [
					hud.touch.act_rect().has_area(), hero.interaction().get("label", "")])
			_finger(1, pane.position + hud.touch.act_rect().get_center() * SplitScreen.HUD_SCALE, true)
		12:
			_finger(1, Vector2.ZERO, false)
		13:
			print("touch: chest open %s" % _touch_chest.is_open)
	_touch_step += 1


func _drive_dragon() -> void:
	var main := get_parent() as Main
	if main.world == null or main.world.dragon == null or PlayerRegistry.local_pids().is_empty():
		return
	var dragon := main.world.dragon
	var hero := PlayerRegistry.body_of(PlayerRegistry.local_pids()[0]) as PlayerCharacter
	if hero == null:
		return
	var parts := dragon_view.split("@")
	var what := parts[0]
	if what == "fight":
		_drive_fight(main, dragon, float(parts[1]) if parts.size() > 1 else 12.0)
		return
	var at := float(parts[1]) if parts.size() > 1 else 1.0
	var camera := main.split_screen.cameras[0] as PlayerCamera
	if what == "fly":
		if not _dragon_started and _elapsed > 1.0:
			_dragon_started = true
			dragon._net_take_off(4242)
			## Photographed `at` seconds in.
			delay = _elapsed + at
		if not dragon.is_flying():
			return
		## The player stands under the route ahead of it, looking back along it.
		var ahead := dragon.flight.position_at(dragon.flight_distance + 34.0)
		var space := dragon.get_world_3d().direct_space_state
		var query := PhysicsRayQueryParameters3D.create(ahead, ahead + Vector3.DOWN * 80.0)
		query.collision_mask = Combatant.LAYER_WORLD
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			hero.global_position = (hit["position"] as Vector3) + Vector3.UP * 0.2
			hero.velocity = Vector3.ZERO
		var back := dragon.global_position - hero.global_position
		camera.yaw = atan2(-back.x, -back.z)
		camera.pitch = 22.0
		if _elapsed > delay - 1.6 and dragon._air_clip_time < 0.0 and not _thrown:
			_thrown = true
			dragon._net_spray(dragon._spray_points())
			print("capture: dragon at %s, player at %s, playing %s" % [dragon.global_position,
					hero.global_position, dragon.animation_player.current_animation])
		return
	## A pose: frozen, with the player standing off its nose. "air_breath" and "flying" show the
	## flying loop, lifted a few metres so the wings clear the ground.
	dragon.set_physics_process(false)
	if what == "flying" or what == "air_breath":
		dragon._clip = ""
		dragon._air_clip_time = at if what == "air_breath" else -1.0
		dragon._play(Dragon.ANIM_FLY, 0.0)
		dragon.poser.clip = DragonAnimator.sample_lagged("air_breath", at) if what == "air_breath" else {}
		dragon._model.position.y = 6.0
	else:
		dragon._clip = "" if what == "rest" else what
		## A negative time plays the clip over and over, a pause between, for a film of it.
		dragon._clip_time = at if at >= 0.0 \
				else minf(fposmod(_elapsed - 1.5, DragonAnimator.duration(what) + 0.9), DragonAnimator.duration(what))
		dragon._pose(0.0)
		## The breath pours its fire as well, photographed partway through.
		if what == "breath" and not _thrown and _elapsed > 1.0:
			_thrown = true
			dragon._breathe_soon(0.0)
			delay = _elapsed + 0.15 + breath_at
	var forward := -dragon.global_transform.basis.z
	hero.global_position = dragon.global_position + forward * 16.0 + Vector3.RIGHT * 6.0
	hero.velocity = Vector3.ZERO
	var look := dragon.global_position - hero.global_position
	camera.yaw = atan2(-look.x, -look.z)
	if what == "breath" or at < 0.0:
		## Low, to see the stream along the ground.
		camera.pitch = 24.0


func _drive_fight(main: Main, dragon: Dragon, seconds: float) -> void:
	var camera := main.split_screen.cameras[0] as PlayerCamera
	if _fighters.is_empty():
		if _elapsed < 1.0:
			return
		for pid in PlayerRegistry.local_pids():
			var body := PlayerRegistry.body_of(pid) as PlayerCharacter
			if body != null:
				_fighters.append(body)
		## The first pane, full screen; the others not drawn.
		var split := main.split_screen
		for index in split.panes.size():
			var pane := split.panes[index]
			var viewport := pane.get_child(0) as SubViewport
			if index > 0:
				pane.visible = false
				viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
				continue
			pane.position = Vector2.ZERO
			pane.size = split.get_viewport_rect().size
			viewport.size_2d_override = Vector2i(pane.size / SplitScreen.HUD_SCALE)
		## They come at it from the side the camera looks from.
		var back := Vector3(dragon.global_position - dragon.arena_centre).normalized()
		_fight_side = atan2(-dragon.global_transform.basis.z.x, -dragon.global_transform.basis.z.z)
		for index in _fighters.size():
			var hero := _fighters[index]
			hero.global_position = _fight_spot(dragon, index, 11.0) + Vector3.UP * 1.0
			hero.velocity = Vector3.ZERO
			hero.reset_physics_interpolation()
			_fight_swing[hero] = 0.6 + index * 0.35
		delay = _elapsed + seconds
		print("capture: %d heroes fight the dragon (%s)" % [_fighters.size(), back])
	var look := dragon.global_position - _fighters[0].global_position
	look.y = 0.0
	camera.yaw = lerp_angle(camera.yaw, atan2(-look.x, -look.z), 0.03)
	camera.pitch = 30.0
	var time := _elapsed
	for index in _fighters.size():
		var hero := _fighters[index]
		if hero.is_dead:
			continue
		## Kept on their feet, so the fight goes on for the length of the clip.
		if hero.health < 3:
			hero.health = hero.max_health
		## And on the summit: thrown off it, a hero is stood back at the edge.
		var out := hero.global_position - dragon.arena_centre
		if hero.global_position.y < dragon.arena_centre.y - 1.5 \
				or Vector2(out.x, out.z).length() > dragon.arena_radius - 0.5:
			hero.global_position = _fight_spot(dragon, index, 12.0, time) + Vector3.UP * 0.5
			hero.velocity = Vector3.ZERO
			hero.knockback_time = 0.0
			hero.reset_physics_interpolation()
		var slot := PlayerRegistry.slot_of(hero.pid)
		## Darting in to strike and back out, each to its own rhythm, round the front of it.
		var reach := 6.5 + 3.0 * sin(time * (1.1 + index * 0.23) + index * 1.7)
		var spot := _fight_spot(dragon, index, reach, time)
		var way := spot - hero.global_position
		way.y = 0.0
		var wish := Vector2.ZERO
		if way.length() > 0.6:
			var local := Basis(Vector3.UP, -hero.camera_yaw) * way.normalized()
			wish = Vector2(local.x, -local.z)
		Input.action_press("p%d_right" % slot, maxf(wish.x, 0.0))
		Input.action_press("p%d_left" % slot, maxf(-wish.x, 0.0))
		Input.action_press("p%d_up" % slot, maxf(wish.y, 0.0))
		Input.action_press("p%d_down" % slot, maxf(-wish.y, 0.0))
		for action in ["right", "left", "up", "down"]:
			if Input.get_action_strength("p%d_%s" % [slot, action]) <= 0.0:
				Input.action_release("p%d_%s" % [slot, action])
		_fight_swing[hero] = float(_fight_swing[hero]) - get_process_delta_time()
		var to_dragon := dragon.global_position - hero.global_position
		to_dragon.y = 0.0
		if float(_fight_swing[hero]) <= 0.0 and to_dragon.length() < 9.0:
			hero.rotation.y = atan2(to_dragon.x, to_dragon.z)
			var used := hero.use_ability(0 if (index + int(time)) % 4 == 0 else -1)
			_fight_swing[hero] = 0.5 + 0.25 * index if used else 0.1


## Where hero `index` of the party stands, `reach` from the dragon, the party spread round the
## front of it and sweeping slowly to and fro.
func _fight_spot(dragon: Dragon, index: int, reach: float, time: float = 0.0) -> Vector3:
	var count := maxi(_fighters.size(), 1)
	var angle := _fight_side + deg_to_rad(-75.0 + 150.0 * (index + 0.5) / count) \
			+ 0.35 * sin(time * 0.4 + index)
	var spot := dragon.global_position + Vector3(sin(angle), 0.0, cos(angle)) * reach
	var off := spot - dragon.arena_centre
	off.y = 0.0
	if off.length() > dragon.arena_radius - 2.0:
		spot = dragon.arena_centre + off.normalized() * (dragon.arena_radius - 2.0)
		spot.y = dragon.global_position.y
	return spot
