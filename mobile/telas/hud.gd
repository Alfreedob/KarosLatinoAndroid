extends CanvasLayer
## Interface do jogo no celular: painel do personagem (nome, nivel, vida, mana, experiencia), mini-mapa (com o mapa
## grande ao tocar), bate-papo e barra de atalhos. As imagens dos botoes (ANDROID\BOTOES) entram sozinhas quando
## existirem em res://telas/arte/botoes/<nome>.png; ate la tudo e desenhado aqui.
const _JOGO := preload("res://rede/jogo.gd")
var Jogo: _JOGO
var mundo: Node                    # telas/mundo.gd (marcas dos outros, meu boneco, terreno)
var painel: Control
var mapa: Control
var chat: Control
var atalhos: Control
var sair: Button

const CANAIS := [[1, "Geral"], [2, "Grupo"], [3, "Guilda"], [7, "Comercio"], [5, "Uniao"], [6, "Coalizao"]]
const COR_CANAL := {1: Color(1, 1, 1), 2: Color(0.55, 0.85, 1), 3: Color(0.6, 1, 0.55), 5: Color(1, 0.8, 0.45),
	6: Color(1, 0.6, 0.85), 7: Color(1, 0.9, 0.35), 0: Color(1, 0.75, 0.3)}

func _ready():
	painel = Painel.new()
	painel.hud = self
	add_child(painel)
	sair = Button.new()
	sair.text = " Sair "
	sair.add_theme_font_size_override("font_size", 20)
	sair.focus_mode = Control.FOCUS_NONE
	sair.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	add_child(sair)
	chat = Chat.new()
	chat.hud = self
	add_child(chat)
	atalhos = Atalhos.new()
	atalhos.hud = self
	add_child(atalhos)
	mapa = Mapa.new()                  # por ultimo: o mapa grande fica por cima de tudo e recebe o toque primeiro
	mapa.hud = self
	add_child(mapa)
	get_viewport().size_changed.connect(_arrumar)
	_arrumar()
	Jogo.chat.connect(func(c, n, t): chat.mensagem(c, n, t))
	Jogo.aviso_sistema.connect(func(t): chat.mensagem(0, "", t))
	Jogo.meu_hp.connect(func(): painel.queue_redraw())
	Jogo.atalhos_mudaram.connect(func(): atalhos.queue_redraw())

## escala da interface: tudo foi desenhado para 540 de altura (a tela do celular a 75%)
func U() -> float:
	return clampf(get_viewport().get_visible_rect().size.y / 540.0, 0.8, 3.0)

func _arrumar():
	var u := U()
	painel.scale = Vector2(u, u)
	chat.arrumar(u)
	if mundo and mundo.get("_btn_ataque"):
		var t := get_viewport().get_visible_rect().size
		mundo._btn_ataque.size = Vector2(150, 150) * u
		mundo._btn_ataque.position = t - Vector2(165, 165) * u
		mundo._btn_ataque.queue_redraw()
	if mundo and mundo.get("_painel"):
		mundo._painel.scale = Vector2(u, u) * (330.0 / 420.0)
		mundo._painel.position = Vector2(get_viewport().get_visible_rect().size.x * 0.5 - 165 * u, 8 * u)
	sair.add_theme_font_size_override("font_size", int(16 * u))
	sair.position = Vector2(get_viewport().get_visible_rect().size.x - 74 * u, (Mapa.TAM + 64) * u)

static func imagem(nome: String) -> Texture2D:
	var c := "res://telas/arte/botoes/%s.png" % nome
	return load(c) if ResourceLoader.exists(c) else null

static func texto(c: CanvasItem, f: Font, p: Vector2, t: String, tam: int, cor := Color.WHITE, larg := -1.0,
		alinha := HORIZONTAL_ALIGNMENT_LEFT):
	c.draw_string_outline(f, p, t, alinha, larg, tam, 5, Color(0, 0, 0, 0.9))
	c.draw_string(f, p, t, alinha, larg, tam, cor)

