extends CanvasLayer
const Pref := preload("res://scripts/Preferences.gd")
@onready var settings = $"../Settings"
## 正式游戏入口。保留 Main.tscn 供编辑场景和单项测试。
enum Page { HOME, READY, COUNTDOWN, PLAY, RESULT, EXIT }
var page := Page.HOME
var previous := Page.HOME
var duel_mode := true
var countdown := 0.0
var result := 0
var fleet := preload("res://scripts/Fleet.gd").new()
var vehicle_label: Label
var music := AudioStreamPlayer.new()
var music_gain := 0.0
var shade := GradientTexture2D.new()
var screen := Control.new()
var buttons := VBoxContainer.new()
var showcase := Camera3D.new()
var orbit := 0.0
var return_button := Button.new()
const GOLD := Color("ffbd55")
const PAPER := Color("f1f5ec")
const INK := Color("09171bed")
const CYAN := Color("64def2")
const RED := Color("ff7465")
@onready var world := get_parent()
@onready var duel = $"../Duel"
@onready var ui = $"../UI"
@onready var menu = $"../UI/Root/PauseMenu"
@onready var rig = $"../CameraRig"
@onready var player = $"../Tank"


func _ready() -> void:
	fleet.load_choice(player)
	music.name = "MenuMusic"
	var loop: AudioStreamWAV = preload("res://assets/audio/district_dusk.wav").duplicate()
	loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	loop.loop_end = int(loop.get_length()*loop.mix_rate)
	music.stream = loop
	music.volume_db = -80
	add_child(music)
	get_tree().auto_accept_quit = false
	get_window().close_requested.connect(confirm_exit)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0,0.38,1.0])
	gradient.colors = PackedColorArray([Color("051217ff"),Color("051217eb"),Color("05121700")])
	shade.gradient = gradient
	shade.width = 512
	shade.height = 4
	shade.fill_to = Vector2.RIGHT
	add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.draw.connect(_draw)
	screen.add_child(buttons)
	buttons.add_theme_constant_override("separation",11)
	world.add_child.call_deferred(showcase)
	duel.finished.connect(_finish)
	var list: VBoxContainer = menu.resume_button.get_parent()
	return_button.text = "返回主菜单"
	return_button.custom_minimum_size.y = 38
	list.add_child(return_button)
	list.move_child(return_button,list.get_child_count()-2)
	return_button.pressed.connect(home)
	menu.resume_button.text = "继续游戏     ESC"
	list.get_node("../MenuTitle").text = "游戏暂停"
	menu.sensitivity_slider.get_parent().hide()
	menu.volume_slider.get_parent().hide()
	var options: Button = list.get_node("DefaultsButton")
	options.text = "游戏设置"
	options.pressed.disconnect(menu._restore_defaults)
	options.pressed.connect(settings.open)
	menu._style_menu()
	menu.quit_button.pressed.disconnect(menu._on_quit_pressed)
	menu.quit_button.pressed.connect(confirm_exit)
	menu.reset_button.pressed.disconnect(menu._on_reset_pressed)
	menu.reset_button.pressed.connect(restart)
	home.call_deferred()


func _process(dt: float) -> void:
	if not is_node_ready():
		return
	var in_menu := page in [Page.HOME,Page.READY] or (page==Page.EXIT and previous in [Page.HOME,Page.READY])
	var gain: float = settings.saved.get("music",55)*0.006 if in_menu else 0.0
	if gain>0 and not music.playing:
		music.play()
	music_gain = move_toward(music_gain,gain,dt*0.45)
	music.volume_db = linear_to_db(maxf(0.0001,music_gain))
	if gain==0 and music_gain==0 and music.playing:
		music.stop()
	if page in [Page.HOME,Page.READY] and showcase.is_inside_tree():
		orbit += dt*0.12
		var angle := 0.85+sin(orbit)*0.19
		showcase.position = player.position+Vector3(sin(angle)*8.2,2.25,cos(angle)*8.2)
		var target: Vector3 = player.position+Vector3.UP*1.17
		showcase.look_at(target)
		showcase.look_at(target-showcase.global_basis.x*2.3)
	if page==Page.COUNTDOWN:
		countdown -= dt
		if countdown<=0:
			page = Page.PLAY
			get_tree().paused = false
			duel.playing = true
	if duel_mode and page==Page.PLAY:
		ui.get_node("Root/Reticle").visible = duel.hp[0]>0
	if page!=Page.PLAY or duel_mode:
		screen.queue_redraw()


