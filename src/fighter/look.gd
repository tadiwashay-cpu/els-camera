class_name Look
extends RefCounted
## Fighter customisation (Locker screen): skin tone, a top, bottoms and
## shoes with their colours, hair, a hat and a face. Colours are free; some
## clothes, hair, hats and faces cost coins. A look is a small Dictionary of
## palette indices and part ids (the save's "look"; online it rides the
## roster) that becomes a SkinData; BlockBody puts the character together
## from the Blender parts (CharacterParts).

const SKIN_TONES: Array[Color] = [Color(1.0, 0.86, 0.72), Color(0.96, 0.78, 0.6), Color(0.88, 0.66, 0.46),
	Color(0.74, 0.52, 0.34), Color(0.56, 0.38, 0.24), Color(0.4, 0.27, 0.17), Color(0.3, 0.2, 0.13),
	Color(0.62, 0.85, 0.55)]
const CLOTH: Array[Color] = [Color(0.95, 0.45, 0.12), Color(0.9, 0.18, 0.16), Color(1.0, 0.8, 0.15),
	Color(0.3, 0.75, 0.3), Color(0.15, 0.6, 0.55), Color(0.25, 0.55, 0.95), Color(0.2, 0.25, 0.6),
	Color(0.55, 0.3, 0.85), Color(0.95, 0.45, 0.7), Color(0.2, 0.22, 0.3), Color(0.92, 0.92, 0.9),
	Color(0.12, 0.12, 0.14), Color(0.5, 0.36, 0.24), Color(0.55, 0.57, 0.6), Color(0.93, 0.89, 0.8),
	Color(0.76, 0.77, 0.79), Color(0.42, 0.5, 0.3), Color(0.3, 0.42, 0.62)]
const HAIR_COLORS: Array[Color] = [Color(0.12, 0.09, 0.07), Color(0.32, 0.2, 0.12), Color(0.6, 0.38, 0.18),
	Color(0.9, 0.75, 0.42), Color(0.75, 0.25, 0.1), Color(0.85, 0.85, 0.88), Color(0.2, 0.5, 0.95),
	Color(0.95, 0.35, 0.65), Color(0.3, 0.8, 0.4), Color(0.55, 0.3, 0.85)]

## part id -> [menu name, price]
const HAIR := {&"spiky": ["Spiky", 0], &"short": ["Short", 0], &"buzz": ["Buzz", 0], &"bald": ["Bald", 0],
	&"curly": ["Curly", 150], &"bun": ["Bun", 150], &"long": ["Long", 200], &"mohawk": ["Mohawk", 250]}
const HATS := {&"none": ["No hat", 0], &"bandana": ["Bandana", 150], &"cap": ["Cap", 200], &"beanie": ["Beanie", 200],
	&"headphones": ["Headphones", 300], &"helmet": ["Helmet", 400], &"crown": ["Crown", 800]}
const FACES := {&"fierce": ["Fierce", 0], &"happy": ["Happy", 0], &"calm": ["Calm", 0], &"grin": ["Grin", 150],
	&"surprised": ["Surprised", 150], &"shades": ["Shades", 300]}
const TOPS := {&"hoodie": ["Hoodie", 0], &"tee": ["T-shirt", 0], &"tank": ["Tank top", 0], &"jersey": ["Jersey", 200],
	&"jacket": ["Track jacket", 300]}
const BOTTOMS := {&"cargo": ["Cargo pants", 0], &"joggers": ["Joggers", 0], &"shorts": ["Shorts", 0],
	&"jeans": ["Jeans", 150]}
const KICKS := {&"sneakers": ["Chunky sneakers", 0], &"hightops": ["High-tops", 150], &"boots": ["Boots", 200]}
const KINDS := {&"top": TOPS, &"bottom": BOTTOMS, &"kicks": KICKS, &"hair": HAIR, &"hat": HATS, &"face": FACES}
## Ids from before 0.9 and what they became.
const RENAMED := {"band": "short", "bob": "long", "ponytail": "bun"}
## Colour keys -> palette.
const COLOR_KEYS := {"skin": SKIN_TONES, "shirt": CLOTH, "accent": CLOTH, "pants": CLOTH, "shoes": CLOTH,
	"hair_color": HAIR_COLORS, "hat_color": CLOTH}

## The starting look: cream hoodie, light cargo pants, chunky black sneakers.
const DEFAULT := {"skin": 4, "shirt": 14, "accent": 11, "pants": 15, "shoes": 11, "hair": "spiky", "hair_color": 0,
	"hat": "none", "hat_color": 0, "face": "calm", "top": "hoodie", "bottom": "cargo", "kicks": "sneakers"}


