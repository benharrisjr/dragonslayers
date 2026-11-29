class_name Shop
extends Node3D

## A counter with somebody behind it to trade with. Walk up to them and press interact.
##
## Two kinds. A STORE is the shopkeeper's, inside the shop in town (ShopRoom) and in the secret
## shops behind cracked rock (CaveRoom): its stock stands on shelves behind the counter, and
## talking to the shopkeeper turns that player's view to the shelves and gives their stick a
## cursor to move from one thing to the next. A COLLECTOR is the Bug Collector's counter out in
## the middle of town, who pays gems for bugs and sells the net to catch them with.
##
## It is only a place and a picture: what is sold and for how much is in ItemDB, the buying and
## selling is done by the player (PlayerCharacter.buy, sell_bugs), and the words are drawn by
## that player's own ShopPanel.

enum Kind { STORE, COLLECTOR }

const GROUP := &"shops"
const KEEPER_ROOT := "res://art/KayKit Adventurers 2.0/Characters/gltf/"
const KEEPERS := {Kind.STORE: "Engineer.glb", Kind.COLLECTOR: "Druid.glb"}
const KEEPER_NAMES := {Kind.STORE: "Shopkeeper", Kind.COLLECTOR: "Bug Collector"}
const IDLE := "general/Idle_A"
const GREETING := "sim/Waving"
const SIGN_COLOR := Color(0.55, 0.95, 0.5)
const NAME_COLOR := Color(1.0, 0.9, 0.6)

## The counter: how high and how deep, and how wide the Bug Collector's is (a store's runs from
## wall to wall, so nobody walks round it).
const COUNTER_HEIGHT := 1.05
const COUNTER_DEPTH := 0.9
const COLLECTOR_WIDTH := 3.6
## How far behind the counter's middle the keeper stands, and how far in front a customer does.
const KEEPER_BACK := 1.3
const TALK_FRONT := 1.3
## How near that spot a player has to be to talk.
const TALK_REACH := 2.4
const WOOD := Color(0.5, 0.31, 0.17)
const WOOD_DARK := Color(0.3, 0.17, 0.1)
const WOOD_TOP := Color(0.66, 0.45, 0.26)

## The shelves: this many things to a row, this far apart, the rows at these heights (the top
## one first, above the shopkeeper's head), and how far behind the counter the board they hang
## on stands.
const COLUMNS := 7
const SHELF_APART := 1.15
const SHELF_ROWS: Array[float] = [3.2, 2.2]
const SHELF_BACK := -3.0
const SHELF_DEEP := 0.6
## How big a thing on a shelf is made, whatever size its model is, and how much bigger the one
## the cursor is on.
const SHOWN_SIZE := 0.72
const CHOSEN_SCALE := 1.3
## The view of the shelves a shopper is given: the heights it takes in, from the prices under the
## bottom shelf (with the shopkeeper's head in front of them) to over the top one, and the angle
## it looks down at.
const VIEW_LOW := 1.2
const VIEW_HIGH := 4.45
const VIEW_PITCH := 9.0
const VIEW_MARGIN := 0.5

var kind: Kind = Kind.STORE
var keeper: CharacterVisual

## Everything it is made of, so the Bug Collector's stall can sit about the middle of its tile.
var _body: Node3D
var _stock: Array[StringName] = []
## The things on the shelves, in the order of stock(): each a Node3D turned and grown when chosen.
var _shown: Array[Node3D] = []
## Each shopper's cursor: the player's instance id to {"node", "index", "player"}.
var _cursors: Dictionary = {}
var _time: float = 0.0
var _view_middle: float = 2.3


func setup(shop_kind: Kind, title: String = "", width: float = 11.4) -> void:
	kind = shop_kind
	add_to_group(GROUP)
	_body = Node3D.new()
	_body.name = "Body"
	add_child(_body)
	if kind == Kind.COLLECTOR:
		width = COLLECTOR_WIDTH
		_body.position.z = 0.5
		_stock = ItemDB.COLLECTOR_STOCK.duplicate()
	else:
		_stock = ItemDB.SHOP_STOCK.duplicate()
	_build_counter(width)
	_build_keeper()
	if kind == Kind.COLLECTOR:
		_build_stall(title if title != "" else KEEPER_NAMES[kind])
	else:
		_build_shelves()


