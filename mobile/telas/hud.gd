extends CanvasLayer
## Interface do jogo no celular, na disposicao que o Alfredo desenhou (tela de referencia 1344 x 756):
##  - em cima, esquerda: painel do personagem (retrato, nome, nivel, HP, MP)
##  - em cima: botoes Inventario, Personagem, Habilidades, Missoes, Configuracoes; direita: mini-mapa redondo
##  - embaixo, direita: Atacar (1o toque mira o mais perto, 2o ataca), 9 atalhos, troca de barra (Alt), AUTO e PK
##  - embaixo, meio: barra de experiencia; em cima dela o bate-papo pequeno; em cima dele os avisos do sistema
## Tudo e posicionado em unidades da referencia e multiplicado por s = altura da tela / 756.
## Arte em res://telas/arte/botoes e res://telas/arte/janela (sem a arte, desenha o basico).
const _JOGO := preload("res://rede/jogo.gd")
const BOTAO := preload("res://telas/botao.gd")
signal sair_pedido
var Jogo: _JOGO
var mundo: Node
var painel: Control
var mapa: Control
var atalhos: Control
var base: Control                       # avisos do sistema + bate-papo pequeno + barra de experiencia
var menu := {}                          # nome -> botao
var auto_btn
var pk_btn
var alt_btn
var janelas := {}                       # nome -> Janela aberta
var sistema := []                       # [texto, hora] dos avisos (os 20 ultimos ficam na aba Sistema)
var chat_linhas := []                   # [canal, texto, hora]

const REF := Vector2(1344, 756)
const CANAIS := [[1, "Geral"], [2, "Grupo"], [3, "Guilda"], [4, "Grito"], [7, "Comercio"], [0, "Sistema"]]
const COR_CANAL := {1: Color(1, 1, 1), 2: Color(0.55, 0.85, 1), 3: Color(0.6, 1, 0.55), 4: Color(1, 0.55, 0.3),
	5: Color(1, 0.8, 0.45), 6: Color(1, 0.6, 0.85), 7: Color(1, 0.9, 0.35), 0: Color(1, 0.75, 0.3)}
const PREFIXO := {1: "", 2: "[Grupo] ", 3: "[Guilda] ", 4: "[Grito] ", 5: "[Uniao] ", 6: "[Coalizao] ", 7: "[Comercio] "}
# botoes de cima: centro x medido da direita, y = 57, raio 27
const MENU := [["inventario", 512, "Inventario"], ["personagem", 444, "Personagem"], ["habilidades", 375, "Habilidades"],
	["missoes", 307, "Missoes"], ["configuracoes", 238, "Configuracoes"]]

func _ready():
	painel = Painel.new()
	painel.hud = self
	add_child(painel)
	base = Base.new()
	base.hud = self
	add_child(base)
	for m in MENU:
		var b = BOTAO.new()
		b.nome = m[0]
		b.texto = m[2].left(3)
		b.apertou.connect(func(): abrir(m[0]))
		add_child(b)
		menu[m[0]] = b
	atalhos = Atalhos.new()
	atalhos.hud = self
	add_child(atalhos)
	alt_btn = BOTAO.new()
	alt_btn.nome = "alt"
	alt_btn.texto = "Alt"
	alt_btn.apertou.connect(func():
		atalhos.barra = 1 - atalhos.barra
		alt_btn.aceso = atalhos.barra == 1
		alt_btn.queue_redraw()
		atalhos.queue_redraw())
	add_child(alt_btn)
	auto_btn = BOTAO.new()
	auto_btn.nome = "auto_off"
	auto_btn.nome_on = "auto_on"
	auto_btn.texto = "AUTO"
	auto_btn.apertou.connect(func(): mundo.aviso_rapido("AUTO (assistente de caca): em breve."))
	add_child(auto_btn)
	pk_btn = BOTAO.new()
	pk_btn.nome = "pk_off"
	pk_btn.nome_on = "pk_on"
	pk_btn.texto = "PK"
	pk_btn.apertou.connect(func(): mundo.aviso_rapido("Modo PK: em breve."))
	add_child(pk_btn)
	mapa = Mapa.new()                   # por ultimo: o mapa grande fica por cima e recebe o toque primeiro
	mapa.hud = self
	add_child(mapa)
	Jogo.chat.connect(_chat)
	Jogo.aviso_sistema.connect(_sistema)
	Jogo.meu_hp.connect(func(): painel.queue_redraw(); base.queue_redraw())
	Jogo.atalhos_mudaram.connect(func(): atalhos.queue_redraw())
	get_viewport().size_changed.connect(arrumar)
	arrumar()

