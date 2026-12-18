extends Node3D
## 主场景协调器：
## - 启动时一次性收集 group "targets" 的靶标并连接 destroyed 信号（不每帧遍历）
## - 维护剩余/总目标数，通过信号通知 UI
## - 全部摧毁后播放清场音效并发出 range_cleared
## - 按 R 重置：清理炮弹、恢复所有靶标、坦克/相机归位、UI 归零

signal targets_changed(remaining: int, total: int)
signal range_cleared()
signal range_reset()

## 坦克出生点（同时用于开局与按 R 重置）。
@export var spawn_position: Vector3 = Vector3(0.0, 0.0, 14.0)
## 坦克出生朝向（度，绕 Y）。
@export var spawn_yaw_degrees: float = 0.0
## 清场提示音音量（dB）。
@export var clear_sound_db: float = -6.0

@onready var tank: CharacterBody3D = $Tank
@onready var camera_rig: Node3D = $CameraRig
@onready var projectiles_root: Node3D = $Projectiles
@onready var targets_root: Node3D = $Targets
@onready var clear_sound: AudioStreamPlayer = $ClearSound

var _targets: Array[Node] = []
var _trees: Array[Node] = []
var _total_targets: int = 0
var _remaining_targets: int = 0
var _range_is_clear: bool = false


func _ready() -> void:
	_collect_targets()
	_collect_trees()
	_total_targets = _targets.size()
	_remaining_targets = _total_targets
	_range_is_clear = false
	if clear_sound != null:
		clear_sound.volume_db = clear_sound_db
	# 确保开局坦克与相机位于出生点。
	tank.reset_state(spawn_position, deg_to_rad(spawn_yaw_degrees))
	camera_rig.snap_to_target()
	# 等所有子节点 _ready（含 UI 连接信号）完成后再广播初始状态。
	call_deferred("_broadcast_targets")


func _collect_targets() -> void:
	_targets.clear()
	for t in get_tree().get_nodes_in_group("targets"):
		if t == null:
			continue
		if t.has_signal("destroyed") and not t.destroyed.is_connected(_on_target_destroyed):
			t.destroyed.connect(_on_target_destroyed)
		_targets.append(t)


func _collect_trees() -> void:
	_trees.clear()
	for t in get_tree().get_nodes_in_group("trees"):
		if t != null:
			_trees.append(t)


func _broadcast_targets() -> void:
	targets_changed.emit(_remaining_targets, _total_targets)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("reset_range"):
		reset_range()
		get_viewport().set_input_as_handled()


func _on_target_destroyed(_target: Node) -> void:
	_remaining_targets = get_tree().get_nodes_in_group("targets").size()
	targets_changed.emit(_remaining_targets, _total_targets)
	if _remaining_targets <= 0 and not _range_is_clear:
		_range_is_clear = true
		if clear_sound != null:
			clear_sound.stop()
			clear_sound.play()
		range_cleared.emit()


## 按 R（或由测试调用）重置整个靶场。
func reset_range() -> void:
	# 1) 清理在途炮弹，防止重置后误伤新目标。
	for p in get_tree().get_nodes_in_group("projectiles"):
		if is_instance_valid(p):
			p.queue_free()
	for fx in get_tree().get_nodes_in_group("explosions"):
		if is_instance_valid(fx):
			fx.queue_free()

	# 2) 先把坦克归位（清空速度、惯性、炮塔角度、开火冷却、履带/炮口特效、相机），
	#    再恢复靶标与树木，避免重新启用树木触发区时坦克仍停在旧位置造成误压断。
	tank.reset_state(spawn_position, deg_to_rad(spawn_yaw_degrees))
	camera_rig.snap_to_target()

	# 3) 恢复所有靶标（HP、可见性、缩放、碰撞、group）与被压断的树木。
	for t in _targets:
		if is_instance_valid(t) and t.has_method("reset_target"):
			t.reset_target()
	for tree in _trees:
		if is_instance_valid(tree) and tree.has_method("reset_tree"):
			tree.reset_tree()

	# 4) 音效与状态归零。
	if clear_sound != null:
		clear_sound.stop()
	_remaining_targets = get_tree().get_nodes_in_group("targets").size()
	_range_is_clear = false
	targets_changed.emit(_remaining_targets, _total_targets)
	range_reset.emit()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func get_remaining_targets() -> int:
	return _remaining_targets


func get_total_targets() -> int:
	return _total_targets


func is_range_cleared() -> bool:
	return _range_is_clear


## 已注册的靶标列表（测试/调试用）。
func get_registered_targets() -> Array[Node]:
	return _targets.duplicate()