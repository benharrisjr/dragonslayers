class_name FlameStream
extends Node3D

## A gout of dragon fire, from the jaws to a point on the ground. Picture only -- what hurts is
## the host's (Dragon._burn_cone, Dragon._scorch); nothing is left burning where it lands.
##
## Three streams of particles, worked out on the graphics card, each drawn with the fire's own
## shader (dragon_fire.gdshader: a ragged tongue of flame laid along the way it flies, trailing
## back toward the jaws and drawn in to a puff as it slows, that fades where it meets the ground):
##   - the core: fast jets, narrow and white-hot at the jaws, burning orange then red, thrown so
##     hard the air brakes it (damping) and it piles up short of and at the target;
##   - the billows: bigger, slower flames that roll out of the core, swell, and turn to dark
##     smoke that rises off the end of the stream;
##   - the embers: sparks flung further than the rest, falling as they cool.
## And a light partway along it, flickering, that lights the dragon's head and the ground under
## the fire. The stream follows the jaws (it is fed from wherever they are now), and what it has
## thrown flies on where it was thrown, so a turning head sweeps the fire round.
##
## How far each part goes is from how hard it is thrown and how hard the air brakes it: thrown
## at v and slowed by d metres a second each second, a puff stops after v * v / (2 * d) metres,
## in 2 * d / v... so the fastest are given just the braking to stop at the target, and the
## slower stop short of it, which fills the stream from end to end.

## How long the jaws pour, unless `pour` is told otherwise, and how long a puff of the core takes
## to come to a stop at the far end.
const POUR := 1.0
const CORE_STOP := 0.6
## Each part: how many puffs, how long each lives, how wide it is drawn (metres), how far it
## swells (scale over its life, from `from` to `widest`), how many times longer than wide it is
## drawn while thrown at full speed (`stretch`), and by what fraction of its life the air has
## braked it to a stop (`stop`), where it is drawn in to a plain puff.
const CORE := {"amount": 240, "life": 0.75, "size": 0.7, "from": 0.6, "widest": 1.7,
		"stretch": 14.0, "stop": 0.9}
const BILLOW := {"amount": 80, "life": 1.7, "size": 1.4, "from": 0.4, "widest": 2.4,
		"stretch": 4.0, "stop": 0.35}
const EMBERS := {"amount": 60, "life": 1.2, "size": 0.12, "from": 1.0, "widest": 1.0,
		"stretch": 6.0, "stop": 0.7}
## The light: how bright at its height, how far it reaches (at the least), and how fast it
## flickers.
const LIGHT_ENERGY := 6.0
const LIGHT_REACH := 9.0
const FLICKER := 9.0
const FIRE_COLOR := Color(1.0, 0.55, 0.2)

var _mouth: Callable
var _target: Vector3
var _age: float = 0.0
var _pour: float = POUR
var _spread: float = 1.2
var _parts: Array[GPUParticles3D] = []
var _light: OmniLight3D
var _flicker := FastNoiseLite.new()


## `mouth` is called every frame for where the fire comes from, so it follows a moving head;
## `spread` is how wide (metres) the fire is where it lands, and `pour` how long it pours for.
## Call once it is in the tree.
func pour(mouth: Callable, target: Vector3, spread: float = 1.2, pour_for: float = POUR) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	_mouth = mouth
	_target = target
	_spread = spread
	_pour = pour_for
	_flicker.seed = randi()
	_flicker.frequency = 1.0
	var from: Vector3 = _mouth.call() if _mouth.is_valid() else global_position
	var reach := maxf(from.distance_to(target), 1.0)
	## How hard the fastest puff of the core is thrown, and the braking that stops it at the
	## target: v = 2 * reach / CORE_STOP, d = v * v / (2 * reach).
	var throw := 2.0 * reach / CORE_STOP
	var brake := throw * throw / (2.0 * reach)
	var cone := rad_to_deg(atan(spread / reach)) + 2.0
	_parts.append(_part("Core", CORE, _core_process(throw, brake, cone), 0.7))
	_parts.append(_part("Billows", BILLOW, _billow_process(throw, brake, cone), 0.2))
	_parts.append(_part("Embers", EMBERS, _ember_process(throw, brake, cone), 1.0))
	_light = OmniLight3D.new()
	_light.name = "Glow"
	_light.light_color = FIRE_COLOR
	_light.light_energy = 0.0
	_light.omni_range = maxf(LIGHT_REACH, reach * 0.45)
	_light.omni_attenuation = 1.2
	_light.shadow_enabled = false
	add_child(_light)
	_aim()
	for part in _parts:
		part.restart()
		part.emitting = true


