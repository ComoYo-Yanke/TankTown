extends StaticBody3D
## 可摧毁靶标（油桶 / 木箱）。
## - 加入 group "targets"，由炮弹 Area3D 命中后调用 take_damage()
## - HP：油桶 2 发、木箱 3 发（可在 Inspector 覆盖）
## - 被摧毁后：立即脱离 group 并关闭碰撞，播放缩放归零 + 旋转 + 爆炸音效的消失效果

signal destroyed(target: Node)

enum Kind { BARREL, CRATE }

const HIT_STREAMS: Array[AudioStream] = [
	preload("res://assets/audio/hit_1.ogg"),
	preload("res://assets/audio/hit_2.ogg"),
	preload("res://assets/audio/hit_3.ogg"),
]
const EXPLOSION_STREAM: AudioStream = preload("res://assets/audio/explosion.ogg")
const EXPLOSION_SCENE: PackedScene = preload("res://scenes/Explosion.tscn")

## 靶标类型：0 = 油桶（CylinderMesh），1 = 木箱（CubeMesh）。
@export var kind: Kind = Kind.BARREL
## 最大生命值（炮弹发数）。
@export var max_hp: int = 2
@export var hit_sound_db: float = -8.0
@export var explosion_sound_db: float = -4.0

## 当前生命值。
var hp: int = 0
var _alive: bool = true
var _visual: Node3D
var _shape: CollisionShape3D
var _hit_player: AudioStreamPlayer3D
var _boom_player: AudioStreamPlayer3D
var _fx_tween: Tween


func _ready() -> void:
	hp = max_hp
	if not is_in_group("targets"):
		add_to_group("targets")
	_build_collision_and_visual()


func _build_collision_and_visual() -> void:
	_shape = CollisionShape3D.new()
	_shape.name = "CollisionShape3D"
	add_child(_shape)

	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)

	_hit_player = AudioStreamPlayer3D.new()
	_hit_player.name = "HitSound"
	_hit_player.max_polyphony = 2
	_hit_player.unit_size = 20.0
	_hit_player.max_db = hit_sound_db
	add_child(_hit_player)

	_boom_player = AudioStreamPlayer3D.new()
	_boom_player.name = "ExplosionSound"
	_boom_player.unit_size = 22.0
	_boom_player.max_db = explosion_sound_db
	add_child(_boom_player)

	if kind == Kind.BARREL:
		_build_barrel()
	else:
		_build_crate()


