class_name ItemDB
extends RefCounted

## The gear a player can hold.
##
## Each hero starts with their own weapon -- the Knight with a sword and a shield -- and keeps it
## for good (ArchetypeDB). The rest is found in the large chests, and is dropped on death for
## whoever gets to it first.
##
## Three kinds. The weapon and the shield are always on their own buttons. Usable equipment --
## hookshot, lantern, power glove, bug net, fan -- shares the third button, so which one is equipped is a choice made in
## the gear panel. Static equipment -- feather, boots -- simply works while you hold it: no
## feather, no jump; no boots, no dash.

const SWORD := &"sword"
const SHIELD := &"shield"
## The other heroes' weapons. Each hero starts with their own (ArchetypeDB) and it goes on the
## first button, where the Knight's sword is.
const AXE := &"axe"
const DAGGER := &"dagger"
const STAFF := &"staff"
const BOW := &"bow"
const HOOKSHOT := &"hookshot"
const FEATHER := &"feather"
const BOOTS := &"boots"
const LANTERN := &"lantern"
const GLOVE := &"glove"
const NET := &"net"
const FAN := &"fan"
## Not gear: a heart container is used up the moment it is taken, and makes the health bar one
## heart longer for good.
const HEART := &"heart"
const MIRROR := &"mirror"
const BOOMERANG := &"boomerang"
## Not gear either: each one taken raises the wearer's armour a level, for good (see MAX_ARMOR).
const ARMOR := &"armor"
const RAFT := &"raft"
## Found in the dungeons: bombs (also sold in town) open the cracked wall in the plains, and the
## flippers let you swim the lake and the sea and dive to the lake's bed.
const BOMB := &"bomb"
const FLIPPERS := &"flippers"
## Not gear either: a better weapon, or a better thing for the other hand, for whoever takes it.
## Each one taken raises that level for good, and what the hero carries changes to match (ARMS).
## The ids are from when only the Knight had any; they are what saved worlds and the wire know.
const SWORD_UP := &"sword_up"
const SHIELD_UP := &"shield_up"
## The Barbarian's mug, which comes with their off-hand upgrade and goes on the second button,
## where the Knight's shield is. A drink makes them faster and their blows heavier for a while,
## and makes every hit they take heavier too; then the mug is empty until it has refilled.
const MUG := &"mug"
## Heavy boots: whoever wears them keeps their feet. No blow, gust or shove moves them, and the
## wind over a dungeon's chasm (RoomFloor) does not blow them off its bridge. Sold in town.
const IRON_BOOTS := &"iron_boots"
## How long a drink lasts, and how long from one drink until the mug is full again (seconds).
const MUG_TIME := 8.0
const MUG_REFILL := 20.0
## What a drink does: walking speed times this, this many more points on every hit landed, and
## this many more on every hit taken (before armour).
const MUG_SPEED := 1.35
const MUG_DAMAGE := 1
const MUG_HURT := 1

## Display order in the gear panel, and the numbering used when an item id crosses the wire.
## New items go on the end: the numbering is what item pickups send between machines.
const ORDER: Array[StringName] = [SWORD, SHIELD, HOOKSHOT, FEATHER, BOOTS, LANTERN, GLOVE, NET, FAN,
		HEART, MIRROR, AXE, DAGGER, STAFF, BOW, BOOMERANG, ARMOR, RAFT, BOMB, FLIPPERS,
		SWORD_UP, SHIELD_UP, MUG, IRON_BOOTS]
## A weapon goes on the first button and fires its hero's attack.
const WEAPONS: Array[StringName] = [SWORD, AXE, DAGGER, STAFF, BOW]
## What the large chests hold, handed out in turn so a map has a few of each.
const CHEST_CYCLE: Array[StringName] = [FEATHER, BOOTS, HOOKSHOT, RAFT, BOOMERANG, ARMOR, LANTERN,
		GLOVE, FAN, HEART, NET, SWORD_UP, SHIELD_UP]

## Shown in the gear panel, in this order: the things to equip, then the things that just work.
const USABLE: Array[StringName] = [HOOKSHOT, BOOMERANG, LANTERN, GLOVE, NET, FAN, BOMB]
const STATIC: Array[StringName] = [BOOTS, FEATHER, MIRROR, RAFT, FLIPPERS, IRON_BOOTS]

