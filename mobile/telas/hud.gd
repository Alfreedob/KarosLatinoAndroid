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
const Itens := preload("res://rede/itens.gd")
const Missoes := preload("res://rede/missoes.gd")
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
var rastreador: Control                # missoes acompanhadas (no maximo 2) embaixo do mini-mapa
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
	["lojacash", 504, "Loja"], ["anuncios", 572, "Anuncios"], ["comunidade", 640, "Comunidade"]]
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
	rastreador = Rastreador.new()
	rastreador.hud = self
	add_child(rastreador)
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
	# Assistente Karos: tocar liga/desliga; segurar (ou o primeiro toque, sem configuracao) abre a configuracao
	auto_btn.segurar = true
	auto_btn.apertou.connect(func():
		if not Jogo._cfg.has_section_key("bot", Jogo.nome) and not Jogo.bot_ligado:
			abrir("bot")
			mundo.aviso_rapido("Configure o Assistente Karos e toque em Começar. (Segure o AUTO para abrir esta janela.)")
			return
		mundo.bot_ligar(not Jogo.bot_ligado)
		mundo.aviso_rapido("Assistente Karos ligado." if Jogo.bot_ligado else "Assistente Karos desligado."))
	auto_btn.segurou.connect(func(): abrir("bot"))
	add_child(auto_btn)
	Jogo.bot_mudou.connect(bot_estado)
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
	Jogo.recebeu_item.connect(func(it, q):
		_sistema("Recebeu: %s%s" % [Itens.info(it)["nome"], (" (%d)" % q) if q > 1 else ""]))
	Jogo.grupo_mudou.connect(func(): grupo_hud.queue_redraw())
	Jogo.convite.connect(_convite)
	Jogo.amigos_mudaram.connect(func(): _atualizar_janela("amigos"))
	Jogo.guilda_mudou.connect(func(): _atualizar_janela("guilda"))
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
	match nome:
		"cartas":
			# como no PC: o aviso so avisa; as cartas sao lidas na Caixa de correio. Tocar apaga o "!"
			if Jogo.cartas_novas > 0:
				mundo.aviso_rapido("Voce tem %d carta(s) nova(s): leia na Caixa de correio da cidade." % Jogo.cartas_novas)
			else:
				mundo.aviso_rapido("Nenhuma carta nova.")
			Jogo.cartas_novas = 0
			_alertas()
		"gacha":
			abrir("gacha")
		"comunidade":
			abrir("comunidade")
		_:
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

# ---------------------------------------------------------------- acoes com itens (toque duplo, arrastar)
var _arrasto: Control
var _arr_v := {}
var _arr_de := ""

## entrada da grade do inventario -> registro do inventario (contêiner e casa de verdade)
func de_grade(v: Dictionary) -> Dictionary:
	var w := v.duplicate()
	if v.has("c0"):
		w["c"] = v["c0"]
		w["s"] = v["s0"]
	return w

func bot_estado():
	auto_btn.aceso = Jogo.bot_ligado
	auto_btn.queue_redraw()
	_atualizar_janela("bot")

func confirmar(texto: String, ok: Callable, nao := Callable()):
	if janelas.has("confirma"):
		fechar("confirma")
	abrir("confirma", {"texto": texto, "ok": ok, "nao": nao})

## caixa de texto como a do PC (CGuiFriendAdd / CGuiBlockListAdd: explicacao, campo, Confirmar / Cancelar)
func pedir_texto(titulo: String, explica: String, ok: Callable, inicial := "", maximo := 16):
	if janelas.has("texto"):
		fechar("texto")
	abrir("texto", {"titulo": titulo, "texto": explica, "ok": ok, "ini": inicial, "max": maximo})

func _atualizar_janela(n: String):
	if janelas.has(n):
		janelas[n].atualizar()

## convites que chegam: esquadrao 03/03, amizade 03/0c, guilda 0c/04 -> Sim / Nao
func _convite(tipo: String, d: Dictionary):
	match tipo:
		"grupo":
			confirmar(String(d["texto"]), func(): Jogo.grupo_responder(d, true), func(): Jogo.grupo_responder(d, false))
		"amigo":
			confirmar(String(d["texto"]), func(): Jogo.amigo_responder(d, true), func(): Jogo.amigo_responder(d, false))
		"guilda":
			confirmar(String(d["texto"]), func(): Jogo.guilda_responder(true), func(): Jogo.guilda_responder(false))
		"dissolver":
			confirmar("Dissolver a guilda? Isto não pode ser desfeito.", func(): Jogo.guilda_dissolver())

func perguntar_qtd(texto: String, maximo: int, preco: int, ok: Callable):
	abrir("qtd", {"texto": texto, "max": maximo, "preco": preco, "ini": maximo if preco == 0 else 1, "ok": ok})

## dois toques no item do inventario: com loja aberta vende, com cofre aberto guarda; senao veste / usa
func acao_dupla(v: Dictionary, direto := false):
	var w := de_grade(v)
	var it := int(w["item"])
	if not direto and janelas.has("loja"):
		vender(w)
	elif not direto and janelas.has("armazem"):
		guardar(w)
	elif Itens.vestivel(it):
		Jogo.vestir(int(w["c"]), int(w["s"]), it)
	else:
		Jogo.usar_item(int(w["c"]), int(w["s"]), it)

## vender: proibido avisa; mais de 1 pergunta quantos; item raro pede confirmacao; comum vende direto
func vender(v: Dictionary):
	var w := de_grade(v)
	var it := int(w["item"])
	var rec: PackedByteArray = w.get("rec", PackedByteArray())
	if not janelas.has("loja"):
		return
	if Itens.proibido(it, rec)["venda"]:
		mundo.aviso_rapido("Este item nao pode ser vendido.")
		return
	var vend := int(janelas["loja"].dados.get("eid", 0))
	var q := int(w.get("qtd", 1))
	var preco := int(Itens.info(it).get("venda", 0))
	var nm: String = Itens.info(it)["nome"]
	var faz := func(n): Jogo.vender(int(w["c"]), int(w["s"]), it, vend, n)
	if q > 1:
		perguntar_qtd("Vender quantos %s?" % nm, q, preco, faz)
	elif Itens.raro(it, rec):
		# texto do PC (string 20348): "Vender este artigo?"
		confirmar("[color=#e080ff]%s[/color]\n\nVender este artigo?   (%s de ouro)" % [nm, JanelaInventario._milhar(preco)],
			func(): faz.call(1))
	else:
		faz.call(1)

func guardar(v: Dictionary):
	var w := de_grade(v)
	var it := int(w["item"])
	if not janelas.has("armazem"):
		return
	if Itens.proibido(it, w.get("rec", PackedByteArray()))["armazem"]:
		mundo.aviso_rapido("Este item nao pode ir para o cofre.")
		return
	var casa: int = janelas["armazem"].casa_livre()
	var q := int(w.get("qtd", 1))
	var faz := func(n): Jogo.armazem_guardar(int(w["c"]), int(w["s"]), it, n, casa)
	if q > 1:
		perguntar_qtd("Guardar quantos %s?" % Itens.info(it)["nome"], q, 0, faz)
	else:
		faz.call(1)

func comprar(vendedor: int, it: int, preco: int):
	var pilha := int(Itens.info(it).get("pilha", 1))
	var cabe := Jogo.ouro() / maxi(1, preco) if preco > 0 else pilha
	if cabe < 1:
		mundo.aviso_rapido("Ouro insuficiente.")
		return
	if pilha > 1:
		perguntar_qtd("Comprar quantos %s?" % Itens.info(it)["nome"], mini(pilha, cabe), preco, func(n): Jogo.comprar(vendedor, it, n))
	else:
		Jogo.comprar(vendedor, it, 1)

func arrastar(v: Dictionary, de: String):
	_arr_v = v
	_arr_de = de
	if _arrasto == null:
		_arrasto = Arrasto.new()
		_arrasto.hud = self
		add_child(_arrasto)
	move_child(_arrasto, -1)
	_arrasto.item = int(v.get("item", 0))
	_arrasto.hab = int(v.get("hab", 0))
	_arrasto.queue_redraw()

func arrasto_em(_p: Vector2):
	if _arrasto:
		_arrasto.queue_redraw()

func _sobre(nome: String, p: Vector2) -> bool:
	return janelas.has(nome) and janelas[nome].get_global_rect().has_point(p)

## soltou o item arrastado: decide pelo lugar
func soltar(p: Vector2):
	if _arrasto:
		_arrasto.item = 0
		_arrasto.hab = 0
		_arrasto.queue_redraw()
	var v := _arr_v
	_arr_v = {}
	if v.is_empty():
		return
	if _arr_de == "habilidades":
		# habilidade no atalho: [id, 9, 0] como o PC (sacola 9 = habilidade)
		for i in 9:
			if p.distance_to(atalhos._centro(i)) < Atalhos.R * S():
				Jogo.atalho_por(atalhos.barra * 12 + i, int(v["hab"]), 9, 0)
				return
		return
	if _arr_de == "armazem":
		if _sobre("inventario", p):
			Jogo.armazem_tirar(int(v["s"]))
		return
	if _arr_de != "inventario":
		return
	var w := de_grade(v)
	var it := int(w["item"])
	for i in 9:
		if p.distance_to(atalhos._centro(i)) < Atalhos.R * S():
			Jogo.atalho_por(atalhos.barra * 12 + i, it, int(w["c"]), int(w["s"]))
			return
	if _sobre("personagem", p):
		if Itens.vestivel(it):
			Jogo.vestir(int(w["c"]), int(w["s"]), it)
		else:
			mundo.aviso_rapido("Este item nao se veste.")
	elif _sobre("loja", p):
		vender(w)
	elif _sobre("armazem", p):
		guardar(w)
	elif _sobre("inventario", p):
		pass
	elif not aberta_em(p):
		if Itens.proibido(it, w.get("rec", PackedByteArray()))["trofeu"]:
			mundo.aviso_rapido("Este item nao pode ser jogado fora.")
		else:
			confirmar("Jogar fora %s?" % Itens.info(it)["nome"], func(): Jogo.jogar_fora(int(w["c"]), int(w["s"]), it))

func aberta_em(p: Vector2) -> bool:
	for j in janelas.values():
		if j.get_global_rect().has_point(p):
			return true
	return false

func nome_npc(npc: int) -> String:
	var n: String = mundo._nome_npc(npc) if mundo else ""
	return n if n != "" else "NPC %d" % npc

