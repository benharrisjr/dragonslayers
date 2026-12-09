class_name Monster
extends Combatant

## A hostile. Simple patrol, chase-and-swing AI, run entirely on the host.
##
## It walks a round of a few spots near where it was put (plan_patrol: in a dungeon, inside its
## room), stopping at each to look about. It sees by a cone out in front of it (SIGHT_ANGLE wide,
## its aggro range long, drawn on the ground under it): a player has to come into that cone, with
## nothing solid between, for it to give chase. While it can see them it goes for them; when it
## cannot it goes to where they were last seen and looks round there, and once nobody has been in
## its cone for FORGET_TIME it gives up and goes back to its round. Being hit sends it to look
## where the blow came from.
##
## Clients never think for a monster; they receive its transform and its damage events. That is
## the whole reason the world half of the game is host-authoritative -- four machines each
## running their own pathfinding would disagree within seconds, and "which skeleton is actually
## where" is not a question the players should ever have to resolve.
##
## Every monster attack knocks back hard. Monsters are not really trying to kill the party with
## damage; they are trying to push it towards the nearest ledge.

signal loot_dropped(monster: Monster)

## IDLE is stood at a spot on its round, looking about; PATROL walking to the next; SEARCH going
## to where a player was last seen, and looking about there.
enum State { IDLE, CHASE, WIND_UP, RECOVER, DEAD, PATROL, SEARCH }

## How far it drifts from its spawn before giving up and going home, so a monster lured across
## two chunks does not simply follow forever.
const HOME_TOLERANCE := 1.5
const TURN_SPEED := 7.0
## How wide its cone of sight is (all of it, radians); it reaches as far as its aggro range. How
## far above or below it a player can be and still be seen, and how high its eyes are for what
## stands between (times its scale).
const SIGHT_ANGLE := PI * 0.5
const SIGHT_RISE := 3.5
const EYE_HEIGHT := 1.3
## Seconds between looks; and how long since anyone was last in its cone before it gives up.
const SIGHT_EVERY := 0.15
const FORGET_TIME := 5.0
## Its round: how many spots, how far out from home, how fast it walks it (of its full speed),
## and how long it stands at each one, looking this far either way.
const PATROL_SPOTS := 4
const PATROL_RADIUS := 4.5
const PATROL_PACE := 0.45
const PATROL_PAUSE := Vector2(1.2, 2.8)
const LOOK_ABOUT := 0.9
## How far in from its room's walls it keeps; how near a spot counts as there; and how long it
## tries for a spot it is getting no nearer to.
const PATROL_MARGIN := 1.6
const PATROL_NEAR := 0.6
const PATROL_STUCK := 2.5
## Its cone on the ground: how it looks while it is about its round, and once it has seen someone.
const CONE_CALM := Color(1.0, 0.86, 0.45, 0.32)
const CONE_ALERT := Color(1.0, 0.2, 0.12, 0.6)

var data: MonsterData
var home_position: Vector3
## The last spot this monster stood on solid ground. Loot is dropped here rather than wherever
## the corpse ended up, because knocking things off ledges is the whole point of the combat and
## it should not quietly cost the party the reward for winning the fight.
var last_grounded_position: Vector3

var visual: CharacterVisual
var state: State = State.IDLE

var _target: Combatant
var _attack_timer: float = 0.0
var _state_timer: float = 0.0
var _attack: AbilityData
## Seconds left unable to act. Counted on the host, which is the only machine that thinks.
var _stun_left: float = 0.0
var _river_check: float = 0.0
## Staggered so 40-odd skeletons do not all run their distance check on the same frame, which
## would turn a cheap test into a periodic spike -- exactly the stutter it is meant to remove.
var _cull_timer: float = randf() * Culling.CHECK_INTERVAL
var _dormant: bool = false
var _casting_shadow: bool = true

