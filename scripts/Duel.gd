extends Node3D
## 双方共用探索世界，蓝队首位为玩家。
signal finished(outcome: int)
const VEHICLE := preload("res://scenes/Tank.tscn")
const IMPACT := preload("res://scenes/Explosion.tscn")
const TEAM := 7
const COUNT := TEAM*2
const CELL := 3.0
const BLUE := Color("4ae2ff")
const RED := Color("ff6753")
const MAX_HP := 5
const PERIOD := 6.0
const TIME_LIMIT := 150.0
const SPAWN_Z := [36, 16, 56, -12, 84, -50, 116]
const FLYBY := preload("res://assets/audio/flyby.wav")
const FLYBY_RADIUS := 9.0
const FLEET := preload("res://scripts/Fleet.gd")
const WRECK := preload("res://scripts/Wreck.gd")
@export_range(0.0,1.0,0.01) var detach_chance := 0.3
var wrecks := []
var finish_delay := 0.0
var playing := false
var units := []
var hp := []
var models: Array[int] = []
var notice := ""
var notice_time := 0.0
var blocked := 0
var shots := []
var delay := []
var targets := []
var brains := []
var remaining := TIME_LIMIT
var elapsed := 0.0
var flash := Vector2.ZERO
var hit_from := Vector3.ZERO
var hit_time := 0.0
var smoke := {}
var hits := 0
var objects: Node3D
var balls: Array[MeshInstance3D] = []
var rng := RandomNumberGenerator.new()
var grid := AStarGrid2D.new()
var observer: Camera3D
var watching := 0
var old_paint: Array = []
var tags_visible: Array[bool] = []
var refresh_tags := 0.0
@onready var player = $"../Tank"
@onready var rig = $"../CameraRig"
@onready var ground = $"../Ground"


func prepare() -> void:
	stop()
	objects = Node3D.new()
	add_child(objects)
	$"../Targets".visible = false
	if grid.region.size == Vector2i.ZERO:
		_build_grid()
	hp.clear()
	var choice := int(player.get_meta("fleet_index",0))
	models.clear()
	for i in COUNT:
		models.append((i%TEAM)%3)
	models[0] = choice
	models[choice] = 0
	notice_time = 0
	blocked = 0
	shots.clear()
	delay.clear()
	targets.clear()
	brains.clear()
	for i in COUNT:
		var unit = player if i==0 else VEHICLE.instantiate()
		if i!=0:
			unit.name = "Bot%d" % i
			unit.input_enabled = false
			unit.reticle_aim_enabled = false
			objects.add_child(unit)
			unit.remove_from_group("tank")
			FLEET.new().apply(unit,models[i])
			for effect in [unit._flash_core,unit._muzzle_flash,unit._muzzle_smoke,unit._flash_fire]:
				effect.layers = 1
		unit.arena_mode = true
		unit.collision_mask = 3
		var side := -1 if i<TEAM else 1
		var z: float = SPAWN_Z[i%TEAM]
		var x: float = side*ground.OUTER_X
		unit.reset_state(Vector3(x,ground.surface_y(x,z),z),side*PI/2)
		units.append(unit)
		_paint(unit,i)
		if i!=0:
			for badge in unit.turret_pivot.find_children("*","Label3D",false,false):
				badge.text = "%02d" % (i%TEAM+1)
		hp.append(MAX_HP)
		shots.append(0)
		delay.append(0.0 if i==0 else 2.0+0.47*(i%TEAM))
		targets.append(-1)
		brains.append({"due":0.03*i,"next":Vector2.ZERO,"last":unit.position,"stuck":0.0,"escape":0.0,"wander":0.0,"lane":0.0})
	observer = Camera3D.new()
	objects.add_child(observer)
	rig.snap_to_target()
	rig.apply_mouse_look(Vector2(0,-11.05/maxf(0.001,rig.pitch_sensitivity_deg)))
	remaining = TIME_LIMIT
	elapsed = 0.0
	flash = Vector2.ZERO
	refresh_tags = 0.0
	tags_visible.resize(COUNT)
	for i in COUNT:
		tags_visible[i] = i<TEAM
	hits = 0
	watching = 0