# ---------------------------------------------------------------- painel do personagem
class Painel extends Control:
	var hud
	func _ready():
		mouse_filter = MOUSE_FILTER_IGNORE
		position = Vector2(8, 8)
		size = Vector2(300, 96)
	func _process(_d):
		queue_redraw()
	func _barra(y: float, alt: float, frac: float, cor: Color, t: String, f: Font):
		draw_rect(Rect2(6, y, 288, alt), Color(0.08, 0.06, 0.05, 0.85))
		draw_rect(Rect2(6, y, 288 * clampf(frac, 0, 1), alt), cor)
		draw_rect(Rect2(6, y, 288 * clampf(frac, 0, 1), alt * 0.4), Color(1, 1, 1, 0.18))
		draw_rect(Rect2(6, y, 288, alt), Color(0, 0, 0, 0.9), false, 1.5)
		if t != "":
			hud.texto(self, f, Vector2(6, y + alt - 2), t, int(alt) - 1, Color.WHITE, 288, HORIZONTAL_ALIGNMENT_CENTER)
	func _draw():
		var J = hud.Jogo
		var f := get_theme_default_font()
		draw_rect(Rect2(0, 0, 300, 96), Color(0, 0, 0, 0.42))
		hud.texto(self, f, Vector2(8, 21), J.nome, 18, Color(0.65, 1, 0.6))
		hud.texto(self, f, Vector2(8, 21), "Nv %d" % J.nivel, 18, Color(1, 0.9, 0.5), 284, HORIZONTAL_ALIGNMENT_RIGHT)
		_barra(28, 20, float(J.hp) / maxf(1, J.hp_max), Color(0.82, 0.13, 0.1), "%d / %d" % [J.hp, J.hp_max], f)
		_barra(52, 17, float(J.mp) / maxf(1, J.mp_max), Color(0.18, 0.42, 0.95), "%d / %d" % [J.mp, J.mp_max], f)
		var fx := float(J.experiencia) / maxf(1, J.exp_proximo) if J.exp_proximo > 0 else 0.0
		_barra(74, 15, fx, Color(0.95, 0.75, 0.15), "EXP %.2f%%" % (fx * 100.0), f)

