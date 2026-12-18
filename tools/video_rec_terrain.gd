extends SceneTree
## 视频录制脚本 2/2：自然地形与树木（配合 Godot Movie Maker 模式）。
## 运行：
##   godot --path . --write-movie video/raw_terrain.avi --fixed-fps 30 --script res://tools/video_rec_terrain.gd
## 录制内容：爬坡（上坡减速）→ 下坡（下坡加速）→ 行驶压断两棵树 → 环绕镜头展示倒树与树桩。

var main: Node3D
var tank: CharacterBody3D
var rig: Node3D
var terrain: Node3D
var _held_actions: Array[String] = []
var _phys: int = 0


func _initialize() -> void:
	call_deferred("_run")


func _t() -> float:
	return _phys / 60.0


func _mark(label: String) -> void:
	print("[%7.2f] %s" % [_t(), label])


func _hold(action: String) -> void:
	if not _held_actions.has(action):
		_held_actions.append(action)
	Input.action_press(action)


func _unhold(action: String) -> void:
	_held_actions.erase(action)
	Input.action_release(action)


func _wait(n: int) -> void:
	for i in n:
		for action in _held_actions:
			Input.action_press(action)
		await physics_frame
		_phys += 1


func _place_tank(x: float, z: float, yaw: float) -> void:
	var h: float = terrain.sample_height(x, z)
	tank.reset_state(Vector3(x, h + 0.25, z), yaw)
	rig.snap_to_target()


func _run() -> void:
	print("=== VIDEO REC: terrain showcase ===")
	change_scene_to_file("res://scenes/Main.tscn")
	await process_frame
	await process_frame
	await _wait(3)
	main = current_scene
	tank = main.get_node("Tank")
	rig = main.get_node("CameraRig")
	Input.use_accumulated_input = false
	rig.mouse_input_enabled = false
	terrain = get_first_node_in_group("terrain")
	await _wait(10)

	# ---------- 1a) 上坡：54,-18 朝 +X 爬向 (78,-18) 丘陵，上坡减速 ----------
	_place_tank(54.0, -18.0, -PI / 2.0)
	await _wait(30)
	# 开场静态 + 轻微环绕 (~2.3s)
	for i in 70:
		if i % 2 == 0:
			rig.apply_mouse_look(Vector2(2.6, 0.0))
		await physics_frame
		_phys += 1
	for i in 70:
		if i % 2 == 0:
			rig.apply_mouse_look(Vector2(-2.6, 0.0))
		await physics_frame
		_phys += 1
	await _wait(10)
	_mark("UPHILL drive start")
	_hold("move_forward")
	var min_kmh_uphill := 999.0
	for i in 205:
		await physics_frame
		_phys += 1
		var kmh: float = tank.get_speed() * 3.6
		var x: float = tank.global_position.x
		if i > 45 and x > 56.0:
			min_kmh_uphill = minf(min_kmh_uphill, kmh)
		if i % 15 == 0:
			print("  [%7.2f] UP x=%.1f y=%.2f ground=%.2f kmh=%.1f tilt=%s" % [_t(), x, tank.global_position.y, terrain.sample_height(x, tank.global_position.z), kmh, tank.get_visual_tilt_deg()])
	_unhold("move_forward")
	_mark("UPHILL release; min_uphill_kmh=%.1f" % min_kmh_uphill)
	await _wait(70)
	_mark("UPHILL segment done")

	# ---------- 1b) 下坡：从坡顶 (80,-18) 朝 +X 下坡，下坡加速 ----------
	_place_tank(80.0, -18.0, -PI / 2.0)
	await _wait(40)
	_mark("DOWNHILL drive start")
	_hold("move_forward")
	var max_kmh_downhill := 0.0
	for i in 215:
		await physics_frame
		_phys += 1
		var kmh: float = tank.get_speed() * 3.6
		max_kmh_downhill = maxf(max_kmh_downhill, kmh)
		if i % 15 == 0:
			print("  [%7.2f] DOWN x=%.1f y=%.2f ground=%.2f kmh=%.1f tilt=%s" % [_t(), tank.global_position.x, tank.global_position.y, terrain.sample_height(tank.global_position.x, tank.global_position.z), kmh, tank.get_visual_tilt_deg()])
	_unhold("move_forward")
	_mark("DOWNHILL release; max_kmh=%.1f" % max_kmh_downhill)
	await _wait(80)
	for i in 60:
		if i % 2 == 0:
			rig.apply_mouse_look(Vector2(2.4, 0.0))
		await physics_frame
		_phys += 1
	_mark("DOWNHILL segment done")

	# ---------- 2) 穿过树线 (72,-6) → (86,-8) 压断两棵树 ----------
	var alive_before := get_nodes_in_group("trees").size()
	_place_tank(63.5, -4.75, atan2(-14.0, 2.0))
	await _wait(24)
	_mark("tree drive start; alive trees=%d" % alive_before)
	_hold("move_forward")
	for i in 250:
		await physics_frame
		_phys += 1
		if i % 30 == 0:
			print("  [%7.2f] pos=%s speed=%.1f alive_trees=%d" % [_t(), tank.global_position, tank.get_speed() * 3.6, get_nodes_in_group("trees").size()])
	_unhold("move_forward")
	_mark("tree drive release; alive trees now=%d" % get_nodes_in_group("trees").size())
	await _wait(80)
	# 环绕看倒下的树与树桩
	for i in 190:
		if i % 2 == 0:
			rig.apply_mouse_look(Vector2(2.6, 0.0))
		await physics_frame
		_phys += 1
	_mark("tree orbit done; alive trees=%d" % get_nodes_in_group("trees").size())
	await _wait(20)
	print("=== VIDEO REC terrain done: %.1fs; crushed=%d ===" % [_t(), alive_before - get_nodes_in_group("trees").size()])
	quit(0)