## Its round (plan_patrol), the spot it is on its way to, and how long it has left standing.
var patrol_route: PackedVector3Array = PackedVector3Array()
var _patrol_index: int = 0
var _pause_left: float = 0.0
## The way it faced when it stopped, which it looks either side of, and for how long it has.
var _look_from: float = 0.0
var _looking: float = 0.0
## Getting no nearer the spot it is going to: the nearest it has been, and since when.
var _nearest: float = INF
var _stuck: float = 0.0
## Somebody has been in its cone: since when nobody has, and where they were last seen.
var alerted: bool = false
var _unseen: float = 0.0
var _last_seen: Vector3
var _sight_timer: float = randf() * SIGHT_EVERY
## Its cone on the ground: a decal up on the map; down in a dungeon a fan cut short by the walls
## and doors (_trace_fan), so it never shows through into the next room.
var _cone: Decal
var _fan: MeshInstance3D
var _fan_timer: float = randf() * SIGHT_EVERY
var _alert_shown: bool = false
static var _cone_texture: ImageTexture
## Whether the cones are drawn at all: only for debugging (`--sight-cones`). Without it a
## monster sees just the same, and nothing of its sight is shown.
static var show_sight: bool = false


func configure(monster_data: MonsterData) -> void:
	data = monster_data
	faction = Faction.MONSTER
	max_health = monster_data.max_health
	health = max_health
	knockback_resistance = monster_data.knockback_resistance
	hit_radius = 0.45 * monster_data.scale
	hit_height = 1.7 * monster_data.scale

	visual = CharacterVisual.new()
	visual.name = "Visual"
	add_child(visual)
	visual.build(monster_data.model_path, {}, monster_data.scale)
	visual.set_loop(monster_data.idle_anim)

	_attack = _build_attack()
	home_position = global_position
	last_grounded_position = global_position
	damaged.connect(_on_damaged)
	died.connect(_on_died)
	plan_patrol()
	_build_cone()


## Monster attacks are AbilityData like everything else, so they route through the same
## CombatResolver as player swings and cannot accidentally skip knockback.
func _build_attack() -> AbilityData:
	var ability := AbilityData.new()
	ability.id = StringName("monster_%s" % data.id)
	ability.display_name = "%s Attack" % data.display_name
	ability.shape = AbilityData.Shape.MELEE_ARC if data.attack_range < 5.0 \
			else AbilityData.Shape.PROJECTILE
	ability.damage = data.damage
	ability.knockback = data.knockback
	ability.knockback_lift = data.knockback_lift
	ability.range = data.attack_range
	ability.arc_degrees = 70.0
	ability.cooldown = data.attack_cooldown
	ability.wind_up = data.wind_up
	ability.animation = data.attack_anim
	ability.projectile_speed = 16.0
	ability.vfx_color = Color(0.65, 0.9, 0.6)
	return ability


