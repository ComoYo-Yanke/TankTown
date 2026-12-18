extends RefCounted

static var _fir: ArrayMesh

static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color.srgb_to_linear())
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


static func _finish(st: SurfaceTool) -> ArrayMesh:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.95
	st.set_material(mat)
	st.generate_normals()
	return st.commit()


static func fir() -> ArrayMesh:
	if _fir:
		return _fir
	var rng := RandomNumberGenerator.new()
	rng.seed = 648
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var a := Vector3.RIGHT.rotated(Vector3.UP,i*TAU/8)*0.023
		var b := a.rotated(Vector3.UP,TAU/8)
		_triangle(st,b,a,Vector3.UP*0.97,Color("614936"))
	for i in 96:
		var t := i/96.0
		var base := Vector3.UP*(0.22+t*0.78)
		var dir := Vector3.RIGHT.rotated(Vector3.UP,i*2.4)
		var side := dir.cross(Vector3.UP)
		var radius := (0.21-0.18*t)*rng.randf_range(0.69,1.12)
		var tint := Color("20392f").lerp(Color("68804c"),rng.randf_range(0.0,0.5)+t*0.4)
		for j in 5:
			var u := (j-2)*0.17
			var tip := base+(dir*rng.randf_range(0.8,1.13)+side*u-Vector3.UP*rng.randf_range(0.22,0.65))*radius
			var width := side*radius*0.23
			var root := base+(dir*0.25+side*u)*radius
			_triangle(st,root-width,tip,root+width,tint)
			_triangle(st,base+Vector3.UP*0.055,root-width,root+width,tint.darkened(0.12))
	_fir = _finish(st)
	return _fir


static func grass() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 899
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 32:
		var dir := Vector3.RIGHT.rotated(Vector3.UP,rng.randf_range(0,TAU))
		var p := dir*rng.randf_range(0,0.38)
		var w := dir.cross(Vector3.UP)*0.019
		_triangle(st,p-w,p+w,p+dir*0.15+Vector3.UP*rng.randf_range(0.2,0.64),Color("606332").lerp(Color("b9a567"),rng.randf()))
	return _finish(st)

