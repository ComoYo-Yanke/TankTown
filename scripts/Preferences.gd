extends RefCounted
## 选项仅保存数字和布尔值。正值为键盘，负值为鼠标按钮。
const PATH := "user://game_preferences.cfg"
const ACTIONS := {
	"move_forward":"前进","move_back":"倒车","turn_left":"左转","turn_right":"右转",
	"hard_brake":"急刹","fire":"开火","scope":"开镜","freeze_aim":"锁定视角",
	"map":"地图","trial":"越野赛","roadwork":"清障任务","clear_road":"清理障碍","reset_range":"重新开始"
}
const RATES := [0,30,60,75,90,120,144,165,240]
const SCALES := [0.67,0.8,0.9,1.0]
const PRESETS := [
	{"scale":1,"aa":0,"shadow":1,"occlusion":false,"detail":0,"particles":0,"bloom":false},
	{"scale":3,"aa":2,"shadow":2,"occlusion":true,"detail":1,"particles":1,"bloom":false},
	{"scale":3,"aa":3,"shadow":3,"occlusion":true,"detail":2,"particles":2,"bloom":true}
]
const BASE := {
	"sensitivity":16,"scoped_speed":100,"invert":false,"hold":false,"wheel":100,
	"fps":0,"vsync":true,"meter":false,"motor":100,"tracks":100,"guns":100,"impacts":85,"music":55,"volume":100,"fullscreen":false
}
const RANGES := {
	"sensitivity":[5,40],"scoped_speed":[25,200],"wheel":[25,200],"fps":[0,8],"motor":[0,100],"tracks":[0,100],"guns":[0,100],"impacts":[0,100],"music":[0,100],"volume":[0,100],
	"scale":[0,3],"aa":[0,3],"shadow":[0,3],"detail":[0,2],"particles":[0,2]
}


static func code(event: InputEvent) -> int:
	if event is InputEventKey:
		return event.keycode if event.keycode else event.physical_keycode
	if event is InputEventMouseButton:
		return -event.button_index
	return 0


static func pretty(value: int) -> String:
	match value:
		-1: return "左键"
		-2: return "右键"
		-3: return "中键"
		-8: return "侧键 1"
		-9: return "侧键 2"
		KEY_SPACE: return "空格"
	return OS.get_keycode_string(value)


static func key(action: String) -> String:
	return pretty(code(InputMap.action_get_events(action)[0]))


static func defaults() -> Dictionary:
	var out := BASE.duplicate()
	out.merge(PRESETS[1])
	for action in ACTIONS:
		out[action] = code(ProjectSettings.get_setting("input/"+action).events[0])
	return out


static func read_config(path: String,legacy: Node) -> Dictionary:
	var prefs := defaults()
	var file := ConfigFile.new()
	if file.load(path)!=OK:
		prefs.sensitivity = roundi(legacy.sensitivity_slider.value*100.0)
		prefs.volume = roundi(legacy.volume_slider.value)
		return prefs
	var seen := {}
	var conflict := false
	for k in prefs:
		var v = file.get_value("options",k,prefs[k])
		if typeof(v)==typeof(prefs[k]):
			if RANGES.has(k):
				prefs[k] = clampi(v,RANGES[k][0],RANGES[k][1])
			else:
				prefs[k] = v
		if ACTIONS.has(k):
			if seen.has(prefs[k]) or not valid_button(prefs[k]):
				conflict = true
			seen[prefs[k]] = true
	if conflict:
		var original := defaults()
		for action in ACTIONS:
			prefs[action] = original[action]
	return prefs


static func valid_button(value: int) -> bool:
	return value in [-1,-2,-3,-8,-9] or (value>0 and value<KEY_UNKNOWN and value!=KEY_ESCAPE and not pretty(value).is_empty())


static func bind_all(prefs: Dictionary) -> void:
	for action in ACTIONS:
		var value: int = prefs[action]
		var event: InputEvent
		if value<0:
			event = InputEventMouseButton.new()
			event.button_index = -value
		else:
			event = InputEventKey.new()
			event.keycode = value
		Input.action_release(action)
		InputMap.action_erase_events(action)
		InputMap.action_add_event(action,event)