func _physics_process(delta: float) -> void:
	_update_activity(delta)
	if _dormant and _at_rest():
		## Nobody is close enough for this monster to matter and it is not going anywhere. It
		## keeps its position and its health and simply stops until somebody comes back.
		##
		## Resting is checked as well as distance because a monster shoved off a ledge can pass
		## out of range while still in mid-air, and skipping its physics then leaves it hanging
		## in the sky -- which is exactly what it did before this condition existed.
		return

	_tick_knockback(delta)
	if is_on_floor():
		last_grounded_position = global_position
	else:
		velocity.y -= gravity() * delta

	## Shoved into a pit. Without this it falls forever: invisible, unkillable, and still on the
	## books as a live monster. It dies where it stood instead, so the party is still paid for
	## the kill -- knocking things off ledges is the intended way to fight, not an exploit.
	## Into the river, the lake's deep middle or the open sea: a skeleton cannot swim. It drowns
	## where it went in, and still pays out.
	_river_check -= delta
	if _river_check <= 0.0 and not is_dead and NetworkManager.is_host():
		_river_check = 0.3
		var river := Chunk.water_under(get_tree(), global_position)
		if not river.is_empty() and not river["bridge"] \
				and global_position.y < float(river["bank"]) - 0.5:
			GameSfx.play_at(&"splash", global_position)
			take_damage(max_health * 2, global_position + Vector3.UP, 0.0, 0.0)
			return
		## Down a pit in a dungeon room (RoomFloor): as good as off the map.
		if Dungeon.fallen(get_tree(), global_position):
			take_damage(max_health * 2, global_position + Vector3.UP, 0.0, 0.0)
			return
	if global_position.y < KILL_HEIGHT and not is_dead and NetworkManager.is_host():
		global_position = last_grounded_position
		reset_physics_interpolation()
		velocity = Vector3.ZERO
		take_damage(max_health * 2, last_grounded_position + Vector3.DOWN, 0.0, 0.0)
		return

	if is_dead:
		_slow_to_stop(delta)
		clamp_speed()
		move_and_slide()
		return

	## Still falling or still being thrown, but too far away to be worth thinking about: let the
	## physics finish playing out and skip the AI until it lands.
	if _dormant:
		_slow_to_stop(delta)
		clamp_speed()
		move_and_slide()
		return

	## Clients apply gravity and knockback so a shoved skeleton visibly flies, but the decisions
	## -- who to chase, when to swing -- belong to the host alone.
	if not NetworkManager.is_host():
		_slow_to_stop(delta)
		clamp_speed()
		move_and_slide()
		return

	if _stun_left > 0.0:
		## Stunned: no chasing, no swinging. Whatever is dragging or throwing it carries on.
		_stun_left = maxf(0.0, _stun_left - delta)
		_slow_to_stop(delta)
		clamp_speed()
		move_and_slide()
		return

	_attack_timer = maxf(0.0, _attack_timer - delta)
	_state_timer = maxf(0.0, _state_timer - delta)
	_sight_timer -= delta
	if _sight_timer <= 0.0:
		_sight_timer = SIGHT_EVERY
		_look()
	if alerted:
		_unseen += delta
		if _unseen >= FORGET_TIME or global_position.distance_to(home_position) > data.leash_range:
			_give_up()

	match state:
		State.IDLE:
			_stand_and_look(delta)
		State.PATROL:
			_patrol(delta)
		State.CHASE:
			_chase(delta)
		State.SEARCH:
			_search(delta)
		State.WIND_UP, State.RECOVER:
			_slow_to_stop(delta)
			if _state_timer <= 0.0:
				_enter(State.CHASE if alerted else State.PATROL)
		State.DEAD:
			_slow_to_stop(delta)

	clamp_speed()
	move_and_slide()
	_update_animation()


## Decides whether this monster is worth simulating and drawing. The animation player is the
## expensive part -- a skinned rig with 54 bone tracks costs the same whether it is on screen or
## 200 m behind the camera -- so it is switched off first and furthest out.
func _update_activity(delta: float) -> void:
	_cull_timer -= delta
	if _cull_timer > 0.0:
		return
	_cull_timer = Culling.CHECK_INTERVAL

	var distance := Culling.distance_to_nearest_player(global_position)
	var active := distance <= Culling.MONSTER_ACTIVE_RANGE
	## A dying monster always finishes its animation, wherever it is: freezing a corpse mid
	## collapse is more noticeable than any saving is worth.
	if is_dead:
		active = true

	if active != not _dormant:
		_dormant = not active
		if visual != null and visual.animation_player != null:
			visual.animation_player.active = active
	## Assigned only on change: every write goes through to the rendering server, and 40-odd
	## redundant writes several times a second is exactly the kind of thing that shows up as a
	## periodic hitch rather than as a lower average.
	var should_draw := distance <= Culling.MONSTER_VISIBLE_RANGE
	if visible != should_draw:
		visible = should_draw

	## Shadows are the other half of what a skinned character costs, and they are the half
	## nobody looks at once it is more than a few strides away.
	var should_shadow := distance <= Culling.MONSTER_SHADOW_RANGE
	if should_shadow != _casting_shadow:
		_casting_shadow = should_shadow
		var mode := GeometryInstance3D.SHADOW_CASTING_SETTING_ON if should_shadow \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for mesh in Culling.meshes_under(self):
			mesh.cast_shadow = mode


## Settled on the ground with nothing acting on it, so nothing would change if it were skipped.
func _at_rest() -> bool:
	return is_on_floor() and knockback_time <= 0.0 and velocity.length_squared() < 0.04