func _paint(unit: Node3D,i: int) -> void:
	var mat := unit.get_node("Model/VintageHull").material_override as ShaderMaterial
	var colors := ["3069a1","183756","4c83a3"] if i<TEAM else ["ad3729","592527","b26847"]
	for j in 3:
		var key: String = ["base_color","green_color","brown_color"][j]
		if i==0:
			old_paint.append([key,mat.get_shader_parameter(key)])
		mat.set_shader_parameter(key,Color(colors[j]))


func stop() -> void:
	playing = false
	hit_time = 0.0
	if not is_instance_valid(objects):
		return
	for wreck in wrecks:
		if is_instance_valid(wreck):
			objects.remove_child(wreck)
			wreck.queue_free()
	wrecks.clear()
	finish_delay = 0.0
	rig.mouse_input_enabled = true
	player.set_physics_process(true)
	player.visible = true
	player.collision_layer = 2
	player.collision_mask = 1
	player.arena_mode = false
	var mat := player.get_node("Model/VintageHull").material_override as ShaderMaterial
	for pair in old_paint:
		mat.set_shader_parameter(pair[0],pair[1])
	old_paint.clear()
	mat.set_shader_parameter("wear",0.0)
	for plume in smoke.values():
		plume.free()
	smoke.clear()
	$"../Targets".visible = true
	balls.clear()
	units.clear()
	remove_child(objects)
	objects.queue_free()
	objects = null
	watching = 0


func alive(team: int) -> int:
	var count := 0
	for i in range(team*TEAM,(team+1)*TEAM):
		count += int(hp[i]>0)
	return count


func health(team: int) -> int:
	var total := 0
	for i in range(team*TEAM,(team+1)*TEAM):
		total += hp[i]
	return total


func _build_grid() -> void:
	var edge := floori((ground.HALF_EXTENT-4)/CELL)
	grid.region = Rect2i(-edge,-edge,2*edge+1,2*edge+1)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	for z in range(-edge,edge+1):
		for x in range(-edge,edge+1):
			var river := absf(z*CELL-ground.RIVER_Z)<16 and absf(absf(x*CELL)-ground.OUTER_X)>3
			if river or ground.get_slope(x*CELL,z*CELL).length()>0.85:
				grid.set_point_solid(Vector2i(x,z))
	# 用场景中的建筑碰撞体留出车体宽度，忽略地面和可推动的物件。
	for collider in get_parent().find_children("*","CollisionShape3D",true,false):
		if not collider.get_parent() is StaticBody3D or not collider.shape is BoxShape3D or collider.disabled:
			continue
		var size: Vector3 = collider.shape.size
		if size.y<0.55 or (collider.get_parent().collision_layer & 1)==0:
			continue
		var bounds: AABB = collider.global_transform*AABB(-size*0.5,size)
		var lo := (Vector2(bounds.position.x,bounds.position.z)-Vector2.ONE*2.4)/CELL
		var hi := (Vector2(bounds.end.x,bounds.end.z)+Vector2.ONE*2.4)/CELL
		var area := Rect2i(Vector2i(lo.ceil()),Vector2i(hi.floor()-lo.ceil())+Vector2i.ONE)
		if area.intersects(grid.region):
			grid.fill_solid_region(area.intersection(grid.region))


func _notify_player(text: String) -> void:
	notice = text
	notice_time = 1.6


