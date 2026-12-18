extends Area3D
## 一个触发区管理全图路侧物件。动画只改动对应的合批实例。
const METAL := preload("res://assets/audio/metal_bong.wav")
const CRUSH := preload("res://assets/audio/metal_thud_alt.wav")
const GLASS := preload("res://assets/audio/metal_clink.wav")
const WOOD := preload("res://assets/audio/tree_crush.ogg")
var props := []
var tag := {}
var broken := {}
var terrain: Node

func setup(ground: Node) -> void:
	terrain = ground
	name = "Roadside"
	collision_layer = 0
	collision_mask = 2
	body_shape_entered.connect(_touch)
	ground.get_parent().range_reset.connect(reset)


func begin(kind: String,p: Vector3,size: Vector3,yaw:=0.0) -> int:
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position = p+Vector3.UP*size.y*0.5
	cs.rotation.y = yaw
	add_child(cs)
	var id := props.size()
	props.append({"kind":kind,"p":p,"parts":[],"wires":[],"rot":Basis.IDENTITY})
	tag = {"id":id}
	return id


func bind_piece(info: Dictionary,batch: MultiMesh,index: int,offset: Vector3,original: Transform3D) -> void:
	if info.is_empty(): return
	var part := [batch,index,original,offset,original]
	var item: Dictionary = props[info.id]
	if info.has("next"):
		var wire := [part,info]
		item.wires.append(wire)
		props[info.next].wires.append(wire)
	else:
		item.parts.append(part)


func _touch(_rid: RID,body: Node3D,_shape: int,index: int) -> void:
	if broken.has(index) or not body is CharacterBody3D: return
	var prop: Dictionary = props[index]
	var dir: Vector3 = body.get_real_velocity()
	dir.y = 0
	if dir.length_squared()<0.01:
		dir = prop.p-body.global_position
		dir.y = 0
	if dir.length_squared()<0.001: dir = -body.global_basis.z
	dir = dir.normalized()
	var car: bool = prop.kind=="car"
	var anim := create_tween()
	broken[index] = anim
	_sound(prop.p,CRUSH if car else (WOOD if prop.kind=="line" else METAL),0.75 if car else 0.86)
	if car:
		anim.tween_method(_deform.bind(index,dir),0.0,1.0,0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		anim.tween_method(_deform.bind(index,dir),0.0,1.0,0.86).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		anim.tween_callback(_sound.bind(prop.p+dir*6.0,GLASS if prop.kind=="lamp" else CRUSH,0.81))
		anim.tween_method(_deform.bind(index,dir),1.0,0.965,0.1)
		anim.tween_method(_deform.bind(index,dir),0.965,1.0,0.15)


func _deform(t: float,id: int,dir: Vector3) -> void:
	var item: Dictionary = props[id]
	var rot: Basis
	if item.kind=="car":
		rot = Basis.from_scale(Vector3(1+0.09*t,1-0.84*t,1+0.035*t))
		rot.y += dir*0.13*t
	else:
		var length := 8.7 if item.kind=="line" else 7.8
		var end: Vector3 = item.p+dir*length
		var rise: float = terrain.surface_y(end.x,end.z)-item.p.y
		rot = Basis(Vector3.UP.cross(dir).normalized(),t*(PI/2-atan2(rise+0.14,length)))
		# 横臂随倒伏转向地面切线，避免插入地面。
		var arm := Vector3.BACK if item.kind=="line" else Vector3.RIGHT
		var roll := wrapf(arm.signed_angle_to(Vector3.UP.cross(dir),Vector3.UP),-PI/2,PI/2)
		rot = rot*Basis(Vector3.UP,roll*t)
	item.rot = rot
	for part in item.parts:
		var pose: Transform3D = part[2]
		var pivot: Vector3 = item.p-part[3]
		pose.origin = pivot + rot*(pose.origin-pivot)
		pose.basis = rot*pose.basis
		_write(part,pose)
	for wire in item.wires:
		_update_wire(wire)


func _update_wire(wire: Array) -> void:
	var info: Dictionary = wire[1]
	var a: Dictionary = props[info.id]
	var b: Dictionary = props[info.next]
	var tip := Vector3(0,8.7,info.side)
	var first: Vector3 = a.p+a.rot*tip
	var last: Vector3 = b.p+b.rot*tip
	var ends := []
	for k in [info.step,info.step+1]:
		var f: float = k/8.0
		var point := first.lerp(last,f)-Vector3.UP*1.3*sin(f*PI)
		point.y = maxf(point.y,terrain.surface_y(point.x,point.z)+0.04)
		ends.append(point)
	var span: Vector3 = ends[1]-ends[0]
	var basis := Basis(Quaternion(Vector3.RIGHT,span.normalized())).scaled_local(Vector3(span.length(),0.033,0.033))
	var slot: Array = wire[0]
	_write(slot,Transform3D(basis,(ends[0]+ends[1])*0.5-slot[3]))


func _write(part: Array,pose: Transform3D) -> void:
	part[4] = pose
	part[0].set_instance_transform(part[1],pose)


func _sound(p: Vector3,sample: AudioStream,pitch: float) -> void:
	var source := AudioStreamPlayer3D.new()
	source.stream = sample
	source.position = p+Vector3.UP*0.45
	source.pitch_scale = pitch
	source.volume_db = -5
	source.unit_size = 9
	source.max_db = -4
	if AudioServer.get_bus_index("impacts")>=0: source.bus = "impacts"
	add_child(source)
	source.finished.connect(source.queue_free)
	source.play()


func reset() -> void:
	for id in broken:
		var tween: Tween = broken[id]
		if tween.is_valid(): tween.kill()
		var prop: Dictionary = props[id]
		prop.rot = Basis.IDENTITY
		for part in prop.parts:
			_write(part,part[2])
		for wire in prop.wires:
			var slot: Array = wire[0]
			_write(slot,slot[2])
	broken.clear()
	for child in get_children():
		if child is AudioStreamPlayer3D:
			child.stop()
			child.queue_free()


