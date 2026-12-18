extends SceneTree

var failures := 0

func _initialize():
	call_deferred("run")

func frames(n):
	for i in n: await process_frame

func check(ok: bool, label: String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures += 1

func run():
	change_scene_to_file("res://scenes/Game.tscn")
	await scene_changed
	await frames(8)
	var s = current_scene.get_node("Session")
	s.prepare(false)
	s.start()
	var rig = s.rig
	var t = s.player
	var ring = s.ui.get_node("Root/Reticle")
	await frames(20)
	rig.apply_mouse_look(Vector2(0,-1200))
	await frames(130)
	check(rig.get_camera_pitch_rad()>deg_to_rad(84) and rig.spring_arm.rotation.x<=0.101 and abs(t.get_gun_pitch_deg()-t.gun_pitch_max_deg)<0.1,"third-person view above limit")
	var start = rig.camera.global_transform
	rig.set_scope(true)
	check(root.get_camera_3d().global_transform.is_equal_approx(start),"entry has no jump")
	await frames(25)
	check(root.get_camera_3d().global_basis.z.dot(start.basis.z)>0.99999,"scope preserves high view")
	var pixels = (rig.get_camera_pitch_rad() - deg_to_rad(27.0)) / deg_to_rad(rig.pitch_sensitivity_deg * tan(deg_to_rad(rig.scope_fov/2.0))/tan(deg_to_rad(rig.normal_fov/2.0)))
	rig.apply_mouse_look(Vector2(0,pixels))
	await frames(50)
	var cam = root.get_camera_3d()
	var center = root.get_visible_rect().get_center()
	check(t.get_aim_screen_position()==center and ring.get_global_transform_with_canvas()* (ring.size*0.5)==center,"fixed center")
	check(ring.ring_in_view and ring.ring_center.y>center.y+10 and cam.rotation.x>0,"ring below center at upper limit")
	rig.apply_mouse_look(Vector2(0,45))
	await frames(12)
	check(cam.rotation.x>0 and abs(t.get_gun_pitch_deg()-t.gun_pitch_max_deg)<0.1,"remains stopped while outside")
	rig.apply_mouse_look(Vector2(0,200))
	await frames(65)
	check(abs(rad_to_deg(cam.global_rotation.x)-t.get_gun_pitch_deg())<0.15 and t.get_gun_pitch_deg()<t.gun_pitch_max_deg-1,"resumes inside range")
	rig.apply_mouse_look(Vector2(0,700))
	await frames(130)
	check(cam.rotation.x < -0.01 and abs(t.get_gun_pitch_deg()-t.gun_pitch_min_deg)<0.1,"lower limit")
	var before_exit = cam.global_transform
	rig.set_scope(false)
	check(root.get_camera_3d().global_transform.is_equal_approx(before_exit),"exit has no jump")
	await frames(22)
	check(rig.camera.current and rig.camera.global_basis.z.dot(before_exit.basis.z)>0.99999,"exit retains angle")
	check(cam.rotation.x==0 and rig.get_camera_pitch_rad()<deg_to_rad(t.gun_pitch_min_deg),"exit preserves view")
	rig.apply_mouse_look(Vector2(600,-250))
	await frames(8)
	var mid = rig.camera.global_transform
	rig.set_scope(true)
	check(root.get_camera_3d().global_transform.is_equal_approx(mid),"entry during rotation")
	await frames(5)
	var partial = root.get_camera_3d().global_transform
	rig.set_scope(false)
	check(root.get_camera_3d().global_transform.is_equal_approx(partial),"reverse while zooming")
	await frames(25)
	check(rig.camera.current and rig._faded_parts.is_empty(),"restored model and camera")
	s.home()
	s.music.stop()
	await frames(4)
	current_scene.queue_free()
	await frames(3)
	OS.delay_msec(120)
	quit(1 if failures else 0)

