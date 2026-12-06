class_name DayNight
extends Node3D

## The time of day. A day is twenty-four minutes: the sun goes round the world in a circle, twelve
## minutes above the horizon and twelve below, with the moon opposite it. The sky, the haze and the
## ambient light follow; at night it is dim and blue but never black, the torches along the paths
## burn, and a hero carrying a lantern lights the ground round them.
##
## The host keeps the time: it is saved with the world, sent to anyone joining, and sent round now
## and then so no machine drifts. Underground and indoors there is no day: what is in a dungeon, a
## cliff room or a house is on a layer of its own (DUNGEON_LAYER) that the sun and the moon do
## not light, and is lit only by the lamps in it (Dungeon._light_up).

const DAY := 1440.0
## Where in the day a new world starts: a little after sunrise. 0 is sunrise, 0.25 noon, 0.5 sunset.
const MORNING := 0.06
## How high the sun stands at noon.
const NOON_HEIGHT := deg_to_rad(62.0)
## Which way the sun rises.
const EAST := Vector3(0.79, 0.0, 0.61)
const SYNC_EVERY := 20.0
## How strong the lights are, in linear light (the renderer adds them up as amounts of light):
## the sun at noon under a clear sky, the full moon, a torch and a carried lantern after dark.
const SUN_ENERGY := 2.1
const MOON_ENERGY := 0.75
const TORCH_ENERGY := 2.8
const LANTERN_ENERGY := 3.3
## Lights kept for the torches nearest the players, and how far one throws.
const TORCH_LIGHTS := 12
const TORCH_REACH := 11.0
## How near a player a torch's flame has its licks of flame (Torch.set_near).
const TORCH_FLAME_NEAR := 32.0
const TORCH_COLOR := Color(1.0, 0.66, 0.32)
const LANTERN_REACH := 13.0
## The render layer everything underground is on: dungeon light sees only it, the sun never does.
const DUNGEON_LAYER := 1 << 17
## The haze over an open sky (the world's Environment starts with it).
const CLEAR_FOG := 0.0009

## `--time=0.75`: every match starts then; `--freeze-time` keeps it there.
static var forced := -1.0
static var frozen := false

var time := MORNING
## 0 under an open sky, 1 under spring's rain clouds: the sun dimmed and its shadows faint,
## the sky and the haze grey, the light coming from all round instead (set_overcast).
var overcast := 0.0
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var environment: Environment

var _sky: ShaderMaterial
var _lights: Array[OmniLight3D] = []
var _lanterns := {}
var _underground := {}
var _slow := 0.0
var _sync := SYNC_EVERY
var _sky_at := -1.0
var _flicker := 0.0
var _torches_lit := -1


## The way to the sun at a time of day: a circle round the world, rising in the east, tipped so that
## noon is NOON_HEIGHT up. Above the horizon for exactly half of it.
static func sun_direction(at: float) -> Vector3:
	var south := Vector3.UP.cross(EAST).normalized()
	var top := Vector3.UP * sin(NOON_HEIGHT) + south * cos(NOON_HEIGHT)
	return (EAST.normalized() * cos(at * TAU) + top * sin(at * TAU)).normalized()


## 1 in full day, 0 at night, easing through dawn and dusk.
static func daylight(at: float) -> float:
	return smoothstep(-0.1, 0.22, sin(at * TAU))


## The sky's material (sky.gdshader): its clouds and stars ready, the rest set by _apply.
static func make_sky() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://scripts/world/sky.gdshader")
	## As the sky's own clouds were made: soft simplex noise for the one layer, finer Perlin for
	## the other, each seamless so the drifting layers never show a join.
	material.set_shader_parameter("cloud_tex_01", ShaderKeep.texture(&"sky_clouds_01",
			_noise_texture.bind(FastNoiseLite.TYPE_SIMPLEX, 4, 0.01, 6, 512, false)))
	material.set_shader_parameter("cloud_tex_02", ShaderKeep.texture(&"sky_clouds_02",
			_noise_texture.bind(FastNoiseLite.TYPE_PERLIN, 0, 0.01, 8, 512, false)))
	## Stars: the bright middles of small cells, and a faint, slow mottling of the night sky.
	material.set_shader_parameter("night_noise_01", ShaderKeep.texture(&"sky_stars",
			_noise_texture.bind(FastNoiseLite.TYPE_CELLULAR, 1, 0.06, 1, 512, true)))
	material.set_shader_parameter("night_noise_02", ShaderKeep.texture(&"sky_night",
			_noise_texture.bind(FastNoiseLite.TYPE_SIMPLEX_SMOOTH, 2, 0.008, 3, 256, false)))
	return material


