class_name PlayerCharacter
extends Combatant

## A playable adventurer. One of these exists per (peer, split-screen slot) pair.
##
## There are no classes. What a player can do is the gear they carry (ItemDB): the sword, shield
## and hookshot go on hotkeys, the feather is what allows jumping and the boots are what allow
## dashing. Everything but the sword and shield is dropped on death.
##
## Movement is owned by whichever machine is driving it, and only that machine reads input:
## remote copies just follow the transform the owner publishes. The exceptions are damage and
## knockback, which the host decides and the owner then obeys -- see Combatant.
##
## Magic and cooldowns are deliberately *not* host-validated. They are personal resources with
## no effect on anyone else's world, and paying a round trip to spend them would make casting
## feel spongy for the sake of policing friends.

signal magic_changed(current: float, maximum: float)
signal ability_used(index: int, ability: AbilityData)
signal respawned
## Something about what this player holds or has on their hotkeys changed.
signal gear_changed
signal inventory_toggled(open: bool)
signal wheel_toggled(open: bool)
## The wheel's pointer moved to another slice.
signal wheel_changed
signal shop_toggled(open: bool)
## The party's purse was paid out of or into by this player's trading (the HUD shows it).
signal purse_changed
## Walked over a gem worth `amount` (the gold it added is the party's, see add_gold).
signal gem_collected(amount: int)
## A message for this player's own pane (the box along the bottom): its lines, and how long it
## stays up. Local players only.
signal announced(lines: PackedStringArray, seconds: float)
## A saved world has put this hero's camera back as it was (PlayerCamera picks it up).
signal view_restored(view: Vector3)

## Falling costs a heart's worth of points. Enough to make ledges frightening, not enough to
## make a knockback into a pit a run-ender.
## One heart.
const FALL_DAMAGE := 2

const AIR_CONTROL := 0.45
const GROUND_ACCEL := 60.0
const AIR_ACCEL := 22.0
const FRICTION := 14.0
## Grace period for jumping after walking off an edge, without which every platform gap feels
## like it ate the input.
const COYOTE_TIME := 0.12
const JUMP_BUFFER := 0.14
## Seconds without spending magic before the meter starts refilling.
const MAGIC_REGEN_DELAY := 3.0
const MAGIC_REGEN_RATE := 22.0

## How far round a raised shield covers, how much of a blocked hit's shove gets through and how
## fast its bearer walks are the shield's own (ItemDB.SHIELDS): the first stops anything within
## 60 degrees of straight ahead, lets a third of the shove through, and slows to about a third.
## How close something has to be to be hurt by striking a spiked shield.
const SPIKE_REACH := 4.5
## The boots' dash: held, not tapped. Pressing it winds up from wherever you are to a sprint
## nearly twice walking pace, and you keep running as long as it is held -- steering with the
## stick, but turning wide, the way a sprinter does, rather than on the spot.
const DASH_SPEED := 13.0
## Metres per second gained each second while winding up: walking pace to full tilt in a third
## of a second or so.
const DASH_ACCEL := 22.0
## How fast a dash turns towards the stick, in radians a second.
const DASH_TURN := 3.2
## A short pause after one dash ends before the next can start, so tapping it is not a way to
## skip the wind-up.
const DASH_COOLDOWN := 0.25
## The running clip, played faster for a sprint.
const DASH_ANIM := "move/Running_B"
const DASH_ANIM_SPEED := 1.5
const HOOK_COOLDOWN := 0.8
const HOOK_HEIGHT := 0.5
## The lantern drops its fire a stride ahead, and takes a moment before it can drop another.
const LANTERN_REACH := 1.8
## About the footprint of the single flame it drops: only what stands in that flame burns.
const LANTERN_RADIUS := 0.6
const LANTERN_COOLDOWN := 2.5
const LANTERN_ANIM := "general/Use_Item"
## How long a player set alight by a friend's lantern runs about, how often the panic changes
## its mind about which way to run, and how much faster than a walk it is.
const ALIGHT_TIME := 3.0
## How big the flames on a burning hero are drawn (Vfx.flame).
const FLAME_SIZE := 1.0
const PANIC_TURN_INTERVAL := 0.35
const PANIC_SPEED := 1.35
## The power glove: how close a rock's side has to be, how a carried rock rides, and how it flies.
const LIFT_REACH := 2.6
const CARRY_HEIGHT := 2.0
const CARRY_SCALE := 0.65
const CARRY_SPEED := 0.7
const GLOVE_COOLDOWN := 0.45
## How far in front a bomb is set down by someone standing still, and the pause after one goes
## before the next can (only one is ever out at a time anyway).
const BOMB_SET_DOWN := 0.9
const BOMB_COOLDOWN := 0.5
const THROW_SPEED := 18.0
const THROW_LIFT := 5.0
const LIFT_ANIM := "general/PickUp"
## A caught monster cannot act for this long after the hookshot bites.
## Holding the attack button: the charge starts showing after CHARGE_SHOW (so a tap never
## flickers it) and is full at CHARGE_TIME. A hero walks at CHARGE_SPEED of their pace while it
## builds, which is the tell an opponent reads.
const CHARGE_SHOW := 0.2
const CHARGE_TIME := 0.85
const CHARGE_SPEED := 0.55
## On a raft: the river carries the raft downstream at this speed, and steering on it is a little
## slower than walking.
const RAFT_CURRENT := 2.5
const RAFT_SPEED := 0.85
## Being swept away by the river without a raft costs this.
const SWEPT_DAMAGE := 1
## How often the last safe footing is looked for, in seconds.
const SAFE_SAMPLE_EVERY := 0.1
## Swimming with flippers: how far under the surface a body floats (level with the shallows, so
## it swims straight out onto them), how fast it swims, and a dive -- how fast it goes down and
## for how long before it floats back up.
const SWIM_DEPTH := 0.45
const SWIM_SPEED := 0.7
const DIVE_SPEED := 4.5
const DIVE_TIME := 1.4
const DOOR_GUARD := 1.0
const WHEEL_POINT := 0.5
## How long the stick must rest in its dead zone before the wheel takes what it pointed at.
const WHEEL_RELEASE := 0.1
const HOOK_STUN := 0.3
## The bug net's swing.
const NET_REACH := 3.6
const NET_COOLDOWN := 0.55
## The fan: everything within this far and this far off straight ahead is blown back.
const FAN_RANGE := 8.0
const FAN_HALF_ANGLE := 0.7
const FAN_FORCE := 21.0
const FAN_LIFT := 0.4
const FAN_COOLDOWN := 1.4
const BLOCK_ANIM := "melee/Melee_Blocking"
## A bow held drawn: what an archer shows while charging and while spinning through a volley.
const BOW_AIM_ANIM := "ranged/Ranged_Bow_Aiming_Idle"
const BOW_RELEASE_ANIM := "ranged/Ranged_Bow_Release"
## How long after a charged attack goes off the hero keeps out what they drew for it.
const DRAWN_TIME := 0.55
## Left standing about, a hero starts exercising: push-ups or sit-ups after FIDGET_AFTER seconds
## without moving or pressing anything, swapping between the two every so often.
const FIDGET_AFTER := 8.0
const FIDGET_SWITCH := Vector2(9.0, 14.0)
const FIDGETS: Array[String] = ["", "sim/Push_Ups", "sim/Sit_Ups"]
const HOOK_ANIM := "general/Throw"

@export var pid: int = 0

var archetype: ArchetypeData
var visual: CharacterVisual
var targeting: TargetingService
var camera_yaw: float = 0.0
## Where a saved world puts this hero back next session: the last solid footing they stood on
## (never mid-air, in water or on a pit's lip). Kept by the owner and synced to the host, which
## is the one that writes the save.
var resume_position: Vector3 = Vector3.INF
## Their camera as it was: turn, tilt (degrees) and preset (PlayerCamera.Preset), or a preset of
## -1 before any camera has reported. Kept by the owner's camera and synced like resume_position.
var resume_view: Vector3 = Vector3(0.0, 0.0, -1.0)
## Holding up something just taken from a chest: seconds left. The body stands still facing its
## camera, which comes in close (PlayerCamera), until it is over.
var showcase_left: float = 0.0
## How long that lasts.
const SHOWCASE_TIME := 3.4

var magic: float = 100.0
var max_magic: float = 100.0
var gold_collected: int = 0

## Items held, in the order they were picked up.
var gear: Array[StringName] = []
## Which item is on each hotkey; &"" for an empty one.
var hotkeys: Array[StringName] = [&"", &"", &""]
## Shield raised. Published to the other peers with position, because the host is the one that
## has to know about it when a hit lands.
var blocking: bool = false
## How far a charged attack has built up, 0 to 1 -- full means letting go unleashes it. Read on
## every peer (it is synced) to draw the glow at the player's feet.
var charge_level: float = 0.0
## Seconds the attack button has been held since the attack it started with; below zero when
## not charging.
var _charge_time: float = -1.0
## Set each frame the weapon branch runs, so a frame that never reached it (stunned, a panel
## open, carrying a rock) drops the charge.
var _charge_seen: bool = false
## When (in engine seconds) the volley spin under way ends; the bow stays drawn until then.
var _volley_until: float = 0.0
var _charge_aura: MeshInstance3D
var _raft: Node3D
## The deep water under this player this frame, from Chunk.water_under: the river, or the
## lake's or sea's deep water ("still"). Empty elsewhere.
var _river: Dictionary = {}

## Which exercise this player is doing while left idle (an index into FIDGETS, 0 for none).
## Chosen by the player's own machine and synced, so everyone sees the same push-ups.
var fidget: int = 0
var _still_for: float = 0.0
var _fidget_left: float = 0.0
## This player's gear panel is up. Only they stop moving; the rest of the party plays on.
var inventory_open: bool = false
## The quick-pick wheel for usable equipment, and the slice its pointer is on.
var wheel_open: bool = false
var wheel_choice: StringName = &""
## How long the stick has rested in its dead zone with the wheel up, and whether the keyboard
## opened it (it then closes when R is let go, not when a stick comes to rest).
var _wheel_rest: float = 0.0
var _wheel_by_keys: bool = false
## Talking to a keeper across their counter (Shop): which one is `shop`. Like the gear panel, it
## stops only this player.
var shop_open: bool = false
var shop: Shop
## How much of the bottom of this player's pane their ShopPanel is drawn over (0 to 1), which
## the camera keeps the shelves above.
var shop_covered: float = 0.0
## The hookshot while it is out, on every peer.
var hook: Hookshot
## The boomerang this player has in the air, if any. One at a time.
var boomerang: Boomerang
## This player's bomb while it is out, on every peer. One at a time.
var bomb: Bomb
## 0, 1 or 2 (ItemDB.MAX_ARMOR): full, half or quarter damage. Raised by the armour item on every
## peer, like a heart container, and shown by the colour of the hero's clothes.
var armor_level: int = 0
## Host: quarters of a point of damage the armour has let through but not yet taken. Health
## stays whole: half damage at level 1 means every second point lands, not half a point.
var _armor_owed: int = 0
## Which sword and which shield the hero carries (ItemDB.SWORDS, ItemDB.SHIELDS), from 0 for
## the ones they started with. Raised by the upgrades on every machine, so everyone sees the
## same blade in the same hand.
## How many upgrades the hero's weapon and their other hand have had (ItemDB.ARMS).
var weapon_level: int = 0
var off_hand_level: int = 0
## Whether the arms shown are the ones for a charged attack (an open book, a drawn crossbow),
## and until when one that has been let go keeps them out.
var _arms_drawn: bool = false
var _drawn_until: float = 0.0
## The Barbarian's mug, on every peer: seconds left of the rush a drink gives, and seconds until
## the mug is full again. The host reads the first to decide what a hit does.
var _mug_left: float = 0.0
var _mug_cooldown: float = 0.0
var _mug_froth: CPUParticles3D
## Seconds left of being stunned (by a boomerang). Kept on every peer: the owner stops reading
## the controls, and the host refuses a swing from someone who is reeling.
var _stun_left: float = 0.0
## The rock held overhead by the power glove, on every peer; null with empty hands.
var carried: Node3D
## The stone block being walked into (PushBlock), and for how long.
var _pushing: PushBlock
## Turned into their own statue (PlayerStatue), which stands in the world in their place until
## they turn back: they cannot move or be hurt, and go wherever it is pushed. Set on every
## machine by the owner's call, and synced for anyone who joins while it is so.
var is_statue: bool = false:
	set(value):
		if is_statue != value:
			is_statue = value
			_show_as_statue()
var _push_time: float = 0.0
## Bugs caught and not yet spent. Personal, and kept through death.
var bugs: int = 0

