class_name DungeonMap
extends Control

## The map of the dungeon this pane's player is in, shown in their own pane while the map is up
## (M, or down on the D-pad) -- the map of the world (MapScreen) steps aside for whoever is
## underground.
##
## A sheet of parchment with the dungeon's floor plan on it (DungeonAtlas.layout): every room
## where it is and as big as it is, laid against its neighbours as they are built, each a picture
## of the room from straight above, inked like the sheet, and its doorways marked as gaps in the
## walls between. Only where somebody on this machine has been: a room not walked into yet is a
## faint outline beyond a doorway out of one that has been. Over the pictures, what changes: the
## chests not yet opened, locked doors, the way in, the guardian (once found), and everyone down
## here. North is up, as on the map of the world.

const BACKDROP := Color(0.03, 0.04, 0.06, 0.86)
const PAPER := Color(0.86, 0.78, 0.6)
const PAPER_DARK := Color(0.72, 0.63, 0.46)
const PAPER_EDGE := Color(0.42, 0.32, 0.2)
const INK := Color(0.25, 0.18, 0.11)
const GRID := Color(0.42, 0.32, 0.2, 0.13)
const FLOOR := Color(0.93, 0.86, 0.68)
const HERE := Color(0.78, 0.2, 0.12)
const LOCK := Color(0.95, 0.75, 0.25)
const CHEST := Color(0.72, 0.18, 0.12)
const CHEST_BAND := Color(0.98, 0.78, 0.25)
const BOSS := Color(0.78, 0.12, 0.1)
const WAY_IN := Color(0.45, 0.85, 0.5)
## How much of the pane the parchment covers, and the rooms on it.
const SHEET := 0.94
const FILL := 0.8
## The squares ruled on the sheet, in metres of the floor plan.
const GRID_METRES := 4.0
## How thick the wall at a doorway is drawn, and its posts.
const DOORWAY_DEPTH := 9.0
const POST := 3.0

const TONE_SHADER := """
shader_type canvas_item;
uniform vec4 ink : source_color;
uniform vec4 paper : source_color;
// How much of the picture's own colour is kept under the ink.
uniform float keep = 0.3;
void fragment() {
	vec4 seen = texture(TEXTURE, UV) * COLOR;
	float light = smoothstep(0.03, 0.7, dot(seen.rgb, vec3(0.3, 0.59, 0.11)));
	vec3 toned = mix(ink.rgb, paper.rgb, light);
	COLOR = vec4(mix(toned, seen.rgb, keep), seen.a);
}
"""

static var _tone: ShaderMaterial

var player: PlayerCharacter

var _dungeon: Dungeon
var _layout: Dictionary = {}
## Where the floor plan's corner (its bounds' position) is on the pane, and how many pixels to
## a metre.
var _origin := Vector2.ZERO
var _scale := 1.0
## The pictures, under the ink (drawn toned), and what goes over them.
var _pictures: Control
var _marks: Control


func setup(target: PlayerCharacter) -> void:
	player = target
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	if _tone == null:
		var shader := Shader.new()
		shader.code = TONE_SHADER
		_tone = ShaderMaterial.new()
		_tone.shader = shader
		_tone.set_shader_parameter("ink", INK)
		_tone.set_shader_parameter("paper", FLOOR)
	_pictures = Control.new()
	_pictures.name = "Pictures"
	_pictures.material = _tone
	_marks = Control.new()
	_marks.name = "Marks"
	for layer in [_pictures, _marks]:
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(layer)
	_pictures.draw.connect(_draw_pictures)
	_marks.draw.connect(_draw_marks)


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
		_layout = DungeonAtlas.layout(_dungeon)
		_fit()
		queue_redraw()
		_pictures.queue_redraw()
		_marks.queue_redraw()


## Sizes the floor plan to the pane: as big as fits, in the middle.
func _fit() -> void:
	var bounds: Rect2 = _layout["bounds"]
	var room := size * FILL - Vector2(0, 30)
	_scale = minf(room.x / maxf(bounds.size.x, 1.0), room.y / maxf(bounds.size.y, 1.0))
	_origin = (size - bounds.size * _scale) * 0.5 + Vector2(0, 12)


## A point of the dungeon's floor plan (x, z) on the pane.
func _on_sheet(point: Vector2) -> Vector2:
	return _origin + (point - (_layout["bounds"] as Rect2).position) * _scale


func _room_rect(room: int) -> Rect2:
	var floor_rect: Rect2 = _layout["rooms"][room]
	return Rect2(_on_sheet(floor_rect.position), floor_rect.size * _scale)


