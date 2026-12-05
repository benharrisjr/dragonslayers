class_name PlayerCamera
extends Node3D

## One split-screen pane's camera: an orbit rig that trails its player.
##
## The player turns and tilts it freely (right stick, or a right-button drag), and one button
## swings it between two set positions: overhead, looking down on the map with north up as in a
## top-down 2D game, and behind the hero's back. Turning it by hand from either just carries on
## from there; the button then goes to the other one.
##
## Every pane shares one World3D, so per-player markers (the target reticle) are separated by
## render layer rather than by scene: this camera sees its own slot's markers and none of the
## other three.

enum Preset { OVERHEAD, BEHIND }
## How steeply each preset looks down, in degrees, and how far out it sits. Between the two (a
## view tilted by hand) the distance follows the tilt, so nothing jumps.
const OVERHEAD_PITCH := 76.0
const OVERHEAD_DISTANCE := 19.0
const BEHIND_PITCH := 18.0
const BEHIND_DISTANCE := 8.0
const MIN_PITCH := 6.0
const MAX_PITCH := 84.0
## How quickly the view swings to a preset, and how near (in radians) counts as there.
const SNAP_SHARPNESS := 11.0
const SNAP_DONE := 0.004
## Pulled back while fighting the dragon. At the normal follow distance a 5.6 m boss fills the
## pane and its wind-ups happen off the screen -- and a telegraph you cannot see is not a
## telegraph.
const BOSS_DISTANCE := 26.0
## Seconds to ease between the two framings, so stepping onto the platform is a camera move
## rather than a cut.
const FRAMING_BLEND := 1.6
const HEIGHT_OFFSET := 1.6
const TURN_SPEED := 2.4
## Radians of camera rotation per pixel of mouse movement while the right button is held.
const MOUSE_SENSITIVITY := 0.006
## Degrees per second the right stick tilts the view at full deflection.
const STICK_PITCH_SPEED := 70.0
## Position follow is heavily smoothed; without it, knockback makes the camera jerk hard enough
## to be unpleasant in a four-way split.
const FOLLOW_SHARPNESS := 8.0
## How close to the wall the camera is allowed to get when something is between it and the player.
const COLLISION_MARGIN := 0.45
## Metres per second the camera backs out to its full distance once nothing is in the way.
const RELEASE_SPEED := 14.0

## Going down into a dungeon the view drops behind the hero's back (the walls are three tiers
## high and every room's doorways have doors, so the dungeon is seen from inside it), and going
## back up it is put back as it was on the map; down there it turns, tilts and swings to
## overhead just as it does up on the map. It keeps to the room its player is in: everything outside that room (and the one the camera itself is in, going
## through a doorway) is under a black sheet laid just over the wall tops (_place_mask), so the
## other rooms stay dark and the walls stand against nothing. The rooms are smaller than what the
## overhead view takes in, so their walls are on the screen; the least of them is this, across
## and deep (tools/resize_dungeons.py has the same numbers).
const ROOM_LEAST := Vector2(12.0, 10.0)
## How far above the floor the blackout lies: just over the tops of the walls.
const MASK_HEIGHT := DungeonKit.WALL_SHOWN + 0.12
const MASK_REACH := 400.0

var player: PlayerCharacter
var yaw: float = 0.0

var camera: Camera3D
var _input: PlayerInput
var _smoothed_focus: Vector3
## 0 = normal follow, 1 = boss framing. Eased rather than switched.
var _boss_framing: float = 0.0
## How steeply the view looks down, in degrees.
var pitch: float = OVERHEAD_PITCH
## The preset last gone to, and whether the view is still swinging there.
var preset := Preset.OVERHEAD
var _snapping := false
var _snap_yaw := 0.0
## How far out the camera currently sits after collision; negative until first placed.
var _pulled_distance: float = -1.0
var _frame_delta: float = 0.0
## The dungeon this pane's player is in, or null up on the map, and which of its areas.
var _dungeon: Dungeon
## How far the view has turned to a shop's shelves (0 to 1), where that view is and what it is of.
const BROWSE_TIME := 0.45
var _browse := 0.0
## Comes in close while the player holds up something found in a chest (is_showcasing): how far
## in (0 to 1), and how long the move takes either way.
const SHOWCASE_BLEND := 0.5
## The close view: this far out in front of the player, this high, looking at this height on them.
const SHOWCASE_DISTANCE := 4.6
const SHOWCASE_HEIGHT := 2.3
const SHOWCASE_LOOK := 1.35
var _showcase := 0.0
var _browse_view := Transform3D.IDENTITY
var _browse_target := Vector3.ZERO
var _area: int = -1
## The view as it was up on the map (turn, tilt, preset), kept while down in a dungeon.
var _outside_view := Vector3(0, 0, -1)
## The area the camera itself is over, which shows as well while the two differ.
var _eye_area: int = -1
## Four black sheets round the room, on this slot's own layer so only this camera sees them.
var _mask: Array[MeshInstance3D] = []
var _slot: int = 0
## This pane's underground look, made the first time its player goes into a dungeon.
var _dungeon_env: Environment
## The same for the inside of a house, which is lit like one.
var _home_env: Environment
## This pane's depth of field (PostProcess), focused on the player every frame; null if off.
var _depth_of_field: MeshInstance3D
## This pane's glare off the summer sun (PostProcess); null in the other seasons.
var _lens_flare: MeshInstance3D


