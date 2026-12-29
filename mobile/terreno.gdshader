shader_type spatial;
// Terreno do Karos: ate 8 camadas misturadas em ordem (cada uma por cima da anterior, pela mascara) + sombra (_s0).
// De longe usa "longe": a mesma mistura ja pronta numa textura so (1 leitura em vez de 11 - bem mais leve no celular).
uniform sampler2D camadas_a : hint_default_black, filter_linear;
uniform sampler2D camadas_b : hint_default_black, filter_linear;
uniform sampler2D sombra : hint_default_white, filter_linear;
uniform sampler2D longe : source_color, filter_linear_mipmap;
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
uniform bool tem_longe = false;
uniform float perto = 70.0;      // metros: ate aqui, detalhe completo
uniform float faixa = 30.0;      // metros de transicao

vec3 detalhe(vec2 uv) {
	vec4 a = texture(camadas_a, uv);
	vec4 b = texture(camadas_b, uv);
	vec3 c = texture(t0, uv * rep_a.x).rgb;
	if (n_camadas > 1) c = mix(c, texture(t1, uv * rep_a.y).rgb, a.g);
	if (n_camadas > 2) c = mix(c, texture(t2, uv * rep_a.z).rgb, a.b);
	if (n_camadas > 3) c = mix(c, texture(t3, uv * rep_a.w).rgb, a.a);
	if (n_camadas > 4) c = mix(c, texture(t4, uv * rep_b.x).rgb, b.r);
	if (n_camadas > 5) c = mix(c, texture(t5, uv * rep_b.y).rgb, b.g);
	if (n_camadas > 6) c = mix(c, texture(t6, uv * rep_b.z).rgb, b.b);
	if (n_camadas > 7) c = mix(c, texture(t7, uv * rep_b.w).rgb, b.a);
	return c * texture(sombra, uv).rgb;
}

void fragment() {
	float d = length(VERTEX);
	if (!tem_longe || d < perto) {
		ALBEDO = detalhe(UV);
	} else if (d > perto + faixa) {
		ALBEDO = texture(longe, UV).rgb;
	} else {
		ALBEDO = mix(detalhe(UV), texture(longe, UV).rgb, (d - perto) / faixa);
	}
	ROUGHNESS = 1.0;
}
