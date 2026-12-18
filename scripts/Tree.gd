extends Area3D
## 可被坦克压断的树（Area3D 触发，不阻挡坦克）：
## - 加入 group "trees"
## - 坦克（layer 2）进入触发范围后，树向远离坦克的方向倾倒并消失，留下树桩
## - 压断音效为下载的 CC0 素材（Kenney Impact Sounds: impactWood_heavy_000.ogg）
## - reset_tree() 供按 R 重置靶场时恢复

signal crushed(tree: Node)

const CRUSH_SOUND: AudioStream = preload("res://assets/audio/tree_crush.ogg")

@export_range(0, 1, 1) var variant: int = 0   # 0 = 针叶树（松树），1 = 高松
@export_range(0.6, 1.6, 0.01) var tree_scale: float = 1.0

var _alive: bool = true
var _visual: Node3D
var _stump: MeshInstance3D
var _shape: CollisionShape3D
var _sound: AudioStreamPlayer
var _tween: Tween
var _ignore_crush_until_msec: int = 0


func _ready() -> void:
	monitoring = true
	collision_layer = 0
	collision_mask = 2   # 仅检测坦克（Tank collision_layer = 2）
	if not is_in_group("trees"):
		add_to_group("trees")
	_build()
	# 每棵树朝向略有不同（由实例 ID 决定，确定性）
	_visual.rotation.y = float((get_instance_id() >> 2) % 360) * 0.0174533
	body_entered.connect(_on_body_entered)


func _make_material(color: Color, roughness: float = 0.85) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = 0.0
	return mat


func _build() -> void:
	_shape = CollisionShape3D.new()
	_shape.name = "CollisionShape3D"
	var cyl := CylinderShape3D.new()
	cyl.radius = 1.5
	cyl.height = 3.2
	_shape.shape = cyl
	_shape.position = Vector3(0.0, 1.6, 0.0)
	add_child(_shape)

	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	_visual.scale = Vector3.ONE * tree_scale

	var trunk_mat := _make_material(Color(0.33, 0.23, 0.14), 0.9)
	var pine := MeshInstance3D.new()
	pine.mesh = preload("res://scripts/Foliage.gd").fir()
	pine.scale = Vector3(7, 6.8, 7) if variant == 0 else Vector3(6, 8, 6)
	_visual.add_child(pine)

	# 树桩：压断后露出
	_stump = MeshInstance3D.new()
	_stump.name = "Stump"
	var stump_mesh := CylinderMesh.new()
	stump_mesh.top_radius = 0.24
	stump_mesh.bottom_radius = 0.32
	stump_mesh.height = 0.42
	stump_mesh.radial_segments = 9
	stump_mesh.rings = 1
	_stump.mesh = stump_mesh
	_stump.material_override = trunk_mat
	_stump.position = Vector3(0.0, 0.21, 0.0)
	_stump.visible = false
	add_child(_stump)

	_sound = AudioStreamPlayer.new()
	_sound.name = "CrushSound"
	_sound.stream = CRUSH_SOUND
	_sound.volume_db = -3.0
	add_child(_sound)


func _on_body_entered(body: Node) -> void:
	if not _alive or body == null:
		return
	if Time.get_ticks_msec() < _ignore_crush_until_msec:
		return   # 重置后的短暂保护期，忽略物理服务器残留的旧重叠事件
	if body.is_in_group("tank"):
		crush(body)


## 被坦克压断：向远离坦克的方向倒下，随后缩小消失并留下树桩。
func crush(by: Node3D = null) -> void:
	if not _alive:
		return
	_alive = false
	remove_from_group("trees")
	set_deferred("collision_mask", 0)
	_shape.set_deferred("disabled", true)
	_stump.visible = true

	if _sound != null:
		_sound.pitch_scale = randf_range(0.9, 1.12)
		_sound.play()

	var fall_dir := Vector3(0.0, 0.0, -1.0)
	if by != null:
		var away := global_position - by.global_position
		away.y = 0.0
		if away.length() > 0.05:
			fall_dir = away.normalized()
	var axis := Vector3.UP.cross(fall_dir)
	if axis.length() < 0.01:
		axis = Vector3.RIGHT
	axis = axis.normalized()
	var target_quat := Quaternion(axis, deg_to_rad(82.0))

	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_visual, "quaternion", target_quat, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.parallel().tween_property(_visual, "position", fall_dir * 0.35, 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_interval(0.9)
	_tween.tween_property(_visual, "scale", Vector3(0.01, 0.01, 0.01), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_finish_fall)
	crushed.emit(self)


func _finish_fall() -> void:
	if not _alive and _visual != null:
		_visual.visible = false


func is_alive() -> bool:
	return _alive


func is_fallen() -> bool:
	return _alive == false


func is_stump_visible() -> bool:
	return _stump != null and _stump.visible


## 测试/调试用：树冠视觉节点的当前姿态（用于确认倒下动画）。
func get_visual_basis() -> Basis:
	return _visual.transform.basis if _visual != null else Basis.IDENTITY


## 重置树木：恢复直立、可见、碰撞检测与 group 成员资格，隐藏树桩。
func reset_tree() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_alive = true
	if _sound != null:
		_sound.stop()
	if _visual != null:
		_visual.visible = true
		_visual.transform = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * tree_scale), Vector3.ZERO)
		_visual.rotation.y = float((get_instance_id() >> 2) % 360) * 0.0174533
	if _stump != null:
		_stump.visible = false
	if _shape != null:
		_shape.disabled = false
	collision_mask = 2
	_ignore_crush_until_msec = Time.get_ticks_msec() + 250
	if not is_in_group("trees"):
		add_to_group("trees")

