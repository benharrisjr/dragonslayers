class_name PlayerStatue
extends PushBlock

## A hero turned to stone, on a block with a plaque.
##
## Two things make one. A hero of a saved world that nobody is playing this session stands as a
## statue where they were left, and whoever plays them next starts from wherever the statue is
## by then (GameWorld raises and takes them down). And a player in a match can turn into theirs
## at a button and back again (PlayerCharacter.toggle_statue).
##
## Either way it is a thing in the world: it can be shoved a step at a time like a dungeon's
## stone block (walk into it), knocked a step by a sword, stood on, and it holds a floor switch
## down (RoomPuzzle). The plaque on its front is read with the interact button, and tells what
## the hero carries. The host decides each move, as for any block, so it stands in the same
## place on every machine.

const GROUP := "statues"
## The block: how wide, how tall. A little wider than a floor switch.
const BASE := 1.2
const BASE_HEIGHT := 0.9
## How far one shove moves it, and the most it will go up or down a step in the ground.
const SHOVE := 1.0
const CLIMB := 0.55
const DROP := 2.5
## How near the plaque somebody has to stand to read it.
const READ_REACH := 1.9
const READ_SECONDS := 7.0
const STONE_SHADER := preload("res://scripts/world/statue_stone.gdshader")
const PLAQUE := Color(0.78, 0.6, 0.28)
## The poses it may be caught in: a clip, and how far through it (0 to 1) at the least and most.
const POSES: Array = [
	["sim/Cheering", 0.15, 0.85],
	["sim/Waving", 0.2, 0.8],
	["melee/Melee_2H_Attack_Chop", 0.2, 0.45],
	["melee/Melee_1H_Attack_Chop", 0.2, 0.5],
	["melee/Melee_1H_Attack_Slice_Horizontal", 0.2, 0.55],
	["melee/Melee_Dualwield_Attack_Stab", 0.25, 0.55],
	["melee/Melee_Blocking", 0.0, 1.0],
	["ranged/Ranged_Magic_Summon", 0.3, 0.7],
	["ranged/Ranged_Magic_Spellcasting", 0.2, 0.8],
	["ranged/Ranged_Bow_Aiming_Idle", 0.0, 1.0],
	["general/Throw", 0.25, 0.5],
	["general/Use_Item", 0.3, 0.7],
	["sim/Push_Ups", 0.1, 0.9],
]

var hero: StringName = &""
## What the hero had when they were turned (PlayerCharacter.save_state).
var state: Dictionary = {}
## The player who is this statue for now, or -1 for a hero nobody is playing.
var owner_pid: int = -1
var pose_seed: int = 0

var visual: CharacterVisual


## Builds it: `hero_id`'s model as `hero_state` equips it, in the pose `pose` picks.
func raise(hero_id: StringName, hero_state: Dictionary, pose: int, pid: int = -1) -> void:
	hero = hero_id
	state = hero_state
	pose_seed = pose
	owner_pid = pid
	step = SHOVE
	collision_layer = Combatant.LAYER_WORLD
	collision_mask = 0
	add_to_group(GROUP)

	var stone := ShaderMaterial.new()
	stone.shader = ComicLook.shader_for(STONE_SHADER)
	## Under the comic look: three greys, and no coloured rim -- cut stone, not a lit hero.
	stone.set_shader_parameter("tone_lit", Color(0.86, 0.86, 0.84))
	stone.set_shader_parameter("tone_between", Color(0.6, 0.6, 0.62))
	stone.set_shader_parameter("tone_shaded", Color(0.3, 0.31, 0.35))
	stone.set_shader_parameter("rim_strength_comic", 0.0)
	var block := BoxMesh.new()
	block.size = Vector3(BASE, BASE_HEIGHT, BASE)
	block.material = stone
	var base := MeshInstance3D.new()
	base.name = "Base"
	base.mesh = block
	base.position.y = BASE_HEIGHT * 0.5
	add_child(base)
	## A lip round the top and the foot of it, as a plinth has.
	var lip := BoxMesh.new()
	lip.size = Vector3(BASE + 0.12, 0.12, BASE + 0.12)
	lip.material = stone
	for rise: float in [0.06, BASE_HEIGHT - 0.06]:
		var ring := MeshInstance3D.new()
		ring.mesh = lip
		ring.position.y = rise
		add_child(ring)
	_build_plaque()

	var shape := CollisionShape3D.new()
	var solid := BoxShape3D.new()
	solid.size = Vector3(BASE, BASE_HEIGHT, BASE)
	shape.shape = solid
	shape.position.y = BASE_HEIGHT * 0.5
	add_child(shape)
	## The figure, so that it stops an arrow and a body walking off a ledge onto it.
	var figure := CollisionShape3D.new()
	var body := BoxShape3D.new()
	body.size = Vector3(0.6, 1.5, 0.6)
	figure.shape = body
	figure.position.y = BASE_HEIGHT + 0.75
	add_child(figure)
	_build_figure(stone)


