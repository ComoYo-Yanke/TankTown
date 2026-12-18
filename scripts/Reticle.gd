extends Control
## 中央虚拟准心（锚点固定在屏幕正中央）：
## - 中心点：开镜时显示游戏装甲判定
## - 散布环（常显）：半径随坦克速度/转向/炮塔回转/开火扩圈而扩大，静止/动作变小时缩圈
## - 装填进度：开火后在同一散布环上以琥珀色弧线从 12 点方向顺时针填满，装填完成消失
## - 瞄准镜：右键开关后绘制瞄准镜圆形分划（暗角遮罩由 UI/ScopeMask 负责）

const DOT_RADIUS: float = 3.4
const BASE_RING_RADIUS: float = 11.5
const MAX_RING_RADIUS: float = 64.0
const RING_WIDTH: float = 1.0
## 与 scope_mask.gdshader 的 circle_radius 保持一致（占屏幕高度的比例）。
const SCOPE_CIRCLE_FRACTION: float = 0.42

var _tank: Node
var _rig: Node
var _ring_visible: bool = false
var _reload_progress: float = 0.0
var _dispersion_ring_radius: float = BASE_RING_RADIUS
var _scope_blend: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tank = get_tree().get_first_node_in_group("tank")
	_rig = get_tree().get_first_node_in_group("camera_rig")


func _process(_delta: float) -> void:
	if _tank == null or not is_instance_valid(_tank):
		_tank = get_tree().get_first_node_in_group("tank")
	if _rig == null or not is_instance_valid(_rig):
		_rig = get_tree().get_first_node_in_group("camera_rig")

	_scope_blend = 0.0
	if _rig != null and _rig.has_method("get_scope_blend"):
		_scope_blend = clampf(float(_rig.get_scope_blend()), 0.0, 1.0)

	if _tank != null and _tank.has_method("is_reloading"):
		_ring_visible = bool(_tank.is_reloading())
		_reload_progress = clampf(float(_tank.get_reload_progress()), 0.0, 1.0)
		var base := float(_tank.get_base_dispersion_deg())
		var max_spread := float(_tank.get_max_dispersion_deg())
		var ratio := clampf((float(_tank.get_dispersion_deg()) - base) / maxf(max_spread - base, 0.0001), 0.0, 1.0)
		var zoom_scale := 1.0 + 0.55 * _scope_blend
		_dispersion_ring_radius = (BASE_RING_RADIUS + (MAX_RING_RADIUS - BASE_RING_RADIUS) * sqrt(ratio)) * zoom_scale
	else:
		_ring_visible = false
		_reload_progress = 0.0
	queue_redraw()


var ring_center := Vector2.ZERO
var ring_in_view := false
var indicator := -1


