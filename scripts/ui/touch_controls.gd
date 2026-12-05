class_name TouchControls
extends Control

## What a finger (or the mouse) can do in one pane's HUD: the three equipment frames top right
## are buttons, pressed and held like the keys they stand for; under them Map, Gear and Menu
## open the map, this player's gear panel and the options; the gear panel's cells are tapped to
## equip; and, on a touch screen, a stick bottom left walks.
##
## Nothing here is a Button. Godot's own controls follow one pointer (the mouse, or the first
## finger pretending to be it), and a thumb on the stick must not stop another pressing the
## sword. So SplitScreen hands every pointer here by its own id (pointer_down / _moved / _up),
## and each is followed separately until it lifts.
##
## It plays by pressing the player's own input actions (p0_item_1, p0_left...), so everything
## that reads PlayerInput -- the hero, the gear panel, the shop -- works without knowing.

const BUTTONS: Array[String] = ["Map", "Gear", "Menu"]
const BUTTON_SIZE := Vector2(54, 30)
## How far outside a frame or button a press still counts (HUD pixels): fingers are not cursors.
const SLACK := 6.0
## The stick: how far the thumb pulls the knob for full speed, the knob's own size, where it
## rests (from the pane's bottom left), and how much of the pane starts it -- wherever in that
## corner the thumb comes down is its centre.
const STICK_REACH := 62.0
const KNOB := 26.0
const STICK_REST := Vector2(120, 120)
const STICK_ZONE := Vector2(0.45, 0.62)
const STICK_DEAD := 0.12

## Whether the stick is offered: on a touch screen, or anywhere with `--touch` (to try it with
## the mouse).
static var _sticks: int = -1

var hud: PlayerHUD
var player: PlayerCharacter

var _prefix: String
var _buttons: Array[PanelContainer] = []
## Pointer id -> what it is holding: {"what": "slot", "slot": n}, {"what": "stick"} or
## {"what": "tap"} (pressed something that needs no release).
var _pointers: Dictionary = {}
## The input actions held down from here, so only those are let go.
var _held: Dictionary = {}
var _stick_from := Vector2.ZERO
var _stick := Vector2.ZERO
var _stick_held := false


static func sticks() -> bool:
	if _sticks < 0:
		_sticks = 1 if Platform.is_touch_device() or "--touch" in OS.get_cmdline_user_args() else 0
	return _sticks == 1


func setup(owner_hud: PlayerHUD, target_player: PlayerCharacter) -> void:
	hud = owner_hud
	player = target_player
	_prefix = "p%d_" % player.slot()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	resized.connect(queue_redraw)


func _exit_tree() -> void:
	release_all()


## Lets go of everything: the pane is going, or a menu has taken the controls.
func release_all() -> void:
	for action: String in _held.keys():
		Input.action_release(action)
	_held.clear()
	for id: int in _pointers.keys():
		var holding: Dictionary = _pointers[id]
		if holding["what"] == "slot":
			hud.set_slot_pressed(int(holding["slot"]), false)
	_pointers.clear()
	_stick_held = false
	_stick = Vector2.ZERO
	queue_redraw()


func _process(_delta: float) -> void:
	if not PlayerInput.enabled and not _pointers.is_empty():
		release_all()


## A pointer has come down at `at` (HUD coordinates). True if it landed on something here, in
## which case its moves and its lifting belong here too.
func pointer_down(id: int, at: Vector2, _finger: bool) -> bool:
	if not PlayerInput.enabled or player == null:
		return false
	for index in _buttons.size():
		if _buttons[index].get_global_rect().grow(SLACK).has_point(at):
			_pointers[id] = {"what": "tap"}
			_press_button(index)
			return true
	if player.inventory_open:
		## The gear panel has the pane: a cell equips, anywhere else puts the panel away.
		_pointers[id] = {"what": "tap"}
		if not hud.tap_inventory(at):
			player.set_inventory_open(false)
		return true
	for slot in ItemDB.HOTKEY_COUNT:
		if hud.slot_rect(slot).grow(SLACK).has_point(at):
			_pointers[id] = {"what": "slot", "slot": slot}
			_hold("%sitem_%d" % [_prefix, slot + 1], 1.0)
			hud.set_slot_pressed(slot, true)
			return true
	if sticks() and not _stick_held and _in_stick_zone(at):
		_pointers[id] = {"what": "stick"}
		_stick_held = true
		_stick_from = at
		_steer(Vector2.ZERO)
		return true
	return false


