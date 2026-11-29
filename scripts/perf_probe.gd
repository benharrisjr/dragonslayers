class_name PerfProbe
extends Node

## Samples frame cost and what the renderer is actually being asked to do.
##
##   Godot --path . --disable-vsync -- --solo --slots=2 --seed=4242 --perf
##
## `--perf-parts` instead switches one part of the picture off at a time and says what each saves,
## against the whole measured just before and after it. Parts overlap, so they do not add up; and
## what hides something else (a tree, a cliff) can come out as costing less than nothing.
##
## Exists because "it stutters" has several possible causes that call for different fixes --
## too many draw calls, too much skinned animation, or physics -- and guessing between them
## wastes more time than measuring does.

const WARMUP := 4.0
const SAMPLE := 6.0


var _elapsed: float = 0.0
var _samples: int = 0
var _worst_frame: float = 0.0
var _total_frame: float = 0.0
var _draw_calls: float = 0.0
var _objects: float = 0.0
var _primitives: float = 0.0
var _process_time: float = 0.0
var _physics_time: float = 0.0
var _done: bool = false
var parts := false


func _ready() -> void:
	if parts:
		_measure_parts()


func _process(delta: float) -> void:
	if _done or parts:
		return
	_elapsed += delta
	if _elapsed < WARMUP:
		return

	_samples += 1
	_total_frame += delta
	## The worst frame matters more than the average: a stutter is one long frame, and an
	## average hides it completely.
	_worst_frame = maxf(_worst_frame, delta)
	_draw_calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	_objects += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
	_primitives += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	_process_time += Performance.get_monitor(Performance.TIME_PROCESS)
	_physics_time += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)

	if _elapsed < WARMUP + SAMPLE:
		return
	_done = true
	_report()
	get_tree().quit()


func _report() -> void:
	var n := maxf(1.0, float(_samples))
	print("\n=== performance (%d frames, %d panes) ===" % [
		_samples, PlayerRegistry.local_pids().size()])
	print("  fps avg        %.1f" % (n / _total_frame))
	print("  frame avg      %.2f ms" % (_total_frame / n * 1000.0))
	print("  frame worst    %.2f ms" % (_worst_frame * 1000.0))
	print("  process        %.2f ms" % (_process_time / n * 1000.0))
	print("  physics        %.2f ms" % (_physics_time / n * 1000.0))
	print("  draw calls     %.0f" % (_draw_calls / n))
	print("  objects drawn  %.0f" % (_objects / n))
	print("  primitives     %.0f" % (_primitives / n))
	print("  scene nodes    %d" % get_tree().get_node_count())
	var total := 0
	var drawn := 0
	var thinking := 0
	var animating := 0
	for node in get_tree().get_nodes_in_group("monsters"):
		var monster := node as Monster
		if monster == null:
			continue
		total += 1
		if monster.visible:
			drawn += 1
		if not monster._dormant:
			thinking += 1
		if monster.visual != null and monster.visual.animation_player != null \
				and monster.visual.animation_player.active:
			animating += 1
	print("  monsters       %d (%d drawn, %d thinking, %d animating)" % [
		total, drawn, thinking, animating])
	print("  fire patches   %d" % _count_of("FirePatch"))



func _count_of(type_name: String) -> int:
	var count := 0
	for node in GameWorld.effects_root(get_tree()).get_children():
		if node.get_class() == "Node3D" and node.get_script() != null \
				and node.get_script().get_global_name() == type_name:
			count += 1
	return count


func _measure_parts() -> void:
	await get_tree().create_timer(WARMUP + 2.0).timeout
	print("\n=== what each part costs (%d panes) ===" % PlayerRegistry.local_pids().size())
	var whole: float = await _average()
	print("  %-28s %6.2f ms" % ["everything", whole])
	var offs := _parts()
	for part: String in offs:
		var undo: Callable = (offs[part] as Callable).call()
		var without: float = await _average()
		undo.call()
		var after: float = await _average()
		var now := (whole + after) * 0.5
		print("  %-28s %6.2f ms  (%.2f -> %.2f)" % [part, now - without, now, without])
		whole = after
	get_tree().quit()


## The mean frame over a couple of seconds, once what was just switched has settled.
func _average() -> float:
	for _i in 20:
		await get_tree().process_frame
	var from := Time.get_ticks_usec()
	var frames := 0
	while Time.get_ticks_usec() - from < 2000000:
		await get_tree().process_frame
		frames += 1
	return (Time.get_ticks_usec() - from) / 1000.0 / frames


