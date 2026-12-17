shader_type spatial;
// Ink lines over the whole picture, where depth or the way a surface faces jumps. It draws only
// the lines, on a quad that fills the screen. Needs the Forward+ renderer.
render_mode unshaded, fog_disabled, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_texture : hint_normal_roughness_texture, filter_nearest, repeat_disable;
uniform vec3 ink : source_color = vec3(0.18, 0.12, 0.2);
// Line width in pixels on a 720 pixel high window; it scales with the window.
uniform float width = 2.0;
uniform float outline_at = 0.05;
uniform float crease_at = 0.35;
// Metres over which the lines inside shapes fade away, so far things don't turn black.
uniform float crease_fade = 26.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

vec3 facing(vec2 uv) {
	return normalize(texture(normal_texture, uv).xyz * 2.0 - 1.0);
}

void fragment() {
	// A slight wobble, so lines look drawn.
	vec2 uv = SCREEN_UV + vec2(sin(SCREEN_UV.y * 190.0), cos(SCREEN_UV.x * 230.0)) * 0.0004;
	vec2 px = width * 0.5 * VIEWPORT_SIZE.y / 720.0 / VIEWPORT_SIZE;
	vec2 steps[4] = { vec2(px.x, 0.0), vec2(0.0, px.y), px * 0.7, vec2(px.x, -px.y) * 0.7 };
	float here = texture(depth_texture, uv).r;
	float outline = 0.0;
	float crease = 0.0;
	for (int i = 0; i < 4; i++) {
		float a = texture(depth_texture, uv + steps[i]).r;
		float b = texture(depth_texture, uv - steps[i]).r;
		// Raw depth is a straight line across any flat surface, so this is 0 there.
		outline = max(outline, abs(a + b - 2.0 * here) / max(max(a, b), max(here, 0.00001)));
		if (min(a, b) > 0.0) {
			crease = max(crease, 1.0 - dot(facing(uv + steps[i]), facing(uv - steps[i])));
		}
	}
	vec4 view = INV_PROJECTION_MATRIX * vec4(0.0, 0.0, max(here, 0.00001), 1.0);
	float metres = -view.z / view.w;
	float line = smoothstep(outline_at, outline_at * 3.0, outline);
	line = max(line, smoothstep(crease_at * 0.6, crease_at, crease) * 0.85 * (1.0 - smoothstep(crease_fade * 0.4, crease_fade, metres)));
	ALBEDO = ink;
	ALPHA = line;
}
