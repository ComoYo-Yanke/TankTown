extends Control
## 坐标使用项目的逻辑像素。所有读数与状态在同一次刷新中更新。
const AMBER := Color("ffbf58")
const WHITE := Color("f2f6f4")
const MUTED := Color("b1c5c6")
const DARK := Color("081519d9")
const LINE := Color("a1bdba54")
var remaining := 0
var scoped := false
var total := 0
var _top_speed := 30.0
var _speed := 0.0
var _yaw := 0
var _pitch := 0
var _reload := 0.0
var _gear := "N"


func update_vehicle(vehicle: Node) -> void:
	_top_speed = vehicle.max_forward_speed * 3.6
	_speed = vehicle.get_speed() * 3.6
	_yaw = roundi(vehicle.get_turret_angle_deg())
	_pitch = roundi(vehicle.get_gun_pitch_deg())
	_reload = vehicle.get_reload_time_left()
	var signed_speed: float = vehicle.get_signed_speed()
	_gear = "N" if absf(signed_speed) < 0.02 else ("D" if signed_speed > 0 else "R")
	queue_redraw()


func speed_text() -> String:
	return "%.1f km/h" % _speed


func yaw_text() -> String:
	return "0°" if _yaw == 0 else "%+d°" % _yaw


func pitch_text() -> String:
	return "0°" if _pitch == 0 else "%+d°" % _pitch


func targets_text() -> String:
	return "%d / %d" % [remaining, total]


func _text(at: Vector2, value: String, px: int, tint := WHITE, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(get_theme_default_font(), at, value, align, width, px, tint)


func _plate(at: Vector2, w: float, h: float) -> void:
	draw_set_transform(at)
	draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h - 13),
		Vector2(w - 13, h), Vector2(0, h)]), DARK)
	draw_rect(Rect2(0, 0, 3, h), AMBER)


func _draw() -> void:
	if scoped:
		var tint := Color("9eae96")
		var status := "装填  %.1f s" % _reload if _reload > 0.0 else "就绪"
		_text(Vector2(32, 46), "目标   " + targets_text(), 17, tint)
		_text(Vector2(32, size.y - 34), speed_text(), 17, tint)
		_text(Vector2(size.x - 192, size.y - 34), status, 17, AMBER if _reload > 0 else tint, 160, HORIZONTAL_ALIGNMENT_RIGHT)
		return
	_plate(Vector2(28, 26), 248, 82)
	# 菱形任务标记
	var icon := Vector2(29, 30)
	draw_set_transform(icon + Vector2(28, 26), PI / 4.0)
	draw_rect(Rect2(-9, -9, 18, 18), AMBER, false, 2, true)
	draw_rect(Rect2(-3, -3, 6, 6), AMBER)
	draw_set_transform(Vector2(28, 26))
	_text(Vector2(53, 37), "剩余目标", 18)
	_text(Vector2(139, 39), targets_text(), 24, AMBER, 88, HORIZONTAL_ALIGNMENT_RIGHT)
	var segment := 206.0 / maxi(1, total)
	for i in total:
		draw_rect(Rect2(21 + i * segment, 57, segment - 4, 5), AMBER if i < remaining else LINE)

	_plate(Vector2(28, size.y - 156), 304, 128)
	var hub := Vector2(68, 67)
	for i in 31:
		var ray := Vector2.from_angle(deg_to_rad(135.0 + i * 9.0))
		draw_line(hub + ray * (40 if i % 5 == 0 else 44), hub + ray * 49,
			AMBER if i * _top_speed / 30.0 <= _speed else LINE, 3, true)
	_text(Vector2(13, 74), "%.1f" % _speed, 26, WHITE, 110, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(13, 96), "km/h", 13, MUTED, 110, HORIZONTAL_ALIGNMENT_CENTER)
	_text(Vector2(13, 118), _gear, 15, AMBER, 110, HORIZONTAL_ALIGNMENT_CENTER)
	draw_line(Vector2(134, 19), Vector2(134, 109), LINE)
	_text(Vector2(154, 37), "炮塔", 15, MUTED)
	_text(Vector2(209, 37), yaw_text(), 18, WHITE, 70, HORIZONTAL_ALIGNMENT_RIGHT)
	_text(Vector2(154, 68), "俯仰", 15, MUTED)
	_text(Vector2(209, 68), pitch_text(), 18, WHITE, 70, HORIZONTAL_ALIGNMENT_RIGHT)
	draw_line(Vector2(154, 80), Vector2(279, 80), LINE)
	var state := "装填  %.1f s" % _reload if _reload > 0.0 else "就绪"
	var tint := AMBER if _reload > 0.0 else Color("85e2ba")
	draw_circle(Vector2(159, 100), 4.0, tint, true, -1, true)
	_text(Vector2(174, 106), state, 16, tint)
	if size.x > 950:
		var actions := ["reset_range","","map","trial","roadwork"]
		var titles := ["重置","选项","地图","越野赛","清障"]
		draw_set_transform(Vector2(size.x-644,size.y-70))
		draw_rect(Rect2(0,0,616,42),DARK)
		for i in 5:
			var key := "Esc" if i==1 else preload("res://scripts/Preferences.gd").key(actions[i])
			var x := i*123
			_text(Vector2(x+6,27),key,14,AMBER,51,HORIZONTAL_ALIGNMENT_CENTER)
			_text(Vector2(x+62,27),titles[i],15)
			if i<4: draw_line(Vector2(x+122,11),Vector2(x+122,31),LINE)

