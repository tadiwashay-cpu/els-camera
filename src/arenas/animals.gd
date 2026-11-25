class_name Animals
extends Node3D
## Forest wildlife (0.9, Timber Hollow): deer, a fox, rabbits and birds
## modelled in Blender (Props), drawn as one MultiMesh per mesh (legs and
## wings are their own meshes, so they swing). Each animal runs a small
## state machine with timers and hysteresis (gamedev skills: game AI):
##   IDLE (graze, peck) <-> WANDER (stroll somewhere in its home)
##   any -> ALERT when a fighter comes within `alert` m (freeze, face them)
##   ALERT -> FLEE when one comes within `flee` m, or after staring a while;
##            back to IDLE once nobody is within alert * 1.3 for 2 s
##   FLEE -> IDLE once far from everyone and calm for a few seconds
## Birds: IDLE (peck about on the ground) -> FLY (take off together, circle,
## land somewhere else in their home) when someone comes close or a blast
## goes off. Cosmetic only: not networked, nothing collides with them.

enum State { IDLE, WANDER, ALERT, FLEE, FLY }

## kind -> walk / run speed (m/s), alert / flee distance, legs (hip offsets), leg mesh, sound
const KINDS := {
	&"deer": {"walk": 1.1, "run": 8.0, "alert": 14.0, "flee": 8.5, "leg": &"deer_leg",
		"hips": [Vector3(0.14, 0.95, 0.38), Vector3(-0.14, 0.95, 0.38), Vector3(0.14, 0.95, -0.38), Vector3(-0.14, 0.95, -0.38)],
		"sound": &"deer"},
	&"doe": {"walk": 1.1, "run": 8.0, "alert": 15.0, "flee": 9.0, "leg": &"deer_leg",
		"hips": [Vector3(0.14, 0.95, 0.38), Vector3(-0.14, 0.95, 0.38), Vector3(0.14, 0.95, -0.38), Vector3(-0.14, 0.95, -0.38)],
		"sound": &"deer"},
	&"fox": {"walk": 1.6, "run": 7.0, "alert": 10.0, "flee": 6.0, "leg": &"fox_leg",
		"hips": [Vector3(0.1, 0.32, 0.22), Vector3(-0.1, 0.32, 0.22), Vector3(0.1, 0.32, -0.22), Vector3(-0.1, 0.32, -0.22)],
		"sound": &"rustle"},
	&"rabbit": {"walk": 1.3, "run": 6.5, "alert": 8.0, "flee": 5.0, "leg": &"", "hips": [], "sound": &"rustle"},
	&"bird": {"walk": 0.5, "run": 7.0, "alert": 6.5, "flee": 6.5, "leg": &"", "hips": [], "sound": &"birds"},
}
## Where a bird's wings join the body.
const SHOULDER := Vector3(0.07, 0.15, 0.0)

## (x, z) -> ground height.
var ground: Callable
## (x, z) -> true where an animal may stand (not in the river, not in a wall).
var walkable: Callable
var beasts: Array[Dictionary] = []
var _mm: Dictionary = {}            # mesh id -> MultiMesh
var _rng := RandomNumberGenerator.new()
var _clock := 0.0
var _flock_cd := 0.0


func _init() -> void:
	_rng.seed = 2909


## Adds an animal of `kind` living in `home` (a rect in x/z).
func add(kind: StringName, home: Rect2) -> void:
	var at := _pick(home)
	beasts.append({"kind": kind, "home": home, "pos": Vector3(at.x, ground.call(at), at.y), "yaw": _rng.randf() * TAU,
		"state": State.IDLE, "timer": _rng.randf_range(1.0, 5.0), "target": at, "phase": _rng.randf() * TAU,
		"speed": 0.0, "calm": 0.0, "pitch": 0.0, "fly_h": 0.0, "threat": Vector3.ZERO})


