class_name DragonAnimator
extends RefCounted

## The dragon's attack poses, as keyframe tables.
##
## The model (MattBas's dragon, art/models/dragon_mattbas.glb) brings its own idle, walk, run and
## flying loops. Its attacks are added on top by DragonPoser from the tables here, and an attack's
## damage lands on the frame its pose says it does: `Dragon.ATTACKS` names a `hit_at` time that is
## read against these same numbers.
##
## Every rotation is written in the skeleton's own space -- the head points along +Z, up is +Y and
## the left wing reaches along +X -- and is added about the bone's own joint. So the tables read
## as intent: "neck up 30 degrees", "left wing down", "tail round to the left", whatever each bone's
## local axes happen to be.
##
## Each key says how the pose arrives at it (`ease`): "smooth" eases in and out, "in" starts slow
## and arrives fast (a strike), "out" starts fast and arrives slow (a wind-up gathering, a
## recovery settling). A key can also shift the whole body (SHIFT: a lunge, a crouch) and fan or
## close the wing fingers (SPREAD, degrees).
##
## Played (sample_lagged), each bone of a chain runs a little ahead of the next one out, so a
## move starts at the shoulders and rolls out along the neck, the tail and the wings rather than
## every bone turning at once -- and the end of the chain (the head, the tail's tip) is the part
## that keeps the clip's own time, so a strike still lands when the table says. DragonPoser's
## springs then carry it through and settle it.

## Bones by part, in the model's names. Several bones per part, so a bend is spread along the
## chain rather than kinking at one joint.
const NECK: Array[String] = ["Neck0", "Neck1", "Neck2", "Neck3"]
const HEAD := "Head"
const JAW := "Jaw"
const TAIL: Array[String] = ["Tail0", "Tail1", "Tail2", "Tail3", "Tail4"]
const BODY: Array[String] = ["UpperBack"]
const WING_L: Array[String] = ["LeftWingTop", "LeftWingBottom"]
const WING_R: Array[String] = ["RightWingTop", "RightWingBottom"]
const ARM_L := "LeftArmTop"
const ARM_R := "RightArmTop"
const FOREARM_L := "LeftArmMid"
const FOREARM_R := "RightArmMid"
## The wing fingers, leading edge first. DragonPoser fans them in the wing's own plane.
const FINGERS_L: Array[String] = ["LeftWingFingerOutTop", "LeftWingFingerMidTop", "LeftWingFingerInTop"]
const FINGERS_R: Array[String] = ["RightWingFingerOutTop", "RightWingFingerMidTop",
		"RightWingFingerInTop"]
## Bones the model's own loops have no track for, so nothing but DragonPoser ever poses them.
const UNANIMATED: Array[String] = ["Jaw"]
## Where the fire comes out, in the skeleton at rest: between the lips, just inside the tip of
## the snout (the snout ends at z 4.24, the lower jaw at 4.13; the jaw's hinge is back at 3.14).
const MOUTH_AT := Vector3(0.0, 1.68, 4.0)
## The bone a SHIFT moves (and everything on it).
const ROOT := "Body"
## Pose keys that are not bones: how far the body is shifted (skeleton units), and how far the
## wing fingers are fanned (degrees, negative closes them).
const SHIFT := "@shift"
const SPREAD := "@spread"
## How far the wings are unfolded (0 as the loop has them, folded on the ground; 1 spread flat,
## face up, as the model was built), which DragonPoser does over every wing bone.
const OPEN := "@open"

