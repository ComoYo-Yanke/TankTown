extends SceneTree
## Isolated match sounds. The two sides are checked relative to the active view.
var failures := 0
var duel
var session

func _initialize():
	call_deferred("run")

func frames(n):
	for i in n: await process_frame

func check(ok: bool,label: String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures+=1

func sample(side: float,owner:=-1,reach:=6.0):
	if owner<0: owner = duel.TEAM
	var focus: Vector3 = duel.units[duel.watching].global_position+Vector3.UP*1.35
	var right: Vector3 = root.get_camera_3d().global_basis.x
	var forward: Vector3 = Vector3.UP.cross(right)
	var start := focus+right*side+forward*6.0
	var marker := MeshInstance3D.new()
	duel.objects.add_child(marker)
	marker.position = start
	marker.set_meta("owner_id",owner)
	marker.set_meta("start",duel.elapsed)
	marker.set_meta("previous",start)
	marker.set_meta("step",-forward*(reach+6.0))
	duel.balls.append(marker)
	duel._move_balls(1.0)
	duel.balls.erase(marker)
	marker.queue_free()
	return marker

func run():
	change_scene_to_file("res://scenes/Game.tscn")
	await scene_changed
	await frames(8)
	session = current_scene.get_node("Session")
	duel = current_scene.get_node("Duel")
	session.prepare(true)
	session.start()
	await frames(188)
	duel.playing = false
	sample(3.0,0)
	sample(12.0)
	sample(3.0,duel.TEAM,-1.0)
	check(get_nodes_in_group("flyby").is_empty(),"own, far and still approaching are quiet")
	sample(0.0)
	# 重甲能挡住直击，受击反馈仍须触发，且不能播放擦过声。
	check(duel.hit_time>0 and get_nodes_in_group("flyby").is_empty(),"direct hit excluded")
	var marker = sample(-3.5)
	var left = get_first_node_in_group("flyby")
	check(left!=null and left.playing and left.bus=="impacts","near pass starts spatial sound")
	if left:
		var cam = root.get_camera_3d()
		check(cam.to_local(left.global_position).x<0,"left pass")
		duel._flyby(marker,duel.TEAM,marker.position,marker.position+marker.get_meta("step"))
		check(get_nodes_in_group("flyby").size()==1,"no duplicate")
		sample(6.5,1)
		var right = get_nodes_in_group("flyby").back()
		check(cam.to_local(right.global_position).x>0 and right.volume_db<left.volume_db,"right pass and falloff")
		session.rig.set_scope(true)
		await frames(20)
		sample(3.5)
		check(root.get_camera_3d().to_local(get_nodes_in_group("flyby").back().global_position).x>0,"scope direction")
	session.home()
	await frames(4)
	check(get_nodes_in_group("flyby").is_empty(),"return clears sound")
	session.music.stop()
	current_scene.queue_free()
	await frames(3)
	OS.delay_msec(120)
	quit(1 if failures else 0)
