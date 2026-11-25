extends Arena
## Timber Hollow (0.9): a forest hollow in late-afternoon light. A clearing
## with a campfire in the middle (the hub every path leads to), a rocky tor
## to the north-west with a flat top (the high ground), a river gorge down
## the east side crossed by a plank bridge and a fallen pine, a ranger
## lookout tower on the far bank (the mystery crate lands on top), a
## hunter's hide in the south-west; pines and oaks all round, rocks, logs
## and ferns for cover. Deer, a fox, rabbits and birds live here (Animals)
## and run from fighters.
##   Hazard: the river. Knocked off a bridge you swim, the current carries
##   you south, and past the end of the gorge you go over the falls (the
##   kill is whoever knocked you in). Muddy banks climb out at two places.
##   Twists: mushroom bounce pads (clearing -> tor top, across the gorge
##   both ways), the narrow log bridge with a weapon spawner in the middle.
## Level design (gamedev skills): dirt paths are the leading lines from
## every spawn area to the clearing and the bridges; the tor, the tower and
## the gorge are landmarks you can see from the clearing; every area has
## two ways in.

const GRASS := Color(0.38, 0.6, 0.26)
const GRASS_DARK := Color(0.27, 0.48, 0.22)
const DIRT := Color(0.56, 0.42, 0.28)
const MUD := Color(0.36, 0.28, 0.2)
const STONE := Color(0.55, 0.55, 0.52)
const STONE_DARK := Color(0.4, 0.4, 0.39)
const WOOD := Color(0.56, 0.4, 0.24)
const OLD_WOOD := Color(0.42, 0.31, 0.21)
const ROOF := Color(0.55, 0.22, 0.16)

const CLEARING := Vector2(-6.0, 2.0)
const TOR := Vector2(-25.0, -24.0)
const TOWER := Vector2(34.0, -18.0)
const HIDE := Vector2(-24.0, 24.0)
const MEADOW := Vector2(34.0, -34.0)
## The river: its bed half-width, the water surface, the current (m/s south).
const RIVER_HALF := 3.4
const WATER := -1.2
const CURRENT := 2.6
## Where the banks are gentle enough to climb out (z), and the falls (z).
const EXITS: Array[float] = [-21.0, 9.0]
const FALLS_Z := 43.0
## Bridges across the gorge (z).
const PLANK_Z := -9.0
const LOG_Z := 17.0
const DECK_H := 6.4

var _noise: FastNoiseLite
var animals: Animals
var _foam: Array[MeshInstance3D] = []
var _clock_t := 0.0
## Dirt paths (leading lines): polylines in x/z.
var _paths: Array[PackedVector2Array] = []


