class_name DragonPoser
extends SkeletonModifier3D

## Lays the dragon's own motion over whatever its animation loop is doing.
##
## The model comes with its own loops -- idle, walk, run, flying -- played by its AnimationPlayer.
## Everything else is added here, after the animation has posed the skeleton each frame
## (SkeletonModifier3D runs at exactly that point), as layers the Dragon sets every frame:
##
##   - `clip`: the attack being played (DragonAnimator.sample_lagged), each bone of a chain a
##     little behind the one before it, so a move rolls down the neck and out along the tail;
##   - `look_yaw` / `look_pitch`: the head and neck turned toward who it is watching, spread along
##     the chain, the head taking the most;
##   - `turn_rate`: turning, the chest leans into it and the tail swings out the other way;
##   - `alive`: breathing, the tail's slow swish, and a weight for how much of it shows;
##   - `kick()`: a blow, as a shove to the chest, neck, head and wings that springs back.
##
## Every bone is then carried toward the sum of all of those by a spring, rather than set to it:
## a fast move overshoots and settles, the tail and the wing fingers trail and sway, and nothing
## starts or stops dead. A blow is a kick to the springs' speed, so the flinch and the recovery
## are the springs' own.
##
## Rotations are in the skeleton's own space (head toward +Z, up +Y, the left wing along +X) --
## see DragonAnimator -- each applied about the bone's own joint, and carried round by whatever
## its parents have been turned by.

## How stiff (radians per second of natural frequency) and how damped (1 is no overshoot) each
## part's spring is. The tail and the wing fingers are loose, so they whip and trail; the jaw is
## tight, so it snaps.
const SPRINGS := {
	"neck": Vector2(15.0, 0.7),
	"head": Vector2(17.0, 0.75),
	"jaw": Vector2(30.0, 1.0),
	"tail": Vector2(9.0, 0.32),
	"body": Vector2(14.0, 0.6),
	"wing": Vector2(16.0, 0.5),
	"finger": Vector2(11.0, 0.35),
	"arm": Vector2(20.0, 0.6),
}
## The longest step a spring is worked out over (seconds).
const SPRING_STEP := 0.004
## How far the head and neck turn to look, at most (radians), and how the turn is shared out:
## the base of the neck first, the head the most.
const LOOK_YAW_MAX := 1.1
const LOOK_PITCH_MAX := 0.45
const LOOK_SHARE := [0.12, 0.16, 0.2, 0.22, 0.3]
## Leaning into a turn: radians of chest roll, and of tail swing, per radian a second of turn.
const LEAN := 0.35
const TAIL_SWING := 0.9
## The slow life of a dragon at rest: a breath every BREATH seconds, and the tail's swish.
const BREATH := 3.4
const SWISH := 0.9
## How the folded wings are carried on the ground (degrees): lifted out from the shoulder, and
## tipped back up to lie level along the back. The model's own loops drape them down the flanks,
## through the hind legs and into the ground.
const CARRY_OUT := 15.0
const CARRY_LEVEL := 22.0

var clip: Dictionary = {}
var look_yaw: float = 0.0
var look_pitch: float = 0.0
var turn_rate: float = 0.0
## 1 at rest, less while an attack is playing (the clip has the say), 0 dead.
var alive: float = 1.0
var springy: bool = true
## 1 on the ground, the folded wings held up clear of the body; 0 on the wing, and dead.
var carry: float = 1.0
## The head as it was last posed, everything here included (skeleton space): where the mouth is.
var head_pose := Transform3D.IDENTITY
var head_posed: bool = false

var _ids: Dictionary = {}
var _current: Dictionary = {}
var _speed: Dictionary = {}
var _shift: Vector3 = Vector3.ZERO
var _shift_speed: Vector3 = Vector3.ZERO
var _time: float = 0.0
## How far the wing fingers are fanned (radians), and how fast that is changing.
var _spread: float = 0.0
var _spread_speed: float = 0.0
## How far the wings are unfolded toward their rest (spread flat, face up), 0 to 1.
var _open: float = 0.0
var _wing_bones: Array[int] = []
## Seconds until the next blow shows: a party landing several a second is one flinch, not a fit.
var _kick_wait: float = 0.0


