extends SceneTree

func _initialize() -> void:
	call_deferred("run")


func sample_scene(title: String) -> void:
	for i in 65: await process_frame
	var times := PackedFloat64Array()
	var total := 0.0
	var start := Time.get_ticks_usec()
	for i in 180:
		await process_frame
		var now := Time.get_ticks_usec()
		var ms := (now-start)/1000.0
		times.append(ms)
		total += ms
		start = now
	times.sort()
	print("%s   %.1f fps   mean %.2f ms   p95 %.2f ms   calls %d   primitives %d" % [title,180000.0/total,total/180,times[170],Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])


func run() -> void:
	change_scene_to_file("res://scenes/Game.tscn")
	await scene_changed
	for i in 6: await process_frame
	var session = current_scene.get_node("Session")
	var pref = preload("res://scripts/Preferences.gd")
	var profile := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--profile="):
			profile = clampi(arg.get_slice("=",1).to_int(),0,2)
	var options: Dictionary = pref.defaults()
	options.merge(pref.PRESETS[profile],true)
	options.vsync = false
	pref.apply(options,current_scene)
	print("profile ",profile," window ",DisplayServer.window_get_size())
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	current_scene.get_node("Duel").rng.seed = 248
	session.prepare(false)
	session.start()
	await sample_scene("street")
	session.prepare(true)
	session.start()
	for i in 185: await process_frame
	await sample_scene("teams")
	session.home()
	for i in 4: await process_frame
	current_scene.queue_free()
	# 结束采样后给音频混音线程时间释放循环音源。
	await process_frame
	OS.delay_msec(150)
	await process_frame
	await process_frame
	quit()

