extends SceneTree
## 阶段 3 自动试玩：加载主场景，模拟 WASD，验证加速/减速/转向与相机跟随。
## 运行：godot --path . --script res://tools/playtest_stage3.gd

var _failures: int = 0
var _checks: int = 0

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
	var err := img.save_png(ProjectSettings.globalize_path(path))
	print("  SHOT  ", path, " err=", err)


func _run() -> void:
	print("=== Stage 3 playtest ===")
	var err := change_scene_to_file("res://scenes/Main.tscn")
	_check(err == OK, "Main scene loads", "err=%d" % err)
	await process_frame
	await process_frame
	await physics_frame
	var main: Node3D = current_scene
	var tank: CharacterBody3D = main.get_node("Tank")
	var rig: Node3D = main.get_node("CameraRig")
	var cam: Camera3D = rig.get_node("SpringArm3D/Camera3D")
	rig.mouse_input_enabled = false
	rig.reset_view()
	await physics_frame

	var start_pos := tank.global_position
	var cam_initial := cam.global_position
	print("start tank pos=", start_pos, " yaw_deg=", rad_to_deg(tank.rotation.y), " cam=", cam.global_position)
	_check(absf(start_pos.y) < 0.05, "tank starts on ground (y≈0)", "y=%.3f" % start_pos.y)
	_check(cam.global_position.y > 3.0 and cam.global_position.z > start_pos.z + 3.0, "camera behind & above tank", "cam=%s" % cam.global_position)

	# ---------- W accelerate forward ----------
	print("-- W: accelerate forward --")
	_hold("move_forward")
	await _wait_physics(18)
	var s1: float = tank.get_signed_speed()
	await _wait_physics(42)   # total 60 frames (1.0 s)
	var s2: float = tank.get_signed_speed()
	var pos_a := tank.global_position
	var cam_a := cam.global_position
	await _save_shot("res://screenshots/stage3_moving.png")
	await _wait_physics(180)   # 4 s total, including the soft start
	var s3: float = tank.get_signed_speed()
	var pos_b := tank.global_position
	_unhold("move_forward")
	print("  speeds: 0.3s=%.2f 1.0s=%.2f 4.0s=%.2f; pos 1.0s=%s 4.0s=%s" % [s1, s2, s3, pos_a, pos_b])
	_check(s1 > 0.35 and s1 < 0.8, "acceleration ramps up (not instant)", "v@0.3s=%.2f" % s1)
	_check(s2 > s1 and s2 < 2.7 and s3 > s2, "speed keeps increasing toward max", "%.2f < %.2f < %.2f" % [s1, s2, s3])
	_check(s3 <= tank.max_forward_speed + 0.01 and absf(s3 - tank.max_forward_speed) < 0.2, "reaches max forward speed", "v=%.2f / %.2f" % [s3, tank.max_forward_speed])
	_check(pos_b.z < start_pos.z - 2.0 and absf(pos_b.x - start_pos.x) < 0.1, "moves along -Z (tank forward)", "dz=%.2f" % (pos_b.z - start_pos.z))
	_check(absf(tank.global_position.y) < 0.05, "stays on ground (no fall-through)", "y=%.3f" % tank.global_position.y)
	_check(cam_a.z < cam_initial.z - 0.8 and cam_a.z > pos_a.z + 3.0, "third-person camera follows behind tank", "cam.z %.2f -> %.2f, tank.z=%.2f" % [cam_initial.z, cam_a.z, pos_a.z])

	# ---------- release: decelerate ----------
	print("-- release: decelerate --")
	await _wait_physics(15)
	var d1: float = tank.get_signed_speed()
	await _wait_physics(45)
	var d2: float = tank.get_signed_speed()
	print("  speeds after release: 0.25s=%.2f 1.0s=%.2f" % [d1, d2])
	_check(d1 > 0.5 and d1 < s3, "decelerates after releasing W (not instant stop)", "v@0.25s=%.2f" % d1)
	_check(absf(d2) < 0.05, "comes to a full stop", "v=%.2f" % d2)

	# ---------- A/D turn ----------
	print("-- A: turn left in place --")
	var yaw0 := tank.rotation.y
	_hold("turn_left")
	await _wait_physics(60)
	_unhold("turn_left")
	await _wait_physics(20)
	var yaw1 := tank.rotation.y
	var rig_yaw1 := rig.rotation.y
	print("  yaw: %.1f -> %.1f deg, rig yaw=%.1f deg" % [rad_to_deg(yaw0), rad_to_deg(yaw1), rad_to_deg(rig_yaw1)])
	_check(rad_to_deg(yaw1 - yaw0) > 30.0, "A turns tank left (+Y)", "dyaw=%.1f deg" % rad_to_deg(yaw1 - yaw0))
	_check(absf(tank.get_signed_speed()) < 0.05, "turning in place keeps speed ~0", "v=%.2f" % tank.get_signed_speed())

	print("-- D: turn right while moving forward --")
	_hold("move_forward")
	_hold("turn_right")
	await _wait_physics(20)
	var cam_before := rig.rotation.y
	await _wait_physics(50)
	var cam_after := rig.rotation.y
	var tank_after := tank.rotation.y
	_unhold("turn_right")
	_unhold("move_forward")
	print("  rig yaw %.2f -> %.2f, tank yaw %.2f deg" % [rad_to_deg(cam_before), rad_to_deg(cam_after), rad_to_deg(tank_after)])
	_check(rad_to_deg(cam_after - cam_before) < -10.0, "camera rig smoothly follows tank yaw", "d=%.1f deg" % rad_to_deg(cam_after - cam_before))
	_check(absf(angle_difference(cam_after, tank_after)) < deg_to_rad(25.0), "camera yaw converges to tank yaw", "lag=%.1f deg" % rad_to_deg(angle_difference(cam_after, tank_after)))

	# ---------- S reverse ----------
	await _wait_physics(60)
	print("-- S: reverse --")
	_hold("move_back")
	await _wait_physics(60)
	var sr: float = tank.get_signed_speed()
	_unhold("move_back")
	print("  reverse speed=%.2f" % sr)
	_check(sr < -1.0, "S drives backwards", "v=%.2f" % sr)
	await _wait_physics(40)
	_check(absf(tank.get_signed_speed()) < 0.05, "stops after releasing S", "v=%.2f" % tank.get_signed_speed())

	# camera sanity: above ground always
	var cam_now := cam.global_position
	_check(cam_now.y > 1.0, "camera stays above ground", "cam.y=%.2f" % cam_now.y)
	await _save_shot("res://screenshots/stage3_test_end.png")

	print("=== RESULT: %d/%d checks passed, %d failed ===" % [_checks - _failures, _checks, _failures])
	quit(0 if _failures == 0 else 1)