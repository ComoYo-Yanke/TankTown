extends SceneTree
## 阶段 7 最终验证：真实运行 2 分钟并截图（开局 / 移动中 / 摧毁目标后 / 靶场清空）。
## 使用与玩家一致的输入路径：
##   - 驾驶：_hold("move_forward"/"turn_left"/"turn_right") 自动驾驶到射击位
##   - 镜头：CameraRig.apply_mouse_look()（与真实鼠标事件调用同一函数）
##   - 开火：_hold("fire")，炮塔/火炮自动瞄准屏幕中心准心
## 若自动驾驶未能到达射击位，则记录 assist 并回退到该目标的射击位（正常应为 0 次）。
## 运行：godot --path . --position 60,60 --script res://tools/final_run.gd

const TARGET_ORDER := ["CrateB", "BarrelD", "CrateC", "BarrelE", "BarrelC", "CrateA", "BarrelB", "BarrelA"]
const RUN_SECONDS := 120.0
const STANDOFF := 7.5
const STOP_MARGIN := 1.2

var main: Node3D
var tank: CharacterBody3D
var rig: Node3D
var ui: CanvasLayer
var _start_ms: int = 0
var _checks: int = 0
var _failures: int = 0
var _assist_count: int = 0
var _moving_shot_taken: bool = false
var _destroyed_shot_taken: bool = false


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if condition:
		print("  PASS  ", label, (" — " + detail) if detail != "" else "")
	else:
		_failures += 1
		print("  FAIL  ", label, (" — " + detail) if detail != "" else "")


var _held_actions: Array[String] = []


func _hold(action: String) -> void:
	if not _held_actions.has(action):
		_held_actions.append(action)
	Input.action_press(action)


func _unhold(action: String) -> void:
	_held_actions.erase(action)
	Input.action_release(action)


func _wait_physics(frames: int) -> void:
	for i in frames:
		# 窗口失焦时 Godot 会清空按键状态；每帧重新施加仍应保持的测试输入。
		for action in _held_actions:
			Input.action_press(action)
		await physics_frame


func _save_shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img == null:
		print("  WARN  screenshot failed: ", path)
		return
	img.save_png(ProjectSettings.globalize_path(path))
	print("  SHOT  ", path, " at t=%.1fs" % [_elapsed_sec()])


func _elapsed_sec() -> float:
	return (Time.get_ticks_msec() - _start_ms) / 1000.0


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
	return max_frames


## 通过鼠标环绕把镜头水平朝向对准世界点（垂直俯仰保持当前值）。
func _point_camera_at(world_point: Vector3) -> void:
	var to := world_point - tank.global_position
	var desired_world_yaw := atan2(-to.x, -to.z)
	var delta_yaw: float = angle_difference(rig.get_target_view_yaw(), desired_world_yaw)
	var dx_px := -rad_to_deg(delta_yaw) / float(rig.yaw_sensitivity_deg)
	rig.apply_mouse_look(Vector2(dx_px, 0.0))


## 自动驾驶到 world_point 的 STOP_MARGIN 附近；使用真实 W/A/D 输入。
func _autopilot_to(world_point: Vector3, timeout_frames: int = 1000) -> bool:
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
		# 转向：正值 err 需要左转（+Y）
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
		frames += 1

		# 移动中截图：第一次车速 > 3.5 m/s 且离开出生点后
		if not _moving_shot_taken and frames > 25 and absf(float(tank.get_signed_speed())) > 3.5 and tank.global_position.distance_to(main.spawn_position) > 3.0:
			_moving_shot_taken = true
			rig.apply_mouse_look(Vector2(55.0, -12.0))
			await _wait_physics(12)
			await _save_shot("res://screenshots/final_02_moving.png")
			rig.apply_mouse_look(Vector2(-55.0, 12.0))

		# 卡住检测：按住 W 但 1.6 秒未位移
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
		wait_stop += 1
	await _wait_physics(8)
	var final_dist := Vector2(tank.global_position.x - world_point.x, tank.global_position.z - world_point.z).length()
	print("  autopilot -> %s: %.1fs, stopped %.2f m from waypoint, tank=%s yaw=%.0f deg" % [world_point, frames / 60.0, final_dist, tank.global_position, rad_to_deg(tank.rotation.y)])
	return final_dist <= STOP_MARGIN + 0.7


