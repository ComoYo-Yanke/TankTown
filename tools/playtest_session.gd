extends SceneTree
var failed := false

func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, title: String) -> void:
	print("PASS " if ok else "FAIL ",title)
	failed = failed or not ok


func frames(n: int) -> void:
	for i in n:
		await process_frame


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event)


func _run() -> void:
	change_scene_to_file("res://scenes/Game.tscn")
	await scene_changed
	await frames(8)
	var s = current_scene.get_node("Session")
	var duel = current_scene.get_node("Duel")
	duel.rng.seed = 123
	check(paused and s.buttons.get_child_count()==4,"home")
	s.buttons.get_child(0).pressed.emit()
	check(s.page==s.Page.READY,"prepare")
	s.buttons.get_child(0).pressed.emit()
	await frames(20)
	check(paused and not duel.playing,"countdown")
	root.close_requested.emit()
	check(s.page==s.Page.EXIT,"window close prompt")
	s.back()
	check(s.page==s.Page.COUNTDOWN and paused,"continue countdown")
	await frames(170)
	check(duel.playing and not paused,"duel starts")
	key(KEY_J)
	key(KEY_T)
	check(not current_scene.get_node("Trial").active and not current_scene.get_node("Roadwork").active,"independent modes")
	key(KEY_ESCAPE)
	var stamp: float = duel.remaining
	await frames(20)
	check(paused and s.menu.visible and duel.remaining==stamp,"pause")
	s.menu.quit_button.pressed.emit()
	check(paused and s.page==s.Page.EXIT,"exit prompt")
	key(KEY_ESCAPE)
	check(paused and s.menu.visible,"cancel exit")
	key(KEY_ESCAPE)
	check(not paused,"resume")
	check(duel.units.size()==14 and duel.alive(0)==7 and duel.alive(1)==7,"7v7 roster")
	check(current_scene.get_node("Farm").visible and not current_scene.get_node("Targets").visible,"shared map")
	for unit in duel.units:
		var pos: Vector3 = unit.position
		check(not duel.grid.is_point_solid(Vector2i((Vector2(pos.x,pos.z)/duel.CELL).round())),"clear spawn "+str(pos))
	check(duel.units[0].position.distance_to(duel.units[duel.TEAM].position)>170,"encounter distance")
	check(duel.models.slice(0,duel.TEAM).has(0) and duel.models.slice(0,duel.TEAM).has(1) and duel.models.slice(0,duel.TEAM).has(2),"balanced roles")
	var old_position: Vector3 = duel.units[1].position
	var atlas = s.ui.get_node("Root/Atlas")
	key(KEY_M)
	await frames(2)
	check(atlas.visible and atlas.opened and atlas.chart!=null,"battle map")
	key(KEY_M)
	check(not atlas.opened and atlas.visited.is_empty(),"close battle map")
	var tank = duel.units[0]
	var smoke: int = tank.get_fire_vfx_state().smoke_bursts
	duel.units[duel.TEAM].set_physics_process(false)
	await frames(55)
	Input.action_press("fire")
	await frames(3)
	check(tank.get_fire_vfx_state().smoke_bursts==smoke+1 and tank.get_recoil_kick()>0,"third person effects")
	check(absf(tank.get_reload_time_left()-6.0)<0.06,"six second reload")
	await frames(120)
	print("team HP ",duel.hp," shots ",duel.shots)
	check(duel.hits>=1,"player hits opponent")
	duel.units[duel.TEAM].set_physics_process(true)
	await frames(140)
	check(duel.shots.slice(duel.TEAM).max()>0 and duel.shots.slice(1,duel.TEAM).max()>0,"both teams active")
	check(duel.units[1].position.distance_to(old_position)>3,"AI drives")
	s.rig.set_scope(true)
	await frames(80)
	check(s.ui.scope_mask.visible and s.ui.get_node("Root/Reticle").is_scope_crosshair_visible(),"scope overlay")
	check(duel.shots[0]==1 and duel.shots.max()==1,"cooldown respected")
	await frames(25)
	Input.action_release("fire")
	check(duel.shots[0]==2 and tank.get_fire_vfx_state().smoke_bursts==smoke+1,"scoped shot without local smoke")
	var ally_hp: int = duel.hp[1]
	duel._damage(1,0)
	check(duel.hp[1]==ally_hp,"no friendly damage")
	duel.detach_chance = 1.0
	for i in duel.MAX_HP: duel._damage(0,duel.TEAM)
	await frames(18)
	check(duel.wrecks.size()==1 and duel.wrecks[0].debris!=null and tank.visible and tank.collision_layer==2 and not tank.turret_pivot.visible,"wreck with debris")
	duel.detach_chance = 0.0
	check(duel.observer.current and duel.watching>0 and not s.ui.scope_mask.visible,"spectate ally")
	for j in range(1,duel.TEAM-1):
		for i in duel.MAX_HP: duel._damage(j,duel.TEAM)
	await frames(2)
	check(duel.watching==duel.TEAM-1 and duel.playing,"last ally spectated")
	for i in duel.MAX_HP: duel._damage(duel.TEAM-1,duel.TEAM)
	await frames(90)
	check(s.page==s.Page.RESULT and paused and s.result<0,"red victory")
	s.buttons.get_child(0).pressed.emit()
	check(duel.wrecks.is_empty() and tank.turret_pivot.visible,"wreck cleanup")
	check(duel.health(0)==35 and duel.health(1)==35 and duel.balls.is_empty() and s.player.visible,"rematch reset")
	await frames(195)
	for j in range(duel.TEAM,duel.COUNT):
		for i in duel.MAX_HP: duel._damage(j,0)
	await frames(90)
	check(s.page==s.Page.RESULT and s.result>0,"blue victory")
	check(duel.wrecks.size()==7 and duel.wrecks[0].debris==null and duel.units[duel.TEAM].turret_pivot.visible,"intact wreck")
	s.start()
	await frames(195)
	for i in duel.COUNT:
		check(absf(duel.units[i].max_forward_speed*3.6-s.fleet.SPEED[duel.models[i]])<0.01,"model speed "+str(i))
	var shape: CollisionShape3D = duel.units[0].get_node("CollisionShape3D")
	var normal := shape.global_basis.z
	var edge := shape.to_global(Vector3(1.41,0,2.15))
	var center := shape.to_global(Vector3(0,0,2.15))
	for i in 8: duel._resolve_contact(0,duel.TEAM,edge,normal,-normal)
	check(duel.hp[0]==5 and duel.blocked==8,"panel never depletes")
	duel._resolve_contact(0,duel.TEAM,center,normal,shape.global_basis.x-normal*0.1)
	check(duel.hp[0]==5 and duel.blocked==9 and duel.objects.has_node("RicochetFX"),"glancing contact")
	check(duel._classify(0,center,normal,-normal)==duel.Contact.HIT,"unprotected contact")
	duel.elapsed = duel.TIME_LIMIT-0.04
	await frames(8)
	check(s.page==s.Page.RESULT and s.result==0,"timeout draw")
	s.home()
	await frames(4)
	s.prepare(false)
	s.start()
	await frames(8)
	check(not paused and not s.player.arena_mode and s.ui.visible and s.rig.camera.current and duel.units.is_empty() and s.player.reload_time==2.5 and current_scene.get_node("Farm").visible,"free drive")
	key(KEY_ESCAPE)
	s.return_button.pressed.emit()
	await frames(4)
	check(paused and s.page==s.Page.HOME,"return home")
	s.confirm_exit()
	s.back()
	check(s.page==s.Page.HOME,"cancel exit at home")
	if failed:
		quit(1)
	else:
		s.confirm_exit()
		s.buttons.get_child(1).pressed.emit()
