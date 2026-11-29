class_name Vfx
extends RefCounted

## The effects from Binbun's VFX packs (art/vfx, CC0), made ready for the game: flames for
## torches, fire on the ground and anyone burning, the bomb's explosion, the mage's magic bolt and
## the ring the Arcane Ring leaves on the ground.
##
## The packs were made for the Forward+ renderer with glow, so a few things are changed here:
##   - their brightness is set here (`*_GLOW`), against the glow the game has (PostProcess):
##     bright enough to glow, not so bright that a flame's colour burns out to white;
##   - the lights and empty sound players each effect carries are taken out. There are far more
##     torches and fires than the renderer wants lights; DayNight lights the torches nearest the
##     players, and the few one-off effects that should light things (the explosion, a bolt) keep
##     theirs;
##   - every part made of particles is turned into CPU particles (to_cpu). The packs' are worked
##     out on the graphics card, which in the Compatibility renderer on a Mac (what the game
##     ran on when they were fitted) cost nearly two milliseconds a frame for every one of them,
##     drawn or not: a torch-lit path at night lost eighteen. Worked out on the processor, forty flames cost about what one did;
##   - the flames are built in a few sizes. Their pictures face the camera by ignoring the node's
##     scale, so a smaller flame needs smaller quads, a lower rise and finer noise of its own;
##   - the explosion's shrapnel trails and the sparks its bits threw off were taken out of the
##     scene itself: the Compatibility renderer drew neither. So were the keys that switched its
##     parts on (see _set_off).
## Each scene and every material made from one is kept for as long as the game runs
## (ShaderKeep), so nothing is compiled twice.

const FIRE := "res://art/vfx/BinbunVFX_Vol2/FlameFX/effects/fire/vfx_basic_fire_01.tscn"
const EXPLOSION := "res://art/vfx/BinbunVFX_Vol2/ExplosionFX/effects/ground/vfx_ground_explosion_01.tscn"
const AREA := "res://art/vfx/BinbunVFX_Vol2/ElementalMagicFX/effects/area/vfx_fire_area_01.tscn"
const BOLT := "res://art/vfx/BinbunVFX/magic_projectiles/effects/mprojectile_basic/mprojectile_basic_vfx_02.tscn"
const SCENES: Array[String] = [FIRE, EXPLOSION, AREA, BOLT]

## How bright each is drawn (the packs' own: fire 6, explosion 4, area 2, bolt 2).
const FIRE_GLOW := 2.4
const EXPLOSION_GLOW := 2.4
const AREA_GLOW := 1.1
const BOLT_GLOW := 2.0
## The explosion as the pack made it reaches about this far.
const EXPLOSION_REACH := 2.0
## The area ring's own radius, as the pack made it.
const AREA_RADIUS := 1.4
## How long the explosion takes from start to the last of its smoke.
const EXPLOSION_TIME := 2.6


## The scene at `path`, loaded once and kept.
static func scene(path: String) -> PackedScene:
	return ShaderKeep.resource(StringName("vfx:" + path), func() -> Resource: return load(path)) \
			as PackedScene


## A flame about `size` metres across (the pack's is a metre), burning.
static func flame(size: float = 1.0) -> Node3D:
	var fire := scene(FIRE).instantiate() as Node3D
	_strip(fire)
	var kit := _flame_kit(size)
	var particles := to_cpu(fire.get_node("Particles") as GPUParticles3D)
	var lifetime: float = kit["lifetime"]
	particles.lifetime = lifetime
	## The pack's licks rise at four metres a second each second, held to two metres a second;
	## CPU particles cannot be held to a speed, so each rises steadily to where the pack's would
	## have got to in its lifetime.
	var rise := 2.0 * lifetime * lifetime if lifetime <= 0.5 else 0.5 + 2.0 * (lifetime - 0.5)
	particles.gravity = Vector3(0.0, 2.0 * rise / (lifetime * lifetime), 0.0)
	particles.material_override = kit["particle"]
	particles.mesh = kit["quad"]
	var core := fire.get_node("Core") as MeshInstance3D
	core.mesh = kit["quad"]
	core.material_override = kit["core"]
	## The pack turns its root at an angle; the flame faces the camera whichever way it is turned.
	fire.transform = Transform3D.IDENTITY
	for part: GeometryInstance3D in [particles, core]:
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return fire


## Lets a flame burn down: no new flames, and the steady core at its root goes out.
static func quench(fire: Node3D) -> void:
	var particles := fire.get_node_or_null("Particles") as CPUParticles3D
	if particles != null:
		particles.emitting = false
	var core := fire.get_node_or_null("Core") as Node3D
	if core != null:
		core.visible = false


