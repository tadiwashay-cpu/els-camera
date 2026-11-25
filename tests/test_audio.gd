extends GutTest
## The generated sound set (Mirelo, assets/audio): every effect the game
## plays has at least one file, plus the ambience beds.

const SOUNDS := ["swing", "swing_heavy", "throw", "hit", "hit_heavy", "clang", "catch", "land", "death", "pickup",
	"kill", "ui_click", "ui_confirm", "ui_back", "buy", "beep", "go", "tick", "buzzer", "respawn", "crash_wood",
	"crash_stone", "boom", "squeak", "splash", "chomp", "cannon", "alarm", "clunk", "shot", "zap", "boing",
	"tingle", "strum", "slam", "birds", "deer", "rustle"]


func test_every_effect_has_a_generated_file() -> void:
	for s: String in SOUNDS:
		assert_true(ResourceLoader.exists("res://assets/audio/sfx/%s_1.ogg" % s), "%s has a file" % s)
		assert_true(Audio.has_sound(StringName(s)), "%s is loaded" % s)


func test_ambience_beds_exist() -> void:
	for a: String in ["beach", "harbor", "forest"]:
		assert_true(ResourceLoader.exists("res://assets/audio/ambience/%s.ogg" % a), "%s ambience" % a)
	for id: StringName in Registry.arenas:
		var amb := Registry.arena(id).ambience
		if amb != "":
			assert_true(ResourceLoader.exists("res://assets/audio/ambience/%s.ogg" % amb), "%s's ambience exists" % id)
