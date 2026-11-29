class_name FairyPond
extends Node3D

## A fairy pond: a pool of bright water in a cave, with fairies drifting over it. Anyone who
## wades in is healed to full, as often as they like.
##
## The healing is the host's to give, like every other change to anyone's health; the fairies
## are only lights, and each machine flies its own.

const RADIUS := 2.8
const FAIRIES := 6
## Seconds between looks at who is standing in the water.
const HEAL_EVERY := 0.4
const WATER := Color(0.35, 0.8, 1.0)

var _fairies: Array[MeshInstance3D] = []
var _time := 0.0
var _heal_wait := 0.0


func _ready() -> void:
	add_to_group("fairy_ponds")
	var rim_mesh := CylinderMesh.new()
	rim_mesh.top_radius = RADIUS + 0.35
	rim_mesh.bottom_radius = RADIUS + 0.5
	rim_mesh.height = 0.16
	rim_mesh.radial_segments = 24
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.5, 0.5, 0.56)
	rim_mesh.material = stone
	var rim := MeshInstance3D.new()
	rim.mesh = rim_mesh
	rim.position.y = 0.04
	add_child(rim)
	var pool := CylinderMesh.new()
	pool.top_radius = RADIUS
	pool.bottom_radius = RADIUS
	pool.height = 0.06
	pool.radial_segments = 24
	var water := StandardMaterial3D.new()
	water.albedo_color = WATER
	water.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pool.material = water
	var surface := MeshInstance3D.new()
	surface.mesh = pool
	surface.position.y = 0.12
	add_child(surface)
	var light := OmniLight3D.new()
	light.light_color = WATER
	light.light_energy = 2.2
	light.omni_range = 8.0
	light.position.y = 1.6
	add_child(light)
	## The fairies: small bright lights, each with a pair of wings.
	var body := SphereMesh.new()
	body.radius = 0.1
	body.height = 0.2
	body.radial_segments = 8
	body.rings = 4
	var wing := PrismMesh.new()
	wing.size = Vector3(0.22, 0.26, 0.02)
	for index in FAIRIES:
		var tint := Color.from_hsv(0.82 + 0.1 * (index % 3), 0.35, 1.0)
		var shine := StandardMaterial3D.new()
		shine.albedo_color = tint
		shine.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var fairy := MeshInstance3D.new()
		fairy.mesh = body
		fairy.material_override = shine
		for side in [-1.0, 1.0]:
			var part := MeshInstance3D.new()
			part.mesh = wing
			part.material_override = shine
			part.position = Vector3(side * 0.14, 0.08, 0)
			part.rotation.z = -side * 0.9
			fairy.add_child(part)
		add_child(fairy)
		_fairies.append(fairy)
	_fly()


func _process(delta: float) -> void:
	_time += delta
	_fly()


## Each fairy round the pond at its own height and pace, bobbing.
func _fly() -> void:
	for index in _fairies.size():
		var turn := _time * (0.5 + 0.13 * index) * (1.0 if index % 2 == 0 else -1.0) \
				+ index * TAU / _fairies.size()
		var out := RADIUS * (0.35 + 0.1 * (index % 4))
		_fairies[index].position = Vector3(cos(turn) * out,
				1.1 + 0.35 * sin(_time * 1.7 + index * 1.3) + 0.12 * index, sin(turn) * out)
		_fairies[index].rotation.y = -turn


func _physics_process(delta: float) -> void:
	if not NetworkManager.is_host():
		return
	_heal_wait -= delta
	if _heal_wait > 0.0:
		return
	_heal_wait = HEAL_EVERY
	for pid: int in PlayerRegistry.bodies:
		var body := PlayerRegistry.body_of(pid) as PlayerCharacter
		if body != null and heals(body):
			body.heal(body.max_health - body.health)
			GameSfx.play_at(&"heart", global_position)


## Whether `body` is hurt and standing in the water.
func heals(body: PlayerCharacter) -> bool:
	if body.is_dead or body.health >= body.max_health:
		return false
	var offset := body.global_position - global_position
	return Vector2(offset.x, offset.z).length() < RADIUS and absf(offset.y) < 2.0