func _process(delta: float) -> void:
	_age += delta
	if _parts.is_empty():
		return
	_aim()
	if _age > _pour:
		for part in _parts:
			part.emitting = false
	## The light comes up as the fire pours, flickers while it does, and dies as the last of it
	## burns out.
	var up := clampf(_age / 0.15, 0.0, 1.0) * clampf(1.0 - (_age - _pour) / 0.6, 0.0, 1.0)
	_light.light_energy = LIGHT_ENERGY * up * (0.75 + 0.35 * _flicker.get_noise_1d(_age * FLICKER))
	if _age > _pour + float(BILLOW["life"]) + 0.2:
		queue_free()


## At the jaws, wherever they are now, looking down the stream at the target; the light a third
## of the way along it.
func _aim() -> void:
	var from: Vector3 = _mouth.call() if _mouth.is_valid() else global_position
	var way := _target - from
	if way.length_squared() < 0.01:
		return
	var up := Vector3.UP if absf(way.normalized().y) < 0.98 else Vector3.RIGHT
	global_transform = Transform3D(Basis.looking_at(way, up), from)
	for part in _parts:
		part.set_instance_shader_parameter(&"mouth", from)
	if _light != null:
		_light.global_position = from + way * 0.35 + Vector3.UP * 0.5


## One stream of puffs: the shared look of `kind`, thrown by `process`, drawn `additive` (see
## dragon_fire.gdshader).
func _part(part_name: String, kind: Dictionary, process: ParticleProcessMaterial,
		additive: float) -> GPUParticles3D:
	var part := GPUParticles3D.new()
	part.name = part_name
	part.amount = kind["amount"]
	part.lifetime = kind["life"]
	part.one_shot = false
	part.emitting = false
	part.local_coords = false
	part.fixed_fps = 0
	part.interpolate = true
	part.fract_delta = true
	part.process_material = process
	part.draw_pass_1 = _quad(kind, additive)
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	## Big enough to hold the stream wherever it is thrown, so it is never culled while on screen.
	var reach := maxf(_target.distance_to(_mouth.call() if _mouth.is_valid() else global_position), 4.0)
	part.visibility_aabb = AABB(Vector3(-reach, -reach, -reach * 1.4), Vector3(reach * 2.0, reach * 2.0, reach * 1.6))
	add_child(part)
	return part


## Fast and narrow, white-hot to red, gone before it smokes.
func _core_process(throw: float, brake: float, cone: float) -> ParticleProcessMaterial:
	var process := _process_base(CORE, cone)
	process.initial_velocity_min = throw * 0.45
	process.initial_velocity_max = throw
	process.damping_min = brake
	process.damping_max = brake
	process.color_ramp = _ramp(&"core", [
		[0.0, Color(1.0, 0.95, 0.7, 0.9)],
		[0.15, Color(1.0, 0.75, 0.2, 0.85)],
		[0.45, Color(0.95, 0.38, 0.05, 0.7)],
		[0.75, Color(0.65, 0.1, 0.02, 0.4)],
		[1.0, Color(0.25, 0.04, 0.02, 0.0)]])
	return process


## Slower and bigger: they roll out, swell and rise as smoke.
func _billow_process(throw: float, brake: float, cone: float) -> ParticleProcessMaterial:
	var process := _process_base(BILLOW, cone * 1.3)
	process.initial_velocity_min = throw * 0.3
	process.initial_velocity_max = throw * 0.85
	## Braked a little harder than the core, so they gather short of the end and roll there.
	process.damping_min = brake * 1.1
	process.damping_max = brake * 1.4
	process.gravity = Vector3(0, 3.5, 0)
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 2.5
	process.turbulence_noise_scale = 3.0
	process.turbulence_influence_min = 0.05
	process.turbulence_influence_max = 0.15
	process.angular_velocity_min = -60.0
	process.angular_velocity_max = 60.0
	process.color_ramp = _ramp(&"billow", [
		[0.0, Color(1.0, 0.7, 0.25, 0.0)],
		[0.1, Color(1.0, 0.5, 0.1, 0.8)],
		[0.3, Color(0.85, 0.22, 0.04, 0.75)],
		[0.45, Color(0.35, 0.08, 0.03, 0.7)],
		[0.6, Color(0.09, 0.07, 0.06, 0.7)],
		[0.85, Color(0.12, 0.11, 0.11, 0.4)],
		[1.0, Color(0.14, 0.13, 0.13, 0.0)]])
	return process


