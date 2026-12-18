extends SceneTree
## 打开任务，通过真实输入完成清障并检查物理通行状态。
var failed := false

func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, title: String) -> void:
	print("PASS " if ok else "FAIL ",title)
	failed = failed or not ok


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event)


func snap(id: String) -> void:
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/work_"+id+".png")


func _run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	await frames(8)
	var job = current_scene.get_node("Roadwork")
	var t = current_scene.get_node("Tank")
	var trial = current_scene.get_node("Trial")
	key(KEY_J)
	await frames(3)
	check(job.active and job.sites.size()==3,"new contract")
	if not job.active:
		quit(1)
		return
	var original: Array = job.sites.duplicate()
	key(KEY_M)
	await frames(3)
	await snap("map")
	key(KEY_M)
	Input.action_press("clear_road")
	await frames(10)
	check(job.progress==0,"distance required")
	Input.action_release("clear_road")
	for i in [2,0,1]:
		var site: Node3D = job.obstacles[i].get_parent()
		t.reset_state(site.position+site.basis.z*7.8,site.rotation.y)
		current_scene.get_node("CameraRig").snap_to_target()
		await frames(16)
		check(job.nearest==i,"choose site %d" % i)
		var query := PhysicsRayQueryParameters3D.create(site.position+Vector3.UP*3,site.position+Vector3.UP*0.5,1)
		var space = t.get_world_3d().direct_space_state
		check(space.intersect_ray(query).get("collider")==job.obstacles[i],"blocked road")
		if i==2:
			Input.action_press("clear_road")
			await frames(25)
			Input.action_release("clear_road")
			await frames(3)
			check(job.progress==0 and not job.cleared[i],"release cancels action")
		Input.action_press("clear_road")
		await frames(50)
		await snap(str(job.types[i]))
		await frames(72)
		Input.action_release("clear_road")
		check(job.cleared[i] and space.intersect_ray(query).is_empty(),"passable after clearing")
	await snap("complete")
	check(job.nearest==-1 and job.cleared.count(true)==3,"finished")
	key(KEY_J)
	check(job.active and job.sites!=original and job.distance>=15,"new layout with safe spawn")
	key(KEY_J)
	check(not job.active and job.get_child_count()==0,"cancel removes obstacles")
	key(KEY_J)
	key(KEY_T)
	check(trial.active and not job.active,"trial excludes event")
	key(KEY_J)
	check(job.active and not trial.active,"event excludes trial")
	current_scene.reset_range()
	await frames(8)
	check(not job.active and job.get_child_count()==0,"reset")
	quit(int(failed))