## Going for the player it can see. Out of sight, it goes to where they were last seen instead.
func _chase(delta: float) -> void:
	if _target == null or not is_instance_valid(_target) or _target.is_dead \
			or _unseen > SIGHT_EVERY * 2.0 + 0.05:
		_enter(State.SEARCH)
		return
	var to_target := _target.global_position - global_position
	to_target.y = 0.0
	var distance := to_target.length()

	if distance <= data.attack_range and _attack_timer <= 0.0:
		_begin_attack()
		return
	if distance < HOME_TOLERANCE:
		_slow_to_stop(delta)
		_face(to_target, delta)
		return
	_walk(to_target, data.move_speed, delta)


## To where somebody was last seen (or a blow came from), and stood there looking about, until
## it sees them again or gives up (FORGET_TIME).
func _search(delta: float) -> void:
	var to_spot := _last_seen - global_position
	to_spot.y = 0.0
	if to_spot.length() > HOME_TOLERANCE and not _getting_nowhere(to_spot.length(), delta):
		_walk(to_spot, data.move_speed, delta)
		_looking = 0.0
		return
	if _looking <= 0.0:
		_look_from = rotation.y
	_look_about(delta)


## Its round: walking to the next spot on it, at a stroll.
func _patrol(delta: float) -> void:
	if patrol_route.is_empty():
		_enter(State.IDLE)
		_pause_left = INF
		return
	var to_spot := patrol_route[_patrol_index] - global_position
	to_spot.y = 0.0
	if to_spot.length() <= PATROL_NEAR or _getting_nowhere(to_spot.length(), delta):
		_enter(State.IDLE)
		_pause_left = lerpf(PATROL_PAUSE.x, PATROL_PAUSE.y, randf())
		_look_from = rotation.y
		_looking = 0.0
		return
	_walk(to_spot, data.move_speed * PATROL_PACE, delta)


## Stood at a spot on its round, looking either way, then on to the next.
func _stand_and_look(delta: float) -> void:
	_look_about(delta)
	_pause_left -= delta
	if _pause_left <= 0.0 and not patrol_route.is_empty():
		_patrol_index = (_patrol_index + 1) % patrol_route.size()
		_set_heading()


## Stopped, and turning its head (and its cone) slowly either way of where it faced.
func _look_about(delta: float) -> void:
	_slow_to_stop(delta)
	_looking += delta
	var wanted := _look_from + sin(_looking * 1.3) * LOOK_ABOUT
	rotation.y = lerp_angle(rotation.y, wanted, minf(1.0, TURN_SPEED * 0.5 * delta))


## On its way to a spot: true once it has got no nearer it for PATROL_STUCK (a wall, a crate,
## another monster in the way), so it does not walk into the same wall for ever.
func _getting_nowhere(distance: float, delta: float) -> bool:
	if distance < _nearest - 0.25:
		_nearest = distance
		_stuck = 0.0
		return false
	_stuck += delta
	return _stuck >= PATROL_STUCK


## Off to a new spot: how near it has been to it starts again.
func _set_heading() -> void:
	_nearest = INF
	_stuck = 0.0
	_enter(State.PATROL)


func _walk(toward: Vector3, speed: float, delta: float) -> void:
	var direction := toward.normalized()
	var control := 0.2 if knockback_time > 0.0 else 1.0
	velocity.x = move_toward(velocity.x, direction.x * speed, 30.0 * control * delta)
	velocity.z = move_toward(velocity.z, direction.z * speed, 30.0 * control * delta)
	_face(direction, delta)


# --- seeing ----------------------------------------------------------------------------------

## Host: who is in its cone now, if anyone. Seeing somebody is what starts a chase, and what keeps
## one going.
func _look() -> void:
	var seen := spot_player()
	if seen == null:
		return
	_target = seen
	_last_seen = seen.global_position
	_unseen = 0.0
	if not alerted:
		_set_alert(true)
	if state in [State.IDLE, State.PATROL, State.SEARCH]:
		_nearest = INF
		_stuck = 0.0
		_enter(State.CHASE)