static func apply(prefs: Dictionary,world: Node) -> void:
	bind_all(prefs)
	var rig = world.get_node("CameraRig")
	rig.yaw_sensitivity_deg = prefs.sensitivity/100.0
	rig.pitch_sensitivity_deg = rig.yaw_sensitivity_deg*0.75
	rig.scope_speed = prefs.scoped_speed/100.0
	rig.invert_vertical = prefs.invert
	rig.hold_scope = prefs.hold
	rig.wheel_speed = prefs.wheel/100.0
	# 同一帧的多车齐射和爆炸在主输出合并后限幅，切换设置时不重复添加。
	var limited := false
	for i in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0,i) is AudioEffectHardLimiter:
			limited = true
	if not limited:
		var limiter := AudioEffectHardLimiter.new()
		limiter.ceiling_db = -1.0
		AudioServer.add_bus_effect(0,limiter)
	for key in ["motor","tracks","guns","impacts"]:
		var channel := AudioServer.get_bus_index(key)
		if channel<0:
			AudioServer.add_bus()
			channel = AudioServer.bus_count-1
			AudioServer.set_bus_name(channel,key)
			if key=="guns":
				var eq := AudioEffectEQ6.new()
				eq.set_band_gain_db(1,2.5)
				AudioServer.add_bus_effect(channel,eq)
		AudioServer.set_bus_mute(channel,prefs[key]==0)
		AudioServer.set_bus_volume_db(channel,linear_to_db(maxf(0.0001,prefs[key]/100.0)))
	world.get_node("Tank/EngineSound").bus = "motor"
	world.get_node("Tank/FireSound").bus = "guns"
	world.get_node("Tank/TrackSound").bus = "tracks"
	AudioServer.set_bus_mute(0,prefs.volume==0)
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(0.0001,prefs.volume/100.0)))
	Engine.max_fps = RATES[prefs.fps]
	if DisplayServer.get_name()!="headless":
		var full := DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN,DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
		if full!=prefs.fullscreen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if prefs.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if prefs.vsync else DisplayServer.VSYNC_DISABLED)
	var viewport := world.get_viewport()
	viewport.scaling_3d_scale = SCALES[prefs.scale]
	viewport.msaa_3d = [Viewport.MSAA_DISABLED,Viewport.MSAA_2X,Viewport.MSAA_4X,Viewport.MSAA_8X][prefs.aa]
	var env: Environment = world.get_node("WorldEnvironment").environment
	env.ssao_enabled = prefs.occlusion
	env.glow_enabled = prefs.bloom
	var sun: DirectionalLight3D = world.get_node("Sun")
	sun.shadow_enabled = prefs.shadow!=0
	sun.directional_shadow_max_distance = [40.0,60.0,110.0,160.0][prefs.shadow]
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if prefs.shadow<=1 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	var district := world.get_node("District")
	for child in district.get_children():
		if not child is MultiMeshInstance3D:
			continue
		var group := String(child.name).get_slice("_",0)
		if group=="weed":
			child.visibility_range_end = [80.0,135.0,190.0][prefs.detail]
		elif group in ["fir","birch","pole","glass","solid"]:
			child.visibility_range_end = [170.0,350.0 if group=="fir" else 230.0,390.0][prefs.detail]
	viewport.set_meta("fx_density",[0.4,1.0,1.0][prefs.particles])
	viewport.set_meta("fx_level",prefs.particles)
	var ui = world.get_node("UI")
	ui.clear_sub.text = "按 %s 键重置靶场" % key("reset_range")
	var menu = ui.get_node("Root/PauseMenu")
	menu.reset_button.text = "重新开始     "+key("reset_range")
	menu.resume_button.get_node("../../MenuSub").text = "%s 开火     %s 开镜     %s 锁定" % [key("fire"),key("scope"),key("freeze_aim")]




