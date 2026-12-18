extends Node3D
## T 进入南郊计时赛，起步才开始计时。门柱与地图使用同一组坐标。
const START := Vector2(0,135)
const GATES := [
	Vector2(0,103), Vector2(32,91), Vector2(68,86), Vector2(102,63),
	Vector2(121,36), Vector2(160,36), Vector2(160,-24), Vector2(160,-90),
	Vector2(160,-140), Vector2(160,-183)
]
const NAMES := ["南郊公路","草坡","干沟","坡顶","东郊路口","厂区转角","仓库街","河堤","东桥","北岸松林"]
var record_path := "user://pine_run.cfg"
const ACTIVE := Color("ffb437")
var active := false
var index := 0
var elapsed := 0.0
var best := 0.0
var running := false
var flags: Array[StandardMaterial3D] = []
var gates: Array[Node3D] = []
var previous: Vector2
@onready var player := $"../Tank" as CharacterBody3D
@onready var ground := $"../Ground"


static func trail_distance(p: Vector2) -> float:
	if p.x < -7 or p.x>130 or p.y<29 or p.y>110:
		return 8.0
	var d := 8.0
	for i in 4:
		var nearest := Geometry2D.get_closest_point_to_segment(p,GATES[i],GATES[i+1])
		d = minf(d,p.distance_to(nearest))
	return d


func _ready() -> void:
	var record := ConfigFile.new()
	if record.load(record_path)==OK:
		best = record.get_value("pine","time",0.0)
	get_parent().range_reset.connect(cancel)
	visible = false


func start() -> void:
	if gates.is_empty():
		for n in GATES.size():
			_build_gate(n)
	active = true
	visible = true
	index = 0
	elapsed = 0.0
	running = false
	previous = START
	player.reset_state(Vector3(START.x,ground.sample_height(START.x,START.y),START.y),0)
	$"../CameraRig".snap_to_target()
	_refresh()


func cancel() -> void:
	active = false
	running = false
	visible = false


func _refresh() -> void:
	for n in gates.size():
		flags[n].albedo_color = ACTIVE if n==index else (Color("50c399") if n<index else Color("627c83"))
		gates[n].visible = n>=index-1 and n<=index+2


func _physics_process(dt: float) -> void:
	if not active or index==GATES.size():
		return
	var p := Vector2(player.position.x,player.position.z)
	if not running:
		running = p.distance_to(START)>0.08
	if running:
		elapsed += dt
	var dir := direction(index)
	var centre: Vector2 = GATES[index]
	var d0 := (previous-centre).dot(dir)
	var d1 := (p-centre).dot(dir)
	if d0<0.0 and d1>=0.0:
		var cross_point := previous.lerp(p,-d0/(d1-d0))
		if cross_point.distance_to(centre)<=half_width(index):
			index += 1
			_refresh()
			if index==GATES.size():
				running = false
				if best<=0 or elapsed<best:
					best = elapsed
					var record := ConfigFile.new()
					record.set_value("pine","time",best)
					if record.save(record_path)!=OK:
						push_warning("本次最佳成绩仅在当前游戏中保留")
	previous = p


func direction(n: int) -> Vector2:
	var from: Vector2 = START if n==0 else GATES[n-1]
	return from.direction_to(GATES[n])


func half_width(n: int) -> float:
	return 4.6 if n>=6 or n==0 else 6.5


func _piece(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	var part := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	part.mesh = box
	part.position = pos
	parent.add_child(part)


func _build_gate(n: int) -> void:
	var gate := Node3D.new()
	gates.append(gate)
	add_child(gate)
	var color := StandardMaterial3D.new()
	color.roughness = 0.73
	flags.append(color)
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color("18272a")
	var dir := direction(n)
	var across := Vector2(-dir.y,dir.x)
	for sign_value in [-1.0,1.0]:
		var p: Vector2 = GATES[n]+across*half_width(n)*sign_value
		var post := Node3D.new()
		gate.add_child(post)
		post.position = Vector3(p.x,ground.sample_height(p.x,p.y),p.y)
		post.rotation.y = atan2(-dir.x,-dir.y)
		_piece(post,Vector3(0,2.25,0),Vector3(0.12,4.6,0.12),dark)
		_piece(post,Vector3(0,3.25,0),Vector3(1.04,2.55,0.15),color)
		for h in [0.4,0.9,1.4]:
			_piece(post,Vector3(0,h,0),Vector3(0.21,0.24,0.21),color)
		for h in [2.24,4.23]:
			_piece(post,Vector3(0,h,0),Vector3(1.06,0.09,0.17),dark)
		var label := Label3D.new()
		label.text = "%02d" % (n+1)
		label.pixel_size = 0.009
		label.font_size = 68
		label.outline_size = 0
		label.modulate = Color("101d21")
		label.position = Vector3(0,3.25,0.09)
		post.add_child(label)



