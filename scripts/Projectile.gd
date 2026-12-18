extends Area3D
## 炮弹：Area3D 与逐帧线段碰撞检测，沿发射方向匀速飞行。
## 命中可受伤物体（带 take_damage 方法）后销毁；3 秒未命中自动销毁，防止泄漏。

@export var speed: float = 200.0
## 生命周期（秒）：超时自动销毁。
@export var lifetime: float = 3.0
@export var damage: int = 1

const EXPLOSION_SCENE: PackedScene = preload("res://scenes/Explosion.tscn")

var direction: Vector3 = Vector3.FORWARD
var _life_left: float = 0.0
var _launched: bool = false
var _spent: bool = false


func _ready() -> void:
	add_to_group("projectiles")
	_life_left = lifetime
	body_entered.connect(_on_body_entered)


## 发射：设置方向（世界空间单位向量）与可选速度，并让视觉朝向飞行方向（-Z）。
func launch(new_direction: Vector3, new_speed: float = -1.0) -> void:
	direction = new_direction.normalized()
	if direction.length_squared() < 0.5:
		direction = Vector3.FORWARD
	if new_speed > 0.0:
		speed = new_speed
	_life_left = lifetime
	_launched = true
	# 让拖尾沿飞行方向对齐；仅在方向不与 UP 平行时调用 look_at。
	if absf(direction.dot(Vector3.UP)) < 0.99:
		look_at(global_position + direction, Vector3.UP)


func _physics_process(delta: float) -> void:
	_life_left -= delta
	if _life_left <= 0.0:
		# 3 秒未命中：自动销毁。
		_destroy()
		return
	if not _launched:
		return
	if _spent: return
	var dest := global_position+direction*speed*delta
	var query := PhysicsRayQueryParameters3D.create(global_position,dest,collision_mask)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		global_position = dest
	else:
		global_position = hit.position
		_on_body_entered(hit.collider,hit.normal)


func _on_body_entered(body: Node,normal:=Vector3.ZERO) -> void:
	if _spent or body == null:
		return
	# 保险：忽略自己人与其它炮弹（碰撞掩码本身也不包含它们）。
	if body.is_in_group("tank") or body.is_in_group("projectiles"):
		return
	_spent = true
	if body.is_in_group("terrain"):
		body.craters.stamp(global_position)
	if body.has_method("practice_contact"):
		body.practice_contact(global_position,normal,direction)
	elif body.has_method("take_damage"):
		# 可摧毁目标自行播放受击/爆炸特效与音效（见 Target.gd）
		body.take_damage(damage, global_position, direction)
	else:
		# 命中建筑/地形等场景物体：生成世界爆炸特效与爆炸声
		_spawn_explosion(global_position, 0.8, true)
	queue_free()


func _spawn_explosion(at_position: Vector3, fx_scale: float, with_sound: bool) -> void:
	var scene_root := get_tree().current_scene
	if scene_root == null:
		return
	var explosion := EXPLOSION_SCENE.instantiate()
	explosion.set("effect_scale", fx_scale)
	explosion.set("play_sound", with_sound)
	explosion.set("fiery", false)
	explosion.position = scene_root.to_local(at_position)
	scene_root.add_child(explosion)


func _destroy() -> void:
	if _spent:
		return
	_spent = true
	queue_free()