func _physics_process(dt: float) -> void:
	if not playing:
		return
	hit_time = maxf(0.0,hit_time-dt)
	flash = (flash-Vector2.ONE*dt).max(Vector2.ZERO)
	if finish_delay>0:
		finish_delay = maxf(0,finish_delay-dt)
		if finish_delay<=0:
			playing = false
			finished.emit(signi(health(0)-health(1)))
		return
	notice_time = maxf(0.0,notice_time-dt)
	elapsed += dt
	remaining = maxf(0,TIME_LIMIT-elapsed)
	if hp[0]>0 and Input.is_action_pressed("fire") and player.is_reload_ready():
		_launch(0)
	for i in range(1,COUNT):
		if hp[i]>0:
			_bot(i,dt)
	_move_balls(dt)
	if elapsed>=refresh_tags:
		refresh_tags = elapsed+0.1
		for j in range(TEAM,COUNT):
			tags_visible[j] = hp[j]>0 and _visible_from(watching,j)
	if alive(0)==0 or alive(1)==0:
		finish_delay = 1.35
		for unit in units:
			unit.set_physics_process(false)
			unit.engine_player.stop()
			unit.track_player.stop()
		for tracer in balls: tracer.queue_free()
		balls.clear()
	elif remaining<=0:
		playing = false
		finished.emit(signi(health(0)-health(1)))
	elif hp[0]==0:
		_spectate(dt)


func _choose(i: int) -> int:
	var best := -1
	var score := INF
	var unit = units[i]
	for j in COUNT:
		if (j<TEAM)==(i<TEAM) or hp[j]<=0:
			continue
		var dist: float = unit.position.distance_to(units[j].position)
		var cost := dist + 12.0*targets.count(j)
		if j==targets[i]:
			cost -= 12
		if not _visible_from(i,j):
			cost += 85
		if cost<score:
			best = j
			score = cost
	return best