## tocou num NPC e chegou perto: abre a conversa
func abrir_npc(id: int):
	var e = Jogo.entidades.get(id)
	if e == null:
		return
	for k in ["loja", "armazem", "npc"]:
		fechar(k)
	abrir("npc", {"npc": int(e.get("npc", 0)), "eid": int(e.get("eid", id))})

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
func abrir(nome: String, dados := {}):
	if janelas.has(nome):
		fechar(nome)
		if dados.is_empty():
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
		"missoes":
			j = JanelaMissoes.new()
		"gacha":
			j = JanelaGacha.new()
		"npc":
			j = JanelaNpc.new()
		"loja":
			j = JanelaLoja.new()
		"armazem":
			j = JanelaArmazem.new()
		"artesanato":
			j = JanelaArtesanato.new()
		"comunidade":
			j = JanelaComunidade.new()
		"amigos":
			j = JanelaAmigos.new()
		"guilda":
			j = JanelaGuilda.new()
		"aluno":
			j = JanelaAluno.new()
		"procurar":
			j = JanelaProcurar.new()
		"bloqueados":
			j = JanelaBloqueados.new()
		"texto":
			j = JanelaTexto.new()
		"correio":
			j = JanelaCorreio.new()
		"teleporte":
			j = JanelaTeleporte.new()
		"troca":
			j = JanelaTroca.new()
		"flores":
			j = JanelaFlores.new()
		"classe":
			j = JanelaClasse.new()
		"slots":
			j = JanelaSlots.new()
		"habilidades":
			j = JanelaHabilidades.new()
		"bot":
			j = JanelaBot.new()
		"pessoa":
			j = JanelaPessoa.new()
		"item":
			j = JanelaItem.new()
		"qtd":
			j = JanelaQtd.new()
		"confirma":
			j = JanelaConfirma.new()
		_:
			mundo.aviso_rapido(nome + ": em breve.")
			return
	j.hud = self
	j.nome = nome
	j.dados = dados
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
	var dados := {}                     # o que abriu a janela (NPC, item...)
	var fundo: NinePatchRect
	var tl: Label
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
		tl = Label.new()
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
		tl.text = titulo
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
		# amarela: Fletta (08/01 +51 de +55); verde: moral PK/heroi - no PC ela nao enche
		_barra("amarela", float(J.fletta[0]) / maxf(1, J.fletta[1]), "", f)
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
	## marcas de missao: "!" NPC com missao para pegar, "?" NPC para entregar, "o" onde fazer (monstros do objetivo)
	var _marcas_cache := []
	var _marcas_t := 0
	func _marcas() -> Array:
		var agora := Time.get_ticks_msec()
		if agora - _marcas_t < 1000:
			return _marcas_cache
		_marcas_t = agora
		var J = hud.Jogo
		var M = hud.Missoes
		var mp: Dictionary = M.mapa(nome_mapa)
		var out := []
		var entregar := {}
		var alvos := {}
		for q in J.missoes:
			var m: Dictionary = M.dados(q)
			if M.pronta(q, J.missoes[q]):
				entregar[int(m.get("f", 0))] = true
			else:
				for ob in m.get("o", []):
					var b := int(ob[0])
					if int(J.missoes[q][b]) >= int(ob[3]):
						continue
					if int(ob[1]) == 1:
						alvos[str(int(ob[2]))] = true
					elif int(ob[1]) == 3 and int(ob[4]) > 0:
						alvos[str(int(ob[4]))] = true
					elif int(ob[1]) in [8, 9]:
						entregar[int(ob[2]) if int(ob[1]) == 8 else int(ob[4])] = true
		for n in mp.get("npc", []):
			var id := int(n[0])
			if entregar.has(id):
				out.append([Vector2(n[1], n[2]), "?"])
			elif not M.disponiveis(id, J.nivel, J.missoes, J.missoes_feitas).is_empty():
				out.append([Vector2(n[1], n[2]), "!"])
		var mobs: Dictionary = mp.get("mob", {})
		for k in alvos:
			if mobs.has(k):
				out.append([Vector2(mobs[k][0], mobs[k][1]), "o"])
		_marcas_cache = out
		return out
	func _marca(c: Vector2, t: String, r: float, f: Font):
		if t == "o":
			draw_arc(c, r * 1.6, 0, TAU, 24, Color(1, 0.3, 0.2, 0.9), maxf(2, r * 0.35))
			draw_circle(c, r * 0.5, Color(1, 0.3, 0.2, 0.8))
			return
		var cor := Color(1, 0.85, 0.15) if t == "!" else Color(0.4, 1, 0.4)
		draw_circle(c, r + 1.5, Color.BLACK)
		draw_circle(c, r, cor)
		hud.texto(self, f, c + Vector2(-r, r * 0.6), t, int(r * 1.7), Color(0.15, 0.1, 0), r * 2, HORIZONTAL_ALIGNMENT_CENTER)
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
		for mk in _marcas():
			var d2 := Vector2(mk[0].x - J.pos.x, -(mk[0].y - J.pos.y)) * esc
			if d2.length() > r - 6 * s:
				d2 = d2.normalized() * (r - 6 * s)      # fora do alcance: fica na borda, apontando
			_marca(c + d2, mk[1], 6.5 * s, f)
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
		hud.texto(self, f, o + Vector2(100, 46) * K * s, "%s  %d, %d" % [String(J.NOMES_MAPA.get(J.mapa_id, nome_mapa.capitalize())), int(J.pos.x), int(J.pos.y)],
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
		for n in hud.Missoes.mapa(nome_mapa).get("npc", []):
			var qn: Vector2 = r.position + _uv(n[1], n[2]) * r.size
			if r.has_point(qn):
				draw_circle(qn, 4, Color.BLACK)
				draw_circle(qn, 3, Color(1, 0.85, 0.2))
		for p in _pontos():
			var q: Vector2 = r.position + _uv(p[0].x, p[0].y) * r.size
			if r.has_point(q):
				draw_circle(q, p[2] + 2.5, Color.BLACK)
				draw_circle(q, p[2] + 1, p[1])
		for mk in _marcas():
			var qm: Vector2 = r.position + _uv(mk[0].x, mk[0].y) * r.size
			if r.has_point(qm):
				_marca(qm, mk[1], 10, f)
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
				# atalho do PC = [id, sacola, casa]: sacola 1..4 = item (icone e quantidade); 9/10/11/0x31 = habilidade
				if int(at[k][1]) >= 1 and int(at[k][1]) <= 4:
					var ic: Texture2D = hud.Itens.icone(int(at[k][0]))
					if ic:
						draw_texture_rect(ic, Rect2(c - Vector2(r, r) * 0.62, Vector2(r, r) * 1.24), false)
					var n: int = hud.Jogo.contar_item(int(at[k][0]))
					hud.texto(self, f, c + Vector2(-r * 0.7, r * 0.62), str(n), int(12 * s), Color.WHITE if n > 0 else Color(1, 0.4, 0.3),
						r * 1.4, HORIZONTAL_ALIGNMENT_RIGHT)
				else:
					var hi: Texture2D = hud.Missoes.hab_icone(int(at[k][0]))
					if hi:
						draw_texture_rect(hi, Rect2(c - Vector2(r, r) * 0.62, Vector2(r, r) * 1.24), false)
					else:
						hud.texto(self, f, c + Vector2(-r, 5 * s), "Hab.", int(13 * s), Color(1, 0.95, 0.8), r * 2, HORIZONTAL_ALIGNMENT_CENTER)
			hud.texto(self, f, c + Vector2(-r * 0.55, -r * 0.35), ("" if barra == 0 else "A") + str(i + 1), int(12 * s), Color(1, 1, 1, 0.75))

# ---------------------------------------------------------------- janela do personagem (slots do PC)
## Mesmos slots e mesma disposicao da janela do PC (IE_Script Ctrl_SlotCtrl GUI 3152/3157), silhuetas vazias = as do PC
## (Main_ui2.dds). Aba "Equip.": traje, fera, superior, inferior, luvas, botas | brincos, aneis, colar/asa, cash, arma/escudo.
## Aba "Forma" (GUI 3158, itens de cash): peito 26, calca 27, luvas 28, botas 29, asa 30, arma de evento 31, e os
## botoes "Mostrar fato" / "Mostrar armas" como no PC. Personagem no meio (arraste para girar). Tocar no item: detalhe.
class JanelaPersonagem extends Janela:
	# [slot do equipamento, imagem vazia, coluna (0 esquerda, 1 e 2 direita), linha]
	const SLOTS := [[10, "traje", 0, 0], [6, "fera", 0, 1], [1, "superior", 0, 2], [2, "inferior", 0, 3], [3, "luvas", 0, 4],
		[4, "botas", 0, 5], [24, "brinco", 1, 0], [25, "brinco", 2, 0], [22, "anel", 1, 1], [23, "anel", 2, 1], [21, "colar", 1, 2],
		[17, "asa", 2, 2], [18, "c_brinco", 1, 3], [19, "c_colar", 2, 3], [20, "c_anel", 1, 4], [7, "arma", 1, 5], [8, "escudo", 2, 5]]
	const FORMA := [[26, "superior", 0, 1], [27, "inferior", 0, 2], [28, "luvas", 0, 3], [29, "botas", 0, 4], [30, "asa", 2, 3],
		[31, "arma", 2, 4]]
	static var mostrar_fato := true
	static var mostrar_armas := true
	var _modelo: Node3D
	var _vista: SubViewportContainer
	var _dedo := -1
	var _info: Label
	var _slots: Control
	var _aba := 0
	var _abas := []
	var _togs := []
	func _init():
		titulo = "Personagem"
		tam = Vector2(330, 490)
		lado = -1
	func montar():
		var J = hud.Jogo
		_info = Label.new()
		_info.position = Vector2(0, -4)
		_info.size = Vector2(corpo.size.x, 40)
		_info.add_theme_font_size_override("font_size", 14)
		_info.add_theme_color_override("font_color", Color(0.95, 0.88, 0.7))
		corpo.add_child(_info)
		var h := HBoxContainer.new()
		h.position = Vector2(0, 36)
		h.add_theme_constant_override("separation", 4)
		corpo.add_child(h)
		for t in [[0, "Equip."], [1, "Forma"]]:
			var bt := botao(t[1], 90)
			bt.custom_minimum_size = Vector2(90, 28)
			bt.add_theme_font_size_override("font_size", 14)
			bt.toggle_mode = true
			bt.pressed.connect(func(): _ir(t[0]))
			h.add_child(bt)
			_abas.append(bt)
		# personagem no meio, num mundo 3D proprio
		_vista = SubViewportContainer.new()
		_vista.stretch = true
		_vista.position = Vector2(50, 70)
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
		_slots = Control.new()
		_slots.size = corpo.size
		_slots.mouse_filter = MOUSE_FILTER_IGNORE
		corpo.add_child(_slots)
		for t in [["Mostrar fato", true], ["Mostrar armas", false]]:
			var bt := botao(t[0], 134)
			bt.custom_minimum_size = Vector2(134, 26)
			bt.add_theme_font_size_override("font_size", 13)
			bt.toggle_mode = true
			bt.button_pressed = mostrar_fato if t[1] else mostrar_armas
			bt.position = Vector2(corpo.size.x - 134, 72 + _togs.size() * 30)
			bt.toggled.connect(func(on):
				if t[1]:
					mostrar_fato = on
				else:
					mostrar_armas = on
				hud.mundo.aviso_rapido("%s: %s" % [t[0], "sim" if on else "nao"]))
			corpo.add_child(bt)
			_togs.append(bt)
		var at := botao("Atributos", 140)
		at.position = Vector2((corpo.size.x - 140) * 0.5, 6 * 47 + 76)
		at.pressed.connect(func(): hud.abrir("atributos"))
		corpo.add_child(at)
		J.inventario_mudou.connect(atualizar)
		_ir(0)
	func _ir(a: int):
		_aba = a
		for i in _abas.size():
			_abas[i].button_pressed = i == a
		for t in _togs:
			t.visible = a == 1
		atualizar()
	func atualizar():
		if _info == null:
			return
		var J = hud.Jogo
		_info.text = "Nv %d   %s\n%s" % [J.nivel, J.nome_classe(J.classe), J.nome]
		for c in _slots.get_children():
			c.queue_free()
		for sl in (SLOTS if _aba == 0 else FORMA):
			var x: float = 0.0 if sl[2] == 0 else corpo.size.x - 44 - (2 - sl[2]) * 46
			var it: int = int(J.equip.get(sl[0], 0))
			var b := TextureButton.new()
			b.ignore_texture_size = true
			b.stretch_mode = TextureButton.STRETCH_SCALE
			b.texture_normal = load("res://telas/arte/equip/%s.png" % sl[1])
			b.size = Vector2(44, 44)
			b.position = Vector2(x, 70 + sl[3] * 47)
			b.focus_mode = FOCUS_NONE
			if it:
				var ic := TextureRect.new()
				ic.texture = hud.Itens.icone(it)
				ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				ic.position = Vector2(5, 5)
				ic.size = Vector2(34, 34)
				ic.mouse_filter = MOUSE_FILTER_IGNORE
				b.add_child(ic)
				var slot: int = sl[0]
				b.pressed.connect(func(): hud.abrir("item", {"item": it, "qtd": 1, "c": 0, "s": slot, "vestido": true}))
			_slots.add_child(b)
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
		linhas.append(["Fletta", str(J.fletta[2]), "", "Absorcao MP", v.call("absorve_mp"), ""])
		linhas.append(["Publico"])
		linhas.append(["Conta PK", str(J.conta_pk), "", "Reputacao", "-", ""])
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

# ---------------------------------------------------------------- missoes
## Lista das missoes ativas (09/02) a esquerda e o detalhe a direita: objetivo com progresso, Acompanhar (no maximo 2
## ao lado do mini-mapa) e Desistir (09/05). Pegar e entregar e no NPC, como no PC.
class JanelaMissoes extends Janela:
	var _lista: ItemList
	var _det: RichTextLabel
	var _acomp: Button
	var _ids := []
	func _init():
		titulo = "Missoes"
		tam = Vector2(700, 440)
	func montar():
		_lista = ItemList.new()
		_lista.size = Vector2(250, corpo.size.y)
		_lista.add_theme_font_size_override("font_size", 14)
		_lista.item_selected.connect(func(i): _mostrar())
		corpo.add_child(_lista)
		_det = RichTextLabel.new()
		_det.bbcode_enabled = true
		_det.position = Vector2(262, 0)
		_det.size = Vector2(corpo.size.x - 262, corpo.size.y - 50)
		_det.add_theme_font_size_override("normal_font_size", 14)
		corpo.add_child(_det)
		var h := HBoxContainer.new()
		h.position = Vector2(262, corpo.size.y - 42)
		h.add_theme_constant_override("separation", 8)
		corpo.add_child(h)
		_acomp = botao("Acompanhar", 150)
		_acomp.toggle_mode = true
		_acomp.toggled.connect(_acompanhar)
		h.add_child(_acomp)
		var dz := botao("Desistir", 120)
		dz.pressed.connect(func():
			var q := _sel()
			if q > 0:
				hud.Jogo.missao_desistir(q))
		h.add_child(dz)
		hud.Jogo.missoes_mudaram.connect(atualizar)
		atualizar()
	func _sel() -> int:
		var s := _lista.get_selected_items()
		return _ids[s[0]] if not s.is_empty() and s[0] < _ids.size() else -1
	func atualizar():
		if _lista == null:
			return
		var q0 := _sel()
		_lista.clear()
		_ids = []
		for q in hud.Jogo.missoes:
			var m: Dictionary = hud.Missoes.dados(q)
			var pr: bool = hud.Missoes.pronta(q, hud.Jogo.missoes[q])
			_lista.add_item(("(pronta) " if pr else "") + String(m.get("t", "Missao %d" % q)))
			_ids.append(q)
		if _ids.is_empty():
			_det.text = "[color=#bbbbbb]Nenhuma missao ativa. Fale com os NPCs que tem [color=#ffd040]![/color] no mapa.[/color]"
			return
		var i := maxi(0, _ids.find(q0))
		_lista.select(i)
		_mostrar()
	func _mostrar():
		var q := _sel()
		if q < 0:
			return
		var m: Dictionary = hud.Missoes.dados(q)
		var pr: Array = hud.Jogo.missoes.get(q, [])
		var t := "[color=#ffd890][b]%s[/b][/color]\n\n" % m.get("t", "")
		t += "[color=#ffcc66]Objetivo:[/color] %s\n" % m.get("g", "")
		t += "[color=#aaffaa]%s[/color]\n\n" % hud.Missoes.linha(q, pr, hud.nome_npc)
		if hud.Missoes.pronta(q, pr):
			t += "[color=#80ff80]Pronta: volte a %s para entregar.[/color]\n\n" % hud.nome_npc(int(m.get("f", 0)))
		t += "[color=#cccccc]%s[/color]" % m.get("d", "")
		if int(m.get("x", 0)) > 0:
			t += "\n\n[color=#ffd890]Recompensa:[/color] %s de experiencia" % JanelaInventario._milhar(int(m["x"]))
		_det.text = t
		_acomp.set_pressed_no_signal(q in hud.Jogo.acompanhar)
	func _acompanhar(on: bool):
		var q := _sel()
		if q < 0:
			return
		var a: Array = hud.Jogo.acompanhar
		if on and not q in a:
			if a.size() >= 2:
				a.pop_front()
			a.append(q)
		elif not on:
			a.erase(q)
		hud.Jogo.missoes_mudaram.emit()

## missoes acompanhadas (no maximo 2) do lado direito, embaixo do mini-mapa; tocar abre a janela de missoes
class Rastreador extends Control:
	var hud
	var _dedo := -1
	func _ready():
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_preset(PRESET_FULL_RECT)
	func _caixa() -> Rect2:
		var s: float = hud.S()
		var n: int = mini(2, hud.Jogo.acompanhar.size())
		return Rect2(hud.de_direita(270, 266), Vector2(266, 8 + n * 52) * s)
	func _input(e):
		if e is InputEventScreenTouch and not hud.aberta() and not hud.Jogo.acompanhar.is_empty():
			if e.pressed and _dedo < 0 and _caixa().has_point(e.position):
				_dedo = e.index
				get_viewport().set_input_as_handled()
			elif not e.pressed and e.index == _dedo:
				_dedo = -1
				get_viewport().set_input_as_handled()
				hud.abrir("missoes")
	func _process(_d):
		queue_redraw()
	func _draw():
		var J = hud.Jogo
		if J.acompanhar.is_empty():
			return
		var s: float = hud.S()
		var f := get_theme_default_font()
		var r := _caixa()
		draw_rect(r, Color(0, 0, 0, 0.45))
		draw_rect(r, Color(0.6, 0.48, 0.28, 0.7), false, 1.5)
		var y := r.position.y + 4 * s
		for q in J.acompanhar.slice(0, 2):
			if not J.missoes.has(q):
				continue
			var m: Dictionary = hud.Missoes.dados(q)
			var pr: Array = J.missoes[q]
			var pronta: bool = hud.Missoes.pronta(q, pr)
			hud.texto(self, f, Vector2(r.position.x + 6 * s, y + 16 * s), String(m.get("t", "")), int(13 * s),
				Color(0.5, 1, 0.5) if pronta else Color(1, 0.85, 0.45), r.size.x - 12 * s)
			var l: String = ("Entregar a " + hud.nome_npc(int(m.get("f", 0)))) if pronta else hud.Missoes.linha(q, pr, hud.nome_npc)
			hud.texto(self, f, Vector2(r.position.x + 10 * s, y + 36 * s), l, int(11 * s), Color(0.9, 0.9, 0.9), r.size.x - 16 * s)
			y += 52 * s

# ---------------------------------------------------------------- gacha (15/02, 15/03, 15/04)
## O PC tem 4 maquinas iguais por tipo; no celular fica 1. Os 3 tipos (abas) com o preco em moedas do servidor
## (data/gacha.json: 2, 8 e 4 moedas). Moedas = itens da categoria 69 no inventario.
class JanelaGacha extends Janela:
	var grade: Grade
	var aba := 0
	var _abas: HBoxContainer
	var _info: Label
	var _res: Label
	var _girar: Button
	func _init():
		titulo = "Gacha"
		tam = Vector2(560, 480)
	func montar():
		_abas = HBoxContainer.new()
		_abas.add_theme_constant_override("separation", 6)
		corpo.add_child(_abas)
		grade = Grade.new()
		grade.hud = hud
		grade.position = Vector2(0, 40)
		grade.colunas = 10
		grade.linhas = 4
		grade.lado_casa = 51
		grade.capacidade = 40
		grade.tocou.connect(func(v): hud.abrir("item", {"item": v["item"], "qtd": v["qtd"], "so_ver": true}))
		corpo.add_child(grade)
		_info = Label.new()
		_info.position = Vector2(0, 40 + 4 * 51 + 6)
		_info.size = Vector2(corpo.size.x, 26)
		_info.add_theme_font_size_override("font_size", 16)
		_info.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
		corpo.add_child(_info)
		_res = Label.new()
		_res.position = Vector2(0, 40 + 4 * 51 + 36)
		_res.size = Vector2(corpo.size.x, 50)
		_res.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_res.add_theme_font_size_override("font_size", 16)
		corpo.add_child(_res)
		_girar = botao("Girar", 180)
		_girar.position = Vector2((corpo.size.x - 180) * 0.5, corpo.size.y - 44)
		_girar.pressed.connect(_gira)
		corpo.add_child(_girar)
		hud.Jogo.gacha_mudou.connect(atualizar)
		hud.Jogo.inventario_mudou.connect(atualizar)
		hud.Jogo.gacha_premio.connect(func(it, q):
			_res.text = "Voce ganhou: %s%s" % [hud.Itens.info(it)["nome"], (" x%d" % q) if q > 1 else ""]
			_res.add_theme_color_override("font_color", Color(0.5, 1, 0.5)))
		hud.Jogo.gacha_lista()
		atualizar()
	func _maq() -> Dictionary:
		var g: Array = hud.Jogo.gacha
		return g[aba] if aba < g.size() else {}
	func atualizar():
		if grade == null:
			return
		var g: Array = hud.Jogo.gacha
		if _abas.get_child_count() != g.size():
			for c in _abas.get_children():
				c.queue_free()
			for i in g.size():
				var bt := botao("Maquina %d" % (i + 1), 130)
				bt.toggle_mode = true
				bt.pressed.connect(func(): _ir(i))
				_abas.add_child(bt)
			if not g.is_empty():
				_ir(aba)
		for i in _abas.get_child_count():
			_abas.get_child(i).set_pressed_no_signal(i == aba)
		var m := _maq()
		var lst := []
		for p in hud.Jogo.gacha_premios.get(int(m.get("m", -1)), []):
			lst.append({"item": p[0], "qtd": p[1], "raro": p[3] != 0})
		grade.itens = lst
		grade.vazio = "Carregando premios..." if not m.is_empty() else "Nenhuma maquina no servidor."
		grade.queue_redraw()
		var md: Array = hud.Jogo.moedas()
		_info.text = "Moedas necessarias: %d      Moedas disponiveis: %d" % [int(m.get("custo", 0)), md[0]]
		_girar.disabled = m.is_empty() or md[0] < int(m.get("custo", 1))
	func _ir(i: int):
		aba = i
		var m := _maq()
		if not m.is_empty() and not hud.Jogo.gacha_premios.has(int(m["m"])):
			hud.Jogo.gacha_ver(int(m["m"]))
		_res.text = ""
		atualizar()
	func _gira():
		var m := _maq()
		var md: Array = hud.Jogo.moedas()
		if m.is_empty() or md[1] < 0:
			return
		_res.text = "Girando..."
		_res.add_theme_color_override("font_color", Color.WHITE)
		hud.Jogo.gacha_girar(int(m["m"]), md[1], md[2])

# ---------------------------------------------------------------- grade de casas (inventario, cofre, gacha)
## itens: [{item, qtd, s?}]; por_casa = usa "s" como numero da casa. Toque: tocou (detalhe). Dois toques: duplo
## (acao direta). Arrastar: o icone segue o dedo e, ao soltar, o hud decide (vestir, vender, guardar, atalho...).
class Grade extends Control:
	signal tocou(v: Dictionary)
	signal duplo(v: Dictionary)
	var hud
	var origem := ""                    # "inventario", "armazem", "gacha" (de onde vem o arrasto)
	var itens := []
	var colunas := 8
	var linhas := 7
	var lado_casa := 48.0
	var capacidade := 56
	var desde := 0                      # primeira casa mostrada (paginas do inventario)
	var por_casa := false
	var vazio := ""
	var arrasta := true
	var so_ativas := false              # cofre: nao desenha casa alem da capacidade
	var rolavel := false                # cofre: arrastar o dedo para cima/baixo rola as linhas
	var rolagem := 0
	var _rolando := false
	var _casa: Texture2D
	var _ini := Vector2.ZERO
	var _seg: Dictionary = {}
	var _arrastando := false
	var _ult := -1
	var _ult_t := 0
	func _ready():
		mouse_filter = MOUSE_FILTER_STOP
		size = Vector2(colunas, linhas) * lado_casa
		_casa = hud.imagem("casa")
	func _mapa() -> Dictionary:
		var m := {}
		for i in itens.size():
			var v: Dictionary = itens[i]
			m[int(v.get("s", i)) if por_casa else i] = v
		return m
	func _casa_em(p: Vector2) -> int:
		return desde + (int(p.y / lado_casa) + rolagem) * colunas + int(p.x / lado_casa)
	func _max_rolagem() -> int:
		return maxi(0, ceili(capacidade / float(colunas)) - linhas)
	func _gui_input(e):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_ini = e.position
				_seg = _mapa().get(_casa_em(e.position), {})
				_arrastando = false
				_rolando = false
			else:
				if _rolando:
					_rolando = false
				elif _arrastando:
					hud.soltar(get_global_mouse_position())
				elif e.position.distance_to(_ini) < 14 and not _seg.is_empty():
					var k := _casa_em(e.position)
					var agora := Time.get_ticks_msec()
					if k == _ult and agora - _ult_t < 380:
						_ult = -1
						duplo.emit(_seg)
					else:
						_ult = k
						_ult_t = agora
						tocou.emit(_seg)
				_seg = {}
				_arrastando = false
			accept_event()
		elif e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			var dd: Vector2 = e.position - _ini
			if rolavel and not _arrastando and (_rolando or (absf(dd.y) > 14 and absf(dd.y) > absf(dd.x) * 1.3)) and _max_rolagem() > 0:
				_rolando = true
				if absf(dd.y) >= lado_casa * 0.6:
					rolagem = clampi(rolagem + (-1 if dd.y > 0 else 1), 0, _max_rolagem())
					_ini = e.position
					queue_redraw()
				accept_event()
				return
			if not _arrastando and arrasta and not _seg.is_empty() and e.position.distance_to(_ini) > 16:
				_arrastando = true
				hud.arrastar(_seg, origem)
			if _arrastando:
				hud.arrasto_em(get_global_mouse_position())
			accept_event()
	func _draw():
		var f := get_theme_default_font()
		var m := _mapa()
		for l in linhas:
			for c in colunas:
				var k := desde + (l + rolagem) * colunas + c
				var r := Rect2(Vector2(c, l) * lado_casa + Vector2(1, 1), Vector2(lado_casa - 2, lado_casa - 2))
				var ativa := k < capacidade
				if so_ativas and not ativa:
					continue
				if _casa:
					draw_texture_rect(_casa, r, false, Color(1, 1, 1, 1.0 if ativa else 0.25))
				else:
					draw_rect(r, Color(0.08, 0.07, 0.06, 0.9 if ativa else 0.3))
				if not ativa:
					# casa trancada (falta sacola): cadeado simples
					var cc := r.get_center()
					draw_rect(Rect2(cc + Vector2(-6, -1), Vector2(12, 9)), Color(0.5, 0.45, 0.4, 0.5))
					draw_arc(cc + Vector2(0, -2), 4.5, PI, TAU, 10, Color(0.5, 0.45, 0.4, 0.5), 2.0)
				if m.has(k):
					var v: Dictionary = m[k]
					var ic: Texture2D = hud.Itens.icone(int(v["item"]))
					var ri := r.grow(-lado_casa * 0.12)
					if ic:
						draw_texture_rect(ic, ri, false, Color(1, 1, 1, 0.35) if _arrastando and v == _seg else Color.WHITE)
					else:
						hud.texto(self, f, ri.position + Vector2(0, ri.size.y * 0.6), hud.Itens.info(int(v["item"]))["nome"].left(6), 9, Color.WHITE)
					var q := int(v.get("qtd", 1))
					if q > 1:
						hud.texto(self, f, Vector2(r.position.x, r.end.y - 3), str(q), 12, Color.WHITE, r.size.x - 4, HORIZONTAL_ALIGNMENT_RIGHT)
					var rf: int = hud.Itens.reforco(v.get("rec", PackedByteArray()))
					if rf > 0:
						hud.texto(self, f, r.position + Vector2(3, 12), "+%d" % rf, 10, Color(1, 0.8, 0.3))
					if v.get("raro", false):
						draw_rect(r.grow(-1), Color(1, 0.8, 0.2), false, 2.0)
		if itens.is_empty() and vazio != "":
			hud.texto(self, f, Vector2(10, size.y * 0.45), vazio, 13, Color(1, 1, 1, 0.7), size.x - 20, HORIZONTAL_ALIGNMENT_CENTER)
		if rolavel and _max_rolagem() > 0:
			# barrinha so para mostrar onde esta (rola com o dedo em qualquer lugar da grade)
			var h := size.y * linhas / float(linhas + _max_rolagem())
			var y := (size.y - h) * rolagem / float(_max_rolagem())
			draw_rect(Rect2(size.x - 4, y, 3, h), Color(0.9, 0.75, 0.4, 0.7))

## icone que segue o dedo durante o arrasto
class Arrasto extends Control:
	var hud
	var item := 0
	var hab := 0
	func _ready():
		mouse_filter = MOUSE_FILTER_IGNORE
		set_anchors_preset(PRESET_FULL_RECT)
	func _draw():
		if item == 0 and hab == 0:
			return
		var ic: Texture2D = hud.Missoes.hab_icone(hab) if hab else hud.Itens.icone(item)
		var t: float = 56.0 * hud.S()
		var p := get_global_mouse_position()
		if ic:
			draw_texture_rect(ic, Rect2(p - Vector2(t, t) * 0.5, Vector2(t, t)), false, Color(1, 1, 1, 0.85))

# ---------------------------------------------------------------- inventario
## Uma sacola so, como pediu o Alfredo: a Sacola especial (contêiner 1, 20 casas) vem primeiro e cada bolsa vestida
## (slots 13, 14, 15 -> contêineres 2, 3, 4, 36 casas) libera mais casas na sequencia. 56 casas por pagina: as abas
## Sacola 1, 2 e 3 sao as paginas. A 4a casa do rodape e a sacola de presentes (06/48).
## Toque: detalhe (tooltip do PC). Dois toques: veste / usa; com loja aberta vende; com cofre aberto guarda.
## Arrastar: para o personagem (veste), loja (vende), cofre (guarda), atalho (poe no atalho).
class JanelaInventario extends Janela:
	const POR_PAGINA := 56
	var pagina := 0
	var presentes := false
	var grade: Grade
	var _abas := []
	var _ouro: Label
	var _pegar: Button
	func _init():
		titulo = "Inventario"
		tam = Vector2(430, 500)
	func montar():
		if hud.janelas.has("loja") or hud.janelas.has("armazem"):
			lado = 1
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 4)
		corpo.add_child(h)
		for t in [[0, "Sacola 1"], [1, "Sacola 2"], [2, "Sacola 3"]]:
			var bt := botao(t[1], 120)
			bt.custom_minimum_size = Vector2(120, 30)
			bt.add_theme_font_size_override("font_size", 14)
			bt.toggle_mode = true
			bt.pressed.connect(func(): _ir(t[0], false))
			h.add_child(bt)
			_abas.append(bt)
		grade = Grade.new()
		grade.hud = hud
		grade.origem = "inventario"
		grade.position = Vector2(0, 36)
		grade.por_casa = true
		grade.tocou.connect(_tocou)
		grade.duplo.connect(func(v): hud.acao_dupla(v))
		corpo.add_child(grade)
		var rod: Texture2D = hud.imagem("inventario_rodape")
		var tr := TextureRect.new()
		tr.texture = rod
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.size = Vector2(corpo.size.x + 30, (corpo.size.x + 30) * (rod.get_height() if rod else 96) / float(rod.get_width() if rod else 864))
		tr.position = Vector2(-15, 36 + 7 * 48 + 4)
		tr.mouse_filter = MOUSE_FILTER_IGNORE
		corpo.add_child(tr)
		var k: float = tr.size.x / 864.0
		_ouro = Label.new()          # ouro no campo escuro do rodape (270..474 x 6..76 na textura de 864)
		_ouro.position = tr.position + Vector2(274, 12) * k
		_ouro.size = Vector2(194, 60) * k
		_ouro.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_ouro.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_ouro.add_theme_font_size_override("font_size", 15)
		_ouro.add_theme_color_override("font_color", Color(1, 0.88, 0.45))
		corpo.add_child(_ouro)
		for i in 4:                  # 3 bolsas vestidas (slots 13..15) + presentes
			var bb := TextureButton.new()
			bb.ignore_texture_size = true
			bb.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
			bb.position = tr.position + Vector2(527 + i * 80, 8) * k
			bb.size = Vector2(68, 66) * k
			bb.focus_mode = FOCUS_NONE
			if i == 3:
				bb.texture_normal = hud.imagem("presente")
				bb.pressed.connect(func(): _ir(pagina, true))
			else:
				var bolsa: int = hud.Jogo.equip.get(13 + i, 0)
				if bolsa:
					bb.texture_normal = hud.Itens.icone(bolsa)
					var sl := 13 + i
					bb.pressed.connect(func(): hud.abrir("item", {"item": bolsa, "qtd": 1, "c": 0, "s": sl, "vestido": true}))
			corpo.add_child(bb)
		var acoes := [func(): hud.mundo.aviso_rapido("Lixeira: arraste o item para fora do inventario ou use Jogar fora no detalhe."),
			func(): hud.Jogo.organizar(),
			func(): hud.mundo.aviso_rapido("Reforco: no NPC de reforco (em breve).")]
		for i in 3:                  # lixeira, organizar (06/51), reforcar
			var bx := Button.new()
			bx.flat = true
			bx.position = tr.position + Vector2(25 + i * 80, 8) * k
			bx.size = Vector2(68, 66) * k
			bx.focus_mode = FOCUS_NONE
			bx.pressed.connect(acoes[i])
			corpo.add_child(bx)
		_pegar = botao("Pegar tudo", 140)
		_pegar.position = Vector2(corpo.size.x - 140, 36 + 6 * 48 + 4)
		_pegar.visible = false
		_pegar.pressed.connect(func():
			for p in hud.Jogo.presentes:
				hud.Jogo.presente_pegar(p["uid"]))
		corpo.add_child(_pegar)
		hud.Jogo.inventario_mudou.connect(atualizar)
		hud.Jogo.presentes_mudaram.connect(atualizar)
		_ir(0, false)
	## contêineres na ordem da sacola unica: [contêiner, casas]
	func _partes() -> Array:
		var J = hud.Jogo
		var out := [[1, 20]]
		for i in 3:
			if J.equip.get(13 + i, 0):
				out.append([2 + i, 36])
		return out
	## casa da sacola unica <-> (contêiner, casa)
	func linear(c: int, sl: int) -> int:
		var base := 0
		for p in _partes():
			if p[0] == c:
				return base + sl
			base += p[1]
		return -1
	func capacidade() -> int:
		var t := 0
		for p in _partes():
			t += p[1]
		return t
	func _ir(pg: int, pres: bool):
		pagina = pg
		presentes = pres
		for i in _abas.size():
			_abas[i].button_pressed = (i == pg) and not pres
			_abas[i].disabled = i * POR_PAGINA >= capacidade()
		if pres:
			hud.Jogo.presentes_pagina(1)
		atualizar()
	func atualizar():
		if grade == null:
			return
		var J = hud.Jogo
		_ouro.text = "%s" % _milhar(J.ouro())
		_pegar.visible = presentes and not J.presentes.is_empty()
		var lst := []
		if presentes:
			for i in J.presentes.size():
				var p: Dictionary = J.presentes[i]
				lst.append({"item": p["item"], "qtd": p["qtd"], "uid": p["uid"], "s": i})
			grade.desde = 0
			grade.capacidade = maxi(POR_PAGINA, lst.size())
			grade.vazio = "Sacola de presentes vazia (itens de eventos e codigos de premio chegam aqui)."
			grade.arrasta = false
		else:
			for c in [1, 2, 3, 4]:
				for v in J.itens_de(c):
					var l := linear(c, int(v["s"]))
					if l >= 0:
						var w: Dictionary = v.duplicate()
						w["s"] = l
						w["c0"] = c
						w["s0"] = v["s"]
						lst.append(w)
			grade.desde = pagina * POR_PAGINA
			grade.capacidade = capacidade()
			grade.vazio = ""
			grade.arrasta = true
		grade.itens = lst
		grade.queue_redraw()
	func _tocou(v: Dictionary):
		if presentes:
			hud.abrir("item", {"item": v["item"], "qtd": v["qtd"], "presente": v["uid"]})
		else:
			hud.abrir("item", hud.de_grade(v))
	static func _milhar(n: int) -> String:
		var t := str(n)
		var out := ""
		while t.length() > 3:
			out = "." + t.right(3) + out
			t = t.left(t.length() - 3)
		return t + out