## What the shop in town has on its shelves (Shop.Kind.STORE), and what each costs in gems, out
## of the party's purse. Laid out along the shelves in this order, Shop.COLUMNS to a row.
const SHOP_STOCK: Array[StringName] = [HEART, MIRROR, BOOMERANG, GLOVE, FAN, BOOTS, LANTERN,
		HOOKSHOT, ARMOR, RAFT, BOMB, SWORD_UP, SHIELD_UP, IRON_BOOTS]
## What the Bug Collector sells (Shop.Kind.COLLECTOR): the net the bugs are caught with.
const COLLECTOR_STOCK: Array[StringName] = [NET]
const _PRICES: Dictionary = {NET: 10, HEART: 40, MIRROR: 30, BOOMERANG: 40, GLOVE: 40, FAN: 40,
	BOOTS: 50, LANTERN: 50, HOOKSHOT: 60, ARMOR: 100, RAFT: 50, BOMB: 60, SWORD_UP: 100,
	SHIELD_UP: 80, IRON_BOOTS: 60}
## What the Bug Collector pays for a bug, in gems.
const BUG_VALUE := 5
## A heart container adds one heart, up to this many.
const MAX_HEARTS := 8
## Armour levels: 0 takes full damage, 1 half, 2 a quarter. Out of four quarters of a point.
const MAX_ARMOR := 2
const ARMOR_QUARTERS: Array[int] = [4, 2, 1]

## What a hero carries, and what each upgrade makes of it. Every hero has two lines, the weapon
## and the other hand, each a list from what they start with up (ARMS, below).
##
## A weapon: the model in the hand ("bone", the right unless it says), what it is called, the
## points a hit takes off, and how much further it reaches (in metres). It can also put a
## "second" model somewhere else, fly its shots faster ("speed"), and give an attack another
## clip ("clips": the attack's id to [clip, speed]), so a weapon held another way is swung
## another way.
const SWORDS: Array[Dictionary] = [
	{"model": "sword_1handed.gltf", "name": "Sword", "damage": 1, "reach": 0.0},
	{"model": "sword_2handed.gltf", "name": "Greatsword", "damage": 2, "reach": 0.6},
	{"model": "sword_2handed_color.gltf", "name": "Royal Greatsword", "damage": 3, "reach": 0.9},
]
## The Barbarian's hand axe is chopped with one hand; the great axe takes both.
const AXES: Array[Dictionary] = [
	{"model": "axe_1handed.gltf", "name": "Hand Axe", "damage": 1, "reach": 0.0},
	{"model": "axe_2handed.gltf", "name": "Great Axe", "damage": 2, "reach": 0.5,
		"clips": {&"axe_cleave": ["melee/Melee_2H_Attack_Chop", 2.2]}},
]
## The Thief's second dagger goes in the other hand, and both stab together.
const DAGGERS: Array[Dictionary] = [
	{"model": "dagger.gltf", "name": "Dagger", "damage": 1, "reach": 0.0},
	{"model": "dagger.gltf", "name": "Twin Daggers", "damage": 2, "reach": 0.2,
		"second": {"handslot.l": "dagger.gltf"},
		"clips": {&"dagger_stab": ["melee/Melee_Dualwield_Attack_Stab", 1.7]}},
]
const WANDS: Array[Dictionary] = [
	{"model": "wand.gltf", "name": "Wand", "damage": 1, "reach": 0.0},
	{"model": "staff.gltf", "name": "Staff", "damage": 2, "reach": 6.0, "speed": 4.0},
]
## The bow is held in the left hand and drawn with the right; the crossbow is shouldered in the
## right. "aim" and "release" are what a charged volley is held and let go with.
const BOWS: Array[Dictionary] = [
	{"model": "bow_withString.gltf", "bone": "handslot.l", "name": "Bow", "damage": 1,
		"reach": 0.0, "aim": "ranged/Ranged_Bow_Aiming_Idle",
		"release": "ranged/Ranged_Bow_Release"},
	{"model": "crossbow_2handed.gltf", "name": "Crossbow", "damage": 2, "reach": 6.0,
		"speed": 10.0, "aim": "ranged/Ranged_2H_Aiming", "release": "ranged/Ranged_2H_Shoot",
		"clips": {&"bow_shot": ["ranged/Ranged_2H_Shoot", 0.6],
			&"arrow_flurry": ["ranged/Ranged_2H_Aiming", 3.0]}},
]

