shader_type spatial;
// Wooden planks, darker towards the edges of the table.

uniform vec3 light_wood : source_color = vec3(0.42, 0.29, 0.18);
uniform vec3 dark_wood : source_color = vec3(0.27, 0.18, 0.11);
uniform vec2 planks = vec2(6.0, 20.0);

float random(vec2 at) {
	return fract(sin(dot(at, vec2(12.9898, 78.233))) * 43758.5453);
}

float smooth_random(vec2 at) {
	vec2 cell = floor(at);
	vec2 part = smoothstep(0.0, 1.0, fract(at));
	float below = mix(random(cell), random(cell + vec2(1.0, 0.0)), part.x);
	float above = mix(random(cell + vec2(0.0, 1.0)), random(cell + vec2(1.0, 1.0)), part.x);
	return mix(below, above, part.y);
}

void fragment() {
	vec2 at = UV * planks;
	float row = floor(at.y);
	at.x += random(vec2(row, 3.0));
	vec2 plank = vec2(floor(at.x), row);
	vec2 inside = fract(at);

	float grain = smooth_random(vec2(UV.x * 60.0, UV.y * 900.0) + random(plank) * 50.0);
	float tone = random(plank) * 0.5 + grain * 0.4;
	float seam = smoothstep(0.0, 0.04, inside.y) * smoothstep(0.0, 0.006, inside.x);
	float edge = smoothstep(0.35, 0.1, length((UV - 0.5) * vec2(1.0, 0.8)));
	ALBEDO = mix(dark_wood, light_wood, tone) * mix(0.45, 1.0, seam) * mix(0.35, 1.0, edge);
	ROUGHNESS = 0.8;
}
