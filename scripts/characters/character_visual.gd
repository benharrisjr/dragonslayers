class_name CharacterVisual
extends Node3D

## Builds a KayKit character at runtime: mesh, animation player, weapons in hand.
##
## Built in code rather than as four authored .tscn files because the four adventurers and
## every skeleton enemy differ only in which .glb to load and which weapons to hang off the
## rig -- four near-identical scene files would be four places to forget the same fix. The
## animation clips are not in the character files at all; they come from RigAnimations.
##
## The AnimationPlayer is parented to the model's own root because the imported clips address
## bones as "Rig_Medium/Skeleton3D:hips", a path that only resolves from there.

## KayKit adventurers are 2.2-2.6 units tall as authored, which would make them the size of a
## Kenney town tree. 0.75 puts them at roughly 1.8 m in a world where one unit is one metre.
const MODEL_SCALE := 0.75

## How long a clip cross-fades into the next. Long enough to hide the pop between run and idle,
## short enough that an attack still lands on the frame the timing table says it does.
const BLEND_TIME := 0.12

signal action_finished

var animation_player: AnimationPlayer
var skeleton: Skeleton3D

var _model_root: Node3D
var _action_clip: String = ""
var _loop_clip: String = ""
var _loop_speed: float = 1.0
## Where a shield sits on the hand slot so the hand is behind it rather than inside it.
const SHIELD_GRIP := Vector3(0.0, 0.0, 0.2)
## The hand turns a quarter over between hanging at the side and raising a guard, so a shield
## held one way for both is upright in one and on its side in the other. Carried, it is turned
## this far about its face (radians) to stand upright; raised, it is held as the pack made it.
const SHIELD_CARRY_TURN := -PI * 0.5
## How long the shield takes to turn between the two, about as long as the clips' blend.
const SHIELD_TURN_TIME := 0.12

## Counts actions played, so a cut-short action's timer can tell whether it is still the one on.
var _action_serial: int = 0
var _attachments: Dictionary = {}
## Bone name -> the model file hanging off it.
var _held: Dictionary = {}
## The bow, if one is held, and whether it is turned for shooting or for carrying.
var _bow: Node3D
var _bow_aimed: bool = true
## The shield, if one is held, whether it is turned for a raised guard, and the turn under way.
var _shield: Node3D
var _shield_raised: bool = false
var _shield_tween: Tween


## `model_path` is a character .glb; `weapon_paths` maps a bone name (handslot.l / handslot.r)
## to a weapon .gltf.
func build(model_path: String, weapon_paths: Dictionary = {}, extra_scale: float = 1.0) -> bool:
	var packed: PackedScene = load(model_path)
	if packed == null:
		push_error("CharacterVisual: no model at %s" % model_path)
		return false

	_model_root = packed.instantiate() as Node3D
	add_child(_model_root)
	_model_root.scale = Vector3.ONE * (MODEL_SCALE * extra_scale)

	skeleton = _find_skeleton(_model_root)
	if skeleton == null:
		push_error("CharacterVisual: %s has no Skeleton3D" % model_path)
		return false

	animation_player = AnimationPlayer.new()
	animation_player.name = "AnimationPlayer"
	## Default root_node is "..", i.e. the model root -- exactly what the clip track paths
	## expect, so no explicit root_node assignment is needed or wanted here.
	_model_root.add_child(animation_player)
	RigAnimations.attach(animation_player)
	animation_player.animation_finished.connect(_on_animation_finished)

	for bone: String in weapon_paths:
		_attach_to_bone(bone, weapon_paths[bone])
	return true


## Looping locomotion clip. Ignored while an action (an attack, a hit reaction) is playing, so
## walking does not cancel a swing.
func set_loop(clip: String, speed: float = 1.0) -> void:
	if _loop_clip == clip:
		return
	_loop_clip = clip
	_loop_speed = speed
	if _action_clip.is_empty():
		_play(clip, speed, true)