func setup(target: PlayerCharacter, slot: int) -> void:
	player = target
	_slot = slot
	_input = PlayerInput.new(slot)
	## The rig is placed every drawn frame from the player's *interpolated* position. Bodies only
	## move on physics ticks; reading their raw position at a display rate that is not a
	## multiple of the tick rate is what makes a jumping character judder against the view.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.fov = 58.0
	## The map is 512 m across, and the sea round it has to reach the horizon from the summit.
	camera.far = 4000.0
	## Show the world plus this slot's own marker layer, and hide the other three slots'.
	var mask := 0xFFFFF
	for other in range(PlayerRegistry.MAX_LOCAL_SLOTS):
		mask &= ~(1 << (TargetingService.FIRST_MARKER_LAYER + other))
	## Not the dungeons' layer either, until this camera is down in one (_update_underground).
	mask &= ~DayNight.DUNGEON_LAYER
	camera.cull_mask = mask | (1 << (TargetingService.FIRST_MARKER_LAYER + slot))
	add_child(camera)
	_depth_of_field = PostProcess.attach_depth_of_field(camera, slot)
	_lens_flare = PostProcess.attach_lens_flare(camera, slot)

	if player != null:
		_smoothed_focus = player.global_position
		player.view_restored.connect(restore_view)
		if player.resume_view.z >= 0.0:
			restore_view(player.resume_view)
	_apply()


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_frame_delta = delta
	_update_underground()
	## Holding the wheel button hands the camera's stick (and Z / C) to the gear wheel.
	if _input != null and not player.wheel_open and not _input.wheel_held():
		if _input.camera_snap_pressed():
			snap_to(Preset.BEHIND if preset == Preset.OVERHEAD else Preset.OVERHEAD)
		var turn := _input.camera_turn()
		var tilt := _input.camera_pitch()
		if turn != 0.0 or tilt != 0.0:
			_turn(-turn * TURN_SPEED * delta, tilt * STICK_PITCH_SPEED * delta)
	_swing(delta)
	## The player reads its movement basis from here, so pushing "up" always means "away from
	## the camera" no matter which way this pane happens to be facing.
	player.camera_yaw = yaw
	## And what a saved world remembers of this view.
	player.resume_view = Vector3(yaw, pitch, float(preset))

	var wanted_framing := 1.0 if _in_boss_arena() else 0.0
	_boss_framing = move_toward(_boss_framing, wanted_framing, delta / FRAMING_BLEND)

	var focus := player.get_global_transform_interpolated().origin + Vector3.UP * HEIGHT_OFFSET
	## While fighting, sit the focus between the player and the dragon so both are on screen
	## instead of framing the player with the boss somewhere off the edge.
	var dragon := _dragon()
	if dragon != null and _boss_framing > 0.0:
		focus = focus.lerp(focus.lerp(dragon.hit_centre(), 0.35), _boss_framing)
	## Through a door is a cut, not a swoop across the map.
	if _smoothed_focus.distance_to(focus) > 40.0:
		_smoothed_focus = focus
		_pulled_distance = -1.0
	else:
		_smoothed_focus = _smoothed_focus.lerp(focus, 1.0 - exp(-FOLLOW_SHARPNESS * delta))
	_apply()
	if _dungeon != null:
		_keep_to_room()
	_browse_shop(delta)
	_close_in(delta)
	_focus()


## Talking to a shopkeeper turns the view to their shelves (Shop.view), and back again after.
func _browse_shop(delta: float) -> void:
	var store: Shop = null
	if player.shop_open and is_instance_valid(player.shop) and player.shop.kind == Shop.Kind.STORE:
		store = player.shop
	if store != null:
		var pane := camera.get_viewport().get_visible_rect().size
		_browse_view = store.view(pane.x / maxf(pane.y, 1.0), camera.fov,
				player.shop_covered)
		_browse_target = store.view_target()
	_browse = move_toward(_browse, 1.0 if store != null else 0.0, delta / BROWSE_TIME)
	if _browse > 0.0:
		camera.global_transform = camera.global_transform.interpolate_with(_browse_view,
				smoothstep(0.0, 1.0, _browse))


