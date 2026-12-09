extends Node

## Headless checks for the parts that are logic rather than pixels: the asset pipeline that has
## to line up before anything can animate, map generation determinism, and the combat maths.
##
##   Godot --path . --headless res://scenes/tests.tscn
##
## Run as a scene rather than with --script, because the autoloads (RigAnimations, AbilityDB,
## ArchetypeDB, MonsterDB) are only instantiated for a real scene run and almost everything
## here depends on them.

var _passed := 0
var _failed := 0


func _ready() -> void:
	_test_animation_libraries()
	_test_archetypes()
	_test_monsters()
	_test_dragon_model()
	_test_layout()
	_test_dragon_fight()
	_test_heightmaps()
	_test_mesher()
	_test_autotiles()
	_test_ledges()
	_test_boundary_and_voids()
	_test_culling()
	_test_camera_look()
	_test_combat_math()
	_test_reach()
	_test_gear()
	_test_hearts()
	_test_pid_packing()
	_test_seasons()
	_test_boomerang_and_pvp()
	_test_leaves()
	_test_armor()
	_test_dragon_flight()
	_test_charged_attacks()
	_test_river()
	_test_spill_and_bridges()
	_test_saved_worlds()
	_test_dungeons()
	_test_arms()
	_test_other_arms()
	_test_weather()
	_test_ducks()
	_test_effects()
	_test_caves()
	_test_bombs_and_flippers()
	_test_decor()
	_test_kit_and_house()
	_test_rooms_and_keys()
	await _test_sight_and_stairs()
	await _test_room_puzzles()
	await _test_room_floors()
	_test_statues()

	print("\n%d passed, %d failed" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(label: String, condition: bool, detail: String = "") -> void:
	if condition:
		_passed += 1
		print("  ok    %s" % label)
	else:
		_failed += 1
		print("  FAIL  %s%s" % [label, (" -- " + detail) if detail else ""])


# --- asset pipeline ---------------------------------------------------------------------------

func _test_animation_libraries() -> void:
	print("\n--- animation libraries")
	_check("all eight packs loaded", RigAnimations.library_count() == 8,
			"got %d" % RigAnimations.library_count())
	## These are the exact clips the four archetypes and the skeletons reference. If the
	## animation_library import ever regresses to a plain scene import, this is what catches it.
	for clip in ["general/Idle_A", "general/Hit_A", "general/Death_A",
			"move/Running_A", "move/Jump_Idle", "move/Jump_Land",
			"melee/Melee_1H_Attack_Chop", "melee/Melee_2H_Attack_Chop",
			"melee/Melee_Block_Attack", "melee/Melee_1H_Attack_Slice_Horizontal",
			"melee/Melee_Dualwield_Attack_Slice",
			"ranged/Ranged_Bow_Release", "ranged/Ranged_Magic_Shoot",
			"ranged/Ranged_Magic_Summon", "ranged/Ranged_Magic_Spellcasting",
			"special/Skeletons_Idle", "special/Skeletons_Walking",
			"special/Skeletons_Death", "special/Skeletons_Awaken_Standing"]:
		_check("clip %s" % clip, RigAnimations.has_clip(clip))
	_check("clip lengths are non-zero", RigAnimations.clip_length("general/Idle_A") > 0.0)
	_check("unknown clips report missing", not RigAnimations.has_clip("melee/NotAClip"))


func _test_archetypes() -> void:
	print("\n--- archetypes")
	## id: [model, weapon item, attack, attack shape]
	var expected := {
		&"knight": ["Knight.glb", ItemDB.SWORD, &"sword_swing", AbilityData.Shape.MELEE_ARC],
		&"barbarian": ["Barbarian.glb", ItemDB.AXE, &"axe_cleave", AbilityData.Shape.MELEE_ARC],
		&"thief": ["Rogue_Hooded.glb", ItemDB.DAGGER, &"dagger_stab", AbilityData.Shape.MELEE_ARC],
		&"mage": ["Mage.glb", ItemDB.STAFF, &"magic_bolt", AbilityData.Shape.PROJECTILE],
		&"archer": ["Ranger.glb", ItemDB.BOW, &"bow_shot", AbilityData.Shape.PROJECTILE],
	}
	_check("five heroes, in character-select order", ArchetypeDB.ORDER == ([&"knight",
			&"barbarian", &"thief", &"mage", &"archer"] as Array[StringName]))
	for id: StringName in expected:
		var want: Array = expected[id]
		var archetype := ArchetypeDB.get_archetype(id)
		_check("%s exists" % id, archetype != null)
		if archetype == null:
			continue
		_check("%s uses %s" % [id, want[0]], archetype.model_path.ends_with(want[0]),
				archetype.model_path)
		_check("%s model on disk" % id, ResourceLoader.exists(archetype.model_path))
		_check("%s has a blurb for the character select" % id, not archetype.blurb.is_empty())
		_check("%s attacks with %s" % [id, want[2]], archetype.basic_attack != null
				and archetype.basic_attack.id == want[2] and archetype.basic_attack.shape == want[3])
		_check("%s starts with its own weapon" % id, archetype.starting_gear.has(want[1])
				and ItemDB.is_weapon(want[1]) and not ItemDB.is_droppable(want[1]))
		_check("%s's weapon has a name and a model" % id,
				not ItemDB.display_name(want[1]).is_empty()
				and ItemDB.build_model(want[1]).get_child_count() > 0)
		_check("%s has the shield only if it is the knight" % id,
				archetype.starting_gear.has(ItemDB.SHIELD) == (id == &"knight"))
		for bone: String in archetype.weapon_paths:
			_check("%s weapon %s on disk" % [id, bone],
					ResourceLoader.exists(archetype.weapon_paths[bone]),
					archetype.weapon_paths[bone])
		for clip in [archetype.idle_anim, archetype.run_anim, archetype.jump_anim,
				archetype.hit_anim, archetype.death_anim, archetype.basic_attack.animation]:
			_check("%s clip %s" % [id, clip], RigAnimations.has_clip(clip))
		_check("%s's attack is free" % id, archetype.basic_attack.magic_cost == 0.0)
	for clip in HeroPreview.PASTIMES:
		_check("character select clip %s" % clip, RigAnimations.has_clip(clip))
	_check("slot defaults start with the knight and differ per slot",
			ArchetypeDB.default_for_slot(0) == &"knight"
			and ArchetypeDB.default_for_slot(3) == &"mage")
	_check("stepping wraps round the heroes", ArchetypeDB.step(&"knight", -1) == &"archer"
			and ArchetypeDB.step(&"archer", 1) == &"knight"
			and ArchetypeDB.step(&"knight", 2) == &"thief")

	## A non-knight starts with its weapon on the first button and nothing on the second.
	var pid := PlayerRegistry.make_pid(1, 3)
	PlayerRegistry.add_entry(pid, &"archer")
	var archer := PlayerCharacter.new()
	add_child(archer)
	archer.configure(pid, ArchetypeDB.get_archetype(&"archer"))
	_check("the archer holds a bow and no shield",
			archer.gear == ([ItemDB.BOW] as Array[StringName]), str(archer.gear))
	_check("with the bow on the first button and the second empty",
			archer.hotkeys[0] == ItemDB.BOW and archer.hotkeys[1] == &"")
	_check("the bow is ready to fire", archer.item_ready(ItemDB.BOW))
	## Left alone, a hero exercises; anything at all stops it.
	archer.fidget_step(PlayerCharacter.FIDGET_AFTER - 0.5, false)
	_check("a hero standing still a moment is not exercising yet", archer.fidget == 0)
	archer.fidget_step(1.0, false)
	_check("left standing about, they start push-ups or sit-ups", archer.fidget in [1, 2]
			and PlayerCharacter.FIDGETS[archer.fidget] in ["sim/Push_Ups", "sim/Sit_Ups"])
	for clip in PlayerCharacter.FIDGETS:
		if clip != "":
			_check("exercise clip %s exists" % clip, RigAnimations.has_clip(clip))
	var first := archer.fidget
	archer.fidget_step(PlayerCharacter.FIDGET_SWITCH.y + 0.1, false)
	_check("and swap to the other after a while", archer.fidget != first and archer.fidget > 0)
	archer.fidget_step(0.016, true)
	_check("moving or pressing anything stops it at once", archer.fidget == 0)
	archer.fidget_step(PlayerCharacter.FIDGET_AFTER - 1.0, false)
	_check("and the wait starts over", archer.fidget == 0)
	PlayerRegistry.roster.erase(pid)
	PlayerRegistry.despawn(pid)
	archer.queue_free()


func _test_monsters() -> void:
	print("\n--- monsters")
	for id: StringName in MonsterDB.all_ids():
		var data := MonsterDB.get_monster(id)
		_check("%s model on disk" % id, ResourceLoader.exists(data.model_path), data.model_path)
		_check("%s knocks back" % id, data.knockback > 0.0)
		for clip in [data.idle_anim, data.walk_anim, data.attack_anim, data.death_anim]:
			_check("%s clip %s" % [id, clip], RigAnimations.has_clip(clip))
	_check("there is a rare monster",
			MonsterDB.get_monster(&"skeleton_mage").is_rare)


func _test_dragon_model() -> void:
	print("\n--- dragon")
	_check("the dragon model exists", ResourceLoader.exists(Dragon.MODEL_PATH))
	if not ResourceLoader.exists(Dragon.MODEL_PATH):
		return
	_check("and its licence travels with it", FileAccess.file_exists(
			"res://art/models/dragon_mattbas_LICENSE.txt"))
	var instance := (load(Dragon.MODEL_PATH) as PackedScene).instantiate()
	var skeleton := _find_skeleton(instance)
	_check("has a skeleton", skeleton != null)
	if skeleton != null:
		## Every bone the attack poses turn must exist by name: they are the interface.
		for bone_name: String in DragonAnimator.DRIVEN_BONES:
			_check("bone %s" % bone_name, skeleton.find_bone(bone_name) >= 0)
	var player := _find_player(instance)
	_check("has its own animations", player != null)
	if player != null:
		var names := ", ".join(player.get_animation_list())
		for wanted: String in [Dragon.ANIM_IDLE, Dragon.ANIM_WALK, Dragon.ANIM_FLY]:
			var found := false
			for clip: StringName in player.get_animation_list():
				found = found or String(clip).begins_with(wanted)
			_check("a %s loop" % wanted, found, names)
	var aabb := _combined_aabb(instance)
	var tall := aabb.size.y * Dragon.MODEL_SCALE
	var span := aabb.size.x * Dragon.MODEL_SCALE
	_check("stands 4-6 m tall", tall > 4.0 and tall < 6.5, "%.2f m" % tall)
	_check("wings 18-26 m across", span > 18.0 and span < 26.0, "%.2f m" % span)
	_check("feet on the origin plane", absf(aabb.position.y) < 0.05, "%.3f" % aabb.position.y)
	instance.free()
	## Its scales follow the season: pink, green, red, and its own blue in winter. Checked on the
	## palette read straight out of the model file, since a headless run has no texture data.
	var texture := _dragon_palette()
	_check("the dragon has a palette to paint", texture != null and not texture.is_empty())
	if texture != null and not texture.is_empty():
		var wanted := {Season.Kind.SPRING: 0.93, Season.Kind.SUMMER: 0.33, Season.Kind.FALL: 0.0}
		var names := {Season.Kind.SPRING: "pink", Season.Kind.SUMMER: "green",
				Season.Kind.FALL: "red"}
		for kind: Season.Kind in wanted:
			var result := _repainted(texture, Dragon.season_image(texture, kind), wanted[kind])
			_check("in %s the dragon's scales are %s" % [Season.NAMES[kind], names[kind]],
					result["scales"] > 0 and result["wrong"] == 0, str(result))
			_check("and its belly, mouth and eyes are untouched", result["moved"] == 0, str(result))
		_check("in winter it keeps its blue",
				(Dragon.SEASON_SCALES[Season.Kind.WINTER] as Array).is_empty())
	for clip: String in ["breath", "air_breath", "claw", "tail_sweep", "wing_flap", "roar", "death"]:
		_check("pose clip %s" % clip, DragonAnimator.duration(clip) > 0.5)
	for id: String in Dragon.ATTACKS:
		var spec: Dictionary = Dragon.ATTACKS[id]
		_check("%s lands inside its pose" % id,
				float(spec["hit_at"]) < DragonAnimator.duration(spec["clip"]))


func _find_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node
	for child in node.get_children():
		var found := _find_player(child)
		if found != null:
			return found
	return null


# --- world generation --------------------------------------------------------------------------

func _test_layout() -> void:
	print("\n--- map layout")
	var shape_ok := true
	var tiers_ok := true
	var sea_ok := true
	var detail := ""
	for world_seed in [1, 7, 4242, 99991, 123456789, 31, 2026, 555]:
		var plan := WorldGenerator.plan(world_seed)
		var cells: Array = plan["biomes"]
		var tiers: PackedInt32Array = plan["tiers"]
		if cells.size() != 16 or cells.count(&"mountain") != 1 or cells.count(&"town") != 1:
			shape_ok = false
			continue
		var mountain := cells.find(&"mountain")
		if not WorldGenerator._is_edge(mountain):
			shape_ok = false
		var sea := 0
		for index in 16:
			## The map steps down from the mountain: its own cell, then the ring touching it,
			## then everything beyond -- some of which, furthest out, drops to the sea.
			var distance := WorldGenerator._chebyshev(index, mountain)
			var tier := tiers[index]
			var expected := WorldGenerator.Tier.GROUND
			if distance == 0:
				expected = WorldGenerator.Tier.SUMMIT
			elif distance == 1:
				expected = WorldGenerator.Tier.HIGHLANDS
			if tier == WorldGenerator.Tier.SEA:
				sea += 1
				if distance < 3 or cells[index] != &"beach" or not WorldGenerator._is_edge(index):
					sea_ok = false
			elif tier != expected:
				tiers_ok = false
				detail = "seed %d cell %d" % [world_seed, index]
			if cells[index] == &"town" and tier != WorldGenerator.Tier.GROUND:
				tiers_ok = false
		if sea < 2 or sea > 4:
			sea_ok = false
			detail = "seed %d has %d sea chunks" % [world_seed, sea]
	_check("16 chunks with one mountain on an edge and one town", shape_ok)
	_check("tiers step down with distance from the mountain", tiers_ok, detail)
	_check("two to four of the furthest chunks are beach, on the coast", sea_ok, detail)
	_check("each tier is lower than the one inside it",
			WorldGenerator.base_level(WorldGenerator.Tier.SEA)
					< WorldGenerator.base_level(WorldGenerator.Tier.GROUND)
			and WorldGenerator.base_level(WorldGenerator.Tier.GROUND)
					< WorldGenerator.base_level(WorldGenerator.Tier.HIGHLANDS)
			and WorldGenerator.base_level(WorldGenerator.Tier.HIGHLANDS)
					< WorldGenerator.summit_level())
	_check("same seed gives the same layout",
			WorldGenerator.layout(4242) == WorldGenerator.layout(4242))
	_check("different seeds differ",
			WorldGenerator.layout(1) != WorldGenerator.layout(2))


## The boss fight's data: its moveset, the timings the animation and the damage share, and the
## platform it is fought on.
func _test_dragon_fight() -> void:
	print("\n--- dragon fight")

	## Each attack owns a band of ground, and together the bands must leave no gap where the
	## dragon simply has no answer -- that is what would let a party stand somewhere and win by
	## waiting.
	var covered_to := 0.0
	var bands: Array = []
	for id: String in Dragon.ATTACKS:
		bands.append(Dragon.ATTACKS[id])
	bands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["min_range"]) < float(b["min_range"]))
	var gapless := true
	for spec: Dictionary in bands:
		if float(spec["min_range"]) > covered_to + 0.01:
			gapless = false
		covered_to = maxf(covered_to, float(spec["max_range"]))
	_check("attack ranges leave no safe gap", gapless)
	_check("something reaches across the whole arena",
			covered_to >= WorldGenerator.arena_radius() * 1.5,
			"reach %.1f m, arena radius %.1f m" % [covered_to, WorldGenerator.arena_radius()])

	for id: String in Dragon.ATTACKS:
		var spec: Dictionary = Dragon.ATTACKS[id]
		_check("%s has an animation" % id, DragonAnimator.has(spec["clip"]))
		## The damage frame has to land inside the clip, or the attack either never resolves or
		## resolves after the animation has already finished.
		var length := DragonAnimator.duration(spec["clip"])
		_check("%s lands inside its animation" % id,
				float(spec["hit_at"]) > 0.0 and float(spec["hit_at"]) < length,
				"hit_at %.2f of %.2f s" % [spec["hit_at"], length])
		_check("%s knocks back" % id, float(spec["knockback"]) > 0.0)
		_check("%s does damage" % id, int(spec["damage"]) > 0)
		## A tell shorter than the wind-up on a player's own swing is not a tell.
		_check("%s telegraphs before it lands" % id, float(spec["hit_at"]) >= 0.4)

	_check("the tail sweep is the hardest shove",
			float(Dragon.ATTACKS["tail_sweep"]["knockback"])
			== _largest_knockback(), "tail %.0f" % Dragon.ATTACKS["tail_sweep"]["knockback"])
	_check("the tail hits behind the dragon", Dragon.ATTACKS["tail_sweep"]["behind"])
	_check("the breath cannot be used point blank",
			float(Dragon.ATTACKS["breath"]["min_range"]) > 0.0)
	_check("only the breath leaves fire",
			Dragon.ATTACKS["breath"].get("fire", false)
			and not Dragon.ATTACKS["claw"].get("fire", false))

	## Knockback has to be able to clear the platform edge, or "getting knocked off the
	## mountain" is a promise the numbers do not keep.
	var sweep: float = Dragon.ATTACKS["tail_sweep"]["knockback"]
	_check("the tail sweep can throw a player off the platform",
			sweep > WorldGenerator.arena_radius() * 0.9,
			"%.0f m/s against a %.0f m radius" % [sweep, WorldGenerator.arena_radius()])

	## Animation sampling: clips must start and end at rest, or an attack would snap the dragon
	## into its wind-up pose and leave it there.
	for clip_name in ["claw", "breath", "tail_sweep", "wing_flap", "roar"]:
		var start := DragonAnimator.sample(clip_name, 0.0)
		var finish := DragonAnimator.sample(clip_name, DragonAnimator.duration(clip_name))
		_check("%s starts at rest" % clip_name, start.is_empty() or _is_rest(start))
		_check("%s returns to rest" % clip_name, finish.is_empty() or _is_rest(finish))
	## Sampled at the coil and at the follow-through rather than in between: the tail passes
	## through neutral at the midpoint of the swing, so the middle is the one moment that proves
	## nothing.
	var coiled := DragonAnimator.sample("tail_sweep", 0.85)
	var whipped := DragonAnimator.sample("tail_sweep", 1.15)
	var coil := 0.0
	for bone in DragonAnimator.TAIL:
		coil += (coiled.get(bone, Quaternion.IDENTITY) as Quaternion).get_angle()
	_check("the tail coils before the sweep", coil > 1.0, "%.2f rad along the tail" % coil)
	## Opposite signs on the yaw: the tail has to travel through the arc behind the dragon
	## rather than merely twitching to one side.
	_check("the tail whips through to the other side",
			whipped.has("Tail4")
			and signf((coiled["Tail4"] as Quaternion).y) != signf((whipped["Tail4"] as Quaternion).y))
	_check("clips only pose bones the rig has",
			_poses_known_bones("tail_sweep") and _poses_known_bones("breath"))

	## The arena the generator carves has to be flat, or knockback stops against a step instead
	## of carrying someone over the edge.
	var mountain := WorldGenerator.heightmap(BiomeLibrary.get_biome(&"mountain"), _rng(4242)).heights
	var tiles := WorldGenerator.CHUNK_TILES
	var half := tiles / 2
	var platform_level := mountain[half * tiles + half]
	var flat := true
	for z in tiles:
		for x in tiles:
			var radial := Vector2(x - (tiles - 1) * 0.5, z - (tiles - 1) * 0.5).length()
			if radial <= WorldGenerator.ARENA_RADIUS_TILES \
					and mountain[z * tiles + x] != platform_level:
				flat = false
	_check("the summit arena is dead flat", flat)
	_check("the summit is the highest ground on the mountain",
			platform_level == _peak_level(mountain))
	_check("the arena is wide enough for a dragon and four players",
			WorldGenerator.arena_radius() >= 12.0,
			"%.0f m radius" % WorldGenerator.arena_radius())


func _largest_knockback() -> float:
	var best := 0.0
	for id: String in Dragon.ATTACKS:
		best = maxf(best, float(Dragon.ATTACKS[id]["knockback"]))
	return best


func _is_rest(pose: Dictionary) -> bool:
	for bone: String in pose:
		if (pose[bone] as Quaternion).get_angle() > 0.02:
			return false
	return true


func _poses_known_bones(clip_name: String) -> bool:
	for frame: Dictionary in DragonAnimator.clip(clip_name):
		for bone: String in frame["pose"]:
			## A pose can also shift the body and fan the wing fingers, which are not bones.
			if bone in [DragonAnimator.SHIFT, DragonAnimator.SPREAD, DragonAnimator.OPEN]:
				continue
			if not DragonAnimator.DRIVEN_BONES.has(bone):
				return false
	return true


func _peak_level(heights: PackedInt32Array) -> int:
	var peak := -999
	for level in heights:
		peak = maxi(peak, level)
	return peak


func _test_heightmaps() -> void:
	print("\n--- terrain")
	var biome := BiomeLibrary.get_biome(&"plains")
	var first := WorldGenerator.heightmap(biome, _rng(4242))
	var second := WorldGenerator.heightmap(biome, _rng(4242))
	_check("heightmaps are deterministic",
			first.heights == second.heights and first.slopes == second.slopes)
	_check("heightmap is the right size",
			first.heights.size() == WorldGenerator.CHUNK_TILES * WorldGenerator.CHUNK_TILES)

	## Chunk rims must sit at the chunk's own ground level or neighbouring chunks on the same
	## tier would not meet, and the party could not walk between them.
	var tiles := WorldGenerator.CHUNK_TILES
	var rim_ok := true
	var pits_ok := true
	var pit_detail := ""
	for id: StringName in BiomeLibrary.all_ids():
		var data := BiomeLibrary.get_biome(id)
		var terrain := WorldGenerator.heightmap(data, _rng(77))
		for i in tiles:
			for index in [i, (tiles - 1) * tiles + i, i * tiles, i * tiles + tiles - 1]:
				var x: int = index % tiles
				var z: int = index / tiles
				## Sides facing the open sea have nothing to meet and are allowed to fall away.
				if WorldGenerator._rim_to_neighbour(terrain, x, z) == 0 \
						and terrain.heights[index] != terrain.base_level:
					rim_ok = false
		## Pits are a deliberate handful in the biomes that ask for them, and absent elsewhere.
		var holes := 0
		for level in terrain.heights:
			if level == ChunkMesher.HOLE:
				holes += 1
		if (data.pit_count == 0 and holes > 0) or holes > data.pit_count * 25 \
				or (data.pit_count > 0 and holes == 0):
			pits_ok = false
			pit_detail = "%s has %d hole tiles for %d pits" % [id, holes, data.pit_count]
	_check("every biome's rim sits at its own ground level", rim_ok)
	_check("pits are rare and only where a biome asks for them", pits_ok, pit_detail)
	var pitted_biomes := 0
	for id: StringName in BiomeLibrary.all_ids():
		if BiomeLibrary.get_biome(id).pit_count > 0:
			pitted_biomes += 1
	_check("only a couple of biomes have pits at all", pitted_biomes <= 2, "%d" % pitted_biomes)

	var mountain := WorldGenerator.heightmap(BiomeLibrary.get_biome(&"mountain"), _rng(5))
	var peak := _peak_level(mountain.heights)
	_check("the mountain has a summit to climb", peak == WorldGenerator.summit_level(),
			"peak level %d" % peak)
	## The summit used to be unreachable on foot -- the playtest teleported there. It now has to
	## be walkable from the mountain's rim with no jump at all.
	var half := tiles / 2
	_check("the summit can be walked to from the mountain's rim",
			mountain.reach[half * tiles + half] == 1)
	_test_terraces_and_shrines()

	## Slopes. A ramp tile rises exactly one level across its length, which at 1.5 m over 2 m
	## is about 37 degrees -- inside the 50 degree limit a body can walk.
	var ramp_tiles := 0
	var ramp_ok := true
	for z in tiles:
		for x in tiles:
			if not mountain.is_slope(x, z):
				continue
			ramp_tiles += 1
			var low := INF
			var high := -INF
			for which in 4:
				low = minf(low, mountain.corner(x, z, which))
				high = maxf(high, mountain.corner(x, z, which))
			if not is_equal_approx(high - low, 1.0):
				ramp_ok = false
	## A ramp up every terrace for the road, and more round the mountain: at least two per
	## terrace on top of the road's one.
	var terraces := WorldGenerator.SUMMIT_RISE / WorldGenerator.TERRACE_RISE
	var ramps := ramp_tiles / WorldGenerator.MOUNTAIN_RAMP
	_check("the mountain has a road up and more ramps between its terraces",
			ramps >= terraces * 3, "%d ramps for %d terraces" % [ramps, terraces])
	## More than one way up: with the long ascent left out entirely, the terrace ramps alone
	## still reach the summit, on any seed.
	var unreachable := 0
	for seed in 12:
		var no_ascent := WorldGenerator.heightmap(BiomeLibrary.get_biome(&"mountain"), _rng(100 + seed), {
			"base": WorldGenerator.base_level(WorldGenerator.Tier.SUMMIT), "ascent_side": -1,
			"sides": PackedInt32Array([14, 14, 14, 14]),
		})
		if no_ascent.reach[half * tiles + half] != 1:
			unreachable += 1
	_check("the terrace ramps alone reach the summit, without the long ascent", unreachable == 0,
			"%d of 12 seeds cut off" % unreachable)
	_check("every ramp tile rises exactly one level", ramp_ok)
	var slope_degrees := rad_to_deg(atan(ChunkMesher.STEP_HEIGHT / ChunkMesher.TILE_SIZE))
	_check("ramps are shallow enough to walk", slope_degrees < 45.0, "%.0f degrees" % slope_degrees)

	## A chunk next to higher ground cuts a ramp up to it, its top flush with the border.
	var ground := WorldGenerator.base_level(WorldGenerator.Tier.GROUND)
	var high_ground := WorldGenerator.base_level(WorldGenerator.Tier.HIGHLANDS)
	var stepped := WorldGenerator.heightmap(BiomeLibrary.get_biome(&"forest"), _rng(21), {
		"base": ground, "ascent_side": -1,
		"sides": PackedInt32Array([high_ground, ground, TerrainData.MAP_EDGE, ground]),
	})
	var top_reached := false
	for lane in tiles:
		var index := lane * tiles + tiles - 1
		if stepped.is_slope(tiles - 1, lane) and stepped.reach[index] == 1 \
				and is_equal_approx(stepped.edge(tiles - 1, lane, 0).x, high_ground):
			top_reached = true
	_check("a ramp runs up to a higher neighbour and can be walked", top_reached)

	## The beach: dry sand, then a shore that slopes under the water rather than stepping.
	var beach := WorldGenerator.heightmap(BiomeLibrary.get_biome(&"beach"), _rng(8))
	var dry := 0
	var wet_reached := 0
	for index in tiles * tiles:
		if beach.heights[index] == beach.base_level:
			dry += 1
		elif beach.heights[index] < beach.base_level and beach.reach[index] == 1:
			wet_reached += 1
	_check("the beach has dry sand", dry > tiles * tiles / 5, "%d tiles" % dry)
	_check("the sea can be waded into from the sand", wet_reached > tiles * tiles / 5,
			"%d tiles" % wet_reached)
	_check("the sand stands above the water line and the shallows below it",
			ChunkMesher.height_to_world(beach.base_level) > WorldGenerator.SEA_SURFACE
			and ChunkMesher.height_to_world(beach.base_level - 1) < WorldGenerator.SEA_SURFACE)
	_check_deep_water(beach, "sea")

	## The lake: deep in the middle, ringed by shallows a level below the shore that slope up to
	## it, so it can be waded out of.
	var lake := WorldGenerator.heightmap(BiomeLibrary.get_biome(&"lake"), _rng(8))
	var middle := (tiles / 2) * tiles + tiles / 2
	_check("the lake's middle is deep water", lake.heights[middle] <= lake.base_level - 2
			and lake.deep[middle] == 1, "level %d against %d" % [lake.heights[middle], lake.base_level])
	var sloped := 0
	var shallows := 0
	for index in tiles * tiles:
		if lake.heights[index] == lake.base_level - 1 and lake.deep[index] == 0:
			shallows += 1
			if lake.slopes[index] == TerrainData.Slope.SMOOTH and lake.reach[index] == 1:
				sloped += 1
	_check("round it, shallows that slope up to the shore and are not deep", sloped > 40,
			"%d of %d shallow tiles" % [sloped, shallows])
	## Water over most of the chunk, islands in it, and a bridge out to each.
	var wet := 0
	for index in tiles * tiles:
		if lake.heights[index] < lake.base_level:
			wet += 1
	_check("the lake fills most of its chunk", wet > tiles * tiles * 0.4, "%d of %d tiles" % [wet, tiles * tiles])
	var islands_reached := lake.spans.size() > 0
	for span in lake.spans:
		islands_reached = islands_reached and lake.reach[span.y * tiles + span.x] == 1 \
				and lake.reach[span.w * tiles + span.z] == 1
	_check("islands in it, each reached over a bridge", lake.bridges.size() >= 2 and islands_reached,
			"%d bridges" % lake.bridges.size())
	## Across many maps: two chunks of it side by side, never touching the sea.
	var lake_problems := ""
	for world_seed in range(40):
		var plan := WorldGenerator.plan(world_seed)
		var cells: Array[int] = []
		for cell in 16:
			if plan["biomes"][cell] == &"lake":
				cells.append(cell)
				for other in 16:
					if plan["tiers"][other] == WorldGenerator.Tier.SEA and WorldGenerator._chebyshev(cell, other) <= 1:
						lake_problems += " seed %d: lake %d beside the sea;" % [world_seed, cell]
		if cells.size() != 2 or WorldGenerator._chebyshev(cells[0], cells[1]) != 1 \
				or WorldGenerator._side_towards(cells[0], cells[1]) < 0:
			lake_problems += " seed %d: lake in %s;" % [world_seed, str(cells)]
	_check("the lake fills two chunks side by side, with land between it and the sea (40 seeds)",
			lake_problems == "", lake_problems)
	_check_deep_water(lake, "lake")

	_test_walkable_world()


## Still water with a deep part: flagged deep where the bed is well under the surface, never
## walked into (it is a drop, not a slope), and with a hazard-free border round it.
func _check_deep_water(terrain: TerrainData, label: String) -> void:
	var deep := 0
	var walked_in := 0
	var too_shallow := 0
	for index in terrain.size * terrain.size:
		if terrain.deep[index] == 0:
			continue
		deep += 1
		if terrain.reach[index] == 1:
			walked_in += 1
		var x := index % terrain.size
		var z := index / terrain.size
		if terrain.surface_level(x, z) * ChunkMesher.STEP_HEIGHT > terrain.still_surface - 0.5:
			too_shallow += 1
	_check("the %s has deep water" % label, deep > 50, "%d tiles" % deep)
	_check("deep %s water is a step down, not walked into" % label, walked_in == 0,
			"%d deep tiles reachable on foot" % walked_in)
	_check("and too deep to stand in", too_shallow == 0, "%d" % too_shallow)


## The promise the whole terrain rework rests on: with no feather, no hookshot and no jump, a
## player can walk from the town to the dragon, to the beach, and into every chunk on the map.
func _test_walkable_world() -> void:
	var tiles := WorldGenerator.CHUNK_TILES
	var grid := WorldGenerator.GRID
	var failures := ""
	var seeds := [4242, 7, 99991, 31, 2026, 8, 1, 2, 3, 5, 11, 13, 17, 19, 23, 555, 808, 1234]
	for world_seed: int in seeds:
		var plan := WorldGenerator.plan(world_seed)
		var tiers: PackedInt32Array = plan["tiers"]
		var terrains: Array[TerrainData] = []
		for index in grid * grid:
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(world_seed) ^ (index * 2654435761)
			terrains.append(WorldGenerator.heightmap(BiomeLibrary.get_biome(plan["biomes"][index]),
					rng, WorldGenerator.context(tiers, index, plan["river"], plan["entrances"],
							plan["shape_seed"])))

		## Flood across the whole map from a tile on the town's rim.
		var town: int = plan["biomes"].find(&"town")
		var seen := PackedByteArray()
		seen.resize(grid * grid * tiles * tiles)
		var start := town * tiles * tiles + _first_rim_tile(terrains[town])
		seen[start] = 1
		var queue: Array[int] = [start]
		var head := 0
		while head < queue.size():
			var node := queue[head]
			head += 1
			var cell := node / (tiles * tiles)
			var tile := node % (tiles * tiles)
			var x := tile % tiles
			var z := tile / tiles
			var terrain := terrains[cell]
			for side in 4:
				var nx := x + ChunkMesher.NEIGHBOUR_DX[side]
				var nz := z + ChunkMesher.NEIGHBOUR_DZ[side]
				var next := -1
				if terrain.in_bounds(nx, nz):
					if terrain.can_walk(x, z, side):
						next = cell * tiles * tiles + nz * tiles + nx
				else:
					## Across a chunk border: the two edges have to meet at the same height.
					var other := WorldGenerator.neighbour_cell(cell, side)
					if other < 0:
						continue
					var ox := posmod(nx, tiles)
					var oz := posmod(nz, tiles)
					var beyond := terrains[other]
					if terrain.is_hole(x, z) or beyond.is_hole(ox, oz):
						continue
					## The river is deep; nobody wades across it from one chunk to the next.
					if terrain.is_water(x, z) or beyond.is_water(ox, oz):
						continue
					var mine := terrain.edge(x, z, side)
					var theirs := beyond.edge(ox, oz, (side + 2) % 4)
					if absf(mine.x - theirs.y) < 0.01 and absf(mine.y - theirs.x) < 0.01:
						next = other * tiles * tiles + oz * tiles + ox
				if next >= 0 and seen[next] == 0:
					seen[next] = 1
					queue.append(next)

		for index in grid * grid:
			var terrain := terrains[index]
			## Anything a chunk marks as walkable from its own rim -- which is where its large
			## chest and any spawn point go -- is reachable from town if its rim is.
			var rim_tile := _first_rim_tile(terrain)
			if seen[index * tiles * tiles + rim_tile] == 0:
				failures += " seed %d: chunk %d (%s) cannot be walked to;" % [
					world_seed, index, plan["biomes"][index]]
		var mountain: int = plan["biomes"].find(&"mountain")
		var half := tiles / 2
		if seen[mountain * tiles * tiles + half * tiles + half] == 0:
			failures += " seed %d: the dragon's arena cannot be walked to;" % world_seed
		var beach_found := false
		for index in grid * grid:
			if plan["biomes"][index] != &"beach":
				continue
			for tile in tiles * tiles:
				if terrains[index].heights[tile] < terrains[index].base_level \
						and seen[index * tiles * tiles + tile] == 1:
					beach_found = true
					break
		if not beach_found:
			failures += " seed %d: the sea cannot be walked into;" % world_seed
	_check("town to the dragon, the sea and every chunk, on foot with no jump (%d seeds)" % seeds.size(),
			failures.is_empty(), failures)


## A tile on the chunk's outer ring that sits at the chunk's ground level.
func _first_rim_tile(terrain: TerrainData) -> int:
	## Preferably on a side that meets a neighbour flush: that is where a chunk joins the map.
	var size := terrain.size
	for index in size * size:
		var x := index % size
		var z := index / size
		if terrain.heights[index] != terrain.base_level or terrain.reach[index] != 1 \
				or terrain.is_water(x, z):
			continue
		for side in 4:
			var on_side: bool = [x == size - 1, z == size - 1, x == 0, z == 0][side]
			if on_side and terrain.side_levels[side] == terrain.base_level:
				return index
	for index in terrain.size * terrain.size:
		if terrain.rim(index % terrain.size, index / terrain.size) == 0 \
				and terrain.heights[index] == terrain.base_level and terrain.reach[index] == 1:
			return index
	return 0


## The mountain's terraces, one per dungeon, and each dungeon's shrine on its own.
func _test_terraces_and_shrines() -> void:
	_check("the mountain has a terrace for every dungeon",
			WorldGenerator.TERRACES == Dungeon.IDS.size(),
			"%d terraces, %d dungeons" % [WorldGenerator.TERRACES, Dungeon.IDS.size()])
	var mountain := WorldGenerator.heightmap(BiomeLibrary.get_biome(&"mountain"), _rng(5))
	var thin := ""
	for terrace in range(1, WorldGenerator.TERRACES + 1):
		var level := mountain.base_level + terrace * WorldGenerator.TERRACE_RISE
		var count := 0
		for index in mountain.heights.size():
			if mountain.heights[index] == level and mountain.slopes[index] == TerrainData.Slope.FLAT:
				count += 1
		## A ring two tiles deep round the mountain, give or take what the ramps take.
		if count < 150:
			thin += " %d: %d tiles;" % [terrace, count]
	_check("each terrace is its own ring round the mountain", thin == "", thin)

	var misplaced := ""
	for world_seed in [3, 17, 42]:
		var plan := WorldGenerator.plan(world_seed)
		var cell: int = (plan["biomes"] as Array).find(&"mountain")
		var chunk := Chunk.new()
		add_child(chunk)
		chunk.build(cell, &"mountain", _rng(world_seed * 100 + cell),
				WorldGenerator.context(plan["tiers"], cell, plan["river"], plan["entrances"],
						plan["shape_seed"]))
		if chunk.shrines.size() != Dungeon.IDS.size():
			misplaced += " seed %d: %d shrines;" % [world_seed, chunk.shrines.size()]
		for terrace in chunk.shrines.size():
			var shrine := chunk.shrines[terrace]
			var tile := Vector2i(floori(shrine.position.x / ChunkMesher.TILE_SIZE),
					floori(shrine.position.z / ChunkMesher.TILE_SIZE))
			var level := chunk.terrain.base_level + (terrace + 1) * WorldGenerator.TERRACE_RISE
			var at := tile.y * chunk.terrain.size + tile.x
			if shrine.dungeon_id != Dungeon.IDS[terrace] or chunk.terrain.heights[at] != level \
					or chunk.terrain.reserved[at] == 1 or chunk.terrain.reach[at] == 0:
				misplaced += " seed %d: %s at %s;" % [world_seed, shrine.dungeon_id, tile]
		chunk.free()
	_check("a shrine per dungeon, in order up the terraces, clear of the ramps", misplaced == "",
			misplaced)

	## Dark until its dungeon's guardian is beaten -- the big chest unlocked -- then lit.
	var dungeon := Dungeon.new()
	dungeon.dungeon_id = &"well"
	dungeon.add_to_group(Dungeon.GROUP)
	add_child(dungeon)
	dungeon.big_chest = TreasureChest.new()
	dungeon.add_child(dungeon.big_chest)
	dungeon.big_chest.lock()
	var shrine := MountainShrine.new()
	shrine.setup(&"well")
	add_child(shrine)
	var dark := not shrine.is_beaten()
	dungeon.big_chest.unlock_quietly()
	_check("a shrine lights once its dungeon's guardian is beaten", dark and shrine.is_beaten())
	shrine.free()
	dungeon.free()


