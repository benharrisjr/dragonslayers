class_name PostProcess
extends RefCounted

## The picture's finish: a colour grade (saturation and colour temperature) over every view, and
## depth of field on each player's pane.
##
## The grade is the Environment's own adjustments -- saturation, and the temperature as a
## per-channel curve in its colour correction -- so it is applied once, after everything has
## been drawn, and costs one pass.
##
## The depth of field is the game's own rather than the renderer's: each pane's camera carries a
## quad in front of it that blurs what is behind it by how far each pixel is from the player
## (depth_of_field.gdshader). It is on that pane's own marker layer, so no other pane's camera
## sees it. It is drawn first of the see-through things, so water, flames and sparkles are
## drawn over the blurred scene, sharp, rather than lost from it.
##
## In the summer the same quad makes the distance shimmer in the heat, and a second, added over
## everything, throws the sun's glare across the picture when it is in view (lens_flare.gdshader).
## Both follow the daylight, and are off underground (PlayerCamera).
##
## `--saturation=1.3`, `--temperature=0.1` (-1 cold to 1 warm, 0 neutral) and `--no-dof` change
## them for a run.

const DOF_SHADER := "res://scripts/visual/depth_of_field.gdshader"
const FLARE_SHADER := "res://scripts/visual/lens_flare.gdshader"

static var saturation := 1.3
static var contrast := 1.06
static var temperature := 0.1
static var depth_of_field := true
static var lens_flare := true


## Whether the renderer lights in linear light (Forward+ and Mobile), where a mesh's vertex
## colours, picked as they look on screen, have to be marked as such; false on the Compatibility
## renderer, which takes them that way already.
static func linear_light() -> bool:
	return RenderingServer.get_current_rendering_method() != "gl_compatibility"


## How far each channel is scaled at a temperature: warm takes blue and a little green out,
## cold takes red and a little green out. Nothing is raised, so nothing bright clips.
static func temperature_gains(t: float) -> Vector3:
	t = clampf(t, -1.0, 1.0)
	if t >= 0.0:
		return Vector3(1.0, 1.0 - 0.08 * t, 1.0 - 0.3 * t)
	return Vector3(1.0 + 0.3 * t, 1.0 + 0.06 * t, 1.0)


## The colour correction curve for a temperature: 256 steps, each channel scaled on its own.
static func temperature_curve(t: float) -> ImageTexture:
	var gains := temperature_gains(t)
	var image := Image.create(256, 1, false, Image.FORMAT_RGB8)
	for step in 256:
		var v := step / 255.0
		image.set_pixel(step, 0, Color(v * gains.x, v * gains.y, v * gains.z))
	return ImageTexture.create_from_image(image)


## Glow round whatever is brighter than anything the sun lights: flames, sparks, spells, gems.
## Lit ground and snow stay under the threshold, so daylight does not bloom. Kept faint: at
## 0.7 intensity over a 1.35 threshold the dragon's breath washed out half the screen. Off on
## slow machines.
const GLOW_THRESHOLD := 1.6
static var glow := true


static func add_glow(environment: Environment) -> void:
	environment.glow_enabled = glow and not GraphicsQuality.is_low()
	environment.glow_hdr_threshold = GLOW_THRESHOLD
	environment.glow_hdr_scale = 1.0
	environment.glow_intensity = 0.4
	environment.glow_strength = 1.0
	environment.glow_bloom = 0.0
	environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN


## Puts the grade on `environment`. `boost` multiplies the saturation (a dungeon's is its own).
static func grade(environment: Environment, boost: float = 1.0) -> void:
	add_glow(environment)
	environment.adjustment_enabled = true
	environment.adjustment_saturation = saturation * boost
	environment.adjustment_contrast = contrast
	environment.adjustment_color_correction = temperature_curve(temperature) \
			if absf(temperature) > 0.001 else null


## The depth of field quad for a pane's `camera`, seen by that camera alone (its slot's marker
## layer); null when it is turned off or the machine is a slow one.
static func attach_depth_of_field(camera: Camera3D, slot: int) -> MeshInstance3D:
	if not depth_of_field or GraphicsQuality.is_low() or not ResourceLoader.exists(DOF_SHADER):
		return null
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var material := ShaderMaterial.new()
	material.shader = load(DOF_SHADER)
	## First of the see-through things to be drawn (see above).
	material.render_priority = Material.RENDER_PRIORITY_MIN
	var instance := MeshInstance3D.new()
	instance.name = "DepthOfField"
	instance.mesh = quad
	instance.material_override = material
	instance.layers = 1 << (TargetingService.FIRST_MARKER_LAYER + slot)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	## It covers the screen whatever its box says: never culled.
	instance.extra_cull_margin = 16384.0
	instance.position = Vector3(0.0, 0.0, -1.0)
	camera.add_child(instance)
	return instance


## The sun's glare for a pane's `camera`, seen by that camera alone; null outside the summer.
static func attach_lens_flare(camera: Camera3D, slot: int) -> MeshInstance3D:
	if not lens_flare or Season.current != Season.Kind.SUMMER or not ResourceLoader.exists(FLARE_SHADER):
		return null
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	var material := ShaderMaterial.new()
	material.shader = load(FLARE_SHADER)
	## Last of all, over the water and the flames too.
	material.render_priority = Material.RENDER_PRIORITY_MAX
	var instance := MeshInstance3D.new()
	instance.name = "LensFlare"
	instance.mesh = quad
	instance.material_override = material
	instance.layers = 1 << (TargetingService.FIRST_MARKER_LAYER + slot)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.extra_cull_margin = 16384.0
	instance.position = Vector3(0.0, 0.0, -1.0)
	camera.add_child(instance)
	return instance