func _visible_from(i: int,j: int) -> bool:
	var a: Vector3 = units[i].position+Vector3.UP*1.35
	var b: Vector3 = units[j].position+Vector3.UP*1.35
	var query := PhysicsRayQueryParameters3D.create(a,b,3,[units[i].get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).get("collider")==units[j]


func _cell(p: Vector2) -> Vector2i:
	var c := Vector2i((p/CELL).round()).clamp(grid.region.position,grid.region.end-Vector2i.ONE)
	if not grid.is_point_solid(c):
		return c
	for radius in range(1,10):
		for offset in [Vector2i.LEFT,Vector2i.RIGHT,Vector2i.UP,Vector2i.DOWN]:
			var other: Vector2i = c+offset*radius
			if grid.region.has_point(other) and not grid.is_point_solid(other):
				return other
	return Vector2i.ZERO


func _plan(i: int,bot: Dictionary) -> void:
	targets[i] = _choose(i)
	if targets[i]<0:
		return
	var p: Vector3 = units[i].position
	var other: Vector3 = units[targets[i]].position
	var here := Vector2(p.x,p.z)
	var there := Vector2(other.x,other.z)
	if elapsed>=bot.wander:
		bot.wander = elapsed+rng.randf_range(3.5,6)
		bot.lane = rng.randf_range(-32,32)
	var direction := there.direction_to(here)
	var desired: Vector2 = there+direction*32+direction.orthogonal()*bot.lane
	if not _visible_from(i,targets[i]):
		desired = there.move_toward(here,9.0)
	var path := grid.get_id_path(_cell(here),_cell(desired))
	bot.next = Vector2(path[mini(path.size()-1,2)])*CELL if not path.is_empty() else here
	if units[i].position.distance_to(bot.last)<0.18 and units[i].is_on_wall():
		bot.stuck += 1
	else:
		bot.stuck = 0
	if bot.stuck>=2:
		bot.escape = elapsed+1.25
		bot.stuck = 0
		bot.lane = -bot.lane
	bot.last = units[i].position


func _bot(i: int,_dt: float) -> void:
	var unit = units[i]
	var bot: Dictionary = brains[i]
	if elapsed>=bot.due or (targets[i]>=0 and hp[targets[i]]<=0):
		bot.due = elapsed+0.42+rng.randf_range(0,0.12)
		_plan(i,bot)
	var j: int = targets[i]
	if j<0:
		return
	var p: Vector3 = unit.position
	var goal: Vector2 = bot.next-Vector2(p.x,p.z)
	for k in COUNT:
		if k==i:
			continue
		var sep: Vector3 = unit.position-units[k].position
		if sep.length_squared()<49:
			goal += Vector2(sep.x,sep.z).normalized()*(7-sep.length())*2.0
	var angle := wrapf(Vector2.UP.angle_to(goal)+unit.rotation.y,-PI,PI)
	var reverse := absf(angle)>PI*0.55
	if reverse:
		angle = wrapf(angle+PI,-PI,PI)
	var power := clampf(goal.length()/7,0.0,0.95) if absf(angle)<0.9 else 0.0
	unit.auto_drive = Vector2(clampf(-angle*2.6,-1,1),-power if reverse else power) if goal.length()>1.3 else Vector2.ZERO
	if elapsed<bot.escape:
		unit.auto_drive = Vector2(0.72,-0.8)
	var diff: Vector3 = units[j].position-unit.position
	unit.turret_target_yaw = wrapf(atan2(-diff.x,-diff.z)-unit.rotation.y,-PI,PI)
	var aim: Vector3 = units[j].position+Vector3.UP*1.25-unit.gun_pitch.global_position
	unit.gun_pitch_target_rad = atan2(aim.y,Vector2(aim.x,aim.z).length())
	if elapsed<delay[i] or not unit.is_reload_ready():
		return
	delay[i] = elapsed+0.2
	if absf(angle_difference(unit.turret_pivot.rotation.y,unit.turret_target_yaw))<0.04 and _visible_from(i,j):
		_launch(i)


func _launch(i: int) -> void:
	var unit = units[i]
	var pos: Vector3 = unit.get_muzzle_position()
	var axis: Vector3 = -unit.muzzle.global_basis.z
	if i>0:
		axis = axis.rotated(Vector3.UP,rng.randf_range(-0.014,0.014))
	var tracer := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = 0.087
	mesh.height = 0.88
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("ffda8a")
	mesh.material = mat
	tracer.mesh = mesh
	objects.add_child(tracer)
	tracer.position = pos
	tracer.look_at(pos+axis)
	tracer.rotate_object_local(Vector3.RIGHT,PI/2)
	tracer.set_meta("step",axis*unit.projectile_speed)
	tracer.set_meta("owner_id",i)
	tracer.set_meta("start",elapsed)
	tracer.set_meta("previous",unit.position+Vector3.UP*1.35)
	balls.append(tracer)
	unit.play_arena_feedback(PERIOD)
	shots[i] += 1


func _move_balls(dt: float) -> void:
	var space := get_world_3d().direct_space_state
	for i in range(balls.size()-1,-1,-1):
		var tracer := balls[i]
		var id: int = tracer.get_meta("owner_id")
		var dest: Vector3 = tracer.position+tracer.get_meta("step")*dt
		var query := PhysicsRayQueryParameters3D.create(tracer.get_meta("previous"),dest,3,[units[id].get_rid()])
		var hit := space.intersect_ray(query)
		if hit.get("collider")!=units[watching]:
			_flyby(tracer,id,tracer.get_meta("previous"),hit.get("position",dest))
		if hit.is_empty() and elapsed-float(tracer.get_meta("start"))<3:
			tracer.position = dest
			tracer.set_meta("previous",dest)
			continue
		if not hit.is_empty():
			if hit.collider.is_in_group("terrain"):
				hit.collider.craters.stamp(hit.position)
			var victim := units.find(hit.collider)
			var damage: bool = victim>=0 and (victim<TEAM)!=(id<TEAM) and hp[victim]>0
			if damage:
				_resolve_contact(victim,id,hit.position,hit.normal,tracer.get_meta("step"))
			else:
				var effect := IMPACT.instantiate()
				effect.position = hit.position
				effect.fiery = false
				effect.effect_scale = 0.48
				effect.play_sound = hit.collider.is_in_group("terrain")
				objects.add_child(effect)
		balls.remove_at(i)
		tracer.queue_free()


enum Contact { HIT, BLOCK, RICOCHET, TRACK }

# Arcade panels on the four faces of the existing game hitbox.
func _classify(victim: int,point: Vector3,normal: Vector3,motion: Vector3) -> int:
	return classify_unit(units[victim],models[victim],point,normal,motion)


func classify_unit(unit: Node3D,model: int,point: Vector3,normal: Vector3,motion: Vector3,shooter:=0) -> int:
	var local := unit.to_local(point)
	if local.y<=0.77 and absf(local.x)>=0.91 and absf(local.z)>=1.47:
		return Contact.TRACK
	if normal.is_zero_approx() or motion.is_zero_approx(): return Contact.HIT
	if absf(motion.normalized().dot(normal))<0.42: return Contact.RICOCHET
	var shape: CollisionShape3D = unit.get_node("CollisionShape3D")
	var p := shape.to_local(point)
	var n := shape.global_basis.inverse()*normal
	var upper := local.y>=1.32 or n.y>0.5
	var half: Vector3 = shape.shape.size*0.5
	var u := absf(p.z/half.z) if absf(n.x)>0.5 else absf(p.x/half.x)
	var width: float = FLEET.PANEL_WIDTH[model]
	if absf(n.y)<0.5 and u>=1.0-width: return Contact.BLOCK
	var rating: int = FLEET.UPPER[model] if upper else (FLEET.FRONT[model] if n.z < -0.5 else 1)
	return Contact.BLOCK if FLEET.POWER[shooter]<rating else Contact.HIT


func preview_contact(hit: Dictionary) -> int:
	if hit.is_empty(): return -1
	var target = hit.collider
	var index := units.find(target)
	if index>=0:
		if index<TEAM or hp[index]<=0: return -1
	elif not target.has_method("practice_contact"):
		return -1
	var path: Vector3 = hit.position-player.get_muzzle_position()
	return classify_unit(target,target.get_meta("fleet_index",0),hit.position,hit.normal,path,player.get_meta("fleet_index",0))


func apply_track_contact(unit: Node3D,point: Vector3) -> void:
	var local := unit.to_local(point)
	unit.disable_track(0 if local.x<0 else 1,signf(local.z))


func _glint(point: Vector3,normal: Vector3,motion: Vector3) -> void:
	var streak := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.055,0.055,1.15)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("ffe480")
	mesh.material = mat
	streak.mesh = mesh
	streak.name = "RicochetFX"
	(objects if is_instance_valid(objects) else self).add_child(streak)
	var dir := motion.normalized().bounce(normal)
	streak.global_position = point+dir*0.58
	streak.look_at(streak.global_position+dir,Vector3.RIGHT if absf(dir.y)>0.95 else Vector3.UP)
	var tween := streak.create_tween()
	tween.tween_property(streak,"global_position",point+dir*8.0,0.19)
	tween.parallel().tween_property(streak,"scale",Vector3.ONE*0.01,0.19)
	tween.tween_callback(streak.queue_free)


