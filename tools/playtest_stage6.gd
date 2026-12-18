extends SceneTree
## 阶段 6 自动试玩：UI 与游戏循环
## - CanvasLayer + Control（锚点/容器布局）：实时速度、炮塔角度、火炮俯仰、剩余目标
## - 完整一局：依次瞄准并摧毁 8 个目标（油桶 2 发 / 木箱 3 发），UI 数值实时同步
## - 全部摧毁：显示“靶场清空”横幅 + 清场音效
## - 注入真实 R 键事件：目标恢复、坦克/相机归位、UI 归零、横幅隐藏
## 运行：godot --path . --position 60,60 --script res://tools/playtest_stage6.gd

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
	img.save_png(ProjectSettings.globalize_path(path))
	print("  SHOT  ", path)


func _wait_aim_settle(tank: CharacterBody3D, max_frames: int = 300) -> int:
	for i in max_frames:
		var turret_err: float = absf(angle_difference(
			deg_to_rad(float(tank.get_turret_angle_deg())),
			deg_to_rad(float(tank.get_turret_target_angle_deg()))))
		var pitch_err: float = absf(float(tank.get_gun_pitch_deg()) - float(tank.get_gun_pitch_target_deg()))
		if turret_err < deg_to_rad(0.2) and pitch_err < 0.2:
			return i
		await physics_frame
	return max_frames


func _wait_camera_settle(rig: Node3D, max_frames: int = 120) -> int:
	for i in max_frames:
		var yaw_err: float = absf(angle_difference(rig.get_view_yaw(), rig.get_target_view_yaw()))
		var pitch_err: float = absf(rig.get_camera_pitch_rad() - float(rig.get("_pitch_target")))
		if yaw_err < deg_to_rad(0.2) and pitch_err < 0.004:
			return i
		await physics_frame
	return max_frames


func _wait_reload_ready(tank: CharacterBody3D, max_frames: int = 280) -> int:
	for i in max_frames:
		if bool(tank.is_reload_ready()):
			return i
		await physics_frame
	return max_frames


func _format_angle(deg: float) -> String:
	var rounded := int(round(deg))
	if rounded == 0:
		return "0°"
	return "%+d°" % rounded


func _aim_at_target(tank: CharacterBody3D, rig: Node3D, target_pos: Vector3, distance: float = 7.0) -> bool:
	tank.reset_state(Vector3(target_pos.x, 0.0, target_pos.z + distance), 0.0)
	rig.reset_view()
	await _wait_physics(4)
	var locked := false
	for i in 40:
		if bool(tank.is_aiming_at_target()):
			locked = true
			break
		await physics_frame
	await _wait_aim_settle(tank)
	return locked


func _press_r() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_R
	ev.physical_keycode = KEY_R
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	await _wait_physics(2)
	var up := InputEventKey.new()
	up.keycode = KEY_R
	up.physical_keycode = KEY_R
	up.pressed = false
	Input.parse_input_event(up)
	await process_frame
	await _wait_physics(2)


