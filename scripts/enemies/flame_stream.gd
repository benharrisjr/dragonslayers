class_name FlameStream
extends Node3D

## A gout of dragon fire, from the mouth to a point on the ground: the flame pack's fire (Vfx),
## thrown as a stream of flames that leave the jaws bright yellow and burn down to dark red as
## they reach the ground. Picture only -- what burns is the FirePatch the dragon lays where it
## lands, and only the host decides what that hurts.

## Seconds a flame takes from the mouth to the ground, and the stream lasts in all.
const FLIGHT := 0.45
const LIFE := 1.3
const AMOUNT := 40
## How big each flame of the stream is drawn.
const SIZE := 1.5

var _mouth: Callable
var _target: Vector3
var _age: float = 0.0
var _particles: CPUParticles3D
var _spread: float = 1.2


## `mouth` is called every frame for where the fire comes from, so it follows a moving head.
## Call once it is in the tree.
func pour(mouth: Callable, target: Vector3, spread: float = 1.2) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	_mouth = mouth
	_target = target
	_spread = spread
	var fire := Vfx.flame(SIZE)
	_particles = fire.get_node("Particles") as CPUParticles3D
	fire.remove_child(_particles)
	fire.free()
	## Aimed rather than rising: thrown at the target, with nothing pulling it up.
	_particles.gravity = Vector3.ZERO
	_particles.emitting = false
	_particles.amount = AMOUNT
	_particles.fixed_fps = 0
	_particles.fract_delta = true
	## A little longer than it takes to land, so a flame is fading as it reaches the ground rather
	## than gone short of it (the pack's flames fade over the last half of their life).
	_particles.lifetime = FLIGHT * 1.35
	_particles.local_coords = false
	add_child(_particles)
	_aim()
	## Only once it is aimed: one thrown before then hung in the air at the mouth.
	_particles.restart()


func _process(delta: float) -> void:
	_age += delta
	if _age > LIFE:
		queue_free()
		return
	if _particles == null:
		return
	_aim()
	if _age > LIFE - FLIGHT:
		_particles.emitting = false


## From the mouth, wherever it is now, at the target, fast enough to reach it in FLIGHT and
## spread to cover `spread` metres round it.
func _aim() -> void:
	var from: Vector3 = _mouth.call() if _mouth.is_valid() else global_position
	global_position = from
	var way := _target - from
	var distance := maxf(way.length(), 0.1)
	_particles.direction = way / distance
	_particles.spread = rad_to_deg(atan(_spread / distance))
	_particles.initial_velocity_min = distance / FLIGHT * 0.9
	_particles.initial_velocity_max = distance / FLIGHT * 1.1
