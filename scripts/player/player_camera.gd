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

## In a dungeon the view is not the player's to turn: it looks down from the south, north up,
## and keeps to the room its player is in -- as much of the room as fits, never past its walls
## (everything beyond them is blacked out, see _place_mask), scrolling with the player through a
## room bigger than the screen. A small room is looked at from nearer, between these distances,
## so that it fills the screen both ways; the dungeons' rooms and halls are all at least what a
## 16:9 pane takes in from the nearest (tools/resize_dungeons.py keeps them so), and a wider
## pane -- two players, one above the other -- goes nearer still, to see no further across.
## Going through a doorway slides the view over to the next room in this many seconds.
const DUNGEON_PITCH := 72.0
const DUNGEON_NEAR := 10.0
const DUNGEON_ASPECT := 16.0 / 9.0
## The least floor a room or hall of a dungeon has, across and deep, to fill that pane from
## DUNGEON_NEAR (view_reach, less the walls shown round it). tools/resize_dungeons.py stretches
## the scenes to it, and has the same numbers.
const ROOM_LEAST := Vector2(26.0, 12.0)
const DUNGEON_FAR := 17.0
const SLIDE_TIME := 0.55
## How much of what lies round a room's floor stays in view: its walls, and the face of the far
## one, which stands up into the picture.
const ROOM_MARGIN := 1.0
const ROOM_MARGIN_NORTH := 2.4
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
var _browse_view := Transform3D.IDENTITY
var _browse_target := Vector3.ZERO
var _area: int = -1
## The view by hand, kept while in a dungeon and put back on the way out.
var _free_yaw := 0.0
var _free_pitch := OVERHEAD_PITCH
## Where the locked view is looking and from how far; and, while it slides to the next room,
## where it started from and how far along it is (1 when not sliding).
var _room_focus := Vector3.ZERO
var _room_distance := DUNGEON_FAR
var _slide := 1.0
var _slide_focus := Vector3.ZERO
var _slide_distance := DUNGEON_FAR
var _slide_area: int = -1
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
	_apply()


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	_frame_delta = delta
	_update_underground()
	## Holding the wheel button hands the camera's stick (and Z / C) to the gear wheel. Down in
	## a dungeon nothing turns it.
	if _dungeon != null:
		_snapping = false
		yaw = 0.0
		pitch = DUNGEON_PITCH
	elif _input != null and not player.wheel_open and not _input.wheel_held():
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
	if _dungeon != null:
		_apply_locked(delta)
	else:
		_apply()
	_browse_shop(delta)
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
		if _dungeon == null:
			_free_yaw = yaw
			_free_pitch = pitch
		elif dungeon == null:
			yaw = _free_yaw
			pitch = _free_pitch
			_pulled_distance = -1.0
		_dungeon = dungeon
		## Through a door from outside is a cut, not a slide.
		_area = -1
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


# --- the locked view of a dungeon --------------------------------------------------------------

## The ground the view takes in, looking down DUNGEON_PITCH from the south at `distance`, round
## the point on the floor under what it looks at: x is how far it reaches north (a negative z),
## y how far south, z half its width at the far edge, where it is widest.
func view_reach(distance: float) -> Vector3:
	var tilt := deg_to_rad(DUNGEON_PITCH)
	var eye := Vector3(0, sin(tilt), cos(tilt)) * distance + Vector3.UP * HEIGHT_OFFSET
	var ahead := Vector3(0, -sin(tilt), -cos(tilt))
	var up := Vector3(0, cos(tilt), -sin(tilt))
	var half := tan(deg_to_rad(camera.fov) * 0.5)
	var pane := Vector2(get_viewport().get_visible_rect().size) if is_inside_tree() else Vector2(16, 9)
	var aspect := pane.x / maxf(pane.y, 1.0)
	var far := ahead + up * half + Vector3.RIGHT * half * aspect
	var near := ahead - up * half
	var far_at := eye + far * (-eye.y / far.y)
	var near_at := eye + near * (-eye.y / near.y)
	return Vector3(far_at.z, near_at.z, far_at.x)


## What of the dungeon is to be seen round area `index`: its floor and the walls about it, in
## the dungeon's own space.
func _room_rect(index: int) -> Rect2:
	var rect := _dungeon.areas[index].grow(_dungeon.wall_reach)
	return rect.grow_individual(ROOM_MARGIN, ROOM_MARGIN_NORTH, ROOM_MARGIN, ROOM_MARGIN)