## The other hand. A shield: how far round to the side it covers when raised (the cosine of the
## angle from straight ahead), how much of a blocked hit's shove gets through, how fast the hero
## walks behind it, and whether whatever strikes it is hurt.
const SHIELDS: Array[Dictionary] = [
	{"model": "shield_round.gltf", "name": "Round Shield", "arc_dot": 0.5, "shove": 0.33,
		"speed": 0.35, "spikes": false},
	{"model": "shield_badge.gltf", "name": "Kite Shield", "arc_dot": 0.26, "shove": 0.2,
		"speed": 0.42, "spikes": false},
	{"model": "shield_square.gltf", "name": "Tower Shield", "arc_dot": 0.0, "shove": 0.1,
		"speed": 0.5, "spikes": false},
	{"model": "shield_spikes.gltf", "name": "Spiked Shield", "arc_dot": 0.0, "shove": 0.1,
		"speed": 0.5, "spikes": true},
]
## The other heroes start with that hand empty, and the one upgrade fills it:
##   "grants"   gear that comes with it (the Barbarian's mug, on the second button)
##   "charged"  what it adds to the hero's charged attack, field by field
##   "drawn"    what is in the hands instead while that attack is charged and let go
##   "part"     a piece of the hero's own model that is only there once this is found
##   "at", "turn"  where it hangs on its bone when that is not a hand (metres, degrees)
const NOTHING: Dictionary = {"model": "", "name": ""}
## Full until it is drunk from ("empty" is what is in the hand until it refills).
const MUGS: Array[Dictionary] = [
	NOTHING,
	{"model": "mug_full.gltf", "name": "Mug", "empty": "mug_empty.gltf", "grants": MUG},
]
## Slung across the back, and drawn in place of the dagger to aim ("aim") and loose the volley.
const HAND_CROSSBOWS: Array[Dictionary] = [
	NOTHING,
	{"model": "crossbow_1handed.gltf", "name": "Hand Crossbow", "bone": "hips",
		"at": Vector3(0.0, -0.1, -0.4), "turn": Vector3(-90.0, 0.0, 0.0),
		"aim": "ranged/Ranged_1H_Aiming",
		"drawn": {"handslot.r": "crossbow_1handed.gltf", "hips": ""},
		"charged": {"animation": "ranged/Ranged_1H_Shoot", "animation_speed": 1.4,
			"range": 8.0, "projectile_count": 4, "projectile_speed": 8.0}},
]
## Carried shut, and opened to cast the ring.
const SPELLBOOKS: Array[Dictionary] = [
	NOTHING,
	{"model": "spellbook_closed.gltf", "name": "Spellbook",
		"drawn": {"handslot.l": "spellbook_open.gltf"},
		"charged": {"radius": 2.5, "knockback": 4.0}},
]
const QUIVERS: Array[Dictionary] = [
	NOTHING,
	{"model": "", "name": "Quiver", "part": "Ranger_Quiver", "charged": {"projectile_count": 6}},
]

## Each hero's two lines, and the attacks they make: "attacks" is [weapon attack, charged attack],
## the same two ArchetypeDB gives the hero.
const ARMS: Dictionary = {
	&"knight": {"weapon": SWORDS, "off": SHIELDS, "attacks": [&"sword_swing", &"sword_spin"]},
	&"barbarian": {"weapon": AXES, "off": MUGS, "attacks": [&"axe_cleave", &"axe_spin"]},
	&"thief": {"weapon": DAGGERS, "off": HAND_CROSSBOWS,
		"attacks": [&"dagger_stab", &"knife_flurry"]},
	&"mage": {"weapon": WANDS, "off": SPELLBOOKS, "attacks": [&"magic_bolt", &"magic_ring"]},
	&"archer": {"weapon": BOWS, "off": QUIVERS, "attacks": [&"bow_shot", &"arrow_flurry"]},
}
const MAX_SWORD := 2
const MAX_SHIELD := 3
## The most levels any hero's line has: what an ability's name is checked against.
const MAX_LEVEL := 3