static func _noise_texture(type: FastNoiseLite.NoiseType, noise_seed: int, frequency: float,
		octaves: int, size: int, inverted: bool) -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = type
	noise.seed = noise_seed
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	var texture := NoiseTexture2D.new()
	texture.width = size
	texture.height = size
	texture.seamless = true
	texture.seamless_blend_skirt = 0.2
	texture.invert = inverted
	texture.generate_mipmaps = true
	texture.noise = noise
	return texture


func setup(world_environment: Environment, sky: ShaderMaterial) -> void:
	name = "DayNight"
	environment = world_environment
	_sky = sky
	_pick_time()
	sun = _directional("Sun", Color(1.0, 0.96, 0.88))
	moon = _directional("Moon", Color(0.62, 0.74, 1.0))
	for i in TORCH_LIGHTS:
		var light := OmniLight3D.new()
		light.light_color = TORCH_COLOR
		light.omni_range = TORCH_REACH
		light.omni_attenuation = 1.2
		light.visible = false
		light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		add_child(light)
		_lights.append(light)


func _pick_time() -> void:
	time = MORNING
	if forced >= 0.0:
		time = fposmod(forced, 1.0)
	elif NetworkManager.is_host() and GameState.world != null:
		time = GameState.world.time_of_day


## Starts the day again as a world just built would: for a world that has already been running
## behind the title screen (GameWorld.reset_for_play).
func restart() -> void:
	_pick_time()
	_apply(true)


## Once the world is built: what is underground is moved to the layer only its light sees.
func settle() -> void:
	for dungeon in Dungeon.all(get_tree()):
		_put_underground(dungeon, true)
	get_tree().node_added.connect(_on_node_added)
	_apply(true)


func _on_node_added(node: Node) -> void:
	if not node is VisualInstance3D:
		return
	var at := node.get_parent()
	while at != null:
		if at is Dungeon or (at is Combatant and _underground.get(at.get_instance_id(), false)):
			(node as VisualInstance3D).layers = DUNGEON_LAYER
			return
		at = at.get_parent()


func _put_underground(node: Node, on: bool) -> void:
	if node is VisualInstance3D and not node is Light3D:
		var visual := node as VisualInstance3D
		if visual.layers == 1 or visual.layers == DUNGEON_LAYER:
			visual.layers = DUNGEON_LAYER if on else 1
	for child in node.get_children():
		_put_underground(child, on)


## Draws the sky over with cloud, or clears it again.
func set_overcast(amount: float) -> void:
	overcast = clampf(amount, 0.0, 1.0)
	environment.fog_density = lerpf(CLEAR_FOG, CLEAR_FOG * 2.2, overcast)
	## Colours go flatter under a grey sky.
	environment.adjustment_saturation = lerpf(PostProcess.saturation, 1.0 + (PostProcess.saturation - 1.0) * 0.3,
			overcast)
	## Behind the clouds: it still lights the world, but the sky draws no sun disc.
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY if overcast > 0.5 \
			else DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY
	_sky_at = -1.0
	if _sky != null:
		_sky.set_shader_parameter("overcast", overcast)
	_apply(true)