## A blow from `toward` (skeleton space, the way from the dragon to whoever struck), `strength`
## 1 for an ordinary hit: the chest, neck and head are shoved away from it, and the wings flinch.
func kick(toward: Vector3, strength: float = 1.0) -> void:
	if _kick_wait > 0.0:
		return
	_kick_wait = 0.45
	toward.y = 0.0
	if toward.length_squared() < 0.0001:
		toward = Vector3.BACK
	toward = toward.normalized()
	## Turning about this tips the top of a bone away from `toward`.
	var away := toward.cross(Vector3.UP).normalized()
	var shove := {
		DragonAnimator.BODY[0]: 1.4, "Neck0": 0.8, "Neck1": 1.0, "Neck2": 1.1, "Neck3": 1.2,
		DragonAnimator.HEAD: 1.2,
	}
	for bone: String in shove:
		_speed[bone] = (_speed.get(bone, Vector3.ZERO) as Vector3) + away * float(shove[bone]) * strength
	for side in [[DragonAnimator.WING_L, -1.0], [DragonAnimator.WING_R, 1.0]]:
		for bone: String in side[0]:
			_speed[bone] = (_speed.get(bone, Vector3.ZERO) as Vector3) \
					+ Vector3.FORWARD * float(side[1]) * 2.0 * strength
	_spread_speed += 3.0 * strength


func _process_modification() -> void:
	var skeleton := get_skeleton()
	if skeleton == null:
		return
	var delta := clampf(get_process_delta_time(), 0.0, 0.05)
	_time += delta
	_kick_wait = maxf(0.0, _kick_wait - delta)
	_unfold(skeleton, delta)
	var wanted := _wanted()
	## Parents before children, so each bone turns on top of the turn its parent just took.
	var order: Array[int] = []
	for bone: String in DragonAnimator.DRIVEN_BONES:
		var id := _id(skeleton, bone)
		if id >= 0:
			order.append(id)
	order.sort()
	## Each bone's parent as the animation left it, before anything here turned it. A bone's turn
	## is made in that frame, so it is carried round by what its parents do: with the head turned
	## to look at someone, the jaw still opens on its own hinge and the neck still dips along
	## its own length, rather than about the body's axes.
	var before := {}
	for id in order:
		var parent := skeleton.get_bone_parent(id)
		before[id] = skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion() \
				if parent >= 0 else Quaternion.IDENTITY
	for id in order:
		var bone := skeleton.get_bone_name(id)
		var rotation := _settle(bone, wanted.get(bone, Quaternion.IDENTITY), delta)
		if rotation.is_equal_approx(Quaternion.IDENTITY) and not bone in DragonAnimator.UNANIMATED:
			continue
		var parent_turn: Quaternion = before[id]
		## The turn is written in skeleton space; a bone's pose is in its parent's space.
		var local := parent_turn.inverse() * rotation * parent_turn
		## A bone the model's loops never pose (its jaw) keeps whatever it was last given, so it
		## is turned from its rest; turned from where it is, it would turn further every frame.
		var base := skeleton.get_bone_rest(id).basis.get_rotation_quaternion() \
				if bone in DragonAnimator.UNANIMATED else skeleton.get_bone_pose_rotation(id)
		skeleton.set_bone_pose_rotation(id, (local * base).normalized())
	_fan(skeleton, delta)
	## The whole body shifted (a lunge, a crouch), on a spring of its own.
	var shift: Vector3 = clip.get(DragonAnimator.SHIFT, Vector3.ZERO)
	if springy:
		var spring: Vector2 = SPRINGS["body"]
		var steps := _steps(delta)
		for _index in steps:
			_shift_speed += ((shift - _shift) * spring.x * spring.x
					- _shift_speed * 2.0 * spring.y * spring.x) * delta / steps
			_shift += _shift_speed * delta / steps
	else:
		_shift = shift
	var head := _id(skeleton, DragonAnimator.HEAD)
	if head >= 0:
		head_pose = skeleton.get_bone_global_pose(head)
		head_posed = true
	var root := _id(skeleton, DragonAnimator.ROOT)
	if root >= 0 and _shift.length_squared() > 0.000001:
		var parent := skeleton.get_bone_parent(root)
		var parent_basis := skeleton.get_bone_global_pose(parent).basis if parent >= 0 else Basis.IDENTITY
		skeleton.set_bone_pose_position(root, skeleton.get_bone_pose_position(root)
				+ parent_basis.inverse() * _shift)