func _build_plaque() -> void:
	var bronze := StandardMaterial3D.new()
	bronze.albedo_color = PLAQUE
	bronze.metallic = 0.6
	bronze.roughness = 0.45
	var plate := BoxMesh.new()
	plate.size = Vector3(BASE * 0.72, BASE_HEIGHT * 0.5, 0.05)
	plate.material = bronze
	var plaque := MeshInstance3D.new()
	plaque.name = "Plaque"
	plaque.mesh = plate
	plaque.position = Vector3(0.0, BASE_HEIGHT * 0.5, BASE * 0.5 + 0.02)
	add_child(plaque)
	var archetype := ArchetypeDB.get_archetype(hero)
	var title := Label3D.new()
	title.name = "Name"
	title.text = (archetype.display_name if archetype != null else String(hero)).to_upper()
	title.font_size = 40
	title.pixel_size = 0.004
	title.modulate = Color(0.2, 0.13, 0.05)
	title.outline_size = 0
	title.shaded = false
	title.position = Vector3(0.0, BASE_HEIGHT * 0.5, BASE * 0.5 + 0.05)
	add_child(title)


## The hero, with what they had in their hands, stopped part way through something and in stone.
func _build_figure(stone: ShaderMaterial) -> void:
	var archetype := ArchetypeDB.get_archetype(hero)
	if archetype == null:
		return
	visual = CharacterVisual.new()
	visual.name = "Figure"
	visual.position.y = BASE_HEIGHT
	add_child(visual)
	if not visual.build(archetype.model_path, archetype.weapon_paths):
		return
	var weapon_level := int(state.get("sword_level", 0))
	var off_hand_level := int(state.get("shield_level", 0))
	var held := ItemDB.held(hero, weapon_level, off_hand_level, false, false)
	var offsets := {}
	for bone: String in held:
		offsets[bone] = ItemDB.held_offset(hero, bone)
	visual.set_arms(held, offsets)
	var parts := ItemDB.parts(hero, off_hand_level)
	for part: String in parts:
		visual.set_part_shown(part, parts[part])

	var rng := RandomNumberGenerator.new()
	rng.seed = pose_seed
	var player := visual.animation_player
	var poses: Array = []
	for pose: Array in POSES:
		if player.has_animation(pose[0]):
			poses.append(pose)
	if not poses.is_empty():
		var picked: Array = poses[rng.randi() % poses.size()]
		var clip: String = picked[0]
		var length := player.get_animation(clip).length
		player.play(clip)
		player.seek(length * rng.randf_range(picked[1], picked[2]), true)
		player.pause()
	for mesh in visual.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).material_override = stone


## Where its plaque is, out in front of the block.
func plaque_position() -> Vector3:
	return global_position + global_basis.z * (BASE * 0.5) + Vector3.UP * (BASE_HEIGHT * 0.5)


## The nearest statue whose plaque `at` is close enough to read, other than `reader`'s own.
static func readable(tree: SceneTree, at: Vector3, reader_pid: int = -2) -> PlayerStatue:
	var best: PlayerStatue = null
	var nearest := READ_REACH
	for node in tree.get_nodes_in_group(GROUP):
		var statue := node as PlayerStatue
		if statue == null or statue.owner_pid == reader_pid or statue.is_queued_for_deletion():
			continue
		var distance := statue.plaque_position().distance_to(at + Vector3.UP * 0.5)
		if distance < nearest:
			nearest = distance
			best = statue
	return best


## The plaque: who this is, and what they carry.
func plaque_lines() -> PackedStringArray:
	var archetype := ArchetypeDB.get_archetype(hero)
	var lines := PackedStringArray()
	var title := archetype.display_name if archetype != null else String(hero).capitalize()
	if owner_pid >= 0:
		title += "  (%s)" % PlayerRegistry.name_of(owner_pid)
	lines.append(title)
	var arms: Array[String] = []
	var weapon := String(ItemDB.weapon_of(hero, int(state.get("sword_level", 0))).get("name", ""))
	var off_hand := String(ItemDB.off_hand_of(hero, int(state.get("shield_level", 0))).get("name", ""))
	for held in [weapon, off_hand]:
		if held != "":
			arms.append(held)
	if not arms.is_empty():
		lines.append(" and ".join(PackedStringArray(arms)))
	var hearts := int(state.get("max_health", 0)) / Combatant.POINTS_PER_HEART
	var body := "%d hearts" % hearts if hearts > 0 else ""
	var armor := int(state.get("armor_level", 0))
	if armor > 0:
		body += "%sarmour level %d" % [" · " if body != "" else "", armor]
	if body != "":
		lines.append(body)
	var carried: Array[String] = []
	for id in state.get("gear", []):
		var item := StringName(str(id))
		if ItemDB.exists(item):
			carried.append(ItemDB.display_name(item))
	lines.append("Carries: " + (", ".join(PackedStringArray(carried)) if not carried.is_empty()
			else "nothing yet"))
	var gems := int(state.get("gold_collected", 0))
	var bugs := int(state.get("bugs", 0))
	if gems > 0 or bugs > 0:
		lines.append("%d gold found · %d bugs caught" % [gems, bugs])
	return lines


## `reader` has pressed interact at the plaque: it goes up in their own message box.
func read(reader: PlayerCharacter) -> void:
	reader.announce(plaque_lines(), READ_SECONDS)


