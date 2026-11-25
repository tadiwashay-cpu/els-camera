class_name CharacterParts
extends RefCounted
## The toon fighters (0.9). Body parts and clothes are modelled in Blender
## by tools/blender/build_characters.py (assets/fighters/characters.glb),
## each one skinned to the fighter rig, fingers included. build() puts a
## look's parts together into one mesh (one draw call, plus its outline)
## and paints every colour slot.
##
## Vertex colours from Blender: RGB is a shade, alpha picks the slot
## (SLOTS[int(a * 10)]) and, in its second half, marks a small detail
## (eyes, laces, pockets) the outline leaves out.

const SCENE := preload("res://assets/fighters/characters.glb")
const SLOTS: Array[StringName] = [&"fixed", &"skin", &"top", &"accent", &"bottom", &"trim", &"shoes", &"sole",
	&"hair", &"hat"]
## Tops that leave the arms bare, bottoms that show the legs.
const BARE_ARMS: Array[StringName] = [&"tee", &"tank", &"jersey"]
const BARE_LEGS: Array[StringName] = [&"shorts"]
## Roughness per slot (the vertex alpha after painting): shiny eyes, hair
## and shoes, matte cloth.
const ROUGH: Array[float] = [0.45, 0.88, 0.96, 0.92, 0.96, 0.92, 0.6, 0.92, 1.0, 0.8]
## Hats that cover the hair: under them it is cut short.
const COVERING: Array[StringName] = [&"cap", &"beanie", &"helmet", &"bandana"]

## part name -> {"arrays": Array, "names": PackedStringArray, "poses": Array[Transform3D]}
static var _parts: Dictionary = {}


static func _load() -> void:
	if not _parts.is_empty():
		return
	var root := SCENE.instantiate()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var names := PackedStringArray()
		var poses: Array[Transform3D] = []
		for i in mi.skin.get_bind_count():
			names.append(String(mi.skin.get_bind_name(i)))
			poses.append(mi.skin.get_bind_pose(i))
		_parts[StringName(mi.name)] = {"arrays": mi.mesh.surface_get_arrays(0), "names": names, "poses": poses}
	root.free()


static func has_part(part: StringName) -> bool:
	_load()
	return _parts.has(part)


static func part_names() -> Array:
	_load()
	return _parts.keys()


## The parts a look is made of.
static func parts_for(s: SkinData) -> Array[StringName]:
	var out: Array[StringName] = [&"head", &"neck", &"hands"]
	if BARE_ARMS.has(s.top):
		out.append(&"arms_skin")
	if BARE_LEGS.has(s.bottom):
		out.append(&"legs_skin")
	out.append(StringName("face_" + s.face))
	out.append(StringName("top_" + s.top))
	out.append(StringName("bottom_" + s.bottom))
	out.append(StringName("shoes_" + s.kicks))
	var hatted := s.hat != &"none" and s.hat != &""
	if s.hair != &"bald" and s.hair != &"":
		out.append(&"hair_buzz" if hatted and COVERING.has(s.hat) else StringName("hair_" + s.hair))
	if hatted:
		out.append(StringName("hat_" + s.hat))
	return out


## The colour each slot is painted with.
static func slot_colors(s: SkinData) -> Array[Color]:
	var sole := Color(0.95, 0.94, 0.9) if s.shoes.get_luminance() < 0.75 else Color(0.16, 0.15, 0.17)
	return [Color.WHITE, s.skin, s.shirt, s.accent, s.pants, s.belt, s.shoes, sole, s.hair_color, s.hat_color]


## One skinned mesh for a look: [ArrayMesh, Skin]. The mesh has the body
## (surface 0, `material`) and, with `outline`, its outline hull (surface 1).
static func build(s: SkinData, material: Material, outline: Material = null) -> Array:
	_load()
	var colors := slot_colors(s)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var cols := PackedColorArray()
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var indices := PackedInt32Array()
	var hull := PackedInt32Array()          # triangles the outline draws
	var skin := Skin.new()
	var bind_of: Dictionary = {}            # bone name -> bind index
	for part in parts_for(s):
		if not _parts.has(part):
			push_warning("CharacterParts: no part %s" % part)
			continue
		var p: Dictionary = _parts[part]
		var arr: Array = p["arrays"]
		var names: PackedStringArray = p["names"]
		var poses: Array = p["poses"]
		var remap := PackedInt32Array()
		remap.resize(names.size())
		for i in names.size():
			if not bind_of.has(names[i]):
				bind_of[names[i]] = skin.get_bind_count()
				skin.add_named_bind(names[i], poses[i])
			remap[i] = bind_of[names[i]]
		var base := verts.size()
		var pv: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var pc: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var pb: PackedInt32Array = arr[Mesh.ARRAY_BONES]
		var pi: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var per := pb.size() / maxi(pv.size(), 1)
		verts.append_array(pv)
		normals.append_array(arr[Mesh.ARRAY_NORMAL])
		var detail := PackedByteArray()
		detail.resize(pv.size())
		for i in pv.size():
			var c := pc[i]
			var q := clampi(int(c.a * 20.0), 0, 19)
			var slot := q >> 1
			detail[i] = q & 1
			var paint := colors[slot] if slot > 0 else Color.WHITE
			cols.append(Color(paint.r * c.r, paint.g * c.g, paint.b * c.b, ROUGH[slot]))
			for k in 4:
				var j := i * per + k
				bones.append(remap[pb[j]] if k < per else 0)
		var pw: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
		for i in pv.size():
			for k in 4:
				weights.append(pw[i * per + k] if k < per else 0.0)
		for t in range(0, pi.size(), 3):
			var a := pi[t]
			var b := pi[t + 1]
			var c := pi[t + 2]
			indices.append_array([base + a, base + b, base + c])
			if detail[a] == 0 and detail[b] == 0 and detail[c] == 0:
				hull.append_array([base + a, base + b, base + c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_BONES] = bones
	arrays[Mesh.ARRAY_WEIGHTS] = weights
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	if outline:
		arrays[Mesh.ARRAY_COLOR] = null
		arrays[Mesh.ARRAY_INDEX] = hull
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(1, outline)
	return [mesh, skin]


## Triangles in a look's mesh (without the outline).
static func triangle_count(s: SkinData) -> int:
	_load()
	var n := 0
	for part in parts_for(s):
		if _parts.has(part):
			n += ((_parts[part]["arrays"] as Array)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n