## Every bone the poses and DragonPoser's layers turn.
const DRIVEN_BONES: Array[String] = [
	"Neck0", "Neck1", "Neck2", "Neck3", "Head", "Jaw",
	"Tail0", "Tail1", "Tail2", "Tail3", "Tail4",
	"UpperBack", "LeftWingTop", "LeftWingBottom", "RightWingTop", "RightWingBottom",
	"LeftArmTop", "RightArmTop", "LeftArmMid", "RightArmMid",
]
## How far ahead of the clip each bone runs (seconds): the root of a chain the most, its end
## not at all.
const LEAD := {
	"Neck0": 0.08, "Neck1": 0.06, "Neck2": 0.04, "Neck3": 0.02,
	"Tail0": 0.16, "Tail1": 0.12, "Tail2": 0.08, "Tail3": 0.04,
	"UpperBack": 0.1, "LeftWingTop": 0.04, "RightWingTop": 0.04, "LeftArmTop": 0.04,
	"RightArmTop": 0.04,
}
## When the fire comes out of the jaws in each breath clip: the head is down and the jaws wide by
## then. Dragon starts its flame by these.
const BREATH_FIRE_AT := 1.0
const AIR_BREATH_FIRE_AT := 0.55

static var _clips: Dictionary = {}


static func clip(name: String) -> Array:
	if _clips.is_empty():
		_build()
	return _clips.get(name, [])


static func duration(name: String) -> float:
	var frames := clip(name)
	return 0.0 if frames.is_empty() else float(frames[-1]["t"])


static func has(name: String) -> bool:
	if _clips.is_empty():
		_build()
	return _clips.has(name)


## Which of DragonPoser's springs carries `bone`.
static func part_of(bone: String) -> String:
	if bone in NECK:
		return "neck"
	if bone == HEAD:
		return "head"
	if bone == JAW:
		return "jaw"
	if bone in TAIL:
		return "tail"
	if bone in WING_L or bone in WING_R:
		return "wing"
	if bone in [ARM_L, ARM_R, FOREARM_L, FOREARM_R]:
		return "arm"
	return "body"


## The rotations a clip holds at time `t`, every bone at the same moment: bone name ->
## Quaternion in skeleton space.
static func sample(name: String, t: float) -> Dictionary:
	var frames := clip(name)
	var out := {}
	if frames.is_empty():
		return out
	for bone: String in DRIVEN_BONES:
		var turn: Variant = _at(frames, bone, t)
		if turn != null:
			out[bone] = turn
	return out


## As the clip is played: each bone at its own lead ahead of `t` (LEAD), with the clip's flourishes
## (a shudder, a shake) on top, the body's SHIFT and the fingers' SPREAD.
static func sample_lagged(name: String, t: float) -> Dictionary:
	var frames := clip(name)
	var out := {}
	if frames.is_empty():
		return out
	for bone: String in DRIVEN_BONES:
		var own := t + float(LEAD.get(bone, 0.0)) if t > 0.0 else 0.0
		var turn: Variant = _at(frames, bone, own)
		var extra := _flourish(name, bone, own)
		if turn == null and extra == Quaternion.IDENTITY:
			continue
		out[bone] = extra * (turn if turn != null else Quaternion.IDENTITY)
	out[SHIFT] = _at(frames, SHIFT, t)
	out[SPREAD] = _at(frames, SPREAD, t)
	out[OPEN] = _at(frames, OPEN, t)
	return out


## `key` (a bone, SHIFT or SPREAD) at time `t` in `frames`; null for a bone no key turns.
static func _at(frames: Array, key: String, t: float) -> Variant:
	var rest: Variant = Vector3.ZERO if key == SHIFT else 0.0 if key in [SPREAD, OPEN] else Quaternion.IDENTITY
	var from: Dictionary = frames[0]
	var to: Dictionary = frames[0]
	var k := 0.0
	if t >= float(frames[-1]["t"]):
		from = frames[-1]
		to = from
	elif t > float(frames[0]["t"]):
		for i in range(frames.size() - 1):
			var t1: float = frames[i + 1]["t"]
			if t <= t1:
				from = frames[i]
				to = frames[i + 1]
				var t0: float = from["t"]
				k = _ease(String(to.get("ease", "smooth")), (t - t0) / maxf(0.0001, t1 - t0))
				break
	var a: Variant = (from["pose"] as Dictionary).get(key, rest)
	var b: Variant = (to["pose"] as Dictionary).get(key, rest)
	if key == SHIFT:
		return (a as Vector3).lerp(b, k)
	if key in [SPREAD, OPEN]:
		return lerpf(a, b, k)
	if a == Quaternion.IDENTITY and b == Quaternion.IDENTITY:
		return null
	return (a as Quaternion).slerp(b, k)


