extends SceneTree
## Gera a biblioteca de clipes de combate (espada, escudo, locomoção, reações).
## Lê os GLBs da Universal Animation Library (Quaternius, CC0) sem root motion e
## reescreve as trilhas para RioRig/Skeleton3D, o esqueleto dos personagens.
##
## godot --headless --path . --script tools/extract_clips.gd

const SOURCES := {
	"UAL1": "res://assets/animations/source/UAL1_Standard.glb",
	"UAL2": "res://assets/animations/source/UAL2_Standard.glb",
}

const CLIPS := {
	"UAL1": ["Idle_Loop", "Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop", "Roll",
		"Hit_Chest", "Hit_Head", "Death01", "Punch_Jab", "Sword_Idle", "Sword_Attack"],
	"UAL2": ["Sword_Regular_A", "Sword_Regular_B", "Sword_Regular_C", "Sword_Heavy_Combo",
		"Sword_Block", "Sword_Dash", "Idle_Shield_Loop", "Shield_OneShot", "Shield_Dash",
		"Idle_Shield_Break", "Hit_Knockback", "LayToIdle",
		"Zombie_Idle_Loop", "Zombie_Walk_Fwd_Loop", "Zombie_Scratch"],
}

const TARGET := "res://assets/animations/combate_clips.res"


func _initialize() -> void:
	var library := AnimationLibrary.new()
	for source in SOURCES:
		var document := GLTFDocument.new()
		var state := GLTFState.new()
		var path: String = ProjectSettings.globalize_path(SOURCES[source])
		if document.append_from_file(path, state) != OK:
			push_error("Não foi possível ler " + SOURCES[source])
			quit(1)
			return
		var scene := document.generate_scene(state)
		var players := scene.find_children("*", "AnimationPlayer", true, false)
		var animator: AnimationPlayer = players[0]
		for clip_name in CLIPS[source]:
			if not animator.has_animation(clip_name):
				push_error("Clipe ausente: " + clip_name + " em " + source)
				quit(1)
				return
			var animation := animator.get_animation(clip_name).duplicate(true) as Animation
			for track in animation.get_track_count():
				var bone := String(animation.track_get_path(track)).get_slice(":", 1)
				animation.track_set_path(track, NodePath("RioRig/Skeleton3D:" + bone))
			animation.loop_mode = Animation.LOOP_LINEAR if clip_name.ends_with("_Loop") else Animation.LOOP_NONE
			library.add_animation(clip_name, animation)
		scene.free()
	var error := ResourceSaver.save(library, TARGET)
	print("COMBATE CLIPS: ", error, " ", library.get_animation_list())
	quit(0 if error == OK else 1)
