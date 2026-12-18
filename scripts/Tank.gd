extends CharacterBody3D
## 玩家坦克控制器。
## - 底盘：W/S 油门（-Z 前进，带加减速），A/D 转向（带转向角加速度）
## - 虚拟准心：系统光标隐藏，准心跟随鼠标；每帧从相机经准心发射线得到世界瞄准点
## - 炮塔：独立于底盘，自动转向准心瞄准点，带最大回转速度（度/秒）
## - 火炮：GunPitch 节点提供俯仰角（-8°～+22°），限速俯仰；炮口/炮弹方向随俯仰变化
## - 履带：按速度/转向播放 GLB 自带的履带骨骼动画；下载的履带车辆实录循环声
## - 装填：每次开火后需要 reload_time 秒装填，期间不能开火；准心圆环显示装填进度
## - 音效：全部为下载的 CC0 素材（来源见 CREDITS.md）

const PROJECTILE_SCENE: PackedScene = preload("res://scenes/Projectile.tscn")
const TRACK_ANIM_FORWARD := "TankArmature|Tank_Forward"
const MUZZLE_FLASH_TIME: float = 0.11
const MUZZLE_FLASH_TEXTURE: Texture2D = preload("res://assets/vfx/muzzle_flash.png")
const SMOKE_TEXTURE: Texture2D = preload("res://assets/vfx/smoke_puff.png")
const AIM_COLLISION_MASK: int = 1 | 4   # 世界(1) + 可摧毁目标(4)

@export_group("Movement")
## 最大前进速度（米/秒）。
@export var max_forward_speed: float = 8.3333
## 最大倒车速度（米/秒）。
@export var max_reverse_speed: float = 2.8
## 向目标速度加速时的加速度（米/秒²）。
@export var acceleration: float = 2.55
## 起步时逐渐建立驱动力，避免按键瞬间达到最大加速度。
@export_range(0.0, 1.0, 0.01) var throttle_ramp_time := 0.18
## 松开油门、反向制动或超过目标速度时的减速度（米/秒²）。
@export var deceleration: float = 10.0
## 空格急刹，按住期间锁住行驶和转向输入。
@export var hard_brake_rate: float = 23.0
## 上坡时最高速度的削减系数（每 1.0 坡度削减比例，0.3 坡度约 -22.5%）。
@export var uphill_slowdown: float = 0.75
## 下坡时最高速度的增益系数（每 1.0 坡度增加比例，0.3 坡度约 +16.5%）。
@export var downhill_boost: float = 0.55

@export_group("Steering")
## 最大转向角速度（度/秒）；正值表示左转（绕 +Y）。
@export var turn_speed_deg: float = 36.0
## 转向角加速度（度/秒²）。
@export var turn_acceleration: float = 80.0
## 转向角减速度（度/秒²）。
@export var turn_deceleration: float = 110.0

@export_group("Turret")
## 为 true 时炮塔/火炮自动追踪虚拟准心下的世界瞄准点；测试可关闭后手动设角。
@export var reticle_aim_enabled: bool = true
## 炮塔最大回转角速度（度/秒）。
@export var turret_traverse_speed_deg: float = 38.0
## 火炮最大俯角（度，负值向下）。
@export var gun_pitch_min_deg: float = -8.0
## 火炮最大仰角（度，正值向上）。
@export var gun_pitch_max_deg: float = 22.0
## 火炮俯仰角速度（度/秒）。
@export var gun_pitch_speed_deg: float = 30.0
## 准心射线最大距离（米）。
@export var max_aim_distance: float = 90.0
## 每次开火后的装填时间（秒）；装填期间无法开火，准心圆环显示装填进度。
@export var reload_time: float = 2.5
## 炮弹初速度（米/秒）。
@export var projectile_speed: float = 200.0

@export_group("Body Dynamics")
## 车身俯仰弹簧刚度（越大回正越快）。
@export var body_pitch_stiffness: float = 85.0
## 车身俯仰阻尼（欠阻尼时会有自然的轻微过冲回弹）。
@export var body_pitch_damping: float = 16.0
## 车身侧倾弹簧刚度。
@export var body_roll_stiffness: float = 70.0
## 车身侧倾阻尼。
@export var body_roll_damping: float = 14.5
## 行驶路面晃动产生的最大侧倾幅度（度，随负载缩放）。
@export var road_sway_roll_deg: float = 0.16
## 行驶路面晃动产生的最大俯仰幅度（度，随车速缩放）。
@export var road_sway_pitch_deg: float = 0.10

@export_group("Recoil")
## 开火时炮管沿炮架后退距离（米）。
@export var recoil_gun_distance: float = 0.28
## 开火时炮管炮口上跳角度（度）。
@export var recoil_gun_pitch_deg: float = 1.5
## 开火时给车体的俯仰角速度冲量（弧度/秒）：车头轻微上翘、车身小幅摇晃（阻尼弹簧模型）。
@export var recoil_hull_impulse: float = 0.22
## 车体后坐摇摆的弹簧刚度（越大回正越快）。
@export var recoil_hull_stiffness: float = 110.0
## 车体后坐摇摆的阻尼（欠阻尼时会有一次轻微反向回弹后停稳）。
@export var recoil_hull_damping: float = 9.5
## 炮管上跳/后坐的衰减速度。
@export var recoil_decay_per_sec: float = 6.0

@export_group("Dispersion")
## 静止且炮塔稳定时的最小散布半径（度），对应准心环的最小半径。
@export var base_dispersion_deg: float = 0.65
## 准心环可表示的最大散布（度）。
@export var max_dispersion_deg: float = 8.0
## 满速行驶时的额外散布（度）。
@export var move_dispersion_deg: float = 3.6
## 满速转向时的额外散布（度）。
@export var hull_turn_dispersion_deg: float = 1.35
## 炮塔满速回转时的额外散布（度）。
@export var turret_turn_dispersion_deg: float = 1.8
## 火炮满速俯仰时的额外散布（度）。
@export var gun_pitch_dispersion_deg: float = 0.5
## 每次开火后立即增加的散布（度），随后逐渐衰减。
@export var fire_bloom_deg: float = 2.0
## 开火额外散布的衰减速度（度/秒）。
@export var bloom_decay_per_sec: float = 1.6
## 扩圈速度（度/秒）。
@export var dispersion_expand_rate: float = 8.0
## 缩圈速度（度/秒）。
@export var dispersion_shrink_rate: float = 1.8

@export_group("Physics")
@export var gravity: float = 20.0

@export_group("Audio")
## 待机引擎音高。
@export var engine_idle_pitch: float = 0.62
## 最高速时相对待机音高的增量。
@export var engine_pitch_range: float = 0.43
## 待机引擎音量（dB）。
@export var engine_idle_db: float = -18.0
## 最高速时引擎音量（dB）。
@export var engine_max_db: float = -10.0
## 履带循环声最大音量（dB）。
@export var track_max_db: float = -12.0
## 开火音效音量（dB）。
@export var fire_db: float = -1.0

## 当前带符号速度（米/秒）：正值前进，负值倒车。
var _slip_velocity := Vector2.ZERO
var current_speed: float = 0.0
## 当前带符号转向角速度（度/秒）：正值左转。
var turn_speed_current: float = 0.0
## 炮塔目标角度（弧度，相对底盘，[-PI, PI]）。
var turret_target_yaw: float = 0.0
## 火炮目标俯仰角（弧度，正值向上）。
var gun_pitch_target_rad: float = 0.0
## 为 false 时忽略玩家输入（仍保留物理与惯性）。
var input_enabled: bool = true
var arena_mode := false
var arena_reload := 0.0
var auto_drive := Vector2.ZERO
## 已开火次数（调试/测试用）。
var shots_fired: int = 0

@onready var _model: Node3D = $Model
@onready var turret_pivot: Node3D = $Model/TurretPivot
@onready var gun_pitch: Node3D = $Model/TurretPivot/GunPitch
@onready var muzzle: Marker3D = $Model/TurretPivot/GunPitch/Muzzle
@onready var _scope_camera: Camera3D = $Model/TurretPivot/GunPitch/Muzzle/ScopeCamera
@onready var gun: MeshInstance3D = $Model/TurretPivot/GunPitch/Gun
@onready var track_anim: AnimationPlayer = $Model/AnimationPlayer
@onready var engine_player: AudioStreamPlayer = $EngineSound
@onready var track_player: AudioStreamPlayer = $TrackSound
@onready var fire_player: AudioStreamPlayer = $FireSound