func S() -> float:
	return get_viewport().get_visible_rect().size.y / REF.y

## ponto da referencia medido a partir do canto direito (de cima) / direito de baixo
func de_direita(dx: float, y: float) -> Vector2:
	return Vector2(get_viewport().get_visible_rect().size.x - dx * S(), y * S())

func de_baixo_direita(dx: float, dy: float) -> Vector2:
	var t := get_viewport().get_visible_rect().size
	return Vector2(t.x - dx * S(), t.y - dy * S())

func _por(b: Control, centro: Vector2, raio: float):
	b.size = Vector2(raio, raio) * 2.0 * S()
	b.position = centro - b.size * 0.5
	b.queue_redraw()

func arrumar():
	var s := S()
	painel.scale = Vector2(s, s)
	for m in MENU:
		_por(menu[m[0]], de_direita(m[1], 57), 27)
	_por(alt_btn, de_baixo_direita(36, 38), 25)
	_por(auto_btn, de_baixo_direita(139, 328), 33)
	_por(pk_btn, de_baixo_direita(54, 328), 33)
	if mundo:
		_por(mundo._btn_ataque, de_baixo_direita(112, 112), 72)
		mundo._painel.scale = Vector2(s, s) * (330.0 / 420.0)
		mundo._painel.position = Vector2(get_viewport().get_visible_rect().size.x * 0.5 - 165 * s, 96 * s)
	for j in janelas.values():
		j.arrumar()
	atalhos.queue_redraw()
	base.queue_redraw()

func aberta() -> bool:
	return not janelas.is_empty() or mapa.aberto

# ---------------------------------------------------------------- mensagens
func _chat(canal: int, nome: String, t: String):
	chat_linhas.append([canal, PREFIXO.get(canal, "") + ((nome + ": ") if nome != "" else "") + t, Time.get_ticks_msec()])
	while chat_linhas.size() > 100:
		chat_linhas.pop_front()
	base.queue_redraw()
	if janelas.has("chat"):
		janelas["chat"].atualizar()

func _sistema(t: String):
	sistema.append([t, Time.get_ticks_msec()])
	while sistema.size() > 20:
		sistema.pop_front()
	base.queue_redraw()
	if janelas.has("chat"):
		janelas["chat"].atualizar()

static func imagem(nome: String) -> Texture2D:
	for c in ["res://telas/arte/botoes/%s.png" % nome, "res://telas/arte/janela/%s.png" % nome]:
		if ResourceLoader.exists(c):
			return load(c)
	return null

static func texto(c: CanvasItem, f: Font, p: Vector2, t: String, tam: int, cor := Color.WHITE, larg := -1.0,
		alinha := HORIZONTAL_ALIGNMENT_LEFT):
	c.draw_string_outline(f, p, t, alinha, larg, tam, maxi(3, tam / 4), Color(0, 0, 0, 0.9))
	c.draw_string(f, p, t, alinha, larg, tam, cor)

# ---------------------------------------------------------------- janelas
func abrir(nome: String):
	if janelas.has(nome):
		fechar(nome)
		return
	var j: Janela
	match nome:
		"chat":
			j = JanelaChat.new()
		"inventario":
			j = JanelaInventario.new()
		"configuracoes":
			j = JanelaConfig.new()
		_:
			mundo.aviso_rapido({"personagem": "Janela do personagem", "habilidades": "Janela de habilidades",
				"missoes": "Janela de missoes"}.get(nome, nome) + ": em breve.")
			return
	j.hud = self
	j.nome = nome
	add_child(j)
	move_child(j, mapa.get_index())     # janelas por baixo do mapa grande, por cima do resto
	janelas[nome] = j
	if menu.has(nome):
		menu[nome].aceso = true
		menu[nome].queue_redraw()

func fechar(nome: String):
	if janelas.has(nome):
		janelas[nome].fechou()
		janelas[nome].queue_free()
		janelas.erase(nome)
	if menu.has(nome):
		menu[nome].aceso = false
		menu[nome].queue_redraw()

