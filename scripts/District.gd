extends Node3D
## 城区外观和附属设施。所有布局使用地图坐标，碰撞和显示共用同一组尺寸。
const ASSETS := {
	"flat": preload("res://assets/district/abandoned-apartment-building.glb"),
	"house": preload("res://assets/district/abandoned-brick-house.glb"),
	"factory": preload("res://assets/district/abandoned-factory-building.glb"),
	"shed": preload("res://assets/district/industrial-metal-warehouse.glb"),
	"tower": preload("res://assets/district/metal-water-tower.glb"),
	"car": preload("res://assets/district/rusty-abandoned-car.glb"),
	"cargo": preload("res://assets/district/shipping-container.glb"),
	"chapel": preload("res://assets/district/abandoned-church.glb"),
	"station": preload("res://assets/district/abandoned-gas-station.glb"),
	"birch": preload("res://assets/district/autumn-yellow-birch-tree.glb"),
	"wagon": preload("res://assets/district/rusty-abandoned-boxcar.glb")
}
const WALLS := {
	"brick": preload("res://assets/district/red_brick_03.jpg"),
	"plaster": preload("res://assets/district/rough_plaster_brick.jpg"),
	"cement": preload("res://assets/district/concrete_wall_004.jpg"),
	"iron": preload("res://assets/district/rusty_corrugated_iron.jpg")
}
const STEEL := Color("414748")
const TRIM := Color("b5ab92")
const PINE = preload("res://scripts/Foliage.gd")
@onready var ground = $"../Ground"
var rng := RandomNumberGenerator.new()
var meshes := {}
var groups := {}
var solids: StaticBody3D
var footprints: Array[Rect2] = []
var building_count := 0
var tree_count := 0
var fallen := {}
var roadside := preload("res://scripts/Roadside.gd").new()
var trunks := Area3D.new()
var forest_instances := []
var trunk_shape := CylinderShape3D.new()

func _ready() -> void:
	rng.seed = 46591
	solids = StaticBody3D.new()
	solids.name = "DistrictCollisions"
	solids.collision_mask = 0
	add_child(solids)
	for key in ASSETS:
		var source: Node = ASSETS[key].instantiate()
		var part := source.find_children("*", "MeshInstance3D")[0] as MeshInstance3D
		meshes[key] = part.mesh
		source.free()
	for key in ["solid", "glass", "brick", "cement", "iron", "plaster"]:
		var cube := BoxMesh.new()
		cube.size = Vector3.ONE
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.86
		if key == "glass":
			mat.roughness = 0.22
			mat.metallic = 0.38
		if WALLS.has(key):
			mat.albedo_texture = WALLS[key]
			mat.uv1_triplanar = true
			mat.uv1_world_triplanar = true
			mat.uv1_scale = Vector3.ONE * (0.39 if key == "brick" else 0.26)
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		cube.material = mat
		meshes[key] = cube
	var pole := CylinderMesh.new()
	pole.top_radius = 0.5
	pole.bottom_radius = 0.5
	pole.height = 1.0
	pole.radial_segments = 12
	pole.rings = 1
	pole.material = meshes.solid.material
	meshes["pole"] = pole
	meshes["fir"] = PINE.fir()
	meshes["weed"] = PINE.grass()
	add_child(roadside)
	roadside.setup(ground)
	_centre()
	_estates()
	_infrastructure()
	_grow()
	trunks.name = "Forest"
	trunks.collision_layer = 0
	trunks.collision_mask = 2
	trunk_shape.radius = 0.38
	trunk_shape.height = 3.0
	add_child(trunks)
	trunks.body_shape_entered.connect(_contact)
	get_parent().range_reset.connect(_restore_forest)
	_bake()


# 同一网格在相邻街区内合批，按块剔除，避免生成数千个独立节点。
func _place(key: String, pose: Transform3D, tint := Color.WHITE) -> void:
	var p := pose.origin
	var sector := Vector2i(floori(p.x / 80.0), floori(p.z / 80.0))
	if not groups.has(key):
		groups[key] = {}
	if not groups[key].has(sector):
		groups[key][sector] = []
	groups[key][sector].append([pose, tint.srgb_to_linear(),roadside.tag])