func _directional(light_name: String, color: Color) -> DirectionalLight3D:
	var light := DirectionalLight3D.new()
	light.name = light_name
	light.light_color = color
	light.light_cull_mask = 0xFFFFF & ~DUNGEON_LAYER
	light.shadow_enabled = true
	## Shadows only near the action. The default 100 m covers most of the visible map from a
	## hilltop, and rendering the whole thing into the shadow atlas costs far more than the
	## distant shadows are worth at this art scale.
	light.directional_shadow_max_distance = 70.0
	## Two cascades: the near one, where the players are, gets half the shadow map to itself,
	## so shadows under feet and trees are crisp instead of blocky. It has to reach the ground
	## the overhead camera looks at, which starts 19 m away (PlayerCamera.OVERHEAD_DISTANCE) and
	## runs to about 30 m at the top of the screen: at a quarter of the distance (17.5 m) it
	## held nothing but the air above the hero, and every shadow fell in the coarse far one.
	light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	light.directional_shadow_split_1 = 0.45
	light.directional_shadow_blend_splits = true
	## Pushed off the surfaces casting them. At the defaults the trees' cones shadowed
	## themselves in fine stripes ("acne") across their lit sides.
	light.shadow_bias = 0.08
	light.shadow_normal_bias = 2.5
	light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(light)
	return light


func _process(delta: float) -> void:
	if not frozen and GameState.phase == GameState.Phase.PLAYING:
		time = fposmod(time + delta / DAY, 1.0)
	_flicker += delta
	_slow -= delta
	var slow := _slow <= 0.0
	if slow:
		_slow = 0.25
	_apply(slow)
	if NetworkManager.is_networked() and NetworkManager.is_host():
		_sync -= delta
		if _sync <= 0.0:
			_sync = SYNC_EVERY
			_net_time.rpc(time)


@rpc("authority", "call_remote", "reliable")
func _net_time(at: float) -> void:
	time = at


func _apply(slow: bool) -> void:
	var day := daylight(time)
	var direction := sun_direction(time)
	_aim(sun, direction)
	_aim(moon, -direction)
	var height := direction.y
	## Each fades out on the way to the horizon, so neither snaps off or drags shadows for miles.
	var cloud := overcast
	## Under cloud the sun is a dim, grey glare, its shadows faint, and the rest of its light
	## comes back as the ambient from all round.
	sun.light_energy = SUN_ENERGY * smoothstep(0.0, 0.2, height) * lerpf(1.0, 0.5, cloud)
	var low := 1.0 - smoothstep(0.05, 0.45, height)
	sun.light_color = Color(1.0, 0.96, 0.88).lerp(Color(1.0, 0.62, 0.34), low * (1.0 - cloud * 0.6)) \
			.lerp(Color(0.88, 0.91, 0.95), cloud * 0.7)
	sun.shadow_opacity = lerpf(1.0, 0.4, cloud)
	moon.light_energy = MOON_ENERGY * smoothstep(0.0, 0.2, -height) * lerpf(1.0, 0.5, cloud)
	moon.shadow_opacity = lerpf(1.0, 0.3, cloud)
	sun.visible = height > 0.0
	moon.visible = height < 0.0
	var dusk := clampf(1.0 - absf(height - 0.06) / 0.24, 0.0, 1.0) * (1.0 - cloud * 0.75)
	environment.ambient_light_color = Color(0.3, 0.38, 0.66).lerp(Color(0.64, 0.74, 0.86), day) \
			.lerp(Color(0.26, 0.3, 0.4).lerp(Color(0.74, 0.77, 0.82), day), cloud)
	environment.ambient_light_energy = lerpf(0.36, 0.52, day) + 0.26 * day * cloud
	var haze := Color(0.07, 0.1, 0.2).lerp(Color(0.72, 0.8, 0.88), day) \
			.lerp(Color(0.06, 0.07, 0.1).lerp(Color(0.66, 0.69, 0.73), day), cloud)
	environment.fog_light_color = haze.lerp(Color(0.95, 0.6, 0.42), dusk * 0.5)
	## The sky follows the sun; it is handed over only as the sun visibly moves.
	if _sky != null and absf(time - _sky_at) > 0.0007:
		_sky_at = time
		_sky.set_shader_parameter("sun_direction", direction)
	_light_torches(1.0 - day, slow)
	_light_lanterns(1.0 - day, slow)
	if slow:
		_watch_the_depths()