## Holding up a find: the view swings round in front of the player and comes in close, from the
## side it was already on (the player has turned to face it), and goes back afterwards.
func _close_in(delta: float) -> void:
	_showcase = move_toward(_showcase, 1.0 if player.is_showcasing() else 0.0, delta / SHOWCASE_BLEND)
	if _showcase <= 0.0:
		return
	var body := player.get_global_transform_interpolated().origin
	var toward := Basis(Vector3.UP, yaw) * Vector3.BACK
	var eye := body + toward * SHOWCASE_DISTANCE + Vector3.UP * SHOWCASE_HEIGHT
	## The eye moves in and the aim stays on the player all the way, rather than the two views
	## being blended -- which halfway looks out over the player's head.
	var amount := smoothstep(0.0, 1.0, _showcase)
	var moved := camera.global_position.lerp(eye, amount)
	var aim := body + Vector3.UP * lerpf(HEIGHT_OFFSET, SHOWCASE_LOOK, amount)
	if moved.distance_to(aim) > 0.1:
		camera.global_transform = Transform3D.IDENTITY.translated(moved).looking_at(aim)


## Focuses the depth of field on the player (how far in front of the camera they are), and sets
## the summer's heat and glare by the time of day.
func _focus() -> void:
	var sun := 0.0
	var sun_direction := Vector3.UP
	if Season.current == Season.Kind.SUMMER and camera.environment == null:
		## The camera is in its pane, not the world: the world is found through its player.
		var world := GameWorld.of(player)
		if world != null and world.day_night != null:
			sun_direction = DayNight.sun_direction(world.day_night.time)
			sun = DayNight.daylight(world.day_night.time)
	if _lens_flare != null:
		_lens_flare.visible = sun > 0.01
		var flare := _lens_flare.material_override as ShaderMaterial
		flare.set_shader_parameter("sun_direction", sun_direction)
		flare.set_shader_parameter("strength", sun)
	if _depth_of_field == null:
		return
	(_depth_of_field.material_override as ShaderMaterial).set_shader_parameter("heat", sun)
	var subject := player.get_global_transform_interpolated().origin + Vector3.UP * 0.9
	var at := camera.global_transform.affine_inverse() * subject.lerp(_browse_target, _browse)
	(_depth_of_field.material_override as ShaderMaterial).set_shader_parameter("focus_distance",
			maxf(-at.z, 1.0))


## In a dungeon this pane's camera trades the sky for the dark (Dungeon.make_environment). Per
## camera, so a split-screen partner still out on the map keeps the daylight.
func _update_underground() -> void:
	var dungeon := Dungeon.containing(get_tree(), player.global_position)
	if dungeon != _dungeon:
		_go_down(_dungeon, dungeon)
		_dungeon = dungeon
		_pulled_distance = -1.0
		_area = -1
		_eye_area = -1
		for sheet in _mask:
			sheet.visible = dungeon != null
	var underground := dungeon != null
	var homely := underground and dungeon.home
	if underground == (camera.environment != null) \
			and (not underground or homely == (camera.environment == _home_env)):
		return
	if underground and not homely and _dungeon_env == null:
		_dungeon_env = Dungeon.make_environment()
	if homely and _home_env == null:
		_home_env = Dungeon.make_environment(true)
	camera.environment = (_home_env if homely else _dungeon_env) if underground else null
	## The sea runs out under where the dungeons are kept: not drawn from down in one.
	## And the other way about: the dungeons are within sight of the map, off its edge, and are
	## hundreds of pieces each, so a camera up on the map leaves their layer out.
	if underground:
		camera.cull_mask = (camera.cull_mask & ~WorldBoundary.SEA_LAYER) | DayNight.DUNGEON_LAYER
	else:
		camera.cull_mask = (camera.cull_mask | WorldBoundary.SEA_LAYER) & ~DayNight.DUNGEON_LAYER


## Down into a dungeon (not a house): the view drops behind the hero's back, a cut like the door
## is. Back up: as it was before.
func _go_down(from: Dungeon, to: Dungeon) -> void:
	var below := to != null and not to.home
	var was_below := from != null and not from.home
	if below and not was_below:
		_outside_view = Vector3(yaw, pitch, float(preset))
		## Looking into the place from its way out, which is where everyone comes in.
		var ahead := player.facing()
		if to.exit_door() != null:
			ahead = to.exit_door().global_basis.z
		restore_view(Vector3(atan2(-ahead.x, -ahead.z), BEHIND_PITCH, float(Preset.BEHIND)))
	elif was_below and not below and _outside_view.z >= 0.0:
		restore_view(_outside_view)
		_outside_view.z = -1.0