func _run() -> void:
	print("=== Stage 6 playtest: HUD & game loop ===")
	var err := change_scene_to_file("res://scenes/Main.tscn")
	_check(err == OK, "Main scene loads", "err=%d" % err)
	await process_frame
	await _wait_physics(2)
	var main: Node3D = current_scene
	var tank: CharacterBody3D = main.get_node("Tank")
	var rig: Node3D = main.get_node("CameraRig")
	var ui: CanvasLayer = main.get_node("UI")
	Input.use_accumulated_input = false
	rig.mouse_input_enabled = false
	rig.reset_view()
	await _wait_physics(10)

	# ---------- HUD structure ----------
	print("-- HUD structure (anchors / containers, no hard-coded screen coords) --")
	_check(ui is CanvasLayer, "HUD is under a CanvasLayer", ui.get_class())
	var root_ctrl := ui.get_node("Root") as Control
	_check(root_ctrl.anchor_right == 1.0 and root_ctrl.anchor_bottom == 1.0, "Root Control anchored full-rect", "anchors=%.1f/%.1f" % [root_ctrl.anchor_right, root_ctrl.anchor_bottom])
	var banner := ui.get_node("Root/CenterBanner") as CenterContainer
	var reticle = ui.get_node("Root/Reticle")
	var instruments := ui.get_node("Root/Instruments") as Control
	_check(instruments.anchor_right == 1.0 and instruments.anchor_bottom == 1.0, "HUD instruments scale with viewport")
	_check(instruments.visible and instruments.get_index() > ui.get_node("Root/ScopeMask").get_index(), "telemetry stays readable above scope mask")
	_check(is_equal_approx(reticle.anchor_left, 0.5) and is_equal_approx(reticle.anchor_top, 0.5), "reticle Control anchored at screen center (0.5/0.5)", "anchors=%.1f/%.1f" % [reticle.anchor_left, reticle.anchor_top])
	_check(banner.anchor_right == 1.0 and banner.anchor_bottom == 1.0, "clear banner CenterContainer anchored full-rect")
	var all_mouse_ignore := true
	for c in root_ctrl.find_children("*", "Control", true, false):
		if String(c.get_path()).contains("PauseMenu"):
			continue
		if (c as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE:
			all_mouse_ignore = false
	_check(all_mouse_ignore, "all HUD Controls (except pause menu) ignore mouse (never block camera look / fire)")
	var pause_menu = ui.get_node_or_null("Root/PauseMenu")
	_check(pause_menu != null and (pause_menu as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE, "pause/options menu exists and receives mouse clicks")

	# ---------- Initial HUD values ----------
	print("-- initial HUD values --")
	var snap: Dictionary = ui.get_hud_snapshot()
	print("  HUD initial snapshot = ", snap)
	_check(snap["speed"] == "0.0 km/h", "speed starts at 0.0 km/h", snap["speed"])
	_check(snap["turret"] == "0°", "turret angle starts at 0°", snap["turret"])
	_check(snap["targets"] == "8 / 8", "remaining targets starts at 8 / 8", snap["targets"])
	_check(not bool(snap["clear_visible"]), "clear banner hidden at start")
	_check(snap["clear_title"] == "靶场清空" and snap["clear_sub"] == "按 R 键重置靶场", "clear banner text prepared", "%s / %s" % [snap["clear_title"], snap["clear_sub"]])

	# ---------- Esc pause / options menu (mouse shown; gameplay paused) ----------
	print("-- Esc pause/options menu --")
	_check(not bool(pause_menu.visible) and not bool(paused), "pause/options menu hidden at start; game running")
	_check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "mouse locked to center & hidden during gameplay (CAPTURED)", "mode=%d" % Input.mouse_mode)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var esc_down := InputEventKey.new()
	esc_down.keycode = KEY_ESCAPE
	esc_down.physical_keycode = KEY_ESCAPE
	esc_down.pressed = true
	Input.parse_input_event(esc_down)
	await process_frame
	await _wait_physics(2)
	var esc_up := InputEventKey.new()
	esc_up.keycode = KEY_ESCAPE
	esc_up.physical_keycode = KEY_ESCAPE
	esc_up.pressed = false
	Input.parse_input_event(esc_up)
	await process_frame
	print("  after Esc: paused=%s menu_visible=%s mouse_mode=%d" % [bool(paused), bool(pause_menu.visible), Input.mouse_mode])
	_check(bool(paused) and bool(pause_menu.visible), "Esc pauses game and opens options menu")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Esc shows mouse cursor for the menu", "mode=%d" % Input.mouse_mode)
	var paused_pos: Vector3 = tank.global_position
	_hold("move_forward")
	await _wait_physics(20)
	_unhold("move_forward")
	print("  while paused, holding W: tank pos delta=%.5f, speed=%.3f" % [tank.global_position.distance_to(paused_pos), float(tank.get_signed_speed())])
	_check(tank.global_position.distance_to(paused_pos) < 0.001 and absf(float(tank.get_signed_speed())) < 0.001, "gameplay is frozen while options menu is open")
	await _save_shot("res://screenshots/stage6_pause_menu.png")
	# sensitivity & volume sliders
	var sens_slider: HSlider = pause_menu.get_node("Center/MenuPanel/MenuMargin/MenuVBox/SensitivityRow/SensitivitySlider")
	var vol_slider: HSlider = pause_menu.get_node("Center/MenuPanel/MenuMargin/MenuVBox/VolumeRow/VolumeSlider")
	var resume_btn: Button = pause_menu.get_node("Center/MenuPanel/MenuMargin/MenuVBox/Buttons/ResumeButton")
	var reset_btn: Button = pause_menu.get_node("Center/MenuPanel/MenuMargin/MenuVBox/Buttons/ResetButton")
	sens_slider.value = 0.30
	await process_frame
	print("  sensitivity slider=%.2f -> rig yaw=%.2f pitch=%.3f" % [sens_slider.value, float(rig.yaw_sensitivity_deg), float(rig.pitch_sensitivity_deg)])
	_check(absf(float(rig.yaw_sensitivity_deg) - 0.30) < 0.001 and absf(float(rig.pitch_sensitivity_deg) - 0.225) < 0.001, "sensitivity slider updates camera yaw/pitch sensitivity")
	vol_slider.value = 50.0
	await process_frame
	var expected_db := linear_to_db(0.5)
	print("  volume slider=%.0f -> master bus %.2f dB (expected %.2f dB)" % [vol_slider.value, AudioServer.get_bus_volume_db(0), expected_db])
	_check(absf(AudioServer.get_bus_volume_db(0) - expected_db) < 0.15, "volume slider updates Master bus volume", "%.2f dB" % AudioServer.get_bus_volume_db(0))
	sens_slider.value = 0.16
	vol_slider.value = 100.0
	await process_frame
	_check(absf(float(rig.yaw_sensitivity_deg) - 0.16) < 0.001 and absf(AudioServer.get_bus_volume_db(0)) < 0.05, "sliders restore default values cleanly")
	# Resume button
	resume_btn.emit_signal("pressed")
	await process_frame
	await _wait_physics(2)
	print("  after Resume: paused=%s menu_visible=%s mouse_mode=%d" % [bool(paused), bool(pause_menu.visible), Input.mouse_mode])
	_check(not bool(paused) and not bool(pause_menu.visible) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "Resume closes menu, unpauses, re-locks & hides mouse")
	# Esc again then Reset button inside options menu
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var esc_down2 := InputEventKey.new()
	esc_down2.keycode = KEY_ESCAPE
	esc_down2.physical_keycode = KEY_ESCAPE
	esc_down2.pressed = true
	Input.parse_input_event(esc_down2)
	await process_frame
	await _wait_physics(2)
	var esc_up2 := InputEventKey.new()
	esc_up2.keycode = KEY_ESCAPE
	esc_up2.physical_keycode = KEY_ESCAPE
	esc_up2.pressed = false
	Input.parse_input_event(esc_up2)
	await process_frame
	_check(bool(paused) and bool(pause_menu.visible), "Esc opens options menu again")
	reset_btn.emit_signal("pressed")
	await process_frame
	await _wait_physics(3)
	_check(not bool(paused) and not bool(pause_menu.visible) and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "Reset button closes menu, unpauses and re-locks mouse")
	_check(tank.global_position.distance_to(main.spawn_position) < 0.05 and main.get_remaining_targets() == 8, "Reset button in options menu resets tank & range", "pos=%s remaining=%d" % [tank.global_position, main.get_remaining_targets()])
	rig.mouse_input_enabled = false
	await _wait_physics(4)

	# ---------- Speed readout updates in real time ----------
	print("-- HUD speed readout realtime --")
	_hold("move_forward")
	await _wait_physics(30)
	var spd30: float = tank.get_speed()
	var snap30: Dictionary = ui.get_hud_snapshot()
	await _wait_physics(30)
	var spd60: float = tank.get_speed()
	var snap60: Dictionary = ui.get_hud_snapshot()
	_unhold("move_forward")
	print("  t=0.5s: tank=%.2f m/s (%.1f km/h) HUD='%s' | t=1.0s: tank=%.2f m/s (%.1f km/h) HUD='%s'" % [spd30, spd30 * 3.6, snap30["speed"], spd60, spd60 * 3.6, snap60["speed"]])
	_check(snap30["speed"] == "%.1f km/h" % (spd30 * 3.6) and snap30["speed"].ends_with("km/h"), "HUD speed shows km/h matching tank speed at 0.5s", snap30["speed"])
	_check(snap60["speed"] == "%.1f km/h" % (spd60 * 3.6) and spd60 > spd30, "HUD speed increases in real time (km/h)", "%s -> %s" % [snap30["speed"], snap60["speed"]])
	await _wait_physics(75)
	var snap_stop: Dictionary = ui.get_hud_snapshot()
	_check(snap_stop["speed"] == "0.0 km/h", "HUD speed returns to 0.0 km/h after stopping", snap_stop["speed"])
	await _save_shot("res://screenshots/stage6_hud_driving.png")

	# ---------- Reload ring on center reticle (2.5 s reload) ----------
	print("-- reload ring on center reticle --")
	_check(bool(tank.is_reload_ready()) and not bool(reticle.is_reload_ring_visible()), "shell loaded at start; reload ring hidden")
	rig.reset_view()
	await _wait_physics(30)
	await _wait_aim_settle(tank)
	_hold("fire")
	await _wait_physics(2)
	_unhold("fire")
	await process_frame
	var p_ring0: float = float(tank.get_reload_progress())
	_check(bool(tank.is_reloading()) and bool(reticle.is_reload_ring_visible()), "reload ring appears around center reticle after firing", "progress=%.3f" % p_ring0)
	_check(p_ring0 > 0.0 and p_ring0 < 0.15, "reload ring starts near empty", "%.3f" % p_ring0)
	await _wait_physics(45)
	await process_frame
	var p_ring1: float = float(tank.get_reload_progress())
	_check(p_ring1 > p_ring0 + 0.2 and p_ring1 < 0.95 and bool(reticle.is_reload_ring_visible()), "reload ring fills progressively", "%.2f -> %.2f" % [p_ring0, p_ring1])
	var reload_wait := await _wait_reload_ready(tank)
	await process_frame
	_check(bool(tank.is_reload_ready()) and not bool(reticle.is_reload_ring_visible()), "reload ring disappears when reload completes", "waited %d frames" % reload_wait)
	_check(main.get_remaining_targets() == 8 and ui.get_hud_snapshot()["targets"] == "8 / 8", "test shot at ground does not change target count", ui.get_hud_snapshot()["targets"])

	# ---------- Turret angle readout updates via auto-aim ----------
	print("-- HUD turret / pitch readout realtime --")
	rig.reset_view()
	await _wait_physics(40)
	await _wait_aim_settle(tank)
	rig.apply_mouse_look(Vector2(300.0, 0.0))
	await _wait_camera_settle(rig)
	await _wait_aim_settle(tank)
	var yaw_now: float = float(tank.get_turret_angle_deg())
	var pitch_now: float = float(tank.get_gun_pitch_deg())
	var snap_aim: Dictionary = ui.get_hud_snapshot()
	print("  after camera orbit: turret=%.2f deg pitch=%.2f deg -> HUD turret='%s' pitch='%s'" % [yaw_now, pitch_now, snap_aim["turret"], snap_aim["pitch"]])
	_check(snap_aim["turret"] == _format_angle(yaw_now) and absf(yaw_now) > 15.0, "HUD turret angle updates in real time (auto-aim)", snap_aim["turret"])
	_check(snap_aim["pitch"] == _format_angle(pitch_now), "HUD gun pitch updates in real time", snap_aim["pitch"])
	rig.reset_view()
	await _wait_physics(40)
	await _wait_aim_settle(tank)
	var snap_center: Dictionary = ui.get_hud_snapshot()
	_check(snap_center["turret"] == "0°", "HUD turret angle returns to 0° after camera reset", snap_center["turret"])

	# ---------- Full run: destroy all 8 targets ----------
	print("-- full run: destroy all 8 targets --")
	var targets: Array = main.get_registered_targets()
	_check(targets.size() == 8, "8 registered targets to clear", "%d" % targets.size())
	var total_shots := 0
	var all_locked := true
	for t in targets:
		var t_name: String = String(t.name)
		var hp_max: int = int(t.max_hp)
		var locked: bool = await _aim_at_target(tank, rig, t.global_position, 7.0)
		all_locked = all_locked and locked
		if t_name == "BarrelA":
			await _save_shot("res://screenshots/stage6_hud_target.png")
		var remaining_before: int = main.get_remaining_targets()
		for shot in range(1, hp_max + 1):
			await _wait_reload_ready(tank)
			_hold("fire")
			await _wait_physics(2)
			_unhold("fire")
			await _wait_physics(12)
			total_shots += 1
			var expected_hp := hp_max - shot
			if shot < hp_max:
				if not (bool(t.is_alive()) and int(t.get_hp()) == expected_hp):
					_check(false, "%s hit %d/%d" % [t_name, shot, hp_max], "hp=%d alive=%s" % [int(t.get_hp()), bool(t.is_alive())])
				if main.get_remaining_targets() != remaining_before:
					_check(false, "%s non-lethal hit changed count" % t_name)
			else:
				_check(not bool(t.is_alive()) and int(t.get_hp()) == 0, "%s destroyed on shot %d (HP %d)" % [t_name, shot, hp_max], "locked=%s" % locked)
				var rem_after: int = main.get_remaining_targets()
				var snap_kill: Dictionary = ui.get_hud_snapshot()
				_check(rem_after == remaining_before - 1, "%s: remaining decremented %d -> %d" % [t_name, remaining_before, rem_after])
				_check(snap_kill["targets"] == "%d / 8" % rem_after, "%s: HUD remaining label matches" % t_name, snap_kill["targets"])
				await _wait_physics(30)  # disappear effect + cooldown reset
		print("  cleared %s (%d shots), remaining=%d" % [t_name, hp_max, main.get_remaining_targets()])
	_check(all_locked, "center reticle locked onto every target during the run")
	_check(total_shots == 19, "exactly 19 shots used (5 barrels x2 + 3 crates x3)", "%d shots" % total_shots)
	_check(main.get_remaining_targets() == 0 and get_nodes_in_group("targets").size() == 0, "all 8 targets destroyed", "remaining=%d group=%d" % [main.get_remaining_targets(), get_nodes_in_group("targets").size()])
	_check(main.is_range_cleared(), "Main reports range cleared")

	# ---------- Clear banner & sound ----------
	print("-- range cleared banner & sound --")
	await _wait_physics(25)
	var snap_clear: Dictionary = ui.get_hud_snapshot()
	var clear_snd: AudioStreamPlayer = main.get_node("ClearSound")
	print("  after last kill: HUD=%s, clear_sound.playing=%s len=%.2fs" % [snap_clear, clear_snd.playing, clear_snd.stream.get_length() if clear_snd.stream else -1.0])
	_check(bool(snap_clear["clear_visible"]), "clear banner visible when all targets destroyed")
	_check(snap_clear["clear_title"] == "靶场清空", "banner shows '靶场清空'", snap_clear["clear_title"])
	_check(snap_clear["targets"] == "0 / 8", "HUD targets shows 0 / 8", snap_clear["targets"])
	_check(clear_snd.playing, "clear jingle playing (downloaded CC0 Win sound effect)", "stream=%s" % (clear_snd.stream.resource_path if clear_snd.stream else "null"))
	_check(banner.visible and banner.modulate.a > 0.9, "clear banner fully faded in", "alpha=%.2f" % banner.modulate.a)

	# frame the cleared range without resetting targets/banner, then screenshot
	tank.reset_state(main.spawn_position, 0.0)
	rig.reset_view()
	await _wait_physics(40)
	await _save_shot("res://screenshots/stage6_range_cleared.png")

	# ---------- Press R to reset ----------
	print("-- press R to reset --")
	await _press_r()
	await _wait_physics(8)
	var snap_reset: Dictionary = ui.get_hud_snapshot()
	var alive_count := 0
	var hp_ok := true
	for t in targets:
		if bool(t.is_alive()):
			alive_count += 1
		if int(t.get_hp()) != int(t.max_hp) or not t.get_node("Visual").visible:
			hp_ok = false
	print("  after R: tank=%s remaining=%d group=%d HUD=%s clear_sound.playing=%s rig_yaw=%.2f" % [tank.global_position, main.get_remaining_targets(), get_nodes_in_group("targets").size(), snap_reset, clear_snd.playing, rad_to_deg(rig.get_view_yaw())])
	_check(get_nodes_in_group("targets").size() == 8 and main.get_remaining_targets() == 8, "R restores 8 targets in group 'targets'", "group=%d remaining=%d" % [get_nodes_in_group("targets").size(), main.get_remaining_targets()])
	_check(alive_count == 8 and hp_ok, "all targets alive, HP restored, visuals visible", "alive=%d hp_ok=%s" % [alive_count, hp_ok])
	_check(not main.is_range_cleared() and not bool(snap_reset["clear_visible"]), "clear banner hidden & cleared flag reset")
	_check(snap_reset["targets"] == "8 / 8", "HUD remaining targets reset to 8 / 8", snap_reset["targets"])
	_check(snap_reset["speed"] == "0.0 km/h", "HUD speed reset to 0.0 km/h", snap_reset["speed"])
	_check(snap_reset["turret"] == "0°", "HUD turret angle reset to 0°", snap_reset["turret"])
	_check(tank.global_position.distance_to(main.spawn_position) < 0.05, "tank returned to spawn", "pos=%s" % tank.global_position)
	_check(absf(float(tank.get_turret_angle_deg())) < 0.5 and absf(float(tank.get_signed_speed())) < 0.01, "tank turret/speed reset", "turret=%.2f v=%.2f" % [float(tank.get_turret_angle_deg()), float(tank.get_signed_speed())])
	_check(absf(rig.get_view_yaw()) < 0.05 and absf(rad_to_deg(rig.get_camera_pitch_rad()) - rad_to_deg(rig.default_pitch_rad)) < 0.2, "camera reset behind tank", "yaw=%.2f pitch=%.2f" % [rad_to_deg(rig.get_view_yaw()), rad_to_deg(rig.get_camera_pitch_rad())])
	_check(get_nodes_in_group("projectiles").size() == 0, "no leftover projectiles after reset", "live=%d" % get_nodes_in_group("projectiles").size())
	_check(get_nodes_in_group("explosions").size() == 0, "no leftover explosion effects after reset", "count=%d" % get_nodes_in_group("explosions").size())
	_check(not clear_snd.playing, "clear jingle stopped on reset")
	await _save_shot("res://screenshots/stage6_after_reset.png")

	print("=== RESULT: %d/%d checks passed, %d failed ===" % [_checks - _failures, _checks, _failures])
	quit(0 if _failures == 0 else 1)