var _input: PlayerInput
var _is_local: bool = false
var _coyote: float = 0.0
var _jump_buffer: float = 0.0
var _magic_idle: float = 0.0
var _cooldowns: Dictionary = {}
var _was_on_floor: bool = true
var _safe_position: Vector3 = Vector3.ZERO
var _safe_timer: float = 0.0
## Seconds left of a dive, on the owner.
var _dive_left: float = 0.0
## Seconds before another door can be used: no bouncing straight back through.
var _door_guard: float = 0.0
## Whether this player has stood clear of every doorway since last going through one.
var _door_clear: bool = true
var _dashing: bool = false
var _dash_speed: float = 0.0
var _dash_cooldown: float = 0.0
var _dash_direction: Vector3 = Vector3.ZERO
var _hook_cooldown: float = 0.0
var _lantern_cooldown: float = 0.0
var _glove_cooldown: float = 0.0
var _bomb_cooldown: float = 0.0
var _net_cooldown: float = 0.0
var _fan_cooldown: float = 0.0
## Seconds left on fire. Set on every peer, so everyone sees the flames.
var _alight_left: float = 0.0
var _panic_direction: Vector3 = Vector3.ZERO
var _panic_turn: float = 0.0
var _flames: Node3D


func configure(player_pid: int, data: ArchetypeData) -> void:
	pid = player_pid
	archetype = data
	faction = Faction.PLAYER
	max_health = data.max_hearts * POINTS_PER_HEART
	health = max_health
	max_magic = data.max_magic
	magic = max_magic
	knockback_resistance = data.knockback_resistance
	## Matches the capsule the body is given in GameWorld._spawn_player.
	hit_radius = 0.42
	hit_height = 1.6
	name = "Player_%d" % pid

	_is_local = PlayerRegistry.peer_of(pid) == NetworkManager.local_peer_id()
	if _is_local:
		_input = PlayerInput.new(PlayerRegistry.slot_of(pid))
	set_multiplayer_authority(PlayerRegistry.peer_of(pid))

	visual = CharacterVisual.new()
	visual.name = "Visual"
	add_child(visual)
	visual.build(data.model_path, data.weapon_paths)
	_show_arms()
	visual.set_loop(data.idle_anim)

	targeting = TargetingService.new()
	targeting.name = "Targeting"
	add_child(targeting)
	targeting.setup(self, PlayerRegistry.slot_of(pid), data.color)

	for item in data.starting_gear:
		add_item(item)

	_safe_position = global_position
	resume_position = global_position
	PlayerRegistry.register_body(pid, self)
	health_changed.emit(health, max_health)
	magic_changed.emit(magic, max_magic)
	died.connect(_on_died)
	damaged.connect(_on_damaged)
	gear_changed.connect(_update_raft_footing)


func is_local_player() -> bool:
	return _is_local


func slot() -> int:
	return PlayerRegistry.slot_of(pid)


func abilities() -> Array[AbilityData]:
	return archetype.abilities if archetype != null else [] as Array[AbilityData]


## The hero's weapon attack, as the weapon they have now makes it.
func basic_attack() -> AbilityData:
	if archetype == null:
		return null
	return AbilityDB.for_arms(archetype.basic_attack, weapon_level, off_hand_level)


func charged_attack() -> AbilityData:
	if archetype == null:
		return null
	return AbilityDB.for_arms(archetype.charged_attack, weapon_level, off_hand_level)


## What is in the hero's other hand now, and so how their shield blocks if it is one.
func off_hand() -> Dictionary:
	return ItemDB.off_hand_of(archetype.id if archetype != null else &"knight", off_hand_level)


func weapon() -> Dictionary:
	return ItemDB.weapon_of(archetype.id if archetype != null else &"knight", weapon_level)


func _physics_process(delta: float) -> void:
	_tick_knockback(delta)
	_tick_magic(delta)
	_tick_cooldowns(delta)
	showcase_left = maxf(showcase_left - delta, 0.0)

	if not _is_local:
		## Remote copies are moved by their owner's synchroniser; running the controller here
		## would fight it. They still need gravity-free move_and_slide to resolve collisions.
		_update_animation()
		return

	if is_dead:
		velocity.x = move_toward(velocity.x, 0.0, FRICTION * delta)
		velocity.z = move_toward(velocity.z, 0.0, FRICTION * delta)
		velocity.y -= gravity() * delta
		clamp_speed()
		move_and_slide()
		return

	if is_statue:
		_stand_as_statue()
		return
	if _input != null and _input.statue_pressed():
		toggle_statue()

	_charge_seen = false
	if showcase_left > 0.0:
		blocking = false
	else:
		_read_actions()
	if not _charge_seen:
		cancel_charge()
	_move(delta)
	fidget_step(delta, _busy())
	_check_fall(delta)
	_update_animation()


func _read_actions() -> void:
	if _input == null:
		return
	_walk_through_doors()
	if is_alight():
		## On fire: no gear, no panel, no plan.
		blocking = false
		set_inventory_open(false)
		set_shop_open(false)
		set_wheel_open(false)
		return
	if is_stunned():
		## Seeing stars: no gear, no shield, no steering.
		blocking = false
		return
	if shop_open:
		## The shop panel reads the buttons to buy with; the two that opened it close it, and so
		## does being knocked away from the counter.
		blocking = false
		if _input.interact_pressed() or _input.inventory_pressed() or _input.dash_pressed() \
				or not is_instance_valid(shop) \
				or shop.talk_position().distance_to(global_position) > Shop.TALK_REACH + 2.0:
			set_shop_open(false)
		return
	if not inventory_open and _steer_wheel():
		## The right stick is pointing at a slice. The left stick still walks.
		blocking = false
		return
	if _input.inventory_pressed():
		set_inventory_open(not inventory_open)
	if inventory_open:
		## The gear panel reads the same buttons to assign items, so they do nothing else.
		blocking = false
		return
	if _input.target_next_pressed():
		targeting.cycle(1)
	if _input.target_prev_pressed():
		targeting.cycle(-1)
	if _input.interact_pressed():
		_interact()

	if carried != null:
		## Both hands are full of rock. Either attack button throws it; nothing else works.
		blocking = false
		if _input.item_pressed(ItemDB.SLOT_SWORD) or _input.item_pressed(ItemDB.SLOT_USABLE):
			throw_rock()
		return

	var shield_held := false
	for slot in ItemDB.HOTKEY_COUNT:
		var item := hotkeys[slot]
		if item == &"" or not has_item(item):
			continue
		match item:
			ItemDB.SWORD, ItemDB.AXE, ItemDB.DAGGER, ItemDB.STAFF, ItemDB.BOW:
				_charge_seen = true
				if _input.item_pressed(slot):
					use_ability(-1)
					_charge_time = 0.0
				elif _charge_time >= 0.0:
					charge_step(get_physics_process_delta_time(), _input.item_held(slot))
			ItemDB.SHIELD:
				shield_held = shield_held or _input.item_held(slot)
			ItemDB.MUG:
				if _input.item_pressed(slot):
					drink()
			ItemDB.HOOKSHOT:
				if _input.item_pressed(slot):
					fire_hookshot()
			ItemDB.BOOMERANG:
				if _input.item_pressed(slot):
					throw_boomerang()
			ItemDB.LANTERN:
				if _input.item_pressed(slot):
					use_lantern()
			ItemDB.GLOVE:
				if _input.item_pressed(slot):
					lift_rock()
			ItemDB.NET:
				if _input.item_pressed(slot):
					swing_net()
			ItemDB.FAN:
				if _input.item_pressed(slot):
					use_fan()
			ItemDB.BOMB:
				if _input.item_pressed(slot):
					use_bomb()
	blocking = shield_held and is_on_floor() and hook == null and knockback_time <= 0.0 \
			and not visual.is_acting()
	if _input.dash_pressed():
		dash()
	elif _dashing and not _input.dash_held():
		stop_dash()


func _move(delta: float) -> void:
	## On the end of a latched hookshot the line decides where the body goes, not the stick.
	if hook != null and hook.is_reeling_owner():
		_move_on_hook()
		return

	var wish := Vector2.ZERO
	if _input != null and knockback_time <= 0.0 and not visual.is_acting() \
			and not (inventory_open or shop_open) and hook == null and not is_stunned() \
			and showcase_left <= 0.0:
		wish = _input.move_vector()
	## Movement is camera-relative, and each split-screen player has their own camera, so the
	## yaw comes from that player's pane rather than from a single world camera.
	var basis := Basis(Vector3.UP, camera_yaw)
	var direction := (basis * Vector3(wish.x, 0.0, -wish.y))
	if direction.length_squared() > 1.0:
		direction = direction.normalized()
	if is_alight() and knockback_time <= 0.0:
		## The stick is ignored. The body picks a direction, runs, and picks another.
		_panic_turn -= delta
		if _panic_turn <= 0.0:
			_panic_turn = PANIC_TURN_INTERVAL
			var heading := randf() * TAU
			_panic_direction = Vector3(cos(heading), 0.0, sin(heading))
		direction = _panic_direction

	var on_floor := is_on_floor()
	var swimming := is_swimming()
	if swimming and _dashing:
		stop_dash()
	## Flippers: jump dives, from the surface. Nothing else jumps in the water.
	if swimming and _dive_left <= 0.0 and _input != null and _input.jump_pressed() \
			and not menu_open() and global_position.y > float(_river["surface"]) - SWIM_DEPTH - 0.4:
		_dive_left = DIVE_TIME
		velocity.y = -DIVE_SPEED
		GameSfx.play_at(&"splash", global_position)
	_dive_left = maxf(0.0, _dive_left - delta)
	_coyote = COYOTE_TIME if on_floor else maxf(0.0, _coyote - delta)
	## No feather, no jump. Ramps are how everyone else gets up a cliff.
	## (Or off a raft: where the river is cut deep its banks are a metre up.)
	if _input != null and _input.jump_pressed() and (has_item(ItemDB.FEATHER) or is_rafting()) \
			and not menu_open():
		_jump_buffer = JUMP_BUFFER
	else:
		_jump_buffer = maxf(0.0, _jump_buffer - delta)

	if _jump_buffer > 0.0 and _coyote > 0.0:
		velocity.y = archetype.jump_velocity
		GameSfx.play(&"jump")
		_jump_buffer = 0.0
		_coyote = 0.0
	elif not on_floor and velocity.y > 0.0 and _input != null and not _input.jump_held():
		## Variable jump height: releasing early cuts the arc, which is what makes the
		## platforming feel deliberate rather than floaty.
		velocity.y -= gravity() * 1.4 * delta

	var target_speed := archetype.move_speed \
			* (float(off_hand().get("speed", 1.0)) if blocking else 1.0) \
			* (CHARGE_SPEED if charge_level > 0.0 else 1.0) * (RAFT_SPEED if is_rafting() else 1.0)
	if carried != null:
		target_speed *= CARRY_SPEED
	if is_buzzed():
		target_speed *= ItemDB.MUG_SPEED
	if is_alight():
		target_speed *= PANIC_SPEED
	if swimming:
		target_speed *= SWIM_SPEED
	var accel := GROUND_ACCEL if on_floor or swimming else AIR_ACCEL
	var control := 1.0 if on_floor or swimming else AIR_CONTROL
	if knockback_time > 0.0:
		## Being thrown means being thrown: a sliver of steering, no more, so a shove towards a
		## cliff cannot simply be walked out of.
		control = 0.15

	## On a raft the river carries you: the current is added to wherever you steer, and letting
	## go of the stick drifts you downstream rather than stopping you.
	var current := (_river["flow"] as Vector3) * RAFT_CURRENT if is_rafting() else Vector3.ZERO
	## Over a dungeon's chasm the wind carries a walker the same way, harder than they can walk
	## against it. A dash takes no notice (it sets the pace itself, below), nor do iron boots.
	if not has_item(ItemDB.IRON_BOOTS):
		current += Dungeon.wind_at(get_tree(), global_position)
	var desired := direction * target_speed + current
	velocity.x = move_toward(velocity.x, desired.x, accel * control * delta)
	velocity.z = move_toward(velocity.z, desired.z, accel * control * delta)
	if direction.length_squared() < 0.001 and on_floor and knockback_time <= 0.0:
		velocity.x = move_toward(velocity.x, current.x, FRICTION * delta)
		velocity.z = move_toward(velocity.z, current.z, FRICTION * delta)

	if _dashing and not _can_keep_dashing():
		stop_dash()
	if _dashing:
		## The stick steers, but only so fast: a dash carves round, it does not pivot. With the
		## stick at rest it keeps going the way it was.
		if direction.length_squared() > 0.01:
			var turn := _dash_direction.signed_angle_to(direction, Vector3.UP)
			_dash_direction = _dash_direction.rotated(Vector3.UP,
					clampf(turn, -DASH_TURN * delta, DASH_TURN * delta)).normalized()
		_dash_speed = move_toward(_dash_speed, DASH_SPEED * (RAFT_SPEED if is_rafting() else 1.0),
				DASH_ACCEL * delta)
		velocity.x = _dash_direction.x * _dash_speed
		velocity.z = _dash_direction.z * _dash_speed

	if swimming:
		## Afloat: drawn up to the surface, or, diving, driven down for a moment first.
		if _dive_left > 0.0:
			velocity.y = move_toward(velocity.y, -DIVE_SPEED, gravity() * delta)
		else:
			var float_at := float(_river["surface"]) - SWIM_DEPTH
			velocity.y = clampf((float_at - global_position.y) * 5.0, -4.0, 4.0)
	else:
		_dive_left = 0.0
		velocity.y -= gravity() * delta
	clamp_speed()
	_pass_under_bridges()
	move_and_slide()
	_push_blocks(direction, delta)

	## Face the target while one is selected, otherwise face the way you are going. Facing the
	## target is what makes clicking an enemy feel like committing to it.
	var current_target := targeting.target()
	var face_direction := Vector3.ZERO
	if showcase_left > 0.0:
		## Turned round to face this player's own camera, to show off what they found.
		face_direction = Basis(Vector3.UP, camera_yaw) * Vector3.BACK
	elif current_target != null:
		face_direction = current_target.global_position - global_position
	elif _dashing:
		face_direction = _dash_direction
	elif direction.length_squared() > 0.01:
		face_direction = direction
	face_direction.y = 0.0
	if face_direction.length_squared() > 0.001:
		var wanted := atan2(face_direction.x, face_direction.z)
		rotation.y = lerp_angle(rotation.y, wanted, 1.0 - exp(-14.0 * delta))

	_was_on_floor = on_floor