const HOTKEY_COUNT := 3
## What each button is for. The first two never change; the third holds the equipped usable.
## The first is the hero's weapon (the sword, for the Knight); the second is the shield, which
## only the Knight has.
const SLOT_SWORD := 0
const SLOT_SHIELD := 1
const SLOT_USABLE := 2

const ASSET_ROOT := "res://art/KayKit_Adventurers_2.0_FREE/Assets/gltf/"

const _INFO: Dictionary = {
	SWORD: {"name": "Sword", "color": Color(0.8, 0.85, 0.95), "passive": false, "keep": true,
		"text": "Swing at whatever is in front of you."},
	SHIELD: {"name": "Shield", "color": Color(0.45, 0.6, 0.95), "passive": false, "keep": true,
		"text": "Hold to block hits from the front."},
	AXE: {"name": "Axe", "color": Color(0.75, 0.75, 0.8), "passive": false, "keep": true,
		"text": "A heavy two-handed chop."},
	DAGGER: {"name": "Dagger", "color": Color(0.85, 0.88, 0.95), "passive": false, "keep": true,
		"text": "A quick stab."},
	STAFF: {"name": "Staff", "color": Color(0.6, 0.55, 1.0), "passive": false, "keep": true,
		"text": "Casts a bolt of magic."},
	BOW: {"name": "Bow", "color": Color(0.75, 0.55, 0.3), "passive": false, "keep": true,
		"text": "Shoots an arrow."},
	HOOKSHOT: {"name": "Hookshot", "color": Color(0.95, 0.6, 0.25), "passive": false, "keep": false,
		"text": "Pulls you to walls, trees and chests. Pulls enemies to you."},
	FEATHER: {"name": "Feather", "color": Color(0.95, 0.95, 0.85), "passive": true, "keep": false,
		"text": "Lets you jump."},
	BOOTS: {"name": "Boots", "color": Color(0.75, 0.5, 0.3), "passive": true, "keep": false,
		"text": "Hold dash to sprint. Steer as you run."},
	BOOMERANG: {"name": "Boomerang", "color": Color(0.82, 0.55, 0.3), "passive": false,
		"keep": false, "text": "Flies out and comes back. Stuns whatever it hits, for one point."},
	LANTERN: {"name": "Lantern", "color": Color(1.0, 0.75, 0.25), "passive": false, "keep": false,
		"text": "Drops fire. Burns enemies, trees, grass and anything wooden."},
	GLOVE: {"name": "Power Glove", "color": Color(0.85, 0.3, 0.25), "passive": false, "keep": false,
		"text": "Lifts a rock in front of you. Press again to throw it."},
	NET: {"name": "Bug Net", "color": Color(0.55, 0.85, 0.5), "passive": false, "keep": false,
		"text": "Swing at bugs to catch them. The Bug Collector in town pays gems for bugs."},
	FAN: {"name": "Fan", "color": Color(0.6, 0.9, 0.95), "passive": false, "keep": false,
		"text": "A gust of wind that shoves back everything in front of you."},
	HEART: {"name": "Heart Container", "color": Color(0.95, 0.25, 0.35), "passive": false,
		"keep": true, "consumable": true,
		"text": "One more heart, for good."},
	ARMOR: {"name": "Armor", "color": Color(0.35, 0.5, 0.95), "passive": false, "keep": true,
		"consumable": true,
		"text": "Raises your armour a level, for good: half damage, then a quarter."},
	MUG: {"name": "Mug", "color": Color(0.9, 0.65, 0.25), "passive": false, "keep": true,
		"text": "Drink for a rush: faster, and every blow a point heavier -- but so is every one you take."},
	SWORD_UP: {"name": "Weapon Upgrade", "color": Color(0.9, 0.85, 0.55), "passive": false,
		"keep": true, "consumable": true,
		"text": "A better weapon, for good: it hits harder and reaches further."},
	SHIELD_UP: {"name": "Off-hand Upgrade", "color": Color(0.55, 0.7, 1.0), "passive": false,
		"keep": true, "consumable": true,
		"text": "Something for your other hand, for good: a shield, a mug, a book, a crossbow."},
	RAFT: {"name": "Raft", "color": Color(0.62, 0.42, 0.22), "passive": true, "keep": false,
		"text": "Step onto the river and ride it. The current carries you downstream."},
	BOMB: {"name": "Bombs", "color": Color(0.95, 0.5, 0.15), "passive": false, "keep": false,
		"text": "Stand still to set one down; on the move, throw it. It blows up after a moment -- mind your feet."},
	IRON_BOOTS: {"name": "Iron Boots", "color": Color(0.5, 0.53, 0.58), "passive": true,
		"keep": false, "text": "Heavy enough that nothing knocks you back -- not a blow, not a gust of wind."},
	FLIPPERS: {"name": "Flippers", "color": Color(0.25, 0.75, 0.6), "passive": true, "keep": false,
		"text": "Swim in deep still water instead of sinking. Jump to dive."},
	MIRROR: {"name": "Mirror", "color": Color(0.7, 0.85, 1.0), "passive": true, "keep": false,
		"text": "Online, anyone else holding a mirror hears your voice however far away."},
}


