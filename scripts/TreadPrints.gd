extends MultiMeshInstance3D
## 所有车辆共用一组有限长车辙。使用世界空间基向量，使印迹跟随横坡。
const LIMIT := 4096
const STEP := 0.32
var cursor := 0
var count := 0
var last := {}
@onready var terrain := get_parent()


func _ready() -> void:
	name = "TreadPrints"
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/terrain/treads.gdshader")
	plane.material = mat
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = plane
	multimesh.instance_count = LIMIT
	multimesh.visible_instance_count = 0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-310,-12,-310),Vector3(620,90,620))
	terrain.get_parent().range_reset.connect(clear)


func clear() -> void:
	last.clear()
	cursor = 0
	count = 0
	multimesh.visible_instance_count = 0


func stamp(vehicle: Node3D) -> void:
	var id := vehicle.get_instance_id()
	var transform_now := vehicle.global_transform
	var prev: Transform3D = last.get(id,transform_now)
	var dist := transform_now.origin.distance_to(prev.origin)
	if not last.has(id) or dist>3.0:
		last[id] = transform_now
		return
	if dist<STEP and prev.basis.x.distance_to(transform_now.basis.x)*1.2<STEP:
		return
	last[id] = transform_now
	var max_count: int = [1024,2560,LIMIT][int(get_viewport().get_meta("fx_level",1))]
	for side in [-1.2,1.2]:
		var a := prev*Vector3(side,0,0)
		var b := transform_now*Vector3(side,0,0)
		var p := (a+b)*0.5
		p.y = terrain.surface_y(p.x,p.z)+0.024
		if p.y < -1.90 and absf(p.z-terrain.RIVER_Z)<16: continue
		var d: Vector2 = terrain.road_distances(p.x,p.z)
		var slope: Vector2 = terrain.get_slope(p.x,p.z)
		var up := Vector3(-slope.x,1,-slope.y).normalized()
		var right := up.cross(transform_now.basis.z).normalized()
		var along := right.cross(up)
		var length := absf((b-a).dot(along))
		if length<0.035: continue
		var pose := Transform3D(Basis(right*0.58,up,along*(length+0.035)),p)
		cursor %= max_count
		multimesh.set_instance_transform(cursor,pose)
		multimesh.set_instance_custom_data(cursor,Color(0.28 if minf(d.x,d.y)<5.0 else 0.63,0,0))
		cursor += 1
		count = mini(count+1,max_count)
	multimesh.visible_instance_count = count