func _aim(light: DirectionalLight3D, towards: Vector3) -> void:
	light.basis = Basis.looking_at(-towards, Vector3.UP if absf(towards.y) < 0.99 else Vector3.RIGHT)


func _light_torches(night: float, slow: bool) -> void:
	var burning := night > 0.3
	if int(burning) != _torches_lit:
		_torches_lit = int(burning)
		for torch in get_tree().get_nodes_in_group(Torch.GROUP):
			(torch as Torch).set_lit(burning)
	if slow:
		_place_torch_lights(burning)
	for i in _lights.size():
		var waver := 1.0 + 0.1 * sin(_flicker * 9.0 + i * 2.4) + 0.06 * sin(_flicker * 23.0 + i)
		_lights[i].light_energy = TORCH_ENERGY * smoothstep(0.3, 0.8, night) * waver


## The torches nearest any player on this machine, each with one of the lights.
func _place_torch_lights(burning: bool) -> void:
	var near: Array = []
	if burning:
		for torch: Node3D in get_tree().get_nodes_in_group(Torch.GROUP):
			var gap := INF
			for pid in PlayerRegistry.local_pids():
				var body := PlayerRegistry.body_of(pid) as Node3D
				if body != null:
					gap = minf(gap, body.global_position.distance_squared_to(torch.global_position))
			if gap < 70.0 * 70.0:
				near.append([gap, torch])
			(torch as Torch).set_near(gap < TORCH_FLAME_NEAR * TORCH_FLAME_NEAR)
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	## A light stays with its torch while that is still among the nearest, so none jump about.
	var wanted: Array = []
	for entry: Array in near.slice(0, TORCH_LIGHTS):
		wanted.append((entry[1] as Torch).flame_position())
	var free: Array[OmniLight3D] = []
	for light in _lights:
		var kept := -1
		for i in wanted.size():
			if light.visible and light.global_position.distance_squared_to(wanted[i]) < 0.01:
				kept = i
		if kept >= 0:
			wanted.remove_at(kept)
		else:
			light.visible = false
			free.append(light)
	for at: Vector3 in wanted:
		var light: OmniLight3D = free.pop_back()
		light.global_position = at
		light.visible = true


## A hero with a lantern carries its light: after dark, and always underground.
func _light_lanterns(night: float, slow: bool) -> void:
	if slow:
		var carrying := {}
		for body in PlayerRegistry.living_bodies():
			var hero := body as PlayerCharacter
			if hero == null or not hero.has_item(ItemDB.LANTERN):
				continue
			carrying[hero.get_instance_id()] = true
			if not _lanterns.has(hero.get_instance_id()):
				var light := OmniLight3D.new()
				light.name = "LanternLight"
				light.light_color = Color(1.0, 0.78, 0.46)
				light.omni_range = LANTERN_REACH
				light.omni_attenuation = 1.1
				light.position = Vector3(0.0, 2.3, 0.0)
				hero.add_child(light)
				_lanterns[hero.get_instance_id()] = light
		for id: int in _lanterns.keys():
			if carrying.has(id):
				continue
			if is_instance_valid(_lanterns[id]):
				(_lanterns[id] as Node).queue_free()
			_lanterns.erase(id)
	for id: int in _lanterns:
		var light := _lanterns[id] as OmniLight3D if is_instance_valid(_lanterns[id]) else null
		if light == null:
			continue
		var dark := 0.35 if _underground.get(id, false) else smoothstep(0.25, 0.8, night)
		light.visible = dark > 0.01
		light.light_energy = LANTERN_ENERGY * dark * (1.0 + 0.05 * sin(_flicker * 7.0 + id % 10))


## Heroes going down into a dungeon, or coming back, change to the light of where they are.
func _watch_the_depths() -> void:
	for pid: int in PlayerRegistry.bodies:
		var body := PlayerRegistry.body_of(pid) as Node3D
		if body == null:
			continue
		var below := Dungeon.containing(get_tree(), body.global_position) != null
		if below != _underground.get(body.get_instance_id(), false):
			_underground[body.get_instance_id()] = below
			_put_underground(body, below)