func _check_fall(delta: float) -> void:
	_river = Chunk.water_under(get_tree(), global_position)
	## In the river without a raft, or down in deep still water: swept away, and put back
	## where they were walking.
	if is_swept():
		if NetworkManager.is_host():
			_report_swept()
		else:
			_report_swept.rpc_id(1)
		GameSfx.play_at(&"splash", global_position)
		respawn_at(_safe_position)
		return
	## Down a pit in a dungeon room (RoomFloor): put back on the near side, a heart down.
	if Dungeon.fallen(get_tree(), global_position):
		if NetworkManager.is_host():
			_report_fell()
		else:
			_report_fell.rpc_id(1)
		respawn_at(_safe_position)
		return
	## Down at the lake portal on a dive: into the lake's dungeon.
	if is_diving() and _door_guard <= 0.0:
		var portal := DungeonEntrance.portal_near(get_tree(), global_position)
		if portal != null:
			enter_dungeon(Dungeon.by_id(get_tree(), portal.dungeon_id))
			return
	## Remember where the player last walked on solid footing -- a tile clear of any pit, river
	## or deep water all round -- so a respawn puts them back close to where they went in, but
	## not on the lip they just slid off. Taken on the move as well as standing still.
	_safe_timer += delta
	if _safe_timer >= SAFE_SAMPLE_EVERY:
		_safe_timer = 0.0
		if is_on_floor() and knockback_time <= 0.0 \
				and Chunk.is_safe_footing(get_tree(), global_position):
			_safe_position = global_position
		resume_position = _safe_position

	if global_position.y < KILL_HEIGHT:
		if NetworkManager.is_host():
			_report_fell()
		else:
			_report_fell.rpc_id(1)
		respawn_at(_safe_position)


## Whether this player is riding the water on a raft: carrying one, over the river (not a bridge),
## the lake or the sea, and up at the raft's height rather than down in the water.
func is_rafting() -> bool:
	return has_item(ItemDB.RAFT) and not _river.is_empty() and not _river["bridge"] \
			and global_position.y > float(_river["bank"]) - 0.4


var _decks_passed: Array[PhysicsBody3D] = []


## Riding a raft low in the water, the plank bridges overhead are passed under, not run into.
func _pass_under_bridges() -> void:
	if not is_rafting():
		for body in _decks_passed:
			if is_instance_valid(body):
				remove_collision_exception_with(body)
		_decks_passed.clear()
		return
	for node in get_tree().get_nodes_in_group("plank_decks"):
		var body := node as PhysicsBody3D
		if body.global_position.y > global_position.y + 0.5 and not _decks_passed.has(body) \
				and body.global_position.distance_to(global_position) < 20.0:
			add_collision_exception_with(body)
			_decks_passed.append(body)


## Flippers keep a body afloat in still deep water -- the lake and the sea, not the river, whose
## current is too strong for anyone without a raft.
func _can_swim() -> bool:
	return has_item(ItemDB.FLIPPERS) and not _river.is_empty() and _river.get("still", false) \
			and not is_rafting()


## Swimming: in still deep water with flippers on, and down at (or under) its surface.
func is_swimming() -> bool:
	return _can_swim() and global_position.y < float(_river["surface"]) + 0.2


## Under the water on a dive.
func is_diving() -> bool:
	return is_swimming() and (_dive_left > 0.0 or global_position.y < float(_river["surface"]) - 1.4)


## Whether this player has gone into the river (over it, without a raft, and down in the water)
## or sunk into deep still water without flippers.
func is_swept() -> bool:
	return not _river.is_empty() and not _river["bridge"] and not is_rafting() and not _can_swim() \
			and global_position.y < float(_river["bank"]) - 0.5


@rpc("any_peer", "call_remote", "reliable")
func _report_swept() -> void:
	if not NetworkManager.is_host() or is_dead:
		return
	take_damage(SWEPT_DAMAGE, global_position + Vector3.UP, 0.0, 0.0)


## A raft lets its carrier stand on the river: they collide with the water's surface layer.
func _update_raft_footing() -> void:
	if has_item(ItemDB.RAFT):
		collision_mask |= Combatant.LAYER_WATER
	else:
		collision_mask &= ~Combatant.LAYER_WATER


@rpc("any_peer", "call_remote", "reliable")
func _report_fell() -> void:
	if not NetworkManager.is_host() or is_dead:
		return
	## No knockback: the player is already airborne and about to be teleported, and shoving a
	## respawning body is how you get a respawn loop.
	take_damage(FALL_DAMAGE, global_position + Vector3.UP, 0.0, 0.0)


func respawn_at(position: Vector3) -> void:
	global_position = position + Vector3.UP * 1.5
	## A teleport, not a move: without this the body is drawn sliding across the map for a tick.
	reset_physics_interpolation()
	velocity = Vector3.ZERO
	knockback_time = 0.0
	respawned.emit()


# --- abilities ------------------------------------------------------------------------------

## `index` of -1 is the free weapon attack; 0+ indexes the archetype's ability list.
func use_ability(index: int) -> bool:
	if is_dead or archetype == null or visual.is_acting() or is_alight():
		return false
	var ability := basic_attack() if index < 0 else abilities()[index] \
			if index < abilities().size() else null
	if ability == null:
		return false
	if _cooldowns.get(ability.id, 0.0) > 0.0:
		return false
	if not ability.can_afford(magic):
		return false

	_spend_magic(ability.magic_cost)
	ability_used.emit(index, ability)
	_perform(ability)
	return true


## Lets loose the hero's charged attack: a spin, a flurry or a ring of magic. It cuts across
## whatever the opening swing is still doing.
func use_charged_attack() -> bool:
	if is_dead or archetype == null or archetype.charged_attack == null or is_alight() \
			or is_stunned():
		return false
	var ability := charged_attack()
	if _cooldowns.get(ability.id, 0.0) > 0.0:
		return false
	visual.stop_action()
	_perform(ability)
	return true


## Advances a held charge by `delta`, or -- once the button is let go -- unleashes it if it was
## full. Returns true on the frame a charged attack goes off.
func charge_step(delta: float, held: bool) -> bool:
	if _charge_time < 0.0:
		return false
	if held:
		_charge_time += delta
		var before := charge_level
		charge_level = clampf((_charge_time - CHARGE_SHOW) / (CHARGE_TIME - CHARGE_SHOW), 0.0, 1.0)
		if before < 1.0 and charge_level >= 1.0:
			GameSfx.play(&"charged")
		return false
	var full := charge_level >= 1.0
	cancel_charge()
	return full and use_charged_attack()


func cancel_charge() -> void:
	_charge_time = -1.0
	charge_level = 0.0


func _perform(ability: AbilityData) -> void:
	_cooldowns[ability.id] = ability.cooldown
	visual.play_action(ability.animation, ability.animation_speed, ability.action_time)
	GameSfx.play(_ability_sound(ability))
	var aim := _aim_direction(ability)
	_show_slash(ability, aim)
	if NetworkManager.is_networked():
		_request_ability.rpc_id(1, String(ability.id), global_position, aim)
		_show_ability.rpc(String(ability.id), aim)
	else:
		_request_ability(String(ability.id), global_position, aim)


func _ability_sound(ability: AbilityData) -> StringName:
	match AbilityDB.base_id(ability.id):
		&"sword_spin", &"axe_spin":
			return &"spin"
		&"knife_flurry", &"arrow_flurry":
			return &"flurry"
		&"magic_ring":
			return &"arcane"
	return &"attack"


## Aim at the selected target if there is one, otherwise at the nearest thing roughly in front,
## otherwise straight ahead. The middle case is what stops gamepad players having to fiddle
## with target cycling before every swing.
func _aim_direction(ability: AbilityData) -> Vector3:
	var chosen := targeting.target()
	if chosen == null:
		chosen = targeting.nearest_in_front(ability.range)
		if chosen != null and ability.shape == AbilityData.Shape.PROJECTILE:
			targeting.set_target(chosen)
	if chosen != null:
		## Projectiles keep the vertical component so they fly at the target rather than past
		## its ankles -- which matters for anything tall, or standing on the plateau above.
		## Melee stays flat, since the arc test flattens it anyway.
		var offset := chosen.hit_centre() - hit_centre()
		if ability.shape != AbilityData.Shape.PROJECTILE:
			offset.y = 0.0
		if offset.length_squared() > 0.001:
			return offset.normalized()
	return facing()


@rpc("authority", "call_remote", "reliable")
func _show_ability(ability_id: String, aim: Vector3) -> void:
	var ability := AbilityDB.get_ability(StringName(ability_id))
	if ability != null and visual != null:
		visual.play_action(ability.animation, ability.animation_speed, ability.action_time)
		GameSfx.play_at(_ability_sound(ability), global_position)
		_show_slash(ability, aim)


## The swing's arc trail, timed to land with the wind-up and drawn across the attack's real reach.
func _show_slash(ability: AbilityData, aim: Vector3) -> void:
	if archetype != null and archetype.charged_attack != null \
			and AbilityDB.base_id(ability.id) == archetype.charged_attack.id:
		_drawn_until = _now() + ability.wind_up + DRAWN_TIME \
				+ ability.projectile_interval * ability.projectile_count
		_update_drawn_arms()
	if ability.shape == AbilityData.Shape.PROJECTILE and ability.projectile_interval > 0.0:
		_spin_volley(ability)
		return
	if ability.shape == AbilityData.Shape.NOVA:
		## The mage's ring, bursting out as the spell goes off.
		var ring := MagicRing.new()
		GameWorld.effects_root(get_tree()).add_child(ring)
		ring.burst(self, ability.radius, ability.vfx_color, ability.wind_up)
		return
	if ability.shape != AbilityData.Shape.MELEE_ARC:
		return
	var trail := SlashTrail.new()
	GameWorld.effects_root(get_tree()).add_child(trail)
	trail.swing(self, aim, ability.range, ability.arc_degrees,
			maxf(ability.wind_up - SlashTrail.SWEEP * 0.5, 0.0))
	_mow(ability, aim)


## A melee swing cuts the long grass it passes through, when the blade lands. Every machine
## shows every swing, so every machine mows its own copy of the grass the same way.
func _mow(ability: AbilityData, aim: Vector3) -> void:
	var grass := get_tree().get_first_node_in_group(GrassField.GROUP) != null
	var leaves := get_tree().get_first_node_in_group(LeafField.GROUP) != null
	if not grass and not leaves:
		return
	await get_tree().create_timer(ability.wind_up).timeout
	if not is_instance_valid(self) or not is_inside_tree():
		return
	if grass:
		GrassField.cut_all(get_tree(), global_position, ability.range, aim, ability.arc_degrees)
	if leaves:
		## The swing throws up the leaves where the blade passes, ahead of the swinger.
		LeafField.kick_all(get_tree(), global_position + aim * ability.range * 0.5,
				ability.range * 0.6, aim, 4.5)


@rpc("any_peer", "call_local", "reliable")
func _request_ability(ability_id: String, origin: Vector3, aim: Vector3) -> void:
	if not NetworkManager.is_host() or is_dead:
		return
	var ability := AbilityDB.get_ability(StringName(ability_id))
	if ability == null:
		return
	AbilityRunner.execute(self, ability, origin, aim)


func _spend_magic(amount: float) -> void:
	if amount <= 0.0:
		return
	magic = maxf(0.0, magic - amount)
	_magic_idle = 0.0
	magic_changed.emit(magic, max_magic)


func _tick_magic(delta: float) -> void:
	if magic >= max_magic:
		return
	_magic_idle += delta
	if _magic_idle < MAGIC_REGEN_DELAY:
		return
	magic = minf(max_magic, magic + MAGIC_REGEN_RATE * delta)
	magic_changed.emit(magic, max_magic)


