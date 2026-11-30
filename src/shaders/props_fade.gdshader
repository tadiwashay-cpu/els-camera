shader_type spatial;
// Blender trees (see props.gdshaderinc): dissolve near the camera so a
// third-person camera that ends up in a canopy can still see the fight.
render_mode cull_disabled;

#define NEAR_FADE
#include "res://src/shaders/props.gdshaderinc"
