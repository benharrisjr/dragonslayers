class_name SplitScreen
extends Control

## Lays out one pane per local player and wires each to its own camera and HUD.
##
## All panes share a single World3D -- they are SubViewports inheriting the main window's world,
## not separate scenes -- so four players walking around one 256 m map costs one simulation and
## four camera renders rather than four of everything.
##
## Only *local* players get a pane. Remote players exist in the world and are drawn by whichever
## pane can see them, which is the whole distinction between a peer and a split-screen slot.

const MIN_PANE_SIZE := Vector2(160, 120)
## The HUD was drawn for a 1280x720 canvas; the project canvas is 1920x1080, so each pane lays
## its 2D overlay out at 1/1.5 size and stretches it back up. 3D rendering is unaffected.
const HUD_SCALE := 1.5
## Supersampling: the 3D drawn at this many times the pane's size across and scaled down. It
## smooths what 4x MSAA cannot (fine texture detail, shading), but 1.5x cost over a third of the
## frame rate on an M1, so it is off (1.0). Raise it for screenshots or a faster machine; the
## low tier always draws at 1.0.
const SUPERSAMPLE := 1.0

var panes: Array[SubViewportContainer] = []
var cameras: Array[PlayerCamera] = []
var huds: Array[PlayerHUD] = []

var _pids: Array[int] = []
## Which pane, if any, is currently being dragged with the right mouse button. There is one
## mouse for up to four seats, so the drag belongs to whichever pane it started in and stays
## there until the button comes up -- otherwise sweeping the cursor across a split would hand
## the camera to somebody else's player mid-turn.
var _look_pane: int = -1
## Pointers that came down on a pane's TouchControls, by id (a finger's index, or MOUSE_POINTER),
## and the pane each belongs to until it lifts.
const MOUSE_POINTER := -1
var _pointer_panes: Dictionary = {}
## The finger the engine is also reporting as a pretend mouse, and whether that finger went to
## the touch controls -- in which case the pretend mouse is thrown away, or it would click
## through them onto whatever monster is behind.
var _mouse_finger: int = -1
## Fingers that came down on nothing, by index, and the pane each is in: dragged, they turn that
## pane's camera, as the right mouse button does. A drag turns this many times what the same
## mouse movement would: a thumb has the width of the screen to cross, not a desk.
const FINGER_LOOK := 0.45
var _look_fingers: Dictionary = {}
var _drop_pretend_mouse: bool = false
var _join_hint: Label
var _hint_check: float = 0.0


func build(pids: Array[int]) -> void:
	_clear()
	_pids = pids
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS

	for index in pids.size():
		var pid := pids[index]
		var player := PlayerRegistry.body_of(pid) as PlayerCharacter
		if player == null:
			continue

		var container := SubViewportContainer.new()
		container.name = "Pane_%d" % pid
		container.stretch = true
		container.mouse_filter = Control.MOUSE_FILTER_PASS
		## The pane is drawn at the canvas size (1920x1080 across the window) and the window is
		## rarely exactly that. The project's canvas default is nearest-pixel (for the pixel
		## font), which resizes a picture by dropping or doubling pixels -- every edge came out
		## stepped and fine detail shimmered. Linear blends them, so a smaller window gets a
		## supersampled picture for free.
		container.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		add_child(container)

		var viewport := SubViewport.new()
		viewport.handle_input_locally = false
		## own_world_3d stays false so this viewport renders the window's shared World3D rather
		## than an empty one of its own.
		viewport.own_world_3d = false
		viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		## Each pane is its own viewport, so the project's MSAA setting does not reach it. 4x
		## smooths the terrain's cliff edges and the props' silhouettes; the low tier keeps 2x.
		viewport.msaa_3d = Viewport.MSAA_2X if GraphicsQuality.is_low() else Viewport.MSAA_4X
		container.add_child(viewport)

		var camera := PlayerCamera.new()
		camera.name = "Camera"
		viewport.add_child(camera)
		camera.setup(player, PlayerRegistry.slot_of(pid))

		var hud := PlayerHUD.new()
		hud.name = "HUD"
		viewport.add_child(hud)
		hud.setup(player)

		panes.append(container)
		cameras.append(camera)
		huds.append(hud)

	## Deferred because this runs during world build, before the first layout pass has given
	## this control a rect -- laying out against a zero-size parent collapses every pane to its
	## minimum size in the corner of the window.
	## A hint, under everything else here, for anyone on the couch with a spare controller.
	_join_hint = Label.new()
	_join_hint.name = "JoinHint"
	_join_hint.text = "Press Start on another controller to join"
	_join_hint.add_theme_font_size_override("font_size", 22)
	_join_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_join_hint.add_theme_constant_override("outline_size", 6)
	_join_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_join_hint)
	_update_join_hint()

	_layout.call_deferred()
	if not get_viewport().size_changed.is_connected(_layout):
		get_viewport().size_changed.connect(_layout)