## Lets a flame that was let burn down catch again, without wiping the licks still rising from it.
static func rekindle(fire: Node3D) -> void:
	var particles := fire.get_node_or_null("Particles") as CPUParticles3D
	if particles != null:
		particles.emitting = true
	var core := fire.get_node_or_null("Core") as Node3D
	if core != null:
		core.visible = true


## Lights a flame that was let burn down, or hides one at once (`on` false).
static func set_burning(fire: Node3D, on: bool) -> void:
	fire.visible = on
	var particles := fire.get_node_or_null("Particles") as CPUParticles3D
	if particles != null:
		particles.emitting = on
		if on:
			particles.restart()
	var core := fire.get_node_or_null("Core") as Node3D
	if core != null:
		core.visible = on


## The materials, quad and how long each lick of flame lasts, for flames of one size, shared by all
## of them. A smaller flame's licks live shorter, so they rise less.
static func _flame_kit(size: float) -> Dictionary:
	var key := StringName("vfx:flame:%.2f" % size)
	var holder := ShaderKeep.resource(key, func() -> Resource:
		var template := scene(FIRE).instantiate()
		var particles := template.get_node("Particles") as GPUParticles3D
		var core := template.get_node("Core") as MeshInstance3D
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * size
		var particle := (particles.material_override as ShaderMaterial).duplicate() as ShaderMaterial
		particle.set_shader_parameter("emission", FIRE_GLOW)
		## The noise is laid over the world, so a smaller flame needs it finer to look the same.
		particle.set_shader_parameter("noise_scale", Vector2.ONE / maxf(size, 0.05))
		## Fading where it meets the ground reads the depth of the scene behind it, for every
		## flame; a hard edge at the ground is not noticed under a torch.
		particle.set_shader_parameter("proximity_fade", false)
		var glow := (core.material_override as ShaderMaterial).duplicate() as ShaderMaterial
		glow.set_shader_parameter("emission", FIRE_GLOW)
		glow.set_shader_parameter("proximity_fade", false)
		template.free()
		var kit := FlameKit.new()
		kit.parts = {"quad": quad, "particle": particle, "core": glow,
				"lifetime": clampf(0.3 + 0.6 * size, 0.4, 1.0)}
		return kit) as FlameKit
	return holder.parts


## One size of flame's shared parts, held as one resource.
class FlameKit:
	extends Resource
	var parts: Dictionary = {}


## The pack's ground explosion at `at`, as wide as `reach`. It frees itself when done.
static func explosion(parent: Node, at: Vector3, reach: float) -> Node3D:
	var blast := _blast()
	parent.add_child(blast)
	blast.global_position = at
	blast.scale = Vector3.ONE * (reach / EXPLOSION_REACH)
	_set_off(blast)
	blast.get_tree().create_timer(EXPLOSION_TIME + 0.2).timeout.connect(func() -> void:
		if is_instance_valid(blast):
			blast.queue_free())
	return blast


## The pack's ring of fire on the ground, `radius` across, in `colours` (core, middle, edge),
## with its materials and meshes its own -- the pack animates them, and two at once would
## otherwise share one. Not yet lit: `open` it.
static func area(colours: Array[Color], radius: float) -> Node3D:
	var ring := scene(AREA).instantiate() as Node3D
	_strip(ring)
	for part in ring.get_children():
		var geometry := part as GeometryInstance3D
		if geometry == null:
			continue
		geometry.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if geometry.material_override != null:
			geometry.material_override = geometry.material_override.duplicate()
		if part is MeshInstance3D:
			(part as MeshInstance3D).mesh = (part as MeshInstance3D).mesh.duplicate()
	## The pack's script noted the shared materials as the scene was made; it finds the new ones.
	ring.set("materials", [] as Array[ShaderMaterial])
	ring.set("particles", [] as Array[GPUParticles3D])
	ring.set("primary_color", colours[0])
	ring.set("secondary_color", colours[1])
	ring.set("tertiary_color", colours[2])
	ring.set("emission", AREA_GLOW)
	ring.set("area_radius", radius)
	_all_to_cpu(ring)
	return ring