## moldura padrao (a janela do inventario do Alfredo em 9 partes): cantos 30/78/30/20 da textura janela.png
class Janela extends Control:
	var hud
	var nome := ""
	var titulo := ""
	var tam := Vector2(420, 460)        # na referencia 1344 x 756
	var no_topo := false                # bate-papo: fica em cima (o teclado cobre a metade de baixo)
	var fundo: NinePatchRect
	var corpo: Control                  # area de dentro, em unidades da referencia
	const K := 0.6                      # textura -> referencia (titulo da textura 78 -> 47)
	func _ready():
		mouse_filter = MOUSE_FILTER_STOP
		fundo = NinePatchRect.new()
		var tx: Texture2D = hud.imagem("janela")
		if tx:
			fundo.texture = tx
			fundo.patch_margin_left = 30
			fundo.patch_margin_top = 78
			fundo.patch_margin_right = 30
			fundo.patch_margin_bottom = 20
		fundo.scale = Vector2(K, K)
		fundo.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(fundo)
		var tl := Label.new()
		tl.text = titulo
		tl.position = Vector2(18, 9)
		tl.add_theme_font_size_override("font_size", 20)
		tl.add_theme_color_override("font_color", Color(0.95, 0.85, 0.6))
		tl.add_theme_color_override("font_outline_color", Color.BLACK)
		tl.add_theme_constant_override("outline_size", 5)
		add_child(tl)
		var x := TextureButton.new()
		x.texture_normal = hud.imagem("fechar")
		x.ignore_texture_size = true
		x.stretch_mode = TextureButton.STRETCH_SCALE
		x.size = Vector2(30, 30)
		x.position = Vector2(tam.x - 40, 8)
		x.focus_mode = FOCUS_NONE
		x.pressed.connect(func(): hud.fechar(nome))
		add_child(x)
		corpo = Control.new()
		corpo.position = Vector2(22, 60)
		corpo.size = tam - Vector2(44, 74)
		corpo.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(corpo)
		montar()
		arrumar()
	func montar():
		pass
	func fechou():
		pass
	func atualizar():
		pass
	func arrumar():
		var s: float = hud.S()
		size = tam
		scale = Vector2(s, s)
		fundo.size = tam / K
		var t := get_viewport_rect().size
		position = Vector2((t.x - tam.x * s) * 0.5, 8 * s if no_topo else (t.y - tam.y * s) * 0.5)
	static func botao(t: String, larg := 120.0) -> Button:
		var b := Button.new()
		b.text = t
		b.custom_minimum_size = Vector2(larg, 40)
		b.add_theme_font_size_override("font_size", 18)
		b.focus_mode = FOCUS_NONE
		return b

class JanelaConfig extends Janela:
	func _init():
		titulo = "Configuracoes"
		tam = Vector2(380, 210)
	func montar():
		var v := VBoxContainer.new()
		v.position = Vector2(20, 10)
		v.size = Vector2(corpo.size.x - 40, 100)
		v.add_theme_constant_override("separation", 12)
		corpo.add_child(v)
		var sair := botao("Sair do jogo", corpo.size.x - 40)
		sair.pressed.connect(func(): hud.sair_pedido.emit())
		v.add_child(sair)
		var vol := botao("Voltar ao jogo", corpo.size.x - 40)
		vol.pressed.connect(func(): hud.fechar(nome))
		v.add_child(vol)

## inventario: casas vazias por enquanto (o conteudo da sacola e o proximo passo) + rodape do desenho do Alfredo
class JanelaInventario extends Janela:
	func _init():
		titulo = "Inventario"
		tam = Vector2(430, 480)
	func montar():
		var casa: Texture2D = hud.imagem("casa")
		for lin in 7:
			for col in 8:
				var r := TextureRect.new()
				r.texture = casa
				r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				r.size = Vector2(46, 46)
				r.position = Vector2(col * 48, lin * 48)
				r.mouse_filter = MOUSE_FILTER_IGNORE
				corpo.add_child(r)
		var rod: Texture2D = hud.imagem("inventario_rodape")
		if rod:
			var tr := TextureRect.new()
			tr.texture = rod
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.size = Vector2(corpo.size.x + 30, (corpo.size.x + 30) * rod.get_height() / rod.get_width())
			tr.position = Vector2(-15, 7 * 48 + 6)
			tr.mouse_filter = MOUSE_FILTER_IGNORE
			corpo.add_child(tr)