# ---------------------------------------------------------------- detalhe do item (como o tooltip do PC)
## Linhas na ordem do PC: nome (+reforco), proibicoes ([Comercio][Venda][Armazem][Trofeu] Proibido), tipo, classe,
## elemento (lugar), ATQ / protecao (itemAttr do nivel de reforco), nivel necessario, descricao, preco de venda.
## Botoes embaixo para quem nao quiser arrastar.
class JanelaItem extends Janela:
	var _qtd := 1
	var _lq: Label
	const LUGAR := {1: "Peitoral", 2: "Calcas", 3: "Luvas", 4: "Botas", 5: "Elmo", 6: "Fera", 7: "Arma", 8: "Escudo",
		10: "Traje", 13: "Bolsa", 17: "Asa", 18: "Brinco", 19: "Colar", 20: "Anel", 21: "Colar", 22: "Anel", 23: "Anel",
		24: "Brinco", 25: "Brinco", 26: "Peitoral", 27: "Calcas", 28: "Luvas", 29: "Botas", 30: "Asa", 31: "Arma"}
	func _init():
		titulo = "Item"
		tam = Vector2(400, 440)
	func montar():
		var J = hud.Jogo
		var it: int = int(dados.get("item", 0))
		var info: Dictionary = hud.Itens.info(it)
		var rec: PackedByteArray = dados.get("rec", PackedByteArray())
		var rf: int = hud.Itens.reforco(rec)
		var ic := TextureRect.new()
		ic.texture = hud.Itens.icone(it)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.size = Vector2(48, 48)
		corpo.add_child(ic)
		var t := RichTextLabel.new()
		t.bbcode_enabled = true
		t.position = Vector2(56, 0)
		t.size = Vector2(corpo.size.x - 56, corpo.size.y - 50)
		t.add_theme_font_size_override("normal_font_size", 14)
		corpo.add_child(t)
		var l := []
		var cor_nome: String = "#e080ff" if hud.Itens.raro(it, rec) else "#ffe8a0"
		l.append("[color=%s][b]%s%s[/b][/color]" % [cor_nome, ("[+%d] " % rf) if rf > 0 else "", info["nome"]])
		var p: Dictionary = hud.Itens.proibido(it, rec)
		var pr := ""
		for k in [["comercio", "[Comercio]"], ["venda", "[Venda]"], ["armazem", "[Armazem]"], ["trofeu", "[Trofeu]"]]:
			if p[k[0]]:
				pr += k[1]
		if pr != "":
			l.append("[color=#ff4040]%s Proibido[/color]" % pr)
		var tipo := int(info.get("tipo", 0))
		l.append(" " + ("Item de equipamento" if tipo == 1 else "Item consumivel"))
		if int(info.get("classe", 0)) > 0:
			l.append("Classe: %s" % J.nome_classe(int(info["classe"])))
		if LUGAR.has(int(info.get("slot", 0))):
			l.append("Elemento: %s" % LUGAR[int(info["slot"])])
		var a: Array = hud.Itens.atributos(it, rf)
		if a.size() >= 8:
			if a[0] > 0 or a[1] > 0:
				l.append("ATQ fisico: [color=#ffff80]%d ~ %d[/color]" % [int(a[0]), int(a[1])])
			if a[2] > 0 or a[3] > 0:
				l.append("ATQ magico: [color=#ffff80]%d ~ %d[/color]" % [int(a[2]), int(a[3])])
			if a[6] > 0:
				l.append("Protecao: [color=#ffff80]%d[/color]" % int(a[6]))
			if a[7] > 0:
				l.append("Magico protecao: [color=#ffff80]%d[/color]" % int(a[7]))
			if a[4] > 0 and tipo == 1 and int(info.get("slot", 0)) == 7:
				l.append("Velocidade de ataque: %.2f" % a[4])
		if int(info.get("nivel", 0)) > 1:
			var ok: bool = J.nivel >= int(info["nivel"])
			l.append("Nivel necessario: [color=%s]%d[/color]" % ["#ffff80" if ok else "#ff5050", int(info["nivel"])])
		if int(dados.get("qtd", 1)) > 1:
			l.append("Quantidade: %d" % int(dados["qtd"]))
		if String(info.get("desc", "")) != "":
			l.append("\n" + String(info["desc"]))
		if dados.has("preco"):
			l.append("\n[color=#ffd860]Preco: %s[/color]" % JanelaInventario._milhar(int(dados["preco"])))
		elif int(info.get("venda", 0)) > 0 and not p["venda"]:
			l.append("\n[color=#c8b070]Venda ao NPC: %s[/color]" % JanelaInventario._milhar(int(info["venda"])))
		t.text = "\n".join(l)
		var h := HBoxContainer.new()
		h.position = Vector2(0, corpo.size.y - 42)
		h.add_theme_constant_override("separation", 6)
		corpo.add_child(h)
		var acoes := []
		if dados.get("so_ver", false):
			pass
		elif dados.has("presente"):
			acoes.append(["Pegar", func(): J.presente_pegar(int(dados["presente"]))])
		elif dados.has("comprar"):
			acoes.append(["Comprar", func(): hud.comprar(int(dados["comprar"]), it, int(dados.get("preco", 0)))])
		elif dados.has("casa_armazem"):
			acoes.append(["Tirar", func(): J.armazem_tirar(int(dados["casa_armazem"]))])
		elif dados.get("vestido", false):
			acoes.append(["Tirar", func(): J.tirar(int(dados["s"]), it)])
		else:
			acoes.append(["Vestir" if hud.Itens.vestivel(it) else "Usar", func(): hud.acao_dupla(dados, true)])
			if hud.janelas.has("loja"):
				acoes.append(["Vender", func(): hud.vender(dados)])
			if hud.janelas.has("armazem"):
				acoes.append(["Guardar", func(): hud.guardar(dados)])
			if not p["trofeu"]:
				acoes.append(["Jogar fora", func(): hud.confirmar("Jogar fora %s?" % info["nome"],
					func(): J.jogar_fora(int(dados.get("c", 1)), int(dados.get("s", 0)), it))])
		acoes.append(["Fechar", func(): pass])
		for ac in acoes:
			var b := botao(ac[0], 84)
			b.pressed.connect(func():
				hud.fechar(nome)
				ac[1].call())
			h.add_child(b)

## pergunta "quantos?" (vender/comprar mais de 1)
class JanelaQtd extends Janela:
	var _q := 1
	var _l: Label
	func _init():
		titulo = "Quantidade"
		tam = Vector2(360, 230)
	func montar():
		_q = int(dados.get("ini", 1))
		var txt := Label.new()
		txt.text = String(dados.get("texto", ""))
		txt.size = Vector2(corpo.size.x, 26)
		txt.add_theme_font_size_override("font_size", 14)
		corpo.add_child(txt)
		_l = Label.new()
		_l.position = Vector2(0, 32)
		_l.size = Vector2(corpo.size.x, 34)
		_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_l.add_theme_font_size_override("font_size", 22)
		_l.add_theme_color_override("font_color", Color(1, 0.9, 0.5))
		corpo.add_child(_l)
		var h := HBoxContainer.new()
		h.position = Vector2(0, 72)
		h.add_theme_constant_override("separation", 6)
		corpo.add_child(h)
		for d in [["-10", -10], ["-1", -1], ["+1", 1], ["+10", 10], ["Max", 999999]]:
			var b := botao(d[0], 58)
			b.pressed.connect(func(): _mudar(d[1]))
			h.add_child(b)
		var h2 := HBoxContainer.new()
		h2.position = Vector2(0, corpo.size.y - 42)
		h2.add_theme_constant_override("separation", 8)
		corpo.add_child(h2)
		var ok := botao("OK", 120)
		ok.pressed.connect(func():
			hud.fechar(nome)
			dados["ok"].call(_q))
		h2.add_child(ok)
		var nao := botao("Cancelar", 120)
		nao.pressed.connect(func(): hud.fechar(nome))
		h2.add_child(nao)
		_mudar(0)
	func _mudar(d: int):
		_q = clampi(_q + d, 1, maxi(1, int(dados.get("max", 1))))
		var pr := int(dados.get("preco", 0))
		_l.text = str(_q) + (("   (%s de ouro)" % JanelaInventario._milhar(_q * pr)) if pr > 0 else "")

## confirmacao (item raro na venda, jogar fora, expandir cofre)
class JanelaConfirma extends Janela:
	func _init():
		titulo = "Confirmar"
		tam = Vector2(380, 210)
	func montar():
		var t := RichTextLabel.new()
		t.bbcode_enabled = true
		t.text = String(dados.get("texto", ""))
		t.size = Vector2(corpo.size.x, corpo.size.y - 50)
		t.add_theme_font_size_override("normal_font_size", 15)
		corpo.add_child(t)
		var h := HBoxContainer.new()
		h.position = Vector2(0, corpo.size.y - 42)
		h.add_theme_constant_override("separation", 8)
		corpo.add_child(h)
		var ok := botao("Sim", 120)
		ok.pressed.connect(func():
			hud.fechar(nome)
			dados["ok"].call())
		h.add_child(ok)
		var nao := botao("Nao", 120)
		nao.pressed.connect(func():
			hud.fechar(nome)
			var cb: Callable = dados.get("nao", Callable())
			if cb.is_valid():
				cb.call())
		h.add_child(nao)