func pointer_moved(id: int, at: Vector2) -> void:
	var holding: Dictionary = _pointers.get(id, {})
	if holding.get("what", "") != "stick":
		return
	var pull := (at - _stick_from) / STICK_REACH
	## Past the rim the stick's centre is dragged along, so turning back answers at once.
	if pull.length() > 1.0:
		_stick_from = at - pull.normalized() * STICK_REACH
		pull = pull.normalized()
	_steer(pull)


func pointer_up(id: int) -> void:
	var holding: Dictionary = _pointers.get(id, {})
	_pointers.erase(id)
	match holding.get("what", ""):
		"slot":
			var slot := int(holding["slot"])
			## Let go only when no other finger is still on the same frame.
			for other: Dictionary in _pointers.values():
				if other["what"] == "slot" and int(other["slot"]) == slot:
					return
			_let_go("%sitem_%d" % [_prefix, slot + 1])
			hud.set_slot_pressed(slot, false)
		"stick":
			_stick_held = false
			_steer(Vector2.ZERO)


## Where the stick points: x right, y down the screen, no longer than 1.
func stick_vector() -> Vector2:
	return _stick


func button_rect(index: int) -> Rect2:
	return _buttons[index].get_global_rect()


func _in_stick_zone(at: Vector2) -> bool:
	return at.x < size.x * STICK_ZONE.x and at.y > size.y * (1.0 - STICK_ZONE.y)


func _steer(pull: Vector2) -> void:
	_stick = pull if pull.length() > STICK_DEAD else Vector2.ZERO
	## PlayerInput's y is "away from the camera": up the screen.
	_hold_or_drop(_prefix + "right", _stick.x)
	_hold_or_drop(_prefix + "left", -_stick.x)
	_hold_or_drop(_prefix + "down", _stick.y)
	_hold_or_drop(_prefix + "up", -_stick.y)
	queue_redraw()


func _hold_or_drop(action: String, strength: float) -> void:
	if strength > 0.01:
		_hold(action, strength)
	else:
		_let_go(action)


func _hold(action: String, strength: float) -> void:
	if not InputMap.has_action(action):
		return
	_held[action] = true
	Input.action_press(action, clampf(strength, 0.0, 1.0))


func _let_go(action: String) -> void:
	if _held.erase(action):
		Input.action_release(action)


func _press_button(index: int) -> void:
	var main := _main()
	match BUTTONS[index]:
		"Map":
			if main != null:
				main.toggle_map()
		"Gear":
			player.set_inventory_open(not player.inventory_open)
		"Menu":
			if main != null:
				main.toggle_options()


func _main() -> Main:
	var node: Node = self
	while node != null:
		if node is Main:
			return node as Main
		node = node.get_parent()
	return null


## Map, Gear and Menu in a row under the equipment frames.
func _build() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	for text in BUTTONS:
		var frame := PanelContainer.new()
		frame.custom_minimum_size = BUTTON_SIZE
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.08, 0.1, 0.13, 0.78)
		box.set_border_width_all(2)
		box.border_color = Color(0.45, 0.5, 0.58)
		box.set_corner_radius_all(5)
		box.set_content_margin_all(4)
		frame.add_theme_stylebox_override("panel", box)
		row.add_child(frame)
		var label := Label.new()
		label.text = text
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.add_theme_font_size_override("font_size", 13)
		label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		label.add_theme_constant_override("outline_size", 4)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(label)
		_buttons.append(frame)
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	## Under the frames (54) and the key written beneath each.
	row.position += Vector2(-14, 10 + PlayerHUD.SLOT_SIZE.y + 30)


func _draw() -> void:
	if not sticks():
		return
	var centre := _stick_from if _stick_held else Vector2(STICK_REST.x, size.y - STICK_REST.y)
	var strength := 0.55 if _stick_held else 0.3
	draw_circle(centre, STICK_REACH + KNOB * 0.5, Color(0.08, 0.1, 0.13, 0.45 * strength / 0.55))
	draw_arc(centre, STICK_REACH + KNOB * 0.5, 0.0, TAU, 48, Color(0.8, 0.85, 0.95, strength), 2.0, true)
	draw_circle(centre + _stick * STICK_REACH, KNOB, Color(0.9, 0.93, 1.0, strength + 0.15))
