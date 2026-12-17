shader_type sky;
// A saturated blue sky with hard edged, wind swept clouds.

uniform vec3 top : source_color = vec3(0.12, 0.43, 0.82);
uniform vec3 low : source_color = vec3(0.56, 0.77, 0.95);
uniform vec3 cloud : source_color = vec3(1.0, 0.95, 0.92);
uniform vec3 cloud_shade : source_color = vec3(0.7, 0.7, 0.9);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float billow(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.1 + 3.0) * 0.28 + noise(p * 4.3 + 9.0) * 0.17;
}

void sky() {
	float height = clamp(EYEDIR.y, 0.0, 1.0);
	vec3 color = mix(low, top, smoothstep(0.0, 0.55, height));
	float around = atan(EYEDIR.x, EYEDIR.z);
	// Heaps near the horizon, streaks higher up. The angle is wrapped so there's no seam.
	vec2 ring = vec2(sin(around), cos(around)) * 2.6;
	float heap = billow(ring + vec2(height * 5.0, height * 7.0)) - height * 0.9;
	color = mix(color, cloud_shade, smoothstep(0.44, 0.45, heap));
	color = mix(color, cloud, smoothstep(0.50, 0.51, heap));
	vec2 high = EYEDIR.xz / (height + 0.25);
	float streak = billow(vec2(high.x * 1.2 + high.y * 0.8, high.y * 7.0 - high.x * 4.0));
	color = mix(color, cloud, smoothstep(0.68, 0.69, streak) * smoothstep(0.15, 0.3, height) * 0.85);
	COLOR = color;
}