func build() -> void:
	merge = true
	surface = &"forest"
	kill_y = -9.0
	bounds = 52.0
	water_level = WATER
	wade_dps = 0.0           # wading the shallows is only slow
	swim_dps = 2.5           # the cold river wears you down
	drown_cause = "was swept away"
	_noise = FastNoiseLite.new()
	_noise.seed = 404
	_noise.frequency = 0.045
	_paths = [
		PackedVector2Array([CLEARING, Vector2(4, -4), Vector2(river_x(PLANK_Z) - 7.0, PLANK_Z)]),
		PackedVector2Array([Vector2(river_x(PLANK_Z) + 7.0, PLANK_Z), Vector2(30, -10), TOWER + Vector2(0, 12)]),
		PackedVector2Array([CLEARING, Vector2(-14, -8), TOR + Vector2(6, 8)]),
		PackedVector2Array([CLEARING, Vector2(-14, 14), HIDE + Vector2(4, -2)]),
		PackedVector2Array([CLEARING, Vector2(4, 12), Vector2(river_x(LOG_Z) - 8.0, LOG_Z)]),
		PackedVector2Array([Vector2(river_x(LOG_Z) + 8.0, LOG_Z), Vector2(32, 26), Vector2(30, 36)]),
		PackedVector2Array([TOWER + Vector2(0, -8), MEADOW]),
	]
	_look()
	terrain(Rect2(-52.0, -54.0, 108.0, 108.0), 2.0, ground_at, _paint, &"forest")
	_clearing()
	_tor()
	_bridges()
	_tower()
	_hide()
	_river()
	bounce_pad(at(CLEARING + Vector2(-10, -4)), at(TOR, DECK_TOP_OFFSET) + Vector3(2.0, 0, 2.0), 3.0, Color(1.0, 0.35, 0.3))
	bounce_pad(at(Vector2(river_x(2.0) - 8.0, 2.0)), at(Vector2(river_x(-1.0) + 9.5, -1.0)), 3.5, Color(1.0, 0.35, 0.3))
	bounce_pad(at(Vector2(river_x(30.0) + 8.5, 30.0)), at(Vector2(river_x(27.0) - 9.0, 27.0)), 3.5, Color(1.0, 0.35, 0.3))
	for pad: Dictionary in pads:
		# Toadstool rims round the pads.
		prop(&"mushrooms", (pad["at"] as Vector3) + Vector3(1.3, 0, 0.4), 20.0, 1.3)
		prop(&"mushrooms", (pad["at"] as Vector3) + Vector3(-1.1, 0, -0.9), 200.0, 1.0)
	_woods()
	_cover()

	spawn_points = [at(CLEARING + Vector2(-7, -5)), at(CLEARING + Vector2(6, 7)), at(CLEARING + Vector2(-8, 8)),
		at(Vector2(-30, 8)), at(Vector2(-14, 32)), at(Vector2(-36, -8)), at(Vector2(-10, -30)), at(Vector2(4, -26)),
		at(Vector2(34, 2)), at(Vector2(30, 32)), at(Vector2(40, -30)), at(Vector2(6, 30))]
	spawner_points = [at(TOR, DECK_TOP_OFFSET), at(TOWER + Vector2(-4, 8)), at(HIDE + Vector2(0, 0), 2.4),
		at(CLEARING + Vector2(0, 7)), Vector3(river_x(LOG_Z), _log_top(), LOG_Z), Vector3(river_x(PLANK_Z), _plank_y(0.0), PLANK_Z),
		at(MEADOW), at(Vector2(4, 34))]
	pickup_points = [at(CLEARING + Vector2(8, -2)), at(CLEARING + Vector2(-9, 0)), at(Vector2(-18, -14)), at(Vector2(-32, 18)),
		at(Vector2(8, -18)), at(Vector2(32, 10)), at(Vector2(38, -6)), at(Vector2(12, 26))]
	mystery_point = Vector3(TOWER.x, _tower_top(), TOWER.y)
	_animals()
	explosion.connect(func(where: Vector3, _by: Fighter) -> void: animals.startle(where, 28.0))


const DECK_TOP_OFFSET := 0.6


func _look() -> void:
	var mat := env.sky.sky_material as ProceduralSkyMaterial
	mat.sky_top_color = Color(0.25, 0.48, 0.82)
	mat.sky_horizon_color = Color(0.95, 0.84, 0.66)
	mat.ground_horizon_color = Color(0.55, 0.62, 0.45)
	mat.ground_bottom_color = Color(0.18, 0.25, 0.16)
	env.fog_light_color = Color(0.78, 0.82, 0.66)
	env.fog_density = 0.0045
	env.ambient_light_energy = 0.62
	env.adjustment_saturation = 1.18
	sun.rotation_degrees = Vector3(-38, 52, 0)
	sun.light_energy = 1.1
	sun.light_color = Color(1.0, 0.88, 0.7)


# ------------------------------------------------------------------ ground

## The river's centre line at depth z (it meanders).
static func river_x(z: float) -> float:
	return 19.0 + 2.6 * sin(z * 0.075) + 1.2 * sin(z * 0.21 + 1.0)


## How far (x/z) a point is from the river's centre line.
static func river_off(p: Vector2) -> float:
	return absf(p.x - river_x(p.y))