# --- the room a dungeon's view keeps to -------------------------------------------------------

## Blacks out all but the room the player is in, and the one the camera is over if that is
## another (stepping through a doorway, the view still looks back across the last room).
func _keep_to_room() -> void:
	if _dungeon.areas.is_empty():
		for sheet in _mask:
			sheet.visible = false
		return
	_area = _dungeon.area_at(player.global_position, _area)
	_dungeon.visited[_area] = true
	var eye := _dungeon.area_at(camera.global_position, _eye_area if _eye_area >= 0 else _area)
	_eye_area = eye
	var shown := _dungeon.areas[_area].grow(_dungeon.wall_reach)
	if eye >= 0 and eye != _area and _joined(eye, _area) and _dungeon.areas[eye] \
			.grow(_dungeon.wall_reach + 0.7).has_point(_flat_in(_dungeon, camera.global_position)):
		shown = shown.merge(_dungeon.areas[eye].grow(_dungeon.wall_reach))
	_place_mask(shown)


## Whether there is a doorway between two areas: a room on the far side of a wall stays dark,
## even with the camera over it.
func _joined(one: int, two: int) -> bool:
	for link in _dungeon.links:
		if (link["a"] == one and link["b"] == two) or (link["a"] == two and link["b"] == one):
			return true
	return false


## Where `at` is in `dungeon`'s floor plan (x, z of its own space).
static func _flat_in(dungeon: Dungeon, at: Vector3) -> Vector2:
	var local := dungeon.to_local(at)
	return Vector2(local.x, local.z)


## Lays the four black sheets round `rect` (in the dungeon's space), just above the tops of its
## walls: looked at from over the room, everything outside it is under them, and the walls
## themselves hide the strip of floor the sheets' edges would otherwise let show.
func _place_mask(rect: Rect2) -> void:
	if _mask.is_empty():
		var black := StandardMaterial3D.new()
		black.albedo_color = Color.BLACK
		black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		black.disable_fog = true
		## Seen from under it as well: a view tilted low, from inside the room, looks out
		## under the sheet at the dark over the walls rather than at the next room.
		black.cull_mode = BaseMaterial3D.CULL_DISABLED
		for index in 4:
			var plane := PlaneMesh.new()
			plane.size = Vector2.ONE
			plane.material = black
			var sheet := MeshInstance3D.new()
			sheet.name = "RoomMask%d" % index
			sheet.mesh = plane
			sheet.top_level = true
			sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			sheet.layers = 1 << (TargetingService.FIRST_MARKER_LAYER + _slot)
			sheet.extra_cull_margin = MASK_REACH
			add_child(sheet)
			_mask.append(sheet)
	var origin := _dungeon.global_position
	var low := Vector2(origin.x + rect.position.x, origin.z + rect.position.y)
	var high := Vector2(origin.x + rect.end.x, origin.z + rect.end.y)
	var y := origin.y + MASK_HEIGHT
	## North and south run the whole way across; west and east fill in between them.
	var sheets := [
		Rect2(low.x - MASK_REACH, low.y - MASK_REACH, high.x - low.x + MASK_REACH * 2.0, MASK_REACH),
		Rect2(low.x - MASK_REACH, high.y, high.x - low.x + MASK_REACH * 2.0, MASK_REACH),
		Rect2(low.x - MASK_REACH, low.y, MASK_REACH, high.y - low.y),
		Rect2(high.x, low.y, MASK_REACH, high.y - low.y),
	]
	for index in 4:
		var sheet: Rect2 = sheets[index]
		var middle := sheet.get_center()
		_mask[index].global_transform = Transform3D(
				Basis.from_scale(Vector3(sheet.size.x, 1.0, sheet.size.y)), Vector3(middle.x, y, middle.y))
		_mask[index].visible = true


func _dragon() -> Dragon:
	var found := get_tree().get_first_node_in_group("dragon")
	return found as Dragon


func _in_boss_arena() -> bool:
	var dragon := _dragon()
	if dragon == null or player == null or dragon.is_dead:
		return false
	var offset := player.global_position - dragon.arena_centre
	offset.y = 0.0
	return offset.length() <= dragon.arena_radius + Dragon.ENGAGE_MARGIN