## Builds the MultiMeshes once every animal is added.
func finish() -> void:
	var counts := {}
	for b in beasts:
		var info: Dictionary = KINDS[b["kind"]]
		counts[b["kind"]] = int(counts.get(b["kind"], 0)) + 1
		if info["leg"] != &"":
			counts[info["leg"]] = int(counts.get(info["leg"], 0)) + 4
		if b["kind"] == &"bird":
			counts[&"bird_wing"] = int(counts.get(&"bird_wing", 0)) + 2
	for id: StringName in counts:
		var mesh := Props.mesh(id)
		if mesh == null:
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = mesh
		mm.instance_count = int(counts[id])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Animals_%s" % id
		mmi.multimesh = mm
		mmi.material_override = Props.material(id)
		mmi.visibility_range_end = float(Props.DRAW_RANGE.get(id, 0.0))
		var info: Array = Props.INFO.get(id, [0.0, false, ""])
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(info[1]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Animals roam: bounds can't be worked out from where they started.
		mmi.custom_aabb = AABB(Vector3(-200, -50, -200), Vector3(400, 150, 400))
		add_child(mmi)
		_mm[id] = mm
	_draw()


## A loud bang at `at`: everything within `radius` runs (birds take off).
func startle(at: Vector3, radius: float) -> void:
	for b in beasts:
		if (b["pos"] as Vector3).distance_to(at) < radius:
			_flee(b, at)


## One frame: `threats` are the positions of the fighters.
func tick(threats: Array[Vector3], delta: float) -> void:
	_clock += delta
	_flock_cd = maxf(_flock_cd - delta, 0.0)
	for b in beasts:
		_think(b, threats, delta)
		_move(b, delta)
	_draw()


# ------------------------------------------------------------------ brains

func _think(b: Dictionary, threats: Array[Vector3], delta: float) -> void:
	var info: Dictionary = KINDS[b["kind"]]
	var pos: Vector3 = b["pos"]
	var near := INF
	var who := Vector3.ZERO
	for t in threats:
		var d := Vector2(t.x - pos.x, t.z - pos.z).length()
		if d < near:
			near = d
			who = t
	b["timer"] = float(b["timer"]) - delta
	var st: State = b["state"]
	if b["kind"] == &"bird":
		match st:
			State.FLY:
				if float(b["timer"]) <= 0.0 and near > 9.0:
					b["state"] = State.WANDER         # gliding down to land
					b["target"] = _pick(b["home"])
			_:
				if near < float(info["alert"]):
					_flee(b, who)
				elif st == State.IDLE and float(b["timer"]) <= 0.0:
					# A few hops to peck somewhere else.
					b["state"] = State.WANDER
					var p := Vector2(pos.x, pos.z) + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.6, 2.0)
					b["target"] = p if (b["home"] as Rect2).has_point(p) else _pick(b["home"])
		return
	match st:
		State.IDLE, State.WANDER:
			if near < float(info["flee"]):
				_flee(b, who)
			elif near < float(info["alert"]):
				b["state"] = State.ALERT
				b["timer"] = _rng.randf_range(2.5, 5.0)
				b["threat"] = who
			elif float(b["timer"]) <= 0.0:
				if st == State.IDLE:
					b["state"] = State.WANDER
					b["target"] = _pick(b["home"])
					b["timer"] = 12.0
				else:
					b["state"] = State.IDLE
					b["timer"] = _rng.randf_range(3.0, 8.0)
		State.ALERT:
			b["threat"] = who
			if near < float(info["flee"]) or float(b["timer"]) <= 0.0 and near < float(info["alert"]):
				_flee(b, who)
			elif near > float(info["alert"]) * 1.3:
				b["calm"] = float(b["calm"]) + delta
				if float(b["calm"]) > 2.0:
					b["state"] = State.IDLE
					b["timer"] = _rng.randf_range(1.0, 3.0)
			else:
				b["calm"] = 0.0
		State.FLEE:
			if near < float(info["flee"]) * 1.4 and Vector2(pos.x, pos.z).distance_to(b["target"]) < 2.0:
				_flee(b, who)                      # still chased: keep going
			elif near > float(info["alert"]) * 1.5:
				b["calm"] = float(b["calm"]) + delta
				if float(b["calm"]) > 3.0:
					b["state"] = State.IDLE
					b["timer"] = _rng.randf_range(2.0, 5.0)
			else:
				b["calm"] = 0.0


## Run (or fly) away from `from`, towards somewhere it may stand.
func _flee(b: Dictionary, from: Vector3) -> void:
	var info: Dictionary = KINDS[b["kind"]]
	var pos: Vector3 = b["pos"]
	var was: State = b["state"]
	b["calm"] = 0.0
	if b["kind"] == &"bird":
		if was == State.FLY:
			return
		b["state"] = State.FLY
		b["timer"] = _rng.randf_range(6.0, 10.0)
		b["fly_h"] = _rng.randf_range(6.0, 11.0)
		b["phase"] = _rng.randf() * TAU
		if _flock_cd <= 0.0:
			_flock_cd = 4.0
			Audio.play(&"birds", pos + Vector3.UP, -3.0)
		return
	var away := Vector2(pos.x - from.x, pos.z - from.z)
	away = away.normalized() if away.length() > 0.1 else Vector2.from_angle(_rng.randf() * TAU)
	var target := Vector2(pos.x, pos.z)
	for k in 9:
		# Straight away first, then fanning out until there's ground to run to.
		var turn: float = 0.0 if k == 0 else 0.35 * ceil(k / 2.0) * (1.0 if k % 2 else -1.0)
		var p := Vector2(pos.x, pos.z) + away.rotated(turn) * _rng.randf_range(12.0, 18.0)
		if walkable.call(p) and walkable.call((Vector2(pos.x, pos.z) + p) * 0.5):
			target = p
			break
	b["target"] = target
	b["state"] = State.FLEE
	if was != State.FLEE:
		Audio.play(info["sound"], pos + Vector3.UP * 0.5, -6.0 if b["kind"] == &"rabbit" else -2.0)


func _pick(home: Rect2) -> Vector2:
	for k in 12:
		var p := Vector2(_rng.randf_range(home.position.x, home.end.x), _rng.randf_range(home.position.y, home.end.y))
		if walkable.is_null() or walkable.call(p):
			return p
	return home.get_center()


# ------------------------------------------------------------------ bodies