## Ground height at (x, z): gentle rolls, the flat clearing, the tor, hills
## round the edge, and the gorge cut through it all.
func ground_at(p: Vector2) -> float:
	var h := 0.55 + (_noise.get_noise_2dv(p) if _noise else 0.0) * 0.9
	h = lerpf(0.35, h, smoothstep(9.0, 15.0, p.distance_to(CLEARING)))
	h += 5.2 * exp(-p.distance_squared_to(TOR) / 110.0)
	h += 0.7 * smoothstep(24.0, 34.0, p.x)
	var edge := maxf(absf(p.x - 2.0), absf(p.y))
	h += 9.0 * smoothstep(43.0, 50.0, edge)
	# The gorge: steep banks, gentle where you can climb out.
	var u := river_off(p)
	var gentle := 0.0
	for z in EXITS:
		gentle = maxf(gentle, 1.0 - smoothstep(2.0, 4.5, absf(p.y - z)))
	var soft := lerpf(2.2, 8.0, gentle)
	var bed := -3.0 - 18.0 * smoothstep(FALLS_Z + 1.0, FALLS_Z + 4.0, p.y)
	bed += 13.0 * (1.0 - smoothstep(-49.0, -44.0, p.y))      # the spring: the bed climbs out in the north
	return lerpf(bed, h, smoothstep(RIVER_HALF, RIVER_HALF + soft, u))


## A point on the ground at (x, z), `up` metres above it.
func at(p: Vector2, up: float = 0.0) -> Vector3:
	return Vector3(p.x, ground_at(p) + up, p.y)


func _on_path(p: Vector2) -> float:
	var best := INF
	for line in _paths:
		for i in line.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
			best = minf(best, p.distance_to(q))
	return best


func _paint(c: Vector3, n: Vector3) -> Color:
	var p := Vector2(c.x, c.z)
	if c.y < WATER - 0.2:
		return MUD.darkened(0.15)
	if n.y < 0.72:
		return STONE.lerp(STONE_DARK, 0.5 + 0.5 * _noise.get_noise_2d(c.x * 3.0, c.z * 3.0))
	if c.y < WATER + 0.6 and river_off(p) < RIVER_HALF + 8.0:
		return MUD
	if _on_path(p) < 1.6:
		return DIRT.lerp(DIRT.darkened(0.15), 0.5 + 0.5 * _noise.get_noise_2d(c.x * 4.0, c.z * 4.0))
	if c.y > 4.2 and p.distance_to(TOR) < 12.0:
		return STONE.lerp(GRASS, 0.35)
	var k := 0.5 + 0.5 * _noise.get_noise_2d(c.x * 2.0 + 50.0, c.z * 2.0)
	return GRASS.lerp(GRASS_DARK, k)


## Where an animal may stand: dry, inside the hills, off the gorge's banks.
func walkable(p: Vector2) -> bool:
	return river_off(p) > RIVER_HALF + 3.5 and maxf(absf(p.x - 2.0), absf(p.y)) < 41.0 and p.distance_to(TOR) > 7.0


# ------------------------------------------------------------------ places