func _apply() -> void:
	if camera == null:
		return
	var tilt := deg_to_rad(pitch)
	var distance := lerpf(follow_distance(pitch), BOSS_DISTANCE, _boss_framing)
	var offset := Vector3(
		sin(yaw) * cos(tilt),
		sin(tilt),
		cos(yaw) * cos(tilt)) * distance
	var wanted := _smoothed_focus + offset

	## Pull in if terrain is in the way. Cliffs are everywhere and the camera sitting inside one
	## is the difference between a readable fight and a black screen.
	var allowed := distance
	var space := get_world_3d().direct_space_state
	if space != null:
		var query := PhysicsRayQueryParameters3D.create(_smoothed_focus, wanted)
		## Terrain only. A monster walking behind the player is not an occluder, and yanking the
		## camera in every time one does is worse than briefly seeing through it.
		## Down in a dungeon, the things stood about the room as well: it is close quarters,
		## and a barrel between the camera and its player hides them altogether.
		query.collision_mask = Combatant.LAYER_WORLD | (Combatant.LAYER_SCENERY if _dungeon != null else 0)
		if player != null:
			query.exclude = [player.get_rid()]
		var hit := space.intersect_ray(query)
		if not hit.is_empty():
			allowed = maxf(0.5, _smoothed_focus.distance_to(hit["position"]) - COLLISION_MARGIN)

	## In at once, out gradually. Coming in has to be immediate or the camera spends a frame
	## inside the cliff; but letting it spring straight back out the moment a tree trunk has
	## passed is a visible lurch, so the way out is eased.
	if _pulled_distance < 0.0 or allowed < _pulled_distance:
		_pulled_distance = allowed
	else:
		_pulled_distance = move_toward(_pulled_distance, allowed, RELEASE_SPEED * _frame_delta)
	wanted = _smoothed_focus + offset.normalized() * _pulled_distance

	camera.global_position = wanted
	camera.look_at(_smoothed_focus, Vector3.UP)


## How far out the camera sits for a tilt: a preset's own distance at its tilt, and in proportion
## between them.
static func follow_distance(at_pitch: float) -> float:
	return lerpf(BEHIND_DISTANCE, OVERHEAD_DISTANCE,
			clampf(inverse_lerp(BEHIND_PITCH, OVERHEAD_PITCH, at_pitch), 0.0, 1.0))


## Swings the view to a preset: overhead with north up, or behind the hero's back as they face now.
func snap_to(to: Preset) -> void:
	preset = to
	_snapping = true
	_snap_yaw = 0.0
	if to == Preset.BEHIND and player != null:
		var ahead := player.facing()
		_snap_yaw = atan2(-ahead.x, -ahead.z)


func _swing(delta: float) -> void:
	if not _snapping:
		return
	var weight := 1.0 - exp(-SNAP_SHARPNESS * delta)
	var goal := OVERHEAD_PITCH if preset == Preset.OVERHEAD else BEHIND_PITCH
	yaw = lerp_angle(yaw, _snap_yaw, weight)
	pitch = lerpf(pitch, goal, weight)
	if absf(angle_difference(yaw, _snap_yaw)) < SNAP_DONE and absf(deg_to_rad(pitch - goal)) < SNAP_DONE:
		yaw = _snap_yaw
		pitch = goal
		_snapping = false


## Turned by hand, which stops a swing part way: the player's hand always wins.
func _turn(by_yaw: float, by_pitch: float) -> void:
	_snapping = false
	yaw += by_yaw
	pitch = clampf(pitch + by_pitch, MIN_PITCH, MAX_PITCH)


## Puts the view back as a saved world remembers it: `view` is turn, tilt (degrees) and preset.
## A cut, not a swing -- the player has just been put back where they stood.
func restore_view(view: Vector3) -> void:
	_snapping = false
	preset = Preset.BEHIND if int(view.z) == Preset.BEHIND else Preset.OVERHEAD
	yaw = view.x
	pitch = clampf(view.y, MIN_PITCH, MAX_PITCH)
	_pulled_distance = -1.0
	if player != null:
		_smoothed_focus = player.global_position + Vector3.UP * HEIGHT_OFFSET


## Free-look from a right-button drag. Horizontal movement does exactly what Z and C do, so the
## two controls stay consistent; vertical movement tilts. Fed in by SplitScreen, which owns the
## one mouse and decides whose pane it is in.
func apply_mouse_look(motion: Vector2) -> void:
	_turn(-motion.x * MOUSE_SENSITIVITY, motion.y * MOUSE_SENSITIVITY * 30.0)


## Screen position within this pane -> a pick in the shared world. Used by click-targeting,
## which has to work in whichever quarter of the window the cursor happens to be in.
func viewport_camera() -> Camera3D:
	return camera