## The wings unfolded by the clip's OPEN: every wing bone eased from where the loop has it (folded
## down the flank, on the ground) toward its rest, where the wing is spread flat with its face
## up. Done before anything else turns them, so a raise or a beat then swings the open wing.
func _unfold(skeleton: Skeleton3D, delta: float) -> void:
	var wanted := clampf(float(clip.get(DragonAnimator.OPEN, 0.0)), 0.0, 1.0)
	_open = lerpf(_open, wanted, 1.0 - exp(-16.0 * delta)) if springy else wanted
	if _open < 0.002:
		return
	if _wing_bones.is_empty():
		for id in skeleton.get_bone_count():
			if "Wing" in skeleton.get_bone_name(id):
				_wing_bones.append(id)
	for id in _wing_bones:
		skeleton.set_bone_pose_rotation(id, skeleton.get_bone_pose_rotation(id).slerp(
				skeleton.get_bone_rest(id).basis.get_rotation_quaternion(), _open))


## The wing fingers fanned (or closed) by the clip's SPREAD, stirring a little at rest, on a
## loose spring. Turned in the wing's own plane -- found from where the fingers point now -- so
## the same fan works on a folded wing and an open one: the leading finger one way, the trailing
## one the other, the middle one half as far.
func _fan(skeleton: Skeleton3D, delta: float) -> void:
	var wanted := deg_to_rad(float(clip.get(DragonAnimator.SPREAD, 0.0))) \
			+ sin(_time * 1.3) * deg_to_rad(3.0) * alive
	if springy:
		var spring: Vector2 = SPRINGS["finger"]
		var steps := _steps(delta)
		for _index in steps:
			_spread_speed += ((wanted - _spread) * spring.x * spring.x
					- _spread_speed * 2.0 * spring.y * spring.x) * delta / steps
			_spread += _spread_speed * delta / steps
	else:
		_spread = wanted
	if absf(_spread) < 0.0005:
		return
	for fingers: Array in [DragonAnimator.FINGERS_L, DragonAnimator.FINGERS_R]:
		var lead := _pointing(skeleton, fingers[0])
		var trail := _pointing(skeleton, fingers[2])
		var normal := lead.cross(trail)
		if normal.length_squared() < 0.000001:
			continue
		normal = normal.normalized()
		## About lead x trail, a positive turn carries the leading finger toward the trailing one.
		var shares := [-1.0, -0.5, 1.0]
		for index in fingers.size():
			var id := _id(skeleton, fingers[index])
			if id < 0:
				continue
			var turn := Quaternion(normal, _spread * float(shares[index]))
			var parent := skeleton.get_bone_parent(id)
			var parent_turn := skeleton.get_bone_global_pose(parent).basis.get_rotation_quaternion() \
					if parent >= 0 else Quaternion.IDENTITY
			skeleton.set_bone_pose_rotation(id,
					parent_turn.inverse() * turn * parent_turn * skeleton.get_bone_pose_rotation(id))


## Which way finger `bone` points (skeleton space): from its joint to the next joint along it.
func _pointing(skeleton: Skeleton3D, bone: String) -> Vector3:
	var id := _id(skeleton, bone)
	var next := _id(skeleton, bone.replace("Top", "Mid"))
	if id < 0 or next < 0:
		return Vector3.ZERO
	return skeleton.get_bone_global_pose(next).origin - skeleton.get_bone_global_pose(id).origin


## Every layer, summed: bone name -> rotation in skeleton space.
func _wanted() -> Dictionary:
	var out := {}
	for bone: String in clip:
		if clip[bone] is Quaternion:
			out[bone] = clip[bone]
	var layers: Array[Dictionary] = [_carried(), _look(), _lean(), _life()]
	for layer in layers:
		for bone: String in layer:
			out[bone] = (layer[bone] as Quaternion) * (out.get(bone, Quaternion.IDENTITY) as Quaternion)
	return out