## Your look, from the save.
static func mine() -> Dictionary:
	return clean(Save.data.get("look", {}))


## A look from anywhere (save, network) made safe.
static func clean(raw: Variant) -> Dictionary:
	var d: Dictionary = raw if raw is Dictionary else {}
	var out := DEFAULT.duplicate()
	for key: String in COLOR_KEYS:
		var v: Variant = d.get(key, out[key])
		out[key] = posmod(int(v) if (v is int or v is float) else int(out[key]), (COLOR_KEYS[key] as Array).size())
	for kind: StringName in KINDS:
		var raw_id := str(d.get(String(kind), out[String(kind)]))
		var v := StringName(RENAMED.get(raw_id, raw_id) if kind == &"hair" else raw_id)
		out[String(kind)] = String(v) if (KINDS[kind] as Dictionary).has(v) else str(DEFAULT[String(kind)])
	return out


static func price(kind: StringName, id: StringName) -> int:
	var table: Dictionary = KINDS.get(kind, {})
	return int(table[id][1]) if table.has(id) else 0


static func owns(kind: StringName, id: StringName) -> bool:
	if price(kind, id) == 0:
		return true
	var owned: Array = Save.data.get("looks_owned", [])
	if owned.has("%s:%s" % [kind, id]):
		return true
	# Bought before 0.9 under its old name.
	for old: String in RENAMED:
		if kind == &"hair" and RENAMED[old] == String(id) and owned.has("hair:" + old):
			return true
	return false


static func buy(kind: StringName, id: StringName) -> bool:
	if owns(kind, id):
		return true
	var cost := price(kind, id)
	if int(Save.data["coins"]) < cost:
		return false
	Save.data["coins"] = int(Save.data["coins"]) - cost
	(Save.data["looks_owned"] as Array).append("%s:%s" % [kind, id])
	Save.save_data()
	return true


## Keeps `look` as your look (only parts you own).
static func save_mine(look: Dictionary) -> void:
	var c := clean(look)
	for kind: StringName in KINDS:
		if not owns(kind, StringName(c[String(kind)])):
			c[String(kind)] = DEFAULT[String(kind)]
	Save.data["look"] = c
	Save.save_data()


## A bot's look: random but tidy (seeded, so every machine agrees).
static func random(rng: RandomNumberGenerator) -> Dictionary:
	var pick := func(table: Dictionary) -> String:
		var keys := table.keys()
		return String(keys[rng.randi() % keys.size()])
	var hat: String = pick.call(HATS) if rng.randf() < 0.45 else "none"
	return clean({"skin": rng.randi() % 7, "shirt": rng.randi() % CLOTH.size(), "accent": rng.randi() % CLOTH.size(),
		"pants": [9, 11, 12, 13, 15, 17, 18, 6][rng.randi() % 8], "shoes": [9, 11, 12, 10, 14][rng.randi() % 5],
		"hair": pick.call(HAIR), "hair_color": rng.randi() % HAIR_COLORS.size(), "hat": hat,
		"hat_color": rng.randi() % CLOTH.size(), "face": pick.call(FACES), "top": pick.call(TOPS),
		"bottom": pick.call(BOTTOMS), "kicks": pick.call(KICKS)})


## The SkinData for a look.
static func skin_data(look: Dictionary, id: StringName = &"custom") -> SkinData:
	var c := clean(look)
	var s := SkinData.new()
	s.id = id
	s.display_name = "Custom"
	s.skin = SKIN_TONES[int(c["skin"])]
	s.shirt = CLOTH[int(c["shirt"])]
	s.sleeve = s.shirt.darkened(0.12)
	s.pants = CLOTH[int(c["pants"])]
	s.belt = s.pants.darkened(0.45)
	s.shoes = CLOTH[int(c["shoes"])]
	s.trail = s.shirt.lightened(0.3)
	s.hair = StringName(c["hair"])
	s.hair_color = HAIR_COLORS[int(c["hair_color"])]
	s.hat = StringName(c["hat"])
	s.hat_color = CLOTH[int(c["hat_color"])]
	s.face = StringName(c["face"])
	s.top = StringName(c["top"])
	s.bottom = StringName(c["bottom"])
	s.kicks = StringName(c["kicks"])
	s.accent = CLOTH[int(c["accent"])]
	s.head_scale = 1.0
	return s
