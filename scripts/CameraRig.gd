extends Node3D
## 第三人称鼠标环绕相机：SpringArm3D + Camera3D。
## - 鼠标水平/垂直移动旋转镜头（偏航自由 360°，俯仰范围约 -85°～+85°）
## - 镜头偏航 = 车体偏航 + 玩家鼠标环绕偏移，因此车体转向时镜头平滑跟随，同时可用鼠标自由观察
## - 屏幕中心准心（固定）经相机发射线得到世界瞄准点，供炮塔/火炮自动回转
## - 两种模式共用观察方向，镜头位置和视野按同一进度过渡。
## - SpringArm3D 碰撞检测防止相机穿墙 / 穿地

## 跟随目标（坦克根节点）。
@export var target: Node3D
## 相机支点相对坦克原点的高度（米）。
@export var pivot_height: float = 2.6

@export_group("Mouse Look")
## 鼠标水平灵敏度（度/像素）。
@export var yaw_sensitivity_deg: float = 0.16
## 鼠标垂直灵敏度（度/像素）。
@export var pitch_sensitivity_deg: float = 0.12
## 默认镜头俯仰（SpringArm X 旋转，弧度；负值=俯视，-0.20 ≈ -11.5°）。
@export var default_pitch_rad: float = -0.20
## 最大俯视角度（SpringArm X 旋转下限，弧度）。
@export var pitch_min_rad: float = -1.48353
## 最大仰视角度（SpringArm X 旋转上限，弧度）。
@export var pitch_max_rad: float = 1.48353
## 为 false 时忽略真实鼠标事件（自动测试用，可直接调用 apply_mouse_look / toggle_scope）。
@export var mouse_input_enabled: bool = true

@export_group("Scope")
## 普通视角 FOV（度）。
@export var normal_fov: float = 60.0
## 瞄准镜视角 FOV（度）。
@export var scope_fov: float = 26.0
## 普通视角弹簧臂长度（米）。
@export var normal_spring_length: float = 7.5
## 开/关瞄准镜的过渡时长（秒）。
@export var scope_blend_time: float = 0.22

@export_group("Smoothing")
## 位置平滑系数，越大越紧。
@export var position_smoothing: float = 12.0
## 偏航平滑系数，越大越紧。
@export var yaw_smoothing: float = 10.0
## 俯仰平滑系数，越大越紧。
@export var pitch_smoothing: float = 10.0

@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var camera: Camera3D = $SpringArm3D/Camera3D

var scope_speed := 1.0
var wheel_speed := 1.0
var invert_vertical := false
var hold_scope := false
var _target: Node3D
var _orbit_yaw_offset: float = 0.0
var _pitch_target: float = -0.20
var _pitch_current: float = -0.20
var _snap_requested: bool = true
var _ignore_input_until_msec: int = 0
var _scope_active: bool = false
var _scope_camera: Camera3D
var _scope_blend: float = 0.0
var _faded_parts := {}
var _last_fade := -1.0
var _follow_distance: float
var _zoom_fov: float
var _zoom_target: float


func _ready() -> void:
	_target = target
	if _target == null:
		_target = get_parent().get_node_or_null("Tank") as Node3D
	if _target == null:
		push_warning("CameraRig: no target assigned")
	_pitch_target = default_pitch_rad
	_pitch_current = default_pitch_rad
	_ignore_input_until_msec = Time.get_ticks_msec() + 150
	camera.fov = normal_fov
	if _target != null:
		_scope_camera = _target.get_node_or_null("Model/TurretPivot/GunPitch/Muzzle/ScopeCamera")
	_follow_distance = normal_spring_length
	_zoom_target = scope_fov
	_zoom_fov = scope_fov
	snap_to_target()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		if not mouse_input_enabled:
			return
		if Time.get_ticks_msec() < _ignore_input_until_msec:
			get_viewport().set_input_as_handled()
			return
		var motion := event as InputEventMouseMotion
		apply_mouse_look(motion.relative*Vector2(1,-1 if invert_vertical else 1))
		get_viewport().set_input_as_handled()
	elif mouse_input_enabled and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
		if event.is_action_pressed("scope"):
			if hold_scope: set_scope(true)
			else: toggle_scope()
			get_viewport().set_input_as_handled()
		elif event.is_action_released("scope") and hold_scope:
			set_scope(false)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			var amount: float = event.factor if event.factor>0.0 else 1.0
			apply_zoom(wheel_speed*amount*(1.0 if event.button_index==MOUSE_BUTTON_WHEEL_UP else -1.0))
			get_viewport().set_input_as_handled()


