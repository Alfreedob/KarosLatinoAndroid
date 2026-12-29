extends Control
## Joystick de toque (canto esquerdo de baixo). "vetor" vai de (-1,-1) a (1,1); y negativo = para frente.
## Posicao e tamanho da tela de referencia do Alfredo (1344 x 756): centro (155, 612), base 206 de diametro.
## Arte: telas/arte/botoes/joystick_base.png e joystick_pino.png (sem elas, desenha circulos).
var vetor := Vector2.ZERO
var _dedo := -1
var _centro := Vector2.ZERO
var _base: Texture2D
var _pino: Texture2D

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for x in [["joystick_base", "_base"], ["joystick_pino", "_pino"]]:
		var c := "res://telas/arte/botoes/%s.png" % x[0]
		if ResourceLoader.exists(c):
			set(x[1], load(c))

func _s() -> float:
	return get_viewport_rect().size.y / 756.0

func _raio() -> float:
	return 62.0 * _s()             # quanto o pino anda

func _padrao() -> Vector2:
	return Vector2(155, get_viewport_rect().size.y / _s() - 144) * _s()

func _input(e):
	if e is InputEventScreenTouch:
		if e.pressed and _dedo < 0 and _na_area(e.position):
			_dedo = e.index
			# perto do desenho: usa o centro fixo; longe: o joystick vai para onde o dedo tocou
			_centro = _padrao() if e.position.distance_to(_padrao()) < 110.0 * _s() else e.position
			vetor = ((e.position - _centro) / _raio()).limit_length(1.0)
			get_viewport().set_input_as_handled()
		elif not e.pressed and e.index == _dedo:
			_dedo = -1
			vetor = Vector2.ZERO
		queue_redraw()
	elif e is InputEventScreenDrag and e.index == _dedo:
		vetor = ((e.position - _centro) / _raio()).limit_length(1.0)
		get_viewport().set_input_as_handled()
		queue_redraw()

func _na_area(p: Vector2) -> bool:
	var tela := get_viewport_rect().size
	return p.x < tela.x * 0.4 and p.y > tela.y * 0.45

func _draw():
	var s := _s()
	var c := _centro if _dedo >= 0 else _padrao()
	var rb := 103.0 * s
	var rp := 36.0 * s
	if _base:
		draw_texture_rect(_base, Rect2(c - Vector2(rb, rb), Vector2(rb, rb) * 2), false, Color(1, 1, 1, 0.92))
	else:
		draw_circle(c, rb * 0.8, Color(1, 1, 1, 0.12))
		draw_arc(c, rb * 0.8, 0, TAU, 48, Color(1, 1, 1, 0.35), 3.0)
	var p := c + vetor * _raio()
	if _pino:
		draw_texture_rect(_pino, Rect2(p - Vector2(rp, rp), Vector2(rp, rp) * 2), false)
	else:
		draw_circle(p, rp, Color(1, 1, 1, 0.45))
