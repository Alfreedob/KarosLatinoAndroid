shader_type spatial;
render_mode unshaded;
// Chao "simples": uma textura so, com as 8 camadas e a sombra ja misturadas (teste de desempenho).
uniform sampler2D cor : source_color, filter_linear_mipmap;
uniform float luz = 1.0;
void fragment() {
	ALBEDO = texture(cor, UV).rgb * luz;
}
