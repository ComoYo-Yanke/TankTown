extends SceneTree
## Run with a disposable user profile. Exercises both modes and records previews when rendered.
var failures := 0

func _initialize():
	call_deferred("run")

func frames(n):
	for i in n: await process_frame

func check(ok: bool, label: String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures += 1

func snap(id):
	if DisplayServer.get_name()=="headless": return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://.godot/"+id+".png")

func run():
	change_scene_to_file("res://scenes/Game.tscn")
	await scene_changed
	await frames(30)
	var s = current_scene.get_node("Session")
	var d = current_scene.get_node("Duel")
	var t = s.player
	var paint = t.get_node("Model/VintageHull").material_override
	var original = s.fleet.selected
	check(s.music.playing and s.music.stream.get_length()==48,"loop on home")
	s.settings.open()
	s.settings._page(3)
	await frames(4)
	await snap("mix")
	check(s.settings.fields.has("music") and t.engine_player.bus=="motor" and t.track_player.bus=="tracks","independent mix")
	s.settings.cancel()
	s.prepare(true)
	var clips := ["fire_standard.wav","fire.ogg","fire_heavy.wav"]
	check(s.settings.fields.has("guns") and t.fire_player.bus=="guns","independent guns")
	var limiters := 0
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0,i) is AudioEffectHardLimiter: limiters += 1
	check(limiters==1,"single master limiter")
	for i in [0,1,2]:
		s._cycle(i-s.fleet.selected)
		await frames(6)
		check(abs(t.max_forward_speed*3.6-s.fleet.SPEED[i])<0.01 and t.get_node("Model/VintageHull").mesh==s.fleet.variants[i][0] and (i==0 or t.gun.mesh!=s.fleet.variants[0][2]),"vehicle "+str(i))
		check(t.fire_player.stream.resource_path.get_file()==clips[i],"selected sound "+str(i))
		await snap("fleet"+str(i))
	paint = t.get_node("Model/VintageHull").material_override
	check(s.music.playing,"ready music")
	s.start()
	await frames(4)
	check(not s.music.playing and s.page==s.Page.COUNTDOWN,"music stops before countdown")
	await frames(178)
	d.playing = false
	check(absf(t.max_forward_speed*3.6-22)<0.01 and not s.music.playing,"vehicle enters match")
	check(d.units[1].gun.mesh!=d.units[2].gun.mesh and d.units[1].gun.mesh==d.units[4].gun.mesh and d.models==[2,1,0,0,1,2,0,0,1,2,0,1,2,0],"distinct team models")
	t._play_gun_feedback()
	check(t.fire_player.playing and t.fire_player.stream.resource_path.get_file()==clips[2],"local heavy playback")
	for index in range(1,d.COUNT):
		d.units[index]._play_gun_feedback()
		var emitter = d.objects.get_child(-1)
		check(emitter is AudioStreamPlayer3D and emitter.bus=="guns" and emitter.stream.resource_path.get_file()==clips[d.models[index]],"AI positional sound "+str(index))
	d._damage(0,1)
	check(d.hp[0]==5 and d.hit_time==0,"friendly contact ignored")
	d._damage(0,d.TEAM)
	var fx = d.objects.get_child(-1)
	check(fx.get_node("Steel").bus=="impacts" and fx.has_node("Steel") and fx.has_node("LowEnd") and fx.has_node("ExplosionSound"),"three sound layers")
	check(d.hit_time>0 and d.smoke.is_empty(),"hit indicator")
	await frames(22)
	d._damage(0,d.TEAM+1)
	await frames(45)
	var light = d.smoke[0].amount_ratio
	check(light>0 and paint.get_shader_parameter("wear")==0.5,"partial damage")
	d._damage(0,d.TEAM)
	await frames(50)
	d._damage(0,d.TEAM,t.position+Vector3(0,1.1,1.25))
	await frames(5)
	await snap("steel_hit")
	check(d.smoke[0].amount_ratio>light and paint.get_shader_parameter("wear")==1.0,"heavy damage")
	await frames(48)
	await snap("damage")
	d._damage(0,d.TEAM)
	check(d.smoke.is_empty() and d.wrecks.size()==1,"wreck replaces smoke")
	s.home()
	await frames(5)
	check(s.music.playing and paint.get_shader_parameter("wear")==0.0 and not t.has_node("DamageSmoke"),"clean restart")
	s.prepare(false)
	s._cycle(original-s.fleet.selected)
	s.start()
	await frames(8)
	check(not s.music.playing and not t.arena_mode,"free drive silent music")
	s.menu.open_menu()
	await frames(8)
	check(not s.music.playing,"no music in pause")
	s.home()
	s.settings.saved.music = 0
	await frames(60)
	check(not s.music.playing,"muted music")
	current_scene.queue_free()
	await frames(4)
	quit(1 if failures else 0)