func _tick_cooldowns(delta: float) -> void:
	_dash_cooldown = maxf(0.0, _dash_cooldown - delta)
	_hook_cooldown = maxf(0.0, _hook_cooldown - delta)
	_lantern_cooldown = maxf(0.0, _lantern_cooldown - delta)
	_glove_cooldown = maxf(0.0, _glove_cooldown - delta)
	_net_cooldown = maxf(0.0, _net_cooldown - delta)
	_fan_cooldown = maxf(0.0, _fan_cooldown - delta)
	_bomb_cooldown = maxf(0.0, _bomb_cooldown - delta)
	_door_guard = maxf(0.0, _door_guard - delta)
	_stun_left = maxf(0.0, _stun_left - delta)
	_tick_mug(delta)
	if _alight_left > 0.0:
		_alight_left = maxf(0.0, _alight_left - delta)
		if _alight_left <= 0.0 and _flames != null:
			Vfx.set_burning(_flames, false)
	for id: StringName in _cooldowns.keys():
		var remaining: float = _cooldowns[id] - delta
		if remaining <= 0.0:
			_cooldowns.erase(id)
		else:
			_cooldowns[id] = remaining


func cooldown_fraction(ability: AbilityData) -> float:
	if ability == null or ability.cooldown <= 0.0:
		return 0.0
	return clampf(float(_cooldowns.get(ability.id, 0.0)) / ability.cooldown, 0.0, 1.0)


func add_gold(amount: int) -> void:
	gold_collected += amount
	GameState.gold += amount
	gem_collected.emit(amount)


## Opens the nearest chest in reach, or else a dungeon door. Deliberately a separate button from attack: swinging a
## sword at a chest you meant to open, or opening a chest while a skeleton closes in, are both
## worse than one extra key.
func _interact() -> void:
	var found := interaction()
	match found.get("what", ""):
		"statue":
			(found["target"] as PlayerStatue).read(self)
		"chest":
			(found["target"] as TreasureChest).try_open(self)
		"door":
			(found["target"] as DungeonDoor).try_open(self)
		"torch":
			(found["target"] as DungeonTorch).try_light(self)
		"shop":
			set_shop_open(true, found["target"] as Shop)
		_:
			## Nothing else to do here: pick up the crate in front, if there is one.
			lift_crate()


## What the interact button would do here and now: {"what", "label", "target"}, or empty for
## nothing. "what" is chest, door, torch, shop, statue, crate or, with a shop's panel up, leave. The
## label is the word for it on a button (the touch screen's shows only while there is one).
func interaction() -> Dictionary:
	if is_dead or not is_inside_tree():
		return {}
	if shop_open:
		return {"what": "leave", "label": "Leave"}
	if inventory_open or is_alight() or is_stunned():
		return {}
	var best: TreasureChest = null
	var best_distance := TreasureChest.INTERACT_RADIUS
	for node in get_tree().get_nodes_in_group("chests"):
		var chest := node as TreasureChest
		if chest == null or chest.is_open or chest.concealed:
			continue
		var distance := global_position.distance_to(chest.global_position)
		if distance < best_distance:
			best_distance = distance
			best = chest
	if best != null:
		return {"what": "chest", "label": "Open", "target": best}
	var door := DungeonDoor.reachable(get_tree(), global_position)
	if door != null:
		return {"what": "door", "label": "Open", "target": door}
	var torch := DungeonTorch.reachable(get_tree(), global_position)
	if torch != null:
		return {"what": "torch", "label": "Light", "target": torch}
	var counter := Shop.in_reach(get_tree(), global_position)
	if counter != null:
		return {"what": "shop", "label": "Shop", "target": counter}
	var plaque := PlayerStatue.readable(get_tree(), global_position, pid)
	if plaque != null:
		return {"what": "statue", "label": "Read", "target": plaque}
	if carried == null and hook == null and is_on_floor() and not Chunk.nearest_liftable(
			get_tree(), global_position, facing(), LIFT_REACH, true).is_empty():
		return {"what": "crate", "label": "Lift"}
	return {}


# --- as a statue ------------------------------------------------------------------------------

## Whether the hero can turn to stone here and now: on their feet, hands free, nothing else going
## on.
func can_become_statue() -> bool:
	return not is_dead and not is_statue and is_on_floor() and carried == null and hook == null \
			and not is_alight() and not is_stunned() and not menu_open() and not is_showcasing() \
			and not is_rafting() and not is_swimming() and not _dashing and GameWorld.of(self) != null


## Owner side: into their statue, or out of it. The owner says so to every machine, with where
## it stands and the pose it is caught in, so it is the same statue everywhere.
func toggle_statue() -> void:
	if not _is_local:
		return
	if is_statue:
		if NetworkManager.is_networked():
			_net_leave_statue.rpc()
		else:
			_net_leave_statue()
		return
	if not can_become_statue():
		return
	var at := _ground_under(global_position)
	at = at - Vector3.UP * 0.02 if at.is_finite() else global_position
	var pose := randi()
	if NetworkManager.is_networked():
		_net_become_statue.rpc(at, rotation.y, pose, save_state())
	else:
		_net_become_statue(at, rotation.y, pose, save_state())


@rpc("authority", "call_local", "reliable")
func _net_become_statue(at: Vector3, yaw: float, pose: int, state: Dictionary) -> void:
	var world := GameWorld.of(self)
	if world == null or archetype == null:
		return
	PlayerStatue.puff(get_tree(), at)
	world.raise_statue(GameWorld.live_statue_key(pid), archetype.id, state, at, yaw, pose, pid)
	is_statue = true


@rpc("authority", "call_local", "reliable")
func _net_leave_statue() -> void:
	var world := GameWorld.of(self)
	var standing := world.statue(GameWorld.live_statue_key(pid)) if world != null else null
	var at := standing.global_position if standing != null else global_position
	var yaw := standing.rotation.y if standing != null else rotation.y
	PlayerStatue.puff(get_tree(), at)
	if world != null:
		world.drop_statue(GameWorld.live_statue_key(pid))
	is_statue = false
	if _is_local:
		## Back on their feet where the statue stood, which may not be where it was raised.
		global_position = at + Vector3.UP * 0.1
		rotation.y = yaw
		velocity = Vector3.ZERO
		knockback_time = 0.0
		reset_physics_interpolation()


## On every machine: the hero is out of sight and out of the way while their statue stands in
## for them, and back when it goes.
func _show_as_statue() -> void:
	if visual != null:
		visual.visible = not is_statue
	collision_layer = 0 if is_statue else LAYER_COMBATANT
	collision_mask = 0 if is_statue else LAYER_WORLD | LAYER_COMBATANT | LAYER_SCENERY | LAYER_LEDGE
	if is_statue:
		blocking = false
		cancel_charge()
		stop_dash()
		if targeting != null:
			targeting.set_target(null)


## Owner side, each physics frame as a statue: the hero is wherever their statue is (so their
## camera follows it when it is pushed, and it is where they are saved), and only the button
## that turns them back does anything.
func _stand_as_statue() -> void:
	var world := GameWorld.of(self)
	var standing := world.statue(GameWorld.live_statue_key(pid)) if world != null else null
	velocity = Vector3.ZERO
	if standing != null:
		global_position = standing.global_position + Vector3.UP * PlayerStatue.BASE_HEIGHT
		_safe_position = standing.global_position
		resume_position = standing.global_position
	if _input != null and _input.statue_pressed():
		toggle_statue()


# --- dungeons ---------------------------------------------------------------------------------

## Owner side: walking into a face of a stone block, and on walking into it, for long enough,
## shoves it (PushBlock). `direction` is the way the stick is pushing.
func _push_blocks(direction: Vector3, delta: float) -> void:
	var block: PushBlock = null
	var way := Vector3.ZERO
	if direction.length_squared() > 0.25 and carried == null and is_on_floor() and not _dashing:
		for index in get_slide_collision_count():
			var hit := get_slide_collision(index)
			var against := hit.get_collider() as PushBlock
			var normal := -hit.get_normal()
			normal.y = 0.0
			if against != null and normal.length() > 0.5 \
					and direction.normalized().dot(normal.normalized()) > 0.75:
				block = against
				way = PushBlock.axis_of(normal)
		## Pressed flat against a block, the body no longer slides into it, so it may not be
		## among this frame's collisions at all: look straight ahead for it.
		if block == null and is_on_wall():
			var ahead := direction.normalized()
			var query := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.6,
					global_position + Vector3.UP * 0.6 + ahead * 0.8)
			query.collision_mask = Combatant.LAYER_WORLD
			query.exclude = [get_rid()]
			var hit := get_world_3d().direct_space_state.intersect_ray(query)
			var against := hit.get("collider") as PushBlock
			if against != null:
				var normal := -(hit["normal"] as Vector3)
				normal.y = 0.0
				if normal.length() > 0.5 and ahead.dot(normal.normalized()) > 0.75:
					block = against
					way = PushBlock.axis_of(normal)
	if block == null or block != _pushing:
		_push_time = 0.0
	_pushing = block
	if block == null:
		return
	_push_time += delta
	if _push_time >= PushBlock.PUSH_TIME:
		_push_time = -PushBlock.SLIDE_TIME
		block.request_push(way)


## Owner side: through the door and down into a dungeon. Each player moves their own body, which
## their synchroniser carries to everyone else; nobody else is dragged along.
func enter_dungeon(dungeon: Dungeon) -> bool:
	if dungeon == null or is_dead or _door_guard > 0.0:
		return false
	## The well is a hole: going down it is a drop. Every other way in is a door, walked through.
	var entrance := DungeonEntrance.for_dungeon(get_tree(), dungeon.dungeon_id)
	var falls := entrance != null and entrance.kind == DungeonEntrance.Kind.WELL
	_go_through_door(dungeon.entry_position(), falls)
	## Facing into the place, away from the way back out.
	if dungeon.exit_door() != null:
		var ahead := dungeon.exit_door().global_basis.z
		rotation.y = atan2(ahead.x, ahead.z)
	return true


## Owner side: every door is gone through by walking into it -- the ways into the dungeons and
## the caves, and the way back out of each. Having come through one, a player has to step clear
## of every doorway before any will take them again, so arriving beside the way back does not
## send them straight through it.
func _walk_through_doors() -> void:
	if is_dead:
		return
	var out := Dungeon.near_exit(get_tree(), global_position)
	var into: DungeonEntrance = null
	if out == null and Dungeon.containing(get_tree(), global_position) == null:
		into = DungeonEntrance.walked_into(get_tree(), global_position)
	if out == null and into == null:
		_door_clear = true
		return
	if not _door_clear or _door_guard > 0.0:
		return
	if out != null:
		leave_dungeon(out)
	else:
		enter_dungeon(Dungeon.by_id(get_tree(), into.dungeon_id))


## Owner side: back up and out, in front of the way in.
func leave_dungeon(dungeon: Dungeon) -> bool:
	if dungeon == null or is_dead or _door_guard > 0.0:
		return false
	var entrance := DungeonEntrance.for_dungeon(get_tree(), dungeon.dungeon_id)
	if entrance == null:
		return false
	_go_through_door(entrance.exit_position())
	return true


## `falls`: arrive from above and drop in, as down a hole. Otherwise the player arrives standing
## on the floor under `to`, as if they had walked through.
func _go_through_door(to: Vector3, falls: bool = false) -> void:
	_let_go_of_rock()
	if hook != null:
		hook_release()
	_dive_left = 0.0
	GameSfx.play_at(&"door", global_position)
	var ground := Vector3.INF if falls else _ground_under(to)
	if ground == Vector3.INF:
		respawn_at(to)
	else:
		## Already standing on the floor: no fall, no landing.
		to = ground
		respawn_at(to - Vector3.UP * 1.5)
	## Somewhere safe to come back to after a fall, from the very first step through.
	_safe_position = to
	_door_guard = DOOR_GUARD
	_door_clear = false


## The floor under `at`, a little above or below it, or Vector3.INF if there is none.
func _ground_under(at: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.5, at + Vector3.DOWN * 3.0)
	query.collision_mask = LAYER_WORLD
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return (hit["position"] as Vector3) + Vector3.UP * 0.02 if not hit.is_empty() else Vector3.INF


# --- reactions --------------------------------------------------------------------------------

## The charge glow at the player's feet, and the raft under them, on every peer.
func _process(_delta: float) -> void:
	_show_raft()
	_show_charge()


## The raft appears under a player riding the river -- on every peer, since everyone can see who
## is on the water.
func _show_raft() -> void:
	if not _is_local:
		_river = Chunk.water_under(get_tree(), global_position)
	var riding := is_rafting()
	if riding and _raft == null:
		_raft = RiverBuilder.raft_model()
		_raft.position.y = 0.02
		add_child(_raft)
	if _raft != null:
		_raft.visible = riding
	## A diver goes head first: the model pitches forward on the way down and rights itself as
	## it floats back up. Read from the synced velocity, so it shows the same on every peer.
	var pitch := 0.0
	if is_swimming() and (velocity.y < -1.0 or global_position.y < float(_river["surface"]) - 1.4):
		pitch = 1.1
	if visual != null:
		visual.rotation.x = lerpf(visual.rotation.x, pitch, 1.0 - exp(-10.0 * get_process_delta_time()))