static func exists(id: StringName) -> bool:
	return _INFO.has(id)


static func display_name(id: StringName) -> String:
	return _INFO[id]["name"] if _INFO.has(id) else ""


static func description(id: StringName) -> String:
	return _INFO[id]["text"] if _INFO.has(id) else ""


static func color(id: StringName) -> Color:
	return _INFO[id]["color"] if _INFO.has(id) else Color.WHITE


static func sword(level: int) -> Dictionary:
	return SWORDS[clampi(level, 0, MAX_SWORD)]


static func shield(level: int) -> Dictionary:
	return SHIELDS[clampi(level, 0, MAX_SHIELD)]


## A hero's weapon at a level, and what is in their other hand. Levels past the end of a line
## give its last; a hero the table does not know gets the Knight's.
static func weapon_of(hero: StringName, level: int) -> Dictionary:
	var line: Array = (ARMS.get(hero, ARMS[&"knight"]) as Dictionary)["weapon"]
	return line[clampi(level, 0, line.size() - 1)]


static func off_hand_of(hero: StringName, level: int) -> Dictionary:
	var line: Array = (ARMS.get(hero, ARMS[&"knight"]) as Dictionary)["off"]
	return line[clampi(level, 0, line.size() - 1)]


## How many upgrades each of a hero's lines can take.
static func max_weapon(hero: StringName) -> int:
	return ((ARMS.get(hero, ARMS[&"knight"]) as Dictionary)["weapon"] as Array).size() - 1


static func max_off_hand(hero: StringName) -> int:
	return ((ARMS.get(hero, ARMS[&"knight"]) as Dictionary)["off"] as Array).size() - 1


## The hero whose attack this is, and whether it is their charged one: [hero, charged], or []
## for an attack no hero makes.
static func attack_owner(ability: StringName) -> Array:
	for hero: StringName in ARMS:
		var index := ((ARMS[hero] as Dictionary)["attacks"] as Array).find(ability)
		if index >= 0:
			return [hero, index == 1]
	return []


## What hangs off each bone of a hero at these levels: bone name -> model path. `drawn` is
## while their charged attack is held or flying, when some carry something else (an open book,
## a crossbow in place of the dagger); `spent` is with the mug drained.
static func held(hero: StringName, weapon_level: int, off_level: int,
		drawn: bool = false, spent: bool = false) -> Dictionary:
	var weapon := weapon_of(hero, weapon_level)
	var off := off_hand_of(hero, off_level)
	var out := {}
	out[String(weapon.get("bone", "handslot.r"))] = String(weapon["model"])
	for bone: String in weapon.get("second", {}):
		out[bone] = String(weapon["second"][bone])
	## The other hand takes what is left: a second dagger keeps the hand it is in.
	var off_bone := String(off.get("bone", "handslot.l"))
	if String(off["model"]) != "" and not out.has(off_bone):
		## `spent` is a mug that has been drunk from and has not refilled.
		out[off_bone] = String(off["empty"] if spent and off.has("empty") else off["model"])
	if drawn:
		for bone: String in off.get("drawn", {}):
			out[bone] = String(off["drawn"][bone])
	for bone: String in out.keys():
		if out[bone] == "":
			out.erase(bone)
		else:
			out[bone] = ASSET_ROOT + String(out[bone])
	return out