func _bake() -> void:
	for key in groups:
		for sector in groups[key]:
			var entries: Array = groups[key][sector]
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.use_colors = true
			batch.mesh = meshes[key]
			batch.instance_count = entries.size()
			var offset := Vector3(sector.x * 80.0, 0, sector.y * 80.0)
			for i in entries.size():
				var t: Transform3D = entries[i][0]
				t.origin -= offset
				batch.set_instance_transform(i, t)
				batch.set_instance_color(i, entries[i][1])
				roadside.bind_piece(entries[i][2],batch,i,offset,t)
			var node := MultiMeshInstance3D.new()
			node.name = "%s_%d_%d" % [key, sector.x, sector.y]
			node.multimesh = batch
			node.position = offset
			if key == "weed":
				node.visibility_range_end = 135.0
				node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif key in ["solid", "glass", "pole", "car", "birch"]:
				node.visibility_range_end = 230.0
			else:
				node.visibility_range_end = 350.0
			add_child(node)
			if key in ["fir","birch"]:
				for i in entries.size():
					var original := batch.get_instance_transform(i)
					var pivot := original.origin + offset
					if key == "birch":
						var box := batch.mesh.get_aabb()
						pivot = offset + original * (box.get_center() - Vector3.UP * box.size.y * 0.5)
					var cs := CollisionShape3D.new()
					cs.shape = trunk_shape
					cs.position = pivot + Vector3.UP*1.5
					trunks.add_child(cs)
					forest_instances.append([batch,i,original,pivot-offset])
	groups.clear()


func _block(p: Vector3, size: Vector3, tint := Color.WHITE, key := "solid", yaw := 0.0) -> void:
	_place(key, Transform3D(Basis(Vector3.UP, yaw).scaled_local(size), p), tint)


func _collision(p: Vector3, size: Vector3, yaw := 0.0) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = p
	cs.rotation.y = yaw
	solids.add_child(cs)


func _asset(key: String, x: float, z: float, size: Vector3, yaw := 0.0, solid := true, lift := 0.0) -> void:
	var box: AABB = meshes[key].get_aabb()
	var axes := Basis(Vector3.UP, yaw)
	var basis := axes.scaled_local(size / box.size)
	var y: float = ground.sample_height(x, z) + lift
	var centre := Vector3(x, y + size.y * 0.5, z)
	if key=="car":
		roadside.begin("car",Vector3(x,y,z),size*Vector3(0.91,0.83,0.94),yaw)
	_place(key, Transform3D(basis, centre - basis * box.get_center()))
	roadside.tag = {}
	if not solid:
		return
	if key in ["house", "flat", "station", "chapel", "shed", "factory"]:
		building_count += 1
	var extent := axes.x.abs() * size.x + axes.z.abs() * size.z
	var span := Vector2(extent.x, extent.z)
	footprints.append(Rect2(Vector2(x,z)-span*0.5,span).grow(1.6))
	if key=="car": return
	var hit := size * Vector3(0.94, 0.88, 0.94)
	if key == "tower":
		hit *= Vector3(0.68, 1.0, 0.68)
	elif key == "station":
		hit *= Vector3(0.92, 1.0, 0.48)
		centre -= axes.z * (size.z * 0.22)
	_collision(centre - Vector3.UP * (size.y - hit.y) * 0.5, hit, yaw)


func _label(title: String, p: Vector3, yaw: float, height: float) -> void:
	var signboard := Label3D.new()
	signboard.text = title
	signboard.font_size = 80
	signboard.outline_size = 0
	signboard.pixel_size = height / 80.0
	signboard.modulate = Color("e2dfc3")
	signboard.position = p
	signboard.rotation.y = yaw
	signboard.visibility_range_end = 100
	add_child(signboard)


