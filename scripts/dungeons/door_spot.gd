@tool
class_name DoorSpot
extends Marker3D

## The way out of a dungeon: a door set against a wall, facing into the room down its local +z.
## Walking into it goes back up to where the dungeon was entered; nothing is pressed.

const MODEL := "res://art/kenney_modular-dungeon-kit_1/Models/GLB format/gate-door.glb"
const MODEL_SCALE := 0.62

## Set before it goes into the tree: no door of its own, for a wall that already has one in it
## (HouseRoom).
var bare: bool = false
var _built: Node3D


func _ready() -> void:
	if _built != null or bare:
		return
	_built = Node3D.new()
	_built.name = "DoorModel"
	add_child(_built, false, Node.INTERNAL_MODE_FRONT)
	var packed := load(MODEL) as PackedScene
	if packed != null:
		var model := packed.instantiate() as Node3D
		model.scale = Vector3.ONE * MODEL_SCALE
		_built.add_child(model)
	var dark := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.9, 2.4, 0.1)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.02, 0.02, 0.03)
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	box.material = material
	dark.mesh = box
	dark.position = Vector3(0, 1.2, -0.1)
	_built.add_child(dark)
	if Engine.is_editor_hint():
		return


## How far to either side of its middle the doorway reaches, and how far out from the wall a
## body is through it.
const HALF_WIDTH := 0.95
const REACH := 0.75


## A spot in the doorway: standing there is going through.
func door_position() -> Vector3:
	return to_global(Vector3(0, 0.3, 0.55))


## Whether a body at `at` has walked into the doorway.
func walked_into(at: Vector3) -> bool:
	var local := to_local(at)
	return absf(local.x) <= HALF_WIDTH and local.z <= REACH and local.z > -1.0 \
			and local.y > -1.0 and local.y < 2.6
