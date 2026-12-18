extends Control
const Pref := preload("res://scripts/Preferences.gd")
## 自由探索与原有目标分别计数。地图朝北，使用地形的道路采样。
const PLACES := {
	"旧教堂": Vector2(-160,15),
	"货运站": Vector2(189,36),
	"西山口": Vector2(-160,-190),
	"松林": Vector2(160,-190),
	"南郊车站": Vector2(0,161),
}
const GOLD := Color("ffbb53")
const INK := Color("112126f5")
var visited := {}
var opened := false
var toast := ""
var remaining := 0.0
var chart: ImageTexture
@onready var job = get_node("../../../Roadwork")
@onready var trial = get_node("../../../Trial")
@onready var world := get_node("../../..")
@onready var player: Node3D = world.get_node("Tank")

func _ready() -> void:
	world.range_reset.connect(_reset)


func _reset() -> void:
	visited.clear()
	opened = false
	remaining = 0
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if player.get("arena_mode") and not event.is_action_pressed("map"):
		return
	if get_tree().paused:
		return
	if event.is_action_pressed("trial"):
		opened = false
		remaining = 0.0
		job.cancel()
		trial.start()
		queue_redraw()
	elif event.is_action_pressed("roadwork"):
		opened = false
		remaining = 0.0
		if job.active and job.nearest>=0:
			job.cancel()
		else:
			trial.cancel()
			job.start()
		queue_redraw()
	elif event.is_action_pressed("map"):
		opened = not opened
		if opened and not chart:
			_build_map()
		queue_redraw()


func _build_map() -> void:
	var ground := world.get_node("Ground")
	var img := Image.create(300,300,false,Image.FORMAT_RGB8)
	for y in 300:
		for x in 300:
			var p := Vector2(x*2-300,y*2-300)
			var road: Vector2 = ground.road_distances(p.x,p.y)
			var color := Color("354945")
			if absf(p.y-ground.RIVER_Z)<15:
				color = Color("497f94")
			elif p.y < -158 and p.x > 0:
				color = Color("285144")
			elif ground.sample_height(p.x,p.y)>6:
				color = Color("575947")
			if minf(road.x,road.y)<5:
				color = Color("a7aba2")
			img.set_pixel(x,y,color)
	chart = ImageTexture.create_from_image(img)


func _process(delta: float) -> void:
	if player.get("arena_mode"):
		if opened: queue_redraw()
		return
	if remaining > 0:
		remaining -= delta
		queue_redraw()
	var pos := Vector2(player.position.x,player.position.z)
	for title in PLACES:
		if not visited.has(title) and pos.distance_to(PLACES[title]) <= 18:
			visited[title] = true
			toast = "已到达  %s     %d / %d" % [title,visited.size(),PLACES.size()]
			if visited.size() == PLACES.size():
				toast = "探索完成    全部地标已到达"
			remaining = 3
			queue_redraw()
	if opened or trial.active or job.active:
		queue_redraw()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	if not opened:
		if trial.active:
			_draw_trial(font)
		elif job.active:
			_draw_job(font)
		elif remaining > 0:
			var anchor := Vector2(size.x*0.5-145,32)
			draw_rect(Rect2(anchor,Vector2(290,41)),INK)
			draw_string(font,anchor+Vector2(0,27),toast,HORIZONTAL_ALIGNMENT_CENTER,290,18,GOLD)
		return
	var width := minf(minf(size.x-44,size.y-108),640)
	var corner := (size-Vector2.ONE*width)*0.5+Vector2.DOWN*10
	var centre := corner+Vector2.ONE*width*0.5
	var scale_factor := width/600.0
	draw_rect(Rect2(corner-Vector2(12,48),Vector2(width+24,width+64)),INK)
	var heading := "地标探索    %d / 5" % visited.size()
	if player.get("arena_mode"):
		heading = "战场地图    蓝队 / 可见敌车"
	elif job.active:
		heading = "道路清障    %d / 3" % job.cleared.count(true)
	draw_string(font,corner+Vector2(0,-16),heading,0,-1,19,GOLD)
	draw_string(font,corner+Vector2(width-120,-16),"↑ 北    "+Pref.key("map")+" 关闭",0,-1,17)
	draw_texture_rect(chart,Rect2(corner,Vector2.ONE*width),false)
	if player.get("arena_mode"):
		var duel = world.get_node("Duel")
		for i in duel.units.size():
			if duel.hp[i]<=0 or not duel.tags_visible[i]: continue
			var pos: Vector3 = duel.units[i].position
			var marker := centre+Vector2(pos.x,pos.z)*scale_factor
			draw_circle(marker,6,INK)
			draw_circle(marker,4,duel.BLUE if i<duel.TEAM else duel.RED)
			if i==duel.watching: draw_circle(marker,8,Color.WHITE,false,2)
		return
	if trial.active:
		var last: Vector2 = corner+(trial.START+Vector2.ONE*300)*scale_factor
		for i in trial.GATES.size():
			var next: Vector2 = centre+trial.GATES[i]*scale_factor
			draw_line(last,next,GOLD if i>=trial.index else Color("73c3a4"),3,true)
			draw_circle(next,7 if i==trial.index else 3,Color.WHITE)
			last = next
	for title in PLACES:
		var p: Vector2 = centre+PLACES[title]*scale_factor
		var tint := GOLD if visited.has(title) else Color.WHITE
		draw_circle(p,7,INK)
		draw_circle(p,5,tint,visited.has(title),2)
		draw_string_outline(font,p+Vector2(-24,-13),title,0,-1,16,5,INK)
		draw_string(font,p+Vector2(-24,-13),title,0,-1,16,tint)
	if job.active:
		for i in job.sites.size():
			var at: Vector2 = centre+job.location(i)*scale_factor
			draw_circle(at,12,INK)
			draw_circle(at,10,Color("73d7af") if job.cleared[i] else GOLD)
			draw_string(font,at+Vector2(-10,5),str(i+1),HORIZONTAL_ALIGNMENT_CENTER,20,15,INK)
	draw_set_transform(centre+Vector2(player.position.x,player.position.z)*scale_factor,-player.rotation.y)
	draw_colored_polygon(PackedVector2Array([Vector2(0,-12),Vector2(8,9),Vector2(0,5),Vector2(-8,9)]),GOLD)