## The nearest living player in its cone of sight, with nothing solid between, or null.
func spot_player() -> Combatant:
	var best: Combatant = null
	var best_distance := INF
	for body in PlayerRegistry.living_bodies():
		var player := body as Combatant
		## Nobody looks twice at a statue.
		if player == null or (player is PlayerCharacter and (player as PlayerCharacter).is_statue) \
				or not can_see(player.global_position, player):
			continue
		var distance := global_position.distance_to(player.global_position)
		if distance < best_distance:
			best_distance = distance
			best = player
	return best


## Whether a body at `at` is in its cone: near enough, in front of it, not far above or below,
## and with no wall, door or anything else solid between (`exclude` is the body itself).
func can_see(at: Vector3, exclude: CollisionObject3D = null) -> bool:
	var to := at - global_position
	if absf(to.y) > SIGHT_RISE:
		return false
	var flat := Vector3(to.x, 0.0, to.z)
	var distance := flat.length()
	if distance > data.aggro_range:
		return false
	## Right up against it is in its cone however it faces: the cone starts at its body.
	if distance > hit_radius + 0.6 and facing().angle_to(flat) > SIGHT_ANGLE * 0.5:
		return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var eye := global_position + Vector3.UP * EYE_HEIGHT * data.scale
	var query := PhysicsRayQueryParameters3D.create(eye, at + Vector3.UP * 1.0)
	query.collision_mask = LAYER_WORLD | LAYER_SCENERY
	var skip: Array[RID] = [get_rid()]
	if exclude != null:
		skip.append(exclude.get_rid())
	query.exclude = skip
	return space.intersect_ray(query).is_empty()


## Host: nobody in its cone for long enough (or it has been drawn too far from home): back to
## its round, from the spot on it nearest where it is.
func _give_up() -> void:
	_target = null
	_set_alert(false)
	if state in [State.WIND_UP, State.RECOVER, State.DEAD]:
		return
	var nearest := INF
	for index in patrol_route.size():
		var distance := global_position.distance_to(patrol_route[index])
		if distance < nearest:
			nearest = distance
			_patrol_index = index
	_set_heading()


func _set_alert(on: bool) -> void:
	alerted = on
	_unseen = 0.0
	if NetworkManager.is_networked():
		_net_alert.rpc(on)
	else:
		_net_alert(on)


## Its cone, calm or alert, on every peer.
@rpc("authority", "call_local", "reliable")
func _net_alert(on: bool) -> void:
	_alert_shown = on
	if _cone != null:
		_cone.modulate = CONE_ALERT if on else CONE_CALM
	if _fan != null:
		(_fan.material_override as StandardMaterial3D).albedo_color = CONE_ALERT if on else CONE_CALM


# --- its round -------------------------------------------------------------------------------

## Lays out its round: home and PATROL_SPOTS - 1 spots in a ring round it, the same on every
## machine (by its name). Kept inside `room` (x, z in the world) if one is given, PATROL_MARGIN
## in from its walls; up on the map, a spot in a river is left out.
func plan_patrol(room: Rect2 = Rect2()) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(name))
	var inside := room.grow(-PATROL_MARGIN)
	var start := rng.randf() * TAU
	patrol_route = PackedVector3Array([home_position])
	for index in PATROL_SPOTS - 1:
		var angle := start + TAU * float(index) / float(PATROL_SPOTS - 1) + rng.randf_range(-0.4, 0.4)
		var spot := home_position + Vector3(cos(angle), 0.0, sin(angle)) \
				* PATROL_RADIUS * rng.randf_range(0.6, 1.0)
		if room.has_area():
			_use_fan()
			if inside.has_area():
				spot.x = clampf(spot.x, inside.position.x, inside.end.x)
				spot.z = clampf(spot.z, inside.position.y, inside.end.y)
			else:
				spot = Vector3(room.get_center().x, home_position.y, room.get_center().y)
		elif is_inside_tree() and not Chunk.water_under(get_tree(), spot).is_empty():
			continue
		patrol_route.append(spot)
	_patrol_index = 0
	if state in [State.IDLE, State.PATROL]:
		_enter(State.IDLE)
		_pause_left = rng.randf_range(0.0, PATROL_PAUSE.y)
		_look_from = rotation.y


