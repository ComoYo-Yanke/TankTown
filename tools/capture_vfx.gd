extends SceneTree
## 抓取开火特效截图（更大的炮口火光 + 烟雾 + 装填圆环），供报告使用。
## 运行：godot --path . --position 60,60 --script res://tools/capture_vfx.gd

func _initialize() -> void:
	call_deferred("_run")


var _held_actions: Array[String] = []


func _hold(action: String) -> void:
	if not _held_actions.has(action):
		_held_actions.append(action)
	Input.action_press(action)


func _unhold(action: String) -> void:
	_held_actions.erase(action)
	Input.action_release(action)


func _wait_physics(frames: int) -> void:
	for i in frames:
		# 窗口失焦时 Godot 会清空按键状态；每帧重新施加仍应保持的测试输入。
		for action in _held_actions:
			Input.action_press(action)
		await physics_frame


func _save_shot(path: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	if img != null:
		img.save_png(ProjectSettings.globalize_path(path))
		print("SHOT ", path)


func _run() -> void:
	change_scene_to_file("res://scenes/Main.tscn")
	await process_frame
	await _wait_physics(2)
	var main: Node3D = current_scene
	var tank: CharacterBody3D = main.get_node("Tank")
	var rig: Node3D = main.get_node("CameraRig")
	rig.mouse_input_enabled = false
	rig.reset_view()
	await _wait_physics(8)
	# 镜头环绕到右前侧约 38°，并稍微压低俯视角度，便于看清炮口火光与烟雾
	rig.apply_mouse_look(Vector2(38.0 / float(rig.yaw_sensitivity_deg), 0.0))
	await _wait_physics(35)
	rig.apply_mouse_look(Vector2(0.0, -45.0))
	await _wait_physics(30)
	_hold("fire")
	await _wait_physics(2)
	_unhold("fire")
	await _save_shot("res://screenshots/final_05_fire_vfx.png")
	await _wait_physics(6)
	await _save_shot("res://screenshots/final_06_smoke_reload.png")
	await _wait_physics(38)
	await _save_shot("res://screenshots/final_07_smoke_cloud.png")
	print("VFX state: ", tank.get_fire_vfx_state())
	quit(0)