func _resolve_contact(victim: int,id: int,point: Vector3,normal: Vector3,motion: Vector3) -> void:
	if (victim<TEAM)==(id<TEAM) or hp[victim]<=0: return
	var outcome := classify_unit(units[victim],models[victim],point,normal,motion,models[id])
	if outcome==Contact.TRACK: apply_track_contact(units[victim],point)
	if outcome==Contact.RICOCHET: _glint(point,normal,motion)
	_damage(victim,id,point,outcome)


func _damage(victim: int,id: int,point:=Vector3.INF,outcome:=Contact.HIT) -> void:
	if (victim<TEAM)==(id<TEAM) or hp[victim]<=0:
		return
	var absorbed := outcome!=Contact.HIT
	if not absorbed:
		hp[victim] = maxi(0,hp[victim]-FLEET.DAMAGE[models[id]])
	if id==0:
		hits += 1
		flash.y = 0.32
		_notify_player(["命中  ·  击穿","命中  ·  未击穿","命中  ·  跳弹","命中  ·  履带断裂"][outcome])
	var unit = units[victim]
	if victim==0:
		if absorbed and outcome!=Contact.TRACK: blocked += 1
		_notify_player(["车体受损   −%d" % FLEET.DAMAGE[models[id]],"护板格挡","装甲跳弹","履带断裂"][outcome])
		flash.x = 0.08 if absorbed else 0.32
		hit_time = 1.45
		hit_from = (units[id].position-unit.position).normalized()
	if hp[victim]>0:
		var effect := IMPACT.instantiate()
		effect.metal_hit = true
		effect.fiery = not absorbed
		effect.effect_scale = 0.38 if absorbed else 0.55
		effect.position = point if point.is_finite() else unit.position+Vector3.UP*1.5
		objects.add_child(effect)
		if absorbed: return
		var paint: ShaderMaterial = unit.get_node("Model/VintageHull").material_override
		paint.set_shader_parameter("wear",float(MAX_HP-hp[victim])/4.0)
		if hp[victim]<=3:
			if not smoke.has(victim):
				var trail := WRECK.plume(unit,true)
				trail.name = "DamageSmoke"
				trail.position = Vector3(-0.88,1.22,1.55)
				var fumes: ParticleProcessMaterial = trail.process_material
				fumes.emission_box_extents = Vector3(0.17,0.06,0.25)
				fumes.gravity = -unit.global_basis.x*1.3+Vector3.UP*0.72
				fumes.spread = 11
				trail.draw_pass_1.size = Vector2(1.43,1.43)
				trail.lifetime = 2.25
				trail.local_coords = false
				if victim==0: trail.layers = 1 << 19
				smoke[victim] = trail
			smoke[victim].amount_ratio = [0.0,0.95,0.57,0.24][hp[victim]]
		return
	if smoke.has(victim):
		smoke[victim].free()
		smoke.erase(victim)
	unit.set_physics_process(false)
	unit.velocity = Vector3.ZERO
	var wreck := WRECK.new()
	objects.add_child(wreck)
	wreck.build(unit,rng.randf()<detach_chance,rng)
	wrecks.append(wreck)
	unit.engine_player.stop()
	unit.track_player.stop()
	if victim==0:
		rig.set_scope(false)
		rig.mouse_input_enabled = false


