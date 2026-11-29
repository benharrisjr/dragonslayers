class_name ShopPanel
extends Control

## What one player sees while talking to a keeper across their counter (Shop).
##
## At the shopkeeper's the stock is on the shelves and the cursor is in the world (Shop.point),
## moved from one thing to the next with the stick; this draws only the words, in a strip along
## the bottom of the pane: what the cursor is on, what it costs and what the party has to spend.
## At the Bug Collector's it is a short list of its own: sell a bug, sell them all, buy the net.
##
## Built like the gear panel and for the same reasons: it lives in that player's own pane, is
## driven by their own controls, and stops nobody else. Jump or any attack button trades;
## interact (the button that started the talk) ends it.

const CELL_SIZE := Vector2(120, 112)
const GOLD := Color(1.0, 0.9, 0.6)
const GEM_COLOR := Color(0.6, 0.95, 0.5)
## The Bug Collector's two offers that are not things for sale.
const SELL_ONE := &"sell_one"
const SELL_ALL := &"sell_all"

var player: PlayerCharacter

var _input: PlayerInput
var _shop: Shop
var _entries: Array[StringName] = []
var _selected: int = 0
var _cells: Array[Dictionary] = []
## The Bug Collector's list, and the shopkeeper's strip.
var _list: Control
var _row: HBoxContainer
var _strip: Control
var _title: Label
var _purse: Label
var _detail: Label
var _hint: Label
var _strip_name: Label
var _strip_price: Label
var _strip_detail: Label
var _strip_purse: Label
var _strip_hint: Label
## Starting the talk and trading can be the same click on a mouse, so the first frame is skipped.
var _just_opened: bool = false


func setup(target_player: PlayerCharacter) -> void:
	player = target_player
	_input = PlayerInput.new(player.slot())
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_build()
	player.shop_toggled.connect(_on_toggled)
	player.gear_changed.connect(_refresh)
	player.purse_changed.connect(_refresh)
	player.health_changed.connect(func(_now: int, _most: int) -> void: _refresh())
	GameState.gold_changed.connect(func(_gold: int) -> void: _refresh())
	SaveManager.keybinds_changed.connect(_refresh)


func _process(_delta: float) -> void:
	if not visible or player == null or _entries.is_empty():
		return
	## The camera keeps the shelves above the strip (PlayerCamera).
	player.shop_covered = _strip.size.y / maxf(size.y, 1.0) if _is_store() else 0.0
	if _just_opened:
		_just_opened = false
		return
	var across := _input.menu_step()
	var down := _input.menu_step_vertical()
	if across != 0 or down != 0:
		_move(across, down)
	var pressed := _input.jump_pressed()
	for hotkey in ItemDB.HOTKEY_COUNT:
		pressed = pressed or _input.item_pressed(hotkey)
	if pressed:
		trade()


## What the cursor is on: an item's id, or SELL_ONE / SELL_ALL.
func selected_item() -> StringName:
	return _entries[_selected] if _selected < _entries.size() else &""


func select(id: StringName) -> void:
	var index := _entries.find(id)
	if index >= 0:
		_selected = index
		_point()
		_refresh()


## Does what the cursor is on: buys it, or sells bugs.
func trade() -> bool:
	match selected_item():
		&"":
			return false
		SELL_ONE:
			return player.sell_bugs(1)
		SELL_ALL:
			return player.sell_bugs(player.bugs)
	return player.buy(selected_item())


func _move(across: int, down: int) -> void:
	var count := _entries.size()
	if across != 0:
		_selected = posmod(_selected + across, count)
	if down != 0 and _is_store():
		## To the shelf above or below, onto whatever is nearest under the cursor (the last shelf
		## may hold fewer, set out about its middle).
		var rows := ceili(float(count) / Shop.COLUMNS)
		var row := posmod(_selected / Shop.COLUMNS + down, rows)
		var here := _shop.shelf_spot(_selected).x
		var best := _selected
		var nearest := INF
		for index in range(row * Shop.COLUMNS, mini((row + 1) * Shop.COLUMNS, count)):
			var off := absf(_shop.shelf_spot(index).x - here)
			if off < nearest:
				nearest = off
				best = index
		_selected = best
	_point()
	_refresh()


