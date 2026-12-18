extends SceneTree
## 使用独立测试存档运行。自动驾驶整条赛道并验证悬挂、制动和缩放。
var failures := 0

func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, title: String) -> void:
	print("PASS " if ok else "FAIL ",title)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func _run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	await frames(5)
	var t = current_scene.get_node("Tank")
	var rig = current_scene.get_node("CameraRig")
	var trial = current_scene.get_node("Trial")
	trial.record_path = "user://pine_run_test.cfg"
	trial.best = 0.0
	var ground = current_scene.get_node("Ground")
	check(is_equal_approx(rig.spring_arm.spring_length,7.5),"initial distance")
	rig.apply_zoom(20)
	await frames(50)
	check(absf(rig.spring_arm.spring_length-4.5)<0.01,"near limit")
	rig.apply_zoom(-20)
	await frames(50)
	check(absf(rig.spring_arm.spring_length-16)<0.01,"far limit")
	rig.set_scope(true)
	rig.apply_zoom(3)
	await frames(50)
	check(absf(rig._scope_camera.fov-18.5)<0.02,"independent zoom")
	rig.set_scope(false)
	await frames(50)
	check(absf(rig.spring_arm.spring_length-16)<0.01 and is_equal_approx(rig.camera.fov,60),"restore follow distance")
	t.reset_state(Vector3(68,3,86),0)
	await frames(130)
	var frame: Transform3D = t._running_gear.global_transform*t._gear_rest.affine_inverse()
	var before := 0.0
	var after := 0.0
	var asymmetry := 0.0
	for i in 12:
		var p := frame*Vector3(-1.2 if i<6 else 1.19,0,t.ride.AXLES[i%6])
		var q: Vector3 = p+frame.basis.y*t.ride.travel[i]
		before += absf(p.y-ground.sample_height(p.x,p.z))/12.0
		after += absf(q.y-ground.sample_height(q.x,q.z))/12.0
		asymmetry = maxf(asymmetry,absf(t.ride.travel[i]-t.ride.travel[(i+6)%12]))
	print("mean gap ",before," -> ",after)
	check(after<before*0.5 and asymmetry>0.05,"independent contact")
	current_scene.reset_range()
	check(t.ride.travel.count(0.0)==12 and t.ride.spin.is_zero_approx(),"reset wheel travel")
	var event := InputEventKey.new()
	event.keycode = KEY_T
	event.pressed = true
	root.push_input(event)
	await frames(35)
	check(trial.active and trial.elapsed==0,"T start waits for motion")
	if not trial.active:
		quit(1)
		return
	var last := -1
	var peak := 0.0
	for tick in 6500:
		if trial.index==trial.GATES.size():
			break
		if last!=trial.index:
			last=trial.index
			print("gate ",last+1," from ",t.position)
		var pos := Vector2(t.position.x,t.position.z)
		var dest: Vector2 = trial.GATES[last]
		var angle := wrapf(Vector2.UP.angle_to(dest-pos)+t.rotation.y,-PI,PI)
		for key in ["move_forward","turn_left","turn_right","hard_brake"]:
			Input.action_release(key)
		if absf(angle)>0.35 and t.current_speed>3.5:
			Input.action_press("hard_brake")
		elif absf(angle)<0.9:
			Input.action_press("move_forward")
		if absf(angle)>0.05:
			Input.action_press("turn_left" if angle<0 else "turn_right")
		await physics_frame
		for v in t.ride.travel:
			peak = maxf(peak,absf(v))
	print("final ",t.position," time ",trial.elapsed," peak ",peak)
	check(trial.index==trial.GATES.size() and not trial.running,"finish all gates")
	check(peak>0.03 and peak<0.191,"limited suspension excursion")
	current_scene.reset_range()
	check(not trial.active and not trial.visible,"R leaves course")
	for key in ["move_forward","turn_left","turn_right","hard_brake"]:
		Input.action_release(key)
	await frames(30)
	quit(failures)


