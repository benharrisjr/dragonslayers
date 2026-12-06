class_name PlayerHUD
extends Control

## One split-screen pane's overlay: hearts top left, the three equipped things top right (sword,
## shield, and whichever usable is on the third button), what this player has targeted, and the
## party's gold top centre for a few seconds whenever this player picks up a gem (GemTally).
##
## It lives inside that pane's SubViewport, so each of the four HUDs is naturally clipped to its
## own quarter of the window and nothing has to be positioned around the others.


var player: PlayerCharacter

var _hearts: HeartsDisplay
const ICON_SIZE := 40.0
## The touch layout (_build_equipped_for_thumb): how far from the pane's bottom right corner the
## buttons' arc runs, where on it each sits (degrees: 180 is straight left of the corner, 270
## straight up) and how big each is, in the order sword, shield, usable.
const THUMB_ARC := 235.0
const THUMB_ANGLES: Array[float] = [225.0, 197.0, 253.0]
const THUMB_SIZES: Array[float] = [116.0, 92.0, 92.0]
const SLOT_SIZE := Vector2(54, 54)

## One entry per button: {"frame", "icon", "label"}.
var _slots: Array[Dictionary] = []
var _passive_label: Label
var _inventory: InventoryPanel
var _gems: GemTally
var _bug_label: Label
var _armor_label: Label
var _shop: ShopPanel
var _wheel: GearWheel
## The stick and the buttons a finger or the mouse works (local players only).
var touch: TouchControls
var _target_label: Label
## The keys the party holds for the dungeon this player is in, under the hearts.
var _key_label: Label
var _keys_shown: int = -1
var _dungeon_map: DungeonMap
## The message box along the bottom of the pane (PlayerCharacter.announce), what it says, and
## its fade.
var _message: PanelContainer
var _message_lines: VBoxContainer
var _message_tween: Tween


func setup(target_player: PlayerCharacter) -> void:
	player = target_player
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()

	player.health_changed.connect(_on_health_changed)
	player.gear_changed.connect(_refresh_gear)
	## The Nintendo Layout switch changes which letters the hotkeys are printed with.
	SaveManager.keybinds_changed.connect(_refresh_gear)
	player.targeting.target_changed.connect(_on_target_changed)
	player.gem_collected.connect(_on_gem_collected)
	player.announced.connect(_on_announced)
	_on_health_changed(player.health, player.max_health)
	_refresh_gear()
	_on_target_changed(null)


func _process(_delta: float) -> void:
	## Readiness is polled rather than signalled: a cooldown changes every frame while it runs,
	## so a signal per frame per hotkey would be more machinery for the same result.
	if player == null:
		return
	for slot in _slots.size():
		var item: StringName = player.hotkeys[slot]
		(_slots[slot]["icon"] as ItemIcon).dimmed = item != &"" and not player.item_ready(item)
	var dungeon := Dungeon.containing(get_tree(), player.global_position)
	var keys := dungeon.keys_held() if dungeon != null else 0
	if keys != _keys_shown:
		_keys_shown = keys
		_key_label.text = "Key x%d" % keys if keys > 0 else ""