## Where a model hangs on a bone that is not a hand: the hand crossbow on the Thief's back.
static func held_offset(hero: StringName, bone: String) -> Transform3D:
	for line: String in ["weapon", "off"]:
		for entry: Dictionary in (ARMS.get(hero, ARMS[&"knight"]) as Dictionary)[line]:
			if String(entry.get("bone", "")) == bone and entry.has("at"):
				var turn: Vector3 = entry.get("turn", Vector3.ZERO)
				return Transform3D(Basis.from_euler(turn * (PI / 180.0)), entry["at"])
	return Transform3D.IDENTITY


## The pieces of a hero's own model that come and go with their arms: name -> shown.
static func parts(hero: StringName, off_level: int) -> Dictionary:
	var out := {}
	var line: Array = (ARMS.get(hero, ARMS[&"knight"]) as Dictionary)["off"]
	for level in line.size():
		if (line[level] as Dictionary).has("part"):
			out[String(line[level]["part"])] = off_level >= level
	return out


## Used up on being taken rather than held: the heart container.
static func is_consumable(id: StringName) -> bool:
	return _INFO.has(id) and _INFO[id].get("consumable", false)


## What an item is sold for, in gems; -1 for something nobody sells.
static func price(id: StringName) -> int:
	return _PRICES.get(id, -1)


## Passive items work just by being held and are never put on a hotkey.
static func is_passive(id: StringName) -> bool:
	return _INFO.has(id) and _INFO[id]["passive"]


## A hero's weapon: what the first button attacks with.
static func is_weapon(id: StringName) -> bool:
	return WEAPONS.has(id)


## Usable equipment is what the third button fires; one piece is equipped at a time.
static func is_usable(id: StringName) -> bool:
	return USABLE.has(id)


## Weapons and the shield stay with a player through death; everything else is dropped.
static func is_droppable(id: StringName) -> bool:
	return _INFO.has(id) and not _INFO[id]["keep"]


## The item in a chunk's large chest. The town always has a feather, so the first jump is a
## short walk from where the party starts; elsewhere the three finds simply take turns.
static func chest_item(chunk_index: int, biome_id: StringName) -> StringName:
	if biome_id == &"town":
		return FEATHER
	return CHEST_CYCLE[chunk_index % CHEST_CYCLE.size()]


