shader_type spatial;
// Terreno do Karos: ate 8 camadas misturadas em ordem (cada uma por cima da anterior, pela mascara) + sombra (_s0).
uniform sampler2D camadas_a : hint_default_black, filter_linear;
uniform sampler2D camadas_b : hint_default_black, filter_linear;
uniform sampler2D sombra : hint_default_white, filter_linear;
uniform sampler2D t0 : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t1 : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t2 : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t3 : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t4 : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t5 : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t6 : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D t7 : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 rep_a = vec4(24.0);
uniform vec4 rep_b = vec4(24.0);
uniform int n_camadas = 8;

void fragment() {
	vec4 a = texture(camadas_a, UV);
	vec4 b = texture(camadas_b, UV);
	vec3 c = texture(t0, UV * rep_a.x).rgb;
	if (n_camadas > 1) c = mix(c, texture(t1, UV * rep_a.y).rgb, a.g);
	if (n_camadas > 2) c = mix(c, texture(t2, UV * rep_a.z).rgb, a.b);
	if (n_camadas > 3) c = mix(c, texture(t3, UV * rep_a.w).rgb, a.a);
	if (n_camadas > 4) c = mix(c, texture(t4, UV * rep_b.x).rgb, b.r);
	if (n_camadas > 5) c = mix(c, texture(t5, UV * rep_b.y).rgb, b.g);
	if (n_camadas > 6) c = mix(c, texture(t6, UV * rep_b.z).rgb, b.b);
	if (n_camadas > 7) c = mix(c, texture(t7, UV * rep_b.w).rgb, b.a);
	ALBEDO = c * texture(sombra, UV).rgb;
	ROUGHNESS = 1.0;
}