func _input(event: InputEvent) -> void:
	if settings.opened: return
	if page==Page.PLAY and duel_mode and not menu.visible and event.is_action_pressed("reset_range"):
		get_viewport().set_input_as_handled()
		restart()
		return
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if page==Page.READY and event.keycode in [KEY_LEFT,KEY_RIGHT]:
		get_viewport().set_input_as_handled()
		_cycle(-1 if event.keycode==KEY_LEFT else 1)
		return
	if event.keycode==KEY_ESCAPE and page!=Page.PLAY:
		get_viewport().set_input_as_handled()
		match page:
			Page.HOME: confirm_exit()
			Page.EXIT: back()
			_: home()
	


func _clear_buttons() -> void:
	for b in buttons.get_children():
		buttons.remove_child(b)
		b.queue_free()
	buttons.visible = false
	screen.queue_redraw()


func _button(title: String,action: Callable,primary:=false) -> void:
	var b := Button.new()
	b.text = title
	b.custom_minimum_size = Vector2(370,57)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.add_theme_font_size_override("font_size",21)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal","hover","pressed","focus"]:
		var style := StyleBoxFlat.new()
		style.content_margin_left = 23
		style.bg_color = GOLD if primary else Color("1d343be8")
		if state=="hover":
			style.bg_color = style.bg_color.lightened(0.16)
		if state=="pressed":
			style.bg_color = style.bg_color.darkened(0.17)
		if state=="focus":
			style.draw_center = false
			style.set_border_width_all(2)
			style.border_color = PAPER
		b.add_theme_stylebox_override(state,style)
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(key,INK if primary else PAPER)
	buttons.add_child(b)
	b.pressed.connect(action)
	buttons.visible = true
	if primary:
		b.grab_focus()


func _overlay(next: int) -> void:
	page = next
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_clear_buttons()
	buttons.position = Vector2(screen.size.x*0.075,screen.size.y*0.52)
	buttons.size = Vector2(370,0)


var practice: Node

func _remove_practice() -> void:
	if is_instance_valid(practice):
		world.range_reset.disconnect(practice.reset_practice)
		world.remove_child(practice)
		practice.queue_free()
		practice = null


func home() -> void:
	_remove_practice()
	if menu.visible:
		menu.close_menu()
	duel.stop()
	world.reset_range()
	player.reset_state(Vector3(0,0,36),PI)
	ui.visible = false
	showcase.fov = 49
	showcase.make_current()
	_overlay(Page.HOME)
	_button("小队遭遇战                7  V  7",prepare.bind(true),true)
	_button("自由驾驶与挑战",prepare.bind(false))
	_button("游戏设置",settings.open)
	_button("退出游戏",confirm_exit)


