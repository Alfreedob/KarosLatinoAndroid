shader_type spatial;
// Folhas e matos balancando com o vento (arvores, arbustos, grama). Barato: so mexe os vertices.
// A base (y = 0 do modelo) fica parada; quanto mais alto no modelo, mais balanca.
render_mode cull_disabled, depth_draw_opaque;
uniform sampler2D textura : source_color, filter_linear_mipmap;
uniform float altura = 1.0;     // altura do modelo (y maximo, unidades do modelo)
uniform float forca = 0.04;     // fracao da altura que a ponta anda
uniform float rapidez = 1.0;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;   // cada arvore com fase diferente
	float h = clamp(VERTEX.y / altura, 0.0, 1.0);
	h *= h;
	float t = TIME * rapidez;
	float rajada = sin(t * 0.37 + w.x * 0.05) * 0.5 + 0.7;
	float f = (sin(t * 1.9 + w.x * 0.31 + w.z * 0.23) * 0.7 + sin(t * 3.7 + VERTEX.x * 2.0 + w.z * 0.5) * 0.3) * rajada;
	VERTEX.x += f * forca * altura * h;
	VERTEX.z += f * forca * 0.6 * altura * h * cos(t * 1.3 + w.x);
}

void fragment() {
	vec4 c = texture(textura, UV);
	ALBEDO = c.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ROUGHNESS = 1.0;
}