func _test_mesher() -> void:
	print("\n--- mesher")
	var biome := BiomeLibrary.get_biome(&"forest")
	var heights := WorldGenerator.heightmap(biome, _rng(9))
	var mesh := ChunkMesher.build(heights, biome, _rng(9))
	_check("mesh has geometry", mesh != null and mesh.get_surface_count() == 1)
	if mesh == null or mesh.get_surface_count() == 0:
		return
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	_check("vertices are coloured per biome", colors.size() == vertices.size())
	_check("chunk is one chunk wide",
			mesh.get_aabb().size.x <= WorldGenerator.CHUNK_SIZE + 0.01)
	_check("collision shape builds", mesh.create_trimesh_shape() != null)
	## One step of elevation is a hop; two is not. If this drifts, the platforming changes
	## character without anyone touching the movement code.
	var jump_apex := (10.5 * 10.5) / (2.0 * 24.0)
	_check("one step is jumpable, two is not",
			ChunkMesher.STEP_HEIGHT < jump_apex and ChunkMesher.STEP_HEIGHT * 3.0 > jump_apex,
			"apex %.2f m, step %.2f m" % [jump_apex, ChunkMesher.STEP_HEIGHT])


## The smoothed cliffs: straight ones stay put, corners and staircases round off, and the drawn
## ground matches TerrainData.surface_at with no gaps in it.
func _test_autotiles() -> void:
	print("\n--- autotiled cliffs")
	const N := 16

	## A lone 3x3 plateau: its straight cliffs stay on their tile edges, its corners round off --
	## further in than the old one-quadrant arcs reached.
	var plateau := TerrainData.new(N, 0)
	for z in range(4, 7):
		for x in range(4, 7):
			plateau.heights[z * N + x] = 1
	plateau.bake()
	_check("a straight cliff stays on its tile edge",
			is_equal_approx(plateau.surface_at(5.5, 3.97), 0.0)
			and is_equal_approx(plateau.surface_at(5.5, 4.03), 1.0)
			and is_equal_approx(plateau.surface_at(6.97, 5.5), 1.0)
			and is_equal_approx(plateau.surface_at(7.03, 5.5), 0.0))
	_check("a plateau's corners are rounded off",
			is_equal_approx(plateau.surface_at(4.2, 4.2), 0.0)
			and is_equal_approx(plateau.surface_at(6.8, 6.8), 0.0)
			and is_equal_approx(plateau.surface_at(4.5, 4.5), 1.0)
			and is_equal_approx(plateau.surface_at(5.5, 5.5), 1.0))

	## A 3x3 pit: its inner corners are filled in.
	var pit := TerrainData.new(N, 1)
	for z in range(4, 7):
		for x in range(4, 7):
			pit.heights[z * N + x] = 0
	pit.bake()
	_check("a pit's corners are filled",
			is_equal_approx(pit.surface_at(4.2, 4.2), 1.0)
			and is_equal_approx(pit.surface_at(5.5, 5.5), 0.0)
			and is_equal_approx(pit.surface_at(5.5, 4.03), 0.0))

	## A diagonal staircase comes out as one sloping cliff, through the middle of its steps.
	var stairs := TerrainData.new(N, 0)
	for z in N:
		for x in N:
			if x + z <= N - 2:
				stairs.heights[z * N + x] = 1
	stairs.bake()
	var straight := true
	for i in range(4, N - 5):
		for along: float in [float(i), i + 0.5]:
			var line := N - 0.5 - along
			straight = straight and is_equal_approx(stairs.surface_at(along, line - 0.3), 1.0) \
					and is_equal_approx(stairs.surface_at(along, line + 0.3), 0.0)
	_check("a diagonal staircase is smoothed into one sloping cliff", straight)

	## Ramps, pits, the river and reserved tiles keep square corners.
	for kind in ["ramp", "hole", "river", "reserved"]:
		var spoiled := TerrainData.new(N, 0)
		for z in range(4, 7):
			for x in range(4, 7):
				spoiled.heights[z * N + x] = 1
		var at := 3 * N + 3
		match kind:
			"ramp":
				spoiled.slopes[at] = TerrainData.Slope.RISE_PX
			"hole":
				spoiled.heights[at] = ChunkMesher.HOLE
			"river":
				spoiled.water[at] = 1
			"reserved":
				spoiled.reserved[at] = 1
		spoiled.bake()
		_check("a corner touching a %s is left square" % kind,
				is_equal_approx(spoiled.surface_at(4.03, 4.03), 1.0)
				and is_equal_approx(spoiled.surface_at(6.8, 6.8), 0.0))

	## The drawn ground: everything at once, built into a mesh and probed from above.
	var mixed := TerrainData.new(N, 1)
	for z in N:
		for x in N:
			var level := 1
			if x + z <= 9:
				level = 2
			if x >= 10 and z >= 10 and x <= 13 and z <= 13:
				level = 0
			if x == 11 and z == 3:
				level = 3
			mixed.heights[z * N + x] = level
	mixed.slopes[6 * N + 12] = TerrainData.Slope.RISE_NX
	mixed.bake()
	var mesh := ChunkMesher.build(mixed, BiomeLibrary.get_biome(&"plains"), _rng(5))
	var arrays := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var buckets := {}
	var top_area := 0.0
	var wrong_facing := 0
	for i in range(0, vertices.size(), 3):
		var a := vertices[i]
		var b := vertices[i + 1]
		var c := vertices[i + 2]
		var face := (b - a).cross(c - a)
		## Godot draws clockwise faces: the geometric normal points away from the viewer.
		if face.length() > 0.0001 and face.normalized().dot(normals[i]) > -0.9:
			wrong_facing += 1
		if normals[i].y < 0.5:
			continue
		top_area += absf(face.y) * 0.5
		var lo := Vector2i(floori(minf(a.x, minf(b.x, c.x)) / 2.0), floori(minf(a.z, minf(b.z, c.z)) / 2.0))
		var hi := Vector2i(floori(maxf(a.x, maxf(b.x, c.x)) / 2.0 - 0.0001), floori(maxf(a.z, maxf(b.z, c.z)) / 2.0 - 0.0001))
		for bz in range(lo.y, hi.y + 1):
			for bx in range(lo.x, hi.x + 1):
				var key := Vector2i(bx, bz)
				if not buckets.has(key):
					buckets[key] = []
				(buckets[key] as Array).append(i)
	var full := float(N * N) * ChunkMesher.TILE_SIZE * ChunkMesher.TILE_SIZE
	_check("the ground covers the chunk exactly once", absf(top_area - full) < 0.5,
			"%.2f of %.2f m2" % [top_area, full])
	_check("every face is wound to face out", wrong_facing == 0, "%d faces" % wrong_facing)
	var misses := 0
	var off := 0
	var probe_rng := _rng(77)
	for _probe in 1500:
		var px := probe_rng.randf_range(0.01, N * 2.0 - 0.01)
		var pz := probe_rng.randf_range(0.01, N * 2.0 - 0.01)
		var expected := mixed.surface_at(px / 2.0, pz / 2.0) * ChunkMesher.STEP_HEIGHT
		var best := -INF
		for i: int in buckets.get(Vector2i(floori(px / 2.0), floori(pz / 2.0)), []):
			var hit: Variant = Geometry3D.ray_intersects_triangle(Vector3(px, 50.0, pz), Vector3.DOWN,
					vertices[i], vertices[i + 1], vertices[i + 2])
			if hit != null:
				best = maxf(best, (hit as Vector3).y)
		if best == -INF:
			misses += 1
		elif absf(best - expected) > 0.02:
			off += 1
	_check("no gaps in the drawn ground", misses == 0, "%d of 1500 probes fell through" % misses)
	_check("the drawn ground matches surface_at", off == 0, "%d of 1500 probes off" % off)
	_check("the reshaped ground still builds a collider", mesh.create_trimesh_shape() != null)

	## A real chunk, the busiest kind: how long it takes and how big it comes out.
	var mountain := BiomeLibrary.get_biome(&"mountain")
	var heights := WorldGenerator.heightmap(mountain, _rng(4))
	var started := Time.get_ticks_usec()
	var built := ChunkMesher.build(heights, mountain, _rng(4))
	var took := (Time.get_ticks_usec() - started) / 1000.0
	var triangles := built.surface_get_array_len(0) / 3
	print("        mountain chunk: %d triangles in %.0f ms" % [triangles, took])
	_check("a mountain chunk stays a manageable size", triangles < 60000, "%d triangles" % triangles)


## Ledges: stone lips along some cliff tops that nobody can walk, jump or be knocked off.
func _test_ledges() -> void:
	print("\n--- ledges")
	## Where the generator puts them, over a spread of real chunks.
	var ledged := 0
	var bad_footing := 0
	var trapped := 0
	for world_seed in [1, 2, 3, 5, 8]:
		for biome_id in [&"plains", &"fields", &"forest", &"temple", &"desert", &"mountain"]:
			var biome := BiomeLibrary.get_biome(biome_id)
			var terrain := WorldGenerator.heightmap(biome, _rng(world_seed * 31 + biome_id.length()))
			var size := terrain.size
			var half := (size - 1) * 0.5
			for index in size * size:
				if terrain.ledge[index] == 0:
					continue
				ledged += 1
				var x := index % size
				var z := index / size
				if terrain.water[index] == 1 or terrain.deep[index] == 1 or terrain.reserved[index] == 1 \
						or terrain.slopes[index] != 0 or terrain.is_hole(x, z) or terrain.rim(x, z) == 0 \
						or (biome_id == &"mountain" and Vector2(x - half, z - half).length() \
						<= WorldGenerator.ARENA_RADIUS_TILES):
					bad_footing += 1
			## High ground that can only be jumped up to keeps an open cliff top to jump up at.
			var seen := PackedByteArray()
			seen.resize(size * size)
			for start in size * size:
				if seen[start] == 1 or terrain.reach[start] == 1 or terrain.ledge[start] == 0:
					continue
				var queue: Array[int] = [start]
				seen[start] = 1
				var head := 0
				var open := false
				while head < queue.size():
					var at := queue[head]
					head += 1
					var x := at % size
					var z := at / size
					if terrain.ledge[at] == 0 and WorldGenerator._over_cliff(terrain, x, z):
						open = true
					for side in 4:
						if terrain.can_walk(x, z, side):
							var next := (z + ChunkMesher.NEIGHBOUR_DZ[side]) * size + x + ChunkMesher.NEIGHBOUR_DX[side]
							if seen[next] == 0:
								seen[next] = 1
								queue.append(next)
				if not open:
					trapped += 1
	_check("some cliffs carry ledges", ledged > 100, "%d ledged tiles" % ledged)
	_check("ledges keep off pits, water, ramps, the rim and the arena", bad_footing == 0,
			"%d misplaced" % bad_footing)
	_check("high ground keeps a gap to jump up at", trapped == 0, "%d sealed off" % trapped)

	## A ledge in use: a plateau with one side ledged, built for real.
	const N := 12
	var plateau := TerrainData.new(N, 0)
	plateau.reach.fill(1)
	for z in range(3, 9):
		for x in range(3, 9):
			plateau.heights[z * N + x] = 1
	for z in range(3, 9):
		plateau.ledge[z * N + 8] = 1
	plateau.bake()
	var segments: Array = []
	ChunkMesher.build(plateau, BiomeLibrary.get_biome(&"plains"), _rng(2), segments)
	var only_east := not segments.is_empty()
	for segment: Array in segments:
		## Every piece on the ledged column of tiles (x = 8, from 16 m), never the open sides.
		only_east = only_east and ((segment[0] as Vector2).x >= 15.99 or (segment[1] as Vector2).x >= 15.99)
	_check("only the ledged side gets a lip", only_east, "%d pieces" % segments.size())
	## The pieces join into one curve that bends gently round the plateau's rounded corners.
	var paths := ChunkMesher.ledge_paths(segments)
	var sharpest := 0.0
	for path: Array in paths:
		var points: PackedVector2Array = path[0]
		for i in range(1, points.size() - 1):
			sharpest = maxf(sharpest, absf((points[i] - points[i - 1]).angle_to(points[i + 1] - points[i])))
	_check("a ledge's pieces join into one smooth lip", paths.size() == 1 and rad_to_deg(sharpest) < 20.0,
			"%d paths, sharpest bend %.0f degrees" % [paths.size(), rad_to_deg(sharpest)])
	_check("the lips draw", ChunkMesher.build_ledges(paths, BiomeLibrary.get_biome(&"plains")) != null)
	var guard := StaticBody3D.new()
	guard.collision_layer = Combatant.LAYER_LEDGE
	guard.collision_mask = 0
	var guard_shape := CollisionShape3D.new()
	guard_shape.shape = ChunkMesher.ledge_shape(ChunkMesher.ledge_paths(segments))
	guard.add_child(guard_shape)
	add_child(guard)
	var body := CharacterBody3D.new()
	Combatant.setup_body(body, 0.4, 1.6)
	add_child(body)
	var top := ChunkMesher.STEP_HEIGHT
	## Walking east off the ledged side is stopped; west off the open side is not.
	body.global_position = Vector3(16.0, top + 0.9, 12.0)
	_check("a ledge stops anyone walking off it", body.test_move(body.global_transform, Vector3(3.0, 0.0, 0.0)))
	_check("a ledge stops a jump or knockback over it",
			body.test_move(body.global_transform, Vector3(3.0, 2.5, 0.0)))
	body.global_position = Vector3(8.0, top + 0.9, 12.0)
	_check("an open cliff top can still be stepped off",
			not body.test_move(body.global_transform, Vector3(-3.0, 0.0, 0.0)))
	var rock := PhysicsRayQueryParameters3D.create(Vector3(16.0, top + 1.0, 12.0), Vector3(20.0, top + 1.0, 12.0))
	rock.collision_mask = Combatant.LAYER_WORLD | Combatant.LAYER_SCENERY | Combatant.LAYER_COMBATANT
	_check("thrown things pass over a ledge", body.get_world_3d().direct_space_state.intersect_ray(rock).is_empty())
	body.queue_free()
	guard.queue_free()


# --- combat ----------------------------------------------------------------------------------

