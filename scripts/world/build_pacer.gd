class_name BuildPacer
extends RefCounted

## Lets a world be built over many frames instead of inside one, so that something can be drawn
## and clicked while it is: the loading screen's bar, or the title screen's buttons.
##
## GameWorld.build and Chunk.place call breathe() between pieces of work; it lets a frame go by
## only once `budget_ms` has been spent since the last one. With no pacer at all nothing waits and
## the build is finished by the time the call returns, as the tests and online matches need.

signal progressed(fraction: float, label: String)

## Milliseconds of building between frames. Small keeps a menu on top responsive; larger gets
## the world built sooner under a loading screen.
var budget_ms: float = 30.0
var fraction: float = 0.0
var label: String = ""

var _tree: SceneTree
var _since: int = 0


func _init(tree: SceneTree, budget: float = 30.0) -> void:
	_tree = tree
	budget_ms = budget
	_since = Time.get_ticks_usec()


## Says how far along the build is (0 to 1) and what it is doing now.
func stage(new_fraction: float, new_label: String) -> void:
	fraction = new_fraction
	label = new_label
	progressed.emit(fraction, label)


## Lets a frame be drawn if the budget is spent. Only then does it wait at all.
func breathe() -> void:
	if (Time.get_ticks_usec() - _since) < budget_ms * 1000.0:
		return
	var began := Time.get_ticks_usec()
	await _tree.process_frame
	_since = Time.get_ticks_usec()
	LoadTimer.skip(_since - began)


## Says the build has just been waiting (on a worker thread): the budget starts again from now.
func rested() -> void:
	_since = Time.get_ticks_usec()


## Draws frames until the WorkerThreadPool group task `task` is done.
func wait_for(task: int) -> void:
	while not WorkerThreadPool.is_group_task_completed(task):
		await _tree.process_frame
	_since = Time.get_ticks_usec()