## One-shot clip that owns the body until it finishes -- attacks, hit reactions, death. With a
## `length` (seconds) it lets go of the body that soon instead, blending back to the loop.
func play_action(clip: String, speed: float = 1.0, length: float = 0.0) -> void:
	if animation_player == null or not RigAnimations.has_clip(clip):
		return
	_action_clip = clip
	_action_serial += 1
	_play(clip, speed, false)
	if length > 0.0:
		var serial := _action_serial
		get_tree().create_timer(length).timeout.connect(func() -> void:
			## Only if this is still the action playing: a later one owns the body now.
			if is_instance_valid(self) and serial == _action_serial and _action_clip == clip:
				_on_animation_finished(StringName(clip)))


func stop_action() -> void:
	_action_clip = ""
	if not _loop_clip.is_empty():
		_play(_loop_clip, _loop_speed, true)


func is_acting() -> bool:
	return not _action_clip.is_empty()


## Death poses freeze rather than looping back to idle, so a corpse stays a corpse.
func play_death(clip: String) -> void:
	if animation_player == null or not RigAnimations.has_clip(clip):
		return
	_put_down()
	_action_clip = "death"
	animation_player.play(clip, BLEND_TIME)


func tint(color: Color) -> void:
	## A flat additive tint on every surface, used to mark whose player is whose in a
	## split-screen scrum where four identically-coloured knights would be unreadable.
	for mesh in _find_meshes(_model_root):
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.emission_enabled = true
		material.emission = color * 0.25
		mesh.material_overlay = null
		mesh.set_instance_shader_parameter("tint", color)


## Dyes the character's clothes for an armour level: 0 is their own colours, 1 blue, 2 red
## (cloth_tint.gdshader). Only the body is dyed, not what is held in its hands.
func set_armor_tint(level: int) -> void:
	for mesh in _body_meshes(_model_root):
		for surface in mesh.get_surface_override_material_count():
			if level <= 0:
				mesh.set_surface_override_material(surface, null)
				continue
			var original := mesh.mesh.surface_get_material(surface) as StandardMaterial3D
			if original == null:
				continue
			mesh.set_surface_override_material(surface, CharacterVisual.dyed(original, level))
		if level <= 0:
			ComicLook.apply(mesh)


## Armour colours by level, as hues.
const ARMOR_HUES: Array[float] = [0.0, 0.6, 0.0]

## One dyed material per original material and level, shared by everyone wearing it.
static var _dyed: Dictionary = {}


static func dyed(original: StandardMaterial3D, level: int) -> ShaderMaterial:
	var key := "%d:%d" % [original.get_instance_id(), level]
	if _dyed.has(key):
		return _dyed[key]
	var material := ShaderMaterial.new()
	material.shader = ComicLook.shader_for(preload("res://scripts/characters/cloth_tint.gdshader"))
	material.set_shader_parameter("albedo_texture", original.albedo_texture)
	material.set_shader_parameter("albedo_color", original.albedo_color)
	material.set_shader_parameter("roughness", original.roughness)
	material.set_shader_parameter("metallic", original.metallic)
	material.set_shader_parameter("dye_hue", ARMOR_HUES[clampi(level, 0, ARMOR_HUES.size() - 1)])
	_dyed[key] = material
	return material


func _body_meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node == null or node is BoneAttachment3D:
		return out
	if node is MeshInstance3D:
		out.append(node)
	for child in node.get_children():
		out.append_array(_body_meshes(child))
	return out


func attachment(bone: String) -> Node3D:
	return _attachments.get(bone)


## The model file hanging off `bone`, or "" for an empty hand.
func held_path(bone: String) -> String:
	return _held.get(bone, "")


## Swaps what hangs off `bone` for another model, or for nothing (""): a better sword, a second
## dagger. A hand slot carries it through every clip as it did the old one; on any other bone
## `offset` says where it sits.
func set_held(bone: String, model_path: String, offset: Transform3D = Transform3D.IDENTITY) -> void:
	if skeleton == null or held_path(bone) == model_path:
		return
	if model_path != "" and not ResourceLoader.exists(model_path):
		return
	var old: Node3D = _attachments.get(bone)
	if old != null:
		var holder := old.get_parent()
		holder.get_parent().remove_child(holder)
		holder.queue_free()
		_attachments.erase(bone)
		_held.erase(bone)
	if model_path != "":
		_attach_to_bone(bone, model_path)
		if _attachments.has(bone):
			var weapon: Node3D = _attachments[bone]
			## Off the hands a model is placed as it was made, not as a hand would hold it.
			if offset != Transform3D.IDENTITY:
				weapon.transform = offset