## Each part's name, and what switches it off and gives what switches it on again.
func _parts() -> Dictionary:
	var root := get_tree().root
	var nodes := func(test: Callable) -> Array:
		return root.find_children("*", "Node", true, false).filter(test)
	var hide := func(test: Callable) -> Callable:
		return func() -> Callable:
			var hidden: Array = nodes.call(func(node: Node) -> bool:
				return "visible" in node and node.get("visible") and test.call(node))
			for node: Node in hidden:
				node.set("visible", false)
			return func() -> void:
				for node: Node in hidden:
					if is_instance_valid(node):
						node.set("visible", true)
	var swap := func(kind: String, property: String, value: Variant) -> Callable:
		return func() -> Callable:
			var old := {}
			var found := root.find_children("*", kind, true, false)
			if kind == "Viewport":
				found = root.find_children("*", "SubViewport", true, false)
			for node: Node in found:
				old[node] = node.get(property)
				node.set(property, value)
			return func() -> void:
				for node: Node in old:
					if is_instance_valid(node):
						node.set(property, old[node])
	var material := func(match_file: String) -> Callable:
		return func() -> Callable:
			var flat := StandardMaterial3D.new()
			flat.vertex_color_use_as_albedo = true
			var old := {}
			for node: Node in nodes.call(func(n: Node) -> bool: return n is MeshInstance3D and n.mesh != null):
				var mesh := node as MeshInstance3D
				for surface in mesh.mesh.get_surface_count():
					var drawn := mesh.get_active_material(surface) as ShaderMaterial
					if drawn != null and drawn.shader != null and drawn.shader.code.contains(match_file):
						old[mesh] = mesh.material_override
						mesh.material_override = flat
			return func() -> void:
				for mesh: MeshInstance3D in old:
					if is_instance_valid(mesh):
						mesh.material_override = old[mesh]
	var environment := func(property: String, value: Variant) -> Callable:
		return func() -> Callable:
			var env := get_tree().root.find_children("*", "WorldEnvironment", true, false)
			var old := {}
			for node: WorldEnvironment in env:
				if node.environment != null:
					old[node.environment] = node.environment.get(property)
					node.environment.set(property, value)
			return func() -> void:
				for e: Environment in old:
					e.set(property, old[e])
	var pause := func() -> Callable:
		get_tree().paused = true
		return func() -> void: get_tree().paused = false
	var all := {
		"all 3D drawing": swap.call("SubViewport", "disable_3d", true),
		"3/4 of the pixels": swap.call("SubViewport", "scaling_3d_scale", 0.5),
		"MSAA": swap.call("SubViewport", "msaa_3d", Viewport.MSAA_DISABLED),
		"MSAA 4x to 2x": swap.call("SubViewport", "msaa_3d", Viewport.MSAA_2X),
		"sun shadows": swap.call("DirectionalLight3D", "shadow_enabled", false),
		"second shadow split": swap.call("DirectionalLight3D", "directional_shadow_mode",
				DirectionalLight3D.SHADOW_ORTHOGONAL),
		"shadow split blending": swap.call("DirectionalLight3D", "directional_shadow_blend_splits", false),
		"torches and lamps": hide.call(func(n: Node) -> bool: return n is OmniLight3D or n is SpotLight3D),
		"colour grade": environment.call("adjustment_enabled", false),
		"fog": environment.call("fog_enabled", false),
		"ground shader": material.call("uniform float ledge_spacing"),
		"pine shader": material.call("uniform vec3 bark_dark"),
		"pines": hide.call(func(n: Node) -> bool: return n.has_meta("layers")),
		"broadleaves and palms": hide.call(func(n: Node) -> bool: return n.has_meta("kind") and n.get_parent() != null and n.get_parent().name == &"Props"),
		"grass and other tufts": hide.call(func(n: Node) -> bool: return n is MultiMeshInstance3D),
		"particles": hide.call(func(n: Node) -> bool: return n is GPUParticles3D or n is CPUParticles3D),
		"monsters": hide.call(func(n: Node) -> bool: return n is Monster),
		"props other than pines": hide.call(func(n: Node) -> bool: return n.name != &"Pine" and not n.has_meta("layers") and not n.has_meta("kind") and n.get_parent() != null and n.get_parent().name == &"Props"),
		"decor and the graveyard": hide.call(func(n: Node) -> bool: return n is DecorField or n is Graveyard),
		"world's edge and sea": hide.call(func(n: Node) -> bool: return n is WorldBoundary),
		"water": hide.call(func(n: Node) -> bool: return n is MeshInstance3D and n.is_visible_in_tree() and (String(n.name).begins_with("Water") or String(n.name).begins_with("River"))),
		"HUD": hide.call(func(n: Node) -> bool: return n is CanvasLayer),
		"game logic": pause,
		"everything in the world": hide.call(func(n: Node) -> bool: return n is GameWorld),
	}
	## Each kind of thing that does something every frame, stopped (with all under it).
	var kinds := {}
	for node: Node in nodes.call(func(n: Node) -> bool: return n != self):
		var working := node.is_processing() or node.is_physics_processing() \
				or (node is AnimationMixer and (node as AnimationMixer).active)
		if working:
			var script := node.get_script() as Script
			var kind := String(script.get_global_name()) if script != null else node.get_class()
			if not kinds.has(kind):
				kinds[kind] = []
			kinds[kind].append(node)
	for kind: String in kinds:
		var those: Array = kinds[kind]
		var stop := func() -> Callable:
			var modes := []
			for node: Variant in those:
				modes.append(node.process_mode if is_instance_valid(node) else 0)
				if is_instance_valid(node):
					(node as Node).process_mode = Node.PROCESS_MODE_DISABLED
			return func() -> void:
				for i in those.size():
					if is_instance_valid(those[i]):
						(those[i] as Node).process_mode = modes[i]
		all["stop %s x%d" % [kind, those.size()]] = stop
	return all
