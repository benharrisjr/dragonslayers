class_name TitleDemo
extends Control

## Behind the title screen: a world of its own with one hero, picked at random, playing by itself,
## seen from overhead as a player would see them.
##
## It is a real match, offline and unsaved -- the same world, monsters and camera -- so it shows
## the game as it is rather than a recording of it. The hero walks the world's paths and fights
## whatever comes near (DemoPilot). Nothing of it reaches a save: there is no saved world, and the
## game's own sounds are kept quiet under the menu. Everything it changed is put back when the menu
## goes, before the game scene starts its own match.
##
## It is not part of the menu's scene but sits behind whichever scene is up, so it carries on
## behind the lobby and the character select too, and is still there if they are backed out of.
## It ends when a match is started (finish).

## Seconds the demo takes to fade in over the menu's backdrop once its world is built.
const FADE_IN := 1.5
## How dark it is laid under the menu, so the buttons stay easy to read.
const DIM := 0.35
## Between these times of day (0.25 is noon): the demo is always in daylight.
const DAYTIME := Vector2(0.06, 0.4)
## Milliseconds of world-building between frames while the menu is up over it: little enough
## that the buttons answer at once, at the price of the world taking longer to appear.
const BUILD_BUDGET_MS := 10.0

var world: GameWorld
var split_screen: SplitScreen
var pilot: DemoPilot

var _saved_heroes: Array[StringName] = []
var _own_comic: ComicLook
var _started := false
## How far it has faded in, 0 to 1. The screens over it take their own backdrops away by as much.
var revealed := 0.0

static var _live: TitleDemo


## Starts the demo behind the scenes, unless it is already going.
static func show_behind() -> void:
	if is_instance_valid(_live):
		return
	_live = TitleDemo.new()
	var root := SceneManager.get_scene_root()
	root.add_child.call_deferred(_live)
	root.move_child.call_deferred(_live, 0)


## Whether a demo is playing (or building its world to).
static func live() -> bool:
	return is_instance_valid(_live) and _live._started


## How far the demo has faded in, 0 to 1: 0 with none.
static func shown() -> float:
	return _live.revealed if live() else 0.0


## A match is starting: the demo ends, everything it changed is put back, and its world is kept
## for the match in case it is the one picked (GameWorld.park).
static func finish() -> void:
	if not is_instance_valid(_live):
		return
	var demo := _live
	_live = null
	demo.park()
	demo._stop()
	demo.queue_free()


func _ready() -> void:
	name = "TitleDemo"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	## Built once the menu has been drawn: building a world takes a moment, and the menu should be
	## up while it does.
	_start.call_deferred()


func _start() -> void:
	for _i in 2:
		await get_tree().process_frame
	if not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	_started = true
	## Projectiles, fire and the like land here, as they land on Main in a match.
	add_to_group(GameWorld.EFFECTS_GROUP)
	## Nobody's controls move the hero, nor turn the camera: the menu has them.
	PlayerInput.enabled = false
	GameSfx.quiet = true
	if not ComicLook.enabled:
		ComicLook.start(self)
		_own_comic = ComicLook._current

	_saved_heroes = NetworkManager.local_heroes.duplicate()
	var hero: StringName = ArchetypeDB.ORDER.pick_random()
	NetworkManager.local_heroes = [hero]
	NetworkManager.start_offline(1)
	## The world last played, if there is one: it is very likely the one about to be played again,
	## and then the match is handed this world rather than building it a second time (park).
	var saves := SaveManager.list_worlds()
	var world_seed: int = saves[0].world_seed if not saves.is_empty() else GameState.roll_seed()
	GameState.world = null
	GameState.reset_for_match(world_seed)
	GameState.phase = GameState.Phase.PLAYING

	## Always in daylight. Only for as long as the clock is being set: a match started while
	## this world is still being built must not find the time of day forced.
	var forced := DayNight.forced
	var daytime := randf_range(DAYTIME.x, DAYTIME.y)
	## Still parked from the last time the menu was up (the lobby was backed out of)? Then it is
	## this one again. Otherwise it is built a little each frame, so the menu over it stays live.
	world = GameWorld.claim(world_seed, self)
	if world != null:
		if world.pacer != null:
			world.pacer.budget_ms = BUILD_BUDGET_MS
		while is_instance_valid(world) and not world.built:
			await get_tree().process_frame
		if not is_inside_tree() or not is_instance_valid(world) or world.get_parent() != self:
			return
		DayNight.forced = daytime
		world.reset_for_play()
		DayNight.forced = forced
	else:
		world = GameWorld.new()
		world.name = "World"
		## As Main does: a Control does not pass physics interpolation down to what is under it.
		world.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
		add_child(world)
		DayNight.forced = daytime
		## Returns at the first frame it lets go by, with the clock already set.
		world.build(world_seed, BuildPacer.new(get_tree(), BUILD_BUDGET_MS))
		DayNight.forced = forced
		var building := world
		if not building.populated:
			await building.world_built
		## The menu was left while it was being built: the world is parked, and not ours now.
		if not is_inside_tree() or world != building:
			return

	split_screen = SplitScreen.new()
	split_screen.name = "SplitScreen"
	add_child(split_screen)
	split_screen.build(PlayerRegistry.local_pids())
	LoadTimer.watch_frames(get_tree(), "title demo")
	## Looking on only: no clicking to target, no dragging the camera round, no HUD.
	split_screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split_screen.set_process_input(false)
	for pane in split_screen.panes:
		pane.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for hud in split_screen.huds:
		hud.visible = false
	## Nor the hint to join in, which is all it does each frame.
	split_screen.set_process(false)
	var hint := split_screen.get_node_or_null("JoinHint") as CanvasItem
	if hint != null:
		hint.visible = false

	var dim := ColorRect.new()
	dim.name = "Dim"
	dim.color = Color(0.0, 0.0, 0.0, DIM)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var pid: int = PlayerRegistry.local_pids()[0]
	pilot = DemoPilot.new(world, PlayerRegistry.body_of(pid) as PlayerCharacter)
	create_tween().tween_property(self, "revealed", 1.0, FADE_IN)
	_capture_if_asked()


