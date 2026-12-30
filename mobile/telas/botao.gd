extends Control
## Botao redondo de toque (ataque e os que vierem depois). Se existir res://telas/arte/botoes/<nome>.png (a arte do
## ANDROID\BOTOES), usa a imagem; senao desenha um circulo com o texto. Apertado: escurece.
signal apertou
signal segurou               # so com segurar = true: dedo parado 0,6 s no botao (apertou vem ao soltar)
var segurar := false
var _t0 := 0
var _segurou := false
var nome := "ataque"
var texto := "Atacar"
var cor := Color(0.75, 0.18, 0.12)
var _img: Texture2D
var _img_on: Texture2D       # <nome>_on.png: usada quando "aceso" (AUTO/PK ligados)
var nome_on := ""
var _dedo := -1
var aceso := false           # ligado (ex.: atacando sem parar)
var alerta := false          # "!" vermelho piscando no canto (chegou carta, algo para ver)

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
			_t0 = Time.get_ticks_msec()
			_segurou = false
			if not segurar:
				apertou.emit()
			queue_redraw()
		elif not e.pressed and e.index == _dedo:
			_dedo = -1
			get_viewport().set_input_as_handled()
			if segurar and not _segurou:
				apertou.emit()
			queue_redraw()
	elif e is InputEventScreenDrag and e.index == _dedo:
		get_viewport().set_input_as_handled()

func _process(_d):
	if alerta:
		queue_redraw()
	if segurar and _dedo >= 0 and not _segurou and Time.get_ticks_msec() - _t0 > 600:
		_segurou = true
		segurou.emit()
		queue_redraw()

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
	if alerta and (Time.get_ticks_msec() / 450) % 2 == 0:
		var pc := Vector2(size.x * 0.86, size.y * 0.16)
		var rr := size.x * 0.19
		draw_circle(pc, rr + 1.5, Color(0, 0, 0, 0.8))
		draw_circle(pc, rr, Color(0.9, 0.08, 0.05))
		var f2 := get_theme_default_font()
		var t2 := int(rr * 1.6)
		var w2 := f2.get_string_size("!", HORIZONTAL_ALIGNMENT_CENTER, -1, t2).x
		draw_string(f2, pc + Vector2(-w2 * 0.5, t2 * 0.36), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, t2, Color.WHITE)