func _time_string(seconds: float) -> String:
	var ticks := floori(seconds*100)
	return "%02d:%02d.%02d" % [floori(seconds/60.0),floori(seconds)%60,ticks%100]


func _draw_trial(font: Font) -> void:
	var anchor := Vector2(size.x-358,26)
	draw_rect(Rect2(anchor,Vector2(330,88)),INK)
	draw_rect(Rect2(anchor,Vector2(4,88)),GOLD)
	var i: int = trial.index
	var done: bool = i==trial.GATES.size()
	var caption := "松林越野    完赛" if done else "松林越野    %02d / %02d" % [i+1,trial.GATES.size()]
	draw_string(font,anchor+Vector2(19,32),caption,0,-1,18,GOLD)
	draw_string(font,anchor+Vector2(198,32),_time_string(trial.elapsed),0,-1,19)
	var info := "起步计时    穿过黄色门柱"
	if done:
		info = "最佳  %s     %s 再跑一次" % [_time_string(trial.best),Pref.key("trial")]
	elif trial.running:
		var pos := Vector2(player.position.x,player.position.z)
		var to: Vector2 = trial.GATES[i]-pos
		var missed: bool = to.dot(trial.direction(i))<=0.0
		info = "%s   %d m" % [trial.NAMES[i],roundi(to.length())]
		if missed:
			info += "    返回正向通过"
		var pointer := anchor+Vector2(299,61)
		var angle := Vector2.UP.angle_to(to)+player.rotation.y
		var shape := PackedVector2Array()
		for v in [Vector2(0,-12),Vector2(9,10),Vector2(0,6),Vector2(-9,10)]:
			shape.append(pointer+v.rotated(angle))
		draw_colored_polygon(shape,GOLD)
	draw_string(font,anchor+Vector2(19,66),info,0,-1,17)


func _draw_job(font: Font) -> void:
	var anchor := Vector2(size.x-372,26)
	var n: int = job.nearest
	var count: int = job.cleared.count(true)
	var green := Color("85e2ba")
	var tint := green if n<0 or job.flash_time>0 else GOLD
	draw_rect(Rect2(anchor,Vector2(344,112)),INK)
	draw_rect(Rect2(anchor,Vector2(4,112)),tint)
	var caption := "道路清障" if job.flash_time<=0 else "路段已恢复通行"
	if n<0:
		caption = "清障完成"
	draw_string(font,anchor+Vector2(18,29),caption,0,-1,19,tint)
	draw_string(font,anchor+Vector2(279,29),"%d / 3" % count,0,-1,18,tint)
	var hint := Pref.key("roadwork")+" 再接一单   "+Pref.key("reset_range")+" 重置"
	var detail := "三处道路已全部恢复通行"
	if n>=0:
		var site: Array = job.SITES[job.sites[n]]
		detail = "%d   %s  ·  %s" % [n+1,site[0],job.TYPES[job.types[n]]]
		hint = Pref.key("map")+" 查看全部地点   "+Pref.key("roadwork")+" 取消"
		if job.distance<=job.RANGE:
			hint = Pref.key("hard_brake")+" 停车" if player.velocity.length()>0.2 else "按住 %s 清理   %.1f 秒" % [Pref.key("clear_road"),job.HOLD_TIME*(1-job.progress)]
		draw_string(font,anchor+Vector2(241,62),"%d m" % roundi(job.distance),HORIZONTAL_ALIGNMENT_RIGHT,80,17)
		var to: Vector2 = job.location(n)-Vector2(player.position.x,player.position.z)
		var angle := Vector2.UP.angle_to(to)+player.rotation.y
		var pointer := anchor+Vector2(306,87)
		var arrow := PackedVector2Array()
		for v in [Vector2(0,-11),Vector2(8,9),Vector2(0,5),Vector2(-8,9)]:
			arrow.append(pointer+v.rotated(angle))
		draw_colored_polygon(arrow,GOLD)
	draw_string(font,anchor+Vector2(18,62),detail,0,-1,17)
	draw_string(font,anchor+Vector2(18,93),hint,0,-1,16,Color("bbccca"))
	if job.progress>0:
		draw_rect(Rect2(anchor+Vector2(4,108),Vector2(340*job.progress,4)),GOLD)