## Everything in the hands at once: bone -> model path. A bone not in `held` is emptied.
func set_arms(held: Dictionary, offsets: Dictionary = {}) -> void:
	for bone: String in _held.keys():
		if not held.has(bone):
			set_held(bone, "")
	for bone: String in held:
		set_held(bone, held[bone], offsets.get(bone, Transform3D.IDENTITY))


## Something just found, held up over the head for `seconds`: the hero stoops to take it out
## (the PickUp clip), then raises it in both hands (OverheadArms), glinting in `glow`. `model` is
## handed over and freed when it is put away.
const PICKUP_CLIP := "general/PickUp"
const PICKUP_SPEED := 1.6
## How far into it the arms go up, and how long they take to go up and to come down.
const RAISE_AT := 0.55
const RAISE_TIME := 0.25

## How far over the top of the hero (hat, helmet, hood) the item floats, and a little forward.
const HOLD_CLEAR := 0.32
const HOLD_FORWARD := 0.12

var _overhead: OverheadArms
## The top of this hero's model, in this node's space: measured once, the first time it is needed.
var _top: float = -INF
var _held_up: Node3D
var _hold_tween: Tween


func show_overhead(model: Node3D, seconds: float, glow: Color = Color.WHITE) -> void:
	if skeleton == null:
		model.free()
		return
	_put_down()
	if _overhead == null:
		_overhead = OverheadArms.new()
		_overhead.name = "OverheadArms"
		skeleton.add_child(_overhead)
	_overhead.influence = 0.0
	_overhead.active = true
	play_action(PICKUP_CLIP, PICKUP_SPEED, RAISE_AT + 0.1)
	_held_up = Node3D.new()
	_held_up.name = "HeldUp"
	_held_up.top_level = true
	_held_up.visible = false
	add_child(_held_up)
	model.scale = Vector3.ONE * 1.3
	_held_up.add_child(model)
	_held_up.add_child(Gem.sparkles(glow))
	_hold_tween = create_tween()
	_hold_tween.tween_interval(RAISE_AT)
	_hold_tween.tween_callback(func() -> void:
		if is_instance_valid(_held_up):
			_held_up.visible = true)
	_hold_tween.tween_property(_overhead, "influence", 1.0, RAISE_TIME) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_hold_tween.tween_interval(maxf(seconds - RAISE_AT - RAISE_TIME * 2.0, 0.1))
	_hold_tween.tween_callback(func() -> void:
		if is_instance_valid(_held_up):
			_held_up.queue_free()
		_held_up = null)
	_hold_tween.tween_property(_overhead, "influence", 0.0, RAISE_TIME)
	_hold_tween.tween_callback(func() -> void: _overhead.active = false)
	set_process(true)


func _model_top() -> float:
	if _top == -INF:
		_top = 1.6
		var highest := -INF
		for mesh in _find_meshes(_model_root):
			var box: AABB = global_transform.affine_inverse() * mesh.global_transform * mesh.get_aabb()
			highest = maxf(highest, box.end.y)
		if highest > -INF:
			_top = highest
	return _top


## Whatever is held up is put away at once (another one found, or the hero struck down).
func _put_down() -> void:
	if _hold_tween != null:
		_hold_tween.kill()
		_hold_tween = null
	if _held_up != null and is_instance_valid(_held_up):
		_held_up.queue_free()
	_held_up = null
	if _overhead != null:
		_overhead.influence = 0.0
		_overhead.active = false


func is_holding_up() -> bool:
	return _held_up != null and is_instance_valid(_held_up)


func _process(delta: float) -> void:
	if not is_holding_up():
		set_process(false)
		return
	## Kept over the head between the raised hands, turning slowly. The heroes' heads are far
	## bigger than their arms are long, so it is held up over the top of the hat, not in the hands.
	_held_up.global_position = to_global(Vector3(0.0, _model_top() + HOLD_CLEAR, HOLD_FORWARD))
	_held_up.rotate_y(delta * 1.8)


## Shows or hides a piece of the character's own model by name: the Archer's quiver.
func set_part_shown(part: String, shown: bool) -> void:
	var node := _model_root.find_child(part, true, false) as Node3D if _model_root != null else null
	if node != null:
		node.visible = shown


