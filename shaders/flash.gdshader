shader_type canvas_item;
// Hit flash + tint for pixel sprites. flash = 0..1 blends toward flash_color.
uniform float flash : hint_range(0.0, 1.0) = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float silhouette : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);
	vec3 base = tex.rgb * COLOR.rgb;
	base = mix(base, flash_color.rgb, flash);
	base = mix(base, vec3(0.08, 0.02, 0.16), silhouette);
	COLOR = vec4(base, tex.a * COLOR.a);
}
