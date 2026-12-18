extends SceneTree
## 视频录制脚本 1/2：城市战斗展示（配合 Godot Movie Maker 模式）。
## 运行：
##   godot --path . --write-movie video/raw_combat.avi --fixed-fps 30 --script res://tools/video_rec_combat.gd
## 录制内容：开场环绕镜头 → 自动瞄准 → 右键瞄准镜 → Shift 锁定炮塔 →
## 开火（火光/白烟/装填环/散布/后坐力）→ 摧毁 BarrelA → 自动驾驶摧毁其余 7 个目标 →
## 清场横幅 → Esc 选项菜单 → R 重置。
## 所有操作与玩家一致：Input.action_press / CameraRig.apply_mouse_look / 真实按键事件。

const TARGET_ORDER := ["CrateB", "BarrelD", "CrateC", "BarrelE", "BarrelC", "CrateA", "BarrelB"]
const STANDOFF := 7.5
const STOP_MARGIN := 1.2

var main: Node3D
var tank: CharacterBody3D
var rig: Node3D
var ui: CanvasLayer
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


func _release_move_inputs() -> void:
	_unhold("move_forward")
	_unhold("move_back")
	_unhold("turn_left")
	_unhold("turn_right")


func _wait_camera_settle(max_frames: int = 120) -> int:
	for i in max_frames:
		var yaw_err: float = absf(angle_difference(rig.get_view_yaw(), rig.get_target_view_yaw()))
		var pitch_err: float = absf(rig.get_camera_pitch_rad() - float(rig.get("_pitch_target")))
		if yaw_err < deg_to_rad(0.2) and pitch_err < 0.004:
			return i
		await physics_frame
		_phys += 1
	return max_frames


func _wait_aim_settle(max_frames: int = 300) -> int:
	for i in max_frames:
		var turret_err: float = absf(angle_difference(
			deg_to_rad(float(tank.get_turret_angle_deg())),
			deg_to_rad(float(tank.get_turret_target_angle_deg()))))
		var pitch_err: float = absf(float(tank.get_gun_pitch_deg()) - float(tank.get_gun_pitch_target_deg()))
		if turret_err < deg_to_rad(0.2) and pitch_err < 0.2:
			return i
		await physics_frame
		_phys += 1
	return max_frames


func _point_camera_at(world_point: Vector3) -> void:
	var to := world_point - tank.global_position
	var desired_world_yaw := atan2(-to.x, -to.z)
	var delta_yaw: float = angle_difference(rig.get_target_view_yaw(), desired_world_yaw)
	var dx_px := -rad_to_deg(delta_yaw) / float(rig.yaw_sensitivity_deg)
	rig.apply_mouse_look(Vector2(dx_px, 0.0))


func _tap_key(code: Key) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.pressed = pressed
		Input.parse_input_event(ev)
		await physics_frame
		_phys += 1


func _autopilot_to(world_point: Vector3, timeout_frames: int = 1100) -> bool:
	var frames := 0
	var stuck_frames := 0
	var last_pos: Vector3 = tank.global_position
	var max_speed := float(tank.max_forward_speed)
	var decel := float(tank.deceleration)
	while frames < timeout_frames:
		for a in _held_actions:
			Input.action_press(a)
		var to: Vector3 = world_point - tank.global_position
		to.y = 0.0
		var dist := to.length()
		var speed: float = tank.get_signed_speed()
		if absf(speed) < 0.05 and dist <= STOP_MARGIN + 0.45:
			break
		var desired_yaw := atan2(-to.x, -to.z)
		var err: float = angle_difference(tank.rotation.y, desired_yaw)
		if err > deg_to_rad(3.0):
			_hold("turn_left")
			_unhold("turn_right")
		elif err < -deg_to_rad(3.0):
			_hold("turn_right")
			_unhold("turn_left")
		else:
			_unhold("turn_left")
			_unhold("turn_right")
		var stop_dist := speed * absf(speed) / (2.0 * decel)
		var want_drive := dist > STOP_MARGIN + stop_dist + 0.03 and absf(err) < deg_to_rad(18.0) and speed < max_speed - 0.05
		if want_drive:
			_hold("move_forward")
		else:
			_unhold("move_forward")
		await physics_frame
		_phys += 1
		frames += 1
		if Input.is_action_pressed("move_forward") and tank.global_position.distance_to(last_pos) < 0.02:
			stuck_frames += 1
		else:
			stuck_frames = 0
		last_pos = tank.global_position
		if stuck_frames > 96:
			print("  autopilot stuck near %s after %.1fs" % [tank.global_position, frames / 60.0])
			break
	_release_move_inputs()
	var wait_stop := 0
	while absf(float(tank.get_signed_speed())) > 0.05 and wait_stop < 150:
		await physics_frame
		_phys += 1
		wait_stop += 1
	await _wait(8)
	var final_dist := Vector2(tank.global_position.x - world_point.x, tank.global_position.z - world_point.z).length()
	return final_dist <= STOP_MARGIN + 0.7


