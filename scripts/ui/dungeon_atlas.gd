class_name DungeonAtlas
extends RefCounted

## What the dungeon map (DungeonMap) is drawn from: the floor plan of the rooms, how they join
## up, and a picture of each room from straight above.
##
## The rooms are drawn where they are and as big as they are (Dungeon.areas): laid against one
## another, as they are built, so two rooms that share a wall share an edge on the sheet, and a
## doorway between them is a gap in it. There are no corridors to draw.
##
## The pictures are taken once, under the loading screen (photograph), with the monsters, the
## chests and the doors out of the way: what changes is drawn over them by the map.

## How many pixels of a room's picture to a metre of its floor, and the most either way.
const PICTURE_DENSITY := 14.0
const PICTURE_MOST := 1024
## How high over a room the camera that pictures it hangs.
const PICTURE_HEIGHT := 40.0

## Per dungeon id: {area index: ImageTexture}.
static var _pictures: Dictionary = {}
## Per dungeon id: the layout (see layout()).
static var _layouts: Dictionary = {}


## `dungeon`'s floor plan, for the map: {"rooms": {area: Rect2 (its floor, in the dungeon's own
## space, x and z)}, "bounds": Rect2 (all of them), "joins": [{"a", "b" (rooms), "at" (the
## middle of the doorway), "across_x" (whether it is crossed going east-west), "width", "link"
## (its index in dungeon.links)}]}.
static func layout(dungeon: Dungeon) -> Dictionary:
	var key := _key(dungeon)
	if _layouts.has(key):
		return _layouts[key]
	var rooms := {}
	var bounds := Rect2()
	for index in dungeon.areas.size():
		var rect := dungeon.areas[index]
		rooms[index] = rect
		bounds = rect if index == 0 else bounds.merge(rect)
	var joins: Array = []
	for index in dungeon.links.size():
		var link := dungeon.links[index]
		joins.append({"a": link["a"], "b": link["b"], "at": link["at"],
				"across_x": link["across_x"], "width": link["width"], "link": index})
	var made := {"rooms": rooms, "bounds": bounds, "joins": joins}
	_layouts[key] = made
	return made


## The part of the dungeon's floor plan (x, z) a room's picture shows: just its floor, so the
## pictures of rooms side by side meet at the wall between them, half of it in each.
static func view_of(dungeon: Dungeon, room: int) -> Rect2:
	return dungeon.areas[room]


static func picture(dungeon: Dungeon, room: int) -> Texture2D:
	var pictures: Dictionary = _pictures.get(_key(dungeon), {})
	return pictures.get(room)


static func _key(dungeon: Dungeon) -> StringName:
	return dungeon.dungeon_id


## Takes the pictures of every mapped dungeon's rooms that are not taken yet: all at once, from
## straight above, in one frame. Call while nothing is on the screen (the loading screen is up):
## the monsters, chests and locked doors are hidden for it.
static func photograph(tree: SceneTree) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var holder := Node.new()
	holder.name = "DungeonAtlasCameras"
	tree.root.add_child(holder)
	var hidden: Array[Node3D] = []
	var shots: Array = []
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(1.0, 0.97, 0.9)
	environment.ambient_light_energy = 0.85
	var shown: Array[Dungeon] = []
	var worlds: Array[GameWorld] = []
	for dungeon in Dungeon.all(tree):
		if dungeon.cave or dungeon.home or dungeon.areas.size() < 2 \
				or _pictures.has(_key(dungeon)):
			continue
		## A dungeon is only drawn while somebody is down in it.
		var world := GameWorld.of(dungeon)
		if world != null and not worlds.has(world):
			world.draw_dungeons = true
			worlds.append(world)
		if not dungeon.visible:
			dungeon.visible = true
			shown.append(dungeon)
		for name in [&"Monsters", &"Chests"]:
			var part := dungeon.get_node_or_null(NodePath(name)) as Node3D
			if part != null and part.visible:
				part.visible = false
				hidden.append(part)
		for door in dungeon.doors:
			if is_instance_valid(door) and door.visible:
				door.visible = false
				hidden.append(door)
		for room in dungeon.areas.size():
			var view := view_of(dungeon, room)
			var viewport := SubViewport.new()
			## As many pixels as the map will about need, in the room's shape.
			viewport.size = Vector2i(clampi(roundi(view.size.x * PICTURE_DENSITY), 64, PICTURE_MOST),
					clampi(roundi(view.size.y * PICTURE_DENSITY), 64, PICTURE_MOST))
			## Its parent's world, which is the map's and the dungeons'.
			viewport.own_world_3d = false
			viewport.transparent_bg = true
			viewport.msaa_3d = Viewport.MSAA_4X
			viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
			holder.add_child(viewport)
			var camera := Camera3D.new()
			camera.projection = Camera3D.PROJECTION_ORTHOGONAL
			camera.keep_aspect = Camera3D.KEEP_WIDTH
			camera.size = view.size.x
			camera.far = PICTURE_HEIGHT + 20.0
			## Whether or not the dungeons have been moved to their own layer yet.
			camera.cull_mask = DayNight.DUNGEON_LAYER | 1
			camera.environment = environment
			viewport.add_child(camera)
			var centre := view.get_center()
			camera.global_transform = Transform3D(Basis.from_euler(Vector3(-PI * 0.5, 0, 0)),
					dungeon.to_global(Vector3(centre.x, PICTURE_HEIGHT, centre.y)))
			camera.current = true
			shots.append([dungeon, room, viewport])
	if not shots.is_empty():
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
	for shot: Array in shots:
		var dungeon: Dungeon = shot[0]
		if not is_instance_valid(dungeon):
			continue
		var image := (shot[2] as SubViewport).get_texture().get_image()
		if image == null or image.is_empty():
			continue
		var key := _key(dungeon)
		if not _pictures.has(key):
			_pictures[key] = {}
		_pictures[key][shot[1]] = ImageTexture.create_from_image(image)
	for part in hidden:
		if is_instance_valid(part):
			part.visible = true
	for world in worlds:
		if is_instance_valid(world):
			world.draw_dungeons = false
	for dungeon in shown:
		if is_instance_valid(dungeon):
			dungeon.visible = false
	holder.queue_free()
