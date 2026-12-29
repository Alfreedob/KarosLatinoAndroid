extends Control
## Botao redondo de toque (ataque e os que vierem depois). Se existir res://telas/arte/botoes/<nome>.png (a arte do
## ANDROID\BOTOES), usa a imagem; senao desenha um circulo com o texto. Apertado: escurece.
signal apertou
var nome := "ataque"
var texto := "Atacar"
var cor := Color(0.75, 0.18, 0.12)
var _img: Texture2D
var _img_on: Texture2D       # <nome>_on.png: usada quando "aceso" (AUTO/PK ligados)
var nome_on := ""
var _dedo := -1
var aceso := false           # ligado (ex.: atacando sem parar)

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var c := "res://telas/arte/botoes/%s.png" % nome
	if ResourceLoader.exists(c):
		_img = load(c)
	if nome_on != "" and ResourceLoader.exists("res://telas/arte/botoes/%s.png" % nome_on):
		_img_on = load("res://telas/arte/botoes/%s.png" % nome_on)

func _input(e):
	if e is InputEventScreenTouch:
		if e.pressed and _dedo < 0 and is_visible_in_tree() and _dentro(e.position):
			_dedo = e.index
			get_viewport().set_input_as_handled()
			apertou.emit()
			queue_redraw()
		elif not e.pressed and e.index == _dedo:
			_dedo = -1
			get_viewport().set_input_as_handled()
			queue_redraw()
	elif e is InputEventScreenDrag and e.index == _dedo:
		get_viewport().set_input_as_handled()

func _dentro(p: Vector2) -> bool:
	return get_global_rect().has_point(p) and p.distance_to(get_global_rect().get_center()) <= size.x * 0.5

func _draw():
	var r := size.x * 0.5
	var c := size * 0.5
	var escuro := 0.65 if _dedo >= 0 else 1.0
	var im := _img_on if aceso and _img_on else _img
	if im:
		draw_texture_rect(im, Rect2(Vector2.ZERO, size), false, Color(escuro, escuro, escuro, 0.97))
	else:
		draw_circle(c, r, Color(0, 0, 0, 0.35))
		draw_circle(c, r * 0.9, Color(cor.r * escuro, cor.g * escuro, cor.b * escuro, 0.85))
		draw_arc(c, r * 0.9, 0, TAU, 64, Color(1, 0.82, 0.45, 0.9), 4.0)
		var f := get_theme_default_font()
		var t := int(r * 0.36)
		var w := f.get_string_size(texto, HORIZONTAL_ALIGNMENT_CENTER, -1, t).x
		draw_string_outline(f, c + Vector2(-w * 0.5, t * 0.35), texto, HORIZONTAL_ALIGNMENT_LEFT, -1, t, 6, Color.BLACK)
		draw_string(f, c + Vector2(-w * 0.5, t * 0.35), texto, HORIZONTAL_ALIGNMENT_LEFT, -1, t, Color(1, 0.95, 0.85))
	if aceso and _img_on == null:
		draw_arc(c, r * 0.97, 0, TAU, 64, Color(1, 0.9, 0.3, 0.95), 5.0)