## The cliff round the world and the open sea, on a map with two beach chunks at one corner.
func _test_world_edge() -> void:
	var layout: Array = []
	var terrains: Array[TerrainData] = []
	for index in WorldGenerator.GRID * WorldGenerator.GRID:
		layout.append(&"beach" if index in [0, 1] else &"plains")
		terrains.append(TerrainData.new(WorldGenerator.CHUNK_TILES, 1 if index in [0, 1] else 6))
		terrains[index].bake()
	var boundary := WorldBoundary.new()
	add_child(boundary)
	boundary.build(layout, terrains, 5)
	var count := WorldGenerator.GRID * 4
	var seas := 0
	for stretch in count:
		seas += 1 if boundary._is_sea(stretch) else 0
	## The corner chunk faces out twice.
	_check("only the beach's edges are open sea", seas == 3)
	var runs := boundary._runs()
	_check("the cliff is one run round the rest", runs.size() == 1 and runs[0][1] - runs[0][0] == count - 3)
	var faces := PackedVector3Array()
	for body in boundary.find_children("CliffBody*", "StaticBody3D", true, false):
		faces.append_array(((body.get_child(0) as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces())
	## Straight out from the map at every place along it: rock at the land's edge, none at the sea's.
	var open := 0
	var shut := 0
	for stretch in count:
		for k in 8:
			var at := WorldBoundary.edge_at((stretch + (k + 0.5) / 8.0) * WorldGenerator.CHUNK_SIZE)
			var from := Vector3(at[0].x, 12.0, at[0].y) - Vector3(at[1].x, 0.0, at[1].y) * 3.0
			var way := Vector3(at[1].x, 0.0, at[1].y) * 7.0
			var hit := false
			for i in range(0, faces.size(), 3):
				if Geometry3D.segment_intersects_triangle(from, from + way, faces[i], faces[i + 1], faces[i + 2]) != null:
					hit = true
					break
			if boundary._is_sea(stretch):
				shut += 1 if hit else 0
			else:
				open += 0 if hit else 1
	_check("the cliff has no gaps", open == 0, "%d" % open)
	_check("no cliff stands in the sea's way", shut == 0, "%d" % shut)
	var reach := 0.0
	for sheet in boundary.find_children("Sea_*", "MeshInstance3D", true, false):
		var box := (sheet as MeshInstance3D).transform * (sheet as MeshInstance3D).get_aabb()
		reach = maxf(reach, box.end.x)
	_check("the sea reaches past the far plane", reach > 4000.0)
	boundary.queue_free()


## The walls that stop players leaving the world, and the caps sealing the bottom of every pit.
func _test_boundary_and_voids() -> void:
	print("\n--- world edges")

	## The walls round the map: invisible, solid, and taller than anything that could carry a
	## body over them -- the summit and a knockback off it included.
	var summit := ChunkMesher.height_to_world(WorldGenerator.summit_level())
	_check("the boundary walls stand well over the mountain", WorldBoundary.top() > summit + 30.0,
			"walls %.0f m, summit %.0f m" % [WorldBoundary.top(), summit])
	var boundary := WorldBoundary.new()
	add_child(boundary)
	boundary.build()
	var walls := boundary.get_node_or_null("Walls") as StaticBody3D
	_check("the boundary is solid on all four sides", walls != null
			and walls.get_child_count() == WorldGenerator.GRID * 4)
	var drawn := 0
	for node in boundary.find_children("*", "MeshInstance3D", true, false):
		drawn += 1
	_check("with no map the boundary draws nothing", drawn == 0)
	boundary.queue_free()
	_test_world_edge()

	## Void caps. A pitted biome must produce them; a flat one must not waste a mesh on nothing.
	var pitted := WorldGenerator.heightmap(BiomeLibrary.get_biome(&"temple"), _rng(11))
	var caps := ChunkMesher.build_void_caps(pitted.heights, WorldGenerator.CHUNK_TILES)
	_check("pits get a floor", caps != null)
	if caps != null:
		var cap_box := caps.get_aabb()
		## Level with the bottom of the pit walls, so the shaft is closed rather than merely
		## having something floating in it.
		_check("the floor sits at the bottom of the shaft",
				absf(cap_box.position.y - ChunkMesher.height_to_world(ChunkMesher.VOID_DEPTH)) < 0.01,
				"%.2f m" % cap_box.position.y)
		_check("the floor is below all playable ground",
				cap_box.end.y < 0.01, "%.2f m" % cap_box.end.y)

	var town := WorldGenerator.heightmap(BiomeLibrary.get_biome(&"town"), _rng(3)).heights
	_check("a chunk with no pits gets no floor",
			ChunkMesher.build_void_caps(town, WorldGenerator.CHUNK_TILES) == null)

	## The cap must never end up in the terrain mesh, because that mesh is what the collider is
	## generated from -- a floor welded in turns every pit into something you land on, and the
	## whole knockback-off-a-ledge design stops working. The pit *walls* do legitimately reach
	## that depth, so the test looks for an upward-facing surface rather than for the depth.
	var terrain := ChunkMesher.build(pitted, BiomeLibrary.get_biome(&"temple"), _rng(11))
	var arrays := terrain.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var floor_depth := ChunkMesher.height_to_world(ChunkMesher.VOID_DEPTH)
	var standable_in_pit := 0
	for i in vertices.size():
		if absf(vertices[i].y - floor_depth) < 0.05 and normals[i].y > 0.5:
			standable_in_pit += 1
	_check("nothing standable exists at the bottom of a pit", standable_in_pit == 0,
			"%d upward-facing vertices at %.1f m" % [standable_in_pit, floor_depth])
	## And the cap itself must be the thing that is upward-facing, or it would not be visible
	## looking down the shaft.
	var cap_arrays := caps.surface_get_arrays(0)
	var cap_normals: PackedVector3Array = cap_arrays[Mesh.ARRAY_NORMAL]
	_check("the void floor faces upwards", cap_normals.size() > 0 and cap_normals[0].y > 0.5,
			str(cap_normals[0]) if cap_normals.size() > 0 else "none")


## Distance culling. The rules have to be generous enough that nothing switches off while it
## could still matter to a player, and the sleep condition has to be safe for a body that is
## still moving.
func _test_culling() -> void:
	print("\n--- culling")

	## Monsters must stay awake well past the range at which they would notice a player, or one
	## would freeze just as the party walked into its aggro radius.
	var widest_aggro := 0.0
	for id: StringName in MonsterDB.all_ids():
		widest_aggro = maxf(widest_aggro, MonsterDB.get_monster(id).aggro_range)
	_check("monsters stay awake beyond their own aggro range",
			Culling.MONSTER_ACTIVE_RANGE > widest_aggro + 20.0,
			"active %.0f m, widest aggro %.0f m" % [Culling.MONSTER_ACTIVE_RANGE, widest_aggro])
	_check("monsters are drawn further than they are simulated",
			Culling.MONSTER_VISIBLE_RANGE > Culling.MONSTER_ACTIVE_RANGE)
	## A dragon 60 m away on its platform still has to be visible from the climb.
	_check("props are drawn far enough to fill the middle distance",
			Culling.PROP_BASE_RANGE >= 80.0)
	_check("draw distance fades rather than pops", Culling.FADE_MARGIN > 5.0)

	var mesh := MeshInstance3D.new()
	add_child(mesh)
	Culling.apply_prop_range(mesh, 2.4)
	var big := mesh.visibility_range_end
	Culling.apply_prop_range(mesh, 0.4)
	_check("bigger props stay visible longer", big > mesh.visibility_range_end,
			"%.0f m vs %.0f m" % [big, mesh.visibility_range_end])
	_check("small props stop casting shadows",
			mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	mesh.queue_free()

	## The world has one floor, shared by everything that can fall off it.
	_check("the kill height is below every playable surface",
			Combatant.KILL_HEIGHT < ChunkMesher.height_to_world(ChunkMesher.VOID_DEPTH),
			"kill %.1f m, pit floor %.1f m" % [Combatant.KILL_HEIGHT,
					ChunkMesher.height_to_world(ChunkMesher.VOID_DEPTH)])


## Right-button free-look.
func _test_camera_look() -> void:
	print("\n--- camera look")
	var rig := PlayerCamera.new()
	add_child(rig)

	var before := rig.yaw
	rig.apply_mouse_look(Vector2(100.0, 0.0))
	_check("dragging horizontally turns the camera", not is_equal_approx(rig.yaw, before))
	## Same direction as the Z/C keys, so the two controls do not fight each other.
	_check("dragging right turns the same way as E", rig.yaw < before)

	rig.pitch = 40.0
	rig.apply_mouse_look(Vector2(0.0, 60.0))
	_check("dragging vertically tilts the camera", rig.pitch > 40.0)
	for _i in 40:
		rig.apply_mouse_look(Vector2(0.0, 500.0))
	_check("tilt is clamped downward", rig.pitch <= PlayerCamera.MAX_PITCH, "%.1f deg" % rig.pitch)
	for _i in 40:
		rig.apply_mouse_look(Vector2(0.0, -500.0))
	_check("tilt is clamped upward", rig.pitch >= PlayerCamera.MIN_PITCH, "%.1f deg" % rig.pitch)

	rig.snap_to(PlayerCamera.Preset.OVERHEAD)
	for _i in 120:
		rig._swing(1.0 / 60.0)
	_check("the camera swings to its overhead position", is_zero_approx(rig.yaw)
			and is_equal_approx(rig.pitch, PlayerCamera.OVERHEAD_PITCH))
	rig.snap_to(PlayerCamera.Preset.BEHIND)
	rig._swing(1.0 / 60.0)
	rig.apply_mouse_look(Vector2(10.0, 0.0))
	var held := rig.pitch
	rig._swing(1.0 / 60.0)
	_check("turning it by hand stops a swing part way", is_equal_approx(rig.pitch, held))
	rig.queue_free()


func _test_combat_math() -> void:
	print("\n--- combat")
	var victim := Combatant.new()
	victim.max_health = 12
	add_child(victim)
	victim.global_position = Vector3(5, 0, 0)

	victim.take_damage(3, Vector3.ZERO, 10.0, 0.5)
	_check("damage lands", victim.health == 9, "health %d" % victim.health)
	_check("knockback pushes away from the source", victim.velocity.x > 0.0,
			str(victim.velocity))
	_check("knockback lifts", victim.velocity.y > 0.0)
	_check("knockback locks out input briefly", victim.knockback_time > 0.0)

	## A hit from exactly on top has no horizontal direction to work with; it must still shove
	## rather than silently swallowing the knockback.
	var overhead := Combatant.new()
	add_child(overhead)
	overhead.take_damage(1, overhead.global_position, 8.0, 0.3)
	_check("a hit from directly above still knocks back",
			Vector2(overhead.velocity.x, overhead.velocity.z).length() > 0.1)

	victim.take_damage(20, Vector3.ZERO, 1.0, 0.0)
	_check("health floors at zero", victim.health == 0)
	_check("death is registered", victim.is_dead)
	victim.take_damage(5, Vector3.ZERO, 1.0, 0.0)
	_check("the dead take no further damage", victim.health == 0)

	var heavy := Combatant.new()
	heavy.knockback_resistance = 0.5
	add_child(heavy)
	heavy.global_position = Vector3(2, 0, 0)
	heavy.take_damage(1, Vector3.ZERO, 10.0, 0.0)
	_check("resistance reduces the shove", absf(heavy.velocity.x - 5.0) < 0.01,
			"vx %.2f" % heavy.velocity.x)

	## Faction and group membership must not be able to drift apart. Bodies are added to the
	## tree and configured afterwards, so _ready() files them under the default faction; when a
	## later `faction = PLAYER` did not move them, every player sat in the "monsters" group.
	## Nothing looked broken -- but no monster attack could find a player to hit, and players
	## became legal targets for each other.
	var late := Combatant.new()
	add_child(late)
	_check("a body defaults to the monster group", late.is_in_group("monsters"))
	late.faction = Combatant.Faction.PLAYER
	_check("changing faction moves it to the player group", late.is_in_group("players"))
	_check("changing faction takes it out of the old group", not late.is_in_group("monsters"))

	var beast := Combatant.new()
	add_child(beast)
	var ally := Combatant.new()
	ally.faction = Combatant.Faction.PLAYER
	add_child(ally)
	_check("a monster is hostile to a player", beast.is_hostile_to(late))
	_check("a monster is not hostile to another monster", not beast.is_hostile_to(_a_monster()))
	_check("a player is not hostile to another player", not late.is_hostile_to(ally))

	## The resolver must agree, even if a group is ever wrong again.
	## Well inside a skeleton's 2.4 m reach, so the check is about who is a legal target rather
	## than about range.
	late.global_position = Vector3(0, 0, -1.8)
	ally.global_position = Vector3(0, 0, -1.8)
	beast.global_position = Vector3.ZERO
	var swing := AbilityDB.get_ability(&"skeleton_slash")
	var forward := Vector3(0, 0, -1)
	var monster_finds := CombatResolver.arc_targets(get_tree(), beast, Vector3.ZERO, forward, swing)
	_check("a monster's attack can reach a player", monster_finds.has(late))
	var friendly := CombatResolver.arc_targets(get_tree(), late, Vector3.ZERO, forward, swing)
	_check("a player's attack catches another player too", friendly.has(ally)
			and late.can_hit(ally) and not late.can_hit(late))
	_check("but auto-aim still only picks enemies", not late.is_hostile_to(ally))
	for body in [late, beast, ally]:
		body.queue_free()

	## Bodies must not be able to carry each other. Two characters overlapping used to feed each
	## other velocity through move_and_slide's moving-platform handling, doubling it every frame
	## until a player was launched to 230 km up and could never fall back into the world.
	var body := Combatant.new()
	Combatant.setup_body(body, 0.4, 1.6)
	add_child(body)
	_check("characters and terrain are on different layers",
			Combatant.LAYER_COMBATANT != Combatant.LAYER_WORLD)
	_check("a character collides with terrain and other characters",
			body.collision_mask == (Combatant.LAYER_WORLD | Combatant.LAYER_COMBATANT
					| Combatant.LAYER_SCENERY | Combatant.LAYER_LEDGE))
	_check("scenery is on its own layer, so the camera can ignore it",
			Combatant.LAYER_SCENERY != Combatant.LAYER_WORLD
			and Combatant.LAYER_SCENERY != Combatant.LAYER_COMBATANT)
	_check("only static ground can carry a character",
			body.platform_floor_layers == Combatant.LAYER_WORLD)

	body.velocity = Vector3(0.0, 1565989.0, 0.0)
	body.clamp_speed()
	_check("a runaway velocity is contained", body.velocity.length() <= Combatant.MAX_SPEED,
			"%.0f m/s" % body.velocity.length())
	## The clamp must not be tight enough to blunt the hardest hit in the game.
	body.velocity = Vector3(0.0, float(Dragon.ATTACKS["tail_sweep"]["knockback"]), 0.0)
	var intended := body.velocity
	body.clamp_speed()
	_check("the hardest knockback survives the clamp", body.velocity.is_equal_approx(intended))
	body.queue_free()

	_check("every ability declares knockback or heals", _all_abilities_shove())
	_check("the sword is free to swing", ArchetypeDB.get_archetype(&"knight").basic_attack.magic_cost == 0.0
			and ArchetypeDB.get_archetype(&"knight").basic_attack.can_afford(0.0))

	victim.queue_free()
	overhead.queue_free()
	heavy.queue_free()


func _a_monster() -> Combatant:
	var beast := Combatant.new()
	add_child(beast)
	beast.queue_free()
	return beast


func _all_abilities_shove() -> bool:
	for id: StringName in AbilityDB.all_ids():
		var ability := AbilityDB.get_ability(id)
		if ability.damage > 0 and ability.knockback <= 0.0:
			return false
		if ability.damage == 0 and ability.heal == 0 and ability.knockback == 0.0:
			return false
	return true


## Reach against bodies of different sizes. This is the geometry that made the Archer and the
## Wizard unable to damage anything at all, and the dragon unhittable from outside its own
## collision capsule: hit tests measured to a combatant's origin, which sits at its feet, and
## treated every body as a dimensionless point.
func _test_reach() -> void:
	print("\n--- reach")
	var attacker := Combatant.new()
	attacker.faction = Combatant.Faction.PLAYER
	attacker.hit_radius = 0.42
	attacker.hit_height = 1.6
	add_child(attacker)
	attacker.global_position = Vector3.ZERO

	_check("hit centre is mid-body, not underfoot",
			absf(attacker.hit_centre().y - 0.8) < 0.001, str(attacker.hit_centre()))

	var skeleton := Combatant.new()
	skeleton.hit_radius = 0.45
	skeleton.hit_height = 1.7
	add_child(skeleton)

	## A 5.6 m dragon whose collision capsule is 2 m across: any melee reach shorter than that
	## radius is unusable, because the player cannot physically stand that close.
	var dragon := Combatant.new()
	dragon.hit_radius = 2.0
	dragon.hit_height = 5.0
	add_child(dragon)

	var swing := AbilityDB.get_ability(&"sword_swing")
	var forward := Vector3(0, 0, -1)

	skeleton.global_position = Vector3(0, 0, -2.5)
	_check("a swing reaches a skeleton just inside its range",
			CombatResolver.arc_targets(get_tree(), attacker, Vector3.ZERO, forward, swing).has(skeleton))
	skeleton.global_position = Vector3(0, 0, -8.0)
	_check("a swing does not reach across the chunk",
			not CombatResolver.arc_targets(get_tree(), attacker, Vector3.ZERO, forward, swing).has(skeleton))
	skeleton.global_position = Vector3(0, 0, 2.5)
	_check("a swing does not hit behind the attacker",
			not CombatResolver.arc_targets(get_tree(), attacker, Vector3.ZERO, forward, swing).has(skeleton))
	skeleton.global_position = Vector3(0, 0, -900.0)

	## The regression itself: standing outside a big target's capsule must still be in reach.
	dragon.global_position = Vector3(0, 0, -4.0)
	_check("a swing reaches a dragon from outside its collision capsule",
			CombatResolver.arc_targets(get_tree(), attacker, Vector3.ZERO, forward, swing).has(dragon),
			"melee range %.1f m, dragon radius %.1f m" % [swing.range, dragon.hit_radius])
	dragon.global_position = Vector3(0, 0, -9.0)
	_check("a dragon is not swingable from across the arena",
			not CombatResolver.arc_targets(get_tree(), attacker, Vector3.ZERO, forward, swing).has(dragon))

	## A tall target's mid-body sits metres above the attacker's; a fixed vertical gate rejected
	## it outright.
	dragon.global_position = Vector3(0, 0, -3.0)
	_check("a dragon's height does not put it out of the vertical gate",
			CombatResolver.arc_targets(get_tree(), attacker, Vector3.ZERO, forward, swing).has(dragon))
	dragon.global_position = Vector3(0, 12.0, -3.0)
	_check("something on the plateau above is still out of reach",
			not CombatResolver.arc_targets(get_tree(), attacker, Vector3.ZERO, forward, swing).has(dragon))
	dragon.global_position = Vector3(0, 0, -900.0)

	## Projectiles fly at mid-body height, so the sphere test has to be done there too --
	## measuring to the feet meant the test could never succeed for a flat shot.
	skeleton.global_position = Vector3(0, 0, -6.0)
	var in_flight := skeleton.hit_centre()
	_check("a projectile at the target's chest scores",
			CombatResolver.radius_targets(get_tree(), attacker, in_flight,
					Projectile.HIT_RADIUS).has(skeleton))
	_check("a projectile level with the target's feet does not",
			not CombatResolver.radius_targets(get_tree(), attacker,
					skeleton.global_position + Vector3(0, -1.6, 0),
					Projectile.HIT_RADIUS).has(skeleton))

	for body in [attacker, skeleton, dragon]:
		body.queue_free()


func _test_hearts() -> void:
	print("\n--- hearts")
	var hearts := HeartsDisplay.new()
	_check("a heart is two points", Combatant.POINTS_PER_HEART == 2)
	hearts.set_health(6, 6)
	_check("six points is three full hearts", hearts.max_hearts() == 3)
	hearts.set_health(5, 6)
	_check("five points is two and a half hearts", hearts.current == 5 and hearts.max_hearts() == 3)
	hearts.set_health(1, 6)
	_check("one point still shows three hearts", hearts.max_hearts() == 3)
	hearts.set_health(8, 10)
	_check("upgrading max hearts adds a heart", hearts.max_hearts() == 5)
	hearts.free()

	var body := Combatant.new()
	body.max_health = 6
	add_child(body)
	body.set_max_health(10)
	_check("raising max health keeps current health", body.health == 6)
	_check("hearts read from points", absf(body.hearts() - 3.0) < 0.001)
	body.queue_free()

	## The numbers themselves: a hero has six, a skeleton two, and every attack is one point.
	_check("a hero starts with six health", ArchetypeDB.get_archetype(&"knight").max_hearts
			* Combatant.POINTS_PER_HEART == 6)
	var skeletons_ok := true
	for id: StringName in [&"skeleton_minion", &"skeleton_warrior", &"skeleton_rogue",
			&"skeleton_mage"]:
		var monster := MonsterDB.get_monster(id)
		if monster.max_health != 2 or monster.damage != 1:
			skeletons_ok = false
	_check("every skeleton has two health and hits for one", skeletons_ok)
	var attacks_ok := true
	for id: StringName in ArchetypeDB.ORDER:
		if ArchetypeDB.get_archetype(id).basic_attack.damage != 1:
			attacks_ok = false
	_check("every hero's attack does one damage", attacks_ok and ThrownRock.DAMAGE == 1
			and Boomerang.DAMAGE == 1)
	_check("the dragon is still tougher than that", Dragon.MAX_HEALTH > 2)
	body.queue_free()


func _test_pid_packing() -> void:
	print("\n--- player ids")
	var round_trips := true
	for peer in [1, 2, 1234567, 2147483]:
		for slot in PlayerRegistry.MAX_LOCAL_SLOTS:
			var pid := PlayerRegistry.make_pid(peer, slot)
			if PlayerRegistry.peer_of(pid) != peer or PlayerRegistry.slot_of(pid) != slot:
				round_trips = false
	_check("peer and slot survive packing into one id", round_trips)
	_check("different peers never collide on a slot",
			PlayerRegistry.make_pid(1, 3) != PlayerRegistry.make_pid(2, 0))


# --- helpers ----------------------------------------------------------------------------------

# --- gear ------------------------------------------------------------------------------------

func _test_gear() -> void:
	print("\n--- gear")
	var pid := PlayerRegistry.make_pid(1, 0)
	PlayerRegistry.add_entry(pid, &"knight")
	var hero := PlayerCharacter.new()
	Combatant.setup_body(hero, 0.42, 1.6)
	add_child(hero)
	hero.configure(pid, ArchetypeDB.get_archetype(&"knight"))

	_check("everyone starts with a sword and a shield",
			hero.gear == ([ItemDB.SWORD, ItemDB.SHIELD] as Array[StringName]))
	_check("and has them on the first two hotkeys",
			hero.hotkeys[0] == ItemDB.SWORD and hero.hotkeys[1] == ItemDB.SHIELD
			and hero.hotkeys[2] == &"")
	_check("no feather to begin with, so no jump", not hero.has_item(ItemDB.FEATHER))

	_check("a found item is taken", hero.add_item(ItemDB.HOOKSHOT))
	_check("and is equipped on the third button straight away",
			hero.equipped() == ItemDB.HOOKSHOT)
	_check("a second one is left on the ground", not hero.add_item(ItemDB.HOOKSHOT))
	hero.add_item(ItemDB.FEATHER)
	hero.add_item(ItemDB.BOOTS)
	_check("passive gear takes no hotkey",
			not hero.hotkeys.has(ItemDB.FEATHER) and not hero.hotkeys.has(ItemDB.BOOTS))
	_check("static gear cannot be equipped", not hero.equip(ItemDB.FEATHER))
	_check("nor can the sword: it has its own button", not hero.equip(ItemDB.SWORD)
			and hero.hotkeys[0] == ItemDB.SWORD and hero.hotkeys[1] == ItemDB.SHIELD)
	_check("an item nobody holds cannot be equipped", not hero.equip(&"nonsense"))

	## The shield. Every character faces +Z at rest.
	var front := hero.global_position + Vector3(0, 0, 3)
	var behind := hero.global_position + Vector3(0, 0, -3)
	_check("the shield covers the front", hero.blocks_from(front))
	_check("and not the back", not hero.blocks_from(behind))
	hero.blocking = true
	var before := hero.health
	hero.take_damage(1, front, 9.0, 0.3)
	_check("a blocked hit does no damage", hero.health == before, "%d -> %d" % [before, hero.health])
	_check("a blocked hit shoves a third as hard",
			Vector2(hero.velocity.x, hero.velocity.z).length()
					< 9.0 * hero.knockback_resistance * 0.5,
			"%.1f m/s" % Vector2(hero.velocity.x, hero.velocity.z).length())
	hero.take_damage(1, behind, 9.0, 0.3)
	_check("a hit from behind gets past the shield", hero.health == before - 1)
	hero.blocking = false
	hero.take_damage(1, front, 9.0, 0.3)
	_check("a lowered shield blocks nothing", hero.health == before - 2)

	## Death: everything but the sword and shield.
	var dropped := hero._strip_droppable_gear()
	_check("dying drops the hookshot, feather and boots",
			dropped.size() == 3 and dropped.has(ItemDB.HOOKSHOT) and dropped.has(ItemDB.FEATHER)
			and dropped.has(ItemDB.BOOTS), str(dropped))
	_check("and keeps the sword and shield",
			hero.gear == ([ItemDB.SWORD, ItemDB.SHIELD] as Array[StringName]))
	_check("a dropped item comes off its hotkey", not hero.hotkeys.has(ItemDB.HOOKSHOT))

	## Pickups.
	var feather := Pickup.new()
	add_child(feather)
	feather.setup(Pickup.Kind.ITEM, ItemDB.ORDER.find(ItemDB.FEATHER), Vector3(50, 0, 50))
	_check("an item pickup knows what it is", feather.item_id() == ItemDB.FEATHER)
	_check("a player without it may take it", feather._may_take(hero))
	feather.dropped_by = pid
	_check("but not straight after dropping it themselves", not feather._may_take(hero))
	feather.dropped_by = 0
	feather._net_collected(hero.get_path())
	_check("walking into it grants the item", hero.has_item(ItemDB.FEATHER))
	var spare := Pickup.new()
	add_child(spare)
	spare.setup(Pickup.Kind.ITEM, ItemDB.ORDER.find(ItemDB.FEATHER), Vector3(50, 0, 50))
	_check("a player who already has it leaves it for someone else", not spare._may_take(hero))
	spare.queue_free()

	_check("the town's chest always holds a feather",
			ItemDB.chest_item(0, &"town") == ItemDB.FEATHER
			and ItemDB.chest_item(7, &"town") == ItemDB.FEATHER)
	var found := {}
	for index in 16:
		found[ItemDB.chest_item(index, &"plains")] = true
	_check("the other chests hand out all three finds",
			found.has(ItemDB.FEATHER) and found.has(ItemDB.BOOTS) and found.has(ItemDB.HOOKSHOT))
	_check("sword and shield are kept, the rest can be dropped",
			not ItemDB.is_droppable(ItemDB.SWORD) and not ItemDB.is_droppable(ItemDB.SHIELD)
			and ItemDB.is_droppable(ItemDB.HOOKSHOT) and ItemDB.is_droppable(ItemDB.FEATHER)
			and ItemDB.is_droppable(ItemDB.BOOTS))

	## The lantern. Two usables share one button.
	hero.add_item(ItemDB.HOOKSHOT)
	_check("a second usable waits in the panel",
			hero.add_item(ItemDB.LANTERN) and hero.equipped() == ItemDB.HOOKSHOT)
	_check("and can be equipped in place of the first",
			hero.equip(ItemDB.LANTERN) and hero.equipped() == ItemDB.LANTERN
			and hero.hotkeys[0] == ItemDB.SWORD and hero.hotkeys[1] == ItemDB.SHIELD,
			str(hero.hotkeys))
	hero.remove_item(ItemDB.LANTERN)
	_check("losing the equipped one puts the other on the button",
			hero.equipped() == ItemDB.HOOKSHOT)
	hero.add_item(ItemDB.LANTERN)
	hero.equip(ItemDB.LANTERN)
	_check("the lantern is dropped on death like the other finds", ItemDB.is_droppable(ItemDB.LANTERN))

	## Its fire burns monsters and leaves the party alone; the dragon's does the reverse.
	var skeleton := _a_monster()
	skeleton.global_position = Vector3(80, 0, 80)
	hero.global_position = Vector3(80, 0, 80.5)
	var skeleton_before := skeleton.health
	var hero_before := hero.health
	var lantern_fire := FirePatch.new()
	add_child(lantern_fire)
	## Dropped by somebody else: pid 999 is not the hero.
	lantern_fire.ignite(Vector3(80, 0, 80), 2.0, Combatant.Faction.MONSTER, true, 999)
	lantern_fire.burn_once()
	_check("lantern fire burns a monster standing in it", skeleton.health < skeleton_before,
			"%d -> %d" % [skeleton_before, skeleton.health])
	_check("lantern fire does not burn the party", hero.health == hero_before)
	## Friends are another matter: no damage, but they catch light and lose the reins.
	_check("a lantern's fire sets another player alight", hero.is_alight())
	_check("being alight costs no health", hero.health == hero_before)
	hero._alight_left = 0.0
	var own_fire := FirePatch.new()
	add_child(own_fire)
	own_fire.ignite(Vector3(80, 0, 80), 2.0, Combatant.Faction.MONSTER, true, pid)
	own_fire.burn_once()
	_check("but never the player who dropped it", not hero.is_alight())
	own_fire.queue_free()
	var dragon_fire := FirePatch.new()
	add_child(dragon_fire)
	dragon_fire.ignite(Vector3(80, 0, 80), 2.0)
	skeleton_before = skeleton.health
	dragon_fire.burn_once()
	_check("the dragon's fire burns the party and not its own side",
			hero.health < hero_before and skeleton.health == skeleton_before)
	_check("trees, grass and wood are flammable; rock and stone are not",
			Chunk._is_flammable("res://art/x/tree-tall.glb") and Chunk._is_flammable("res://x/grass-large.glb")
			and Chunk._is_flammable("res://x/fence.glb")
			and not Chunk._is_flammable("res://x/rock-a.glb")
			and not Chunk._is_flammable("res://x/pillar-large.glb"))
	lantern_fire.queue_free()
	dragon_fire.queue_free()
	skeleton.queue_free()

	_test_new_gear(hero)

	hero.queue_free()
	PlayerRegistry.clear()


## Power glove, bug net, fan, heart container, the shop, the hookshot's stun and the sounds.
func _test_new_gear(hero: PlayerCharacter) -> void:
	print("\n--- glove, net, fan, hearts, shop")
	hero._alight_left = 0.0
	hero.knockback_time = 0.0
	hero.visual.stop_action()
	hero.global_position = Vector3(200, 0, 200)
	hero.rotation.y = 0.0

	_check("glove, net and fan are usable equipment and are dropped on death",
			ItemDB.is_usable(ItemDB.GLOVE) and ItemDB.is_usable(ItemDB.NET)
			and ItemDB.is_usable(ItemDB.FAN) and ItemDB.is_droppable(ItemDB.GLOVE)
			and ItemDB.is_droppable(ItemDB.NET) and ItemDB.is_droppable(ItemDB.FAN))
	var found := {}
	for index in 16:
		found[ItemDB.chest_item(index, &"plains")] = true
	_check("the chests hand out every find", found.size() == ItemDB.CHEST_CYCLE.size(),
			str(found.keys()))
	_check("every item still has a number for the wire, old ones unchanged",
			ItemDB.ORDER.find(ItemDB.LANTERN) == 5 and ItemDB.ORDER.has(ItemDB.HEART)
			and ItemDB.ORDER.has(ItemDB.GLOVE) and ItemDB.ORDER.has(ItemDB.NET)
			and ItemDB.ORDER.has(ItemDB.FAN))

	## Heart containers.
	var most := hero.max_health
	_check("a heart container is taken", hero.add_item(ItemDB.HEART))
	_check("it adds one heart and fills the bar",
			hero.max_health == most + Combatant.POINTS_PER_HEART and hero.health == hero.max_health,
			"%d/%d" % [hero.health, hero.max_health])
	_check("it is used up, not carried", not hero.has_item(ItemDB.HEART))
	_check("a second one is welcome too", hero.can_take(ItemDB.HEART))
	hero.max_health = ItemDB.MAX_HEARTS * Combatant.POINTS_PER_HEART
	_check("until the bar is as long as it gets", not hero.can_take(ItemDB.HEART)
			and not hero.add_item(ItemDB.HEART))
	hero.max_health = most
	hero.health = most

	## The shop and the Bug Collector: gems out of the party's purse, and bugs into it.
	var purse := GameState.gold
	_check("the shopkeeper sells no net and the Bug Collector nothing else",
			not ItemDB.SHOP_STOCK.has(ItemDB.NET) and ItemDB.COLLECTOR_STOCK == [ItemDB.NET]
			and ItemDB.price(ItemDB.NET) > 0)
	_check("nobody sells swords", ItemDB.price(ItemDB.SWORD) < 0
			and not hero.can_buy(ItemDB.SWORD))
	GameState.gold = 0
	_check("nothing can be bought without the gems", not hero.buy(ItemDB.GLOVE)
			and not hero.has_item(ItemDB.GLOVE) and not hero.buy(ItemDB.NET))
	hero.bugs = 3
	_check("a bug sold is gems in the party's purse", hero.sell_bugs(1) and hero.bugs == 2
			and GameState.gold == ItemDB.BUG_VALUE, "%d bugs, %d gems" % [hero.bugs, GameState.gold])
	_check("and they can all be sold at once", hero.sell_bugs(99) and hero.bugs == 0
			and GameState.gold == 3 * ItemDB.BUG_VALUE)
	_check("with none left there is nothing to sell", not hero.sell_bugs(1)
			and GameState.gold == 3 * ItemDB.BUG_VALUE)
	GameState.gold = ItemDB.price(ItemDB.NET)
	_check("the net is bought from the purse", hero.buy(ItemDB.NET) and hero.has_item(ItemDB.NET)
			and GameState.gold == 0)
	GameState.gold = ItemDB.price(ItemDB.GLOVE) + 1
	_check("with the gems, the glove is bought and paid for",
			hero.buy(ItemDB.GLOVE) and hero.has_item(ItemDB.GLOVE) and GameState.gold == 1,
			"%d gems left" % GameState.gold)
	_check("nobody buys a second one", not hero.can_buy(ItemDB.GLOVE))
	GameState.gold = ItemDB.price(ItemDB.HEART)
	_check("a heart can be bought", hero.buy(ItemDB.HEART) and GameState.gold == 0
			and hero.max_health == most + Combatant.POINTS_PER_HEART)
	GameState.gold = purse

	## A counter, its keeper, and the shelves behind.
	var store := Shop.new()
	add_child(store)
	store.position = Vector3(300, 0, 300)
	store.setup(Shop.Kind.STORE)
	var front := store.talk_position()
	_check("a shopkeeper stands behind the counter, to be talked to from in front of it",
			store.keeper != null and store.keeper.skeleton != null
			and Shop.in_reach(get_tree(), front) == store
			and Shop.in_reach(get_tree(), front + Vector3(0, 0, -2.6)) == null
			and Shop.in_reach(get_tree(), front + Vector3(0, 0, 6.0)) == null)
	var shelved := 0
	var apart := INF
	for index in store.stock().size():
		if store.get_node_or_null("Body/Stock_%s" % store.stock()[index]) != null \
				and store.get_node_or_null("Body/Price_%s" % store.stock()[index]) != null:
			shelved += 1
		if index > 0:
			apart = minf(apart, store.shelf_spot(index).distance_to(store.shelf_spot(index - 1)))
	_check("everything it sells is on the shelves behind, priced and apart",
			store.stock() == ItemDB.SHOP_STOCK and shelved == ItemDB.SHOP_STOCK.size()
			and apart > 0.9 and store.shelf_spot(0).z < -Shop.KEEPER_BACK, "%d, %.2f" % [shelved, apart])
	var hero_stood := hero.global_position
	hero.global_position = front
	hero.set_shop_open(true, store)
	_check("talking to the shopkeeper is shopping there", hero.shop_open and hero.shop == store)
	store.point(hero, 3)
	_check("the shopper's cursor is on the shelves", store.pointed(hero) == 3
			and store.get_node_or_null("Body/Cursor") != null)
	for pane: float in [16.0 / 9.0, 8.0 / 9.0]:
		var view := store.view(pane, 58.0)
		var seen := true
		for index in store.stock().size():
			var at := view.affine_inverse() * store.to_global(store.shelf_spot(index))
			var half := tan(deg_to_rad(29.0)) * -at.z
			seen = seen and at.z < -1.0 and absf(at.y) < half and absf(at.x) < half * pane
		_check("the view of the shelves takes them all in (pane %.2f)" % pane, seen)
	hero.set_shop_open(false)
	_check("leaving takes the cursor away and gives the player back",
			not hero.shop_open and hero.shop == null and store.pointed(hero) < 0)
	hero.global_position = hero_stood
	var collector := Shop.new()
	add_child(collector)
	collector.position = Vector3(340, 0, 300)
	collector.setup(Shop.Kind.COLLECTOR)
	_check("the Bug Collector has a counter, a sign and a net to sell",
			collector.keeper != null and collector.stock() == ItemDB.COLLECTOR_STOCK
			and (collector.get_node("Body/Sign") as Label3D).text == "Bug Collector"
			and Shop.in_reach(get_tree(), collector.talk_position()) == collector)
	store.free()
	collector.free()

	## Bugs and the net.
	var swarm := BugSwarm.new()
	add_child(swarm)
	var homes: Array[Vector3] = [Vector3(200, 0, 202), Vector3(200, 0, 190), Vector3(240, 0, 240)]
	swarm.build(homes, _rng(5))
	for index in swarm.count():
		swarm._bugs[index]["radius"] = 0.0
	swarm._place(0.0)
	var reach := swarm.in_reach(hero.global_position, hero.facing(), PlayerCharacter.NET_REACH)
	_check("the net reaches the bug in front and not the ones behind or far off",
			reach.size() == 1 and reach[0] == 0, str(reach))
	hero.bugs = 0
	hero.equip(ItemDB.NET)
	_check("swinging the net catches it", hero.swing_net() and hero.bugs == 1,
			"%d bugs" % hero.bugs)
	_check("a caught bug is out of the air", not swarm.is_flying(0) and swarm.is_flying(1))
	_check("and cannot be caught twice", not swarm.take(0))
	swarm._place(BugSwarm.RESPAWN_TIME + 1.0)
	_check("it comes back after a while", swarm.is_flying(0))
	swarm.queue_free()

	## The fan.
	hero.visual.stop_action()
	var ahead := _a_monster()
	ahead.global_position = hero.global_position + Vector3(0, 0, 4)
	var behind := _a_monster()
	behind.global_position = hero.global_position + Vector3(0, 0, -4)
	var friend_pid := PlayerRegistry.make_pid(1, 1)
	PlayerRegistry.add_entry(friend_pid, &"knight")
	var friend := PlayerCharacter.new()
	Combatant.setup_body(friend, 0.42, 1.6)
	add_child(friend)
	friend.configure(friend_pid, ArchetypeDB.get_archetype(&"knight"))
	friend.global_position = hero.global_position + Vector3(1, 0, 5)
	var blown := hero.gust_targets(hero.global_position, hero.facing())
	_check("a gust reaches enemies and friends in front, and nobody behind",
			blown.has(ahead) and blown.has(friend) and not blown.has(behind)
			and not blown.has(hero), str(blown.size()))
	hero.add_item(ItemDB.FAN)
	var health_before := ahead.health
	ahead.velocity = Vector3.ZERO
	_check("the fan can be waved", hero.use_fan())
	_check("it shoves without hurting", ahead.health == health_before and ahead.velocity.z > 5.0
			and friend.velocity.z > 5.0, "%.1f / %.1f m/s" % [ahead.velocity.z, friend.velocity.z])
	_check("and needs a moment before the next", not hero.use_fan()
			and not hero.item_ready(ItemDB.FAN))

	## A thrown rock.
	var rock := Node3D.new()
	var rock_mesh := MeshInstance3D.new()
	rock_mesh.mesh = BoxMesh.new()
	rock.add_child(rock_mesh)
	var thrown := ThrownRock.new()
	add_child(thrown)
	thrown.launch(hero, rock, ahead.global_position + Vector3.UP * 3.0, Vector3.DOWN)
	ahead.velocity = Vector3.ZERO
	var friend_before := friend.health
	var hero_before := hero.health
	friend.global_position = ahead.global_position + Vector3(1, 0, 0)
	hero.global_position = ahead.global_position + Vector3(-1, 0, 0)
	var shards_before := _shards().size()
	thrown._shatter(ahead.global_position + Vector3(0, 0, -0.5))
	_check("a rock hurts and throws back the monster it lands on",
			ahead.health == health_before - ThrownRock.DAMAGE
			and Vector2(ahead.velocity.x, ahead.velocity.z).length() > 5.0,
			"%d -> %d" % [health_before, ahead.health])
	_check("and a player beside it", friend.health == friend_before - ThrownRock.DAMAGE)
	_check("but not the one who threw it", hero.health == hero_before)
	_check("it breaks into pieces made of its own mesh",
			_shards().size() == shards_before + 1
			and (_shards()[-1] as RockShards).mesh == rock_mesh.mesh
			and (_shards()[-1] as RockShards).piece_count() == RockShards.COUNT)

	## The hookshot's stun.
	var stunned := Monster.new()
	Combatant.setup_body(stunned, 0.45, 1.7)
	add_child(stunned)
	stunned.configure(MonsterDB.get_monster(&"skeleton_minion"))
	_check("a monster is not stunned to begin with", not stunned.is_stunned())
	stunned.stun(PlayerCharacter.HOOK_STUN)
	_check("the hookshot stuns it for 300 ms", stunned.is_stunned()
			and is_equal_approx(stunned._stun_left, 0.3))

	## Sounds.
	var silent: Array[StringName] = []
	for id: StringName in GameSfx.RECIPES:
		var stream := GameSfx.render(GameSfx.RECIPES[id])
		if stream.data.size() < 1000 or _peak(stream) < 2000:
			silent.append(id)
	_check("every placeholder sound renders to something audible", silent.is_empty(), str(silent))
	GameSfx.register()
	var missing: Array[StringName] = []
	for id: StringName in [&"attack", &"hook_fire", &"hook_grab", &"lantern", &"jump", &"hurt",
			&"chest", &"coin", &"heart", &"item", &"rock_lift", &"rock_shatter", &"rock_throw",
			&"fan", &"net", &"bug", &"buy"]:
		if not SoundManager.has_sfx(id):
			missing.append(id)
	_check("and every one the game asks for is registered", missing.is_empty(), str(missing))

	## Sound fall-off.
	_check("a sound is full volume close by, quieter further off, and silent past earshot",
			is_equal_approx(GameSfx.loudness(2.0), 1.0)
			and GameSfx.loudness(15.0) < 1.0 and GameSfx.loudness(15.0) > GameSfx.loudness(30.0)
			and GameSfx.loudness(30.0) > 0.0 and GameSfx.loudness(GameSfx.HEARING + 1.0) == 0.0,
			"%.2f / %.2f" % [GameSfx.loudness(15.0), GameSfx.loudness(30.0)])
	hero.global_position = Vector3(200, 0, 200)
	friend.global_position = hero.global_position
	_check("a sound in the world is played at the volume its distance gives it",
			is_equal_approx(GameSfx.play_at(&"coin", Vector3(200, 0, 203)), 1.0)
			and is_equal_approx(GameSfx.play_at(&"coin", Vector3(200, 0, 220)), GameSfx.loudness(20.0))
			and GameSfx.play_at(&"coin", Vector3(200, 0, 300)) == 0.0)

	## Voice chat and the mirror. `hero` listens on this machine; `friend` is the one talking.
	_check("the mirror is static gear, sold at the shop and dropped on death",
			ItemDB.is_passive(ItemDB.MIRROR) and ItemDB.STATIC.has(ItemDB.MIRROR)
			and ItemDB.price(ItemDB.MIRROR) > 0 and ItemDB.is_droppable(ItemDB.MIRROR))
	var ears: Array = [hero]
	friend.global_position = hero.global_position + Vector3(0, 0, 4)
	_check("a voice close by is at full volume",
			is_equal_approx(VoiceChat.gain_between(friend, ears), 1.0))
	friend.global_position = hero.global_position + Vector3(0, 0, 24)
	var distant := VoiceChat.gain_between(friend, ears)
	_check("it fades with distance", distant > 0.0 and distant < 0.6, "%.2f" % distant)
	friend.global_position = hero.global_position + Vector3(0, 0, 200)
	_check("and cannot be heard across the map", VoiceChat.gain_between(friend, ears) == 0.0)
	friend.add_item(ItemDB.MIRROR)
	_check("one mirror alone changes nothing", VoiceChat.gain_between(friend, ears) == 0.0)
	hero.add_item(ItemDB.MIRROR)
	_check("with a mirror at each end the voice carries any distance",
			is_equal_approx(VoiceChat.gain_between(friend, ears), 1.0))
	_check("and so does the reply", is_equal_approx(VoiceChat.gain_between(hero, [friend]), 1.0))
	friend.remove_item(ItemDB.MIRROR)
	_check("losing the mirror ends it", VoiceChat.gain_between(friend, ears) == 0.0)

	## The voice itself: packed to a byte a sample and back, close enough to be speech.
	var spoken := PackedFloat32Array()
	for index in 480:
		spoken.append(sin(index * 0.11) * 0.5)
	var packed := VoiceChat.encode(spoken)
	var heard := VoiceChat.decode(packed)
	var worst := 0.0
	for index in spoken.size():
		worst = maxf(worst, absf(heard[index] - spoken[index]))
	_check("a voice packet is one byte a sample and survives the trip",
			packed.size() == spoken.size() and worst < 0.03, "worst error %.4f" % worst)
	var stereo := PackedVector2Array()
	for index in 400:
		stereo.append(Vector2(0.4, 0.2))
	var mono := VoiceChat.downsample(stereo, 4)
	_check("the microphone is cut down to mono at a quarter of the rate",
			mono.size() == 100 and is_equal_approx(mono[0], 0.3))
	_check("silence is below the gate and speech above it",
			VoiceChat.loudness(PackedFloat32Array([0.001, -0.002, 0.001])) < VoiceChat.GATE
			and VoiceChat.loudness(spoken) > VoiceChat.GATE)
	var chat := VoiceChat.new()
	add_child(chat)
	_check("voice chat is idle outside an online match", not chat.active())
	friend.global_position = hero.global_position + Vector3(0, 0, 4)
	_check("a packet from someone in earshot is played", chat.hear(7, friend, 12000, packed) > 0.0
			and chat._voices.has(7))
	friend.global_position = hero.global_position + Vector3(0, 0, 200)
	_check("and one from out of earshot is dropped", chat.hear(7, friend, 12000, packed) == 0.0)
	chat.queue_free()

	stunned.queue_free()
	friend.queue_free()


func _shards() -> Array[Node]:
	var found: Array[Node] = []
	for node in get_tree().current_scene.get_children():
		if node is RockShards:
			found.append(node)
	return found


func _peak(stream: AudioStreamWAV) -> int:
	var peak := 0
	for index in range(0, stream.data.size() - 1, 2):
		peak = maxi(peak, absi(stream.data.decode_s16(index)))
	return peak


func _rng(value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = value
	return rng


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _combined_aabb(node: Node) -> AABB:
	var out := AABB()
	var started := false
	for mesh in _find_meshes(node):
		var box := mesh.get_aabb()
		if not started:
			out = box
			started = true
		else:
			out = out.merge(box)
	return out


func _find_meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		out.append(node)
	for child in node.get_children():
		out.append_array(_find_meshes(child))
	return out


func _test_seasons() -> void:
	print("\n--- seasons")
	var rolled := {}
	for world_seed in range(1, 200):
		rolled[Season.roll(world_seed)] = true
	_check("every season comes up across seeds", rolled.size() == 4, str(rolled.keys()))
	_check("a seed always gives the same season", Season.roll(4242) == Season.roll(4242))
	Season.forced = Season.from_name("winter")
	_check("--season forces one", Season.roll(4242) == Season.Kind.WINTER)
	Season.forced = -1
	_check("season names parse", Season.from_name("fall") == Season.Kind.FALL
			and Season.from_name("nonsense") == -1)

	var plains := BiomeLibrary.get_biome(&"plains")
	var beach := BiomeLibrary.get_biome(&"beach")
	var mountain := BiomeLibrary.get_biome(&"mountain")
	var desert := BiomeLibrary.get_biome(&"desert")
	var colours: Array[Color] = []
	for kind in 4:
		colours.append(Season.ground_color(&"plains", plains.ground_color, kind))
		_check("%s leaves the beach sand" % Season.NAMES[kind],
				Season.ground_color(&"beach", beach.ground_color, kind) == beach.ground_color)
		_check("%s leaves the mountain rock" % Season.NAMES[kind],
				Season.ground_color(&"mountain", mountain.ground_color, kind) == mountain.ground_color
				and not Season.snows_on(&"mountain", kind))
	_check("spring is greener than summer", colours[0].g - colours[0].r > colours[1].g - colours[1].r)
	_check("fall is orange", colours[2].r > colours[2].g and colours[2].g > colours[2].b)
	_check("winter is near white", colours[3].v > 0.75 and colours[3].s < 0.15)
	_check("the desert keeps its sand until it snows",
			Season.ground_color(&"desert", desert.ground_color, Season.Kind.SUMMER) == desert.ground_color
			and Season.snows_on(&"desert", Season.Kind.WINTER))
	_test_pines()
	_test_broad_trees()
	_test_gem_tally()
	_test_ground_noise()
	var tree := "res://art/kenney_survival-kit/Models/GLB format/tree.glb"
	_check("trees turn in the fall", (Season.prop_swap(tree, Season.Kind.FALL)[0] as String)
			.ends_with("tree-autumn.glb"))
	_check("and are snowed on in winter", (Season.prop_swap(tree, Season.Kind.WINTER)[0] as String)
			.ends_with("tree-snow.glb"))
	_check("and are left alone in spring", Season.prop_swap(tree, Season.Kind.SPRING)[0] == tree)
	for kind in [Season.Kind.FALL, Season.Kind.WINTER]:
		for file: String in Season.TREE_SWAPS:
			var swap: Array = Season.TREE_SWAPS[file][0 if kind == Season.Kind.FALL else 1]
			_check("seasonal tree %s exists" % (swap[0] as String).get_file(),
					ResourceLoader.exists(swap[0]))
	_check("rocks never change", Season.prop_swap(
			"res://art/kenney_survival-kit/Models/GLB format/rock-a.glb", Season.Kind.WINTER)[1] == 1.0)

	## Summer: long grass on the plains, cut by a swing in front and not behind.
	var before := Season.current
	Season.current = Season.Kind.SUMMER
	var chunk := Chunk.new()
	add_child(chunk)
	chunk.build(5, &"plains", GameState.chunk_rng(5), {})
	var grass := chunk.ground_cover
	## Counted in tufts (each about ten blades): a few hundred tiles' worth.
	_check("summer grows long grass on grassland", grass != null and grass.blade_count() > 700,
			str(grass.blade_count() if grass != null else 0))
	if grass != null:
		var roots: PackedVector3Array = grass._blocks[0]["roots"]
		var at := grass.global_position + roots[0]
		## Standing a metre to its left: facing away, the blade is behind the swing.
		var behind := grass.cut(at - Vector3(1.0, 0.0, 0.0), 2.0, Vector3.LEFT, 60.0)
		_check("a swing leaves what is behind it", (grass._blocks[0]["cut"] as PackedByteArray)[0] == 0,
				"%d cut" % behind)
		var cut := grass.cut(at - Vector3(1.0, 0.0, 0.0), 2.0, Vector3.RIGHT, 90.0)
		_check("and cuts what is in front of it", cut > 0
				and (grass._blocks[0]["cut"] as PackedByteArray)[0] == 1)
		var standing := grass.blade_count() - grass.cut_count()
		_check("cut grass stays cut", grass.cut(at - Vector3(1.0, 0.0, 0.0), 2.0, Vector3.RIGHT,
				90.0) == 0 and grass.blade_count() - grass.cut_count() == standing)
		_check("fire flattens all round", grass.cut(at, 3.0) > 0)
		_check("no grass grows on a ramp, in the water or under a prop", _grass_on_open_ground(chunk))
	chunk.free()

	Season.current = Season.Kind.SPRING
	var meadow := Chunk.new()
	add_child(meadow)
	meadow.build(5, &"plains", GameState.chunk_rng(5), {})
	_check("spring scatters flowers", meadow.ground_cover != null
			and meadow.ground_cover.mode == GrassField.Mode.FLOWERS
			and meadow.ground_cover.get_child_count() > 0)
	_check("flowers cannot be cut", meadow.ground_cover == null
			or meadow.ground_cover.cut(meadow.global_position + Vector3(64, 0, 64), 200.0) == 0)
	meadow.free()

	Season.current = Season.Kind.FALL
	var shore := Chunk.new()
	add_child(shore)
	shore.build(5, &"beach", GameState.chunk_rng(5), {})
	_check("nothing grows on the beach", shore.ground_cover == null)
	shore.free()
	Season.current = before

	## A print goes into the snow, and fills back in.
	var snow := GroundTrails.new()
	var spot := Vector3(100.0, 5.0, 100.0)
	_check("fresh snow is untouched", snow.depth_at(spot) == 0.0 and snow.layers_in_use() == 0)
	snow.stamp(spot, 0.5)
	_check("a step presses the snow down", snow.depth_at(spot) > 0.9, str(snow.depth_at(spot)))
	_check("only where it was trodden", snow.depth_at(spot + Vector3(3.0, 0.0, 0.0)) == 0.0)
	snow.tick(GroundTrails.REFILL_TIME * 0.5)
	var half := snow.depth_at(spot)
	_check("it fills back in over time", half < 0.6 and half > 0.4, str(half))
	snow.tick(GroundTrails.REFILL_TIME)
	_check("until it is gone, and the layer its tile was on is free again",
			snow.depth_at(spot) == 0.0 and snow.layers_in_use() == 0)
	snow.stamp(Vector3(-50.0, 0.0, 9000.0), 1.0)
	_check("a print off the map is ignored", snow.layers_in_use() == 0)
	## A tile walked on for minutes on end: its layer can only count so far, so it gets a fresh
	## one, and what is on the old one is still there under it.
	var trodden_for := 0.0
	var exact := true
	while trodden_for < GroundTrails.REFILL_TIME * GroundTrails.AGE_MOST * 2.5:
		snow.stamp(spot, 0.5)
		snow.tick(GroundTrails.REFILL_TIME * 0.25)
		trodden_for += GroundTrails.REFILL_TIME * 0.25
		exact = exact and absf(snow.depth_at(spot) - 0.75) < 0.03
	_check("a print is the same however long its tile has been walked on", exact)
	snow.tick(GroundTrails.MELT_TIME)
	for quarter in 12:
		snow.stamp(spot, 0.5)
		if quarter == 7:
			snow.melt(spot + Vector3(2.0, 0.0, 0.0), 1.0)
		snow.tick(GroundTrails.REFILL_TIME * GroundTrails.AGE_MOST / 12.0 + 0.01)
	snow.stamp(spot, 0.5)
	_check("a tile's old layer is kept under its new one while marks on it last",
			snow.layers_in_use() == 2 and snow.melt_at(spot + Vector3(2.0, 0.0, 0.0)) > 0.5,
			"%d layers, melt %.2f" % [snow.layers_in_use(), snow.melt_at(spot + Vector3(2.0, 0.0, 0.0))])
	snow.tick(GroundTrails.MELT_TIME)
	_check("and freed with it once they have gone", snow.layers_in_use() == 0)
	## Next door, the pixel shared by two tiles is on both.
	var shared := Vector3(GroundTrails.PITCH * GroundTrails.PIXEL + 0.01, 0.0, 3.0)
	snow.stamp(shared, 0.2)
	_check("a mark on the line between two tiles is on both", snow.layers_in_use() == 2)
	snow.tick(GroundTrails.REFILL_TIME + 1.0)
	## A foot leaves an oval along the way it was going, and heaps up a ridge round it.
	snow.footprint(spot, Vector2(1.0, 0.0), 0.8, 0.4)
	_check("a footprint is longer than it is wide", snow.depth_at(spot) > 0.9
			and snow.depth_at(spot + Vector3(0.25, 0.0, 0.0)) > 0.3
			and snow.depth_at(spot + Vector3(0.0, 0.0, 0.3)) == 0.0)
	_check("with a ridge round it", snow.ridge_at(spot + Vector3(0.0, 0.0, 0.25)) > 0.3
			and snow.ridge_at(spot) == 0.0, str(snow.ridge_at(spot + Vector3(0.0, 0.0, 0.25))))
	## Walking: left, right, left, a stride apart, either side of the way.
	var walker := spot + Vector3(40.0, 0.0, 0.0)
	var steps := 0
	for pace in 41:
		if snow.step(7, walker + Vector3(0.0, 0.0, pace * 0.11), 0.5):
			steps += 1
	_check("a body leaves a print each stride", steps == 9, str(steps))
	_check("in snow it ploughs a trough between them",
			snow.depth_at(walker + Vector3(0.0, 0.0, 2.0)) > 0.2)
	_check("its feet land either side of its way",
			absf(snow.depth_at(walker + Vector3(0.21, 0.0, 3.85)) - snow.depth_at(walker + Vector3(-0.21, 0.0, 3.85))) > 0.4)
	## A tile at a time, and no more of them than there are layers.
	var last_tile := Vector3.ZERO
	for tile in GroundTrails.POOL + 5:
		last_tile = Vector3(8.0 + 16.0 * (tile % 30), 0.0, 8.0 + 16.0 * (tile / 30))
		snow.stamp(last_tile, 0.3)
	_check("more tiles in use than there are layers reuses one", snow._tile_of.count(-1) == 0
			and snow.depth_at(last_tile) > 0.9)
	snow.free()
	## Sand keeps prints too, but not in a trough; grass keeps nothing.
	var before_sand := Season.current
	Season.current = Season.Kind.SUMMER
	var sand := GroundTrails.new()
	var biomes: Array[StringName] = [&"beach", &"plains"]
	for index in biomes.size():
		sand.surfaces.append(GroundTrails.surface_of(biomes[index]))
	_check("the beach is sand and the plains are neither sand nor snow in summer",
			sand.surface_at(Vector3(10.0, 0.0, 10.0)) == GroundTrails.Surface.SAND
			and sand.surface_at(Vector3(200.0, 0.0, 10.0)) == GroundTrails.Surface.NONE)
	sand.step(1, Vector3(10.0, 0.0, 10.0), 0.5)
	sand.step(1, Vector3(10.0, 0.0, 10.6), 0.5)
	sand.step(2, Vector3(200.0, 0.0, 10.0), 0.5)
	sand.step(2, Vector3(200.0, 0.0, 10.6), 0.5)
	_check("feet print in sand, without a trough", sand.depth_at(Vector3(10.0 - 0.21, 0.0, 10.0)) > 0.5
			and sand.depth_at(Vector3(10.0, 0.0, 10.3)) == 0.0)
	_check("and leave nothing on grass", sand.depth_at(Vector3(200.0 - 0.21, 0.0, 10.0)) == 0.0
			and sand._tile_of.count(-1) == GroundTrails.POOL - 1)
	Season.current = Season.Kind.WINTER
	_check("the desert is snow in winter and the beach still sand",
			GroundTrails.surface_of(&"desert") == GroundTrails.Surface.SNOW
			and GroundTrails.surface_of(&"beach") == GroundTrails.Surface.SAND)
	Season.current = before_sand
	sand.free()


func _grass_on_open_ground(chunk: Chunk) -> bool:
	var tiles := WorldGenerator.CHUNK_TILES
	for block in chunk.ground_cover._blocks:
		for root: Vector3 in block["roots"]:
			var x := clampi(int(root.x / ChunkMesher.TILE_SIZE), 0, tiles - 1)
			var z := clampi(int(root.z / ChunkMesher.TILE_SIZE), 0, tiles - 1)
			if not chunk.is_open_ground(x, z):
				return false
	return true


func _test_boomerang_and_pvp() -> void:
	print("\n--- boomerang and friendly hits")
	var thrower_pid := PlayerRegistry.make_pid(1, 2)
	var friend_pid := PlayerRegistry.make_pid(1, 3)
	PlayerRegistry.add_entry(thrower_pid, &"archer")
	PlayerRegistry.add_entry(friend_pid, &"thief")
	var thrower := PlayerCharacter.new()
	Combatant.setup_body(thrower, 0.42, 1.6)
	add_child(thrower)
	thrower.configure(thrower_pid, ArchetypeDB.get_archetype(&"archer"))
	var friend := PlayerCharacter.new()
	Combatant.setup_body(friend, 0.42, 1.6)
	add_child(friend)
	friend.configure(friend_pid, ArchetypeDB.get_archetype(&"thief"))
	var spot := Vector3(-300.0, 50.0, -300.0)
	thrower.global_position = spot
	friend.global_position = spot + Vector3(0.0, 0.0, 4.0)

	_check("a hero has six health", thrower.max_health == 6 and thrower.health == 6)
	_check("one player's attack can land on another", thrower.can_hit(friend))
	friend.take_damage(1, thrower.global_position, 7.0, 0.3)
	_check("and costs them half a heart, and shoves them", friend.health == 5
			and Vector2(friend.velocity.x, friend.velocity.z).length() > 1.0)
	friend.global_position = spot + Vector3(0.0, 0.0, 4.0)
	friend.velocity = Vector3.ZERO
	friend.knockback_time = 0.0

	_check("no boomerang, no throw", not thrower.throw_boomerang())
	thrower.add_item(ItemDB.BOOMERANG)
	_check("the boomerang is a usable", ItemDB.is_usable(ItemDB.BOOMERANG)
			and thrower.equipped() == ItemDB.BOOMERANG)
	_check("it is in the chests and the shop", ItemDB.CHEST_CYCLE.has(ItemDB.BOOMERANG)
			and ItemDB.price(ItemDB.BOOMERANG) > 0)
	_check("it can be thrown", thrower.throw_boomerang() and thrower.boomerang != null)
	_check("one at a time", not thrower.throw_boomerang() and not thrower.item_ready(ItemDB.BOOMERANG))
	var flying := thrower.boomerang
	var before := friend.health
	for _step in 30:
		flying._physics_process(1.0 / 60.0)
		friend.global_position = spot + Vector3(0.0, 0.0, 4.0)
	_check("it hits for one point", friend.health == before - 1, "%d -> %d" % [before, friend.health])
	_check("and stuns", friend.is_stunned())
	for _step in 200:
		if thrower.boomerang == null:
			break
		flying._physics_process(1.0 / 60.0)
		friend.global_position = spot + Vector3(0.0, 0.0, 4.0)
	_check("each body is hit only once a throw", friend.health == before - 1)
	_check("and it comes back to hand", thrower.boomerang == null
			and thrower.item_ready(ItemDB.BOOMERANG))
	_check("it never hits the one who threw it", thrower.health == 6)

	## A stunned player cannot act.
	friend._stun_left = 1.0
	friend.add_item(ItemDB.BOOMERANG)
	_check("a stunned player cannot throw", not friend.throw_boomerang())
	friend._stun_left = 0.0

	for pid in [thrower_pid, friend_pid]:
		PlayerRegistry.roster.erase(pid)
		PlayerRegistry.despawn(pid)
	thrower.queue_free()
	friend.queue_free()


func _test_leaves() -> void:
	print("\n--- fall leaves")
	var before := Season.current
	Season.current = Season.Kind.FALL
	var chunk := Chunk.new()
	add_child(chunk)
	chunk.build(6, &"plains", GameState.chunk_rng(6), {})
	var leaves := chunk.leaves
	_check("the fall lays leaves on grassland", leaves != null and leaves.leaf_count() > 1000,
			str(leaves.leaf_count() if leaves != null else 0))
	_check("and no grass or flowers", chunk.ground_cover == null)
	if leaves != null:
		var first: Vector3 = (leaves._blocks[0]["positions"] as PackedVector3Array)[0]
		var floor_y: float = (leaves._blocks[0]["floor"] as PackedFloat32Array)[0]
		## Each leaf is a sheet with one of the atlas's photographed leaves on it, cut to its outline.
		var atlas := (load(LeafField.ALBEDO) as Texture2D).get_image()
		if atlas.is_compressed():
			atlas.decompress()
		var detail := (load(LeafField.DETAIL) as Texture2D).get_image()
		if detail.is_compressed():
			detail.decompress()
		var cut_out := true
		var mapped := true
		var covers := {}
		for leaf in LeafField.LEAVES:
			var region := LeafField.leaf_region(leaf, atlas.get_size())
			var cover := 0
			for y in range(0, region.size.y, 4):
				for x in range(0, region.size.x, 4):
					if atlas.get_pixel(region.position.x + x, region.position.y + y).a > 0.5:
						cover += 1
			var percent := cover * 1600 / (region.size.x * region.size.y)
			covers[percent * 1000 + leaf] = true
			## Leaf in the middle of its slots, nothing in the top corners, and the stalk at the foot.
			cut_out = cut_out and percent > 20 and percent < 85 \
					and atlas.get_pixelv(region.get_center()).a > 0.5 \
					and atlas.get_pixelv(region.position + Vector2i(2, 2)).a < 0.1 \
					and atlas.get_pixelv(region.position + Vector2i(region.size.x - 3, 2)).a < 0.1
			## The same leaf in the detail atlas has a normal that is not flat somewhere on it.
			var small := LeafField.leaf_region(leaf, detail.get_size())
			var relief := 0.0
			for y in range(small.size.y / 4, small.size.y * 3 / 4, 3):
				for x in range(small.size.x / 4, small.size.x * 3 / 4, 3):
					var texel := detail.get_pixel(small.position.x + x, small.position.y + y)
					relief = maxf(relief, absf(texel.r - 0.5) + absf(texel.g - 0.5))
			mapped = mapped and relief > 0.05
		_check("every one of the fifty leaves is cut out of its own slots of the atlas", cut_out)
		_check("and has a normal map of its own", mapped)
		_check("the broad leaves take two slots, the narrow ones one, and they fill the atlas in order",
				LeafField.leaf_region(0, Vector2i(1600, 500)) == Rect2i(0, 0, 200, 100)
				and LeafField.leaf_region(LeafField.BROAD - 1, Vector2i(1600, 500)) == Rect2i(600, 200, 200, 100)
				and LeafField.leaf_region(LeafField.BROAD, Vector2i(1600, 500)) == Rect2i(800, 200, 100, 100)
				and LeafField.leaf_region(LeafField.LEAVES - 1, Vector2i(1600, 500)) == Rect2i(500, 400, 100, 100))
		var kinds := {}
		var picker := RandomNumberGenerator.new()
		picker.seed = 5
		for _leaf in 2000:
			kinds[int(LeafField.leaf_look(picker).a * LeafField.LEAVES)] = true
		_check("leaves are of every kind", kinds.size() == LeafField.LEAVES
				and kinds.keys().min() == 0 and kinds.keys().max() == LeafField.LEAVES - 1,
				str(kinds.size()))
		_check("the leaves' textures have mipmaps, so a far pile does not sparkle",
				atlas.has_mipmaps() and detail.has_mipmaps())
		_check("a leaf is a sheet with the texture laid over it",
				LeafField._leaf().surface_get_format(0) & Mesh.ARRAY_FORMAT_TEX_UV != 0
				and LeafField._leaf().get_faces().size() >= 3 * 16)
		## Every broadleaf has a ring of its own leaves round it.
		var trees := chunk.broadleaves
		var rings_ok := not trees.is_empty() and leaves.ringed > trees.size() * 20
		var hollow := true
		var thin := 0
		var worst := ""
		for tree: Array in trees:
			var foot: Vector3 = tree[0]
			var ring := float(tree[1]) * LeafField.RING_REACH
			var band := float(tree[1]) * LeafField.RING_WIDTH
			var in_band := 0
			var at_trunk := 0
			for block in leaves._blocks:
				for leaf: Vector3 in block["positions"]:
					var out := Vector2(leaf.x - foot.x, leaf.z - foot.z).length()
					if absf(out - ring) < band:
						in_band += 1
					elif out < ring - band:
						at_trunk += 1
			## A tree at a cliff's edge or the water's has only part of a ring.
			if in_band < 25:
				thin += 1
			if at_trunk * 4 > in_band:
				hollow = false
				worst = "%d in the ring, %d at the trunk" % [in_band, at_trunk]
		_check("in the fall the broadleaf trees have leaves lying round them",
				rings_ok and thin * 3 <= trees.size(),
				"%d trees, %d leaves, %d with few" % [trees.size(), leaves.ringed, thin])
		_check("in a ring under the edge of its crown, not heaped at its trunk", hollow, worst)
		_check("some of them are heaped in piles", leaves.highest_leaf() > 0.0
				and _tallest_pile(leaves) > 0.3, "%.2f" % _tallest_pile(leaves))
		var at := leaves.global_position + first
		var kicked := leaves.kick(at, 0.8, Vector3.RIGHT, 4.0)
		_check("walking through them kicks them up", kicked > 0 and leaves.flying_count() == kicked)
		_check("a leaf already in the air is not kicked again", leaves.kick(at, 0.8, Vector3.RIGHT,
				4.0) == 0)
		for _step in 240:
			leaves._physics_process(1.0 / 60.0)
		_check("and they settle again", leaves.flying_count() == 0)
		var landed: Vector3 = (leaves._blocks[0]["positions"] as PackedVector3Array)[0]
		_check("somewhere new, lying on the ground", landed.distance_to(first) > 0.2
				and absf(landed.y - floor_y) < 0.1, "%s -> %s" % [first, landed])
		_check("fire burns them away", leaves.burn(at, 3.0) > 0 and leaves.burnt_count() > 0)
		_check("and burnt leaves cannot be kicked", leaves.kick(at, 0.5, Vector3.RIGHT, 4.0) == 0
				or leaves.burnt_count() > 0)
	chunk.free()
	Season.current = Season.Kind.SPRING
	var spring := Chunk.new()
	add_child(spring)
	spring.build(6, &"plains", GameState.chunk_rng(6), {})
	_check("no leaves outside the fall", spring.leaves == null)
	spring.free()
	Season.current = before


func _tallest_pile(leaves: LeafField) -> float:
	var tallest := 0.0
	for block in leaves._blocks:
		var positions: PackedVector3Array = block["positions"]
		var floors: PackedFloat32Array = block["floor"]
		for index in positions.size():
			tallest = maxf(tallest, positions[index].y - floors[index])
	return tallest


func _test_armor() -> void:
	print("\n--- armour")
	var pid := PlayerRegistry.make_pid(1, 1)
	PlayerRegistry.add_entry(pid, &"knight")
	var hero := PlayerCharacter.new()
	Combatant.setup_body(hero, 0.42, 1.6)
	add_child(hero)
	hero.configure(pid, ArchetypeDB.get_archetype(&"knight"))
	hero.global_position = Vector3(-400.0, 50.0, -400.0)
	var away := hero.global_position + Vector3(0.0, 0.0, -3.0)

	_check("everyone starts at armour 0", hero.armor_level == 0)
	_check("level 0 takes every point", hero.armored(1) == 1 and hero.armored(2) == 2)
	_check("armour is sold and found", ItemDB.price(ItemDB.ARMOR) > 0
			and ItemDB.CHEST_CYCLE.has(ItemDB.ARMOR) and ItemDB.is_consumable(ItemDB.ARMOR)
			and not ItemDB.is_droppable(ItemDB.ARMOR))
	_check("taking armour raises the level", hero.add_item(ItemDB.ARMOR) and hero.armor_level == 1
			and not hero.gear.has(ItemDB.ARMOR))
	var through := 0
	for _hit in 8:
		through += hero.armored(1)
	_check("level 1 takes half: four of eight one-point hits land", through == 4, str(through))
	var lands: Array[int] = []
	for _hit in 4:
		lands.append(hero.armored(1))
	_check("every second hit, not half a point each", lands == ([0, 1, 0, 1] as Array[int]),
			str(lands))
	_check("a two-point hit is one point", hero.armored(2) == 1)

	hero.add_item(ItemDB.ARMOR)
	_check("a second raises it to 2", hero.armor_level == 2)
	through = 0
	for _hit in 8:
		through += hero.armored(1)
	_check("level 2 takes a quarter: two of eight hits land", through == 2, str(through))
	_check("and that is the most there is", not hero.can_take(ItemDB.ARMOR)
			and not hero.add_item(ItemDB.ARMOR) and hero.armor_level == 2)

	var health := hero.health
	for _hit in 4:
		hero.take_damage(1, away, 0.0, 0.0)
	_check("real hits go through the armour", hero.health == health - 1,
			"%d -> %d" % [health, hero.health])
	hero.blocking = true
	health = hero.health
	for _hit in 4:
		hero.take_damage(1, hero.global_position + Vector3(0.0, 0.0, 3.0), 0.0, 0.0)
	_check("a raised shield still takes nothing", hero.health == health)
	hero.blocking = false

	## The clothes: dyed while armoured, their own colours without.
	var dyed := _dyed_surfaces(hero)
	_check("armour dyes the clothes", dyed > 0, "%d surfaces" % dyed)
	var hue: float = (_first_dye(hero).get_shader_parameter("dye_hue") as float)
	_check("level 2 is red", hue < 0.05 or hue > 0.95, str(hue))
	hero.set_armor_level(1)
	hue = _first_dye(hero).get_shader_parameter("dye_hue")
	_check("level 1 is blue", absf(hue - 0.6) < 0.05, str(hue))
	_check("the weapons in hand are not dyed", _weapons_dyed(hero) == 0)
	hero.set_armor_level(0)
	_check("level 0 is the hero's own colours", _dyed_surfaces(hero) == 0)

	PlayerRegistry.roster.erase(pid)
	PlayerRegistry.despawn(pid)
	hero.queue_free()


func _dyed_surfaces(hero: PlayerCharacter) -> int:
	var count := 0
	for mesh in hero.visual._body_meshes(hero.visual._model_root):
		for surface in mesh.get_surface_override_material_count():
			if mesh.get_surface_override_material(surface) is ShaderMaterial:
				count += 1
	return count


func _first_dye(hero: PlayerCharacter) -> ShaderMaterial:
	for mesh in hero.visual._body_meshes(hero.visual._model_root):
		for surface in mesh.get_surface_override_material_count():
			var material := mesh.get_surface_override_material(surface) as ShaderMaterial
			if material != null:
				return material
	return null


func _weapons_dyed(hero: PlayerCharacter) -> int:
	var count := 0
	for bone: String in ["handslot.r", "handslot.l"]:
		var held := hero.visual.attachment(bone)
		if held == null:
			continue
		for mesh in Culling.meshes_under(held):
			for surface in mesh.get_surface_override_material_count():
				if mesh.get_surface_override_material(surface) is ShaderMaterial:
					count += 1
	return count


func _test_dragon_flight() -> void:
	print("\n--- dragon flights and fire")
	var perch := Vector3(400.0, 23.4, 400.0)
	var one := DragonFlight.tour(77, perch, null)
	var again := DragonFlight.tour(77, perch, null)
	var other := DragonFlight.tour(78, perch, null)
	_check("a seed always flies the same route", one.length == again.length
			and one.position_at(150.0) == again.position_at(150.0))
	_check("a different seed flies another", one.position_at(150.0) != other.position_at(150.0))
	_check("it is a proper tour of the map", one.length > 600.0 and one.duration() > 30.0,
			"%.0f m" % one.length)
	_check("off the perch and back onto it", one.position_at(0.0).is_equal_approx(perch)
			and one.position_at(one.length).is_equal_approx(perch))
	var span := WorldGenerator.GRID * WorldGenerator.CHUNK_SIZE
	var inside := true
	var high := true
	var gentle := true
	var previous := one.position_at(0.0)
	var along := DragonFlight.STEP
	while along < one.length:
		var at := one.position_at(along)
		if at.x < 0.0 or at.z < 0.0 or at.x > span or at.z > span:
			inside = false
		if one.is_cruising(along) and at.y < perch.y + DragonFlight.CLEARANCE * 0.9:
			high = false
		if absf(at.y - previous.y) > DragonFlight.SLOPE * DragonFlight.STEP + 0.01:
			gentle = false
		previous = at
		along += DragonFlight.STEP
	_check("it stays over the map", inside)
	_check("it cruises well above the ground", high)
	_check("and climbs and dives no steeper than it can", gentle)
	var home := DragonFlight.home(Vector3(100.0, 40.0, 120.0), perch, null)
	_check("a flight home ends on the perch", home.position_at(home.length).is_equal_approx(perch)
			and home.position_at(0.0).is_equal_approx(Vector3(100.0, 40.0, 120.0)))

	## Fire melts snow and burns flowers.
	var snow := GroundTrails.new()
	var spot := Vector3(200.0, 5.0, 200.0)
	snow.melt(spot, 3.0)
	_check("fire melts the snow", snow.melt_at(spot) > 0.9 and snow.depth_at(spot) == 0.0)
	snow.tick(GroundTrails.REFILL_TIME)
	_check("and melted snow comes back more slowly than a footprint fills",
			snow.melt_at(spot) > 0.5, "%.2f" % snow.melt_at(spot))
	snow.free()
	var before := Season.current
	Season.current = Season.Kind.SPRING
	var meadow := Chunk.new()
	add_child(meadow)
	meadow.build(5, &"plains", GameState.chunk_rng(5), {})
	var flowers := meadow.ground_cover
	if flowers != null and flowers.flower_count() > 0:
		var first: Transform3D = flowers._beds[0]["transforms"][0]
		_check("a sword cannot cut flowers", flowers.cut(meadow.global_position + first.origin,
				3.0, Vector3.RIGHT, 360.0) == 0)
		_check("but fire burns them", flowers.burn(meadow.global_position + first.origin, 3.0) > 0
				and flowers.burnt_flowers() > 0)
	else:
		_check("spring has flowers to burn", false)
	meadow.free()
	Season.current = before

	_check("the dragon roars", GameSfx.RECIPES.has(&"roar") and GameSfx.RECIPES.has(&"wings"))
	_check("and is heard a long way off", GameSfx.loudness(60.0 / Dragon.ROAR_REACH) > 0.2
			and GameSfx.loudness(60.0) == 0.0)


func _test_charged_attacks() -> void:
	print("\n--- charged attacks")
	var shapes := {
		&"knight": AbilityData.Shape.MELEE_ARC, &"barbarian": AbilityData.Shape.MELEE_ARC,
		&"thief": AbilityData.Shape.PROJECTILE, &"archer": AbilityData.Shape.PROJECTILE,
		&"mage": AbilityData.Shape.NOVA,
	}
	for id: StringName in shapes:
		var charged := ArchetypeDB.get_archetype(id).charged_attack
		_check("%s has a charged attack" % id, charged != null and charged.shape == shapes[id])
		if charged == null:
			continue
		_check("%s's charged attack does one damage" % id, charged.damage == 1)
		_check("%s's charged animation exists" % id, RigAnimations.has_clip(charged.animation))
		match charged.shape:
			AbilityData.Shape.MELEE_ARC:
				_check("%s spins all the way round" % id, charged.arc_degrees >= 180.0)
			AbilityData.Shape.PROJECTILE:
				_check("%s throws a flurry all round" % id, charged.projectile_count >= 8)
			AbilityData.Shape.NOVA:
				_check("%s's ring reaches further than a sword" % id, charged.radius > 5.0)

	## A spin reaches what is behind, where an ordinary swing does not.
	var spinner := Combatant.new()
	spinner.faction = Combatant.Faction.PLAYER
	spinner.hit_radius = 0.42
	spinner.hit_height = 1.6
	add_child(spinner)
	spinner.global_position = Vector3(-500.0, 0.0, -500.0)
	var behind := Combatant.new()
	behind.hit_radius = 0.45
	behind.hit_height = 1.7
	add_child(behind)
	behind.global_position = spinner.global_position + Vector3(0.0, 0.0, 2.5)
	var forward := Vector3(0, 0, -1)
	_check("an ordinary swing misses what is behind", not CombatResolver.arc_targets(get_tree(),
			spinner, spinner.global_position, forward, AbilityDB.get_ability(&"sword_swing"))
			.has(behind))
	_check("a spin catches it", CombatResolver.arc_targets(get_tree(), spinner,
			spinner.global_position, forward, AbilityDB.get_ability(&"sword_spin")).has(behind))
	spinner.queue_free()
	behind.queue_free()

	## Holding and letting go.
	var pid := PlayerRegistry.make_pid(1, 0)
	PlayerRegistry.add_entry(pid, &"barbarian")
	var hero := PlayerCharacter.new()
	Combatant.setup_body(hero, 0.42, 1.6)
	add_child(hero)
	hero.configure(pid, ArchetypeDB.get_archetype(&"barbarian"))
	hero.global_position = Vector3(-520.0, 50.0, -520.0)
	_check("not charging until the attack button is held", not hero.charge_step(1.0, true)
			and hero.charge_level == 0.0)
	hero._charge_time = 0.0
	hero.charge_step(0.1, true)
	_check("a tap shows no charge", hero.charge_level == 0.0)
	_check("and letting go of a tap does nothing", not hero.charge_step(0.016, false))
	hero._charge_time = 0.0
	hero.charge_step(0.5, true)
	_check("holding builds the charge", hero.charge_level > 0.3 and hero.charge_level < 1.0,
			"%.2f" % hero.charge_level)
	_check("letting go early does nothing", not hero.charge_step(0.016, false)
			and hero.charge_level == 0.0)
	hero._charge_time = 0.0
	hero.charge_step(PlayerCharacter.CHARGE_TIME, true)
	_check("held long enough, it is full", hero.charge_level >= 1.0)
	_check("letting go unleashes the charged attack", hero.charge_step(0.016, false)
			and hero.cooldown_fraction(hero.archetype.charged_attack) > 0.0)
	_check("and the charge is spent", hero.charge_level == 0.0 and hero._charge_time < 0.0)
	hero._charge_time = 0.0
	hero.charge_step(PlayerCharacter.CHARGE_TIME, true)
	hero._on_damaged(1, hero.global_position + Vector3.FORWARD)
	_check("a hit knocks the charge out", hero.charge_level == 0.0)
	PlayerRegistry.roster.erase(pid)
	PlayerRegistry.despawn(pid)
	hero.queue_free()


## Compares a repainted palette with the original: every blue scale texel should now be `hue`,
## and every other texel exactly as it was.
func _repainted(before: Image, after: Image, hue: float) -> Dictionary:
	var result := {"scales": 0, "wrong": 0, "moved": 0}
	for y in before.get_height():
		for x in before.get_width():
			var was := before.get_pixel(x, y)
			var now := after.get_pixel(x, y)
			if was.h >= 0.5 and was.h <= 0.75 and was.s >= 0.25:
				result["scales"] += 1
				var off := absf(now.h - hue)
				if minf(off, 1.0 - off) > 0.02:
					result["wrong"] += 1
			elif not now.is_equal_approx(was):
				result["moved"] += 1
	return result


## The dragon's 16x16 palette, decoded from the PNG embedded in the .glb.
func _dragon_palette() -> Image:
	var bytes := FileAccess.get_file_as_bytes(Dragon.MODEL_PATH)
	if bytes.size() < 20:
		return null
	var json_length := bytes.decode_u32(12)
	var info: Dictionary = JSON.parse_string(bytes.slice(20, 20 + json_length).get_string_from_utf8())
	var binary := 20 + json_length + 8
	var view: Dictionary = info["bufferViews"][int(info["images"][0]["bufferView"])]
	var start := binary + int(view.get("byteOffset", 0))
	var image := Image.new()
	image.load_png_from_buffer(bytes.slice(start, start + int(view["byteLength"])))
	return image


## The mountain spilling into the chunks round it, the bluffs and their bridges, the river's land
## bridges and its deeper cut near the source -- built for whole maps, as the game builds them.
func _test_spill_and_bridges() -> void:
	print("\n--- the mountain's spill, bluffs and bridges")
	var tiles := WorldGenerator.CHUNK_TILES
	var seams := ""
	var spilled := 0
	var wavy := 0
	var sky := 0
	var sky_problems := ""
	var land := 0
	var land_problems := ""
	var sink_problems := ""
	for world_seed: int in [4242, 7, 31, 2026, 3, 17]:
		var plan := WorldGenerator.plan(world_seed)
		var tiers: PackedInt32Array = plan["tiers"]
		var mountain: int = (plan["biomes"] as Array).find(&"mountain")
		var terrains: Array[TerrainData] = []
		for index in 16:
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(world_seed) ^ (index * 2654435761)
			terrains.append(WorldGenerator.heightmap(BiomeLibrary.get_biome(plan["biomes"][index]),
					rng, WorldGenerator.context(tiers, index, plan["river"], plan["entrances"],
					plan["shape_seed"])))
		for index in 16:
			var terrain := terrains[index]
			## What each chunk thinks lies across its border is what the next chunk built there.
			for side in 4:
				var other := WorldGenerator.neighbour_cell(index, side)
				if other < 0:
					continue
				for lane in tiles:
					var mine := WorldGenerator._from_side(tiles, side, 0, lane)
					var theirs := WorldGenerator._from_side(tiles, (side + 2) % 4, 0, lane)
					var beyond := terrains[other]
					if terrain.is_water(mine.x, mine.y) or beyond.is_water(theirs.x, theirs.y) \
							or beyond.is_slope(theirs.x, theirs.y):
						continue
					if terrain.edge_level(side, lane) != beyond.level(theirs.x, theirs.y):
						seams += " seed %d: %d->%d lane %d;" % [world_seed, index, other, lane]
						break
			## The mountain's terraces, over the border in the chunks beside it, with an edge that
			## wanders rather than following the border.
			if index != mountain and WorldGenerator._chebyshev(index, mountain) == 1:
				var reaches := {}
				for lane in tiles:
					var deepest := -1
					for depth in tiles / 2:
						var side := WorldGenerator._side_towards(index, mountain)
						if side < 0:
							break
						var tile := WorldGenerator._from_side(tiles, side, depth, lane)
						if terrain.level(tile.x, tile.y) >= terrain.base_level + WorldGenerator.TERRACE_RISE \
								and not terrain.is_water(tile.x, tile.y):
							deepest = depth
					if deepest >= 0:
						reaches[deepest] = true
				if not reaches.is_empty():
					spilled += 1
				if reaches.size() >= 4:
					wavy += 1
			for spec: Dictionary in terrain.bridges:
				var from: Vector2i = spec["from"]
				var to: Vector2i = spec["to"]
				var level: int = spec["level"]
				match spec.get("kind", &"plank"):
					&"sky":
						sky += 1
						## Resting on bluff tops at both ends, over lower ground, the far one
						## reached across it.
						var ends := [from, to]
						for end: Vector2i in ends:
							if terrain.level(end.x, end.y) != level or terrain.reach[end.y * tiles + end.x] == 0:
								sky_problems += " seed %d chunk %d end %s;" % [world_seed, index, end]
						var middle := (from + to) / 2
						if terrain.level(middle.x, middle.y) >= level:
							sky_problems += " seed %d chunk %d: nothing under it;" % [world_seed, index]
					&"land":
						land += 1
						## Over the river, flagged as a bridge, between banks at its deck.
						var over := 0
						for z in range(from.y, to.y + 1):
							for x in range(from.x, to.x + 1):
								if terrain.is_water(x, z):
									over += 1
									if not terrain.is_bridge(x, z):
										land_problems += " seed %d chunk %d (%d,%d) open;" % [world_seed, index, x, z]
								elif terrain.is_slope(x, z) or terrain.level(x, z) != level - int(spec["lift"]) + 1:
									## Its curves up are its own: the banks under them stay flat.
									land_problems += " seed %d chunk %d (%d,%d) bank;" % [world_seed, index, x, z]
						## High enough over the water to raft under: 2.5 m and more.
						var span: Vector2i = spec["span"]
						var wet := Vector2i(span.x, from.y + 1) if spec["along_x"] else Vector2i(from.x + 1, span.x)
						if level * ChunkMesher.STEP_HEIGHT - terrain.water_surface(wet.x, wet.y) < 2.5:
							land_problems += " seed %d chunk %d: too low to raft under;" % [world_seed, index]
						if over == 0:
							land_problems += " seed %d chunk %d: no river under it;" % [world_seed, index]
		## The cut: deeper on the mountain and the chunk below it, ordinary after.
		var cells: Array = (plan["river"] as Dictionary).get("cells", [])
		for step in cells.size():
			var want := WorldGenerator.RIVER_SINK if tiers[cells[step]] >= WorldGenerator.Tier.HIGHLANDS else 0.0
			var terrain := terrains[cells[step]]
			## The water only ever goes down: along the current, and out over each border.
			for index in tiles * tiles:
				if terrain.water[index] == 0:
					continue
				var x := index % tiles
				var z := index / tiles
				if want > 0.0 and terrain.sink_at(x, z) != want:
					sink_problems += " seed %d step %d not cut;" % [world_seed, step]
					break
				var ahead := Vector2i((Vector2(x + 0.5, z + 0.5) + terrain.flow[index] * 1.2).floor())
				if terrain.is_water(ahead.x, ahead.y) \
						and terrain.water_surface(ahead.x, ahead.y) > terrain.water_surface(x, z) + 0.01:
					sink_problems += " seed %d step %d rises at %d,%d;" % [world_seed, step, x, z]
					break
			if step + 1 < cells.size():
				var exit: Array = (plan["river"]["parts"][cells[step]] as Dictionary)["exit"]
				var below := terrains[cells[step + 1]]
				var out := WorldGenerator._from_side(tiles, exit[0], 0, exit[1])
				var into := WorldGenerator._from_side(tiles, (int(exit[0]) + 2) % 4, 0, exit[1])
				if below.water_surface(into.x, into.y) > terrain.water_surface(out.x, out.y) + 0.01:
					sink_problems += " seed %d step %d: up into the next chunk;" % [world_seed, step]
	_check("every chunk knows the level across its borders, lane by lane", seams == "", seams)
	_check("the mountain spills over into the chunks round it", spilled >= 12,
			"%d chunks over 6 seeds" % spilled)
	_check("and its edge there wanders rather than following the border", wavy >= 8,
			"%d chunks" % wavy)
	_check("bluffs with bridges between them, on bluff tops at both ends", sky >= 10 \
			and sky_problems == "", "%d bridges;%s" % [sky, sky_problems])
	## And a land bridge's own top: level with the banks at its ends, its deck over the water.
	var deck_ok := false
	for world_seed: int in [7, 17, 31]:
		var plan := WorldGenerator.plan(world_seed)
		for cell: int in (plan["river"] as Dictionary).get("cells", []):
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(world_seed) ^ (cell * 2654435761)
			var terrain := WorldGenerator.heightmap(BiomeLibrary.get_biome(plan["biomes"][cell]),
					rng, WorldGenerator.context(plan["tiers"], cell, plan["river"], plan["entrances"],
					plan["shape_seed"]))
			for spec: Dictionary in terrain.bridges:
				if spec.get("kind", &"") != &"land" or deck_ok:
					continue
				var built := RiverBuilder.build_land_bridge(spec, terrain, BiomeLibrary.get_biome(plan["biomes"][cell]))
				var faces: PackedVector3Array = ((built.get_node("Deck") as StaticBody3D).get_child(0) as CollisionShape3D).shape.get_faces()
				var top := -INF
				var bottom := INF
				for point in faces:
					top = maxf(top, point.y)
					bottom = minf(bottom, point.y)
				var deck := int(spec["level"]) * ChunkMesher.STEP_HEIGHT
				var bank := deck - (int(spec["lift"]) - 1) * ChunkMesher.STEP_HEIGHT
				deck_ok = is_equal_approx(top, deck) and bottom < bank + 0.1
				built.free()
	_check("a land bridge curves up from its banks to its deck, solid all the way", deck_ok)
	_check("land bridges over the river, high enough to raft under, curving up from flat banks", land >= 4 \
			and land_problems == "", "%d land bridges;%s" % [land, land_problems])
	_check("the river runs a metre deeper near its source, its water only ever going down", sink_problems == "", sink_problems)

	_test_organic_edges()

	## A bluff's far end is walked to over the bridge: without the span, it is cut off.
	var forest := BiomeLibrary.get_biome(&"plains")
	var found := false
	for attempt in 30:
		var terrain := WorldGenerator.heightmap(forest, _rng(700 + attempt))
		if terrain.spans.is_empty():
			continue
		var span := terrain.spans[0]
		var far := span.w * tiles + span.z
		var crossed := terrain.reach[far] == 1
		terrain.spans.clear()
		terrain.flood_reach()
		_check("a bluff's far end is reached over its bridge, and only that way",
				crossed and terrain.reach[far] == 0)
		found = true
		break
	if not found:
		_check("a bluff's far end is reached over its bridge, and only that way", false, "no bluffs")


## Every step in a real chunk's drawn ground has a wall facing its low side: no slits to see
## through, above all where smoothed cliffs meet ground that keeps square edges.
## The sun is up exactly half of each day, and night is dim, not black.
func _test_day_and_night() -> void:
	var up := 0
	var unit := true
	for i in 1440:
		var direction := DayNight.sun_direction((i + 0.5) / DayNight.DAY)
		up += int(direction.y > 0.0)
		unit = unit and absf(direction.length() - 1.0) < 0.001
	_check("the sun is above the horizon twelve minutes of twenty-four", up == 720, "%d s" % up)
	_check("the sun goes round in a circle", unit
			and DayNight.sun_direction(0.25).is_equal_approx(-DayNight.sun_direction(0.75)))
	_check("it is light at noon and dark at midnight", DayNight.daylight(0.25) > 0.99
			and DayNight.daylight(0.75) < 0.01)


## Paths join every ramp, and torches stand along them, off the paths themselves.
func _test_paths() -> void:
	var problems := ""
	for world_seed: int in [17, 3, 42, 4242, 7, 31, 2026, 1, 8, 21]:
		var plan := WorldGenerator.plan(world_seed)
		var terrains: Array[TerrainData] = []
		for index in 16:
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(world_seed) ^ (index * 2654435761)
			terrains.append(WorldGenerator.heightmap(BiomeLibrary.get_biome(plan["biomes"][index]),
					rng, WorldGenerator.context(plan["tiers"], index, plan["river"], plan["entrances"],
					plan["shape_seed"])))
		var network := PathNetwork.lay(terrains, plan["biomes"], plan["shape_seed"])
		var torches := network.torches()
		var count := 0
		for cell: int in torches:
			for tile: Vector2i in torches[cell]:
				count += 1
				var at := tile.y * 64 + tile.x
				if terrains[cell].path[at] != 0 or terrains[cell].is_water(tile.x, tile.y):
					problems += " seed %d: torch in the way;" % world_seed
		if not network.joined or count < 25:
			problems += " seed %d: joined %s, %d torches;" % [world_seed, network.joined, count]
	_check("paths join every slope, with torches beside them", problems == "", problems)


## Broadleaves and palms: named by the biome tables, about a unit tall, leaves cut out at the edges.
func _test_gem_tally() -> void:
	var tally := GemTally.new()
	add_child(tally)
	_check("the gem tally is hidden until a gem is picked up", not tally.visible)
	tally.show_gem(5, 42)
	var shown := tally._holder.get_child_count() == 1 and tally._label.text == "42"
	tally.show_gem(10, 52)
	_check("picking up a gem shows that gem and the party's gold at once", tally.visible and shown
			and tally._label.text == "52" and tally._holder.get_child_count() == 1
			and tally.position.y == GemTally.TOP)
	tally._process(GemTally.SHOW_FOR - 0.5)
	var stayed := tally._slide == null
	tally._process(1.0)
	_check("the gem tally slides away five seconds after the last gem", stayed and tally._slide != null)
	tally.queue_free()


func _test_broad_trees() -> void:
	var round := BiomeLibrary.PROP_ROOT + "procedural/Models/GLB format/tree-round.glb"
	var palm := round.replace("tree-round", "tree-palm")
	_check("broadleaves and palms are named by the biome tables", BroadTree.is_broad(round)
			and BroadTree.kind_of(round) == BroadTree.Kind.ROUND and BroadTree.kind_of(palm) == BroadTree.Kind.PALM
			and not BroadTree.is_broad(round.replace("procedural", "kenney_survival-kit"))
			and not PineTree.is_pine(round))
	_check("broadleaves turn gold in the fall, palms do not, and both are snowed on",
			BroadTree.look_of(BroadTree.Kind.ROUND, Season.Kind.FALL) == PineTree.Look.GOLD
			and BroadTree.look_of(BroadTree.Kind.PALM, Season.Kind.FALL) == PineTree.Look.GREEN
			and BroadTree.look_of(BroadTree.Kind.PALM, Season.Kind.WINTER) == PineTree.Look.SNOW)
	var beach := false
	for prop: Dictionary in BiomeLibrary.get_biome(&"beach").props:
		beach = beach or BroadTree.is_broad(prop["path"])
	var elsewhere := 0
	for id: StringName in BiomeLibrary.all_ids():
		for prop: Dictionary in BiomeLibrary.get_biome(id).props:
			if BroadTree.is_broad(prop["path"]) and BroadTree.kind_of(prop["path"]) == BroadTree.Kind.ROUND:
				elsewhere += 1
	_check("palms grow on the beach and broadleaves in several biomes", beach and elsewhere >= 3,
			"%s %d" % [beach, elsewhere])
	var sizes := true
	var trees: Array[MeshInstance3D] = []
	for kind: BroadTree.Kind in [BroadTree.Kind.ROUND, BroadTree.Kind.PALM]:
		for pick in BroadTree.SHAPES:
			var tree := BroadTree.make(kind, PineTree.Look.GREEN, pick)
			trees.append(tree)
			var bounds := tree.mesh.get_aabb()
			sizes = sizes and bounds.end.y > 0.85 and bounds.end.y < 1.15 and bounds.position.y < 0.0 \
					and bounds.size.x < 1.2 and tree.mesh.get_surface_count() == 1
	_check("every broadleaf and palm is about a unit tall, rooted, one surface", sizes)
	var fronds := ((trees[-1].material_override as ShaderMaterial).get_shader_parameter("fringe_map") as Texture2D).get_image()
	var clear := 0
	for x in fronds.get_width():
		if fronds.get_pixel(x, int(fronds.get_height() * 0.5)).a < 0.5:
			clear += 1
	_check("a frond is leaflets with gaps between them",
			clear > fronds.get_width() / 8 and clear < fronds.get_width() * 9 / 10)
	## Its relief is rings round the trunk, so it tilts up and down the texture, not across.
	var rings := ((trees[-1].material_override as ShaderMaterial).get_shader_parameter("bark_normal_map") as Texture2D).get_image()
	var tilt := 0.0
	for y in rings.get_height():
		tilt += absf(rings.get_pixel(100, y).g - 0.5)
	_check("the palm's bark is ringed", tilt / rings.get_height() > 0.03)
	for tree in trees:
		tree.free()


## Pines: one to three layers, needles cut out of their fringes, normal maps on both materials.
func _test_pines() -> void:
	var tree := BiomeLibrary.PROP_ROOT + "kenney_survival-kit/Models/GLB format/tree-tall.glb"
	_check("conifers are pines and rocks are not", PineTree.is_pine(tree)
			and not PineTree.is_pine(tree.replace("tree-tall", "rock-a")))
	_check("pines turn gold in the fall and white in winter",
			PineTree.look_of(tree, Season.Kind.SUMMER) == PineTree.Look.GREEN
			and PineTree.look_of(tree, Season.Kind.FALL) == PineTree.Look.GOLD
			and PineTree.look_of(tree, Season.Kind.WINTER) == PineTree.Look.SNOW)
	var layers := {}
	var sizes := true
	var pines: Array[MeshInstance3D] = []
	for pick in range(-18, 18):
		var pine := PineTree.make(PineTree.Look.GREEN, pick)
		pines.append(pine)
		layers[pine.get_meta("layers")] = true
		var bounds := pine.mesh.get_aabb()
		sizes = sizes and bounds.end.y > 0.95 and bounds.end.y < 1.1 and bounds.position.y < 0.0 \
				and bounds.size.x < 0.75 and pine.mesh.get_surface_count() == 1
	_check("pines have one, two or three layers", layers.size() == 3 and layers.has(1) and layers.has(3))
	_check("every pine is about a unit tall and rooted", sizes)
	_check("the same pick is the same tree", pines[0].mesh == pines[18].mesh)
	var leaf := pines[0].material_override as ShaderMaterial
	var fringe := (leaf.get_shader_parameter("fringe_map") as Texture2D).get_image()
	var clear := 0
	for x in fringe.get_width():
		if fringe.get_pixel(x, int(fringe.get_height() * 0.6)).a < 0.5:
			clear += 1
	_check("a fringe is needles with gaps between them",
			clear > fringe.get_width() / 8 and clear < fringe.get_width() * 9 / 10)
	_check("its normal map is not flat", _bumpy(leaf.get_shader_parameter("mat_normal_map")))
	_check("nor the bark's", _bumpy(leaf.get_shader_parameter("bark_normal_map")))
	for pine in pines:
		pine.free()


func _test_ground_noise() -> void:
	var size := GroundNoise.SIZE
	var began := Time.get_ticks_msec()
	var noise := GroundNoise.draw_layered()
	var stones := GroundNoise.draw_stones()
	print("ground noise drawn in %d ms" % (Time.get_ticks_msec() - began))
	var low := 1.0
	var high := 0.0
	## No step between neighbours, across the edges where it repeats above all.
	var step := 0.0
	for i in size:
		for at in [i * size + size - 1, (size - 1) * size + i, i * size + i]:
			low = minf(low, noise[at])
			high = maxf(high, noise[at])
		step = maxf(step, absf(noise[i * size] - noise[i * size + size - 1]))
		step = maxf(step, absf(noise[i] - noise[(size - 1) * size + i]))
	_check("the ground's noise is between 0 and 1 and varies", low >= 0.0 and high <= 1.0 and high - low > 0.4)
	_check("it repeats without a seam", step < 0.2)
	var within := 0
	for i in size * size:
		if stones[i * 3] < 0.0:
			within += 1
	_check("stones lie about, with ground between them",
			within > size * size / 20 and within < size * size / 3)


func _bumpy(texture: Texture2D) -> bool:
	var image := texture.get_image()
	var lean := 0.0
	for x in image.get_width():
		lean += absf(image.get_pixel(x, 100).r - 0.5)
	return lean / image.get_width() > 0.03


## Up a slope between chunks the colours run into one another: no step across it, and none where it
## meets the ground at its foot.
func _test_slope_colors() -> void:
	var worst := 0.0
	var slopes := 0
	for world_seed: int in [3, 17, 42]:
		var plan := WorldGenerator.plan(world_seed)
		for index in 16:
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(world_seed) ^ (index * 2654435761)
			var ctx := WorldGenerator.context(plan["tiers"], index, plan["river"], plan["entrances"],
					plan["shape_seed"])
			ctx["layout"] = plan["biomes"]
			var biome := BiomeLibrary.get_biome(plan["biomes"][index])
			var terrain := WorldGenerator.heightmap(biome, rng, ctx)
			var own := Season.ground_color(biome.id, biome.ground_color)
			for ramp: Dictionary in terrain.ramps:
				slopes += 1
				var lane: int = ramp["start"] + 1
				var last: Color
				for depth in range(int(ramp["length"]), -1, -1):
					var tile := WorldGenerator._from_side(64, ramp["side"], mini(depth, int(ramp["length"]) - 1), lane)
					var corner := Vector2(tile)
					if depth == int(ramp["length"]):
						corner -= Vector2(ChunkMesher.NEIGHBOUR_DX[ramp["side"]], ChunkMesher.NEIGHBOUR_DZ[ramp["side"]])
					if ramp["side"] < 2:
						corner += Vector2(ChunkMesher.NEIGHBOUR_DX[ramp["side"]], ChunkMesher.NEIGHBOUR_DZ[ramp["side"]])
					var here := terrain.paint.tint(own, Vector3(corner.x * 2.0, 99.0, corner.y * 2.0),
							GroundPaint.Kind.GROUND, tile)
					var before := last
					if depth == int(ramp["length"]):
						before = terrain.paint._owner_color(0, corner, 0)
					worst = maxf(worst, maxf(absf(here.r - before.r), maxf(absf(here.g - before.g), absf(here.b - before.b))))
					last = here
	_check("colours run into one another up a slope between chunks", slopes > 10 and worst < 0.35,
			"%d slopes, worst step %.2f" % [slopes, worst])


func _test_no_cracks() -> void:
	var plan := WorldGenerator.plan(17)
	var cell := 1
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(17) ^ (cell * 2654435761)
	var biome := BiomeLibrary.get_biome(plan["biomes"][cell])
	var terrain := WorldGenerator.heightmap(biome, rng, WorldGenerator.context(plan["tiers"], cell,
			plan["river"], plan["entrances"], plan["shape_seed"]))
	var vertices: PackedVector3Array = ChunkMesher.build(terrain, biome, rng) \
			.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var buckets := {}
	for i in range(0, vertices.size(), 3):
		var box := AABB(vertices[i], Vector3.ZERO).expand(vertices[i + 1]).expand(vertices[i + 2]).grow(0.01)
		for x in range(floori(box.position.x), floori(box.end.x) + 1):
			for z in range(floori(box.position.z), floori(box.end.z) + 1):
				var key := Vector2i(x, z)
				if not buckets.has(key):
					buckets[key] = []
				(buckets[key] as Array).append(i)
	var across := 63 * 8
	var heights := PackedFloat32Array()
	for z in across:
		for x in across:
			heights.append(terrain.surface_at((x + 0.37) / 8.0, (z + 0.41) / 8.0))
	var steps := 0
	var missing := 0
	for z in across - 1:
		for x in across - 1:
			for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
				var a := heights[z * across + x]
				var b := heights[(z + d.y) * across + x + d.x]
				if absf(a - b) < 0.9 or minf(a, b) < -50.0:
					continue
				steps += 1
				var p := Vector3((x + 0.37) / 4.0, (a + b) * 0.5 * ChunkMesher.STEP_HEIGHT + 0.05, (z + 0.41) / 4.0)
				var q := p + Vector3(d.x, 0.0, d.y) * 0.25
				var from := p if a < b else q
				var to := q if a < b else p
				var walled := false
				for key: Vector2i in [Vector2i(floori(p.x), floori(p.z)), Vector2i(floori(q.x), floori(q.z))]:
					for i: int in buckets.get(key, []):
						var face := (vertices[i + 1] - vertices[i]).cross(vertices[i + 2] - vertices[i])
						if face.dot(to - from) > 0.0 and Geometry3D.segment_intersects_triangle(from, to,
								vertices[i], vertices[i + 1], vertices[i + 2]) != null:
							walled = true
							break
					if walled:
						break
				if not walled:
					missing += 1
	_check("every step in the ground has a wall facing its low side", steps > 1000 and missing == 0,
			"%d of %d without" % [missing, steps])


## Chunks meeting lower ones spill over the border in lobes, coloured as their own ground; the
## lake wanders; and the crates and gems.
func _test_organic_edges() -> void:
	_test_no_cracks()
	_test_day_and_night()
	_test_paths()
	_test_slope_colors()
	var tiles := WorldGenerator.CHUNK_TILES
	var lobed := 0
	var depths := {}
	var owned := true
	for world_seed: int in [7, 31]:
		var plan := WorldGenerator.plan(world_seed)
		var tiers: PackedInt32Array = plan["tiers"]
		for index in 16:
			if tiers[index] != WorldGenerator.Tier.GROUND:
				continue
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(world_seed) ^ (index * 2654435761)
			var ctx := WorldGenerator.context(tiers, index, plan["river"], plan["entrances"],
					plan["shape_seed"])
			var terrain := WorldGenerator.heightmap(BiomeLibrary.get_biome(plan["biomes"][index]),
					rng, ctx)
			for side in 4:
				var other := WorldGenerator.neighbour_cell(index, side)
				if other < 0 or tiers[other] != WorldGenerator.Tier.HIGHLANDS:
					continue
				lobed += 1
				for lane in range(8, tiles - 8, 3):
					var depth := 0
					while depth < 16:
						var tile := WorldGenerator._from_side(tiles, side, depth, lane)
						if terrain.level(tile.x, tile.y) != WorldGenerator.base_level(tiers[other]) \
								or terrain.is_slope(tile.x, tile.y):
							break
						## Some higher chunk's -- where two meet at a corner, either.
						var owner := terrain.owner[tile.y * tiles + tile.x] - 1
						if owner < 0 or WorldGenerator.base_level(tiers[owner]) <= terrain.base_level:
							owned = false
						depth += 1
					depths[depth] = true
	_check("higher ground spills over the border in lobes of many depths", lobed > 0 \
			and depths.size() >= 5, "%d borders, depths %s" % [lobed, str(depths.keys())])
	_check("and is coloured as the chunk it came from", owned)

	## The lake's shore, measured out from its middle in every direction: not a circle.
	var lake := WorldGenerator.heightmap(BiomeLibrary.get_biome(&"lake"), _rng(12))
	var nearest := INF
	var furthest := 0.0
	var half := (tiles - 1) * 0.5
	for step in 32:
		var angle := TAU * step / 32
		var out := 0.0
		while out < half:
			var x := roundi(half + cos(angle) * out)
			var z := roundi(half + sin(angle) * out)
			if lake.level(x, z) == lake.base_level and lake.deep[z * tiles + x] == 0 and out > half * 0.3:
				break
			out += 0.5
		nearest = minf(nearest, out)
		furthest = maxf(furthest, out)
	_check("the lake's shore wanders rather than running round a circle", furthest > nearest * 1.25,
			"%.1f to %.1f tiles" % [nearest, furthest])

	## Gems: the right ones for a purse, each its own colour.
	_check("a purse is paid in the largest gems that fit", Gem.split(37) == [25, 10, 2] \
			and Gem.split(1) == [1] and Gem.split(8) == [5, 2, 1])
	var colours := {}
	for value in Gem.VALUES:
		colours[Gem.COLORS[value]] = true
		var model := Gem.build(value)
		model.free()
	_check("every gem has a colour of its own", colours.size() == Gem.VALUES.size())

	## Crates: in the chunks, liftable by anyone, and broken open by a blow.
	var chunk := Chunk.new()
	add_child(chunk)
	chunk.build(0, &"plains", _rng(33))
	var crates: Array[int] = []
	for index in chunk._props.size():
		if chunk.is_crate(index):
			crates.append(index)
	_check("a chunk has crates in it", crates.size() >= 2, "%d crates" % crates.size())
	if not crates.is_empty():
		var node := chunk._props[crates[0]]["node"] as Node3D
		var at := node.global_position
		var found := Chunk.nearest_liftable(get_tree(), at + Vector3(0.0, 0.0, -1.5), Vector3(0, 0, 1),
				3.0, true)
		_check("a crate can be picked up without a glove", not found.is_empty() \
				and chunk.is_crate(found["index"]))
		Chunk.struck(get_tree(), at + Vector3.UP * 0.5, 0.5)
		_check("a blow breaks a crate", not chunk.can_lift(crates[0]))
	chunk.free()


func _test_river() -> void:
	print("\n--- the river")
	var tiles := WorldGenerator.CHUNK_TILES
	var problems := ""
	var falls_seen := 0
	for world_seed: int in [4242, 7, 31, 2026, 8, 1, 2, 3, 5, 23]:
		var plan := WorldGenerator.plan(world_seed)
		var river: Dictionary = plan["river"]
		var cells: Array = river.get("cells", [])
		if cells.is_empty():
			problems += " seed %d has no river;" % world_seed
			continue
		var tiers: PackedInt32Array = plan["tiers"]
		if plan["biomes"][cells[0]] != &"mountain":
			problems += " seed %d: does not start on the mountain;" % world_seed
		if plan["biomes"][cells[-1]] != &"beach":
			problems += " seed %d: does not reach the sea;" % world_seed
		for step in range(1, cells.size()):
			if tiers[cells[step]] > tiers[cells[step - 1]]:
				problems += " seed %d: flows uphill into chunk %d;" % [world_seed, cells[step]]
			if plan["biomes"][cells[step]] == &"lake":
				problems += " seed %d: runs through the lake;" % world_seed
		for cell: int in cells:
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(world_seed) ^ (cell * 2654435761)
			var terrain := WorldGenerator.heightmap(BiomeLibrary.get_biome(plan["biomes"][cell]),
					rng, WorldGenerator.context(tiers, cell, river))
			if not terrain.water.has(1):
				problems += " seed %d: chunk %d has no water;" % [world_seed, cell]
			if terrain.bridges.is_empty():
				problems += " seed %d: chunk %d has no bridge;" % [world_seed, cell]
			for z in tiles:
				for x in tiles:
					if not terrain.is_water(x, z):
						continue
					if RiverBuilder.is_below_fall(terrain, x, z):
						falls_seen += 1
					## Downstream, the bed is never higher: the river only ever falls.
					var flow := terrain.flow[z * tiles + x]
					if flow == Vector2.ZERO:
						continue
					var next := Vector2i((Vector2(x + 0.5, z + 0.5) + flow * 1.2).floor())
					if terrain.is_water(next.x, next.y) \
							and terrain.level(next.x, next.y) > terrain.level(x, z):
						problems += " seed %d: chunk %d (%s, tier %d) rises at (%d,%d) %d -> %d, %s;" % [world_seed, cell, plan["biomes"][cell], tiers[cell], x, z, terrain.level(x, z), terrain.level(next.x, next.y), str(river["parts"][cell])]
						break
	_check("the river runs from a mountain pond, downhill, to the sea, with a bridge in every chunk",
			problems == "", problems)
	_check("and falls over waterfalls on the way", falls_seen > 20, "%d tiles below falls" % falls_seen)

	## Its second arm: off the river part way down, through the chunks between, into the lake.
	var branch_problems := ""
	var branches := 0
	for world_seed: int in [4242, 7, 31, 2026, 8, 17]:
		var plan := WorldGenerator.plan(world_seed)
		var river: Dictionary = plan["river"]
		var arm: Array = river.get("branch", [])
		if arm.is_empty():
			continue
		branches += 1
		if not (river["cells"] as Array).has(arm[0]) or plan["biomes"][arm[-1]] != &"lake":
			branch_problems += " seed %d: %s;" % [world_seed, str(arm)]
			continue
		for step in range(1, arm.size()):
			if plan["tiers"][arm[step]] > plan["tiers"][arm[step - 1]]:
				branch_problems += " seed %d: uphill;" % world_seed
		for cell: int in arm:
			var rng := RandomNumberGenerator.new()
			rng.seed = hash(world_seed) ^ (cell * 2654435761)
			var terrain := WorldGenerator.heightmap(BiomeLibrary.get_biome(plan["biomes"][cell]),
					rng, WorldGenerator.context(plan["tiers"], cell, river, plan["entrances"],
					plan["shape_seed"]))
			var plank := 0
			for spec: Dictionary in terrain.bridges:
				if spec.get("kind", &"plank") == &"plank":
					plank += 1
			## The chunk it splits in has two to cross; the rest, one each.
			if not terrain.water.has(1) or plank < (2 if cell == arm[0] else 1):
				branch_problems += " seed %d chunk %d: %d bridges;" % [world_seed, cell, plank]
			if cell == arm[-1]:
				## It runs right into the lake: river water beside the lake's.
				var meets := false
				for index in tiles * tiles:
					var x := index % tiles
					var z := index / tiles
					if not terrain.is_water(x, z):
						continue
					for side in 4:
						var nx := x + ChunkMesher.NEIGHBOUR_DX[side]
						var nz := z + ChunkMesher.NEIGHBOUR_DZ[side]
						if terrain.in_bounds(nx, nz) and not terrain.is_water(nx, nz) \
								and terrain.level(nx, nz) < terrain.base_level:
							meets = true
				if not meets:
					branch_problems += " seed %d: never reaches the lake;" % world_seed
	_check("a second arm of the river runs downhill into the lake, bridged on the way",
			branches >= 4 and branch_problems == "", "%d arms;%s" % [branches, branch_problems])

	## Deep water and the raft.
	var pid := PlayerRegistry.make_pid(1, 0)
	PlayerRegistry.add_entry(pid, &"knight")
	var hero := PlayerCharacter.new()
	Combatant.setup_body(hero, 0.42, 1.6)
	add_child(hero)
	hero.configure(pid, ArchetypeDB.get_archetype(&"knight"))
	hero.global_position = Vector3(-600.0, 4.0, -600.0)
	hero._river = {"surface": 5.1, "bank": 5.4, "flow": Vector3.RIGHT, "bridge": false}
	_check("no raft: down in the river is swept away", hero.is_swept() and not hero.is_rafting())
	_check("and a raft-less body goes through the water", hero.collision_mask & Combatant.LAYER_WATER == 0)
	hero.add_item(ItemDB.RAFT)
	_check("a raft is static gear, in the chests and the shop", ItemDB.is_passive(ItemDB.RAFT)
			and ItemDB.CHEST_CYCLE.has(ItemDB.RAFT) and ItemDB.price(ItemDB.RAFT) > 0)
	_check("carrying one, the river's surface is something to stand on",
			hero.collision_mask & Combatant.LAYER_WATER != 0)
	hero.global_position.y = 5.4
	_check("and up at the banks it is riding, not swept", hero.is_rafting() and not hero.is_swept())
	hero._river["bridge"] = true
	_check("a bridge is walked, not rafted", not hero.is_rafting() and not hero.is_swept())
	hero.remove_item(ItemDB.RAFT)
	_check("dropping the raft takes the footing with it", hero.collision_mask & Combatant.LAYER_WATER == 0)
	## The lake's and the sea's deep water answer the same way, and are rafted on too.
	hero._river = {"surface": 0.45, "bank": 0.45, "flow": Vector3.ZERO, "bridge": false, "still": true}
	hero.global_position.y = 0.2
	_check("at the surface of deep still water you are not yet in", not hero.is_swept())
	hero.global_position.y = -0.5
	_check("sunk into it, you have gone in", hero.is_swept())
	hero.add_item(ItemDB.RAFT)
	hero.global_position.y = 0.45 + Chunk.RAFT_RIDE
	_check("and a raft floats on still water: the sea and the lake",
			hero.is_rafting() and not hero.is_swept())
	hero.remove_item(ItemDB.RAFT)
	PlayerRegistry.roster.erase(pid)
	PlayerRegistry.despawn(pid)
	hero.queue_free()


# --- saved worlds ----------------------------------------------------------------------------

func _test_saved_worlds() -> void:
	print("\n--- saved worlds")
	## Files: written, listed, read back, deleted. Tests run in the dev sandbox (SaveManager).
	var world := SaveManager.new_world(98765)
	_check("a new world is written straight away", SaveManager.load_world(world.id) != null)
	_check("with the seed it was given", SaveManager.load_world(world.id).world_seed == 98765)
	var listed := false
	for each in SaveManager.list_worlds():
		listed = listed or each.id == world.id
	_check("and appears in the list of worlds", listed)
	world.gold = 321
	world.dragons_slain = 2
	world.opened_chests = PackedStringArray(["Chest_3_00", "Chest_5_01"])
	world.loose_gear = [{"item": "feather", "position": Vector3(10, 2, 30)}]
	world.characters = {"knight": {"gear": ["sword", "shield", "boots"], "max_health": 8}}
	world.revealed_entrances = PackedStringArray(["Entrance_fields"])
	world.unlocked_chests = PackedStringArray(["BigChest_Dwell"])
	SaveManager.save_world(world)
	var back := SaveManager.load_world(world.id)
	_check("progress survives a save and a load",
			back.gold == 321 and back.dragons_slain == 2
			and back.opened_chests == PackedStringArray(["Chest_3_00", "Chest_5_01"])
			and back.loose_gear.size() == 1
			and back.loose_gear[0]["position"] == Vector3(10, 2, 30)
			and (back.characters["knight"]["gear"] as Array).has("boots"))
	_check("and so do the dungeon entrances found and the big chests unlocked",
			back.revealed_entrances == PackedStringArray(["Entrance_fields"])
			and back.unlocked_chests == PackedStringArray(["BigChest_Dwell"]))
	var second := SaveManager.new_world()
	_check("each new world gets its own id and name",
			second.id != world.id and second.name != world.name, "%s / %s" % [world.name, second.name])
	SaveManager.delete_world(world.id)
	SaveManager.delete_world(second.id)
	_check("a deleted world is gone, backup and all",
			SaveManager.load_world(world.id) == null and SaveManager.load_world(second.id) == null)

	## A hero's kit: saved, then put back on a fresh hero.
	var pid := PlayerRegistry.make_pid(1, 2)
	PlayerRegistry.add_entry(pid, &"knight")
	var hero := PlayerCharacter.new()
	Combatant.setup_body(hero, 0.42, 1.6)
	add_child(hero)
	hero.configure(pid, ArchetypeDB.get_archetype(&"knight"))
	hero.add_item(ItemDB.HOOKSHOT)
	hero.add_item(ItemDB.FEATHER)
	hero.add_item(ItemDB.HEART)
	hero.add_item(ItemDB.ARMOR)
	hero.bugs = 7
	hero.resume_position = Vector3(40.0, 3.0, 60.0)
	hero.resume_view = Vector3(1.2, 30.0, float(PlayerCamera.Preset.BEHIND))
	var state := hero.save_state()
	_check("a saved hero keeps where they stood and how their camera was turned",
			state.get("position") == Vector3(40.0, 3.0, 60.0)
			and state.get("view") == Vector3(1.2, 30.0, float(PlayerCamera.Preset.BEHIND)))
	var hearts := hero.max_health
	hero.queue_free()
	PlayerRegistry.despawn(pid)

	var again := PlayerCharacter.new()
	Combatant.setup_body(again, 0.42, 1.6)
	add_child(again)
	again.configure(pid, ArchetypeDB.get_archetype(&"knight"))
	again.restore_state(state)
	_check("a restored hero has their gear back",
			again.has_item(ItemDB.HOOKSHOT) and again.has_item(ItemDB.FEATHER)
			and again.has_item(ItemDB.SWORD) and again.has_item(ItemDB.SHIELD), str(again.gear))
	_check("and their hotkeys", again.hotkeys == hero.hotkeys, str(again.hotkeys))
	_check("their heart containers count once, not twice",
			again.max_health == hearts and again.health == hearts, "%d vs %d" % [again.max_health, hearts])
	_check("and their armour and bugs", again.armor_level == 1 and again.bugs == 7)
	_check("and their camera, turned as it was",
			again.resume_view == hero.resume_view and is_equal_approx(again.camera_yaw, 1.2))
	var rig := PlayerCamera.new()
	add_child(rig)
	rig.setup(again, 0)
	_check("a camera built after the restore picks the saved view up",
			is_equal_approx(rig.yaw, 1.2) and is_equal_approx(rig.pitch, 30.0)
			and rig.preset == PlayerCamera.Preset.BEHIND, "%.2f %.1f" % [rig.yaw, rig.pitch])
	rig.restore_view(Vector3(-0.5, 200.0, float(PlayerCamera.Preset.OVERHEAD)))
	_check("and a later one, with the tilt kept in range",
			is_equal_approx(rig.yaw, -0.5) and rig.pitch == PlayerCamera.MAX_PITCH
			and rig.preset == PlayerCamera.Preset.OVERHEAD)
	rig.free()
	var stood := again.global_position
	again.restore_state({"position": Vector3(0.0, Combatant.KILL_HEIGHT - 10.0, 0.0)})
	_check("a saved spot off the map or below it is not returned to",
			again.global_position == stood
			and not PlayerCharacter.is_resumable(get_tree(), Vector3(-9999.0, 5.0, -9999.0)))
	again.restore_state({"gear": ["sword", "no_such_item"], "hotkeys": ["no_such_item", "", ""]})
	_check("items the game no longer has are skipped, and starting gear is kept",
			again.gear == ([ItemDB.SWORD, ItemDB.SHIELD] as Array[StringName])
			and again.hotkeys[0] == &"", str(again.gear))
	again.queue_free()
	PlayerRegistry.despawn(pid)
	PlayerRegistry.roster.erase(pid)

	## A chest opened in an earlier session opens without spilling its loot again.
	var chest := TreasureChest.new()
	add_child(chest)
	chest.setup(true, 50)
	var spilled := [0]
	chest.opened.connect(func(_c: TreasureChest) -> void: spilled[0] += 1)
	chest.set_open_quietly()
	_check("a chest can be shown open without spilling loot", chest.is_open and spilled[0] == 0)
	chest.queue_free()

	## A chest with an item in it: the item goes to whoever opens it, if they can take it. If they
	## already have one, the chest only shows it to them and shuts on it.
	var finder_pid := PlayerRegistry.make_pid(1, 3)
	PlayerRegistry.add_entry(finder_pid, &"knight")
	var finder := PlayerCharacter.new()
	Combatant.setup_body(finder, 0.42, 1.6)
	add_child(finder)
	finder.configure(finder_pid, ArchetypeDB.get_archetype(&"knight"))
	finder.global_position = Vector3(-700.0, 4.0, -700.0)
	var gear_chest := TreasureChest.new()
	add_child(gear_chest)
	gear_chest.item_id = ItemDB.LANTERN
	gear_chest.setup(true, 0)
	var small_chest := TreasureChest.new()
	add_child(small_chest)
	small_chest.setup(false, 20)
	_check("a chest holding an item is bigger than one holding gems",
			gear_chest._model.scale.x * 2.1 > small_chest._model.scale.x * 1.6 * 1.2)
	finder.add_item(ItemDB.LANTERN)
	gear_chest._request_open(finder_pid)
	_check("someone who already has the item is only shown it: the chest stays shut with it inside",
			not gear_chest.is_open and gear_chest._showing and gear_chest.item_id == ItemDB.LANTERN)
	gear_chest._showing = false
	finder.remove_item(ItemDB.LANTERN)
	var told: Array = []
	finder.announced.connect(func(lines: PackedStringArray, _s: float) -> void: told.append(lines))
	gear_chest._request_open(finder_pid)
	_check("someone who can take it is handed it, and holds it up",
			gear_chest.is_open and finder.has_item(ItemDB.LANTERN) and finder.is_showcasing()
			and finder.visual.is_holding_up())
	gear_chest.queue_free()
	small_chest.queue_free()
	finder.queue_free()
	PlayerRegistry.roster.erase(finder_pid)
	PlayerRegistry.despawn(finder_pid)

	## The character select: one seat per hero in a world, any heroes when joining someone.
	var lobby := LobbyScreen.new()
	add_child(lobby)
	lobby._choose_mode("offline")
	_check("a local game asks for a world first", lobby._step == LobbyScreen.Step.WORLD)
	lobby._choose_world(LobbyScreen.NEW_WORLD)
	for device in [PlayerBindings.KEYBOARD, 0, 1, 2]:
		lobby.claim_seat(device)
	var unique := true
	for turn in 12:
		lobby.step_hero(0, 1 if turn % 3 != 0 else -1)
		var seen := {}
		for hero_id in lobby.heroes():
			unique = unique and not seen.has(hero_id)
			seen[hero_id] = true
	_check("in a world no two seats can hold the same hero", unique, str(lobby.heroes()))
	lobby._choose_mode("join")
	_check("joining someone skips the world step", lobby._step == LobbyScreen.Step.SEATS
			and lobby.world_id() == LobbyScreen.NO_WORLD)
	lobby.queue_free()


# --- dungeons ---------------------------------------------------------------------------------

func _test_dungeons() -> void:
	print("\n--- dungeons")
	## Every map makes room for all eight ways in, each in the biome (and tier) it belongs in.
	var missing := ""
	for world_seed in range(1, 41):
		var plan := WorldGenerator.plan(world_seed)
		var entrances: Dictionary = plan["entrances"]
		for id: StringName in Dungeon.IDS:
			if not entrances.has(id):
				missing += " seed %d: no %s;" % [world_seed, id]
				continue
			var cell: int = entrances[id]
			var wanted: Array = WorldGenerator.DUNGEON_BIOMES[id]
			if plan["biomes"][cell] != wanted[0] or (wanted[1] >= 0 and plan["tiers"][cell] != wanted[1]):
				missing += " seed %d: %s in a %s;" % [world_seed, id, plan["biomes"][cell]]
	_check("every map has all eight dungeon entrances' biomes, temples in both tiers (40 seeds)",
			missing == "", missing)

	## And each one actually gets built in its chunk -- and the desert's mine is shut by a rock
	## the glove can lift.
	var unbuilt := ""
	var mine_ok := true
	for world_seed in [3, 8, 17, 23, 31, 42]:
		var plan := WorldGenerator.plan(world_seed)
		for id: StringName in plan["entrances"]:
			var cell: int = plan["entrances"][id]
			var chunk := Chunk.new()
			add_child(chunk)
			chunk.build(cell, plan["biomes"][cell], _rng(world_seed * 100 + cell),
					WorldGenerator.context(plan["tiers"], cell, plan["river"], plan["entrances"],
							plan["shape_seed"]))
			if chunk.entrance == null:
				unbuilt += " seed %d: %s;" % [world_seed, id]
			elif id == &"desert":
				var mine := chunk.entrance
				mine_ok = mine_ok and mine.get_node_or_null("Mine") != null and not mine.revealed \
						and chunk.can_lift(mine._rock_index)
			chunk.free()
	_check("every entrance finds a place in its chunk (6 seeds)", unbuilt == "", unbuilt)
	_check("the desert's mine is shut by a rock the glove can lift", mine_ok)

	## The scenes: each has somewhere to arrive, a way out, skeletons, chests, a guardian and a
	## big chest holding its reward, locked until the guardian falls.
	for index in Dungeon.IDS.size():
		var id := Dungeon.IDS[index]
		var packed := load(Dungeon.scene_path(id)) as PackedScene
		var dungeon := packed.instantiate() as Dungeon if packed != null else null
		_check("%s: the scene loads as a dungeon" % id, dungeon != null)
		if dungeon == null:
			continue
		add_child(dungeon)
		dungeon.dungeon_id = id
		dungeon.build(index)
		var entry := dungeon.entry_position()
		_check("%s: an entry, a way out and its own bounds" % id, dungeon.exit_door() != null
				and Dungeon.containing(get_tree(), entry) == dungeon
				and Dungeon.near_exit(get_tree(), dungeon.exit_door().door_position()) == dungeon
				and Dungeon.near_exit(get_tree(), entry) == null,
				"inside %s, out at the door %s, not at the entry %s" % [
						Dungeon.containing(get_tree(), entry) == dungeon,
						dungeon.exit_door() != null and Dungeon.near_exit(get_tree(),
								dungeon.exit_door().door_position()) == dungeon,
						Dungeon.near_exit(get_tree(), entry) == null])
		_check("%s: skeletons and chests to find" % id, dungeon.monsters.size() >= 5
				and dungeon.chests.size() >= 3, "%d monsters, %d chests" % [dungeon.monsters.size(),
						dungeon.chests.size()])
		_check("%s: a champion guards a locked big chest holding %s" % [id, dungeon.reward_item],
				dungeon.boss != null and dungeon.boss.data.id == &"skeleton_champion"
				and dungeon.big_chest != null and dungeon.big_chest.locked
				and ItemDB.exists(dungeon.reward_item) and dungeon.big_chest.item_id == dungeon.reward_item)
		_check("%s: nobody stands outside the walls" % id, _all_inside(dungeon))
		if index == 0:
			var chest := dungeon.big_chest
			_check("a locked chest will not open", not chest.try_open(null) and not chest.is_open)
			dungeon.boss.take_damage(dungeon.boss.max_health * 3, dungeon.boss.global_position + Vector3.FORWARD, 0.0, 0.0)
			_check("beating the guardian unlocks it", not chest.locked)
		dungeon.free()
	_check("the well's chest holds bombs and the fields' holds flippers",
			(load(Dungeon.scene_path(&"well")) as PackedScene).instantiate().get("reward_item") == ItemDB.BOMB
			and (load(Dungeon.scene_path(&"fields")) as PackedScene).instantiate().get("reward_item") == ItemDB.FLIPPERS)
	_check("dungeons sit off the map, clear of one another and of what is drawn",
			Dungeon.ORIGIN.x - 300.0 > WorldGenerator.CHUNK_SIZE * WorldGenerator.GRID
			and Dungeon.SPACING > Culling.MONSTER_VISIBLE_RANGE * 2.0)


## Every monster and chest in a dungeon stands on its floor, inside its walls.
func _all_inside(dungeon: Dungeon) -> bool:
	var spots: Array[Vector3] = [dungeon.entry_position()]
	for monster in dungeon.monsters:
		spots.append(monster.global_position)
	for chest in dungeon.chests:
		spots.append(chest.global_position)
	for at in spots:
		if not dungeon.bounds.has_point(at):
			return false
	return true


func _test_bombs_and_flippers() -> void:
	print("\n--- bombs and flippers")
	_check("bombs are equipment, sold in town; flippers just work",
			ItemDB.is_usable(ItemDB.BOMB) and ItemDB.price(ItemDB.BOMB) > 0
			and ItemDB.is_passive(ItemDB.FLIPPERS) and ItemDB.STATIC.has(ItemDB.FLIPPERS)
			and ItemDB.ORDER.find(ItemDB.LANTERN) == 5)
	var pid := PlayerRegistry.make_pid(1, 0)
	PlayerRegistry.add_entry(pid, &"knight")
	var hero := PlayerCharacter.new()
	Combatant.setup_body(hero, 0.42, 1.6)
	add_child(hero)
	hero.configure(pid, ArchetypeDB.get_archetype(&"knight"))
	hero.global_position = Vector3(-900.0, 4.0, -900.0)
	var other := PlayerCharacter.new()
	var other_pid := PlayerRegistry.make_pid(1, 1)
	PlayerRegistry.add_entry(other_pid, &"barbarian")
	Combatant.setup_body(other, 0.42, 1.6)
	add_child(other)
	other.configure(other_pid, ArchetypeDB.get_archetype(&"barbarian"))
	other.global_position = Vector3(-898.0, 4.0, -900.0)
	var far := PlayerCharacter.new()
	var far_pid := PlayerRegistry.make_pid(1, 2)
	PlayerRegistry.add_entry(far_pid, &"archer")
	Combatant.setup_body(far, 0.42, 1.6)
	add_child(far)
	far.configure(far_pid, ArchetypeDB.get_archetype(&"archer"))
	far.global_position = Vector3(-880.0, 4.0, -900.0)

	## The blast: two points to everyone in it, the one who lit it included, and a hard shove.
	var bomb := Bomb.new()
	add_child(bomb)
	bomb.launch(hero, Vector3(-899.0, 4.0, -900.0), Vector3.ZERO)
	var before := [hero.health, other.health, far.health]
	bomb.explode()
	_check("a bomb hurts everyone in reach for two points, its owner too",
			hero.health == before[0] - Bomb.DAMAGE and other.health == before[1] - Bomb.DAMAGE,
			"%d -> %d, %d -> %d" % [before[0], hero.health, before[1], other.health])
	_check("and throws them back", Vector2(other.velocity.x, other.velocity.z).length() > 5.0)
	_check("but nobody out of reach", far.health == before[2])

	## Flippers: afloat in still deep water, never in the river.
	hero._river = {"surface": 0.45, "bank": 0.45, "flow": Vector3.ZERO, "bridge": false, "still": true}
	hero.global_position.y = -0.4
	_check("without flippers, deep still water takes you", hero.is_swept())
	hero.add_item(ItemDB.FLIPPERS)
	_check("with them, you swim", not hero.is_swept() and hero.is_swimming())
	hero.global_position.y = -1.8
	_check("and below the surface you are diving", hero.is_diving())
	hero._river = {"surface": 5.1, "bank": 5.4, "flow": Vector3.RIGHT, "bridge": false}
	hero.global_position.y = 4.0
	_check("the river's current is too strong even with flippers", hero.is_swept())
	hero._river = {}

	## The town well is a shaft to jump down, with the way in at the bottom.
	var town_ctx := WorldGenerator.lone_context(BiomeLibrary.get_biome(&"town"))
	town_ctx["entrance"] = &"well"
	var town := Chunk.new()
	add_child(town)
	town.build(6, &"town", _rng(77), town_ctx)
	var well := town.entrance
	_check("the town has its well, open, over a shaft sunk through the ground",
			well != null and well.revealed and well.carved and well.get_node_or_null("Shaft") != null
			and well.get_node_or_null("Portal") != null)
	if well != null:
		var under := 0
		for corner in (town.get_node("Terrain") as MeshInstance3D).mesh.get_faces():
			if absf(corner.x - well.position.x) < 0.9 and absf(corner.z - well.position.z) < 0.9:
				under += 1
		var deep := Vector3.DOWN * DungeonEntrance.WELL_DEPTH
		_check("there is no ground under it", under == 0, str(under))
		_check("standing at it, or on its wall, goes nowhere",
				DungeonEntrance.walked_into(get_tree(), well.exit_position()) == null
				and DungeonEntrance.walked_into(get_tree(), well.global_position
					+ Vector3(1.9, 0, 0)) == null
				and DungeonEntrance.walked_into(get_tree(), well.global_position
					+ Vector3(1.2, DungeonEntrance.WELL_WALL, 0)) == null
				and DungeonEntrance.walked_into(get_tree(), well.global_position + Vector3.UP) == null)
		_check("dropping down it does, well before the bottom",
				DungeonEntrance.walked_into(get_tree(), well.global_position + deep * 0.5) == well
				and DungeonEntrance.walked_into(get_tree(), well.global_position + deep) == well
				and DungeonEntrance.walked_into(get_tree(), well.walk_position()) == well)
	town.free()

	## Secrets: a blast opens the cracked wall; a blow opens the tree.
	for id: StringName in [&"plains", &"fields"]:
		var biome := BiomeLibrary.get_biome(id)
		var ctx := WorldGenerator.lone_context(biome)
		ctx["entrance"] = id
		var chunk := Chunk.new()
		add_child(chunk)
		chunk.build(6, id, _rng(77), ctx)
		var entrance := chunk.entrance
		_check("the %s chunk has its hidden entrance" % id, entrance != null and not entrance.revealed)
		if entrance == null:
			chunk.free()
			continue
		_check("hidden, it cannot be gone through",
				DungeonEntrance.walked_into(get_tree(), entrance.walk_position()) == null)
		if id == &"plains":
			DungeonEntrance.struck(get_tree(), entrance.to_global(Vector3(0, 1, DungeonEntrance.WALL_FACE)), 1.0)
			_check("a blow does not open the cracked wall", not entrance.revealed)
			DungeonEntrance.blasted(get_tree(), entrance.to_global(Vector3(0, 0.5, DungeonEntrance.WALL_FACE + 1.5)), Bomb.RADIUS)
			_check("a bomb beside it does", entrance.revealed)
		else:
			DungeonEntrance.blasted(get_tree(), entrance.global_position + Vector3(30, 0, 0), Bomb.RADIUS)
			DungeonEntrance.struck(get_tree(), entrance.global_position + Vector3(9, 1, 0), 1.0)
			_check("a blow well away from the tree does nothing", not entrance.revealed)
			DungeonEntrance.struck(get_tree(), entrance.to_global(Vector3(0, 1, 2.2)), 1.2)
			_check("a sword's reach from the trunk opens the door in it", entrance.revealed)
		_check("and then walking into it goes through, and where you come back out does not",
				DungeonEntrance.walked_into(get_tree(), entrance.walk_position()) == entrance
				and DungeonEntrance.walked_into(get_tree(), entrance.exit_position()) == null)
		chunk.free()

	for body_pid in [pid, other_pid, far_pid]:
		PlayerRegistry.roster.erase(body_pid)
		PlayerRegistry.despawn(body_pid)
	for body in [hero, other, far]:
		if is_instance_valid(body):
			body.queue_free()


func _test_arms() -> void:
	print("\n--- better swords and shields")
	var pid := PlayerRegistry.make_pid(1, 1)
	PlayerRegistry.add_entry(pid, &"knight")
	var hero := PlayerCharacter.new()
	Combatant.setup_body(hero, 0.42, 1.6)
	add_child(hero)
	hero.configure(pid, ArchetypeDB.get_archetype(&"knight"))
	hero.global_position = Vector3(-500.0, 50.0, -500.0)

	var on_disk := true
	for entry: Dictionary in ItemDB.SWORDS + ItemDB.SHIELDS:
		on_disk = on_disk and ResourceLoader.exists(ItemDB.ASSET_ROOT + String(entry["model"]))
	_check("every sword and shield has its model", on_disk
			and ItemDB.SWORDS.size() == ItemDB.MAX_SWORD + 1
			and ItemDB.SHIELDS.size() == ItemDB.MAX_SHIELD + 1)
	_check("the upgrades are found in chests, in the caves and in the shop",
			ItemDB.CHEST_CYCLE.has(ItemDB.SWORD_UP) and ItemDB.CHEST_CYCLE.has(ItemDB.SHIELD_UP)
			and CaveRoom.CHEST_ITEMS.has(ItemDB.SWORD_UP) and CaveRoom.CHEST_ITEMS.has(ItemDB.SHIELD_UP)
			and ItemDB.price(ItemDB.SWORD_UP) > 0 and ItemDB.price(ItemDB.SHIELD_UP) > 0
			and ItemDB.ORDER.find(ItemDB.FLIPPERS) == 19)
	_check("a knight starts with the first of each, in hand",
			hero.weapon_level == 0 and hero.off_hand_level == 0
			and hero.visual.held_path("handslot.r").get_file() == "sword_1handed.gltf"
			and hero.visual.held_path("handslot.l").get_file() == "shield_round.gltf")
	var swing := hero.basic_attack()
	_check("and swings the plain sword", swing.id == &"sword_swing" and swing.damage == 1)

	_check("a sword upgrade is used up, not carried", hero.add_item(ItemDB.SWORD_UP)
			and hero.weapon_level == 1 and not hero.gear.has(ItemDB.SWORD_UP))
	_check("the greatsword is in the sword hand",
			hero.visual.held_path("handslot.r").get_file() == "sword_2handed.gltf"
			and hero.visual.attachment("handslot.r") != null
			and hero.visual.attachment("handslot.r").get_parent() is BoneAttachment3D
			and hero.visual.held_path("handslot.l").get_file() == "shield_round.gltf")
	var attachments := 0
	for child in hero.visual.skeleton.get_children():
		if child is BoneAttachment3D and not child.is_queued_for_deletion():
			attachments += 1
	_check("and the old one is gone from it", attachments == 2, str(attachments))
	var better := hero.basic_attack()
	_check("it hits harder and reaches further, with the same swing",
			better.damage == 2 and better.range > swing.range and better.animation == swing.animation
			and better.wind_up == swing.wind_up and better.id == &"sword_swing@1.0")
	_check("so does the spin", hero.charged_attack().damage == 2
			and hero.charged_attack().range > hero.archetype.charged_attack.range)
	_check("the host knows the better swing by name",
			AbilityDB.get_ability(&"sword_swing@1") == better
			and AbilityDB.get_ability(&"sword_swing@9") == null
			and AbilityDB.base_id(better.id) == &"sword_swing")
	_check("the hero can swing it", hero.use_ability(-1) and hero.cooldown_fraction(better) > 0.0)
	hero.add_item(ItemDB.SWORD_UP)
	_check("the second is the last", hero.weapon_level == 2 and hero.basic_attack().damage == 3
			and not hero.can_take(ItemDB.SWORD_UP) and not hero.add_item(ItemDB.SWORD_UP)
			and hero.visual.held_path("handslot.r").get_file() == "sword_2handed_color.gltf")

	## Shields: each covers more, and the last bites back.
	var side := hero.global_position + (hero.facing() + hero.facing().cross(Vector3.UP) * 2.5).normalized() * 3.0
	_check("the round shield does not cover that far round to the side", not hero.blocks_from(side))
	var files: Array[String] = []
	for level in range(1, ItemDB.MAX_SHIELD + 1):
		hero.add_item(ItemDB.SHIELD_UP)
		files.append(hero.visual.held_path("handslot.l").get_file())
	_check("three shield upgrades, each a different shield on the arm",
			hero.off_hand_level == ItemDB.MAX_SHIELD and not hero.can_take(ItemDB.SHIELD_UP)
			and files == (["shield_badge.gltf", "shield_square.gltf", "shield_spikes.gltf"] as Array[String]),
			str(files))
	_check("the better shield covers the side", hero.blocks_from(side)
			and not hero.blocks_from(hero.global_position - hero.facing() * 3.0))
	var names_ok: bool = ItemDB.sword(2)["name"] != ItemDB.sword(0)["name"] \
			and ItemDB.shield(3)["name"] != ItemDB.shield(2)["name"]
	_check("each has a name of its own", names_ok)

	## A spiked shield hurts what strikes it.
	var monster := Monster.new()
	Chunk._add_body_shape(monster, 0.45, 1.7)
	add_child(monster)
	monster.global_position = hero.global_position + hero.facing() * 2.0
	monster.configure(MonsterDB.get_monster(&"skeleton_warrior"))
	var monster_health := monster.health
	var health := hero.health
	hero.blocking = true
	hero.take_damage(1, monster.global_position, 4.0, 0.0)
	_check("a blow on the spiked shield costs nothing, and hurts whoever struck it",
			hero.health == health and monster.health == monster_health - 1,
			"%d -> %d" % [monster_health, monster.health])
	hero.set_off_hand_level(2)
	monster_health = monster.health
	hero.take_damage(1, monster.global_position, 4.0, 0.0)
	_check("the tower shield has no spikes", monster.health == monster_health)
	hero.blocking = false
	hero.set_off_hand_level(3)

	## Saved with the hero, and put back on a fresh one.
	var state := hero.save_state()
	_check("a saved hero keeps their sword and shield",
			state["sword_level"] == 2 and state["shield_level"] == 3)
	hero.set_weapon_level(0)
	hero.set_off_hand_level(0)
	hero.restore_state(state)
	_check("and gets them back in hand", hero.weapon_level == 2 and hero.off_hand_level == 3
			and hero.visual.held_path("handslot.r").get_file() == "sword_2handed_color.gltf"
			and hero.visual.held_path("handslot.l").get_file() == "shield_spikes.gltf")

	PlayerRegistry.roster.erase(pid)
	PlayerRegistry.despawn(pid)
	hero.queue_free()
	monster.queue_free()


func _arms_hero(seat: int, id: StringName) -> PlayerCharacter:
	var pid := PlayerRegistry.make_pid(1, seat)
	PlayerRegistry.add_entry(pid, id)
	var hero := PlayerCharacter.new()
	Combatant.setup_body(hero, 0.42, 1.6)
	add_child(hero)
	hero.configure(pid, ArchetypeDB.get_archetype(id))
	hero.global_position = Vector3(-500.0 - seat * 4.0, 50.0, -500.0)
	return hero


func _test_other_arms() -> void:
	print("\n--- the other heroes' weapons, and what goes in their other hand")
	var sound := true
	var why := ""
	for id: StringName in ArchetypeDB.ORDER:
		var archetype := ArchetypeDB.get_archetype(id)
		var arms: Dictionary = ItemDB.ARMS.get(id, {})
		if arms.is_empty() or arms["attacks"] != [archetype.basic_attack.id, archetype.charged_attack.id]:
			sound = false
			why = "%s: attacks" % id
			continue
		if archetype.weapon_paths != ItemDB.held(id, 0, 0):
			sound = false
			why = "%s: starts with %s" % [id, archetype.weapon_paths]
		for line: String in ["weapon", "off"]:
			for entry: Dictionary in arms[line]:
				var files: Array = [entry["model"]] + (entry.get("second", {}) as Dictionary).values() \
						+ (entry.get("drawn", {}) as Dictionary).values()
				for file: String in files:
					if file != "" and not ResourceLoader.exists(ItemDB.ASSET_ROOT + file):
						sound = false
						why = "%s: no %s" % [id, file]
				for clip: String in [entry.get("aim", ""), entry.get("release", ""),
						(entry.get("charged", {}) as Dictionary).get("animation", "")]:
					if clip != "" and not RigAnimations.has_clip(clip):
						sound = false
						why = "%s: no clip %s" % [id, clip]
		if ItemDB.max_weapon(id) < 1 or ItemDB.max_off_hand(id) < 1 \
				or ItemDB.max_weapon(id) > ItemDB.MAX_LEVEL or ItemDB.max_off_hand(id) > ItemDB.MAX_LEVEL:
			sound = false
			why = "%s: nothing to find" % id
		## Every attack a hero can come to make exists, by the name the host is sent, with a
		## clip to play; and each weapon is better than the last.
		for weapon in ItemDB.max_weapon(id) + 1:
			for off in ItemDB.max_off_hand(id) + 1:
				for base: AbilityData in [archetype.basic_attack, archetype.charged_attack]:
					var made := AbilityDB.for_arms(base, weapon, off)
					if made == null or not RigAnimations.has_clip(made.animation) \
							or AbilityDB.get_ability(made.id) != made \
							or AbilityDB.base_id(made.id) != base.id \
							or made.damage != base.damage + weapon:
						sound = false
						why = "%s: %s at %d.%d" % [id, base.id, weapon, off]
	_check("every hero has two lines of arms, with models, clips and attacks for each level",
			sound, why)
	_check("an attack is not made past the end of a hero's line",
			AbilityDB.get_ability(&"magic_bolt@2.0") == null
			and AbilityDB.get_ability(&"magic_ring@1.2") == null
			and AbilityDB.get_ability(&"skeleton_slash@1.0") == null)

	## Barbarian: a hand axe, then a great axe swung with both hands; then a shield to block with.
	var barbarian := _arms_hero(2, &"barbarian")
	var chop := barbarian.basic_attack()
	_check("the barbarian starts with a hand axe, chopped with one hand, and no shield",
			barbarian.visual.held_path("handslot.r").get_file() == "axe_1handed.gltf"
			and barbarian.visual.held_path("handslot.l") == ""
			and chop.animation == "melee/Melee_1H_Attack_Chop"
			and not barbarian.has_item(ItemDB.SHIELD))
	_check("a weapon upgrade is the great axe, swung with both",
			barbarian.can_take(ItemDB.SWORD_UP) and barbarian.add_item(ItemDB.SWORD_UP)
			and barbarian.visual.held_path("handslot.r").get_file() == "axe_2handed.gltf"
			and barbarian.basic_attack().animation == "melee/Melee_2H_Attack_Chop"
			and barbarian.basic_attack().damage == 2 and barbarian.basic_attack().range > chop.range
			and barbarian.basic_attack().wind_up == chop.wind_up
			and barbarian.charged_attack().damage == 2)
	_check("and it is the last", not barbarian.can_take(ItemDB.SWORD_UP)
			and not barbarian.add_item(ItemDB.SWORD_UP) and barbarian.weapon_level == 1)
	var ahead := barbarian.global_position + barbarian.facing() * 3.0
	barbarian.blocking = true
	_check("with no shield there is nothing to block with", not barbarian.blocks_from(ahead))
	barbarian.blocking = false
	_check("the other hand takes a mug, on the second button",
			barbarian.add_item(ItemDB.SHIELD_UP)
			and barbarian.visual.held_path("handslot.l").get_file() == "mug_full.gltf"
			and barbarian.has_item(ItemDB.MUG) and not barbarian.has_item(ItemDB.SHIELD)
			and barbarian.hotkeys[ItemDB.SLOT_SHIELD] == ItemDB.MUG
			and barbarian.item_ready(ItemDB.MUG)
			and not barbarian.can_take(ItemDB.SHIELD_UP))
	_check("sober, a blow is what the axe makes it and a hit is what it is",
			barbarian.damage_bonus() == 0 and not barbarian.is_buzzed())
	## Something to hit, with health to spare.
	var dummy := Monster.new()
	Chunk._add_body_shape(dummy, 0.45, 1.7)
	add_child(dummy)
	dummy.global_position = barbarian.global_position + barbarian.facing() * 1.5
	dummy.configure(MonsterDB.get_monster(&"skeleton_warrior"))
	dummy.max_health = 40
	dummy.health = 40
	CombatResolver.apply(barbarian.basic_attack(), barbarian, [dummy], barbarian.global_position)
	var sober_hit := 40 - dummy.health
	var walk := barbarian.archetype.move_speed
	_check("a drink drains the mug, and cannot be had again until it has refilled",
			barbarian.drink() and barbarian.is_buzzed() and not barbarian.item_ready(ItemDB.MUG)
			and barbarian.visual.held_path("handslot.l").get_file() == "mug_empty.gltf"
			and not barbarian.drink())
	dummy.health = 40
	CombatResolver.apply(barbarian.basic_attack(), barbarian, [dummy], barbarian.global_position)
	_check("with a drink inside, every blow is a point heavier",
			sober_hit == barbarian.basic_attack().damage
			and 40 - dummy.health == sober_hit + ItemDB.MUG_DAMAGE,
			"%d then %d" % [sober_hit, 40 - dummy.health])
	dummy.health = 40
	CombatResolver.apply(AbilityDB.get_ability(&"sword_swing"), dummy, [barbarian], dummy.global_position)
	var health := barbarian.health
	barbarian.health = barbarian.max_health
	_check("and so is every one taken", health == barbarian.max_health - 1 - ItemDB.MUG_HURT,
			"%d of %d" % [health, barbarian.max_health])
	_check("they are quicker on their feet for it", ItemDB.MUG_SPEED > 1.0 and walk > 0.0)
	barbarian._tick_mug(ItemDB.MUG_TIME + 0.1)
	_check("it wears off, with the mug still empty", not barbarian.is_buzzed()
			and barbarian.damage_bonus() == 0 and not barbarian.item_ready(ItemDB.MUG)
			and barbarian.visual.held_path("handslot.l").get_file() == "mug_empty.gltf")
	barbarian._tick_mug(ItemDB.MUG_REFILL)
	_check("and then the mug is full again", barbarian.item_ready(ItemDB.MUG)
			and barbarian.visual.held_path("handslot.l").get_file() == "mug_full.gltf")
	_check("the mug crosses the wire on the end of the list, moving nothing",
			ItemDB.ORDER.find(ItemDB.MUG) == 22
			and ItemDB.ORDER.find(ItemDB.SHIELD_UP) == 21)
	dummy.queue_free()
	if barbarian.visual != null:
		barbarian.visual.stop_action()
	var kept := barbarian.save_state()
	var again := _arms_hero(6, &"barbarian")
	again.restore_state(kept)
	_check("a saved barbarian comes back with both", again.weapon_level == 1
			and again.off_hand_level == 1 and again.has_item(ItemDB.MUG)
			and again.hotkeys[ItemDB.SLOT_SHIELD] == ItemDB.MUG
			and again.visual.held_path("handslot.r").get_file() == "axe_2handed.gltf"
			and again.visual.held_path("handslot.l").get_file() == "mug_full.gltf")

	## Thief: a second dagger; then a hand crossbow at the hip, drawn for the volley.
	var thief := _arms_hero(3, &"thief")
	var flurry := thief.charged_attack()
	thief.add_item(ItemDB.SWORD_UP)
	_check("the thief's upgrade is a second dagger, and both stab",
			thief.visual.held_path("handslot.r").get_file() == "dagger.gltf"
			and thief.visual.held_path("handslot.l").get_file() == "dagger.gltf"
			and thief.basic_attack().animation == "melee/Melee_Dualwield_Attack_Stab"
			and thief.basic_attack().damage == 2)
	thief.add_item(ItemDB.SHIELD_UP)
	_check("the hand crossbow is slung on the back, clear of both daggers",
			thief.visual.held_path("hips").get_file() == "crossbow_1handed.gltf"
			and thief.visual.attachment("hips").position.length() > 0.2
			and thief.visual.held_path("handslot.l").get_file() == "dagger.gltf"
			and thief.visual.held_path("handslot.r").get_file() == "dagger.gltf")
	var volley := thief.charged_attack()
	_check("with it the flurry is more bolts, flying further, shot rather than thrown",
			volley.projectile_count > flurry.projectile_count and volley.range > flurry.range + 5.0
			and volley.animation.begins_with("ranged/Ranged_1H") and volley.id == &"knife_flurry@1.1"
			and thief.basic_attack().id == &"dagger_stab@1.0")
	thief.charge_level = 1.0
	thief._update_drawn_arms()
	_check("it is drawn in place of the dagger while the charge is held",
			thief.visual.held_path("handslot.r").get_file() == "crossbow_1handed.gltf"
			and thief.visual.held_path("hips") == ""
			and thief.visual.held_path("handslot.l").get_file() == "dagger.gltf")
	thief.charge_level = 0.0
	thief._update_drawn_arms()
	_check("and put away after", thief.visual.held_path("handslot.r").get_file() == "dagger.gltf"
			and thief.visual.held_path("hips").get_file() == "crossbow_1handed.gltf")
	thief._show_slash(volley, thief.facing())
	thief._update_drawn_arms()
	_check("anyone watching sees it drawn as the volley goes off",
			thief.visual.held_path("handslot.r").get_file() == "crossbow_1handed.gltf")
	var holders := 0
	for child in thief.visual.skeleton.get_children():
		if child is BoneAttachment3D and not child.is_queued_for_deletion():
			holders += 1
	_check("with nothing left behind in a hand", holders == 2, str(holders))

	## Mage: a wand, then a staff; then a book that opens for the ring.
	var mage := _arms_hero(4, &"mage")
	var bolt := mage.basic_attack()
	var ring := mage.charged_attack()
	_check("the mage starts with a wand", mage.visual.held_path("handslot.r").get_file() == "wand.gltf"
			and bolt == mage.archetype.basic_attack)
	mage.add_item(ItemDB.SWORD_UP)
	_check("the upgrade is the staff: a harder bolt that flies further and faster",
			mage.visual.held_path("handslot.r").get_file() == "staff.gltf"
			and mage.basic_attack().damage == 2 and mage.basic_attack().range > bolt.range
			and mage.basic_attack().projectile_speed > bolt.projectile_speed)
	mage.add_item(ItemDB.SHIELD_UP)
	_check("the other hand takes a spellbook, shut",
			mage.visual.held_path("handslot.l").get_file() == "spellbook_closed.gltf")
	_check("and the ring it casts is wider", mage.charged_attack().radius > ring.radius + 1.0
			and mage.charged_attack().damage == 2)
	mage.charge_level = 0.5
	mage._update_drawn_arms()
	_check("the book is open while the ring is charged",
			mage.visual.held_path("handslot.l").get_file() == "spellbook_open.gltf"
			and mage.visual.held_path("handslot.r").get_file() == "staff.gltf")
	mage.charge_level = 0.0
	mage._update_drawn_arms()
	_check("and shut again after",
			mage.visual.held_path("handslot.l").get_file() == "spellbook_closed.gltf")

	## Archer: a crossbow in the other hand from the bow; then the quiver.
	var archer := _arms_hero(5, &"archer")
	var quiver := archer.visual.find_child("Ranger_Quiver", true, false) as Node3D
	var storm := archer.charged_attack()
	_check("the archer sets out with a bow and no quiver",
			archer.visual.held_path("handslot.l").get_file() == "bow_withString.gltf"
			and quiver != null and not quiver.visible)
	_check("the bow is carried pointing ahead, and turned upright to shoot",
			not archer.visual._bow_aimed
			and not archer.visual.attachment("handslot.l").basis.is_equal_approx(Basis(Vector3.UP, PI)))
	archer.visual.set_loop("ranged/Ranged_Bow_Aiming_Idle")
	_check("which the shooting clips do", archer.visual._bow_aimed
			and archer.visual.attachment("handslot.l").basis.is_equal_approx(Basis(Vector3.UP, PI)))
	archer.visual.set_loop(archer.archetype.idle_anim)
	## What flies is the kit's arrow from the bow, and its bolt from either crossbow.
	var flown: Array = []
	for shooter: Array in [[archer, archer.basic_attack()], [thief, thief.charged_attack()]]:
		var missile := Projectile.new()
		add_child(missile)
		missile.launch(shooter[0], shooter[1], Vector3(60, 0, 60), Vector3.FORWARD)
		var model := missile.get_node_or_null("Arrow") as Node3D
		flown.append(model.scene_file_path.get_file() if model != null else "")
		missile.queue_free()
	_check("an arrow in flight is the kit's arrow, and a crossbow's is its bolt",
			flown == ["arrow_bow.gltf", "arrow_crossbow.gltf"], str(flown))
	archer.add_item(ItemDB.SHIELD_UP)
	_check("the quiver is on their back once found, and the storm has more arrows",
			quiver != null and quiver.visible
			and archer.charged_attack().projectile_count == storm.projectile_count + 6
			and archer.charged_attack().projectile_interval == storm.projectile_interval)
	archer.add_item(ItemDB.SWORD_UP)
	var shot := archer.basic_attack()
	_check("the crossbow is shouldered in the right hand, and the bow is gone from the left",
			archer.visual.held_path("handslot.r").get_file() == "crossbow_2handed.gltf"
			and archer.visual.held_path("handslot.l") == "")
	var loosed := Projectile.new()
	add_child(loosed)
	loosed.launch(archer, shot, Vector3(60, 0, 60), Vector3.FORWARD)
	_check("and what it looses is a bolt", loosed.get_node_or_null("Arrow") != null
			and (loosed.get_node("Arrow") as Node3D).scene_file_path.get_file() == "arrow_crossbow.gltf")
	loosed.queue_free()
	_check("it is shot, not drawn: a harder, faster bolt",
			shot.animation == "ranged/Ranged_2H_Shoot" and shot.damage == 2
			and shot.projectile_speed > archer.archetype.basic_attack.projectile_speed
			and archer.weapon()["aim"] == "ranged/Ranged_2H_Aiming")
	_check("the shop's and the chests' upgrades are for everyone now",
			ItemDB.display_name(ItemDB.SWORD_UP) == "Weapon Upgrade"
			and ItemDB.display_name(ItemDB.SHIELD_UP) == "Off-hand Upgrade")

	## The bomb is the kit's model, with the spark Bomb flickers.
	var bomb := ItemDB.bomb_model(Bomb.RADIUS_BODY)
	var shell := bomb.get_node_or_null("Shell") as Node3D
	_check("the bomb is the adventurers kit's, sized to the bomb's body, with a spark on its fuse",
			shell != null and not shell.find_children("*", "MeshInstance3D", true, false).is_empty()
			and is_equal_approx(shell.scale.x, Bomb.RADIUS_BODY / ItemDB.BOMB_MODEL_RADIUS)
			and bomb.get_node_or_null("Spark") != null
			and ResourceLoader.exists(ItemDB.ASSET_ROOT + ItemDB.BOMB_MODEL))
	var pickup := ItemDB.build_model(ItemDB.BOMB)
	_check("and the same one lies in a chest", pickup.find_child("Shell", true, false) != null)
	pickup.free()
	bomb.free()

	for gone: PlayerCharacter in [barbarian, again, thief, mage, archer]:
		PlayerRegistry.roster.erase(gone.pid)
		PlayerRegistry.despawn(gone.pid)
		gone.queue_free()


func _test_caves() -> void:
	print("\n--- doors in the cliffs")
	## Doors: against a real cliff, on ground that can be walked to, never more than a chunk's share.
	var doors := 0
	var hidden := 0
	var carved := 0
	var sound := true
	var why := ""
	var kinds := {}
	var kept: Chunk = null
	for world_seed in [3, 17, 42]:
		var plan := WorldGenerator.plan(world_seed)
		for cell in (plan["biomes"] as Array).size():
			var chunk := Chunk.new()
			add_child(chunk)
			chunk.build(cell, plan["biomes"][cell], _rng(world_seed * 100 + cell),
					WorldGenerator.context(plan["tiers"], cell, plan["river"], plan["entrances"],
							plan["shape_seed"]))
			sound = sound and chunk.caves.size() <= DungeonEntrance.CAVES_PER_CHUNK
			for door in chunk.caves:
				doors += 1
				hidden += 1 if door.secret else 0
				carved += 1 if door.carved else 0
				kinds[door.cave_kind] = true
				var terrain := chunk.terrain
				## Just outside the door is the low ground; just inside, the cliff.
				var out := door.position + door.basis.z * 1.0
				var into := door.position - door.basis.z * 1.0
				var low := Vector2i(floori(out.x / ChunkMesher.TILE_SIZE), floori(out.z / ChunkMesher.TILE_SIZE))
				var high := Vector2i(floori(into.x / ChunkMesher.TILE_SIZE), floori(into.z / ChunkMesher.TILE_SIZE))
				var fits := terrain.reach[low.y * terrain.size + low.x] != 0 \
						and terrain.level(high.x, high.y) - terrain.level(low.x, low.y) >= DungeonEntrance.CAVE_CLIFF_STEPS \
						and absf(door.position.y - ChunkMesher.height_to_world(terrain.level(low.x, low.y))) < 0.01 \
						and chunk.is_level_ground(door.position + door.exit_local.rotated(Vector3.UP, door.rotation.y),
								door.position.y)
				## A plain door is open from the start; a cracked one is not, and is a secret.
				fits = fits and door.revealed != door.secret and door.kind == DungeonEntrance.Kind.CAVE \
						and CaveRoom.is_cave(door.dungeon_id) \
						and (door.secret or not door.cave_kind in [CaveRoom.Kind.HEART, CaveRoom.Kind.SHOP])
				if not fits:
					sound = false
					why += " seed %d chunk %d;" % [world_seed, cell]
			if kept == null and not chunk.caves.is_empty() and chunk.caves[0].secret:
				kept = chunk
			else:
				chunk.queue_free()
	_check("there are doors in the cliffs of every map, some of them hidden (3 seeds)",
			doors >= 18 and hidden >= 4 and hidden < doors, "%d doors, %d hidden" % [doors, hidden])
	_check("each is at the foot of a real cliff, on ground you can walk to", sound, why)
	_check("and every one is cut into its cliff", carved == doors, "%d of %d" % [carved, doors])
	_check("and between them they lead to every kind of room", kinds.size() == CaveRoom.Kind.size(),
			str(kinds.keys()))

	## A cracked door gives way to a bomb, and to nothing else.
	var door := kept.caves[0]
	var inside := door.global_position - door.global_basis.z * 1.0 + Vector3.UP * 0.1
	var outside := door.global_position + door.global_basis.z * 1.0 + Vector3.UP * 0.1
	_check("a cracked door is stopped up with cracked rock, and there is no walking into it",
			door.carved and door._cover_parts.size() == 2
			and DungeonEntrance.walked_into(get_tree(), door.walk_position()) == null
			and DungeonEntrance.mouth_at(get_tree(), inside) == null)
	DungeonEntrance.struck(get_tree(), door.global_position + Vector3.UP, 1.0)
	_check("a sword does nothing to it", not door.revealed)
	DungeonEntrance.blasted(get_tree(), door.global_position + door.global_basis.z * 12.0, Bomb.RADIUS)
	_check("nor a bomb too far off", not door.revealed)
	DungeonEntrance.blasted(get_tree(), door.global_position + door.global_basis.z * 1.5, Bomb.RADIUS)
	_check("a bomb against it opens the door", door.revealed and door._cover_parts.is_empty()
			and DungeonEntrance.walked_into(get_tree(), door.walk_position()) == door)
	_check("and then walking into it is going through it: no button, and not from outside",
			DungeonEntrance.mouth_at(get_tree(), inside) == door
			and DungeonEntrance.mouth_at(get_tree(), outside) == null
			and DungeonEntrance.mouth_at(get_tree(), inside + door.global_basis.x * 1.5) == null
			and DungeonEntrance.walked_into(get_tree(), door.exit_position()) == null
			and door.find_children("*", "Label3D", true, false).is_empty())
	## The cliff itself has the doorway cut out of it: no rock across the middle of the arch,
	## rock above it and beside it.
	var faces := (kept.get_node("Terrain") as MeshInstance3D).mesh.get_faces()
	var rock_at := func(across: float, up: float) -> int:
		var point := door.position + door.basis.x * across + Vector3.UP * up
		var count := 0
		for index in range(0, faces.size(), 3):
			var a := faces[index]
			if absf((a - point).dot(door.basis.z)) > 0.01 or a.distance_squared_to(point) > 16.0:
				continue
			var b := faces[index + 1]
			var c := faces[index + 2]
			var normal := (b - a).cross(c - a)
			if absf(normal.normalized().dot(door.basis.z)) < 0.99:
				continue
			if Geometry3D.ray_intersects_triangle(point + door.basis.z, -door.basis.z, a, b, c) != null \
					or Geometry3D.ray_intersects_triangle(point + door.basis.z, -door.basis.z, a, c, b) != null:
				count += 1
		return count
	var top := DungeonEntrance.CAVE_STRAIGHT + DungeonEntrance.CAVE_HALF_WIDTH
	_check("the doorway is cut out of the cliff's own face",
			rock_at.call(0.0, 0.8) == 0 and rock_at.call(0.0, top - 0.1) == 0
			and rock_at.call(DungeonEntrance.CAVE_HALF_WIDTH - 0.1, 0.4) == 0
			and rock_at.call(0.0, top + 0.15) == 1
			and rock_at.call(DungeonEntrance.CAVE_HALF_WIDTH + 0.1, 0.4) == 1
			and rock_at.call(DungeonEntrance.CAVE_HALF_WIDTH - 0.05, top - 0.1) == 1,
			"%d %d %d / %d %d %d" % [rock_at.call(0.0, 0.8), rock_at.call(0.0, top - 0.1),
				rock_at.call(DungeonEntrance.CAVE_HALF_WIDTH - 0.1, 0.4), rock_at.call(0.0, top + 0.15),
				rock_at.call(DungeonEntrance.CAVE_HALF_WIDTH + 0.1, 0.4),
				rock_at.call(DungeonEntrance.CAVE_HALF_WIDTH - 0.05, top - 0.1)])
	## Cliff tops are rounded over, and not ruled: a bullnose along the edge, to look at only.
	var edge := [[Vector2(2, 5), Vector2(10, 5), 3.0, Vector2(0, -1), [Color.GREEN, Color.GRAY]]]
	var nose_paths := ChunkMesher.ledge_paths(edge, false)
	var nose := ChunkMesher.build_bullnose(nose_paths, Vector2(100, 200), 128.0)
	var crests := {}
	var proud := 0.0
	var back := 0.0
	var low := 0.0
	for corner in nose.get_faces():
		proud = maxf(proud, corner.z - 5.0)
		back = maxf(back, 5.0 - corner.z)
		low = minf(low, corner.y - 3.0)
		if absf(corner.z - (5.0 - ChunkMesher.NOSE_CREST)) < 0.001 and corner.x > 3.5 and corner.x < 8.5:
			crests[snappedf(corner.y - 3.0, 0.001)] = true
	var heights: Array = crests.keys()
	_check("a cliff's edge is a bullnose: it swells from the ground, rolls over the edge and tucks back into the face",
			nose_paths.size() == 1 and (nose_paths[0][0] as PackedVector2Array).size() == 17
			and proud > 0.08 and proud < 0.3 and back > 0.35 and back < 0.65 and low < -0.15 and low > -0.6,
			"%.2f out, %.2f back, %.2f down" % [proud, back, low])
	_check("and its height wanders along the edge, a little", heights.size() >= 4
			and heights.min() > 0.0 and heights.max() < 0.16 and heights.max() - heights.min() > 0.02,
			str(heights))
	var lips := kept.get_node_or_null("Bullnose") as MeshInstance3D
	_check("a chunk with cliffs has them, drawn and nothing more",
			lips != null and lips.mesh != null and lips.mesh.get_faces().size() > 300
			and lips.get_child_count() == 0
			and ChunkMesher.edge_segments([[Vector2(0, 0), Vector2(1, 0), 3.0, 3.0, 2.6, 2.6,
				Vector3.BACK, Color.GRAY, Color.GREEN]]).is_empty())
	_check("with a way in behind it that runs back into the dark",
			door.get_node_or_null("Inside") != null
			and (door.get_node("Inside") as MeshInstance3D).mesh.get_aabb().size.z
				> DungeonEntrance.CAVE_DEPTH - 0.01)
	_check("and a saved world remembers it",
			DungeonEntrance.revealed_names(get_tree()).has(String(door.name)))
	var image := DungeonEntrance.crack_texture().get_image()
	var dark := 0
	for y in image.get_height():
		for x in image.get_width():
			if image.get_pixel(x, y).r < 0.5:
				dark += 1
	_check("the cracked rock has cracks drawn on it, but is mostly rock",
			dark > 150 and dark < image.get_width() * image.get_height() / 6, str(dark))
	var low_point := Vector3.INF
	var high_point := -Vector3.INF
	for corner in DungeonEntrance.arch_face(1.0, 0.5).get_faces():
		low_point = low_point.min(corner)
		high_point = high_point.max(corner)
	_check("a door is an arch: straight sides under a half-circle, standing on its flat end",
			low_point.is_equal_approx(Vector3(-1, 0, 0)) and high_point.is_equal_approx(Vector3(1, 1.5, 0)),
			"%s to %s" % [low_point, high_point])

	## The rooms behind them.
	var rooms := Node3D.new()
	add_child(rooms)
	var built := {}
	for kind in CaveRoom.Kind.size():
		var id := CaveRoom.cave_id(90 + kind, 0)
		var room := CaveRoom.make(id, kind as CaveRoom.Kind, 3, 0)
		rooms.add_child(room)
		room.build(kind)
		built[kind] = room
	var all_sound := true
	for kind: int in built:
		var room: Dungeon = built[kind]
		var entry := room.entry_position()
		all_sound = all_sound and room.cave and room.bounds.has_point(entry) \
				and room.exit_door() != null \
				and room.exit_door().door_position().distance_to(entry) < 3.4 \
				and Dungeon.near_exit(get_tree(), entry) == null \
				and Dungeon.near_exit(get_tree(), room.exit_door().door_position()) == room \
				and Dungeon.containing(get_tree(), entry) == room \
				and Dungeon.by_id(get_tree(), room.dungeon_id) == room
		for other: int in built:
			if other != kind:
				all_sound = all_sound and not (built[other] as Dungeon).bounds.intersects(room.bounds)
	_check("each room is a dungeon of its own: a way in, a way out beside it, apart from the rest",
			all_sound)
	var treasure: Dungeon = built[CaveRoom.Kind.CHEST]
	_check("a treasure cave has a chest with gear in it, unlocked",
			treasure.big_chest != null and not treasure.big_chest.locked
			and ItemDB.exists(treasure.big_chest.item_id) and treasure.monsters.is_empty())
	var hearts: Dungeon = built[CaveRoom.Kind.HEART]
	_check("a heart cave's chest holds a heart container",
			hearts.big_chest != null and hearts.big_chest.item_id == ItemDB.HEART)
	var den: Dungeon = built[CaveRoom.Kind.MONSTERS]
	_check("a den has skeletons, and a chest locked until the first of them falls",
			den.monsters.size() >= 3 and den.boss != null and den.big_chest != null
			and den.big_chest.locked and den.big_chest.item_id == &"")
	var nearest := INF
	for monster in den.monsters:
		nearest = minf(nearest, monster.global_position.distance_to(den.entry_position()))
	_check("they wait at the far end, not on the doorstep", nearest > 6.0, "%.1f" % nearest)
	var stall: Shop = null
	for node in get_tree().get_nodes_in_group("shops"):
		if (built[CaveRoom.Kind.SHOP] as Dungeon).is_ancestor_of(node):
			stall = node
	_check("a secret shop has a shopkeeper to trade with", stall != null
			and stall.kind == Shop.Kind.STORE
			and Shop.in_reach(get_tree(), stall.talk_position()) == stall)
	var item_set := {}
	for cell in 16:
		if CaveRoom.kind_for(cell, 0) == CaveRoom.Kind.CHEST:
			item_set[CaveRoom.chest_item(cell, 0)] = true
	_check("the treasure caves of a map hold better swords and shields between them",
			item_set.has(ItemDB.SWORD_UP) and item_set.has(ItemDB.SHIELD_UP), str(item_set.keys()))

	## The fairy pond heals whoever stands in it.
	var pond: FairyPond = null
	for node in get_tree().get_nodes_in_group("fairy_ponds"):
		pond = node
	var pid := PlayerRegistry.make_pid(1, 3)
	PlayerRegistry.add_entry(pid, &"knight")
	var hero := PlayerCharacter.new()
	Combatant.setup_body(hero, 0.42, 1.6)
	add_child(hero)
	hero.configure(pid, ArchetypeDB.get_archetype(&"knight"))
	_check("a fairy pond has fairies over it", pond != null and pond._fairies.size() == FairyPond.FAIRIES)
	if pond != null:
		hero.global_position = pond.global_position + Vector3(8.0, 0.3, 0.0)
		hero.take_damage(3, hero.global_position + Vector3.FORWARD, 0.0, 0.0)
		var hurt := hero.health
		pond._heal_wait = 0.0
		pond._physics_process(0.1)
		_check("standing beside the pond heals nothing", hurt < hero.max_health and hero.health == hurt)
		hero.global_position = pond.global_position + Vector3(1.0, 0.3, 0.5)
		_check("the pond knows who is in it", pond.heals(hero))
		pond._heal_wait = 0.0
		pond._physics_process(0.1)
		_check("wading in heals to full", hero.health == hero.max_health,
				"%d of %d" % [hero.health, hero.max_health])
		_check("and someone unhurt is left alone", not pond.heals(hero))
	PlayerRegistry.roster.erase(pid)
	PlayerRegistry.despawn(pid)
	hero.queue_free()
	rooms.queue_free()
	kept.queue_free()


## The seasons' weather: the fall's wind and its whirlwinds, and spring's rain and winter's snow.
func _test_weather() -> void:
	## Spring's overcast: a dimmer sun with faint shadows, a grey sky, thicker haze.
	var day_night := DayNight.new()
	add_child(day_night)
	var sky := DayNight.make_sky()
	day_night.setup(Environment.new(), sky)
	day_night.time = 0.25
	day_night._apply(true)
	var clear_sun := day_night.sun.light_energy
	_check("the sky knows where the sun is, and has its clouds and stars",
			(sky.get_shader_parameter("sun_direction") as Vector3).is_equal_approx(DayNight.sun_direction(0.25))
			and sky.get_shader_parameter("cloud_tex_01") is Texture2D
			and sky.get_shader_parameter("night_noise_01") is Texture2D)
	day_night.set_overcast(1.0)
	_check("under cloud the sun dims, its shadows fade and the sky goes grey",
			day_night.sun.light_energy < clear_sun * 0.6 and day_night.sun.shadow_opacity < 0.5
			and is_equal_approx(float(sky.get_shader_parameter("overcast")), 1.0)
			and day_night.environment.fog_density > DayNight.CLEAR_FOG * 1.5
			and day_night.sun.sky_mode == DirectionalLight3D.SKY_MODE_LIGHT_ONLY,
			"sun %.2f -> %.2f" % [clear_sun, day_night.sun.light_energy])
	day_night.set_overcast(0.0)
	_check("and clears again", is_equal_approx(day_night.sun.light_energy, clear_sun) and is_equal_approx(day_night.environment.fog_density, DayNight.CLEAR_FOG))
	day_night.queue_free()
	var wind := Wind.new()
	add_child(wind)
	wind.gusts.clear()
	wind.vortices.clear()
	_check("the breeze blows everywhere, gently, and lifts nothing",
			wind.velocity_at(Vector3(40, 0, 40)).length() > 0.3
			and wind.velocity_at(Vector3(40, 0, 40)).length() < 1.5
			and is_zero_approx(wind.velocity_at(Vector3(40, 0, 40)).y))
	## Two gusts crossing at right angles, on top of each other.
	for direction: Vector3 in [Vector3(1, 0, 0), Vector3(0, 0, 1)]:
		wind.gusts.append({"at": Vector3(10, 0, 10), "direction": direction, "speed": 8.0,
			"drift": Vector3.ZERO, "radius": 6.0, "age": 2.0, "life": 10.0})
	var gusting := wind.velocity_at(Vector3(10, 0, 10))
	_check("inside a gust it blows hard, its own way",
			gusting.length() > 8.0 and gusting.x > 4.0 and gusting.z > 4.0)
	wind.step(0.3, [Vector3(10, 0, 10)] as Array[Vector3])
	_check("where two gusts cross at a wide angle, the air starts turning", wind.vortices.size() == 1)
	if not wind.vortices.is_empty():
		var vortex := wind.vortices[0]
		vortex["age"] = float(vortex["life"]) * 0.5
		vortex["drift"] = Vector3.ZERO
		wind.gusts.clear()
		var middle: Vector3 = vortex["at"]
		var reach: float = vortex["radius"]
		var spin: float = vortex["spin"]
		var turning := true
		for angle in 8:
			var out := Vector3(cos(angle * TAU / 8.0), 0.0, sin(angle * TAU / 8.0))
			var blowing := wind.velocity_at(middle + out * reach * 0.8) - wind.breeze() * Wind.BREEZE
			var around := Vector3(-out.z, 0.0, out.x) * spin
			turning = turning and blowing.dot(around) > 3.0
		_check("a whirlwind turns the same way all round, and lifts in its middle", turning
				and wind.velocity_at(middle + Vector3(0.3, 0, 0)).y > LeafField.GRAVITY / LeafField.WIND_LIFT
				and wind.velocity_at(middle + Vector3(0.3, Wind.VORTEX_TOP + 1.0, 0), middle.y).y < 0.01)
		_check("and the places it and the gusts pick leaves up are known",
				wind.lifting().size() == 1 and float(wind.lifting()[0][2]) > 0.1)
	wind.free()

	## Rain and snow over a real chunk.
	var chunk := Chunk.new()
	add_child(chunk)
	chunk.build(0, &"plains", _rng(44))
	var centre := chunk.global_position + Vector3(64, 0, 64)
	centre.y = chunk.global_position.y + chunk.ground_y(Vector3(64, 0, 64))
	for kind: int in [Weather.Kind.RAIN, Weather.Kind.SNOW]:
		var weather := Weather.new()
		weather.kind = kind as Weather.Kind
		weather.cycling = false
		add_child(weather)
		var column := weather._make_column(centre)
		var drops: PackedVector3Array = column["drops"]
		var floors: PackedFloat32Array = column["floors"]
		var grounded := true
		for index in 20:
			grounded = grounded and absf(floors[index] - weather.ground_at(drops[index])) < 0.01 \
					and floors[index] > Weather.NOWHERE
		var name := "rain" if kind == Weather.Kind.RAIN else "snow"
		_check("%s falls round the player, each knowing the ground it will land on" % name,
				drops.size() == weather.count() and grounded)
		for step in 60:
			weather._time += 0.1
			weather.step(column, centre, 0.1)
		var landed: int = column["landed"]
		## Each landing takes the next ring (or lying flake) in turn. (What it is drawn with is
		## not kept by a headless run's renderer, so the count is all there is to look at.)
		var shown: int = column["next"]
		if landed >= (column["landing"] as MultiMeshInstance3D).multimesh.instance_count:
			shown = (column["landing"] as MultiMeshInstance3D).multimesh.instance_count
		var expected := (weather.count() / 6) if kind == Weather.Kind.RAIN else 40
		_check("and lands: %s" % ("a ring and a splash where each drop comes down" if kind == Weather.Kind.RAIN
				else "flakes left lying where they come down, for a while"),
				landed > expected and shown > 20, "%d landed, %d showing" % [landed, shown])
		var inside := true
		for at in (column["drops"] as PackedVector3Array):
			inside = inside and absf(at.x - centre.x) < 40.0 and absf(at.z - centre.z) < 40.0
		weather.step(column, centre + Vector3(30, 0, 0), 0.1)
		var followed := 0
		for at in (column["drops"] as PackedVector3Array):
			if absf(at.x - (centre.x + 30.0)) < 40.0:
				followed += 1
		_check("%s keeps to the player, and follows them" % name, inside
				and followed == (column["drops"] as PackedVector3Array).size())
		weather.free()
	_test_snow_wind(chunk, centre)
	chunk.free()


## Winter's snow in its wind: blown along by the breeze, driven by a gust, and thinning out and
## coming back as its intensity swings.
func _test_snow_wind(chunk: Chunk, centre: Vector3) -> void:
	var lightest := 1.0
	var heaviest := 0.0
	for step in 300:
		var now := Weather.intensity_at(step / 300.0)
		lightest = minf(lightest, now)
		heaviest = maxf(heaviest, now)
	_check("the snow swings from a few flakes to a heavy fall and back",
			is_equal_approx(lightest, Weather.SNOW_LEAST) and heaviest > 0.95
			and Weather.intensity_at(0.0) < 0.3 and Weather.intensity_at(0.5) > 0.85,
			"%.2f to %.2f" % [lightest, heaviest])
	var wind := Wind.new()
	add_child(wind)
	wind.heading = 0.0
	## Looked up many at a time, the wind is the same as looked up one by one.
	wind.gusts.append({"at": centre + Vector3(3, 0, 0), "direction": Vector3(0.6, 0, 0.8), "speed": 7.0,
		"drift": Vector3.ZERO, "radius": 6.0, "age": 3.0, "life": 8.0})
	wind.spawn_vortex(centre + Vector3(-2, 0, 1), -1.0, Vector3.ZERO)
	wind.vortices[0]["age"] = 2.0
	wind.force = 1.4
	var points := PackedVector3Array()
	var grounds := PackedFloat32Array()
	for index in 60:
		points.append(centre + Vector3(randf_range(-9, 9), randf_range(0, 7), randf_range(-9, 9)))
		grounds.append(centre.y)
	var sampled := PackedVector3Array()
	sampled.resize(points.size())
	wind.sample(points, grounds, sampled, centre, 20.0, 0, 1)
	var same := true
	for index in points.size():
		same = same and sampled[index].is_equal_approx(wind.velocity_at(points[index], grounds[index]))
	_check("the wind looked up for a crowd of flakes at once is the wind at each", same)
	wind.gusts.clear()
	wind.vortices.clear()
	wind.force = 1.0
	var weather := Weather.new()
	weather.kind = Weather.Kind.SNOW
	weather.wind = wind
	weather.cycling = false
	add_child(weather)
	var column := weather._make_column(centre)
	var before := (column["drops"] as PackedVector3Array).duplicate()
	## A gust along +x over the whole column.
	wind.gusts.append({"at": centre, "direction": Vector3(1, 0, 0), "speed": 8.0,
		"drift": Vector3.ZERO, "radius": 60.0, "age": 50.0, "life": 100.0})
	for step in 10:
		weather._time += 0.1
		weather.step(column, centre, 0.1)
	var drops: PackedVector3Array = column["drops"]
	var pushed := 0.0
	var counted := 0
	for index in drops.size():
		## Those still on their first fall (not started again at the top).
		if drops[index].y < before[index].y:
			pushed += drops[index].x - before[index].x
			counted += 1
	pushed /= maxf(counted, 1)
	_check("a gust drives the falling snow along with it, taking it up a little at a time",
			pushed > 1.5 and pushed < 8.0, "%.2f m along in a second" % pushed)
	wind.gusts.clear()
	weather.intensity = Weather.SNOW_LEAST
	for step in 200:
		weather._time += 0.1
		weather.step(column, centre, 0.1)
	var light := weather.falling_count(column)
	var many := (column["drops"] as PackedVector3Array).size()
	_check("as the snow thins, flakes over its intensity rest once they are down",
			light <= int(ceil(many * Weather.SNOW_LEAST)) + 2, "%d of %d falling" % [light, many])
	weather.intensity = 1.0
	weather._time += 0.1
	weather.step(column, centre, 0.1)
	_check("and as it thickens they start again at the top",
			weather.falling_count(column) == many)
	weather.free()
	wind.free()


## Rubber ducks: put on the river upstream of a player, flowing their way, they float down it
## without running aground, and go once they have been out of the water a while.
func _test_ducks() -> void:
	print("\n--- rubber ducks")
	var plan := WorldGenerator.plan(4242)
	var river: Dictionary = plan["river"]
	var cell: int = river["cells"][2]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(4242) ^ (cell * 2654435761)
	var world := GameWorld.new()
	add_child(world)
	var chunk := Chunk.new()
	world.add_child(chunk)
	world.chunks.append(chunk)
	chunk.build(cell, plan["biomes"][cell], rng, WorldGenerator.context(plan["tiers"], cell, river))
	var ducks := RiverDucks.new()
	world.add_child(ducks)
	## A player standing on the river, at a tile half way down its course through this chunk.
	var terrain := chunk.terrain
	var wet: Array[Vector2i] = []
	for z in terrain.size:
		for x in terrain.size:
			if terrain.is_water(x, z) and terrain.flow[z * terrain.size + x].length_squared() > 0.0001:
				wet.append(Vector2i(x, z))
	var middle := wet[wet.size() / 2]
	var watcher := chunk.global_position + Vector3((middle.x + 0.5) * 2.0, 0.0, (middle.y + 0.5) * 2.0)
	var spot := ducks.find_spot([watcher] as Array[Vector3])
	var flow_there: Vector3 = Chunk.water_under(get_tree(), spot).get("flow", Vector3.ZERO)
	var gap := Vector2(watcher.x - spot.x, watcher.z - spot.z)
	_check("a duck is put on the river upstream of a player, flowing their way",
			spot != Vector3.INF and gap.length() >= RiverDucks.UPSTREAM.x
			and gap.length() <= RiverDucks.UPSTREAM.y + 0.01
			and Vector2(flow_there.x, flow_there.z).dot(gap) > 0.0,
			"at %s, %.1f m from them" % [spot, gap.length()])
	var duck := Duck.new()
	ducks.add_child(duck)
	duck.launch(spot)
	var start := duck.global_position
	var afloat := true
	var along := 0.0
	for step in 100:
		var flow: Vector3 = Chunk.water_under(get_tree(), duck.global_position).get("flow", Vector3.ZERO)
		var before := duck.global_position
		duck.float_on(0.1)
		along += (duck.global_position - before).dot(flow.normalized()) if flow != Vector3.ZERO else 0.0
		afloat = afloat and not Chunk.water_under(get_tree(), duck.global_position).is_empty()
	var water: Dictionary = Chunk.water_under(get_tree(), duck.global_position)
	_check("and floats down it with the current, on the water and never up a bank",
			afloat and along > 8.0 and absf(duck.global_position.y - float(water.get("surface", -99.0))) < 0.3,
			"%.1f m downstream in 10 s, %.1f m from where it started" % [along,
				start.distance_to(duck.global_position)])
	duck.global_position = chunk.global_position + Vector3(-50, 0, -50)
	duck.float_on(Duck.ASHORE + 0.1)
	_check("a duck out of the water does not stay long", duck._ashore > Duck.ASHORE)
	world.free()


## KayKit's scenery: the graveyard and its cemetery, the rocks, bushes and stacks of goods put
## down after everything else, and the hoards in the caves.
func _test_decor() -> void:
	print("\n--- graveyard and decor")
	## Every model named anywhere is really there: a wrong name is a prop that silently is not.
	var models: Array[String] = []
	for set_of: Array in [DecorField.BOULDERS, DecorField.OUTCROPS, DecorField.SPIRES,
			DecorField.LIFTABLE, DecorField.PEBBLES, DecorField.BUSHES, DecorField.TUFTS]:
		for color in [1, 5, 7]:
			models.append_array(KayKit.paths(KayKit.forest.bind(color), set_of))
	models.append_array(KayKit.paths(KayKit.halloween, DecorField.BONES))
	for kind: StringName in DecorField.CAMPS:
		for thing: Array in DecorField.CAMPS[kind]:
			var model: String = thing[0]
			models.append(KayKit.halloween(model.trim_prefix("h:")) if model.begins_with("h:")
					else KayKit.resource(model))
	for entry: Array in Graveyard.HEADSTONES:
		models.append(KayKit.halloween(entry[0]))
	models.append_array(KayKit.paths(KayKit.halloween, Graveyard.OFFERINGS + Graveyard.PATHS + [
			"fence", "fence_broken", "fence_pillar", "fence_pillar_broken", "arch", "post_lantern",
			"crypt", "lantern_standing", "coffin", "plaque_candles", "tree_dead_large",
			"tree_dead_medium", "post_skull", "bench", "bone_C", "ribcage", "scarecrow",
			"pumpkin_orange", "pumpkin_orange_small", "pumpkin_yellow", "pumpkin_yellow_small",
			"pumpkin_orange_jackolantern", "pumpkin_yellow_jackolantern"]))
	for thing: Array in CaveRoom.HOARD:
		models.append(KayKit.resource(thing[0]))
	for prop: Dictionary in BiomeLibrary.get_biome(&"graveyard").props:
		models.append(prop["path"])
	var absent := ""
	for path in models:
		if not ResourceLoader.exists(path) or KayKit.mesh_of(path) == null:
			absent += " " + path.get_file()
	_check("every KayKit model the scenery names is there (%d)" % models.size(), absent == "", absent)

	## One graveyard on every map, on the ground, and the lake still gets its two chunks.
	var wrong := ""
	var lakes := 0
	for world_seed in 60:
		var plan := WorldGenerator.plan(world_seed * 37 + 5)
		var cells: Array = plan["biomes"]
		var cell := cells.find(&"graveyard")
		if cells.count(&"graveyard") != 1 or plan["tiers"][cell] != WorldGenerator.Tier.GROUND:
			wrong += " seed %d has %d;" % [world_seed * 37 + 5, cells.count(&"graveyard")]
		lakes += cells.count(&"lake")
	_check("every map has one graveyard, on the ground (60 seeds)", wrong == "", wrong)
	_check("and the lake is still two chunks on most of them", lakes >= 60 * 2 * 0.8,
			"%d lake chunks in 60 maps" % lakes)

	## The cemetery is built in it, with graves, and nothing of it is on a path or a slope.
	var unbuilt := ""
	for world_seed in [3, 8, 17, 23, 31, 42]:
		var plan := WorldGenerator.plan(world_seed)
		var cell: int = (plan["biomes"] as Array).find(&"graveyard")
		var chunk := Chunk.new()
		add_child(chunk)
		chunk.build(cell, &"graveyard", _rng(world_seed * 100 + cell),
				WorldGenerator.context(plan["tiers"], cell, plan["river"], plan["entrances"],
						plan["shape_seed"]))
		if chunk.graveyard == null or chunk.graveyard.graves.size() < 8:
			unbuilt += " seed %d (%s);" % [world_seed,
					"none" if chunk.graveyard == null else "%d graves" % chunk.graveyard.graves.size()]
		chunk.free()
	_check("the graveyard has its cemetery, with graves in it (6 seeds)", unbuilt == "", unbuilt)

	## Decor: there, the same every time, and after everything the seed placed.
	var first := Chunk.new()
	add_child(first)
	first.build(5, &"plains", _rng(91))
	var second := Chunk.new()
	add_child(second)
	second.build(5, &"plains", _rng(91))
	var same := first._props.size() == second._props.size() \
			and first.decor.counts == second.decor.counts
	if same:
		for index in first._props.size():
			var one := first._props[index]["node"] as Node3D
			var two := second._props[index]["node"] as Node3D
			same = same and (one == null) == (two == null) \
					and (one == null or one.position.is_equal_approx(two.position))
	_check("a chunk's decor is the same on every build of it", same)
	var counts := first.decor.counts
	_check("plains have boulders, rocks to lift, goods and ground cover",
			counts["big"] >= 1 and counts["lift"] >= 1 and counts["cover"] >= 20, str(counts))
	var lifted := 0
	var marked := 0
	for index in first._props.size():
		var record := first._props[index]
		if record.get("decor", false):
			marked += 1
		elif first.can_lift(index) and not first.is_crate(index) \
				and (record["node"] as Node3D).get_parent() == first.decor:
			lifted += 1
	_check("its KayKit rocks can be lifted like any other", lifted == counts["lift"],
			"%d of %d" % [lifted, counts["lift"]])
	var on_map := 0
	for mark in first.prop_marks():
		on_map += 1
	_check("stacks of goods are not drawn on the map as rocks",
			on_map == first.prop_marks().size() and (marked == 0 or on_map < first._props.size()))
	## Without the decor the seeded props are exactly where they were: it is all on the end.
	var seeded := 0
	for index in first._props.size():
		var node := first._props[index]["node"] as Node3D
		if node != null and node.get_parent() != first.decor:
			seeded = index
	var earliest := first._props.size()
	for index in first._props.size():
		var node := first._props[index]["node"] as Node3D
		if node != null and node.get_parent() == first.decor:
			earliest = mini(earliest, index)
	_check("decor comes after every prop placed from the seed", earliest > seeded,
			"first decor %d, last seeded %d" % [earliest, seeded])
	first.free()
	second.free()

	var town := Chunk.new()
	add_child(town)
	town.build(2, &"town", _rng(12))
	_check("the Bug Collector is out in town, with goods stood beside the counter",
			town.shop != null and town.shop.kind == Shop.Kind.COLLECTOR
			and town.decor.counts["camps"] >= 2, str(town.decor.counts))
	town.free()

	var room := CaveRoom.make(&"cave_test", CaveRoom.Kind.CHEST, 3, 0)
	var hoard := room.get_node_or_null("Hoard")
	_check("a treasure cave has a hoard round its chest",
			hoard != null and hoard.get_child_count() >= CaveRoom.HOARD.size())
	room.free()


func _test_kit_and_house() -> void:
	print("\n--- dungeon kit and the house in town")
	var absent := ""
	var models := DungeonKit.all_models() + HouseRoom.all_models()
	for made: Dictionary in DungeonEntrance.TOWN_BUILDINGS.values():
		models.append(KayKit.building(made["model"], made["color"]))
	for path in models:
		if not ResourceLoader.exists(path) or KayKit.mesh_of(path) == null:
			absent += " " + path.get_file()
	_check("every model the dungeons and the house name is there (%d)" % models.size(), absent == "", absent)

	## Each dungeon: its boxes hidden under the kit's stone, things in its rooms, and none of
	## them on top of what the layout put there or in a hall's mouth.
	var bare := ""
	var crowded := ""
	var unmapped := ""
	var doorways := ""
	var plan := {}
	for index in Dungeon.IDS.size():
		var id := Dungeon.IDS[index]
		var dungeon := (load(Dungeon.scene_path(id)) as PackedScene).instantiate() as Dungeon
		add_child(dungeon)
		dungeon.dungeon_id = id
		dungeon.build(index)
		var kit := dungeon.get_node_or_null("Kit")
		var decor := dungeon.get_node_or_null("KitDecor")
		var shown := 0
		var pieces := 0
		## Not counting a flight of stairs, which is its own model.
		for node in dungeon.get_node("Geometry").get_children():
			if (node as Node3D).visible and not node is StairSpot:
				shown += 1
		var trees := 0
		var grass := 0
		if kit != null:
			for batch in kit.get_children():
				if batch is MultiMeshInstance3D:
					pieces += (batch as MultiMeshInstance3D).multimesh.instance_count
					if String(batch.name).begins_with("Tree_"):
						trees += (batch as MultiMeshInstance3D).multimesh.instance_count
				elif String(batch.name).ends_with("_grass"):
					grass += 1
		if DungeonKit.theme_of(dungeon).get("woods", false):
			var floors := 0
			var stone := false
			## A room's floor laid again (RoomFloor) is grass in its pieces, not the box put away.
			for node in DungeonKit._pieces(dungeon, dungeon.get_node("Geometry")):
				if node is CSGBox3D and (node as CSGBox3D).size.y <= DungeonKit.FLOOR_HEIGHT:
					floors += 1
				stone = stone or (node is CSGBox3D and not (node as CSGBox3D).use_collision)
			for batch in kit.get_children():
				stone = stone or String(batch.name).contains("floor_tile") or String(batch.name).contains("_wall")
			_check("the %s is grass underfoot and trees for walls, still solid (%d trees)" % [id, trees],
					grass == floors and trees > 60 and not stone)
		## Its map: the floor plan, every room on it and none over another, all of them joined up
		## by doorways, and no corridors: two rooms that join share a wall, the doorway in it.
		var sheet := DungeonAtlas.layout(dungeon)
		var on_sheet: Dictionary = sheet["rooms"]
		var reached := {0: true}
		for _pass in on_sheet.size():
			for join: Dictionary in sheet["joins"]:
				if reached.has(join["a"]) or reached.has(join["b"]):
					reached[join["a"]] = true
					reached[join["b"]] = true
		var overlaps := 0
		for room: int in on_sheet:
			for other: int in on_sheet:
				if other > room and (on_sheet[room] as Rect2).grow(-0.05).intersects(
						(on_sheet[other] as Rect2).grow(-0.05)):
					overlaps += 1
		var apart := 0
		for join: Dictionary in sheet["joins"]:
			var one: Rect2 = on_sheet[join["a"]]
			var two: Rect2 = on_sheet[join["b"]]
			var at: Vector2 = join["at"]
			if not (one.grow(0.05).has_point(at) and two.grow(0.05).has_point(at)):
				apart += 1
		if on_sheet.size() != dungeon.areas.size() or overlaps > 0 or reached.size() != on_sheet.size() \
				or apart > 0:
			unmapped += " %s (%d rooms, %d drawn, %d overlapping, %d joined, %d apart);" % [id,
					dungeon.areas.size(), on_sheet.size(), overlaps, reached.size(), apart]
		## How its rooms are laid out (Dungeon.areas): no cell of a room has two doorways out on
		## one side, and the cells of a room have no wall between them.
		var walls: Array[Rect2] = []
		for node in dungeon.get_node("Geometry").get_children():
			var wall := node as CSGBox3D
			if wall != null and wall.size.y > DungeonKit.FLOOR_HEIGHT:
				walls.append(Rect2(wall.position.x - wall.size.x * 0.5, wall.position.z - wall.size.z * 0.5,
						wall.size.x, wall.size.z))
		for area in dungeon.areas.size():
			var own: Array = dungeon.area_cells[area]
			for cell: Rect2 in own:
				var sides := {}
				for other in dungeon.areas.size():
					if other == area:
						continue
					for piece: Rect2 in dungeon.area_cells[other]:
						var way := Dungeon._doorway(cell, piece, walls)
						if way.is_empty():
							continue
						var at: Vector2 = way["at"]
						var side := ("E" if at.x > cell.get_center().x else "W") if way["across_x"] \
								else ("S" if at.y > cell.get_center().y else "N")
						sides[side] = int(sides.get(side, 0)) + 1
				for side: String in sides:
					if sides[side] > 1:
						doorways += " %s room %d: %d doorways %s;" % [id, area, sides[side], side]
				for piece: Rect2 in own:
					if piece == cell or not piece.grow(0.05).intersects(cell):
						continue
					var way := Dungeon._doorway(cell, piece, walls)
					var shared := minf(cell.end.y, piece.end.y) - maxf(cell.position.y, piece.position.y) \
							if way.get("across_x", true) else minf(cell.end.x, piece.end.x) - maxf(cell.position.x, piece.position.x)
					## Less the wall shared with the next room at either end, which stands half over the
					## floor of each.
					if way.is_empty() or float(way["width"]) < shared - 0.8:
						doorways += " %s room %d: a wall between two of its cells;" % [id, area]
		var solids := 0
		if decor != null:
			for node in decor.get_children():
				if not node is StaticBody3D:
					continue
				solids += 1
				var at := dungeon.to_local((node as Node3D).global_position)
				for mark: Vector3 in DungeonKit._marked(dungeon):
					## Its own box is no mark; the layout's are all further off than this.
					if Vector2(mark.x, mark.z).distance_to(Vector2(at.x, at.z)) < 1.0:
						crowded += " %s (%.1f, %.1f);" % [id, at.x, at.z]
		if kit == null or shown > 0 or pieces < 100 or decor == null or solids < 6:
			bare += " %s (%d boxes shown, %d pieces, %d things);" % [id, shown, pieces, solids]
		if index == 0:
			for node in decor.get_children():
				plan[String(node.name) + str(plan.size())] = (node as Node3D).position
			## Built again it is the same: the things on the floor are solid, on every machine.
			var again := (load(Dungeon.scene_path(id)) as PackedScene).instantiate() as Dungeon
			add_child(again)
			again.dungeon_id = id
			again.build(index)
			var same := again.get_node("KitDecor").get_child_count() == decor.get_child_count()
			if same:
				for child in decor.get_child_count():
					same = same and (decor.get_child(child) as Node3D).position.is_equal_approx(
							(again.get_node("KitDecor").get_child(child) as Node3D).position)
			_check("a dungeon is dressed the same on every build of it", same)
			again.free()
		dungeon.free()
	_check("every dungeon is built of the kit's stone, with things in its rooms", bare == "", bare)
	_check("every dungeon's map is its floor plan, rooms side by side and joined at their doorways", unmapped == "",
			unmapped)
	_check("no room has two doorways on one side of a cell, and a room's cells have no wall between",
			doorways == "", doorways)
	_check("and nothing stands on a monster, a chest, a brazier or a door", crowded == "", crowded)

	## The rooms behind the cliff doors too.
	var plain := ""
	for kind in CaveRoom.Kind.size():
		var room := CaveRoom.make(CaveRoom.cave_id(70 + kind, 0), kind as CaveRoom.Kind, 3, 0)
		add_child(room)
		room.build(kind)
		var kit := room.get_node_or_null("Kit")
		if kit == null or kit.get_child_count() < 3 or (room.get_node("Geometry/Floor") as Node3D).visible:
			plain += " %s;" % CaveRoom.Kind.keys()[kind]
		room.free()
	_check("every room behind a cliff door is built of it as well", plain == "", plain)

	## The house: one in town, facing south, clear of the shop and the well, on every seed.
	var missing := ""
	var no_store := ""
	for world_seed in [3, 8, 17, 23, 31, 42]:
		var world_plan := WorldGenerator.plan(world_seed)
		var cell: int = (world_plan["biomes"] as Array).find(&"town")
		var chunk := Chunk.new()
		add_child(chunk)
		chunk.build(cell, &"town", _rng(world_seed * 100 + cell),
				WorldGenerator.context(world_plan["tiers"], cell, world_plan["river"],
						world_plan["entrances"], world_plan["shape_seed"]))
		var house := chunk.house
		if house == null or not house.revealed or house.kind != DungeonEntrance.Kind.HOUSE \
				or not is_zero_approx(house.rotation.y) \
				or (chunk.shop != null and house.position.distance_to(chunk.shop.position) < 10.0) \
				or (chunk.entrance != null and house.position.distance_to(chunk.entrance.position) < 14.0) \
				or (house.to_local(house.walk_position()) - house.walk_local).length() > house.walk_radius \
				or (house.exit_local - house.walk_local).length() < house.walk_radius + 1.0:
			missing += " seed %d (%s, shop %.0f m, well %.0f m);" % [world_seed,
					"none" if house == null else "there",
					-1.0 if house == null or chunk.shop == null else house.position.distance_to(chunk.shop.position),
					-1.0 if house == null or chunk.entrance == null else house.position.distance_to(chunk.entrance.position)]
		var store_door := chunk.store
		if store_door == null or not store_door.revealed or store_door.kind != DungeonEntrance.Kind.STORE \
				or not is_zero_approx(store_door.rotation.y) \
				or (house != null and store_door.position.distance_to(house.position) < 14.0) \
				or (chunk.shop != null and store_door.position.distance_to(chunk.shop.position) < 10.0) \
				or (chunk.entrance != null and store_door.position.distance_to(chunk.entrance.position) < 14.0) \
				or store_door.get_node_or_null("Sign") == null:
			no_store += " seed %d (%s);" % [world_seed, "none" if store_door == null else "there"]
		chunk.free()
	_check("the town has a house with a door to walk in at (6 seeds)", missing == "", missing)
	_check("and a shop, clear of the house, the Bug Collector and the well (6 seeds)",
			no_store == "", no_store)
	var wild := Chunk.new()
	add_child(wild)
	wild.build(5, &"plains", _rng(91))
	_check("and nowhere else has one", wild.house == null and wild.store == null)
	wild.free()

	## The shop's inside: the same room, with the counter across it and the shopkeeper behind.
	var shop_room := ShopRoom.make(ShopRoom.store_id(2))
	add_child(shop_room)
	shop_room.build(41)
	var keeper_shop := shop_room.get_node("Shop") as Shop
	var way_in := shop_room.entry_position()
	_check("the shop's inside is a room of its own, with a shopkeeper across the counter",
			shop_room.home and shop_room.display_name == "Shop" and shop_room.exit_door() != null
			and Dungeon.containing(get_tree(), way_in) == shop_room
			and keeper_shop != null and keeper_shop.kind == Shop.Kind.STORE
			and Dungeon.containing(get_tree(), keeper_shop.talk_position()) == shop_room
			and Shop.in_reach(get_tree(), way_in) == null
			and Shop.in_reach(get_tree(), keeper_shop.talk_position()) == keeper_shop)
	var unfound := ""
	for path in ShopRoom.all_models():
		if not ResourceLoader.exists(path):
			unfound += " " + path
	_check("everything in it is a model there is", unfound == "", unfound)
	shop_room.free()

	## Its inside: a room of its own, lit like a home, furnished, with a way back out.
	var home := HouseRoom.make(HouseRoom.house_id(2))
	add_child(home)
	home.build(40)
	var entry := home.entry_position()
	_check("the house's inside is a room of its own, with a way out by the way in",
			home.home and home.bounds.has_point(entry) and home.exit_door() != null
			and Dungeon.containing(get_tree(), entry) == home
			and Dungeon.near_exit(get_tree(), entry) == null
			and Dungeon.near_exit(get_tree(), home.exit_door().door_position()) == home)
	var has := {}
	for thing: Array in HouseRoom.THINGS:
		for want in ["bed_", "couch", "table_", "chair_"]:
			if String(thing[0]) == "f" and String(thing[1]).begins_with(want):
				has[want] = true
	var walls := 0
	for node in home.get_node("Shell").get_children():
		if (node as Node).scene_file_path.contains("Restaurant") or node.get_child_count() > 0:
			walls += 1
	_check("it has a bed, a couch, a table and chairs from the furniture kit, inside the restaurant's walls",
			has.size() == 4 and walls >= 12 and home.get_node("Furniture").get_child_count() >= HouseRoom.THINGS.size(),
			"%s, %d walls" % [has.keys(), walls])
	_check("and a chest, and no kit stone over it", home.chests.size() == 1
			and home.get_node_or_null("Kit") == null and home.monsters.is_empty())
	var cosy := Dungeon.make_environment(true)
	var dark := Dungeon.make_environment()
	_check("it is lit like a house, not like underground", cosy.fog_density < dark.fog_density)
	home.free()


func _test_rooms_and_keys() -> void:
	print("\n--- rooms, locked doors and keys")
	var wrong := ""
	var unlocked := ""
	var doorless := ""
	for index in Dungeon.IDS.size():
		var id := Dungeon.IDS[index]
		var dungeon := (load(Dungeon.scene_path(id)) as PackedScene).instantiate() as Dungeon
		add_child(dungeon)
		dungeon.dungeon_id = id
		dungeon.build(index)
		var woods: bool = DungeonKit.theme_of(dungeon).get("woods", false)
		## A room of several cells (Room<n>_<cell>) is one area.
		var named := {}
		for node in dungeon.get_node("Geometry").get_children():
			if node is CSGBox3D and (node as CSGBox3D).size.y <= DungeonKit.FLOOR_HEIGHT:
				named[String(node.name).get_slice("_", 0)] = true
		var floors := named.size()
		var halls := 0
		for floor_name: String in named:
			if not floor_name.begins_with("Room"):
				halls += 1
		var start := dungeon.area_at(dungeon.entry_position())
		var reach := dungeon.steps_from(start)
		## Every room is an area (there are no halls), all of them joined up, each doorway wide enough.
		var narrow := 0
		for link in dungeon.links:
			if float(link["width"]) < 1.5:
				narrow += 1
		## And no room too small to fight in.
		var small := 0
		for which in dungeon.areas.size():
			var area := dungeon.areas[which]
			if (area.size.x < PlayerCamera.ROOM_LEAST.x
					or area.size.y < PlayerCamera.ROOM_LEAST.y):
				small += 1
		if dungeon.areas.size() != floors or reach.size() != floors or narrow > 0 \
				or dungeon.links.size() < floors - 1 or small > 0 or halls > 0:
			wrong += " %s (%d floors, %d areas, %d reached, %d links, %d narrow, %d small, %d halls);" % [id,
					floors, dungeon.areas.size(), reach.size(), dungeon.links.size(), narrow, small, halls]
		## A door in every doorway out of a room, at the floor it opens onto, with the wall
		## carried on over it to the top, and down under it to a lower floor beside it.
		for link: Dictionary in dungeon.links:
			var door := link["door"] as DungeonDoor
			var level := maxf(dungeon.area_floor[link["a"]], dungeon.area_floor[link["b"]])
			var step := level - minf(dungeon.area_floor[link["a"]], dungeon.area_floor[link["b"]])
			if door == null or door.is_open or not is_equal_approx(door.position.y, level) \
					or door.get_node_or_null("Over0") == null and not woods \
					or (door.get_node_or_null("Under0") != null) != (step > 0.1):
				doorless += " %s %d-%d;" % [id, link["a"], link["b"]]
		## One door locked on the way to the guardian, its key in a chest on this side of it.
		var sound := dungeon.locks.size() >= 1 and dungeon.key_chests.size() >= 1 \
				and dungeon.key_chests.size() <= dungeon.locks.size()
		if sound:
			var door := dungeon.locks[0]
			var shut: Array = []
			for other in dungeon.locks:
				shut.append(other.link)
			var near := dungeon.steps_from(start, shut)
			var key_chest := dungeon.key_chests[0]
			sound = not near.has(dungeon.area_at(dungeon.boss.global_position)) \
					and near.has(dungeon.area_at(key_chest.global_position)) \
					and key_chest != dungeon.big_chest and key_chest.holds_key \
					and dungeon.keys_held() == 0 and door.is_locked()
			key_chest.set_open_quietly()
			sound = sound and dungeon.keys_held() == 1
			DungeonDoor.unlock_named(get_tree(), PackedStringArray([String(door.name)]))
			sound = sound and not door.is_locked() and dungeon.keys_held() == 0 and not door.is_open \
					and DungeonDoor.unlocked_names(get_tree()).has(String(door.name))
		if not sound:
			unlocked += " %s (%d locks, %d key chests);" % [id, dungeon.locks.size(), dungeon.key_chests.size()]
		if index == 0:
			var spot := dungeon.entry_position()
			var inside := dungeon.area_at(spot)
			var edge := dungeon.areas[inside]
			## Just over the line into the next area still counts as this one; well over does not.
			var over := dungeon.to_global(Vector3(edge.get_center().x, 0, edge.position.y - 0.4))
			var beyond := dungeon.to_global(Vector3(edge.get_center().x, 0, edge.position.y - 1.5))
			_check("someone in a doorway stays in the room they came from until they are through",
					dungeon.area_at(over, inside) == inside and dungeon.area_at(beyond, inside) != inside
					and dungeon.area_at(over) != inside)
		dungeon.free()
	_check("every dungeon is rooms joined by doorways in the walls between them", wrong == "", wrong)
	_check("each has its guardian behind a locked door, and a key to find for it", unlocked == "", unlocked)
	_check("every doorway out of a room has a shut door in it, walled over to the top", doorless == "",
			doorless)

	var room := CaveRoom.make(CaveRoom.cave_id(60, 0), CaveRoom.Kind.MONSTERS, 3, 0)
	add_child(room)
	room.build(3)
	_check("a room behind a cliff door is one area, with nothing locked",
			room.areas.size() == 1 and room.links.is_empty() and room.doors.is_empty()
			and room.area_at(room.entry_position()) == 0)
	room.free()


## Walls three tiers high, rooms up a flight of stairs, doors that open and shut, and monsters
## that see by a cone and forget what they have not seen for a while.
func _test_sight_and_stairs() -> void:
	print("\n--- tall walls, stairs, doors and a monster's sight")
	var dungeon := (load(Dungeon.scene_path(&"desert")) as PackedScene).instantiate() as Dungeon
	add_child(dungeon)
	dungeon.dungeon_id = &"desert"
	dungeon.build(2)
	var short := 0
	for node in dungeon.get_node("Geometry").get_children():
		if node is CSGBox3D and (node as CSGBox3D).size.y > DungeonKit.FLOOR_HEIGHT:
			var box := node as CSGBox3D
			if box.position.y + box.size.y * 0.5 < DungeonKit.WALL_SHOWN - 0.01:
				short += 1
	_check("every wall is three tiers high", short == 0
			and is_equal_approx(DungeonKit.WALL_SHOWN, DungeonKit.TIER * 3.0), "%d short" % short)
	var stairs := dungeon.find_children("*", "StairSpot", true, false)
	var raised := -1
	for index in dungeon.areas.size():
		if dungeon.area_floor[index] > DungeonKit.TIER - 0.1:
			raised = index
	var climbs := false
	if not stairs.is_empty() and raised >= 0:
		var flight := stairs[0] as StairSpot
		var top := flight.to_global(Vector3(0, 0, -flight.run + 0.2))
		var local := dungeon.to_local(top)
		## The top of the flight is at the raised room's doorway, as high as its floor.
		var door_up: DungeonDoor = null
		for door in dungeon.doors:
			if absf(door.position.y - dungeon.area_floor[raised]) < 0.05:
				door_up = door
		climbs = is_equal_approx(flight.height_at(top), DungeonKit.TIER) \
				and is_equal_approx(flight.height_at(flight.global_position), 0.0) \
				and door_up != null and Vector2(local.x, local.z).distance_to(
						Vector2(door_up.position.x, door_up.position.z)) < 1.0
	_check("the desert's guardian is a tier up, at the top of a flight of stairs to its door",
			stairs.size() == 1 and raised >= 0 and climbs)
	var forest := (load(Dungeon.scene_path(&"forest")) as PackedScene).instantiate() as Dungeon
	_check("and the forest has no stairs", forest.find_children("*", "StairSpot", true, false).is_empty())
	forest.free()

	## What is in the way of a monster's sight is only there to be seen once the physics has
	## stepped with it in.
	await get_tree().physics_frame
	await get_tree().physics_frame
	## A hero, and the first monster.
	var pid := PlayerRegistry.make_pid(1, 3)
	PlayerRegistry.add_entry(pid, &"knight")
	var hero := PlayerCharacter.new()
	Combatant.setup_body(hero, 0.42, 1.6)
	add_child(hero)
	hero.configure(pid, ArchetypeDB.get_archetype(&"knight"))
	## Stood in the middle of the way-in room, looking north across it.
	var monster := dungeon.monsters[0]
	var home_room := dungeon.areas[dungeon.area_at(monster.home_position)]
	var kept_in := monster.patrol_route.size() >= 3
	for spot in monster.patrol_route:
		var flat := dungeon.to_local(spot)
		kept_in = kept_in and home_room.grow(0.01).has_point(Vector2(flat.x, flat.z))
	_check("a monster has a round of a few spots to walk, inside its own room", kept_in)
	var hall := dungeon.areas[dungeon.area_at(dungeon.entry_position())]
	monster.global_position = dungeon.to_global(Vector3(hall.get_center().x, 0.1, hall.get_center().y))
	monster.rotation.y = PI
	var ahead := monster.facing()
	var sees_ahead := false
	hero.global_position = monster.global_position + ahead * 4.0
	sees_ahead = monster.can_see(hero.global_position, hero)
	var sees_behind := monster.can_see(monster.global_position - ahead * 4.0, hero)
	var sees_aside := monster.can_see(monster.global_position + ahead.rotated(Vector3.UP, PI * 0.4) * 4.0, hero)
	var sees_far := monster.can_see(monster.global_position + ahead * (monster.data.aggro_range + 1.0), hero)
	_check("a monster sees what is in the cone in front of it, and nothing behind or beside it",
			sees_ahead and not sees_behind and not sees_aside and not sees_far)
	_check("its cone is not drawn unless asked for (--sight-cones)",
			monster.get_node_or_null("SightCone") == null)
	## With the debug flag, down in a dungeon it is a fan on the floor, cut short by the walls.
	Monster.show_sight = true
	monster._fan = null
	monster._use_fan()
	Monster.show_sight = false
	_check("with --sight-cones, down in a dungeon its cone is drawn as a fan on the floor",
			monster.get_node_or_null("SightCone") is MeshInstance3D)

	## Seen: it gives chase. Then out of its sight: five seconds on it gives up and goes back.
	hero.global_position = monster.global_position + ahead * 4.0
	monster._look()
	var chasing := monster.alerted and monster.state == Monster.State.CHASE
	hero.global_position = monster.global_position - ahead * (monster.data.aggro_range + 4.0)
	for step in 40:
		monster._physics_process(0.1)
	var still := monster.alerted
	for step in 14:
		monster._physics_process(0.1)
	_check("once seen it gives chase, and five seconds out of its sight it goes back to its round",
			chasing and still and not monster.alerted
			and monster.state in [Monster.State.PATROL, Monster.State.IDLE])

	## A shut door is in the way of its sight; open, it is not.
	var door := dungeon.doors[0]
	var across := door.global_basis.z
	var near_side := door.global_position + across * 2.5 + Vector3.UP * 0.1
	var far_side := door.global_position - across * 2.5 + Vector3.UP * 0.1
	monster.global_position = near_side
	monster.rotation.y = atan2(-across.x, -across.z)
	_check("it cannot see through a shut door", not door.is_open
			and not monster.can_see(far_side, hero))
	hero.global_position = door.global_position + across * 1.5
	_check("a player at a door can open it", DungeonDoor.reachable(get_tree(), hero.global_position) == door)
	door._net_set_open(true)
	_check("and it is open", door.is_open and not door.is_locked())
	PlayerRegistry.bodies.erase(pid)
	hero.free()
	dungeon.free()


## The effects packs (Vfx): what each effect is made of once the game has trimmed it.
func _test_effects() -> void:
	print("\n--- effects")
	var small := Vfx.flame(Torch.FLAME_SIZE)
	var large := Vfx.flame(FirePatch.FLAME_SIZE)
	var small_particles := small.get_node("Particles") as CPUParticles3D
	var large_particles := large.get_node("Particles") as CPUParticles3D
	_check("a flame has its particles and core but no light or sound of its own",
			small_particles != null and small.get_node_or_null("Core") != null
			and small.get_node_or_null("OmniLight3D") == null
			and small.get_node_or_null("AudioStreamPlayer3D") == null)
	_check("a smaller flame has smaller pictures and lower licks",
			(small_particles.mesh as QuadMesh).size.x < (large_particles.mesh as QuadMesh).size.x
			and small_particles.lifetime < large_particles.lifetime
			and small_particles.gravity.y * small_particles.lifetime ** 2
					< large_particles.gravity.y * large_particles.lifetime ** 2)
	_check("its licks fade in and out over their lives, as the pack's did",
			small_particles.color_ramp != null and small_particles.color_ramp.sample(0.0).a < 0.1
			and small_particles.color_ramp.sample(0.3).a > 0.9
			and small_particles.color_ramp.sample(1.0).a < 0.1)
	_check("flames of one size share their materials",
			Vfx.flame(Torch.FLAME_SIZE).get_node("Particles").material_override
					== small_particles.material_override)
	Vfx.quench(small)
	_check("a quenched flame stops catching and its core goes out",
			not small_particles.emitting and not (small.get_node("Core") as Node3D).visible)
	small.free()
	large.free()

	var torch := Torch.new()
	add_child(torch)
	var flame := (torch.find_child("Particles", true, false) as Node).get_parent()
	torch.set_near(true)
	var by_day := (flame as Node3D).visible or torch.is_licking()
	torch.set_lit(true)
	var near_by_night := torch.is_licking()
	torch.set_near(false)
	_check("a torch burns only at night, with licks of flame only near a player",
			not by_day and near_by_night and (flame as Node3D).visible and not torch.is_licking()
			and (flame.get_node("Core") as Node3D).visible)
	torch.free()

	var patch := FirePatch.new()
	add_child(patch)
	patch.ignite(Vector3(0.0, -500.0, 0.0), 2.0)
	var flames := patch.find_children("*", "CPUParticles3D", true, false).size()
	var expected := 0
	for per_metre: float in FirePatch.FLAMES_PER_METRE:
		expected += maxi(1, roundi(2.0 * per_metre))
	var widths := {}
	for part in patch.find_children("*", "CPUParticles3D", true, false):
		widths[snappedf(((part as CPUParticles3D).mesh as QuadMesh).size.x, 0.01)] = true
	_check("a patch of fire is a heap of flames of every size, with no disc under it",
			flames == expected and widths.size() == FirePatch.FLAME_SIZES.size()
			and patch.find_children("*", "MeshInstance3D", false, false).is_empty(),
			"%d flames, %d sizes" % [flames, widths.size()])
	patch._process(FirePatch.LIFETIME - FirePatch.DYING + 0.01)
	var still := 0
	for part in patch.find_children("*", "CPUParticles3D", true, false):
		if (part as CPUParticles3D).emitting:
			still += 1
	_check("a patch's flames die down before it goes out", still == 0, "%d still catching" % still)
	patch.free()

	var lantern_patch := FirePatch.new()
	add_child(lantern_patch)
	lantern_patch.ignite(Vector3(0.0, -500.0, 0.0), PlayerCharacter.LANTERN_RADIUS,
			Combatant.Faction.MONSTER, true, 999)
	var lantern_flames := lantern_patch.find_children("*", "CPUParticles3D", true, false).size()
	_check("a lantern drops a single flame with no disc under it",
			lantern_flames == 1 and lantern_patch.find_children("*", "MeshInstance3D", false, false).is_empty(),
			"%d flames" % lantern_flames)
	lantern_patch.free()

	var stream := FlameStream.new()
	add_child(stream)
	stream.pour(func() -> Vector3: return Vector3(0.0, -490.0, 0.0), Vector3(6.0, -500.0, 0.0))
	var thrown := stream.find_children("*", "GPUParticles3D", true, false)
	var aim := -stream.global_basis.z
	var core := stream.get_node_or_null("Core") as GPUParticles3D
	var reach := 0.0
	if core != null:
		## The fastest puff of the core, braked as it is, stops at the target.
		var process := core.process_material as ParticleProcessMaterial
		reach = process.initial_velocity_max * process.initial_velocity_max / (2.0 * process.damping_max)
	_check("a dragon's breath is a core, billows and embers, thrown down at the ground from the jaws",
			thrown.size() == 3 and aim.x > 0.4 and aim.y < -0.7
			and stream.global_position.is_equal_approx(Vector3(0.0, -490.0, 0.0)),
			"%d parts, aimed %s" % [thrown.size(), aim])
	_check("its core comes to a stop at the target",
			absf(reach - Vector3(0.0, -490.0, 0.0).distance_to(Vector3(6.0, -500.0, 0.0))) < 0.1, "%.2f" % reach)
	_check("and it lights the ground it pours on", stream.get_node_or_null("Glow") is OmniLight3D)
	stream.free()

	var holder := Node3D.new()
	add_child(holder)
	var blast := Vfx.explosion(holder, Vector3(0.0, -500.0, 0.0), Bomb.RADIUS)
	var bursting := 0
	for part in blast.get_children():
		if part is CPUParticles3D and (part as CPUParticles3D).emitting:
			bursting += 1
	_check("an explosion is set off once, as wide as the bomb's blast, with no trails",
			bool(blast.get("one_shot")) and bursting >= 5
			and is_equal_approx(blast.scale.x, Bomb.RADIUS / Vfx.EXPLOSION_REACH)
			and blast.get_node_or_null("Shrapnel") == null and blast.get_node_or_null("BitsTrail") == null
			and blast.find_children("*", "GPUParticles3D", true, false).is_empty())
	holder.free()

	var one := Vfx.area([Color.RED, Color.GREEN, Color.BLUE] as Array[Color], 1.0)
	var two := Vfx.area([Color.WHITE, Color.WHITE, Color.WHITE] as Array[Color], 1.0)
	var mine := (one.get_node("Ground") as MeshInstance3D).material_override as ShaderMaterial
	_check("each ring of magic has its own colours",
			mine != (two.get_node("Ground") as MeshInstance3D).material_override
			and mine.get_shader_parameter("secondary_color") == Color.GREEN)
	one.free()
	two.free()

	var bolt := Vfx.bolt()
	var orb := bolt.get_child(0) as Node3D
	_check("a magic bolt flies the way projectiles do (-Z)",
			(orb.transform.basis * Vector3.RIGHT).z < -0.9)
	bolt.free()



func _test_room_puzzles() -> void:
	print("\n--- what a room asks before it gives up its chest")
	var kinds := {}
	var wrong := ""
	for index in Dungeon.IDS.size():
		var id := Dungeon.IDS[index]
		var dungeon := (load(Dungeon.scene_path(id)) as PackedScene).instantiate() as Dungeon
		add_child(dungeon)
		dungeon.dungeon_id = id
		dungeon.build(index)
		var flights := dungeon.stair_flights(0.5)
		for chest in dungeon.chests:
			if chest == dungeon.big_chest:
				continue
			var room := dungeon.area_at(chest.global_position)
			var at := dungeon.to_local(chest.global_position)
			var flat := Vector2(at.x, at.z)
			var puzzle: RoomPuzzle = null
			for each in dungeon.puzzles:
				if each.chests.has(chest):
					puzzle = each
			if puzzle == null or puzzle.area != room:
				wrong += " %s: %s has no puzzle;" % [id, chest.name]
				continue
			kinds[puzzle.kind] = true
			## In the middle of its room (or near it), not on the stairs or in a doorway.
			var in_way := Dungeon._in_any(flights, flat)
			for link: Dictionary in dungeon.links:
				in_way = in_way or (link["at"] as Vector2).distance_to(flat) < 3.0
			## A room with something to cross puts its chest across it, on the far side.
			if puzzle.room_floor != null:
				if puzzle.room_floor.kind_at(flat) != RoomFloor.Cell.FLOOR or in_way:
					wrong += " %s: %s not on the far side's floor at %s;" % [id, chest.name, flat]
			elif flat.distance_to(dungeon.areas[room].get_center()) > 6.5 or in_way:
				wrong += " %s: %s off the middle at %s;" % [id, chest.name, flat]
			if chest.concealed != not RoomPuzzle.FROM_THE_START.has(puzzle.kind):
				wrong += " %s: %s shown %s for a %s room;" % [id, chest.name, not chest.concealed,
						RoomPuzzle.KIND_NAMES[puzzle.kind]]
		for puzzle in dungeon.puzzles:
			match puzzle.kind:
				RoomPuzzle.Kind.FIGHT:
					if puzzle.monsters.is_empty():
						wrong += " %s: a fight with nobody;" % id
				RoomPuzzle.Kind.TORCHES:
					var lamps := 0
					for lamp: OmniLight3D in dungeon.get_node("Lamps").get_children():
						var spot := lamp.position
						if dungeon.areas[puzzle.area].has_point(Vector2(spot.x, spot.z)) \
								and lamp.light_energy > Dungeon.LAMP_ENERGY * Dungeon.DARK_SHARE + 0.01:
							lamps += 1
					var cold := true
					for torch in puzzle.torches:
						cold = cold and not torch.lit
					if puzzle.torches.is_empty() or lamps > 0 or not cold:
						wrong += " %s: dark room with %d torches, %d lamps lit;" % [id, puzzle.torches.size(), lamps]
				RoomPuzzle.Kind.SWITCH:
					if puzzle.switch == null or puzzle.uncovered():
						wrong += " %s: a switch in plain sight;" % id
		dungeon.free()
	_check("every small chest stands mid-room and has its room's puzzle", wrong == "", wrong)
	_check("the dungeons between them have every kind of room (%d kinds)" % kinds.size(),
			kinds.size() == RoomPuzzle.Kind.size())

	## Each kind solved, on the dungeon that has one of it.
	var solved := {}
	for index in Dungeon.IDS.size():
		var id := Dungeon.IDS[index]
		var dungeon := (load(Dungeon.scene_path(id)) as PackedScene).instantiate() as Dungeon
		add_child(dungeon)
		dungeon.dungeon_id = id
		dungeon.build(index)
		for puzzle in dungeon.puzzles:
			var key := "%s%s" % [RoomPuzzle.KIND_NAMES[puzzle.kind],
					"_block" if not puzzle.blocks.is_empty() else ("_pots" if not puzzle.pots.is_empty() else "")]
			if solved.has(key) or RoomPuzzle.FROM_THE_START.has(puzzle.kind):
				continue
			solved[key] = await _solve(dungeon, puzzle)
		dungeon.free()
	for key: String in solved:
		_check("a %s room gives up its chest once it is done" % key, solved[key] == "", solved[key])

	## A barred door does not open, and lifts again.
	var well := (load(Dungeon.scene_path(&"well")) as PackedScene).instantiate() as Dungeon
	add_child(well)
	well.dungeon_id = &"well"
	well.build(0)
	var door := well.doors[0]
	door.set_barred(true)
	door.set_open(true)
	var held := not door.is_open and door.barred
	door.set_barred(false)
	door.set_open(true)
	_check("a barred door stays shut until the bars lift", held and door.is_open and not door.barred)
	well.free()


func _test_room_floors() -> void:
	print("\n--- rooms with a gap, water or a windy chasm in them")
	var found := {}
	var kept: Array[Dungeon] = []
	var wrong := ""
	for index in Dungeon.IDS.size():
		var id := Dungeon.IDS[index]
		var dungeon := (load(Dungeon.scene_path(id)) as PackedScene).instantiate() as Dungeon
		add_child(dungeon)
		dungeon.dungeon_id = id
		dungeon.build(index)
		var keep := false
		for room_floor in dungeon.floors:
			var problem := _floor_problem(dungeon, room_floor)
			if problem != "":
				wrong += " %s R%d (%s): %s;" % [id, room_floor.area, RoomPuzzle.KIND_NAMES[room_floor.kind], problem]
			if not found.has(room_floor.kind):
				found[room_floor.kind] = room_floor
				keep = true
		if keep:
			kept.append(dungeon)
		else:
			dungeon.free()
	_check("every such room keeps its doorways joined, and its chest across what is in the way",
			wrong == "", wrong)
	_check("the dungeons between them have a gap, water and a windy chasm",
			found.has(RoomPuzzle.Kind.GAP) and found.has(RoomPuzzle.Kind.WATER)
			and found.has(RoomPuzzle.Kind.WIND), str(found.keys()))
	if found.size() < 3:
		for dungeon in kept:
			dungeon.free()
		return
	await get_tree().physics_frame
	await get_tree().physics_frame

	## The gap: too far for a running jump, a pit to fall in, and a post to hook.
	var gap: RoomFloor = found[RoomPuzzle.Kind.GAP]
	var pit := _cell_where(gap, RoomFloor.Cell.PIT)
	var down := gap.dungeon.to_global(Vector3(pit.x, gap.level - RoomFloor.FALLEN - 0.5, pit.y))
	var level := gap.dungeon.to_global(Vector3(pit.x, gap.level + 0.1, pit.y))
	_check("down in the gap's pit is a fall; at the lip it is not yet",
			Dungeon.fallen(get_tree(), down) and not Dungeon.fallen(get_tree(), level))
	var post := gap.get_node_or_null("HookPost") as StaticBody3D
	var hit := {}
	if post != null:
		var from := gap.dungeon.to_global(Vector3(pit.x, gap.level + 1.0, pit.y))
		var to := post.global_position + Vector3.UP * 1.0
		var ray := PhysicsRayQueryParameters3D.create(from, to + (to - from).normalized() * 2.0)
		ray.collision_mask = Combatant.LAYER_WORLD | Combatant.LAYER_SCENERY | Combatant.LAYER_COMBATANT
		hit = get_viewport().world_3d.direct_space_state.intersect_ray(ray)
	_check("and on its ledge a post the hookshot bites, in reach from across the gap",
			post != null and not hit.is_empty() and _on_far_side(gap, hit["position"])
			and gap.dungeon.to_local(post.global_position).distance_to(Vector3(pit.x, gap.level, pit.y)) < Hookshot.RANGE)
	_check("nowhere on this side is a safe spot in the gap", not gap.dungeon.safe_at(level))

	## The water: deep, and back you go however you are dressed; the path is dry.
	var pool: RoomFloor = found[RoomPuzzle.Kind.WATER]
	var wet := _cell_where(pool, RoomFloor.Cell.WATER)
	var dry := pool.chest_at
	var under := Chunk.water_under(get_tree(), pool.dungeon.to_global(Vector3(wet.x, pool.level - 1.0, wet.y)))
	_check("off the path is deep water, too cold to swim", not under.is_empty() and not under["still"]
			and is_equal_approx(float(under["bank"]), pool.dungeon.global_position.y + pool.level))
	_check("and on the path there is none",
			Chunk.water_under(get_tree(), pool.dungeon.to_global(Vector3(dry.x, pool.level, dry.y))).is_empty())

	## The chasm: the wind blows over it, and walking the bridge you are blown off.
	var chasm: RoomFloor = found[RoomPuzzle.Kind.WIND]
	var span := _bridge_ends(chasm)
	var middle := (span[0] + span[1]) * 0.5
	var on_bridge := chasm.dungeon.to_global(Vector3(middle.x, chasm.level, middle.y))
	_check("over the bridge the wind blows across it, harder than anyone walks",
			Dungeon.wind_at(get_tree(), on_bridge + Vector3.UP).length() > ArchetypeDB.get_archetype(&"knight").move_speed
			and absf(Dungeon.wind_at(get_tree(), on_bridge + Vector3.UP).normalized().dot(
				Vector3(span[1].x - span[0].x, 0, span[1].y - span[0].y).normalized())) < 0.01)
	_check("on firm ground it does not",
			Dungeon.wind_at(get_tree(), chasm.dungeon.to_global(Vector3(chasm.chest_at.x, chasm.level + 1.0, chasm.chest_at.y))) == Vector3.ZERO)
	var pid := PlayerRegistry.make_pid(1, 3)
	PlayerRegistry.add_entry(pid, &"knight")
	var hero := PlayerCharacter.new()
	Combatant.setup_body(hero, 0.42, 1.6)
	add_child(hero)
	hero.configure(pid, ArchetypeDB.get_archetype(&"knight"))
	var near := chasm.dungeon.to_global(Vector3(span[0].x, chasm.level + 0.1, span[0].y))
	var far := chasm.dungeon.to_global(Vector3(span[1].x, chasm.level + 0.1, span[1].y))
	var along := (far - near) * Vector3(1, 0, 1)
	var back := near - along.normalized() * 2.0
	hero._safe_position = back
	hero.global_position = on_bridge + Vector3.UP * 0.1
	hero.velocity = Vector3.ZERO
	hero.reset_physics_interpolation()
	var health := hero.health
	await _frames(1.5)
	_check("standing on the bridge, the wind blows you off, into the chasm and back a heart down",
			hero.health < health and not Dungeon.fallen(get_tree(), hero.global_position)
			and from_flat_distance(hero.global_position, on_bridge) > 2.0
			and chasm.dungeon.safe_at(hero.global_position),
			"at %s, back is %s, health %d of %d" % [hero.global_position, back, hero.health, health])
	hero.add_item(ItemDB.IRON_BOOTS)
	hero.global_position = on_bridge + Vector3.UP * 0.1
	hero.velocity = Vector3.ZERO
	await _frames(1.5)
	_check("in iron boots you stand there", hero.global_position.distance_to(on_bridge) < 0.6,
			str(hero.global_position - on_bridge))
	hero.apply_knockback(Vector3.RIGHT, 20.0, 0.4)
	_check("and nothing knocks you back", hero.velocity.length() < 1.0 and hero.knockback_time <= 0.0)
	hero.remove_item(ItemDB.IRON_BOOTS)
	hero.add_item(ItemDB.BOOTS)
	hero.global_position = near - along.normalized() * 1.0 + Vector3.UP * 0.1
	hero.velocity = Vector3.ZERO
	## Nobody holding the button, nobody letting go of it.
	var pad := hero._input
	hero._input = null
	hero._dashing = true
	hero._dash_direction = along.normalized()
	hero._dash_speed = PlayerCharacter.DASH_SPEED
	var could := hero._can_keep_dashing()
	var crossed := false
	for _frame in 90:
		await get_tree().physics_frame
		if (hero.global_position - near).dot(along.normalized()) > along.length() + 0.5:
			crossed = true
			break
	hero.stop_dash()
	hero._input = pad
	_check("dashing, you go straight over", crossed and hero.global_position.y > chasm.level - 0.5,
			"%s, could dash %s" % [hero.global_position, could])
	hero.queue_free()
	for dungeon in kept:
		dungeon.free()


## Whether `at` (the world) is over the far side of `room_floor`, the chest's.
static func _on_far_side(room_floor: RoomFloor, at: Vector3) -> bool:
	var local := room_floor.dungeon.to_local(at)
	var index := room_floor.cell_index(Vector2(local.x, local.z))
	return index >= 0 and room_floor.island[index] != 0


static func from_flat_distance(one: Vector3, two: Vector3) -> float:
	return Vector2(one.x - two.x, one.z - two.z).length()


## What is wrong with a room's laid floor, or "": every doorway on floor and joined to the rest
## on this side; the chest on the far side; the far side cut off but for the way across.
func _floor_problem(dungeon: Dungeon, room_floor: RoomFloor) -> String:
	var doors: Array[Vector2] = []
	for link: Dictionary in dungeon.links:
		if link["a"] == room_floor.area or link["b"] == room_floor.area:
			doors.append((link["at"] as Vector2).move_toward(room_floor.rect.get_center(), 0.6))
	if doors.is_empty():
		return "no doorways"
	for door in doors:
		if room_floor.kind_at(door) != RoomFloor.Cell.FLOOR:
			return "a doorway at %s is not on floor" % door
	if room_floor.kind_at(room_floor.chest_at) != RoomFloor.Cell.FLOOR \
			or room_floor.island[room_floor.cell_index(room_floor.chest_at)] == 0:
		return "the chest is not on the far side"
	## Over floor alone (not the bridge, not the water): which cells the doorways reach.
	var walk := PackedByteArray()
	walk.resize(room_floor.cells.size())
	for index in walk.size():
		walk[index] = 1 if room_floor.cells[index] == RoomFloor.Cell.FLOOR else 0
	var first := room_floor.cell_index(doors[0])
	var reached := room_floor._flood(first, walk)
	for door in doors:
		if reached[room_floor.cell_index(door)] == 0:
			return "the doorways are not joined"
	var chest := room_floor.cell_index(room_floor.chest_at)
	match room_floor.kind:
		RoomPuzzle.Kind.WATER:
			if reached[chest] == 0:
				return "no path to the chest"
		RoomPuzzle.Kind.GAP:
			if reached[chest] != 0:
				return "the chest can be walked to"
			for a in walk.size():
				for b in walk.size():
					if room_floor.island[a] != 0 and reached[b] != 0 \
							and RoomFloor._apart(room_floor.cell_rect(a), room_floor.cell_rect(b)) < RoomFloor.GAP_ACROSS - 0.1:
						return "the gap is only %.1f m" % RoomFloor._apart(room_floor.cell_rect(a), room_floor.cell_rect(b))
		RoomPuzzle.Kind.WIND:
			if reached[chest] != 0:
				return "the chest can be walked to without the bridge"
			for index in walk.size():
				if room_floor.cells[index] == RoomFloor.Cell.BRIDGE:
					walk[index] = 1
			if room_floor._flood(first, walk)[chest] == 0:
				return "the bridge does not reach the chest"
	return ""


## The middle of a cell of `kind` in `room_floor`, the floor plan.
func _cell_where(room_floor: RoomFloor, kind: int) -> Vector2:
	for index in room_floor.cells.size():
		if room_floor.cells[index] == kind:
			return room_floor.cell_rect(index).get_center()
	return Vector2.INF


## A bridge's two ends, the floor plan: the near one first.
func _bridge_ends(room_floor: RoomFloor) -> Array[Vector2]:
	var ends: Array[Vector2] = []
	var span := Rect2()
	for index in room_floor.cells.size():
		if room_floor.cells[index] == RoomFloor.Cell.BRIDGE:
			span = room_floor.cell_rect(index) if not span.has_area() else span.merge(room_floor.cell_rect(index))
	var centre := span.get_center()
	var one := Vector2(span.position.x, centre.y) if room_floor.bridge_along_x else Vector2(centre.x, span.position.y)
	var two := Vector2(span.end.x, centre.y) if room_floor.bridge_along_x else Vector2(centre.x, span.end.y)
	if one.distance_to(room_floor.chest_at) < two.distance_to(room_floor.chest_at):
		ends.assign([two, one])
	else:
		ends.assign([one, two])
	return ends


## Solves `puzzle` the way a player would, near enough. Returns "" if its chest came out.
func _solve(dungeon: Dungeon, puzzle: RoomPuzzle) -> String:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if puzzle.solved:
		return "solved before anything was done"
	match puzzle.kind:
		RoomPuzzle.Kind.FIGHT:
			for monster in puzzle.monsters:
				monster.is_dead = true
		RoomPuzzle.Kind.TORCHES:
			for order in puzzle.torches.size():
				await _frames(0.3)
				if puzzle.solved:
					return "solved with %d of %d torches lit" % [order, puzzle.torches.size()]
				puzzle.torches[order].light()
		RoomPuzzle.Kind.SWITCH:
			if puzzle.cover_pot >= 0:
				var other := puzzle.pots[puzzle.pots.size() - 1]
				if other != puzzle.cover_pot:
					dungeon.lift_prop(other).free()
				if puzzle.uncovered():
					return "uncovered by the wrong pot"
				dungeon.lift_prop(puzzle.cover_pot).free()
			else:
				var block := puzzle.cover_block
				var from := block.position
				for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
					block._request_push(way)
					await _frames(PushBlock.SLIDE_TIME + 0.2)
					if block.position != from:
						break
				if block.position == from:
					return "the block would not move"
				var to := dungeon.to_local(block.global_position)
				if not dungeon.areas[puzzle.area].grow(-0.3).encloses(Rect2(to.x - 0.95, to.z - 0.95, 1.9, 1.9)):
					return "the block was pushed out of its room"
			if not puzzle.uncovered():
				return "still covered"
			await _frames(0.5)
			if puzzle.solved:
				return "solved with nobody on the switch"
			puzzle.solve()
	await _frames(0.5)
	var shown := true
	for chest in puzzle.chests:
		shown = shown and not chest.concealed and chest.visible
	if not puzzle.solved or not shown:
		return "solved %s, chest shown %s" % [puzzle.solved, shown]
	if not RoomPuzzle.solved_names(get_tree()).has(String(puzzle.name)):
		return "not remembered as solved"
	return ""


func _frames(seconds: float) -> void:
	var left := seconds
	while left > 0.0:
		await get_tree().physics_frame
		left -= 1.0 / Engine.physics_ticks_per_second


func _test_statues() -> void:
	print("\n--- heroes left standing as statues")
	var state := {"gear": ["sword", "shield", "hookshot"], "max_health": 8, "armor_level": 1,
			"sword_level": 1, "shield_level": 0, "bugs": 3, "gold_collected": 40,
			"position": Vector3(5.0, 0.0, 5.0)}
	var statue := PlayerStatue.new()
	statue.raise(&"knight", state, 1234)
	add_child(statue)
	var stone := 0
	var meshes := statue.visual.find_children("*", "MeshInstance3D", true, false)
	for mesh in meshes:
		if (mesh as MeshInstance3D).material_override is ShaderMaterial:
			stone += 1
	_check("a statue is its hero's model, all of it in stone",
			statue.visual != null and not meshes.is_empty() and stone == meshes.size(),
			"%d of %d" % [stone, meshes.size()])
	_check("held still, part way through a pose", not statue.visual.animation_player.is_playing()
			and statue.visual.animation_player.assigned_animation != "")
	var other := PlayerStatue.new()
	other.raise(&"knight", state, 99)
	add_child(other)
	var poses := {}
	for pose_seed in 40:
		var rng := RandomNumberGenerator.new()
		rng.seed = pose_seed
		poses[rng.randi() % PlayerStatue.POSES.size()] = true
	_check("in a pose picked afresh each time", poses.size() > 4, str(poses.size()))
	var lines := statue.plaque_lines()
	_check("its plaque names the hero and what they carry",
			lines[0] == "Knight" and "\n".join(lines).contains("Hookshot")
			and "\n".join(lines).contains("4 hearts") and "\n".join(lines).contains("armour level 1"),
			str(lines))
	_check("and is read from in front of it, not from behind",
			PlayerStatue.readable(get_tree(), statue.plaque_position() + Vector3(0, -0.5, 0.8)) == statue
			and PlayerStatue.readable(get_tree(), statue.global_position + Vector3(0, 0, -3.0)) == null)
	_check("one shove moves it a step, less than a dungeon's block goes",
			is_equal_approx(statue.step, PlayerStatue.SHOVE) and statue.step < PushBlock.STEP)
	var switch := FloorSwitch.new()
	add_child(switch)
	switch.global_position = Vector3(30.0, 0.0, 30.0)
	statue.global_position = Vector3(28.0, 0.0, 30.0)
	var off := switch.under(statue.global_position)
	statue.global_position = Vector3(30.2, 0.0, 30.1)
	_check("a statue on a floor switch holds it down", not off and switch.under(statue.global_position))

	## A hero who has turned into theirs.
	var pid := PlayerRegistry.make_pid(1, 3)
	PlayerRegistry.add_entry(pid, &"knight")
	var hero := PlayerCharacter.new()
	Combatant.setup_body(hero, 0.42, 1.6)
	add_child(hero)
	hero.configure(pid, ArchetypeDB.get_archetype(&"knight"))
	var health := hero.health
	hero.is_statue = true
	hero.take_damage(2, hero.global_position + Vector3.FORWARD, 5.0, 2.0)
	_check("a hero turned to stone is out of sight, out of the way and cannot be hurt",
			not hero.visual.visible and hero.collision_layer == 0 and hero.health == health
			and hero.knockback_time <= 0.0)
	hero.is_statue = false
	_check("and back as they were when they turn back",
			hero.visual.visible and hero.collision_layer == Combatant.LAYER_COMBATANT)
	hero.queue_free()
	PlayerRegistry.despawn(pid)
	PlayerRegistry.roster.erase(pid)
	statue.queue_free()
	other.queue_free()
	switch.queue_free()
