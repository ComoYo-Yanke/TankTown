extends SceneTree
var failed := false

func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, title: String) -> void:
	print("PASS " if ok else "FAIL ",title)
	failed = failed or not ok


func frames(n: int) -> void:
	for i in n:
		await physics_frame


func snap(title: String) -> void:
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://.godot/"+title+".png")


func _run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await scene_changed
	await frames(10)
	var farm = current_scene.get_node("Farm")
	var player = current_scene.get_node("Tank")
	var start: Vector3 = farm.homes[0].origin
	print("panels ",farm.panels.size()," bales ",farm.rolls.size()," first ",start)
	player.reset_state(Vector3(start.x,0,185),0)
	current_scene.get_node("CameraRig").snap_to_target()
	await frames(12)
	await snap("farm")
	Input.action_press("move_forward")
	await frames(177)
	await snap("crash")
	check(farm.broken.size()>0 and farm.debris.size()>0,"fence opens and splits")
	await frames(220)
	Input.action_release("move_forward")
	print("bale ",farm.rolls[0].position," player ",player.position)
	check(farm.rolls[0].position.distance_to(start)>1,"bale moved")
	check(player.position.z<151,"drive through field")
	current_scene.reset_range()
	await frames(10)
	check(farm.debris.is_empty() and farm.broken.is_empty(),"rebuild panels")
	print("reset ",farm.rolls[0].position)
	check(farm.rolls[0].position.distance_to(start)<0.1,"restore bales")
	quit(int(failed))

