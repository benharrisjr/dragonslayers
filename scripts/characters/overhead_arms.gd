class_name OverheadArms
extends SkeletonModifier3D

## Both arms raised up in a V beside the head, laid over whatever clip is playing: how a hero
## shows off something just found (which floats over their head, CharacterVisual.show_overhead). The rig's clips have nothing like it (Cheering raises one fist),
## so it is posed here instead, after the animation each frame. `influence` blends it in and out.
##
## Each upper arm is turned, from wherever the clip has it, to point up and a little in over the
## head; the forearms and hands go back to their rest, which is straight along the upper arm.
## Rig_Medium's bones point down their +y axis, and its left arm is on +x.

## Where the arms point, in the skeleton's space: up, out to the side by this much, and forward
## by this much. The heroes' heads are big: arms straight up over the middle would put the hands
## inside the helmet, so they go up in a V either side of it instead.
const OUTWARD := 0.22
const FORWARD := 0.28

var _upper: Array[int] = []
var _rest_below: Array[int] = []


func _ready() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	for side in ["l", "r"]:
		_upper.append(skeleton.find_bone("upperarm." + side))
		_rest_below.append(skeleton.find_bone("lowerarm." + side))
		_rest_below.append(skeleton.find_bone("hand." + side))


## (Godot 4.6 calls this one; the older `_process_modification` is no longer called.)
func _process_modification_with_delta(_delta: float) -> void:
	var skeleton := get_skeleton()
	if skeleton == null or _upper.is_empty():
		return
	for index in _upper.size():
		var bone := _upper[index]
		if bone < 0:
			continue
		var side := 1.0 if skeleton.get_bone_global_rest(bone).origin.x > 0.0 else -1.0
		var wanted := Vector3(side * OUTWARD, 1.0, FORWARD).normalized()
		var parent := skeleton.get_bone_parent(bone)
		var parent_basis := skeleton.get_bone_global_pose(parent).basis.orthonormalized() \
				if parent >= 0 else Basis.IDENTITY
		var current := skeleton.get_bone_pose_rotation(bone)
		var along := (Basis(current) * Vector3.UP).normalized()
		var toward := (parent_basis.inverse() * wanted).normalized()
		skeleton.set_bone_pose_rotation(bone, (Quaternion(along, toward) * current).normalized())
	for bone in _rest_below:
		if bone >= 0:
			skeleton.set_bone_pose_rotation(bone, skeleton.get_bone_rest(bone).basis.get_rotation_quaternion())
