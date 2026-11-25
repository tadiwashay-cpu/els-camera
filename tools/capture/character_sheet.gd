extends Node
## Dev: the toon characters (0.9) without a device.
##   xvfb-run -a godot --path . --resolution 1800x1000 res://tools/capture/character_sheet.tscn -- OUT.png [mode]
## mode: lineup (preset looks and random bots, default), parts (every top,
## bottom, shoe, hair, hat and face), hands (close-ups of the finger grips:
## sword, hammer, shield, fists), front (one fighter up close, front and
## back), heads (the default head from four sides).

var _bodies: Array[BlockBody] = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0]
	var mode := args[1] if args.size() > 1 else "lineup"
	get_tree().current_scene = null
	_lights()
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	match mode:
		"parts":
			_parts(cam)
		"hands":
			_hands(cam)
		"front":
			_front(cam)
		"heads":
			_heads(cam)
		_:
			_lineup(cam)
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("CHARACTER_SHEET saved ", out)
	get_tree().quit()


func _lights() -> void:
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.3, 0.36, 0.46)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.8)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 30, 0)
	sun.shadow_enabled = true
	add_child(sun)


func _body(look: Variant, at: Vector3, yaw: float, clip: StringName = &"Idle", t: float = 0.0) -> BlockBody:
	var b := BlockBody.new()
	add_child(b)
	b.setup(look if look is SkinData else Look.skin_data(look), false)
	b.position = at
	b.rotation.y = yaw
	if clip != &"":
		b.anim.play(clip)
		b.anim.seek(t, true)
		b.anim.pause()
	_bodies.append(b)
	return b


func _label(text: String, at: Vector3, size: int = 40) -> void:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.003
	l.position = at
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(l)


func _hold(b: BlockBody, id: StringName) -> void:
	var w := Registry.weapon(id)
	var sock := b.socket_l if w.hand == &"left" else b.socket_r
	var mi := MeshInstance3D.new()
	mi.mesh = w.mesh()
	sock.add_child(mi)


func _lineup(cam: Camera3D) -> void:
	var looks: Array = [Look.DEFAULT]
	for i in Registry.skins.size():
		looks.append(Registry.skin(i))
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 5:
		looks.append(Look.random(rng))
	for i in looks.size():
		_body(looks[i], Vector3(float(i % 5) * 0.95, -2.2 * float(i / 5), 0), 0.35, &"Idle", 0.3)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 4.5
	cam.position = Vector3(1.9, -0.1, 6.0)


func _parts(cam: Camera3D) -> void:
	var rows: Array = [[&"top", Look.TOPS.keys()], [&"bottom", Look.BOTTOMS.keys()], [&"kicks", Look.KICKS.keys()],
		[&"hair", Look.HAIR.keys()], [&"hat", Look.HATS.keys()], [&"face", Look.FACES.keys()]]
	var x := 0.0
	var y := 0.0
	for r in rows.size():
		var kind: StringName = rows[r][0]
		for i in (rows[r][1] as Array).size():
			var look := Look.DEFAULT.duplicate()
			look["shirt"] = (i * 3 + r) % Look.CLOTH.size()
			look["hair_color"] = (i + r) % Look.HAIR_COLORS.size()
			look["hat_color"] = (i * 5 + 2) % Look.CLOTH.size()
			look[String(kind)] = String(rows[r][1][i])
			var head_row := kind in [&"hair", &"hat", &"face"]
			_body(look, Vector3(x, y - (1.25 if head_row else 0.0), 0), 0.3 if kind != &"face" else 0.0)
			_label(String(rows[r][1][i]), Vector3(x, y + (0.72 if head_row else 2.05), 0.4), 32)
			x += 0.62
		x += 0.35
		if r == 2:
			x = 0.0
			y = -2.4
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 4.4
	cam.position = Vector3(5.2, -0.2, 6.0)


func _hands(cam: Camera3D) -> void:
	# One weapon per shot, the camera on the hand that holds it.
	var id := StringName(OS.get_cmdline_user_args()[2]) if OS.get_cmdline_user_args().size() > 2 else &"sword"
	var clips := {&"sword": &"Sword_Idle", &"hammer": &"Heavy_Idle", &"shield": &"Shield_Idle", &"fists": &"Idle",
		&"spear": &"Spear_Idle", &"bow": &"Bow_Draw", &"pistol": &"Aim"}
	var b := _body(Look.DEFAULT, Vector3.ZERO, -0.5, clips.get(id, &"Sword_Idle"), 0.2)
	var w := Registry.weapon(id)
	var left := w.hand == &"left"
	if id != &"fists":
		_hold(b, id)
		var GRIP := HandPose.Shape.GRIP
		var FIST := HandPose.Shape.FIST
		var both := w.both_hands or FPViewModel.family(w) in [&"heavy", &"polearm", &"bow"]
		b.set_hands(GRIP if (not left or both) else FIST, GRIP if (left or both) else FIST, true)
	else:
		b.set_hands(HandPose.Shape.FIST, HandPose.Shape.FIST, true)
	await get_tree().process_frame
	var hand := b.bone_position(&"LeftHand" if left else &"RightHand")
	cam.fov = 30.0
	cam.position = hand + Vector3(0.25, 0.15, 1.0)
	cam.look_at(hand)


func _heads(cam: Camera3D) -> void:
	for i in 4:
		_body(Look.DEFAULT, Vector3(float(i) * 0.5, 0, 0), [0.0, -0.8, -1.57, PI][i], &"Idle", 0.3)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 0.62
	cam.position = Vector3(0.75, 1.72, 6.0)


func _front(cam: Camera3D) -> void:
	for i in 2:
		_body(Look.DEFAULT, Vector3(float(i) * 1.4, 0, 0), 0.25 if i == 0 else PI - 0.25, &"Idle", 0.3)
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 2.1
	cam.position = Vector3(0.7, 1.0, 6.0)