## A ring in the hero's colour that grows as a charge builds and pulses once it is full.
func _show_charge() -> void:
	if charge_level <= 0.0:
		if _charge_aura != null:
			_charge_aura.visible = false
		return
	if _charge_aura == null:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.82
		ring.outer_radius = 1.0
		ring.rings = 24
		ring.ring_segments = 6
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color = archetype.color if archetype != null else Color.WHITE
		ring.material = material
		_charge_aura = MeshInstance3D.new()
		_charge_aura.name = "ChargeAura"
		_charge_aura.mesh = ring
		_charge_aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_charge_aura.position.y = 0.08
		add_child(_charge_aura)
	_charge_aura.visible = true
	var full := charge_level >= 1.0
	var pulse := 1.0 + (0.12 * sin(Time.get_ticks_msec() * 0.02) if full else 0.0)
	_charge_aura.scale = Vector3(1.0, 0.25, 1.0) * lerpf(0.45, 1.25, charge_level) * pulse
	var material := (_charge_aura.mesh as TorusMesh).material as StandardMaterial3D
	var colour := archetype.color if archetype != null else Color.WHITE
	material.albedo_color = Color(colour.lightened(0.5) if full else colour,
			lerpf(0.3, 0.95, charge_level))


func _on_damaged(amount: int, _from: Vector3) -> void:
	## A blocked hit arrives as zero damage. Flinching would lower the shield -- a flinch is an
	## action, and actions end a block -- so a block simply holds.
	if amount <= 0:
		return
	## A hit that gets through knocks the charge out of you.
	cancel_charge()
	GameSfx.play_at(&"hurt", global_position)
	if not is_dead and archetype != null and visual != null:
		visual.play_action(archetype.hit_anim, 1.4)


## Anything that should keep a player from dropping into push-ups: moving, being moved, acting,
## or touching any of the controls that do something.
func _busy() -> bool:
	if not is_on_floor() or Vector2(velocity.x, velocity.z).length() > 0.3 \
			or visual.is_acting() or blocking or menu_open() or carried != null \
			or hook != null or is_alight() or knockback_time > 0.0 or is_stunned():
		return true
	if _input == null:
		return false
	if _input.move_vector() != Vector2.ZERO or _input.jump_held() or _input.wheel_held():
		return true
	for hotkey in ItemDB.HOTKEY_COUNT:
		if _input.item_held(hotkey):
			return true
	return false


## Counts how long the player has been left alone and picks an exercise once it has been long
## enough. Anything `busy` stops it at once.
func fidget_step(delta: float, busy: bool) -> void:
	if busy:
		_still_for = 0.0
		fidget = 0
		return
	_still_for += delta
	if fidget == 0:
		if _still_for >= FIDGET_AFTER:
			fidget = randi_range(1, FIDGETS.size() - 1)
			_fidget_left = randf_range(FIDGET_SWITCH.x, FIDGET_SWITCH.y)
		return
	_fidget_left -= delta
	if _fidget_left <= 0.0:
		## The other one, for a change.
		fidget = 1 + fidget % (FIDGETS.size() - 1)
		_fidget_left = randf_range(FIDGET_SWITCH.x, FIDGET_SWITCH.y)


func _on_died() -> void:
	fidget_step(0.0, true)
	cancel_charge()
	_sober_up()
	if archetype != null and visual != null:
		visual.play_death(archetype.death_anim)
	blocking = false
	set_inventory_open(false)
	set_shop_open(false)
	set_wheel_open(false)
	_alight_left = 0.0
	if _flames != null:
		Vfx.set_burning(_flames, false)
	if hook != null:
		hook.retract()
	## Runs on every peer, so the rock comes down everywhere.
	_let_go_of_rock()
	## Everything but the sword and shield falls where the player fell. This runs on every
	## peer, so they all agree the gear is gone; only the host puts it on the ground.
	var dropped := _strip_droppable_gear()
	if NetworkManager.is_host() and not dropped.is_empty():
		_drop_on_ground(dropped)
	## Death is a setback, not an elimination: a downed player returns after a beat, because a
	## friend watching the other three play is a friend who has stopped playing.
	get_tree().create_timer(4.0).timeout.connect(_revive)


func _revive() -> void:
	if not is_dead:
		return
	is_dead = false
	health = maxi(POINTS_PER_HEART, max_health / 2)
	health_changed.emit(health, max_health)
	magic = max_magic * 0.5
	magic_changed.emit(magic, max_magic)
	visual.stop_action()
	visual.set_loop(archetype.idle_anim)
	respawn_at(_safe_position)


## The archer's charged volley: a full turn of the model, starting as the first arrow flies and
## finishing with the last, so each arrow leaves along where the bow points (AbilityRunner fires
## them on the same beat). Only the model turns; the body keeps its heading. Every peer runs
## this from _show_slash.
func _spin_volley(ability: AbilityData) -> void:
	var spin := ability.projectile_interval * ability.projectile_count
	_volley_until = _now() + ability.wind_up + spin
	var tween := create_tween()
	tween.tween_interval(ability.wind_up)
	tween.tween_property(visual, "rotation:y", TAU, spin).from(0.0)
	tween.tween_callback(func() -> void:
		visual.rotation.y = 0.0
		visual.play_action(String(weapon().get("release", BOW_RELEASE_ANIM)), 1.6))


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Whether this hero's weapon is a bow -- what decides that a charge is shown as a held draw.
func _draws_bow() -> bool:
	return archetype != null and archetype.basic_attack != null \
			and archetype.basic_attack.animation.begins_with("ranged/Ranged_Bow")


func _update_animation() -> void:
	if visual == null or archetype == null or is_dead:
		return
	_update_drawn_arms()
	if not is_on_floor():
		visual.set_loop(archetype.jump_anim)
		return
	if blocking:
		visual.set_loop(BLOCK_ANIM)
		return
	if _draws_bow() and (charge_level > 0.0 or _now() < _volley_until):
		visual.set_loop(String(weapon().get("aim", BOW_AIM_ANIM)))
		return
	## Likewise whoever draws something to aim for theirs: the Thief's hand crossbow.
	if charge_level > 0.0 and off_hand().has("aim"):
		visual.set_loop(String(off_hand()["aim"]))
		return
	var planar := Vector2(velocity.x, velocity.z).length()
	if fidget > 0 and fidget < FIDGETS.size() and planar <= 1.0:
		visual.set_loop(FIDGETS[fidget])
		return
	## A dash is drawn from speed, not from a flag, so every peer sees it the same.
	if planar > archetype.move_speed * 1.25:
		visual.set_loop(DASH_ANIM, DASH_ANIM_SPEED)
		return
	visual.set_loop(archetype.run_anim if planar > 1.0 else archetype.idle_anim)


# --- found in a chest -------------------------------------------------------------------------

## On every peer: `id` has come out of `chest` into this player's hands. They take it, and hold it
## up over their head for a moment; their own pane is told what it is.
func receive_from_chest(id: StringName, _chest: TreasureChest) -> void:
	if not add_item(id):
		return
	GameSfx.play_at(&"item", global_position)
	_let_go_of_rock()
	if hook != null:
		hook_release()
	stop_dash()
	cancel_charge()
	set_inventory_open(false)
	set_wheel_open(false)
	showcase_left = SHOWCASE_TIME
	velocity = Vector3(0.0, velocity.y, 0.0)
	if visual != null:
		visual.show_overhead(ItemDB.build_model(id), SHOWCASE_TIME, ItemDB.color(id))
	if is_local_player():
		var lines := PackedStringArray(["You found the %s!" % ItemDB.display_name(id)])
		if ItemDB.is_usable(id):
			lines.append("Equip it from your inventory.")
		announce(lines, SHOWCASE_TIME + 0.6)


## Puts `lines` up in this player's own message box for `seconds`.
func announce(lines: PackedStringArray, seconds: float) -> void:
	announced.emit(lines, seconds)


func is_showcasing() -> bool:
	return showcase_left > 0.0


# --- gear -------------------------------------------------------------------------------------

## Iron boots keep their wearer's feet: no blow, gust or shove moves them.
func apply_knockback(direction: Vector3, force: float, lift: float) -> void:
	if has_item(ItemDB.IRON_BOOTS) or is_statue:
		return
	super(direction, force, lift)


func has_item(id: StringName) -> bool:
	return gear.has(id)


## Takes an item. Returns false if the player already holds one -- nobody carries two feathers,
## which is what leaves the second one on the ground for a friend.
func add_item(id: StringName) -> bool:
	if not can_take(id):
		return false
	if id == ItemDB.ARMOR:
		set_armor_level(armor_level + 1)
		return true
	if id == ItemDB.SWORD_UP:
		set_weapon_level(weapon_level + 1)
		return true
	if id == ItemDB.SHIELD_UP:
		set_off_hand_level(off_hand_level + 1)
		return true
	if ItemDB.is_consumable(id):
		## A heart container is not carried: it makes the bar a heart longer and fills it.
		max_health += POINTS_PER_HEART
		health = max_health
		health_changed.emit(health, max_health)
		return true
	gear.append(id)
	## The weapon and the shield have their own buttons. The first usable found is equipped on the third
	## straight away, so it works without a trip through the gear panel; a second one waits
	## there until it is chosen.
	if ItemDB.is_weapon(id):
		hotkeys[ItemDB.SLOT_SWORD] = id
	elif id == ItemDB.SHIELD or (id == ItemDB.MUG and hotkeys[ItemDB.SLOT_SHIELD] == &""):
		hotkeys[ItemDB.SLOT_SHIELD] = id
	elif ItemDB.is_usable(id) and hotkeys[ItemDB.SLOT_USABLE] == &"":
		hotkeys[ItemDB.SLOT_USABLE] = id
	gear_changed.emit()
	return true


## Whether this player has any use for an item lying in front of them: gear they do not hold
## yet, or a heart container while there is still room for another heart.
func can_take(id: StringName) -> bool:
	if not ItemDB.exists(id):
		return false
	if id == ItemDB.ARMOR:
		return armor_level < ItemDB.MAX_ARMOR
	## Each hero's lines are as long as they are: the Knight has two better swords to find, the
	## rest one better weapon each.
	if id == ItemDB.SWORD_UP:
		return archetype != null and weapon_level < ItemDB.max_weapon(archetype.id)
	if id == ItemDB.SHIELD_UP:
		return archetype != null and off_hand_level < ItemDB.max_off_hand(archetype.id)
	if ItemDB.is_consumable(id):
		return max_hearts() < ItemDB.MAX_HEARTS
	return not gear.has(id)


func remove_item(id: StringName) -> void:
	if not gear.has(id):
		return
	gear.erase(id)
	for slot in hotkeys.size():
		if hotkeys[slot] == id:
			hotkeys[slot] = &""
	## Losing the equipped usable puts the other one on the button, if there is one.
	if hotkeys[ItemDB.SLOT_USABLE] == &"":
		for other in ItemDB.USABLE:
			if has_item(other):
				hotkeys[ItemDB.SLOT_USABLE] = other
				break
	gear_changed.emit()


## Makes a held piece of usable equipment the one the third button fires.
func equip(id: StringName) -> bool:
	if not has_item(id) or not ItemDB.is_usable(id):
		return false
	if hotkeys[ItemDB.SLOT_USABLE] != id:
		hotkeys[ItemDB.SLOT_USABLE] = id
		gear_changed.emit()
	return true


## The usable equipment on the third button, or &"".
func equipped() -> StringName:
	return hotkeys[ItemDB.SLOT_USABLE]


func hotkey_of(id: StringName) -> int:
	return hotkeys.find(id)


func set_inventory_open(open: bool) -> void:
	if inventory_open == open:
		return
	inventory_open = open
	inventory_toggled.emit(open)


## Opens or closes the quick-pick wheel. It opens pointing at what is equipped.
func set_wheel_open(open: bool) -> void:
	if wheel_open == open:
		return
	wheel_open = open
	_wheel_rest = 0.0
	if open:
		wheel_choice = equipped() if equipped() != &"" else ItemDB.USABLE[0]
	wheel_toggled.emit(open)


## Points the wheel at a slice by screen direction (y down), as the stick does.
func point_wheel(direction: Vector2) -> void:
	var index := GearWheel.slice_at(direction, ItemDB.USABLE.size())
	if index >= 0 and ItemDB.USABLE[index] != wheel_choice:
		wheel_choice = ItemDB.USABLE[index]
		wheel_changed.emit()


## Closes the wheel, equipping what it points at. A slice for something not found yet changes
## nothing and says so.
func commit_wheel() -> bool:
	var taken := equip(wheel_choice)
	GameSfx.play(&"item" if taken else &"deny", 0.5 if taken else 1.0)
	set_wheel_open(false)
	return taken


## The wheel, run from the player's own controls. With the wheel button held, pushing the right
## stick past half way brings it up and points it; the stick coming back to centre and resting
## there for WHEEL_RELEASE equips whatever it last pointed at -- the angle it was let go at, since
## a stick springing back keeps its direction until it is inside the dead zone. Letting go of the
## wheel button commits as well. On a keyboard, Q and E step round it and letting go of R
## equips. True while the wheel has the controls.
func _steer_wheel() -> bool:
	var held := _input.wheel_held()
	var stick := _input.wheel_vector()
	var step := _input.wheel_step()
	if not wheel_open:
		if not held:
			return false
		if stick.length() >= WHEEL_POINT:
			set_wheel_open(true)
			_wheel_by_keys = false
		elif step != 0:
			set_wheel_open(true)
			_wheel_by_keys = true
		else:
			return false
	if not held:
		commit_wheel()
		return true
	if stick.length() >= WHEEL_POINT:
		point_wheel(stick)
		_wheel_by_keys = false
	elif step != 0:
		var count := ItemDB.USABLE.size()
		wheel_choice = ItemDB.USABLE[posmod(ItemDB.USABLE.find(wheel_choice) + step, count)]
		wheel_changed.emit()
	if stick == Vector2.ZERO and not _wheel_by_keys:
		_wheel_rest += get_physics_process_delta_time()
		if _wheel_rest >= WHEEL_RELEASE:
			commit_wheel()
	else:
		_wheel_rest = 0.0
	return true


