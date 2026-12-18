extends Node3D
## 可穿越的木围栏与草捆。围栏静止时合批，受碰撞的区段才生成物理碎片。
const BOARD := Color("907253")
const WOOD := preload("res://assets/audio/tree_crush.ogg")
var fences := Area3D.new()
var panels: Array[Transform3D] = []
var broken := {}
var debris: Array[RigidBody3D] = []
var rolls: Array[RigidBody3D] = []
var homes: Array[Transform3D] = []
var boards := MultiMesh.new()
var impact := AudioStreamPlayer3D.new()
var plank := BoxMesh.new()
var rng := RandomNumberGenerator.new()
@onready var ground := $"../Ground"


func _ready() -> void:
	rng.seed = 544
	fences.collision_mask = 2
	fences.collision_layer = 0
	add_child(fences)
	impact.stream = WOOD
	impact.volume_db = -7
	impact.unit_size = 8
	add_child(impact)
	for x in [-80,80]:
		for z in [175,193]:
			for j in range(-14,15):
				if abs(j)>1:
					_panel(x+j*3,z,0)
		for j in 9:
			_bale(x+rng.randf_range(-5,5)+(j-4)*9,154+(j%2)*11)
			_bale(x+rng.randf_range(-4,4)+(j-4)*9,201+(j%2)*8)
	for x in [-168,-152,-204,-220]:
		for z in [-49,-17,15,58,88]:
			if x==-168 and z==15 or x==-152 and z==58:
				continue
			for i in [-3,-2,2,3]:
				_panel(x,z+i*3,PI/2)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	plank.material = mat
	boards.transform_format = MultiMesh.TRANSFORM_3D
	boards.use_colors = true
	boards.mesh = plank
	boards.instance_count = panels.size()*3
	for i in panels.size():
		_restore_panel(i)
	var view := MultiMeshInstance3D.new()
	view.multimesh = boards
	add_child(view)
	fences.body_shape_entered.connect(_hit)
	get_parent().range_reset.connect(_reset)


func _panel(x: float,z: float,yaw: float) -> void:
	var pose := Transform3D(Basis(Vector3.UP,yaw),Vector3(x,ground.sample_height(x,z),z))
	panels.append(pose)
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.99,1.23,0.20)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = pose.translated_local(Vector3.UP*0.61)
	fences.add_child(cs)


func _restore_panel(i: int) -> void:
	for j in 3:
		var size := Vector3(0.15,1.36,0.15) if j==0 else Vector3(2.99,0.16,0.075)
		var pos := Vector3(-1.44,0.66,0) if j==0 else Vector3(0,0.09+j*0.45,0.11)
		boards.set_instance_transform(3*i+j,panels[i]*Transform3D(Basis.from_scale(size),pos))
		boards.set_instance_color(3*i+j,BOARD.darkened(0.04*((i+j)%5)).srgb_to_linear())


func _hit(_rid: RID,vehicle: Node3D,_body_shape: int,i: int) -> void:
	if broken.has(i) or vehicle.global_position.distance_to(panels[i].origin)>5.0:
		return
	broken[i] = true
	if not impact.playing:
		impact.position = panels[i].origin
		impact.pitch_scale = rng.randf_range(0.78,1.13)
		impact.play()
	for j in 3:
		var pose := boards.get_instance_transform(i*3+j)
		boards.set_instance_transform(i*3+j,Transform3D(Basis.IDENTITY,Vector3(0,-90,0)))
		_fragment.call_deferred(i,pose,vehicle.global_position)


func _fragment(i: int,pose: Transform3D,from: Vector3) -> void:
	if not broken.has(i):
		return
	var piece := RigidBody3D.new()
	piece.collision_layer = 0
	piece.collision_mask = 1
	piece.transform = pose.orthonormalized()
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = pose.basis.get_scale()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = BOARD
	box.material = mat
	mesh.mesh = box
	piece.add_child(mesh)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box.size
	cs.shape = shape
	piece.add_child(cs)
	var away := pose.origin-from
	away.y = 0
	piece.linear_velocity = away.normalized()*rng.randf_range(1.4,3.5)+Vector3.UP*rng.randf_range(0.8,2.2)
	piece.angular_velocity = Vector3(rng.randf_range(-3,3),1,rng.randf_range(-3,3))
	add_child(piece)
	debris.append(piece)
	if debris.size()>54:
		debris.pop_front().queue_free()


func _bale(x: float,z: float) -> void:
	var roll := RigidBody3D.new()
	roll.collision_layer = 4
	roll.collision_mask = 7
	roll.angular_damp = 0.8
	roll.linear_damp = 0.34
	roll.mass = 3.0
	roll.rotation = Vector3(0,rng.randf_range(-0.55,0.55),PI/2)
	roll.position = Vector3(x,ground.sample_height(x,z)+0.87,z)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.86
	shape.height = 1.85
	cs.shape = shape
	roll.add_child(cs)
	var touch := Area3D.new()
	touch.collision_layer = 0
	touch.collision_mask = 2
	var trigger := CollisionShape3D.new()
	var shell := CylinderShape3D.new()
	shell.radius = 1.12
	shell.height = 2.1
	trigger.shape = shell
	touch.add_child(trigger)
	roll.add_child(touch)
	touch.body_entered.connect(_push.bind(roll))
	for part in [0,-1,1]:
		var mesh := MeshInstance3D.new()
		var bale := CylinderMesh.new()
		bale.radial_segments = 24
		bale.rings = 1
		bale.top_radius = 0.86 if part==0 else 0.87
		bale.bottom_radius = bale.top_radius
		bale.height = 1.85 if part==0 else 0.065
		var mat := StandardMaterial3D.new()
		mat.roughness = 1.0
		mat.albedo_color = Color("edbe72") if part==0 else Color("6d5539")
		if part==0:
			mat.albedo_texture = preload("res://assets/district/grass_path_2.jpg")
			mat.uv1_scale = Vector3(3,2,1)
		bale.material = mat
		mesh.mesh = bale
		mesh.position.y = part*0.55
		roll.add_child(mesh)
	add_child(roll)
	homes.append(roll.transform)
	rolls.append(roll)


func _push(vehicle: Node3D,roll: RigidBody3D) -> void:
	var away := roll.position-vehicle.global_position
	away.y = 0
	if away.length()>4.0:
		return
	var speed := clampf(vehicle.get_speed()*1.12,2.0,10.0)
	roll.apply_central_impulse((away.normalized()*speed+Vector3.UP*0.7)*roll.mass)


func _reset() -> void:
	for i in broken:
		_restore_panel(i)
	broken.clear()
	for piece in debris:
		piece.queue_free()
	debris.clear()
	impact.stop()
	for i in rolls.size():
		rolls[i].sleeping = false
		rolls[i].transform = homes[i]
		PhysicsServer3D.body_set_state(rolls[i].get_rid(),PhysicsServer3D.BODY_STATE_TRANSFORM,homes[i])
		rolls[i].linear_velocity = Vector3.ZERO
		rolls[i].angular_velocity = Vector3.ZERO