# ---------------------------------------------------------------- loja do NPC (igual ao PC: Contents_Store GUI 16010)
## Duas colunas de itens (icone 44, nome e preco), 5 linhas = 10 por pagina, setas de pagina, ouro embaixo.
## Comprar: toque (detalhe) ou dois toques; mais de 1 pergunta a quantidade. Vender: arrastar o item do inventario
## para a loja, ou dois toques nele com a loja aberta.
class JanelaLoja extends Janela:
	const POR_PAGINA := 10
	var lista := []
	var pagina := 0
	var _linhas: Control
	var _pg: Label
	var _ouro: Label
	var _ult := -1
	var _ult_t := 0
	func _init():
		titulo = "Loja"
		tam = Vector2(440, 470)
		lado = -1
	func montar():
		titulo = hud.nome_npc(int(dados.get("npc", 0)))
		for it in hud.Missoes.loja(int(dados.get("lista", 0))):
			lista.append(it)
		_linhas = Control.new()
		_linhas.size = Vector2(corpo.size.x, 5 * 64)
		_linhas.mouse_filter = MOUSE_FILTER_STOP
		_linhas.gui_input.connect(_toque)
		_linhas.draw.connect(_desenhar)
		corpo.add_child(_linhas)
		var h := HBoxContainer.new()
		h.position = Vector2(corpo.size.x * 0.5 - 90, 5 * 64 + 6)
		h.add_theme_constant_override("separation", 10)
		corpo.add_child(h)
		var esq := botao("<", 50)
		esq.pressed.connect(func(): _pagina(-1))
		h.add_child(esq)
		_pg = Label.new()
		_pg.custom_minimum_size = Vector2(60, 0)
		_pg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_pg.add_theme_font_size_override("font_size", 15)
		h.add_child(_pg)
		var dir := botao(">", 50)
		dir.pressed.connect(func(): _pagina(1))
		h.add_child(dir)
		_ouro = Label.new()
		_ouro.position = Vector2(0, corpo.size.y - 36)
		_ouro.size = Vector2(corpo.size.x, 30)
		_ouro.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_ouro.add_theme_font_size_override("font_size", 15)
		_ouro.add_theme_color_override("font_color", Color(1, 0.88, 0.45))
		corpo.add_child(_ouro)
		var dica := Label.new()
		dica.text = "Vender: arraste o item ou toque 2x nele"
		dica.position = Vector2(0, corpo.size.y - 36)
		dica.add_theme_font_size_override("font_size", 12)
		dica.add_theme_color_override("font_color", Color(0.8, 0.8, 0.75))
		corpo.add_child(dica)
		hud.Jogo.inventario_mudou.connect(atualizar)
		atualizar()
	func _pagina(d: int):
		pagina = clampi(pagina + d, 0, maxi(0, (lista.size() - 1) / POR_PAGINA))
		atualizar()
	func atualizar():
		if _pg == null:
			return
		_pg.text = "%d/%d" % [pagina + 1, maxi(1, ceili(lista.size() / float(POR_PAGINA)))]
		_ouro.text = "Ouro: %s" % JanelaInventario._milhar(hud.Jogo.ouro())
		_linhas.queue_redraw()
	func _rect(i: int) -> Rect2:
		return Rect2(Vector2((i % 2) * corpo.size.x * 0.5, (i / 2) * 64), Vector2(corpo.size.x * 0.5 - 4, 60))
	func _desenhar():
		var f := _linhas.get_theme_default_font()
		var casa: Texture2D = hud.imagem("casa")
		for i in POR_PAGINA:
			var k := pagina * POR_PAGINA + i
			if k >= lista.size():
				break
			var it: int = lista[k]
			var info: Dictionary = hud.Itens.info(it)
			var r := _rect(i)
			_linhas.draw_rect(r, Color(0, 0, 0, 0.3))
			var rc := Rect2(r.position + Vector2(4, 8), Vector2(44, 44))
			if casa:
				_linhas.draw_texture_rect(casa, rc, false)
			var ic: Texture2D = hud.Itens.icone(it)
			if ic:
				_linhas.draw_texture_rect(ic, rc.grow(-5), false)
			hud.texto(_linhas, f, r.position + Vector2(54, 26), info["nome"], 13, Color(1, 0.95, 0.85), r.size.x - 58)
			var ok: bool = hud.Jogo.ouro() >= int(info.get("preco", 0))
			hud.texto(_linhas, f, r.position + Vector2(54, 48), "%s ouro" % JanelaInventario._milhar(int(info.get("preco", 0))), 12,
				Color(1, 0.85, 0.4) if ok else Color(1, 0.4, 0.3), r.size.x - 58)
	func _toque(e):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
			for i in POR_PAGINA:
				var k := pagina * POR_PAGINA + i
				if k < lista.size() and _rect(i).has_point(e.position):
					var it: int = lista[k]
					var pr := int(hud.Itens.info(it).get("preco", 0))
					var agora := Time.get_ticks_msec()
					if k == _ult and agora - _ult_t < 380:
						_ult = -1
						hud.fechar("item")
						hud.comprar(int(dados.get("eid", 0)), it, pr)
					else:
						_ult = k
						_ult_t = agora
						hud.abrir("item", {"item": it, "qtd": 1, "preco": pr, "comprar": int(dados.get("eid", 0))})
			_linhas.accept_event()

# ---------------------------------------------------------------- cofre (NPC de armazem: Cofre e Expandir)
## Abas Personagem (06/1c, 32 casas + 8 por expansao), Conta (06/2b, 56, nao expande) e Guilda (0c/0e, so se o 06/2e
## disser que tem; capacidade do servidor). So aparecem as casas que existem; passando de 7 linhas, arraste o dedo
## para cima/baixo na grade para rolar. Tirar: toque/dois toques ou arrastar para o inventario. Guardar: arrastar do
## inventario ou dois toques nele.
class JanelaArmazem extends Janela:
	var grade: Grade
	var _abas := []
	var _info: Label
	func _init():
		titulo = "Cofre"
		tam = Vector2(430, 480)
		lado = -1
	func montar():
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 4)
		corpo.add_child(h)
		for t in [[0, "Personagem"], [1, "Conta"], [2, "Guilda"]]:
			var bt := botao(t[1], 120)
			bt.custom_minimum_size = Vector2(120, 30)
			bt.add_theme_font_size_override("font_size", 14)
			bt.toggle_mode = true
			bt.pressed.connect(func(): _ir(t[0]))
			h.add_child(bt)
			_abas.append(bt)
		grade = Grade.new()
		grade.hud = hud
		grade.origem = "armazem"
		grade.position = Vector2(0, 36)
		grade.colunas = 8
		grade.linhas = 7
		grade.lado_casa = 48
		grade.por_casa = true
		grade.so_ativas = true
		grade.rolavel = true
		grade.tocou.connect(func(v): hud.abrir("item", {"item": v["item"], "qtd": v["qtd"], "casa_armazem": v["s"]}))
		grade.duplo.connect(func(v):
			hud.fechar("item")
			hud.Jogo.armazem_tirar(int(v["s"])))
		corpo.add_child(grade)
		_info = Label.new()
		_info.position = Vector2(0, 36 + 7 * 48 + 6)
		_info.size = Vector2(corpo.size.x, 40)
		_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_info.custom_minimum_size = Vector2(corpo.size.x, 0)
		_info.add_theme_font_size_override("font_size", 12)
		corpo.add_child(_info)
		hud.Jogo.armazem_mudou.connect(atualizar)
		hud.Jogo.armazem_modo = 0
		hud.Jogo.armazem_abrir(int(dados.get("eid", dados.get("npc", 0))))
		_ir(0)
	func _ir(modo: int):
		if modo == 2 and not hud.Jogo.armazem_tipos.has(2):
			hud.mundo.aviso_rapido("Voce nao esta em uma guilda.")
			modo = hud.Jogo.armazem_modo
		hud.Jogo.armazem_modo = modo
		hud.Jogo.armazem = {}
		grade.rolagem = 0
		for i in _abas.size():
			_abas[i].button_pressed = i == modo
		hud.Jogo.armazem_lista(hud.Jogo.armazem_npc)
		atualizar()
	func capacidade() -> int:
		var J = hud.Jogo
		match J.armazem_modo:
			1:
				return 56
			2:
				return maxi(J.armazem_cap, 1)
		return maxi(J.armazem_cap, 32 + 8 * int(J.armazem_tipos.get(1, 0)))
	func casa_livre() -> int:
		for i in capacidade():
			if not hud.Jogo.armazem.has(i):
				return i
		return 0
	func atualizar():
		if grade == null:
			return
		var J = hud.Jogo
		_abas[2].disabled = not J.armazem_tipos.has(2)
		var lst := []
		for k in J.armazem:
			var v: Dictionary = J.armazem[k]
			lst.append({"item": v["item"], "qtd": v["qtd"], "s": k})
		grade.itens = lst
		grade.capacidade = capacidade()
		grade.rolagem = mini(grade.rolagem, grade._max_rolagem())
		grade.queue_redraw()
		var taxa: String = ["10", "100", "10"][J.armazem_modo]
		_info.text = "%d de %d casas. Guardar: arraste do inventario ou toque 2x no item (taxa: %s de ouro)." % [lst.size(), capacidade(), taxa]

# ---------------------------------------------------------------- conversa com NPC (menu do PC)
## Menu montado como o do PC (AMo 0x5f1f3b..0x5f2b41): para cada funcao do NPC (bit N das mascaras do npcInfo: N < 32
## mascara +24, N >= 32 mascara +28 bit N-32) os botoes com os textos do string.lod, na mesma ordem, e Fechar no fim.
## Botoes estreitos e centrados; com muitos, arraste o dedo para cima/baixo para rolar (nao precisa da barrinha).
class JanelaNpc extends Janela:
	const MENU := [[52, ["Pedido de participacao", "Conversa"]], [4, ["Loja (compra e venda)"]], [9, ["Troca aleatoria"]],
		[10, ["Coletando fragmentos de flor"]], [11, ["Carloto"]], [7, ["Artesanato"]], [59, ["Transforme seu equipamento"]],
		[16, ["Desenvolver uma classe", "Introducao", "Opcao de super habilidade"]],
		[15, ["Criar uma guilda", "Registrar bandeira", "Novo nivel de guilda", "Pontos da guilda"]], [3, ["Tarefa"]],
		[17, ["Cofre", "Expandir"]], [50, ["Taxa de imposto atual"]], [8, ["O encanto das flores"]],
		[20, ["Registar um item", "Comprar"]], [58, ["Gestao de animais de estimacao", "Formacao"]],
		[61, ["Equipamento composto", "Desmontar o equipamento"]],
		[60, ["Remover a Pedra da alma", "Caracteristicas do encanto", "Transferencia de car."]],
		[62, ["Fila para uma masmorra perigosa e aleatoria", "Entrar em um perigoso calabouco aleatorio"]],
		[57, ["Abrir"]], [13, ["Teleporte"]], [19, ["Mineracao"]]]      # 19: Cortez, captura da mina (texto 20719 do PC)
	const LARG := 300.0
	var _txt: RichTextLabel
	var _bts: VBoxContainer
	var _sc: ScrollContainer
	var _dedo := -1
	var _y0 := 0.0
	var _rolou := false
	var npc := 0
	var eid := 0
	func _init():
		titulo = "NPC"
		tam = Vector2(520, 430)
	func montar():
		npc = int(dados.get("npc", 0))
		eid = int(dados.get("eid", 0))
		titulo = hud.nome_npc(npc)
		_txt = RichTextLabel.new()
		_txt.bbcode_enabled = true
		_txt.size = Vector2(corpo.size.x, 140)
		_txt.add_theme_font_size_override("normal_font_size", 14)
		corpo.add_child(_txt)
		_sc = ScrollContainer.new()
		_sc.position = Vector2((corpo.size.x - LARG) * 0.5, 146)
		_sc.size = Vector2(LARG + 8, corpo.size.y - 146)
		_sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		corpo.add_child(_sc)
		_bts = VBoxContainer.new()
		_bts.custom_minimum_size = Vector2(LARG, 0)
		_bts.add_theme_constant_override("separation", 5)
		_sc.add_child(_bts)
		hud.Jogo.missoes_mudaram.connect(atualizar)
		for q in hud.Jogo.missoes:              # objetivo "falar com" este NPC: conta na hora (como no PC)
			for ob in hud.Missoes.dados(q).get("o", []):
				if int(ob[1]) == 8 and int(ob[2]) == npc and int(hud.Jogo.missoes[q][int(ob[0])]) < 1:
					hud.Jogo.missao_falar(q, npc)
		atualizar()
	## rolar com o dedo: arrastar na lista de botoes; o toque que rolou nao aperta botao
	func _input(e):
		if _sc == null:
			return
		if e is InputEventScreenTouch:
			if e.pressed and _sc.get_global_rect().has_point(e.position):
				_dedo = e.index
				_y0 = e.position.y
				_rolou = false
			elif not e.pressed and e.index == _dedo:
				_dedo = -1
		elif e is InputEventScreenDrag and e.index == _dedo:
			if _rolou or absf(e.position.y - _y0) > 12:
				_rolou = true
				_sc.scroll_vertical -= int(e.relative.y / maxf(0.1, global_scale_y()))
	func global_scale_y() -> float:
		return get_global_transform().get_scale().y
	func _tem(bit: int, a: int, b: int) -> bool:
		return (a >> bit & 1) if bit < 32 else (b >> (bit - 32) & 1)
	func _missoes_aqui() -> Array:
		var J = hud.Jogo
		var out := []
		for q in J.missoes:
			var m: Dictionary = hud.Missoes.dados(q)
			if int(m.get("f", 0)) == npc and hud.Missoes.pronta(q, J.missoes[q]):
				out.append([q, true])
		for q in hud.Missoes.disponiveis(npc, J.nivel, J.missoes, J.missoes_feitas):
			out.append([q, false])
		return out
	func atualizar():
		if _bts == null:
			return
		var fn: Array = hud.Missoes.funcoes(npc)
		_txt.text = String(fn[3]) if fn.size() > 3 and String(fn[3]) != "" else "Ola, viajante."
		_limpar()
		var a: int = int(fn[0])
		var b: int = int(fn[1])
		var tp_feito := false
		for m in MENU:
			if not _tem(m[0], a, b) and not (m[0] == 13 and hud.Missoes.extras()["tp"].has(str(npc))):
				continue
			for t in m[1]:
				match t:
					"Teleporte":
						if hud.Missoes.extras()["tp"].has(str(npc)) and not tp_feito:
							tp_feito = true
							_botao(t, func():
								hud.fechar(nome)
								hud.abrir("teleporte", {"eid": eid, "npc": npc}))
					"Troca aleatoria", "Carloto":
						var tt: String = t
						_botao(t, func():
							hud.fechar(nome)
							hud.abrir("troca", {"eid": eid, "npc": npc, "tipo": 9, "titulo": tt}))
					"Coletando fragmentos de flor":
						_botao(t, func():
							hud.fechar(nome)
							hud.abrir("troca", {"eid": eid, "npc": npc, "tipo": 10, "titulo": "Coletando fragmentos de flor"}))
					"O encanto das flores":
						_botao(t, func():
							hud.fechar(nome)
							hud.abrir("flores", {"eid": eid, "npc": npc}))
					"Equipamento composto", "Desmontar o equipamento", "Remover a Pedra da alma", "Caracteristicas do encanto", "Transferencia de car.":
						var modo: String = {"Equipamento composto": "composto", "Desmontar o equipamento": "desmontar", "Remover a Pedra da alma": "pedra",
							"Caracteristicas do encanto": "caracteristicas", "Transferencia de car.": "transferencia"}[t]
						_botao(t, func():
							hud.fechar(nome)
							hud.abrir("slots", {"eid": eid, "npc": npc, "modo": modo}))
					"Desenvolver uma classe", "Introducao":
						var intro: bool = t == "Introducao"
						_botao(t, func():
							hud.fechar(nome)
							hud.abrir("classe", {"eid": eid, "npc": npc, "intro": intro}))
					"Tarefa":
						if not _missoes_aqui().is_empty():
							_botao(t, _tarefas)
					"Loja (compra e venda)":
						if int(fn[2]) > 0 and hud.Missoes.loja(int(fn[2])).size() > 0:
							_botao(t, func():
								hud.fechar(nome)
								hud.abrir("loja", {"eid": eid, "npc": npc, "lista": int(fn[2])})
								if not hud.janelas.has("inventario"):
									hud.abrir("inventario"))
					"Cofre":
						_botao(t, func():
							hud.fechar(nome)
							hud.abrir("armazem", {"eid": eid, "npc": npc})
							if not hud.janelas.has("inventario"):
								hud.abrir("inventario"))
					"Artesanato":
						if hud.Missoes.artesanato()["npc"].has(str(npc)):
							_botao(t, func():
								hud.fechar(nome)
								hud.abrir("artesanato", {"eid": eid, "npc": npc}))
					"Expandir":
						if not hud.Jogo.armazem_tipos.has(1):
							hud.Jogo.armazem_niveis(eid)
						_botao(t, _expandir)
					"Criar uma guilda":
						_botao(t, func():
							hud.fechar(nome)
							hud.pedir_texto("Criar uma guilda", "Nome da guilda (nível 10 ou mais e 50.000 de ouro):", func(v): hud.Jogo.guilda_criar(v)))
					"Novo nivel de guilda":
						_botao(t, func():
							hud.fechar(nome)
							hud.confirmar("Subir o nível da guilda? (só o mestre)", func(): hud.Jogo.guilda_subir()))
					"Pontos da guilda":
						_botao(t, func():
							hud.fechar(nome)
							var n: int = hud.Jogo.contar_item(90011)
							if n <= 0:
								hud.mundo.aviso_rapido("Você não tem Concentrado de fletta para doar.")
							else:
								hud.perguntar_qtd("Doar Concentrado de fletta à guilda:", n, 0, func(q): hud.Jogo.guilda_doar(q)))
					"Abrir":
						_botao("Abrir (correio)", func():
							hud.Jogo.cartas_novas = 0
							hud._alertas()
							hud.fechar(nome)
							hud.abrir("correio", {"eid": eid}))
					_:
						var tt: String = t
						_botao(tt, func(): hud.mundo.aviso_rapido(tt + ": a janela vem no proximo passo."))
		_botao("Fechar", func(): hud.fechar(nome))
	func _botao(t: String, cb: Callable):
		var bt := botao(t, LARG)
		bt.custom_minimum_size = Vector2(LARG, 34)
		bt.add_theme_font_size_override("font_size", 15)
		bt.clip_text = true
		bt.mouse_filter = MOUSE_FILTER_PASS
		bt.pressed.connect(func():
			if _rolou:
				_rolou = false
				return
			cb.call())
		_bts.add_child(bt)
	func _limpar():
		for c in _bts.get_children():
			c.queue_free()
	func _tarefas():
		_limpar()
		_txt.text = "[color=#ffd890]Tarefas[/color]"
		for m in _missoes_aqui():
			var q: int = m[0]
			_botao(("Entregar: " if m[1] else "") + String(hud.Missoes.dados(q).get("t", "")), func(): _texto_missao(q, m[1]))
		_botao("Voltar", atualizar)
	func _texto_missao(q: int, entregar: bool):
		var m: Dictionary = hud.Missoes.dados(q)
		_txt.text = "[color=#ffd890][b]%s[/b][/color]\n%s\n\n[color=#ffcc66]Objetivo:[/color] %s" % [m.get("t", ""),
			m.get("e" if entregar else "d", ""), m.get("g", "")]
		_limpar()
		if entregar:
			_botao("Entregar", func():
				hud.Jogo.missao_entregar(q)
				hud.fechar(nome))
		else:
			_botao("Aceitar", func():
				hud.Jogo.missao_pegar(q)
				hud.fechar(nome))
		_botao("Voltar", _tarefas)
	func _expandir():
		# 06/1d: nivel 0 -> 100, 1 -> 1.000, 2 -> 10.000 de ouro; no 3 nao expande mais (stash.py do servidor)
		var nv: int = int(hud.Jogo.armazem_tipos.get(1, 0))
		var preco := {0: 100, 1: 1000, 2: 10000}
		hud.Jogo.armazem_npc = eid
		hud.Jogo.armazem_modo = 0
		if not preco.has(nv):
			hud.mundo.aviso_rapido("O cofre ja esta no maximo.")
			return
		hud.confirmar("Expandir o cofre do personagem (+8 casas) por %s de ouro?" % JanelaInventario._milhar(preco[nv]),
			func(): hud.Jogo.armazem_expandir())


