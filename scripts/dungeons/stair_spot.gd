@tool
class_name StairSpot
extends Marker3D

## A flight of stairs up to a floor one tier higher (DungeonKit.TIER): its foot here, climbing
## away down its own -z, `run` long and `width` wide, to a landing level with the floor above.
## The kit's long stairs stretched to fit, over a slope that is what is actually walked on.
##
## Put one in the room beside a room laid a tier up (its floor box raised by TIER), with
## its top at that room's doorway. Not in the woods: trees do not have upstairs.

const MODEL := "stairs_long"
## The kit's piece: how wide, how high to its top step and how long; and how much of that length
## is the flat landing at the top.
const MODEL_SIZE := Vector3(5.0, 4.0, 8.0)
const MODEL_LANDING := 1.0

@export var width: float = 3.4
@export var rise: float = DungeonKit.TIER
@export var run: float = 6.4

var _built: Node3D


func _ready() -> void:
	if _built != null:
		return
	_built = Node3D.new()
	_built.name = "Stairs"
	add_child(_built, false, Node.INTERNAL_MODE_FRONT)
	var model := KayKit.put(_built, KayKit.dungeon(MODEL), Vector3(0, 0, -run))
	if model != null:
		model.scale = Vector3(width / MODEL_SIZE.x, rise / MODEL_SIZE.y, run / MODEL_SIZE.z)
	var body := StaticBody3D.new()
	body.collision_layer = Combatant.LAYER_WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var slope := ConvexPolygonShape3D.new()
	var landing := run * MODEL_LANDING / MODEL_SIZE.z
	var points := PackedVector3Array()
	for side: float in [-0.5, 0.5]:
		var x := width * side
		points.append_array([Vector3(x, 0, 0), Vector3(x, rise, -(run - landing)),
				Vector3(x, rise, -run), Vector3(x, 0, -run)])
	slope.points = points
	shape.shape = slope
	body.add_child(shape)
	_built.add_child(body)


## How high the stairs are under `at` (in the world), over their foot: 0 off the bottom, `rise`
## on the landing.
func height_at(at: Vector3) -> float:
	var local := to_local(at)
	var landing := run * MODEL_LANDING / MODEL_SIZE.z
	return clampf(-local.z / (run - landing), 0.0, 1.0) * rise
