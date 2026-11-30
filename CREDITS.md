# Credits

## Made for this game
- **Fighter rig and all 36 animations**: authored for Block Duelist 3D in
  Blender with `tools/blender/` scripts.
- **Fighters, weapons, arena**: built from boxes in code (`src/`).
- **Weapon models and organic props** (palms, rocks, bushes, driftwood, grass,
  starfish): modelled in code in Blender by `tools/blender/build_weapons.py`
  and `tools/blender/build_props.py`.
- **Sound effects**: synthesised at startup by `src/autoload/audio.gd`.
- **Icon and splash**: rendered from a block fighter by `tools/capture/icon_render.tscn`.

## Engine and tools
- **Godot Engine** 4.7.2, MIT licence. https://godotengine.org
- **Jolt Physics** (built into Godot), MIT licence.
- **GUT** (Godot Unit Test) 9.7.1 by Butch Wesley, MIT licence,
  `addons/gut/` (tests only, not shipped in the APK).
- **Blender** 5.3 (GPL) is used as a tool to build the animations; no Blender
  code ships with the game.

## Third-party assets
Add every downloaded or generated asset here with its source and licence.
- **Barlow Condensed** (Medium, Bold Italic, Extra Bold Italic) by Jeremy
  Tribby, SIL Open Font License 1.1, from the `@fontsource/barlow-condensed`
  npm package; `assets/ui/fonts/` (licence in `assets/ui/fonts/OFL.txt`).
- **Surface textures** from [Poly Haven](https://polyhaven.com), CC0 (public
  domain), downscaled to 512 px in `assets/textures/` and used as grain under
  the toon colours: sand = Coast Sand 01 (Rob Tuytel), rock = Rock Face (Greg
  Zaal, Dario Barresi), wood = Old Planks 02, metal = Metal Plate, rust = Green
  Metal Rust, concrete = Concrete Floor 02 (all Rob Tuytel), forest = Forest
  Ground 04 (Rob Tuytel, Rico Cilliers).
- **Sound effects and ambience** (`assets/audio/`): generated for this game
  with [Mirelo](https://mirelo.ai) text-to-SFX on the owner's account (41
  prompts, 58 takes), trimmed, normalised and converted to OGG.
- **Loading screen pictures** (`assets/ui/loading/`): generated for this game
  with [ForgeGUI](https://forgegui.com) on the owner's account (Beach Island,
  Harbor Factory, Timber Hollow).
- **Toon characters, clothes, forest props and animals**: modelled in code
  for this game in Blender (`tools/blender/build_characters.py`,
  `tools/blender/build_props.py`).