func _centre() -> void:
	# 保留中央靶场的五个碰撞体，按真实尺寸包覆新立面。
	for b: Node3D in $"../Buildings".get_children():
		var shape := b.get_node("CollisionShape3D") as CollisionShape3D
		var size: Vector3 = shape.shape.size
		var front := b.global_basis.z
		var right := b.global_basis.x
		var mid := b.position
		var yaw := b.rotation.y
		b.get_node("Model").hide()
		var brick: bool = b.name in ["BuildingA","BuildingD","BuildingE"]
		_block(shape.global_position, size, Color.WHITE, "brick" if brick else "plaster", yaw)
		_block(mid + Vector3.UP*(size.y+0.08),Vector3(size.x+0.38,0.19,size.z+0.38),STEEL,"solid",yaw)
		_block(mid + Vector3.UP*0.31,Vector3(size.x+0.08,0.62,size.z+0.08),TRIM,"cement",yaw)
		var vents := Vector3(1.6,0.65,1.2)
		_block(mid+Vector3.UP*(size.y+0.45)-right*1.7,vents,Color("bbbbad"),"iron",yaw)
		for face in 4:
			var angle := yaw + face*PI/2
			var dir := Vector3.BACK.rotated(Vector3.UP,angle)
			var wide := size.x if face%2 == 0 else size.z
			var depth := size.z if face%2 == 0 else size.x
			var base := mid + dir*(depth*0.5+0.035)
			var across := Vector3.RIGHT.rotated(Vector3.UP,angle)
			for side: float in [-1.0,1.0]:
				_block(base+across*(wide*0.5-0.19)*side+Vector3.UP*size.y*0.5,Vector3(0.31,size.y,0.18),TRIM,"cement",angle)
			var cols := maxi(2,floori(wide/2.15))
			for level in (2 if size.y > 5.1 else 1):
				for i in cols:
					if level == 0 and face == 0 and i < 2:
						continue
					var h := 1.86 if level == 0 else size.y - 1.49
					var centre := base + across * ((i+0.5)/cols-0.5)*wide + Vector3.UP*h
					_block(centre,Vector3(1.56,1.8,0.12),STEEL,"solid",angle)
					_block(centre+dir*0.073,Vector3(1.38,1.61,0.05),Color("34434a").lightened(rng.randf_range(0,0.14)),"glass",angle)
					_block(centre+dir*0.11,Vector3(0.059,1.65,0.04),STEEL,"solid",angle)
					_block(centre+dir*0.11+Vector3.UP*0.23,Vector3(1.43,0.054,0.04),STEEL,"solid",angle)
					_block(centre+dir*0.09-Vector3.UP*0.93,Vector3(1.72,0.1,0.32),TRIM,"solid",angle)
		var door := mid + front * (size.z/2+0.12) - right*(size.x*0.5-2.55)
		_block(door+Vector3.UP*1.49,Vector3(3.78,2.98,0.16),Color("87918c"),"iron",yaw)
		_block(door+Vector3.UP*3.12+front*0.31,Vector3(4.12,0.16,0.98),STEEL,"solid",yaw)
		_block(door+Vector3.UP*1.49+front*0.088,Vector3(0.07,2.98,0.06),STEEL,"solid",yaw)
		_label("D–0"+str(b.get_index()+1),door+Vector3.UP*2.27+front*0.13,yaw,0.44)
		building_count += 1
	for side: float in [-1,1]:
		for z in [-27, -13, 0, 18]:
			_asset("flat" if z == 18 or z == -27 else "house",side*36,z,Vector3(10,rng.randf_range(14,19) if abs(z)>15 else 8,11),-side*PI/2)
		_asset("factory",side*13, -25,Vector3(12,10,8))
		_asset("house",side*12,23,Vector3(10,8,9),-side*PI/2)
		_asset("flat",side*11, -55,Vector3(13,17,12))
		_asset("car",side*7.6,13.8,Vector3(1.95,1.85,4.5),side*0.12)
		_asset("cargo",side*14.8,-5,Vector3(2.6,2.65,6))
		_asset("cargo",side*15.4,10,Vector3(2.6,2.65,6))
	_asset("tower",0,-49,Vector3(6.8,23,6.8))



func _estates() -> void:
	# 西岸村庄以教堂为地标，东岸为铁路仓储区。
	for side: float in [-1, 1]:
		for x in [144, 175, 197, 228]:
			for z in [-49, -17, 15, 58, 88]:
				var yaw := PI/2 if x in [144, 197] else -PI/2
				yaw *= side
				if side < 0:
					if x == 175 and z == 15:
						_asset("chapel",-x,z,Vector3(17,17,17),yaw)
					elif x == 144 and z == 58:
						_asset("station",-x,z,Vector3(16,6,15),yaw)
					else:
						_asset("house" if x != 228 else "shed",-x+rng.randf_range(-1.6,1.6),z+rng.randf_range(-3,3),Vector3(12,rng.randf_range(7,10),10),yaw+rng.randf_range(-0.15,0.15))
				else:
					var warehouse: bool = (z == 15 or x == 197 or (z == 88 and x != 175) or (x == 228 and z == -17))
					_asset("shed" if warehouse else "factory",x,z,Vector3(19+(x+z)%4,8 if warehouse else 12+(x+z)%5,12),yaw)
					if not warehouse:
						_block(Vector3(x,0.63,z),Vector3(12,1.3,19+(x+z)%4),TRIM,"cement")
			if side < 0:
				_asset("house",-x,-85,Vector3(11,8,8),0)
		for z in [-36, 2, 72]:
			_asset("car",side*167.6,z,Vector3(1.9,1.8,4.3),side*0.14)
	for x in [-202,-172,-150,-222]:
		for z in [-63,-33,-2,46,73,99]:
			if rng.randf()<0.72:
				_asset("birch",x,z,Vector3(5,9,5),rng.randf_range(0,TAU),false,-0.15)
			for i in 8:
				_block(Vector3(x+rng.randf_range(-3,3),-0.04,z+rng.randf_range(-2,2)),Vector3(2,0.8,2),Color.WHITE,"weed")
	for x in [-107,-74,-40,41,75,109]:
		_asset("house" if x < 0 else "shed",x,222,Vector3(15,8,10),PI)
	for x in [-36,36]:
		_asset("shed",x,54,Vector3(16,7,11),PI)
	for z in [-34,-1,73]:
		for i in 4:
			_asset("cargo",174+i*3.3,z,Vector3(2.7,2.65,6.1),0,true,0)
	_asset("tower",194,-85,Vector3(8,26,8))
	_asset("station",18,161,Vector3(16,6.8,16),PI*0.5)
	# 铁路与废弃货车。路口保持净空。
	for side: float in [-1,1]:
		_block(Vector3(189+side*0.87,0.058,13),Vector3(0.12,0.1,196),STEEL)
	for i in 245:
		_block(Vector3(189,0.022,-85+i*0.8),Vector3(3.1,0.05,0.25),Color("514235"))
	for z in [-54,-40,-26,64,78]:
		_asset("wagon",189,z,Vector3(3.3,4.1,12),0,true,0.11)


