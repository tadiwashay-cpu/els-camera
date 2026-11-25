class_name HandPose
extends SkeletonModifier3D
## Curls the fingers (0.9): round a weapon's grip, into a fist, or loosely
## open. The moves leave the finger bones alone (tools/blender/rigkit.py);
## this runs after the animation every frame. A finger bone turns about its
## own X axis, which is the grip's axis (the weapon socket points along it),
## towards the palm: + for the right hand, - for the left.

enum Shape { OPEN, GRIP, FIST }

const FINGERS: Array[String] = ["Index", "Middle", "Ring", "Little"]
## Shape -> proximal, intermediate, thumb base swing, thumb base curl, thumb tip curl (degrees).
const ANGLES := {
	Shape.OPEN: [14.0, 16.0, 0.0, 6.0, 8.0],
	Shape.GRIP: [78.0, 92.0, 28.0, 30.0, 40.0],
	Shape.FIST: [96.0, 104.0, 34.0, 44.0, 52.0],
}
## Fingers further from the index close a little more.
const SPREAD: Array[float] = [-6.0, 0.0, 4.0, 9.0]
## How fast a hand changes shape (degrees per second).
const SPEED := 720.0

var shape_r: Shape = Shape.FIST
var shape_l: Shape = Shape.FIST
var _now := {"Right": [0.0, 0.0, 0.0, 0.0, 0.0], "Left": [0.0, 0.0, 0.0, 0.0, 0.0]}
var _bones := {}        # side -> {"prox": [], "inter": [], "meta": int, "thumb": int}
var _rest := {}         # bone index -> rest rotation


## Sets both hands; `snap` jumps straight there (no blend).
func set_shapes(right: Shape, left: Shape, snap: bool = false) -> void:
	shape_r = right
	shape_l = left
	if snap:
		_now["Right"] = (ANGLES[right] as Array).duplicate()
		_now["Left"] = (ANGLES[left] as Array).duplicate()
	_poke()


## Modifiers only run when the skeleton updates; a still body (a paused
## preview) needs a nudge to show a new hand shape.
func _poke() -> void:
	var skel := get_skeleton()
	if skel and _bones.has("Right"):
		var meta: int = (_bones["Right"] as Dictionary)["meta"]
		if meta >= 0:
			skel.set_bone_pose_rotation(meta, skel.get_bone_pose_rotation(meta))
	elif skel and skel.get_bone_count() > 0:
		skel.set_bone_pose_rotation(0, skel.get_bone_pose_rotation(0))


func _process(_delta: float) -> void:
	if _now["Right"] != ANGLES[shape_r] or _now["Left"] != ANGLES[shape_l]:
		_poke()


func _find(skel: Skeleton3D) -> void:
	for side: String in ["Right", "Left"]:
		var b := {"prox": [], "inter": [], "meta": skel.find_bone(side + "ThumbMetacarpal"),
			"thumb": skel.find_bone(side + "ThumbProximal")}
		for f in FINGERS:
			(b["prox"] as Array).append(skel.find_bone(side + f + "Proximal"))
			(b["inter"] as Array).append(skel.find_bone(side + f + "Intermediate"))
		_bones[side] = b
		for i: int in (b["prox"] as Array) + (b["inter"] as Array) + [b["meta"], b["thumb"]]:
			if i >= 0:
				_rest[i] = skel.get_bone_rest(i).basis.get_rotation_quaternion()


func _process_modification_with_delta(delta: float) -> void:
	var skel := get_skeleton()
	if skel == null:
		return
	if _bones.is_empty():
		_find(skel)
	for side: String in ["Right", "Left"]:
		var want: Array = ANGLES[shape_r if side == "Right" else shape_l]
		var now: Array = _now[side]
		for k in now.size():
			now[k] = move_toward(now[k], want[k], SPEED * delta)
		var sgn := 1.0 if side == "Right" else -1.0
		var b: Dictionary = _bones[side]
		for f in FINGERS.size():
			var extra := SPREAD[f] * (float(now[0]) / 90.0)
			_curl(skel, (b["prox"] as Array)[f], (float(now[0]) + extra) * sgn, 0.0)
			_curl(skel, (b["inter"] as Array)[f], (float(now[1]) + extra) * sgn, 0.0)
		_curl(skel, b["meta"], float(now[3]) * sgn, float(now[2]) * sgn)
		_curl(skel, b["thumb"], float(now[4]) * sgn, 0.0)


## Turns a bone from its rest: `curl` about X (towards the palm), then
## `swing` about Z (the thumb across the palm).
func _curl(skel: Skeleton3D, bone: int, curl: float, swing: float) -> void:
	if bone < 0:
		return
	var q: Quaternion = _rest[bone] * Quaternion(Vector3.FORWARD, deg_to_rad(swing)) * Quaternion(Vector3.RIGHT, deg_to_rad(curl))
	skel.set_bone_pose_rotation(bone, q)
