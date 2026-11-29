class_name Torch
extends Node3D

## A torch on a post beside a path. Its flame burns from dusk to dawn (DayNight). It has no light of
## its own: there are far more torches than a renderer wants lights, so DayNight keeps a few and
## moves them to the torches nearest the players. The flame is the flame pack's (Vfx.flame), and
## only the torches near a player (DayNight.set_near) have its licks of flame: those are particles,
## worked out every frame whether anyone sees them or not. Further off a torch shows only the
## flame's steady core, which costs nothing until it is drawn.

const GROUP := &"torches"
const HEIGHT := 1.9
const FLAME := Vector3(0.0, 2.15, 0.0)
## How big its flame is drawn, and from how far away.
const FLAME_SIZE := 0.7
const FLAME_SEEN := 120.0

var _flame: Node3D
var _lit: bool = false
var _near: bool = false


func _init() -> void:
	add_to_group(GROUP)
	_part(_cylinder(0.07, 0.1, HEIGHT), Color(0.36, 0.23, 0.13), HEIGHT * 0.5)
	_part(_cylinder(0.2, 0.1, 0.22), Color(0.22, 0.2, 0.2), HEIGHT + 0.06)
	_flame = Vfx.flame(FLAME_SIZE)
	_flame.position = Vector3(0.0, HEIGHT + 0.2, 0.0)
	for part in _flame.get_children():
		if part is GeometryInstance3D:
			(part as GeometryInstance3D).visibility_range_end = FLAME_SEEN
	add_child(_flame)
	var body := StaticBody3D.new()
	body.collision_layer = Combatant.LAYER_SCENERY
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var post := CylinderShape3D.new()
	post.radius = 0.15
	post.height = HEIGHT + 2.0
	shape.shape = post
	shape.position.y = HEIGHT * 0.5 - 1.0
	body.add_child(shape)
	add_child(body)
	_show()


func set_lit(on: bool) -> void:
	if on != _lit:
		_lit = on
		_show()


## Whether a player is near enough to see the flame's licks (DayNight decides).
func set_near(on: bool) -> void:
	if on != _near:
		_near = on
		_show()


func is_licking() -> bool:
	return (_flame.get_node("Particles") as CPUParticles3D).emitting


func _show() -> void:
	_flame.visible = _lit
	var particles := _flame.get_node("Particles") as CPUParticles3D
	var licking := _lit and _near
	if licking != particles.emitting:
		particles.emitting = licking
		if licking:
			particles.restart()
	particles.visible = licking


func flame_position() -> Vector3:
	return global_position + FLAME


static func _cylinder(top: float, bottom: float, height: float) -> CylinderMesh:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 6
	mesh.rings = 1
	return mesh


func _part(mesh: Mesh, color: Color, y: float) -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 1.0
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position.y = y
	instance.visibility_range_end = 90.0
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
