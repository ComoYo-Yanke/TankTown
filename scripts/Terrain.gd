extends StaticBody3D
## 600 米城区、河谷与外环。路网距离同时驱动地形整平、路面着色和植被避让。
const HALF_EXTENT := 300.0
const GRID := 601
const SPACING: float = 1.0
const FLAT_HALF_X: float = 48.0
const FLAT_HALF_Z: float = 46.0
const BLEND_WIDTH: float = 18.0

const TREE_SCENE: PackedScene = preload("res://scenes/Tree.tscn")
const TERRAIN_SHADER: Shader = preload("res://assets/terrain/terrain.gdshader")

## 丘陵：(中心 x, 中心 z, 高度 m, 半径 m)
const HILLS := [
	Vector4(78.0, -18.0, 6.5, 24.0),
	Vector4(-80.0, -15.0, 6.0, 24.0),
	Vector4(-45.0, -88.0, 9.0, 28.0),
	Vector4(42.0, -92.0, 8.0, 26.0),
	Vector4(-5.0, -112.0, 5.0, 20.0),
	Vector4(108.0, -78.0, 7.0, 24.0),
	Vector4(-112.0, -72.0, 6.5, 24.0),
	Vector4(20.0, 106.0, 4.5, 22.0),
	Vector4(104.0, 104.0, 5.5, 24.0),
	Vector4(-108.0, 108.0, 5.0, 22.0),
]
## 沟壑：(起点 x, 起点 z, 终点 x, 终点 z, 深度 m, 半宽 m)
const DITCHES := [
	[50.0, 72.0, 92.0, 108.0, 2.4, 9.6],
	[-52.0, 72.0, -96.0, 100.0, 2.2, 9.6],
	[-58.0, -52.0, -98.0, -44.0, 1.8, 8.4],
]
## 树木位置（都在市中心平整区之外：草地、坡地与沟壑边缘）
const TREE_POSITIONS := [
	Vector2(56, 26), Vector2(64, 34), Vector2(72, 42), Vector2(56, 58), Vector2(74, 60), Vector2(88, 44), Vector2(92, 30), Vector2(104, 20),
	Vector2(64, -12), Vector2(72, -6), Vector2(86, -8), Vector2(92, -24), Vector2(68, -30), Vector2(82, -36),
	Vector2(96, -52), Vector2(88, -64), Vector2(102, -62), Vector2(114, -56), Vector2(84, -80), Vector2(66, -76), Vector2(58, -88), Vector2(94, -92),
	Vector2(24, -64), Vector2(38, -70), Vector2(12, -72), Vector2(-10, -78), Vector2(-24, -68), Vector2(-36, -76),
	Vector2(-58, -30), Vector2(-66, -38), Vector2(-62, -58), Vector2(-78, -64), Vector2(-94, -52), Vector2(-104, -38), Vector2(-74, -36),
	Vector2(-58, 24), Vector2(-66, 32), Vector2(-62, 50), Vector2(-76, 44), Vector2(-64, 64), Vector2(-40, 64), Vector2(-34, 76), Vector2(-58, 84), Vector2(-80, 80), Vector2(-96, 60),
	Vector2(74, 62), Vector2(84, 74), Vector2(94, 86), Vector2(106, 78), Vector2(112, 94), Vector2(68, 94), Vector2(86, 98),
	Vector2(12, 62), Vector2(28, 66), Vector2(-10, 66), Vector2(4, 76),
]

# 横纵道路中心线的距离分别储存在顶点色 R、G，16 米外截断。
const TRIAL := preload("res://scripts/Trial.gd")
const ROAD_RANGE := 16.0
const RIVER_Z := -140.0
const OUTER_X := 160.0
var _roads := PackedColorArray()
var _noise := FastNoiseLite.new()
var _heights: PackedFloat32Array
var _spawned_trees: int = 0


var craters := preload("res://scripts/CraterField.gd").new()
var tracks := preload("res://scripts/TreadPrints.gd").new()


func _ready() -> void:
	add_child(tracks)
	add_child(craters)
	add_to_group("terrain")
	collision_layer = 1
	collision_mask = 0
	_noise.seed = 712
	_noise.frequency = 0.012
	_noise.fractal_octaves = 3
	_generate_heights()
	_build_collision()
	_build_mesh()
	_build_borders()
	_spawn_trees()