# ---------------------------------------------------------------- mini-mapa
## minimapa.jpg (blocos do PC juntos, norte em cima, 512 px por bloco de 5120 unidades); toque abre o mapa grande
class Mapa extends Control:
	var hud
	var tex: Texture2D
	var grande: Texture2D
	var info := {}
	var nome_mapa := ""
	var raio := 700.0               # unidades do jogo do centro ate a borda
	var aberto := false
	var _dedo := -1
	const TAM := 170.0
	func _ready():
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_preset(PRESET_FULL_RECT)
	func carregar(nm: String):
		nome_mapa = nm
		tex = null
		grande = null
		var j := "res://mapa/%s/minimapa.json" % nm
		if FileAccess.file_exists(j):
			info = JSON.parse_string(FileAccess.get_file_as_string(j))
			if ResourceLoader.exists("res://mapa/%s/minimapa.jpg" % nm):
				tex = load("res://mapa/%s/minimapa.jpg" % nm)
			if info.has("grande") and ResourceLoader.exists("res://mapa/%s/%s" % [nm, info["grande"]]):
				grande = load("res://mapa/%s/%s" % [nm, info["grande"]])
	func _caixa() -> Rect2:
		var t := get_viewport_rect().size
		var u: float = hud.U()
		return Rect2(t.x - (TAM + 10) * u, 8 * u, TAM * u, TAM * u)
	func _input(e):
		if e is InputEventScreenTouch:
			var dentro := _caixa().has_point(e.position) or aberto
			if e.pressed and _dedo < 0 and dentro:
				_dedo = e.index
				get_viewport().set_input_as_handled()
			elif not e.pressed and e.index == _dedo:
				_dedo = -1
				aberto = not aberto
				get_viewport().set_input_as_handled()
				queue_redraw()
		elif e is InputEventScreenDrag and e.index == _dedo:
			get_viewport().set_input_as_handled()
	func _process(_d):
		queue_redraw()
	## posicao do jogo -> pixel da imagem
	func _px(x: float, y: float, img_tam: Vector2) -> Vector2:
		var cols := float(info.get("cols", 1))
		var lins := float(info.get("lins", 1))
		var u := (x / 5120.0 - float(info.get("col0", 0))) / cols
		var v := 1.0 - (y / 5120.0 - float(info.get("lin0", 0))) / lins
		return Vector2(u * img_tam.x, v * img_tam.y)
	func _draw():
		var J = hud.Jogo
		var f := get_theme_default_font()
		if aberto:
			_draw_grande(J, f)
			return
		var cx := _caixa()
		draw_rect(cx.grow(4), Color(0, 0, 0, 0.6))
		if tex:
			var s := tex.get_size()
			var c := _px(J.pos.x, J.pos.y, s)
			var lado := raio * 2.0 * float(info.get("px", 512)) / 5120.0
			var src := Rect2(c - Vector2(lado, lado) * 0.5, Vector2(lado, lado))
			draw_texture_rect_region(tex, cx, src)
		else:
			draw_rect(cx, Color(0.15, 0.2, 0.15, 0.8))
		# pontos: monstros vermelhos, NPC amarelos, jogadores azuis; o alvo maior
		var esc := cx.size.x / (raio * 2.0)
		for id in hud.mundo.marcas:
			var e = J.entidades.get(id)
			var n = hud.mundo.marcas[id]
			if e == null or n == null or n.has_meta("morto"):
				continue
			var d := Vector2(e["pos"].x - J.pos.x, -(e["pos"].y - J.pos.y)) * esc
			if absf(d.x) > cx.size.x * 0.5 - 3 or absf(d.y) > cx.size.y * 0.5 - 3:
				continue
			var cor := Color(0.4, 0.7, 1)
			if e["tipo"] == 1:
				cor = Color(1, 0.25, 0.2) if n.get_meta("monstro", false) else Color(1, 0.9, 0.2)
			var r := 6.0 if id == hud.mundo.alvo else 3.5
			draw_circle(cx.get_center() + d, r + 1.5, Color.BLACK)
			draw_circle(cx.get_center() + d, r, cor)
		# eu: seta para onde o boneco olha (frente do modelo = +Z do Godot; norte = -Z)
		var a: float = hud.mundo.eu.rotation.y
		var fr := Vector2(sin(a), cos(a))
		var lado2 := Vector2(-fr.y, fr.x)
		var ce := cx.get_center()
		var su: float = hud.U()
		var pts := PackedVector2Array([ce + fr * 10 * su, ce - fr * 6 * su + lado2 * 6 * su, ce - fr * 3 * su, ce - fr * 6 * su - lado2 * 6 * su])
		draw_colored_polygon(pts, Color.WHITE)
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color.BLACK, 1.5)
		draw_rect(cx, Color(0.85, 0.7, 0.35), false, 3.0)
		var u: float = hud.U()
		hud.texto(self, f, Vector2(cx.position.x - 120 * u, cx.end.y + 18 * u),
			"%s  %d, %d" % [nome_mapa.capitalize(), int(J.pos.x), int(J.pos.y)], int(15 * u), Color(1, 0.95, 0.8), cx.size.x + 120 * u, HORIZONTAL_ALIGNMENT_RIGHT)
		hud.texto(self, f, Vector2(cx.position.x - 120 * u, cx.end.y + 34 * u), "%d FPS" % Engine.get_frames_per_second(), int(12 * u),
			Color(0.8, 0.8, 0.8), cx.size.x + 120 * u, HORIZONTAL_ALIGNMENT_RIGHT)
	func _draw_grande(J, f: Font):
		var t := get_viewport_rect().size
		draw_rect(Rect2(Vector2.ZERO, t), Color(0, 0, 0, 0.7))
		var img: Texture2D = grande if grande else tex
		if img == null:
			return
		var lado := minf(t.x, t.y) - 40.0
		var r := Rect2((t.x - lado) * 0.5, (t.y - lado) * 0.5, lado, lado)
		draw_texture_rect(img, r, false)
		var p := r.position + _px(J.pos.x, J.pos.y, r.size)
		draw_circle(p, 11, Color.BLACK)
		draw_circle(p, 8, Color(1, 0.2, 0.15))
		hud.texto(self, f, Vector2(r.position.x, r.end.y + 4 - 10), "Toque para fechar", 18, Color(1, 1, 1, 0.8), lado, HORIZONTAL_ALIGNMENT_CENTER)