## Starts or stops talking to the keeper of `at` (which one, when starting).
func set_shop_open(open: bool, at: Shop = null) -> void:
	if open and at == null:
		at = Shop.in_reach(get_tree(), global_position)
	open = open and at != null
	if shop_open == open:
		return
	if open:
		shop = at
		shop.greet()
		velocity = Vector3(0.0, velocity.y, 0.0)
	shop_open = open
	shop_toggled.emit(open)
	if not open:
		if is_instance_valid(shop):
			shop.release(self)
		shop = null


## A panel of this player's own is up and has the buttons.
func menu_open() -> bool:
	return inventory_open or shop_open or wheel_open


## Whether an item could be used this instant -- what the HUD dims a hotkey by.
func item_ready(id: StringName) -> bool:
	match id:
		ItemDB.SWORD, ItemDB.AXE, ItemDB.DAGGER, ItemDB.STAFF, ItemDB.BOW:
			return cooldown_fraction(basic_attack()) <= 0.0
		ItemDB.HOOKSHOT:
			return hook == null and _hook_cooldown <= 0.0
		ItemDB.BOOMERANG:
			return boomerang == null
		ItemDB.BOOTS:
			return _dash_cooldown <= 0.0 and not _dashing
		ItemDB.LANTERN:
			return _lantern_cooldown <= 0.0
		ItemDB.GLOVE:
			return _glove_cooldown <= 0.0
		ItemDB.NET:
			return _net_cooldown <= 0.0
		ItemDB.FAN:
			return _fan_cooldown <= 0.0
		ItemDB.MUG:
			return _mug_cooldown <= 0.0
		ItemDB.BOMB:
			return (bomb == null or not is_instance_valid(bomb)) and _bomb_cooldown <= 0.0
	return true


func _strip_droppable_gear() -> Array[StringName]:
	var dropped: Array[StringName] = []
	for id in gear.duplicate():
		if ItemDB.is_droppable(id):
			dropped.append(id)
			remove_item(id)
	return dropped


## Host only. Lays dropped gear in a ring where the player last stood on solid ground -- not
## where the body ended up, which may be the bottom of the sea or of a pit.
func _drop_on_ground(items: Array[StringName]) -> void:
	var at := global_position
	if not is_on_floor() and at.y < _safe_position.y - 1.0:
		at = _safe_position
	var area := LootArea.at_point(get_tree(), at)
	if area == null:
		return
	for index in items.size():
		var angle := TAU * float(index) / float(items.size())
		area.drop_item(items[index], at + Vector3(cos(angle), 0.6, sin(angle)) * 1.3, pid)


# --- shield -----------------------------------------------------------------------------------

## The host decides every hit, so the block is applied here, on the host, before the hit is
## broadcast: damage from the front is cancelled outright and the shove is cut to a third.
func take_damage(amount: int, from_position: Vector3, knockback: float,
		knockback_lift: float) -> void:
	## Stone does not bleed.
	if is_statue:
		return
	if blocking and blocks_from(from_position):
		amount = 0
		knockback *= float(off_hand().get("shove", 1.0))
		if off_hand().get("spikes", false):
			_spike(from_position)
	## The drink that makes the Barbarian's blows heavier does the same for the ones they take.
	if amount > 0 and is_buzzed():
		amount += ItemDB.MUG_HURT
	amount = armored(amount)
	super.take_damage(amount, from_position, knockback, knockback_lift)


## Host: how much of `amount` gets through the armour. Each point is four quarters; level 1
## lets two through and level 2 one, and whole points are taken as the quarters add up -- so
## at level 1 every second hit costs a point, at level 2 every fourth.
func armored(amount: int) -> int:
	if amount <= 0 or is_dead:
		return amount
	_armor_owed += amount * ItemDB.ARMOR_QUARTERS[clampi(armor_level, 0, ItemDB.MAX_ARMOR)]
	var taken := _armor_owed / 4
	_armor_owed %= 4
	return taken


## Host: a blow from `from_position` has landed on a spiked shield. Whatever threw it from close
## by takes a point and is thrown back.
func _spike(from_position: Vector3) -> void:
	for node in get_tree().get_nodes_in_group("monsters"):
		var attacker := node as Combatant
		if attacker == null or attacker.is_dead:
			continue
		if attacker.global_position.distance_to(from_position) < 1.0 \
				and attacker.global_position.distance_to(global_position) < SPIKE_REACH:
			attacker.take_damage(1, global_position, 9.0, 0.3)


func set_weapon_level(level: int) -> void:
	weapon_level = clampi(level, 0, ItemDB.max_weapon(archetype.id) if archetype != null else 0)
	_show_arms()
	gear_changed.emit()


func set_off_hand_level(level: int) -> void:
	off_hand_level = clampi(level, 0, ItemDB.max_off_hand(archetype.id) if archetype != null else 0)
	## Some of what goes in the other hand is gear in its own right: the Barbarian's mug is
	## drunk from with the second button.
	var granted: StringName = off_hand().get("grants", &"")
	if granted != &"":
		if not has_item(granted):
			add_item(granted)
		## It has the second button, whatever an older save left there.
		if not archetype.starting_gear.has(hotkeys[ItemDB.SLOT_SHIELD]):
			hotkeys[ItemDB.SLOT_SHIELD] = granted
	_show_arms()
	gear_changed.emit()


## Puts what the hero's levels say in their hands, in place of what was there. It hangs off the
## same hand slots, so every clip -- swing, spin, block -- carries it as it did the old.
func _show_arms() -> void:
	if visual == null or archetype == null:
		return
	var held := ItemDB.held(archetype.id, weapon_level, off_hand_level, _arms_drawn,
			_mug_cooldown > 0.0)
	var offsets := {}
	for bone: String in held:
		offsets[bone] = ItemDB.held_offset(archetype.id, bone)
	visual.set_arms(held, offsets)
	var parts := ItemDB.parts(archetype.id, off_hand_level)
	for part: String in parts:
		visual.set_part_shown(part, parts[part])


## A charged attack is held and let go with other things in hand for some: the Mage's book
## falls open, the Thief draws the crossbow. Each machine sees the charge build only for its
## own heroes, but all of them see the attack go off (_show_slash).
func _update_drawn_arms() -> void:
	var drawn := charge_level > 0.0 or _now() < _drawn_until
	if drawn != _arms_drawn:
		_arms_drawn = drawn
		_show_arms()


# --- mug --------------------------------------------------------------------------------------

## Whether a drink from the mug is still at work: faster, hitting harder, and hurt more.
func is_buzzed() -> bool:
	return _mug_left > 0.0


func damage_bonus() -> int:
	return ItemDB.MUG_DAMAGE if is_buzzed() else 0


## Owner side: drains the mug. Everyone is told, since everyone shows it and the host scores it.
func drink() -> bool:
	if not has_item(ItemDB.MUG) or _mug_cooldown > 0.0 or is_dead or hook != null \
			or is_alight() or knockback_time > 0.0 or visual.is_acting() or is_stunned() \
			or carried != null:
		return false
	if NetworkManager.is_networked():
		_net_drink.rpc()
	else:
		_net_drink()
	return true


@rpc("authority", "call_local", "reliable")
func _net_drink() -> void:
	_mug_left = ItemDB.MUG_TIME
	_mug_cooldown = ItemDB.MUG_REFILL
	if visual != null:
		visual.play_action(LANTERN_ANIM, 1.6)
	GameSfx.play_at(&"drink", global_position)
	_show_arms()
	_show_froth(true)
	gear_changed.emit()


func _tick_mug(delta: float) -> void:
	if _mug_left > 0.0:
		_mug_left = maxf(0.0, _mug_left - delta)
		if _mug_left <= 0.0:
			_show_froth(false)
	if _mug_cooldown > 0.0:
		_mug_cooldown = maxf(0.0, _mug_cooldown - delta)
		if _mug_cooldown <= 0.0:
			## Full again.
			_show_arms()


## A drink wears off with whoever drank it.
func _sober_up() -> void:
	_mug_left = 0.0
	_show_froth(false)


## Froth rising off a hero who has had a drink, so everyone can see who is hitting harder.
func _show_froth(on: bool) -> void:
	if _mug_froth == null:
		if not on:
			return
		_mug_froth = CPUParticles3D.new()
		_mug_froth.name = "Froth"
		var bubble := SphereMesh.new()
		bubble.radius = 0.06
		bubble.height = 0.12
		bubble.radial_segments = 6
		bubble.rings = 3
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(1.0, 0.86, 0.5)
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bubble.material = material
		_mug_froth.mesh = bubble
		_mug_froth.amount = 10
		_mug_froth.lifetime = 0.9
		_mug_froth.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		_mug_froth.emission_sphere_radius = 0.35
		_mug_froth.direction = Vector3.UP
		_mug_froth.spread = 20.0
		_mug_froth.gravity = Vector3.ZERO
		_mug_froth.initial_velocity_min = 0.6
		_mug_froth.initial_velocity_max = 1.1
		_mug_froth.scale_amount_min = 0.5
		_mug_froth.scale_amount_max = 1.0
		_mug_froth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_mug_froth.position = Vector3(0.0, 1.5, 0.0)
		add_child(_mug_froth)
	_mug_froth.emitting = on


func set_armor_level(level: int) -> void:
	armor_level = clampi(level, 0, ItemDB.MAX_ARMOR)
	_armor_owed = 0
	if visual != null:
		visual.set_armor_tint(armor_level)
	gear_changed.emit()


## What a saved world keeps of this hero (WorldSave.characters): what they carry and what they
## have grown into. Plain values only -- strings, ints, arrays -- so it writes as text and
## crosses the network as is.
func save_state() -> Dictionary:
	var held: Array = []
	for id in gear:
		held.append(String(id))
	var keys: Array = []
	for id in hotkeys:
		keys.append(String(id))
	return {
		"gear": held, "hotkeys": keys, "max_health": max_health, "armor_level": armor_level,
		"sword_level": weapon_level, "shield_level": off_hand_level,
		"bugs": bugs, "gold_collected": gold_collected,
		"position": resume_position, "view": resume_view,
	}


## Puts a saved hero back, over the fresh one `configure` made. Sets the fields directly rather
## than through add_item, which would grant a heart container's heart or an armour level a
## second time. Health is full, as after any respawn. Unknown items (cut from the game since
## the save) are skipped.
func restore_state(state: Dictionary) -> void:
	var held: Array[StringName] = []
	for id in state.get("gear", []):
		var item := StringName(str(id))
		if ItemDB.exists(item) and not held.has(item):
			held.append(item)
	## Whatever the hero always starts with stays, even if an old save predates it.
	if archetype != null:
		for item in archetype.starting_gear:
			if not held.has(item):
				held.append(item)
	gear = held
	var keys: Array[StringName] = [&"", &"", &""]
	var saved_keys: Array = state.get("hotkeys", [])
	for slot in mini(saved_keys.size(), keys.size()):
		var item := StringName(str(saved_keys[slot]))
		keys[slot] = item if held.has(item) else &""
	hotkeys = keys
	max_health = maxi(int(state.get("max_health", max_health)), max_health)
	health = max_health
	bugs = maxi(int(state.get("bugs", 0)), 0)
	gold_collected = maxi(int(state.get("gold_collected", 0)), 0)
	set_armor_level(int(state.get("armor_level", 0)))
	## Saved under the names from when only the Knight had any.
	set_weapon_level(int(state.get("sword_level", 0)))
	set_off_hand_level(int(state.get("shield_level", 0)))
	health_changed.emit(health, max_health)
	gear_changed.emit()
	_restore_place(state)


## Puts a saved hero back where they last stood, with their camera as it was. Skipped for a save
## from before positions were kept, or a spot no longer on the map or in a dungeon -- they start
## in town as a new hero does.
func _restore_place(state: Dictionary) -> void:
	var at: Variant = state.get("position", null)
	if at is Vector3 and is_inside_tree() and is_resumable(get_tree(), at):
		global_position = (at as Vector3) + Vector3.UP * 0.5
		reset_physics_interpolation()
		velocity = Vector3.ZERO
		knockback_time = 0.0
		_safe_position = at
		resume_position = at
	var view: Variant = state.get("view", null)
	if view is Vector3 and (view as Vector3).z >= 0.0:
		resume_view = view
		camera_yaw = (view as Vector3).x
		view_restored.emit(view)


## Whether a saved spot can be returned to: on the map or in a dungeon, and above the kill floor.
static func is_resumable(tree: SceneTree, at: Vector3) -> bool:
	if not at.is_finite() or at.y < KILL_HEIGHT + 1.0:
		return false
	return Chunk.containing(tree, at) != null or Dungeon.containing(tree, at) != null


