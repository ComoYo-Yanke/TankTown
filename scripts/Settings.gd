extends CanvasLayer
## 暂停与主菜单共用；只在玩家应用后更新运行时和存档。
const Pref := preload("res://scripts/Preferences.gd")
const GOLD := Color("ffbd55")
const PAPER := Color("edf5f5")
const DIM := Color("abc0c4")
const INK := Color("0a191f")
const TABS := ["画质与性能","操作偏好","按键绑定","声音"]
const PROFILE := ["性能优先","均衡","画质优先"]
var saved := {}
var draft := {}
var config_path := Pref.PATH
var opened := false
var listening := ""
var tab := 0
var fields := {}
var panel := Panel.new()
var body := Control.new()
var message: Label
var meter := Label.new()
var timer := 0.0
var previous_focus: Control
var nav: Array[Button] = []
var default_button: Button
@onready var world := get_parent()
@onready var pause = $"../UI/Root/PauseMenu"


func _ready() -> void:
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color("030b11cb")
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(panel)
	panel.add_theme_stylebox_override("panel",_style(INK))
	panel.size = Vector2(1080,698)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.position = -panel.size/2
	panel.offset_left = -540
	panel.offset_right = 540
	panel.offset_top = -349
	panel.offset_bottom = 349
	_text(panel,"游戏设置",40,16,340,50,31,PAPER)
	_text(panel,"DISTRICT   /   07",851,22,189,34,16,GOLD,HORIZONTAL_ALIGNMENT_RIGHT)
	for i in TABS.size():
		nav.append(_button(panel,TABS[i],40+i*252,85,244,48,_page.bind(i)))
	panel.add_child(body)
	body.position = Vector2(40,157)
	body.size = Vector2(1000,444)
	message = _text(panel,"",40,581,1000,34,16,GOLD)
	default_button = _button(panel,"恢复默认",40,627,164,46,_defaults)
	_button(panel,"取消   ESC",686,627,162,46,cancel)
	_button(panel,"应用并返回",862,627,178,46,commit,true)
	dim.visible = false
	add_child(meter)
	meter.position = Vector2(12,4)
	meter.add_theme_font_size_override("font_size",15)
	meter.add_theme_color_override("font_color",Color("bcf8c9"))
	meter.add_theme_constant_override("outline_size",5)
	meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	saved = Pref.read_config(config_path,pause)
	Pref.apply(saved,world)
	meter.visible = saved.meter