## 跟车距离与开镜视野各自记忆，碰撞缩臂不会改写目标距离。
func apply_zoom(steps: float) -> void:
	if _scope_active:
		_zoom_target = clampf(_zoom_target-steps*2.5,14.0,38.0)
	else:
		_follow_distance = clampf(_follow_distance-steps*0.85,4.5,16.0)


## 应用一次鼠标相对位移（像素）：水平环绕偏航，垂直调整俯仰。
func apply_mouse_look(relative: Vector2) -> void:
	if _scope_active:
		if Input.is_action_pressed("freeze_aim"):
			return
		relative *= scope_speed*tan(deg_to_rad(_zoom_fov * 0.5)) / tan(deg_to_rad(normal_fov * 0.5))
	_orbit_yaw_offset = wrapf(_orbit_yaw_offset - deg_to_rad(relative.x * yaw_sensitivity_deg), -PI, PI)
	_pitch_target = clampf(_pitch_target - deg_to_rad(relative.y * pitch_sensitivity_deg), pitch_min_rad, pitch_max_rad)


## 短时间内忽略鼠标输入（关闭暂停菜单 / 重置后防止光标归位事件带动镜头）。
func suppress_mouse_for(msec: int) -> void:
	_ignore_input_until_msec = Time.get_ticks_msec() + msec


func _physics_process(delta: float) -> void:
	if _target == null:
		return
	if hold_scope and _scope_active and not Input.is_action_pressed("scope"):
		set_scope(false)
	var smooth_zoom := 1.0-exp(-14.0*delta)
	spring_arm.spring_length = lerpf(spring_arm.spring_length,_follow_distance,smooth_zoom)
	_zoom_fov = lerpf(_zoom_fov,_zoom_target,smooth_zoom)
	# --- 瞄准镜缩放过渡 ---
	var scope_target := 1.0 if _scope_active else 0.0
	if _scope_active or _scope_blend>0.0:
		_scope_blend = move_toward(_scope_blend, scope_target, delta / maxf(scope_blend_time, 0.01))
		var eased := _scope_blend * _scope_blend * (3.0 - 2.0 * _scope_blend)
		camera.fov = lerpf(normal_fov, _zoom_fov, eased)
		if _scope_camera != null:
			_scope_camera.fov = camera.fov

	var desired_position := _target.global_position + Vector3.UP * pivot_height
	var desired_yaw := _target.global_rotation.y + _orbit_yaw_offset
	if _snap_requested:
		global_position = desired_position
		rotation = Vector3(0.0, desired_yaw, 0.0)
		_pitch_current = _pitch_target
		_apply_view_pitch()
		_snap_requested = false
		_sync_scope()
		return
	# 指数平滑：与帧率无关，避免顿挫/抖动。
	var pos_weight := 1.0 - exp(-position_smoothing * delta)
	var yaw_weight := 1.0 - exp(-yaw_smoothing * delta)
	var pitch_weight := 1.0 - exp(-pitch_smoothing * delta)
	global_position = global_position.lerp(desired_position, pos_weight)
	rotation.y = lerp_angle(rotation.y, desired_yaw, yaw_weight)
	rotation.x = 0.0
	rotation.z = 0.0
	_pitch_current = lerpf(_pitch_current, _pitch_target, pitch_weight)
	_apply_view_pitch()
	_sync_scope()


# ---------------------------------------------------------------------------
# 瞄准镜（右键切换）
# ---------------------------------------------------------------------------

func _apply_view_pitch() -> void:
	# 抬头时支架只向下移动一小段，剩余角度由镜头承担，避免碰地缩进车身。
	spring_arm.rotation.x = minf(_pitch_current, 0.10)
	camera.rotation.x = _pitch_current - spring_arm.rotation.x


