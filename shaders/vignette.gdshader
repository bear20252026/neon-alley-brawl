shader_type canvas_item;
// Screen overlay: soft neon vignette + optional faint scanlines (FX quality).
uniform float strength : hint_range(0.0, 1.0) = 0.55;
uniform float scanlines : hint_range(0.0, 1.0) = 1.0;
uniform vec4 tint : source_color = vec4(0.06, 0.0, 0.14, 1.0);
uniform float hurt : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	float d = distance(uv, vec2(0.5));
	float v = smoothstep(0.42, 0.85, d) * strength;
	float lines = scanlines * 0.06 * (0.5 + 0.5 * sin(FRAGCOORD.y * 3.14159));
	vec3 col = mix(tint.rgb, vec3(0.9, 0.05, 0.2), hurt);
	COLOR = vec4(col, clamp(v + lines + hurt * smoothstep(0.25, 0.8, d) * 0.6, 0.0, 1.0));
}