## What it sells, in the order it is laid out.
func stock() -> Array[StringName]:
	return _stock


## Where a customer stands to talk, in the world.
func talk_position() -> Vector3:
	return _body.to_global(Vector3(0, 0, TALK_FRONT))


## The shop whose keeper a player standing at `at` could talk to, or null.
static func in_reach(tree: SceneTree, at: Vector3) -> Shop:
	for node in tree.get_nodes_in_group(GROUP):
		var shop := node as Shop
		if shop != null and shop.reaches(at):
			return shop
	return null


## Whether somebody at `at` is in front of the counter and near enough to talk across it.
func reaches(at: Vector3) -> bool:
	var local := _body.to_local(at)
	return local.z > COUNTER_DEPTH * 0.5 - 0.1 and absf(local.y) < 2.5 \
			and Vector2(local.x, local.z - TALK_FRONT).length() <= TALK_REACH


## The keeper looks up and waves: somebody has come to trade.
func greet() -> void:
	if keeper != null and not keeper.is_acting():
		keeper.play_action(GREETING)


# --- the shelves and the cursor ---------------------------------------------------------------

## Where thing number `index` stands on the shelves, in the shop's own space.
func shelf_spot(index: int) -> Vector3:
	var row := index / COLUMNS
	var in_row := mini(_stock.size() - row * COLUMNS, COLUMNS)
	var across := (index % COLUMNS - (in_row - 1) * 0.5) * SHELF_APART
	return Vector3(across, SHELF_ROWS[mini(row, SHELF_ROWS.size() - 1)], SHELF_BACK + SHELF_DEEP * 0.55)


## Puts `player`'s cursor on thing number `index`.
func point(player: Node3D, index: int) -> void:
	if _shown.is_empty():
		return
	index = clampi(index, 0, _shown.size() - 1)
	var key := player.get_instance_id()
	if not _cursors.has(key):
		var colour: Color = NAME_COLOR
		var data: Variant = player.get("data")
		if data != null and data.get("color") is Color:
			colour = data.get("color")
		_cursors[key] = {"node": _make_cursor(colour), "index": index, "player": player}
	_cursors[key]["index"] = index
	(_cursors[key]["node"] as Node3D).position = shelf_spot(index)


## Takes `player`'s cursor away.
func release(player: Node3D) -> void:
	var key := player.get_instance_id()
	if _cursors.has(key):
		(_cursors[key]["node"] as Node3D).queue_free()
		_cursors.erase(key)


## Which thing `player`'s cursor is on, or -1.
func pointed(player: Node3D) -> int:
	var found: Dictionary = _cursors.get(player.get_instance_id(), {})
	return found.get("index", -1)


## Where a shopper's camera goes to look at the shelves, in the world: far enough back to take
## them all in, in a pane of this shape (`aspect` is its width over its height) through a lens
## of `fov` degrees. `covered` is how much of the bottom of the pane something is drawn over (the
## shopper's strip of words), which the shelves are kept above.
func view(aspect: float, fov: float, covered: float = 0.0) -> Transform3D:
	var half := tan(deg_to_rad(fov) * 0.5)
	var half_width := COLUMNS * SHELF_APART * 0.5 + VIEW_MARGIN
	var half_height := (VIEW_HIGH - VIEW_LOW) * 0.5 / (1.0 - clampf(covered, 0.0, 0.6))
	var distance := maxf(half_height / half, half_width / (half * maxf(aspect, 0.1)))
	var tilt := deg_to_rad(VIEW_PITCH)
	_view_middle = VIEW_HIGH - distance * half
	var target := Vector3(0, _view_middle, SHELF_BACK)
	var from := target + Vector3(0, sin(tilt), cos(tilt)) * distance
	return _body.global_transform * Transform3D(Basis.IDENTITY, from).looking_at(target, Vector3.UP)


