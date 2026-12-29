// Barra de vida em cima dos monstros: sempre virada para a camera, do mesmo tamanho na tela que o mundo
// (nao herda a escala do modelo) e desenhada por cima de tudo, como o nome.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_test_disabled, shadows_disabled;
uniform float vida : hint_range(0.0, 1.0) = 1.0;
uniform vec4 cor : source_color = vec4(0.86, 0.12, 0.10, 1.0);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
}

void fragment() {
	float bx = 0.012, by = 0.12;
	bool borda = UV.x < bx || UV.x > 1.0 - bx || UV.y < by || UV.y > 1.0 - by;
	vec3 c = UV.x - bx < vida * (1.0 - 2.0 * bx) ? cor.rgb * (1.15 - 0.4 * UV.y) : vec3(0.10, 0.07, 0.06);
	ALBEDO = borda ? vec3(0.0) : c;
}