## A small model of the item, for pickups lying in the world. Sword and shield reuse the models
## the hero carries; the rest are simple shapes, since the kits have no feather, boot or hook.
static func build_model(id: StringName) -> Node3D:
	var root := Node3D.new()
	match id:
		SWORD, SHIELD, AXE, DAGGER, STAFF, BOW, SWORD_UP, SHIELD_UP, MUG:
			var files := {SWORD: "sword_1handed.gltf", SHIELD: "shield_round.gltf",
					MUG: "mug_full.gltf",
					SWORD_UP: "sword_2handed_color.gltf", SHIELD_UP: "shield_badge_color.gltf",
					AXE: "axe_2handed.gltf", DAGGER: "dagger.gltf", STAFF: "staff.gltf",
					BOW: "bow_withString.gltf"}
			var path: String = ASSET_ROOT + String(files[id])
			var packed := load(path) as PackedScene
			if packed != null:
				root.add_child(packed.instantiate())
		RAFT:
			root.add_child(RiverBuilder.raft_model(0.4))
		ARMOR:
			## A breastplate: a broad plate, narrower at the waist, with shoulder guards.
			var plate := BoxMesh.new()
			plate.size = Vector3(0.5, 0.5, 0.16)
			_add_part(root, plate, color(id), Vector3.ZERO)
			for side in [-1.0, 1.0]:
				var guard := BoxMesh.new()
				guard.size = Vector3(0.2, 0.12, 0.24)
				_add_part(root, guard, Color(0.75, 0.78, 0.85), Vector3(side * 0.3, 0.24, 0.0))
		BOOMERANG:
			## Two flat arms meeting at an angle, the classic bent stick.
			for side in [-1.0, 1.0]:
				var arm := BoxMesh.new()
				arm.size = Vector3(0.11, 0.04, 0.42)
				var part := _add_part(root, arm, color(id), Vector3.ZERO)
				part.rotation.y = side * 0.75
				part.position = Vector3(side * 0.13, 0.0, -0.1)
		HOOKSHOT:
			var head := CylinderMesh.new()
			head.top_radius = 0.0
			head.bottom_radius = 0.2
			head.height = 0.5
			head.radial_segments = 8
			_add_part(root, head, color(id), Vector3(0, 0.25, 0))
			var grip := CylinderMesh.new()
			grip.top_radius = 0.07
			grip.bottom_radius = 0.07
			grip.height = 0.4
			grip.radial_segments = 6
			_add_part(root, grip, Color(0.35, 0.3, 0.28), Vector3(0, -0.2, 0))
		FEATHER:
			var vane := SphereMesh.new()
			vane.radius = 0.16
			vane.height = 0.75
			vane.radial_segments = 8
			vane.rings = 4
			var part := _add_part(root, vane, color(id), Vector3.ZERO)
			part.scale = Vector3(1.0, 1.0, 0.25)
			part.rotation_degrees.z = 25.0
		BOOTS, IRON_BOOTS:
			for side in [-1.0, 1.0]:
				var leg := BoxMesh.new()
				leg.size = Vector3(0.2, 0.34, 0.22)
				_add_part(root, leg, color(id), Vector3(side * 0.16, 0.1, 0))
				var toe := BoxMesh.new()
				toe.size = Vector3(0.2, 0.14, 0.2)
				_add_part(root, toe, color(id).darkened(0.2), Vector3(side * 0.16, 0.0, 0.2))
		LANTERN:
			var frame := BoxMesh.new()
			frame.size = Vector3(0.26, 0.36, 0.26)
			_add_part(root, frame, Color(0.3, 0.27, 0.25), Vector3.ZERO)
			var flame := SphereMesh.new()
			flame.radius = 0.16
			flame.height = 0.32
			flame.radial_segments = 8
			flame.rings = 4
			_add_part(root, flame, color(id), Vector3(0, 0.02, 0)).scale = Vector3.ONE * 1.25
			var handle := TorusMesh.new()
			handle.inner_radius = 0.09
			handle.outer_radius = 0.12
			var loop := _add_part(root, handle, Color(0.3, 0.27, 0.25), Vector3(0, 0.26, 0))
			loop.rotation_degrees.x = 90.0
		GLOVE:
			var palm := BoxMesh.new()
			palm.size = Vector3(0.34, 0.36, 0.2)
			_add_part(root, palm, color(id), Vector3(0, 0.05, 0))
			var cuff := BoxMesh.new()
			cuff.size = Vector3(0.3, 0.16, 0.22)
			_add_part(root, cuff, Color(0.95, 0.85, 0.4), Vector3(0, -0.2, 0))
			var thumb := BoxMesh.new()
			thumb.size = Vector3(0.1, 0.2, 0.14)
			_add_part(root, thumb, color(id), Vector3(0.22, 0.02, 0))
		NET:
			var pole := CylinderMesh.new()
			pole.top_radius = 0.035
			pole.bottom_radius = 0.035
			pole.height = 0.7
			pole.radial_segments = 6
			_add_part(root, pole, Color(0.5, 0.36, 0.22), Vector3(0, -0.15, 0))
			var hoop := TorusMesh.new()
			hoop.inner_radius = 0.17
			hoop.outer_radius = 0.22
			_add_part(root, hoop, color(id), Vector3(0, 0.4, 0)).rotation_degrees.x = 90.0
		FAN:
			for blade in 5:
				var leaf := BoxMesh.new()
				leaf.size = Vector3(0.1, 0.5, 0.03)
				var part := _add_part(root, leaf, color(id), Vector3.ZERO)
				part.rotation_degrees.z = -50.0 + blade * 25.0
				part.position = Vector3(-sin(part.rotation.z), cos(part.rotation.z), 0.0) * 0.22 \
						+ Vector3(0, -0.2, 0)
			var pin := SphereMesh.new()
			pin.radius = 0.07
			pin.height = 0.14
			_add_part(root, pin, Color(0.4, 0.3, 0.25), Vector3(0, -0.2, 0))
		HEART:
			for side in [-1.0, 1.0]:
				var lobe := SphereMesh.new()
				lobe.radius = 0.2
				lobe.height = 0.4
				lobe.radial_segments = 8
				lobe.rings = 4
				_add_part(root, lobe, color(id), Vector3(side * 0.14, 0.12, 0))
			var point := CylinderMesh.new()
			point.top_radius = 0.3
			point.bottom_radius = 0.0
			point.height = 0.36
			point.radial_segments = 4
			_add_part(root, point, color(id), Vector3(0, -0.12, 0)).scale = Vector3(1.0, 1.0, 0.6)
		BOMB:
			root.add_child(bomb_model())
		FLIPPERS:
			## A pair of flippers: a strap at the heel and a wide paddle in front.
			for side in [-1.0, 1.0]:
				var paddle := BoxMesh.new()
				paddle.size = Vector3(0.2, 0.04, 0.46)
				_add_part(root, paddle, color(id), Vector3(side * 0.15, 0.0, 0.1))
				var strap := BoxMesh.new()
				strap.size = Vector3(0.18, 0.1, 0.14)
				_add_part(root, strap, color(id).darkened(0.35), Vector3(side * 0.15, 0.05, -0.12))
		MIRROR:
			var rim := CylinderMesh.new()
			rim.top_radius = 0.26
			rim.bottom_radius = 0.26
			rim.height = 0.05
			rim.radial_segments = 12
			_add_part(root, rim, Color(0.85, 0.7, 0.3), Vector3(0, 0.15, 0)).rotation_degrees.x = 90.0
			var glass := CylinderMesh.new()
			glass.top_radius = 0.2
			glass.bottom_radius = 0.2
			glass.height = 0.07
			glass.radial_segments = 12
			_add_part(root, glass, color(id), Vector3(0, 0.15, 0)).rotation_degrees.x = 90.0
			var stem := CylinderMesh.new()
			stem.top_radius = 0.04
			stem.bottom_radius = 0.04
			stem.height = 0.3
			stem.radial_segments = 6
			_add_part(root, stem, Color(0.85, 0.7, 0.3), Vector3(0, -0.25, 0))
	return root