# ---------------------------------------------------------------- lista que rola com o dedo
## ScrollContainer com uma coluna; arrastar o dedo para cima/baixo rola, e o toque que rolou nao aperta botao.
class ListaRolavel extends ScrollContainer:
	var caixa: VBoxContainer
	var rolou := false
	var _dedo := -1
	var _y0 := 0.0
	func _init():
		horizontal_scroll_mode = SCROLL_MODE_DISABLED
		caixa = VBoxContainer.new()
		caixa.add_theme_constant_override("separation", 3)
		add_child(caixa)
	func _ready():
		caixa.custom_minimum_size = Vector2(size.x - 10, 0)
	func _input(e):
		if e is InputEventScreenTouch:
			if e.pressed and get_global_rect().has_point(e.position):
				_dedo = e.index
				_y0 = e.position.y
				rolou = false
			elif not e.pressed and e.index == _dedo:
				_dedo = -1
		elif e is InputEventScreenDrag and e.index == _dedo:
			if rolou or absf(e.position.y - _y0) > 12:
				rolou = true
				scroll_vertical -= int(e.relative.y / maxf(0.1, get_global_transform().get_scale().y))
	func limpar():
		for c in caixa.get_children():
			c.queue_free()
	## linha clicavel (botao plano); cb nao roda se o toque foi uma rolagem
	func linha(t: String, cb: Callable, cor := Color(1, 0.95, 0.85), tam_fonte := 14, recuo := 0) -> Button:
		var b := Button.new()
		b.text = ("    ".repeat(recuo)) + t
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.flat = true
		b.clip_text = true
		b.focus_mode = FOCUS_NONE
		b.mouse_filter = MOUSE_FILTER_PASS
		b.custom_minimum_size = Vector2(size.x - 12, tam_fonte + 14)
		b.add_theme_font_size_override("font_size", tam_fonte)
		b.add_theme_color_override("font_color", cor)
		b.pressed.connect(func():
			if rolou:
				rolou = false
				return
			cb.call())
		caixa.add_child(b)
		return b

# ---------------------------------------------------------------- artesanato (janela do PC: Contents_Making GUI 32019)
## Esquerda: receitas do NPC por grupo (tocar no grupo abre/fecha). Direita em cima: produto (icone, nome, ouro,
## chance); direita embaixo: materiais com quantos tem / precisa. Embaixo: quantas vezes, Combinar, Fechar.
## Pacote: C 06/16 (eid, NPC, receita, 0x6f); S 06/16 codigo. "Combinar N vezes" manda um por vez, esperando a resposta.
class JanelaArtesanato extends Janela:
	var lista: ListaRolavel
	var _sel := -1
	var _abertos := {}
	var _prod: RichTextLabel
	var _ic: TextureRect
	var _mats: ListaRolavel
	var _n := 1
	var _ln: Label
	var _faltam := 0
	var _btn: Button
	func _init():
		titulo = "Artesanato"
		tam = Vector2(720, 470)
	func montar():
		titulo = "Artesanato - " + hud.nome_npc(int(dados.get("npc", 0)))
		lista = ListaRolavel.new()
		lista.size = Vector2(300, corpo.size.y - 48)
		corpo.add_child(lista)
		var fundo := ColorRect.new()
		fundo.color = Color(0, 0, 0, 0.35)
		fundo.position = Vector2(310, 0)
		fundo.size = Vector2(corpo.size.x - 310, 150)
		corpo.add_child(fundo)
		_ic = TextureRect.new()
		_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_ic.position = Vector2(318, 10)
		_ic.size = Vector2(56, 56)
		corpo.add_child(_ic)
		_prod = RichTextLabel.new()
		_prod.bbcode_enabled = true
		_prod.position = Vector2(384, 6)
		_prod.size = Vector2(corpo.size.x - 390, 140)
		_prod.add_theme_font_size_override("normal_font_size", 14)
		corpo.add_child(_prod)
		var tm := Label.new()
		tm.text = "Materiais"
		tm.position = Vector2(312, 156)
		tm.add_theme_font_size_override("font_size", 14)
		tm.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
		corpo.add_child(tm)
		_mats = ListaRolavel.new()
		_mats.position = Vector2(310, 180)
		_mats.size = Vector2(corpo.size.x - 310, corpo.size.y - 230)
		corpo.add_child(_mats)
		var h := HBoxContainer.new()
		h.position = Vector2(310, corpo.size.y - 42)
		h.add_theme_constant_override("separation", 6)
		corpo.add_child(h)
		for t in [["-", -1], ["+", 1], ["+10", 10]]:
			var b := botao(t[0], 40)
			b.pressed.connect(func():
				_n = clampi(_n + t[1], 1, 99)
				_ln.text = "%d x" % _n)
			h.add_child(b)
		_ln = Label.new()
		_ln.text = "1 x"
		_ln.custom_minimum_size = Vector2(40, 0)
		_ln.add_theme_font_size_override("font_size", 16)
		h.add_child(_ln)
		_btn = botao("Combinar", 100)
		_btn.pressed.connect(_combinar)
		h.add_child(_btn)
		var fe := botao("Fechar", 76)
		fe.pressed.connect(func(): hud.fechar(nome))
		h.add_child(fe)
		hud.Jogo.inventario_mudou.connect(_mostrar)
		hud.Jogo.artesanato_feito.connect(_resposta)
		_montar_lista()
	func _receitas() -> Array:
		return hud.Missoes.artesanato()["npc"].get(str(int(dados.get("npc", 0))), [])
	func _montar_lista():
		lista.limpar()
		var R: Dictionary = hud.Missoes.artesanato()["r"]
		var grupos := {}
		var ordem := []
		for id in _receitas():
			var r = R.get(str(int(id)))
			if r == null:
				continue
			var g: String = r[4]
			if not grupos.has(g):
				grupos[g] = []
				ordem.append(g)
			grupos[g].append(int(id))
		if _abertos.is_empty() and not ordem.is_empty():
			_abertos[ordem[0]] = true
		for g in ordem:
			var gg: String = g
			lista.linha(("- " if _abertos.has(gg) else "+ ") + gg, func():
				if _abertos.has(gg):
					_abertos.erase(gg)
				else:
					_abertos[gg] = true
				_montar_lista(), Color(1, 0.8, 0.4), 15)
			if _abertos.has(gg):
				for id in grupos[gg]:
					var rid: int = id
					var b := lista.linha(String(R[str(rid)][5]), func():
						_sel = rid
						_montar_lista()
						_mostrar(), Color(0.6, 1, 0.6) if rid == _sel else Color(1, 0.95, 0.85), 13, 1)
		if _sel < 0 and not _receitas().is_empty():
			_sel = int(_receitas()[0])
			_mostrar()
	func _mostrar():
		if _mats == null or _sel < 0:
			return
		var r: Array = hud.Missoes.artesanato()["r"].get(str(_sel), [])
		if r.is_empty():
			return
		var it := int(r[0])
		_ic.texture = hud.Itens.icone(it)
		var ok_ouro: bool = hud.Jogo.ouro() >= int(r[1])
		var nm_it: String = hud.Itens.info(it)["nome"]
		var extra := "" if String(r[5]) == nm_it else String(r[5]) + "\n"
		_prod.text = "[color=#ffe8a0][b]%s[/b][/color]\n%sCusto: [color=%s]%s de ouro[/color]\nChance de sucesso: %s%%" % [
			nm_it, extra, "#ffff80" if ok_ouro else "#ff5050", JanelaInventario._milhar(int(r[1])), str(r[2])]
		_mats.limpar()
		for m in r[3]:
			var tem: int = hud.Jogo.contar_item(int(m[0]))
			var cor := Color(0.6, 1, 0.6) if tem >= int(m[1]) else Color(1, 0.5, 0.45)
			var mid: int = int(m[0])
			_mats.linha("%s   %d / %d" % [hud.Itens.info(mid)["nome"], tem, int(m[1])], func():
				hud.abrir("item", {"item": mid, "qtd": 1, "so_ver": true}), cor, 13)
	func _combinar():
		if _sel < 0:
			return
		_faltam = _n
		_btn.disabled = true
		hud.Jogo.artesanato(int(dados.get("eid", 0)), _sel)
	func _resposta(_rec: int, cod: int):
		var nm: String = hud.Itens.info(int(hud.Missoes.artesanato()["r"].get(str(_sel), [0])[0]))["nome"]
		var msg := {0x6f: "Combinacao bem-sucedida: %s" % nm, 0x70: "Ouro insuficiente.", 0x71: "A mochila esta cheia.",
			0x72: "Faltam materiais.", 0x73: "Erro desconhecido.", 0x85: "A combinacao falhou."}
		hud.mundo.aviso_rapido(msg.get(cod, "Artesanato: codigo %d" % cod))
		_faltam -= 1
		if _faltam > 0 and (cod == 0x6f or cod == 0x85):
			hud.Jogo.artesanato(int(dados.get("eid", 0)), _sel)
		else:
			_faltam = 0
			_btn.disabled = false
		_mostrar()


# ================================================================ comunidade (PC: CGuiCommunityMenu GUI 10004)
## Cinco botoes, como no PC: Guilda, Amigos, Aluno, Procurar esquadrao, Bloqueados.
class JanelaComunidade extends Janela:
	func _init():
		titulo = "Comunidade"
		tam = Vector2(300, 330)
	func montar():
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		v.position = Vector2(20, 4)
		corpo.add_child(v)
		for b in [["Guilda", "guilda"], ["Amigos", "amigos"], ["Aluno", "aluno"], ["Procurar esquadrão", "procurar"], ["Bloqueados", "bloqueados"]]:
			var bt := botao(b[0], 216)
			bt.custom_minimum_size = Vector2(216, 40)
			bt.add_theme_font_size_override("font_size", 16)
			var alvo: String = b[1]
			bt.pressed.connect(func():
				hud.fechar(nome)
				hud.abrir(alvo))
			v.add_child(bt)

## campo de texto (PC GUI 28073 / 60017)
class JanelaTexto extends Janela:
	var e: LineEdit
	func _init():
		titulo = "Comunidade"
		tam = Vector2(420, 230)
	func montar():
		titulo = String(dados.get("titulo", titulo))
		var t := RichTextLabel.new()
		t.text = String(dados.get("texto", ""))
		t.size = Vector2(corpo.size.x, 44)
		t.add_theme_font_size_override("normal_font_size", 15)
		corpo.add_child(t)
		e = LineEdit.new()
		e.position = Vector2(20, 50)
		e.size = Vector2(corpo.size.x - 40, 40)
		e.text = String(dados.get("ini", ""))
		e.max_length = int(dados.get("max", 16))
		e.add_theme_font_size_override("font_size", 18)
		e.text_submitted.connect(func(_t): _ok())
		corpo.add_child(e)
		var h := HBoxContainer.new()
		h.position = Vector2(40, corpo.size.y - 44)
		h.add_theme_constant_override("separation", 12)
		corpo.add_child(h)
		var ok := botao("Confirmar", 130)
		ok.pressed.connect(_ok)
		h.add_child(ok)
		var c := botao("Cancelar", 130)
		c.pressed.connect(func(): hud.fechar(nome))
		h.add_child(c)
		e.grab_focus.call_deferred()
	func _ok():
		var v := e.text.strip_edges()
		hud.fechar(nome)
		if v != "":
			dados["ok"].call(v)

## menu ao tocar numa pessoa (PC CGuiFriendMenu GUI 28074: nome e ate 4 botoes)
class JanelaPessoa extends Janela:
	func _init():
		titulo = ""
		tam = Vector2(300, 300)
	func _ready():
		tam.y = 84 + 41 * dados.get("opcoes", []).size()
		super()
	func montar():
		titulo = String(dados.get("nome", ""))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 5)
		v.position = Vector2(18, 0)
		corpo.add_child(v)
		for op in dados.get("opcoes", []):
			var bt := botao(op[0], 220)
			bt.custom_minimum_size = Vector2(220, 36)
			bt.add_theme_font_size_override("font_size", 15)
			var cb: Callable = op[1]
			bt.pressed.connect(func():
				hud.fechar(nome)
				cb.call())
			v.add_child(bt)

## cabecalho de colunas + linhas que rolam com o dedo (as listas do PC: amigos 28079, guilda, bloqueados 60016)
class Tabela extends ListaRolavel:
	var colunas := []          # [[titulo, largura]]
	func cabecalho(pai: Control, pos: Vector2):
		var h := HBoxContainer.new()
		h.position = pos
		h.add_theme_constant_override("separation", 0)
		for c in colunas:
			var l := Label.new()
			l.text = c[0]
			l.custom_minimum_size = Vector2(c[1], 26)
			l.add_theme_font_size_override("font_size", 14)
			l.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
			h.add_child(l)
		pai.add_child(h)
	func fila(valores: Array, cb: Callable, cor := Color(1, 0.95, 0.85)) -> Button:
		var t := ""
		var b := linha("", cb, cor, 14)
		b.text = ""
		var h := HBoxContainer.new()
		h.mouse_filter = MOUSE_FILTER_IGNORE
		h.add_theme_constant_override("separation", 0)
		h.position = Vector2(4, 4)
		for i in mini(valores.size(), colunas.size()):
			var l := Label.new()
			l.text = str(valores[i])
			l.clip_text = true
			l.custom_minimum_size = Vector2(colunas[i][1], 20)
			l.add_theme_font_size_override("font_size", 14)
			l.add_theme_color_override("font_color", cor)
			l.mouse_filter = MOUSE_FILTER_IGNORE
			h.add_child(l)
		b.add_child(h)
		return b

## Amigos (PC CGuiFriend GUI 28079): Nome, Nivel, Classe, Estado, Canal; "Mostrar off-line"; Adicionar amigo, Atualizar.
class JanelaAmigos extends Janela:
	var tab: Tabela
	var off: CheckBox
	var vazio: Label
	func _init():
		titulo = "Lista de amigos"
		tam = Vector2(620, 440)
	func montar():
		tab = Tabela.new()
		tab.colunas = [["Nome", 190], ["Nível", 70], ["Classe", 150], ["Estado", 90], ["Canal", 60]]
		tab.cabecalho(corpo, Vector2(6, 0))
		tab.position = Vector2(0, 28)
		tab.size = Vector2(corpo.size.x, corpo.size.y - 80)
		corpo.add_child(tab)
		vazio = Label.new()
		vazio.position = Vector2(10, 40)
		vazio.add_theme_font_size_override("font_size", 15)
		vazio.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
		corpo.add_child(vazio)
		var h := HBoxContainer.new()
		h.position = Vector2(0, corpo.size.y - 44)
		h.add_theme_constant_override("separation", 8)
		corpo.add_child(h)
		var ad := botao("Adicionar amigo", 170)
		ad.pressed.connect(func():
			hud.pedir_texto("Adicionar amigo", "Digite o nome do personagem que você quer adicionar:", func(v): hud.Jogo.amigo_pedir(v)))
		h.add_child(ad)
		var at := botao("Atualizar", 120)
		at.pressed.connect(atualizar)
		h.add_child(at)
		off = CheckBox.new()
		off.text = "Mostrar off-line"
		off.button_pressed = true
		off.add_theme_font_size_override("font_size", 14)
		off.toggled.connect(func(_b): atualizar())
		h.add_child(off)
		atualizar()
	func atualizar():
		if tab == null:
			return
		tab.limpar()
		var J = hud.Jogo
		var ids: Array = J.amigos.keys()
		ids.sort_custom(func(a, b): return int(J.amigos[a]["online"]) > int(J.amigos[b]["online"]) or (J.amigos[a]["online"] == J.amigos[b]["online"] and String(J.amigos[a]["nome"]) < String(J.amigos[b]["nome"])))
		var n := 0
		for id in ids:
			var f: Dictionary = J.amigos[id]
			if not f["online"] and not off.button_pressed:
				continue
			n += 1
			var fid: int = id
			var nm: String = f["nome"]
			tab.fila([nm, f["nivel"], J.nome_classe(int(f["classe"])), "Em linha" if f["online"] else "Off-line", "-"], func(): _menu(fid, nm, f["online"]),
				Color(0.65, 1, 0.65) if f["online"] else Color(0.65, 0.65, 0.65))
		vazio.text = "" if n else "A sua lista de amigos está vazia."
	func _menu(fid: int, nm: String, online: bool):
		var J = hud.Jogo
		var ops := []
		if online:
			ops.append(["Convidar para o esquadrão", func(): J.grupo_convidar(nm, fid)])
		ops.append(["Remover da lista", func(): hud.confirmar("Remover %s da lista de amigos?" % nm, func(): J.amigo_remover(fid))])
		ops.append(["Bloquear", func(): hud.mundo.aviso_rapido(J.bloquear(nm))])
		hud.abrir("pessoa", {"nome": nm, "opcoes": ops})