# ---------------------------------------------------------------- bate-papo
class Chat extends Control:
	var hud
	var linhas := []                # [cor, texto, hora]
	var caixa: Control
	var entrada: LineEdit
	var canal_i := 0
	var botao_canal: Button
	var btn                         # botao "Chat"
	const MAX := 60
	const VISIVEIS := 5
	func _ready():
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_preset(PRESET_FULL_RECT)
		btn = preload("res://telas/botao.gd").new()
		btn.nome = "chat"
		btn.texto = "Chat"
		btn.cor = Color(0.2, 0.35, 0.55)
		btn.size = Vector2(64, 64)
		btn.apertou.connect(_abrir)
		add_child(btn)
		caixa = HBoxContainer.new()
		caixa.set_anchors_preset(PRESET_BOTTOM_WIDE)
		caixa.position = Vector2(0, -74)
		caixa.size = Vector2(get_viewport_rect().size.x, 64)
		caixa.add_theme_constant_override("separation", 8)
		caixa.visible = false
		add_child(caixa)
		botao_canal = Button.new()
		botao_canal.custom_minimum_size = Vector2(150, 60)
		botao_canal.add_theme_font_size_override("font_size", 22)
		botao_canal.focus_mode = FOCUS_NONE
		botao_canal.pressed.connect(func():
			canal_i = (canal_i + 1) % hud.CANAIS.size()
			botao_canal.text = hud.CANAIS[canal_i][1])
		botao_canal.text = hud.CANAIS[0][1]
		caixa.add_child(botao_canal)
		entrada = LineEdit.new()
		entrada.size_flags_horizontal = SIZE_EXPAND_FILL
		entrada.add_theme_font_size_override("font_size", 24)
		entrada.max_length = 120
		entrada.placeholder_text = "Escreva aqui..."
		entrada.text_submitted.connect(func(_t): _enviar())
		caixa.add_child(entrada)
		var env := Button.new()
		env.text = "  Enviar  "
		env.add_theme_font_size_override("font_size", 22)
		env.focus_mode = FOCUS_NONE
		env.pressed.connect(_enviar)
		caixa.add_child(env)
		var fe := Button.new()
		fe.text = "  X  "
		fe.add_theme_font_size_override("font_size", 22)
		fe.focus_mode = FOCUS_NONE
		fe.pressed.connect(_fechar)
		caixa.add_child(fe)
	func arrumar(u: float):
		var t := get_viewport_rect().size
		btn.size = Vector2(64, 64) * u
		btn.position = Vector2(10 * u, t.y - 74 * u)
		btn.queue_redraw()
		# aberto fica em cima (embaixo do painel): o teclado do celular cobre a metade de baixo da tela
		caixa.position = Vector2(6 * u, 110 * u)
		caixa.size = Vector2(t.x - (Mapa.TAM + 24) * u, 50 * u)
		for c in caixa.get_children():
			c.add_theme_font_size_override("font_size", int(18 * u))
		botao_canal.custom_minimum_size = Vector2(110, 46) * u
	func _abrir():
		caixa.visible = true
		arrumar(hud.U())
		hud.atalhos.visible = false
		hud.mundo._btn_ataque.visible = false
		btn.visible = false
		entrada.grab_focus()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			DisplayServer.virtual_keyboard_show(entrada.text)
		queue_redraw()
	func _fechar():
		caixa.visible = false
		hud.atalhos.visible = true
		hud.mundo._btn_ataque.visible = true
		btn.visible = true
		entrada.release_focus()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			DisplayServer.virtual_keyboard_hide()
		queue_redraw()
	func _enviar():
		var t := entrada.text.strip_edges()
		if t != "":
			hud.Jogo.falar(hud.CANAIS[canal_i][0], t)
		entrada.text = ""
		_fechar()
	func aberto() -> bool:
		return caixa.visible
	func mensagem(canal: int, nome: String, t: String):
		var nomes := {1: "", 2: "[Grupo] ", 3: "[Guilda] ", 5: "[Uniao] ", 6: "[Coalizao] ", 7: "[Comercio] ", 0: "[Sistema] "}
		var lin: String = nomes.get(canal, "") + ((nome + ": ") if nome != "" else "") + t
		linhas.append([hud.COR_CANAL.get(canal, Color.WHITE), lin, Time.get_ticks_msec()])
		while linhas.size() > MAX:
			linhas.pop_front()
		queue_redraw()
	func _process(_d):
		if not linhas.is_empty():
			queue_redraw()
	func _draw():
		var f := get_theme_default_font()
		var t := get_viewport_rect().size
		var u: float = hud.U()
		var n := VISIVEIS * (2 if caixa.visible else 1)
		var lin := 19.0 * u
		var base := (170.0 * u + (n - 1) * lin) if caixa.visible else t.y - 320.0 * u
		var agora := Time.get_ticks_msec()
		var vis := []
		for i in range(linhas.size() - 1, -1, -1):
			if vis.size() >= n:
				break
			var l: Array = linhas[i]
			var idade := (agora - int(l[2])) / 1000.0
			if caixa.visible or idade < 30.0:
				vis.append([l, 1.0 if caixa.visible else clampf((30.0 - idade) / 5.0, 0, 1)])
		if vis.is_empty():
			return
		var larg := t.x * 0.4
		if caixa.visible:
			base = 176.0 * u + (vis.size() - 1) * lin
			draw_rect(Rect2(6 * u, base - vis.size() * lin - 6 * u, larg + 12 * u, vis.size() * lin + 10 * u), Color(0, 0, 0, 0.6))
		for k in vis.size():
			var l: Array = vis[k][0]
			var c: Color = l[0]
			c.a = vis[k][1]
			hud.texto(self, f, Vector2(12 * u, base - k * lin), l[1], int(14 * u), c, larg)

