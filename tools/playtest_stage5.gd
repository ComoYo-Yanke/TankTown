extends SceneTree
## 阶段 5 自动试玩：城市与目标（配合中央准心 + 鼠标镜头自动瞄准）
## - 5 栋 Kenney CC0 建筑（碰撞体、不同 GLB 类型）
## - 8 个可摧毁目标（油桶 HP2 / 木箱 HP3，group "targets"）
## - 坦克在街道中正常行驶；撞建筑被阻挡；炮弹被建筑挡住
## - 中央准心对准目标 -> 炮塔/火炮自动瞄准 -> 2 发摧毁油桶、3 发摧毁木箱，带消失效果
## 运行：godot --path . --position 60,60 --script res://tools/playtest_stage5.gd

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


## 把坦克放在目标正前方 distance 米处（车体 -Z 指向目标），镜头复位到默认后方视角，
## 中心准心射线落在目标上，等待炮塔/火炮自动瞄准收敛。返回是否锁定到目标。
func _place_and_aim_at_target(tank: CharacterBody3D, rig: Node3D, target_pos: Vector3, distance: float = 7.0) -> bool:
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


func _wait_reload_ready(tank: CharacterBody3D, max_frames: int = 280) -> int:
	for i in max_frames:
		if bool(tank.is_reload_ready()):
			return i
		await physics_frame
	return max_frames


func _fire_shot(tank: CharacterBody3D) -> void:
	await _wait_reload_ready(tank)
	_hold("fire")
	await _wait_physics(2)
	_unhold("fire")
	await _wait_physics(10)