## Guilda (PC: CGuiGuildInfo + CGuiGuildMemberList): abas Informacoes e Membros; Convidar, Sair, Aviso, Dissolver.
class JanelaGuilda extends Janela:
	var aba := 0
	var area: Control
	var abas := []
	const CARGO := {5: "Mestre do Clan", 4: "Oficial do Clan", 3: "Membro 1", 2: "Membro 2", 1: "Membro 3"}
	func _init():
		titulo = "Guilda"
		tam = Vector2(640, 470)
	func montar():
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		corpo.add_child(h)
		for i in 2:
			var b := botao(["Informações", "Membros da guilda"][i], 180)
			b.toggle_mode = true
			b.button_pressed = i == aba
			b.pressed.connect(func():
				aba = i
				atualizar())
			h.add_child(b)
			abas.append(b)
		area = Control.new()
		area.position = Vector2(0, 46)
		area.size = Vector2(corpo.size.x, corpo.size.y - 46)
		corpo.add_child(area)
		atualizar()
	func _cargo(c: int) -> String:
		var g: Dictionary = hud.Jogo.guilda
		var nomes: Array = g.get("cargos", [])
		var i := c
		if i >= 0 and i < nomes.size() and String(nomes[i]) != "":
			return String(nomes[i])
		return CARGO.get(c, "Membro")
	func _meu_cargo() -> int:
		var m = hud.Jogo.guilda_membros.get(hud.Jogo.eid)
		return int(m["cargo"]) if m else 0
	func atualizar():
		if area == null:
			return
		for c in area.get_children():
			c.queue_free()
		for i in abas.size():
			abas[i].button_pressed = i == aba
		var J = hud.Jogo
		if J.guilda.is_empty():
			var t := RichTextLabel.new()
			t.bbcode_enabled = true
			t.size = area.size
			t.add_theme_font_size_override("normal_font_size", 16)
			t.text = "Você não é membro de uma guilda.\n\nPara criar uma guilda, fale com o NPC da guilda na cidade (nível 10 ou mais e 50.000 de ouro). Para entrar em uma, peça um convite ao mestre ou a um oficial."
			area.add_child(t)
			return
		if aba == 0:
			_info()
		else:
			_membros()
	func _info():
		var J = hud.Jogo
		var g: Dictionary = J.guilda
		var on := 0
		for m in J.guilda_membros.values():
			if int(m["mapa"]) != 0:
				on += 1
		var t := RichTextLabel.new()
		t.bbcode_enabled = true
		t.size = Vector2(area.size.x, area.size.y - 50)
		t.add_theme_font_size_override("normal_font_size", 16)
		t.text = "[color=#ffd890]Nome:[/color] %s\n[color=#ffd890]Mestre:[/color] %s\n[color=#ffd890]Nível:[/color] %d\n[color=#ffd890]Pontos da guilda:[/color] %d\n[color=#ffd890]Membros:[/color] %d (%d em linha)\n\n[color=#ffd890]Aviso:[/color]\n%s" % [
			g["nome"], g["nome_mestre"], int(g["nivel"]), int(g["pontos"]), J.guilda_membros.size(), on, String(g["aviso"]) if String(g["aviso"]) != "" else "-"]
		area.add_child(t)
		var h := HBoxContainer.new()
		h.position = Vector2(0, area.size.y - 44)
		h.add_theme_constant_override("separation", 8)
		area.add_child(h)
		var c := _meu_cargo()
		if c >= 4:
			var cv := botao("Convidar", 120)
			cv.pressed.connect(func(): hud.pedir_texto("Convidar para a guilda", "Nome do personagem:", func(v): J.guilda_convidar(v)))
			h.add_child(cv)
			var av := botao("Editar aviso", 140)
			av.pressed.connect(func(): hud.pedir_texto("Aviso da guilda", "Novo aviso da guilda:", func(v): J.guilda_aviso(v), String(g["aviso"]), 250))
			h.add_child(av)
		if c == 5:
			var ds := botao("Dissolver", 120)
			ds.pressed.connect(func(): J.guilda_dissolver())
			h.add_child(ds)
		else:
			var sa := botao("Sair da guilda", 150)
			sa.pressed.connect(func(): hud.confirmar("Sair da guilda %s?" % g["nome"], func(): J.guilda_sair()))
			h.add_child(sa)
	func _membros():
		var J = hud.Jogo
		var tab := Tabela.new()
		tab.colunas = [["Nome", 180], ["Nível", 60], ["Classe", 150], ["Cargo", 130], ["Estado", 70]]
		tab.cabecalho(area, Vector2(6, 0))
		tab.position = Vector2(0, 28)
		tab.size = Vector2(area.size.x, area.size.y - 28)
		area.add_child(tab)
		var ids: Array = J.guilda_membros.keys()
		ids.sort_custom(func(a, b):
			var ma: Dictionary = J.guilda_membros[a]
			var mb: Dictionary = J.guilda_membros[b]
			if int(ma["cargo"]) != int(mb["cargo"]):
				return int(ma["cargo"]) > int(mb["cargo"])
			return String(ma["nome"]) < String(mb["nome"]))
		var meu := _meu_cargo()
		for id in ids:
			var m: Dictionary = J.guilda_membros[id]
			var on := int(m["mapa"]) != 0
			var mid: int = id
			var nm: String = m["nome"]
			var cg := int(m["cargo"])
			tab.fila([nm, m["nivel"], J.nome_classe(int(m["classe"])), _cargo(cg), "Em linha" if on else "Off-line"], func(): _menu(mid, nm, cg, on, meu),
				Color(0.65, 1, 0.65) if on else Color(0.65, 0.65, 0.65))
	func _menu(mid: int, nm: String, cg: int, on: bool, meu: int):
		var J = hud.Jogo
		if mid == J.eid:
			return
		var ops := []
		if on:
			ops.append(["Convidar para o esquadrão", func(): J.grupo_convidar(nm, mid)])
			ops.append(["Adicionar amigo", func(): J.amigo_pedir(nm)])
		if meu == 5:
			for c in [4, 3, 2, 1]:
				if c != cg:
					var cc: int = c
					ops.append(["Cargo: " + _cargo(c), func(): J.guilda_cargo(mid, cc)])
		if meu >= 4 and cg < meu:
			ops.append(["Expulsar", func(): hud.confirmar("Expulsar %s da guilda?" % nm, func(): J.guilda_sair(mid))])
		if ops.is_empty():
			return
		hud.abrir("pessoa", {"nome": nm, "opcoes": ops})

## Aluno (PC CGuiMentor GUI 29490): blocos "Mestre" e "Alunos", botoes "Encontre um mestre"/"Encontre um aluno" e Fechar.
## O servidor ainda nao tem o sistema de mestre e aluno: a janela mostra as regras do PC e avisa.
class JanelaAluno extends Janela:
	func _init():
		titulo = "Aluno"
		tam = Vector2(500, 470)
	func montar():
		var J = hud.Jogo
		var t := RichTextLabel.new()
		t.bbcode_enabled = true
		t.size = Vector2(corpo.size.x, corpo.size.y - 50)
		t.add_theme_font_size_override("normal_font_size", 15)
		t.text = "[color=#ffd890]Mestre[/color]\nNome: -\nNível: -\nClasse: -\n\n[color=#ffd890]Alunos[/color]\nNome: -\nNível: -\nClasse: -\n\n[color=#bbbbbb]O aluno pode ser um personagem até o nível 40. Ao chegar ao nível 50, o treino acaba e mestre e aluno ganham um presente.[/color]"
		corpo.add_child(t)
		var h := HBoxContainer.new()
		h.position = Vector2(0, corpo.size.y - 44)
		h.add_theme_constant_override("separation", 8)
		corpo.add_child(h)
		var b := botao("Encontre um mestre" if J.nivel <= 40 else "Encontre um aluno", 200)
		b.pressed.connect(func(): hud.mundo.aviso_rapido("Mestre e aluno: o servidor ainda não tem este sistema."))
		h.add_child(b)
		var f := botao("Fechar", 120)
		f.pressed.connect(func(): hud.fechar(nome))
		h.add_child(f)

## Procurar esquadrao (PC CGuiPartySearch GUI 29477): zona, lista (No., Titulo, Lider, Zona, Nivel, Quan.),
## Na fila / Cadastre-se / Entrada rapida / Participar / Atualizar. O servidor ainda nao tem a lista de esquadroes.
class JanelaProcurar extends Janela:
	func _init():
		titulo = "Procurar esquadrão"
		tam = Vector2(700, 470)
	func montar():
		var tab := Tabela.new()
		tab.colunas = [["No.", 50], ["Título", 220], ["Líder", 120], ["Zona", 110], ["Nível", 70], ["Quan.", 60]]
		var z := Label.new()
		z.text = "Zona: Todas as zonas"
		z.add_theme_font_size_override("font_size", 15)
		corpo.add_child(z)
		var at := botao("Atualizar", 110)
		at.position = Vector2(corpo.size.x - 110, -4)
		corpo.add_child(at)
		tab.cabecalho(corpo, Vector2(6, 36))
		tab.position = Vector2(0, 64)
		tab.size = Vector2(corpo.size.x, corpo.size.y - 116)
		corpo.add_child(tab)
		var v := Label.new()
		v.text = "No momento, não há unidades recrutando pessoas."
		v.position = Vector2(10, 76)
		v.add_theme_font_size_override("font_size", 15)
		v.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
		corpo.add_child(v)
		var h := HBoxContainer.new()
		h.position = Vector2(0, corpo.size.y - 44)
		h.add_theme_constant_override("separation", 8)
		corpo.add_child(h)
		var aviso := func(): hud.mundo.aviso_rapido("Procurar esquadrão: o servidor ainda não tem a lista de esquadrões.")
		at.pressed.connect(aviso)
		for t in ["Na fila", "Cadastre-se", "Entrada rápida", "Participar"]:
			var b := botao(t, 140)
			b.pressed.connect(aviso)
			h.add_child(b)
		if not hud.Jogo.grupo.is_empty():
			var s := botao("Sair do esquadrão", 160)
			s.pressed.connect(func(): hud.Jogo.grupo_sair())
			corpo.add_child(s)
			s.position = Vector2(corpo.size.x - 160, corpo.size.y - 88)

## Bloqueados (PC CGuiBlockList GUI 60016): lista de nomes, Bloquear / Desbloquear (no maximo 30).
## A conversa e os convites desses nomes nao aparecem.
class JanelaBloqueados extends Janela:
	var tab: Tabela
	var sel := ""
	var vazio: Label
	func _init():
		titulo = "Bloqueados"
		tam = Vector2(400, 470)
	func montar():
		tab = Tabela.new()
		tab.colunas = [["Nome", 320]]
		tab.cabecalho(corpo, Vector2(6, 0))
		tab.position = Vector2(0, 28)
		tab.size = Vector2(corpo.size.x, corpo.size.y - 80)
		corpo.add_child(tab)
		vazio = Label.new()
		vazio.position = Vector2(10, 40)
		vazio.add_theme_font_size_override("font_size", 15)
		vazio.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
		corpo.add_child(vazio)
		var h := HBoxContainer.new()
		h.position = Vector2(0, corpo.size.y - 44)
		h.add_theme_constant_override("separation", 10)
		corpo.add_child(h)
		var bq := botao("Bloquear", 150)
		bq.pressed.connect(func():
			hud.pedir_texto("Bloquear", "Digite a conta que você deseja bloquear.", func(v):
				var r: String = hud.Jogo.bloquear(v)
				if r != "":
					hud.mundo.aviso_rapido(r)
				atualizar()))
		h.add_child(bq)
		var db := botao("Desbloquear", 150)
		db.pressed.connect(func():
			if sel == "":
				hud.mundo.aviso_rapido("Selecione a conta que você deseja desbloquear.")
				return
			var s0 := sel
			hud.confirmar("Desbloquear conta %s?" % s0, func():
				hud.Jogo.desbloquear(s0)
				sel = ""
				atualizar()))
		h.add_child(db)
		atualizar()
	func atualizar():
		if tab == null:
			return
		tab.limpar()
		for n in hud.Jogo.bloqueados:
			var nn: String = n
			tab.fila([nn], func():
				sel = nn
				atualizar(), Color(0.6, 1, 0.6) if nn == sel else Color(1, 0.95, 0.85))
		vazio.text = "" if hud.Jogo.bloqueados.size() else "Nenhum nome bloqueado."


# ================================================================ janelas dos NPCs
## Caixa de correio (PC CGuiPostBox GUI 14050 / carta recebida 14065): lista de cartas (De, Tema, Data), ler,
## anexos (itens e ouro) com "Pegar". No PC as cartas so se leem na Caixa de correio.
class JanelaCorreio extends Janela:
	var tab: Tabela
	var ler: RichTextLabel
	var pegar: Button
	var vazio: Label
	func _init():
		titulo = "Caixa de correio"
		tam = Vector2(760, 470)
	func montar():
		tab = Tabela.new()
		tab.colunas = [["De", 110], ["Tema", 170], ["Data", 90]]
		tab.cabecalho(corpo, Vector2(6, 0))
		tab.position = Vector2(0, 28)
		tab.size = Vector2(380, corpo.size.y - 28)
		corpo.add_child(tab)
		vazio = Label.new()
		vazio.position = Vector2(10, 40)
		vazio.add_theme_font_size_override("font_size", 15)
		vazio.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
		corpo.add_child(vazio)
		var f := ColorRect.new()
		f.color = Color(0, 0, 0, 0.35)
		f.position = Vector2(390, 0)
		f.size = Vector2(corpo.size.x - 390, corpo.size.y - 50)
		corpo.add_child(f)
		ler = RichTextLabel.new()
		ler.bbcode_enabled = true
		ler.position = Vector2(398, 6)
		ler.size = Vector2(corpo.size.x - 406, corpo.size.y - 62)
		ler.add_theme_font_size_override("normal_font_size", 14)
		corpo.add_child(ler)
		pegar = botao("Pegar anexos", 170)
		pegar.position = Vector2(390, corpo.size.y - 42)
		pegar.pressed.connect(func():
			if not hud.Jogo.carta.is_empty():
				hud.Jogo.correio_pegar(hud.Jogo.carta))
		corpo.add_child(pegar)
		hud.Jogo.correio_mudou.connect(atualizar)
		hud.Jogo.carta = {}
		hud.Jogo.correio_lista()
		atualizar()
	func atualizar():
		if tab == null:
			return
		var J = hud.Jogo
		tab.limpar()
		for c in J.cartas:
			var cc: Dictionary = c
			var cor := Color(0.65, 0.65, 0.65) if c["lida"] else Color(1, 0.95, 0.85)
			tab.fila([("[+] " if c["anexo"] else "") + String(c["de"]), c["tema"], c["data"]], func(): J.correio_ler(cc),
				Color(0.6, 1, 0.6) if J.carta.get("id", -1) == c["id"] else cor)
		vazio.text = "" if J.cartas.size() else "Não há cartas."
		var k: Dictionary = J.carta
		if k.is_empty():
			ler.text = "[color=#bbbbbb]Toque numa carta para ler.[/color]"
			pegar.visible = false
			return
		var t := "[color=#ffd890]De:[/color] %s\n[color=#ffd890]Tema:[/color] %s\n[color=#ffd890]Data:[/color] %s\n\n%s" % [k["de"], k["tema"], k.get("data", ""), k["texto"]]
		var anexo := false
		if int(k.get("ouro", 0)) > 0:
			t += "\n\n[color=#ffff80]Ouro: %s[/color]" % JanelaInventario._milhar(int(k["ouro"]))
			anexo = true
		if not k["itens"].is_empty():
			t += "\n\n[color=#ffd890]Itens:[/color]"
			for it in k["itens"]:
				t += "\n  %s x%d" % [hud.Itens.info(int(it[0]))["nome"], int(it[1])]
			anexo = true
		ler.text = t
		pegar.visible = anexo

## Teleporte do NPC (lista do PC: mapWarp.lod: destinos e precos deste NPC). Pacote 04/07.
class JanelaTeleporte extends Janela:
	func _init():
		titulo = "Teleporte"
		tam = Vector2(520, 440)
	func montar():
		var npc := int(dados.get("npc", 0))
		titulo = "Teleporte - " + hud.nome_npc(npc)
		var tab := Tabela.new()
		tab.colunas = [["Destino", 330], ["Preço", 120]]
		tab.cabecalho(corpo, Vector2(6, 0))
		tab.position = Vector2(0, 28)
		tab.size = Vector2(corpo.size.x, corpo.size.y - 28)
		corpo.add_child(tab)
		var ouro: int = hud.Jogo.ouro()
		for d in hud.Missoes.extras()["tp"].get(str(npc), []):
			var dest: int = int(d[0])
			var preco: int = int(d[1])
			var nm: String = d[2]
			tab.fila([nm, JanelaInventario._milhar(preco) if preco > 0 else "Grátis"], func():
				if preco > hud.Jogo.ouro():
					hud.mundo.aviso_rapido("Ouro insuficiente.")
					return
				hud.confirmar("Ir para %s?%s" % [nm, (" (%s de ouro)" % JanelaInventario._milhar(preco)) if preco > 0 else ""], func():
					hud.fechar(nome)
					hud.Jogo.teleporte(int(dados.get("eid", 0)), dest)),
				Color(1, 0.95, 0.85) if preco <= ouro else Color(1, 0.5, 0.45))

