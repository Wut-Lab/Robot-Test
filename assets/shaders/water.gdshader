shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;
// Lake and stream surface. COLOR.a holds water depth (0 at the shore, 1 deep) baked into the mesh,
// UV.x is distance along the stream and UV.y is 1 on the stream, 0 on the lake, so streams flow.
uniform vec3 shallow : source_color = vec3(0.32, 0.72, 0.68);
uniform vec3 deep : source_color = vec3(0.07, 0.26, 0.42);
uniform vec3 foam : source_color = vec3(0.92, 0.97, 1.0);
uniform float flow_speed = 1.6;

float wave(vec2 p, float t) {
	return sin(p.x * 0.9 + t) * 0.5 + sin(p.y * 1.3 - t * 1.2) * 0.35 + sin((p.x + p.y) * 2.1 + t * 1.7) * 0.15;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += wave(wp.xz, TIME * 0.8) * 0.035 * COLOR.a;  // gentle swell out in the lake, still at the shore
}

void fragment() {
	vec3 wp = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 p = wp.xz;
	float t = TIME;
	// on the stream, ripples slide downstream along UV.x
	vec2 q = mix(p, vec2(UV.x * 2.0 + t * flow_speed, p.x + p.y), UV.y);
	float e = 0.15;
	float h0 = wave(q * 1.7, t * 1.3) + 0.5 * wave(q * 3.9 + 7.0, t * 2.1);
	float hx = wave((q + vec2(e, 0.0)) * 1.7, t * 1.3) + 0.5 * wave((q + vec2(e, 0.0)) * 3.9 + 7.0, t * 2.1);
	float hz = wave((q + vec2(0.0, e)) * 1.7, t * 1.3) + 0.5 * wave((q + vec2(0.0, e)) * 3.9 + 7.0, t * 2.1);
	vec3 n = normalize(vec3((h0 - hx) * 0.12, 1.0, (h0 - hz) * 0.12));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	float d = COLOR.a;
	vec3 col = mix(shallow, deep, smoothstep(0.0, 0.8, d));
	// a thin bright line where the water meets the sand, breaking up with the ripples
	float f = smoothstep(0.12, 0.0, d + h0 * 0.03) + UV.y * smoothstep(0.6, 1.4, h0) * 0.35;
	col = mix(col, foam, clamp(f, 0.0, 1.0) * 0.8);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = col;
	ROUGHNESS = 0.08;
	SPECULAR = 0.6;
	ALPHA = clamp(mix(0.55, 0.92, smoothstep(0.0, 0.6, d)) + fres * 0.3 + f * 0.3, 0.0, 1.0);
}