var _gun_rest_position: Vector3
var _recoil_tween: Tween
var _reload_left: float = 0.0
var _flash_left: float = 0.0
var _flash_core: MeshInstance3D
var _muzzle_flash: MeshInstance3D
var _flash_light: OmniLight3D
var _muzzle_smoke: GPUParticles3D
var _flash_fire: GPUParticles3D
var _exhaust_smoke: GPUParticles3D
var _fire_burst_left: float = 0.0
var _smoke_bursts: int = 0
var _terrain: Node
var _prev_speed: float = 0.0
var _drive_ramp := 0.0
var _smoothed_accel: float = 0.0
var _vibration_time: float = 0.0
var _body_pitch: float = 0.0
var _body_pitch_vel: float = 0.0
var _body_roll: float = 0.0
var _body_roll_vel: float = 0.0
var _support_height := 0.0
var _terrain_pitch_smooth: float = 0.0
var _terrain_roll_smooth: float = 0.0
var _sway_time: float = 0.0
var _dispersion_deg: float = 0.65
var _fire_bloom_deg: float = 0.0
var _recoil_kick: float = 0.0
var _recoil_angle: float = 0.0
var _recoil_ang_vel: float = 0.0
var _prev_turret_yaw_disp: float = 0.0
var _prev_gun_pitch_disp: float = 0.0
var _turret_rate_ratio: float = 0.0
var _pitch_rate_ratio: float = 0.0
## 最近一发炮弹的随机落点偏差（度，测试/调试用）。
var last_shot_error_deg: float = 0.0
var last_shot_yaw_error_deg: float = 0.0
var last_shot_pitch_error_deg: float = 0.0
var last_shot_direction: Vector3 = Vector3.FORWARD
var _drive_silent_db: float = -80.0
# Quaternius 骨架循环一遍，每条直线段的链节前进 0.42 m。
const LINK_PITCH := 0.42
const TRACK_HALF_WIDTH := 1.20
@onready var _track_skeleton: Skeleton3D = $Model/Hull/TankArmature/Skeleton3D
var _track_clip: Animation
var _track_bones := PackedInt32Array()
var _track_sides := PackedInt32Array()
var _track_phase := Vector2.ZERO
var _track_velocity := Vector2.ZERO
var _aim_target_point: Vector3 = Vector3.ZERO
var _aiming_at_target: bool = false
var _aim_frozen: bool = false


func _ready() -> void:
	_fit_vintage_model()
	_gun_rest_position = gun.position
	_build_muzzle_flash()
	_build_exhaust_smoke()
	_terrain = get_tree().get_first_node_in_group("terrain")

	_setup_loop_player(engine_player)
	_setup_loop_player(track_player)
	engine_player.pitch_scale = engine_idle_pitch
	engine_player.volume_db = _drive_silent_db
	engine_player.stop()
	track_player.pitch_scale = 0.85
	track_player.volume_db = _drive_silent_db
	track_player.stop()
	fire_player.volume_db = fire_db

	_bind_tracks()
	ride.bind(_track_skeleton,self)

	# 游戏内锁定并隐藏鼠标（居中）；准心固定屏幕中央，鼠标移动控制相机（见 CameraRig）。
	# 按 Esc 由 PauseMenu 呼出鼠标与选项菜单。
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	_update_chassis(delta)
	_update_suspension(delta)
	_update_turret(delta)
	_update_dispersion(delta)
	_update_firing(delta)
	_update_muzzle_flash(delta)
	_update_audio(delta)


# ---------------------------------------------------------------------------
# 底盘
# ---------------------------------------------------------------------------

func grade_speed(requested: float,grade: float) -> float:
	var rise := grade*signf(requested)
	if rise<=0.0:
		return requested*clampf(1.0-rise*downhill_boost,1.0,1.4)
	var grip := maxf(0.0,1.0-rise*uphill_slowdown)
	return requested*grip*(1.0-smoothstep(0.55,1.0,rise))


const REPAIR_SECONDS := 10.0
var track_time := Vector2.ZERO
var track_gaps := Vector2.ZERO


func _stop_drive() -> void:
	current_speed = 0.0
	turn_speed_current = 0.0
	_drive_ramp = 0.0
	_slip_velocity = Vector2.ZERO
	_track_velocity = Vector2.ZERO
	velocity = Vector3.ZERO


func disable_track(side: int,end: float) -> void:
	if track_time[side]>0: return
	track_time[side] = REPAIR_SECONDS
	track_gaps[side] = end
	ride.materials[0].set_shader_parameter("gaps",track_gaps)
	_stop_drive()


func repair_label() -> String:
	var side := "双侧" if minf(track_time.x,track_time.y)>0 else ("左" if track_time.x>0 else "右")
	return "%s履带维修  %.1f 秒" % [side,ceilf(maxf(track_time.x,track_time.y)*10)/10]


func _update_chassis(delta: float) -> void:
	if track_time!=Vector2.ZERO:
		for i in 2:
			if track_time[i]<=0: continue
			track_time[i] -= delta
			if track_time[i]<0.0001:
				track_time[i] = 0
				track_gaps[i] = 0
				ride.materials[0].set_shader_parameter("gaps",track_gaps)
		_stop_drive()
		return
	var throttle: float = Input.get_axis("move_back", "move_forward") if input_enabled else auto_drive.y
	var steer: float = Input.get_axis("turn_right", "turn_left") if input_enabled else auto_drive.x

	var braking := input_enabled and Input.is_action_pressed("hard_brake")
	if braking:
		throttle = 0.0
		steer = 0.0

	# --- 纵向速度：加速度 / 减速度 ---
	var forward_axis := -global_transform.basis.z
	var target_speed := 0.0
	if throttle > 0.0:
		target_speed = throttle * max_forward_speed
	elif throttle < 0.0:
		target_speed = throttle * max_reverse_speed

	# 取实际行驶方向的坡度。陡坡上驱动力逐渐衰减，失去附着后沿下坡方向滑移。
	var slope := Vector2.ZERO
	if _terrain!=null:
		slope = _terrain.get_slope(global_position.x,global_position.z)
	var grade := slope.dot(Vector2(forward_axis.x,forward_axis.z))
	target_speed = grade_speed(target_speed,grade)
	var slip := smoothstep(1.0,1.73205,slope.length()) if not braking else 0.0
	_slip_velocity = Vector2.ZERO if braking else _slip_velocity.move_toward(-slope.normalized()*slip*3.5,6.0*delta)
	if slope.length()>=1.0 and grade*current_speed>0:
		current_speed = 0.0
	if slope.length()>=1.0 and grade*target_speed>0:
		target_speed = 0.0

	if is_zero_approx(target_speed) or absf(throttle) <= 0.01 or current_speed * target_speed < 0.0:
		_drive_ramp = 0.0
		current_speed = move_toward(current_speed, 0.0, (hard_brake_rate if braking else deceleration) * delta)
	else:
		_drive_ramp = move_toward(_drive_ramp, 1.0, delta / maxf(throttle_ramp_time, delta))
		# 接近巡航速度时平缓收力，避免达到限速时突然点头。
		var fraction := absf(current_speed) / maxf(absf(target_speed), 0.001)
		var rate := acceleration * _drive_ramp * (1.0 - 0.45 * smoothstep(0.65, 1.0, fraction))
		if fraction > 1.0:
			rate = deceleration
		current_speed = move_toward(current_speed, target_speed, rate * delta)

	# --- 转向角速度：角加速度 / 角减速度 ---
	# Player steering describes the tail direction in reverse. AI supplies yaw directly.
	if input_enabled and current_speed < -0.001:
		steer = -steer
	var target_turn := steer * turn_speed_deg
	if absf(steer) > 0.01:
		var turn_rate := turn_acceleration
		if turn_speed_current * target_turn < 0.0 or absf(target_turn) < absf(turn_speed_current):
			turn_rate = turn_deceleration
		turn_speed_current = move_toward(turn_speed_current, target_turn, turn_rate * delta)
	else:
		turn_speed_current = move_toward(turn_speed_current, 0.0, turn_deceleration * (3.0 if braking else 1.0) * delta)

	rotate_y(deg_to_rad(turn_speed_current) * delta)

	# --- 沿底盘朝向（-Z）移动 ---
	velocity.x = forward_axis.x * current_speed + _slip_velocity.x
	velocity.z = forward_axis.z * current_speed + _slip_velocity.y
	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= gravity * delta
	move_and_slide()
	# 正面受阻时清空积累的车速，避免脱离墙面时突然前冲。
	if is_on_wall() and absf(get_position_delta().dot(forward_axis)) < 0.00001:
		current_speed = 0.0
		_drive_ramp = 0.0
	_update_track_animation(forward_axis, delta)
	if _terrain!=null and is_on_floor() and _terrain.get("tracks")!=null:
		_terrain.tracks.stamp(self)


## 当前速度大小（米/秒），用于 UI 显示。
func get_speed() -> float:
	var axis := -global_transform.basis.z
	return (Vector2(axis.x,axis.z)*current_speed+_slip_velocity).length()


## 带符号速度（米/秒）：正值前进，负值倒车。
func get_signed_speed() -> float:
	var axis := -global_transform.basis.z
	return current_speed+_slip_velocity.dot(Vector2(axis.x,axis.z))