## `--capture-title=PATH`: a screenshot of the title screen a while into the demo, then quit, for
## checking it without anyone at the screen.
func _capture_if_asked() -> void:
	for argument in OS.get_cmdline_user_args():
		if argument.begins_with("--capture-title="):
			for shot in 4:
				await get_tree().create_timer(15.0).timeout
				if not is_inside_tree():
					return
				var path := argument.get_slice("=", 1).replace(".png", "_%d.png" % shot)
				get_viewport().get_texture().get_image().save_png(path)
				print("title capture: %s, %s at %s, %d swings" % [path, pilot.player.archetype.id,
						pilot.player.global_position, pilot.swings])
			get_tree().quit()
		## `--capture-title-lobby=PATH`: on from the menu to the lobby, to the character select,
		## back to the menu, then into a match, with a screenshot at each.
		if argument.begins_with("--capture-title-lobby="):
			var base := argument.get_slice("=", 1)
			var tree := get_tree()
			var shoot := func(tag: String) -> void:
				get_viewport().get_texture().get_image().save_png(base.replace(".png", "_%s.png" % tag))
				print("title capture: %s, live %s, hero at %s, input %s" % [tag, TitleDemo.live(),
						pilot.player.global_position if pilot != null else Vector3.ZERO,
						PlayerInput.enabled])
			await tree.create_timer(6.0).timeout
			shoot.call("1_menu")
			SceneManager.change_scene(ProjectConfig.GAME_SCENE)
			await tree.create_timer(3.0).timeout
			shoot.call("2_lobby")
			var main := SceneManager.get_scene_root().get_child(-1)
			main.lobby.show_step(LobbyScreen.Step.SEATS)
			await tree.create_timer(4.0).timeout
			shoot.call("3_seats")
			main._quit_to_main_menu()
			await tree.create_timer(3.0).timeout
			shoot.call("4_menu_again")
			SceneManager.change_scene(ProjectConfig.GAME_SCENE)
			await tree.create_timer(2.0).timeout
			main = SceneManager.get_scene_root().get_child(-1)
			main.lobby.start_requested.emit("offline", "", [[PlayerBindings.KEYBOARD]], [&"knight"],
					LobbyScreen.NO_WORLD)
			## The demo is freed by that, and this with it: the last shot is the tree's to take.
			tree.create_timer(25.0).timeout.connect(func() -> void:
				tree.root.get_texture().get_image().save_png(base.replace(".png", "_5_match.png"))
				print("title capture: match, live %s, comic %s, input %s, players %d" % [
						TitleDemo.live(), ComicLook.enabled, PlayerInput.enabled,
						PlayerRegistry.local_pids().size()])
				tree.quit())


func _physics_process(delta: float) -> void:
	if pilot != null:
		pilot.think(delta)


## The world is kept for the match (GameWorld.park) rather than freed with the demo. Its hero and
## the view of it go now.
func park() -> void:
	if not _started or world == null:
		return
	pilot = null
	revealed = 0.0
	if split_screen != null:
		split_screen.queue_free()
		split_screen = null
	GameWorld.park(world)
	world = null


func _exit_tree() -> void:
	_stop()


## Puts back everything the demo changed. Once only.
func _stop() -> void:
	if not _started:
		return
	_started = false
	revealed = 0.0
	remove_from_group(GameWorld.EFFECTS_GROUP)
	pilot = null
	if world != null:
		world.teardown()
	NetworkManager.leave()
	NetworkManager.local_heroes = _saved_heroes
	GameState.phase = GameState.Phase.LOBBY
	PlayerInput.enabled = true
	GameSfx.quiet = false
	## Unless the game scene has taken the look over for its match (ComicLook.start).
	if is_instance_valid(_own_comic) and _own_comic.get_parent() == self:
		_own_comic.queue_free()
	_own_comic = null