func _move(b: Dictionary, delta: float) -> void:
	var info: Dictionary = KINDS[b["kind"]]
	var pos: Vector3 = b["pos"]
	var st: State = b["state"]
	var want := 0.0
	var dir := Vector2.ZERO
	var flat := Vector2(pos.x, pos.z)
	var target: Vector2 = b["target"]
	if st in [State.WANDER, State.FLEE]:
		var to := target - flat
		if to.length() < 0.4:
			if st == State.WANDER:
				b["state"] = State.IDLE
				b["timer"] = _rng.randf_range(2.0, 7.0)
		else:
			dir = to.normalized()
			want = float(info["run"] if st == State.FLEE else info["walk"])
	if b["kind"] == &"bird" and st == State.FLY:
		# Circle up above the home, flapping.
		var home: Rect2 = b["home"]
		var a := _clock * 0.7 + float(b["phase"])
		var c := home.get_center() + Vector2(cos(a), sin(a)) * (home.size.length() * 0.3 + 3.0)
		dir = (c - flat).normalized()
		want = float(info["run"])
	var speed := move_toward(float(b["speed"]), want, delta * (14.0 if st == State.FLEE else 4.0))
	b["speed"] = speed
	if dir != Vector2.ZERO:
		var yaw := atan2(dir.x, dir.y)
		b["yaw"] = lerp_angle(float(b["yaw"]), yaw, minf(delta * (9.0 if st == State.FLEE else 4.0), 1.0))
	elif st == State.ALERT:
		var t: Vector3 = b["threat"]
		b["yaw"] = lerp_angle(float(b["yaw"]), atan2(t.x - pos.x, t.z - pos.z), minf(delta * 3.0, 1.0))
	var fwd := Vector2(sin(float(b["yaw"])), cos(float(b["yaw"])))
	var next := flat + fwd * speed * delta
	if b["kind"] != &"bird" and not walkable.call(next):
		next = flat                            # never into the river
		b["speed"] = 0.0
	var g: float = ground.call(next)
	var y := g
	if b["kind"] == &"bird":
		var h: float = b["fly_h"] if st == State.FLY else 0.0
		var cur := pos.y - g
		y = g + move_toward(cur, h, delta * (5.0 if st == State.FLY else 3.0))
		if st == State.WANDER and cur > 0.3:
			y = g + move_toward(cur, 0.0, delta * 3.0)   # gliding in
	b["pos"] = Vector3(next.x, y, next.y)
	b["phase"] = float(b["phase"]) + delta * (2.0 + speed * (5.0 if b["kind"] == &"rabbit" else 2.6))


func _draw() -> void:
	var used := {}
	for b in beasts:
		var kind: StringName = b["kind"]
		var info: Dictionary = KINDS[kind]
		var pos: Vector3 = b["pos"]
		var speed: float = b["speed"]
		var ph: float = b["phase"]
		var st: State = b["state"]
		var run := clampf(speed / float(info["run"]), 0.0, 1.0)
		var lift := 0.0
		var pitch := 0.0
		match kind:
			&"rabbit":
				if speed > 0.2:
					lift = absf(sin(ph)) * (0.12 + 0.25 * run)
					pitch = -cos(ph) * 0.25
			&"bird":
				if st == State.IDLE and fmod(ph, 3.0) < 0.35:
					pitch = 0.5                          # a peck
			_:
				lift = absf(sin(ph)) * (0.02 + 0.12 * run * run)
				pitch = sin(ph) * 0.12 * run * run
				if st == State.IDLE and fmod(ph * 0.3, 4.0) < 2.2:
					pitch = 0.12                         # grazing, nose down
		var xf := Transform3D(Basis(Vector3.UP, float(b["yaw"])) * Basis(Vector3.RIGHT, pitch), pos + Vector3.UP * lift)
		_put(used, kind, xf)
		if info["leg"] != &"":
			var hips: Array = info["hips"]
			var swing := (0.25 + 0.6 * run) * minf(speed / maxf(float(info["walk"]), 0.1), 1.0)
			for k in hips.size():
				# Diagonal pairs together (a trot); a gallop throws the pairs wider.
				var a := sin(ph + (0.0 if k == 0 or k == 3 else PI)) * swing
				_put(used, info["leg"], xf * Transform3D(Basis(Vector3.RIGHT, a), hips[k]))
		if kind == &"bird":
			var flap := sin(_clock * 24.0 + ph) * 0.9 if st == State.FLY or pos.y - float(ground.call(Vector2(pos.x, pos.z))) > 0.3 else -0.2
			for side: float in [1.0, -1.0]:
				var wing := Transform3D(Basis(Vector3.BACK, flap * side), Vector3(SHOULDER.x * side, SHOULDER.y, 0.0))
				wing = wing.scaled_local(Vector3(side, 1.0, 1.0))
				_put(used, &"bird_wing", xf * wing)


func _put(used: Dictionary, id: StringName, xf: Transform3D) -> void:
	var mm: MultiMesh = _mm.get(id)
	if mm == null:
		return
	var i: int = used.get(id, 0)
	if i < mm.instance_count:
		mm.set_instance_transform(i, xf)
	used[id] = i + 1
