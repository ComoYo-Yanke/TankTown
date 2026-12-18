extends Node3D
## 每轮从三条公路各抽一处故障点，可自行选择处理顺序。
const SITES := [
	["西村公路",Vector2(-92,36),PI/2],["西桥南口",Vector2(-160,-95),0.0],
	["南郊公路",Vector2(0,85),0.0],["农场东路",Vector2(68,184),PI/2],
	["厂区入口",Vector2(101,36),PI/2],["东桥南口",Vector2(160,-84),0.0]
]
const TYPES := ["倒木","散落货箱","施工路障"]
const HOLD_TIME := 1.6
const RANGE := 10.0
var sites: Array[int] = []
var cleared: Array[bool] = []
var markers: Array[StandardMaterial3D] = []
var obstacles: Array[StaticBody3D] = []
var types := [0,1,2]
var active := false
var nearest := -1
var progress := 0.0
var distance := INF
var clock := 0.0
var flash_time := 0.0
var last_layout := -1
@onready var vehicle := $"../Tank" as CharacterBody3D


func _ready() -> void:
	get_parent().range_reset.connect(cancel)


func cancel() -> void:
	active = false
	for node in get_children():
		remove_child(node)
		node.queue_free()
	sites.clear()
	cleared.clear()
	markers.clear()
	obstacles.clear()
	progress = 0.0
	flash_time = 0.0
	nearest = -1
	distance = INF


func start() -> void:
	cancel()
	var pos := Vector2(vehicle.position.x,vehicle.position.z)
	var options: Array[int] = []
	for layout in 8:
		var ok := layout!=last_layout
		for i in 3:
			var slot := 2*i+((layout>>i)&1)
			if pos.distance_to(SITES[slot][1])<15:
				ok = false
		if ok:
			options.append(layout)
	last_layout = options.pick_random()
	types.shuffle()
	for i in 3:
		var slot := 2*i+((last_layout>>i)&1)
		sites.append(slot)
		cleared.append(false)
		_build_site(i)
	active = true
	_select()


func location(i: int) -> Vector2:
	return SITES[sites[i]][1]


func _select() -> void:
	var p := Vector2(vehicle.position.x,vehicle.position.z)
	var next := -1
	distance = INF
	for i in sites.size():
		if cleared[i]:
			continue
		var d := p.distance_to(location(i))
		if d<distance:
			next = i
			distance = d
	if nearest!=next:
		progress = 0.0
	nearest = next


func _physics_process(delta: float) -> void:
	if not active:
		return
	clock += delta
	flash_time = maxf(0,flash_time-delta)
	_select()
	for i in markers.size():
		markers[i].emission_energy_multiplier = 1.4 if cleared[i] else 1.8+1.6*sin(clock*7.0)
	if nearest<0:
		return
	if distance>RANGE or vehicle.velocity.length()>0.2 or not Input.is_action_pressed("clear_road"):
		progress = 0.0
		return
	flash_time = 0.0
	progress += delta/HOLD_TIME
	if progress>=1.0:
		_clear_site(nearest)


func _clear_site(i: int) -> void:
	cleared[i] = true
	flash_time = 2.0
	var load_body := obstacles[i]
	load_body.collision_layer = 0
	markers[i].emission = Color("36f6aa")
	markers[i].albedo_color = Color("36f6aa")
	var tween := load_body.create_tween()
	tween.tween_property(load_body,"scale",Vector3.ONE*0.01,0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(load_body.hide)
	_select()


func _material(color: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	mat.roughness = 0.87
	return mat


func _box(parent: Node3D,p: Vector3,size: Vector3,mat: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = mat
	node.mesh = mesh
	node.position = p
	parent.add_child(node)
	return node


func _build_site(i: int) -> void:
	var site := Node3D.new()
	add_child(site)
	var point := location(i)
	site.position = Vector3(point.x,0,point.y)
	site.rotation.y = SITES[sites[i]][2]
	var dark := _material("313739")
	var paint := _material("e59326")
	var white := _material("e9e1d1")
	var lamp := _material("ffad22")
	lamp.emission_enabled = true
	lamp.emission = Color("ff810b")
	markers.append(lamp)
	for side in [-4.55,4.55]:
		_box(site,Vector3(side,0.12,0),Vector3(0.78,0.24,0.78),dark)
		_box(site,Vector3(side,1.17,0),Vector3(0.21,2.34,0.21),paint)
		_box(site,Vector3(side,1.65,0),Vector3(0.95,0.95,0.16),dark).rotation.z = PI/4
		_box(site,Vector3(side,2.53,0),Vector3(0.36,0.35,0.36),lamp)
		for face in [-1,1]:
			var label := Label3D.new()
			label.text = str(i+1)
			label.pixel_size = 0.012
			label.font_size = 58
			label.modulate = Color("ffbf58")
			label.outline_size = 0
			label.position = Vector3(side,1.65,face*0.132)
			site.add_child(label)
			label.rotation.y = 0.0 if face==1 else PI
	var body := StaticBody3D.new()
	site.add_child(body)
	obstacles.append(body)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(8.1,1.34,1.42)
	cs.shape = box
	cs.position.y = 0.67
	body.add_child(cs)
	match types[i]:
		0:
			var bark := _material("62402c")
			var cut := _material("bd9363")
			for j in 3:
				var log_node := MeshInstance3D.new()
				var trunk := CylinderMesh.new()
				trunk.height = 8.0-j*0.36
				trunk.top_radius = 0.36
				trunk.bottom_radius = 0.42
				trunk.material = bark
				log_node.mesh = trunk
				log_node.rotation.z = PI/2
				log_node.position = Vector3(0,1.04 if j==2 else 0.4,0 if j==2 else j*0.8-0.4)
				body.add_child(log_node)
				for end in [-1,1]:
					var cap := MeshInstance3D.new()
					var disk := CylinderMesh.new()
					disk.height = 0.02
					disk.top_radius = 0.33
					disk.bottom_radius = 0.33
					disk.material = cut
					cap.mesh = disk
					cap.position.y = end*trunk.height*0.5
					log_node.add_child(cap)
		1:
			var timber := _material("936639")
			var rim := _material("c99e69")
			for j in 6:
				var crate := Node3D.new()
				body.add_child(crate)
				crate.position = Vector3((j-2.5)*1.37,0.65,0.08 if j%2 else -0.08)
				crate.rotation.y = sin(j*12.4)*0.16
				_box(crate,Vector3.ZERO,Vector3.ONE*1.29,timber)
				for face in [-1,1]:
					_box(crate,Vector3(0,0,face*0.65),Vector3(1.68,0.12,0.05),rim).rotation.z = PI/4
					_box(crate,Vector3(face*0.55,0,0),Vector3(0.14,1.36,1.36),rim)
		2:
			for j in 4:
				var x := (j-1.5)*2.05
				_box(body,Vector3(x,0.22,0),Vector3(1.98,0.44,1.25),dark)
				_box(body,Vector3(x,0.86,0),Vector3(1.98,0.9,0.64),paint)
				for k in [-1,0,1]:
					_box(body,Vector3(x+k*0.56,0.86,0),Vector3(0.25,0.86,0.66),white).rotation.z = -0.42


