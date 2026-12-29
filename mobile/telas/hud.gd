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
var alvo_hud: Control                   # HUD do monstro mirado (arte hub_npc_monstros)
var grupo_hud: Control                  # HUD do grupo, embaixo do HUD do personagem (seta minimiza)
var expandir_btn                        # mostra/esconde os icones de baixo do menu
var extras := {}                        # nome -> botao (anuncios, cartas, gacha, lojacash, premios)
var expandido := false
var mapa_btns := {}                     # mais, menos, mapa, bencao (em volta do mini-mapa)
var janelas := {}                       # nome -> Janela aberta
var sistema := []                       # [texto, hora] dos avisos (os 20 ultimos ficam na aba Sistema)
var chat_linhas := []                   # [canal, texto, hora]

const REF := Vector2(1344, 756)
const CANAIS := [[1, "Geral"], [2, "Grupo"], [3, "Guilda"], [4, "Grito"], [7, "Comercio"], [0, "Sistema"]]
const COR_CANAL := {1: Color(1, 1, 1), 2: Color(0.55, 0.85, 1), 3: Color(0.6, 1, 0.55), 4: Color(1, 0.55, 0.3),
	5: Color(1, 0.8, 0.45), 6: Color(1, 0.6, 0.85), 7: Color(1, 0.9, 0.35), 0: Color(1, 0.75, 0.3)}
const PREFIXO := {1: "", 2: "[Grupo] ", 3: "[Guilda] ", 4: "[Grito] ", 5: "[Uniao] ", 6: "[Coalizao] ", 7: "[Comercio] "}
# botoes de cima: centro x medido da direita, y = 57, raio 27 (o mini-mapa com a moldura ocupa os 236 da direita)
const MENU := [["inventario", 640, "Inventario"], ["personagem", 572, "Personagem"], ["habilidades", 504, "Habilidades"],
	["missoes", 436, "Missoes"], ["configuracoes", 368, "Configuracoes"]]
const EXPANDIR := 300                   # botao expandir/voltar, na fila de cima
# icones que aparecem embaixo do menu ao expandir (y = 125, raio 24), centro x da direita
const EXTRAS := [["cartas", 300, "Cartas"], ["premios", 368, "Premios de entrada"], ["gacha", 436, "Gacha"],
	["lojacash", 504, "Loja"], ["anuncios", 572, "Anuncios"]]
# em volta do mini-mapa: coluna a esquerda da moldura (x 236 da direita)
const MAPA_BTNS := [["mais", 92], ["menos", 134], ["mapa", 176], ["bencao", 218]]

func _ready():
	painel = Painel.new()
	painel.hud = self
	add_child(painel)
	grupo_hud = Grupo.new()
	grupo_hud.hud = self
	add_child(grupo_hud)
	alvo_hud = Alvo.new()
	alvo_hud.hud = self
	add_child(alvo_hud)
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
	expandir_btn = BOTAO.new()
	expandir_btn.nome = "expandir"
	expandir_btn.nome_on = "voltar"
	expandir_btn.texto = "+"
	expandir_btn.apertou.connect(func():
		expandido = not expandido
		expandir_btn.aceso = expandido
		_alertas())
	add_child(expandir_btn)
	for m in EXTRAS:
		var b = BOTAO.new()
		b.nome = m[0]
		b.texto = m[2].left(3)
		b.visible = false
		b.apertou.connect(func(): _extra(m[0], m[2]))
		add_child(b)
		extras[m[0]] = b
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
	auto_btn.apertou.connect(func():
		auto_btn.aceso = not auto_btn.aceso
		auto_btn.queue_redraw()
		mundo.aviso_rapido("AUTO ligado (o assistente de caca ainda vai ser ligado ao jogo)." if auto_btn.aceso else "AUTO desligado."))
	add_child(auto_btn)
	pk_btn = BOTAO.new()
	pk_btn.nome = "pk_off"
	pk_btn.nome_on = "pk_on"
	pk_btn.texto = "PK"
	pk_btn.apertou.connect(func():
		pk_btn.aceso = not pk_btn.aceso
		pk_btn.queue_redraw()
		mundo.aviso_rapido("Modo PK ligado." if pk_btn.aceso else "Modo PK desligado."))
	add_child(pk_btn)
	mapa = Mapa.new()                   # por ultimo: o mapa grande fica por cima e recebe o toque primeiro
	mapa.hud = self
	add_child(mapa)
	for m in MAPA_BTNS:
		var b = BOTAO.new()
		b.nome = m[0]
		b.texto = {"mais": "+", "menos": "-", "mapa": "M", "bencao": "^"}[m[0]]
		b.apertou.connect(func(): _mapa_btn(m[0]))
		add_child(b)
		mapa_btns[m[0]] = b
	Jogo.chat.connect(_chat)
	Jogo.aviso_sistema.connect(_sistema)
	Jogo.meu_hp.connect(func(): painel.queue_redraw(); base.queue_redraw())
	Jogo.atalhos_mudaram.connect(func(): atalhos.queue_redraw())
	Jogo.cartas_mudaram.connect(_alertas)
	Jogo.grupo_mudou.connect(func(): grupo_hud.queue_redraw())
	Jogo.status_mudou.connect(func():
		for j in janelas.values():
			j.atualizar())
	get_viewport().size_changed.connect(arrumar)
	arrumar()
	_alertas()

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
	_por(expandir_btn, de_direita(EXPANDIR, 57), 24)
	for m in EXTRAS:
		_por(extras[m[0]], de_direita(m[1], 125), 24)
	for m in MAPA_BTNS:
		_por(mapa_btns[m[0]], de_direita(236, m[1]), 19)
	_por(alt_btn, de_baixo_direita(36, 38), 25)
	_por(auto_btn, de_baixo_direita(139, 328), 33)
	_por(pk_btn, de_baixo_direita(54, 328), 33)
	if mundo:
		_por(mundo._btn_ataque, de_baixo_direita(112, 112), 72)
		mundo._painel.visible = false
	for j in janelas.values():
		j.arrumar()
	atalhos.queue_redraw()
	base.queue_redraw()