func _is_store() -> bool:
	return is_instance_valid(_shop) and _shop.kind == Shop.Kind.STORE


func _point() -> void:
	if _is_store():
		_shop.point(player, _selected)


func _on_toggled(open: bool) -> void:
	visible = open
	if not open:
		_shop = null
		return
	_shop = player.shop
	player.shop_covered = 0.25 if player.shop.kind == Shop.Kind.STORE else 0.0
	_entries.clear()
	if _shop.kind == Shop.Kind.COLLECTOR:
		_entries.append(SELL_ONE)
		_entries.append(SELL_ALL)
	_entries.append_array(_shop.stock())
	## A talk starts on the first thing.
	_selected = 0
	_list.visible = not _is_store()
	_strip.visible = _is_store()
	if not _is_store():
		_fill_list()
	_just_opened = true
	_point()
	_refresh()


func _build() -> void:
	## The Bug Collector's list: a shade over the pane and a row of offers in the middle of it.
	_list = Control.new()
	_list.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_list)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.03, 0.06, 0.04, 0.68)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_child(shade)
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_list.add_child(centre)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	centre.add_child(column)
	_title = _label("Bug Collector", 26, GOLD)
	column.add_child(_title)
	_purse = _label("", 15, GEM_COLOR)
	column.add_child(_purse)
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", 8)
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_row)
	_detail = _label("", 15, Color(0.9, 0.93, 0.9))
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.custom_minimum_size = Vector2(3 * (CELL_SIZE.x + 8.0), 0.0)
	column.add_child(_detail)
	_hint = _label("", 12, Color(0.65, 0.7, 0.7))
	column.add_child(_hint)

	## The shopkeeper's strip, along the bottom: the shelves are the picture.
	_strip = PanelContainer.new()
	_strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_strip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.05, 0.06, 0.08, 0.82)
	box.border_color = GOLD.darkened(0.3)
	box.border_width_top = 2
	box.set_content_margin_all(8)
	_strip.add_theme_stylebox_override("panel", box)
	add_child(_strip)
	var lines := VBoxContainer.new()
	lines.add_theme_constant_override("separation", 2)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_strip.add_child(lines)
	var head := HBoxContainer.new()
	head.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_theme_constant_override("separation", 14)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_child(head)
	_strip_name = _label("", 20, GOLD)
	head.add_child(_strip_name)
	_strip_price = _label("", 18, GEM_COLOR)
	head.add_child(_strip_price)
	_strip_detail = _label("", 14, Color(0.9, 0.93, 0.9))
	_strip_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lines.add_child(_strip_detail)
	_strip_purse = _label("", 14, GEM_COLOR)
	lines.add_child(_strip_purse)
	_strip_hint = _label("", 12, Color(0.65, 0.7, 0.7))
	lines.add_child(_strip_hint)


