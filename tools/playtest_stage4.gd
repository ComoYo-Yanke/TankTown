extends SceneTree
## 阶段 4 自动试玩（按用户最终澄清的方案）：
## - 虚拟准心 = 屏幕正中央的小黑点（锚点居中，不随鼠标移动）
## - 鼠标移动控制第三人称环绕镜头（水平 360°，俯仰有限，平滑）
## - 炮塔/火炮自动转向中央准心射线命中的世界点：炮塔限速 38°/s，火炮俯仰 -8°～+22° 限速 30°/s
## - 左键开火、Area3D 命中、3 秒生命周期、64 m/s 初速
## - 下载的 CC0 音效 + 履带骨骼动画随速度播放
## 运行：godot --path . --position 60,60 --script res://tools/playtest_stage4.gd

class DummyBody extends StaticBody3D:
	var hit_count: int = 0
	var last_damage: int = 0
	var last_hit_position: Vector3 = Vector3.ZERO

	func _init() -> void:
		collision_layer = 4   # 第 3 层：可摧毁目标
		collision_mask = 0

	func _ready() -> void:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.6, 1.8, 1.2)
		cs.shape = box
		cs.position = Vector3(0.0, 0.9, 0.0)
		add_child(cs)
		var mi := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(1.6, 1.8, 1.2)
		mi.mesh = mesh
		mi.position = Vector3(0.0, 0.9, 0.0)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.85, 0.25, 0.15)
		mi.material_override = mat
		add_child(mi)

	func get_aim_point() -> Vector3:
		return global_position + Vector3(0.0, 0.9, 0.0)

	func take_damage(amount: int, hit_position: Vector3, _hit_direction: Vector3) -> void:
		hit_count += 1
		last_damage = amount
		last_hit_position = hit_position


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
		var pitch_err: float = absf(rig.get_camera_pitch_rad() - rig._pitch_target)
		if yaw_err < deg_to_rad(0.2) and pitch_err < 0.004:
			return i
		await physics_frame
	return max_frames