func toggle_scope() -> void:
	set_scope(not _scope_active)


func set_scope(active: bool) -> void:
	if _scope_camera == null or active == _scope_active:
		return
	_scope_active = active
	if active and not _scope_camera.current:
		# 保持当前画面，避免父节点的旋转在切镜时改变视线。
		_scope_camera.top_level = true
		_scope_camera.global_transform = camera.global_transform
		_scope_camera.fov = camera.fov
		_scope_camera.make_current()
		for part in _target.get_node("Model").find_children("*","GeometryInstance3D",true,false):
			if (part is MeshInstance3D or part is MultiMeshInstance3D or part is Label3D) and part.layers == 1:
				_faded_parts[part] = part.transparency
	elif not active and _scope_blend <= 0.0:
		_finish_scope()


func _sync_scope() -> void:
	if not _scope_camera or not _scope_camera.top_level:
		return
	if not _scope_camera.current or (not _scope_active and _scope_blend <= 0.0):
		_finish_scope()
		return
	var weight := smoothstep(0.0,1.0,_scope_blend)
	var origin: Vector3 = _target.get_muzzle_position()
	if weight < 1.0:
		origin = camera.global_position.lerp(origin,weight)
	_scope_camera.global_transform = Transform3D(camera.global_basis,origin)
	# 镜头经过车身时淡出本车，避免模型遮住视线。
	var fade := smoothstep(0.02,0.39,weight)
	if fade != _last_fade:
		_last_fade = fade
		for part in _faded_parts:
			if is_instance_valid(part):
				part.transparency = lerpf(_faded_parts[part],1.0,fade)


func _finish_scope() -> void:
	if _scope_camera.current:
		camera.make_current()
	_scope_camera.top_level = false
	_scope_camera.transform = Transform3D.IDENTITY
	for part in _faded_parts:
		if is_instance_valid(part):
			part.transparency = _faded_parts[part]
	_faded_parts.clear()
	_last_fade = -1.0


func is_scope_active() -> bool:
	return _scope_active


## 瞄准镜混合度 0..1（0=普通视角，1=完全瞄准镜状态）。
func get_scope_blend() -> float:
	return _scope_blend


# ---------------------------------------------------------------------------
# 状态查询 / 复位
# ---------------------------------------------------------------------------

## 相机当前实际偏航角（弧度，测试/调试用）。
func get_view_yaw() -> float:
	return global_rotation.y


## 相机目标偏航角（车体偏航 + 鼠标环绕偏移，弧度）。
func get_target_view_yaw() -> float:
	if _target == null:
		return _orbit_yaw_offset
	return _target.global_rotation.y + _orbit_yaw_offset


## 相机当前实际俯仰（支架与镜头合计角度，弧度；负=俯视）。
func get_camera_pitch_rad() -> float:
	return spring_arm.rotation.x + camera.rotation.x


## 鼠标环绕偏航偏移（弧度，相对车体）。
func get_orbit_yaw_offset() -> float:
	return _orbit_yaw_offset


## 立即把相机视角复位到默认（车体正后方、默认俯仰），不改动瞄准镜开关，用于测试/查看复位。
func reset_view() -> void:
	_orbit_yaw_offset = 0.0
	_pitch_target = default_pitch_rad
	_pitch_current = default_pitch_rad
	_ignore_input_until_msec = Time.get_ticks_msec() + 100
	_snap_requested = true
	if _target != null:
		_snap_requested = false
		global_position = _target.global_position + Vector3.UP * pivot_height
		rotation = Vector3(0.0, _target.global_rotation.y, 0.0)
		_apply_view_pitch()


## 立即对齐到坦克位置与默认视角，并关闭瞄准镜（重开 / 重置时调用）。
func snap_to_target() -> void:
	set_scope(false)
	if _scope_camera and _scope_camera.top_level:
		_finish_scope()
	_scope_blend = 0.0
	if camera != null:
		camera.fov = normal_fov
	if spring_arm != null:
		spring_arm.spring_length = _follow_distance
	reset_view()