## The players these panes show, in pane order.
func shown_pids() -> Array[int]:
	return _pids.duplicate()


func _process(delta: float) -> void:
	_hint_check -= delta
	if _hint_check <= 0.0:
		_hint_check = 0.5
		_update_join_hint()


## Shown while a seat is free here and a controller is connected that nobody is playing on.
func _update_join_hint() -> void:
	if _join_hint == null:
		return
	var spare := false
	if NetworkManager.local_slot_count < PlayerRegistry.MAX_LOCAL_SLOTS:
		for device in Input.get_connected_joypads():
			if not PlayerBindings.in_play(device, NetworkManager.local_slot_count):
				spare = true
	_join_hint.visible = spare
	_join_hint.reset_size()
	var full := get_viewport().get_visible_rect().size
	_join_hint.position = Vector2((full.x - _join_hint.size.x) * 0.5, full.y - _join_hint.size.y - 12.0)


## 1 = full screen, 2 = stacked, 3-4 = quad with the fourth cell left empty for three players.
## Stacked rather than side-by-side for two, because a wide short pane shows more of the terrain
## ahead than a tall narrow one -- and seeing the ledge ahead of you is the point.
func _layout() -> void:
	## Measured from the viewport, not from `size`: this control's parent is a plain Node, which
	## gives it no rect of its own to anchor against.
	var full := get_viewport_rect().size
	set_deferred("size", full)
	var count := panes.size()
	if count == 0:
		return
	for index in count:
		var pane := panes[index]
		var rect: Rect2
		match count:
			1:
				rect = Rect2(Vector2.ZERO, full)
			2:
				rect = Rect2(Vector2(0, index * full.y * 0.5), Vector2(full.x, full.y * 0.5))
			_:
				var column := index % 2
				var row := index / 2
				rect = Rect2(Vector2(column * full.x * 0.5, row * full.y * 0.5), full * 0.5)
		pane.position = rect.position
		## With stretch enabled the container drives its SubViewport's size, so setting it here
		## as well is both redundant and a warning every time the window changes.
		pane.size = rect.size.max(MIN_PANE_SIZE)
		var viewport := pane.get_child(0) as SubViewport
		if viewport != null:
			viewport.size_2d_override = Vector2i(pane.size / HUD_SCALE)
			viewport.size_2d_override_stretch = true
			viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			viewport.scaling_3d_scale = render_scale()


## How many 3D pixels each pane draws per pixel it shows, across.
func render_scale() -> float:
	return 1.0 if GraphicsQuality.is_low() else SUPERSAMPLE


## Click-to-target. There is one mouse for up to four seats, so the click belongs to whichever
## pane the cursor is actually in -- which also makes it work unchanged in single-player.
func _gui_input(event: InputEvent) -> void:
	var click := event as InputEventMouseButton
	if click == null or not click.pressed:
		return
	var index := _pane_at(click.position)
	if index < 0:
		return

	if click.button_index == MOUSE_BUTTON_LEFT:
		var player := PlayerRegistry.body_of(_pids[index]) as PlayerCharacter
		if player != null:
			player.targeting.pick_at(cameras[index].viewport_camera(),
					click.position - panes[index].position)
		return

	## A right-button drag turns the camera freely -- the mouse equivalent of holding Z or C. The
	## right button does nothing else. Started here rather than in _input so that Godot's own
	## hit-testing decides which pane the drag belongs to, in this control's coordinates,
	## instead of rect maths against raw screen positions that still carry the viewport's
	## transform.
	if click.button_index == MOUSE_BUTTON_RIGHT:
		begin_look(index)
		accept_event()


## The drag itself lives in _input because the pointer is captured for its duration: with the
## cursor hidden and locked there are no more GUI positions to route by, and capturing is what
## stops a long turn running out of screen and stalling half way round.
func _input(event: InputEvent) -> void:
	if _touch(event):
		get_viewport().set_input_as_handled()
		return
	var button := event as InputEventMouseButton
	if button != null and button.button_index == MOUSE_BUTTON_RIGHT and not button.pressed:
		if is_looking():
			end_look()
			get_viewport().set_input_as_handled()
		return

	if not is_looking():
		return
	var motion := event as InputEventMouseMotion
	if motion != null:
		cameras[_look_pane].apply_mouse_look(motion.relative)
		get_viewport().set_input_as_handled()


