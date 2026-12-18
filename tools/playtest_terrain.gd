extends SceneTree
## 自然地形与可压断树木自动试玩：
## - 地图扩大到 600m×600m；市中心平整区保持高度 0；外围有丘陵、缓坡、沟壑
## - 坦克可爬上小山坡、驶入并穿过沟壑；车身视觉贴合坡面
## - 坦克可直接压断树木（不留碰撞阻挡），树木倒下并留下树桩；R 重置后恢复
## - 地图四周有不可见边界墙
## 运行：godot --path . --position 60,60 --script res://tools/playtest_terrain.gd

var _failures: int = 0
var _checks: int = 0
var _held_actions: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(condition: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if condition:
		print("  PASS  ", label, (" — " + detail) if detail != "" else "")
	else:
		_failures += 1
		print("  FAIL  ", label, (" — " + detail) if detail != "" else "")


func _hold(action: String) -> void:
	if not _held_actions.has(action):
		_held_actions.append(action)
	Input.action_press(action)


func _unhold(action: String) -> void:
	_held_actions.erase(action)
	Input.action_release(action)


func _wait_physics(frames: int) -> void:
	for i in frames:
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


func _run() -> void:
	print("=== Terrain & crushable trees playtest ===")
	var err := change_scene_to_file("res://scenes/Main.tscn")
	_check(err == OK, "Main scene loads with terrain", "err=%d" % err)
	await process_frame
	await _wait_physics(2)
	var main: Node3D = current_scene
	var tank: CharacterBody3D = main.get_node("Tank")
	var rig: Node3D = main.get_node("CameraRig")
	var ground: StaticBody3D = main.get_node("Ground")
	Input.use_accumulated_input = false
	rig.mouse_input_enabled = false
	rig.reset_view()
	await _wait_physics(10)

	# ---------- Terrain structure ----------
	print("-- terrain: enlarged map, flat city, hills, ditches --")
	_check(ground.has_method("sample_height") and ground.has_method("get_slope"), "Ground uses procedural Terrain script")
	_check(ground.has_method("get_map_size") and absf(float(ground.get_map_size()) - 600.0) < 0.1, "map enlarged to 600 m x 600 m (was 140 m)", "%.0f m" % float(ground.get_map_size()))
	var terrain_mesh := ground.get_node_or_null("TerrainMesh")
	_check(terrain_mesh!=null and terrain_mesh.get_child_count()==64,"terrain visual chunks generated")
	if terrain_mesh!=null:
		var t_aabb := AABB()
		var triangles := 0
		for tile: MeshInstance3D in terrain_mesh.get_children():
			t_aabb = t_aabb.merge(tile.mesh.get_aabb())
			triangles += tile.mesh.surface_get_array_index_len(0)/3
		_check(t_aabb.size.x>=599 and t_aabb.size.z>=599 and triangles==720000,"terrain tiles cover full 600 m map")
	var flat_ok := true
	for pt in [Vector2(0, 0), Vector2(20, -10), Vector2(-40, 30), Vector2(46, 44), Vector2(-47, -45)]:
		if absf(float(ground.sample_height(pt.x, pt.y))) > 0.001:
			flat_ok = false
			print("  non-flat city sample: ", pt, " -> ", ground.sample_height(pt.x, pt.y))
	_check(flat_ok, "city plateau (|x|<=48, |z|<=46) stays at height 0")
	var h_hill1: float = float(ground.sample_height(78, -18))
	var h_hill2: float = float(ground.sample_height(-45, -88))
	var h_hill3: float = float(ground.sample_height(42, -92))
	var h_ditch1: float = float(ground.sample_height(71, 90))
	var h_ditch2: float = float(ground.sample_height(-74, 86))
	var h_ditch3: float = float(ground.sample_height(-78, -48))
	print("  hill heights: (78,-18)=%.2f (-45,-88)=%.2f (42,-92)=%.2f m" % [h_hill1, h_hill2, h_hill3])
	print("  ditch depths: A(71,90)=%.2f B(-74,86)=%.2f C(-78,-48)=%.2f m" % [h_ditch1, h_ditch2, h_ditch3])
	_check(h_hill1 > 4.5 and h_hill2 > 6.0 and h_hill3 > 5.0, "small hills rise 5-9 m outside the city", "%.1f / %.1f / %.1f m" % [h_hill1, h_hill2, h_hill3])
	_check(h_ditch1 < -1.0 and h_ditch2 < -1.0 and h_ditch3 < -0.7, "three dry ditches cut below ground level", "%.2f / %.2f / %.2f m" % [h_ditch1, h_ditch2, h_ditch3])
	var slope_hill: Vector2 = ground.get_slope(78 + 12, -18)
	var slope_edge: Vector2 = ground.get_slope(64, -18)
	print("  slopes: hill flank |grad|=%.2f, boundary blend |grad|=%.2f" % [slope_hill.length(), slope_edge.length()])
	_check(slope_hill.length() > 0.05 and slope_hill.length() < 0.75, "hill flanks are gentle enough for the tank to climb", "|grad|=%.2f" % slope_hill.length())

	# ---------- Trees spawned ----------
	print("-- trees --")
	var trees: Array = get_nodes_in_group("trees")
	var initial_tree_count: int = trees.size()
	var tree_positions_ok := true
	var trees_in_city := 0
	for tr in trees:
		var tp: Vector3 = tr.global_position
		if absf(tp.y - float(ground.sample_height(tp.x, tp.z))) > 0.08:
			tree_positions_ok = false
		if absf(tp.x) < 48.0 and absf(tp.z) < 46.0:
			trees_in_city += 1
	print("  trees spawned=%d, in group=%d, trees inside city plateau=%d" % [int(ground.get_spawned_tree_count()), trees.size(), trees_in_city])
	_check(trees.size() >= 30 and trees.size() == int(ground.get_spawned_tree_count()), "30+ trees spawned in group 'trees'", "%d" % trees.size())
	_check(tree_positions_ok, "every tree sits on the terrain surface")
	_check(trees_in_city == 0, "no trees inside the city plateau")

	# ---------- Terrain overview screenshot ----------
	var view_x := 58.0
	var view_z := -18.0
	tank.reset_state(Vector3(view_x, float(ground.sample_height(view_x, view_z)) + 0.05, view_z), -PI * 0.5)
	rig.reset_view()
	await _wait_physics(25)
	var foot_slope_len: float = (ground.get_slope(view_x, view_z) as Vector2).length()
	var foot_lift: float = tank.global_position.y - float(ground.sample_height(view_x, view_z))
	_check(foot_lift > -0.15 and foot_lift < 0.35 + foot_slope_len * 2.3, "tank collision box rests on the sloped terrain at hill foot", "root lift=%.2f m (slope %.2f)" % [foot_lift, foot_slope_len])
	await _save_shot("res://screenshots/final_08_terrain.png")

	# ---------- Hill climb ----------
	print("-- hill climb --")
	var climb_start_x := 52.0
	var climb_z := -18.0
	tank.reset_state(Vector3(climb_start_x, float(ground.sample_height(climb_start_x, climb_z)) + 0.05, climb_z), -PI * 0.5)
	rig.reset_view()
	await _wait_physics(6)
	var climb_start_y: float = tank.global_position.y
	_hold("move_forward")
	await _wait_physics(230)   # slower start; sample at the same section of the hill
	var climb_pos: Vector3 = tank.global_position
	var climb_tilt: Vector2 = tank.get_visual_tilt_deg()
	var cam_y: float = (rig.get_node("SpringArm3D/Camera3D") as Camera3D).global_position.y
	var climb_speed: float = tank.get_signed_speed()
	_unhold("move_forward")
	print("  after 3.0s driving toward hill (78,-18): pos=%s (start y=%.2f), terrain h=%.2f, visual tilt=%s deg, cam.y=%.2f" % [climb_pos, climb_start_y, float(ground.sample_height(climb_pos.x, climb_pos.z)), climb_tilt, cam_y])
	_check(climb_pos.x > 64.0, "tank drives up the hill slope (distance covered)", "x 52 -> %.1f" % climb_pos.x)
	_check(climb_pos.y > 2.0 and climb_pos.y > climb_start_y + 1.5, "tank climbs upward with the terrain", "y %.2f -> %.2f m" % [climb_start_y, climb_pos.y])
	var climb_slope_len: float = (ground.get_slope(climb_pos.x, climb_pos.z) as Vector2).length()
	var climb_lift: float = climb_pos.y - float(ground.sample_height(climb_pos.x, climb_pos.z))
	_check(climb_lift > -0.15 and climb_lift < 0.35 + climb_slope_len * 2.3, "tank stays on terrain surface while climbing (box support lift within slope allowance)", "lift=%.2f m, slope=%.2f" % [climb_lift, climb_slope_len])
	_check(absf(climb_tilt.x) > 0.8, "hull visually pitches to match the slope", "pitch=%.2f deg" % climb_tilt.x)
	_check(cam_y > climb_pos.y + 2.0, "camera follows tank up the hill", "cam.y=%.2f tank.y=%.2f" % [cam_y, climb_pos.y])
	_check(climb_speed < float(tank.max_forward_speed) * 0.93 and climb_speed > 1.0, "driving uphill reduces top speed", "uphill speed=%.2f m/s vs flat max %.2f m/s (slope %.2f)" % [climb_speed, float(tank.max_forward_speed), (ground.get_slope(climb_pos.x, climb_pos.z) as Vector2).length()])
	await _wait_physics(80)   # let tank stop on slope
	await _save_shot("res://screenshots/final_09_hilltop.png")

	# ---------- Downhill speed boost ----------
	print("-- downhill speed boost --")
	var crest_pos: Vector3 = tank.global_position
	tank.reset_state(Vector3(crest_pos.x, float(ground.sample_height(crest_pos.x, crest_pos.z)) + 0.8, crest_pos.z), PI * 0.5)
	rig.reset_view()
	await _wait_physics(10)
	_hold("move_forward")
	var downhill_max_speed := 0.0
	for i in 265:
		for action in _held_actions:
			Input.action_press(action)
		await physics_frame
		downhill_max_speed = maxf(downhill_max_speed, tank.get_signed_speed())
	_unhold("move_forward")
	var downhill_end: Vector3 = tank.global_position
	await _wait_physics(50)
	print("  downhill drive: x %.1f -> %.1f, max speed=%.2f m/s (flat max %.2f m/s)" % [crest_pos.x, downhill_end.x, downhill_max_speed, float(tank.max_forward_speed)])
	_check(downhill_max_speed > float(tank.max_forward_speed) + 0.2, "driving downhill boosts speed above flat top speed", "%.2f > %.2f m/s" % [downhill_max_speed, float(tank.max_forward_speed)])
	_check(downhill_end.x < crest_pos.x - 6.0, "tank travels back down the hill", "x %.1f -> %.1f" % [crest_pos.x, downhill_end.x])

	# ---------- Ditch traversal ----------
	print("-- ditch traversal --")
	var ditch_mid := Vector2(71.0, 90.0)
	var along := Vector2(42.0, 36.0).normalized()
	var perp := Vector2(-along.y, along.x)
	var start_pt := ditch_mid - perp * 22.0
	var start_dir := (ditch_mid - start_pt).normalized()
	var ditch_yaw := atan2(-start_dir.x, -start_dir.y)
	tank.reset_state(Vector3(start_pt.x, float(ground.sample_height(start_pt.x, start_pt.y)) + 0.05, start_pt.y), ditch_yaw)
	rig.reset_view()
	await _wait_physics(6)
	var ditch_start_pos: Vector3 = tank.global_position
	_hold("move_forward")
	var min_y := 999.0
	var min_pt := Vector3.ZERO
	for i in 330:
		for action in _held_actions:
			Input.action_press(action)
		await physics_frame
		if tank.global_position.y < min_y:
			min_y = tank.global_position.y
			min_pt = tank.global_position
	_unhold("move_forward")
	await _wait_physics(50)
	var ditch_end_pos: Vector3 = tank.global_position
	var ditch_terrain_at_min: float = float(ground.sample_height(min_pt.x, min_pt.z))
	print("  ditch drive: start=%s -> end=%s, lowest tank y=%.2f at %s (terrain %.2f), mid terrain=%.2f" % [ditch_start_pos, ditch_end_pos, min_y, min_pt, ditch_terrain_at_min, float(ground.sample_height(ditch_mid.x, ditch_mid.y))])
	_check(min_y < -0.8, "tank descends into the ditch", "lowest y=%.2f m" % min_y)
	_check(ditch_end_pos.distance_to(ditch_start_pos) > 15.0, "tank drives through the ditch without getting stuck", "travelled %.1f m" % ditch_end_pos.distance_to(ditch_start_pos))
	var end_surface: float = float(ground.sample_height(ditch_end_pos.x, ditch_end_pos.z))
	var end_slope_len: float = (ground.get_slope(ditch_end_pos.x, ditch_end_pos.z) as Vector2).length()
	_check(bool(tank.is_on_floor()) and ditch_end_pos.y > end_surface - 0.2 and ditch_end_pos.y < end_surface + 0.35 + end_slope_len * 2.3, "tank remains grounded on the ditch bank after crossing", "lift=%.2f m, slope=%.2f, floor=%s" % [ditch_end_pos.y - end_surface, end_slope_len, bool(tank.is_on_floor())])

	# ---------- Crushable tree ----------
	print("-- crushable tree --")
	var target_tree: Node = null
	var best_d := 1e9
	for tr in get_nodes_in_group("trees"):
		var d: float = Vector2(tr.global_position.x - 56.0, tr.global_position.z - 26.0).length()
		if d < best_d:
			best_d = d
			target_tree = tr
	_check(target_tree != null and best_d < 12.0, "found a tree near the city grass apron for the crush test", "dist=%.1f m" % best_d)
	var tree_pos: Vector3 = target_tree.global_position
	var tree_count_before: int = get_nodes_in_group("trees").size()
	var approach := tree_pos + Vector3(-7.0, 0.0, 0.0)
	tank.reset_state(Vector3(approach.x, float(ground.sample_height(approach.x, approach.z)) + 0.05, approach.z), -PI * 0.5)
	rig.reset_view()
	await _wait_physics(8)
	_hold("move_forward")
	await _wait_physics(165)   # drive past the tree at 7 m
	_unhold("move_forward")
	await _wait_physics(10)
	await _save_shot("res://screenshots/final_10_tree_crushed.png")
	var tree_visual := target_tree.get_node("Visual") as Node3D
	print("  tree at %s: alive=%s, in_group=%s, stump_visible=%s, visual_quat_angle=%.1f deg; tank.x=%.2f (start %.2f)" % [tree_pos, bool(target_tree.is_alive()), bool(target_tree.is_in_group("trees")), bool(target_tree.is_stump_visible()), rad_to_deg(target_tree.get_visual_basis().get_rotation_quaternion().get_angle()), tank.global_position.x, approach.x])
	_check(not bool(target_tree.is_alive()) and not bool(target_tree.is_in_group("trees")), "tree is crushed and removed from group 'trees'")
	_check(bool(target_tree.is_stump_visible()), "stump remains visible after trunk falls")
	_check(target_tree.get_visual_basis().y.normalized().y < 0.7, "tree visually tips over (trunk axis no longer vertical)", "basis.y(unit).y=%.2f" % target_tree.get_visual_basis().y.normalized().y)
	_check(tank.global_position.x > approach.x + 5.5, "tank drives through the tree without being blocked", "x %.2f -> %.2f" % [approach.x, tank.global_position.x])
	_check(get_nodes_in_group("trees").size() == tree_count_before - 1, "crushed tree leaves the active group", "%d -> %d" % [tree_count_before, get_nodes_in_group("trees").size()])
	await _wait_physics(170)
	_check(not tree_visual.visible and tree_visual.scale.x < 0.05, "fallen tree finishes collapsing and hides", "visible=%s scale=%.3f" % [tree_visual.visible, tree_visual.scale.x])

	# reset via R -> tree restored
	print("-- reset restores crushed tree --")
	main.reset_range()
	var group_sync: int = get_nodes_in_group("trees").size()
	print("  right after reset_range (sync): in group=%d, tank=%s, target_alive=%s" % [group_sync, tank.global_position, bool(target_tree.is_alive())])
	await _wait_physics(8)
	var restored_upright: float = target_tree.get_visual_basis().y.normalized().y
	var all_tree_nodes: Array = main.get_node("Trees").get_children()
	var in_group_count: int = get_nodes_in_group("trees").size()
	var missing_group: Array = []
	for n in all_tree_nodes:
		if not n.is_in_group("trees"):
			missing_group.append("%s@%s alive=%s" % [n.name, n.global_position, bool(n.is_alive())])
	print("  after reset: Trees container=%d, in group=%d, Main._trees=%d, initial=%d, target upright_y=%.3f, missing_group=%s" % [all_tree_nodes.size(), in_group_count, (main.get("_trees") as Array).size(), initial_tree_count, restored_upright, str(missing_group)])
	_check(bool(target_tree.is_alive()) and bool(target_tree.is_in_group("trees")) and tree_visual.visible and restored_upright > 0.98 and not bool(target_tree.is_stump_visible()), "reset_range restores crushed tree (upright, visible, back in group)", "upright_y=%.3f" % restored_upright)
	_check(in_group_count == initial_tree_count, "all trees restored to group 'trees' after reset", "%d / %d (before crush count %d)" % [in_group_count, initial_tree_count, tree_count_before])

	# ---------- Map boundary wall ----------
	print("-- map boundary --")
	var edge_x := 288.0
	tank.reset_state(Vector3(edge_x, float(ground.sample_height(edge_x, 0.0)) + 0.05, 0.0), -PI * 0.5)
	rig.reset_view()
	await _wait_physics(6)
	_hold("move_forward")
	await _wait_physics(190)
	_unhold("move_forward")
	await _wait_physics(20)
	var edge_pos: Vector3 = tank.global_position
	print("  driving toward +X map edge for 3.2s: tank stopped at %s (tank front ~%.1f, map edge 300)" % [edge_pos, edge_pos.x + 2.15])
	_check(edge_pos.x < 299.6 and edge_pos.x > 288.0, "invisible boundary wall prevents leaving the enlarged map", "x=%.2f" % edge_pos.x)
	_check(edge_pos.y > -5.0 and tank.is_on_floor(), "tank stays on terrain at map edge", "y=%.2f" % edge_pos.y)

	print("=== RESULT: %d/%d checks passed, %d failed ===" % [_checks - _failures, _checks, _failures])
	quit(0 if _failures == 0 else 1)
