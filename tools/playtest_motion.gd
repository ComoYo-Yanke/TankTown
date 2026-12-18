extends SceneTree

class Ramp extends Node:
	var tracks = null
	var grade := 1.0
	func get_slope(_x,_z): return Vector2(0,-grade)
	func sample_height(_x,_z): return 0.0

var errors := 0

func _initialize():
	call_deferred("run")

func check(ok: bool,label: String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: errors += 1

func frames(n):
	for i in n: await process_frame

func run():
	change_scene_to_file("res://scenes/Game.tscn")
	await scene_changed
	await frames(8)
	var s = current_scene.get_node("Session")
	s.prepare(false)
	s.start()
	var t = s.player
	var terrain = t._terrain
	var ring = s.ui.get_node("Root/Reticle")
	t.reset_state(Vector3(0,0,155),0)
	s.rig.snap_to_target()
	await frames(20)
	check(t.projectile_speed==200.0,"game speed")
	check(8>t.grade_speed(8,0.58) and t.grade_speed(8,0.58)>t.grade_speed(8,0.96),"progressive slowdown")
	check(t.grade_speed(8,1)==0 and t.grade_speed(-4,-1.73)==0,"forward and reverse cutoff")
	Input.action_press("move_forward")
	await frames(90)
	check(terrain.tracks.count>0 and terrain.tracks.count%2==0,"paired prints")
	s.rig.apply_mouse_look(Vector2(205,0))
	await frames(6)
	check(ring.ring_in_view and ring.ring_center.distance_to(root.get_visible_rect().size*0.5)>15,"ring independent of mouse")
	var ramp = Ramp.new()
	t._terrain = ramp
	await frames(60)
	check(t.get_speed()<0.01 and t.engine_player.playing and not t.track_player.playing,"45 deg stalled with engine only")
	ramp.grade = sqrt(3.0)
	var before = t.position.z
	await frames(55)
	check(t.position.z>before and t.get_signed_speed() < -3,"simulated 60 deg grade slides backwards")
	Input.action_press("hard_brake")
	await frames(6)
	check(t.get_speed()<0.01,"brake holds")
	Input.action_release("hard_brake")
	Input.action_release("move_forward")
	t._terrain = terrain
	ramp.free()
	t.reset_state(Vector3(0,0,155),0)
	Input.action_press("move_forward")
	await frames(180)
	Input.action_release("move_forward")
	await frames(30)
	check(not t.engine_player.playing and t.track_player.playing,"coasting with tracks only")
	current_scene.reset_range()
	await frames(3)
	check(terrain.tracks.count==0,"reset clears prints")
	s.home()
	await frames(4)
	current_scene.queue_free()
	await frames(3)
	quit(1 if errors else 0)

