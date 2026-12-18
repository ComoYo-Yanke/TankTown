extends SceneTree
## One-shot build tool: converts res://assets/tank/quaternius_tank.glb into a
## clean, normalized TankModel.tscn:
##   TankModel (Node3D, identity, metres, forward = -Z, wheels on y = 0)
##     Hull (Node3D) -> TankArmature/Skeleton3D + Tank_body + TrackMesh.L/R
##     TurretPivot (Node3D, pivot in the horizontal centre of the turret)
##       Turret (MeshInstance3D)
##       GunPitch (Node3D, elevation pivot at the gun mantlet)
##         Gun (MeshInstance3D)
##         Muzzle (Marker3D)
##     AnimationPlayer (track-link locomotion clips, looping)
## Usage: godot --headless --path . --script res://tools/build_tank_model.gd

const SRC := "res://assets/tank/quaternius_tank.glb"
const OUT := "res://assets/tank/TankModel.tscn"
const SCALE := 0.3
## Hull footprint centre (X, Z) and track bottom (Y) in the GLB's RootNode space.
const HULL_CENTER_X := 0.0881
const HULL_CENTER_Z := -0.0701
const GROUND_Y := -0.0321
## Gun muzzle tip in the GLB's RootNode space (barrel points toward -X there).
const MUZZLE_TIP := Vector3(-9.8288, 3.9008, -0.0701)

func _init() -> void:
	var glb: PackedScene = load(SRC)
	if glb == null:
		push_error("Cannot load " + SRC)
		quit(1)
		return
	var glb_inst: Node = glb.instantiate()
	var root_node: Node3D = glb_inst.get_node("RootNode")
	var turret_src: MeshInstance3D = root_node.get_node("Tank_Turret")
	var gun_src: MeshInstance3D = root_node.get_node("Tank_Gun")
	var ap_src: AnimationPlayer = glb_inst.get_node("AnimationPlayer")
	print("Tank_body.skeleton = ", (root_node.get_node("TankArmature/Skeleton3D/Tank_body") as MeshInstance3D).skeleton)
	print("TrackMesh_L.skeleton = ", (root_node.get_node("TankArmature/Skeleton3D/TrackMesh_L") as MeshInstance3D).skeleton)
	print("Turret src xf = ", turret_src.transform)
	print("Gun src xf = ", gun_src.transform)

	# norm(p) = R_y(-90 deg) * SCALE * (p - center); maps GLB forward (-X) to -Z.
	var center := Vector3(HULL_CENTER_X, GROUND_Y, HULL_CENTER_Z)
	var rot := Basis(Vector3.UP, -PI * 0.5).scaled(Vector3.ONE * SCALE)
	var norm := Transform3D(rot, rot * (-center))

	# --- Detach the turret / gun, then duplicate the remaining hull hierarchy ---
	root_node.remove_child(turret_src)
	root_node.remove_child(gun_src)
	var hull: Node3D = root_node.duplicate()
	print("hull children = ", hull.get_children().map(func(c): return c.name))

	# --- New root ---
	var model := Node3D.new()
	model.name = "TankModel"

	hull.name = "Hull"
	model.add_child(hull)
	hull.owner = model
	hull.transform = norm

	# --- Turret pivot at the turret centre (XZ of the turret's node origin) ---
	var pivot_pos: Vector3 = norm * turret_src.position
	var pivot := Node3D.new()
	pivot.name = "TurretPivot"
	model.add_child(pivot)
	pivot.owner = model
	pivot.position = pivot_pos
	pivot.transform = Transform3D(Basis.IDENTITY, pivot_pos)

	var rel := Transform3D(Basis.IDENTITY, -pivot_pos) * norm

	var turret: MeshInstance3D = turret_src.duplicate()
	turret.name = "Turret"
	pivot.add_child(turret)
	turret.owner = model
	turret.transform = rel * turret_src.transform

	# GunPitch: elevation pivot at the gun mantlet (gun node origin), rotates around local X.
	var gun_xf: Transform3D = rel * gun_src.transform
	var pitch_pos := gun_xf.origin
	var gun_pitch := Node3D.new()
	gun_pitch.name = "GunPitch"
	pivot.add_child(gun_pitch)
	gun_pitch.owner = model
	gun_pitch.transform = Transform3D(Basis.IDENTITY, pitch_pos)

	var gun: MeshInstance3D = gun_src.duplicate()
	gun.name = "Gun"
	gun_pitch.add_child(gun)
	gun.owner = model
	gun.transform = Transform3D(Basis.IDENTITY, -pitch_pos) * gun_xf

	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	gun_pitch.add_child(muzzle)
	muzzle.owner = model
	muzzle.position = (rel * MUZZLE_TIP + Vector3(0, 0, -0.06)) - pitch_pos

	# --- Built-in track-link animations (Tank_Forward / Backwards / TurningLeft / Right) ---
	# Copied from the GLB, re-targeted from "RootNode/..." to "Hull/...", set to loop.
	var ap: AnimationPlayer = ap_src.duplicate()
	ap.name = "AnimationPlayer"
	model.add_child(ap)
	ap.owner = model
	ap.root_node = NodePath("..")
	for lib_name in ap.get_animation_library_list():
		var lib_src: AnimationLibrary = ap.get_animation_library(lib_name)
		var lib_new := AnimationLibrary.new()
		for anim_name in lib_src.get_animation_list():
			var anim: Animation = lib_src.get_animation(anim_name).duplicate(true)
			anim.loop_mode = Animation.LOOP_LINEAR
			for t in anim.get_track_count():
				var tp := String(anim.track_get_path(t))
				if tp.begins_with("RootNode/"):
					anim.track_set_path(t, NodePath("Hull/" + tp.substr(9)))
			lib_new.add_animation(anim_name, anim)
		ap.remove_animation_library(lib_name)
		ap.add_animation_library(lib_name, lib_new)
	print("AnimationPlayer anims = ", ap.get_animation_list())
	# Make sure every descendant is owned by the new root so it is packed.
	_own_all(hull, model)
	_own_all(pivot, model)

	print("norm = ", norm)
	print("pivot_pos = ", pivot_pos)
	print("turret local xf = ", turret.transform)
	print("gun_pitch pos = ", gun_pitch.position)
	print("gun local xf = ", gun.transform)
	print("muzzle local pos = ", muzzle.position)
	print("muzzle global (model) = ", norm * MUZZLE_TIP)

	var packed := PackedScene.new()
	var err := packed.pack(model)
	if err != OK:
		push_error("pack failed: %d" % err)
		quit(1)
		return
	err = ResourceSaver.save(packed, OUT)
	if err != OK:
		push_error("save failed: %d" % err)
		quit(1)
		return
	print("Saved ", OUT)
	model.free()
	glb_inst.free()
	quit(0)

func _own_all(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		c.owner = owner_node
		_own_all(c, owner_node)
	if n != owner_node:
		n.owner = owner_node