## Its cone of sight drawn on the ground round its feet (a decal, so it lies over the floor and
## the slopes alike), turning with it.
func _build_cone() -> void:
	if not show_sight or _cone != null or _fan != null:
		return
	_cone = Decal.new()
	_cone.name = "SightCone"
	var reach := data.aggro_range
	_cone.size = Vector3(reach * 2.0, 3.0, reach * 2.0)
	_cone.texture_albedo = cone_texture()
	_cone.texture_emission = _cone.texture_albedo
	_cone.emission_energy = 0.2
	_cone.modulate = CONE_CALM
	_cone.albedo_mix = 1.0
	## On the ground and not up the sides of things: walls and bodies are left almost clean.
	_cone.normal_fade = 0.6
	_cone.upper_fade = 0.2
	_cone.lower_fade = 0.3
	add_child(_cone)


## Down in a dungeon: the cone as a fan over the floor instead of a decal, which would show
## through the walls into the next room.
func _use_fan() -> void:
	if _fan != null:
		return
	if _cone != null:
		## Out of the tree at once, so its name is free for the fan.
		remove_child(_cone)
		_cone.queue_free()
		_cone = null
	if not show_sight:
		return
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_fog = true
	material.albedo_color = CONE_ALERT if _alert_shown else CONE_CALM
	_fan = MeshInstance3D.new()
	_fan.name = "SightCone"
	_fan.mesh = ImmediateMesh.new()
	_fan.material_override = material
	_fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fan)


## How many rays the fan is cut by, and how high over the floor it lies.
const FAN_RAYS := 16
const FAN_LIFT := 0.06


func _process(delta: float) -> void:
	if _fan == null or not visible or is_dead:
		return
	_fan_timer -= delta
	if _fan_timer > 0.0:
		return
	_fan_timer = SIGHT_EVERY
	_trace_fan()


## Redraws the fan: each of FAN_RAYS rays out across its cone as far as its sight reaches, or
## to the first wall or door, in its own space (it turns with it between redraws).
func _trace_fan() -> void:
	var mesh := _fan.mesh as ImmediateMesh
	mesh.clear_surfaces()
	var space := get_world_3d().direct_space_state
	var eye := global_position + Vector3.UP * 0.6
	var reach := data.aggro_range
	var ends: Array[Vector3] = []
	for index in FAN_RAYS + 1:
		var turn := (float(index) / FAN_RAYS - 0.5) * SIGHT_ANGLE
		var way := Vector3(sin(turn), 0.0, cos(turn))
		var far := reach
		if space != null:
			var query := PhysicsRayQueryParameters3D.create(eye, eye + global_basis * way * reach)
			query.collision_mask = LAYER_WORLD
			query.exclude = [get_rid()]
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				far = eye.distance_to(hit["position"])
		ends.append(way * far)
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var lift := Vector3.UP * FAN_LIFT
	for index in FAN_RAYS:
		for corner: Vector3 in [Vector3.ZERO, ends[index], ends[index + 1]]:
			var out := corner.length() / reach
			mesh.surface_set_color(Color(1, 1, 1, lerpf(0.25, 0.75, out)))
			mesh.surface_add_vertex(corner + lift)
	mesh.surface_end()


## A cone of SIGHT_ANGLE from the middle of a square picture, pointing down it (+z, the way a
## monster faces), brightest at its rim and fading out to its far edge.
static func cone_texture() -> ImageTexture:
	if _cone_texture != null:
		return _cone_texture
	var size := 128
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var half := size * 0.5
	for y in size:
		for x in size:
			var point := Vector2(x + 0.5 - half, y + 0.5 - half) / half
			var reach := point.length()
			var off := absf(Vector2(0, 1).angle_to(point)) if reach > 0.0 else 0.0
			var edge := smoothstep(SIGHT_ANGLE * 0.5, SIGHT_ANGLE * 0.5 - 0.08, off)
			var far := smoothstep(1.0, 0.9, reach)
			var rim := maxf(smoothstep(SIGHT_ANGLE * 0.5 - 0.16, SIGHT_ANGLE * 0.5 - 0.04, off),
					smoothstep(0.82, 0.95, reach))
			var alpha := edge * far * lerpf(0.18 + reach * 0.22, 0.9, rim)
			image.set_pixel(x, y, Color(1, 1, 1, alpha))
	_cone_texture = ImageTexture.create_from_image(image)
	return _cone_texture


