class_name Projectile
extends Node3D

## An arrow, bolt or fireball in flight.
##
## Runs on every peer so everyone sees the same shot, but only the host's copy checks for hits
## -- the others are pure decoration. Hit detection is a distance test rather than a physics
## body because these are small, fast and numerous, and a sphere check against the handful of
## live combatants is both cheaper and easier to reason about than tunnelling-prone collision.

## Generous enough that a fast arrow never slips past a skeleton between frames. Combined with
## the target's own hit_radius, so this is the arrow's fatness rather than the target's size.
const HIT_RADIUS := 0.9
const MAX_LIFETIME := 3.0

var ability: AbilityData
var shooter: Combatant

var _velocity: Vector3
var _travelled: float = 0.0
var _life: float = 0.0
var _spent: bool = false


func launch(from: Combatant, data: AbilityData, origin: Vector3, aim: Vector3) -> void:
	shooter = from
	ability = data
	## Launched from the shooter's mid-body and aimed at the target's, so a flat shot travels
	## through the height everything is actually standing at. Firing from a fixed offset above
	## the shooter's feet used to send every arrow over the top of every target.
	var launch_height := from.hit_height * 0.5 if from != null else 0.9
	## Moved every drawn frame in _process, so there is nothing for the engine to interpolate.
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	global_position = origin + Vector3.UP * launch_height
	var direction := aim.normalized() if aim.length_squared() > 0.001 else Vector3.FORWARD
	_velocity = direction * data.projectile_speed
	look_at(global_position + direction, Vector3.UP)
	_build_visual(data.vfx_color)


func _process(delta: float) -> void:
	if _spent:
		return
	var step := _velocity * delta
	global_position += step
	_travelled += step.length()
	_life += delta

	if _travelled > ability.range or _life > MAX_LIFETIME:
		_finish()
		return

	## Only the host decides anything landed. Clients would otherwise each award their own
	## damage and a four-player game would deal four times the intended hit.
	if not NetworkManager.is_host() or shooter == null or not is_instance_valid(shooter):
		return

	## Proximity first: catches grazing shots and targets whose collider is narrower than the
	## body it represents.
	for candidate in CombatResolver.radius_targets(get_tree(), shooter, global_position, HIT_RADIUS):
		_impact(candidate)
		return

	## Then sweep the segment actually travelled this frame, so a fast arrow cannot step past a
	## target between frames. Crucially this ray has to tell a target apart from a wall: it used
	## to treat any hit as terrain and quietly delete the projectile, which meant every arrow
	## and bolt died on the target's own collision capsule one frame before the proximity test
	## would have scored it -- the Archer and Wizard could not damage anything at all.
	var query := PhysicsRayQueryParameters3D.create(global_position - step, global_position)
	query.exclude = [shooter.get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return
	var struck := hit["collider"] as Combatant
	if struck != null and shooter.can_hit(struck):
		## Land it where the ray actually met the body, so an explosion is centred on the impact
		## rather than wherever the projectile happened to be at end of frame.
		global_position = hit["position"]
		_impact(struck)
		return
	## Anything else is scenery: a missed shot dies on the terrain instead of sailing off the map.
	## A player's shot into a great tree finds the door in it.
	if shooter is PlayerCharacter:
		DungeonEntrance.struck(get_tree(), hit["position"], 0.5)
	_finish()


func _impact(first: Combatant) -> void:
	var damage := ability.damage + (shooter.damage_bonus() if is_instance_valid(shooter) \
			and ability.damage > 0 else 0)
	if ability.radius > 0.0 and ability.shape == AbilityData.Shape.PROJECTILE:
		## Explosive shots (the Wizard's fireball) catch everything nearby, which is what makes
		## herding a pack towards a ledge worthwhile.
		for target in CombatResolver.radius_targets(get_tree(), shooter, global_position, ability.radius):
			target.take_damage(damage, global_position, ability.knockback,
					ability.knockback_lift)
	else:
		first.take_damage(damage, global_position, ability.knockback,
				ability.knockback_lift)
	_finish()


func _finish() -> void:
	_spent = true
	queue_free()


func _build_visual(color: Color) -> void:
	match AbilityDB.base_id(ability.id) if ability != null else &"":
		&"bow_shot", &"arrow_flurry":
			## A crossbow (shouldered: the two-handed clips) looses bolts.
			_build_arrow(ability.animation.begins_with("ranged/Ranged_2H"))
		&"knife_flurry":
			## Let go from the hand crossbow, the flurry is bolts.
			if ability.animation.begins_with("ranged/"):
				_build_arrow(true)
			else:
				_build_knife()
		&"magic_bolt":
			_build_orb(color)
		_:
			_add_box(Vector3(0.16, 0.16, 0.7), Vector3.ZERO, color, true)


## The adventurers kit's arrow, or its shorter crossbow bolt. Both are modelled with the head
## at +Z, and -Z is forward here (launch() points it with look_at), so they are turned round.
const ARROW_MODEL := "arrow_bow.gltf"
const BOLT_MODEL := "arrow_crossbow.gltf"
## Drawn a little over life size: at a metre and a quarter the arrow is easy to lose in flight.
const ARROW_SCALE := 1.25
const BOLT_SCALE := 1.6


func _build_arrow(bolt: bool = false) -> void:
	var packed := load(ItemDB.ASSET_ROOT + (BOLT_MODEL if bolt else ARROW_MODEL)) as PackedScene
	if packed == null:
		## A shaft with a pale head and fletching, if the kit is not there.
		_add_box(Vector3(0.05, 0.05, 0.9), Vector3.ZERO, Color(0.55, 0.38, 0.22), false)
		_add_box(Vector3(0.1, 0.1, 0.16), Vector3(0, 0, -0.5), Color(0.85, 0.87, 0.92), false)
		return
	var model := packed.instantiate() as Node3D
	model.name = "Arrow"
	model.rotation.y = PI
	model.scale = Vector3.ONE * (BOLT_SCALE if bolt else ARROW_SCALE)
	add_child(model)
	for mesh in Culling.meshes_under(model):
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## A thrown knife: a pale blade, a dark grip and a small guard. -Z is forward.
func _build_knife() -> void:
	_add_box(Vector3(0.07, 0.02, 0.38), Vector3(0, 0, -0.12), Color(0.86, 0.88, 0.93), false)
	_add_box(Vector3(0.16, 0.04, 0.04), Vector3(0, 0, 0.08), Color(0.8, 0.65, 0.3), false)
	_add_box(Vector3(0.05, 0.05, 0.16), Vector3(0, 0, 0.18), Color(0.3, 0.2, 0.15), false)


## The magic projectiles pack's blue orb and its streaming tail (Vfx.bolt), with a light so it
## brightens what it flies past. The bolt's colour is the pack's own blue, near enough the spell's.
func _build_orb(_color: Color) -> void:
	add_child(Vfx.bolt())


func _add_box(box_size: Vector3, offset: Vector3, color: Color, glowing: bool) -> void:
	var mesh := BoxMesh.new()
	mesh.size = box_size
	if glowing:
		mesh.material = _glow(color, 1.0, 2.0)
	else:
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = offset
	add_child(instance)


func _glow(color: Color, alpha: float, energy: float) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(color, alpha)
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = energy
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0:
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return material