func _run() -> void:
	print("=== Stage 4 playtest (center dot reticle + mouse orbit camera + auto-aiming turret & gun elevation) ===")
	var err := change_scene_to_file("res://scenes/Main.tscn")
	_check(err == OK, "Main scene loads", "err=%d" % err)
	await process_frame
	await _wait_physics(2)
	var main: Node3D = current_scene
	var tank: CharacterBody3D = main.get_node("Tank")
	var rig: Node3D = main.get_node("CameraRig")
	var turret: Node3D = tank.get_node("Model/TurretPivot")
	var gun_pitch: Node3D = tank.get_node("Model/TurretPivot/GunPitch")
	var muzzle: Marker3D = tank.get_node("Model/TurretPivot/GunPitch/Muzzle")
	var proj_root: Node3D = main.get_node("Projectiles")
	var cam: Camera3D = root.get_camera_3d()
	var vp_rect: Rect2 = root.get_visible_rect()
	# 自动测试期间立即关闭真实鼠标事件，直接调用同一逻辑函数 apply_mouse_look，避免物理鼠标干扰断言。
	rig.mouse_input_enabled = false
	rig.reset_view()
	await _wait_physics(10)

	# ---------- Structure / tuning ----------
	print("-- structure & tuning --")
	_check(tank.get_node_or_null("Model/AnimationPlayer") != null, "TankModel has AnimationPlayer for track FX")
	_check(gun_pitch != null and gun_pitch.get_parent() == turret, "GunPitch node under TurretPivot (elevation pivot)")
	_check(turret.global_position.distance_to(tank.global_position) > 0.5, "turret pivot is offset from hull origin")
	print("  tuning: max_forward=%.1f m/s, max_reverse=%.1f, accel=%.1f, hull_turn=%.0f deg/s, turret_traverse=%.0f deg/s, gun_pitch=[%.0f, %.0f] deg @ %.0f deg/s, projectile=%.0f m/s, reload=%.2fs" % [
		float(tank.max_forward_speed), float(tank.max_reverse_speed), float(tank.acceleration), float(tank.turn_speed_deg),
		float(tank.turret_traverse_speed_deg), float(tank.gun_pitch_min_deg), float(tank.gun_pitch_max_deg),
		float(tank.gun_pitch_speed_deg), float(tank.projectile_speed), float(tank.reload_time)])
	_check(float(tank.reload_time) >= 1.5, "shell reload takes time", "%.2f s" % float(tank.reload_time))
	_check(absf(float(tank.max_forward_speed) * 3.6 - 30.0) < 0.1 and float(tank.turn_speed_deg) <= 45.0, "hull top speed is 30 km/h and turn rate is limited", "%.1f km/h, turn %.0f deg/s" % [float(tank.max_forward_speed) * 3.6, float(tank.turn_speed_deg)])
	_check(float(tank.turret_traverse_speed_deg) <= 45.0, "turret traverse is speed-limited", "%.0f deg/s" % float(tank.turret_traverse_speed_deg))
	_check(float(tank.gun_pitch_min_deg) <= -5.0 and float(tank.gun_pitch_max_deg) >= 15.0, "gun has meaningful elevation range", "[%.0f, %.0f] deg" % [float(tank.gun_pitch_min_deg), float(tank.gun_pitch_max_deg)])
	_check(float(tank.projectile_speed) >= 110.0, "projectile speed raised further (>= 110 m/s)", "%.0f m/s" % float(tank.projectile_speed))
	# --- realism: camo material overrides + exhaust node ---
	var body_mi := tank.get_node_or_null("Model/Hull/TankArmature/Skeleton3D/Tank_body") as MeshInstance3D
	var turret_mi := tank.get_node_or_null("Model/TurretPivot/Turret") as MeshInstance3D
	var gun_mi := tank.get_node_or_null("Model/TurretPivot/GunPitch/Gun") as MeshInstance3D
	var shell := tank.get_node("Model/VintageHull") as MeshInstance3D
	var paint := shell.mesh.surface_get_material(0) as StandardMaterial3D
	_check(paint != null and paint.albedo_texture != null and paint.normal_texture != null, "new hull has color and normal textures")
	_check(body_mi.mesh.get_surface_count() == 1 and body_mi.skin != null, "animated wheel mesh retained")
	_check(turret_mi.mesh.surface_get_material(0) == paint, "rotating upper mesh shares PBR material")
	_check(gun_mi.mesh.surface_get_material(0) == paint, "sliding mesh shares PBR material")
	_check(tank.get_node_or_null("ExhaustSmoke") is GPUParticles3D, "exhaust smoke particle system exists")

	# ---------- Center reticle (small black dot, anchored center) ----------
	print("-- center reticle & mouse-driven camera --")
	var reticle = main.get_node_or_null("UI/Root/Reticle")
	_check(reticle != null, "UI reticle Control exists")
	if reticle != null:
		var r_center: Vector2 = reticle.get_global_rect().get_center()
		print("  reticle anchors L/T/R/B = %.2f/%.2f/%.2f/%.2f, global center=%s, viewport center=%s" % [reticle.anchor_left, reticle.anchor_top, reticle.anchor_right, reticle.anchor_bottom, r_center, vp_rect.get_center()])
		_check(is_equal_approx(reticle.anchor_left, 0.5) and is_equal_approx(reticle.anchor_right, 0.5) and is_equal_approx(reticle.anchor_top, 0.5) and is_equal_approx(reticle.anchor_bottom, 0.5), "reticle anchored to screen center (0.5/0.5 anchors)", "size=%s" % reticle.size)
		_check(r_center.distance_to(vp_rect.get_center()) < 1.0, "reticle renders at viewport center", "offset=%.2f px" % r_center.distance_to(vp_rect.get_center()))
		_check(reticle.has_method("_draw") and reticle.get_script().resource_path.ends_with("Reticle.gd"), "reticle script draws the small center dot", "script=%s" % reticle.get_script().resource_path)
	_check(tank.get_aim_screen_position().distance_to(vp_rect.get_center()) < 0.01, "aim ray always originates at fixed screen center", "aim_screen=%s" % tank.get_aim_screen_position())
	_check(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "OS cursor locked to screen center & hidden (CAPTURED mode)", "mode=%d" % Input.mouse_mode)
	_check(absf(rig.get_view_yaw()) < 0.01 and absf(rad_to_deg(rig.get_camera_pitch_rad()) - rad_to_deg(rig.default_pitch_rad)) < 0.1, "camera starts behind hull at default pitch", "yaw=%.2f pitch=%.2f" % [rad_to_deg(rig.get_view_yaw()), rad_to_deg(rig.get_camera_pitch_rad())])
	var init_aim: Vector3 = tank.get_aim_target_point()
	var init_unproj: Vector2 = cam.unproject_position(init_aim)
	print("  initial aim point=%s -> projects to %s (center=%s), turret target yaw=%.2f pitch=%.2f" % [init_aim, init_unproj, vp_rect.get_center(), float(tank.get_turret_target_angle_deg()), float(tank.get_gun_pitch_target_deg())])
	_check(init_unproj.distance_to(vp_rect.get_center()) < 0.5, "world aim point lies exactly under the center reticle", "offset=%.2f px" % init_unproj.distance_to(vp_rect.get_center()))

	# ---------- Mouse rotates camera (yaw), turret auto-follows center ray ----------
	print("-- mouse look: camera orbit yaw + turret auto-aim --")
	var hull_yaw0: float = tank.rotation.y
	rig.apply_mouse_look(Vector2(300.0, 0.0))
	await _wait_physics(3)
	var rig_yaw_early: float = rad_to_deg(rig.get_view_yaw())
	var orbit_target: float = rad_to_deg(rig.get_orbit_yaw_offset())
	print("  apply mouse dx=+300px: orbit target=%.2f deg, camera yaw after 3 frames=%.2f deg (smooth, not instant)" % [orbit_target, rig_yaw_early])
	_check(absf(orbit_target - (-48.0)) < 0.2, "mouse dx=+300px turns camera right by 48 deg (0.16 deg/px)", "orbit=%.2f deg" % orbit_target)
	_check(rig_yaw_early < -2.0 and rig_yaw_early > -46.0, "camera yaw is smoothly interpolated (no instant snap)", "yaw@3f=%.2f deg" % rig_yaw_early)
	var cam_frames: int = await _wait_camera_settle(rig)
	var rig_yaw_right: float = rad_to_deg(rig.get_view_yaw())
	var tgt_yaw_right: float = float(tank.get_turret_target_angle_deg())
	var yaw_early: float = float(tank.get_turret_angle_deg())
	print("  camera settled in %.2fs: yaw=%.2f deg; turret target=%.2f deg, actual=%.2f deg after 3f" % [cam_frames / 60.0, rig_yaw_right, tgt_yaw_right, yaw_early])
	_check(absf(rig_yaw_right - (-48.0)) < 0.4, "camera reaches -48 deg orbit", "%.2f deg" % rig_yaw_right)
	_check(absf(tank.rotation.y - hull_yaw0) < 0.001, "camera orbit does NOT rotate the chassis", "hull=%.2f deg" % rad_to_deg(tank.rotation.y))
	_check(absf(tgt_yaw_right - (-46.6)) < 4.0, "turret target follows center reticle world point (≈ camera direction)", "target=%.2f deg, camera=%.2f deg" % [tgt_yaw_right, rig_yaw_right])
	_check(yaw_early > tgt_yaw_right + 3.0 and yaw_early < -0.2, "turret does NOT snap instantly (traverse speed limited)", "actual=%.2f target=%.2f" % [yaw_early, tgt_yaw_right])
	var frames_right: int = await _wait_aim_settle(tank)
	var yaw_right: float = float(tank.get_turret_angle_deg())
	var expected_frames: float = absf(tgt_yaw_right - yaw_early) / float(tank.turret_traverse_speed_deg) * 60.0
	var cam_fwd_h := Vector3(-sin(rig.get_view_yaw()), 0.0, -cos(rig.get_view_yaw()))
	var barrel_h: Vector3 = tank.get_barrel_direction()
	barrel_h.y = 0.0
	barrel_h = barrel_h.normalized()
	print("  turret settled in %.2fs (%d frames, expected ~%d): actual=%.2f target=%.2f; camera forward·barrel(horizontal)=%.5f; aim_unproj=%s" % [frames_right / 60.0, frames_right, int(expected_frames), yaw_right, float(tank.get_turret_target_angle_deg()), cam_fwd_h.dot(barrel_h), cam.unproject_position(tank.get_aim_target_point())])
	_check(absf(yaw_right - tgt_yaw_right) < 0.3, "turret converges to auto-aim target under center reticle", "actual=%.2f target=%.2f" % [yaw_right, tgt_yaw_right])
	_check(absf(frames_right - expected_frames) < 12.0, "traverse time matches 38 deg/s cap", "%d vs ~%d frames" % [frames_right, int(expected_frames)])
	_check(cam_fwd_h.dot(barrel_h) > 0.995, "barrel points along the camera's look direction (center reticle)", "dot=%.5f" % cam_fwd_h.dot(barrel_h))
	_check(cam.unproject_position(tank.get_aim_target_point()).distance_to(vp_rect.get_center()) < 0.5, "aim point stays under screen-center dot while camera orbits", "unproj=%s" % cam.unproject_position(tank.get_aim_target_point()))
	await _save_shot("res://screenshots/stage4_reticle_right.png")

	# ---------- Mouse pitch down / up => gun elevation ----------
	print("-- mouse look pitch -> gun elevation --")
	rig.reset_view()
	await _wait_physics(2)
	rig.apply_mouse_look(Vector2(0.0, -1000.0))   # mouse up => look up
	await _wait_physics(3)
	var pitch_cam_early: float = rad_to_deg(rig.get_camera_pitch_rad())
	await _wait_physics(45)
	var cam_pitch_up: float = rad_to_deg(rig.get_camera_pitch_rad())
	var frames_up: int = await _wait_aim_settle(tank)
	var pitch_target_up: float = float(tank.get_gun_pitch_target_deg())
	var pitch_up: float = float(tank.get_gun_pitch_deg())
	var barrel_up: Vector3 = tank.get_barrel_direction()
	print("  mouse dy=-1000px -> camera pitch target=%.2f deg (early actual=%.2f, clamped max=%.2f) -> gun pitch target=%.2f actual=%.2f, barrel dir.y=%.3f, aim=%s" % [rad_to_deg(rig._pitch_target), pitch_cam_early, rad_to_deg(rig.pitch_max_rad), pitch_target_up, pitch_up, barrel_up.y, tank.get_aim_target_point()])
	_check(absf(rad_to_deg(rig._pitch_target) - rad_to_deg(rig.pitch_max_rad)) < 0.1 and pitch_cam_early > rad_to_deg(rig.default_pitch_rad) and pitch_cam_early < cam_pitch_up - 1.0, "camera pitch is smooth and clamped at upper limit", "target=%.2f early=%.2f actual=%.2f" % [rad_to_deg(rig._pitch_target), pitch_cam_early, cam_pitch_up])
	_check(pitch_target_up > 5.0, "looking up makes center reticle aim upward (target pitch > 5 deg)", "%.2f deg" % pitch_target_up)
	_check(pitch_up > 5.0 and absf(pitch_up - pitch_target_up) < 0.3, "gun reaches upward elevation", "actual=%.2f target=%.2f" % [pitch_up, pitch_target_up])
	_check(barrel_up.y > 0.08, "barrel tilts upward with elevation", "dir.y=%.3f" % barrel_up.y)
	_check(absf(tank.rotation.y - hull_yaw0) < 0.001, "chassis stays put while camera/gun aim", "hull=%.2f deg" % rad_to_deg(tank.rotation.y))
	await _save_shot("res://screenshots/stage4_elevation_up.png")

	rig.apply_mouse_look(Vector2(0.0, 1800.0))   # mouse down => look down
	await _wait_physics(3)
	var pitch_cam_early_down: float = rad_to_deg(rig.get_camera_pitch_rad())
	await _wait_physics(45)
	var cam_pitch_down: float = rad_to_deg(rig.get_camera_pitch_rad())
	await _wait_aim_settle(tank)
	var pitch_target_down: float = float(tank.get_gun_pitch_target_deg())
	var pitch_down: float = float(tank.get_gun_pitch_deg())
	var barrel_down: Vector3 = tank.get_barrel_direction()
	print("  mouse dy=+1800px -> camera pitch target=%.2f deg (early=%.2f, actual=%.2f, clamp min=%.2f) -> gun pitch target=%.2f actual=%.2f, barrel dir.y=%.3f" % [rad_to_deg(rig._pitch_target), pitch_cam_early_down, cam_pitch_down, rad_to_deg(rig.pitch_min_rad), pitch_target_down, pitch_down, barrel_down.y])
	_check(absf(rad_to_deg(rig._pitch_target) - rad_to_deg(rig.pitch_min_rad)) < 0.1 and absf(cam_pitch_down - rad_to_deg(rig.pitch_min_rad)) < 0.3, "camera pitches down to lower clamp", "actual=%.2f target=%.2f" % [cam_pitch_down, rad_to_deg(rig._pitch_target)])
	_check(pitch_target_down < -2.0, "looking down aims gun downward / clamps at min pitch", "target=%.2f deg (min %.0f)" % [pitch_target_down, float(tank.gun_pitch_min_deg)])
	_check(absf(pitch_down - pitch_target_down) < 0.3 and pitch_down >= float(tank.gun_pitch_min_deg) - 0.01, "gun reaches downward elevation within limit", "actual=%.2f" % pitch_down)
	_check(barrel_down.y < -0.02, "barrel tilts downward with negative elevation", "dir.y=%.3f" % barrel_down.y)
	await _save_shot("res://screenshots/stage4_elevation_down.png")

	# reset camera view for target test
	rig.reset_view()
	await _wait_physics(40)
	await _wait_aim_settle(tank)
	_check(absf(rig.get_view_yaw()) < 0.1 and absf(tank.get_turret_angle_deg()) < 1.0, "reset_view returns camera & turret to forward", "rig=%.2f turret=%.2f" % [rad_to_deg(rig.get_view_yaw()), float(tank.get_turret_angle_deg())])

	# ---------- Scope (right mouse button toggles zoomed gunner sight) ----------
	print("-- scope toggle via right mouse button --")
	var spring_arm := rig.get_node("SpringArm3D") as SpringArm3D
	var scope_mask = main.get_node_or_null("UI/Root/ScopeMask")
	_check(not bool(rig.is_scope_active()) and absf(cam.fov - float(rig.normal_fov)) < 0.05, "scope OFF by default (normal FOV 60, third-person)")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	rig.mouse_input_enabled = true
	var rb_down := InputEventMouseButton.new()
	rb_down.button_index = MOUSE_BUTTON_RIGHT
	rb_down.pressed = true
	rb_down.position = Vector2(640, 360)
	Input.parse_input_event(rb_down)
	await process_frame
	await _wait_physics(2)
	rig.mouse_input_enabled = false
	var rb_up := InputEventMouseButton.new()
	rb_up.button_index = MOUSE_BUTTON_RIGHT
	rb_up.pressed = false
	Input.parse_input_event(rb_up)
	await process_frame
	_check(bool(rig.is_scope_active()), "right mouse click toggles scope ON")
	var blend_early: float = float(rig.get_scope_blend())
	_check(blend_early > 0.0 and blend_early < 0.95, "scope transition is smooth (not instant)", "blend@2f=%.2f" % blend_early)
	await _wait_physics(22)
	await process_frame
	var scope_mat := scope_mask.material as ShaderMaterial
	print("  scope ON: blend=%.2f fov=%.1f spring=%.2f mask_visible=%s mask_alpha=%.2f reticle_scope=%s" % [float(rig.get_scope_blend()), cam.fov, spring_arm.spring_length, scope_mask.visible, float(scope_mat.get_shader_parameter("scope_alpha")), bool(reticle.is_scope_crosshair_visible())])
	var sight := root.get_camera_3d()
	_check(absf(float(rig.get_scope_blend()) - 1.0) < 0.02 and absf(sight.fov - float(rig.scope_fov)) < 0.3, "scope reaches zoomed FOV")
	_check(sight.global_position.distance_to(tank.get_muzzle_position()) < 0.001, "scope camera at muzzle marker")
	_check(sight.global_basis.z.dot(cam.global_basis.z) > 0.99999, "scope keeps mouse view direction")
	_check(scope_mask != null and scope_mask.visible and float(scope_mat.get_shader_parameter("scope_alpha")) > 0.9, "scope vignette mask visible")
	_check(bool(reticle.is_scope_crosshair_visible()), "reticle switches to scope crosshair")
	await _save_shot("res://screenshots/stage4_scope.png")
	# second right-click toggles OFF
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	rig.mouse_input_enabled = true
	var rb_down2 := InputEventMouseButton.new()
	rb_down2.button_index = MOUSE_BUTTON_RIGHT
	rb_down2.pressed = true
	rb_down2.position = Vector2(640, 360)
	Input.parse_input_event(rb_down2)
	await process_frame
	await _wait_physics(2)
	rig.mouse_input_enabled = false
	var rb_up2 := InputEventMouseButton.new()
	rb_up2.button_index = MOUSE_BUTTON_RIGHT
	rb_up2.pressed = false
	Input.parse_input_event(rb_up2)
	await process_frame
	_check(not bool(rig.is_scope_active()), "second right click toggles scope OFF")
	await _wait_physics(22)
	await process_frame
	print("  scope OFF: blend=%.2f fov=%.1f spring=%.2f mask_visible=%s reticle_scope=%s" % [float(rig.get_scope_blend()), cam.fov, spring_arm.spring_length, scope_mask.visible, bool(reticle.is_scope_crosshair_visible())])
	_check(absf(float(rig.get_scope_blend())) < 0.02 and absf(cam.fov - float(rig.normal_fov)) < 0.3 and absf(spring_arm.spring_length - float(rig.normal_spring_length)) < 0.05, "scope OFF restores normal FOV and spring arm", "fov=%.1f spring=%.2f" % [cam.fov, spring_arm.spring_length])
	_check(not scope_mask.visible and not bool(reticle.is_scope_crosshair_visible()), "scope vignette and crosshair hidden after toggle off")
	rig.reset_view()
	await _wait_physics(35)
	await _wait_aim_settle(tank)

	# ---------- Shift: freeze turret aim while camera keeps following mouse ----------
	print("-- Shift freezes turret aim (camera still orbits with mouse) --")
	rig.reset_view()
	await _wait_physics(35)
	await _wait_aim_settle(tank)
	var yaw_frozen_t0: float = float(tank.get_turret_angle_deg())
	var tgt_frozen_t0: float = float(tank.get_turret_target_angle_deg())
	var pitch_frozen_t0: float = float(tank.get_gun_pitch_target_deg())
	var cam_yaw_t0: float = rad_to_deg(rig.get_view_yaw())
	_check(not bool(tank.is_aim_frozen()), "turret aim is not frozen without Shift")
	# 真实 Shift 键事件验证 InputMap 映射（freeze_aim）
	var shift_down := InputEventKey.new()
	shift_down.keycode = KEY_SHIFT
	shift_down.physical_keycode = KEY_SHIFT
	shift_down.pressed = true
	Input.parse_input_event(shift_down)
	await process_frame
	await _wait_physics(2)
	var real_shift_action: bool = Input.is_action_pressed("freeze_aim")
	print("  real Shift key: Input.is_action_pressed('freeze_aim')=%s, tank.is_aim_frozen=%s" % [real_shift_action, bool(tank.is_aim_frozen())])
	_check(real_shift_action and bool(tank.is_aim_frozen()), "holding Shift activates freeze_aim and freezes turret aim")
	var shift_up := InputEventKey.new()
	shift_up.keycode = KEY_SHIFT
	shift_up.physical_keycode = KEY_SHIFT
	shift_up.pressed = false
	Input.parse_input_event(shift_up)
	await process_frame
	# 用 action 级按住保持冻结（测试输入辅助）
	_hold("freeze_aim")
	await _wait_physics(2)
	_check(bool(tank.is_aim_frozen()), "held freeze_aim action keeps turret aim frozen")
	# 冻结期间用鼠标环绕镜头 48°：镜头转动，炮塔/火炮保持原指向
	rig.apply_mouse_look(Vector2(300.0, 0.0))
	await _wait_physics(35)
	var cam_yaw_frozen: float = rad_to_deg(rig.get_view_yaw())
	print("  frozen: camera yaw %.2f -> %.2f deg; turret actual=%.2f target=%.2f pitch_target=%.2f (before actual=%.2f target=%.2f pitch_target=%.2f)" % [cam_yaw_t0, cam_yaw_frozen, float(tank.get_turret_angle_deg()), float(tank.get_turret_target_angle_deg()), float(tank.get_gun_pitch_target_deg()), yaw_frozen_t0, tgt_frozen_t0, pitch_frozen_t0])
	_check(absf(cam_yaw_frozen - (cam_yaw_t0 - 48.0)) < 1.0, "mouse still moves the camera while Shift is held", "camera yaw=%.2f deg" % cam_yaw_frozen)
	_check(absf(float(tank.get_turret_target_angle_deg()) - tgt_frozen_t0) < 0.05 and absf(float(tank.get_gun_pitch_target_deg()) - pitch_frozen_t0) < 0.05, "turret/gun aim targets stay fixed while Shift is held", "target yaw=%.2f pitch=%.2f" % [float(tank.get_turret_target_angle_deg()), float(tank.get_gun_pitch_target_deg())])
	_check(absf(float(tank.get_turret_angle_deg()) - yaw_frozen_t0) < 0.3, "turret keeps its frozen direction while camera orbits", "turret=%.2f deg (before %.2f)" % [float(tank.get_turret_angle_deg()), yaw_frozen_t0])
	await _save_shot("res://screenshots/stage4_aim_frozen.png")
	# 松开 Shift：恢复自动跟随新的中央准心目标并转向
	_unhold("freeze_aim")
	await _wait_physics(4)
	var resumed_target: float = float(tank.get_turret_target_angle_deg())
	print("  Shift released: frozen=%s, new turret target=%.2f deg (camera world yaw=%.2f deg)" % [bool(tank.is_aim_frozen()), resumed_target, cam_yaw_frozen])
	_check(not bool(tank.is_aim_frozen()) and resumed_target < -30.0, "releasing Shift resumes turret auto-aim toward the new center reticle point", "target=%.2f deg" % resumed_target)
	await _wait_aim_settle(tank)
	_check(absf(float(tank.get_turret_angle_deg()) - float(tank.get_turret_target_angle_deg())) < 0.3 and absf(float(tank.get_turret_angle_deg()) - resumed_target) < 0.5, "turret turns to the new aim direction after Shift release", "actual=%.2f target=%.2f" % [float(tank.get_turret_angle_deg()), float(tank.get_turret_target_angle_deg())])
	rig.reset_view()
	await _wait_physics(35)
	await _wait_aim_settle(tank)

	# ---------- Audio setup ----------
	print("-- audio setup (downloaded CC0 sources) --")
	var engine: AudioStreamPlayer = tank.get_node("EngineSound")
	var track: AudioStreamPlayer = tank.get_node("TrackSound")
	var fire_snd: AudioStreamPlayer = tank.get_node("FireSound")
	_check(not engine.playing and not track.playing, "drive loops stopped at rest", "engine=%s track=%s" % [engine.playing, track.playing])
	var ew := engine.stream as AudioStreamWAV
	var tw := track.stream as AudioStreamWAV
	_check(ew != null and ew.format == AudioStreamWAV.FORMAT_16_BITS and ew.loop_mode == AudioStreamWAV.LOOP_FORWARD and ew.resource_path.ends_with("smooth_engine_loop.wav"), "engine WAV loop enabled (smooth_engine_loop.wav)", "loop_mode=%s" % (ew.loop_mode if ew else "null"))
	_check(tw != null and tw.format == AudioStreamWAV.FORMAT_16_BITS and tw.loop_mode == AudioStreamWAV.LOOP_FORWARD and tw.resource_path.ends_with("track_loop.wav"), "track loop enabled (dedicated downloaded tracked-vehicle recording track_loop.wav)", "path=%s loop=%s" % [(tw.resource_path if tw else "null"), (tw.loop_mode if tw else "null")])
	_check(fire_snd.stream != null and fire_snd.stream.resource_path.ends_with("fire.ogg"), "fire sound is downloaded OGG", fire_snd.stream.resource_path)
	var idle_pitch: float = engine.pitch_scale
	var idle_db: float = engine.volume_db
	_check(bool(tank.is_reload_ready()) and not bool(reticle.is_reload_ring_visible()), "shell starts loaded and reload ring hidden")

	# ---------- Center reticle on target -> auto lock -> fire & Area3D hit ----------
	print("-- center reticle on target, auto-aim, fire & Area3D hit --")
	var dummy := DummyBody.new()
	dummy.name = "TestDummy"
	main.add_child(dummy)
	dummy.global_position = Vector3(0.0, 0.0, 7.0)   # directly ahead; center ray hits its front face
	await _wait_physics(5)
	var dummy_aim := dummy.get_aim_point()
	print("  center ray aim point=%s, on_target=%s, dummy aim centre=%s" % [tank.get_aim_target_point(), tank.is_aiming_at_target(), dummy_aim])
	_check(bool(tank.is_aiming_at_target()), "center reticle resting on target sets aiming-at-target state")
	var locked_point: Vector3 = tank.get_aim_target_point()
	_check(locked_point.distance_to(dummy_aim) < 0.05, "auto-aim locks to target centre", "aim=%s expected=%s" % [locked_point, dummy_aim])
	var frames_lock: int = await _wait_aim_settle(tank)
	var pitch_lock: float = float(tank.get_gun_pitch_deg())
	var barrel_lock: Vector3 = tank.get_barrel_direction()
	var to_dummy: Vector3 = (dummy_aim - muzzle.global_position).normalized()
	print("  aim locked in %.2fs: yaw=%.2f pitch=%.2f, barrel=%s, to_dummy=%s dot=%.5f, muzzle=%s" % [frames_lock / 60.0, float(tank.get_turret_angle_deg()), pitch_lock, barrel_lock, to_dummy, barrel_lock.dot(to_dummy), muzzle.global_position])
	_check(barrel_lock.dot(to_dummy) > 0.998, "turret yaw + gun pitch align barrel with target centre", "dot=%.5f" % barrel_lock.dot(to_dummy))

	var t_fire_ms := Time.get_ticks_msec()
	_hold("fire")
	await _wait_physics(2)
	var live_during: int = get_nodes_in_group("projectiles").size()
	_check(int(tank.shots_fired) >= 1, "left mouse fires a projectile", "shots=%d" % int(tank.shots_fired))
	_check(live_during == 1, "exactly one projectile spawned", "live=%d" % live_during)
	_check(fire_snd.playing, "fire sound playing", "volume=%.1f dB" % fire_snd.volume_db)
	# --- reload state & crosshair ring right after firing ---
	await process_frame
	var progress_early: float = float(tank.get_reload_progress())
	var ring_visible_early: bool = bool(reticle.is_reload_ring_visible())
	print("  after firing: reloading=%s progress=%.3f time_left=%.2fs ring_visible=%s" % [bool(tank.is_reloading()), progress_early, float(tank.get_reload_time_left()), ring_visible_early])
	_check(bool(tank.is_reloading()) and not bool(tank.is_reload_ready()), "firing starts reload (cannot fire instantly again)")
	_check(progress_early > 0.0 and progress_early < 0.2, "reload progress starts near 0 and grows", "%.3f" % progress_early)
	_check(ring_visible_early, "reload ring is shown around the center reticle while reloading")
	# --- firing VFX: bigger flash + smoke (downloaded Kenney Particle Pack CC0 textures) ---
	var vfx: Dictionary = tank.get_fire_vfx_state()
	print("  fire VFX right after shot: ", vfx)
	_check(bool(vfx["flash_visible"]) and bool(vfx["core_visible"]), "muzzle flash (sprite + core) visible on firing")
	_check(float(vfx["flash_scale"]) >= 1.9, "muzzle flash sprite is large (>= 1.9 m quad)", "scale=%.2f" % float(vfx["flash_scale"]))
	_check(String(vfx["flash_texture"]).ends_with("muzzle_flash.png"), "flash uses downloaded CC0 fire texture", String(vfx["flash_texture"]))
	_check(float(vfx["light_energy"]) >= 6.0 and float(vfx["light_range"]) >= 10.0, "muzzle light is stronger and larger than before", "energy=%.1f range=%.1f" % [float(vfx["light_energy"]), float(vfx["light_range"])])
	_check(bool(vfx["smoke_emitting"]) and int(vfx["smoke_amount"]) >= 20 and float(vfx["smoke_lifetime"]) >= 1.0, "muzzle smoke burst emitting on firing", "amount=%d lifetime=%.1fs" % [int(vfx["smoke_amount"]), float(vfx["smoke_lifetime"])])
	_check(String(vfx["smoke_texture"]).ends_with("smoke_puff.png"), "smoke uses downloaded CC0 smoke texture", String(vfx["smoke_texture"]))
	_check(bool(vfx["fire_particles_emitting"]) and int(vfx["fire_particles_amount"]) >= 12, "large muzzle flame particle burst emitting on firing", "amount=%d lifetime=%.2fs" % [int(vfx["fire_particles_amount"]), float(vfx["fire_particles_lifetime"])])
	_check(int(vfx["smoke_bursts"]) >= 1, "smoke/fire burst counter incremented", "%d" % int(vfx["smoke_bursts"]))
	# --- recoil feedback (tank only, camera unaffected) ---
	var hull_kick_early: float = tank.get_visual_tilt_deg().x
	var barrel_climb_early: float = float(tank.get_gun_pitch_deg()) - float(tank.get_gun_pitch_target_deg())
	var gun_slide_early: float = float(tank.get_gun_recoil_offset())
	var recoil_kick_early: float = float(tank.get_recoil_kick())
	var cam_voff_early: float = cam.v_offset
	print("  recoil (+2f): hull_kick=%.2f deg, barrel_climb=%.2f deg, gun_slide=%.2f m, recoil_kick=%.2f, camera_v_offset=%.3f, rig_has_shake=%s" % [hull_kick_early, barrel_climb_early, gun_slide_early, recoil_kick_early, cam_voff_early, rig.has_method("add_recoil_shake")])
	_check(recoil_kick_early > 0.4, "firing triggers recoil impulse on the tank", "kick=%.2f" % recoil_kick_early)
	var model_node := tank.get_node("Model") as Node3D
	var hop_early: float = model_node.position.y
	var back_early: float = model_node.position.z
	print("  recoil hull motion: hop=%.3f m, backward=%.4f m" % [hop_early, back_early])
	_check(hull_kick_early > 0.08, "hull begins a slight nose-up rock from firing recoil", "pitch@2f=%.2f deg" % hull_kick_early)
	_check(hop_early < 0.012, "hull does not jump upward as a whole (no vertical recoil hop)", "vertical offset=%.4f m" % hop_early)
	_check(absf(back_early) < 0.003, "hull does not move backward from recoil", "back=%.4f m" % back_early)
	_check(barrel_climb_early > 0.3, "gun barrel climbs slightly from firing recoil", "+%.2f deg above target" % barrel_climb_early)
	_check(gun_slide_early > 0.04, "gun visibly slides back along its mount", "%.2f m" % gun_slide_early)
	_check(absf(cam_voff_early) < 0.001 and not rig.has_method("add_recoil_shake"), "camera receives no recoil kick or shake (recoil is tank-only)", "v_offset=%.3f" % cam_voff_early)
	# sample hull sway for ~0.8 s right after firing: slight rise -> gentle rebound -> damped
	var sway_samples: Array[float] = []
	for k in 12:
		await _wait_physics(4)
		sway_samples.append(tank.get_visual_tilt_deg().x)
	var sway_max := -999.0
	var sway_min := 999.0
	for v in sway_samples:
		sway_max = maxf(sway_max, v)
		sway_min = minf(sway_min, v)
	print("  recoil sway (0.8s, every 4f): max=%.2f deg, min=%.2f deg, samples=%s" % [sway_max, sway_min, str(sway_samples)])
	_check(sway_max > 0.3 and sway_max < 1.2, "hull nose lifts only slightly (peak under ~1 deg)", "peak=+%.2f deg" % sway_max)
	_check(sway_min < -0.02, "hull sways gently through level (damped rebound)", "rebound=%.2f deg" % sway_min)
	_check(absf(sway_samples[sway_samples.size() - 1]) < 0.2, "recoil sway mostly damps out within ~0.8 s", "last=%.2f deg" % sway_samples[sway_samples.size() - 1])
	var proj := proj_root.get_child(0) as Area3D if proj_root.get_child_count() > 0 else null
	if proj:
		var proj_dir: Vector3 = proj.direction
		_check(proj.get_class() == "Area3D", "projectile root is Area3D (not RayCast)", proj.get_class())
		_check(proj_dir.dot(barrel_lock) > 0.999, "projectile flies along barrel direction (yaw+elevation)", "proj_dir=%s" % proj_dir)
		print("  projectile pos=", proj.global_position, " dir=", proj_dir, " speed=", proj.speed, " lifetime=", proj.lifetime)
	await _save_shot("res://screenshots/stage4_firing.png")
	await _wait_physics(10)
	_unhold("fire")
	await _wait_physics(4)
	print("  after impact: dummy.hit_count=%d last_damage=%d live=%d" % [dummy.hit_count, dummy.last_damage, get_nodes_in_group("projectiles").size()])
	_check(dummy.hit_count == 1, "Area3D body_entered hits target via take_damage", "hits=%d" % dummy.hit_count)
	_check(dummy.last_damage == 1, "projectile passes damage=1", "damage=%d" % dummy.last_damage)
	_check(get_nodes_in_group("projectiles").size() == 0, "projectile destroyed on hit", "live=%d" % get_nodes_in_group("projectiles").size())
	dummy.queue_free()
	# --- reload blocks firing; ring fills and disappears when ready ---
	var shots_before_block: int = int(tank.shots_fired)
	_hold("fire")
	await _wait_physics(10)
	_unhold("fire")
	await process_frame
	var progress_block: float = float(tank.get_reload_progress())
	var ring_visible_block: bool = bool(reticle.is_reload_ring_visible())
	print("  holding fire during reload: shots %d -> %d, progress %.3f -> %.3f, ring_visible=%s" % [shots_before_block, int(tank.shots_fired), progress_early, progress_block, ring_visible_block])
	_check(int(tank.shots_fired) == shots_before_block, "firing is blocked while reloading (holding LMB does not fire)", "shots=%d" % int(tank.shots_fired))
	_check(progress_block > progress_early + 0.08, "reload ring progress increases over time", "%.3f -> %.3f" % [progress_early, progress_block])
	_check(ring_visible_block, "reload ring still visible mid-reload")
	await process_frame
	print("  mid-reload ring: progress=%.2f visible=%s" % [float(tank.get_reload_progress()), bool(reticle.is_reload_ring_visible())])
	await _save_shot("res://screenshots/stage4_reload_ring.png")
	var reload_wait_frames := 0
	while not bool(tank.is_reload_ready()) and reload_wait_frames < 300:
		await physics_frame
		reload_wait_frames += 1
	await process_frame
	var reload_elapsed_ms: int = Time.get_ticks_msec() - t_fire_ms
	var ring_after_ready: bool = bool(reticle.is_reload_ring_visible())
	print("  reload finished: elapsed=%d ms (~%.2fs expected), progress=%.3f, ring_visible=%s, extra_frames=%d" % [reload_elapsed_ms, float(tank.reload_time), float(tank.get_reload_progress()), ring_after_ready, reload_wait_frames])
	_check(bool(tank.is_reload_ready()) and absf(float(tank.get_reload_progress()) - 1.0) < 0.001, "reload completes and progress reaches 1.0")
	_check(reload_elapsed_ms >= int(float(tank.reload_time) * 1000.0) - 180 and reload_elapsed_ms <= int(float(tank.reload_time) * 1000.0) + 420, "reload takes about reload_time (2.5 s)", "%d ms" % reload_elapsed_ms)
	_check(not ring_after_ready, "reload ring disappears after reload completes")
	var vfx_late: Dictionary = tank.get_fire_vfx_state()
	_check(not bool(vfx_late["flash_visible"]) and not bool(vfx_late["core_visible"]) and float(vfx_late["light_energy"]) == 0.0, "muzzle flash & light fade out after flash time")
	_check(not bool(vfx_late["smoke_emitting"]), "one-shot smoke emission has finished after its lifetime", "bursts=%d" % int(vfx_late["smoke_bursts"]))
	_check(not bool(vfx_late["fire_particles_emitting"]), "one-shot muzzle flame burst has finished")
	var hull_tilt_late: float = tank.get_visual_tilt_deg().x
	print("  recoil recovered: kick=%.3f, hull_kick=%.3f deg, gun_slide=%.3f m, barrel_climb=%.3f deg" % [float(tank.get_recoil_kick()), hull_tilt_late, float(tank.get_gun_recoil_offset()), float(tank.get_gun_pitch_deg()) - float(tank.get_gun_pitch_target_deg())])
	_check(absf(float(tank.get_recoil_kick())) < 0.01 and absf(hull_tilt_late) < 0.15 and absf(float(tank.get_gun_recoil_offset())) < 0.03 and absf(float(tank.get_gun_pitch_deg()) - float(tank.get_gun_pitch_target_deg())) < 0.25, "recoil fully recovers on the tank (hull, barrel, gun slide)", "hull=%.2f deg slide=%.2f m" % [hull_tilt_late, float(tank.get_gun_recoil_offset())])
	_check(int(tank.shots_fired) == shots_before_block, "no accidental shot fired after reload while LMB released", "shots=%d" % int(tank.shots_fired))

	# ---------- 3 second lifetime with elevated shot ----------
	print("-- projectile lifetime (3 s) with elevated shot --")
	# 计时测试放在空旷场地，避开新城区建筑。
	tank.reset_state(Vector3(0,0,150),0)
	rig.reset_view()
	await _wait_physics(18)
	rig.apply_mouse_look(Vector2(0.0, -400.0))
	await _wait_physics(45)
	await _wait_aim_settle(tank)
	var pitch_shot: float = float(tank.get_gun_pitch_target_deg())
	_hold("fire")
	await _wait_physics(2)
	_unhold("fire")
	await _wait_physics(5)
	var live_early: int = get_nodes_in_group("projectiles").size()
	var proj2 := get_nodes_in_group("projectiles")[0] as Area3D if live_early > 0 else null
	var proj2_dir: Vector3 = proj2.direction if proj2 != null else Vector3.ZERO
	print("  elevated shot: gun pitch=%.2f deg, live=%d, proj_dir.y=%.3f" % [pitch_shot, live_early, proj2_dir.y])
	_check(live_early == 1, "unobstructed projectile alive shortly after launch", "live=%d" % live_early)
	_check(proj2_dir.y > 0.08, "elevated shot projectile actually flies upward", "dir.y=%.3f" % proj2_dir.y)
	await _wait_physics(110)
	var live_mid: int = get_nodes_in_group("projectiles").size()
	_check(live_mid == 1, "projectile still alive before 3 s", "live=%d" % live_mid)
	await _wait_physics(90)
	var live_late: int = get_nodes_in_group("projectiles").size()
	_check(live_late == 0, "projectile auto-destroyed after 3 s lifetime", "live=%d" % live_late)
	rig.reset_view()
	await _wait_physics(40)

	# ---------- Dispersion bloom ring & random shell fall inside ring ----------
	print("-- dispersion ring (bloom) & random shell fall --")
	await _wait_physics(130)   # let reload complete and dispersion settle
	await _wait_aim_settle(tank)
	var disp_base: float = float(tank.get_dispersion_deg())
	var ring_base0: float = float(reticle.get_dispersion_ring_radius())
	print("  stationary: dispersion=%.3f deg, ring radius=%.2f px" % [disp_base, ring_base0])
	_check(absf(disp_base - float(tank.base_dispersion_deg)) < 0.08, "dispersion settles to base value when stationary", "%.3f deg (base %.2f)" % [disp_base, float(tank.base_dispersion_deg)])
	_check(ring_base0 >= 10.8 and ring_base0 <= 12.5, "dispersion ring shows base radius when settled", "%.2f px" % ring_base0)
	# firing bloom expands the ring
	var shots_before_bloom: int = int(tank.shots_fired)
	_hold("fire")
	await _wait_physics(2)
	_unhold("fire")
	await _wait_physics(10)
	var disp_bloom: float = float(tank.get_dispersion_deg())
	var ring_bloom: float = float(reticle.get_dispersion_ring_radius())
	print("  after firing +10f: shots %d -> %d, dispersion=%.3f deg (bloom=%.2f deg), ring=%.2f px" % [shots_before_bloom, int(tank.shots_fired), disp_bloom, float(tank.get_fire_bloom_deg()), ring_bloom])
	_check(int(tank.shots_fired) == shots_before_bloom + 1 and disp_bloom > disp_base + 0.15, "firing expands dispersion (bloom)", "%.3f -> %.3f deg" % [disp_base, disp_bloom])
	_check(ring_bloom > ring_base0 + 1.0, "dispersion ring visibly expands after firing", "%.2f -> %.2f px" % [ring_base0, ring_bloom])
	for p in get_nodes_in_group("projectiles"):
		p.queue_free()
	await _wait_physics(220)
	var disp_recover: float = float(tank.get_dispersion_deg())
	var ring_recover: float = float(reticle.get_dispersion_ring_radius())
	print("  after bloom decay: dispersion=%.3f deg, ring=%.2f px" % [disp_recover, ring_recover])
	_check(absf(disp_recover - disp_base) < 0.08 and absf(ring_recover - ring_base0) < 0.8, "dispersion and ring shrink back after bloom decays", "disp %.3f -> %.3f, ring %.2f -> %.2f" % [disp_bloom, disp_recover, ring_bloom, ring_recover])
	# 12 probe shots at fixed base dispersion: collect random landing errors
	var probe_errors: Array[float] = []
	var probe_dir_diffs: Array[float] = []
	for i in 12:
		tank.set("_reload_left", 0.0)
		tank.set("_fire_bloom_deg", 0.0)
		tank.set("_dispersion_deg", float(tank.base_dispersion_deg))
		tank.set("_recoil_kick", 0.0)
		await _wait_physics(70)   # let gun/hull recover from the previous probe shot's recoil
		await _wait_aim_settle(tank)
		var barrel_dir: Vector3 = tank.get_barrel_direction()
		var before_shots: int = int(tank.shots_fired)
		_hold("fire")
		await _wait_physics(2)
		_unhold("fire")
		var err_deg: float = float(tank.get_last_shot_error_deg())
		var shot_dir: Vector3 = tank.get_last_shot_direction()
		probe_errors.append(err_deg)
		probe_dir_diffs.append(rad_to_deg(acos(clampf(barrel_dir.dot(shot_dir), -1.0, 1.0))))
		if int(tank.shots_fired) != before_shots + 1:
			_check(false, "probe shot %d fired" % i)
		for p in get_nodes_in_group("projectiles"):
			p.queue_free()
		await _wait_physics(1)
	var probe_sum := 0.0
	var probe_max := 0.0
	var probe_min := 1e9
	var probe_match_max := 0.0
	for i in probe_errors.size():
		probe_sum += probe_errors[i]
		probe_max = maxf(probe_max, probe_errors[i])
		probe_min = minf(probe_min, probe_errors[i])
		probe_match_max = maxf(probe_match_max, absf(probe_errors[i] - probe_dir_diffs[i]))
	var probe_mean := probe_sum / float(probe_errors.size())
	print("  12 probe shots at ring=%.2f deg: mean error=%.3f, min=%.3f, max=%.3f deg; max |error - actual direction deviation|=%.4f deg" % [disp_base, probe_mean, probe_min, probe_max, probe_match_max])
	_check(probe_max <= disp_base + 0.011, "every shell lands inside the dispersion ring", "max=%.3f <= ring %.3f deg" % [probe_max, disp_base])
	_check(probe_mean < disp_base * 0.72 and probe_mean > disp_base * 0.12, "shells cluster near the centre (mean error well below ring radius)", "mean=%.3f vs ring %.3f deg" % [probe_mean, disp_base])
	_check(probe_max > disp_base * 0.25, "scatter reaches outward within ring (not fixed or zero offset)", "max=%.3f deg, min=%.3f deg" % [probe_max, probe_min])
	_check(probe_match_max < 0.03, "actual projectile direction matches recorded yaw/pitch random error", "diff=%.4f deg" % probe_match_max)
	for p in get_nodes_in_group("projectiles"):
		p.queue_free()
	await _wait_physics(110)
	rig.reset_view()
	await _wait_physics(35)
	await _wait_aim_settle(tank)

	# ---------- Track animation + audio dynamics while driving ----------
	print("-- track animation & audio dynamics --")
	# 南部平直路段提供足够的加速和转弯空间。
	tank.reset_state(Vector3(0,0,170),0)
	rig.reset_view()
	await _wait_physics(18)
	print("  DBG before driving: shots_fired=%d reload_left=%.2f recoil_kick=%.3f tilt=%s" % [int(tank.shots_fired), float(tank.get("_reload_left")), float(tank.get_recoil_kick()), tank.get_visual_tilt_deg()])
	var bone := tank.get_node("Model/Hull/TankArmature/Skeleton3D/TankTrack22_L") as Node3D
	var bone_pos0 := bone.position
	_hold("move_forward")
	await _wait_physics(35)
	var anim_mid: Dictionary = tank.get_track_anim_state()
	var bone_pos_mid := bone.position
	var tilt_accel: Vector2 = tank.get_visual_tilt_deg()
	var exhaust_moving: bool = bool(tank.is_exhaust_emitting())
	var disp_accel: float = float(tank.get_dispersion_deg())
	await _wait_physics(223)   # 4.3 s total, sample at cruise
	var anim_end: Dictionary = tank.get_track_anim_state()
	var bone_pos_end := bone.position
	var pitch_fast: float = engine.pitch_scale
	var engine_db_fast: float = engine.volume_db
	var track_db_fast: float = track.volume_db
	var track_pitch_fast: float = track.pitch_scale
	var speed_fast: float = tank.get_signed_speed()
	var disp_fast: float = float(tank.get_dispersion_deg())
	var ring_fast: float = float(reticle.get_dispersion_ring_radius())
	_unhold("move_forward")
	await _wait_physics(16)
	var tilt_brake: Vector2 = tank.get_visual_tilt_deg()
	var speed_braking: float = tank.get_signed_speed()
	await _save_shot("res://screenshots/stage4_audio_moving.png")
	print("  suspension: accelerating tilt=%s deg (pitch, roll); braking tilt=%s deg at speed %.2f m/s; exhaust moving=%s" % [tilt_accel, tilt_brake, speed_braking, exhaust_moving])
	_check(tilt_accel.x > 0.3 and tilt_accel.x < 1.2, "accelerating lifts the nose (suspension pitch > 0)", "pitch=%.2f deg" % tilt_accel.x)
	_check(absf(tilt_accel.y) < 0.2, "straight acceleration has ~no roll", "roll=%.2f deg" % tilt_accel.y)
	_check(tilt_brake.x < -0.2, "releasing throttle / braking dips the nose (suspension pitch < 0)", "pitch=%.2f deg" % tilt_brake.x)
	_check(exhaust_moving, "exhaust white smoke emitting while driving")
	print("  moving 4.3s: speed=%.2f m/s; engine pitch %.2f -> %.2f, vol %.1f -> %.1f dB; track vol=%.1f dB pitch=%.2f" % [
		speed_fast, idle_pitch, pitch_fast, idle_db, engine_db_fast, track_db_fast, track_pitch_fast])
	print("  track anim: mid=%s end=%s; bone pos start=%s mid=%s end=%s" % [anim_mid, anim_end, bone_pos0, bone_pos_mid, bone_pos_end])
	_check(absf(speed_fast - float(tank.max_forward_speed)) < 0.15, "reaches the slower max speed", "%.2f / %.2f m/s" % [speed_fast, float(tank.max_forward_speed)])
	_check(pitch_fast > idle_pitch + 0.3, "engine pitch rises with speed", "%.2f -> %.2f" % [idle_pitch, pitch_fast])
	_check(engine_db_fast > idle_db + 3.0, "engine volume rises with speed", "%.1f -> %.1f dB" % [idle_db, engine_db_fast])
	_check(track_db_fast > -30.0 and track_pitch_fast > 0.9, "downloaded track loop audible and pitched up while moving", "vol=%.1f dB pitch=%.2f" % [track_db_fast, track_pitch_fast])
	_check(not tank.has_node("TrackClank"), "no repeated metal impact player while driving")
	_check(anim_end["clip"] == "TankArmature|Tank_Forward" and anim_end["speed_scale"] > 0.8, "track animation: Tank_Forward clip playing fast", "clip=%s speed=%.2f" % [anim_end["clip"], anim_end["speed_scale"]])
	_check(not bone_pos_mid.is_equal_approx(bone_pos0) or not bone_pos_end.is_equal_approx(bone_pos0), "track link bone actually moves (dynamic track FX)", "pos %s -> %s -> %s" % [bone_pos0, bone_pos_mid, bone_pos_end])

	var track_frames := 0
	while (engine.playing or track.playing or absf(float(tank.get_signed_speed())) > 0.05) and track_frames < 240:
		await physics_frame
		track_frames += 1
	print("  stopped after %.2fs: speed=%.2f, engine pitch=%.2f vol=%.1f dB, track vol=%.1f dB, anim speed=%.2f" % [
		track_frames / 60.0, float(tank.get_signed_speed()), engine.pitch_scale, engine.volume_db, track.volume_db, tank.get_track_anim_state()["speed_scale"]])
	_check(track.volume_db <= -40.0, "track loop fades out when stopped", "track vol=%.1f dB" % track.volume_db)
	_check(absf(engine.pitch_scale - idle_pitch) < 0.05 and engine.volume_db < idle_db + 1.5, "engine returns to idle", "pitch=%.2f vol=%.1f" % [engine.pitch_scale, engine.volume_db])
	_check(is_zero_approx(tank.get_track_anim_state()["speed_scale"]), "track animation stops when stationary", "speed_scale=%.2f" % tank.get_track_anim_state()["speed_scale"])
	await _wait_physics(40)
	var tilt_rest: Vector2 = tank.get_visual_tilt_deg()
	_check(absf(tilt_rest.x) < 0.3 and absf(tilt_rest.y) < 0.15, "suspension settles back to level when stopped", "pitch=%.2f roll=%.2f" % [tilt_rest.x, tilt_rest.y])
	_check(not bool(tank.is_exhaust_emitting()), "exhaust smoke stops when stationary")
	# regression: stationary tank must not visibly jitter
	var rest_model := tank.get_node("Model") as Node3D
	var rest_pos0 := rest_model.position
	var rest_rot0 := rest_model.rotation
	var max_jitter := 0.0
	var first_bad := ""
	for i in 30:
		await physics_frame
		var dp := rest_model.position.distance_to(rest_pos0)
		var dr := (rest_model.rotation - rest_rot0).length()
		if maxf(dp, dr) > 0.00005 and first_bad == "":
			first_bad = "frame %d: pos0=%s pos=%s rot0=%s rot=%s speed=%.4f" % [i, rest_pos0, rest_model.position, rest_rot0, rest_model.rotation, float(tank.get_signed_speed())]
		max_jitter = maxf(max_jitter, dp)
		max_jitter = maxf(max_jitter, dr)
	print("  stationary 30-frame visual jitter = %.7f (pos m / rot rad) %s" % [max_jitter, first_bad])
	print("  DBG at jitter check: shots_fired=%d reload_left=%.2f recoil_kick=%.3f fire_pressed=%s" % [int(tank.shots_fired), float(tank.get("_reload_left")), float(tank.get_recoil_kick()), Input.is_action_pressed("fire")])
	_check(max_jitter < 0.00005, "no visual jitter while tank is stationary", "max delta=%.7f" % max_jitter)

	# roll while turning at speed
	_hold("move_forward")
	await _wait_physics(200)  # accelerate before testing a high-speed turn
	_hold("turn_left")
	await _wait_physics(55)
	var tilt_turn: Vector2 = tank.get_visual_tilt_deg()
	var disp_turn: float = float(tank.get_dispersion_deg())
	var exhaust_turn: bool = bool(tank.is_exhaust_emitting())
	_unhold("turn_left")
	_unhold("move_forward")
	print("  turning left at speed: tilt=%s deg (pitch, roll), exhaust=%s" % [tilt_turn, exhaust_turn])
	_check(tilt_turn.y < -0.3 and tilt_turn.y > -1.6, "turning left at speed rolls hull outward (negative roll)", "roll=%.2f deg" % tilt_turn.y)
	_check(exhaust_turn, "exhaust smoke active while manoeuvring")
	_check(disp_accel > disp_base + 0.2 and disp_fast > disp_base + 0.8, "driving expands dispersion (speed bloom)", "base %.2f -> accel %.2f -> fast %.2f deg" % [disp_base, disp_accel, disp_fast])
	_check(ring_fast > ring_base0 + 2.0, "dispersion ring grows while driving", "%.2f -> %.2f px" % [ring_base0, ring_fast])
	_check(disp_turn > disp_fast + 0.2, "turning at speed expands dispersion further", "%.2f -> %.2f deg" % [disp_fast, disp_turn])
	await _wait_physics(330)
	var tilt_end: Vector2 = tank.get_visual_tilt_deg()
	_check(absf(tilt_end.x) < 0.3 and absf(tilt_end.y) < 0.3 and not bool(tank.is_exhaust_emitting()), "suspension & exhaust return to rest after manoeuvre", "pitch=%.2f roll=%.2f" % [tilt_end.x, tilt_end.y])
	var disp_end: float = float(tank.get_dispersion_deg())
	var ring_end: float = float(reticle.get_dispersion_ring_radius())
	print("  dispersion after manoeuvre stopped: %.3f -> %.3f deg, ring %.2f px (base %.2f px)" % [disp_turn, disp_end, ring_end, ring_base0])
	_check(disp_end < disp_turn - 0.8 and absf(disp_end - disp_base) < 0.15, "dispersion shrinks back after stopping", "%.2f -> %.2f deg" % [disp_turn, disp_end])
	_check(absf(ring_end - ring_base0) < 1.5, "dispersion ring shrinks back to base radius", "%.2f px" % ring_end)

	print("=== RESULT: %d/%d checks passed, %d failed ===" % [_checks - _failures, _checks, _failures])
	quit(0 if _failures == 0 else 1)



