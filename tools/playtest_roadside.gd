extends SceneTree
var failures := 0
var cam := Camera3D.new()

func _initialize():
	call_deferred("run")

func frames(n):
	for i in n: await process_frame

func check(ok: bool,label: String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1

func snap(id,p,offset):
	if DisplayServer.get_name()=="headless": return
	cam.position = p+offset
	cam.look_at(p)
	cam.make_current()
	await frames(5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/"+id+".png")

func pose_of(part):
	return part[4] if DisplayServer.get_name()=="headless" else part[0].get_instance_transform(part[1])

func run():
	change_scene_to_file("res://scenes/Game.tscn")
	await scene_changed
	await frames(10)
	var session = current_scene.get_node("Session")
	session.prepare(false)
	session.start()
	session.ui.hide()
	current_scene.add_child(cam)
	var ground = current_scene.get_node("Ground")
	var field = ground.craters
	var tank = session.player
	var road = current_scene.get_node("District").roadside
	check(road.props.size()==58,"58 roadside props")
	for kind in ["lamp","line","car"]:
		var idx = road.props.find_custom(func(o): return o.kind==kind and o.p.x>0 and o.p.x<60 and o.p.z>0)
		var item = road.props[idx]
		var p = item.p
		var part = item.parts[0]
		check(item.parts.size()=={"lamp":5,"line":2,"car":1}[kind],kind+" mesh count")
		tank.reset_state(p+Vector3(0,0.08,5.6),0)
		for j in 160:
			Input.action_press("move_forward")
			await physics_frame
		Input.action_release("move_forward")
		await frames(60)
		print(kind," player ",tank.position," prop ",p)
		check(road.broken.has(idx),kind+" drive contact")
		tank.reset_state(Vector3(0,0,150),0)
		await frames(10)
		var now = pose_of(part)
		check(now.basis.y.y<part[2].basis.y.y*0.35,kind+" flattened")
		if kind=="line":
			var cable = item.wires[0][0]
			check(not pose_of(cable).is_equal_approx(cable[2]),"cable follows support")
		await snap("fallen_"+kind,p-Vector3(0,0,3 if kind!="car" else 0),Vector3(8,4,6))
		current_scene.reset_range()
		session.ui.hide()
		await frames(4)
		check(road.broken.is_empty() and pose_of(part).is_equal_approx(part[2]),kind+" restored")
	var pos = Vector3(0,0,132)
	var effect = load("res://scenes/Projectile.tscn").instantiate()
	current_scene.add_child(effect)
	effect.position = pos+Vector3.UP*3.0
	effect.launch(Vector3.DOWN)
	await frames(12)
	check(field.marks.size()==1,"ground hit produces one crater")
	field.stamp(Vector3(0,3,130))
	check(field.marks.size()==1,"no floating mark")
	await frames(145)
	await snap("crater",pos,Vector3(2.4,2.1,2.8))
	var dirt = Vector3(18,ground.surface_y(18,136),136)
	field.stamp(dirt)
	await snap("dirt_crater",dirt,Vector3(2.4,2.1,2.8))
	for j in 75: field.stamp(pos)
	check(field.marks.size()<=64,"bounded crater count")
	current_scene.reset_range()
	await frames(3)
	check(field.marks.is_empty(),"reset clears craters")
	session.prepare(true)
	session.start()
	await frames(184)
	var duel = current_scene.get_node("Duel")
	duel.playing = false
	var sample := MeshInstance3D.new()
	duel.objects.add_child(sample)
	sample.position = Vector3(0,0,192)+Vector3.UP
	sample.set_meta("owner_id",0)
	sample.set_meta("previous",sample.position)
	sample.set_meta("start",duel.elapsed)
	sample.set_meta("step",Vector3.DOWN*3)
	duel.balls.append(sample)
	duel._move_balls(1.0)
	check(field.marks.size()==1,"arena ground effect")
	session.home()
	session.music.stop()
	await frames(4)
	current_scene.queue_free()
	await frames(4)
	OS.delay_msec(150)
	quit(1 if failures else 0)