## Whether a doorway is on the map: somebody has been on one side of it or the other.
func _known(join: Dictionary) -> bool:
	return _dungeon.visited.has(join["a"]) or _dungeon.visited.has(join["b"])


## The doorway's gap in the wall, on the pane.
func _doorway(join: Dictionary) -> Rect2:
	var at := _on_sheet(join["at"])
	var wide := float(join["width"]) * _scale
	var gap := Vector2(DOORWAY_DEPTH, wide) if join["across_x"] else Vector2(wide, DOORWAY_DEPTH)
	return Rect2(at - gap * 0.5, gap)


func _draw() -> void:
	if _dungeon == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), BACKDROP)
	## The sheet, its edge and its squares, lined up with the floor plan's metres.
	var sheet := Rect2(size * (1.0 - SHEET) * 0.5, size * SHEET)
	draw_rect(sheet, PAPER)
	var pitch := GRID_METRES * _scale
	if pitch > 4.0:
		var bounds: Rect2 = _layout["bounds"]
		var line := _on_sheet(Vector2(floorf(bounds.position.x / GRID_METRES) * GRID_METRES,
				floorf(bounds.position.y / GRID_METRES) * GRID_METRES))
		line.x -= ceilf((line.x - sheet.position.x) / pitch) * pitch
		line.y -= ceilf((line.y - sheet.position.y) / pitch) * pitch
		var x := line.x
		while x < sheet.end.x:
			if x > sheet.position.x:
				draw_line(Vector2(x, sheet.position.y), Vector2(x, sheet.end.y), GRID, 1.0)
			x += pitch
		var y := line.y
		while y < sheet.end.y:
			if y > sheet.position.y:
				draw_line(Vector2(sheet.position.x, y), Vector2(sheet.end.x, y), GRID, 1.0)
			y += pitch
	draw_rect(sheet, PAPER_EDGE, false, 4.0)
	draw_rect(sheet.grow(-6.0), Color(PAPER_EDGE, 0.4), false, 1.5)

	## The rooms: dark under the picture, a faint outline for one through a doorway known of but
	## not been into yet.
	for room: int in _layout["rooms"]:
		var rect := _room_rect(room)
		if _dungeon.visited.has(room):
			draw_rect(rect, PAPER_DARK)
			continue
		for join: Dictionary in _layout["joins"]:
			if (join["a"] == room or join["b"] == room) and _known(join):
				draw_rect(rect.grow(-1.0), Color(INK, 0.35), false, 2.0)
				break


func _draw_pictures() -> void:
	if _dungeon == null:
		return
	for room: int in _layout["rooms"]:
		if not _dungeon.visited.has(room):
			continue
		var rect := _room_rect(room)
		var picture := DungeonAtlas.picture(_dungeon, room)
		if picture != null:
			_pictures.draw_texture_rect(picture, rect, false)
		else:
			## No picture (a machine with no screen): the floor, plain.
			_pictures.draw_rect(rect, FLOOR)