## Whether something at `from_position` is inside the arc the shield covers.
func blocks_from(from_position: Vector3) -> bool:
	var toward := from_position - global_position
	toward.y = 0.0
	if toward.length_squared() < 0.01:
		return false
	return facing().dot(toward.normalized()) >= float(off_hand().get("arc_dot", 2.0))


# --- boots ------------------------------------------------------------------------------------

## Starts a dash, which runs until stop_dash() -- the button let go, or something that ends
## it (see _can_keep_dashing). It winds up from the current speed, not from a standstill or
## straight to full: the acceleration is the point.
func dash() -> bool:
	if not has_item(ItemDB.BOOTS) or _dashing or _dash_cooldown > 0.0 or not _can_keep_dashing():
		return false
	## Where the stick is pointing, or straight ahead with the stick at rest.
	var direction := facing()
	if _input != null:
		var wish := _input.move_vector()
		if wish.length_squared() > 0.04:
			direction = Basis(Vector3.UP, camera_yaw) * Vector3(wish.x, 0.0, -wish.y)
	direction.y = 0.0
	_dash_direction = direction.normalized()
	_dash_speed = maxf(Vector2(velocity.x, velocity.z).length(), archetype.move_speed * 0.5)
	_dashing = true
	return true


func stop_dash() -> void:
	if not _dashing:
		return
	_dashing = false
	_dash_cooldown = DASH_COOLDOWN


func is_dashing() -> bool:
	return _dashing


## What ends a dash however long the button is held: being hit, grabbed by a hookshot, set
## alight, picking something up, opening a menu, swinging, or dying.
func _can_keep_dashing() -> bool:
	return not is_dead and hook == null and not is_alight() and knockback_time <= 0.0 \
			and not menu_open() and carried == null and not blocking and not visual.is_acting()


# --- lantern ----------------------------------------------------------------------------------

## Drops a patch of fire on the ground a stride ahead. It burns monsters and anything flammable
## standing in it -- trees, grass, fences, crates -- and leaves the party alone.
func use_lantern() -> bool:
	if not has_item(ItemDB.LANTERN) or _lantern_cooldown > 0.0 or is_dead or hook != null \
			or is_alight() \
			or knockback_time > 0.0 or visual.is_acting():
		return false
	var ahead := global_position + facing() * LANTERN_REACH
	## Onto the ground, wherever that is: down a step, up a ramp. Nothing to light over a pit.
	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(
			ahead + Vector3.UP * 1.5, ahead + Vector3.DOWN * 3.0)
	query.collision_mask = LAYER_WORLD
	var ground := space.intersect_ray(query)
	if ground.is_empty():
		return false
	_lantern_cooldown = LANTERN_COOLDOWN
	if NetworkManager.is_networked():
		_net_drop_fire.rpc(ground["position"])
	else:
		_net_drop_fire(ground["position"])
	return true


## Like the dragon's fire, a patch is lit on every peer and only the host's copy burns anything.
@rpc("authority", "call_local", "reliable")
func _net_drop_fire(at: Vector3) -> void:
	var patch := FirePatch.new()
	GameWorld.effects_root(get_tree()).add_child(patch)
	patch.ignite(at, LANTERN_RADIUS, Faction.MONSTER, true, pid)
	GameSfx.play_at(&"lantern", at)
	if visual != null:
		visual.play_action(LANTERN_ANIM, 1.8)


# --- on fire ----------------------------------------------------------------------------------

func is_alight() -> bool:
	return _alight_left > 0.0


## Host only: sets this player on fire. It costs no health -- it is a friend's lantern, not the
## dragon -- but for a few seconds the player runs about with no say in where.
func set_alight(seconds: float) -> void:
	if is_dead or not NetworkManager.is_host():
		return
	if NetworkManager.is_networked():
		_net_set_alight.rpc(seconds)
	else:
		_net_set_alight(seconds)


@rpc("any_peer", "call_local", "reliable")
func _net_set_alight(seconds: float) -> void:
	if is_dead or not _sent_by_host():
		return
	_alight_left = seconds
	_panic_turn = 0.0
	if hook != null and _is_local:
		hook_release()
	_let_go_of_rock()
	if _flames == null:
		_flames = _build_flames()
	if not _flames.visible:
		Vfx.set_burning(_flames, true)


## Flames licking up round the body (Vfx.flame), so everyone can see who is on fire.
func _build_flames() -> Node3D:
	var flames := Vfx.flame(FLAME_SIZE)
	flames.name = "Flames"
	flames.position.y = 0.7
	add_child(flames)
	return flames


# --- power glove ------------------------------------------------------------------------------

## Picks up the rock in front of the player. The host has the say, so two gloves reaching for
## the same rock cannot both come away holding it.
func lift_rock() -> bool:
	if not has_item(ItemDB.GLOVE) or carried != null or _glove_cooldown > 0.0 or is_dead \
			or hook != null or is_alight() or knockback_time > 0.0 or visual.is_acting() \
			or not is_on_floor():
		return false
	var found := Chunk.nearest_liftable(get_tree(), global_position, facing(), LIFT_REACH)
	if found.is_empty():
		return false
	_glove_cooldown = GLOVE_COOLDOWN
	var chunk_path := (found["chunk"] as LootArea).get_path()
	if NetworkManager.is_networked():
		_request_lift.rpc_id(1, chunk_path, found["index"])
	else:
		_request_lift(chunk_path, found["index"])
	return true


## Picks up the crate in front of the player -- anyone can, glove or not.
func lift_crate() -> bool:
	if carried != null or _glove_cooldown > 0.0 or is_dead or hook != null or is_alight() \
			or knockback_time > 0.0 or visual.is_acting() or not is_on_floor():
		return false
	var found := Chunk.nearest_liftable(get_tree(), global_position, facing(), LIFT_REACH, true)
	if found.is_empty():
		return false
	_glove_cooldown = GLOVE_COOLDOWN
	var chunk_path := (found["chunk"] as LootArea).get_path()
	if NetworkManager.is_networked():
		_request_lift.rpc_id(1, chunk_path, found["index"])
	else:
		_request_lift(chunk_path, found["index"])
	return true


@rpc("any_peer", "call_local", "reliable")
func _request_lift(chunk_path: NodePath, index: int) -> void:
	if not NetworkManager.is_host() or is_dead or carried != null:
		return
	var chunk := get_node_or_null(chunk_path) as LootArea
	if chunk == null or not chunk.can_lift(index) \
			or not (chunk.is_crate(index) or has_item(ItemDB.GLOVE)):
		return
	if NetworkManager.is_networked():
		_net_lift.rpc(chunk_path, index)
	else:
		_net_lift(chunk_path, index)


@rpc("any_peer", "call_local", "reliable")
func _net_lift(chunk_path: NodePath, index: int) -> void:
	if not _sent_by_host():
		return
	var chunk := get_node_or_null(chunk_path) as LootArea
	var rock := chunk.lift_prop(index) if chunk != null else null
	if rock == null:
		return
	_let_go_of_rock()
	carried = rock
	add_child(rock)
	rock.position = Vector3.UP * CARRY_HEIGHT
	rock.rotation = Vector3.ZERO
	rock.scale *= CARRY_SCALE
	rock.reset_physics_interpolation()
	## Close enough to see it lifted is close enough to see it: no fading out overhead.
	for mesh in Culling.meshes_under(rock):
		mesh.visibility_range_end = 0.0
	## Long enough that the throw cannot outrun the lift to another machine.
	_glove_cooldown = GLOVE_COOLDOWN
	if visual != null:
		visual.play_action(LIFT_ANIM, 2.0)
	GameSfx.play_at(&"rock_lift", global_position)


## Throws the carried rock: at the selected target if there is one, otherwise straight ahead.
func throw_rock() -> bool:
	if carried == null or is_dead or _glove_cooldown > 0.0 or visual.is_acting():
		return false
	var origin := global_position + Vector3.UP * (CARRY_HEIGHT + 0.4)
	var launch := _aim_throw(origin)
	_glove_cooldown = GLOVE_COOLDOWN
	if NetworkManager.is_networked():
		_net_throw.rpc(origin, launch)
	else:
		_net_throw(origin, launch)
	return true


## The launch velocity for something thrown from `origin`: straight ahead, or, with something
## targeted or in front, the arc that lands on it. Turns the thrower to face the way it goes.
func _aim_throw(origin: Vector3) -> Vector3:
	var flat := facing()
	var rise := THROW_LIFT
	var chosen := targeting.target()
	if chosen == null:
		chosen = targeting.nearest_in_front(THROW_SPEED)
	if chosen != null:
		var offset := chosen.hit_centre() - origin
		var across := Vector2(offset.x, offset.z).length()
		if across > 0.5:
			flat = Vector3(offset.x, 0.0, offset.z) / across
			## The arc that lands on it: time to cover the ground, then the climb that takes.
			var flight := across / THROW_SPEED
			rise = clampf(offset.y / flight + 0.5 * gravity() * flight, -6.0, 15.0)
	flat.y = 0.0
	rotation.y = atan2(flat.x, flat.z)
	return flat.normalized() * THROW_SPEED + Vector3.UP * rise


@rpc("authority", "call_local", "reliable")
func _net_throw(origin: Vector3, launch: Vector3) -> void:
	if carried == null:
		return
	_release_rock(origin, launch)
	if visual != null:
		visual.play_action(HOOK_ANIM, 1.8)
	GameSfx.play_at(&"rock_throw", origin)


## Drops whatever is overhead where it is; it breaks on the ground. Used when the hands that
## held it are no longer up to it -- death, or being set on fire.
func _let_go_of_rock() -> void:
	if carried != null:
		_release_rock(carried.global_position, Vector3.ZERO)


func _release_rock(origin: Vector3, launch: Vector3) -> void:
	var rock := carried
	carried = null
	remove_child(rock)
	var thrown := ThrownRock.new()
	GameWorld.effects_root(get_tree()).add_child(thrown)
	thrown.launch(self, rock, origin, launch)


# --- bombs ------------------------------------------------------------------------------------

## Standing still, a bomb is set down just in front; on the move, it is thrown like a rock. One
## of a player's bombs is out at a time. Owner side; the bomb itself is built on every peer.
func use_bomb() -> bool:
	if not has_item(ItemDB.BOMB) or is_dead or carried != null or is_alight() \
			or visual.is_acting() or (bomb != null and is_instance_valid(bomb)) or _bomb_cooldown > 0.0:
		return false
	var origin: Vector3
	var launch := Vector3.ZERO
	if is_standing_still():
		origin = global_position + facing() * BOMB_SET_DOWN + Vector3.UP * 0.4
	else:
		origin = global_position + Vector3.UP * 1.4
		launch = _aim_throw(origin)
	_bomb_cooldown = BOMB_COOLDOWN
	if NetworkManager.is_networked():
		_net_bomb.rpc(origin, launch)
	else:
		_net_bomb(origin, launch)
	return true


## Not moving and not trying to: no stick held, and barely drifting.
func is_standing_still() -> bool:
	var stick := _input.move_vector() if _input != null else Vector2.ZERO
	return stick.length() < 0.2 and Vector2(velocity.x, velocity.z).length() < 0.3


@rpc("authority", "call_local", "reliable")
func _net_bomb(origin: Vector3, launch: Vector3) -> void:
	bomb = Bomb.new()
	GameWorld.effects_root(get_tree()).add_child(bomb)
	bomb.launch(self, origin, launch)
	if visual != null and launch != Vector3.ZERO:
		visual.play_action(HOOK_ANIM, 1.8)
	GameSfx.play_at(&"rock_throw" if launch != Vector3.ZERO else &"hook_grab", origin)


# --- bug net ----------------------------------------------------------------------------------

## Swings the net. Any bug in front of the swing is caught.
func swing_net() -> bool:
	if not has_item(ItemDB.NET) or _net_cooldown > 0.0 or is_dead or hook != null \
			or is_alight() or knockback_time > 0.0 or visual.is_acting():
		return false
	_net_cooldown = NET_COOLDOWN
	if NetworkManager.is_networked():
		_net_swing.rpc()
	else:
		_net_swing()
	for node in get_tree().get_nodes_in_group("bug_swarms"):
		var swarm := node as BugSwarm
		var caught := swarm.in_reach(global_position, facing(), NET_REACH)
		if caught.is_empty():
			continue
		if NetworkManager.is_networked():
			_net_catch_bugs.rpc(swarm.get_path(), caught)
		else:
			_net_catch_bugs(swarm.get_path(), caught)
	return true


@rpc("authority", "call_local", "reliable")
func _net_swing() -> void:
	if visual != null and archetype != null and archetype.basic_attack != null:
		visual.play_action(archetype.basic_attack.animation, 1.5)
	_flourish(ItemDB.NET)
	GameSfx.play_at(&"net", global_position)


## Bugs are a personal purse, like magic: the player who swung says what they caught, and each
## machine takes those bugs out of the air and adds them to this player's count.
@rpc("authority", "call_local", "reliable")
func _net_catch_bugs(swarm_path: NodePath, indices: PackedInt32Array) -> void:
	var swarm := get_node_or_null(swarm_path) as BugSwarm
	if swarm == null:
		return
	var caught := 0
	for index in indices:
		if swarm.take(index):
			caught += 1
	if caught > 0:
		bugs += caught
		gear_changed.emit()
		GameSfx.play_at(&"bug", global_position)


