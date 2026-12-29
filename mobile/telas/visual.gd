class_name Visual
## Visual das telas fora do jogo (login, canal, personagens, atualizacao): fundo de arte + painel escuro com borda
## dourada, campos translucidos e botao laranja - igual a previa do Alfredo (ANDROID/apk/previa_app.jpg).
## O fundo (telas/arte/fundo_login.jpg) nao tem o painel desenhado: o painel e feito aqui e pode mudar a vontade.
const DOURADO := Color(0.78, 0.56, 0.25)
const LARANJA := Color(0.77, 0.49, 0.13)

static func fundo(pai: Control) -> void:
	var t := TextureRect.new()
	t.texture = load("res://telas/arte/fundo_login.jpg")
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pai.add_child(t)

static func painel(pai: Control, largura := 480.0) -> VBoxContainer:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	pai.add_child(c)
	var pn := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.04, 0.04, 0.05, 0.86)
	st.border_color = DOURADO
	st.set_border_width_all(3)
	st.set_corner_radius_all(18)
	st.set_content_margin_all(28)
	st.shadow_color = Color(0, 0, 0, 0.6)
	st.shadow_size = 12
	pn.add_theme_stylebox_override("panel", st)
	c.add_child(pn)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(largura, 0)
	v.add_theme_constant_override("separation", 16)
	pn.add_child(v)
	return v

static func campo(e: LineEdit) -> void:
	for nome in ["normal", "focus", "read_only"]:
		var st := StyleBoxFlat.new()
		st.bg_color = Color(1, 1, 1, 0.16 if nome != "focus" else 0.24)
		st.set_corner_radius_all(10)
		st.content_margin_left = 18
		st.content_margin_right = 18
		if nome == "focus":
			st.border_color = DOURADO
			st.set_border_width_all(2)
		e.add_theme_stylebox_override(nome, st)
	e.add_theme_color_override("font_color", Color(1, 1, 1))
	e.add_theme_color_override("font_placeholder_color", Color(1, 1, 1, 0.6))
	e.add_theme_color_override("caret_color", DOURADO)

static func botao(b: Button, cor := LARANJA) -> void:
	for nome in ["normal", "hover", "pressed", "disabled", "focus"]:
		var st := StyleBoxFlat.new()
		var c := cor
		if nome == "hover": c = cor.lightened(0.1)
		elif nome == "pressed": c = cor.darkened(0.2)
		elif nome == "disabled": c = Color(0.35, 0.33, 0.3)
		st.bg_color = c
		st.set_corner_radius_all(12)
		if nome == "focus":
			st.draw_center = false
		b.add_theme_stylebox_override(nome, st)
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	b.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(1, 0.95, 0.85))
	b.add_theme_color_override("font_disabled_color", Color(0.8, 0.8, 0.8))

## botao escuro com borda dourada (personagem da lista, "Voltar")
static func botao_secundario(b: Button) -> void:
	for nome in ["normal", "hover", "pressed", "disabled", "focus"]:
		var st := StyleBoxFlat.new()
		st.bg_color = Color(1, 1, 1, 0.08 if nome == "normal" else 0.16)
		if nome == "pressed": st.bg_color = Color(0.78, 0.56, 0.25, 0.35)
		st.border_color = DOURADO if nome in ["hover", "pressed"] else Color(1, 1, 1, 0.25)
		st.set_border_width_all(2)
		st.set_corner_radius_all(12)
		if nome == "focus":
			st.draw_center = false
			st.border_color = Color(0, 0, 0, 0)
		b.add_theme_stylebox_override(nome, st)
	b.add_theme_color_override("font_color", Color(1, 1, 1))
	b.add_theme_color_override("font_pressed_color", Color(1, 0.9, 0.7))