static func _ease(how: String, k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	match how:
		"in":
			return k * k * k
		"out":
			return 1.0 - pow(1.0 - k, 3.0)
	return smoothstep(0.0, 1.0, k)


## What a clip adds over its keys at `t`: the breath's head trembles a little while it pours;
## the roar shakes the head. The jaws are left to the keys: open is open.
static func _flourish(name: String, bone: String, t: float) -> Quaternion:
	match name:
		"breath", "air_breath":
			var from := BREATH_FIRE_AT if name == "breath" else AIR_BREATH_FIRE_AT
			var to := from + 1.1
			var on := smoothstep(from, from + 0.15, t) * (1.0 - smoothstep(to - 0.2, to, t))
			if on > 0.0 and bone == HEAD:
				return _turn(Vector3.UP, sin(t * 13.0) * 1.2 * on)
		"roar":
			var on := smoothstep(0.55, 0.75, t) * (1.0 - smoothstep(1.2, 1.45, t))
			if on <= 0.0:
				return Quaternion.IDENTITY
			if bone == HEAD:
				return _turn(Vector3.UP, sin(t * 12.0) * 5.0 * on)
			if bone == "Neck3":
				return _turn(Vector3.UP, sin(t * 12.0 - 0.6) * 2.5 * on)
	return Quaternion.IDENTITY


## --- pose vocabulary, in skeleton space -------------------------------------------------------

static func _turn(axis: Vector3, degrees: float) -> Quaternion:
	return Quaternion(axis, deg_to_rad(degrees))


## The neck and head raised by `degrees` in all (negative lowers them), spread along the chain.
static func neck_up(degrees: float, head: float = 0.0) -> Dictionary:
	var out := {}
	for bone in NECK:
		out[bone] = _turn(Vector3.RIGHT, -degrees / NECK.size())
	out[HEAD] = _turn(Vector3.RIGHT, -head)
	return out


## The neck and head turned toward the dragon's left by `degrees` (negative, its right).
static func neck_round(degrees: float) -> Dictionary:
	var out := {}
	for bone in NECK:
		out[bone] = _turn(Vector3.UP, degrees * 0.8 / NECK.size())
	out[HEAD] = _turn(Vector3.UP, degrees * 0.2)
	return out


static func jaw_open(degrees: float) -> Dictionary:
	return {JAW: _turn(Vector3.RIGHT, degrees)}


## Both wings raised by `degrees` at the shoulder and `fold` more at the elbow (negative lowers).
static func wings_up(degrees: float, fold: float = 0.0) -> Dictionary:
	return {
		WING_L[0]: _turn(Vector3.FORWARD, -degrees), WING_R[0]: _turn(Vector3.FORWARD, degrees),
		WING_L[1]: _turn(Vector3.FORWARD, -fold), WING_R[1]: _turn(Vector3.FORWARD, fold),
	}


## The wing fingers fanned by `degrees` (negative closes them).
static func spread(degrees: float) -> Dictionary:
	return {SPREAD: degrees}


## The wings unfolded by `amount`: 0 folded, 1 spread flat with their faces up.
static func open(amount: float) -> Dictionary:
	return {OPEN: amount}


## The tail swung round by `degrees` in all, towards the dragon's left for positive.
static func tail_round(degrees: float) -> Dictionary:
	var out := {}
	for index in TAIL.size():
		## The tip swings further than the root.
		out[TAIL[index]] = _turn(Vector3.UP, -degrees * (0.6 + 0.2 * index) / TAIL.size())
	return out


## The chest reared back (positive) or thrown forward (negative).
static func rear(degrees: float) -> Dictionary:
	return {BODY[0]: _turn(Vector3.RIGHT, -degrees)}


## The chest twisted toward the dragon's left by `degrees`.
static func twist(degrees: float) -> Dictionary:
	return {BODY[0]: _turn(Vector3.UP, degrees)}


## The chest reared by `back` and twisted by `round` at once.
static func rear_twist(back: float, round: float) -> Dictionary:
	return {BODY[0]: _turn(Vector3.UP, round) * _turn(Vector3.RIGHT, -back)}


## A front leg raised forward by `degrees`.
static func arm_up(bone: String, degrees: float) -> Dictionary:
	return {bone: _turn(Vector3.RIGHT, -degrees)}


## The whole body moved by `forward` (toward the head), `up` and `left`, in metres of the
## dragon as it stands in the game.
static func shift(forward: float, up: float = 0.0, left: float = 0.0) -> Dictionary:
	return {SHIFT: Vector3(left, up, forward) / Dragon.MODEL_SCALE}


static func _pose(parts: Array) -> Dictionary:
	var out := {}
	for part: Dictionary in parts:
		out.merge(part, true)
	return out


static func _key(t: float, parts: Array = [], ease: String = "smooth") -> Dictionary:
	return {"t": t, "pose": _pose(parts), "ease": ease}


static func _build() -> void:
	## --- fire breath -------------------------------------------------------------------
	## A dip, then a long rear-back, jaws shut, so a party at range has time to read it and
	## move; then the head comes forward and down, the jaws opening as it does, and is there
	## and wide by BREATH_FIRE_AT, when the fire starts. It holds there, steady, while the cone
	## burns (the damage starts at 1.15), and shuts its jaws as the fire stops (2.1).
	_clips["breath"] = [
		_key(0.0),
		_key(0.25, [neck_up(-8.0, -4.0), rear(-3.0), shift(0.0, -0.1)], "out"),
		_key(0.7, [neck_up(42.0, 22.0), rear(14.0), wings_up(26.0, 12.0), spread(18.0),
				shift(-0.2, 0.08)], "out"),
		_key(0.92, [neck_up(-22.0, -11.0), rear(-7.0), wings_up(6.0), jaw_open(32.0), spread(6.0),
				shift(0.3, -0.05)]),
		_key(1.15, [neck_up(-19.0, -9.0), rear(-5.0), wings_up(8.0), jaw_open(32.0), spread(8.0),
				shift(0.22, -0.03)], "out"),
		_key(2.1, [neck_up(-16.0, -7.0), rear(-3.0), wings_up(9.0), jaw_open(30.0), spread(8.0),
				shift(0.22)]),
		_key(2.4, [neck_up(5.0, 3.0), rear(2.0)], "out"),
		_key(3.0),
	]

	## --- fire from the air -------------------------------------------------------------
	## On the wing: the neck curls down under it, and is there by AIR_BREATH_FIRE_AT, so the
	## flame pours onto the ground below.
	_clips["air_breath"] = [
		_key(0.0),
		_key(0.28, [neck_up(30.0, 10.0), spread(10.0)], "out"),
		_key(0.5, [neck_up(-55.0, -25.0), jaw_open(32.0)]),
		_key(0.7, [neck_up(-50.0, -21.0), jaw_open(32.0)], "out"),
		_key(1.65, [neck_up(-48.0, -20.0), jaw_open(30.0)]),
		_key(1.85, [neck_up(-20.0, -8.0)]),
		_key(2.1),
	]

	## --- claw swipe --------------------------------------------------------------------
	## Weight back first, then rears up and lifts the right forefoot, then rakes down and
	## forward with it, lunging into the blow, and settles.
	_clips["claw"] = [
		_key(0.0),
		_key(0.18, [rear(-4.0), neck_up(-4.0), shift(-0.15, -0.08)], "out"),
		_key(0.45, [rear_twist(22.0, -8.0), neck_up(18.0, 6.0), arm_up(ARM_R, 80.0),
				arm_up(FOREARM_R, 35.0), arm_up(ARM_L, 25.0), wings_up(28.0, 12.0), spread(15.0),
				shift(-0.2, 0.12)], "out"),
		_key(0.68, [rear_twist(-12.0, 10.0), neck_up(-14.0, -6.0), arm_up(ARM_R, -25.0),
				arm_up(FOREARM_R, -15.0), arm_up(ARM_L, 5.0), wings_up(6.0), spread(-4.0),
				shift(0.45, -0.08)], "in"),
		_key(0.86, [rear_twist(-8.0, 6.0), neck_up(-8.0, -3.0), arm_up(ARM_R, -15.0),
				arm_up(FOREARM_R, -8.0), wings_up(8.0), shift(0.35, -0.04)], "out"),
		_key(1.3),
	]

	## --- tail sweep --------------------------------------------------------------------
	## Coils the tail round to one side, looking back over that shoulder at it, then whips it
	## through the arc behind, the chest twisting with it. The wind-up is long and obvious on
	## purpose: this is the attack that throws people off the mountain.
	_clips["tail_sweep"] = [
		_key(0.0),
		_key(0.85, [tail_round(75.0), twist(-12.0), neck_round(28.0), neck_up(6.0),
				shift(0.0, -0.06, -0.1)], "out"),
		_key(1.15, [tail_round(-90.0), twist(14.0), neck_round(-16.0), shift(0.0, 0.0, 0.12)], "in"),
		_key(1.36, [tail_round(-70.0), twist(9.0), neck_round(-10.0), shift(0.0, 0.0, 0.08)], "out"),
		_key(1.9),
	]

	## --- wing beat ---------------------------------------------------------------------
	## A crouch, both wings up and fanned, and then driven down hard, the body rising off the
	## beat. Short: it is the answer to melee crowding in.
	_clips["wing_flap"] = [
		_key(0.0),
		_key(0.18, [wings_up(-6.0), rear(-4.0), open(0.25), shift(0.0, -0.15)], "out"),
		_key(0.5, [wings_up(50.0, 16.0), rear(12.0), neck_up(10.0, 6.0), open(1.0), spread(10.0),
				shift(0.0, 0.12)], "out"),
		_key(0.68, [wings_up(-16.0, -6.0), rear(-8.0), neck_up(-6.0), open(1.0), spread(-4.0),
				shift(0.0, -0.12)], "in"),
		_key(0.86, [wings_up(-8.0, -3.0), rear(-4.0), open(0.8), shift(0.0, -0.04)], "out"),
		_key(1.35),
	]

	## --- roar --------------------------------------------------------------------------
	## No damage. Played on aggro and when enraged, so the party always knows the state changed.
	## A dip to gather itself, then up, wings flung wide, the head shaking as it bellows.
	_clips["roar"] = [
		_key(0.0),
		_key(0.25, [neck_up(-10.0, -6.0), rear(-3.0), shift(0.0, -0.08)], "out"),
		_key(0.55, [neck_up(48.0, 26.0), jaw_open(38.0), wings_up(44.0, 22.0), rear(12.0),
				spread(25.0), shift(-0.1, 0.1)], "out"),
		_key(1.4, [neck_up(40.0, 20.0), jaw_open(32.0), wings_up(36.0, 16.0), rear(9.0),
				spread(20.0), shift(-0.08, 0.08)]),
		_key(2.1),
	]

	## --- death -------------------------------------------------------------------------
	## Rears up once, then slumps: head down, wings fallen and folding. Ends held, so the corpse
	## stays down.
	_clips["death"] = [
		_key(0.0),
		_key(0.6, [neck_up(40.0, 20.0), jaw_open(30.0), wings_up(30.0, 15.0), spread(15.0)], "out"),
		_key(2.2, [neck_up(-60.0, -20.0), jaw_open(15.0), wings_up(-40.0, -30.0), rear(-12.0),
				tail_round(25.0), spread(-25.0), shift(0.0, -0.25)], "in"),
	]