## Plays the demo's hero: follows the paths laid over the world from one to the next, and turns to
## fight any monster that comes close, hitting it from where its weapon reaches. Stands in for
## the hero's controls.
class DemoPilot extends PlayerInput:
	## A monster this close, and not far above or below, is fought.
	const NOTICE := 14.0
	## How close to each point along a path counts as there, in metres.
	const ARRIVED := 1.6
	## Seconds between swings, and between checks that it is getting anywhere.
	const SWING_EVERY := 0.55
	const STUCK_CHECK := 1.8

	var world: GameWorld
	var player: PlayerCharacter
	var move := Vector2.ZERO
	var attack := false
	## Swings taken so far.
	var swings := 0

	var _reach := 1.6
	var _line := -1
	var _point := 0
	var _step := 1
	var _swing_left := 0.0
	var _stuck_left := STUCK_CHECK
	var _stuck_from := Vector3.ZERO
	var _stuck_times := 0

	func _init(demo_world: GameWorld, hero: PlayerCharacter) -> void:
		super(0)
		world = demo_world
		player = hero
		player._input = self
		if player.archetype != null and player.archetype.id in [&"mage", &"archer"]:
			_reach = 7.5
		_stuck_from = player.global_position

	## These two are all the hero reads that the pilot works: the rest stay at rest, as
	## PlayerInput.enabled is off for the demo.
	func move_vector() -> Vector2:
		return move

	func item_pressed(hotkey: int) -> bool:
		return attack and hotkey == ItemDB.SLOT_SWORD

	func think(delta: float) -> void:
		attack = false
		move = Vector2.ZERO
		if not is_instance_valid(player) or not player.is_inside_tree() or player.is_dead:
			return
		_swing_left -= delta
		var foe := _nearest_foe()
		if foe != null:
			_fight(foe)
		else:
			_walk(delta)

	func _fight(foe: Monster) -> void:
		player.targeting.set_target(foe)
		var offset := foe.global_position - player.global_position
		offset.y = 0.0
		if offset.length() > _reach:
			_steer(offset)
		elif _swing_left <= 0.0:
			_swing_left = SWING_EVERY
			attack = true
			swings += 1

	func _walk(delta: float) -> void:
		var lines := world.paths.lines if world.paths != null else []
		if lines.is_empty():
			return
		if _line < 0 or _line >= lines.size():
			_pick_line(lines, false)
		var line: PackedVector2Array = lines[_line]
		var here := Vector2(player.global_position.x, player.global_position.z)
		if here.distance_to(line[_point]) < ARRIVED:
			_point += _step
			if _point < 0 or _point >= line.size():
				_pick_line(lines, true)
				line = lines[_line]
		var goal := line[_point] - here
		_steer(Vector3(goal.x, 0.0, goal.y))
		## Walking into a cliff or a tree gets nowhere: skip on along the path, and if that does
		## not help either, try another one.
		_stuck_left -= delta
		if _stuck_left <= 0.0:
			_stuck_left = STUCK_CHECK
			if player.global_position.distance_to(_stuck_from) < 1.0:
				_stuck_times += 1
				if _stuck_times >= 3:
					_pick_line(lines, false)
				else:
					_point = clampi(_point + _step * 3, 0, line.size() - 1)
			else:
				_stuck_times = 0
			_stuck_from = player.global_position

	## The path to follow next, and which way along it: one starting near here, picked at random;
	## failing that (`onward` false), whichever passes nearest, from its nearest point.
	func _pick_line(lines: Array, onward: bool) -> void:
		var here := Vector2(player.global_position.x, player.global_position.z)
		var near: Array = []
		var best := INF
		for index in lines.size():
			var line: PackedVector2Array = lines[index]
			for point in line.size():
				var gap := here.distance_to(line[point])
				if onward and gap < 8.0 and index != _line and (point == 0 or point == line.size() - 1):
					near.append([index, point])
				if gap < best:
					best = gap
					_line = index
					_point = point
		if not near.is_empty():
			var picked: Array = near.pick_random()
			_line = picked[0]
			_point = picked[1]
		var length := (lines[_line] as PackedVector2Array).size()
		_step = 1 if _point == 0 else (-1 if _point == length - 1 else [1, -1].pick_random())
		_stuck_times = 0

	func _nearest_foe() -> Monster:
		var best: Monster = null
		var nearest := NOTICE
		for node in player.get_tree().get_nodes_in_group("monsters"):
			var monster := node as Monster
			if monster == null or monster.is_dead or not monster.is_inside_tree():
				continue
			var offset := monster.global_position - player.global_position
			if absf(offset.y) > 3.0:
				continue
			offset.y = 0.0
			if offset.length() < nearest:
				nearest = offset.length()
				best = monster
		return best

	## Pushes the stick so the hero heads along `way` across the ground. The stick is turned by
	## the camera's yaw (see PlayerCharacter._move), so it is turned back here.
	func _steer(way: Vector3) -> void:
		var flat := Vector3(way.x, 0.0, way.z)
		if flat.length_squared() < 0.0001:
			return
		var local := Basis(Vector3.UP, -player.camera_yaw) * flat.normalized()
		move = Vector2(local.x, -local.z)
