class_name LoadingScreen
extends CanvasLayer

## What is on screen while a world is built: a bar that fills as the build goes (BuildPacer) and a
## line saying what is being made. It covers everything under it, the panes included, so the first
## frames of a new world -- where every shader met for the first time is compiled -- are drawn
## behind it rather than as a stutter in front of the players.

const BACKDROP := Color(0.08, 0.1, 0.12)
const BAR_COLOR := Color(0.95, 0.72, 0.28)
const BAR_SIZE := Vector2(520.0, 22.0)
## Seconds the screen takes to fade away once the world is ready.
const FADE_OUT := 0.35
## How quickly the bar catches up with the build, in bar-lengths a second.
const BAR_SPEED := 1.6

var _root: Control
var _bar: ProgressBar
var _stage: Label
var _target: float = 0.0
var _closing: bool = false


func _init() -> void:
	name = "LoadingScreen"
	## Over the match and its menus; under SceneManager's fade (100).
	layer = 90
	process_mode = Node.PROCESS_MODE_ALWAYS

	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	## Nothing under it is to be clicked while it is up.
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var backdrop := ColorRect.new()
	backdrop.color = BACKDROP
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(backdrop)

	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(centre)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 18)
	centre.add_child(column)

	var title := Label.new()
	title.text = "Loading"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", FontSizes.HEADING_LARGE)
	title.add_theme_color_override("font_color", UiTheme.TEXT_HEADING)
	column.add_child(title)

	_bar = ProgressBar.new()
	_bar.custom_minimum_size = BAR_SIZE
	_bar.min_value = 0.0
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.show_percentage = false
	column.add_child(_bar)
	PixelBar.attach(_bar, false).set_fill_color(BAR_COLOR)

	_stage = Label.new()
	_stage.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage.add_theme_font_size_override("font_size", FontSizes.BODY)
	_stage.add_theme_color_override("font_color", UiTheme.TEXT_MUTED)
	## Kept its height while empty, so the bar does not jump when the first line arrives.
	_stage.text = " "
	column.add_child(_stage)


## Follows a staged build: the bar and the line under it show where the build has got to.
func follow(pacer: BuildPacer) -> void:
	pacer.progressed.connect(set_progress)
	set_progress(pacer.fraction, pacer.label)


func set_progress(fraction: float, label: String) -> void:
	_target = clampf(fraction, 0.0, 1.0)
	if label != "":
		_stage.text = label


func _process(delta: float) -> void:
	if _bar.value < _target:
		_bar.value = minf(_target, _bar.value + BAR_SPEED * delta)


## Fades away and frees itself.
func finish() -> void:
	if _closing:
		return
	_closing = true
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.value = 1.0
	var fade := create_tween()
	fade.tween_property(_root, "modulate:a", 0.0, FADE_OUT)
	fade.tween_callback(queue_free)