## A bow is held upright to shoot, which the shooting clips turn the hand for. In every other
## clip the hand hangs as it would holding a sword, and the bow would lie across the body, so
## it is turned in the grip to point ahead instead.
const BOW_CARRY := Vector3(90.0, 0.0, 0.0)


func _settle_bow(clip: String) -> void:
	if _bow == null or not is_instance_valid(_bow):
		return
	var aimed := clip.begins_with("ranged/")
	if aimed == _bow_aimed:
		return
	_bow_aimed = aimed
	_bow.basis = Basis(Vector3.UP, PI)
	if not aimed:
		_bow.basis = _bow.basis * Basis.from_euler(BOW_CARRY * (PI / 180.0))


static func _is_block_clip(clip: String) -> bool:
	return clip.begins_with("melee/Melee_Block")


## Turns the shield upright for whatever the hand is doing: raised in a guard, or at the side.
func _settle_shield(clip: String) -> void:
	if _shield == null or not is_instance_valid(_shield):
		return
	var raised := _is_block_clip(clip)
	if raised == _shield_raised:
		return
	_shield_raised = raised
	if _shield_tween != null:
		_shield_tween.kill()
	_shield_tween = create_tween()
	_shield_tween.tween_property(_shield, "rotation:z", 0.0 if raised else SHIELD_CARRY_TURN,
			SHIELD_TURN_TIME)


func _play(clip: String, speed: float, looping: bool) -> void:
	if animation_player == null or not RigAnimations.has_clip(clip):
		return
	_settle_bow(clip)
	_settle_shield(clip)
	animation_player.play(clip, BLEND_TIME, speed)
	var anim := animation_player.get_animation(clip)
	if anim != null:
		anim.loop_mode = Animation.LOOP_LINEAR if looping else Animation.LOOP_NONE


func _on_animation_finished(_clip: StringName) -> void:
	if _action_clip.is_empty() or _action_clip == "death":
		return
	_action_clip = ""
	action_finished.emit()
	if not _loop_clip.is_empty():
		_play(_loop_clip, _loop_speed, true)


func _attach_to_bone(bone_name: String, model_path: String) -> void:
	var bone_index := skeleton.find_bone(bone_name)
	if bone_index < 0:
		push_warning("CharacterVisual: rig has no bone '%s'" % bone_name)
		return
	var packed: PackedScene = load(model_path)
	if packed == null:
		return
	var attachment := BoneAttachment3D.new()
	attachment.name = "Attach_" + bone_name
	attachment.bone_name = bone_name
	skeleton.add_child(attachment)
	var weapon := packed.instantiate() as Node3D
	## The kit's bow is modelled with its string on the side the hand slot treats as the front,
	## so held as it comes it points back at the archer. Half a turn about its grip fixes it.
	if model_path.get_file().begins_with("bow"):
		weapon.rotate_y(PI)
		_bow = weapon
		_bow_aimed = true
	## The crossbows are modelled pointing along the slot's side. The shooting clips level the
	## hand slot's x axis at the target, so a quarter turn points the bolt where the arm aims.
	elif model_path.get_file().begins_with("crossbow"):
		weapon.rotate_y(PI * 0.5)
	## The shields are modelled round their middle, face toward +z, so held as they come the fist
	## is buried in the boards. Pushed out along the face, the hand grips the back instead.
	elif model_path.get_file().begins_with("shield"):
		weapon.position = SHIELD_GRIP
		_shield = weapon
		_shield_raised = _is_block_clip(animation_player.current_animation \
				if animation_player != null else "")
		weapon.rotation.z = 0.0 if _shield_raised else SHIELD_CARRY_TURN
	attachment.add_child(weapon)
	_attachments[bone_name] = weapon
	_held[bone_name] = model_path
	if weapon == _bow:
		_bow_aimed = true
		_settle_bow(animation_player.current_animation if animation_player != null else "")


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node
	for child in node.get_children():
		var found := _find_skeleton(child)
		if found != null:
			return found
	return null


func _find_meshes(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		out.append(node)
	for child in node.get_children():
		out.append_array(_find_meshes(child))
	return out
