shader_type spatial;
// Cel shading: flat facets, three bands of light, cool shadows, a rim of light and rough brush
// marks, so plain shapes look hand painted. Colours come from data/art/palette.json (ArtLook).
render_mode ambient_light_disabled, specular_disabled;

uniform vec3 paint : source_color = vec3(0.8);
uniform vec3 shadow_tint : source_color = vec3(0.33, 0.38, 0.66);
uniform vec3 rim_color : source_color = vec3(1.0, 0.7, 0.85);
uniform float rim_strength : hint_range(0.0, 1.0) = 0.35;
uniform float brush : hint_range(0.0, 1.0) = 0.5;
uniform float brush_scale = 3.0;
uniform vec3 glow_color : source_color = vec3(1.0, 0.35, 0.0);
uniform float glow : hint_range(0.0, 1.0) = 0.0;

varying vec3 place;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	place = VERTEX;
}

void fragment() {
	// One normal per triangle: facets, whatever the mesh says.
	vec3 facet = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	NORMAL = facet;
	vec3 at = place * brush_scale;
	float broad = noise(at * vec3(1.0, 0.45, 1.0));
	float streak = noise(at * vec3(5.0, 0.8, 5.0) + 7.0);
	vec3 color = paint * (1.0 + brush * (smoothstep(0.45, 0.55, broad) * 0.22 - 0.11));
	// Short dark strokes, like pen hatching.
	color *= 1.0 - brush * 0.55 * smoothstep(0.80, 0.84, streak);
	color = mix(color, glow_color, glow);
	ALBEDO = color;
	ROUGHNESS = 1.0;
	float edge = 1.0 - clamp(dot(facet, VIEW), 0.0, 1.0);
	float up = clamp((INV_VIEW_MATRIX * vec4(facet, 0.0)).y * 0.5 + 0.6, 0.0, 1.0);
	float rim = smoothstep(0.62, 0.68, edge) * up * rim_strength;
	EMISSION = color * shadow_tint * (1.0 - glow) + rim_color * rim * 0.35 + glow_color * glow;
}

void light() {
	float lit = dot(NORMAL, LIGHT);
	float bands = smoothstep(0.02, 0.05, lit) * 0.5 + smoothstep(0.50, 0.53, lit) * 0.5;
	float shade = smoothstep(0.35, 0.5, ATTENUATION);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * bands * shade;
}