## Host: a blow has landed about `point`, `reach` across, struck from `from`. Statues in it are
## knocked a step away from whoever swung.
static func struck(tree: SceneTree, point: Vector3, reach: float, from: Vector3) -> void:
	for node in tree.get_nodes_in_group(GROUP):
		var statue := node as PlayerStatue
		if statue == null or statue.is_queued_for_deletion():
			continue
		var centre := statue.global_position + Vector3.UP * BASE_HEIGHT
		if centre.distance_to(point) < reach + BASE * 0.5:
			statue._request_push(statue.global_position - from)


## Host: whether there is room for it at `to`, and ground there to stand it on.
func _room_for(to: Vector3) -> bool:
	if not is_inside_tree():
		return false
	var parent := get_parent() as Node3D
	var world_at := parent.to_global(to) if parent != null else to
	var ground := _ground_at(world_at)
	if not ground.is_finite() or ground.y > world_at.y + CLIMB:
		return false
	if not PlayerCharacter.is_resumable(get_tree(), ground):
		return false
	var query := PhysicsShapeQueryParameters3D.new()
	var probe := BoxShape3D.new()
	probe.size = Vector3(BASE - 0.15, BASE_HEIGHT + 1.2, BASE - 0.15)
	query.shape = probe
	## Above the lip of any step it is going up, and of the ground it stands on.
	query.transform = Transform3D(Basis(),
			Vector3(world_at.x, maxf(ground.y, world_at.y) + probe.size.y * 0.5 + 0.2, world_at.z))
	query.collision_mask = Combatant.LAYER_WORLD | Combatant.LAYER_SCENERY | Combatant.LAYER_COMBATANT
	query.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()


## Where it comes to rest: on the ground under `to`, which may be a step up or a drop down.
func _landing(to: Vector3) -> Vector3:
	var parent := get_parent() as Node3D
	var world_at := parent.to_global(to) if parent != null else to
	var ground := _ground_at(world_at)
	if not ground.is_finite():
		return to
	return parent.to_local(ground) if parent != null else ground


## The ground under a point: the first solid thing below it that is not this statue.
func _ground_at(at: Vector3) -> Vector3:
	var query := PhysicsRayQueryParameters3D.create(at + Vector3.UP * (CLIMB + 0.3),
			at + Vector3.DOWN * DROP)
	query.collision_mask = Combatant.LAYER_WORLD
	query.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit["position"] as Vector3 if not hit.is_empty() else Vector3.INF


## Stands it on the ground under where it is, as when it is first raised.
func settle() -> void:
	if not is_inside_tree():
		return
	var ground := _ground_at(global_position)
	if ground.is_finite():
		global_position = ground
	reset_physics_interpolation()


## A puff of smoke at `at`, over a hero turning to stone or back: thick enough for a moment to
## hide the one being swapped for the other.
static func puff(tree: SceneTree, at: Vector3) -> void:
	var parent := GameWorld.effects_root(tree)
	if parent == null:
		return
	var smoke := CPUParticles3D.new()
	smoke.name = "StatuePuff"
	smoke.one_shot = true
	smoke.explosiveness = 0.92
	smoke.amount = 48
	smoke.lifetime = 0.85
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.8
	smoke.direction = Vector3.UP
	smoke.spread = 180.0
	smoke.initial_velocity_min = 0.6
	smoke.initial_velocity_max = 2.4
	smoke.gravity = Vector3(0.0, 1.2, 0.0)
	smoke.damping_min = 2.0
	smoke.damping_max = 3.5
	smoke.scale_amount_min = 1.1
	smoke.scale_amount_max = 2.0
	var swell := Curve.new()
	swell.add_point(Vector2(0.0, 0.45))
	swell.add_point(Vector2(0.25, 1.0))
	swell.add_point(Vector2(1.0, 1.25))
	smoke.scale_amount_curve = swell
	var fade := Gradient.new()
	fade.set_color(0, Color(0.93, 0.93, 0.9, 0.95))
	fade.set_color(1, Color(0.7, 0.7, 0.72, 0.0))
	fade.add_point(0.45, Color(0.85, 0.85, 0.84, 0.85))
	smoke.color_ramp = fade
	var soft := GradientTexture2D.new()
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(0.5, 0.0)
	var round := Gradient.new()
	round.set_color(0, Color(1, 1, 1, 1))
	round.set_color(1, Color(1, 1, 1, 0))
	round.add_point(0.6, Color(1, 1, 1, 0.8))
	soft.gradient = round
	soft.width = 64
	soft.height = 64
	var look := StandardMaterial3D.new()
	look.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	look.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	look.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	look.vertex_color_use_as_albedo = true
	look.albedo_texture = soft
	var quad := QuadMesh.new()
	quad.size = Vector2(1.1, 1.1)
	quad.material = look
	smoke.mesh = quad
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(smoke)
	smoke.global_position = at + Vector3.UP * 1.5
	smoke.restart()
	GameSfx.play_at(&"rock_lift", at)
	tree.create_timer(smoke.lifetime + 0.3).timeout.connect(smoke.queue_free)