# ---------------------------------------------------------------------------
# 真实感：三色迷彩、悬挂姿态、排气白烟
# ---------------------------------------------------------------------------

## 新模型只替换显示网格。下部继续使用原车的动画骨架。
@onready var _running_gear: Node3D = $Model/Hull
var _gear_rest: Transform3D
var ride := preload("res://scripts/Ride.gd").new()
var _kick_offset := 0.0


func _fit_vintage_model() -> void:
	_gear_rest = _running_gear.transform
	var source := preload("res://assets/tank/Vintage.glb").instantiate()
	var body := source.get_node("VintageHull") as MeshInstance3D
	body.owner = null
	body.reparent(_model, false)
	var top := turret_pivot.get_node("Turret") as MeshInstance3D
	top.mesh = source.get_node("VintageTop").mesh
	top.transform = Transform3D.IDENTITY
	# VintageTop 的原点已移至旋转底座中心，偏移量只在父节点施加一次。
	turret_pivot.position = Vector3(0, 1.47, -0.24)
	gun_pitch.position = Vector3(0, 0.055, -1.04)
	gun.mesh = source.get_node("VintageSlide").mesh
	gun.transform = Transform3D.IDENTITY
	muzzle.position = Vector3(0, 0, -1.77)
	source.free()
	var imported := body.mesh.surface_get_material(0) as StandardMaterial3D
	var paint := ShaderMaterial.new()
	paint.shader = preload("res://assets/tank/tank_camo.gdshader")
	paint.set_shader_parameter("paint_map", imported.albedo_texture)
	paint.set_shader_parameter("surface_map", imported.roughness_texture)
	paint.set_shader_parameter("relief_map", imported.normal_texture)
	for part in [body, top, gun]:
		part.material_override = paint
	_build_trim()

	var skeleton := _running_gear.get_node("TankArmature/Skeleton3D")
	var original := skeleton.get_node("Tank_body") as MeshInstance3D
	var wheels := ArrayMesh.new()
	wheels.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, original.mesh.surface_get_arrays(4))
	wheels.surface_set_material(0, original.mesh.surface_get_material(4))
	original.mesh = wheels


func _build_trim() -> void:
	var collar := CylinderMesh.new()
	collar.height = 0.082
	collar.top_radius = 0.81
	collar.bottom_radius = 0.85
	collar.radial_segments = 64
	var dark_steel := StandardMaterial3D.new()
	dark_steel.albedo_color = Color("353b31")
	dark_steel.metallic = 0.52
	dark_steel.roughness = 0.71
	collar.material = dark_steel
	var base := MeshInstance3D.new()
	base.name = "Turntable"
	base.mesh = collar
	base.position = Vector3(0, 1.241, turret_pivot.position.z)
	_model.add_child(base)
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	var finish := StandardMaterial3D.new()
	finish.vertex_color_use_as_albedo = true
	finish.roughness = 0.68
	finish.metallic = 0.35
	mesh.material = finish
	var pieces: Array = []
	for sign_x: float in [-1.0, 1.0]:
		var x := sign_x * 0.435
		pieces.append([Vector3(x, 1.116, 1.55), Vector3(0.77, 0.065, 0.7), Color("252b25")])
		for i in 10:
			pieces.append([Vector3(x, 1.16, 1.27 + i * 0.062), Vector3(0.70, 0.026, 0.035), Color("5b5b46")])
		for i in 5:
			var z := -1.54 + 0.77 * i
			pieces.append([Vector3(sign_x * 1.51, 0.69, z), Vector3(0.065, 0.39, 0.75), Color("464939")])
			for dz in [-0.28, 0.28]:
				pieces.append([Vector3(sign_x * 1.55, 0.80, z + dz), Vector3(0.025, 0.044, 0.044), Color("90896d")])
		pieces.append([Vector3(sign_x * 0.81, 0.90, 2.10), Vector3(0.27, 0.17, 0.13), Color("282922")])
		pieces.append([Vector3(sign_x * 0.81, 0.90, 2.17), Vector3(0.19, 0.085, 0.026), Color("c23623")])
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = pieces.size()
	for i in pieces.size():
		batch.set_instance_transform(i, Transform3D(Basis.from_scale(pieces[i][1]), pieces[i][0]))
		batch.set_instance_color(i, pieces[i][2].srgb_to_linear())
	var trim := MultiMeshInstance3D.new()
	trim.name = "VintageTrim"
	trim.multimesh = batch
	_model.add_child(trim)
	var badge := Label3D.new()
	badge.text = "07"
	badge.font_size = 76
	badge.pixel_size = 0.0028
	badge.outline_size = 0
	badge.modulate = Color("d0cdb5")
	badge.position = Vector3(0, 0.16, 1.315)
	turret_pivot.add_child(badge)


## 视觉悬挂：加速抬头、刹车/减速点头、转向侧倾、发动机与行驶微震。
## 仅作用于 Model 视觉节点；碰撞体、相机支点与物理移动不受影响。
func _track_support(delta: float) -> float:
	if _terrain == null:
		return 0.0
	if not is_on_floor():
		return move_toward(_support_height,0.0,delta*1.8)
	var heights := PackedFloat32Array()
	var dx := 0.0
	var dz := 0.0
	var mean := 0.0
	# 对称采样的最小二乘平面。X 为横向，前进方向为局部 -Z。
	for side in [-1.2,1.2]:
		for i in range(-2,3):
			var p := global_transform * Vector3(side,0,i*0.84)
			var h: float = _terrain.sample_height(p.x,p.z)
			heights.append(h)
			dx += h*side
			dz += h*i*0.84
			mean += h*0.1
	dx /= 10.0*1.2*1.2
	dz /= 20.0*0.84*0.84
	var weight := 1.0-exp(-24.0*delta)
	_terrain_pitch_smooth = lerpf(_terrain_pitch_smooth,atan(-dz),weight)
	_terrain_roll_smooth = lerpf(_terrain_roll_smooth,atan(dx*cos(_terrain_pitch_smooth)),weight)
	# 坡顶给最高支点留少量余量，沟底允许履带中段悬空。
	var highest := mean
	for j in 10:
		var plane: float = dx*(-1.2 if j<5 else 1.2)+dz*(j%5-2)*0.84
		highest = maxf(highest,heights[j]-plane)
	var offset := lerpf(mean,highest,0.26)-global_position.y
	return clampf(offset,-2.5,0.18)


