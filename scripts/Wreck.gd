extends Node3D
## 残骸只改变表现层。重开前恢复车辆原来的材质和节点可见性。
const IMPACT := preload("res://scenes/Explosion.tscn")
const FLAME := preload("res://assets/vfx/muzzle_flash.png")
const SMOKE := preload("res://assets/vfx/smoke_puff.png")
var original := []
var hidden := []
var debris: RigidBody3D
var light := OmniLight3D.new()
var age := 0.0


func build(unit,detach: bool,rng: RandomNumberGenerator) -> void:
	global_position = unit.global_position
	var ash := StandardMaterial3D.new()
	ash.albedo_color = Color("494943")
	ash.roughness = 0.98
	ash.metallic = 0.25
	for item in unit.get_node("Model").find_children("*","GeometryInstance3D",true,false):
		if item is Label3D or item is GPUParticles3D or item.layers!=1 or item==unit._flash_core or item==unit._muzzle_flash:
			if item.visible:
				hidden.append(item)
				item.hide()
		elif item is MeshInstance3D or item is MultiMeshInstance3D:
			original.append([item,item.material_override])
			item.material_override = ash
	unit._flash_light.hide()
	if detach:
		debris = RigidBody3D.new()
		debris.name = "Detached"
		debris.collision_layer = 0
		debris.collision_mask = 1
		debris.angular_damp = 0.65
		add_child(debris)
		debris.global_transform = unit.turret_pivot.global_transform.orthonormalized()
		var cs := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(1.62,0.74,1.95)
		cs.shape = box
		debris.add_child(cs)
		for part in unit.turret_pivot.find_children("*","MeshInstance3D",true,false):
			if not part.visible or not part.mesh: continue
			var copy := MeshInstance3D.new()
			copy.mesh = part.mesh
			copy.material_override = ash
			debris.add_child(copy)
			copy.global_transform = part.global_transform
		unit.turret_pivot.hide()
		hidden.append(unit.turret_pivot)
		debris.linear_velocity = Vector3(3.6,8.4,0).rotated(Vector3.UP,rng.randf_range(0,TAU))
		debris.angular_velocity = Vector3(3.8,1.3,-2.2)
	var burst := IMPACT.instantiate()
	burst.position = Vector3.UP*1.2
	burst.effect_scale = 1.65
	burst.wreck_burst = true
	add_child(burst)
	plume(self,false)
	plume(self,true)
	light.light_color = Color("ff7828")
	light.omni_range = 5
	light.position.y = 2.1
	light.shadow_enabled = false
	add_child(light)


static func plume(parent: Node3D,smoke: bool) -> GPUParticles3D:
	var fx := GPUParticles3D.new()
	fx.name = "Smoke" if smoke else "Flames"
	fx.position = Vector3(0,1.6 if smoke else 1.25,0)
	var level: int = parent.get_viewport().get_meta("fx_level",1)
	fx.amount = [12,25,38][level] if smoke else [14,32,48][level]
	fx.lifetime = 4.0 if smoke else 0.98
	fx.explosiveness = 0.0
	fx.fixed_fps = 24
	fx.visibility_aabb = AABB(Vector3(-5,-3,-5),Vector3(20,24,10))
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var params := ParticleProcessMaterial.new()
	params.direction = Vector3.UP
	params.spread = 17
	params.gravity = Vector3(0.75,0.62,0.15) if smoke else Vector3(0,1.5,0)
	params.initial_velocity_min = 1.25
	params.initial_velocity_max = 2.75
	params.scale_min = 0.75
	params.scale_max = 1.4
	params.angular_velocity_min = -65
	params.angular_velocity_max = 65
	params.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	params.emission_box_extents = Vector3(0.66,0.08,0.78)
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0,0.16,0.6,1])
	gradient.colors = PackedColorArray([Color("211f1e00"),Color("26221ef0"),Color("36353598"),Color("52505000")] if smoke else [Color("ff65002f"),Color("ff951091"),Color("ff42006f"),Color("cb260000")])
	var ramp := GradientTexture1D.new()
	ramp.gradient = gradient
	params.color_ramp = ramp
	var curve := Curve.new()
	curve.max_value = 3.0
	curve.add_point(Vector2(0,0.55 if smoke else 1))
	curve.add_point(Vector2(1,2.8 if smoke else 0.14))
	var sizes := CurveTexture.new()
	sizes.curve = curve
	params.scale_curve = sizes
	fx.process_material = params
	var quad := QuadMesh.new()
	quad.size = Vector2(2.5,2.5) if smoke else Vector2(1.55,2.5)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX if smoke else BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = SMOKE if smoke else FLAME
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	quad.material = mat
	fx.draw_pass_1 = quad
	parent.add_child(fx)
	return fx


func _process(delta: float) -> void:
	age += delta
	light.light_energy = 2.7+0.48*sin(age*16.4)+0.52*sin(age*25)


func _exit_tree() -> void:
	for pair in original:
		if is_instance_valid(pair[0]):
			pair[0].material_override = pair[1]
	for part in hidden:
		if is_instance_valid(part):
			part.show()