## Shows a tool in front of the player for the moment it is being used.
func _flourish(id: StringName) -> void:
	var model := ItemDB.build_model(id)
	model.scale = Vector3.ONE * 2.6
	model.position = Vector3(0.0, 1.2, 0.9)
	model.rotation = Vector3(deg_to_rad(60.0), deg_to_rad(-70.0), 0.0)
	add_child(model)
	var tween := model.create_tween()
	tween.tween_property(model, "rotation:y", deg_to_rad(70.0), 0.25)
	tween.tween_callback(model.queue_free)


# --- fan --------------------------------------------------------------------------------------

## Waves the fan: a gust that shoves back everything in front, friend and foe alike.
## Throws the boomerang at the target, or whatever is roughly in front, or straight ahead.
func throw_boomerang() -> bool:
	if not has_item(ItemDB.BOOMERANG) or boomerang != null or is_dead or hook != null \
			or is_alight() or knockback_time > 0.0 or visual.is_acting() or is_stunned():
		return false
	var aim := facing()
	var chosen := targeting.target()
	if chosen == null:
		chosen = targeting.nearest_in_front(Boomerang.RANGE)
	if chosen != null:
		var offset := chosen.hit_centre() - hit_centre()
		offset.y = 0.0
		if offset.length_squared() > 0.001:
			aim = offset.normalized()
	rotation.y = atan2(aim.x, aim.z)
	if NetworkManager.is_networked():
		_net_throw_boomerang.rpc(global_position, aim)
	else:
		_net_throw_boomerang(global_position, aim)
	return true


## Built on every peer from the same origin and aim; the host's copy decides what it hits.
@rpc("authority", "call_local", "reliable")
func _net_throw_boomerang(origin: Vector3, aim: Vector3) -> void:
	if boomerang != null and is_instance_valid(boomerang):
		boomerang.queue_free()
	boomerang = Boomerang.new()
	GameWorld.effects_root(get_tree()).add_child(boomerang)
	boomerang.throw(self, origin, aim)
	if visual != null:
		visual.play_action("general/Throw", 2.2)
	GameSfx.play_at(&"boomerang", origin)
	gear_changed.emit()


## Called by the boomerang, on each peer, once it is back in hand (or lost).
func boomerang_caught(caught: Boomerang) -> void:
	if boomerang == caught:
		boomerang = null
		gear_changed.emit()


## Host: this player is stunned for `seconds` -- they see stars and cannot act.
func stun(seconds: float) -> void:
	if is_dead or not NetworkManager.is_host() or seconds <= 0.0:
		return
	if NetworkManager.is_networked():
		_net_stun.rpc(seconds)
	else:
		_net_stun(seconds)


@rpc("any_peer", "call_local", "reliable")
func _net_stun(seconds: float) -> void:
	if not _sent_by_host():
		return
	_stun_left = maxf(_stun_left, seconds)
	blocking = false
	show_stun_ring(seconds)


func is_stunned() -> bool:
	return _stun_left > 0.0


func use_fan() -> bool:
	if not has_item(ItemDB.FAN) or _fan_cooldown > 0.0 or is_dead or hook != null \
			or is_alight() or knockback_time > 0.0 or visual.is_acting():
		return false
	_fan_cooldown = FAN_COOLDOWN
	var origin := global_position
	var aim := facing()
	if NetworkManager.is_networked():
		_net_show_gust.rpc(origin, aim)
		_request_gust.rpc_id(1, origin, aim)
	else:
		_net_show_gust(origin, aim)
		_request_gust(origin, aim)
	return true


@rpc("authority", "call_local", "reliable")
func _net_show_gust(origin: Vector3, aim: Vector3) -> void:
	var gust := Gust.new()
	GameWorld.effects_root(get_tree()).add_child(gust)
	gust.blow(origin, aim, FAN_RANGE, FAN_HALF_ANGLE)
	## A gust sends the leaves in front of it flying.
	LeafField.kick_all(get_tree(), origin + aim * FAN_RANGE * 0.5, FAN_RANGE * 0.55, aim, 8.0)
	if visual != null:
		visual.play_action(LANTERN_ANIM, 2.0)
	_flourish(ItemDB.FAN)
	GameSfx.play_at(&"fan", origin)


## Host: the shove. No damage -- it is wind -- but it goes through take_damage like every other
## shove, so a raised shield turns it and the owner of each body is the one who moves it.
@rpc("any_peer", "call_local", "reliable")
func _request_gust(origin: Vector3, aim: Vector3) -> void:
	if not NetworkManager.is_host() or is_dead:
		return
	for body in gust_targets(origin, aim):
		var distance := Vector2(body.global_position.x - origin.x,
				body.global_position.z - origin.z).length()
		## Strongest up close, half strength at the end of its reach.
		var strength := lerpf(1.0, 0.5, clampf(distance / FAN_RANGE, 0.0, 1.0))
		body.take_damage(0, origin, FAN_FORCE * strength, FAN_LIFT)


## Everybody a gust from `origin` along `aim` reaches: any side, anyone but the one waving.
func gust_targets(origin: Vector3, aim: Vector3) -> Array[Combatant]:
	var out: Array[Combatant] = []
	var flat := Vector3(aim.x, 0.0, aim.z).normalized()
	for node in get_tree().get_nodes_in_group("combatants"):
		var body := node as Combatant
		if body == null or body == self or body.is_dead:
			continue
		var offset := body.global_position - origin
		if absf(offset.y) > 3.0:
			continue
		offset.y = 0.0
		var distance := offset.length()
		if distance > FAN_RANGE + body.hit_radius:
			continue
		if distance > 1.2 and flat.dot(offset / distance) < cos(FAN_HALF_ANGLE):
			continue
		out.append(body)
	return out


# --- shop -------------------------------------------------------------------------------------

## Whether this player could buy `id` right now: somebody sells it, the party has the gems, and
## this player has a use for it.
func can_buy(id: StringName) -> bool:
	var cost := ItemDB.price(id)
	return cost >= 0 and GameState.gold >= cost and can_take(id)


func buy(id: StringName) -> bool:
	if not can_buy(id):
		GameSfx.play(&"deny")
		return false
	var number := ItemDB.ORDER.find(id)
	if NetworkManager.is_networked():
		_net_bought.rpc(number)
	else:
		_net_bought(number)
	return true


## Every machine: the party's purse pays, and this player has the thing.
@rpc("authority", "call_local", "reliable")
func _net_bought(number: int) -> void:
	if number < 0 or number >= ItemDB.ORDER.size():
		return
	var id := ItemDB.ORDER[number]
	GameState.gold -= maxi(0, ItemDB.price(id))
	add_item(id)
	gear_changed.emit()
	purse_changed.emit()
	GameSfx.play_at(&"buy", global_position)


## Sells `count` of this player's bugs to the Bug Collector (all of them if there are fewer),
## for ItemDB.BUG_VALUE gems each into the party's purse. False if there are none to sell.
func sell_bugs(count: int) -> bool:
	count = mini(count, bugs)
	if count <= 0:
		GameSfx.play(&"deny")
		return false
	if NetworkManager.is_networked():
		_net_sold_bugs.rpc(count)
	else:
		_net_sold_bugs(count)
	return true


@rpc("authority", "call_local", "reliable")
func _net_sold_bugs(count: int) -> void:
	count = clampi(count, 0, bugs)
	if count <= 0:
		return
	bugs -= count
	add_gold(count * ItemDB.BUG_VALUE)
	gear_changed.emit()
	purse_changed.emit()
	GameSfx.play_at(&"buy", global_position)


# --- hookshot ---------------------------------------------------------------------------------

## Fires the hookshot at the selected target, or the nearest thing in front, or straight ahead.
func fire_hookshot() -> bool:
	if not has_item(ItemDB.HOOKSHOT) or hook != null or _hook_cooldown > 0.0 or is_dead \
			or is_alight() \
			or knockback_time > 0.0 or visual.is_acting():
		return false
	## Fired from knee height and level, so it catches the low things worth catching -- a chest
	## is only 0.7 m tall -- as well as walls, trees and rocks.
	var origin := global_position + Vector3.UP * HOOK_HEIGHT
	var aim := facing()
	var chosen := targeting.target()
	if chosen == null:
		chosen = targeting.nearest_in_front(Hookshot.RANGE)
	if chosen != null:
		var offset := chosen.hit_centre() - origin
		if offset.length_squared() > 0.001:
			aim = offset.normalized()
	rotation.y = atan2(aim.x, aim.z)
	if NetworkManager.is_networked():
		_net_fire_hook.rpc(origin, aim)
	else:
		_net_fire_hook(origin, aim)
	return true


## The hook is built on every peer from the same origin and aim, like a projectile. Only the
## owner's copy tests for collisions; what it finds is sent on with the calls below.
@rpc("authority", "call_local", "reliable")
func _net_fire_hook(origin: Vector3, aim: Vector3) -> void:
	if hook != null:
		hook.queue_free()
	hook = Hookshot.new()
	GameWorld.effects_root(get_tree()).add_child(hook)
	hook.launch(self, origin, aim)
	GameSfx.play_at(&"hook_fire", origin)
	if visual != null:
		visual.play_action(HOOK_ANIM, 1.8)


## Owner side: the hook struck something that does not move.
func hook_struck_world(point: Vector3) -> void:
	if NetworkManager.is_networked():
		_net_hook_latched.rpc(point)
	else:
		_net_hook_latched(point)


## Owner side: the hook struck a body. The host does the pulling, as it does all shoving.
func hook_struck_body(body: Combatant) -> void:
	var path := body.get_path()
	if NetworkManager.is_networked():
		_net_hook_caught.rpc(path)
		_request_hook_pull.rpc_id(1, path)
	else:
		_net_hook_caught(path)
		_request_hook_pull(path)


## Owner side: the hook caught loot. It turns for home, and the host hangs the pickup on it.
func hook_struck_pickup(pickup: Pickup) -> void:
	hook_release()
	GameSfx.play_at(&"hook_grab", pickup.global_position)
	if NetworkManager.is_networked():
		_request_hook_carry.rpc_id(1, pickup.get_path())
	else:
		_request_hook_carry(pickup.get_path())


@rpc("any_peer", "call_local", "reliable")
func _request_hook_carry(pickup_path: NodePath) -> void:
	if not NetworkManager.is_host() or is_dead:
		return
	var pickup := get_node_or_null(pickup_path) as Pickup
	if pickup != null:
		pickup.start_carry(self, &"hook")


## Owner side: the hook is done, whether it missed, arrived or gave up.
func hook_release() -> void:
	if NetworkManager.is_networked():
		_net_hook_retract.rpc()
	else:
		_net_hook_retract()


@rpc("authority", "call_local", "reliable")
func _net_hook_latched(point: Vector3) -> void:
	if hook != null:
		hook.latch(point)
		GameSfx.play_at(&"hook_grab", point)


@rpc("authority", "call_local", "reliable")
func _net_hook_caught(body_path: NodePath) -> void:
	if hook != null:
		hook.catch(get_node_or_null(body_path) as Combatant)
		GameSfx.play_at(&"hook_grab", hook.head)


@rpc("authority", "call_local", "reliable")
func _net_hook_retract() -> void:
	if hook != null:
		hook.retract()


@rpc("any_peer", "call_local", "reliable")
func _request_hook_pull(body_path: NodePath) -> void:
	if not NetworkManager.is_host() or is_dead:
		return
	var body := get_node_or_null(body_path) as Combatant
	if body == null or body == self or body.is_dead:
		return
	## Stops a stride short, so the catch arrives in front of the player rather than inside them.
	var offset := global_position - body.global_position
	offset.y = 0.0
	var landing := global_position - offset.normalized() * 1.6
	body.pull_towards(landing, Hookshot.PULL_SPEED)
	## The bite itself rattles a monster: it cannot swing for a moment, even mid wind-up.
	if body is Monster:
		(body as Monster).stun(HOOK_STUN)


## Called by the hook itself, on each peer, once it is back in hand.
func hook_finished(finished: Hookshot) -> void:
	if hook == finished:
		hook = null
		_hook_cooldown = HOOK_COOLDOWN


## Owner's movement while latched: straight along the line until it arrives, gives up, or is
## stopped by something in the way.
func _move_on_hook() -> void:
	var line := hook.head - (global_position + Vector3.UP * HOOK_HEIGHT)
	var distance := line.length()
	var stuck := hook.pull_time > 0.25 and get_real_velocity().length() < 2.0
	if distance < Hookshot.ARRIVE_DISTANCE or hook.pull_time > Hookshot.MAX_PULL_TIME or stuck:
		## Let go with a small hop, which is what carries the body over the lip of a ledge it
		## was pulled up to rather than leaving it pressed against the cliff below.
		velocity *= 0.25
		velocity.y = maxf(velocity.y, 6.0)
		hook_release()
	else:
		velocity = line / distance * Hookshot.PULL_SPEED
	move_and_slide()
