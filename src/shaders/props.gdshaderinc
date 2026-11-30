// Organic scenery from Blender (assets/props/props.glb: palms, rocks,
// bushes, grass, trees, animals): vertex colours, toon light, both sides of
// thin leaves, and a gentle sway that grows with height (wind). Each prop
// kind is one MultiMesh; MODEL_MATRIX is the instance's, so each sways on
// its own beat. Included by props.gdshader and props_fade.gdshader (trees:
// NEAR_FADE dissolves them round a camera that gets inside the leaves).

uniform float sway = 0.0;            // 0 = still (rocks)
uniform float roughness_value = 0.85;

varying vec3 col;
varying float foliage_back;

#define TOON_FOLIAGE
#include "res://src/shaders/toon.gdshaderinc"

void vertex() {
	vec3 c = COLOR.rgb;
	col = mix(pow((c + vec3(0.055)) / vec3(1.055), vec3(2.4)), c / vec3(12.92), lessThan(c, vec3(0.04045)));
	if (sway > 0.0) {
		vec3 at = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float ph = TIME * 1.3 + at.x * 0.37 + at.z * 0.23;
		float h = max(VERTEX.y, 0.0);
		float k = sway * h * h * 0.01;
		VERTEX.x += sin(ph) * k;
		VERTEX.z += cos(ph * 0.8 + 1.0) * k * 0.6;
	}
}

void fragment() {
#ifdef NEAR_FADE
	// A camera inside the leaves sees through them: dithered, so it stays opaque.
	float d = length(VERTEX);
	if (d < 3.2) {
		float n = fract(sin(dot(floor(FRAGCOORD.xy), vec2(12.9898, 78.233))) * 43758.5453);
		if (n > smoothstep(1.2, 3.2, d)) {
			discard;
		}
	}
#endif
	// Godot already turns the normal round on back faces (cull_disabled);
	// undersides of leaves are a shade darker, as in shade.
	foliage_back = FRONT_FACING ? 0.0 : 1.0;
	ALBEDO = FRONT_FACING ? col : col * 0.8;
	ROUGHNESS = roughness_value;
}
