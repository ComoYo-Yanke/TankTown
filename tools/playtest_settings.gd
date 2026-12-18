extends SceneTree
const Pref := preload("res://scripts/Preferences.gd")
var failed := false
func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, title: String) -> void:
	print("PASS " if ok else "FAIL ",title)
	failed = failed or not ok

func key(k: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = k
	event.pressed = true
	root.push_input(event)

func run() -> void:
	change_scene_to_file("res://scenes/Game.tscn")
	await scene_changed
	for i in 6: await process_frame
	var s = current_scene.get_node("Session")
	var cfg = current_scene.get_node("Settings")
	cfg.config_path = "user://settings_test.cfg"
	var old: Dictionary = cfg.saved.duplicate()
	s.buttons.get_child(2).pressed.emit()
	check(cfg.opened and paused,"home settings")
	cfg._preset(0)
	cfg.cancel()
	check(not cfg.opened and old==cfg.saved,"cancel")
	cfg.open()
	cfg._defaults()
	cfg._preset(0)
	cfg.draft.vsync = false
	cfg.draft.fps = 2
	cfg.draft.meter = true
	cfg._page(1)
	cfg.fields.sensitivity.value = 27
	cfg.draft.invert = true
	cfg.draft.hold = true
	cfg._page(2)
	cfg.fields.move_forward.pressed.emit()
	key(KEY_S)
	check(cfg.draft.move_forward==KEY_S and cfg.draft.move_back==KEY_W,"swap")
	cfg._listen("map")
	key(KEY_ESCAPE)
	check(cfg.opened and cfg.listening=="" and cfg.draft.map==KEY_M,"escape capture")
	cfg._listen("map")
	key(KEY_G)
	cfg._listen("scope")
	var side := InputEventMouseButton.new()
	side.button_index=MOUSE_BUTTON_XBUTTON1
	side.pressed=true
	root.push_input(side)
	cfg._page(3)
	cfg.fields.volume.value = 0
	cfg.fields.motor.value = 0
	cfg.fields.tracks.value = 45
	cfg.fields.impacts.value = 73
	cfg.fields.music.value = 32
	cfg.commit()
	check(Engine.max_fps==60 and is_equal_approx(root.scaling_3d_scale,0.8) and root.msaa_3d==0 and cfg.meter.visible,"performance settings")
	check(AudioServer.is_bus_mute(0) and cfg.saved.volume==0,"mute")
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("motor")) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("tracks")) and cfg.saved.music==32 and cfg.saved.impacts==73,"audio mix")
	check(s.rig.hold_scope and s.rig.invert_vertical and is_equal_approx(s.rig.yaw_sensitivity_deg,0.27),"camera controls")
	check(Pref.read_config(cfg.config_path,s.menu)==cfg.saved,"config roundtrip")
	check(Pref.key("map")=="G" and Pref.key("scope")=="侧键 1","remap")
	s.prepare(false)
	s.start()
	for i in 5: await process_frame
	key(KEY_G)
	check(current_scene.get_node("UI/Root/Atlas").opened,"remapped map")
	key(KEY_G)
	key(KEY_ESCAPE)
	s.menu.resume_button.get_node("../DefaultsButton").pressed.emit()
	check(cfg.opened and s.menu.visible and paused,"pause settings")
	cfg._defaults()
	cfg.commit()
	check(Pref.key("scope")=="右键" and Pref.key("move_forward")=="W" and Engine.max_fps==0 and not AudioServer.is_bus_mute(0),"restore defaults")
	s.menu.close_menu()
	for i in 3: await process_frame
	quit(int(failed))