## o "!" piscando: na carta e no botao de expandir (quando algum icone escondido tem novidade)
var alertas := {}
func _alertas():
	alertas["cartas"] = Jogo.cartas_novas > 0
	var algum := false
	for k in extras:
		extras[k].alerta = alertas.get(k, false)
		extras[k].visible = expandido
		extras[k].queue_redraw()
		algum = algum or alertas.get(k, false)
	expandir_btn.alerta = algum
	expandir_btn.queue_redraw()

func _extra(nome: String, titulo: String):
	if nome == "cartas" and Jogo.cartas_novas > 0:
		mundo.aviso_rapido("Voce tem %d carta(s) nova(s). A janela do correio vem no proximo passo." % Jogo.cartas_novas)
		return
	mundo.aviso_rapido(titulo + ": em breve.")

func _mapa_btn(nome: String):
	match nome:
		"mais":
			mapa.zoom(-1)
		"menos":
			mapa.zoom(1)
		"mapa":
			mapa.aberto = not mapa.aberto
			mapa.queue_redraw()
		"bencao":
			mundo.aviso_rapido("Bencao de Fletta (EXP): em breve.")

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
		"personagem":
			j = JanelaPersonagem.new()
		"atributos":
			j = JanelaAtributos.new()
		_:
			mundo.aviso_rapido({"habilidades": "Janela de habilidades", "missoes": "Janela de missoes"}.get(nome, nome) + ": em breve.")
			return
	j.hud = self
	j.nome = nome
	add_child(j)
	move_child(j, mapa.get_index())     # janelas por baixo do mapa grande, por cima do resto
	janelas[nome] = j
	if menu.has(nome):
		menu[nome].aceso = true
		menu[nome].queue_redraw()
	if nome == "personagem" and not janelas.has("atributos"):
		abrir("atributos")

func fechar(nome: String):
	if janelas.has(nome):
		janelas[nome].fechou()
		janelas[nome].queue_free()
		janelas.erase(nome)
	if menu.has(nome):
		menu[nome].aceso = false
		menu[nome].queue_redraw()
	if nome == "personagem":
		fechar("atributos")

## moldura padrao (a janela do inventario do Alfredo em 9 partes): cantos 30/78/30/20 da textura janela.png
class Janela extends Control:
	var hud
	var nome := ""
	var titulo := ""
	var tam := Vector2(420, 460)        # na referencia 1344 x 756
	var no_topo := false                # bate-papo: fica em cima (o teclado cobre a metade de baixo)
	var lado := 0                       # 0 no meio; -1 a esquerda do meio; 1 a direita do meio (janelas em par)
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
		var x := (t.x - tam.x * s) * 0.5
		if lado < 0:
			x = t.x * 0.5 - tam.x * s - 4 * s
		elif lado > 0:
			x = t.x * 0.5 + 4 * s
		position = Vector2(x, 8 * s if no_topo else (t.y - tam.y * s) * 0.5)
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
			# 4a bolsa (casa da direita do rodape, 765..837 x 6..76 na textura) = sacola de cash: presente fixo
			var k: float = tr.size.x / float(rod.get_width())
			var pr := TextureButton.new()
			pr.texture_normal = hud.imagem("presente")
			pr.ignore_texture_size = true
			pr.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
			pr.position = tr.position + Vector2(767, 8) * k
			pr.size = Vector2(68, 66) * k
			pr.focus_mode = FOCUS_NONE
			pr.pressed.connect(func(): hud.mundo.aviso_rapido("Sacola de presentes (itens de eventos e codigos de premio): proximo passo."))
			corpo.add_child(pr)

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

