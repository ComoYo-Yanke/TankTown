extends SceneTree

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
	await frames(15)
	var town = current_scene.get_node("District")
	var ground = current_scene.get_node("Ground")
	var player = current_scene.get_node("Tank")
	var atlas = current_scene.get_node("UI/Root/Atlas")
	print("buildings=",town.building_count," forest=",town.tree_count)
	check(town.building_count>=65 and town.tree_count>250,"district generation")
	check(not player.engine_player.playing and not player.track_player.playing,"silent spawn")
	Input.action_press("move_forward")
	await frames(52)
	check(player.engine_player.playing and player.track_player.playing,"motion audio")
	Input.action_release("move_forward")
	await frames(240)
	check(not player.engine_player.playing and not player.track_player.playing,"silent after coast")
	current_scene.reset_range()
	await frames(3)
	check(not player.engine_player.playing and not player.track_player.playing,"silent reset")
	# 同时按着油门和转向，急刹应当优先，并且松开即可再起步。
	player.reset_state(Vector3(0,0,165),0)
	Input.action_press("move_forward")
	await frames(250)
	var before: float = player.current_speed
	var start: Vector3 = player.position
	Input.action_press("turn_left")
	Input.action_press("hard_brake")
	await frames(26)
	var distance := start.distance_to(player.position)
	print("brake from ",before," m/s distance ",distance," m")
	check(before>7 and distance<2.0 and is_zero_approx(player.current_speed) and is_zero_approx(player.turn_speed_current),"hard stop overrides throttle")
	Input.action_release("turn_left")
	Input.action_release("hard_brake")
	await frames(35)
	check(player.current_speed>0.5,"restarts on release")
	Input.action_release("move_forward")
	Input.action_press("move_back")
	await frames(110)
	check(player.current_speed < -1.0,"reverse")
	Input.action_press("hard_brake")
	await frames(15)
	check(is_zero_approx(player.current_speed),"reverse brake")
	Input.action_release("move_back")
	Input.action_release("hard_brake")
	for point in [Vector3(78,11,-4),Vector3(68,3,86),Vector3(64,9,-18)]:
		player.reset_state(point,0)
		await frames(110)
		var gear: Transform3D = player._running_gear.global_transform * player._gear_rest.affine_inverse()
		var gap := 0.0
		for side in [-1.2,1.2]:
			for i in range(-2,3):
				var contact := gear*Vector3(side,0,i*0.84)
				gap += absf(contact.y-ground.sample_height(contact.x,contact.z))*0.1
		print("contact ",point," mean absolute error ",gap)
		check(player.is_on_floor() and gap<0.10,"track contact")
	current_scene.reset_range()
	await frames(4)
	var space = player.get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(3.8,2.4,3.8)
	q.shape = shape
	q.exclude = [player.get_rid()]
	var blocked := 0
	var route := [Vector2(-160,-190),Vector2(160,-190),Vector2(160,184),Vector2(-160,184),Vector2(-160,-190)]
	for i in 4:
		var a: Vector2 = route[i]
		var b: Vector2 = route[i+1]
		for j in int(a.distance_to(b)):
			var p := a+a.direction_to(b)*j
			q.transform.origin = Vector3(p.x,1.45,p.y)
			if absf(ground.sample_height(p.x,p.y))>0.01 or not space.intersect_shape(q,1).is_empty():
				blocked += 1
				if blocked < 4: print("blocked ",p)
	check(blocked==0,"outer road and both bridges")
	for p in atlas.PLACES.values():
		player.position = Vector3(p.x,0,p.y)
		await process_frame
		await process_frame
	check(atlas.visited.size()==5,"five discoveries")
	current_scene.reset_range()
	check(atlas.visited.is_empty(),"discovery reset")
	var trunk = town.trunks.get_child(0)
	player.position = trunk.position - Vector3.UP*1.5
	await frames(12)
	check(town.fallen.has(0),"forest contact")
	current_scene.reset_range()
	await frames(3)
	check(town.fallen.is_empty(),"forest restored")
	print("RESULT failures=", failures)
	quit(failures)


