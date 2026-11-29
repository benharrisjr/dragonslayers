class_name DungeonMap
extends Control

## The map of the dungeon this pane's player is in, shown in their own pane while the map is up
## (M, or down on the D-pad) -- the map of the world (MapScreen) steps aside for whoever is
## underground.
##
## Only where somebody on this machine has been: each room they have walked into is a rectangle,
## each hall a line, and each doorway between two of them a line joining the two. A locked door
## is a gold mark across its doorway; the way in, the guardian's room (once found) and everyone
## down here are marked too. North is up, as on the map of the world.

const BACKDROP := Color(0.03, 0.04, 0.06, 0.86)
const ROOM := Color(0.36, 0.42, 0.55)
const ROOM_HERE := Color(0.62, 0.72, 0.9)
const EDGE := Color(0.82, 0.86, 0.95)
const HALL := Color(0.62, 0.68, 0.8)
const LOCK := Color(0.95, 0.75, 0.25)
const BOSS := Color(0.9, 0.3, 0.25)
const WAY_IN := Color(0.5, 0.95, 0.6)
## How much of the pane the map fills, and how far a room is drawn in from its walls (metres),
## so that two rooms side by side are two rectangles with a doorway's line between.
const FILL := 0.74
const INSET := 0.9

var player: PlayerCharacter

var _dungeon: Dungeon
var _scale := 1.0
var _offset := Vector2.ZERO


func setup(target: PlayerCharacter) -> void:
	player = target
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## The dungeon whose map `body` would be shown: the one they are in, if it has rooms to map (a
## room behind a cliff door, or a house, is just the one).
static func mapped(body: PlayerCharacter) -> Dungeon:
	if body == null or not is_instance_valid(body) or not body.is_inside_tree():
		return null
	var dungeon := Dungeon.containing(body.get_tree(), body.global_position)
	return dungeon if dungeon != null and dungeon.areas.size() > 1 else null


func _process(_delta: float) -> void:
	_dungeon = mapped(player) if MapScreen.showing else null
	visible = _dungeon != null
	if visible:
		queue_redraw()


func _draw() -> void:
	if _dungeon == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), BACKDROP)
	var font := get_theme_default_font()
	var whole := _dungeon.areas[0]
	for rect in _dungeon.areas:
		whole = whole.merge(rect)
	_scale = minf(size.x * FILL / whole.size.x, size.y * FILL / whole.size.y)
	_offset = size * 0.5 - whole.get_center() * _scale + Vector2(0, 10)

	var here := _dungeon.area_at(player.global_position)
	var seen := _dungeon.visited
	## Halls and doorways first, under the rooms' edges.
	for index in _dungeon.areas.size():
		if not _dungeon.halls[index] or not seen.has(index):
			continue
		var rect := _dungeon.areas[index]
		var long_x := rect.size.x >= rect.size.y
		var middle := rect.get_center()
		var half := (rect.size.x if long_x else rect.size.y) * 0.5 + INSET
		var along := Vector2(half, 0) if long_x else Vector2(0, half)
		draw_line(_at(middle - along), _at(middle + along), ROOM_HERE if index == here else HALL,
				maxf(_scale * 1.6, 4.0))
	for link in _dungeon.links:
		if not seen.has(link["a"]) and not seen.has(link["b"]):
			continue
		var at: Vector2 = link["at"]
		var across := Vector2(INSET, 0) if link["across_x"] else Vector2(0, INSET)
		draw_line(_at(at - across), _at(at + across), HALL, maxf(_scale * 1.0, 3.0))
		var door := link["door"] as LockedDoor
		if door != null and not door.is_open:
			var mark := Vector2(9, 9)
			draw_rect(Rect2(_at(at) - mark * 0.5, mark), Color.BLACK)
			draw_rect(Rect2(_at(at) - mark * 0.5 + Vector2(2, 2), mark - Vector2(4, 4)), LOCK)
	var boss_area := -1
	if _dungeon.boss != null and is_instance_valid(_dungeon.boss) and not _dungeon.boss.is_dead:
		boss_area = _dungeon.area_at(_dungeon.boss.global_position)
	for index in _dungeon.areas.size():
		if _dungeon.halls[index] or not seen.has(index):
			continue
		var rect := _dungeon.areas[index].grow(-INSET)
		var box := Rect2(_at(rect.position), rect.size * _scale)
		draw_rect(box, ROOM_HERE if index == here else ROOM)
		draw_rect(box, EDGE, false, 2.0)
		if index == boss_area:
			_text(font, box.get_center() + Vector2(-5, 8), "!", 24, BOSS)

	## The way in, and everyone who is down here.
	var entry := _dungeon.to_local(_dungeon.entry_position())
	var door_at := _at(Vector2(entry.x, entry.z))
	draw_circle(door_at, 6.0, Color.BLACK)
	draw_circle(door_at, 4.0, WAY_IN)
	for pid in PlayerRegistry.all_pids():
		var body := PlayerRegistry.body_of(pid) as PlayerCharacter
		if body == null or not is_instance_valid(body) \
				or Dungeon.containing(get_tree(), body.global_position) != _dungeon:
			continue
		var local := _dungeon.to_local(body.global_position)
		var at := _at(Vector2(local.x, local.z))
		var facing := body.facing()
		var forward := Vector2(facing.x, facing.z).normalized() * 9.0
		var sideways := Vector2(-forward.y, forward.x) * 0.6
		var arrow := PackedVector2Array([at + forward, at - forward * 0.7 + sideways,
				at - forward * 0.7 - sideways])
		var outline := PackedVector2Array(arrow)
		outline.append(arrow[0])
		draw_colored_polygon(arrow, body.archetype.color if not body.is_dead else Color(0.4, 0.4, 0.4))
		draw_polyline(outline, Color.BLACK, 2.0, true)

	_text(font, Vector2(18, 30), _dungeon.display_name, 20, Color(1.0, 0.9, 0.6))
	var keys := _dungeon.keys_held()
	var locked := 0
	for door in _dungeon.doors:
		if not door.is_open:
			locked += 1
	var line := "Rooms found: %d of %d" % [seen.size(), _dungeon.areas.size()]
	if keys > 0:
		line += "   ·   Keys: %d" % keys
	elif locked > 0:
		line += "   ·   A door is locked: find its key"
	_text(font, Vector2(18, size.y - 16), line, 13, Color(0.8, 0.85, 0.85))


## A point of the dungeon's own space (x, z), on the pane.
func _at(point: Vector2) -> Vector2:
	return point * _scale + _offset


func _text(font: Font, at: Vector2, text: String, font_size: int, color: Color) -> void:
	draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, Color.BLACK)
	draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