func _style(color: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(4)
	return s


func _text(parent: Node,title: String,x: int,y: int,w: int,h: int,px:=18,tint:=PAPER,align:=HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var label := Label.new()
	label.text = title
	label.position = Vector2(x,y)
	label.size = Vector2(w,h)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.horizontal_alignment = align
	label.add_theme_font_size_override("font_size",px)
	label.add_theme_color_override("font_color",tint)
	parent.add_child(label)
	return label


func _paint(b: Button,primary: bool) -> void:
	var color := GOLD if primary else Color("1c353d")
	for state in ["normal","hover","pressed","focus","hover_pressed"]:
		var style := _style(color)
		if state=="hover": style.bg_color = color.lightened(0.14)
		if state=="pressed": style.bg_color = color.darkened(0.16)
		if state=="focus":
			style.draw_center = false
			style.set_border_width_all(2)
			style.border_color = Color("b5d7dc")
		b.add_theme_stylebox_override(state,style)
	for key in ["font_color","font_hover_color","font_pressed_color","font_focus_color"]:
		b.add_theme_color_override(key,INK if primary else PAPER)
	b.add_theme_font_size_override("font_size",18)
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


func _button(parent: Node,title: String,x: int,y: int,w: int,h: int,action: Callable,primary:=false) -> Button:
	var b := Button.new()
	b.position = Vector2(x,y)
	b.size = Vector2(w,h)
	b.text = title
	_paint(b,primary)
	parent.add_child(b)
	b.pressed.connect(action)
	return b


func open() -> void:
	if opened: return
	previous_focus = get_viewport().gui_get_focus_owner()
	draft = saved.duplicate()
	opened = true
	get_child(0).visible = true
	_page(0)
	nav[0].grab_focus()


func _close() -> void:
	listening = ""
	opened = false
	get_child(0).visible = false
	if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree():
		previous_focus.grab_focus()


func cancel() -> void:
	draft = saved.duplicate()
	_close()


func commit() -> void:
	var file := ConfigFile.new()
	for key in draft:
		file.set_value("options",key,draft[key])
	var err := file.save(config_path)
	if err!=OK:
		message.text = "无法保存设置   "+error_string(err)
		return
	saved = draft.duplicate()
	Pref.apply(saved,world)
	meter.visible = saved.meter
	_close()


func _defaults() -> void:
	draft = Pref.defaults()
	_page(tab)
	message.text = "全部设置已恢复为默认值。点击应用后生效。"


func _page(index: int) -> void:
	tab = index
	listening = ""
	fields.clear()
	message.text = ""
	for node in body.get_children():
		body.remove_child(node)
		node.queue_free()
	for i in nav.size():
		_paint(nav[i],tab==i)
	match tab:
		0: _graphics()
		1: _controls()
		2: _bindings()
		3:
			_slider("volume","主音量",0,0,1,"%")
			_slider("music","菜单音乐",1,0,1,"%")
			_slider("motor","引擎",2,0,1,"%")
			_slider("tracks","履带",3,0,1,"%")
			_slider("impacts","撞击、爆炸与呼啸",4,0,1,"%")
			_slider("guns","本车与远处炮声",5,0,1,"%")
			_text(body,"音乐只在主菜单和出发准备时播放，设为 0% 可关闭。",0,354,960,40,17,DIM)


func _preset(n: int) -> void:
	draft.merge(Pref.PRESETS[n],true)
	_page(0)


func _graphics() -> void:
	for i in PROFILE.size():
		fields["preset"+str(i)] = _button(body,PROFILE[i],i*186,0,174,44,_preset.bind(i))
	_text(body,"选择预设后仍可逐项调整",592,0,400,44,17,DIM,HORIZONTAL_ALIGNMENT_RIGHT)
	_choice("scale","3D 渲染比例",0,0,["67%","80%","90%","100%"])
	_choice("aa","多重采样抗锯齿",0,1,["关闭","2×","4×","8×"])
	_choice("shadow","阴影距离",0,2,["关闭","近","中","远"])
	_choice("detail","植被与细节距离",0,3,["近","中","远"])
	_choice("particles","粒子特效",0,4,["精简","标准","丰富"])
	_choice("bloom","辉光",0,5,["关闭","开启"])
	var rates := ["不限制"]
	for i in range(1,Pref.RATES.size()):
		rates.append(str(Pref.RATES[i])+" FPS")
	_choice("fps","帧率上限",1,0,rates)
	_choice("vsync","垂直同步",1,1,["关闭","开启"])
	_choice("fullscreen","显示模式",1,2,["窗口","全屏"])
	_choice("meter","显示帧率",1,3,["关闭","开启"])
	_choice("occlusion","环境光遮蔽",1,4,["关闭","开启"])
	_text(body,"开启垂直同步后，帧率还会受屏幕刷新率限制。",520,347,480,47,16,DIM)
	_profile_state()


func _profile_state() -> void:
	var title := "自定义"
	for i in 3:
		var match_preset := true
		for k in Pref.PRESETS[i]:
			if draft[k]!=Pref.PRESETS[i][k]: match_preset = false
		_paint(fields["preset"+str(i)],match_preset)
		if match_preset: title = PROFILE[i]
	message.text = "当前方案   "+title+"      ·      分辨率比例只影响 3D 场景，界面保持清晰。"


func _choice(key: String,title: String,column: int,row: int,items: Array) -> void:
	var x := column*520
	var y := 63+row*56
	_text(body,title,x,y,232,43)
	var select := OptionButton.new()
	select.position = Vector2(x+236,y)
	select.size = Vector2(242,43)
	_paint(select,false)
	select.alignment = HORIZONTAL_ALIGNMENT_CENTER
	for item in items: select.add_item(item)
	select.selected = int(draft[key])
	select.item_selected.connect(func(n: int):
		if draft[key] is bool:
			draft[key] = bool(n)
		else:
			draft[key] = n
		if tab==0: _profile_state()
	)
	body.add_child(select)
	fields[key] = select


func _controls() -> void:
	_slider("sensitivity","鼠标灵敏度",0,5,1,"")
	_slider("scoped_speed","开镜灵敏度比例",1,25,5,"%")
	_slider("wheel","滚轮缩放步幅",2,25,5,"%")
	_choice("invert","垂直视角",0,3,["正常","反转"])
	_choice("hold","开镜方式",1,3,["点击切换","按住开镜"])
	_text(body,"按住开镜时，松开绑定键会回到第三人称。滚轮可分别调整两种视角。",0,325,980,40,17,DIM)


func _slider(key: String,title: String,row: int,min_value: int,step: int,suffix: String) -> void:
	var y := row*(59 if tab==3 else 71)
	_text(body,title,0,y,265,48)
	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = Pref.RANGES[key][1]
	slider.step = step
	slider.value = draft[key]
	slider.position = Vector2(280,y+14)
	slider.size = Vector2(580,24)
	for part in ["slider","grabber_area","grabber_area_highlight"]:
		var bar := _style(Color("354951") if part=="slider" else GOLD)
		bar.content_margin_top = 4
		bar.content_margin_bottom = 4
		slider.add_theme_stylebox_override(part,bar)
	var value := _text(body,"",872,y,116,48,19,GOLD,HORIZONTAL_ALIGNMENT_RIGHT)
	var change := func(v: float):
		draft[key] = roundi(v)
		value.text = "%.2f" % (v/100.0) if key=="sensitivity" else str(roundi(v))+suffix
	slider.value_changed.connect(change)
	change.call(slider.value)
	body.add_child(slider)
	fields[key] = slider


func _bindings() -> void:
	var n := 0
	for key in Pref.ACTIONS:
		var x := 520*int(n>=7)
		var y := 58*(n%7)
		_text(body,Pref.ACTIONS[key],x,y,208,44)
		fields[key] = _button(body,Pref.pretty(draft[key]),x+212,y,264,44,_listen.bind(key))
		n += 1
	_text(body,"Esc 固定用于暂停或取消，滚轮固定用于缩放。",520,348,475,44,16,DIM)
	message.text = "点击按键后按下新键。已占用的按键会与原操作交换。"


func _listen(action: String) -> void:
	listening = action
	fields[action].text = "按下新键…"
	_paint(fields[action],true)
	message.text = "正在绑定 "+Pref.ACTIONS[action]+"    ·    Esc 取消本次绑定"


func _input(event: InputEvent) -> void:
	if not opened: return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if listening.is_empty(): cancel()
		else: _page(2)
		return
	if listening.is_empty(): return
	if not (event is InputEventKey or event is InputEventMouseButton): return
	get_viewport().set_input_as_handled()
	if not event.is_pressed() or event.is_echo(): return
	var button := Pref.code(event)
	if not Pref.valid_button(button):
		message.text = "该按键不可绑定，请换一个键。"
		return
	var swapped := ""
	for action in Pref.ACTIONS:
		if draft[action]==button and action!=listening:
			draft[action] = draft[listening]
			swapped = Pref.ACTIONS[action]
	draft[listening] = button
	_page(2)
	if not swapped.is_empty():
		message.text = "已与 "+swapped+" 交换按键。点击应用后生效。"


func _process(dt: float) -> void:
	if not meter.visible: return
	timer -= dt
	if timer<=0:
		timer = 0.35
		var fps := Engine.get_frames_per_second()
		meter.text = "%d FPS    %.1f ms" % [fps,1000.0/maxf(1,fps)]




