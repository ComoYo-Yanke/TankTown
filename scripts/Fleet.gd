extends RefCounted
## 三款独立外观网格，共用履带骨架和悬挂。车辆选择与画质配置分开存放。
const PATH := "user://fleet.cfg"
const NAMES := ["07   林原","12   逐风","23   岩岭"]
const NOTES := ["标准型    均衡操控","轻快型    起步灵活","越野型    坡道减速更少"]
const ROLES := ["均衡","机动","重装"]
const PLATING := ["标准","轻型","重型"]
const PANEL_WIDTH := [0.22,0.12,0.34]
const TRAITS := ["机动与护板覆盖均衡","起步最快，转向灵活，护板较窄","正面和炮塔重甲，火力强，转向较缓"]
const SPEED := [30,42,22]
const TURN := [36,50,23]
const TRAVERSE := [38,58,24]
# Abstract ranks for this game's hitboxes, in garage order.
const POWER := [2,1,3]
const DAMAGE := [1,1,2]
const FRONT := [2,1,3]
const UPPER := [2,1,3]
const PALETTE := [
	[],
	["d3ad73","94794e","504838"],
	["687984","29333e","424c55"]
]
var selected := 0

const SHOT_AUDIO := [
	preload("res://assets/audio/fire_standard.wav"),
	preload("res://assets/audio/fire.ogg"),
	preload("res://assets/audio/fire_heavy.wav")
]
const MODELS := [null,preload("res://assets/tank/Swift12.glb"),preload("res://assets/tank/Ridge23.glb")]
var variants := {}


func load_choice(vehicle) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH)==OK:
		var index = cfg.get_value("garage","vehicle",0)
		if index is int: selected = clampi(index,0,NAMES.size()-1)
	apply(vehicle,selected)


func save_choice() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("garage","vehicle",selected)
	if cfg.save(PATH)!=OK:
		push_warning("本次车辆选择仅在当前游戏中生效")


func apply(vehicle,index: int) -> void:
	selected = posmod(index,NAMES.size())
	vehicle.set_meta("fleet_index",selected)
	vehicle.set_meta("game_damage",DAMAGE[selected])
	vehicle.max_forward_speed = float(SPEED[selected])/3.6
	vehicle.max_reverse_speed = [2.8,4.1,2.0][selected]
	vehicle.turn_speed_deg = TURN[selected]
	vehicle.turret_traverse_speed_deg = TRAVERSE[selected]
	vehicle.turn_acceleration = [80.0,126.0,50.0][selected]
	vehicle.turn_deceleration = [110.0,155.0,78.0][selected]
	vehicle.acceleration = [2.55,3.65,1.85][selected]
	vehicle.uphill_slowdown = [0.75,0.85,0.42][selected]
	install_model(vehicle,selected)


func install_model(vehicle,index: int) -> void:
	selected = index
	# 玩家与 AI 都从同一个车型表取音源，远处声源沿用原有空间衰减。
	vehicle.fire_player.stream = SHOT_AUDIO[index]
	var model = vehicle.get_node("Model")
	var parts := [model.get_node("VintageHull"),vehicle.turret_pivot.get_node("Turret"),vehicle.gun]
	if variants.is_empty():
		variants[0] = [parts[0].mesh,parts[1].mesh,parts[2].mesh,parts[0].material_override]
	if not variants.has(selected):
		var source: Node = MODELS[selected].instantiate()
		var shell: Mesh = source.get_node("Body").mesh
		var paint: ShaderMaterial = variants[0][3].duplicate()
		paint.set_shader_parameter("panel_finish",true)
		paint.set_shader_parameter("pattern_scale",1.53 if selected==1 else 1.16)
		for i in 3:
			paint.set_shader_parameter(["base_color","green_color","brown_color"][i],Color(PALETTE[selected][i]))
		variants[selected] = [shell,source.get_node("Upper").mesh,source.get_node("Slide").mesh,paint]
		source.free()
	var chosen: Array = variants[selected]
	for i in 3:
		parts[i].mesh = chosen[i]
		parts[i].material_override = chosen[3]
	vehicle.gun_pitch.position.z = [-1.04,-0.91,-1.34][selected]
	vehicle.muzzle.position.z = [-1.77,-1.73,-2.23][selected]
	model.get_node("VintageTrim").visible = selected==0
	for label in vehicle.turret_pivot.find_children("*","Label3D",false,false):
		label.text = NAMES[selected].left(2)
		label.position.z = [1.315,0.95,1.44][selected]
