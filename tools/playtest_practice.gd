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
	await frames(12)
	var s = current_scene.get_node("Session")
	var d = s.duel
	s.prepare(false)
	s.fleet.apply(s.player,0)
	s.start()
	await frames(12)
	var p = s.practice
	var count = current_scene.get_remaining_targets()
	check(p!=null and not p.is_in_group("targets") and not p.is_in_group("tank"),"practice isolated")
	var shot = preload("res://scenes/Projectile.tscn")
	for i in 7:
		var ball = shot.instantiate()
		current_scene.add_child(ball)
		ball.global_position = p.to_global(Vector3(0,1,3.0))
		ball.launch(-p.global_basis.z)
		await frames(3)
	check(p.message=="击穿" and p.visible and current_scene.get_remaining_targets()==count,"unlimited live hits")
	for side in [-1,1]:
		for end in [-1,1]:
			p.reset_practice()
			p.practice_contact(p.to_global(Vector3(side*1.2,0.4,end*2.15)),Vector3.UP,Vector3.DOWN)
			check(p.track_time[0 if side<0 else 1]==10.0 and p.track_gaps[0 if side<0 else 1]==end,"corner "+str(side)+" "+str(end))
	current_scene.reset_range()
	check(p.track_time==Vector2.ZERO and p.track_gaps==Vector2.ZERO,"range reset")
	s.home()
	s.prepare(true)
	s.start()
	await frames(190)
	check(not is_instance_valid(p) and not current_scene.has_node("PracticeTank"),"removed in duel")
	d.playing=false
	var tank = d.units[0]
	Input.action_press("move_forward")
	await frames(35)
	check(tank.get_speed()>0,"moving")
	d._resolve_contact(0,d.TEAM,tank.to_global(Vector3(-1.2,0.4,2.15)),Vector3.UP,Vector3.DOWN)
	var old = tank.transform
	check(tank.get_speed()==0 and d.hp[0]==5,"instant stop")
	Input.action_press("turn_left")
	await frames(120)
	check(old.is_equal_approx(tank.transform) and absf(tank.track_time.x-8)<0.05,"locked drive")
	var time = tank.track_time
	paused=true
	await frames(15)
	check(time==tank.track_time,"pause freezes repairs")
	paused=false
	tank.disable_track(0,1)
	check(tank.track_time==time,"no refresh")
	tank.disable_track(1,-1)
	d.units[1].disable_track(1,1)
	await frames(485)
	check(tank.track_time.x==0 and tank.track_time.y>0 and old.is_equal_approx(tank.transform),"independent repairs")
	await frames(125)
	check(tank.track_time==Vector2.ZERO and tank.get_speed()>0 and d.units[1].track_time==Vector2.ZERO,"player and bot restored")
	Input.action_release("turn_left")
	Input.action_release("move_forward")
	s.home()
	await frames(5)
	current_scene.queue_free()
	await frames(4)
	OS.delay_msec(150)
	quit(failed)
