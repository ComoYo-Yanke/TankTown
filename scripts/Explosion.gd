extends Node3D
## 炮弹命中 / 靶标摧毁的世界空间爆炸特效（全部使用已下载的 Kenney Particle Pack CC0 贴图）：
## - 火球粒子（fire_01，叠加混合，暖色渐变）
## - 灰褐烟团（smoke_05 处理为白色的 smoke_puff.png，alpha 混合，向上扩散并淡出）
## - 飞溅火星（小尺寸叠加粒子，受重力下坠）
## - 短时强动态光 + 可选爆炸音效（OGA 25-CC0-bang-sfx 的 bang_04.ogg）
## 生命周期结束自动销毁，避免节点泄漏。

const FIRE_TEXTURE: Texture2D = preload("res://assets/vfx/muzzle_flash.png")
const SMOKE_TEXTURE: Texture2D = preload("res://assets/vfx/smoke_puff.png")
const EXPLOSION_SOUND: AudioStream = preload("res://assets/audio/explosion.ogg")
const METAL := [preload("res://assets/audio/metal_bong.wav"),preload("res://assets/audio/metal_thud.wav"),preload("res://assets/audio/metal_thud_alt.wav")]
const LOW := [preload("res://assets/audio/bang_03.ogg"),preload("res://assets/audio/bang_06.ogg")]
var metal_hit := false
var wreck_burst := false
const LIFETIME: float = 2.6

@export_range(0.3, 2.0, 0.05) var effect_scale: float = 1.0
@export var fiery := true
@export var play_sound: bool = true

var _light: OmniLight3D
var _life_left: float = LIFETIME
var _light_energy_start: float = 8.0


func _ready() -> void:
	add_to_group("explosions")
	scale = Vector3.ONE * effect_scale
	_light_energy_start = 3.0 if metal_hit else 8.0
	_life_left = LIFETIME
	if fiery:
		_build_fire()
		_build_light()
	_build_smoke()
	_build_sparks()
	if play_sound:
		_build_sound()


func _process(delta: float) -> void:
	_life_left -= delta
	if _light != null and _light.visible:
		var remaining := maxf(0.0, 1.0 - (LIFETIME - _life_left) / (0.105 if metal_hit else 0.24))
		_light.light_energy = _light_energy_start * remaining * remaining
		_light.visible = remaining > 0.0
	if _life_left <= 0.0:
		queue_free()


func _make_particle_material(texture: Texture2D, additive: bool) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	mat.albedo_texture = texture
	mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.disable_receive_shadows = true
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return mat


func _make_curve(points: Array) -> CurveTexture:
	var curve := Curve.new()
	curve.max_value = 2.2
	for p in points:
		curve.add_point(p)
	var tex := CurveTexture.new()
	tex.curve = curve
	return tex


func _make_ramp(offsets: Array, colors: Array) -> GradientTexture1D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array(offsets)
	gradient.colors = PackedColorArray(colors)
	var tex := GradientTexture1D.new()
	tex.gradient = gradient
	return tex


func _build_fire() -> void:
	var fire := GPUParticles3D.new()
	fire.name = "Fireball"
	fire.amount = [5,12,18][get_viewport().get_meta("fx_level",1)]
	fire.lifetime = 0.13 if metal_hit else 0.4
	fire.one_shot = true
	fire.explosiveness = 0.92
	fire.randomness = 0.4
	fire.local_coords = false
	fire.emitting = true
	fire.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	fire.visibility_aabb = AABB(Vector3(-12.0, -6.0, -12.0), Vector3(24.0, 18.0, 24.0))
	fire.fixed_fps = 60

	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.spread = 180.0
	process.initial_velocity_min = 1.5
	process.initial_velocity_max = 7.0
	process.gravity = Vector3(0.0, 1.2, 0.0)
	process.damping_min = 3.0
	process.damping_max = 5.0
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -120.0
	process.angular_velocity_max = 120.0
	process.scale_min = 0.75
	process.scale_max = 1.35
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.25
	process.scale_curve = _make_curve([Vector2(0.0, 0.5), Vector2(0.2, 1.2), Vector2(0.6, 1.35), Vector2(1.0, 0.2)])
	process.color_ramp = _make_ramp(
		[0.0, 0.15, 0.5, 1.0],
		[Color(1.0, 1.0, 0.85, 1.0), Color(1.0, 0.76, 0.32, 1.0), Color(1.0, 0.36, 0.08, 0.82), Color(0.2, 0.07, 0.03, 0.0)])
	fire.process_material = process

	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.material = _make_particle_material(FIRE_TEXTURE, true)
	fire.draw_pass_1 = quad
	add_child(fire)