# ---------------------------------------------------------------------------
# 高度函数与采样
# ---------------------------------------------------------------------------

func _flat_mask(x: float, z: float) -> float:
	var dx := maxf(absf(x) - FLAT_HALF_X, 0.0)
	var dz := maxf(absf(z) - FLAT_HALF_Z, 0.0)
	if dx <= 0.0 and dz <= 0.0:
		return 0.0
	return smoothstep(0.0, BLEND_WIDTH, sqrt(dx * dx + dz * dz))


func _segment_distance(px: float, pz: float, ax: float, az: float, bx: float, bz: float) -> float:
	var abx := bx - ax
	var abz := bz - az
	var t := ((px - ax) * abx + (pz - az) * abz) / (abx * abx + abz * abz)
	t = clampf(t, 0.0, 1.0)
	var cx := ax + abx * t
	var cz := az + abz * t
	return sqrt((px - cx) * (px - cx) + (pz - cz) * (pz - cz))


## 解析高度函数：市中心为 0；外围为丘陵 + 起伏 + 沟壑，再乘以平坦过渡遮罩。
func _height_analytic(x: float, z: float) -> float:
	var mask := _flat_mask(x, z)
	if mask <= 0.0:
		return 0.0
	var h := 0.0
	for hill in HILLS:
		var dx: float = x - float(hill.x)
		var dz: float = z - float(hill.y)
		var r: float = float(hill.w)
		h += hill.z * exp(-(dx * dx + dz * dz) / (r * r) * 1.3)
	# 柔和起伏（缓坡）
	h += 0.55 * sin(x * 0.06 + 0.7) * cos(z * 0.055 - 0.4) + 0.35 * sin((x + z) * 0.09)
	# 干燥沟壑：在沟底和岸顶平滑收坡，避免整条履带被两端顶起
	for d in DITCHES:
		var dist := _segment_distance(x, z, float(d[0]), float(d[1]), float(d[2]), float(d[3]))
		var half_width: float = float(d[5])
		if dist < half_width:
			var t := dist / half_width
			var profile := t*t*t*(10.0+t*(6.0*t-15.0))
			h -= float(d[4]) * (1.0-profile)
	return h * mask


## 只计算最近的水平、垂直线段，路口不绘制中心标线。
func road_distances(x: float, z: float) -> Vector2:
	var ax := absf(x)
	var vertical := maxf(absf(ax - OUTER_X), maxf(-190.0 - z, z - 184.0))
	var horizontal := maxf(minf(absf(z + 190.0), absf(z - 184.0)), ax - OUTER_X)
	vertical = minf(vertical, maxf(ax, maxf(-20.0 - z, z - 184.0)))
	horizontal = minf(horizontal, maxf(absf(z - 36.0), ax - 212.0))
	vertical = minf(vertical, maxf(absf(ax - 22.0), absf(z) - 36.0))
	horizontal = minf(horizontal, maxf(absf(z + 36.0), ax - 22.0))
	vertical = minf(vertical, maxf(absf(ax - 212.0), maxf(-72.0 - z, z - 108.0)))
	horizontal = minf(horizontal, maxf(absf(ax - 186.0) - 26.0, minf(absf(z + 72.0), absf(z - 108.0))))
	return Vector2(horizontal, vertical)