## The middle of what that view looks at, in the world.
func view_target() -> Vector3:
	return _body.to_global(Vector3(0, _view_middle, SHELF_BACK))


func _process(delta: float) -> void:
	if _shown.is_empty():
		set_process(false)
		return
	_time += delta
	var chosen := {}
	for key: int in _cursors.keys():
		var found: Dictionary = _cursors[key]
		if not is_instance_valid(found["player"]):
			(found["node"] as Node3D).queue_free()
			_cursors.erase(key)
			continue
		chosen[found["index"]] = true
		var arrow := (found["node"] as Node3D).get_node("Arrow") as Node3D
		arrow.position.y = 0.72 + sin(_time * 6.0) * 0.07
	## The thing a cursor is on turns round and stands out; the rest settle back.
	for index in _shown.size():
		var thing := _shown[index]
		var want := CHOSEN_SCALE if chosen.has(index) else 1.0
		thing.scale = thing.scale.lerp(Vector3.ONE * want, 1.0 - exp(-12.0 * delta))
		if chosen.has(index):
			thing.rotation.y += delta * 2.4
		else:
			thing.rotation.y = lerp_angle(thing.rotation.y, 0.0, 1.0 - exp(-8.0 * delta))


# --- building ---------------------------------------------------------------------------------

func _build_counter(width: float) -> void:
	_box(Vector3(width, COUNTER_HEIGHT - 0.1, COUNTER_DEPTH - 0.15), WOOD,
			Vector3(0, (COUNTER_HEIGHT - 0.1) * 0.5, 0))
	_box(Vector3(width + 0.1, 0.1, COUNTER_DEPTH), WOOD_TOP, Vector3(0, COUNTER_HEIGHT - 0.05, 0))
	_box(Vector3(width + 0.04, 0.12, COUNTER_DEPTH - 0.1), WOOD_DARK, Vector3(0, 0.06, 0))
	## Panels along its front.
	var panels := maxi(int(width / 1.2), 1)
	for index in panels:
		var across := (index - (panels - 1) * 0.5) * width / panels
		_box(Vector3(width / panels - 0.2, COUNTER_HEIGHT - 0.45, 0.06), WOOD_DARK.lerp(WOOD, 0.45),
				Vector3(across, COUNTER_HEIGHT * 0.5, COUNTER_DEPTH * 0.5 - 0.08))
	KayKit.solid(_body, Vector3(width, COUNTER_HEIGHT + 0.6, COUNTER_DEPTH), Vector3.ZERO)
	## A few things left on it.
	var side := width * 0.5 - 0.7
	KayKit.put(_body, KayKit.restaurant("jar_A_medium"), Vector3(-side, COUNTER_HEIGHT, 0.0))
	KayKit.put(_body, KayKit.restaurant("jar_B_small"), Vector3(-side + 0.45, COUNTER_HEIGHT, 0.12))
	if kind == Kind.STORE:
		KayKit.put(_body, KayKit.restaurant("jar_D_medium"), Vector3(side, COUNTER_HEIGHT, 0.0), 0.3)
		KayKit.put(_body, KayKit.furniture("book_set"), Vector3(1.6, COUNTER_HEIGHT, 0.05), 0.4)
		KayKit.put(_body, KayKit.restaurant("jar_C_large"), Vector3(-2.4, COUNTER_HEIGHT, -0.05))


func _build_keeper() -> void:
	var stand := Node3D.new()
	stand.name = "Keeper"
	stand.position = Vector3(0, 0, -KEEPER_BACK)
	_body.add_child(stand)
	keeper = CharacterVisual.new()
	stand.add_child(keeper)
	if keeper.build(KEEPER_ROOT + String(KEEPERS[kind])):
		keeper.set_loop(IDLE)
	KayKit.solid(_body, Vector3(0.9, 1.9, 0.9), stand.position)
	if kind == Kind.STORE:
		## Outdoors the stall's own sign says who this is.
		var label := Label3D.new()
		label.name = "Name"
		label.text = KEEPER_NAMES[kind]
		label.font_size = 64
		label.pixel_size = 0.006
		label.outline_size = 16
		label.modulate = NAME_COLOR
		label.position = Vector3(0, 0.55, COUNTER_DEPTH * 0.5 + 0.06)
		_body.add_child(label)