# ---------------------------------------------------------------- painel do personagem (arte HUBpersonagem)
## hud/personagem.png (724 x 248) desenhada a 0.5: 362 x 124 na referencia. As barras ficam por baixo, nos buracos.
## Buracos (px da textura): HP 290..700 x 89..109, MP 290..665 x 126..146, amarela 291..610 x 162..176,
## verde 291..561 x 191..201, nome 299..590 x 36..75, retrato circulo (124, 125) raio 87.
class Painel extends Control:
	var hud
	var _moldura: Texture2D
	var _barras := {}
	const K := 0.5
	const BURACOS := {"vermelha": Rect2(290, 89, 410, 20), "azul": Rect2(290, 126, 375, 20), "amarela": Rect2(291, 162, 319, 14),
		"verde": Rect2(291, 191, 270, 10)}
	func _ready():
		mouse_filter = MOUSE_FILTER_IGNORE
		position = Vector2(6, 4)
		size = Vector2(362, 124)
		_moldura = load("res://telas/arte/hud/personagem.png") if ResourceLoader.exists("res://telas/arte/hud/personagem.png") else null
		for c in BURACOS:
			var p := "res://telas/arte/hud/barra_%s.png" % c
			if ResourceLoader.exists(p):
				_barras[c] = load(p)
	func _process(_d):
		queue_redraw()
	func _barra(c: String, frac: float, t: String, f: Font):
		var r: Rect2 = BURACOS[c]
		r = Rect2(r.position * K, r.size * K)
		draw_rect(r, Color(0.05, 0.04, 0.03, 0.92))
		frac = clampf(frac, 0, 1)
		var tx: Texture2D = _barras.get(c)
		if tx and frac > 0:
			draw_texture_rect_region(tx, Rect2(r.position, Vector2(r.size.x * frac, r.size.y)),
				Rect2(0, 0, tx.get_width() * frac, tx.get_height()))
		if t != "":
			hud.texto(self, f, Vector2(r.position.x, r.end.y - r.size.y * 0.12), t, int(maxf(r.size.y * 0.95, 8)), Color.WHITE,
				r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	func _draw():
		var J = hud.Jogo
		var f := get_theme_default_font()
		draw_circle(Vector2(124, 125) * K, 87 * K, Color(0.07, 0.06, 0.05, 0.92))
		_barra("vermelha", float(J.hp) / maxf(1, J.hp_max), "%d / %d" % [J.hp, J.hp_max], f)
		_barra("azul", float(J.mp) / maxf(1, J.mp_max), "%d / %d" % [J.mp, J.mp_max], f)
		_barra("amarela", 0.0, "", f)
		_barra("verde", 0.0, "", f)
		if _moldura:
			draw_texture_rect(_moldura, Rect2(Vector2.ZERO, size), false)
		hud.texto(self, f, Vector2(20, 60), J.nome_classe(J.classe).left(11), 10, Color(0.85, 0.8, 0.7), 84, HORIZONTAL_ALIGNMENT_CENTER)
		hud.texto(self, f, Vector2(20, 79), "Nv %d" % J.nivel, 16, Color(1, 0.9, 0.5), 84, HORIZONTAL_ALIGNMENT_CENTER)
		hud.texto(self, f, Vector2(156, 33), J.nome, 14, Color(0.75, 1, 0.7), 138)

# ---------------------------------------------------------------- monstro mirado (arte hub_npc_monstros)
## hud/alvo.png 724 x 248 desenhada a 0.41 (297 x 102), ao lado do HUD do personagem.
## Barra de HP 238..708 x 87..111, nome 232..641 x 133..206, circulo (124, 125) raio 87 (nivel).
class Alvo extends Control:
	var hud
	var _moldura: Texture2D
	var _barra: Texture2D
	const K := 0.41
	func _ready():
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_preset(PRESET_FULL_RECT)
		_moldura = load("res://telas/arte/hud/alvo.png") if ResourceLoader.exists("res://telas/arte/hud/alvo.png") else null
		_barra = load("res://telas/arte/hud/barra_vermelha.png") if ResourceLoader.exists("res://telas/arte/hud/barra_vermelha.png") else null
	func _process(_d):
		queue_redraw()
	func _draw():
		var m = hud.mundo
		if m == null or m.alvo < 0 or not m.marcas.has(m.alvo) or not hud.Jogo.entidades.has(m.alvo):
			return
		var e: Dictionary = hud.Jogo.entidades[m.alvo]
		var n: Node3D = m.marcas[m.alvo]
		var s: float = hud.S()
		draw_set_transform(Vector2(372, 4) * s, 0, Vector2(s, s))
		var f := get_theme_default_font()
		var frac := clampf(float(e["hp"]) / float(maxi(1, e["hp_max"])), 0, 1)
		draw_circle(Vector2(124, 125) * K, 87 * K, Color(0.07, 0.06, 0.05, 0.92))
		if _moldura:
			draw_texture_rect(_moldura, Rect2(Vector2.ZERO, Vector2(724, 248) * K), false)
		var r := Rect2(Vector2(240, 89) * K, Vector2(466, 20) * K)
		if _barra and frac > 0:
			draw_texture_rect_region(_barra, Rect2(r.position, Vector2(r.size.x * frac, r.size.y)), Rect2(0, 0, _barra.get_width() * frac, _barra.get_height()))
		hud.texto(self, f, Vector2(r.position.x, r.end.y - 1), "%d%%" % int(round(frac * 100)), 8, Color.WHITE, r.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		var nome: String = n.get_node("nome").text if n.has_node("nome") else ""
		var nv := ""
		var i := nome.rfind("  Nv ")
		if i > 0:
			nv = nome.substr(i + 2)
			nome = nome.left(i)
		hud.texto(self, f, Vector2(236, 182) * K, nome, 14, Color(1, 0.92, 0.75), 400 * K, HORIZONTAL_ALIGNMENT_CENTER)
		hud.texto(self, f, Vector2(37, 137) * K, nv if nv != "" else "Nv %d" % e.get("nivel", 0), 12, Color(1, 0.9, 0.5), 174 * K,
			HORIZONTAL_ALIGNMENT_CENTER)
		draw_set_transform(Vector2.ZERO)

# ---------------------------------------------------------------- grupo (arte hub_party), embaixo do HUD do personagem
## Uma placa por companheiro (eu nao): hud/grupo.png 484 x 136 a 0.5 = 242 x 68. A seta mostra/minimiza.
## Retrato 33..117 x 26..107 (classe e nivel), nome 144..461 x 14..56, HP 211..449 x 80..101.
class Grupo extends Control:
	var hud
	var aberto := true
	var _moldura: Texture2D
	var _barra: Texture2D
	var _dedo := -1
	const K := 0.5
	const Y0 := 132.0
	func _ready():
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_preset(PRESET_FULL_RECT)
		_moldura = load("res://telas/arte/hud/grupo.png") if ResourceLoader.exists("res://telas/arte/hud/grupo.png") else null
		_barra = load("res://telas/arte/hud/barra_vermelha.png") if ResourceLoader.exists("res://telas/arte/hud/barra_vermelha.png") else null
	func _outros() -> Array:
		return hud.Jogo.grupo.filter(func(m): return m["eid"] != hud.Jogo.eid)
	func _seta() -> Rect2:
		var s: float = hud.S()
		return Rect2(Vector2(8, Y0) * s, Vector2(30, 30) * s)
	func _input(e):
		if e is InputEventScreenTouch and not _outros().is_empty() and not hud.aberta():
			if e.pressed and _dedo < 0 and _seta().grow(6 * hud.S()).has_point(e.position):
				_dedo = e.index
				get_viewport().set_input_as_handled()
			elif not e.pressed and e.index == _dedo:
				_dedo = -1
				aberto = not aberto
				get_viewport().set_input_as_handled()
				queue_redraw()
	func _process(_d):
		queue_redraw()
	func _draw():
		var os := _outros()
		if os.is_empty():
			return
		var s: float = hud.S()
		var f := get_theme_default_font()
		draw_set_transform(Vector2.ZERO, 0, Vector2(s, s))
		# seta (aberto: para cima; fechado: para baixo) e "Grupo (n)"
		var c := Vector2(23, Y0 + 15)
		draw_circle(c, 15, Color(0.07, 0.06, 0.05, 0.9))
		draw_arc(c, 15, 0, TAU, 32, Color(0.8, 0.65, 0.38), 2.0)
		var d := -1.0 if aberto else 1.0
		draw_colored_polygon(PackedVector2Array([c + Vector2(-7, 3 * d), c + Vector2(7, 3 * d), c + Vector2(0, -5 * d)]), Color(0.95, 0.82, 0.5))
		hud.texto(self, f, Vector2(44, Y0 + 21), "Grupo (%d)" % (os.size() + 1), 14, Color(0.95, 0.85, 0.6))
		if aberto:
			for i in os.size():
				var m: Dictionary = os[i]
				draw_set_transform(Vector2(6, Y0 + 34 + i * 70) * s, 0, Vector2(s, s))
				if _moldura:
					draw_texture_rect(_moldura, Rect2(Vector2.ZERO, Vector2(484, 136) * K), false)
				var r := Rect2(Vector2(213, 82) * K, Vector2(234, 17) * K)
				var frac := clampf(float(m["hp"]) / float(maxi(1, m["hp_max"])), 0, 1)
				if _barra and frac > 0:
					draw_texture_rect_region(_barra, Rect2(r.position, Vector2(r.size.x * frac, r.size.y)), Rect2(0, 0, _barra.get_width() * frac, _barra.get_height()))
				hud.texto(self, f, Vector2(17, 30), "Nv", 9, Color(0.85, 0.8, 0.7), 42, HORIZONTAL_ALIGNMENT_CENTER)
				hud.texto(self, f, Vector2(17, 47), str(int(m["nivel"])), 15, Color(1, 0.9, 0.5), 42, HORIZONTAL_ALIGNMENT_CENTER)
				hud.texto(self, f, Vector2(78, 24), ("* " if m["lider"] else "") + String(m["nome"]), 12, Color(0.75, 1, 0.7), 150)
		draw_set_transform(Vector2.ZERO)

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

# ---------------------------------------------------------------- mini-mapa redondo (moldura do Alfredo)
## minimapa.jpg (blocos do PC juntos, norte em cima, 512 px por bloco de 5120 unidades); toque abre o mapa grande.
## Moldura hud/minimapa.png 464 x 534 a 0.45 (209 x 240) no canto de cima a direita: circulo (233.5, 285) raio 204,
## barra do nome 95..415 x 17..60, quadrado do canal 50..92 x 15..60. Pontos: NPCs (amarelo), jogadores (azul),
## grupo (verde). Monstros nao aparecem (pedido do Alfredo).
class Mapa extends Control:
	var hud
	var tex: Texture2D
	var grande: Texture2D
	var moldura: Texture2D
	var info := {}
	var nome_mapa := ""
	var raio := 700.0                   # unidades do jogo do centro ate a borda
	var aberto := false
	var _dedo := -1
	const K := 0.45
	const ZOOM := [350.0, 500.0, 700.0, 1000.0, 1500.0, 2200.0]
	func _ready():
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_preset(PRESET_FULL_RECT)
		moldura = load("res://telas/arte/hud/minimapa.png") if ResourceLoader.exists("res://telas/arte/hud/minimapa.png") else null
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
	func zoom(passo: int):
		var i := ZOOM.find(raio)
		if i < 0:
			i = 2
		raio = ZOOM[clampi(i + passo, 0, ZOOM.size() - 1)]
		queue_redraw()
	func _canto() -> Vector2:
		return hud.de_direita(4 + 464 * K, 2)
	func _centro() -> Vector2:
		return _canto() + Vector2(233.5, 285) * K * hud.S()
	func _input(e):
		if e is InputEventScreenTouch:
			var dentro: bool = e.position.distance_to(_centro()) < 204 * K * hud.S() or aberto
			if e.pressed and _dedo < 0 and dentro and (aberto or not hud.aberta()):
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
	## pontos: [posicao do jogo (x, y), cor, raio] - NPCs, outros jogadores e o grupo (nunca monstros)
	func _pontos() -> Array:
		var J = hud.Jogo
		var out := []
		for id in hud.mundo.marcas:
			var e = J.entidades.get(id)
			var n = hud.mundo.marcas[id]
			if e == null or n == null or n.has_meta("morto"):
				continue
			if e["tipo"] == 1:
				if n.get_meta("monstro", false):
					continue
				out.append([Vector2(e["pos"].x, e["pos"].y), Color(1, 0.85, 0.2), 3.5])
			else:
				out.append([Vector2(e["pos"].x, e["pos"].y), Color(0.45, 0.75, 1), 3.0])
		for m in J.grupo:
			if m["eid"] != J.eid and int(m["mapa"]) == J.mapa_id:
				out.append([Vector2(m["x"], m["y"]), Color(0.35, 1, 0.4), 4.5])
		return out
	func _draw():
		var J = hud.Jogo
		var f := get_theme_default_font()
		var s: float = hud.S()
		for k in hud.mapa_btns:
			hud.mapa_btns[k].visible = not aberto or k == "mapa"
		if aberto:
			_draw_grande(J, f)
			return
		var c := _centro()
		var r := 206 * K * s
		draw_circle(c, r, Color(0.1, 0.08, 0.06))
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
		var esc := r / raio
		for p in _pontos():
			var d := Vector2(p[0].x - J.pos.x, -(p[0].y - J.pos.y)) * esc
			if d.length() > r - 4 * s:
				continue
			draw_circle(c + d, (p[2] + 1.5) * s, Color.BLACK)
			draw_circle(c + d, p[2] * s, p[1])
		var a2: float = hud.mundo.eu.rotation.y
		var fr := Vector2(sin(a2), cos(a2))
		var la := Vector2(-fr.y, fr.x)
		var pts2 := PackedVector2Array([c + fr * 10 * s, c - fr * 6 * s + la * 6 * s, c - fr * 3 * s, c - fr * 6 * s - la * 6 * s])
		draw_colored_polygon(pts2, Color.WHITE)
		draw_polyline(pts2 + PackedVector2Array([pts2[0]]), Color.BLACK, 1.5)
		var o := _canto()
		if moldura:
			draw_texture_rect(moldura, Rect2(o, Vector2(464, 534) * K * s), false)
		else:
			draw_arc(c, r, 0, TAU, 64, Color(0.75, 0.6, 0.3), 5 * s)
		hud.texto(self, f, o + Vector2(50, 46) * K * s, "C%d" % J.canal, int(11 * s), Color(0.95, 0.85, 0.6), 42 * K * s,
			HORIZONTAL_ALIGNMENT_CENTER)
		hud.texto(self, f, o + Vector2(100, 46) * K * s, "%s  %d, %d" % [nome_mapa.capitalize(), int(J.pos.x), int(J.pos.y)],
			int(11 * s), Color(1, 0.95, 0.8), 310 * K * s, HORIZONTAL_ALIGNMENT_CENTER)
		hud.texto(self, f, o + Vector2(0, 534 * K + 10) * s, "%d FPS" % Engine.get_frames_per_second(), int(9 * s),
			Color(0.8, 0.8, 0.8, 0.8), 464 * K * s, HORIZONTAL_ALIGNMENT_CENTER)
	func _draw_grande(J, f: Font):
		var t := get_viewport_rect().size
		draw_rect(Rect2(Vector2.ZERO, t), Color(0, 0, 0, 0.7))
		var img: Texture2D = grande if grande else tex
		if img == null:
			return
		var lado := minf(t.x, t.y) - 40.0
		var r := Rect2((t.x - lado) * 0.5, (t.y - lado) * 0.5, lado, lado)
		draw_texture_rect(img, r, false)
		for p in _pontos():
			var q: Vector2 = r.position + _uv(p[0].x, p[0].y) * r.size
			if r.has_point(q):
				draw_circle(q, p[2] + 2.5, Color.BLACK)
				draw_circle(q, p[2] + 1, p[1])
		var pp := r.position + _uv(J.pos.x, J.pos.y) * r.size
		draw_circle(pp, 11, Color.BLACK)
		draw_circle(pp, 8, Color(1, 0.2, 0.15))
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

# ---------------------------------------------------------------- janela do personagem (slots do PC)
## Mesmos slots e mesma disposicao da janela do PC (IE_Script Ctrl_SlotCtrl GUI 3152, 305 x 329): coluna da esquerda
## traje, fera, superior, inferior, luvas, botas; duas colunas da direita brincos, aneis, colar/asa, brinco/colar de
## cash, anel de cash, arma/escudo. Silhuetas vazias = as do PC (Main_ui2.dds). Personagem no meio (arraste para girar).
## Os atributos (GERAL, BATALHA, PUBLICO, EXPERIENCIA) ficam na janela do lado (JanelaAtributos).
class JanelaPersonagem extends Janela:
	# [slot do equipamento, imagem vazia, coluna (0 esquerda, 1 e 2 direita), linha]
	const SLOTS := [[10, "traje", 0, 0], [6, "fera", 0, 1], [1, "superior", 0, 2], [2, "inferior", 0, 3], [3, "luvas", 0, 4],
		[4, "botas", 0, 5], [24, "brinco", 1, 0], [25, "brinco", 2, 0], [22, "anel", 1, 1], [23, "anel", 2, 1], [21, "colar", 1, 2],
		[17, "asa", 2, 2], [18, "c_brinco", 1, 3], [19, "c_colar", 2, 3], [20, "c_anel", 1, 4], [7, "arma", 1, 5], [8, "escudo", 2, 5]]
	var _modelo: Node3D
	var _vista: SubViewportContainer
	var _dedo := -1
	var _info: Label
	func _init():
		titulo = "Personagem"
		tam = Vector2(330, 470)
		lado = -1
	func montar():
		var J = hud.Jogo
		_info = Label.new()
		_info.position = Vector2(0, -4)
		_info.size = Vector2(corpo.size.x, 40)
		_info.add_theme_font_size_override("font_size", 14)
		_info.add_theme_color_override("font_color", Color(0.95, 0.88, 0.7))
		corpo.add_child(_info)
		atualizar()
		var fundo_slot: Texture2D = load("res://telas/arte/equip/fundo.png")
		for sl in SLOTS:
			var x: float = 0.0 if sl[2] == 0 else corpo.size.x - 44 - (2 - sl[2]) * 46
			var r := TextureRect.new()
			r.texture = load("res://telas/arte/equip/%s.png" % sl[1])
			r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			r.size = Vector2(44, 44)
			r.position = Vector2(x, 40 + sl[3] * 47)
			r.mouse_filter = MOUSE_FILTER_IGNORE
			if J.equip.has(sl[0]) or J.equip.has(str(sl[0])):
				r.modulate = Color(1.6, 1.35, 0.8)     # tem item: por enquanto acende (icones dos itens: proximo passo)
			corpo.add_child(r)
		# personagem no meio, num mundo 3D proprio
		_vista = SubViewportContainer.new()
		_vista.stretch = true
		_vista.position = Vector2(50, 40)
		_vista.size = Vector2(corpo.size.x - 150, 6 * 47 - 3)
		_vista.mouse_filter = MOUSE_FILTER_IGNORE
		corpo.add_child(_vista)
		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.size = Vector2i(272, 540)
		_vista.add_child(vp)
		var cam := Camera3D.new()
		cam.fov = 30
		cam.position = Vector3(0, 1.0, 4.6)
		vp.add_child(cam)
		cam.look_at_from_position(cam.position, Vector3(0, 0.95, 0))
		var luz := DirectionalLight3D.new()
		luz.rotation = Vector3(-0.6, 0.5, 0)
		vp.add_child(luz)
		var amb := WorldEnvironment.new()
		amb.environment = Environment.new()
		amb.environment.background_mode = Environment.BG_CLEAR_COLOR
		amb.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		amb.environment.ambient_light_color = Color(0.75, 0.72, 0.68)
		amb.environment.ambient_light_energy = 0.9
		vp.add_child(amb)
		if hud.mundo:
			_modelo = hud.mundo._personagem(J.classe, "", Color.WHITE, J.equip)
			var l = _modelo.get_node_or_null("nome")
			if l:
				l.queue_free()
			vp.add_child(_modelo)
		var at := botao("Atributos", 140)
		at.position = Vector2((corpo.size.x - 140) * 0.5, 6 * 47 + 44)
		at.pressed.connect(func(): hud.abrir("atributos"))
		corpo.add_child(at)
	func atualizar():
		if _info:
			var J = hud.Jogo
			_info.text = "Nv %d   %s\n%s" % [J.nivel, J.nome_classe(J.classe), J.nome]
	func _input(e):
		if _vista == null:
			return
		if e is InputEventScreenTouch:
			if e.pressed and _dedo < 0 and _vista.get_global_rect().has_point(e.position):
				_dedo = e.index
				get_viewport().set_input_as_handled()
			elif not e.pressed and e.index == _dedo:
				_dedo = -1
		elif e is InputEventScreenDrag and e.index == _dedo and _modelo:
			_modelo.rotation.y += e.relative.x * 0.012
			get_viewport().set_input_as_handled()

## atributos, como na janela do PC: GERAL (atributos e bonus), BATALHA (08/02 bloco A, e (+A-B) do que vem de fora),
## PUBLICO e EXPERIENCIA
class JanelaAtributos extends Janela:
	var _quadro: Control
	func _init():
		titulo = "Atributos"
		tam = Vector2(390, 470)
		lado = 1
	func montar():
		_quadro = Control.new()
		_quadro.size = corpo.size
		_quadro.mouse_filter = MOUSE_FILTER_IGNORE
		_quadro.draw.connect(_desenhar)
		corpo.add_child(_quadro)
	func atualizar():
		if _quadro:
			_quadro.queue_redraw()
	func _desenhar():
		var J = hud.Jogo
		var st: Dictionary = J.status
		var f := _quadro.get_theme_default_font()
		var y := 0.0
		var larg := _quadro.size.x
		var linhas := []        # [secao] ou [nome, valor, mais] ou [nome, valor, mais, nome2, valor2, mais2]
		var A: Dictionary = st.get("A", {})
		var B: Dictionary = st.get("B", {})
		var at: Array = st.get("atrib", [])
		var am: Array = st.get("atrib_mais", [])
		var v := func(k: String, fmt := "%d") -> String:
			return fmt % A[k] if A.has(k) else "-"
		var m := func(k: String) -> String:
			if not A.has(k) or not B.has(k):
				return ""
			var d: float = A[k] - B[k]
			return "" if absf(d) < 0.05 else ("(+%s)" % (str(int(round(d))) if absf(d) >= 1 else "%.2f" % d))
		var a := func(i: int) -> String:
			return str(at[i]) if i < at.size() else "-"
		var b := func(i: int) -> String:
			return "(+%d)" % am[i] if i < am.size() and am[i] > 0 else ""
		linhas.append(["Geral"])
		linhas.append(["Forca", a.call(0), b.call(0), "Destreza", a.call(1), b.call(1)])
		linhas.append(["Vitalidade", a.call(2), b.call(2), "Inteligencia", a.call(3), b.call(3)])
		linhas.append(["Sabedoria", a.call(4), b.call(4)])
		linhas.append(["Batalha"])
		linhas.append(["Saude", v.call("hp"), m.call("hp"), "ATQ fisico", v.call("atq_fis"), m.call("atq_fis")])
		linhas.append(["Mana", v.call("mp"), m.call("mp"), "Protecao fisica", v.call("def_fis"), m.call("def_fis")])
		linhas.append(["Regen. HP", v.call("reg_hp"), "", "ATQ magico", v.call("atq_mag"), m.call("atq_mag")])
		linhas.append(["Regen. MP", v.call("reg_mp"), "", "Protecao magica", v.call("def_mag"), m.call("def_mag")])
		linhas.append(["Evasao", v.call("evasao", "%.0f"), "", "Chance critico", v.call("crit", "%.1f"), ""])
		linhas.append(["Bloqueio", v.call("bloqueio", "%.0f"), "", "Mult. critico", v.call("mult_crit", "%.1f"), ""])
		linhas.append(["Inverter dano", v.call("reflete"), "", "Vel. ataque", v.call("vel_atq", "%.2f"), ""])
		linhas.append(["Absorcao HP", v.call("absorve_hp"), "", "Vel. invocacao", v.call("vel_hab"), ""])
		linhas.append(["Absorcao MP", v.call("absorve_mp"), ""])
		linhas.append(["Publico"])
		linhas.append(["Conta PK", "-", "", "Reputacao", "-", ""])
		linhas.append(["Experiencia"])
		linhas.append(["%d / %d" % [J.experiencia, J.exp_proximo]])
		for l in linhas:
			if l.size() == 1 and l[0] in ["Geral", "Batalha", "Publico", "Experiencia"]:
				y += 4
				_quadro.draw_rect(Rect2(0, y, larg, 19), Color(0.25, 0.2, 0.12, 0.85))
				hud.texto(_quadro, f, Vector2(6, y + 15), l[0], 14, Color(0.98, 0.85, 0.55))
				y += 22
				continue
			if l.size() == 1:
				hud.texto(_quadro, f, Vector2(0, y + 14), l[0], 13, Color(1, 0.8, 0.45), larg, HORIZONTAL_ALIGNMENT_CENTER)
				y += 18
				continue
			for k in range(0, l.size(), 3):
				var x0 := 4.0 + (k / 3) * larg * 0.5
				hud.texto(_quadro, f, Vector2(x0, y + 13), l[k], 11, Color(0.85, 0.82, 0.75))
				var xv := x0 + larg * 0.27
				hud.texto(_quadro, f, Vector2(xv, y + 13), l[k + 1], 11, Color.WHITE)
				if l[k + 2] != "":
					var wv := f.get_string_size(l[k + 1], HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x
					hud.texto(_quadro, f, Vector2(xv + wv + 3, y + 13), l[k + 2], 9, Color(1, 0.65, 0.3))
			y += 16
		if st.is_empty():
			hud.texto(_quadro, f, Vector2(0, _quadro.size.y - 6), "(o servidor ainda nao mandou os atributos)", 10,
				Color(1, 1, 1, 0.5), larg, HORIZONTAL_ALIGNMENT_CENTER)
