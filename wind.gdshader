shader_type spatial;
// Vertex-coloured low-poly material that sways in the wind. Tops move most, the base stays put.
uniform float sway = 0.0;      // metres of movement at height `reach`
uniform float reach = 8.0;
uniform float roughness_v = 0.9;
uniform float tint = 1.0;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float k = pow(clamp(VERTEX.y / reach, 0.0, 1.5), 2.0) * sway;
	float t = TIME * 1.4 + wp.x * 0.07 + wp.z * 0.05;
	float gust = 0.6 + 0.4 * sin(TIME * 0.35 + wp.x * 0.01);
	VERTEX.x += (sin(t) + 0.35 * sin(t * 2.7)) * k * gust;
	VERTEX.z += cos(t * 0.8) * k * 0.5 * gust;
}
void fragment() {
	ALBEDO = COLOR.rgb * tint;
	ROUGHNESS = roughness_v;
}
