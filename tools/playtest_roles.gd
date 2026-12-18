extends SceneTree
var failed := 0

func _initialize():
	call_deferred("run")

func frames(n):
	for i in n: await process_frame

func check(ok: bool,title: String):
	print("PASS " if ok else "FAIL ",title)
	if not ok: failed+=1

func run():
	change_scene_to_file("res://scenes/Game.tscn")
	await scene_changed
	await frames(10)
	var s = current_scene.get_node("Session")
	var d = s.duel
	var t = s.player
	s.prepare(false)
	s.fleet.apply(t,0)
	s.start()
	await frames(8)
	for key in ["turn_left","turn_right"]:
		t.reset_state(Vector3(0,0,36),0)
		Input.action_press("move_back")
		Input.action_press(key)
		await frames(48)
		var sign_x := -1 if key=="turn_left" else 1
		check(t.position.z>36 and t.position.x*sign_x>0.05,"reverse "+key)
		Input.action_release("move_back")
		Input.action_release(key)
	t.reset_state(Vector3(0,0,14),0)
	var p = s.practice
	var cam := Camera3D.new()
	current_scene.add_child(cam)
	cam.position = Vector3(0,1.6,12)
	cam.look_at(p.position+Vector3.UP*1.57)
	cam.make_current()
	var r = s.ui.get_node("Root/Reticle")
	r.set_process(false)
	r._scope_blend=1.0
	for i in [1,0,2]:
		s.fleet.apply(t,i)
		check(t.turret_traverse_speed_deg==s.fleet.TRAVERSE[i] and t.turn_speed_deg==s.fleet.TURN[i],"turn rates "+str(i))
		await frames(3)
		r._physics_process(0.016)
		check(r.indicator==(d.Contact.BLOCK if i==1 else d.Contact.HIT),"scope indicator "+str(i)+" actual "+str(r.indicator))
	var fake = {"collider":p,"position":p.to_global(Vector3(1.2,0.4,2.15)),"normal":p.global_basis.z}
	check(d.preview_contact(fake)==d.Contact.TRACK and p.track_time==Vector2.ZERO,"read only preview")
	r._scope_blend=0
	r._physics_process(0.016)
	check(r.indicator==-1,"neutral outside scope")
	r.set_process(true)
	cam.queue_free()
	s.home()
	s.prepare(true)
	s.start()
	await frames(188)
	d.playing=false
	var heavy = d.units[d.TEAM+2]
	for y in [0.95,1.56]:
		var pt = heavy.to_global(Vector3(0,y,-2.15))
		var n = -heavy.global_basis.z
		check(d.classify_unit(heavy,2,pt,n,-n,0)==d.Contact.BLOCK,"heavy protection "+str(y))
		check(d.classify_unit(heavy,2,pt,n,-n,2)==d.Contact.HIT,"matching power "+str(y))
		check(d.classify_unit(heavy,1,pt,n,-n,1)==d.Contact.HIT,"light armor "+str(y))
	d._damage(d.TEAM+1,0)
	check(d.hp[d.TEAM+1]==3,"heavy damage")
	d._damage(0,d.TEAM+1)
	check(d.hp[0]==4,"light damage")
	s.home()
	await frames(3)
	current_scene.queue_free()
	await frames(4)
	OS.delay_msec(150)
	quit(failed)
