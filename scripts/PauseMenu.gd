extends Control
## 暂停/选项菜单（Esc 呼出鼠标并暂停游戏；Esc 或“继续游戏”返回游戏并重新锁定鼠标）。
## - 鼠标灵敏度滑条：实时修改 CameraRig 的偏航/俯仰灵敏度
## - 主音量滑条：实时修改 Master 总线音量
## - 继续游戏 / 重置靶场 / 退出游戏

@onready var resume_button: Button = $Center/MenuPanel/MenuMargin/MenuVBox/Buttons/ResumeButton
@onready var reset_button: Button = $Center/MenuPanel/MenuMargin/MenuVBox/Buttons/ResetButton
@onready var quit_button: Button = $Center/MenuPanel/MenuMargin/MenuVBox/Buttons/QuitButton
@onready var sensitivity_slider: HSlider = $Center/MenuPanel/MenuMargin/MenuVBox/SensitivityRow/SensitivitySlider
@onready var sensitivity_value: Label = $Center/MenuPanel/MenuMargin/MenuVBox/SensitivityRow/SensitivityValue
@onready var volume_slider: HSlider = $Center/MenuPanel/MenuMargin/MenuVBox/VolumeRow/VolumeSlider
@onready var volume_value: Label = $Center/MenuPanel/MenuMargin/MenuVBox/VolumeRow/VolumeValue

var _main: Node
var _rig: Node
const OPTIONS_PATH := "user://range_options.cfg"
var _dirty := false
var _default_sensitivity: float
var _default_volume: float


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_main = get_tree().current_scene
	if _main == null:
		_main = get_parent().get_parent().get_parent()
	_rig = get_tree().get_first_node_in_group("camera_rig")
	_default_sensitivity = sensitivity_slider.value
	_default_volume = volume_slider.value
	_style_menu()
	resume_button.get_node("../DefaultsButton").pressed.connect(_restore_defaults)
	_load_options()

	resume_button.pressed.connect(close_menu)
	reset_button.pressed.connect(_on_reset_pressed)
	quit_button.pressed.connect(_on_quit_pressed)
	sensitivity_slider.value_changed.connect(_on_sensitivity_changed)
	volume_slider.value_changed.connect(_on_volume_changed)
	_sync_controls()


func _style_menu() -> void:
	for button: Button in resume_button.get_parent().get_children():
		var primary := button == resume_button
		for state in ["normal", "hover", "pressed", "focus"]:
			var style := StyleBoxFlat.new()
			style.bg_color = Color("ffbf58") if primary else Color("1a3035")
			if state == "hover":
				style.bg_color = style.bg_color.lightened(0.16)
			if state == "pressed":
				style.bg_color = style.bg_color.darkened(0.16)
			if state == "focus":
				style.draw_center = false
				style.set_border_width_all(2)
				style.border_color = Color("ffe4a2")
			button.add_theme_stylebox_override(state, style)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			button.add_theme_color_override(state, Color("0a171a") if primary else Color("e0edeb"))
	for slider: HSlider in [sensitivity_slider, volume_slider]:
		for state in ["slider", "grabber_area", "grabber_area_highlight"]:
			var bar := StyleBoxFlat.new()
			bar.bg_color = Color("34484b") if state == "slider" else Color("ffbf58")
			bar.content_margin_top = 3
			bar.content_margin_bottom = 3
			slider.add_theme_stylebox_override(state, bar)


func _unhandled_input(event: InputEvent) -> void:
	if _main.has_node("Settings") and _main.get_node("Settings").opened:
		return
	if not is_visible_in_tree() and get_tree().paused:
		return
	if visible and event is InputEventKey and event.is_action_pressed("reset_range"):
		get_viewport().set_input_as_handled()
		reset_button.pressed.emit()
		return
	if event.is_action_pressed("ui_cancel"):
		if is_menu_open():
			close_menu()
		else:
			open_menu()
		get_viewport().set_input_as_handled()


func is_menu_open() -> bool:
	return visible


## 打开选项菜单：暂停场景树并显示鼠标。
func open_menu() -> void:
	if visible:
		return
	_sync_controls()
	visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	resume_button.grab_focus()


## 关闭选项菜单：恢复游戏并重新锁定/隐藏鼠标。
func close_menu() -> void:
	if not visible:
		return
	_save_options()
	visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _rig != null and _rig.has_method("suppress_mouse_for"):
		_rig.suppress_mouse_for(180)


func _on_reset_pressed() -> void:
	close_menu()
	if _main != null and _main.has_method("reset_range"):
		_main.reset_range()


func _on_quit_pressed() -> void:
	_save_options()
	get_tree().quit()


func _on_sensitivity_changed(value: float) -> void:
	_dirty = true
	if _rig != null:
		_rig.yaw_sensitivity_deg = value
		_rig.pitch_sensitivity_deg = value * 0.75
	sensitivity_value.text = "%.2f" % value


func _on_volume_changed(value: float) -> void:
	_dirty = true
	AudioServer.set_bus_mute(0, value <= 0.0)
	var linear := clampf(value / 100.0, 0.0001, 1.0)
	AudioServer.set_bus_volume_db(0, linear_to_db(linear))
	volume_value.text = "%d%%" % int(round(value))


func _sync_controls() -> void:
	if _rig != null:
		var yaw_v := float(_rig.yaw_sensitivity_deg)
		sensitivity_slider.set_value_no_signal(yaw_v)
		sensitivity_value.text = "%.2f" % yaw_v
	var linear := clampf(db_to_linear(AudioServer.get_bus_volume_db(0)), 0.0, 1.0)
	var pct := linear * 100.0
	volume_slider.set_value_no_signal(pct)
	volume_value.text = "%d%%" % int(round(pct))


func _restore_defaults() -> void:
	sensitivity_slider.value = _default_sensitivity
	volume_slider.value = _default_volume


func _load_options() -> void:
	var config := ConfigFile.new()
	if config.load(OPTIONS_PATH) != OK:
		return
	for slider: HSlider in [sensitivity_slider, volume_slider]:
		var stored: Variant = config.get_value("controls", slider.name, slider.value)
		if (stored is float or stored is int) and is_finite(float(stored)):
			slider.set_value_no_signal(clampf(float(stored), slider.min_value, slider.max_value))
	_on_sensitivity_changed(sensitivity_slider.value)
	_on_volume_changed(volume_slider.value)
	_dirty = false


func _save_options() -> void:
	if not _dirty:
		return
	var config := ConfigFile.new()
	for slider: HSlider in [sensitivity_slider, volume_slider]:
		config.set_value("controls", slider.name, slider.value)
	var err := config.save(OPTIONS_PATH)
	if err == OK:
		_dirty = false
	else:
		push_warning("无法保存选项 " + error_string(err))


func _exit_tree() -> void:
	_save_options()