func _update_suspension(delta: float) -> void:
	if _model == null:
		return
	var inv_delta := 1.0 / maxf(delta, 0.0001)
	var raw_accel := (current_speed - _prev_speed) * inv_delta
	_prev_speed = current_speed
	# 指数平滑加速度（类似一维卡尔曼/低通滤波），避免加速度突变造成车身生硬抖动
	_smoothed_accel = lerpf(_smoothed_accel, raw_accel, 1.0 - exp(-6.0 * delta))
	var speed_ratio := clampf(absf(current_speed) / maxf(max_forward_speed, 0.001), 0.0, 1.0)
	var turn_ratio := clampf(turn_speed_current / maxf(turn_speed_deg, 0.001), -1.0, 1.0)

	# --- 后坐力衰减与车体欠阻尼弹簧摇摆（车头轻微翘起 -> 回落 -> 轻微回摆 -> 停稳） ---
	_recoil_kick = maxf(0.0, _recoil_kick - recoil_decay_per_sec * delta)
	var recoil_accel := -recoil_hull_stiffness * _recoil_angle - recoil_hull_damping * _recoil_ang_vel
	_recoil_ang_vel += recoil_accel * delta
	_recoil_angle += _recoil_ang_vel * delta
	if absf(_recoil_angle) < 0.00015 and absf(_recoil_ang_vel) < 0.002:
		_recoil_angle = 0.0
		_recoil_ang_vel = 0.0

	# 从两条履带的支撑面计算坡度，悬挂弹簧仅作用于车身。
	_support_height = _track_support(delta)


	var is_static := absf(current_speed) < 0.001 and absf(turn_speed_current) < 0.01

	# --- 车身姿态目标：加速抬头/减速点头 + 转向外倾 + 带限多频“路面晃动”波 ---
	var desired_pitch := 0.0
	var desired_roll := 0.0
	if not is_static:
		var load_ratio := clampf(speed_ratio * 0.8 + absf(turn_ratio) * 0.4, 0.0, 1.0)
		_sway_time += delta * clampf(speed_ratio * 0.9 + absf(turn_ratio) * 0.4, 0.0, 1.2)
		var sway_roll := (0.55 * sin(_sway_time * 2.1 + 0.3) + 0.30 * sin(_sway_time * 3.7 + 1.4) + 0.15 * sin(_sway_time * 5.9 + 2.1)) * deg_to_rad(road_sway_roll_deg) * load_ratio
		var sway_pitch := (0.50 * sin(_sway_time * 2.6 + 1.0) + 0.32 * sin(_sway_time * 4.3 + 0.2) + 0.18 * sin(_sway_time * 7.1 + 2.7)) * deg_to_rad(road_sway_pitch_deg) * speed_ratio
		desired_pitch = clampf(_smoothed_accel * 0.006, -0.022, 0.018) + sway_pitch
		desired_roll = -turn_ratio * speed_ratio * 0.021 + sway_roll

	# --- 二阶弹簧-阻尼车身姿态（自然过冲/回弹/摇晃） ---
	var pitch_acc := body_pitch_stiffness * (desired_pitch - _body_pitch) - body_pitch_damping * _body_pitch_vel
	_body_pitch_vel += pitch_acc * delta
	_body_pitch += _body_pitch_vel * delta
	var roll_acc := body_roll_stiffness * (desired_roll - _body_roll) - body_roll_damping * _body_roll_vel
	_body_roll_vel += roll_acc * delta
	_body_roll += _body_roll_vel * delta
	if is_static:
		_smoothed_accel = 0.0
		# 静止时让弹簧残余尽快衰减并归零，保证完全静止时没有任何抖动
		if absf(_body_pitch) < 0.003 and absf(_body_pitch_vel) < 0.02:
			_body_pitch = 0.0
			_body_pitch_vel = 0.0
		if absf(_body_roll) < 0.003 and absf(_body_roll_vel) < 0.02:
			_body_roll = 0.0
			_body_roll_vel = 0.0

	_model.rotation.x = _terrain_pitch_smooth + _body_pitch + _recoil_angle
	_model.rotation.z = _terrain_roll_smooth + _body_roll
	if is_static and _body_pitch == 0.0 and _body_roll == 0.0 and _recoil_angle == 0.0 and _recoil_ang_vel == 0.0:
		if absf(_terrain_pitch_smooth) < 0.0012:
			_terrain_pitch_smooth = 0.0
		if absf(_terrain_roll_smooth) < 0.0012:
			_terrain_roll_smooth = 0.0
		if absf(_model.rotation.x) < 0.0012:
			_model.rotation.x = 0.0
		if absf(_model.rotation.z) < 0.0012:
			_model.rotation.z = 0.0

	# --- 行进路面微震（仅移动时）+ 坡面视觉下压 ---
	_vibration_time += delta
	var vib_y := 0.0
	if speed_ratio > 0.001:
		var vib_amp := 0.0012 * speed_ratio
		vib_y = sin(_vibration_time * 34.0) * vib_amp * 0.6 + sin(_vibration_time * 13.0 + 1.3) * vib_amp
	var y_offset := _support_height + vib_y
	_model.position = Vector3(0.0, y_offset, 0.0)
	# 履带随坡面贴地，车身在悬挂上独立俯仰、侧倾和回弹。
	var grade := Basis.from_euler(Vector3(_terrain_pitch_smooth, 0, _terrain_roll_smooth))
	var contact := Transform3D(grade, Vector3.UP * (y_offset - vib_y))
	_running_gear.transform = _model.transform.affine_inverse() * contact * _gear_rest
	ride.update(delta,global_transform*contact,_terrain,_track_velocity,is_on_floor())


## 视觉倾斜姿态（俯仰角, 侧倾角，单位：度；含地形、车身弹簧与后坐摇摆），测试/调试用。
func get_visual_tilt_deg() -> Vector2:
	if _model == null:
		return Vector2.ZERO
	return Vector2(rad_to_deg(_model.rotation.x), rad_to_deg(_model.rotation.z))


## 当前后坐力冲量 0..1（1 = 刚开火，随时间衰减），测试/调试用。
func get_recoil_kick() -> float:
	return _recoil_kick


## 炮管相对静止位置的后坐位移（米，正值=向后），测试/调试用。
func get_gun_recoil_offset() -> float:
	return gun.position.z - _gun_rest_position.z


## 车体后坐摇摆的当前俯仰偏移（度，正值=车头上翘），测试/调试用。
func get_hull_recoil_angle_deg() -> float:
	return rad_to_deg(_recoil_angle)


## 车尾排气白烟（随行驶/转向自动开关），测试/调试用。
func is_exhaust_emitting() -> bool:
	return _exhaust_smoke != null and _exhaust_smoke.emitting


func _build_exhaust_smoke() -> void:
	_exhaust_smoke = GPUParticles3D.new()
	_exhaust_smoke.name = "ExhaustSmoke"
	_exhaust_smoke.amount = 20
	_exhaust_smoke.lifetime = 1.25
	_exhaust_smoke.one_shot = false
	_exhaust_smoke.explosiveness = 0.0
	_exhaust_smoke.randomness = 0.5
	_exhaust_smoke.local_coords = false
	_exhaust_smoke.emitting = false
	_exhaust_smoke.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	_exhaust_smoke.visibility_aabb = AABB(Vector3(-8.0, -4.0, -10.0), Vector3(16.0, 10.0, 20.0))
	_exhaust_smoke.fixed_fps = 60

	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0.0, 0.75, 0.65)
	process.spread = 13.0
	process.initial_velocity_min = 0.7
	process.initial_velocity_max = 1.6
	process.gravity = Vector3(0.0, 0.55, 0.0)
	process.damping_min = 0.4
	process.damping_max = 0.9
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -30.0
	process.angular_velocity_max = 30.0
	process.scale_min = 0.28
	process.scale_max = 0.5
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.08

	var scale_curve := Curve.new()
	scale_curve.max_value = 2.0
	scale_curve.add_point(Vector2(0.0, 0.35))
	scale_curve.add_point(Vector2(0.3, 0.9))
	scale_curve.add_point(Vector2(1.0, 1.8))
	var scale_tex := CurveTexture.new()
	scale_tex.curve = scale_curve
	process.scale_curve = scale_tex

	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.15, 0.6, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(0.42, 0.41, 0.39, 0.28),
		Color(0.63, 0.62, 0.58, 0.13),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var color_tex := GradientTexture1D.new()
	color_tex.gradient = gradient
	process.color_ramp = color_tex
	_exhaust_smoke.process_material = process

	var quad := QuadMesh.new()
	quad.size = Vector2(0.75, 0.75)
	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.albedo_texture = SMOKE_TEXTURE
	smoke_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	smoke_mat.vertex_color_use_as_albedo = true
	smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smoke_mat.billboard_keep_scale = true
	smoke_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	smoke_mat.disable_receive_shadows = true
	smoke_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	quad.material = smoke_mat
	_exhaust_smoke.draw_pass_1 = quad
	add_child(_exhaust_smoke)
	_exhaust_smoke.position = Vector3(0.65, 1.03, 1.87)


# ---------------------------------------------------------------------------
# 炮塔与火炮俯仰（虚拟准心自动瞄准）
# ---------------------------------------------------------------------------

## 炮塔相对底盘的当前水平角度（度），范围 [-180, 180]；负值=偏右，正值=偏左。
func get_turret_angle_deg() -> float:
	return wrapf(rad_to_deg(turret_pivot.rotation.y), -180.0, 180.0)


## 炮塔目标角度（度，相对底盘）。
func get_turret_target_angle_deg() -> float:
	return wrapf(rad_to_deg(turret_target_yaw), -180.0, 180.0)


## 炮塔世界朝向（弧度，绕 Y）。
func get_turret_world_yaw() -> float:
	return turret_pivot.global_rotation.y


## 火炮当前俯仰角（度）：正值仰角，负值俯角。
func get_gun_pitch_deg() -> float:
	return rad_to_deg(gun_pitch.rotation.x)


## 火炮目标俯仰角（度）。
func get_gun_pitch_target_deg() -> float:
	return rad_to_deg(gun_pitch_target_rad)


## 炮口朝向（世界空间单位向量，随炮塔偏航 + 火炮俯仰）。
func get_barrel_direction() -> Vector3:
	return -muzzle.global_transform.basis.z


## 准心屏幕位置：始终为视口正中央（虚拟准心锚定屏幕中心，鼠标控制相机）。
func get_aim_screen_position() -> Vector2:
	var vp := get_viewport()
	if vp == null:
		return Vector2.ZERO
	return vp.get_visible_rect().get_center()


## 准心当前指向的世界瞄准点（测试/调试用）。
func get_aim_target_point() -> Vector3:
	return _aim_target_point


## 准心当前是否压在可摧毁目标上（准心会变色）。
func is_aiming_at_target() -> bool:
	return _aiming_at_target


## 是否正按住 Shift 冻结炮塔瞄准（镜头可继续转动，炮塔固定指向）。
func is_aim_frozen() -> bool:
	return _aim_frozen