## 停车后把镜头对准目标（鼠标环绕 + 必要时逐步下压俯仰），等待炮塔/火炮自动瞄准。
func _engage_target(target: Node) -> bool:
	var aim_point: Vector3 = target.get_aim_point()
	rig.reset_view()
	await _wait_physics(2)
	_point_camera_at(aim_point)
	await _wait_camera_settle()
	for nudge in 4:
		if bool(tank.is_aiming_at_target()):
			break
		rig.apply_mouse_look(Vector2(0.0, 16.0))
		await _wait_physics(18)
		await _wait_camera_settle()
	await _wait_aim_settle()
	return bool(tank.is_aiming_at_target())


func _shoot_until_destroyed(target: Node) -> int:
	var shots := 0
	var max_attempts := int(target.max_hp) + 2
	while bool(target.is_alive()) and shots < max_attempts:
		# 等炮弹装填完成（reload_time 秒；准心圆环在此期间显示）
		var waited := 0
		while not bool(tank.is_reload_ready()) and waited < 300:
			await physics_frame
			waited += 1
		if not bool(tank.is_reload_ready()):
			break
		_hold("fire")
		await _wait_physics(2)
		_unhold("fire")
		await _wait_physics(14)
		shots += 1
		if not bool(target.is_alive()):
			await _wait_physics(26)  # 等消失效果播完
	return shots


