class_name ShopRoom
extends RefCounted

## The inside of the shop in town (DungeonEntrance.Kind.STORE): one room, with the shopkeeper's
## counter across it from wall to wall, the shopkeeper behind it and the stock on the shelves
## behind them (Shop.Kind.STORE). The customers' side has a rug, a bench to wait on and the
## barrels and crates that did not fit in the back.
##
## The same room as the house's (HouseRoom.make_shell), furnished differently: a Dungeon put
## together in code and kept in the cliff rooms' row, lit like a home.

## Plain walls behind the shelves, and a window either side.
const WALLS := {
	"north": ["wall", "wall", "wall"],
	"east": ["wall", "wall_window_closed_curtains_green", "wall"],
	"south": ["wall", "wall_doorway", "wall"],
	"west": ["wall", "wall_window_closed_curtains_green", "wall"],
}
## How far from the far wall the counter stands: room behind it for the shopkeeper and the shelves.
const COUNTER_Z := -2.0
## What stands on the customers' side, as HouseRoom.THINGS.
const THINGS: Array = [
	["f", "rug_rectangle_stripes_B", 0.0, 2.2, 90, 0.0],
	["f", "couch", -5.0, 2.6, 90, 0.0],
	["f", "table_small", -5.0, 4.9, 0, 0.0],
	["f", "lamp_table", -5.0, 4.9, 0, 0.9],
	["f", "cactus_medium_B", 5.2, 5.2, 0, 0.0],
	["d", "barrel_small", 5.1, 0.2, 0, 0.0],
	["d", "barrel_small", 5.2, 1.2, 30, 0.0],
	["r", "crate_potatoes", 4.9, 3.0, -90, 0.0],
	["r", "crate_tomatoes", 4.9, 3.0, -80, 0.62],
	["f", "pictureframe_medium", -5.72, 0.6, 90, 2.1],
	["f", "shelf_B_small_decorated", 5.72, 1.0, -90, 2.0],
	["r", "menu", 2.6, 5.6, 180, 0.0],
]
const LIGHTS: Array = [
	[Vector3(-4.6, 2.7, 4.4), Color(1.0, 0.85, 0.6), 0.8, 8.0],
	[Vector3(4.4, 2.8, 2.0), Color(1.0, 0.88, 0.66), 0.7, 8.0],
]


static func store_id(chunk_index: int) -> StringName:
	return StringName("store_%d" % chunk_index)


static func is_store(id: StringName) -> bool:
	return String(id).begins_with("store_")


## The room, laid out but not yet filled in (Dungeon.build does that, once it is in the tree).
static func make(id: StringName) -> Dungeon:
	var room := HouseRoom.make_shell(id, "Shop", WALLS)
	HouseRoom.furnish(room, THINGS, LIGHTS)
	var shop := Shop.new()
	shop.name = "Shop"
	shop.position = Vector3(0, 0, COUNTER_Z)
	room.add_child(shop)
	shop.setup(Shop.Kind.STORE, "Shop", HouseRoom.SIZE.x - 0.1)
	return room


## Every model the room is made of, for the tests to make sure of.
static func all_models() -> Array[String]:
	var out: Array[String] = []
	for side: String in WALLS:
		out.append_array(KayKit.paths(KayKit.restaurant, WALLS[side]))
	for thing: Array in THINGS:
		out.append(HouseRoom.path_of(thing))
	return out
