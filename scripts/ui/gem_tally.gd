class_name GemTally
extends HBoxContainer

## The party's gold, at the top centre of a pane: shown the moment this player picks up a gem,
## with that gem spinning beside the number, then slid up out of sight after a few seconds.
## Hidden the rest of the time, so it is only on screen when it has news.

## Seconds it stays after the last gem before it slides away, and how long the slide takes.
const SHOW_FOR := 5.0
const SLIDE := 0.35
## Top of the pane, and where it sits while the boss bar is up (it goes under the bar and the target's name).
const TOP := 8.0
const UNDER_BOSS_BAR := 76.0
const GEM_SIZE := 44

var boss_bar: Control

var _label: Label
var _view: SubViewport
var _holder: Node3D
var _gem: Node3D
var _left := 0.0
var _slide: Tween


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 2)
	alignment = BoxContainer.ALIGNMENT_CENTER

	## The gem itself, in a little world of its own with a camera and a light.
	var frame := SubViewportContainer.new()
	frame.custom_minimum_size = Vector2(GEM_SIZE, GEM_SIZE)
	frame.stretch = true
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)
	_view = SubViewport.new()
	_view.own_world_3d = true
	_view.transparent_bg = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	frame.add_child(_view)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.95
	camera.position = Vector3(0.0, 0.2, 2.0)
	camera.rotation.x = -0.12
	_view.add_child(camera)
	var light := DirectionalLight3D.new()
	light.rotation = Vector3(-0.8, 0.6, 0.0)
	_view.add_child(light)
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_CLEAR_COLOR
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color(0.8, 0.8, 0.85)
	sky.environment.ambient_light_energy = 0.6
	_view.add_child(sky)
	_holder = Node3D.new()
	_holder.rotation.x = 0.25
	_view.add_child(_holder)

	_label = Label.new()
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_color", Color.WHITE)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_label.add_theme_constant_override("outline_size", 5)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)

	visible = false
	set_process(false)


## A gem worth `amount` was just picked up, and the party now has `total`.
func show_gem(amount: int, total: int) -> void:
	if _gem != null:
		_holder.remove_child(_gem)
		_gem.queue_free()
	_gem = Gem.build(amount)
	_gem.scale = Vector3.ONE
	_holder.add_child(_gem)
	_label.text = str(total)
	if _slide != null:
		_slide.kill()
		_slide = null
	_left = SHOW_FOR
	visible = true
	set_process(true)
	reset_size()
	_place()
	position.y = _top()


func _process(delta: float) -> void:
	_holder.rotation.y += delta * 2.6
	_place()
	if _slide != null:
		return
	position.y = _top()
	_left -= delta
	if _left <= 0.0:
		_slide = create_tween()
		_slide.tween_property(self, "position:y", -size.y - 8.0, SLIDE) \
				.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_slide.tween_callback(_hide)


func _hide() -> void:
	_slide = null
	visible = false
	set_process(false)


## Centred across the top: its width changes with the number, and the pane's with the window.
func _place() -> void:
	position.x = roundf((get_parent_area_size().x - size.x) * 0.5)


func _top() -> float:
	return UNDER_BOSS_BAR if boss_bar != null and boss_bar.visible else TOP