func _run() -> void:
	print("=== Stage 5 playtest: city & destructible targets ===")
	var err := change_scene_to_file("res://scenes/Main.tscn")
	_check(err == OK, "Main scene loads", "err=%d" % err)
	await process_frame
	await _wait_physics(2)
	var main: Node3D = current_scene
	var tank: CharacterBody3D = main.get_node("Tank")
	var rig: Node3D = main.get_node("CameraRig")
	Input.use_accumulated_input = false
	rig.mouse_input_enabled = false
	rig.reset_view()
	await _wait_physics(8)

	# ---------- Buildings ----------
	print("-- buildings --")
	var buildings := main.get_node("Buildings").get_children()
	_check(buildings.size() == 5, "5 buildings placed", "%d" % buildings.size())
	var building_group := get_nodes_in_group("buildings")
	_check(building_group.size() == 5, "5 buildings in group 'buildings'", "%d" % building_group.size())
	var all_static_with_shape := true
	for b in buildings:
		var cs := b.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if not (b is StaticBody3D and (b as StaticBody3D).collision_layer == 1 and cs != null and cs.shape is BoxShape3D):
			all_static_with_shape = false
	_check(all_static_with_shape, "every building is StaticBody3D(layer 1) + BoxShape3D collider")
	_check(main.get_node("Buildings/BuildingA") is StaticBody3D and main.get_node("Buildings/BuildingE") is StaticBody3D, "Kenney GLB buildings wrapped as BuildingA..E scenes")

	var building_e_cs := main.get_node("Buildings/BuildingE/CollisionShape3D") as CollisionShape3D
	var e_box := building_e_cs.shape as BoxShape3D
	var e_world_aabb: AABB = building_e_cs.global_transform * AABB(-e_box.size * 0.5, e_box.size)
	print("  BuildingE front face world z=%.2f, footprint=%.2f x %.2f, height=%.2f" % [e_world_aabb.end.z, e_world_aabb.size.x, e_world_aabb.size.z, e_world_aabb.size.y])
	_check(e_world_aabb.end.z > -21.0 and e_world_aabb.end.z < -20.0, "BuildingE collider front face at expected z≈-20.5", "z=%.2f" % e_world_aabb.end.z)

	# ---------- Targets ----------
	print("-- targets --")
	var targets: Array = main.get_registered_targets()
	var group_targets := get_nodes_in_group("targets")
	_check(group_targets.size() == 8 and targets.size() == 8, "8 targets registered in group 'targets'", "group=%d main=%d" % [group_targets.size(), targets.size()])
	_check(main.get_total_targets() == 8 and main.get_remaining_targets() == 8, "Main tracks 8/8 targets", "%d/%d" % [main.get_remaining_targets(), main.get_total_targets()])
	var kinds := {}
	var hp_ok := true
	var layers_ok := true
	for t in targets:
		kinds[t.kind] = int(kinds.get(t.kind, 0)) + 1
		if int(t.max_hp) < 2 or int(t.max_hp) > 3:
			hp_ok = false
		if int(t.collision_layer) != 4:
			layers_ok = false
	print("  target kinds: barrels=%d crates=%d" % [int(kinds.get(0, 0)), int(kinds.get(1, 0))])
	_check(int(kinds.get(0, 0)) == 5 and int(kinds.get(1, 0)) == 3, "5 barrels + 3 crates", "barrel=%d crate=%d" % [int(kinds.get(0, 0)), int(kinds.get(1, 0))])
	_check(hp_ok, "all targets have HP 2-3")
	_check(layers_ok, "all targets on layer 3 (value 4) for projectile Area3D mask 5")
	var shapes_ok := true
	for t in targets:
		var cs := t.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if cs == null or cs.shape == null:
			shapes_ok = false
		elif int(t.kind) == 0 and not (cs.shape is CylinderShape3D):
			shapes_ok = false
		elif int(t.kind) == 1 and not (cs.shape is BoxShape3D):
			shapes_ok = false
	_check(shapes_ok, "barrels use CylinderMesh/Shape, crates use BoxMesh/Shape placeholders")
	_check(float(tank.projectile_speed) >= 60.0, "projectile speed increased (>= 60 m/s)", "%.1f m/s" % float(tank.projectile_speed))

	var clearance_ok := true
	for t in targets:
		var p: Vector3 = t.global_position
		for b in buildings:
			var cs := b.get_node("CollisionShape3D") as CollisionShape3D
			var box := cs.shape as BoxShape3D
			var wa: AABB = cs.global_transform * AABB(-box.size * 0.5, box.size)
			if wa.grow(0.4).has_point(Vector3(p.x, wa.position.y + 0.5, p.z)):
				clearance_ok = false
				print("  overlap: %s with %s" % [t.name, b.name])
	_check(clearance_ok, "no target overlaps a building footprint")

	# ---------- Tank drives through the street ----------
	print("-- tank driving through street --")
	tank.reset_state(main.spawn_position, 0.0)
	rig.reset_view()
	await _wait_physics(5)
	_hold("move_forward")
	await _wait_physics(150)  # sample during acceleration
	var pos_mid: Vector3 = tank.global_position
	var speed_mid: float = tank.get_signed_speed()
	await _save_shot("res://screenshots/stage5_driving.png")
	await _wait_physics(105)   # 4.25 s total
	var pos_end: Vector3 = tank.global_position
	var speed_end: float = tank.get_signed_speed()
	_unhold("move_forward")
	print("  t=2.5s: pos=%s speed=%.2f | t=4.25s: pos=%s speed=%.2f" % [pos_mid, speed_mid, pos_end, speed_end])
	_check(absf(speed_end - float(tank.max_forward_speed)) < 0.1, "tank reaches cruise speed on street", "%.2f m/s" % speed_end)
	_check(absf(pos_mid.x) < 0.1 and absf(pos_end.x) < 0.1, "tank keeps straight line through street (no snag)", "x: %.3f -> %.3f" % [pos_mid.x, pos_end.x])
	_check(pos_end.z < -5.0, "tank travels > 19 m between buildings", "z 14 -> %.2f" % pos_end.z)
	_check(absf(pos_end.y) < 0.05, "tank stays on ground", "y=%.3f" % pos_end.y)
	await _wait_physics(80)
	_check(absf(float(tank.get_signed_speed())) < 0.05, "tank stops after releasing W", "v=%.2f" % float(tank.get_signed_speed()))

	# ---------- Tank is blocked by a building ----------
	print("-- tank vs building collision --")
	tank.reset_state(Vector3(0.0, 0.0, -15.0), 0.0)
	rig.reset_view()
	await _wait_physics(5)
	_hold("move_forward")
	await _wait_physics(160)  # 2.67 s; free travel would be ~9.2 m -> z≈-24.2 (inside BuildingE)
	var wall_pos: Vector3 = tank.global_position
	_unhold("move_forward")
	print("  held W 2.67s toward BuildingE (front z=%.2f): tank center z=%.2f (free-drive would be z≈-24.2)" % [e_world_aabb.end.z, wall_pos.z])
	_check(wall_pos.z > e_world_aabb.end.z, "tank center never enters BuildingE footprint", "tank.z=%.2f > front=%.2f" % [wall_pos.z, e_world_aabb.end.z])
	_check(wall_pos.z < -17.5 and wall_pos.z > -19.5, "tank stopped at the wall (hull front touches facade)", "z=%.2f" % wall_pos.z)
	_check(absf(wall_pos.x) < 0.2 and absf(wall_pos.y) < 0.05, "tank stays upright and aligned at wall", "pos=%s" % wall_pos)
	await _wait_physics(36)

	# ---------- Projectile blocked by building ----------
	print("-- projectile vs building --")
	tank.reset_state(Vector3(-9.5, 0.0, 13.0), 0.0)
	rig.reset_view()
	await _wait_physics(4)
	await _wait_aim_settle(tank)
	var shots_before: int = int(tank.shots_fired)
	var aim_wall: Vector3 = tank.get_aim_target_point()
	_hold("fire")
	await _wait_physics(2)
	_unhold("fire")
	await _wait_physics(20)
	var live_after_wall: int = get_nodes_in_group("projectiles").size()
	print("  fired at BuildingA facade (aim=%s): shots %d -> %d, live projectiles=%d, remaining targets=%d" % [aim_wall, shots_before, int(tank.shots_fired), live_after_wall, main.get_remaining_targets()])
	_check(int(tank.shots_fired) == shots_before + 1, "shot fired toward building")
	_check(live_after_wall == 0, "projectile destroyed on building body", "live=%d" % live_after_wall)
	_check(main.get_remaining_targets() == 8, "building hit does not count as target destruction", "remaining=%d" % main.get_remaining_targets())
	var wall_fx: Array = get_nodes_in_group("explosions")
	var wall_info: Dictionary = wall_fx[0].get_effect_info() if wall_fx.size() > 0 else {}
	var wall_kids: String = str(wall_info.get("children", []))
	print("  building impact: explosions=%d info=%s" % [wall_fx.size(), wall_info])
	_check(wall_fx.size() >= 1, "shell impact on building spawns explosion VFX", "count=%d" % wall_fx.size())
	_check(not wall_kids.contains("Fireball") and wall_kids.contains("ExplosionSmoke") and wall_kids.contains("Sparks") and not wall_kids.contains("FlashLight") and wall_kids.contains("ExplosionSound"), "building impact has dust, sparks and sound without fire or flash", wall_kids)
	await _wait_physics(25)

	# ---------- Barrel (HP 2) ----------
	print("-- barrel target (HP 2) --")
	var barrel: Node = main.get_node("Targets/BarrelA")
	var locked_barrel: bool = await _place_and_aim_at_target(tank, rig, barrel.global_position, 7.0)
	print("  tank=%s barrel=%s aim=%s locked=%s barrel_target_yaw=%.2f pitch=%.2f" % [tank.global_position, barrel.global_position, tank.get_aim_target_point(), locked_barrel, float(tank.get_turret_target_angle_deg()), float(tank.get_gun_pitch_target_deg())])
	_check(locked_barrel, "center reticle locks onto barrel target")
	var rem0: int = main.get_remaining_targets()
	await _fire_shot(tank)
	print("  after shot 1: hp=%d alive=%s remaining=%d" % [int(barrel.get_hp()), bool(barrel.is_alive()), main.get_remaining_targets()])
	_check(bool(barrel.is_alive()) and int(barrel.get_hp()) == 1, "barrel survives first hit with hp=1", "hp=%d" % int(barrel.get_hp()))
	_check(main.get_remaining_targets() == rem0, "remaining count unchanged after non-lethal hit", "%d" % main.get_remaining_targets())
	var small_fx := 0
	for e in get_nodes_in_group("explosions"):
		if float(e.get("effect_scale")) < 0.7:
			small_fx += 1
	_check(small_fx >= 1, "non-lethal hit spawns a small explosion burst", "small_fx=%d" % small_fx)
	await _fire_shot(tank)
	print("  after shot 2: hp=%d alive=%s remaining=%d in_group=%s collision_layer=%d" % [int(barrel.get_hp()), bool(barrel.is_alive()), main.get_remaining_targets(), bool(barrel.is_in_group("targets")), int(barrel.collision_layer)])
	_check(not bool(barrel.is_alive()) and int(barrel.get_hp()) == 0, "barrel destroyed on 2nd hit", "alive=%s hp=%d" % [bool(barrel.is_alive()), int(barrel.get_hp())])
	_check(not bool(barrel.is_in_group("targets")), "destroyed barrel removed from group 'targets'")
	_check(main.get_remaining_targets() == rem0 - 1, "remaining count decremented", "%d -> %d" % [rem0, main.get_remaining_targets()])
	var big_fx: Array = []
	for e in get_nodes_in_group("explosions"):
		if float(e.get("effect_scale")) >= 0.9:
			big_fx.append(e)
	var big_info: Dictionary = big_fx[0].get_effect_info() if big_fx.size() > 0 else {}
	print("  lethal hit: big explosions=%d info=%s" % [big_fx.size(), big_info])
	_check(big_fx.size() >= 1, "destroyed barrel spawns a large explosion at its centre", "count=%d" % big_fx.size())
	var barrel_visual: Node3D = barrel.get_node("Visual")
	_check(int(barrel.collision_layer) == 0, "destroyed barrel collider disabled (layer=0)", "layer=%d" % int(barrel.collision_layer))
	await _wait_physics(36)
	print("  disappear effect: visual.visible=%s scale=%.3f" % [barrel_visual.visible, barrel_visual.scale.y])
	_check(not barrel_visual.visible and barrel_visual.scale.y < 0.05, "destroyed barrel plays scale-to-zero disappear effect", "visible=%s scale=%.3f" % [barrel_visual.visible, barrel_visual.scale.y])
	await _save_shot("res://screenshots/stage5_barrel_destroyed.png")
	await _wait_physics(36)

	# ---------- Crate (HP 3) ----------
	print("-- crate target (HP 3) --")
	var crate: Node = main.get_node("Targets/CrateA")
	var locked_crate: bool = await _place_and_aim_at_target(tank, rig, crate.global_position, 7.0)
	print("  tank=%s crate=%s aim=%s locked=%s barrel_target_yaw=%.2f pitch=%.2f" % [tank.global_position, crate.global_position, tank.get_aim_target_point(), locked_crate, float(tank.get_turret_target_angle_deg()), float(tank.get_gun_pitch_target_deg())])
	_check(locked_crate, "center reticle locks onto crate target")
	var rem_crate0: int = main.get_remaining_targets()
	for shot in range(1, 4):
		await _fire_shot(tank)
		print("  after shot %d: hp=%d alive=%s remaining=%d" % [shot, int(crate.get_hp()), bool(crate.is_alive()), main.get_remaining_targets()])
		if shot < 3:
			_check(bool(crate.is_alive()) and int(crate.get_hp()) == 3 - shot, "crate survives shot %d with hp=%d" % [shot, 3 - shot], "hp=%d" % int(crate.get_hp()))
	_check(not bool(crate.is_alive()) and int(crate.get_hp()) == 0, "crate destroyed on 3rd hit", "alive=%s hp=%d" % [bool(crate.is_alive()), int(crate.get_hp())])
	_check(main.get_remaining_targets() == rem_crate0 - 1, "remaining count decremented after crate", "%d -> %d" % [rem_crate0, main.get_remaining_targets()])
	await _wait_physics(36)
	var crate_visual: Node3D = crate.get_node("Visual")
	_check(not crate_visual.visible and crate_visual.get_child(0).scale.x < 0.05, "destroyed crate planks scatter and hide", "visible=%s scale=%.3f" % [crate_visual.visible, crate_visual.get_child(0).scale.x])
	_check(main.get_remaining_targets() == 6, "6 targets remain after 1 barrel + 1 crate destroyed", "%d" % main.get_remaining_targets())
	await _save_shot("res://screenshots/stage5_crate_destroyed.png")

	# ---------- Reset via Main.reset_range (full R-key test in stage 6) ----------
	print("-- reset_range restores range --")
	main.reset_range()
	await _wait_physics(6)
	_check(main.get_remaining_targets() == 8 and get_nodes_in_group("targets").size() == 8, "reset restores 8 targets", "remaining=%d group=%d" % [main.get_remaining_targets(), get_nodes_in_group("targets").size()])
	_check(bool(barrel.is_alive()) and int(barrel.get_hp()) == 2 and barrel.get_node("Visual").visible, "destroyed barrel restored (hp=2, visible)")
	_check(bool(crate.is_alive()) and int(crate.get_hp()) == 3 and crate.get_node("Visual").visible, "destroyed crate restored (hp=3, visible)")
	_check(tank.global_position.distance_to(main.spawn_position) < 0.05, "tank reset to spawn", "pos=%s" % tank.global_position)
	_check(absf(rig.get_view_yaw()) < 0.05 and absf(rad_to_deg(rig.get_camera_pitch_rad()) - rad_to_deg(rig.default_pitch_rad)) < 0.2, "camera reset behind tank", "yaw=%.2f pitch=%.2f" % [rad_to_deg(rig.get_view_yaw()), rad_to_deg(rig.get_camera_pitch_rad())])

	print("=== RESULT: %d/%d checks passed, %d failed ===" % [_checks - _failures, _checks, _failures])
	quit(0 if _failures == 0 else 1)