func _spectate(dt: float) -> void:
	if hp[watching]==0:
		for i in range(1,TEAM):
			if hp[i]>0:
				watching = i
				break
	var unit = units[watching]
	var desired: Vector3 = unit.position+unit.global_basis.z*9+Vector3.UP*4.8
	observer.position = observer.position.lerp(desired,1.0-exp(-7*dt)) if observer.current else desired
	observer.look_at(unit.position+Vector3.UP)
	if not observer.current:
		observer.make_current()






# 以当前观察的车辆为中心判断擦过，避免第三人称镜头距离影响触发范围。
func _flyby(tracer: Node,owner_id: int,start: Vector3,end: Vector3) -> void:
	if owner_id==watching or hp[watching]<=0 or tracer.has_meta("passed"): return
	var focus: Vector3 = units[watching].global_position+Vector3.UP*1.35
	var span := end-start
	if span.is_zero_approx(): return
	var fraction := (focus-start).dot(span)/span.length_squared()
	if fraction<0.0 or fraction>1.0: return
	tracer.set_meta("passed",true)
	var offset := start+span*fraction-focus
	var distance := offset.length()
	if distance>=FLYBY_RADIUS: return
	var view := get_viewport().get_camera_3d()
	if not view: return
	var sound := AudioStreamPlayer3D.new()
	sound.stream = FLYBY
	sound.name = "Flyby"
	sound.bus = "impacts"
	sound.volume_db = lerpf(-6.0,-28.0,smoothstep(1.5,FLYBY_RADIUS,distance))
	sound.max_db = sound.volume_db
	sound.attenuation_model = AudioStreamPlayer3D.ATTENUATION_DISABLED
	objects.add_child(sound)
	sound.add_to_group("flyby")
	var center := view.global_position+offset.normalized()*3.0
	var direction := span.normalized()
	sound.global_position = center-direction*3.5
	var pitch := randf_range(0.96,1.04)
	sound.pitch_scale = pitch*1.1
	var sweep := sound.create_tween().set_parallel()
	sweep.tween_property(sound,"global_position",center+direction*4.5,0.39)
	sweep.tween_property(sound,"pitch_scale",pitch*0.82,0.34).set_trans(Tween.TRANS_SINE)
	sound.finished.connect(sound.queue_free)
	sound.play()