## bate-papo: abas Geral (tudo), Grupo, Guilda, Grito, Comercio e Sistema (20 ultimos avisos)
class JanelaChat extends Janela:
	var aba := 0
	var texto_rt: RichTextLabel
	var entrada: LineEdit
	var abas := []
	func _init():
		titulo = "Bate-papo"
		tam = Vector2(700, 330)
		no_topo = true
	func montar():
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		corpo.add_child(h)
		for i in hud.CANAIS.size():
			var b := botao(hud.CANAIS[i][1], 98)
			b.toggle_mode = true
			b.button_pressed = i == aba
			b.pressed.connect(func(): _aba(i))
			h.add_child(b)
			abas.append(b)
		var linha := HBoxContainer.new()
		linha.position = Vector2(0, 48)
		linha.size = Vector2(corpo.size.x, 42)
		linha.add_theme_constant_override("separation", 6)
		corpo.add_child(linha)
		entrada = LineEdit.new()
		entrada.size_flags_horizontal = SIZE_EXPAND_FILL
		entrada.add_theme_font_size_override("font_size", 18)
		entrada.max_length = 120
		entrada.placeholder_text = "Escreva aqui..."
		entrada.text_submitted.connect(func(_t): _enviar())
		linha.add_child(entrada)
		var env := botao("Enviar", 100)
		env.pressed.connect(_enviar)
		linha.add_child(env)
		texto_rt = RichTextLabel.new()
		texto_rt.bbcode_enabled = true
		texto_rt.scroll_following = true
		texto_rt.position = Vector2(0, 98)
		texto_rt.size = Vector2(corpo.size.x, corpo.size.y - 100)
		texto_rt.add_theme_font_size_override("normal_font_size", 17)
		corpo.add_child(texto_rt)
		atualizar()
		entrada.grab_focus.call_deferred()
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			DisplayServer.virtual_keyboard_show("")
	func _aba(i: int):
		aba = i
		for k in abas.size():
			abas[k].button_pressed = k == i
		entrada.editable = hud.CANAIS[i][0] != 0
		atualizar()
	func atualizar():
		if texto_rt == null:
			return
		var canal: int = hud.CANAIS[aba][0]
		var out := ""
		if canal == 0:
			for l in hud.sistema:
				out += "[color=#%s]%s[/color]\n" % [hud.COR_CANAL[0].to_html(false), l[0]]
		else:
			for l in hud.chat_linhas:
				if aba == 0 or l[0] == canal:
					out += "[color=#%s]%s[/color]\n" % [hud.COR_CANAL.get(l[0], Color.WHITE).to_html(false), l[1]]
		texto_rt.text = out
	func _enviar():
		var t := entrada.text.strip_edges()
		var canal: int = hud.CANAIS[aba][0]
		if t != "" and canal != 0:
			if canal == 4:
				hud.Jogo.gritar(t)
			else:
				hud.Jogo.falar(canal, t)
		entrada.text = ""
	func fechou():
		if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
			DisplayServer.virtual_keyboard_hide()

# ---------------------------------------------------------------- painel do personagem (referencia)
class Painel extends Control:
	var hud
	func _ready():
		mouse_filter = MOUSE_FILTER_IGNORE
		position = Vector2.ZERO
		size = Vector2(360, 130)
	func _process(_d):
		queue_redraw()
	func _barra(x: float, y: float, larg: float, alt: float, frac: float, cor: Color, t: String, f: Font):
		var pts := PackedVector2Array([Vector2(x, y), Vector2(x + larg, y), Vector2(x + larg - alt, y + alt), Vector2(x, y + alt)])
		draw_colored_polygon(pts, Color(0.06, 0.05, 0.04, 0.9))
		var w := larg * clampf(frac, 0, 1)
		if w > alt:
			draw_colored_polygon(PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w - alt, y + alt), Vector2(x, y + alt)]), cor)
			draw_rect(Rect2(x, y, maxf(w - alt * 0.5, 0), alt * 0.35), Color(1, 1, 1, 0.2))
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0.55, 0.45, 0.25), 1.5)
		if t != "":
			hud.texto(self, f, Vector2(x, y + alt - 2), t, int(alt), Color.WHITE, larg - alt, HORIZONTAL_ALIGNMENT_CENTER)
	func _draw():
		var J = hud.Jogo
		var f := get_theme_default_font()
		# retrato (a arte do HUD vem depois): circulo com a classe e o nivel
		draw_circle(Vector2(68, 70), 47, Color(0.55, 0.45, 0.25))
		draw_circle(Vector2(68, 70), 43, Color(0.08, 0.07, 0.06))
		hud.texto(self, f, Vector2(21, 64), J.nome_classe(J.classe).left(11), 13, Color(0.85, 0.8, 0.7), 94, HORIZONTAL_ALIGNMENT_CENTER)
		hud.texto(self, f, Vector2(21, 92), "Nv %d" % J.nivel, 20, Color(1, 0.9, 0.5), 94, HORIZONTAL_ALIGNMENT_CENTER)
		hud.texto(self, f, Vector2(124, 44), J.nome, 18, Color(0.7, 1, 0.65))
		_barra(118, 51, 224, 16, float(J.hp) / maxf(1, J.hp_max), Color(0.82, 0.13, 0.1), "%d / %d" % [J.hp, J.hp_max], f)
		_barra(118, 71, 208, 14, float(J.mp) / maxf(1, J.mp_max), Color(0.18, 0.42, 0.95), "%d / %d" % [J.mp, J.mp_max], f)