func _draw_marks() -> void:
	if _dungeon == null:
		return
	var font := get_theme_default_font()
	var here := _dungeon.area_at(player.global_position)
	var seen := _dungeon.visited
	for room: int in _layout["rooms"]:
		if not seen.has(room):
			continue
		_marks.draw_rect(_room_rect(room), INK, false, 3.0)
	if here >= 0 and seen.has(here):
		_marks.draw_rect(_room_rect(here).grow(2.0), HERE, false, 3.0)

	## The doorways: a gap in the wall between two rooms, a post at either side, and a gold lock
	## on a locked one.
	for join: Dictionary in _layout["joins"]:
		if not _known(join):
			continue
		var gap := _doorway(join)
		_marks.draw_rect(gap, FLOOR)
		var across: bool = join["across_x"]
		for end in [gap.position, gap.end - (Vector2(DOORWAY_DEPTH, POST) if across else Vector2(POST, DOORWAY_DEPTH))]:
			_marks.draw_rect(Rect2(end, Vector2(DOORWAY_DEPTH, POST) if across else Vector2(POST, DOORWAY_DEPTH)), INK)
		var door := _dungeon.links[join["link"]]["door"] as DungeonDoor
		if door != null and door.is_locked():
			var mark := Vector2(12, 12)
			var at := gap.get_center()
			_marks.draw_rect(Rect2(at - mark * 0.5, mark), INK)
			_marks.draw_rect(Rect2(at - mark * 0.5 + Vector2(2, 2), mark - Vector2(4, 4)), LOCK)

	## The chests not opened yet, in the rooms that have been found.
	for chest in _dungeon.chests:
		if not is_instance_valid(chest) or chest.is_open:
			continue
		var room := _dungeon.area_at(chest.global_position)
		if room < 0 or not seen.has(room):
			continue
		var local := _dungeon.to_local(chest.global_position)
		var at := _on_sheet(Vector2(local.x, local.z))
		var box := Vector2(16, 12) if chest == _dungeon.big_chest else Vector2(11, 8)
		var rect := Rect2(at - box * 0.5, box)
		_marks.draw_rect(rect.grow(2.0), INK)
		_marks.draw_rect(rect, CHEST)
		_marks.draw_rect(Rect2(rect.position + Vector2(0, box.y * 0.4), Vector2(box.x, 2.0)), CHEST_BAND)

	## The guardian, once its room is found.
	if _dungeon.boss != null and is_instance_valid(_dungeon.boss) and not _dungeon.boss.is_dead:
		var room := _dungeon.area_at(_dungeon.boss.global_position)
		if room >= 0 and seen.has(room):
			var local := _dungeon.to_local(_dungeon.boss.global_position)
			var centre := _on_sheet(Vector2(local.x, local.z)).clamp(
					_room_rect(room).position + Vector2(14, 14), _room_rect(room).end - Vector2(14, 14))
			_marks.draw_circle(centre, 13.0, INK)
			_marks.draw_circle(centre, 10.5, BOSS)
			_text(font, centre + Vector2(-4, 7), "!", 20, Color.WHITE)

	## The way in: a triangle at the door, pointing in.
	var entry := _dungeon.to_local(_dungeon.entry_position())
	var first := _dungeon.area_at(_dungeon.entry_position())
	if first >= 0:
		var at := _on_sheet(Vector2(entry.x, entry.z))
		at.y = minf(at.y, _room_rect(first).end.y)
		var tip := PackedVector2Array([at + Vector2(0, -2), at + Vector2(-11, 16), at + Vector2(11, 16)])
		_marks.draw_colored_polygon(tip, INK)
		_marks.draw_colored_polygon(PackedVector2Array([tip[0] + Vector2(0, 4), tip[1] + Vector2(3, -2),
				tip[2] + Vector2(-3, -2)]), WAY_IN)

	## Everyone who is down here.
	for pid in PlayerRegistry.all_pids():
		var body := PlayerRegistry.body_of(pid) as PlayerCharacter
		if body == null or not is_instance_valid(body) \
				or Dungeon.containing(get_tree(), body.global_position) != _dungeon:
			continue
		var at := _where(body.global_position)
		if at == Vector2.INF:
			continue
		var facing := body.facing()
		var forward := Vector2(facing.x, facing.z).normalized() * 11.0
		var sideways := Vector2(-forward.y, forward.x) * 0.6
		var arrow := PackedVector2Array([at + forward, at - forward * 0.7 + sideways,
				at - forward * 0.7 - sideways])
		var outline := PackedVector2Array(arrow)
		outline.append(arrow[0])
		_marks.draw_colored_polygon(arrow, body.archetype.color if not body.is_dead else Color(0.4, 0.4, 0.4))
		_marks.draw_polyline(outline, INK, 2.0, true)

	_text(font, _origin + Vector2(0, -16), _dungeon.display_name, 20, INK, Color(PAPER, 0.9))
	var keys := _dungeon.keys_held()
	var locked := 0
	for door in _dungeon.locks:
		if door.is_locked():
			locked += 1
	var rooms: int = (_layout["rooms"] as Dictionary).size()
	var found := 0
	for room: int in _layout["rooms"]:
		if seen.has(room):
			found += 1
	var words := "Rooms found: %d of %d" % [found, rooms]
	if keys > 0:
		words += "   ·   Keys: %d" % keys
	elif locked > 0:
		words += "   ·   A door is locked: find its key"
	_text(font, Vector2(size.x * (1.0 - SHEET) * 0.5 + 14, size.y * (1.0 + SHEET) * 0.5 - 14), words,
			13, INK, Color(PAPER, 0.9))


## Where a body at `at` goes on the map: where it stands on the floor plan, kept to the room it
## is in. INF if it is in none.
func _where(at: Vector3) -> Vector2:
	var area := _dungeon.area_at(at)
	if area < 0:
		return Vector2.INF
	var local := _dungeon.to_local(at)
	var rect := _room_rect(area)
	return _on_sheet(Vector2(local.x, local.z)).clamp(rect.position, rect.end)


func _text(font: Font, at: Vector2, text: String, font_size: int, color: Color,
		outline: Color = Color.BLACK) -> void:
	_marks.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 5, outline)
	_marks.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
