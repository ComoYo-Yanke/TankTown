extends SceneTree
## godot --headless --fixed-fps 60 --script res://tools/playtest_tracks.gd
var failed := false
var tank: CharacterBody3D
var skeleton: Skeleton3D
var links := PackedInt32Array()


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	failed = failed or not ok


func _link_positions() -> Vector2:
	# 第 12 号链节位于下方直线段，取车体局部 Z，循环接缝处按节距折返。
	var transform := tank.global_transform.affine_inverse() * skeleton.global_transform
	return Vector2((transform * skeleton.get_bone_global_pose(links[0])).origin.z,
		(transform * skeleton.get_bone_global_pose(links[1])).origin.z)


func _run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	tank = current_scene.get_node("Tank")
	skeleton = tank.get_node("Model/Hull/TankArmature/Skeleton3D")
	for side in ["L", "R"]:
		links.append(skeleton.find_bone("TankTrack12." + side))
	await physics_frame
	var origin := tank.global_position
	var previous := _link_positions()
	var travelled := Vector2.ZERO
	var peak := Vector2.ZERO
	var cruise := Vector2.ZERO
	var full_speed_frame := 0
	for frame in range(1, 332):
		Input.action_press("move_forward")
		await physics_frame
		var now := _link_positions()
		travelled += (now - previous + Vector2.ONE * 0.21).posmod(0.42) - Vector2.ONE * 0.21
		previous = now
		var tilt: Vector2 = tank.get_visual_tilt_deg().abs()
		peak = peak.max(tilt)
		if frame > 270:
			cruise = cruise.max(tilt)
		if full_speed_frame == 0 and tank.get_signed_speed() >= tank.max_forward_speed - 0.001:
			full_speed_frame = frame
	Input.action_release("move_forward")
	var distance := origin.z - tank.global_position.z
	_check(full_speed_frame >= 210 and full_speed_frame <= 250, "0 to 30 km/h in %.2f seconds" % (full_speed_frame / 60.0))
	_check(travelled.distance_to(Vector2.ONE * distance) < 0.01, "link travel %s vs chassis %.3f m" % [travelled, distance])
	_check(peak.x < 1.2 and cruise.x < 0.15 and cruise.y < 0.2, "peak tilt %s, cruise %s degrees" % [peak, cruise])
	current_scene.reset_range()
	for frame in 55:
		Input.action_press("move_back")
		await physics_frame
	Input.action_release("move_back")
	var v: Vector2 = tank.get_track_anim_state().velocity
	_check(v.x < -1.0 and absf(v.x - v.y) < 0.01, "reverse %s" % v)
	current_scene.reset_range()
	for frame in 42:
		Input.action_press("turn_left")
		await physics_frame
	v = tank.get_track_anim_state().velocity
	_check(v.x < -0.7 and v.y > 0.7, "pivot turn %s" % v)
	for frame in 80:
		Input.action_press("turn_left")
		Input.action_press("move_forward")
		await physics_frame
	Input.action_release("turn_left")
	Input.action_release("move_forward")
	v = tank.get_track_anim_state().velocity
	_check(v.x > 0 and v.y > v.x + 1.4, "moving left turn %s" % v)
	tank.reset_state(Vector3(0, 0, -15), 0)
	for frame in 180:
		Input.action_press("move_forward")
		await physics_frame
	Input.action_release("move_forward")
	v = tank.get_track_anim_state().velocity
	_check(v.length() < 0.01 and tank.get_speed() < 0.01, "blocked by wall %s" % v)
	_check(tank.get_node("TrackSound").volume_db < -40.0, "blocked tracks fade to silence")
	_check(tank.engine_player.playing and tank.engine_player.volume_db > -18 and not tank.track_player.playing, "loaded engine only at wall")
	for frame in 40: await physics_frame
	_check(not tank.engine_player.playing and not tank.track_player.playing, "release at wall silences both")
	current_scene.reset_range()
	_check(tank.get_track_anim_state().phase.is_zero_approx(), "reset restores link phase")
	current_scene.queue_free()
	await process_frame
	quit(1 if failed else 0)