## Troca aleatoria / Carloto (tipo 9: 10 conchas por um objeto de valor aleatorio, GUI 32005) e
## Coletando fragmentos de flor (tipo 10, GUI 32004: duas trocas de fragmentos de fletta). Pacote 06/14.
class JanelaTroca extends Janela:
	var info: RichTextLabel
	var tipo := 9
	var bts: HBoxContainer
	func _init():
		titulo = "Troca aleatória"
		tam = Vector2(520, 400)
	func montar():
		tipo = int(dados.get("tipo", 9))
		titulo = String(dados.get("titulo", titulo))
		info = RichTextLabel.new()
		info.bbcode_enabled = true
		info.size = Vector2(corpo.size.x, corpo.size.y - 52)
		info.add_theme_font_size_override("normal_font_size", 15)
		corpo.add_child(info)
		bts = HBoxContainer.new()
		bts.position = Vector2(0, corpo.size.y - 44)
		bts.add_theme_constant_override("separation", 8)
		corpo.add_child(bts)
		var E: Dictionary = hud.Missoes.extras()
		if tipo == 9:
			var b := botao("Trocar", 140)
			b.pressed.connect(func(): hud.Jogo.trocar(int(dados.get("eid", 0)), 9, 0))
			bts.add_child(b)
		else:
			for k in E["peixe"].keys():
				var kk := int(k)
				var b := botao("Troca %s" % ["A", "B", "C", "D"][clampi(kk - 1, 0, 3)], 140)
				b.pressed.connect(func(): hud.Jogo.trocar(int(dados.get("eid", 0)), 10, kk))
				bts.add_child(b)
		var f := botao("Fechar", 110)
		f.pressed.connect(func(): hud.fechar(nome))
		bts.add_child(f)
		hud.Jogo.inventario_mudou.connect(atualizar)
		hud.Jogo.resposta_npc.connect(_resposta)
		atualizar()
	func _tem(lista: Array) -> String:
		var t := ""
		for g in lista:
			var n: int = hud.Jogo.contar_item(int(g[0]))
			t += "\n  [color=%s]%s  %d / %d[/color]" % ["#90ff90" if n >= int(g[1]) else "#ff7060", hud.Itens.info(int(g[0]))["nome"], n, int(g[1])]
		return t
	func atualizar():
		if info == null:
			return
		var E: Dictionary = hud.Missoes.extras()
		if tipo == 9:
			var t := "Com o uso de conchas, é possível adquirir um objeto com valor aleatório.\n\n[color=#ffd890]Necessário:[/color]" + _tem(E["troca"].get("give", []))
			t += "\n\n[color=#ffd890]Chances:[/color]"
			for x in E["troca"].get("tiers", []):
				t += "\n  %s  %d%%" % [x[0], int(x[1])]
			info.text = t
		else:
			var t := "Troque fragmentos de flor por outros objetos."
			for k in E["peixe"].keys():
				var v: Array = E["peixe"][k]
				t += "\n\n[color=#ffd890]Troca %s - necessário:[/color]" % ["A", "B", "C", "D"][clampi(int(k) - 1, 0, 3)] + _tem(v[0])
				for o in v[1]:
					if int(o[1]) != 0:
						t += "\n  %d%%: %s x%d" % [int(o[0]), hud.Itens.info(int(o[1]))["nome"], int(o[2])]
					elif int(o[0]) > 0:
						t += "\n  %d%%: falha" % int(o[0])
			info.text = t
	func _resposta(tp: String, cod: int, valor: int):
		if tp != "troca":
			return
		match cod:
			0x69:
				hud.mundo.aviso_rapido("Sucesso. Você adquiriu: %s" % hud.Itens.info(valor)["nome"])
			0x0b:
				hud.mundo.aviso_rapido("Não há espaço na mochila.")
			0x6b:
				hud.mundo.aviso_rapido("Não há artigos suficientes.")
			0x6c:
				hud.mundo.aviso_rapido("Falhou.")

## O encanto das flores (Oliver; PC "Objetos da flor mágica"): armas e armaduras de fletta por grau.
## Cada receita: itens de grau anterior + materiais + ouro, chance de sucesso. Pacote 06/18.
class JanelaFlores extends Janela:
	var lista: ListaRolavel
	var info: RichTextLabel
	var sel := -1
	var btn: Button
	func _init():
		titulo = "O encanto das flores"
		tam = Vector2(720, 450)
	func montar():
		lista = ListaRolavel.new()
		lista.size = Vector2(260, corpo.size.y)
		corpo.add_child(lista)
		var f := ColorRect.new()
		f.color = Color(0, 0, 0, 0.35)
		f.position = Vector2(270, 0)
		f.size = Vector2(corpo.size.x - 270, corpo.size.y - 50)
		corpo.add_child(f)
		info = RichTextLabel.new()
		info.bbcode_enabled = true
		info.position = Vector2(278, 6)
		info.size = Vector2(corpo.size.x - 286, corpo.size.y - 62)
		info.add_theme_font_size_override("normal_font_size", 14)
		corpo.add_child(info)
		btn = botao("Encantar", 130)
		btn.position = Vector2(270, corpo.size.y - 42)
		btn.pressed.connect(func():
			if sel < 0:
				return
			var r: Array = hud.Missoes.extras()["flores"][sel]
			hud.confirmar("Encantar %s grau %d por %s de ouro?" % [hud.Itens.info(int(r[2]))["nome"], int(r[0]), JanelaInventario._milhar(int(r[3]))],
				func(): hud.Jogo.flores(int(r[0]), int(r[1]))))
		corpo.add_child(btn)
		hud.Jogo.inventario_mudou.connect(atualizar)
		hud.Jogo.resposta_npc.connect(_resposta)
		atualizar()
	func atualizar():
		if lista == null:
			return
		lista.limpar()
		var F: Array = hud.Missoes.extras()["flores"]
		for i in F.size():
			var r: Array = F[i]
			var ii := i
			lista.linha("%s  (grau %d)" % [hud.Itens.info(int(r[2]))["nome"], int(r[0])], func():
				sel = ii
				atualizar(), Color(0.6, 1, 0.6) if i == sel else Color(1, 0.95, 0.85), 14)
		if sel < 0:
			info.text = "[color=#bbbbbb]Escolha uma lista.[/color]"
			btn.disabled = true
			return
		btn.disabled = false
		var r: Array = F[sel]
		var J = hud.Jogo
		var t := "[color=#ffe8a0][b]%s[/b][/color]  grau %d\nCusto: [color=%s]%s de ouro[/color]\nSucesso: %s%%   Falha sem perder: %s%%   Perder os itens: %s%%\n\n[color=#ffd890]Necessário:[/color]" % [
			hud.Itens.info(int(r[2]))["nome"], int(r[0]), "#ffff80" if J.ouro() >= int(r[3]) else "#ff5050", JanelaInventario._milhar(int(r[3])),
			str(r[4]), str(r[5]), str(snappedf(100.0 - float(r[4]) - float(r[5]), 0.1))]
		for nd in r[6]:
			var n: int = J.contar_grau(int(nd[0]), int(nd[1])) if int(nd[1]) > 0 else J.contar_item(int(nd[0]))
			t += "\n  [color=%s]%s%s  %d / %d[/color]" % ["#90ff90" if n >= int(nd[2]) else "#ff7060", hud.Itens.info(int(nd[0]))["nome"],
				(" (grau %d)" % int(nd[1])) if int(nd[1]) > 0 else "", n, int(nd[2])]
		info.text = t
	func _resposta(tp: String, cod: int, _v: int):
		if tp != "flores":
			return
		hud.mundo.aviso_rapido({0x79: "O encantamento foi bem sucedido.", 0x7a: "O encanto terminou em fracasso (os itens ficaram).",
			0x7b: "O encanto terminou em fracasso e os itens se perderam.", 0x7c: "Não foi possível encantar."}.get(cod, "Código %d" % cod))

## Desenvolver uma classe (Kielias; regras do PC classChange.lod: nova classe ou etapa, nivel, ouro). Pacote 08/03.
class JanelaClasse extends Janela:
	var info: RichTextLabel
	var bts: VBoxContainer
	func _init():
		titulo = "Desenvolver uma classe"
		tam = Vector2(560, 450)
	func montar():
		info = RichTextLabel.new()
		info.bbcode_enabled = true
		info.size = Vector2(corpo.size.x, 150)
		info.add_theme_font_size_override("normal_font_size", 15)
		corpo.add_child(info)
		bts = VBoxContainer.new()
		bts.position = Vector2(40, 156)
		bts.add_theme_constant_override("separation", 6)
		corpo.add_child(bts)
		hud.Jogo.resposta_npc.connect(_resposta)
		atualizar()
	func _opcoes() -> Array:
		var J = hud.Jogo
		var out := []
		for r in hud.Missoes.extras()["classe"]:
			if int(r[2]) != J.classe:
				continue
			if int(r[0]) != J.classe and int(r[1]) == 0:
				out.append(r)
			elif int(r[0]) == J.classe and int(r[1]) == J.ranque + 1:
				out.append(r)
		return out
	func atualizar():
		if info == null:
			return
		for c in bts.get_children():
			c.queue_free()
		var J = hud.Jogo
		var op := _opcoes()
		var t := "[color=#ffd890]Classe atual:[/color] %s   [color=#ffd890]Etapa:[/color] %d   [color=#ffd890]Nível:[/color] %d\n" % [J.nome_classe(J.classe), J.ranque, J.nivel]
		if op.is_empty():
			t += "\nNão há desenvolvimento de classe disponível agora."
		else:
			t += "\nEscolha o desenvolvimento:"
		info.text = t
		for r in op:
			var rr: Array = r
			var nova: int = int(r[0])
			var rq: int = 0 if nova != J.classe else int(r[1])
			var nome_op: String = (J.nome_classe(nova) if nova != J.classe else "%s - etapa %d" % [J.nome_classe(nova), int(r[1])])
			var ok: bool = J.nivel >= int(r[3]) and J.ouro() >= int(r[4])
			var b := botao("%s  (nível %d, %s de ouro)" % [nome_op, int(r[3]), JanelaInventario._milhar(int(r[4]))], 440)
			b.custom_minimum_size = Vector2(440, 38)
			b.add_theme_color_override("font_color", Color(1, 0.95, 0.85) if ok else Color(1, 0.5, 0.45))
			b.pressed.connect(func():
				if J.nivel < int(rr[3]):
					hud.mundo.aviso_rapido("Nível insuficiente (precisa do nível %d)." % int(rr[3]))
					return
				if J.ouro() < int(rr[4]):
					hud.mundo.aviso_rapido("Ouro insuficiente.")
					return
				hud.confirmar("Desenvolver para %s? (%s de ouro)" % [nome_op, JanelaInventario._milhar(int(rr[4]))], func(): J.mudar_classe(nova, rq)))
			bts.add_child(b)
	func _resposta(tp: String, cod: int, _v: int):
		if tp != "classe":
			return
		hud.mundo.aviso_rapido({0x11a: "Você agora é %s." % hud.Jogo.nome_classe(hud.Jogo.classe), 0x11b: "Erro de classe.",
			0x11c: "Ouro insuficiente.", 0x11d: "Nível insuficiente.", 0x11e: "Falta o item necessário."}.get(cod, "Código %d" % cod))
		atualizar()


## Janelas de equipamento do PC com casas para itens: Equipamento composto (06/4f), Desmontar (06/5e),
## Pedra da alma (06/4d), Caracteristicas do encanto (06/55), Transferencia de car. (06/59).
## Tocar numa casa abre a lista dos itens da mochila que servem; o botao manda o pacote do PC.
class JanelaSlots extends Janela:
	const MODOS := {
		"composto": ["Equipamento composto", ["Equipamento PK", "Equipamento comum"], "Combinar",
			"Junte uma peça PK com uma peça comum da mesma parte. A peça PK passa a dar o seu efeito à comum."],
		"desmontar": ["Desmontar o equipamento", ["Equipamento composto"], "Desmontar",
			"Separe a peça PK da peça comum em que ela foi combinada."],
		"pedra": ["Pedra da alma", ["Pedra da alma", "Peça de roupa"], "Colocar",
			"Coloque uma Pedra da alma numa peça de roupa permanente. O efeito dura 30 dias."],
		"caracteristicas": ["Características do encanto", ["Material", "Equipamento"], "Encantar",
			"Use pedras para dar características (amarelas) ao equipamento."],
		"transferencia": ["Transferência de car.", ["Extrair de:", "Para:", "Material"], "Transferir",
			"Atenção! O item original (na casa da esquerda) será destruído! As características brancas passam para o outro item."]}
	var modo := "composto"
	var esc := []            # registro escolhido em cada casa (ou {})
	var casas := []
	var lista: ListaRolavel
	var info: RichTextLabel
	var _aberta := -1
	func _init():
		tam = Vector2(560, 440)
	func montar():
		modo = String(dados.get("modo", "composto"))
		var m: Array = MODOS[modo]
		titulo = m[0]
		info = RichTextLabel.new()
		info.bbcode_enabled = true
		info.size = Vector2(corpo.size.x, 56)
		info.add_theme_font_size_override("normal_font_size", 14)
		info.text = m[3]
		corpo.add_child(info)
		var h := HBoxContainer.new()
		h.position = Vector2(0, 62)
		h.add_theme_constant_override("separation", 10)
		corpo.add_child(h)
		for i in m[1].size():
			esc.append({})
			var v := VBoxContainer.new()
			var l := Label.new()
			l.text = m[1][i]
			l.add_theme_font_size_override("font_size", 13)
			l.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
			v.add_child(l)
			var b := Button.new()
			b.custom_minimum_size = Vector2(160, 64)
			b.expand_icon = true
			b.add_theme_font_size_override("font_size", 12)
			b.clip_text = true
			var ii: int = i
			b.pressed.connect(func(): _escolher(ii))
			v.add_child(b)
			casas.append(b)
			h.add_child(v)
		lista = ListaRolavel.new()
		lista.position = Vector2(0, 160)
		lista.size = Vector2(corpo.size.x, corpo.size.y - 212)
		corpo.add_child(lista)
		var hb := HBoxContainer.new()
		hb.position = Vector2(0, corpo.size.y - 44)
		hb.add_theme_constant_override("separation", 8)
		corpo.add_child(hb)
		var ok := botao(m[2], 140)
		ok.pressed.connect(_executar)
		hb.add_child(ok)
		var f := botao("Fechar", 110)
		f.pressed.connect(func(): hud.fechar(nome))
		hb.add_child(f)
		hud.Jogo.resposta_npc.connect(_resposta)
		hud.Jogo.inventario_mudou.connect(_conferir)
		_desenhar()
	func _serve(i: int, v: Dictionary) -> bool:
		var inf: Dictionary = hud.Itens.info(int(v["item"]))
		var equip := int(inf.get("tipo", 0)) == 1
		match modo:
			"composto", "desmontar":
				return equip
			"pedra":
				return (i == 0 and String(inf.get("nome", "")).to_lower().begins_with("pedra da alma")) or (i == 1 and int(inf.get("slot", 0)) in [26, 27, 28, 29])
			"caracteristicas":
				return (i == 0 and not equip) or (i == 1 and equip)
			"transferencia":
				return (i < 2 and equip) or (i == 2 and not equip)
		return true
	func _escolher(i: int):
		_aberta = i
		lista.limpar()
		var usados := []
		for e in esc:
			if not e.is_empty():
				usados.append("%d:%d" % [int(e["c"]), int(e["s"])])
		var n := 0
		for k in hud.Jogo.inventario:
			var v: Dictionary = hud.Jogo.inventario[k]
			if int(v["c"]) == 0 or int(v["item"]) == 999999 or k in usados or not _serve(i, v):
				continue
			n += 1
			var vv := v
			var rf: int = hud.Itens.reforco(v.get("rec", PackedByteArray()))
			lista.linha("%s%s%s" % [hud.Itens.info(int(v["item"]))["nome"], (" +%d" % rf) if rf > 0 else "", (" x%d" % int(v["qtd"])) if int(v["qtd"]) > 1 else ""], func():
				esc[i] = vv
				lista.limpar()
				_desenhar(), Color(1, 0.95, 0.85), 14)
		if n == 0:
			lista.linha("Nenhum item da mochila serve nesta casa.", func(): pass, Color(0.7, 0.7, 0.7), 14)
		if not esc[i].is_empty():
			lista.linha("(tirar da casa)", func():
				esc[i] = {}
				lista.limpar()
				_desenhar(), Color(1, 0.6, 0.5), 14)
	func _desenhar():
		for i in casas.size():
			var b: Button = casas[i]
			if esc[i].is_empty():
				b.icon = null
				b.text = "Tocar para escolher"
			else:
				b.icon = hud.Itens.icone(int(esc[i]["item"]))
				b.text = String(hud.Itens.info(int(esc[i]["item"]))["nome"])
	func _conferir():
		# o item saiu da mochila (usado ou destruido): esvazia a casa
		for i in esc.size():
			if esc[i].is_empty():
				continue
			var k := "%d:%d" % [int(esc[i]["c"]), int(esc[i]["s"])]
			var v = hud.Jogo.inventario.get(k)
			if v == null or int(v["item"]) != int(esc[i]["item"]):
				esc[i] = {}
		_desenhar()
	func _executar():
		for i in esc.size():
			if esc[i].is_empty() and not (modo == "transferencia" and i == 2):
				hud.mundo.aviso_rapido("Colocar o objeto na ranhura.")
				return
		var J = hud.Jogo
		match modo:
			"composto":
				J.composto(esc[0], esc[1])
			"desmontar":
				J.desmontar(esc[0])
			"pedra":
				J.pedra_alma(esc[0], esc[1])
			"caracteristicas":
				J.caracteristicas(esc[0], esc[1])
			"transferencia":
				var src: Dictionary = esc[0]
				var mats := [] if esc[2].is_empty() else [esc[2]]
				hud.confirmar("Atenção! O item original (%s) será destruído! Quer continuar?" % hud.Itens.info(int(src["item"]))["nome"],
					func(): J.transferir(src, esc[1], mats))
	func _resposta(tp: String, cod: int, _v: int):
		if not tp.begins_with("equip"):
			return
		var t := {0x1fd: "Combinação bem-sucedida.", 0x1fe: "Não foi possível combinar.", 0x1ff: "Você separou os itens com sucesso.",
			0x200: "Falta o item necessário.", 0x201: "Não foi possível separar.", 0x1e5: "A Pedra da alma foi colocada.",
			0x1e6: "Não foi possível colocar a Pedra da alma.", 0x175: "Características recebidas.", 0x174: "Não foi possível encantar.",
			0x237: "A transferência só pode ser feita com equipamentos de alta performance.", 0x238: "A transferência só pode ser feita com equipamentos de alta performance.",
			0x239: "Este material não é adequado para a transferência de características.", 0x23a: "O nível e a qualidade dos objetos devem corresponder.",
			0x23b: "Você não tem dinheiro suficiente para transferir as características.", 0x23c: "O recurso foi transferido com sucesso para o item selecionado.",
			0x23d: "Transferência falhada."}
		hud.mundo.aviso_rapido(t.get(cod, "Código %d" % cod))
		_conferir()