func _physics_process(_dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	ring_in_view = false
	indicator = -1
	if not is_instance_valid(_tank) or cam==null or not is_visible_in_tree():
		return
	if _scope_blend>0.5:
		var rules = _tank.get_parent().get_node_or_null("Duel")
		if rules:
			var center := get_viewport_rect().size*0.5
			var eye := cam.project_ray_origin(center)
			var ray := PhysicsRayQueryParameters3D.create(eye,eye+cam.project_ray_normal(center)*cam.far,3 if _tank.arena_mode else 5,[_tank.get_rid()])
			indicator = rules.preview_contact(cam.get_world_3d().direct_space_state.intersect_ray(ray))
	var start: Vector3 = _tank.get_muzzle_position()
	var end: Vector3 = start+_tank.get_barrel_direction().normalized()*cam.far
	var query := PhysicsRayQueryParameters3D.create(start,end,3 if _tank.arena_mode else 5,[_tank.get_rid()])
	var hit := cam.get_world_3d().direct_space_state.intersect_ray(query)
	var point: Vector3 = hit.get("position",end)
	if cam.is_position_behind(point):
		return
	ring_center = cam.unproject_position(point)
	ring_in_view = get_viewport_rect().has_point(ring_center)


func _draw() -> void:
	var c := size * 0.5
	var vp_size := get_viewport_rect().size
	var scope_r := SCOPE_CIRCLE_FRACTION * vp_size.y
	var sb := smoothstep(0.0, 1.0, _scope_blend)

	if sb > 0.01:
		_draw_scope_crosshair(c, scope_r, sb)
		if is_instance_valid(_tank):
			_draw_limits(c, scope_r, sb)

	# 中央小黑点
	var hint := indicator>=0 and _scope_blend>0.5
	draw_circle(c,5.2 if hint else lerpf(DOT_RADIUS,3.2,sb),Color(0.02,0.02,0.02,0.95))
	if hint:
		draw_circle(c,3.8,Color("56ff87") if indicator==0 else Color("ff3946"),true,-1,true)

	# 黑点固定在鼠标中心。环投影到实际模型指向的第一个场景表面。
	if not ring_in_view:
		return
	c = get_global_transform_with_canvas().affine_inverse() * ring_center
	# 散布环（常显，大小 = 当前散布；瞄准镜内同样显示但限制在镜圈内）
	var r := _dispersion_ring_radius
	if sb > 0.5:
		r = minf(r, scope_r - 8.0)
	var on_target: bool = _tank != null and _tank.has_method("is_aiming_at_target") and bool(_tank.is_aiming_at_target())
	var ring_col := Color(1.0, 0.45, 0.25, 0.92) if on_target else Color(0.96, 0.98, 1.0, 0.78)
	if sb > 0.5:
		ring_col = Color(1.0, 0.52, 0.3, 0.92) if on_target else Color(0.92, 0.94, 0.88, 0.49)
	# 按住 Shift 冻结炮塔瞄准时，散布环变为淡蓝色作为提示
	if _tank != null and _tank.has_method("is_aim_frozen") and bool(_tank.is_aim_frozen()):
		ring_col = Color(0.5, 0.82, 1.0, 0.95)
	draw_arc(c, r, 0.0, TAU, 64, Color(0.02, 0.02, 0.02, 0.4), RING_WIDTH + 1.2, true)
	draw_arc(c, r, 0.0, TAU, 64, ring_col, RING_WIDTH, true)

	# 装填进度：同一圆环上的琥珀色弧线（从 12 点方向顺时针填满）
	if _ring_visible and _reload_progress > 0.002:
		var start_angle := -PI * 0.5
		var end_angle := start_angle + TAU * _reload_progress
		draw_arc(c, r, start_angle, end_angle, 64, Color(0.02, 0.02, 0.02, 0.55), RING_WIDTH + 1.5, true)
		draw_arc(c, r, start_angle, end_angle, 64, Color(1.0, 0.72, 0.28, 0.98), RING_WIDTH + 0.4, true)


func _draw_scope_crosshair(c: Vector2, scope_r: float, alpha: float) -> void:
	# 虚构的蚀刻分划，中央上方留空。短刻线仅作视觉装饰。
	var ink := Color(0.027, 0.037, 0.029, 0.94 * alpha)
	var glow := Color(1.0, 0.57, 0.17, 0.98 * alpha)
	var scale_px := scope_r / 340.0
	var gap := maxf(24.0, _dispersion_ring_radius + 5.0)
	for side: float in [-1.0, 1.0]:
		var axis := Vector2.RIGHT * side
		draw_line(c + axis * gap, c + axis * scope_r * 0.94, ink, 1.5, true)
		var post := c + axis * scope_r * 0.69
		draw_colored_polygon(PackedVector2Array([post, post + axis * 15.0 + Vector2.UP * 4.0,
			c + axis * scope_r * 0.97 + Vector2.UP * 4.0, c + axis * scope_r * 0.97 + Vector2.DOWN * 4.0,
			post + axis * 15.0 + Vector2.DOWN * 4.0]), ink)
		for i in range(1, 13):
			var offset := scope_r * 0.052 * i
			if offset < gap:
				continue
			var mark := c + axis * offset
			var h := (10.0 if i % 4 == 0 else (5.0 if i % 2 == 0 else 3.0)) * scale_px
			draw_line(mark + Vector2.UP * h, mark + Vector2.DOWN * h, ink, 1.5, true)
		var tip := c + Vector2.DOWN * 4.0
		var foot := c + Vector2(7.5 * side, 12.0)
		draw_line(tip, foot, ink, 4.0, true)
		draw_line(tip, foot, glow, 1.8, true)
	var low := c + Vector2.DOWN * scope_r * 0.71
	draw_line(c + Vector2.DOWN * gap, low, ink, 1.5, true)
	draw_line(low, c + Vector2.DOWN * scope_r * 0.97, ink, 7.0, true)
	for i in range(1, 8):
		var y := scope_r * i * 0.085
		if y < gap:
			continue
		var centre := c + Vector2.DOWN * y
		var tick := Vector2.RIGHT * (9.0 if i % 2 else 19.0) * scale_px
		draw_line(centre - tick, centre + tick, ink, 1.6, true)
	for i in 4:
		var a := i * PI * 0.5
		draw_arc(c, scope_r * 0.975, a - 0.06, a + 0.06, 12, ink, 3.0, true)


## 测试/调试用：当前是否处于装填中（琥珀色进度弧可见）。
func is_reload_ring_visible() -> bool:
	return _ring_visible


## 测试/调试用：最近一次绘制的装填进度 0..1。
func get_reload_ring_progress() -> float:
	return _reload_progress


## 测试/调试用：当前散布环半径（像素）。
func get_dispersion_ring_radius() -> float:
	return _dispersion_ring_radius


## 测试/调试用：瞄准镜分划是否可见。
func is_scope_crosshair_visible() -> bool:
	return _scope_blend > 0.5


# 读取鼠标请求的镜头角度，避免画面回弹干扰限位提示。
func _draw_limits(c: Vector2, radius: float, alpha: float) -> void:
	var angle := rad_to_deg(float(_tank.gun_pitch_target_rad))
	for top in [true,false]:
		var margin: float = _tank.gun_pitch_max_deg-angle if top else angle-_tank.gun_pitch_min_deg
		var strength := 1.0-smoothstep(0.0,1.0,margin)
		var p := c + Vector2.UP*radius*(0.78 if top else -0.78)
		var width := Vector2.RIGHT*radius*(0.21+strength*0.09)
		var tint := Color(0.94,0.94,0.84,0.48).lerp(Color(1.0,0.11,0.065,1.0),strength)
		tint.a *= alpha
		draw_line(p-width,p+width,Color(0,0,0,alpha*0.64),4.0+strength,true)
		draw_line(p-width,p+width,tint,1.5+strength*1.6,true)