# ---------------------------------------------------------------- base: experiencia, bate-papo pequeno, avisos
class Base extends Control:
	var hud
	func _ready():
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_preset(PRESET_FULL_RECT)
	func _process(_d):
		queue_redraw()
	func caixa_chat() -> Rect2:
		var s: float = hud.S()
		var t := get_viewport_rect().size
		return Rect2(t.x * 0.5 - 220 * s, t.y - 92 * s, 440 * s, 66 * s)
	func _input(e):
		if e is InputEventScreenTouch and e.pressed and not hud.aberta() and caixa_chat().has_point(e.position):
			get_viewport().set_input_as_handled()
			hud.abrir("chat")
	func _draw():
		var J = hud.Jogo
		var f := get_theme_default_font()
		var s: float = hud.S()
		var t := get_viewport_rect().size
		# experiencia: barra fina no meio de baixo
		var bx := Rect2(t.x * 0.5 - 345 * s, t.y - 20 * s, 690 * s, 14 * s)
		draw_rect(bx.grow(2 * s), Color(0.55, 0.45, 0.25, 0.95))
		draw_rect(bx, Color(0.06, 0.05, 0.04, 0.95))
		var fx := float(J.experiencia) / maxf(1, J.exp_proximo) if J.exp_proximo > 0 else 0.0
		draw_rect(Rect2(bx.position, Vector2(bx.size.x * clampf(fx, 0, 1), bx.size.y)), Color(0.95, 0.75, 0.15))
		for k in range(1, 10):
			draw_line(bx.position + Vector2(bx.size.x * k / 10.0, 0), bx.position + Vector2(bx.size.x * k / 10.0, bx.size.y), Color(0, 0, 0, 0.5), 1.0)
		hud.texto(self, f, Vector2(bx.position.x, bx.end.y - 1 * s), "EXP %.2f%%" % (fx * 100.0), int(12 * s), Color.WHITE, bx.size.x,
			HORIZONTAL_ALIGNMENT_CENTER)
		# bate-papo pequeno: as 3 ultimas mensagens (toque abre a janela)
		var cx := caixa_chat()
		draw_rect(cx, Color(0, 0, 0, 0.4))
		draw_rect(cx, Color(0.55, 0.45, 0.25, 0.7), false, 1.5)
		var ls: Array = hud.chat_linhas
		var n := mini(3, ls.size())
		for k in n:
			var l: Array = ls[ls.size() - n + k]
			hud.texto(self, f, cx.position + Vector2(8 * s, (19 + k * 20) * s), l[1], int(14 * s), hud.COR_CANAL.get(l[0], Color.WHITE), cx.size.x - 16 * s)
		if n == 0:
			hud.texto(self, f, cx.position + Vector2(8 * s, 40 * s), "Toque para conversar", int(14 * s), Color(1, 1, 1, 0.45), cx.size.x - 16 * s,
				HORIZONTAL_ALIGNMENT_CENTER)
		# avisos do sistema: separados, em cima do bate-papo; somem em 8 s
		var agora := Time.get_ticks_msec()
		var vis := []
		for i in range(hud.sistema.size() - 1, -1, -1):
			if vis.size() >= 3:
				break
			var idade := (agora - int(hud.sistema[i][1])) / 1000.0
			if idade < 8.0:
				vis.push_front([hud.sistema[i][0], clampf((8.0 - idade) / 1.5, 0, 1)])
		for k in vis.size():
			var c: Color = hud.COR_CANAL[0]
			c.a = vis[k][1]
			hud.texto(self, f, Vector2(t.x * 0.5 - 300 * s, cx.position.y - (8 + (vis.size() - 1 - k) * 22) * s), vis[k][0], int(16 * s), c,
				600 * s, HORIZONTAL_ALIGNMENT_CENTER)