## How far off to look at a room from: as far as it can be with the room still filling the
## screen from side to side and from top to bottom, within DUNGEON_NEAR and DUNGEON_FAR.
func room_distance(rect: Rect2) -> float:
	var pane := Vector2(get_viewport().get_visible_rect().size) if is_inside_tree() else Vector2(16, 9)
	var nearest := DUNGEON_NEAR * minf(1.0, DUNGEON_ASPECT / (pane.x / maxf(pane.y, 1.0)))
	var low := 2.0
	var high := 60.0
	for step in 14:
		var middle := (low + high) * 0.5
		var reach := view_reach(middle)
		## Still inside the room both ways: it can back off further.
		if reach.z * 2.0 < rect.size.x and reach.y - reach.x < rect.size.y:
			low = middle
		else:
			high = middle
	return clampf(low, nearest, DUNGEON_FAR)


## Where to look, for a player at `focus`, so that the view stays inside `rect` (in the
## dungeon's space): following them where the room is bigger than the view, and on the room's
## middle where it is smaller.
func room_focus(focus: Vector3, rect: Rect2, distance: float) -> Vector3:
	var origin := _dungeon.global_position
	var reach := view_reach(distance)
	var out := Vector3(focus.x, origin.y + HEIGHT_OFFSET, focus.z)
	var west := origin.x + rect.position.x + reach.z
	var east := origin.x + rect.end.x - reach.z
	out.x = clampf(out.x, west, east) if west <= east else (west + east) * 0.5
	var north := origin.z + rect.position.y - reach.x
	var south := origin.z + rect.end.y - reach.y
	out.z = clampf(out.z, north, south) if north <= south else (north + south) * 0.5
	return out


func _apply_locked(delta: float) -> void:
	if _dungeon.areas.is_empty():
		_apply()
		return
	var area := _dungeon.area_at(player.global_position, _area)
	var cut := _area < 0
	if area != _area:
		## Into the next room: the view slides over from where it is.
		_slide_area = _area
		_slide = 0.0
		_slide_focus = _room_focus
		_slide_distance = _room_distance
		_area = area
		_dungeon.visited[area] = true
	var rect := _room_rect(_area)
	var distance := room_distance(rect)
	var goal := room_focus(_smoothed_focus, rect, distance)
	if cut:
		_slide = 1.0
	if _slide < 1.0:
		_slide = minf(_slide + delta / SLIDE_TIME, 1.0)
		var eased := smoothstep(0.0, 1.0, _slide)
		_room_focus = _slide_focus.lerp(goal, eased)
		_room_distance = lerpf(_slide_distance, distance, eased)
	else:
		_room_focus = goal
		_room_distance = distance
	var tilt := deg_to_rad(DUNGEON_PITCH)
	camera.global_position = _room_focus + Vector3(0, sin(tilt), cos(tilt)) * _room_distance
	camera.look_at(_room_focus, Vector3.UP)
	## While sliding, both rooms show.
	var shown := _dungeon.areas[_area].grow(_dungeon.wall_reach)
	if _slide < 1.0 and _slide_area >= 0:
		shown = shown.merge(_dungeon.areas[_slide_area].grow(_dungeon.wall_reach))
	_place_mask(shown)


## Whether the view is on its way from one room to the next.
func is_sliding() -> bool:
	return _dungeon != null and _slide < 1.0


## Lays the four black sheets round `rect` (in the dungeon's space), just above the tops of its
## walls: looked at from over the room, everything outside it is under them, and the walls
## themselves hide the strip of floor the sheets' edges would otherwise let show.
func _place_mask(rect: Rect2) -> void:
	if _mask.is_empty():
		var black := StandardMaterial3D.new()
		black.albedo_color = Color.BLACK
		black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		black.disable_fog = true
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
		query.collision_mask = Combatant.LAYER_WORLD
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


## Free-look from a right-button drag. Horizontal movement does exactly what Z and C do, so the
## two controls stay consistent; vertical movement tilts. Fed in by SplitScreen, which owns the
## one mouse and decides whose pane it is in.
func apply_mouse_look(motion: Vector2) -> void:
	_turn(-motion.x * MOUSE_SENSITIVITY, motion.y * MOUSE_SENSITIVITY * 30.0)


## Screen position within this pane -> a pick in the shared world. Used by click-targeting,
## which has to work in whichever quarter of the window the cursor happens to be in.
func viewport_camera() -> Camera3D:
	return camera