## 程序化调整炮塔角度（度，正值左转）：目标角度与实际角度同时立即改变。
## 注意：reticle_aim_enabled 为 true 时，下一物理帧会被准心自动瞄准覆盖。
func aim_turret(delta_deg: float) -> void:
	var delta_rad := deg_to_rad(delta_deg)
	turret_target_yaw = wrapf(turret_target_yaw + delta_rad, -PI, PI)
	turret_pivot.rotation.y = wrapf(turret_pivot.rotation.y + delta_rad, -PI, PI)


## 立即把炮塔设到指定角度（度，相对底盘）。
## 注意：reticle_aim_enabled 为 true 时，下一物理帧会被准心自动瞄准覆盖。
func set_turret_angle_deg(angle_deg: float) -> void:
	var rad := wrapf(deg_to_rad(angle_deg), -PI, PI)
	turret_target_yaw = rad
	turret_pivot.rotation.y = rad


## 立即设置火炮俯仰角（度），测试/复位用。
func set_gun_pitch_deg(angle_deg: float) -> void:
	var clamped := clampf(angle_deg, gun_pitch_min_deg, gun_pitch_max_deg)
	gun_pitch_target_rad = deg_to_rad(clamped)
	gun_pitch.rotation.x = gun_pitch_target_rad


## 炮口世界坐标（测试/调试用）。
func get_muzzle_position() -> Vector3:
	return muzzle.global_position


func _update_turret(delta: float) -> void:
	# 按住 Shift（freeze_aim）时冻结炮塔/火炮瞄准目标：镜头仍可自由转动，炮塔保持指向；
	# 松开后恢复自动跟随中央准心。
	var freeze := reticle_aim_enabled and Input.is_action_pressed("freeze_aim")
	if freeze and not _aim_frozen:
		# 旋转中按住 Shift 时立即停在当前角度，清除尚未完成的转动。
		turret_target_yaw = turret_pivot.rotation.y
		gun_pitch_target_rad = gun_pitch.rotation.x - _kick_offset
	_aim_frozen = freeze
	if reticle_aim_enabled and not _aim_frozen:
		_update_aim_target_from_crosshair()

	# --- 炮塔偏航：限速回转 ---
	var diff := angle_difference(turret_pivot.rotation.y, turret_target_yaw)
	if absf(diff) < 0.00001:
		turret_pivot.rotation.y = turret_target_yaw
	else:
		var max_step := deg_to_rad(turret_traverse_speed_deg) * delta
		turret_pivot.rotation.y = wrapf(turret_pivot.rotation.y + clampf(diff, -max_step, max_step), -PI, PI)

	# --- 火炮俯仰：限速转动并夹在 [min, max] 内 ---
	var pitch_limit_min := deg_to_rad(gun_pitch_min_deg)
	var pitch_limit_max := deg_to_rad(gun_pitch_max_deg)
	var pitch_target := clampf(gun_pitch_target_rad, pitch_limit_min, pitch_limit_max)
	var rest_pitch := gun_pitch.rotation.x - _kick_offset
	var pitch_diff := pitch_target - rest_pitch
	var pitch_max_step := deg_to_rad(gun_pitch_speed_deg) * delta
	var new_pitch := clampf(rest_pitch + clampf(pitch_diff, -pitch_max_step, pitch_max_step), pitch_limit_min, pitch_limit_max)
	# 开火后坐：炮口上跳（随 _recoil_kick 衰减回正）
	_kick_offset = _recoil_kick * deg_to_rad(recoil_gun_pitch_deg)
	gun_pitch.rotation = Vector3(clampf(new_pitch + _kick_offset, pitch_limit_min - 0.12, pitch_limit_max + 0.12), 0.0, 0.0)



func _update_aim_target_from_crosshair() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		return
	_aiming_at_target = false
	var screen_pos := get_aim_screen_position()
	var ray_origin := cam.project_ray_origin(screen_pos)
	var ray_dir := cam.project_ray_normal(screen_pos)
	var view_distance := cam.far if arena_mode or ray_dir.y > 0.95 else max_aim_distance
	var aim_point := ray_origin + ray_dir * view_distance

	var world := get_world_3d()
	if world != null:
		var space := world.direct_space_state
		if space != null:
			var query := PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + ray_dir * view_distance, 3 if arena_mode else AIM_COLLISION_MASK)
			query.exclude = [get_rid()]
			query.collide_with_areas = false
			query.collide_with_bodies = true
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				var collider: Object = hit.get("collider")
				if collider != null and collider.has_method("get_aim_point"):
					# 准心压在可摧毁目标上：自动锁定目标中心，避免擦边。
					aim_point = collider.get_aim_point()
					_aiming_at_target = true
				else:
					aim_point = hit.get("position", aim_point)
	_aim_target_point = aim_point
	# 开镜视角独立于模型，过渡过程只读取观察方向。
	if cam == _scope_camera:
		turret_target_yaw = wrapf(cam.global_rotation.y - global_rotation.y, -PI, PI)
		gun_pitch_target_rad = clampf(cam.global_rotation.x, deg_to_rad(gun_pitch_min_deg), deg_to_rad(gun_pitch_max_deg))
		return

	var to_aim := aim_point - turret_pivot.global_position
	if to_aim.length_squared() < 0.0001:
		return
	# 世界偏航角：让炮塔 -Z 方向在水平面上指向 to_aim；再换算为相对底盘的局部角度。
	var desired_world_yaw := atan2(-to_aim.x, -to_aim.z)
	turret_target_yaw = wrapf(desired_world_yaw - global_rotation.y, -PI, PI)
	# 俯仰角：atan2(垂直差, 水平距离)，夹在火炮俯仰范围内。
	var horizontal := Vector2(to_aim.x, to_aim.z).length()
	var desired_pitch := atan2(to_aim.y, maxf(horizontal, 0.05))
	gun_pitch_target_rad = clampf(desired_pitch, deg_to_rad(gun_pitch_min_deg), deg_to_rad(gun_pitch_max_deg))


# ---------------------------------------------------------------------------
# 履带动态效果（模型自带骨骼动画）
# ---------------------------------------------------------------------------

func _bind_tracks() -> void:
	# 只读原始动画曲线，按两侧的行程分别采样，不再按时间播放或切换片段。
	track_anim.stop()
	_track_clip = track_anim.get_animation(TRACK_ANIM_FORWARD)
	for i in _track_clip.get_track_count():
		var bone_name := String(_track_clip.track_get_path(i).get_subname(0))
		_track_bones.append(_track_skeleton.find_bone(bone_name))
		_track_sides.append(0 if bone_name.ends_with(".L") else 1)
	_pose_tracks()


func _pose_tracks() -> void:
	var times := _track_phase * _track_clip.length
	for i in _track_bones.size():
		var time := times[_track_sides[i]]
		var bone := _track_bones[i]
		match _track_clip.track_get_type(i):
			Animation.TYPE_POSITION_3D:
				_track_skeleton.set_bone_pose_position(bone, _track_clip.position_track_interpolate(i, time))
			Animation.TYPE_ROTATION_3D:
				_track_skeleton.set_bone_pose_rotation(bone, _track_clip.rotation_track_interpolate(i, time))


func _update_track_animation(forward: Vector3, delta: float) -> void:
	# 使用碰撞解算后的纵向位移。坡面补入高度差，排除原地落地与侧滑。
	var travel := get_position_delta()
	var distance := travel.dot(forward)
	if absf(distance) < 0.00001:
		distance = 0.0
	elif is_on_floor():
		distance = signf(distance) * Vector2(distance, travel.y).length()
	var arc := deg_to_rad(turn_speed_current) * delta * TRACK_HALF_WIDTH
	var step := Vector2(distance - arc, distance + arc)
	_track_velocity = step / delta
	if step.is_zero_approx():
		return
	_track_phase = (_track_phase + step / LINK_PITCH).posmod(1.0)
	_pose_tracks()


func get_track_anim_state() -> Dictionary:
	return {
		"clip": TRACK_ANIM_FORWARD,
		"speed_scale": maxf(absf(_track_velocity.x), absf(_track_velocity.y)) * _track_clip.length / LINK_PITCH,
		"position": _track_phase.x * _track_clip.length,
		"phase": _track_phase,
		"velocity": _track_velocity,
	}


# ---------------------------------------------------------------------------
# 散布（扩圈 / 缩圈 / 随机落点）
# ---------------------------------------------------------------------------