func _build() -> void:
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	root.position = Vector2(14, 10)
	root.add_theme_constant_override("separation", 4)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	_hearts = HeartsDisplay.new()
	root.add_child(_hearts)

	## Armour, under the hearts it protects, in the colour it dyes the clothes.
	_armor_label = _make_label("", 13, Color.WHITE)
	root.add_child(_armor_label)

	_build_equipped()

	## Passive gear: held, working, nothing to press.
	_passive_label = _make_label("", 12, Color(0.85, 0.9, 0.85))
	root.add_child(_passive_label)

	_bug_label = _make_label("", 13, Color(0.6, 0.95, 0.5))
	root.add_child(_bug_label)
	_key_label = _make_label("", 13, DungeonDoor.GOLD)
	root.add_child(_key_label)

	_gems = GemTally.new()
	_gems.name = "GemTally"
	add_child(_gems)

	## The boss bar belongs to the world rather than to this player, so it sits centred at the
	## top of the pane, above the target name.
	var dragon := get_tree().get_first_node_in_group("dragon") as Dragon
	if dragon != null:
		var boss_bar := BossBar.new()
		boss_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		boss_bar.position = Vector2(-180, 8)
		boss_bar.custom_minimum_size = Vector2(360, 0)
		add_child(boss_bar)
		boss_bar.setup(dragon)
		_gems.boss_bar = boss_bar

	## The gear panel, opened by this player alone with Select. Local players only: nobody
	## opens a panel for a body another machine is driving.
	if player.is_local_player():
		_inventory = InventoryPanel.new()
		add_child(_inventory)
		_inventory.setup(player)
		_wheel = GearWheel.new()
		add_child(_wheel)
		_wheel.setup(player)
		_shop = ShopPanel.new()
		add_child(_shop)
		_shop.setup(player)

	## Its dungeon's map, over the pane while the map is up (DungeonMap).
	_dungeon_map = DungeonMap.new()
	_dungeon_map.name = "DungeonMap"
	add_child(_dungeon_map)
	_dungeon_map.setup(player)

	_build_message()

	## Last, so its buttons are over the gear panel and can put it away again.
	if player.is_local_player():
		touch = TouchControls.new()
		touch.name = "TouchControls"
		add_child(touch)
		touch.setup(self, player)

	## Target name sits at the top centre of the pane rather than with the rest, because it
	## describes something out in the world instead of something about you.
	_target_label = _make_label("", 14, Color(1.0, 0.6, 0.55))
	_target_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_target_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_target_label.position = Vector2(-70, 52)
	_target_label.custom_minimum_size = Vector2(140, 0)
	add_child(_target_label)


## Top right: an icon for each button -- sword, shield, and the equipped usable -- with the
## button that fires it underneath. The third frame stays empty until a usable is found.
func _build_equipped() -> void:
	if TouchControls.sticks() and player.is_local_player():
		_build_equipped_for_thumb()
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.position += Vector2(-14, 10)
	for _slot in ItemDB.HOTKEY_COUNT:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 2)
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(column)
		var frame := PanelContainer.new()
		frame.custom_minimum_size = SLOT_SIZE
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.08, 0.1, 0.13, 0.78)
		box.set_border_width_all(2)
		box.border_color = Color(0.45, 0.5, 0.58)
		box.set_corner_radius_all(5)
		box.set_content_margin_all(7)
		frame.add_theme_stylebox_override("panel", box)
		column.add_child(frame)
		var icon := ItemIcon.new(&"", ICON_SIZE)
		frame.add_child(icon)
		var label := _make_label("", 12, Color.WHITE)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		column.add_child(label)
		_slots.append({"frame": frame, "icon": icon, "label": label})


## On a touch screen the frames are buttons for the right thumb: round, large, and along an arc
## about the pane's bottom right corner, the sword in the middle of it and largest. Nothing is
## written under them: there are no keys.
func _build_equipped_for_thumb() -> void:
	for slot in ItemDB.HOTKEY_COUNT:
		var side: float = THUMB_SIZES[mini(slot, THUMB_SIZES.size() - 1)]
		var frame := PanelContainer.new()
		frame.custom_minimum_size = Vector2(side, side)
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.08, 0.1, 0.13, 0.62)
		box.set_border_width_all(3)
		box.border_color = Color(0.7, 0.76, 0.86, 0.9)
		box.set_corner_radius_all(int(side / 2.0))
		box.corner_detail = 12
		box.anti_aliasing = true
		box.set_content_margin_all(side * 0.2)
		frame.add_theme_stylebox_override("panel", box)
		add_child(frame)
		var icon := ItemIcon.new(&"", side * 0.6)
		frame.add_child(icon)
		var label := _make_label("", 12, Color.WHITE)
		label.visible = false
		add_child(label)
		_slots.append({"frame": frame, "icon": icon, "label": label})
	resized.connect(_place_thumb_buttons)
	_place_thumb_buttons()


func _place_thumb_buttons() -> void:
	var inset := TouchControls.safe_inset(self)
	var corner := size - Vector2(inset.z, inset.w)
	for slot in _slots.size():
		var frame := _slots[slot]["frame"] as Control
		var angle := deg_to_rad(THUMB_ANGLES[mini(slot, THUMB_ANGLES.size() - 1)])
		var centre := corner + Vector2(cos(angle), sin(angle)) * THUMB_ARC
		frame.size = frame.custom_minimum_size
		frame.position = centre - frame.size / 2.0


## Where equipment frame `slot` is, in this HUD's coordinates.
func slot_rect(slot: int) -> Rect2:
	return (_slots[slot]["frame"] as Control).get_global_rect()