func _run() -> void:
	print("=== FINAL RUN: 120 s gameplay session ===")
	var err := change_scene_to_file("res://scenes/Main.tscn")
	_check(err == OK, "Main scene loads standalone", "err=%d" % err)
	await process_frame
	await _wait_physics(2)
	main = current_scene
	tank = main.get_node("Tank")
	rig = main.get_node("CameraRig")
	ui = main.get_node("UI")
	Input.use_accumulated_input = false
	# 自动测试：立即关闭真实鼠标事件（避免物理鼠标干扰），镜头控制调用与真实事件相同的 apply_mouse_look。
	rig.mouse_input_enabled = false
	rig.reset_view()
	await _wait_physics(8)
	_start_ms = Time.get_ticks_msec()
	print("  run clock started; HUD=", ui.get_hud_snapshot())

	# ---------- Opening ----------
	await _wait_physics(45)
	await _save_shot("res://screenshots/final_01_start.png")
	# 鼠标镜头开场展示：右转约 16° 再回正
	rig.apply_mouse_look(Vector2(100.0, -14.0))
	await _wait_physics(45)
	rig.apply_mouse_look(Vector2(-100.0, 14.0))
	await _wait_camera_settle()
	await _wait_physics(10)
	print("  t=%.1fs opening screenshots done" % _elapsed_sec())

	# ---------- Clear all targets by driving + aiming + firing ----------
	var destroyed_count := 0
	var total_shots := 0
	for target_name in TARGET_ORDER:
		var target: Node = main.get_node_or_null("Targets/%s" % target_name)
		if target == null or not bool(target.is_alive()):
			print("  skip %s (missing or already destroyed)" % target_name)
			continue
		var waypoint := Vector3(target.global_position.x, 0.0, target.global_position.z + STANDOFF)
		print("-- target %s (HP %d) at %s; driving to %s (t=%.1fs) --" % [target_name, int(target.max_hp), target.global_position, waypoint, _elapsed_sec()])
		var reached := await _autopilot_to(waypoint, 1100)
		var locked := false
		if reached:
			locked = await _engage_target(target)
		if not locked:
			print("  assist: teleporting to firing position for %s (autopilot_reached=%s locked=%s)" % [target_name, reached, locked])
			_assist_count += 1
			tank.reset_state(Vector3(target.global_position.x, 0.0, target.global_position.z + STANDOFF), 0.0)
			rig.reset_view()
			await _wait_physics(4)
			locked = await _engage_target(target)
		if not locked:
			print("  WARN: could not lock onto %s; skipping" % target_name)
			continue
		var shots := await _shoot_until_destroyed(target)
		total_shots += shots
		if not bool(target.is_alive()):
			destroyed_count += 1
		var hud: Dictionary = ui.get_hud_snapshot()
		print("  %s destroyed with %d shots (alive=%s, HUD remaining=%s, t=%.1fs)" % [target_name, shots, bool(target.is_alive()), hud["targets"], _elapsed_sec()])
		if destroyed_count == 1 and not _destroyed_shot_taken:
			_destroyed_shot_taken = true
			await _save_shot("res://screenshots/final_03_destroyed.png")

	# ---------- Result ----------
	await _wait_physics(20)
	var hud_clear: Dictionary = ui.get_hud_snapshot()
	_check(destroyed_count == 8, "all 8 targets destroyed in the live run", "%d/8" % destroyed_count)
	_check(main.get_remaining_targets() == 0 and get_nodes_in_group("targets").size() == 0, "no targets remain in group 'targets'", "remaining=%d" % main.get_remaining_targets())
	_check(main.is_range_cleared() and bool(hud_clear["clear_visible"]), "range cleared banner visible", "HUD=%s" % hud_clear["targets"])
	_check(hud_clear["clear_title"] == "靶场清空", "banner title is 靶场清空", hud_clear["clear_title"])
	_check(_moving_shot_taken and _destroyed_shot_taken, "moving & destroyed screenshots taken", "moving=%s destroyed=%s" % [_moving_shot_taken, _destroyed_shot_taken])
	print("  clear stats: shots=%d, assists=%d, t=%.1fs" % [total_shots, _assist_count, _elapsed_sec()])
	await _save_shot("res://screenshots/final_04_range_cleared.png")

	# ---------- Keep running to a full 120 s with a slow victory orbit ----------
	print("-- continuing session with slow camera orbit until t=120s --")
	var next_report := 30.0
	while _elapsed_sec() < RUN_SECONDS:
		rig.apply_mouse_look(Vector2(14.0, 0.0))
		await _wait_physics(36)
		if _elapsed_sec() >= next_report:
			var hud_now: Dictionary = ui.get_hud_snapshot()
			print("  t=%.1fs: still running, HUD targets=%s, clear_banner=%s, clear_sound.playing=%s, objects=%d" % [_elapsed_sec(), hud_now["targets"], hud_now["clear_visible"], (main.get_node("ClearSound") as AudioStreamPlayer).playing, int(Performance.get_monitor(Performance.OBJECT_COUNT))])
			next_report += 30.0
	var elapsed_final := _elapsed_sec()
	_check(elapsed_final >= RUN_SECONDS, "session ran for a full 120 seconds", "%.1f s" % elapsed_final)
	var hud_final: Dictionary = ui.get_hud_snapshot()
	_check(hud_final["targets"] == "0 / 8" and bool(hud_final["clear_visible"]), "cleared state persists at end of 2-minute run", "HUD=%s" % hud_final["targets"])
	_check(get_nodes_in_group("projectiles").size() == 0, "no leaked projectiles at end of run", "live=%d" % get_nodes_in_group("projectiles").size())

	print("=== FINAL RESULT: %d/%d checks passed, %d failed; elapsed=%.1fs; shots=%d; assists=%d ===" % [_checks - _failures, _checks, _failures, elapsed_final, total_shots, _assist_count])
	quit(0 if _failures == 0 else 1)