func _update_dispersion(delta: float) -> void:
	if delta > 0.0:
		_turret_rate_ratio = clampf(
			absf(angle_difference(_prev_turret_yaw_disp, turret_pivot.rotation.y)) /
			(delta * deg_to_rad(maxf(turret_traverse_speed_deg, 0.001))), 0.0, 1.0)
		_pitch_rate_ratio = clampf(
			absf(gun_pitch.rotation.x - _prev_gun_pitch_disp) /
			(delta * deg_to_rad(maxf(gun_pitch_speed_deg, 0.001))), 0.0, 1.0)
	_prev_turret_yaw_disp = turret_pivot.rotation.y
	_prev_gun_pitch_disp = gun_pitch.rotation.x
	_fire_bloom_deg = maxf(0.0, _fire_bloom_deg - bloom_decay_per_sec * delta)
	var target := _compute_dispersion_target()
	if target > _dispersion_deg:
		_dispersion_deg = move_toward(_dispersion_deg, target, dispersion_expand_rate * delta)
	else:
		_dispersion_deg = move_toward(_dispersion_deg, target, dispersion_shrink_rate * delta)
	_dispersion_deg = clampf(_dispersion_deg, base_dispersion_deg, max_dispersion_deg)


func _compute_dispersion_target() -> float:
	var speed_ratio := clampf(absf(current_speed) / maxf(max_forward_speed, 0.001), 0.0, 1.0)
	var turn_ratio := clampf(absf(turn_speed_current) / maxf(turn_speed_deg, 0.001), 0.0, 1.0)
	var target := base_dispersion_deg \
		+ speed_ratio * move_dispersion_deg \
		+ turn_ratio * hull_turn_dispersion_deg \
		+ _turret_rate_ratio * turret_turn_dispersion_deg \
		+ _pitch_rate_ratio * gun_pitch_dispersion_deg \
		+ _fire_bloom_deg
	return clampf(target, base_dispersion_deg, max_dispersion_deg)


## 当前散布半径（度）：决定准心环大小及炮弹随机落点范围（当前值，平滑扩/缩圈）。
func get_dispersion_deg() -> float:
	return _dispersion_deg


## 当前运动状态对应的目标散布（度）。
func get_dispersion_target_deg() -> float:
	return _compute_dispersion_target()


func get_base_dispersion_deg() -> float:
	return base_dispersion_deg


func get_max_dispersion_deg() -> float:
	return max_dispersion_deg


func get_fire_bloom_deg() -> float:
	return _fire_bloom_deg


func get_last_shot_error_deg() -> float:
	return last_shot_error_deg


func get_last_shot_yaw_error_deg() -> float:
	return last_shot_yaw_error_deg


func get_last_shot_pitch_error_deg() -> float:
	return last_shot_pitch_error_deg


func get_last_shot_direction() -> Vector3:
	return last_shot_direction


# ---------------------------------------------------------------------------
# 开火
# ---------------------------------------------------------------------------

func _update_firing(delta: float) -> void:
	_reload_left = maxf(0.0, _reload_left - delta)
	if arena_mode or not input_enabled or _reload_left > 0.0:
		return
	if Input.is_action_pressed("fire"):
		_fire()


## 是否正在装填（开火后到装填完成前为 true；准心圆环此时显示）。
func is_reloading() -> bool:
	return _reload_left > 0.0


## 炮弹是否已装填完毕、可以开火。
func is_reload_ready() -> bool:
	return _reload_left <= 0.0


## 剩余装填时间（秒）。
func get_reload_time_left() -> float:
	return maxf(_reload_left, 0.0)


## 装填进度 0..1（0 = 刚开火，1 = 装填完成）。
func get_reload_progress() -> float:
	var period := arena_reload if arena_mode else reload_time
	if period <= 0.0:
		return 1.0
	return clampf(1.0 - _reload_left / period, 0.0, 1.0)


func _fire() -> void:
	_reload_left = reload_time
	var projectile := PROJECTILE_SCENE.instantiate()
	var container: Node = get_tree().get_first_node_in_group("projectile_root")
	if container == null:
		container = get_tree().current_scene
	if container == null:
		projectile.queue_free()
		return
	var spawn_transform := muzzle.global_transform
	if _scope_camera.current:
		# 避免近处的发光网格填满镜心，只改变渲染距离。
		for visual: GeometryInstance3D in [projectile.get_node("Core"), projectile.get_node("Trail")]:
			visual.visibility_range_begin = 18.0
			visual.visibility_range_begin_margin = 5.0
			visual.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	container.add_child(projectile)
	projectile.global_position = spawn_transform.origin
	projectile.damage = get_meta("game_damage",1)
	# 理想炮管朝向（包含炮塔偏航与火炮俯仰）；实际落点在当前散布圆内随机偏移，
	# 偏移半径按 |N(0, 0.45)| 截断到 [0, spread]，约 68% 落在 0.45R 内、大概率靠近中心。
	var base_dir := -spawn_transform.basis.z
	var spread := _dispersion_deg
	var radial := clampf(absf(randfn(0.0, 0.45)), 0.0, 1.0) * spread
	var phi := randf() * TAU
	var yaw_err_deg := radial * cos(phi)
	var pitch_err_deg := radial * sin(phi)
	var base_yaw := atan2(-base_dir.x, -base_dir.z)
	var base_pitch := asin(clampf(base_dir.y, -1.0, 1.0))
	var shot_yaw := base_yaw + deg_to_rad(yaw_err_deg)
	var shot_pitch := clampf(base_pitch + deg_to_rad(pitch_err_deg), -1.2, 1.2)
	var shot_dir := Vector3(-sin(shot_yaw) * cos(shot_pitch), sin(shot_pitch), -cos(shot_yaw) * cos(shot_pitch))
	projectile.launch(shot_dir, projectile_speed)
	last_shot_yaw_error_deg = yaw_err_deg
	last_shot_pitch_error_deg = pitch_err_deg
	last_shot_error_deg = sqrt(yaw_err_deg * yaw_err_deg + pitch_err_deg * pitch_err_deg)
	last_shot_direction = shot_dir
	shots_fired += 1
	# 开火后扩圈（本次开火使用开火前的散布，之后散布立即增大并缓慢衰减）
	_fire_bloom_deg = minf(_fire_bloom_deg + fire_bloom_deg, 4.0)
	_play_gun_feedback()


func play_arena_feedback(period: float) -> void:
	arena_reload = period
	_reload_left = period
	shots_fired += 1
	_play_gun_feedback()


func _play_gun_feedback() -> void:
	_show_muzzle_flash()
	fire_player.pitch_scale = randf_range(0.95, 1.05)
	if arena_mode and not input_enabled:
		var distant := AudioStreamPlayer3D.new()
		distant.stream = fire_player.stream
		distant.pitch_scale = fire_player.pitch_scale
		distant.bus = "guns"
		distant.volume_db = fire_player.volume_db-4.0
		distant.max_db = distant.volume_db
		distant.unit_size = 34.0
		var listener := get_viewport().get_camera_3d()
		if listener:
			var far_mix := smoothstep(40,300,listener.global_position.distance_to(global_position))
			distant.attenuation_filter_cutoff_hz = lerpf(12500,2200,far_mix)
			distant.attenuation_filter_db = lerpf(-3,-16,far_mix)
		get_parent().add_child(distant)
		distant.global_position = global_position
		distant.finished.connect(distant.queue_free)
		distant.play()
	else:
		fire_player.play()
	# --- 后坐力（仅作用于坦克，镜头不加后坐）：炮管后坐 + 炮口上跳 + 车体轻微翘头摇晃 ---
	_recoil_kick = 1.0
	_recoil_ang_vel += recoil_hull_impulse
	if _recoil_tween != null and _recoil_tween.is_valid():
		_recoil_tween.kill()
	gun.position = _gun_rest_position
	_recoil_tween = create_tween()
	_recoil_tween.tween_property(gun, "position", _gun_rest_position + Vector3(0.0, 0.0, recoil_gun_distance), 0.045) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_recoil_tween.tween_property(gun, "position", _gun_rest_position, 0.39) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _build_muzzle_flash() -> void:
	# 1) 高亮自发光核心球体：提供体积感
	_flash_core = MeshInstance3D.new()
	_flash_core.name = "MuzzleFlashCore"
	var mesh := SphereMesh.new()
	mesh.radius = 0.34
	mesh.height = 0.68
	mesh.radial_segments = 12
	mesh.rings = 6
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.86, 0.5)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.58, 0.16)
	mat.emission_energy_multiplier = 8.0
	mesh.material = mat
	_flash_core.mesh = mesh
	_flash_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	muzzle.add_child(_flash_core)
	_flash_core.position = Vector3(0.0, 0.0, -0.22)
	_flash_core.scale = Vector3(1.3, 1.3, 2.6)
	_flash_core.visible = false

	# 2) 大型广告牌火球贴图（Kenney Particle Pack CC0 fire_01.png，叠加混合）
	_muzzle_flash = MeshInstance3D.new()
	_muzzle_flash.name = "MuzzleFlashSprite"
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var sprite_mat := StandardMaterial3D.new()
	sprite_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sprite_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sprite_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sprite_mat.albedo_texture = MUZZLE_FLASH_TEXTURE
	sprite_mat.albedo_color = Color(1.0, 0.68, 0.32, 1.0)
	sprite_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sprite_mat.billboard_keep_scale = true
	sprite_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	sprite_mat.disable_receive_shadows = true
	sprite_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	quad.material = sprite_mat
	_muzzle_flash.mesh = quad
	_muzzle_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	muzzle.add_child(_muzzle_flash)
	_muzzle_flash.position = Vector3(0.0, 0.0, -0.35)
	_muzzle_flash.scale = Vector3(2.2, 2.2, 2.2)
	_muzzle_flash.visible = false

	# 3) 更强的短时动态光
	_flash_light = OmniLight3D.new()
	_flash_light.name = "FlashLight"
	_flash_light.light_color = Color(1.0, 0.64, 0.28)
	_flash_light.omni_range = 14.0
	_flash_light.light_energy = 0.0
	_flash_light.visible = false
	muzzle.add_child(_flash_light)
	_flash_light.position = Vector3(0.0, 0.0, -0.45)

	# 4) 炮口烟雾爆发（Kenney Particle Pack CC0 smoke_05.png）
	_build_muzzle_smoke()
	# 5) 大型火焰粒子爆发（Kenney Particle Pack CC0 fire_01.png，叠加混合）
	_build_muzzle_fire()
	# 近景特效独占第 20 层。切换到镜内时，上一发尚未散去的粒子也不会遮挡视野。
	const NEAR_FX_LAYER := 20
	for fx in [_flash_core, _muzzle_flash, _muzzle_smoke, _flash_fire]:
		fx.layers = 1 << (NEAR_FX_LAYER - 1)
	_scope_camera.set_cull_mask_value(NEAR_FX_LAYER, false)


