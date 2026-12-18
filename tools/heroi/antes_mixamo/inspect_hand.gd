extends SceneTree
## Mede a orientação dos ossos das mãos em poses de referência (para posicionar espada e escudo).
## godot --headless --path . --script res://tools/inspect_hand.gd

func _local(hand_world: Transform3D, p: Vector3) -> Vector3:
	return hand_world.affine_inverse() * p

func _initialize() -> void:
	var m: Node3D = load("res://assets/characters/hero.glb").instantiate()
	root.add_child(m)
	var anim: AnimationPlayer = m.find_children("*", "AnimationPlayer", true, false)[0]
	anim.add_animation_library("combate", load("res://assets/animations/combate_clips.res"))
	var sk: Skeleton3D = m.find_children("*", "Skeleton3D", true, false)[0]
	print("skeleton global basis scale: ", sk.global_transform.basis.get_scale(), " path ", m.get_path_to(sk))
	var names := []
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if n.ends_with("_r") and (n.begins_with("hand") or n.begins_with("index_01") or n.begins_with("middle_01") or n.begins_with("pinky_01") or n.begins_with("ring_01") or n.begins_with("thumb_01") or n.begins_with("lowerarm")):
			names.append(n)
	print("bones r: ", names)
	for clip in ["Sword_Idle", "Idle_Shield_Loop", "Idle_Loop"]:
		anim.play("combate/" + clip)
		anim.seek(0.3, true)
		for side in ["r", "l"]:
			var hi := sk.find_bone("hand_" + side)
			var hw: Transform3D = sk.global_transform * sk.get_bone_global_pose(hi)
			var pts := {}
			for b in ["index_01", "middle_01", "ring_01", "pinky_01", "thumb_01", "lowerarm"]:
				var bi := sk.find_bone(b + "_" + side)
				if bi >= 0:
					pts[b] = _local(hw, (sk.global_transform * sk.get_bone_global_pose(bi)).origin)
			var fwd := (hw.basis.inverse() * Vector3(0, 0, 1)).normalized()
			var up := (hw.basis.inverse() * Vector3(0, 1, 0)).normalized()
			print("%s hand_%s scale=%s worldpos=%s" % [clip, side, hw.basis.get_scale(), hw.origin])
			for k in pts:
				print("   %s local %s" % [k, pts[k]])
			print("   model fwd(+Z) in hand local %s  up %s" % [fwd, up])
	quit(0)