## The bomb, as it lies in a chest and as it is thrown: the adventurers kit's round bomb, sized
## so its body is `radius` across the middle, with a spark on the end of its fuse (Bomb makes it
## flicker). "Shell" is the model, for Bomb to light up as the fuse runs out.
const BOMB_MODEL := "smokebomb.gltf"
## The model's own radius and the height of its fuse's tip above its middle, in its own units.
const BOMB_MODEL_RADIUS := 0.19
const BOMB_MODEL_TIP := 0.27


static func bomb_model(radius: float = 0.24) -> Node3D:
	var root := Node3D.new()
	var packed := load(ASSET_ROOT + BOMB_MODEL) as PackedScene
	var size := radius / BOMB_MODEL_RADIUS
	if packed != null:
		var shell := packed.instantiate() as Node3D
		shell.name = "Shell"
		shell.scale = Vector3.ONE * size
		root.add_child(shell)
	var spark := SphereMesh.new()
	spark.radius = radius * 0.14
	spark.height = radius * 0.28
	var glow := _add_part(root, spark, Color(1.0, 0.6, 0.15), Vector3(0, BOMB_MODEL_TIP * size, 0))
	glow.name = "Spark"
	return root


static func _add_part(root: Node3D, mesh: Mesh, tint: Color, at: Vector3) -> MeshInstance3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = tint
	material.emission_enabled = true
	material.emission = tint
	material.emission_energy_multiplier = 0.5
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.position = at
	root.add_child(instance)
	return instance
