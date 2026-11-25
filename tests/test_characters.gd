extends GutTest
## The toon characters (0.9): every part a look can pick exists in
## characters.glb, the merged mesh is skinned to the fighter rig, and the
## fingers curl.


func test_every_look_part_exists() -> void:
	var prefix := {&"top": "top_", &"bottom": "bottom_", &"kicks": "shoes_", &"hair": "hair_", &"hat": "hat_", &"face": "face_"}
	for kind: StringName in Look.KINDS:
		for id: StringName in Look.KINDS[kind]:
			if (kind == &"hair" and id == &"bald") or (kind == &"hat" and id == &"none"):
				continue
			assert_true(CharacterParts.has_part(StringName(prefix[kind] + id)), "%s %s has a model" % [kind, id])
	for part: StringName in [&"head", &"neck", &"hands", &"arms_skin", &"legs_skin"]:
		assert_true(CharacterParts.has_part(part), String(part))


func test_mesh_is_skinned_to_the_fighter_rig() -> void:
	var b := BlockBody.new()
	add_child_autofree(b)
	b.setup(Look.skin_data(Look.DEFAULT), false)
	var mesh := b.mesh_instance.mesh
	assert_eq(mesh.get_surface_count(), 2, "body and outline")
	var skin := b.mesh_instance.skin
	for i in skin.get_bind_count():
		assert_gte(b.skeleton.find_bone(skin.get_bind_name(i)), 0, "bind %s is a fighter bone" % skin.get_bind_name(i))
	var arr := mesh.surface_get_arrays(0)
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	for c in [cols[0], cols[cols.size() / 2], cols[cols.size() - 1]]:
		assert_true(CharacterParts.ROUGH.has(snappedf(c.a, 0.01)) or c.a > 0.4, "alpha is a roughness")
	var outline := mesh.surface_get_arrays(1)
	assert_lt((outline[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size(),
		"the outline skips the small details")


func test_clothes_swap_parts() -> void:
	var look := Look.DEFAULT.duplicate()
	look["top"] = "tank"
	look["bottom"] = "shorts"
	look["hat"] = "beanie"
	var parts := CharacterParts.parts_for(Look.skin_data(look))
	assert_has(parts, &"top_tank")
	assert_has(parts, &"arms_skin", "a tank top shows the arms")
	assert_has(parts, &"legs_skin", "shorts show the legs")
	assert_has(parts, &"hair_buzz", "hair is cut short under a beanie")
	assert_does_not_have(parts, &"hoodie")


func test_random_bots_vary() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var tops := {}
	var shirts := {}
	for i in 12:
		var l := Look.random(rng)
		tops[l["top"]] = true
		shirts[l["shirt"]] = true
	assert_gt(tops.size(), 2, "bots wear different tops")
	assert_gt(shirts.size(), 4, "in different colours")


func test_fingers_curl() -> void:
	var b := BlockBody.new()
	add_child_autofree(b)
	b.setup(Look.skin_data(Look.DEFAULT), false)
	var tip := b.skeleton.find_bone(&"RightIndexIntermediate")
	var wrist := b.skeleton.find_bone(&"RightHand")
	assert_gte(tip, 0, "the rig has fingers")
	b.keep_final_pose = true        # poses after the modifiers (the skeleton restores them afterwards)
	b.set_hands(HandPose.Shape.OPEN, HandPose.Shape.OPEN, true)
	await wait_physics_frames(3)
	var open: Vector3 = (b.final_pose[tip] as Transform3D).origin
	b.set_hands(HandPose.Shape.FIST, HandPose.Shape.FIST, true)
	await wait_physics_frames(3)
	var fist: Vector3 = (b.final_pose[tip] as Transform3D).origin
	var hand: Vector3 = (b.final_pose[wrist] as Transform3D).origin
	assert_gt(open.distance_to(fist), 0.02, "a fist moves the finger")
	assert_lt(fist.distance_to(hand), open.distance_to(hand), "a fist pulls the fingertips in")
