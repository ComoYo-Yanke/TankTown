extends CanvasLayer
## HUD 控制器：
## - 实时显示坦克速度、炮塔角度（相对底盘）、火炮俯仰角、剩余目标数
## - 监听 Main 的 targets_changed / range_cleared / range_reset 信号
## - 全部摧毁时淡入显示“靶场清空”横幅；按 R 重置后隐藏并归零

@onready var instruments = $Root/Instruments
@onready var clear_banner: CenterContainer = $Root/CenterBanner
@onready var clear_title: Label = $Root/CenterBanner/ClearPanel/ClearMargin/ClearVBox/ClearTitle
@onready var clear_sub: Label = $Root/CenterBanner/ClearPanel/ClearMargin/ClearVBox/ClearSub
@onready var scope_mask: ColorRect = $Root/ScopeMask

var _main: Node
var _tank: Node
var _camera_rig: Node
var _banner_tween: Tween


func _ready() -> void:
	# 所有 HUD 控件都不拦截鼠标（暂停菜单 PauseMenu 除外，它需要点击按钮/拖动滑条）。
	_ignore_mouse_recursive($Root)
	_camera_rig = get_tree().get_first_node_in_group("camera_rig")
	if scope_mask != null:
		scope_mask.visible = false

	_main = get_parent()
	if _main != null:
		_tank = _main.get_node_or_null("Tank")
		if _main.has_signal("targets_changed"):
			_main.targets_changed.connect(_on_targets_changed)
		if _main.has_signal("range_cleared"):
			_main.range_cleared.connect(_on_range_cleared)
		if _main.has_signal("range_reset"):
			_main.range_reset.connect(_on_range_reset)
		if _main.has_method("get_remaining_targets"):
			_on_targets_changed(int(_main.get_remaining_targets()), int(_main.get_total_targets()))
	clear_banner.visible = false
	clear_banner.modulate.a = 1.0
	_update_tank_readouts()


func _process(_delta: float) -> void:
	_update_tank_readouts()
	_update_scope_mask()


## 瞄准镜暗角遮罩：随 CameraRig 的瞄准镜过渡混合度显示/隐藏，并按窗口宽高比校正为圆形。
func _update_scope_mask() -> void:
	if scope_mask == null:
		return
	if _camera_rig == null or not is_instance_valid(_camera_rig):
		_camera_rig = get_tree().get_first_node_in_group("camera_rig")
	var blend := 0.0
	if _camera_rig != null and _camera_rig.has_method("get_scope_blend"):
		blend = clampf(float(_camera_rig.get_scope_blend()), 0.0, 1.0)
	scope_mask.visible = blend > 0.004
	instruments.scoped = blend >= 0.5
	instruments.modulate.a = absf(1.0 - 2.0 * blend)
	if not scope_mask.visible:
		return
	var mat := scope_mask.material as ShaderMaterial
	if mat == null:
		return
	mat.set_shader_parameter("scope_alpha", blend)
	var root_ctrl := $Root as Control
	if root_ctrl != null and root_ctrl.size.y > 1.0:
		mat.set_shader_parameter("aspect", root_ctrl.size.x / root_ctrl.size.y)


func _update_tank_readouts() -> void:
	if _tank == null or not is_instance_valid(_tank):
		return
	instruments.update_vehicle(_tank)


func _on_targets_changed(remaining: int, total: int) -> void:
	instruments.remaining = remaining
	instruments.total = total
	instruments.queue_redraw()


func _on_range_cleared() -> void:
	clear_banner.visible = true
	clear_banner.modulate.a = 0.0
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.tween_property(clear_banner, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _on_range_reset() -> void:
	if _banner_tween != null and _banner_tween.is_valid():
		_banner_tween.kill()
	clear_banner.visible = false
	clear_banner.modulate.a = 1.0
	_update_tank_readouts()


func _ignore_mouse_recursive(node: Node) -> void:
	# 暂停/选项菜单需要接收鼠标点击与滑条拖动，保持其自身 mouse_filter。
	if node.name == "PauseMenu":
		return
	if node is Control:
		(node as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_mouse_recursive(child)


## 测试/调试用：读取当前 HUD 显示内容。
func get_hud_snapshot() -> Dictionary:
	return {
		"speed": instruments.speed_text(),
		"turret": instruments.yaw_text(),
		"pitch": instruments.pitch_text(),
		"targets": instruments.targets_text(),
		"clear_visible": clear_banner.visible,
		"clear_title": clear_title.text,
		"clear_sub": clear_sub.text,
	}