func _landscape(x: float, z: float, road: float) -> float:
	var ax := absf(x)
	var az := absf(z)
	var edge := maxf(ax, az)
	var river := absf(z - RIVER_Z)
	if river < 22.0:
		# 平缓的河床可以驶出，两座桥的桥面与两岸公路齐平。
		return -3.8 * (1.0 - smoothstep(8.0, 22.0, river)) * smoothstep(5.0, 10.0, absf(ax - OUTER_X))
	if road <= 5.5 or (ax <= FLAT_HALF_X and az <= FLAT_HALF_Z):
		return 0.0
	var h := 0.0
	if edge < 145.0:
		h = _height_analytic(x, z) * (1.0 - smoothstep(116.0, 145.0, edge))
	if edge > 112.0:
		var ridge := smoothstep(210.0, 296.0, edge)
		var n := _noise.get_noise_2d(x, z)
		h += (n * 4.0 + ridge * (16.0 + n * 18.0)) * smoothstep(112.0, 150.0, edge)
		if z < -195.0 and x < -40.0:
			h += smoothstep(195.0, 265.0, -z) * (14.0 + 9.0 * n)
	# 两侧镇区与南部田地为平地，给建筑连续的基础。
	var town := maxf(absf(ax - 187.0) - 57.0, absf(z - 18.0) - 110.0)
	var field := maxf(ax - 127.0, absf(z - 187.0) - 42.0)
	var pad := minf(maxf(ax-19.0, absf(z+55.0)-7.0), maxf(absf(ax-36.0)-9.0, absf(z-54.0)-6.0))
	h *= smoothstep(0.0, 18.0, minf(town, field)) * smoothstep(0.0, 9.0, pad)
	return h * smoothstep(0.0, 14.0, river - 22.0) * smoothstep(5.5, 15.0, road)


func _generate_heights() -> void:
	_heights.resize(GRID * GRID)
	_roads.resize(GRID * GRID)
	for iz in GRID:
		var z := iz - HALF_EXTENT
		for ix in GRID:
			var x := ix - HALF_EXTENT
			var d := road_distances(x, z)
			var i := iz * GRID + ix
			_heights[i] = _landscape(x, z, minf(d.x, d.y))
			_roads[i] = Color(minf(d.x / ROAD_RANGE, 1.0), minf(d.y / ROAD_RANGE, 1.0), TRIAL.trail_distance(Vector2(x,z))/8.0)


## 双线性采样地形高度（与碰撞高度场一致），单位：米。
func surface_y(x: float,z: float) -> float:
	# 印迹采样渲染三角形，而非四个顶点双线性平均值。
	var fx := clampf(x+HALF_EXTENT,0,GRID-1.001)
	var fz := clampf(z+HALF_EXTENT,0,GRID-1.001)
	var i := floori(fz)*GRID+floori(fx)
	var a := fx-floorf(fx)
	var b := fz-floorf(fz)
	if a+b<=1.0:
		return _heights[i]*(1.0-a-b)+_heights[i+1]*a+_heights[i+GRID]*b
	return _heights[i+GRID+1]*(a+b-1.0)+_heights[i+1]*(1.0-b)+_heights[i+GRID]*(1.0-a)


func sample_height(x: float, z: float) -> float:
	if _heights.is_empty():
		var d := road_distances(x, z)
		return _landscape(x, z, minf(d.x, d.y))
	var n := GRID
	var fx := clampf((x + HALF_EXTENT) / SPACING, 0.0, float(n - 1) - 0.0001)
	var fz := clampf((z + HALF_EXTENT) / SPACING, 0.0, float(n - 1) - 0.0001)
	var ix := int(floor(fx))
	var iz := int(floor(fz))
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var h00 := _heights[iz * n + ix]
	var h10 := _heights[iz * n + ix + 1]
	var h01 := _heights[(iz + 1) * n + ix]
	var h11 := _heights[(iz + 1) * n + ix + 1]
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


## 地形坡度（dh/dx, dh/dz），用于坦克视觉姿态贴合坡面与树木/测试查询。
func get_slope(x: float, z: float) -> Vector2:
	var s := 0.8
	var dhdx := (sample_height(x + s, z) - sample_height(x - s, z)) / (2.0 * s)
	var dhdz := (sample_height(x, z + s) - sample_height(x, z - s)) / (2.0 * s)
	return Vector2(dhdx, dhdz)


func get_map_size() -> float:
	return HALF_EXTENT * 2.0


func get_spawned_tree_count() -> int:
	return _spawned_trees


# ---------------------------------------------------------------------------
# 碰撞与网格
# ---------------------------------------------------------------------------

func _build_collision() -> void:
	var cs := CollisionShape3D.new()
	cs.name = "TerrainCollision"
	var shape := HeightMapShape3D.new()
	shape.map_width = GRID
	shape.map_depth = GRID
	shape.map_data = _heights
	cs.shape = shape
	add_child(cs)


