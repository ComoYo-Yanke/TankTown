extends Node3D
## 贴合地形的焦痕与隆起边缘。只保留近期印迹，不改变车辆碰撞。
const SIDES := 36
const RADII := [0.0,0.24,0.43,0.53,0.61,0.76,1.0]
const LIFT := [0.0,0.008,0.041,0.105,0.075,0.015,0.0]
const SHADE := [0.1,0.17,0.32,0.91,0.74,0.47,0.28]
const OPACITY := [1.0,1.0,1.0,1.0,0.97,0.72,0.0]
var marks: Array[MeshInstance3D] = []
var material := ShaderMaterial.new()
var rng := RandomNumberGenerator.new()
@onready var terrain = get_parent()


func _ready() -> void:
	name = "CraterField"
	terrain.get_parent().range_reset.connect(clear)
	material.shader = preload("res://assets/terrain/crater.gdshader")


func clear() -> void:
	for mark in marks:
		mark.queue_free()
	marks.clear()


func stamp(point: Vector3) -> void:
	var h: float = terrain.surface_y(point.x,point.z)
	if absf(h-point.y)>0.36 or (h < -1.91 and absf(point.z-terrain.RIVER_Z)<16): return
	var limit: int = [16,36,64][get_viewport().get_meta("fx_level",1)]
	var d: Vector2 = terrain.road_distances(point.x,point.z)
	var road := minf(d.x,d.y)<5.1
	var tint := Color("625d57") if road else Color("825332")
	var radius := rng.randf_range(1.03,1.38)
	var mark := MeshInstance3D.new()
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mark.position = Vector3(point.x,h,point.z)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(material)
	for i in SIDES:
		var angle := TAU*i/SIDES
		var radial := Vector2.from_angle(angle)*rng.randf_range(0.90,1.1)
		for j in RADII.size():
			var v: Vector2 = radial*radius*RADII[j]*rng.randf_range(0.96,1.04)
			var y: float = terrain.surface_y(point.x+v.x,point.z+v.y)-h
			var amount: float = SHADE[j]*rng.randf_range(0.69,1.23)
			surface.set_color(Color(tint.srgb_to_linear()*amount,OPACITY[j]))
			surface.add_vertex(Vector3(v.x,y+0.017+LIFT[j]*rng.randf_range(0.73,1.32),v.y))
	for i in SIDES:
		for j in RADII.size()-1:
			var a := i*RADII.size()+j
			var b := ((i+1)%SIDES)*RADII.size()+j
			for index in [a,b+1,a+1]:
				surface.add_index(index)
			if j!=0:
				for index in [a,b,b+1]:
					surface.add_index(index)
	_chips(surface,point,radius,tint)
	surface.generate_normals()
	mark.mesh = surface.commit()
	add_child(mark)
	marks.append(mark)
	while marks.size()>limit:
		marks.pop_front().queue_free()


func _chips(surface: SurfaceTool,point: Vector3,radius: float,tint: Color) -> void:
	for i in 32:
		var direction := Vector2.from_angle(rng.randf()*TAU)
		var p := direction*radius*rng.randf_range(0.59,1.08)
		var size := rng.randf_range(0.023,0.085)
		var center := Vector3(p.x,terrain.surface_y(point.x+p.x,point.z+p.y)-terrain.surface_y(point.x,point.z)+0.018,p.y)
		var start := SIDES*RADII.size()+i*4
		var axis := Vector3(direction.x,0,direction.y)*size
		var side := axis.cross(Vector3.UP)*0.67
		var color := tint.srgb_to_linear()*rng.randf_range(0.55,1.46)
		for v in [center-axis, center+axis+side, center+axis-side, center+Vector3.UP*size*1.35]:
			surface.set_color(Color(color,1.0))
			surface.add_vertex(v)
		for idx in [0,1,3,1,2,3,2,0,3]:
			surface.add_index(start+idx)