## Fingers, and the left mouse button, on the panes' touch controls. Each pointer is followed by
## its own id from where it comes down to where it lifts, so a thumb on the stick and another on
## the sword do not get in each other's way. True if the event was theirs.
func _touch(event: InputEvent) -> bool:
	if is_looking():
		return false
	var touched := event as InputEventScreenTouch
	var dragged := event as InputEventScreenDrag
	var click := event as InputEventMouseButton
	var motion := event as InputEventMouseMotion
	## The first finger down is also sent as a mouse. Its real events are handled below.
	if (click != null or motion != null) and event.device == InputEvent.DEVICE_ID_EMULATION:
		var drop := _drop_pretend_mouse
		if click != null and not click.pressed:
			_drop_pretend_mouse = false
		return drop
	if touched != null:
		var at: Vector2 = (make_input_local(touched) as InputEventScreenTouch).position
		if touched.pressed:
			var taken := _pointer_down(touched.index, at, true)
			## On nothing: still a tap on whatever is there (the pretend mouse picks a target),
			## and the start of a drag that turns the camera.
			if not taken and PlayerInput.enabled and _pane_at(at) >= 0:
				_look_fingers[touched.index] = _pane_at(at)
			if _mouse_finger < 0:
				_mouse_finger = touched.index
				_drop_pretend_mouse = taken
			return taken
		if _mouse_finger == touched.index:
			_mouse_finger = -1
		_look_fingers.erase(touched.index)
		return _pointer_up(touched.index)
	if dragged != null and _look_fingers.has(dragged.index):
		var looking: int = _look_fingers[dragged.index]
		if PlayerInput.enabled and looking < cameras.size():
			cameras[looking].apply_mouse_look(dragged.relative * FINGER_LOOK)
		return true
	if dragged != null:
		return _pointer_moved(dragged.index, (make_input_local(dragged) as InputEventScreenDrag).position)
	if click != null and click.button_index == MOUSE_BUTTON_LEFT:
		if click.pressed:
			return _pointer_down(MOUSE_POINTER, (make_input_local(click) as InputEventMouseButton).position, false)
		return _pointer_up(MOUSE_POINTER)
	if motion != null:
		return _pointer_moved(MOUSE_POINTER, (make_input_local(motion) as InputEventMouseMotion).position)
	return false


func _pointer_down(id: int, at: Vector2, finger: bool) -> bool:
	if not PlayerInput.enabled:
		return false
	## The map is over everything: a tap anywhere puts it away.
	if MapScreen.showing and finger:
		var main := get_parent() as Main
		if main != null:
			main.toggle_map()
			return true
	var index := _pane_at(at)
	if index < 0 or index >= huds.size() or huds[index].touch == null:
		return false
	if not huds[index].touch.pointer_down(id, (at - panes[index].position) / HUD_SCALE, finger):
		return false
	_pointer_panes[id] = index
	return true


func _pointer_moved(id: int, at: Vector2) -> bool:
	var index: int = _pointer_panes.get(id, -1)
	if index < 0 or index >= huds.size() or huds[index].touch == null:
		return false
	huds[index].touch.pointer_moved(id, (at - panes[index].position) / HUD_SCALE)
	return true


func _pointer_up(id: int) -> bool:
	var index: int = _pointer_panes.get(id, -1)
	_pointer_panes.erase(id)
	if index < 0 or index >= huds.size() or huds[index].touch == null:
		return false
	huds[index].touch.pointer_up(id)
	return true


## Hands the pointer to one pane's camera until end_look(). There is one mouse for up to four
## seats, so the drag stays with the pane it started in -- otherwise sweeping the cursor across a
## split would hand the camera to somebody else's player mid-turn.
func begin_look(pane_index: int) -> void:
	if pane_index < 0 or pane_index >= cameras.size():
		return
	_look_pane = pane_index
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func end_look() -> void:
	_look_pane = -1
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func is_looking() -> bool:
	return _look_pane >= 0 and _look_pane < cameras.size()


## Whichever pane contains a point in this control's coordinates, or -1.
func _pane_at(position: Vector2) -> int:
	for index in panes.size():
		if Rect2(panes[index].position, panes[index].size).has_point(position):
			return index
	return -1


func _clear() -> void:
	## Never leave the pointer captured behind a rebuilt screen -- the player would be left with
	## no cursor and no way to get it back.
	if _look_pane >= 0:
		_look_pane = -1
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for child in get_children():
		child.queue_free()
	_pointer_panes.clear()
	_look_fingers.clear()
	panes.clear()
	cameras.clear()
	huds.clear()