# ================================================================ habilidades (PC: arvore SkillTree_<classe>.lod)
## Esquerda: a arvore da classe com os icones nos lugares do PC (x, y do SkillTree) e as linhas dos pre-requisitos;
## apagado = ainda nao aprendeu. Rola com o dedo. Direita: nome, nivel, nivel pedido, descricao e Aprender / Subir.
## Pontos livres embaixo. Segurar e arrastar um icone aprendido ate um atalho poe a habilidade no atalho.
class JanelaHabilidades extends Janela:
	var arv: ArvoreHab
	var info: RichTextLabel
	var btn: Button
	var pts: Label
	var sel := 0
	func _init():
		titulo = "Habilidades"
		tam = Vector2(700, 520)
	func montar():
		var sc := ScrollContainer.new()
		sc.size = Vector2(300, corpo.size.y)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		corpo.add_child(sc)
		arv = ArvoreHab.new()
		arv.j = self
		arv.sc = sc
		sc.add_child(arv)
		var f := ColorRect.new()
		f.color = Color(0, 0, 0, 0.35)
		f.position = Vector2(310, 0)
		f.size = Vector2(corpo.size.x - 310, corpo.size.y - 90)
		corpo.add_child(f)
		info = RichTextLabel.new()
		info.bbcode_enabled = true
		info.position = Vector2(318, 6)
		info.size = Vector2(corpo.size.x - 326, corpo.size.y - 100)
		info.add_theme_font_size_override("normal_font_size", 14)
		corpo.add_child(info)
		pts = Label.new()
		pts.position = Vector2(312, corpo.size.y - 82)
		pts.add_theme_font_size_override("font_size", 16)
		pts.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
		corpo.add_child(pts)
		btn = botao("Aprender", 150)
		btn.position = Vector2(310, corpo.size.y - 44)
		btn.pressed.connect(_aprender)
		corpo.add_child(btn)
		hud.Jogo.habilidades_mudaram.connect(atualizar)
		hud.Jogo.resposta_npc.connect(func(tp, cod, _v):
			if tp == "habilidade" and cod != 0x24:
				hud.mundo.aviso_rapido("Pontos de habilidade insuficientes."))
		atualizar()
	func nos() -> Array:
		var A: Dictionary = hud.Missoes.habilidades()["arv"]
		var c: int = hud.Jogo.classe
		for k in [c, (c / 10) * 10, (c / 100) * 100]:
			if A.has(str(k)):
				return A[str(k)]
		return []
	func pode(sid: int, pre: Array) -> String:
		var J = hud.Jogo
		var h: Array = hud.Missoes.hab(sid)
		var lv: int = int(J.habilidades.get(sid, 0))
		if h.size() < 9:
			return "?"
		if lv >= int(h[6]):
			return "Nível máximo."
		for p in pre:
			if not J.habilidades.has(int(p)):
				return "Precisa aprender antes: %s." % String(hud.Missoes.hab(int(p))[0])
		var pedido: int = int(h[7][lv]) if lv < h[7].size() else 0
		if J.nivel < pedido:
			return "Precisa do nível %d." % pedido
		if J.pontos_hab <= 0:
			return "Sem pontos de habilidade."
		return ""
	func atualizar():
		if info == null:
			return
		var J = hud.Jogo
		pts.text = "Pontos de habilidade: %d" % J.pontos_hab
		arv.queue_redraw()
		var lista := nos()
		if sel == 0 and not lista.is_empty():
			sel = int(lista[0][0])
		var pre := []
		for n in lista:
			if int(n[0]) == sel:
				pre = n[3]
		var h: Array = hud.Missoes.hab(sel)
		if h.size() < 9:
			info.text = "[color=#bbbbbb]Sem habilidades para esta classe.[/color]"
			btn.visible = false
			return
		var lv: int = int(J.habilidades.get(sel, 0))
		var mx: int = int(h[6])
		var tipo := "Passiva" if int(h[4]) == 0 else "Ativa"
		var t := "[color=#ffe8a0][b]%s[/b][/color]  (%s)\nNível: %d / %d\n" % [h[0], tipo, lv, mx]
		if lv > 0 and lv <= h[8].size():
			t += "\n%s\n" % h[8][lv - 1]
		if lv < mx:
			var pedido: int = int(h[7][lv]) if lv < h[7].size() else 0
			t += "\n[color=#ffd890]Próximo nível (%d):[/color] nível do personagem %d\n%s" % [lv + 1, pedido, h[8][lv] if lv < h[8].size() else ""]
		if not pre.is_empty():
			t += "\n\n[color=#ffd890]Pré-requisito:[/color]"
			for p in pre:
				t += "\n  [color=%s]%s[/color]" % ["#90ff90" if J.habilidades.has(int(p)) else "#ff7060", hud.Missoes.hab(int(p))[0]]
		if lv > 0 and int(h[4]) != 0:
			t += "\n\n[color=#bbbbbb]Segure e arraste o ícone até um atalho.[/color]"
		info.text = t
		btn.visible = lv < mx
		btn.text = "Aprender" if lv == 0 else "Subir nível"
		btn.disabled = pode(sel, pre) != ""
		btn.tooltip_text = pode(sel, pre)
	func _aprender():
		var pre := []
		for n in nos():
			if int(n[0]) == sel:
				pre = n[3]
		var r := pode(sel, pre)
		if r != "":
			hud.mundo.aviso_rapido(r)
			return
		hud.Jogo.habilidade_aprender(sel)

## a arvore desenhada: icones de 32 px do PC em escala 1.25, linhas dos pre-requisitos; toque escolhe,
## segurar e arrastar leva ao atalho; arrastar na vertical rola.
class ArvoreHab extends Control:
	var j
	var sc: ScrollContainer
	const K := 1.25
	var _dedo := -1
	var _p0 := Vector2.ZERO
	var _modo := 0          # 0 nada, 1 tocou num icone, 2 rolando, 3 arrastando habilidade
	var _sid := 0
	var _t0 := 0
	func _ready():
		mouse_filter = MOUSE_FILTER_PASS
		var alto := 0.0
		for n in j.nos():
			alto = maxf(alto, float(n[2]) + 40)
		custom_minimum_size = Vector2(290, alto * K + 10)
	func _no_em(p: Vector2) -> int:
		var l := p - global_position
		l /= get_global_transform().get_scale()
		for n in j.nos():
			if Rect2(Vector2(float(n[1]), float(n[2])) * K, Vector2(32, 32) * K).has_point(l):
				return int(n[0])
		return 0
	func _input(e):
		if e is InputEventScreenTouch:
			if e.pressed and sc.get_global_rect().has_point(e.position):
				_dedo = e.index
				_p0 = e.position
				_sid = _no_em(e.position)
				_modo = 1 if _sid else 2
				_t0 = Time.get_ticks_msec()
			elif not e.pressed and e.index == _dedo:
				if _modo == 1 and _sid:
					j.sel = _sid
					j.atualizar()
				elif _modo == 3:
					j.hud.soltar(e.position)
				_dedo = -1
				_modo = 0
		elif e is InputEventScreenDrag and e.index == _dedo:
			var dd: Vector2 = e.position - _p0
			if _modo == 1 and dd.length() > 12:
				var lv: int = int(j.hud.Jogo.habilidades.get(_sid, 0))
				var h: Array = j.hud.Missoes.hab(_sid)
				if lv > 0 and h.size() > 4 and int(h[4]) != 0 and (Time.get_ticks_msec() - _t0 > 250 or absf(dd.x) > absf(dd.y)):
					_modo = 3
					j.hud.arrastar({"hab": _sid}, "habilidades")
				else:
					_modo = 2
			if _modo == 2:
				sc.scroll_vertical -= int(e.relative.y / maxf(0.1, get_global_transform().get_scale().y))
			elif _modo == 3:
				j.hud.arrasto_em(e.position)
	func _draw():
		var J = j.hud.Jogo
		var f := get_theme_default_font()
		var pos := {}
		for n in j.nos():
			pos[int(n[0])] = Vector2(float(n[1]), float(n[2])) * K + Vector2(16, 16) * K
		for n in j.nos():
			for p in n[3]:
				if pos.has(int(p)):
					draw_line(pos[int(p)], pos[int(n[0])], Color(0.8, 0.65, 0.35, 0.8) if J.habilidades.has(int(p)) else Color(0.4, 0.4, 0.4, 0.6), 3)
		for n in j.nos():
			var sid := int(n[0])
			var r := Rect2(Vector2(float(n[1]), float(n[2])) * K, Vector2(32, 32) * K)
			var lv: int = int(J.habilidades.get(sid, 0))
			draw_rect(r.grow(3), Color(0.05, 0.04, 0.03, 0.9))
			var ic: Texture2D = j.hud.Missoes.hab_icone(sid, lv == 0)
			if ic:
				draw_texture_rect(ic, r, false)
			draw_rect(r.grow(3), Color(1, 0.85, 0.3) if sid == j.sel else Color(0.55, 0.45, 0.3), false, 2)
			var h: Array = j.hud.Missoes.hab(sid)
			var mx: int = int(h[6]) if h.size() > 6 else 1
			j.hud.texto(self, f, r.position + Vector2(-4, r.size.y + 13), "%d/%d" % [lv, mx], 12,
				Color(0.6, 1, 0.6) if lv > 0 else Color(0.75, 0.75, 0.75), r.size.x + 8, HORIZONTAL_ALIGNMENT_CENTER)


# ================================================================ Assistente Karos (PC: CGuiAutoHunt v2, GUI 50045)
## Tres abas como no PC: Caca (Uso automatico de itens, Mira automatica, Raio de movimento), Habilidades
## (Teclas de atalho automaticas = ataque, bufos com Tempo de Aplicacao, cura) e Outros (ao morrer, barra do assistente).
## Comecar / Parar e Fechar. Salvo no celular por personagem. O botao AUTO liga/desliga; segurar o AUTO abre esta janela.
class JanelaBot extends Janela:
	var aba := 0
	var area: Control
	var abas := []
	var btn: Button
	func _init():
		titulo = "Assistente Karos"
		tam = Vector2(720, 580)
	func montar():
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 6)
		corpo.add_child(h)
		for i in 3:
			var b := botao(["Caça", "Habilidades", "Outros"][i], 150)
			b.toggle_mode = true
			b.pressed.connect(func():
				aba = i
				atualizar())
			h.add_child(b)
			abas.append(b)
		area = Control.new()
		area.position = Vector2(0, 46)
		area.size = Vector2(corpo.size.x, corpo.size.y - 96)
		corpo.add_child(area)
		var hb := HBoxContainer.new()
		hb.position = Vector2(corpo.size.x - 290, corpo.size.y - 44)
		hb.add_theme_constant_override("separation", 8)
		corpo.add_child(hb)
		btn = botao("Começar", 150)
		btn.pressed.connect(func():
			hud.Jogo.bot_salvar()
			hud.mundo.bot_ligar(not hud.Jogo.bot_ligado)
			if hud.Jogo.bot_ligado:
				hud.fechar(nome))
		hb.add_child(btn)
		var f := botao("Fechar", 120)
		f.pressed.connect(func():
			hud.Jogo.bot_salvar()
			hud.fechar(nome))
		hb.add_child(f)
		atualizar()
	func fechou():
		hud.Jogo.bot_salvar()
	func _b() -> Dictionary:
		return hud.Jogo.bot_config()
	func _titulo(t: String, y: float):
		var l := Label.new()
		l.text = t
		l.position = Vector2(4, y)
		l.add_theme_font_size_override("font_size", 16)
		l.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
		area.add_child(l)
	func _check(t: String, k: String, pos: Vector2) -> CheckBox:
		var c := CheckBox.new()
		c.text = t
		c.position = pos
		c.button_pressed = bool(_b().get(k, false))
		c.add_theme_font_size_override("font_size", 15)
		c.toggled.connect(func(v): _b()[k] = v)
		area.add_child(c)
		return c
	func _num(t: String, k: String, pos: Vector2, mn: int, mx: int, passo: int, suf := ""):
		var h := HBoxContainer.new()
		h.position = pos
		h.add_theme_constant_override("separation", 4)
		var l := Label.new()
		l.text = t
		l.add_theme_font_size_override("font_size", 15)
		h.add_child(l)
		var v := Label.new()
		v.custom_minimum_size = Vector2(64, 0)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.text = "%d%s" % [int(_b().get(k, mn)), suf]
		v.add_theme_font_size_override("font_size", 16)
		for d in [-passo, passo]:
			var b := botao("-" if d < 0 else "+", 40)
			b.pressed.connect(func():
				_b()[k] = clampi(int(_b().get(k, mn)) + d, mn, mx)
				v.text = "%d%s" % [int(_b()[k]), suf])
			if d < 0:
				h.add_child(b)
				h.add_child(v)
			else:
				h.add_child(b)
		area.add_child(h)
	## botao que mostra o item/habilidade escolhido e abre a lista para trocar
	func _escolha(k: String, idx: int, pos: Vector2, larg: float, tipo: String) -> Button:
		var val: int = int(_b()[k][idx]) if idx >= 0 else int(_b().get(k, 0))
		var b := Button.new()
		b.position = pos
		b.custom_minimum_size = Vector2(larg, 44)
		b.size = Vector2(larg, 44)
		b.clip_text = true
		b.expand_icon = true
		b.add_theme_font_size_override("font_size", 13)
		if val == 0:
			b.text = "(escolher)"
		elif tipo == "item":
			b.icon = hud.Itens.icone(val)
			b.text = "%s (%d)" % [hud.Itens.info(val)["nome"], hud.Jogo.contar_item(val)]
		else:
			b.icon = hud.Missoes.hab_icone(val)
			b.text = String(hud.Missoes.hab(val)[0]) if not hud.Missoes.hab(val).is_empty() else str(val)
		b.pressed.connect(func(): _lista(k, idx, tipo))
		area.add_child(b)
		return b
	func _lista(k: String, idx: int, tipo: String):
		var ops := [["(nenhum)", func(): _por(k, idx, 0)]]
		if tipo == "item":
			var vistos := {}
			for v in hud.Jogo.inventario.values():
				var it := int(v["item"])
				var inf: Dictionary = hud.Itens.info(it)
				if int(v["c"]) == 0 or vistos.has(it) or int(inf.get("tipo", 0)) == 1 or it == 999999:
					continue
				vistos[it] = true
				ops.append(["%s (%d)" % [inf["nome"], hud.Jogo.contar_item(it)], func(): _por(k, idx, it)])
		else:
			for sid in hud.Jogo.habilidades:
				var h: Array = hud.Missoes.hab(int(sid))
				if h.size() < 5 or int(h[4]) == 0 or int(sid) < 100:
					continue
				var inimigo: bool = int(h[4]) in [11, 13, 14, 16]
				if (tipo == "ataque") != inimigo:
					continue
				if tipo == "cura" and not (int(h[4]) in [21, 28]):
					continue
				var ss := int(sid)
				ops.append([String(h[0]), func(): _por(k, idx, ss)])
		if ops.size() == 1:
			ops.append(["Nada disponível para escolher.", func(): pass])
		hud.abrir("pessoa", {"nome": "Escolher", "opcoes": ops.slice(0, 12)})
	func _por(k: String, idx: int, v: int):
		if idx >= 0:
			_b()[k][idx] = v
		else:
			_b()[k] = v
		atualizar()
	func atualizar():
		if area == null:
			return
		for c in area.get_children():
			c.queue_free()
		for i in abas.size():
			abas[i].button_pressed = i == aba
		btn.text = "Parar" if hud.Jogo.bot_ligado else "Começar"
		var B := _b()
		match aba:
			0:
				_titulo("Uso automático de itens", 0)
				_check("Saúde abaixo de", "hp_on", Vector2(10, 30))
				_num("", "hp_pct", Vector2(190, 30), 10, 90, 5, "%")
				_escolha("hp_item", -1, Vector2(370, 26), 270, "item")
				_check("MP abaixo de", "mp_on", Vector2(10, 82))
				_num("", "mp_pct", Vector2(190, 82), 10, 90, 5, "%")
				_escolha("mp_item", -1, Vector2(370, 78), 270, "item")
				_titulo("Mira automática", 140)
				var t := _check("Todos os monstros", "todos", Vector2(10, 170))
				t.toggled.connect(func(_v): atualizar())
				if not B.get("todos", true):
					var nomes := {}
					for id in hud.mundo.marcas:
						if hud.mundo._vivo(id):
							var n: Node3D = hud.mundo.marcas[id]
							if n.has_node("nome"):
								nomes[String(n.get_node("nome").text).split("  Nv")[0].split(" Nv")[0]] = true
					for x in B.get("nomes", []):
						nomes[x] = true
					var col := 0
					var lin := 0
					for nm in nomes:
						var c := CheckBox.new()
						c.text = nm
						c.position = Vector2(10 + col * 220, 204 + lin * 30)
						c.button_pressed = B["nomes"].has(nm)
						c.add_theme_font_size_override("font_size", 14)
						var nn: String = nm
						c.toggled.connect(func(v):
							if v and not B["nomes"].has(nn):
								B["nomes"].append(nn)
							elif not v:
								B["nomes"].erase(nn))
						area.add_child(c)
						col += 1
						if col == 3:
							col = 0
							lin += 1
						if lin > 2:
							break
					if nomes.is_empty():
						var l := Label.new()
						l.text = "Escolha um monstro: chegue perto dos monstros para eles aparecerem aqui."
						l.position = Vector2(10, 206)
						l.add_theme_font_size_override("font_size", 14)
						area.add_child(l)
				_num("Raio de movimento", "raio", Vector2(10, 300), 300, 3000, 100)
				_titulo("Apanhar", 340)
				_check("Ouro", "pegar_ouro", Vector2(10, 368))
				_check("Armas e equipamentos", "pegar_equip", Vector2(110, 368))
				_check("Materiais de produção", "pegar_mat", Vector2(330, 368))
				_check("Outros", "pegar_outros", Vector2(550, 368))
			1:
				_titulo("Teclas de atalho automáticas (ataque em rodízio)", 0)
				_check("Usar", "ataque_on", Vector2(10, 28))
				for i in 6:
					_escolha("ataque", i, Vector2(100 + (i % 3) * 185, 26 + (i / 3) * 50), 180, "ataque")
				_titulo("Bufos automáticos", 136)
				_check("Usar", "buff_on", Vector2(10, 164))
				for i in 3:
					_escolha("buff", i, Vector2(100 + i * 185, 162), 180, "buff")
				_num("Tempo de Aplicação (segundos)", "buff_seg", Vector2(10, 214), 10, 600, 10)
				_titulo("Cura automática", 262)
				_check("Saúde abaixo de", "cura_on", Vector2(10, 292))
				_num("", "cura_pct", Vector2(190, 292), 10, 90, 5, "%")
				_escolha("cura", -1, Vector2(370, 288), 270, "cura")
			2:
				_titulo("Outros", 0)
				_check("Parar o assistente quando morrer", "parar_morte", Vector2(10, 30))
				_titulo("Nível de sobrevivência do Assistente de jogo", 120)
				var bb: Array = hud.Jogo.bot_barra
				var fundo := ColorRect.new()
				fundo.color = Color(0, 0, 0, 0.6)
				fundo.position = Vector2(10, 152)
				fundo.size = Vector2(500, 22)
				area.add_child(fundo)
				var bar := ColorRect.new()
				bar.color = Color(0.3, 0.8, 0.35)
				bar.position = Vector2(12, 154)
				bar.size = Vector2(496.0 * clampf(float(bb[0]) / float(maxi(1, int(bb[1]))), 0.0, 1.0), 18)
				area.add_child(bar)
				var l := Label.new()
				l.text = "%d / %d" % [int(bb[0]), int(bb[1])] if int(bb[1]) > 1 else "(o servidor manda a barra ao ligar)"
				l.position = Vector2(520, 152)
				l.add_theme_font_size_override("font_size", 14)
				area.add_child(l)
				var r := RichTextLabel.new()
				r.bbcode_enabled = true
				r.position = Vector2(10, 196)
				r.size = Vector2(area.size.x - 20, 150)
				r.add_theme_font_size_override("normal_font_size", 14)
				r.text = "[color=#bbbbbb]Como no PC: o assistente procura os monstros dentro do raio de movimento a partir de onde foi ligado, usa as poções e as habilidades escolhidas e volta ao ponto quando não há mais monstros. Mexer no joystick pausa o assistente enquanto você anda. A barra gasta com o tempo ligado; use a Poção do Assistente de jogo para encher.\n\nTocar no AUTO liga e desliga. Segurar o AUTO abre esta janela.[/color]"
				area.add_child(r)