# ---------------------------------------------------------------- mini-mapa redondo
## minimapa.jpg (blocos do PC juntos, norte em cima, 512 px por bloco de 5120 unidades); toque abre o mapa grande
class Mapa extends Control:
	var hud
	var tex: Texture2D
	var grande: Texture2D
	var info := {}
	var nome_mapa := ""
	var raio := 700.0                   # unidades do jogo do centro ate a borda
	var aberto := false
	var _dedo := -1
	const R := 88.0                     # referencia: centro a 104 da direita, 112 de cima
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
	func _centro() -> Vector2:
		return hud.de_direita(104, 112)
	func _input(e):
		if e is InputEventScreenTouch:
			var dentro: bool = e.position.distance_to(_centro()) < R * hud.S() or aberto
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
	## posicao do jogo -> fracao da imagem (0..1)
	func _uv(x: float, y: float) -> Vector2:
		var u := (x / 5120.0 - float(info.get("col0", 0))) / float(info.get("cols", 1))
		var v := 1.0 - (y / 5120.0 - float(info.get("lin0", 0))) / float(info.get("lins", 1))
		return Vector2(u, v)
	func _draw():
		var J = hud.Jogo
		var f := get_theme_default_font()
		var s: float = hud.S()
		if aberto:
			_draw_grande(J, f)
			return
		var c := _centro()
		var r := R * s
		draw_circle(c, r + 7 * s, Color(0.55, 0.45, 0.25))
		draw_circle(c, r + 3 * s, Color(0.1, 0.08, 0.06))
		if tex:
			# disco com a textura (poligono de 48 lados com as coordenadas da imagem)
			var uc := _uv(J.pos.x, J.pos.y)
			var ur := raio / 5120.0 / float(info.get("cols", 1))
			var vr := raio / 5120.0 / float(info.get("lins", 1))
			var pts := PackedVector2Array()
			var uvs := PackedVector2Array()
			for k in 48:
				var a := TAU * k / 48.0
				pts.append(c + Vector2(cos(a), sin(a)) * r)
				uvs.append(uc + Vector2(cos(a) * ur, sin(a) * vr))
			draw_colored_polygon(pts, Color.WHITE, uvs, tex)
		else:
			draw_circle(c, r, Color(0.15, 0.2, 0.15))
		var esc := r / raio
		for id in hud.mundo.marcas:
			var e = J.entidades.get(id)
			var n = hud.mundo.marcas[id]
			if e == null or n == null or n.has_meta("morto"):
				continue
			var d := Vector2(e["pos"].x - J.pos.x, -(e["pos"].y - J.pos.y)) * esc
			if d.length() > r - 4 * s:
				continue
			var cor := Color(0.4, 0.7, 1)
			if e["tipo"] == 1:
				cor = Color(1, 0.25, 0.2) if n.get_meta("monstro", false) else Color(1, 0.9, 0.2)
			var rr := (6.0 if id == hud.mundo.alvo else 3.5) * s
			draw_circle(c + d, rr + 1.5 * s, Color.BLACK)
			draw_circle(c + d, rr, cor)
		var a2: float = hud.mundo.eu.rotation.y
		var fr := Vector2(sin(a2), cos(a2))
		var la := Vector2(-fr.y, fr.x)
		var pts2 := PackedVector2Array([c + fr * 10 * s, c - fr * 6 * s + la * 6 * s, c - fr * 3 * s, c - fr * 6 * s - la * 6 * s])
		draw_colored_polygon(pts2, Color.WHITE)
		draw_polyline(pts2 + PackedVector2Array([pts2[0]]), Color.BLACK, 1.5)
		hud.texto(self, f, c + Vector2(-6 * s, -r + 16 * s), "N", int(14 * s), Color(1, 0.9, 0.6))
		hud.texto(self, f, Vector2(c.x - 220 * s, c.y + r + 26 * s), "%s  %d, %d" % [nome_mapa.capitalize(), int(J.pos.x), int(J.pos.y)],
			int(14 * s), Color(1, 0.95, 0.8), 220 * s + r, HORIZONTAL_ALIGNMENT_RIGHT)
		hud.texto(self, f, Vector2(c.x - 220 * s, c.y + r + 42 * s), "%d FPS" % Engine.get_frames_per_second(), int(11 * s),
			Color(0.8, 0.8, 0.8), 220 * s + r, HORIZONTAL_ALIGNMENT_RIGHT)
	func _draw_grande(J, f: Font):
		var t := get_viewport_rect().size
		draw_rect(Rect2(Vector2.ZERO, t), Color(0, 0, 0, 0.7))
		var img: Texture2D = grande if grande else tex
		if img == null:
			return
		var lado := minf(t.x, t.y) - 40.0
		var r := Rect2((t.x - lado) * 0.5, (t.y - lado) * 0.5, lado, lado)
		draw_texture_rect(img, r, false)
		var p := r.position + _uv(J.pos.x, J.pos.y) * r.size
		draw_circle(p, 11, Color.BLACK)
		draw_circle(p, 8, Color(1, 0.2, 0.15))
		hud.texto(self, f, Vector2(r.position.x, r.end.y + 4 - 10), "Toque para fechar", 18, Color(1, 1, 1, 0.8), lado, HORIZONTAL_ALIGNMENT_CENTER)

