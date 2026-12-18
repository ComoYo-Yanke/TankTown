extends SceneTree
## 运行 godot --headless --fixed-fps 60 --script res://tools/playtest_rotation.gd
var failed := false


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	failed = failed or not ok


func _run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	var tank = current_scene.get_node("Tank")
	var rig = current_scene.get_node("CameraRig")
	rig.mouse_input_enabled = false
	var pivot: Node3D = tank.get_node("Model/TurretPivot")
	var base: Node3D = tank.get_node("Model/Turntable")
	var camera: Camera3D = rig.camera
	rig.apply_mouse_look(Vector2(-178.0/rig.yaw_sensitivity_deg,0))
	for i in 65: await physics_frame
	rig.set_scope(true)
	for i in 20: await physics_frame
	tank.set_turret_angle_deg(178.0)
	rig.apply_mouse_look(Vector2(-160, 0))
	var last := pivot.rotation.y
	var total := 0.0
	var max_step := 0.0
	for i in 24:
		await physics_frame
		var step := rad_to_deg(angle_difference(last, pivot.rotation.y))
		total += step
		max_step = maxf(max_step, absf(step))
		last = pivot.rotation.y
	_check(total > 9.0 and total < 12.0 and max_step < 0.7, "short continuous turn through 180 degrees")
	rig.set_scope(false)
	tank.set_turret_angle_deg(0.0)
	rig.apply_mouse_look(Vector2(540, 0))
	for i in 12:
		await physics_frame
	var locked := pivot.rotation.y
	Input.action_press("freeze_aim")
	for i in 18:
		await physics_frame
	_check(absf(angle_difference(locked, pivot.rotation.y)) < 0.0001, "Shift stops an unfinished turn")
	Input.action_release("freeze_aim")
	for i in 12:
		await physics_frame
	_check(absf(angle_difference(locked, pivot.rotation.y)) > 0.03, "release resumes tracking")
	rig.set_scope(true)
	for i in 20: await physics_frame
	var centred := true
	for angle in range(-180, 180, 5):
		tank.set_turret_angle_deg(angle)
		await physics_frame
		var offset := pivot.global_position - base.global_position
		centred = centred and Vector2(offset.x, offset.z).length() < 0.0001
		centred = centred and root.get_camera_3d().global_position.is_equal_approx(tank.get_muzzle_position())
	_check(centred, "turntable and scope origins stay aligned over 72 angles")
	current_scene.reset_range()
	await physics_frame
	_check(camera.current and is_zero_approx(pivot.rotation.y), "reset restores third person and neutral yaw")
	var smoke: GPUParticles3D = tank.muzzle.get_node("MuzzleSmoke")
	var before: int = tank.get_fire_vfx_state()["smoke_bursts"]
	Input.action_press("fire")
	for i in 3:
		await physics_frame
	Input.action_release("fire")
	_check(tank.get_fire_vfx_state()["smoke_bursts"] == before + 1 and (camera.cull_mask & smoke.layers) != 0, "third person still emits smoke")
	rig.set_scope(true)
	_check((root.get_camera_3d().cull_mask & smoke.layers) == 0, "scope hides lingering muzzle particles")
	current_scene.reset_range()
	rig.set_scope(true)
	before = tank.get_fire_vfx_state()["smoke_bursts"]
	Input.action_press("fire")
	for i in 3:
		await physics_frame
	Input.action_release("fire")
	_check(tank.is_reloading() and tank.get_fire_vfx_state()["smoke_bursts"] == before, "scoped shot produces no muzzle smoke")
	for i in 40: await physics_frame
	current_scene.queue_free()
	await process_frame
	quit(1 if failed else 0)


