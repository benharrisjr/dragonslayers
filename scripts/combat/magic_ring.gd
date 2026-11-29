class_name MagicRing
extends Node3D

## The mage's charged spell, as everyone sees it: the elemental magic pack's ring of fire (Vfx.area)
## in the spell's colour, bursting outwards from the mage to the spell's full reach, burning there
## a moment and dying down. Picture only -- the host resolves what it catches (a NOVA through
## AbilityRunner) when the wind-up ends, which is when the ring is set off here.

const EXPAND := 0.35
## How long it burns at full reach before it dies down, and how long dying down takes (the
## pack's own "close").
const HOLD := 0.25
const CLOSE := 0.7
## How big it starts, as a share of its full reach.
const START := 0.15

var _radius: float = 6.5
var _age: float = 0.0
var _delay: float = 0.0
var _ring: Node3D
var _closing: bool = false


func burst(caster: Node3D, radius: float, colour: Color, delay: float) -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	top_level = true
	global_position = caster.global_position + Vector3.UP * 0.05
	_radius = radius
	_delay = delay
	var colours: Array[Color] = [colour.lightened(0.55), colour, colour.darkened(0.45)]
	_ring = Vfx.area(colours, Vfx.AREA_RADIUS)
	_ring.visible = false
	add_child(_ring)


func _process(delta: float) -> void:
	_age += delta
	var t := _age - _delay
	if t < 0.0 or _ring == null:
		return
	if not _ring.visible:
		_ring.visible = true
		_ring.call("open")
	if t > EXPAND + HOLD + CLOSE:
		queue_free()
		return
	if t > EXPAND + HOLD and not _closing:
		_closing = true
		_ring.call("close")
	var grow := clampf(t / EXPAND, 0.0, 1.0)
	var size := lerpf(START, 1.0, 1.0 - pow(1.0 - grow, 3.0)) * _radius / Vfx.AREA_RADIUS
	_ring.scale = Vector3(size, 1.0, size)