func _lamp(x: float, z: float, direction: float) -> void:
	var p := Vector3(x,ground.sample_height(x,z),z)
	roadside.begin("lamp",p,Vector3(0.21,2.6,0.21))
	_block(p+Vector3.UP*3.9,Vector3(0.115,7.8,0.115),STEEL,"pole")
	_block(p+Vector3.UP*0.38,Vector3(0.24,0.76,0.24),STEEL,"pole")
	_block(p+Vector3(direction,7.79,0),Vector3(2.05,0.1,0.1),STEEL)
	_block(p+Vector3(direction*2,7.72,0),Vector3(0.83,0.2,0.39),STEEL)
	_block(p+Vector3(direction*2,7.6,0),Vector3(0.71,0.05,0.32),Color("ede2c0"))
	roadside.tag = {}


func _infrastructure() -> void:
	var water := MeshInstance3D.new()
	var channel := PlaneMesh.new()
	channel.size = Vector2(601,31)
	var surface := ShaderMaterial.new()
	surface.shader = preload("res://assets/district/river.gdshader")
	channel.material = surface
	water.mesh = channel
	water.position = Vector3(0,-1.95,ground.RIVER_Z)
	add_child(water)
	for side: float in [-1.0,1.0]:
		var x: float = side*ground.OUTER_X
		for edge: float in [-1,1]:
			var p := Vector3(x+edge*5.12,0,ground.RIVER_Z)
			_block(p+Vector3.UP*0.2,Vector3(0.45,0.48,46),TRIM,"cement")
			_collision(p+Vector3.UP*0.61,Vector3(0.45,1.22,46))
			_block(p+Vector3.UP*1.19,Vector3(0.16,0.15,46),STEEL)
			_block(p+Vector3.UP*0.78,Vector3(0.1,0.08,46),STEEL)
			for i in 17:
				_block(p+Vector3(0,0.78,(i-8)*2.85),Vector3(0.13,0.84,0.14),STEEL)
			for i in [-1,1]:
				_block(p+Vector3(0,1.15,i*22.5),Vector3(0.68,2.4,0.7),TRIM,"cement")
		for z in [-125,-103,-60,-28,5,55,92,133,164]:
			_lamp(x+side*5.92,z,-side)
		for z in [-17,-4,10,29]:
			_lamp(side*5.42,z,-side)
		for z in range(-25,32,2):
			if z > -21:
				_block(Vector3(side*5.19,0.048,z),Vector3(0.32,0.11,1.98),TRIM,"cement")
		
		for z in [-57, -15, 16, 57, 87]:
			_lamp(side*218,z,-side)
		# 连接城区和郊外的架空电线。
		for i in 7:
			var px := side*(28+i*23)
			var pole := Vector3(px,ground.sample_height(px,42),42)
			var id := roadside.begin("line",pole,Vector3(0.24,2.6,0.24))
			_block(pole+Vector3.UP*4.5,Vector3(0.2,9,0.2),Color("574334"),"pole")
			_block(pole+Vector3.UP*8.6,Vector3(0.14,0.16,2.6),STEEL)
			roadside.tag = {}
			if i == 6:
				continue
			var end_y: float = ground.sample_height(px+side*23,42)
			for wire: float in [-1,1]:
				for j in 8:
					var a := j/8.0
					var b := (j+1)/8.0
					var start := Vector3(px+side*23*a,lerpf(pole.y,end_y,a)+8.7-sin(a*PI)*1.3,42+wire)
					var end := Vector3(px+side*23*b,lerpf(pole.y,end_y,b)+8.7-sin(b*PI)*1.3,42+wire)
					var diff := end-start
					roadside.tag = {"id":id,"next":id+1,"step":j,"side":wire}
					_place("solid",Transform3D(Basis(Vector3.BACK,atan2(diff.y,diff.x)).scaled_local(Vector3(diff.length(),0.033,0.033)),(end+start)*0.5),STEEL)
					roadside.tag = {}
	for i in 10:
		_block(Vector3(i-4.5,0.012,27.5),Vector3(0.5,0.022,2.8),Color("bbb4a0"))
	# 入口导向牌
	for row in [[-7.5,29.0,"←  VILLAGE"],[7.5,29.0,"DEPOT  →"],[-151.0,-109.0,"NORTH RIDGE"],[151.0,-109.0,"PINE WOOD"]]:
		var p := Vector3(row[0],ground.sample_height(row[0],row[1]),row[1])
		_block(p+Vector3.UP*1.6,Vector3(0.12,3.2,0.12),STEEL)
		_block(p+Vector3.UP*3.1,Vector3(4.8,1.16,0.15),Color("285553"))
		_label(row[2],p+Vector3(0,3.1,0.088),0,0.45)
		_label(row[2].replace("←  VILLAGE","VILLAGE  →").replace("DEPOT  →","←  DEPOT"),p+Vector3(0,3.1,-0.088),PI,0.45)