## The Bug Collector's stall: a striped cloth hung between two posts behind them (nothing over
## their head -- the camera looks down from above), a sign, a net stood up for sale and a jar or
## two of what has been bought.
func _build_stall(title: String) -> void:
	var back := -KEEPER_BACK - 0.9
	for x in [-1.0, 1.0]:
		_box(Vector3(0.16, 3.2, 0.16), WOOD_DARK, Vector3(x * (COLLECTOR_WIDTH * 0.5 + 0.1), 1.6, back))
	_box(Vector3(COLLECTOR_WIDTH + 0.5, 0.14, 0.14), WOOD_DARK, Vector3(0, 3.2, back))
	var stripes := 6
	var wide := COLLECTOR_WIDTH / stripes
	for index in stripes:
		_box(Vector3(wide, 1.7, 0.06), SIGN_COLOR.darkened(0.35) if index % 2 == 0
				else Color(0.93, 0.9, 0.8), Vector3((index - (stripes - 1) * 0.5) * wide, 2.3, back))
	var sign := Label3D.new()
	sign.name = "Sign"
	sign.text = title
	sign.font_size = 96
	sign.pixel_size = 0.011
	sign.outline_size = 24
	sign.modulate = SIGN_COLOR
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = Vector3(0, 4.7, -KEEPER_BACK - 0.9)
	_body.add_child(sign)
	## The same floating marker the chests have, in the stall's own colour.
	var marker := _box(Vector3(0.35, 0.35, 0.35), SIGN_COLOR, Vector3(0, 3.9, -KEEPER_BACK - 0.9))
	var glow := StandardMaterial3D.new()
	glow.albedo_color = SIGN_COLOR
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = glow
	## The net, propped against the end of the counter.
	var net := _fitted(ItemDB.build_model(ItemDB.NET), 1.5)
	net.position = Vector3(COLLECTOR_WIDTH * 0.5 - 0.5, COUNTER_HEIGHT + 0.75, 0.1)
	net.rotation.z = -0.2
	_body.add_child(net)
	KayKit.put(_body, KayKit.restaurant("jar_D_large"), Vector3(0.75, COUNTER_HEIGHT, 0.1))


## The stock on its shelves, behind the shopkeeper, each thing with its price under it.
func _build_shelves() -> void:
	var rows := SHELF_ROWS.size()
	var width := COLUMNS * SHELF_APART + 0.5
	var top := SHELF_ROWS[0] + 0.95
	_box(Vector3(width + 0.3, top, 0.14), WOOD_DARK, Vector3(0, top * 0.5, SHELF_BACK - 0.07))
	for x in [-1.0, 1.0]:
		_box(Vector3(0.18, top + 0.1, SHELF_DEEP + 0.14), WOOD,
				Vector3(x * (width * 0.5 + 0.15), (top + 0.1) * 0.5, SHELF_BACK + SHELF_DEEP * 0.5 - 0.07))
	_box(Vector3(width + 0.6, 0.16, SHELF_DEEP + 0.24), WOOD, Vector3(0, top + 0.08, SHELF_BACK + SHELF_DEEP * 0.5 - 0.05))
	for row in rows:
		_box(Vector3(width, 0.09, SHELF_DEEP), WOOD_TOP,
				Vector3(0, SHELF_ROWS[row] - 0.47, SHELF_BACK + SHELF_DEEP * 0.5))
	for index in _stock.size():
		var id := _stock[index]
		var spot := shelf_spot(index)
		var thing := Node3D.new()
		thing.name = "Stock_%s" % id
		thing.position = spot
		thing.add_child(_fitted(ItemDB.build_model(id), SHOWN_SIZE, true))
		_body.add_child(thing)
		_shown.append(thing)
		var tag := Label3D.new()
		tag.name = "Price_%s" % id
		tag.text = str(ItemDB.price(id))
		tag.font_size = 56
		tag.pixel_size = 0.005
		tag.outline_size = 14
		tag.modulate = SIGN_COLOR
		tag.position = Vector3(spot.x, spot.y - 0.47, SHELF_BACK + SHELF_DEEP + 0.02)
		_body.add_child(tag)
	## Lit from in front, so what is for sale is plain to see wherever the room's own lamps are.
	var lamp := OmniLight3D.new()
	lamp.name = "ShelfLamp"
	lamp.position = Vector3(0, SHELF_ROWS[0] + 0.3, -0.6)
	lamp.light_color = Color(1.0, 0.9, 0.72)
	lamp.light_energy = 1.6
	lamp.omni_range = 7.5
	lamp.omni_attenuation = 1.1
	_body.add_child(lamp)


