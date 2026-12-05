class_name FloorSwitch
extends Node3D

## A stone plate let into a room's floor (RoomPuzzle.Kind.SWITCH), hidden at first under a pot to
## be picked up or a block to be pushed off it. Stepping on it once it is uncovered gives up the
## room's chest; it stays down after.

const SIZE := 1.1
const SINK := 0.07
const STONE := Color(0.5, 0.46, 0.42)
const TRIM := Color(0.95, 0.75, 0.25)

var pressed: bool = false

var _plate: MeshInstance3D
var _rune: StandardMaterial3D


func _init() -> void:
	name = "Switch"
	var stone := StandardMaterial3D.new()
	stone.albedo_color = STONE
	stone.roughness = 0.85
	var rim := BoxMesh.new()
	rim.size = Vector3(SIZE + 0.3, 0.05, SIZE + 0.3)
	rim.material = stone
	var frame := MeshInstance3D.new()
	frame.name = "Rim"
	frame.mesh = rim
	frame.position.y = 0.025
	add_child(frame)
	_rune = StandardMaterial3D.new()
	_rune.albedo_color = TRIM
	_rune.metallic = 0.5
	_rune.roughness = 0.4
	var top := BoxMesh.new()
	top.size = Vector3(SIZE, 0.12, SIZE)
	top.material = _rune
	_plate = MeshInstance3D.new()
	_plate.name = "Plate"
	_plate.mesh = top
	_plate.position.y = 0.09
	add_child(_plate)
	set_meta("dress_keep", 2.6)


## Whether `at` (a body's feet) is standing on it.
func under(at: Vector3) -> bool:
	var offset := at - global_position
	return absf(offset.y) < 1.0 and absf(offset.x) < SIZE * 0.6 and absf(offset.z) < SIZE * 0.6


## Pressed down: sunk into the floor and glowing.
func press(quietly: bool = false) -> void:
	if pressed:
		return
	pressed = true
	_plate.position.y = 0.09 - SINK
	_rune.emission_enabled = true
	_rune.emission = TRIM
	_rune.emission_energy_multiplier = 0.8
	if not quietly:
		GameSfx.play_at(&"hook_grab", global_position)