func _grow() -> void:
	for i in 6800:
		var x := rng.randf_range(-298,298)
		var z := rng.randf_range(-298,298)
		var p := Vector2(x,z)
		if (absf(x)<49 and absf(z)<47) or absf(z-ground.RIVER_Z)<19:
			continue
		if absf(x) < 130 and absf(z-184) < 38:
			continue
		if absf(absf(x)-187) < 59 and absf(z-18)<112:
			continue
		var road: Vector2 = ground.road_distances(x,z)
		if minf(road.x,road.y) < 7.2 or ground.TRIAL.trail_distance(p)<4.5:
			continue
		var occupied := false
		for rect in footprints:
			if rect.has_point(p):
				occupied = true
				break
		if occupied:
			continue
		var height: float = ground.sample_height(x,z)
		if height < -1.3:
			continue
		var yaw := rng.randf_range(0,TAU)
		var forest := z < -158 and x > 0
		if i < 2200 and (forest or rng.randf() < 0.33):
			var h := rng.randf_range(5,13) * (1.22 if forest else 1.0)
			if i%13 == 0:
				_asset("birch",x,z,Vector3(h*0.58,h,h*0.6),yaw,false,-0.15)
			else:
				_block(Vector3(x,height-0.2,z),Vector3.ONE*h,Color.WHITE,"fir",yaw)
			tree_count += 1
		else:
			_block(Vector3(x,height-0.06,z),Vector3(rng.randf_range(1.4,4),rng.randf_range(0.4,1.0),2.0),Color.WHITE,"weed",yaw)





# 每个树干只占一个区域形状，倒下时单独更新对应的 MultiMesh 实例。
func _contact(_rid: RID, body: Node3D, _body_shape: int, index: int) -> void:
	if fallen.has(index):
		return
	var away: Vector3 = trunks.get_child(index).global_position - body.global_position
	away.y = 0
	var axis := Vector3.UP.cross(away).normalized() if away.length_squared()>0.001 else Vector3.RIGHT
	var tween := create_tween()
	fallen[index] = tween
	tween.tween_method(_tip.bind(index,axis),0.0,1.0,1.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _tip(progress: float, index: int, axis: Vector3) -> void:
	var info: Array = forest_instances[index]
	var pose: Transform3D = info[2]
	var pivot: Vector3 = info[3]
	var turn := Basis(axis,progress*1.5).scaled(Vector3.ONE*(1.0-0.999*smoothstep(0.74,1.0,progress)))
	pose.origin = pivot + turn*(pose.origin-pivot)
	pose.basis = turn*pose.basis
	info[0].set_instance_transform(info[1],pose)


func _restore_forest() -> void:
	for index in fallen:
		var tween: Tween = fallen[index]
		if tween.is_valid():
			tween.kill()
		var info: Array = forest_instances[index]
		info[0].set_instance_transform(info[1],info[2])
	fallen.clear()