## Lights an equipment frame while it is held down.
func set_slot_pressed(slot: int, pressed: bool) -> void:
	(_slots[slot]["frame"] as Control).modulate = Color(1.5, 1.5, 1.3) if pressed else Color.WHITE


## A tap at `at` while the gear panel is open: true if it was on one of its cells.
func tap_inventory(at: Vector2) -> bool:
	return _inventory != null and _inventory.tap(at)


## A dark box with a gold rule along the bottom of the pane, hidden until there is something to
## say -- like the text box of an old adventure game.
func _build_message() -> void:
	_message = PanelContainer.new()
	_message.name = "Message"
	_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_message.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_message.offset_bottom = -24
	_message.custom_minimum_size = Vector2(420, 0)
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.06, 0.08, 0.88)
	box.border_color = ShopPanel.GOLD.darkened(0.2)
	box.set_border_width_all(2)
	box.set_corner_radius_all(6)
	box.content_margin_left = 22
	box.content_margin_right = 22
	box.content_margin_top = 12
	box.content_margin_bottom = 12
	_message.add_theme_stylebox_override("panel", box)
	_message_lines = VBoxContainer.new()
	_message_lines.add_theme_constant_override("separation", 4)
	_message_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message.add_child(_message_lines)
	_message.visible = false
	add_child(_message)


func _on_announced(lines: PackedStringArray, seconds: float) -> void:
	for child in _message_lines.get_children():
		child.queue_free()
	for index in lines.size():
		var label := _make_label(lines[index], 22 if index == 0 else 17,
				Color.WHITE if index == 0 else ShopPanel.GOLD)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_message_lines.add_child(label)
	if _message_tween != null:
		_message_tween.kill()
	_message.visible = true
	_message.modulate.a = 0.0
	_message_tween = create_tween()
	_message_tween.tween_property(_message, "modulate:a", 1.0, 0.2)
	_message_tween.tween_interval(maxf(seconds - 0.5, 0.2))
	_message_tween.tween_property(_message, "modulate:a", 0.0, 0.3)
	_message_tween.tween_callback(func() -> void: _message.visible = false)


func _make_label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _on_health_changed(value: int, maximum: int) -> void:
	_hearts.set_health(value, maximum)


func _refresh_gear() -> void:
	var slot_of_player := player.slot()
	for slot in _slots.size():
		var item: StringName = player.hotkeys[slot]
		(_slots[slot]["icon"] as ItemIcon).item_id = item
		var label := _slots[slot]["label"] as Label
		label.text = PlayerBindings.hotkey_label(slot_of_player, slot)
		label.modulate = Color.WHITE if item != &"" else Color(1, 1, 1, 0.4)
	var passive: PackedStringArray = []
	for item in player.gear:
		if ItemDB.is_passive(item):
			passive.append(ItemDB.display_name(item))
	_passive_label.text = "  ".join(passive)
	match player.armor_level:
		1:
			_armor_label.text = "Armor I  ·  half damage"
			_armor_label.add_theme_color_override("font_color", Color(0.45, 0.65, 1.0))
		2:
			_armor_label.text = "Armor II  ·  quarter damage"
			_armor_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.38))
		_:
			_armor_label.text = ""
			_armor_label.add_theme_color_override("font_color", Color.WHITE)
	## A better weapon than the hero started with is named beside it, and so is whatever an
	## upgrade has put in their other hand.
	var arms: PackedStringArray = []
	if player.weapon_level > 0:
		arms.append(String(player.weapon()["name"]))
	if player.off_hand_level > 0:
		arms.append(String(player.off_hand()["name"]))
	if _armor_label.text != "":
		arms.insert(0, _armor_label.text)
	_armor_label.text = "  ·  ".join(arms)
	## Hidden until there is something to count, so it is not clutter before the first catch.
	_bug_label.text = "%d bug%s" % [player.bugs, "" if player.bugs == 1 else "s"] \
			if player.bugs > 0 or player.has_item(ItemDB.NET) else ""


func _on_gem_collected(amount: int) -> void:
	_gems.show_gem(amount, GameState.gold)


func _on_target_changed(target: Combatant) -> void:
	if target == null:
		_target_label.text = ""
		return
	var monster := target as Monster
	_target_label.text = monster.data.display_name if monster != null else "Target"
