extends SceneTree
## One-shot build tool: wraps five Kenney City Kit (Industrial) CC0 buildings
## into StaticBody3D scenes with scaled visuals + BoxShape3D collision.
## The GLB's MeshInstance3D is flattened directly under Model (no nested scene
## instance) so the scenes free cleanly on exit.
## Usage: godot --headless --path . --script res://tools/build_buildings.gd

const SCALE := 4.5
const BUILDINGS := [
	["a", "BuildingA"],  # office block
	["c", "BuildingB"],  # factory with storage tanks
	["e", "BuildingC"],  # factory with twin chimneys
	["m", "BuildingD"],  # factory with triple smokestacks
	["q", "BuildingE"],  # wide industrial hall
]

func _init() -> void:
	for entry in BUILDINGS:
		_build(entry[0], entry[1])
	quit(0)

func _build(src_suffix: String, out_name: String) -> void:
	var src := "res://assets/buildings/building-%s.glb" % src_suffix
	var glb: PackedScene = load(src)
	if glb == null:
		push_error("Cannot load " + src)
		return
	var inst: Node = glb.instantiate()
	var meshes := inst.find_children("*", "MeshInstance3D", true, false)
	if meshes.is_empty():
		push_error("No MeshInstance3D in " + src)
		inst.free()
		return
	var aabb: AABB = (meshes[0] as MeshInstance3D).get_aabb()
	for i in range(1, meshes.size()):
		aabb = aabb.merge((meshes[i] as MeshInstance3D).get_aabb())
	var center := aabb.get_center()

	var root := StaticBody3D.new()
	root.name = out_name
	root.collision_layer = 1
	root.collision_mask = 0
	root.add_to_group("buildings", true)

	var vis := Node3D.new()
	vis.name = "Model"
	root.add_child(vis)
	vis.owner = root
	vis.position = Vector3(-center.x * SCALE, 0.0, -center.z * SCALE)
	vis.scale = Vector3.ONE * SCALE

	# Flatten: reparent each mesh node directly under Model with its transform
	# relative to the GLB root, then free the now-empty GLB wrapper.
	for m in meshes:
		var mi := m as MeshInstance3D
		var xform := _relative_xform(mi, inst)
		mi.get_parent().remove_child(mi)
		mi.owner = null
		mi.transform = xform
		vis.add_child(mi)
		_own_all(mi, root)
	inst.free()

	var shape := BoxShape3D.new()
	shape.size = aabb.size * SCALE
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	cs.shape = shape
	cs.position = Vector3(0.0, center.y * SCALE, 0.0)
	root.add_child(cs)
	cs.owner = root
	root.set_meta("footprint", Vector2(aabb.size.x * SCALE, aabb.size.z * SCALE))
	root.set_meta("height", aabb.size.y * SCALE)

	var packed := PackedScene.new()
	var err := packed.pack(root)
	if err != OK:
		push_error("pack failed for %s: %d" % [out_name, err])
		root.free()
		return
	var out := "res://assets/buildings/%s.tscn" % out_name
	err = ResourceSaver.save(packed, out)
	print("%s from %s: footprint=(%.2f, %.2f) height=%.2f  saved=%d" % [out_name, src, aabb.size.x * SCALE, aabb.size.z * SCALE, aabb.size.y * SCALE, err])
	root.free()

func _relative_xform(n: Node3D, root: Node) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		if cur == root:
			break
		cur = cur.get_parent()
	return t

func _own_all(n: Node, root: Node) -> void:
	n.owner = root
	for c in n.get_children():
		_own_all(c, root)