func _carried() -> Dictionary:
	var out := {}
	## An unfolded wing is already clear of the body.
	var held := carry * (1.0 - _open)
	if held <= 0.0:
		return out
	var level := Quaternion(Vector3.RIGHT, deg_to_rad(CARRY_LEVEL) * held)
	var lifted := deg_to_rad(CARRY_OUT) * held
	out[DragonAnimator.WING_L[0]] = Quaternion(Vector3.BACK, lifted) * level
	out[DragonAnimator.WING_R[0]] = Quaternion(Vector3.BACK, -lifted) * level
	return out


func _look() -> Dictionary:
	var out := {}
	var yaw := clampf(look_yaw, -LOOK_YAW_MAX, LOOK_YAW_MAX)
	var pitch := clampf(look_pitch, -LOOK_PITCH_MAX, LOOK_PITCH_MAX)
	var bones: Array[String] = DragonAnimator.NECK.duplicate()
	bones.append(DragonAnimator.HEAD)
	for index in bones.size():
		var share: float = LOOK_SHARE[index]
		## Yaw about up, pitch about the dragon's own left-right axis (negative raises it).
		out[bones[index]] = Quaternion(Vector3.UP, yaw * share) * Quaternion(Vector3.RIGHT, -pitch * share)
	return out


func _lean() -> Dictionary:
	var out := {}
	var rate := clampf(turn_rate, -2.0, 2.0)
	## Turning left (positive), the chest rolls into the turn and the tail swings out right.
	out[DragonAnimator.BODY[0]] = Quaternion(Vector3.BACK, -rate * LEAN)
	for index in DragonAnimator.TAIL.size():
		out[DragonAnimator.TAIL[index]] = Quaternion(Vector3.UP, rate * TAIL_SWING * (0.5 + 0.15 * index) / 5.0)
	return out


func _life() -> Dictionary:
	var out := {}
	if alive <= 0.0:
		return out
	var breath := sin(_time * TAU / BREATH)
	## The chest rises on the breath in and the neck lifts with it; the jaw parts a little.
	out[DragonAnimator.BODY[0]] = Quaternion(Vector3.RIGHT, -deg_to_rad(1.6) * breath * alive)
	out["Neck0"] = Quaternion(Vector3.RIGHT, -deg_to_rad(1.2) * breath * alive)
	## A wave travelling down the tail, wider at the tip.
	for index in DragonAnimator.TAIL.size():
		var swing := sin(_time * SWISH * TAU / 3.0 - index * 0.7) * deg_to_rad(3.0 + index * 1.6)
		out[DragonAnimator.TAIL[index]] = Quaternion(Vector3.UP, swing * alive)
	return out


## Carries `bone` toward `target` on its part's spring, and returns where it now is.
func _settle(bone: String, target: Quaternion, delta: float) -> Quaternion:
	if not springy:
		_current[bone] = target
		_speed[bone] = Vector3.ZERO
		return target
	var spring: Vector2 = SPRINGS[DragonAnimator.part_of(bone)]
	var now: Quaternion = _current.get(bone, Quaternion.IDENTITY)
	var speed: Vector3 = _speed.get(bone, Vector3.ZERO)
	## How far, and about what, it still has to turn.
	## In steps short enough for the stiffest spring whatever the frame rate: taken a whole slow
	## frame at a time, a stiff spring overshoots further each step and the bone spins.
	var steps := _steps(delta)
	var step := delta / steps
	for _index in steps:
		var gap := (target * now.inverse()).normalized()
		if gap.w < 0.0:
			gap = -gap
		var off := gap.get_axis() * gap.get_angle() if gap.get_angle() > 0.00001 else Vector3.ZERO
		speed += (off * spring.x * spring.x - speed * 2.0 * spring.y * spring.x) * step
		if speed.length() > 0.00001:
			now = (Quaternion(speed.normalized(), speed.length() * step) * now).normalized()
	_current[bone] = now
	_speed[bone] = speed
	return now


## How many steps to take a frame of `delta` seconds in (see _settle).
func _steps(delta: float) -> int:
	return maxi(1, ceili(delta / SPRING_STEP))


func _id(skeleton: Skeleton3D, bone: String) -> int:
	if not _ids.has(bone):
		_ids[bone] = skeleton.find_bone(bone)
	return _ids[bone]
