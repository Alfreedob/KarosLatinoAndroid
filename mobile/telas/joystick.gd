extends Control
## Joystick de toque (canto esquerdo de baixo). "vetor" vai de (-1,-1) a (1,1); y negativo = para frente.
var vetor := Vector2.ZERO
var _dedo := -1
var _centro := Vector2.ZERO
const RAIO := 110.0

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _input(e):
	if e is InputEventScreenTouch:
		if e.pressed and _dedo < 0 and _na_area(e.position):
			_dedo = e.index
			_centro = e.position
			vetor = Vector2.ZERO
			get_viewport().set_input_as_handled()
		elif not e.pressed and e.index == _dedo:
			_dedo = -1
			vetor = Vector2.ZERO
		queue_redraw()
	elif e is InputEventScreenDrag and e.index == _dedo:
		vetor = ((e.position - _centro) / RAIO).limit_length(1.0)
		get_viewport().set_input_as_handled()
		queue_redraw()

func _na_area(p: Vector2) -> bool:
	var tela := get_viewport_rect().size
	return p.x < tela.x * 0.45 and p.y > tela.y * 0.35

func _draw():
	var tela := get_viewport_rect().size
	var c := _centro if _dedo >= 0 else Vector2(200, tela.y - 190)
	draw_circle(c, RAIO, Color(1, 1, 1, 0.12))
	draw_arc(c, RAIO, 0, TAU, 48, Color(1, 1, 1, 0.35), 3.0)
	draw_circle(c + vetor * RAIO, 46, Color(1, 1, 1, 0.45))