## `model` under a node of its own, made `size` across its longest side and stood about its middle.
## With `stand`, something that lies flat (a raft, a boomerang) is tipped up to face the front.
static func _fitted(model: Node3D, size: float, stand: bool = false) -> Node3D:
	var holder := Node3D.new()
	var tip := Node3D.new()
	holder.add_child(tip)
	tip.add_child(model)
	var bounds := _bounds(model, Transform3D.IDENTITY)
	var longest := maxf(bounds.size.x, maxf(bounds.size.y, bounds.size.z))
	if longest > 0.001:
		var by := size / longest
		model.scale *= by
		model.position -= bounds.get_center() * by
		if stand and bounds.size.y < longest * 0.3:
			tip.rotation.x = deg_to_rad(70.0)
	return holder


## The space `node`'s meshes take up, in the space of the node it is under.
static func _bounds(node: Node, above: Transform3D) -> AABB:
	var out := AABB()
	var here := above
	if node is Node3D:
		here = above * (node as Node3D).transform
	if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
		out = here * (node as MeshInstance3D).mesh.get_aabb()
	for child in node.get_children():
		var inner := _bounds(child, here)
		if inner.size != Vector3.ZERO:
			out = inner if out.size == Vector3.ZERO else out.merge(inner)
	return out


func _make_cursor(colour: Color) -> Node3D:
	var cursor := Node3D.new()
	cursor.name = "Cursor"
	var bright := StandardMaterial3D.new()
	bright.albedo_color = colour
	bright.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	## An arrow over the thing, pointing down at it.
	var cone := CylinderMesh.new()
	cone.top_radius = 0.17
	cone.bottom_radius = 0.0
	cone.height = 0.3
	cone.radial_segments = 4
	var arrow := MeshInstance3D.new()
	arrow.name = "Arrow"
	arrow.mesh = cone
	arrow.material_override = bright
	arrow.position.y = 0.72
	arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cursor.add_child(arrow)
	## And a frame round it, on the board behind.
	var half := SHELF_APART * 0.5 - 0.06
	for bar: Array in [[Vector3(half * 2.0, 0.07, 0.04), Vector3(0, 0.56, 0)],
			[Vector3(half * 2.0, 0.07, 0.04), Vector3(0, -0.4, 0)],
			[Vector3(0.07, 0.96, 0.04), Vector3(-half, 0.08, 0)],
			[Vector3(0.07, 0.96, 0.04), Vector3(half, 0.08, 0)]]:
		var mesh := BoxMesh.new()
		mesh.size = bar[0]
		var side := MeshInstance3D.new()
		side.mesh = mesh
		side.material_override = bright
		side.position = (bar[1] as Vector3) + Vector3(0, 0, -0.12)
		side.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		cursor.add_child(side)
	_body.add_child(cursor)
	return cursor


func _box(size: Vector3, colour: Color, at: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = colour
	material.roughness = 1.0
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = at
	_body.add_child(instance)
	return instance