func _build_mesh() -> void:
	var n := GRID
	var half := float(n - 1) * 0.5
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	points.resize(n * n)
	normals.resize(n * n)
	for iz in n:
		for ix in n:
			var i := iz * n + ix
			points[i] = Vector3(ix - half, _heights[i], iz - half)
			var dx := _heights[i - int(ix > 0)] - _heights[i + int(ix < n - 1)]
			var dz := _heights[i - n * int(iz > 0)] - _heights[i + n * int(iz < n - 1)]
			normals[i] = Vector3(dx, 2.0, dz).normalized()
	# 分块只改变可见性剔除，边缘共用相同高度、法线和道路数据。
	const TILE := 75
	const STRIDE := TILE + 1
	var indices := PackedInt32Array()
	indices.resize(TILE*TILE*6)
	var k := 0
	for row in TILE:
		for col in TILE:
			var i := row*STRIDE+col
			indices[k] = i
			indices[k+1] = i+1
			indices[k+2] = i+STRIDE
			indices[k+3] = i+1
			indices[k+4] = i+STRIDE+1
			indices[k+5] = i+STRIDE
			k += 6
	var mat := ShaderMaterial.new()
	mat.shader = TERRAIN_SHADER
	mat.set_shader_parameter("asphalt", preload("res://assets/district/asphalt_02.jpg"))
	mat.set_shader_parameter("grass", preload("res://assets/district/grass_path_2.jpg"))
	mat.set_shader_parameter("soil", preload("res://assets/district/brown_mud_03.jpg"))
	mat.set_shader_parameter("concrete", preload("res://assets/district/concrete_wall_004.jpg"))
	var tiles := Node3D.new()
	tiles.name = "TerrainMesh"
	add_child(tiles)
	for z in range(0,n-1,TILE):
		for x in range(0,n-1,TILE):
			var verts := PackedVector3Array()
			var norms := PackedVector3Array()
			var colors := PackedColorArray()
			for row in STRIDE:
				var offset := (z+row)*n+x
				verts.append_array(points.slice(offset,offset+STRIDE))
				norms.append_array(normals.slice(offset,offset+STRIDE))
				colors.append_array(_roads.slice(offset,offset+STRIDE))
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = norms
			arrays[Mesh.ARRAY_COLOR] = colors
			arrays[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
			var tile := MeshInstance3D.new()
			tile.mesh = mesh
			tile.material_override = mat
			tiles.add_child(tile)
	_roads.clear()


func _build_borders() -> void:
	# 不可见边界墙（防止坦克/炮弹离开 600m 地图）
	var wall_specs := [
		[Vector3(301.0, 20.0, 0.0), Vector3(2.0, 70.0, 604.0)],
		[Vector3(-301.0, 20.0, 0.0), Vector3(2.0, 70.0, 604.0)],
		[Vector3(0.0, 20.0, 301.0), Vector3(604.0, 70.0, 2.0)],
		[Vector3(0.0, 20.0, -301.0), Vector3(604.0, 70.0, 2.0)],
	]
	for spec in wall_specs:
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = spec[1]
		cs.shape = box
		cs.position = spec[0]
		add_child(cs)


func _spawn_trees() -> void:
	var container := get_parent().get_node_or_null("Trees")
	if container == null:
		container = Node3D.new()
		container.name = "Trees"
		get_parent().add_child(container)
	_spawned_trees = 0
	var index := 0
	for pos in TREE_POSITIONS:
		var px: float = float(pos.x)
		var pz: float = float(pos.y)
		var y := sample_height(px, pz)
		var road := road_distances(px, pz)
		if minf(road.x, road.y) < 7.0 or y < -1.7:
			continue   # 不在沟壑最深处种树
		var tree := TREE_SCENE.instantiate()
		tree.set("variant", index % 2)
		var frac := fmod(float(index) * 0.6180339 + 0.17, 1.0)
		tree.set("tree_scale", 0.85 + 0.4 * frac)
		container.add_child(tree)
		tree.position = Vector3(px, y, pz)
		_spawned_trees += 1
		index += 1