## One cell for each of the Bug Collector's offers.
func _fill_list() -> void:
	for child in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	_cells.clear()
	for id in _entries:
		var frame := PanelContainer.new()
		frame.custom_minimum_size = CELL_SIZE
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_row.add_child(frame)
		var inner := VBoxContainer.new()
		inner.alignment = BoxContainer.ALIGNMENT_CENTER
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(inner)
		var icon := ItemIcon.new(ItemDB.NET if id in [SELL_ONE, SELL_ALL] else id, 44.0)
		icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		inner.add_child(icon)
		var name_label := _label("", 12, Color.WHITE)
		inner.add_child(name_label)
		var price := _label("", 12, GEM_COLOR)
		inner.add_child(price)
		_cells.append({"id": id, "frame": frame, "icon": icon, "name": name_label, "price": price})


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	label.add_theme_constant_override("outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


static func _gems(count: int) -> String:
	return "%d gem%s" % [count, "" if count == 1 else "s"]


static func _bugs(count: int) -> String:
	return "%d bug%s" % [count, "" if count == 1 else "s"]


func _refresh() -> void:
	if player == null or not visible or _entries.is_empty():
		return
	var slot := player.slot()
	var on_pad := PlayerBindings.on_pad(slot)
	var confirm := PlayerBindings.jump_label() if on_pad else "Space / click"
	var close := "D-pad Up" if on_pad else "F"
	var choose := "Stick / D-pad" if on_pad else "WASD"
	var id := selected_item()
	if _is_store():
		var cost := ItemDB.price(id)
		_strip_name.text = ItemDB.display_name(id)
		_strip_price.text = _gems(cost)
		if not player.can_take(id):
			_strip_detail.text = "You have no use for another."
			_strip_price.text = "full" if ItemDB.is_consumable(id) else "owned"
		elif GameState.gold < cost:
			_strip_detail.text = "%s  (%s more needed)" % [ItemDB.description(id),
					_gems(cost - GameState.gold)]
		else:
			_strip_detail.text = ItemDB.description(id)
		_strip_price.modulate = Color.WHITE if player.can_buy(id) else Color(1, 1, 1, 0.5)
		_strip_purse.text = "The party has %s" % _gems(GameState.gold)
		_strip_hint.text = "%s: choose    %s: buy    %s: leave" % [choose, confirm, close]
		return

	_purse.text = "You have %s  ·  the party has %s" % [_bugs(player.bugs), _gems(GameState.gold)]
	for index in _cells.size():
		var cell: Dictionary = _cells[index]
		var entry: StringName = cell["id"]
		var able := true
		var name_label := cell["name"] as Label
		var price := cell["price"] as Label
		match entry:
			SELL_ONE:
				able = player.bugs > 0
				name_label.text = "Sell a bug"
				price.text = "+%s" % _gems(ItemDB.BUG_VALUE)
			SELL_ALL:
				able = player.bugs > 0
				name_label.text = "Sell all %d" % player.bugs if player.bugs > 0 else "Sell all"
				price.text = "+%s" % _gems(player.bugs * ItemDB.BUG_VALUE)
			_:
				able = player.can_buy(entry)
				name_label.text = ItemDB.display_name(entry)
				price.text = _gems(ItemDB.price(entry)) if player.can_take(entry) \
						else ("full" if ItemDB.is_consumable(entry) else "owned")
		var chosen := index == _selected
		(cell["icon"] as ItemIcon).dimmed = not able
		name_label.modulate = Color.WHITE if able else Color(1, 1, 1, 0.45)
		price.modulate = Color.WHITE if able else Color(1, 1, 1, 0.45)
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.14, 0.2, 0.14, 0.94) if able else Color(0.1, 0.12, 0.16, 0.92)
		box.set_border_width_all(3 if chosen else 1)
		box.border_color = GOLD if chosen else Color(0.35, 0.38, 0.45)
		box.set_corner_radius_all(4)
		(cell["frame"] as PanelContainer).add_theme_stylebox_override("panel", box)
	match id:
		SELL_ONE, SELL_ALL:
			_detail.text = "\"I pay %s for every bug you bring me.\"" % _gems(ItemDB.BUG_VALUE) \
					if player.bugs > 0 else "\"Nothing for me? Catch some with a net and come back.\""
		_:
			var cost := ItemDB.price(id)
			if not player.can_take(id):
				_detail.text = "%s -- you have no use for another." % ItemDB.display_name(id)
			elif GameState.gold < cost:
				_detail.text = "%s -- %s  (%s more needed)" % [ItemDB.display_name(id),
						ItemDB.description(id), _gems(cost - GameState.gold)]
			else:
				_detail.text = "%s -- %s" % [ItemDB.display_name(id), ItemDB.description(id)]
	_hint.text = "%s: choose    %s: trade    %s: leave" % [choose, confirm, close]