func _build_smoke() -> void:
	var smoke := GPUParticles3D.new()
	smoke.name = "ExplosionSmoke"
	smoke.amount = [6,15,22][get_viewport().get_meta("fx_level",1)] if fiery else [4,9,13][get_viewport().get_meta("fx_level",1)]
	smoke.lifetime = 0.8 if metal_hit else (2.15 if fiery else 1.1)
	smoke.one_shot = true
	smoke.explosiveness = 0.85
	smoke.randomness = 0.6
	smoke.local_coords = false
	smoke.emitting = true
	smoke.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	smoke.visibility_aabb = AABB(Vector3(-14.0, -6.0, -14.0), Vector3(28.0, 22.0, 28.0))
	smoke.fixed_fps = 60

	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.spread = 82.0
	process.initial_velocity_min = 0.8
	process.initial_velocity_max = 3.6
	process.gravity = Vector3(0.45, 0.9, 0.12)
	process.damping_min = 1.5
	process.damping_max = 2.5
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.angular_velocity_min = -45.0
	process.angular_velocity_max = 45.0
	process.scale_min = 0.55
	process.scale_max = 1.05
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.35
	process.scale_curve = _make_curve([Vector2(0.0, 0.4), Vector2(0.25, 1.05), Vector2(0.65, 1.65), Vector2(1.0, 2.1)])
	process.color_ramp = _make_ramp(
		[0.0, 0.1, 0.45, 1.0],
		[Color(1.0, 1.0, 1.0, 0.0), Color(0.25, 0.21, 0.18, 0.63) if fiery else Color(0.61, 0.51, 0.39, 0.55), Color(0.50, 0.46, 0.41, 0.31), Color(0.73, 0.70, 0.64, 0.0)])
	smoke.process_material = process

	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.material = _make_particle_material(SMOKE_TEXTURE, false)
	smoke.draw_pass_1 = quad
	add_child(smoke)


func _build_sparks() -> void:
	var sparks := GPUParticles3D.new()
	sparks.name = "Sparks"
	sparks.amount = [6,16,24][get_viewport().get_meta("fx_level",1)] if fiery else [3,5,8][get_viewport().get_meta("fx_level",1)]
	sparks.lifetime = 0.46 if metal_hit else 0.83
	sparks.one_shot = true
	sparks.explosiveness = 1.0
	sparks.randomness = 0.32
	sparks.local_coords = false
	sparks.emitting = true
	sparks.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	sparks.visibility_aabb = AABB(Vector3(-16.0, -12.0, -16.0), Vector3(32.0, 26.0, 32.0))
	sparks.fixed_fps = 60

	var process := ParticleProcessMaterial.new()
	process.direction = Vector3.UP
	process.spread = 106.0
	process.particle_flag_align_y = true
	process.initial_velocity_min = 6.0
	process.initial_velocity_max = 13.0
	process.gravity = Vector3(0.0, -9.0, 0.0)
	process.damping_min = 0.4
	process.damping_max = 0.8
	process.angle_min = -180.0
	process.angle_max = 180.0
	process.scale_min = 0.1
	process.scale_max = 0.22
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.15
	process.scale_curve = _make_curve([Vector2(0.0, 1.0), Vector2(0.5, 0.7), Vector2(1.0, 0.15)])
	process.color_ramp = _make_ramp(
		[0.0, 0.4, 1.0],
		[Color(1.0, 0.92, 0.62, 1.0), Color(1.0, 0.56, 0.16, 0.95), Color(0.5, 0.2, 0.05, 0.0)])
	sparks.process_material = process

	var streak := BoxMesh.new()
	streak.size = Vector3(0.115,1.16,0.115)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.vertex_color_use_as_albedo = true
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	streak.material = glow
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.draw_pass_1 = streak
	add_child(sparks)


func _build_light() -> void:
	_light = OmniLight3D.new()
	_light.name = "FlashLight"
	_light.light_color = Color(1.0, 0.62, 0.28)
	_light.omni_range = 9.0
	_light.light_energy = _light_energy_start
	_light.position = Vector3(0.0, 0.6, 0.0)
	add_child(_light)


func _build_sound() -> void:
	if metal_hit or wreck_burst:
		_layer("Steel",METAL.pick_random(),-9.0 if wreck_burst else -6.0,9.0,randf_range(0.92,1.06))
	_layer("ExplosionSound",EXPLOSION_SOUND,-8.0 if metal_hit else (1.0 if wreck_burst else -1.0),30.0,randf_range(0.9,1.06))
	if fiery:
		_layer("LowEnd",LOW.pick_random(),-7.0 if metal_hit else -3.0,28.0,1.1 if metal_hit else (0.79 if wreck_burst else 0.91))


func _layer(label: String,clip: AudioStream,level: float,radius: float,pitch: float) -> void:
	var player := AudioStreamPlayer3D.new()
	player.name = label
	if AudioServer.get_bus_index("impacts")>=0:
		player.bus = "impacts"
	player.stream = clip
	player.unit_size = radius
	player.max_db = level
	player.volume_db = level
	player.pitch_scale = pitch
	player.max_distance = 480.0
	add_child(player)
	player.play()


## 测试/调试用：读取特效组成信息。
func get_effect_info() -> Dictionary:
	var names: Array[String] = []
	for c in get_children():
		names.append(String(c.name))
	return {"scale": scale.x, "play_sound": play_sound, "children": names, "life_left": _life_left}