func _make_material(color: Color, roughness: float = 0.7, metallic: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = roughness
	mat.metallic = metallic
	return mat


func _add_mesh(mesh: PrimitiveMesh, material: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mesh.material = material
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	_visual.add_child(mi)
	return mi


func _build_barrel() -> void:
	var radius := 0.46
	var height := 1.5
	var color := Color(0.80, 0.27, 0.16)
	# 匹配到最近的靶标颜色主题：亮橙红油桶 + 奶油色箍带 + 深色桶盖
	var body_mesh := CylinderMesh.new()
	body_mesh.top_radius = radius
	body_mesh.bottom_radius = radius
	body_mesh.height = height
	body_mesh.radial_segments = 24
	body_mesh.rings = 1
	_add_mesh(body_mesh, _make_material(color, 0.5, 0.25), Vector3(0.0, height * 0.5, 0.0))

	var band_mesh := CylinderMesh.new()
	band_mesh.top_radius = radius + 0.025
	band_mesh.bottom_radius = radius + 0.025
	band_mesh.height = 0.09
	band_mesh.radial_segments = 24
	band_mesh.rings = 1
	var band_mat := _make_material(Color(0.94, 0.88, 0.72), 0.6, 0.05)
	_add_mesh(band_mesh, band_mat, Vector3(0.0, 0.42, 0.0))
	_add_mesh(band_mesh, band_mat, Vector3(0.0, 1.10, 0.0))

	var lid_mesh := CylinderMesh.new()
	lid_mesh.top_radius = radius - 0.08
	lid_mesh.bottom_radius = radius - 0.08
	lid_mesh.height = 0.05
	lid_mesh.radial_segments = 24
	lid_mesh.rings = 1
	_add_mesh(lid_mesh, _make_material(Color(0.22, 0.24, 0.26), 0.45, 0.6), Vector3(0.0, height + 0.015, 0.0))

	# 卷边与偏心注油盖
	var steel := _make_material(Color(0.24, 0.21, 0.18), 0.46, 0.72)
	var rim := CylinderMesh.new()
	rim.top_radius = radius + 0.012
	rim.bottom_radius = rim.top_radius
	rim.height = 0.045
	for y in [0.025, height - 0.018]:
		_add_mesh(rim, steel, Vector3(0, y, 0))
	var cap := CylinderMesh.new()
	cap.top_radius = 0.068
	cap.bottom_radius = 0.08
	cap.height = 0.036
	_add_mesh(cap, steel, Vector3(0.23, height + 0.055, 0.12))

	var cyl := CylinderShape3D.new()
	cyl.radius = radius
	cyl.height = height
	_shape.shape = cyl
	_shape.position = Vector3(0.0, height * 0.5, 0.0)
	set_meta("collision_height", height)


func _build_crate() -> void:
	var size := Vector3(1.3, 1.35, 1.3)
	# 五层木板留出暗缝，销毁时各层单独散落。
	var plank := BoxMesh.new()
	plank.size = Vector3(size.x, size.y / 5.0 - 0.009, size.z)
	for i in 5:
		var timber := Color(0.57, 0.38, 0.20).lightened([0.02, 0.08, 0.0, 0.05, 0.01][i])
		_add_mesh(plank.duplicate(), _make_material(timber, 0.88), Vector3.UP * (i + 0.5) * size.y / 5.0)

	# 上下两道浅色木箍带
	var band_mesh := BoxMesh.new()
	band_mesh.size = Vector3(size.x + 0.06, 0.13, size.z + 0.06)
	var band_mat := _make_material(Color(0.82, 0.66, 0.42), 0.8, 0.0)
	_add_mesh(band_mesh, band_mat, Vector3(0.0, 0.22, 0.0))
	_add_mesh(band_mesh, band_mat, Vector3(0.0, 1.13, 0.0))

	# 前后面的斜向加固木条（X 形）
	var brace_mesh := BoxMesh.new()
	brace_mesh.size = Vector3(1.55, 0.11, 0.05)
	var brace_mat := _make_material(Color(0.74, 0.56, 0.33), 0.8, 0.0)
	for z in [size.z * 0.5 + 0.035, -size.z * 0.5 - 0.035]:
		_add_mesh(brace_mesh, brace_mat, Vector3(0.0, size.y * 0.5, z), Vector3(0.0, 0.0, 0.70))
		_add_mesh(brace_mesh, brace_mat, Vector3(0.0, size.y * 0.5, z), Vector3(0.0, 0.0, -0.70))

	var post := BoxMesh.new()
	post.size = Vector3(0.115, size.y, 0.115)
	for x in [-0.61, 0.61]:
		for z in [-0.61, 0.61]:
			_add_mesh(post, brace_mat, Vector3(x, size.y * 0.5, z))
	for part: Node3D in _visual.get_children():
		part.set_meta("rest", part.transform)

	var box := BoxShape3D.new()
	box.size = size
	_shape.shape = box
	_shape.position = Vector3(0.0, size.y * 0.5, 0.0)
	set_meta("collision_height", size.y)


## 准心自动瞄准使用的锁定点：目标碰撞体的中心。
func get_aim_point() -> Vector3:
	return global_position + Vector3.UP * (float(get_meta("collision_height", 1.2)) * 0.5)


## 被炮弹命中时由 Projectile 调用。
func take_damage(amount: int, hit_position: Vector3, _hit_direction: Vector3) -> void:
	if not _alive:
		return
	hp = maxi(0, hp - maxi(1, amount))
	if hp <= 0:
		_destroy_target()
	else:
		_play_hit_feedback()
		# 非致命命中：命中点的小型爆点特效（无爆炸声，命中声由 _hit_player 播放）
		_spawn_explosion_fx(hit_position, 0.55, false)


func _play_hit_feedback() -> void:
	if not HIT_STREAMS.is_empty() and _hit_player != null:
		_hit_player.stream = HIT_STREAMS[randi() % HIT_STREAMS.size()]
		_hit_player.volume_db = hit_sound_db
		_hit_player.pitch_scale = randf_range(0.92, 1.08)
		_hit_player.play()
	if _fx_tween != null and _fx_tween.is_valid():
		_fx_tween.kill()
	_visual.visible = true
	_visual.position = Vector3.ZERO
	_visual.rotation = Vector3.ZERO
	_visual.scale = Vector3.ONE
	_fx_tween = create_tween()
	_fx_tween.tween_property(_visual, "scale", Vector3(1.09, 0.90, 1.09), 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_fx_tween.tween_property(_visual, "scale", Vector3.ONE, 0.16).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _destroy_target() -> void:
	_alive = false
	remove_from_group("targets")
	set_deferred("collision_layer", 0)
	_shape.set_deferred("disabled", true)

	if _boom_player != null and EXPLOSION_STREAM != null:
		_boom_player.stream = EXPLOSION_STREAM if kind == Kind.BARREL else preload("res://assets/audio/tree_crush.ogg")
		_boom_player.volume_db = explosion_sound_db
		_boom_player.pitch_scale = randf_range(0.92, 1.08)
		_boom_player.play()

	# 油桶起火，木箱碎裂扬尘。
	var fx_scale := 1.15 if kind == Kind.CRATE else 0.95
	_spawn_explosion_fx(get_aim_point(), fx_scale, false)

	# 先通知 Main 更新剩余数量 / 清场状态，再播放消失效果。
	destroyed.emit(self)

	if _fx_tween != null and _fx_tween.is_valid():
		_fx_tween.kill()
	_visual.visible = true
	_visual.scale = Vector3.ONE
	_visual.position = Vector3.ZERO
	_visual.rotation = Vector3.ZERO
	_fx_tween = create_tween().set_parallel(true)
	if kind == Kind.CRATE:
		for part: Node3D in _visual.get_children():
			var offset := Vector3.RIGHT.rotated(Vector3.UP, part.get_index() * 2.4) * randf_range(0.6, 1.6)
			var end := part.position + offset
			end.y = 0.12
			_fx_tween.tween_property(part, "position", end, 0.52).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			_fx_tween.tween_property(part, "rotation", Vector3(0.4, 1.1, -0.7), 0.52).as_relative()
			_fx_tween.tween_property(part, "scale", Vector3.ONE * 0.01, 0.24).set_delay(0.28)
	else:
		_fx_tween.tween_property(_visual, "scale", Vector3(0.85, 0.01, 0.85), 0.16)
	_fx_tween.chain().tween_callback(_finish_destroy_effect)


func _spawn_explosion_fx(at_position: Vector3, fx_scale: float, with_sound: bool) -> void:
	var scene_root := get_tree().current_scene
	if scene_root == null:
		return
	var explosion := EXPLOSION_SCENE.instantiate()
	explosion.set("effect_scale", fx_scale)
	explosion.set("play_sound", with_sound)
	explosion.set("fiery", kind == Kind.BARREL and not _alive)
	explosion.position = scene_root.to_local(at_position)
	scene_root.add_child(explosion)


func _finish_destroy_effect() -> void:
	if not _alive and _visual != null:
		_visual.visible = false


## 是否仍为可摧毁状态。
func is_alive() -> bool:
	return _alive


## 当前生命值（测试/调试用）。
func get_hp() -> int:
	return hp


## 复位靶标：恢复 HP、可见性、缩放、碰撞与 group 成员资格。
func reset_target() -> void:
	if _fx_tween != null and _fx_tween.is_valid():
		_fx_tween.kill()
	_alive = true
	hp = max_hp
	if _visual != null:
		_visual.visible = true
		_visual.scale = Vector3.ONE
		_visual.position = Vector3.ZERO
		_visual.rotation = Vector3.ZERO
		if kind == Kind.CRATE:
			for part: Node3D in _visual.get_children():
				part.transform = part.get_meta("rest")
	if _shape != null:
		_shape.disabled = false
	collision_layer = 4
	collision_mask = 0
	if _hit_player != null:
		_hit_player.stop()
	if _boom_player != null:
		_boom_player.stop()
	if not is_in_group("targets"):
		add_to_group("targets")