## The clearing: a campfire ring, log benches, a stump, flowers round the edge.
func _clearing() -> void:
	var fire := at(CLEARING)
	for k in 9:
		var a := TAU * k / 9.0
		prop(&"rock_b", fire + Vector3(cos(a) * 1.15, -0.05, sin(a) * 1.15), k * 40.0, 0.28)
	glow_static(Vector3(0.9, 0.25, 0.9), fire + Vector3(0, 0.1, 0), Color(1.0, 0.45, 0.1))
	glow_static(Vector3(0.45, 0.5, 0.45), fire + Vector3(0, 0.35, 0), Color(1.0, 0.75, 0.2), 45.0)
	for k in 3:
		var a := TAU * k / 3.0 + 0.4
		prop(&"log", fire + Vector3(cos(a) * 3.6, -0.15, sin(a) * 3.6), -rad_to_deg(a) + 90.0, 0.55)
	prop(&"stump", at(CLEARING + Vector2(5.5, -5.0)), 30.0, 1.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	for k in 18:
		var a := rng.randf() * TAU
		var r := rng.randf_range(9.0, 13.0)
		prop(&"flowers", at(CLEARING + Vector2(cos(a), sin(a)) * r), rng.randf() * 360.0, rng.randf_range(1.0, 1.4))
	surface = &"wood"
	for c: Vector2 in [Vector2(9, 4), Vector2(-10, 9)]:
		var base := at(CLEARING + c)
		breakable(Breakable.Kind.CRATE, Vector3(1, 1, 1), base + Vector3(-0.55, 0.5, 0), Color(0.82, 0.66, 0.42))
		breakable(Breakable.Kind.CRATE, Vector3(1, 1, 1), base + Vector3(0.55, 0.5, 0.1), Color(0.76, 0.6, 0.38))
		breakable(Breakable.Kind.CRATE, Vector3(1, 1, 1), base + Vector3(0.0, 1.5, 0.05), Color(0.8, 0.64, 0.4))
	breakable(Breakable.Kind.BARREL, Vector3(0.8, 1.1, 0.8), at(CLEARING + Vector2(-4, -8), 0.55), Color(0.85, 0.16, 0.12))
	surface = &"forest"


## The tor: a rocky hill with a flat stone top and boulders round it.
func _tor() -> void:
	surface = &"rock"
	var top := at(TOR)
	block(Vector3(8.0, 2.4, 7.0), top + Vector3(0, DECK_TOP_OFFSET - 1.2, 0), STONE, 12.0)
	var rocks: Array[StringName] = [&"rock_a", &"rock_b", &"rock_c", &"rock_d"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 9:
		var a := TAU * k / 9.0 + 0.3
		if absf(wrapf(a - 0.8, -PI, PI)) < 0.55:
			continue                             # the way up from the clearing stays open
		var r := rng.randf_range(5.2, 7.0)
		var p := TOR + Vector2(cos(a), sin(a)) * r
		prop(rocks[k % 4], at(p, -0.6), rng.randf() * 360.0, rng.randf_range(2.2, 3.4))
	for k in 6:
		var a := rng.randf() * TAU
		prop(rocks[k % 4], at(TOR + Vector2(cos(a), sin(a)) * rng.randf_range(9.0, 13.0), -0.4), rng.randf() * 360.0,
			rng.randf_range(1.2, 2.0))
	surface = &"wood"
	breakable(Breakable.Kind.BARREL, Vector3(0.8, 1.1, 0.8), top + Vector3(-2.5, DECK_TOP_OFFSET + 0.55, -1.5), Color(0.85, 0.16, 0.12))
	surface = &"forest"


## The plank bridge's deck height, t = -1 (west end) .. 1 (east end).
func _plank_y(t: float) -> float:
	var west := ground_at(Vector2(river_x(PLANK_Z) - 8.0, PLANK_Z))
	var east := ground_at(Vector2(river_x(PLANK_Z) + 8.0, PLANK_Z))
	return lerpf(west, east, t * 0.5 + 0.5) + 0.05


func _log_top() -> float:
	return maxf(ground_at(Vector2(river_x(LOG_Z) - 7.5, LOG_Z)), ground_at(Vector2(river_x(LOG_Z) + 7.5, LOG_Z))) + 0.55


## The plank bridge (rails you can smash) and the fallen pine across the gorge.
func _bridges() -> void:
	surface = &"wood"
	var rx := river_x(PLANK_Z)
	var w := Vector3(rx - 8.0, _plank_y(-1.0), PLANK_Z)
	var e := Vector3(rx + 8.0, _plank_y(1.0), PLANK_Z)
	ramp(w, e, 3.2, WOOD, 0.35)
	for side: float in [-1.6, 1.6]:
		for k in 4:
			var t := -0.75 + 0.5 * k
			var p := Vector3(rx + t * 8.0, _plank_y(t) + 0.45, PLANK_Z + side)
			breakable(Breakable.Kind.RAIL, Vector3(3.8, 0.9, 0.18), p, WOOD.lightened(0.1))
		for x: float in [-5.5, 5.5]:
			deco(Vector3(0.3, 4.5, 0.3), Vector3(rx + x, _plank_y(x / 8.0) - 2.2, PLANK_Z + side), OLD_WOOD, &"wood")
	# The fallen pine: drawn by Blender, walked on along a hidden plank.
	var lx := river_x(LOG_Z)
	var top := _log_top()
	prop(&"log_bridge", Vector3(lx, top - 0.55, LOG_Z), 4.0, 1.0)
	var b := StaticBody3D.new()
	b.name = "LogBridge"
	b.collision_layer = Game.L_WORLD
	b.collision_mask = 0
	b.position = Vector3(lx, top - 0.2, LOG_Z)
	b.rotation.y = deg_to_rad(4.0)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(17.0, 0.4, 1.3)
	cs.shape = shape
	b.add_child(cs)
	nav.add_child(b)
	surface = &"forest"


func _tower_top() -> float:
	return ground_at(TOWER) + DECK_H


## The ranger lookout on the far bank: four posts, a deck with rails, a
## roof, a long stair up from the south.
func _tower() -> void:
	surface = &"wood"
	var g := ground_at(TOWER)
	var top := _tower_top()
	block(Vector3(5.2, 0.3, 5.2), Vector3(TOWER.x, top - 0.15, TOWER.y), WOOD)
	for c: Vector2 in [Vector2(-2.3, -2.3), Vector2(2.3, -2.3), Vector2(-2.3, 2.3), Vector2(2.3, 2.3)]:
		var foot := ground_at(TOWER + c)
		var h := top + 3.2 - foot + 0.5
		deco(Vector3(0.32, h, 0.32), Vector3(TOWER.x + c.x, foot - 0.5 + h * 0.5, TOWER.y + c.y), OLD_WOOD, &"wood")
		deco(Vector3(0.18, 0.18, 6.0), Vector3(TOWER.x + c.x, (foot + top) * 0.5, TOWER.y), OLD_WOOD, &"wood", 0.0, 35.0 * signf(c.x * c.y))
	deco(Vector3(6.4, 0.25, 6.4), Vector3(TOWER.x, top + 3.4, TOWER.y), ROOF, &"wood", 0.0, 0.0, 0.0)
	deco(Vector3(4.4, 0.25, 4.4), Vector3(TOWER.x, top + 3.75, TOWER.y), ROOF.darkened(0.15), &"wood", 45.0)
	for z: float in [-2.5]:
		breakable(Breakable.Kind.RAIL, Vector3(5.0, 0.95, 0.2), Vector3(TOWER.x, top + 0.47, TOWER.y + z), WOOD.lightened(0.1))
	for x: float in [-2.5, 2.5]:
		breakable(Breakable.Kind.RAIL, Vector3(0.2, 0.95, 5.0), Vector3(TOWER.x + x, top + 0.47, TOWER.y), WOOD.lightened(0.1))
	var foot := TOWER + Vector2(1.2, 15.0)
	ramp(at(foot, -0.05), Vector3(TOWER.x + 1.2, top - 0.15, TOWER.y + 2.6), 2.2, OLD_WOOD)
	for k in 3:
		var t := 0.25 + 0.25 * k
		var p := at(foot).lerp(Vector3(TOWER.x + 1.2, top, TOWER.y + 2.6), t)
		deco(Vector3(0.25, p.y - ground_at(Vector2(p.x, p.z)) + 0.5, 0.25), Vector3(p.x, (p.y + ground_at(Vector2(p.x, p.z))) * 0.5 - 0.25, p.z),
			OLD_WOOD, &"wood")
	breakable(Breakable.Kind.CRATE, Vector3(1.2, 1.2, 1.2), at(TOWER + Vector2(-4.5, 4.0), 0.6), Color(0.8, 0.64, 0.4))
	breakable(Breakable.Kind.BARREL, Vector3(0.8, 1.1, 0.8), at(TOWER + Vector2(4.5, 3.0), 0.55), Color(0.85, 0.16, 0.12))
	surface = &"forest"


## The hunter's hide: a raised platform with low walls, a ramp up.
func _hide() -> void:
	surface = &"wood"
	var g := ground_at(HIDE)
	var deck := g + 2.4
	block(Vector3(4.5, 0.3, 4.5), Vector3(HIDE.x, deck - 0.15, HIDE.y), WOOD)
	for c: Vector2 in [Vector2(-2, -2), Vector2(2, -2), Vector2(-2, 2), Vector2(2, 2)]:
		var foot := ground_at(HIDE + c)
		deco(Vector3(0.3, deck - foot + 0.4, 0.3), Vector3(HIDE.x + c.x, (deck + foot) * 0.5 - 0.2, HIDE.y + c.y), OLD_WOOD, &"wood")
	block(Vector3(4.5, 1.0, 0.25), Vector3(HIDE.x, deck + 0.5, HIDE.y - 2.15), OLD_WOOD)
	block(Vector3(0.25, 1.0, 4.5), Vector3(HIDE.x - 2.15, deck + 0.5, HIDE.y), OLD_WOOD)
	ramp(at(HIDE + Vector2(9.0, 1.0), -0.05), Vector3(HIDE.x + 2.2, deck - 0.15, HIDE.y + 1.0), 2.0, OLD_WOOD)
	for k in 2:
		var base := at(HIDE + Vector2(-5.0, 5.0 + k * 2.2))
		breakable(Breakable.Kind.CRATE, Vector3(1, 1, 1), base + Vector3(0, 0.5, 0), Color(0.8, 0.64, 0.4))
	surface = &"forest"


## The river: water down the gorge, white water at the falls, rocks in it,
## the nav mesh cut out of the river bed (bots don't plan to swim).
func _river() -> void:
	var w := water(Vector2(18.0, 99.0), Vector3(19.0, WATER, -4.5), Color(0.2, 0.55, 0.5, 0.55), Color(0.05, 0.25, 0.3, 0.92))
	var wm := (w.mesh as PlaneMesh).material as ShaderMaterial
	wm.set_shader_parameter(&"shelf", Vector4(0, 0, 0, 0))
	# The falls: white water pouring over the end of the gorge.
	var foam := StandardMaterial3D.new()
	foam.albedo_color = Color(0.92, 0.97, 1.0, 0.8)
	foam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	foam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for k in 3:
		var mi := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(6.5 - k * 1.2, 14.0)
		qm.material = foam
		mi.mesh = qm
		mi.position = Vector3(river_x(FALLS_Z + 2.5), WATER - 7.0, FALLS_Z + 2.5 + k * 0.3)
		mi.rotation.y = PI
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_foam.append(mi)
	surface = &"rock"
	for z: float in [-30.0, -15.0, 4.0, 24.0, 34.0]:
		prop(&"rock_c", Vector3(river_x(z) + (1.8 if int(z) % 2 == 0 else -1.6), WATER - 0.9, z), z * 7.0, 1.0)
	surface = &"forest"
	# Bots never plan a route through the water.
	for k in 13:
		var z0 := -52.0 + k * 8.0
		var z1 := z0 + 8.5
		var ob := NavigationObstacle3D.new()
		ob.affect_navigation_mesh = true
		ob.carve_navigation_mesh = true
		ob.avoidance_enabled = false
		ob.position = Vector3(0, -4.5, 0)
		ob.height = 4.0
		var half := RIVER_HALF + 1.2
		ob.vertices = PackedVector3Array([Vector3(river_x(z0) - half, 0, z0), Vector3(river_x(z0) + half, 0, z0),
			Vector3(river_x(z1) + half, 0, z1), Vector3(river_x(z1) - half, 0, z1)])
		nav.add_child(ob)


## Pines and oaks everywhere but the paths, the clearing and the places;
## a thick ring of pines on the hills round the edge.
func _woods() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2026
	var keep_clear: Array[Vector3] = [Vector3(CLEARING.x, CLEARING.y, 14.0), Vector3(TOR.x, TOR.y, 8.0),
		Vector3(TOWER.x, TOWER.y, 7.0), Vector3(HIDE.x, HIDE.y, 6.0), Vector3(MEADOW.x, MEADOW.y, 8.0)]
	for pad: Dictionary in pads:
		var pa: Vector3 = pad["at"]
		keep_clear.append(Vector3(pa.x, pa.z, 4.0))
	var spots: Array[Vector2] = []
	for x in range(-50, 56, 6):
		for z in range(-52, 54, 6):
			spots.append(Vector2(x, z) + Vector2(rng.randf_range(-2.6, 2.6), rng.randf_range(-2.6, 2.6)))
	for p in spots:
		var edge := maxf(absf(p.x - 2.0), absf(p.y))
		var inside := edge < 41.0
		if river_off(p) < RIVER_HALF + 5.5 or _on_path(p) < 3.0:
			continue
		var blocked := false
		for c in keep_clear:
			if p.distance_to(Vector2(c.x, c.y)) < c.z:
				blocked = true
		for s in spawn_points_hint():
			if p.distance_to(s) < 3.5:
				blocked = true
		if blocked or (inside and rng.randf() < 0.35):
			continue
		var g := ground_at(p)
		if inside and rng.randf() < 0.35:
			prop(&"oak", Vector3(p.x, g - 0.1, p.y), rng.randf() * 360.0, rng.randf_range(0.85, 1.15))
		else:
			prop(&"pine_a" if rng.randf() < 0.6 else &"pine_b", Vector3(p.x, g - 0.1, p.y), rng.randf() * 360.0,
				rng.randf_range(0.9, 1.35) * (1.15 if not inside else 1.0))
		if inside and rng.randf() < 0.5:
			var q := p + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.5, 2.5)
			prop(&"fern", at(q, -0.05), rng.randf() * 360.0, rng.randf_range(1.0, 1.6))
	for k in 40:
		var p := Vector2(rng.randf_range(-40, 42), rng.randf_range(-40, 40))
		if river_off(p) < RIVER_HALF + 4.0 or _on_path(p) < 1.5:
			continue
		prop(&"grass" if k % 3 else &"fern", at(p), rng.randf() * 360.0, rng.randf_range(1.0, 1.5))
	for k in 14:
		var p := Vector2(rng.randf_range(-38, 40), rng.randf_range(-38, 38))
		if river_off(p) < RIVER_HALF + 5.0 or _on_path(p) < 2.0 or p.distance_to(CLEARING) < 10.0:
			continue
		prop(&"mushrooms", at(p), rng.randf() * 360.0, rng.randf_range(0.9, 1.4))
		prop(&"bush", at(p + Vector2(1.4, 0.8), -0.05), rng.randf() * 360.0, rng.randf_range(1.0, 1.5))


## Where the fighters start (trees keep away from them).
func spawn_points_hint() -> Array[Vector2]:
	return [CLEARING + Vector2(-7, -5), CLEARING + Vector2(6, 7), CLEARING + Vector2(-8, 8), Vector2(-30, 8), Vector2(-14, 32),
		Vector2(-36, -8), Vector2(-10, -30), Vector2(4, -26), Vector2(34, 2), Vector2(30, 32), Vector2(40, -30), Vector2(6, 30),
		Vector2(-18, -14), Vector2(-32, 18), Vector2(8, -18), Vector2(32, 10), Vector2(38, -6), Vector2(12, 26), Vector2(4, 34)]


## Boulders, fallen logs and stumps: cover in the woods.
func _cover() -> void:
	var rocks: Array[StringName] = [&"rock_a", &"rock_b", &"rock_c", &"rock_d"]
	for r: Vector4 in [Vector4(-20, 4, 1.8, 0), Vector4(-4, -16, 1.6, 1), Vector4(8, 8, 1.4, 2), Vector4(-34, 30, 2.2, 3),
			Vector4(30, -2, 1.7, 0), Vector4(38, 20, 2.0, 1), Vector4(-8, 24, 1.5, 3), Vector4(10, -30, 1.9, 2),
			Vector4(-30, -36, 2.4, 0), Vector4(24, 38, 2.1, 1)]:
		prop(rocks[int(r.w)], at(Vector2(r.x, r.y), -0.4), r.x * 17.0, r.z)
	for l: Vector3 in [Vector3(-18, 18, 30.0), Vector3(2, -22, 100.0), Vector3(36, 12, 70.0), Vector3(-30, -6, 150.0)]:
		prop(&"log", at(Vector2(l.x, l.y), -0.1), l.z, 1.2)
	for s: Vector2 in [Vector2(-14, -2), Vector2(-24, 34), Vector2(28, -26), Vector2(12, 34), Vector2(-38, 14), Vector2(6, -10)]:
		prop(&"stump", at(s, -0.05), s.x * 11.0, 1.0)


## Deer on the far meadow and the north glade, a fox in the south, rabbits
## round the clearing's edge, birds pecking in the clearing.
func _animals() -> void:
	animals = Animals.new()
	animals.name = "Animals"
	animals.ground = func(p: Vector2) -> float: return ground_at(p)
	animals.walkable = walkable
	add_child(animals)
	animals.add(&"deer", Rect2(MEADOW - Vector2(8, 6), Vector2(14, 12)))
	animals.add(&"doe", Rect2(MEADOW - Vector2(8, 6), Vector2(14, 12)))
	animals.add(&"doe", Rect2(Vector2(-16, -36), Vector2(18, 10)))
	animals.add(&"deer", Rect2(Vector2(-40, 0), Vector2(10, 22)))
	animals.add(&"fox", Rect2(Vector2(-10, 24), Vector2(24, 14)))
	for home: Rect2 in [Rect2(Vector2(-22, -10), Vector2(8, 8)), Rect2(Vector2(4, -14), Vector2(8, 8)),
			Rect2(Vector2(-20, 14), Vector2(8, 8)), Rect2(Vector2(28, 20), Vector2(10, 10)), Rect2(Vector2(-36, 26), Vector2(8, 8)),
			Rect2(Vector2(30, -8), Vector2(8, 8))]:
		animals.add(&"rabbit", home)
	for k in 7:
		animals.add(&"bird", Rect2(CLEARING - Vector2(8, 8), Vector2(16, 16)))
	animals.finish()


# ------------------------------------------------------------------ hazards

## The current carries swimmers south (and wading feet a little).
func floor_push(pos: Vector3) -> Vector3:
	if pos.y < WATER and river_off(Vector2(pos.x, pos.z)) < RIVER_HALF + 2.5:
		return Vector3(0.0, 0.0, CURRENT if pos.y < WATER - 0.6 else CURRENT * 0.4)
	return Vector3.ZERO


static func wading_factor(depth: float) -> float:
	if depth <= 0.12:
		return 1.0
	return 1.0 - clampf(depth, 0.0, 0.9) * 0.55


func speed_factor_at(pos: Vector3) -> float:
	return wading_factor(water_level - pos.y)


## The nearest muddy bank to climb out at.
func swim_exit(pos: Vector3) -> Vector3:
	var best := Vector3.INF
	for z in EXITS:
		for side: float in [-1.0, 1.0]:
			var p := Vector2(river_x(z) + side * (RIVER_HALF + 4.0), z)
			var q := Vector3(p.x, ground_at(p), p.y)
			# Upstream exits are hard to reach against the current.
			var cost := pos.distance_to(q) + (12.0 if z < pos.z - 2.0 else 0.0)
			if best == Vector3.INF or cost < pos.distance_to(best) + (12.0 if best.z < pos.z - 2.0 else 0.0):
				best = q
	return best


func tick(m: Match, delta: float) -> void:
	_clock_t += delta
	super.tick(m, delta)
	var threats: Array[Vector3] = []
	for f in m.fighters:
		if f.alive:
			threats.append(f.global_position)
		# Over the falls.
		if f.alive and m.authority and m.config.hazards and f.global_position.z > FALLS_Z \
				and f.global_position.y < WATER + 0.8 and river_off(Vector2(f.global_position.x, f.global_position.z)) < RIVER_HALF + 3.0:
			_credit_water_kill(m, f)
			f.drain(999.0, "went over the falls")
			count("falls")
			Audio.play(&"splash", f.global_position, 2.0, 0.8)
	animals.tick(threats, delta)
	for k in _foam.size():
		_foam[k].position.y = WATER - 7.0 + sin(_clock_t * 6.0 + k * 2.0) * 0.15


func bot_goal(f: Fighter, m: Match) -> Dictionary:
	# The tower top is the high ground (and where the mystery crate lands).
	if f.global_position.y > _tower_top() - 1.0 or m.clock < 20.0:
		return {}
	return {"at": Vector3(TOWER.x, _tower_top(), TOWER.y), "score": 0.35}