func _engage_target(target: Node) -> bool:
	var aim_point: Vector3 = target.get_aim_point()
	rig.reset_view()
	await _wait(2)
	_point_camera_at(aim_point)
	await _wait_camera_settle()
	for nudge in 4:
		if bool(tank.is_aiming_at_target()):
			break
		rig.apply_mouse_look(Vector2(0.0, 16.0))
		await _wait(18)
		await _wait_camera_settle()
	await _wait_aim_settle()
	return bool(tank.is_aiming_at_target())


func _shoot_until_destroyed(target: Node) -> int:
	var shots := 0
	var max_attempts := int(target.max_hp) + 2
	while bool(target.is_alive()) and shots < max_attempts:
		var waited := 0
		while not bool(tank.is_reload_ready()) and waited < 300:
			await physics_frame
			_phys += 1
			waited += 1
		if not bool(tank.is_reload_ready()):
			break
		_hold("fire")
		await _wait(2)
		_unhold("fire")
		await _wait(14)
		shots += 1
		if not bool(target.is_alive()):
			await _wait(26)
	return shots


func _run() -> void:
	print("=== VIDEO REC: combat showcase ===")
	change_scene_to_file("res://scenes/Main.tscn")
	await process_frame
	await process_frame
	await _wait(3)
	main = current_scene
	tank = main.get_node("Tank")
	rig = main.get_node("CameraRig")
	ui = main.get_node("UI")
	Input.use_accumulated_input = false
	rig.mouse_input_enabled = false
	rig.reset_view()
	await _wait(20)

	# ---------- 1) 开场：轻微的环绕镜头 ----------
	_mark("intro orbit start")
	for i in 105:
		if i % 2 == 0:
			rig.apply_mouse_look(Vector2(3.4, 0.0))
		await physics_frame
		_phys += 1
	for i in 95:
		if i % 2 == 0:
			rig.apply_mouse_look(Vector2(-3.4, 0.0))
		await physics_frame
		_phys += 1
	await _wait_camera_settle()
	_mark("intro orbit end")

	# ---------- 2) 自动瞄准 + 右键瞄准镜 ----------
	var barrel: Node = main.get_node("Targets/BarrelA")
	rig.reset_view()
	await _wait(2)
	_point_camera_at(barrel.get_aim_point())
	await _wait_camera_settle()
	await _wait_aim_settle()
	_mark("aimed at BarrelA; scope on")
	rig.set_scope(true)
	await _wait(120)                     # 瞄准镜停留 ~2s
	for i in 46:                         # 镜内缓慢右移再回正
		rig.apply_mouse_look(Vector2(1.5, 0.0))
		await physics_frame
		_phys += 1
	await _wait(20)
	for i in 46:
		rig.apply_mouse_look(Vector2(-1.5, 0.0))
		await physics_frame
		_phys += 1
	await _wait(30)
	rig.set_scope(false)
	await _wait(40)
	await _wait_aim_settle()
	_mark("scope off")

	# ---------- 3) 按住 Shift：锁定炮塔（鼠标/镜头仍可移动） ----------
	Input.action_press("freeze_aim")
	_mark("shift freeze press")
	await _wait(6)
	for i in 80:                         # 镜头右转、准心环变淡蓝，炮塔保持不动
		rig.apply_mouse_look(Vector2(3.6, 0.0))
		await physics_frame
		_phys += 1
	await _wait(30)
	Input.action_release("freeze_aim")
	_mark("shift freeze release")
	await _wait(60)
	for i in 44:                         # 镜头回转，炮塔恢复跟随
		rig.apply_mouse_look(Vector2(-3.6, 0.0))
		await physics_frame
		_phys += 1
	await _wait_camera_settle()
	await _wait_aim_settle()
	_mark("aim settled after shift")

	# ---------- 4) 开火：火光 / 白烟 / 装填环 / 散布 / 后坐力，摧毁 BarrelA ----------
	_point_camera_at(barrel.get_aim_point())
	await _wait_camera_settle()
	await _wait_aim_settle()
	_mark("shot1 (hold fire, auto repeat after reload)")
	_hold("fire")
	await _wait(52)                      # 第一发命中（非致命小爆点）+ 装填环
	# 装填期间镜头轻轻摆动展示装填弧与散布环
	_mark("reloading; turret/camera idle sway")
	while bool(barrel.is_alive()):
		await physics_frame
		_phys += 1
	_unhold("fire")
	_mark("BarrelA destroyed (second shot auto-fired while holding)")
	await _wait(40)
	var _hud_after_barrel: Dictionary = ui.get_hud_snapshot()
	print("  HUD after BarrelA: ", _hud_after_barrel)
	# 残骸上方缓慢环绕 1.5s
	for i in 70:
		if i % 2 == 0:
			rig.apply_mouse_look(Vector2(-2.4, 0.0))
		await physics_frame
		_phys += 1
	rig.reset_view()
	await _wait(20)

	# ---------- 5) 自动驾驶 + 自动瞄准 + 开火，摧毁其余 7 个目标 ----------
	var destroyed := 1
	for target_name in TARGET_ORDER:
		var target: Node = main.get_node_or_null("Targets/%s" % target_name)
		if target == null or not bool(target.is_alive()):
			print("  skip %s" % target_name)
			continue
		var waypoint := Vector3(target.global_position.x, 0.0, target.global_position.z + STANDOFF)
		_mark("drive to %s" % target_name)
		var reached := await _autopilot_to(waypoint)
		var locked := false
		if reached:
			locked = await _engage_target(target)
		if not locked:
			print("  assist teleport for %s" % target_name)
			tank.reset_state(Vector3(target.global_position.x, 0.0, target.global_position.z + STANDOFF), 0.0)
			rig.reset_view()
			await _wait(4)
			locked = await _engage_target(target)
		if not locked:
			print("  WARN: could not lock %s" % target_name)
			continue
		_mark("fire at %s" % target_name)
		var shots := await _shoot_until_destroyed(target)
		if not bool(target.is_alive()):
			destroyed += 1
		print("  [%7.2f] %s destroyed with %d shots; HUD=%s" % [_t(), target_name, shots, ui.get_hud_snapshot()["targets"]])
		await _wait(26)

	_mark("all targets destroyed? %s; clear banner visible=%s" % [destroyed == 8, ui.get_hud_snapshot()["clear_visible"]])
	await _wait(30)
	# 清场后缓慢环绕镜头，展示横幅“靶场清空”
	for i in 150:
		if i % 2 == 0:
			rig.apply_mouse_look(Vector2(2.2, 0.0))
		await physics_frame
		_phys += 1
	_mark("clear banner orbit done")

	# ---------- 6) Esc 选项菜单（约 2.5s） ----------
	rig.reset_view()
	await _wait(20)
	_mark("Esc -> pause menu")
	await _tap_key(KEY_ESCAPE)
	await _wait(10)
	var pause_menu: Node = main.get_node("UI").find_child("PauseMenu", true, false)
	print("  paused=%s menu_open=%s" % [paused, pause_menu.is_menu_open() if pause_menu != null else "?"])
	await _wait(120)
	_mark("Esc -> resume")
	await _tap_key(KEY_ESCAPE)
	await _wait(40)

	# ---------- 7) R 重置靶场 ----------
	_mark("R -> reset range")
	await _tap_key(KEY_R)
	await _wait(100)
	print("  after reset HUD=", ui.get_hud_snapshot(), " remaining=", main.get_remaining_targets())
	_mark("reset done; hold final shot")
	await _wait(30)
	_mark("quit")
	print("=== VIDEO REC combat done: %.1fs ===" % _t())
	quit(0)