func _build_muzzle_fire() -> void:
	_flash_fire = GPUParticles3D.new()
	_flash_fire.name = "MuzzleFire"
	_flash_fire.amount = 18
	_flash_fire.lifetime = 0.23
	_flash_fire.one_shot = true
	_flash_fire.explosiveness = 1.0
	_flash_fire.randomness = 0.5
	_flash_fire.local_coords = false
	_flash_fire.emitting = false
	_flash_fire.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	_flash_fire.visibility_aabb = AABB(Vector3(-8.0, -8.0, -20.0), Vector3(16.0, 16.0, 28.0))
	_flash_fire.fixed_fps = 60

	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0.0, 0.0, -1.0)
	process.spread = 18.0
	process.initial_velocity_min = 3.5
	process.initial_velocity_max = 11.0
	process.gravity = Vector3(0.0, 0.8, 0.0)
	process.damping_min = 2.5
	process.damping_max = 4.0
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -90.0
	process.angular_velocity_max = 90.0
	process.scale_min = 0.8
	process.scale_max = 1.3
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.18

	var scale_curve := Curve.new()
	scale_curve.max_value = 2.0
	scale_curve.add_point(Vector2(0.0, 0.45))
	scale_curve.add_point(Vector2(0.15, 1.15))
	scale_curve.add_point(Vector2(0.5, 1.35))
	scale_curve.add_point(Vector2(1.0, 0.3))
	var scale_tex := CurveTexture.new()
	scale_tex.curve = scale_curve
	process.scale_curve = scale_tex

	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.15, 0.55, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 0.95, 0.75, 1.0),
		Color(1.0, 0.78, 0.36, 1.0),
		Color(1.0, 0.42, 0.12, 0.75),
		Color(0.45, 0.15, 0.05, 0.0),
	])
	var color_tex := GradientTexture1D.new()
	color_tex.gradient = gradient
	process.color_ramp = color_tex
	_flash_fire.process_material = process

	var quad := QuadMesh.new()
	quad.size = Vector2(2.3, 2.3)
	var fire_mat := StandardMaterial3D.new()
	fire_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fire_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fire_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fire_mat.albedo_texture = MUZZLE_FLASH_TEXTURE
	fire_mat.albedo_color = Color(1.0, 0.78, 0.45, 1.0)
	fire_mat.vertex_color_use_as_albedo = true
	fire_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fire_mat.billboard_keep_scale = true
	fire_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	fire_mat.disable_receive_shadows = true
	fire_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	quad.material = fire_mat
	_flash_fire.draw_pass_1 = quad
	muzzle.add_child(_flash_fire)
	_flash_fire.position = Vector3(0.0, 0.0, -0.45)


func _build_muzzle_smoke() -> void:
	_muzzle_smoke = GPUParticles3D.new()
	_muzzle_smoke.name = "MuzzleSmoke"
	_muzzle_smoke.amount = 20
	_muzzle_smoke.lifetime = 1.45
	_muzzle_smoke.one_shot = true
	_muzzle_smoke.explosiveness = 0.9
	_muzzle_smoke.randomness = 0.45
	_muzzle_smoke.local_coords = false
	_muzzle_smoke.emitting = false
	_muzzle_smoke.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	_muzzle_smoke.visibility_aabb = AABB(Vector3(-10.0, -8.0, -18.0), Vector3(20.0, 18.0, 28.0))
	_muzzle_smoke.fixed_fps = 60

	var process := ParticleProcessMaterial.new()
	process.direction = Vector3(0.0, 0.0, -1.0)
	process.spread = 21.0
	process.initial_velocity_min = 2.5
	process.initial_velocity_max = 6.5
	process.gravity = Vector3(0.0, 1.0, 0.0)
	process.damping_min = 1.6
	process.damping_max = 2.8
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -35.0
	process.angular_velocity_max = 35.0
	process.scale_min = 0.5
	process.scale_max = 0.9
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.22

	var scale_curve := Curve.new()
	scale_curve.max_value = 2.0
	scale_curve.add_point(Vector2(0.0, 0.35))
	scale_curve.add_point(Vector2(0.25, 1.0))
	scale_curve.add_point(Vector2(0.65, 1.55))
	scale_curve.add_point(Vector2(1.0, 2.0))
	var scale_tex := CurveTexture.new()
	scale_tex.curve = scale_curve
	process.scale_curve = scale_tex

	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.1, 0.5, 1.0])
	gradient.colors = PackedColorArray([
		Color(1.0, 1.0, 1.0, 0.0),
		Color(0.74, 0.69, 0.60, 0.39),
		Color(0.80, 0.78, 0.73, 0.18),
		Color(1.0, 1.0, 1.0, 0.0),
	])
	var color_tex := GradientTexture1D.new()
	color_tex.gradient = gradient
	process.color_ramp = color_tex
	_muzzle_smoke.process_material = process

	var quad := QuadMesh.new()
	quad.size = Vector2(2.2, 2.2)
	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.albedo_texture = SMOKE_TEXTURE
	smoke_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	smoke_mat.vertex_color_use_as_albedo = true
	smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	smoke_mat.billboard_keep_scale = true
	smoke_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	smoke_mat.disable_receive_shadows = true
	smoke_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	quad.material = smoke_mat
	_muzzle_smoke.draw_pass_1 = quad
	muzzle.add_child(_muzzle_smoke)
	_muzzle_smoke.position = Vector3(0.0, 0.0, -0.35)


func _show_muzzle_flash() -> void:
	_flash_left = MUZZLE_FLASH_TIME
	_muzzle_flash.transparency = 0.0
	_flash_core.transparency = 0.0
	if _flash_core != null:
		_flash_core.visible = true
		_flash_core.rotation.z = randf() * TAU
		_flash_core.scale = Vector3(randf_range(1.1, 1.5), randf_range(1.1, 1.5), randf_range(2.2, 3.2))
	if _muzzle_flash != null:
		_muzzle_flash.visible = true
		_muzzle_flash.rotation.z = randf() * TAU
		var sprite_scale := randf_range(1.9, 2.7)
		_muzzle_flash.scale = Vector3(sprite_scale, sprite_scale, sprite_scale)
	if _flash_light != null:
		_flash_light.visible = true
		_flash_light.light_energy = 9.0
	if _muzzle_smoke != null and not _scope_camera.current:
		_muzzle_smoke.amount_ratio = get_viewport().get_meta("fx_density",1.0)
		_muzzle_smoke.restart()
		_muzzle_smoke.emitting = true
		_smoke_bursts += 1
	if _flash_fire != null:
		_flash_fire.amount_ratio = get_viewport().get_meta("fx_density",1.0)
		_flash_fire.restart()
		_flash_fire.emitting = true
		_fire_burst_left = _flash_fire.lifetime


func _update_muzzle_flash(delta: float) -> void:
	if _fire_burst_left > 0.0:
		_fire_burst_left = maxf(0.0, _fire_burst_left - delta)
	if _flash_left <= 0.0:
		return
	_flash_left -= delta
	var fade := smoothstep(0.0, MUZZLE_FLASH_TIME * 0.8, _flash_left)
	_flash_light.light_energy = 9.0 * fade
	_muzzle_flash.transparency = 1.0 - fade
	_flash_core.transparency = 1.0 - fade
	if _flash_left <= 0.0:
		if _flash_core != null:
			_flash_core.visible = false
		if _muzzle_flash != null:
			_muzzle_flash.visible = false
		if _flash_light != null:
			_flash_light.visible = false
			_flash_light.light_energy = 0.0


