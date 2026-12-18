extends RefCounted
## 十二个支撑点独立运动。坐标取自原模型各轮网格的包围盒中心。
const AXLES := [-1.7913,-1.1401,-0.3848,0.3706,1.1259,1.7235]
const RUBBER_RADIUS := 0.269
const GEAR_SHADER := preload("res://assets/tank/running_gear.gdshader")
var travel := PackedFloat32Array()
var rates := PackedFloat32Array()
var spin := Vector2.ZERO
var materials: Array[ShaderMaterial] = []


func bind(skeleton: Skeleton3D, vehicle: Node3D) -> void:
	var local := vehicle.global_transform.affine_inverse() * skeleton.global_transform
	for wheel in [false,true]:
		var material := ShaderMaterial.new()
		material.shader = GEAR_SHADER
		material.set_shader_parameter("to_chassis",local)
		material.set_shader_parameter("from_chassis",local.affine_inverse())
		material.set_shader_parameter("wheel",wheel)
		materials.append(material)
		for part in (["Tank_body"] if wheel else ["TrackMesh_L","TrackMesh_R"]):
			var mesh := skeleton.get_node(part) as MeshInstance3D
			mesh.material_override = material
			mesh.extra_cull_margin = 0.4
	reset()


func reset() -> void:
	spin = Vector2.ZERO
	travel.resize(12)
	rates.resize(12)
	travel.fill(0.0)
	rates.fill(0.0)
	_upload()


func _upload() -> void:
	for mat in materials:
		mat.set_shader_parameter("travel",travel)
		mat.set_shader_parameter("spin",spin)


func update(dt: float, frame: Transform3D, terrain: Node, velocity: Vector2, grounded: bool) -> void:
	spin = (spin - velocity*dt/RUBBER_RADIUS).posmod(TAU)
	# 临界阻尼的解析解，快速压缩、稍慢回落，防止越过起伏时连续弹跳。
	var frequency := 52.0
	for i in 12:
		var p := frame * Vector3(-1.20 if i<6 else 1.19,0,AXLES[i%6])
		var goal := 0.0
		if grounded and terrain:
			var h: float = terrain.sample_height(p.x,p.z)
			goal = clampf((h-p.y)*frame.basis.y.y,-0.19,0.155)
		var w := frequency if goal>travel[i] else 37.0
		var diff := travel[i]-goal
		var v := rates[i]+w*diff
		var decay := exp(-w*dt)
		travel[i] = clampf(goal+(diff+v*dt)*decay,-0.19,0.155)
		rates[i] = (rates[i]-w*v*dt)*decay
		if absf(travel[i])<0.0005 and absf(goal)<0.0005:
			travel[i] = 0.0
			rates[i] = 0.0
	_upload()