# ---------------------------------------------------------------- atalhos
## 12 atalhos (1..9, 0, -, =) da barra do PC, em duas fileiras acima do botao Atacar. "Alt" troca para a 2a barra.
## Mostra o que o PC tem em cada um (02/05 +465). Usar habilidade/pocao: proximo passo.
class Atalhos extends Control:
	var hud
	var barra := 0                  # 0 = 1a barra (atalhos 0..11), 1 = 2a (12..23)
	var _img: Texture2D
	var _img_alt: Texture2D
	const TECLA := ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "="]
	const L := 48.0
	func _ready():
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_preset(PRESET_FULL_RECT)
		_img = hud.imagem("slot")
		_img_alt = hud.imagem("slot_alt")
	func _caixa(i: int) -> Rect2:
		var t := get_viewport_rect().size
		var u: float = hud.U()
		var col := i % 6
		var lin := i / 6
		return Rect2(t.x - (180 + (6 - col) * (L + 5)) * u, t.y - (112 - lin * (L + 5)) * u, L * u, L * u)
	func _caixa_alt() -> Rect2:
		var t := get_viewport_rect().size
		var u: float = hud.U()
		return Rect2(t.x - (180 + 7 * (L + 5)) * u, t.y - (112 - (L + 5) * 0.5 - 5) * u, L * 0.8 * u, L * 0.8 * u)
	func _input(e):
		if e is InputEventScreenTouch and e.pressed and is_visible_in_tree():
			if _caixa_alt().has_point(e.position):
				barra = 1 - barra
				get_viewport().set_input_as_handled()
				queue_redraw()
				return
			for i in 12:
				if _caixa(i).has_point(e.position):
					get_viewport().set_input_as_handled()
					hud.mundo.usar_atalho(barra * 12 + i)
					return
	func _draw():
		var f := get_theme_default_font()
		var u: float = hud.U()
		var at: Array = hud.Jogo.atalhos
		for i in 12:
			var r := _caixa(i)
			var img := _img_alt if barra == 1 and _img_alt else _img
			if img:
				draw_texture_rect(img, r, false)
			else:
				draw_rect(r, Color(0.05, 0.04, 0.03, 0.6))
				draw_rect(r, Color(0.85, 0.7, 0.35, 0.9) if barra == 0 else Color(0.5, 0.75, 1, 0.9), false, 2.5)
			var k := barra * 12 + i
			if k < at.size() and at[k][1] != -1:
				var txt: String = "Hab." if at[k][1] == 9 else "Item"
				draw_rect(r.grow(-5 * u), Color(0.35, 0.25, 0.12, 0.7) if at[k][1] == 9 else Color(0.15, 0.3, 0.2, 0.7))
				hud.texto(self, f, r.position + Vector2(0, r.size.y * 0.68), txt, int(12 * u), Color(1, 0.95, 0.8), r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
			hud.texto(self, f, r.position + Vector2(4 * u, 14 * u), TECLA[i], int(13 * u), Color(1, 1, 1, 0.9))
		var ra := _caixa_alt()
		draw_rect(ra, Color(0, 0, 0, 0.55))
		draw_rect(ra, Color(0.85, 0.7, 0.35), false, 2.0)
		hud.texto(self, f, ra.position + Vector2(0, ra.size.y * 0.64), "Alt" if barra == 0 else "1-=", int(13 * u), Color.WHITE, ra.size.x,
			HORIZONTAL_ALIGNMENT_CENTER)
