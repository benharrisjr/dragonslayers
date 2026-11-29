class_name LoadTimer
extends RefCounted

## `--load-times`: where the time goes between asking for a world and playing in it. Prints one
## table per world built -- the build's stages, then the first frames drawn afterwards, which is
## where a shader met for the first time is compiled.
##
## Stages are timed back to back: mark("paths") charges everything since the last mark to
## "paths". The same label met again (each chunk's props, say) adds to its total.

## Frames timed after a build, and how long one has to take to be listed on its own.
const FRAMES := 12
const SLOW_FRAME_MS := 25.0

static var enabled: bool = "--load-times" in OS.get_cmdline_user_args()

static var _totals: Dictionary = {}
## The longest single stretch charged to each label: how long a staged build holds a frame up.
static var _longest: Dictionary = {}
static var _order: Array[String] = []
static var _last: int = 0
static var _began: int = 0


## Starts a table: everything marked from here is part of it.
static func begin() -> void:
	if not enabled:
		return
	_totals.clear()
	_longest.clear()
	_order.clear()
	_began = Time.get_ticks_usec()
	_last = _began


## Charges the time since the last mark to `label`.
static func mark(label: String) -> void:
	if not enabled:
		return
	var now := Time.get_ticks_usec()
	add(label, now - _last)
	_last = now


## Charges `usec` to `label` without moving the clock, for something timed on its own.
static func add(label: String, usec: int) -> void:
	if not enabled:
		return
	if not _totals.has(label):
		_totals[label] = 0
		_longest[label] = 0
		_order.append(label)
	_totals[label] += usec
	_longest[label] = maxi(_longest[label], usec)


## Moves the clock on past `usec` spent on something that is not the build (a frame drawn
## between two pieces of it), so that the next mark is not charged for it.
static func skip(usec: int) -> void:
	if not enabled:
		return
	_last += usec
	add("(frames drawn meanwhile)", usec)


## Prints the table so far under `title`.
static func report(title: String) -> void:
	if not enabled:
		return
	var total := 0
	for label in _order:
		total += _totals[label]
	print("[load] %s: %.0f ms marked, %.0f ms on the clock" % [title, total / 1000.0,
			(Time.get_ticks_usec() - _began) / 1000.0])
	for label in _order:
		print("[load]   %-28s %8.1f ms   (longest piece %6.1f)" % [label, _totals[label] / 1000.0,
				_longest[label] / 1000.0])


## Times the next FRAMES frames and prints them: the first few carry the shader compiles.
static func watch_frames(tree: SceneTree, title: String) -> void:
	if not enabled:
		return
	var times: Array[float] = []
	var last := Time.get_ticks_usec()
	for _frame in FRAMES:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
	var total := 0.0
	var slow: Array[String] = []
	for index in times.size():
		total += times[index]
		if times[index] >= SLOW_FRAME_MS:
			slow.append("#%d %.0f" % [index + 1, times[index]])
	print("[load] %s: first %d frames took %.0f ms; slow ones (ms): %s" % [title, FRAMES, total,
			", ".join(slow) if not slow.is_empty() else "none"])
	print("[load] shader cache on disk: %d files" % _count_files("user://shader_cache"))


static func _count_files(path: String) -> int:
	var count := 0
	var dir := DirAccess.open(path)
	if dir == null:
		return 0
	for file in dir.get_files():
		count += 1
	for sub in dir.get_directories():
		count += _count_files(path.path_join(sub))
	return count