## 测试/调试用：读取开火特效（火光 + 烟雾）的当前状态。
func get_fire_vfx_state() -> Dictionary:
	var flash_texture_path := ""
	if _muzzle_flash != null and _muzzle_flash.mesh is QuadMesh:
		var sm := (_muzzle_flash.mesh as QuadMesh).material as StandardMaterial3D
		if sm != null and sm.albedo_texture != null:
			flash_texture_path = sm.albedo_texture.resource_path
	var smoke_texture_path := ""
	if _muzzle_smoke != null and _muzzle_smoke.draw_pass_1 is QuadMesh:
		var mm := (_muzzle_smoke.draw_pass_1 as QuadMesh).material as StandardMaterial3D
		if mm != null and mm.albedo_texture != null:
			smoke_texture_path = mm.albedo_texture.resource_path
	return {
		"flash_visible": _muzzle_flash != null and _muzzle_flash.visible,
		"core_visible": _flash_core != null and _flash_core.visible,
		"flash_scale": _muzzle_flash.scale.x if _muzzle_flash != null else 0.0,
		"flash_texture": flash_texture_path,
		"light_energy": _flash_light.light_energy if _flash_light != null else 0.0,
		"light_range": _flash_light.omni_range if _flash_light != null else 0.0,
		"smoke_emitting": _muzzle_smoke.emitting if _muzzle_smoke != null else false,
		"smoke_amount": _muzzle_smoke.amount if _muzzle_smoke != null else 0,
		"smoke_lifetime": _muzzle_smoke.lifetime if _muzzle_smoke != null else 0.0,
		"smoke_texture": smoke_texture_path,
		"smoke_bursts": _smoke_bursts,
		"fire_particles_emitting": _fire_burst_left > 0.0,
		"fire_particles_amount": _flash_fire.amount if _flash_fire != null else 0,
		"fire_particles_lifetime": _flash_fire.lifetime if _flash_fire != null else 0.0,
	}


# ---------------------------------------------------------------------------
# 音效
# ---------------------------------------------------------------------------

func _fade_drive_loop(player: AudioStreamPlayer, active: bool, target_db: float, delta: float) -> void:
	if active and not player.playing:
		player.volume_db = _drive_silent_db
		player.play()
	var level := target_db if active else _drive_silent_db
	var rate := 26.0 if active and player.volume_db > -28.0 else 190.0
	player.volume_db = move_toward(player.volume_db, level, rate * delta)
	if not active and player.playing and player.volume_db <= _drive_silent_db:
		player.stop()


func _setup_loop_player(player: AudioStreamPlayer) -> void:
	var wav := player.stream as AudioStreamWAV
	if wav == null:
		return
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = int(round(wav.get_length() * wav.mix_rate))


func _update_audio(delta: float) -> void:
	if engine_player == null or track_player == null:
		return
	var speed_ratio := clampf(absf(current_speed) / max_forward_speed, 0.0, 1.0)
	var turn_ratio := clampf(absf(turn_speed_current) / turn_speed_deg, 0.0, 1.0)
	# 发动机取决于驱动请求，受阻时仍有负荷；履带声只取决于左右履带的实际行程。
	var throttle_now := Input.get_axis("move_back", "move_forward") if input_enabled else auto_drive.y
	if input_enabled and Input.is_action_pressed("hard_brake"):
		throttle_now = 0.0
	var demand := absf(throttle_now)
	var powered := demand > 0.01 or turn_ratio > 0.04
	var effort := clampf(demand * (0.68 + 0.32 * speed_ratio) + turn_ratio * 0.42, 0.0, 1.0)
	var target_engine_pitch := engine_idle_pitch + engine_pitch_range * effort
	var target_engine_db := lerpf(engine_idle_db, engine_max_db, effort)
	var response := 8.0 if target_engine_pitch < engine_player.pitch_scale else 5.0
	engine_player.pitch_scale = lerpf(engine_player.pitch_scale, target_engine_pitch, 1.0 - exp(-response * delta))
	

	# 履带循环声（下载的履带车辆实录，已做无缝循环处理）：音高与音量随速度/转向变化。
	var track_speed := maxf(absf(_track_velocity.x), absf(_track_velocity.y))
	var track_ratio := clampf(track_speed / maxf(max_forward_speed, 0.001), 0.0, 1.0)
	var target_track_db := lerpf(-26.0, track_max_db, track_ratio) 
	var target_track_pitch := lerpf(0.78, 1.04, track_ratio)
	track_player.pitch_scale = lerpf(track_player.pitch_scale, target_track_pitch, clampf(8.0 * delta, 0.0, 1.0))
	if arena_mode and not input_enabled:
		return
	var rolling := track_speed > (0.04 if track_player.playing else 0.08)
	_fade_drive_loop(engine_player, powered, target_engine_db, delta)
	_fade_drive_loop(track_player, rolling, target_track_db, delta)

	# 车尾排气白烟：行驶/转向/给油时喷出，随负载增强。
	if _exhaust_smoke != null:
		var want_exhaust := powered
		if _exhaust_smoke.emitting != want_exhaust:
			_exhaust_smoke.emitting = want_exhaust
		if want_exhaust:
			_exhaust_smoke.amount_ratio = clampf(0.35 + 0.65 * effort, 0.0, 1.0)*get_viewport().get_meta("fx_density",1.0)
			_exhaust_smoke.speed_scale = lerpf(0.8, 1.5, effort)


# ---------------------------------------------------------------------------
# 复位
# ---------------------------------------------------------------------------

## 将坦克复位到指定位置与朝向（弧度），清空惯性、炮塔/火炮角度、履带动画与开火状态。
func reset_state(spawn_position: Vector3, spawn_yaw: float) -> void:
	global_position = spawn_position
	rotation = Vector3(0.0, spawn_yaw, 0.0)
	velocity = Vector3.ZERO
	_slip_velocity = Vector2.ZERO
	current_speed = 0.0
	turn_speed_current = 0.0
	turret_target_yaw = 0.0
	gun_pitch_target_rad = 0.0
	turret_pivot.rotation = Vector3.ZERO
	gun_pitch.rotation = Vector3.ZERO
	_kick_offset = 0.0
	_running_gear.transform = _gear_rest
	ride.reset()
	track_time = Vector2.ZERO
	track_gaps = Vector2.ZERO
	ride.materials[0].set_shader_parameter("gaps",track_gaps)
	_aiming_at_target = false
	_aim_frozen = false
	_prev_speed = 0.0
	_drive_ramp = 0.0
	_smoothed_accel = 0.0
	_vibration_time = 0.0
	_dispersion_deg = base_dispersion_deg
	_fire_bloom_deg = 0.0
	_recoil_kick = 0.0
	_recoil_angle = 0.0
	_recoil_ang_vel = 0.0
	_body_pitch = 0.0
	_body_pitch_vel = 0.0
	_body_roll = 0.0
	_body_roll_vel = 0.0
	_support_height = 0.0
	_terrain_pitch_smooth = 0.0
	_terrain_roll_smooth = 0.0
	_sway_time = 0.0
	_prev_turret_yaw_disp = 0.0
	_prev_gun_pitch_disp = 0.0
	_turret_rate_ratio = 0.0
	_pitch_rate_ratio = 0.0
	last_shot_error_deg = 0.0
	last_shot_yaw_error_deg = 0.0
	last_shot_pitch_error_deg = 0.0
	if _model != null:
		_model.position = Vector3.ZERO
		_model.rotation = Vector3.ZERO
	if _exhaust_smoke != null:
		_exhaust_smoke.emitting = false
	if _recoil_tween != null and _recoil_tween.is_valid():
		_recoil_tween.kill()
	gun.position = _gun_rest_position
	_reload_left = 0.0
	_flash_left = 0.0
	fire_player.stop()
	engine_player.stop()
	track_player.stop()
	track_player.volume_db = _drive_silent_db
	engine_player.volume_db = _drive_silent_db
	engine_player.pitch_scale = engine_idle_pitch
	if _flash_core != null:
		_flash_core.visible = false
	if _muzzle_flash != null:
		_muzzle_flash.visible = false
	if _flash_light != null:
		_flash_light.visible = false
		_flash_light.light_energy = 0.0
	if _muzzle_smoke != null:
		_muzzle_smoke.emitting = false
	if _flash_fire != null:
		_flash_fire.emitting = false
	_fire_burst_left = 0.0
	_track_phase = Vector2.ZERO
	_track_velocity = Vector2.ZERO
	_pose_tracks()
	reset_physics_interpolation()
