func _begin_attack() -> void:
	_attack_timer = data.attack_cooldown
	_enter(State.WIND_UP)
	_state_timer = data.wind_up + 0.25
	var aim := Vector3.ZERO
	if _target != null:
		aim = _target.global_position - global_position
		aim.y = 0.0
		aim = aim.normalized()
		_face(aim, 1.0)
	if NetworkManager.is_networked():
		_show_attack.rpc()
	visual.play_action(data.attack_anim, 1.2)
	AbilityRunner.execute(self, _attack, global_position, aim)


@rpc("authority", "call_remote", "reliable")
func _show_attack() -> void:
	if visual != null:
		visual.play_action(data.attack_anim, 1.2)


## Host only: stops this monster acting for `seconds`. A swing it was winding up is lost.
func stun(seconds: float) -> void:
	if is_dead or not NetworkManager.is_host() or seconds <= 0.0:
		return
	_stun_left = maxf(_stun_left, seconds)
	if state == State.WIND_UP:
		_enter(State.CHASE)
	if NetworkManager.is_networked():
		_net_show_stun.rpc(seconds)
	else:
		_net_show_stun(seconds)


func is_stunned() -> bool:
	return _stun_left > 0.0


## A ring of yellow over its head on every peer, for as long as it lasts.
@rpc("authority", "call_local", "reliable")
func _net_show_stun(seconds: float) -> void:
	if visual != null:
		visual.play_action(data.hit_anim, 1.5)
	show_stun_ring(seconds)


func _enter(next: State) -> void:
	if next != state:
		_nearest = INF
		_stuck = 0.0
	state = next


func _face(direction: Vector3, delta: float) -> void:
	if direction.length_squared() < 0.001:
		return
	var wanted := atan2(direction.x, direction.z)
	rotation.y = lerp_angle(rotation.y, wanted, minf(1.0, TURN_SPEED * delta))


func _slow_to_stop(delta: float) -> void:
	var damping := 3.0 if knockback_time > 0.0 else 12.0
	velocity.x = move_toward(velocity.x, 0.0, damping * delta)
	velocity.z = move_toward(velocity.z, 0.0, damping * delta)


func _update_animation() -> void:
	if visual == null or visual.is_acting():
		return
	var planar := Vector2(velocity.x, velocity.z).length()
	visual.set_loop(data.walk_anim if planar > 0.6 else data.idle_anim)


func _on_damaged(_amount: int, from: Vector3) -> void:
	if not is_dead and visual != null and state != State.WIND_UP:
		visual.play_action(data.hit_anim, 1.5)
	## Hit by something it has not seen: it goes to look where that came from.
	if not is_dead and NetworkManager.is_host() and state in [State.IDLE, State.PATROL, State.SEARCH]:
		_last_seen = from
		_nearest = INF
		_stuck = 0.0
		if not alerted:
			_set_alert(true)
		_unseen = 0.0
		_enter(State.SEARCH)


func _on_died() -> void:
	_enter(State.DEAD)
	if _cone != null:
		_cone.visible = false
	if _fan != null:
		_fan.visible = false
	collision_layer = 0
	collision_mask = LAYER_WORLD | LAYER_SCENERY
	if visual != null:
		visual.play_death(data.death_anim)
	if NetworkManager.is_host():
		loot_dropped.emit(self)
	## Long enough for the death animation to finish and for the loot to be noticed coming from
	## somewhere, short enough that a cleared area looks cleared.
	get_tree().create_timer(4.0).timeout.connect(queue_free)