func prepare(vs_ai: bool) -> void:
	duel_mode = vs_ai
	_overlay(Page.READY)
	_button("开始游戏                         ›",start,true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",6)
	buttons.add_child(row)
	
	for side in [-1,0,1]:
		if side==0:
			vehicle_label = Label.new()
			vehicle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			vehicle_label.add_theme_font_size_override("font_size",23)
			vehicle_label.add_theme_color_override("font_color",GOLD)
			vehicle_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			vehicle_label.text = fleet.NAMES[fleet.selected]
			row.add_child(vehicle_label)
		else:
			_button("‹" if side<0 else "›",_cycle.bind(side))
			var arrow := buttons.get_child(-1) as Button
			arrow.custom_minimum_size = Vector2(58,50)
			arrow.focus_mode = Control.FOCUS_NONE
			arrow.reparent(row)
	_button("返回主菜单",home)


func _cycle(step: int) -> void:
	fleet.apply(player,fleet.selected+step)
	vehicle_label.text = fleet.NAMES[fleet.selected]
	screen.queue_redraw()


func _hud() -> void:
	ui.visible = true
	for node in ui.get_node("Root").get_children():
		if node!=menu:
			node.visible = not duel_mode and node.name not in ["CenterBanner","ScopeMask"]
	ui.set_process(true)
	ui.get_node("Root/Reticle").visible = true
	ui.get_node("Root/Instruments").process_mode = Node.PROCESS_MODE_DISABLED if duel_mode else Node.PROCESS_MODE_PAUSABLE
	ui.get_node("Root/Reticle").process_mode = Node.PROCESS_MODE_PAUSABLE
	ui.get_node("Root/Atlas").visible = true
	ui.get_node("Root/Atlas").process_mode = Node.PROCESS_MODE_PAUSABLE


func start() -> void:
	_remove_practice()
	if page==Page.READY: fleet.save_choice()
	music.stop()
	music_gain = 0.0
	music.volume_db = -80.0
	_clear_buttons()
	duel.stop()
	world.reset_range()
	_hud()
	if duel_mode:
		duel.prepare()
		countdown = 3.0
		page = Page.COUNTDOWN
		get_tree().paused = true
	else:
		practice = duel.VEHICLE.instantiate()
		practice.set_script(preload("res://scripts/Practice.gd"))
		practice.name = "PracticeTank"
		world.add_child(practice)
		page = Page.PLAY
		get_tree().paused = false
	rig.camera.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	rig.suppress_mouse_for(180)


func restart() -> void:
	if menu.visible:
		menu.close_menu()
	start()


func _finish(outcome: int) -> void:
	result = outcome
	_overlay(Page.RESULT)
	_button("再来一局",start,true)
	_button("返回主菜单",home)
	_button("退出游戏",confirm_exit)


func confirm_exit() -> void:
	if settings.opened:
		settings.cancel()
	if page==Page.EXIT:
		return
	previous = page
	if menu.visible:
		menu._save_options()
		menu.hide()
	_overlay(Page.EXIT)
	_button("取消",back,true)
	_button("确认退出",_quit_game)


func _quit_game() -> void:
	set_process(false)
	set_process_input(false)
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for button in buttons.get_children():
		button.disabled = true
	music.stop()
	# 固定帧率测试可能在混音线程释放最后一个播放实例前退出。
	var deadline := Time.get_ticks_msec()+90
	while Time.get_ticks_msec()<deadline:
		await get_tree().process_frame
	get_tree().quit()


func back() -> void:
	match previous:
		Page.PLAY:
			_clear_buttons()
			page = Page.PLAY
			menu.open_menu()
		Page.COUNTDOWN:
			_clear_buttons()
			page = Page.COUNTDOWN
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		Page.READY: prepare(duel_mode)
		Page.RESULT: _finish(result)
		_: home()


func _text(pos: Vector2,s: String,font_size: int,color:=PAPER,width:=-1.0,align:=HORIZONTAL_ALIGNMENT_LEFT) -> void:
	screen.draw_string(ThemeDB.fallback_font,pos,s,align,width,font_size,color)


func _draw() -> void:
	var size := screen.size
	var center := size*0.5
	if page in [Page.PLAY,Page.COUNTDOWN]:
		if not duel_mode or menu.visible or ui.get_node("Root/Atlas").opened:
			return
		_draw_duel(size)
		if page==Page.COUNTDOWN:
			screen.draw_rect(Rect2(Vector2.ZERO,size),Color(0,0.04,0.06,0.36))
			_text(Vector2(0,center.y-48),"全域遭遇战     /     准备",23,PAPER,size.x,HORIZONTAL_ALIGNMENT_CENTER)
			_text(Vector2(0,center.y+65),str(ceili(countdown)),103,GOLD,size.x,HORIZONTAL_ALIGNMENT_CENTER)
		return
	var x := size.x*0.075
	var y := size.y*0.52
	buttons.position = Vector2(x,y)
	screen.draw_rect(Rect2(Vector2.ZERO,size),Color("05121832" if page in [Page.HOME,Page.READY] else "061318a8"))
	var extent := maxf(size.x*0.56,620)
	screen.draw_texture_rect(shade,Rect2(0,0,extent,size.y),false)
	screen.draw_rect(Rect2(x,y-265,46,4),GOLD)
	_text(Vector2(x+60,y-257),"DISTRICT   /   07",17,GOLD)
	var title := "钢铁小镇"
	var sub := "全域遭遇战   •   工业城镇   •   北岸松林"
	var note := "选择模式，准备出发"
	match page:
		Page.READY:
			title = "小队遭遇战" if duel_mode else "自由驾驶"
			sub = "蓝队 7 辆   /   红队 7 辆   /   150 秒   /   %s 地图" % Pref.key("map") if duel_mode else "%s 地图     %s 道路清障     %s 松林越野" % [Pref.key("map"),Pref.key("roadwork"),Pref.key("trial")]
			note = "%s开镜，%s开火。命中护板可格挡，擦碰可跳弹。" % [Pref.key("scope"),Pref.key("fire")] if duel_mode else "出生点前方偏左有无限生命练习车。"
		Page.RESULT:
			title = "胜利" if result>0 else ("惜败" if result<0 else "平局")
			sub = "剩余生命     蓝队  %d     /     红队  %d" % [duel.health(0),duel.health(1)]
			note = "本局用时  %.1f 秒      命中  %d 次    格挡与跳弹  %d 次" % [duel.elapsed,duel.hits,duel.blocked]
		Page.EXIT:
			title = "退出游戏？"
			sub = "本局进度不会保留"
			note = "已保存的越野纪录与设置不受影响。"
	if page==Page.READY:
		var idx := fleet.selected
		var pos := Vector2(size.x-415,size.y-160)
		if duel_mode:
			screen.draw_rect(Rect2(pos-Vector2(0,71),Vector2(370,70)),INK)
			_text(pos+Vector2(21,-44),"%s   /   %s装甲    火力 %d    击穿 −%d" % [fleet.ROLES[idx],fleet.PLATING[idx],fleet.POWER[idx],fleet.DAMAGE[idx]],17,CYAN)
			_text(pos+Vector2(21,-14),fleet.TRAITS[idx],16)
			screen.draw_rect(Rect2(pos-Vector2(0,111),Vector2(370,39)),INK)
			_text(pos+Vector2(21,-86),"护板分区",16,GOLD)
			var band := Rect2(pos+Vector2(107,-98),Vector2(240,13))
			screen.draw_rect(band,Color("405160"))
			var width: float = band.size.x*fleet.PANEL_WIDTH[idx]*0.5
			for edge in [band.position.x,band.end.x-width]:
				screen.draw_rect(Rect2(edge,band.position.y,width,band.size.y),GOLD)
		screen.draw_rect(Rect2(pos,Vector2(370,107)),INK)
		screen.draw_rect(Rect2(pos,Vector2(4,107)),GOLD)
		_text(pos+Vector2(21,31),fleet.NOTES[idx],20,GOLD)
		_text(pos+Vector2(21,62),"%d km/h    车体 %d°/s    炮塔 %d°/s" % [fleet.SPEED[idx],fleet.TURN[idx],fleet.TRAVERSE[idx]],17)
		_text(pos+Vector2(21,90),"←   →    切换车辆        %02d   /   03" % [idx+1],16,Color("acc6c9"))
	_text(Vector2(x,y-151),title,76)
	_text(Vector2(x,y-90),sub,21,GOLD)
	_text(Vector2(x,y-46),note,18,Color("c0cfd0"))
	_text(Vector2(x,size.y-43),"%s %s %s %s   驾驶    %s   急刹    滚轮   缩放    ESC   返回" % [Pref.key("move_forward"),Pref.key("turn_left"),Pref.key("move_back"),Pref.key("turn_right"),Pref.key("hard_brake")],16,Color("a2b9bd"))



func _draw_duel(size: Vector2) -> void:
	var c := size*0.5
	var panel := Vector2(c.x-272,19)
	screen.draw_rect(Rect2(panel,Vector2(544,67)),INK)
	for side in 2:
		var tint := RED if side else CYAN
		var x := panel.x+18+314*side
		_text(Vector2(x,panel.y+27),"%s    %d 存活" % ["红队" if side else "蓝队",duel.alive(side)],17,tint)
		for slot in duel.TEAM:
			for j in duel.MAX_HP:
				var at := Vector2(x+slot*30+j*5,panel.y+42)
				screen.draw_rect(Rect2(at,Vector2(4,10)),tint if j<duel.hp[side*duel.TEAM+slot] else Color("34454a"))
	var seconds := ceili(duel.remaining)
	_text(Vector2(0,64),"%02d:%02d" % [floori(seconds/60.0),seconds%60],29,GOLD,size.x,HORIZONTAL_ALIGNMENT_CENTER)
	if duel.flash.x>0:
		screen.draw_rect(Rect2(Vector2.ZERO,size),Color(1,0.13,0.05,duel.flash.x*0.32))
	if duel.hit_time>0 and duel.hp[0]>0:
		var facing: Vector3 = get_viewport().get_camera_3d().global_basis.x
		var source: Vector3 = duel.hit_from
		var angle := Vector2(facing.dot(source),facing.cross(Vector3.UP).dot(source)).angle()
		var alpha := smoothstep(0.0,0.7,float(duel.hit_time))
		var radius := size.y*0.18
		screen.draw_arc(c,radius,angle-0.3,angle+0.3,32,Color(0.22,0.02,0.01,alpha*0.75),10,true)
		screen.draw_arc(c,radius,angle-0.3,angle+0.3,32,Color(1,0.24,0.13,alpha),6,true)
		var dir := Vector2.from_angle(angle)
		var tip := c + dir*(radius+19.0)
		screen.draw_colored_polygon(PackedVector2Array([tip,tip-dir*11+dir.orthogonal()*9,tip-dir*11-dir.orthogonal()*9]),Color(1,0.46,0.22,alpha))
	if duel.flash.y>0:
		for j in 4:
			var d := Vector2.from_angle(PI*0.25+PI*0.5*j)
			screen.draw_line(c+d*25,c+d*38,PAPER,3,true)
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return
	var tags: Array[Rect2] = []
	for i in range(1,duel.COUNT):
		if duel.hp[i]<=0 or i==duel.watching or not duel.tags_visible[i]:
			continue
		var point: Vector3 = duel.units[i].position+Vector3.UP*2.65
		if cam.is_position_behind(point):
			continue
		var p := cam.unproject_position(point)
		if p.x<0 or p.x>size.x or p.y<45 or p.y>size.y:
			continue
		if rig.is_scope_active() and p.distance_to(c)>size.y*0.35:
			continue
		var tint := CYAN if i<duel.TEAM else RED
		var box := Rect2(roundf(p.x)-37,roundf(p.y)-58,74,35)
		for n in 6:
			if not tags.any(func(other): return other.intersects(box)):
				break
			box.position.y -= 45
		if box.position.y<89:
			continue
		tags.append(box)
		screen.draw_rect(box,INK)
		_text(box.position+Vector2(0,19),"维修中" if duel.units[i].track_time!=Vector2.ZERO else "%02d " % (i%duel.TEAM+1)+fleet.ROLES[duel.models[i]],15,tint,74,HORIZONTAL_ALIGNMENT_CENTER)
		for j in 5:
			screen.draw_rect(Rect2(box.position+Vector2(8+j*12,24),Vector2(10,5)),tint if j<duel.hp[i] else Color("485458"))
		screen.draw_line(box.position+Vector2(37,35),p,tint,1.0)
	if duel.hp[0]<=0:
		_text(Vector2(0,size.y-55),"观战中    蓝 %02d" % (duel.watching+1),24,CYAN,size.x,HORIZONTAL_ALIGNMENT_CENTER)
		return
	var base := Vector2(24,size.y-98)
	if player.track_time!=Vector2.ZERO:
		screen.draw_rect(Rect2(base-Vector2(0,38),Vector2(240,34)),INK)
		_text(base+Vector2(15,-14),player.repair_label(),17,GOLD)
		var ratio: float = maxf(player.track_time.x,player.track_time.y)/player.REPAIR_SECONDS
		screen.draw_rect(Rect2(base-Vector2(0,7),Vector2(240*(1-ratio),3)),GOLD)
	elif duel.notice_time>0:
		screen.draw_rect(Rect2(base-Vector2(0,38),Vector2(240,34)),INK)
		_text(base+Vector2(15,-14),duel.notice,17,GOLD)
	elif duel.hp[0]<=3 or duel.hit_time>0:
		var severe: bool = duel.hp[0]<=2
		var status := "严重受损" if severe else ("车体受损" if duel.hp[0]<=3 else "受到撞击")
		screen.draw_rect(Rect2(base-Vector2(0,38),Vector2(240,34)),INK)
		_text(base+Vector2(15,-14),"%s     %d / 5" % [status,duel.hp[0]],17,RED if severe else GOLD)
	screen.draw_rect(Rect2(base,Vector2(240,74)),INK)
	_text(base+Vector2(15,28),"蓝队 / "+fleet.ROLES[duel.models[0]],17,CYAN)
	_text(base+Vector2(136,28),"%02d km/h" % roundi(player.get_speed()*3.6),18)
	for j in 5:
		screen.draw_rect(Rect2(base+Vector2(16+j*42,43),Vector2(38,13)),(RED if duel.hp[0]<=2 else CYAN) if j<duel.hp[0] else Color("354749"))
	var right := Vector2(size.x-297,size.y-98)
	screen.draw_rect(Rect2(right,Vector2(273,74)),INK)
	var left: float = player.get_reload_time_left()
	var state := "装填中    %.1f 秒" % (ceilf(left*10)/10) if left>0 else "已就绪"
	_text(right+Vector2(16,28),state,18,GOLD if left>0 else CYAN)
	_text(right+Vector2(170,28),Pref.key("scope")+("退镜" if rig.is_scope_active() else "开镜"),16)
	screen.draw_rect(Rect2(right+Vector2(16,45),Vector2(241,8)),Color("354749"))
	screen.draw_rect(Rect2(right+Vector2(16,45),Vector2(241*player.get_reload_progress(),8)),GOLD if left>0 else CYAN)