## The mage's magic bolt: a blue orb with a streaming tail, pointing down -Z as projectiles do.
static func bolt() -> Node3D:
	var holder := Node3D.new()
	var orb := scene(BOLT).instantiate() as Node3D
	## The pack's bolt flies along +X, its head a little short of the middle.
	orb.rotation.y = PI * 0.5
	orb.position.z = -0.4
	holder.add_child(orb)
	for part in orb.get_children():
		if part is GeometryInstance3D:
			(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if part is MeshInstance3D and (part as MeshInstance3D).material_override is ShaderMaterial:
			((part as MeshInstance3D).material_override as ShaderMaterial) \
					.set_shader_parameter("emission_strength", BOLT_GLOW)
	var light := orb.get_node_or_null("Light") as OmniLight3D
	if light != null:
		light.set("base_energy", 1.6)
		light.omni_range = 3.5
	return holder


## One of each effect, for the loading screen's warm frames (GameWorld._prewarm_effects): the
## first fire, explosion or bolt of a match would otherwise stall while its shaders compile.
static func prewarm(parent: Node3D) -> void:
	var sizes: Array[float] = [Torch.FLAME_SIZE, PlayerCharacter.FLAME_SIZE]
	sizes.append_array(FirePatch.FLAME_SIZES)
	for size in sizes:
		parent.add_child(flame(size))
	var blast := _blast()
	parent.add_child(blast)
	_set_off(blast)
	var ring := area([Color.WHITE, Color.WHITE, Color.WHITE], 1.0)
	parent.add_child(ring)
	ring.call("open")
	parent.add_child(bolt())
	var stream := FlameStream.new()
	parent.add_child(stream)
	var at := parent.global_position
	stream.pour(func() -> Vector3: return at + Vector3.UP, at + Vector3.FORWARD)


## Sets an explosion off: its light rises and falls by the pack's animation, and every part of it
## bursts once. The pack switched each part on and off again a tenth of a second later by the same
## animation, which a single slow frame (the first explosion's shaders compiling, say) skipped
## altogether, so nothing showed; those keys are taken out of the scene and the parts set off here.
static func _set_off(blast: Node3D) -> void:
	blast.call("play")
	for part in blast.get_children():
		if part is CPUParticles3D:
			(part as CPUParticles3D).restart()


## The pack's explosion, made ready to be set off once.
static func _blast() -> Node3D:
	var blast := scene(EXPLOSION).instantiate() as Node3D
	## Played once, not over and over as the pack's preview does.
	blast.set("one_shot", true)
	blast.set("autoplay", false)
	## Through the pack's script, which reaches only its own kind of particles: before they are
	## turned into CPU ones.
	blast.set("emission", EXPLOSION_GLOW)
	_all_to_cpu(blast)
	for part in blast.find_children("*", "GeometryInstance3D", true, false):
		(part as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return blast


## The same particles worked out on the processor (see the top of this file), in the place of
## `gpu`, which is freed. What the CPU kind has no setting for: fading each particle over its
## life (baked into its colour ramp's alpha instead, which the packs' shaders read the same way),
## and holding particles to a speed (Vfx.flame makes up for it).
static func to_cpu(gpu: GPUParticles3D) -> CPUParticles3D:
	var cpu := CPUParticles3D.new()
	cpu.convert_from_particles(gpu)
	var settings := gpu.process_material as ParticleProcessMaterial
	if settings != null:
		## Taken from the pack's own ramps: the converted ones came out black throughout.
		var ramp := (settings.color_ramp as GradientTexture1D).gradient \
				if settings.color_ramp is GradientTexture1D else null
		var fade := (settings.alpha_curve as CurveTexture).curve \
				if settings.alpha_curve is CurveTexture else null
		if ramp != null or fade != null:
			cpu.color_ramp = _faded(ramp, fade)
		cpu.color_initial_ramp = (settings.color_initial_ramp as GradientTexture1D).gradient \
				if settings.color_initial_ramp is GradientTexture1D else null
	cpu.name = gpu.name
	cpu.transform = gpu.transform
	cpu.material_override = gpu.material_override
	cpu.sorting_offset = gpu.sorting_offset
	cpu.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cpu.emitting = gpu.emitting
	var parent := gpu.get_parent()
	if parent != null:
		var index := gpu.get_index()
		parent.remove_child(gpu)
		parent.add_child(cpu)
		parent.move_child(cpu, index)
	gpu.free()
	return cpu


## Every particle part of `effect` turned into CPU particles.
static func _all_to_cpu(effect: Node) -> void:
	for part in effect.get_children():
		if part is GPUParticles3D:
			to_cpu(part as GPUParticles3D)


## `ramp` (white throughout if there is none) with its alpha multiplied by `fade` (if any) along
## its length.
static func _faded(ramp: Gradient, fade: Curve) -> Gradient:
	var faded := Gradient.new()
	const STEPS := 16
	var offsets := PackedFloat32Array()
	var colours := PackedColorArray()
	for step in STEPS + 1:
		var at := float(step) / STEPS
		var colour := ramp.sample(at) if ramp != null else Color.WHITE
		if fade != null:
			colour.a *= clampf(fade.sample_baked(at), 0.0, 1.0)
		offsets.append(at)
		colours.append(colour)
	faded.offsets = offsets
	faded.colors = colours
	return faded


## Takes out the parts of a pack's effect the game does without: its light and its sound.
static func _strip(effect: Node) -> void:
	for name: String in ["OmniLight3D", "AudioStreamPlayer3D"]:
		var part := effect.get_node_or_null(name)
		if part != null:
			effect.remove_child(part)
			part.free()