## Sparks: flung furthest, falling as they cool.
func _ember_process(throw: float, brake: float, cone: float) -> ParticleProcessMaterial:
	var process := _process_base(EMBERS, cone * 1.8)
	process.initial_velocity_min = throw * 0.5
	process.initial_velocity_max = throw * 1.05
	process.damping_min = brake * 0.7
	process.damping_max = brake * 0.9
	process.gravity = Vector3(0, -6.0, 0)
	process.color_ramp = _ramp(&"embers", [
		[0.0, Color(1.0, 0.95, 0.6, 1.0)],
		[0.5, Color(1.0, 0.55, 0.15, 1.0)],
		[1.0, Color(0.8, 0.15, 0.02, 0.0)]])
	return process


## What every part shares: thrown down the emitter's -z from a ball at the jaws, in a cone,
## turned at random and swelling by `kind`'s curve.
func _process_base(kind: Dictionary, cone: float) -> ParticleProcessMaterial:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.35
	process.direction = Vector3(0, 0, -1)
	## Each particle's y laid along the way it flies, which the shader draws its jet along.
	process.particle_flag_align_y = true
	process.spread = cone
	## Fanned out sideways more than up and down: aimed low, a puff would go into the ground
	## short of the target, and over a drop come out of the cliff under it.
	process.flatness = 0.8
	process.gravity = Vector3.ZERO
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.scale_min = 0.8
	process.scale_max = 1.2
	process.scale_curve = _swell(kind)
	return process


## The scale over a puff's life: from small at the jaws, quickly out to its widest, holding,
## and in again a little at the end. Shared by every stream.
func _swell(kind: Dictionary) -> CurveTexture:
	var key := StringName("flame_stream:swell:%.2f:%.2f" % [kind["from"], kind["widest"]])
	return ShaderKeep.resource(key, func() -> Resource:
		var curve := Curve.new()
		curve.max_value = 3.0
		curve.add_point(Vector2(0.0, kind["from"]))
		curve.add_point(Vector2(0.25, float(kind["widest"]) * 0.8))
		curve.add_point(Vector2(0.7, kind["widest"]))
		curve.add_point(Vector2(1.0, float(kind["widest"]) * 0.75))
		var texture := CurveTexture.new()
		texture.curve = curve
		return texture) as CurveTexture


## A colour (and fade) over a puff's life, from [offset, colour] stops. Shared by every stream.
func _ramp(key: StringName, stops: Array) -> GradientTexture1D:
	return ShaderKeep.resource(StringName("flame_stream:ramp:" + key), func() -> Resource:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array()
		gradient.colors = PackedColorArray()
		for stop: Array in stops:
			gradient.add_point(stop[0], stop[1])
		var texture := GradientTexture1D.new()
		texture.gradient = gradient
		return texture) as GradientTexture1D


## A quad `kind`'s size across drawn with the fire's shader, `additive` and stretched by
## `kind` (see dragon_fire.gdshader). Shared by every stream.
func _quad(kind: Dictionary, additive: float) -> QuadMesh:
	var size: float = kind["size"]
	var key := StringName("flame_stream:quad:%.2f:%.2f:%.2f" % [size, additive, kind["stretch"]])
	return ShaderKeep.resource(key, func() -> Resource:
		var material := ShaderMaterial.new()
		material.shader = preload("res://scripts/visual/dragon_fire.gdshader")
		material.set_shader_parameter("noise_texture", _noise())
		material.set_shader_parameter("additive", additive)
		## Embers are sparks: clean bright streaks, no noise to eat them away.
		material.set_shader_parameter("ragged", 0.7 if size > 0.5 else 0.0)
		material.set_shader_parameter("hot_core", 0.35 if additive > 0.5 else 0.1)
		material.set_shader_parameter("intensity", 1.7 if additive > 0.5 else 1.25)
		material.set_shader_parameter("soft_distance", minf(size, 1.2))
		material.set_shader_parameter("quad_size", size)
		material.set_shader_parameter("stretch", kind["stretch"])
		material.set_shader_parameter("slowed_by", kind["stop"])
		var quad := QuadMesh.new()
		quad.size = Vector2.ONE * size
		quad.material = material
		return quad) as QuadMesh


static func _noise() -> NoiseTexture2D:
	return ShaderKeep.resource(&"flame_stream:noise", func() -> Resource:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		noise.frequency = 0.02
		noise.fractal_octaves = 3
		var texture := NoiseTexture2D.new()
		texture.width = 128
		texture.height = 128
		texture.seamless = true
		texture.generate_mipmaps = true
		texture.noise = noise
		return texture) as NoiseTexture2D