# ---------------------------------------------------------------- atalhos
## 9 atalhos redondos ao redor do Atacar. Barra 1 = atalhos 1..9 do PC; Alt = 2a barra do PC (Alt+1..Alt+9).
## Mostra o que o PC tem (02/05 +465). Usar habilidade/pocao: proximo passo.
class Atalhos extends Control:
	var hud
	var barra := 0
	var _img: Texture2D
	var _img_alt: Texture2D
	# centros na referencia, medidos do canto direito de baixo
	const POS := [[234, 294], [294, 229], [208, 204], [136, 241], [55, 234], [326, 133], [244, 133], [323, 52], [232, 53]]
	const R := 34.0
	func _ready():
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_preset(PRESET_FULL_RECT)
		_img = hud.imagem("slot")
		_img_alt = hud.imagem("slot_alt")
	func _centro(i: int) -> Vector2:
		return hud.de_baixo_direita(POS[i][0], POS[i][1])
	func _input(e):
		if e is InputEventScreenTouch and e.pressed and is_visible_in_tree() and not hud.aberta():
			for i in 9:
				if e.position.distance_to(_centro(i)) < R * hud.S():
					get_viewport().set_input_as_handled()
					hud.mundo.usar_atalho(barra * 12 + i)
					return
	func _process(_d):
		queue_redraw()
	func _draw():
		var f := get_theme_default_font()
		var s: float = hud.S()
		var at: Array = hud.Jogo.atalhos
		var img := _img_alt if barra == 1 and _img_alt else _img
		# linhas douradas ligando os atalhos (como no desenho)
		for par in [[0, 1], [1, 5], [5, 7], [2, 6], [6, 8], [0, 3], [3, 4]]:
			draw_line(_centro(par[0]), _centro(par[1]), Color(0.75, 0.62, 0.35, 0.55), 3 * s)
		for i in 9:
			var c := _centro(i)
			var r := R * s
			if img:
				draw_texture_rect(img, Rect2(c - Vector2(r, r), Vector2(r, r) * 2), false)
			else:
				draw_circle(c, r, Color(0.05, 0.04, 0.03, 0.75))
				draw_arc(c, r, 0, TAU, 32, Color(0.85, 0.7, 0.35), 2.5)
			var k := barra * 12 + i
			if k < at.size() and at[k][1] != -1:
				var txt: String = "Hab." if at[k][1] == 9 else "Item"
				hud.texto(self, f, c + Vector2(-r, 5 * s), txt, int(13 * s), Color(1, 0.95, 0.8), r * 2, HORIZONTAL_ALIGNMENT_CENTER)
			hud.texto(self, f, c + Vector2(-r * 0.55, -r * 0.35), ("" if barra == 0 else "A") + str(i + 1), int(12 * s), Color(1, 1, 1, 0.75))
