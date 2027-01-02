extends Node
## Estado da sessao no celular (autoload "Jogo"): servidor, conta, canal e a conexao do jogo.
## Mesmo caminho do cliente de PC: AUTH2 na porta health -> token -> 02/00 na porta do canal.
signal personagens_mudaram
signal erro(texto: String)
signal entrou_na_lista
signal login_resposta(ok: bool, texto: String)
signal cadastro_resposta(ok: bool, texto: String)
# mundo
signal mapa_mudou(mapa: int)
signal minha_posicao                         # o servidor me pos num lugar (04/02 do proprio personagem)
signal entidade_apareceu(id: int)
signal entidade_moveu(id: int)
signal entidade_sumiu(id: int)
signal entidade_dano(id: int, dano: int)       # 05/02: alguem levou dano (hp ja atualizado em entidades[id])
signal entidade_ataca(id: int, golpe: int)     # 05/00: monstro ou outro jogador comecou a atacar (+6 = no do golpe)
signal meu_hp
signal chat(canal: int, nome: String, texto: String)   # 03/00
signal aviso_sistema(texto: String)                    # 0b/01
signal atalhos_mudaram
signal golpe(alvo: int, dano: int, tipo: int, meu: bool)   # cada numero de dano (alvo -1 = eu; tipo 2 critico, 4 errou)
signal entidade_hp(id: int)                    # 08/06: HP certo do monstro (o servidor manda depois de cada golpe)
signal grupo_mudou                             # 03/06, 03/05, 03/0b
signal cartas_mudaram                          # 10/04 cartas nao lidas
signal status_mudou                            # 08/02 atributos (janela do personagem)
signal inventario_mudou                        # 06/05, 06/06
signal presentes_mudaram                       # 06/48 sacola de presentes (CASH)
signal missoes_mudaram                         # 09/00..09/05
signal gacha_mudou                             # 15/02, 15/03
signal gacha_premio(item: int, qtd: int)       # 15/04
signal armazem_mudou                           # 06/1c
signal recebeu_item(item: int, qtd: int)       # 06/03 codigo 0x5B
signal artesanato_feito(receita: int, codigo: int)   # 06/16
signal amigos_mudaram                          # 03/0e, 03/0d
signal guilda_mudou                            # 0c/00, 0c/01, 0c/05, 0c/07
signal convite(tipo: String, d: Dictionary)
signal habilidades_mudaram                     # 05/05 lista, 05/06 aprendeu, 05/07 subiu, 08/01 pontos
signal correio_mudou                           # 10/02 lista, 10/01 carta aberta, 10/08 anexos pegos
signal resposta_npc(tipo: String, codigo: int, valor: int)   # 06/14 troca, 06/18 flores, 08/03 classe    # "grupo" 03/03, "amigo" 03/0c, "guilda" 0c/04: pedir Sim/Nao

const HOST_PADRAO := "79.182.27.45"
const PORTA_HEALTH := 10200
const PORTA_CANAL_1 := 10101
const CANAIS := 2

const Itens := preload("res://rede/itens.gd")
const Missoes := preload("res://rede/missoes.gd")
var host := HOST_PADRAO
var login := ""
var papel := ""
var token := ""
var canal := 1
var personagens: Array = []          # [{eid, nome, nivel, classe, ranque}]
# mundo (Etapa 2)
const MAPAS := {19003: "berneo", 19002: "asmara", 29501: "Antcave", 19004: "Tempteroon"}     # mapas que o celular ja tem convertidos (pasta mapa/<nome>)
const NOMES_MAPA := {19003: "Berneo", 19002: "Lupinel", 29501: "Caverna das formigas", 19004: "Tempteron"}   # nome mostrado (o PC chama a pasta asmara de Lupinel)
var eid := 0                         # personagem que entrou
var nome := ""
var nivel := 1
var classe := 0
var equip := {}                      # slot -> item (1 torso, 2 pernas, 3 luvas, 4 botas, 7 arma, 8 escudo)
var mapa_id := 0
var pos := Vector3.ZERO              # x, y no chao, z altura (unidades do jogo)
var angulo := 0.0
var corrida := 150.0                 # velocidade de corrida (04/02 +38)
var no_mundo := false
var hp := 0                          # meu HP/MP (08/00), para a interface que vem depois
var hp_max := 1
var mp := 0
var mp_max := 1
var experiencia := 0                         # 08/01 +63 experiencia dentro do nivel, +71 quanto falta para o proximo
var exp_proximo := 0
var atalhos := []                    # 02/05 +465: 36 x [id, tipo, numero] (tipo -1 = vazio); 12 por barra
var grupo := []                     # 03/06: [{eid, lider, classe, hp, hp_max, mp, mp_max, nivel, canal, nome, mapa, x, y}]
var cartas_novas := 0                # 10/04: cartas nao lidas no correio
var status := {}                     # 08/02: atrib (5 base), atrib_mais (5), A {campo: valor}, B {campo: valor}
var inventario := {}                 # "contêiner:casa" -> {c, s, item, qtd, rec} (06/05, 06/06); contêiner 0 = vestido
var presentes := []                  # 06/48: [{uid, item, qtd}] (a mochila CASH: codigos de premio, eventos)
var presentes_total := 0
var missoes := {}                    # 09/02: id -> [progresso de cada um dos 20 blocos de objetivo]
var missoes_feitas := {}             # 09/04: id -> true
var acompanhar := []                 # missoes mostradas ao lado do mini-mapa (no maximo 2)
var gacha := []                      # 15/02: [{m, custo, premios, topo}] (casa 1 de cada maquina)
var gacha_premios := {}              # 15/03: maquina -> [[item, qtd, peso, raro]]
var armazem := {}                    # 06/1c: casa -> {item, qtd, rec}
var armazem_cap := 0
var fletta := [0, 0, 0]              # 08/01 +51 atual, +55 preciso, +59 pontos
var conta_pk := 0                    # 08/01 +95
var moral := 0                       # 08/01 +39 (PK/heroi)
var bot_ligado := false
var bot := {}                        # configuracao do Assistente Karos (salva no celular, por personagem)
var bot_barra := [0, 1]              # 08/0a: restante, maximo (Nivel de sobrevivencia do Assistente de jogo)
signal bot_mudou
signal chao_apareceu(g: int)                   # 06/04
signal chao_sumiu(g: int)                      # 06/03 0x5A, troca de mapa
var chao := {}                       # numero no chao -> {dono, regra, item, qtd, pos, ate}
var pegando := -1                    # numero no chao do pedido de pegar que espera resposta
var habilidades := {}                # 05/05: id -> nivel (as que o personagem tem)
var pontos_hab := 0                  # 08/01 +87
var ranque := 0                      # etapa dentro da classe (classChange: 0, 1, 2)
var cartas := []                     # 10/02: [{id, de, tema, data, tipo, lida, dias, anexo}]
var carta := {}                      # 10/01: {id, tipo, de, tema, texto, data, ouro, itens [[item, qtd]]}
var amigos := {}                     # 03/0e: eid -> {nome, nivel, classe, online}
var guilda := {}                     # 0c/00: {id, mestre, nivel, pontos, nome, nome_mestre, aviso, cargos[6]} ({} = sem guilda)
var guilda_membros := {}             # 0c/01: eid -> {nome, nivel, classe, cargo, mapa (0 = fora do jogo), memo}
var bloqueados: Array = []           # lista local (como o CGuiBlockList do PC: no maximo 30): nomes cujo bate-papo some
var entidades := {}                  # id -> {tipo 0 jogador / 1 monstro, nome, nivel, npc, pos, destino, modo}
var conta: Node
var conexao: Node
var _cfg := ConfigFile.new()
const ARQ := "user://karos.cfg"      # so login, servidor e canal; senha nunca

func _ready():
	conta = preload("res://rede/conta.gd").new()
	add_child(conta)
	conexao = preload("res://rede/conexao.gd").new()
	add_child(conexao)
	conexao.pacote.connect(_pacote)
	conexao.caiu.connect(func(m): erro.emit(m))
	conexao.conectado.connect(_ao_conectar)
	conta.resposta.connect(_ao_login)
	conta.resposta_cadastro.connect(func(ok, t): cadastro_resposta.emit(ok, t))
	if _cfg.load(ARQ) == OK:
		login = _cfg.get_value("conta", "login", "")
		host = _cfg.get_value("conta", "servidor", HOST_PADRAO)
		if host == "143.14.79.29":           # endereco antigo do servidor (trocado em 28/12)
			host = HOST_PADRAO
		canal = _cfg.get_value("conta", "canal", 1)

## nome da classe como o jogo mostra (tabela tirada do cliente: classInfo.lod_pt / _es)
var _classes := {}
func nome_classe(cls: int) -> String:
	if _classes.is_empty():
		var j = JSON.parse_string(FileAccess.get_file_as_string("res://dados/classes.json"))
		_classes = j if j is Dictionary else {"pt": {}}
	var lingua := "es" if OS.get_locale_language() == "es" else "pt"
	return _classes.get(lingua, {}).get(str(cls), "Classe %d" % cls)

func salvar(lembrar_login: bool) -> void:
	_cfg.set_value("conta", "login", login if lembrar_login else "")
	_cfg.set_value("conta", "servidor", host)
	_cfg.set_value("conta", "canal", canal)
	_cfg.save(ARQ)

## 1) login e senha -> token (a senha nao fica guardada)
func entrar(l: String, senha: String) -> void:
	login = l.strip_edges()
	conta.entrar(host, PORTA_HEALTH, login, senha)

func cadastrar(l: String, senha: String, email: String) -> void:
	conta.cadastrar(host, PORTA_HEALTH, l.strip_edges(), senha, email.strip_edges())

func _ao_login(ok: bool, texto: String, tok: String) -> void:
	if ok:
		papel = texto
		token = tok
	login_resposta.emit(ok, texto)

## 2) escolheu o canal: conecta na porta do canal e manda o 02/00 com o token
func abrir_canal(ch: int) -> void:
	canal = clampi(ch, 1, CANAIS)
	personagens.clear()
	conexao.conectar(host, PORTA_CANAL_1 + canal - 1)

func _ao_conectar() -> void:
	# o servidor so procura palavras no 02/00: o token (kz...) identifica a conta
	var d := PackedByteArray()
	d.append_array(login.to_ascii_buffer())
	d.append(0)
	d.append_array(token.to_ascii_buffer())
	d.append(0)
	d.resize(64)
	conexao.enviar(0x02, 0x00, d)

func _pacote(cat: int, sub: int, d: PackedByteArray) -> void:
	if cat == 0x02 and sub == 0x00:
		entrou_na_lista.emit()
	elif cat == 0x02 and sub == 0x01:
		_cartao(d)
	elif cat == 0x02 and sub == 0x05:
		if d.size() >= 465 + 12 * 36:        # barra de atalhos: +465, 36 registros de 12 bytes (LE)
			atalhos = []
			for i in 36:
				var o := 465 + 12 * i
				atalhos.append([Pacote.ler_u32le(d, o), d.decode_s32(o + 4), d.decode_s32(o + 8)])
			atalhos_mudaram.emit()
		if d.size() >= 118:                  # +114 mapa de entrada (LE)
			_mudar_mapa(Pacote.ler_u32le(d, 114))
	elif cat == 0x04 and sub == 0x04:
		if d.size() >= 8 and Pacote.ler_u32be(d, 0) == eid:
			_mudar_mapa(Pacote.ler_u32be(d, 4))
	elif cat == 0x04 and sub == 0x02:
		_aparecer(d)
	elif cat == 0x08 and sub == 0x01:
		# 08/01 (gage do heroi): +25 corrida, +29 passo - o PC usa estes valores para o proprio personagem
		if d.size() >= 33:
			var v := d.decode_float(25)
			if v > 10.0 and v < 2000.0:
				corrida = v
		# +9 HP, +13 HP max, +17 MP, +21 MP max, +37 nivel, +63 exp (u64), +71 exp para o proximo nivel (u64)
		if d.size() >= 79 and Pacote.ler_u32be(d, 1) == eid:
			hp = Pacote.ler_u32le(d, 9)
			hp_max = maxi(1, Pacote.ler_u32le(d, 13))
			mp = Pacote.ler_u32le(d, 17)
			mp_max = maxi(1, Pacote.ler_u32le(d, 21))
			if Pacote.ler_u16le(d, 37) > 0:
				nivel = Pacote.ler_u16le(d, 37)
			experiencia = d.decode_u64(63)
			exp_proximo = d.decode_u64(71)
			fletta = [d.decode_u32(51), d.decode_u32(55), d.decode_u32(59)]
			if d.size() >= 91:
				pontos_hab = d.decode_u32(87)          # +87 pontos de habilidade livres
				habilidades_mudaram.emit()
			moral = d.decode_s32(39)
			if d.size() >= 99:
				conta_pk = d.decode_u32(95)
			meu_hp.emit()
	elif cat == 0x04 and sub == 0x01:
		_mover(d)
	elif cat == 0x05 and sub == 0x02:
		_dano(d)
	elif cat == 0x05 and sub == 0x00:
		# 05/00 inicio do golpe: monstro (tipo 1) ou outro jogador (tipo 0, repassado pelo servidor);
		# o meu proprio volta como confirmacao (+47 = 0x0024) e nao precisa de nada
		if d.size() >= 5:
			var quem := Pacote.ler_u32be(d, 1)
			if not (d[0] == 0 and quem == eid) and entidades.has(quem & 0xffff):
				entidade_ataca.emit(quem & 0xffff, Pacote.ler_u32be(d, 6) if d.size() >= 10 else 0)
	elif cat == 0x08 and sub == 0x06:
		# 08/06 HP do monstro: +0 tipo, +1 eid BE, +9 HP BE
		if d.size() >= 13 and d[0] == 1:
			var k := Pacote.ler_u32be(d, 1) & 0xffff
			if entidades.has(k):
				var e: Dictionary = entidades[k]
				e["hp"] = mini(Pacote.ler_u32be(d, 9), int(e["hp_max"]))
				entidade_hp.emit(k)
	elif cat == 0x08 and sub == 0x00:
		# 08/00 HP/MP: +1 eid BE, +9 HP, +13 HP maximo (u32 LE)
		if d.size() >= 17:
			var quem := Pacote.ler_u32be(d, 1)
			if quem == eid:
				hp = Pacote.ler_u32le(d, 9)
				hp_max = maxi(1, Pacote.ler_u32le(d, 13))
				if d.size() >= 25:                          # +17 MP, +21 MP maximo, +37 nivel
					mp = Pacote.ler_u32le(d, 17)
					mp_max = maxi(1, Pacote.ler_u32le(d, 21))
				if d.size() >= 39 and Pacote.ler_u16le(d, 37) > 0:
					nivel = Pacote.ler_u16le(d, 37)
				meu_hp.emit()
			elif entidades.has(quem & 0xffff):
				var e: Dictionary = entidades[quem & 0xffff]
				e["hp"] = Pacote.ler_u32le(d, 9)
				e["hp_max"] = maxi(1, Pacote.ler_u32le(d, 13))
	elif cat == 0x03 and sub == 0x00:
		# 03/00 bate-papo: +0 eid BE, +4 canal BE, +8 u8, nome\0, texto\0 (UTF-8)
		if d.size() >= 10:
			var z := d.slice(9)
			var i0 := z.find(0)
			if i0 >= 0:
				var nm := z.slice(0, i0).get_string_from_utf8()
				var resto := z.slice(i0 + 1)
				var i1 := resto.find(0)
				var tx := (resto.slice(0, i1) if i1 >= 0 else resto).get_string_from_utf8()
				if not bloqueados.has(nm):
					chat.emit(Pacote.ler_u32be(d, 4), nm, tx)
	elif cat == 0x03 and sub == 0x08:
		# 03/08 grito: +0 custo BE, +4 u16, +6 u8, nome\0, texto\0 (vai para todos do servidor)
		if d.size() >= 9:
			var z := d.slice(7)
			var i0 := z.find(0)
			if i0 >= 0:
				var resto := z.slice(i0 + 1)
				var i1 := resto.find(0)
				chat.emit(4, z.slice(0, i0).get_string_from_utf8(), (resto.slice(0, i1) if i1 >= 0 else resto).get_string_from_utf8())
	elif cat == 0x0b and sub == 0x01:
		# 0b/01 aviso do sistema: +4 u16 BE letras, +7 texto UTF-32LE
		if d.size() >= 7:
			var n := (d[4] << 8) | d[5]
			var t := ""
			for i in n:
				var o := 7 + 4 * i
				if o + 4 > d.size():
					break
				t += char(d.decode_u32(o))
			aviso_sistema.emit(t)
	elif cat == 0x03 and sub == 0x06:
		_grupo_lista(d)
	elif cat == 0x03 and (sub == 0x03 or sub == 0x0c) and d.size() >= 10:
		_convite_03(sub, d)
	elif cat == 0x03 and sub == 0x0d and d.size() >= 8:
		# 03/0d amigo removido: a, b; se a sou eu, tirei b; senao a me tirou
		var a := Pacote.ler_u32be(d, 0)
		var b := Pacote.ler_u32be(d, 4)
		var outro := b if a == eid else a
		if a != eid and amigos.has(outro):
			aviso_sistema.emit("Personagem %s removi-o da lista de amigos." % amigos[outro]["nome"])
		amigos.erase(outro)
		amigos_mudaram.emit()
	elif cat == 0x03 and sub == 0x0e and d.size() >= 28:
		# 03/0e amigo: +0 eu BE, +4 modo BE (1 limpa e poe, 3 poe/atualiza, 4 atualiza e "em linha"), LE eid, online, 0, nivel, classe, nome\0
		var modo := Pacote.ler_u32be(d, 4)
		var fe := Pacote.ler_u32le(d, 8)
		if modo == 1:
			amigos.clear()
		if fe != 0:
			var nm := _cstr(d, 28)
			amigos[fe] = {"nome": nm, "online": Pacote.ler_u32le(d, 12) != 0, "nivel": Pacote.ler_u32le(d, 20), "classe": Pacote.ler_u32le(d, 24)}
			if modo == 4:
				aviso_sistema.emit("%s em linha." % nm)
		amigos_mudaram.emit()
	elif cat == 0x08 and sub == 0x0a and d.size() >= 12:
		# 08/0a barra do assistente: eid, restante BE, maximo BE (o PC desliga o assistente com restante < 1)
		bot_barra = [Pacote.ler_u32be(d, 4), maxi(1, Pacote.ler_u32be(d, 8))]
		bot_mudou.emit()
	elif cat == 0x08 and sub == 0x09 and d.size() >= 5:
		# 08/09 eco do liga/desliga (+4 = 1 ligado)
		bot_ligado = d[4] == 1
		bot_mudou.emit()
	elif cat == 0x05 and sub == 0x05 and d.size() >= 6:
		# 05/05 lista: eid BE, n BE16, n x id u32 LE, n x nivel u32 LE
		var n := (d[4] << 8) | d[5]
		if d.size() >= 6 + 8 * n:
			habilidades.clear()
			for i in n:
				habilidades[Pacote.ler_u32le(d, 6 + 4 * i)] = Pacote.ler_u32le(d, 6 + 4 * n + 4 * i)
			habilidades_mudaram.emit()
	elif cat == 0x05 and (sub == 0x06 or sub == 0x07) and d.size() >= 10:
		# 05/06 aprender: eid, id, codigo (+8); 05/07 subir: eid, id, nivel novo (+8), codigo (+12). 0x24 ok, 0x25 sem pontos
		var sid := Pacote.ler_u32be(d, 4)
		var co := 8 if sub == 0x06 else 12
		if d.size() >= co + 2:
			var cod := (d[co] << 8) | d[co + 1]
			if cod == 0x24:
				habilidades[sid] = 1 if sub == 0x06 else Pacote.ler_u32be(d, 8)
				pontos_hab = maxi(0, pontos_hab - 1)
			resposta_npc.emit("habilidade", cod, sid)
			habilidades_mudaram.emit()
	elif cat == 0x10 and sub == 0x02 and d.size() >= 16:
		# 10/02 lista de cartas: u32 0, paginas, n, 0; cada: id, u16 1, u16 1001, de\0, tema\0, ano, mes, dia, u16 tipo, lida, 0, dias, anexo
		cartas.clear()
		var o := 16
		for i in Pacote.ler_u32be(d, 8):
			if o + 8 > d.size():
				break
			var c := {"id": Pacote.ler_u32be(d, o)}
			var st := _cstrs(d, o + 8, 2)
			o += 8 + st[0].to_utf8_buffer().size() + st[1].to_utf8_buffer().size() + 2
			if o + 22 > d.size():
				break
			c["de"] = st[0]
			c["tema"] = st[1]
			c["data"] = "%02d/%02d/%04d" % [Pacote.ler_u32be(d, o + 8), Pacote.ler_u32be(d, o + 4), Pacote.ler_u32be(d, o)]
			c["tipo"] = (d[o + 12] << 8) | d[o + 13]
			c["lida"] = ((d[o + 14] << 8) | d[o + 15]) != 0
			c["dias"] = (d[o + 18] << 8) | d[o + 19]
			c["anexo"] = ((d[o + 20] << 8) | d[o + 21]) != 0
			o += 22
			cartas.append(c)
		correio_mudou.emit()
	elif cat == 0x10 and sub == 0x01 and d.size() >= 10:
		# 10/01 carta: id, 1, 1001, u16 tipo, de\0, tema\0, texto\0, ano, mes, dia, 0, 0, u16 n anexos, u32 ouro, 8 x 147 B
		var st := _cstrs(d, 10, 3)
		var o := 10
		for x in st:
			o += String(x).to_utf8_buffer().size() + 1
		carta = {"id": Pacote.ler_u32be(d, 0), "tipo": (d[8] << 8) | d[9], "de": st[0], "tema": st[1], "texto": st[2], "ouro": 0, "itens": []}
		if o + 26 <= d.size():
			carta["data"] = "%02d/%02d/%04d" % [Pacote.ler_u32be(d, o + 8), Pacote.ler_u32be(d, o + 4), Pacote.ler_u32be(d, o)]
			carta["ouro"] = Pacote.ler_u32be(d, o + 22)
			var r := o + 26
			for i in 8:
				if r + 147 > d.size():
					break
				var it := Pacote.ler_u32le(d, r + 2)
				if it != 0:
					carta["itens"].append([it, Pacote.ler_u32le(d, r + 16)])
				r += 147
		for c in cartas:
			if c["id"] == carta["id"]:
				c["lida"] = true
		correio_mudou.emit()
	elif cat == 0x10 and sub == 0x08 and d.size() >= 4:
		var mid := Pacote.ler_u32be(d, 0)
		if carta.get("id", -1) == mid:
			carta["itens"] = []
			carta["ouro"] = 0
		correio_lista()
	elif cat == 0x06 and sub == 0x14 and d.size() >= 19:
		# 06/14 troca aleatoria / fragmentos: +13 codigo (0x69 ok, 0x0b mochila, 0x6b falta, 0x6c falhou), +15 premio
		resposta_npc.emit("troca", (d[13] << 8) | d[14], Pacote.ler_u32be(d, 15))
	elif cat == 0x06 and (sub == 0x4f or sub == 0x5e or sub == 0x4d or sub == 0x59 or sub == 0x55):
		# respostas das janelas de equipamento: codigo em +28 (06/4f), +16 (06/5e, 06/55), +32 (06/4d), +20 (06/59)
		var o: int = {0x4f: 28, 0x5e: 16, 0x4d: 32, 0x59: 20, 0x55: 16}[sub]
		if d.size() >= o + 2:
			resposta_npc.emit("equip%02x" % sub, (d[o] << 8) | d[o + 1], 0)
	elif cat == 0x06 and sub == 0x18 and d.size() >= 14:
		# 06/18 encanto das flores: eid, grau, tipo, codigo (0x79 ok, 0x7a falhou sem perder, 0x7b perdeu, 0x7c erro)
		resposta_npc.emit("flores", (d[12] << 8) | d[13], Pacote.ler_u32be(d, 4))
	elif cat == 0x08 and sub == 0x03 and d.size() >= 14:
		# 08/03 classe: eid, classe BE, ranque BE, codigo (0x11a ok, 0x11b erro, 0x11c ouro, 0x11d nivel, 0x11e item)
		var cod := (d[12] << 8) | d[13]
		if cod == 0x11a and Pacote.ler_u32be(d, 0) == eid:
			classe = Pacote.ler_u32be(d, 4)
			ranque = Pacote.ler_u32be(d, 8)
		resposta_npc.emit("classe", cod, classe)
	elif cat == 0x0c and sub == 0x00 and d.size() >= 180:
		# 0c/00 guilda: 180 B LE (+0 id, +4 mestre, +20 nivel, +24 pontos), depois nome, mestre, 3 vazios, aviso, 6 cargos
		var st := _cstrs(d, 180, 12)
		guilda = {"id": Pacote.ler_u32le(d, 0), "mestre": Pacote.ler_u32le(d, 4), "nivel": Pacote.ler_u32le(d, 20),
			"pontos": Pacote.ler_u32le(d, 24), "nome": st[0], "nome_mestre": st[1], "aviso": st[5], "cargos": st.slice(6, 12)}
		guilda_mudou.emit()
	elif cat == 0x0c and sub == 0x01 and d.size() >= 37:
		# 0c/01 membro: +0 tipo BE (1/4 limpa e poe, 2 poe, 5 atualiza), LE 0, eid, nivel, classe, cargo, mapa, 0, 0; nome\0 memo\0
		var k := Pacote.ler_u32be(d, 0)
		if k == 1 or k == 4:
			guilda_membros.clear()
		var me_ := Pacote.ler_u32le(d, 8)
		var st := _cstrs(d, 36, 2)
		guilda_membros[me_] = {"nome": st[0], "memo": st[1], "nivel": Pacote.ler_u32le(d, 12), "classe": Pacote.ler_u32le(d, 16),
			"cargo": Pacote.ler_u32le(d, 20), "mapa": Pacote.ler_u32le(d, 24)}
		guilda_mudou.emit()
	elif cat == 0x0c and sub == 0x04 and d.size() >= 14:
		# 0c/04 convite: a, b, codigo, extra, nome1, nome2, nome3 (0xdb convite: nome1 quem convida, nome3 a guilda)
		var cod := (d[8] << 8) | d[9]
		var st := _cstrs(d, 14, 3)
		match cod:
			0xdb:
				convite.emit("guilda", {"a": Pacote.ler_u32be(d, 0), "texto": "Você recebeu uma oferta para participar da guilda %s." % st[2], "nome": st[0]})
			0xdd:
				aviso_sistema.emit("Convite aceito.")
			0xdc:
				aviso_sistema.emit("O convite para a guilda foi recusado.")
			0xde:
				aviso_sistema.emit("Não há autoridade para enviar um convite.")
			0xdf:
				aviso_sistema.emit("A guilda atingiu um limite no número de membros.")
			0xe0:
				aviso_sistema.emit("Esse personagem já está em uma guilda.")
			0xe1:
				aviso_sistema.emit("O personagem não está online.")
	elif cat == 0x0c and sub == 0x05 and d.size() >= 8:
		# 0c/05 saiu/expulso: quem fez, quem saiu, codigo 0xe7
		var alvo := Pacote.ler_u32be(d, 4)
		if alvo == eid:
			guilda = {}
			guilda_membros.clear()
		else:
			guilda_membros.erase(alvo)
		guilda_mudou.emit()
	elif cat == 0x0c and sub == 0x07 and d.size() >= 10:
		# 0c/07 dissolver: 0xe8 pergunta (confirmar de novo), 0xec feita, 0xea negada
		var cod := (d[8] << 8) | d[9]
		if cod == 0xec:
			guilda = {}
			guilda_membros.clear()
			aviso_sistema.emit("A guilda foi dissolvida.")
			guilda_mudou.emit()
		elif cod == 0xe8:
			convite.emit("dissolver", {"texto": "Dissolver a guilda?"})
	elif cat == 0x0c and sub == 0x03 and d.size() >= 8:
		var cod := (d[6] << 8) | d[7]
		aviso_sistema.emit({0xe2: "A guilda foi criada.", 0xe3: "Você já é membro de uma guilda.", 0xe4: "Para criar uma guilda é preciso o nível 10 ou mais.",
			0xe5: "Ouro insuficiente para criar a guilda (50.000).", 0xe6: "Este nome de guilda já existe."}.get(cod, "Guilda: código %d" % cod))
	elif cat == 0x0c and (sub == 0x13 or sub == 0x14):
		var o := 8 if sub == 0x13 else 16
		if d.size() >= o + 2:
			var cod := (d[o] << 8) | d[o + 1]
			if sub == 0x13:
				aviso_sistema.emit({0xee: "Nível da guilda aumentado.", 0x16c: "A guilda já está no nível máximo.", 0x16d: "Membros insuficientes.",
					0x16e: "Faltam itens.", 0x16f: "Pontos da guilda insuficientes.", 0x0c: "Só o mestre da guilda pode fazer isso.", 10: "Ouro insuficiente."}.get(cod, "Código %d" % cod))
			else:
				aviso_sistema.emit("Concentrado de fletta doado." if cod == 0xee else ("Você não tem o item." if cod == 9 else "Não foi possível doar."))
	elif cat == 0x03 and sub == 0x05:
		# 03/05 saiu do grupo: eid BE32, codigo BE16 (o proprio eid = o grupo acabou para mim)
		if d.size() >= 4:
			var quem := Pacote.ler_u32be(d, 0)
			if quem == eid:
				grupo = []
			else:
				grupo = grupo.filter(func(m): return m["eid"] != quem)
				if grupo.size() <= 1:
					grupo = []
			grupo_mudou.emit()
	elif cat == 0x03 and sub == 0x0b:
		# 03/0b posicao de um do grupo no mini-mapa: eid BE32, mapa BE32, x, z (float LE)
		if d.size() >= 16:
			var quem := Pacote.ler_u32be(d, 0)
			for m in grupo:
				if m["eid"] == quem:
					m["mapa"] = Pacote.ler_u32be(d, 4)
					m["x"] = d.decode_float(8)
					m["y"] = d.decode_float(12)
	elif cat == 0x10 and sub == 0x04:
		# 10/04 (ao entrar e quando chega carta): u32 BE cartas nao lidas
		if d.size() >= 4:
			cartas_novas = Pacote.ler_u32be(d, 0)
			cartas_mudaram.emit()
	elif cat == 0x08 and sub == 0x02:
		_status(d)
	elif cat == 0x06 and sub == 0x05:
		# 06/05 lista: +0 eid BE32, +4 ?, +5 numero, registros de 147 bytes
		if d.size() >= 6:
			inventario = {}
			var n := d[5]
			for i in n:
				if 6 + (i + 1) * 147 <= d.size():
					_por_item(d.slice(6 + i * 147, 6 + (i + 1) * 147))
			inventario_mudou.emit()
	elif cat == 0x06 and sub == 0x06:
		# 06/06 poe na casa: +0 eid BE32, +4 u8, +5 registro 147 (item 0 ou qtd 0 = casa vazia)
		if d.size() >= 5 + 147:
			_por_item(d.slice(5, 5 + 147))
			inventario_mudou.emit()
	elif cat == 0x06 and sub == 0x03:
		# 06/03 aviso de item recebido: +4 qtd BE32, +8 item BE32, +12 codigo BE16 (0x5B)
		if d.size() >= 14 and ((d[12] << 8) | d[13]) == 0x5B:
			recebeu_item.emit(Pacote.ler_u32be(d, 8), Pacote.ler_u32be(d, 4))
		elif d.size() >= 14:
			# 06/03 do chao (ground.py / AMo 0x00652b1d): +0 chave1, +4 numero no chao, +8 item, +12 codigo
			var k1 := Pacote.ler_u32be(d, 0)
			var g := Pacote.ler_u32be(d, 4)
			var cod := (d[12] << 8) | d[13]
			if k1 == eid:
				pegando = -1                       # qualquer codigo com o meu eid acaba a espera do pedido
			match cod:
				0x5A:                              # peguei (eco) ou sumiu (chave 0xFFFFFFFF)
					_tirar_chao(g)
				0x1D6:                             # o animal pegou
					var it := Pacote.ler_u32be(d, 8)
					_tirar_chao(g)
					aviso_sistema.emit("Você adquiriu: %s." % Itens.info(it)["nome"])
				0x09:
					_tirar_chao(g)
					aviso_sistema.emit("Item ausente.")
				0x0B:
					aviso_sistema.emit("A mochila está cheia.")
				0x67:
					aviso_sistema.emit("Sem direito de pegar o espólio.")
	elif cat == 0x06 and sub == 0x04 and d.size() >= 181:
		# 06/04 item no chao: +0 dono, +4 numero, +8 regra (0 pessoal, 1 grupo), +12 s de direito, +16 s ate sumir,
		# +20 registro 147 B (item +2, qtd +16), +167 x, +171 y, +175 altura (f32 LE), +179 codigo (0x93 = so aviso)
		if ((d[179] << 8) | d[180]) != 0x93:
			var g := Pacote.ler_u32be(d, 4)
			chao[g] = {"dono": Pacote.ler_u32be(d, 0), "regra": Pacote.ler_u32be(d, 8), "item": Pacote.ler_u32le(d, 22),
				"qtd": Pacote.ler_u32le(d, 36), "pos": Vector3(d.decode_float(167), d.decode_float(171), d.decode_float(175)),
				"ate": Time.get_ticks_msec() + 1000 * clampi(Pacote.ler_u32be(d, 16) if d[16] < 0x80 else 0, 5, 62)}
			chao_apareceu.emit(g)
	elif cat == 0x06 and sub == 0x48:
		# 06/48 sacola de presentes: pagina, na pagina, total (BE32), registros 16 B LE: uid, 0, item, qtd
		if d.size() >= 12:
			var n := Pacote.ler_u32be(d, 4)
			presentes_total = Pacote.ler_u32be(d, 8)
			presentes = []
			for i in n:
				var o := 12 + i * 16
				if o + 16 <= d.size():
					presentes.append({"uid": d.decode_u32(o), "item": d.decode_u32(o + 8), "qtd": d.decode_u32(o + 12)})
			presentes_mudaram.emit()
	elif cat == 0x09 and sub == 0x02:
		# 09/02 missoes ativas: +0 eid, +4 n BE16, registros 1044: id LE32 + 20 blocos de 52 (progresso em +8)
		if d.size() >= 6:
			var n := (d[4] << 8) | d[5]
			for i in n:
				var o := 6 + i * 1044
				if o + 1044 > d.size():
					break
				var pr := []
				for b in 20:
					pr.append(d.decode_s32(o + 4 + b * 52 + 8))
				var q := d.decode_u32(o)
				missoes[q] = pr
				if acompanhar.size() < 2 and not q in acompanhar:
					acompanhar.append(q)
			missoes_mudaram.emit()
	elif cat == 0x09 and sub == 0x03:
		# 09/03 progresso: +4 missao, +8 tipo, +12 alvo, +16 valor (BE)
		if d.size() >= 20:
			var q := Pacote.ler_u32be(d, 4)
			var tipo := Pacote.ler_u32be(d, 8)
			var alvo := Pacote.ler_u32be(d, 12)
			var info: Dictionary = Missoes.dados(q)
			if missoes.has(q):
				for ob in info.get("o", []):
					if int(ob[1]) == tipo and int(ob[2]) == alvo:
						missoes[q][int(ob[0])] = Pacote.ler_u32be(d, 16)
			missoes_mudaram.emit()
	elif cat == 0x09 and sub == 0x04:
		# 09/04 feitas: +4 n1 BE16, +6 n2 BE16, depois n1 e n2 ids LE32
		if d.size() >= 8:
			var n1 := (d[4] << 8) | d[5]
			var n2 := (d[6] << 8) | d[7]
			missoes_feitas = {}
			for i in n1 + n2:
				if 8 + i * 4 + 4 <= d.size():
					missoes_feitas[d.decode_u32(8 + i * 4)] = true
			missoes_mudaram.emit()
	elif cat == 0x09 and (sub == 0x00 or sub == 0x01 or sub == 0x05):
		# 09/00 pegou (+12 codigo 0x51), 09/01 entregou (+16 0x51), 09/05 desistiu
		if d.size() >= 8:
			var q := Pacote.ler_u32be(d, 4)
			if sub == 0x01 and d.size() >= 18 and ((d[16] << 8) | d[17]) == 0x51:
				missoes.erase(q)
				missoes_feitas[q] = true
				acompanhar.erase(q)
			elif sub == 0x05:
				missoes.erase(q)
				acompanhar.erase(q)
			elif sub == 0x00 and d.size() >= 14 and ((d[12] << 8) | d[13]) == 0x51:
				if not missoes.has(q):
					var z := []
					z.resize(20)
					z.fill(0)
					missoes[q] = z
				if acompanhar.size() < 2 and not q in acompanhar:
					acompanhar.append(q)
			missoes_mudaram.emit()
	elif cat == 0x15 and sub == 0x02:
		# 15/02 maquinas: BE pagina, 1, maquinas, registros; registros 16 B LE: maquina, casa, 0, 2, custo, premios, topo
		if d.size() >= 8:
			var n := (d[6] << 8) | d[7]
			gacha = []
			for i in n:
				var o := 8 + i * 16
				if o + 16 <= d.size() and d.decode_u16(o + 2) == 1:
					gacha.append({"m": d.decode_u16(o), "custo": d.decode_u16(o + 8), "premios": d.decode_u16(o + 10), "topo": d.decode_u32(o + 12)})
			gacha_mudou.emit()
	elif cat == 0x15 and sub == 0x03:
		# 15/03 premios: BE maquina, casa, n, 2; registros 12 B LE: numero, item, qtd, peso, raro
		if d.size() >= 8:
			var m := (d[0] << 8) | d[1]
			var n := (d[4] << 8) | d[5]
			var lst := []
			for i in n:
				var o := 8 + i * 12
				if o + 12 <= d.size():
					lst.append([d.decode_u32(o + 2), d.decode_u16(o + 6), d.decode_u16(o + 8), d.decode_u16(o + 10)])
			gacha_premios[m] = lst
			gacha_mudou.emit()
	elif cat == 0x15 and sub == 0x04:
		# 15/04 resultado: BE maquina, 0, casa, 0, 6 zeros, item BE32, numero do premio BE32, codigo
		if d.size() >= 22:
			var m := (d[0] << 8) | d[1]
			var k := Pacote.ler_u32be(d, 18)
			var q := 1
			var lst: Array = gacha_premios.get(m, [])
			if k >= 1 and k <= lst.size():
				q = lst[k - 1][1]
			gacha_premio.emit(Pacote.ler_u32be(d, 14), q)
	elif cat == 0x06 and sub == 0x1c:
		# 06/1c armazem: +8 nivel, +12 capacidade, +16 n, +20 codigo, registros 146: item, casa u16, registro 147 a partir de +7
		if d.size() >= 22:
			armazem_cap = maxi(armazem_cap, Pacote.ler_u32be(d, 12) if Pacote.ler_u32be(d, 12) < 1000 else d.decode_u32(12))
			var n := Pacote.ler_u32be(d, 16) if Pacote.ler_u32be(d, 16) < 1000 else d.decode_u32(16)
			if n > 0:
				armazem = {}
			for i in n:
				var o := 22 + i * 146
				if o + 146 > d.size():
					break
				var it := d.decode_u32(o)
				armazem[d.decode_u16(o + 4)] = {"item": it, "qtd": maxi(1, d.decode_u16(o + 15))}
			armazem_mudou.emit()
	elif cat == 0x06 and sub == 0x2b:
		# 06/2b cofre da conta: mesma cabeca do 06/1c, registros de 151 (item, casa u16, u32 0, registro 147 a partir de +6)
		if d.size() >= 22:
			var n := Pacote.ler_u32be(d, 16) if Pacote.ler_u32be(d, 16) < 1000 else d.decode_u32(16)
			armazem = {}
			armazem_cap = 56
			for i in n:
				var o := 22 + i * 151
				if o + 151 > d.size():
					break
				armazem[d.decode_u16(o + 4)] = {"item": d.decode_u32(o), "qtd": maxi(1, d.decode_u16(o + 20))}
			armazem_mudou.emit()
	elif cat == 0x06 and sub == 0x2e:
		# 06/2e tipos de cofre do NPC: +8 u16 n, n x (u32 LE tipo, u32 LE nivel): 1 personagem, 2 guilda
		if d.size() >= 10:
			armazem_tipos = {}
			var n := (d[8] << 8) | d[9]
			for i in n:
				if 10 + i * 8 + 8 <= d.size():
					armazem_tipos[d.decode_u32(10 + i * 8)] = d.decode_u32(14 + i * 8)
			armazem_mudou.emit()
	elif cat == 0x06 and sub == 0x16:
		# 06/16 artesanato: +8 receita BE32, +12 codigo BE16 (0x6f ok, 0x70 ouro, 0x71 mochila, 0x72 material, 0x85 falhou)
		if d.size() >= 14:
			artesanato_feito.emit(Pacote.ler_u32be(d, 8), (d[12] << 8) | d[13])
	elif cat == 0x0c and sub == 0x0e:
		# 0c/0e cofre da guilda: como o 06/1c, em paginas de 50 (o codigo +20 = numero da pagina)
		if d.size() >= 22:
			var pg := (d[20] << 8) | d[21]
			if pg == 0:
				armazem = {}
			armazem_cap = Pacote.ler_u32be(d, 12) if Pacote.ler_u32be(d, 12) < 100000 else d.decode_u32(12)
			var n := Pacote.ler_u32be(d, 16) if Pacote.ler_u32be(d, 16) < 1000 else d.decode_u32(16)
			for i in n:
				var o := 22 + i * 146
				if o + 146 > d.size():
					break
				armazem[d.decode_u16(o + 4)] = {"item": d.decode_u32(o), "qtd": maxi(1, d.decode_u16(o + 15))}
			armazem_tipos[2] = Pacote.ler_u32be(d, 8) if Pacote.ler_u32be(d, 8) < 10 else d.decode_u32(8)
			armazem_mudou.emit()
	elif cat == 0x0c and (sub == 0x0c or sub == 0x0d):
		if d.size() >= 22:
			var cod := (d[d.size() - 2] << 8) | d[d.size() - 1]
			if cod == 0x0c:
				aviso_sistema.emit("Sem permissao no cofre da guilda.")
		if armazem_npc >= 0:
			armazem_lista(armazem_npc)
	elif cat == 0x06 and sub == 0x1d or cat == 0x0c and sub == 0x0f:
		# 06/1d expandiu: +8 u16 codigo (0xc6 ok, 10 sem ouro), +10 u32 nivel novo
		if d.size() >= 14:
			var cod := (d[8] << 8) | d[9]
			if cod == 0xc6:
				armazem_tipos[2 if cat == 0x0c else 1] = Pacote.ler_u32be(d, 10) if Pacote.ler_u32be(d, 10) < 10 else d.decode_u32(10)
				aviso_sistema.emit("Cofre expandido.")
				if armazem_npc >= 0:
					armazem_lista(armazem_npc)
			elif cod == 10:
				aviso_sistema.emit("Ouro insuficiente para expandir o cofre.")
			else:
				aviso_sistema.emit("Nao e possivel expandir mais o cofre.")
			armazem_mudou.emit()
	elif cat == 0x06 and (sub == 0x1a or sub == 0x1b or sub == 0x29 or sub == 0x2a):
		# guardou/tirou: pede a lista de novo
		if armazem_npc >= 0:
			armazem_lista(armazem_npc)
	elif cat == 0x04 and sub == 0x03:
		if d.size() >= 5:
			var id := Pacote.ler_u32be(d, 1) & 0xffff
			if entidades.erase(id):
				entidade_sumiu.emit(id)

## 03/06 lista do grupo: +0 modo (0 tudo, 1 atualiza), +1 numero BE16, registros de 33 bytes LE
## (u8 lider, eid, classe, HP, HP max, MP, MP max, nivel, canal), depois os nomes (u8 letras, UTF-32LE, 4 zeros)
## 03/03 (grupo) e 03/0c (amigo): a BE, b BE, codigo BE16, nome1\0, nome2\0
func _convite_03(sub: int, d: PackedByteArray) -> void:
	var a := Pacote.ler_u32be(d, 0)
	var b := Pacote.ler_u32be(d, 4)
	var cod := (d[8] << 8) | d[9]
	var st := _cstrs(d, 10, 2)
	var dd := {"a": a, "b": b, "n1": st[0], "n2": st[1], "nome": st[0]}
	if sub == 0x03:
		match cod:
			0x31:
				if not bloqueados.has(st[0]):
					dd["texto"] = "%s convida - o para o esquadrão." % st[0]
					convite.emit("grupo", dd)
			0x33:
				aviso_sistema.emit("[%s] recusou o convite." % st[1])
			0x34:
				aviso_sistema.emit("Esquadrão formado.")
			0x35:
				aviso_sistema.emit("%s já é membro de um esquadrão." % st[1])
	else:
		match cod:
			0x170:
				if not bloqueados.has(st[0]):
					dd["texto"] = "%s quer adicioná-lo à sua lista de amigos. Permissão?" % st[0]
					convite.emit("amigo", dd)
			0x171, 0x175:
				aviso_sistema.emit("O personagem foi adicionado à lista de amigos.")
			0x172:
				aviso_sistema.emit("Outro jogador recusou o seu pedido.")
			0x174:
				aviso_sistema.emit("Sua lista de amigos está cheia.")

static func _cstr(d: PackedByteArray, o: int) -> String:
	if o >= d.size():
		return ""
	var z := d.slice(o)
	var i := z.find(0)
	return (z.slice(0, i) if i >= 0 else z).get_string_from_utf8()

## n textos com zero no fim, a partir de o
static func _cstrs(d: PackedByteArray, o: int, n: int) -> Array:
	var out := []
	for i in n:
		var z := d.slice(o) if o < d.size() else PackedByteArray()
		var k := z.find(0)
		out.append((z.slice(0, k) if k >= 0 else z).get_string_from_utf8())
		o += (k + 1) if k >= 0 else z.size()
	return out

func _grupo_lista(d: PackedByteArray) -> void:
	if d.size() < 3:
		return
	var n := (d[1] << 8) | d[2]
	var lista := []
	var o := 3
	for i in n:
		if o + 33 > d.size():
			return
		lista.append({"lider": d[o] != 0, "eid": d.decode_u32(o + 1), "classe": d.decode_u32(o + 5), "hp": d.decode_u32(o + 9),
			"hp_max": maxi(1, d.decode_u32(o + 13)), "mp": d.decode_u32(o + 17), "mp_max": maxi(1, d.decode_u32(o + 21)),
			"nivel": d.decode_u32(o + 25), "canal": d.decode_u32(o + 29), "nome": "", "mapa": -1, "x": 0.0, "y": 0.0})
		o += 33
	for m in lista:
		if o >= d.size():
			break
		var k := d[o]
		var t := ""
		for j in k:
			if o + 1 + 4 * j + 4 <= d.size():
				t += char(d.decode_u32(o + 1 + 4 * j))
		m["nome"] = t
		o += 1 + 4 * k + 4
	# atualizacao (modo 1): guarda o que ja se sabia da posicao
	for m in lista:
		for v in grupo:
			if v["eid"] == m["eid"]:
				m["mapa"] = v["mapa"]
				m["x"] = v["x"]
				m["y"] = v["y"]
	grupo = lista if lista.size() > 1 else []
	grupo_mudou.emit()

## 08/02 atributos (docs/stats.md do servidor): +6 5 x u16 base (forca, destreza, vitalidade, inteligencia, sabedoria),
## +18 5 x u16 bonus; bloco A (+32, total) e B (+412, base) de floats LE. A janela mostra A e (+A-B).
const STATUS_CAMPOS := {"hp": 0, "reg_hp": 4, "mp": 12, "reg_mp": 16, "alcance": 24, "evasao": 28, "bloqueio": 32,
	"atq_fis": 52, "vel_atq": 56, "def_fis": 64, "atq_mag": 80, "def_mag": 88, "vel_hab": 96, "mult_crit": 100,
	"atq_fis_mais": 116, "atq_mag_mais": 124, "crit": 132, "absorve_hp": 304, "absorve_mp": 316, "reflete": 292}
func _status(d: PackedByteArray) -> void:
	if d.size() < 412 + 140:
		return
	var at := []
	var mais := []
	for i in 5:
		at.append(_u16_ok(d, 6 + 2 * i))
		mais.append(_u16_ok(d, 18 + 2 * i))
	var a := {}
	var b := {}
	for k in STATUS_CAMPOS:
		a[k] = d.decode_float(32 + STATUS_CAMPOS[k])
		b[k] = d.decode_float(412 + STATUS_CAMPOS[k]) if 412 + STATUS_CAMPOS[k] + 4 <= d.size() else a[k]
	status = {"atrib": at, "atrib_mais": mais, "A": a, "B": b}
	status_mudou.emit()

## u16 dos atributos: o servidor grava em LE; se der um numero absurdo, le em BE
static func _u16_ok(d: PackedByteArray, o: int) -> int:
	var v := d.decode_u16(o)
	return v if v < 20000 else ((d[o] << 8) | d[o + 1])

## escolheu o personagem: 02/04 (+0 eid BE, +4 zeros) - mesmo pacote do cliente de PC
func entrar_mundo(e: int, nm: String, nv: int, cls := 0, eq := {}) -> void:
	eid = e
	nome = nm
	nivel = nv
	ranque = 0
	for p in personagens:
		if int(p.get("eid", 0)) == e:
			ranque = int(p.get("ranque", 0))
	classe = cls
	equip = eq
	mapa_id = 0
	no_mundo = false
	entidades.clear()
	amigos.clear()
	guilda = {}
	guilda_membros.clear()
	carregar_bloqueados()
	bot = {}
	bot_ligado = false
	habilidades.clear()
	grupo = []
	cartas_novas = 0
	status = {}
	inventario = {}
	missoes = {}
	missoes_feitas = {}
	acompanhar = []
	var d := Pacote.u32be(eid)
	d.append_array(PackedByteArray([0, 0, 0, 0]))
	conexao.enviar(0x02, 0x04, d)

func _tirar_chao(g: int) -> void:
	if chao.has(g):
		chao.erase(g)
		chao_sumiu.emit(g)

## C 06/03 pegar do chao: eid, numero no chao, item, u16 0x5A (o servidor responde com o eco = peguei)
func pegar_chao(g: int) -> void:
	if not chao.has(g):
		return
	pegando = g
	var d := _eid()
	d.append_array(Pacote.u32be(g))
	d.append_array(Pacote.u32be(int(chao[g]["item"])))
	d.append_array(Pacote.u16be(0x5A))
	conexao.enviar(0x06, 0x03, d)

## pode pegar: e meu, de ninguem, ou ja passou o tempo do direito (o servidor confere de novo)
func chao_meu(g: int) -> bool:
	var c = chao.get(g)
	return c != null and (int(c["dono"]) == eid or int(c["dono"]) < 1 or int(c["dono"]) == 0xFFFFFFFF or int(c["regra"]) == 1)

func _mudar_mapa(m: int) -> void:
	if m != mapa_id:
		mapa_id = m
		entidades.clear()
		for g in chao.keys():
			_tirar_chao(g)
		mapa_mudou.emit(m)

## vestido: 31 slots de u32 (id do item) a partir de base + 4*slot (04/02 base 68, cartao 02/01 base 128)
static func equipamento(d: PackedByteArray, base: int) -> Dictionary:
	var eq := {}
	for sl in [1, 2, 3, 4, 7, 8]:
		var it := Pacote.ler_u32le(d, base + 4 * sl)
		if it:
			eq[sl] = it
	return eq

static func _floats(d: PackedByteArray, o: int) -> Vector3:
	return Vector3(d.decode_float(o), d.decode_float(o + 4), d.decode_float(o + 8))

## 04/02 aparecer: +1 tipo (0 jogador, 1 monstro/NPC), +2 id LE, +6 posicao 3 x f32, +18 angulo,
## +38 corrida, +50 nivel u16, +0x40 npc (monstro), +253 tamanho do nome e +254 nome UTF-8 (jogador)
func _aparecer(d: PackedByteArray) -> void:
	if d.size() < 60:
		return
	var tipo := d[1]
	var id := Pacote.ler_u32le(d, 2)
	var p := _floats(d, 6)
	if tipo == 0 and id == eid:
		pos = p
		hp = Pacote.ler_u32le(d, 22)
		hp_max = maxi(1, Pacote.ler_u32le(d, 26))
		if d.size() > 242:
			classe = Pacote.ler_u16le(d, 240)
			equip = equipamento(d, 68)
		angulo = d.decode_float(18)
		var v := d.decode_float(38)
		if v > 10.0 and v < 2000.0:
			corrida = v
		no_mundo = true
		minha_posicao.emit()
		return
	var e := {"tipo": tipo, "pos": p, "destino": p, "modo": 2, "nivel": Pacote.ler_u16le(d, 50), "nome": "", "npc": 0, "classe": 0,
		"corrida": 150.0, "passo": 60.0, "angulo": d.decode_float(18),
		"hp": Pacote.ler_u32le(d, 22), "hp_max": maxi(1, Pacote.ler_u32le(d, 26))}   # +22 HP, +26 HP maximo
	var vc := d.decode_float(38)
	var vp := d.decode_float(42)
	if vc > 10.0 and vc < 2000.0:
		e["corrida"] = vc                             # +38 corrida e +42 passo (unidades do jogo por segundo)
	if vp > 5.0 and vp < 2000.0:
		e["passo"] = vp
	if tipo == 0 and d.size() > 254:
		var n := mini(d[253], d.size() - 254)
		e["nome"] = d.slice(254, 254 + n).get_string_from_utf8()
		e["classe"] = Pacote.ler_u16le(d, 240)          # +240 classe (u16), +242 ranque
		e["equip"] = equipamento(d, 68)
	elif d.size() >= 0x48:
		e["npc"] = Pacote.ler_u32le(d, 0x40)
	e["eid"] = id
	var k := id & 0xffff
	entidades[k] = e
	entidade_apareceu.emit(k)

## 04/01 mover: +0 tipo, +1 modo (0 anda, 1 corre, 2 para, 3-5 pulo), +2 id BE, +6 de, +18 para, +30 angulo
func _mover(d: PackedByteArray) -> void:
	if d.size() < 34:
		return
	var k := Pacote.ler_u32be(d, 2) & 0xffff
	if not entidades.has(k):
		return
	var e: Dictionary = entidades[k]
	e["novo"] = true                                    # a tela confere se o boneco ficou para tras
	e["pos"] = _floats(d, 6)
	e["destino"] = _floats(d, 18)
	e["modo"] = d[1]
	entidade_moveu.emit(k)

## 05/02 resultado de um golpe (mesmo do PC): +0 tipo do atacante, +1 id BE, +10 numero de alvos,
## a partir de +15 registros de 30 bytes: +0 tipo do alvo, +1 id LE, +5 tipo do golpe, +6 dano i32 LE (negativo = cura)
func _dano(d: PackedByteArray) -> void:
	if d.size() < 25:
		return
	var n: int = d[10]
	var meu := d[0] == 0 and Pacote.ler_u32be(d, 1) == eid
	for j in n:
		var o := 15 + 30 * j
		if o + 10 > d.size():
			break
		var alvo := Pacote.ler_u32le(d, o + 1)
		var tipo: int = d[o + 5]
		var dano := d.decode_s32(o + 6)
		if d[o] == 0 and alvo == eid:
			hp = clampi(hp - dano, 0, hp_max)
			meu_hp.emit()
			golpe.emit(-1, dano, tipo, meu)
			continue
		var k := alvo & 0xffff
		if not entidades.has(k):
			continue
		var e: Dictionary = entidades[k]
		e["hp"] = clampi(int(e["hp"]) - dano, 0, int(e["hp_max"]))
		golpe.emit(k, dano, tipo, meu)
		entidade_dano.emit(k, dano)

## golpe comum, igual ao PC: 05/00 (inicio, 49 bytes) e depois 05/01 (acerto, 32 bytes) no mesmo alvo.
## 05/00: +0 tipo 0, +1 eid BE, +5 modo 0, +6 numero do golpe BE (= animacao AN<n> do corpo: o PC toca essa), +10 minha posicao, +22 angulo, +26 tipo do alvo (1 monstro),
##        +27 id do alvo BE, +31 posicao do alvo, +43 f32, +47 resultado (o servidor devolve 0x0024)
## 05/01: o mesmo ate +22, +26 numero de alvos (1), +27 tipo, +28 id BE. O servidor calcula dano, drop e experiencia.
func _cabeca_golpe(alvo_pos: Vector3, golpe: int, modo := 0) -> PackedByteArray:
	var d := PackedByteArray([0])
	d.append_array(Pacote.u32be(eid))
	d.append(modo)
	d.append_array(Pacote.u32be(golpe))
	for v in [pos.x, pos.y, pos.z]:
		d.append_array(_f32(v))
	angulo = fposmod(atan2(alvo_pos.x - pos.x, alvo_pos.y - pos.y) + PI, TAU)
	d.append_array(_f32(angulo))
	return d

## modo 0 = golpe normal (golpe = numero da animacao); modo 1 = habilidade (golpe = id da habilidade), como o PC.
## alvo_tipo 1 = monstro, 0 = jogador (habilidade em si mesmo ou num aliado)
func golpe_inicio(alvo_eid: int, alvo_pos: Vector3, golpe: int, modo := 0, alvo_tipo := 1) -> void:
	var d := _cabeca_golpe(alvo_pos, golpe, modo)
	d.append(alvo_tipo)
	d.append_array(Pacote.u32be(alvo_eid))
	for v in [alvo_pos.x, alvo_pos.y, alvo_pos.z, 55.0]:
		d.append_array(_f32(v))
	d.append_array(PackedByteArray([0, 0]))
	conexao.enviar(0x05, 0x00, d)

func golpe_acerto(alvo_eid: int, alvo_pos: Vector3, golpe: int, modo := 0, alvo_tipo := 1) -> void:
	var d := _cabeca_golpe(alvo_pos, golpe, modo)
	d.append_array(PackedByteArray([1, alvo_tipo]))
	d.append_array(Pacote.u32be(alvo_eid))
	conexao.enviar(0x05, 0x01, d)

## 05/03 preparar habilidade (CAttackSkillReadyPacket): tipo 0, eid, id, nivel, posicao, angulo, tipo do alvo,
## eid do alvo, u16 0x24. O servidor devolve (o PC tambem poe 0x24 no proprio pacote).
func habilidade_preparar(sid: int, alvo_eid: int, alvo_pos: Vector3, alvo_tipo := 1) -> void:
	var d := PackedByteArray([0])
	d.append_array(Pacote.u32be(eid))
	d.append_array(Pacote.u32be(sid))
	d.append_array(Pacote.u32be(int(habilidades.get(sid, 1))))
	for v in [pos.x, pos.y, pos.z]:
		d.append_array(_f32(v))
	if alvo_eid != eid:
		angulo = fposmod(atan2(alvo_pos.x - pos.x, alvo_pos.y - pos.y) + PI, TAU)
	d.append_array(_f32(angulo))
	d.append(alvo_tipo)
	d.append_array(Pacote.u32be(alvo_eid))
	d.append_array(Pacote.u16be(0x24))
	conexao.enviar(0x05, 0x03, d)

## bate-papo: 03/00 igual ao PC (o servidor devolve a mensagem para quem falou)
## canais: 1 Geral (perto), 2 Grupo, 3 Guilda, 5 Uniao, 6 Coalizao, 7 Comercio
func falar(canal: int, texto: String) -> void:
	var d := Pacote.u32be(eid)
	d.append_array(Pacote.u32be(canal))
	d.append(0)
	d.append_array(nome.to_utf8_buffer())
	d.append(0)
	d.append_array(texto.left(120).to_utf8_buffer())
	d.append(0)
	conexao.enviar(0x03, 0x00, d)

## grito (aba Grito): C 03/08 +0 u32 0, +4 u16 0x0019, +6 u8 0, nome\0, texto\0 (custa 50 de ouro no servidor)
func gritar(texto: String) -> void:
	var d := PackedByteArray([0, 0, 0, 0, 0x00, 0x19, 0])
	d.append_array(nome.to_utf8_buffer())
	d.append(0)
	d.append_array(texto.left(120).to_utf8_buffer())
	d.append(0)
	conexao.enviar(0x03, 0x08, d)

## 04/00: a cena esta pronta (mesmo do PC: +0 0, +1 eid BE, +5 x y z, +17 angulo, +21 0)
func cena_pronta() -> void:
	var d := PackedByteArray([0])
	d.append_array(Pacote.u32be(eid))
	d.append_array(_f32(pos.x)); d.append_array(_f32(pos.y)); d.append_array(_f32(pos.z))
	d.append_array(_f32(angulo))
	d.append(0)
	conexao.enviar(0x04, 0x00, d)

## 04/01 do proprio personagem (igual ao PC): modo 1 correndo / 2 parado; destino ~200 a frente
func andar(de: Vector3, para: Vector3, modo: int) -> void:
	var d := PackedByteArray([0, modo])
	d.append_array(Pacote.u32be(eid))
	for v in [de.x, de.y, de.z, para.x, para.y, para.z]:
		d.append_array(_f32(v))
	var dx := para.x - de.x
	var dy := para.y - de.y
	if absf(dx) + absf(dy) > 0.5:
		angulo = fposmod(atan2(dx, dy) + PI, TAU)   # como o PC correndo: atan2 + pi
	d.append_array(_f32(angulo))
	d.append_array(PackedByteArray([0, 5 if modo != 2 else 0]))
	pos = de
	conexao.enviar(0x04, 0x01, d)

static func _f32(v: float) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(4)
	b.encode_float(0, v)
	return b

## 02/01: um cartao da tela de personagens. +1 eid (BE), +9 classe (LE u16), +11 ranque,
## +49 nivel (LE u16), +383 tamanho do nome, +385 nome (1 letra por u32 LE).
func _cartao(d: PackedByteArray) -> void:
	if d.size() < 390:
		return
	var eid := Pacote.ler_u32be(d, 1)
	if eid == 0:
		personagens_mudaram.emit()          # cartao vazio: conta sem personagem
		return
	var n := mini(d[383], 24)
	var nome := ""
	for i in n:
		nome += String.chr(Pacote.ler_u32le(d, 385 + i * 4))
	for p in personagens:
		if p["eid"] == eid:
			return
	personagens.append({"eid": eid, "nome": nome, "nivel": Pacote.ler_u16le(d, 49),
		"classe": Pacote.ler_u16le(d, 9), "ranque": d[11], "equip": equipamento(d, 128)})
	personagens_mudaram.emit()

# ---------------------------------------------------------------- itens, missoes, gacha, armazem
const OURO := 999999
## registro de 147 bytes: +0 contêiner, +1 casa, +2 item LE32, +6 slot vestido, +16 quantidade (ouro: u32)
func _por_item(r: PackedByteArray) -> void:
	var c := r[0]
	var sl := r[1]
	var it := r.decode_u32(2)
	var q := r.decode_u32(16) if it == OURO else r.decode_u16(16)
	var k := "%d:%d" % [c, sl]
	if it == 0 or (q == 0 and it != OURO and c != 0):
		inventario.erase(k)
		if c == 0:
			equip.erase(sl)
		return
	inventario[k] = {"c": c, "s": sl, "item": it, "qtd": maxi(q, 1) if it != OURO else q, "rec": r}
	if c == 0:
		equip[sl] = it

func ouro() -> int:
	for v in inventario.values():
		if v["item"] == OURO:
			return v["qtd"]
	return 0

## itens de um contêiner (1 sacola especial, 2..4 bolsas), em ordem de casa
func itens_de(c: int) -> Array:
	var out := []
	for v in inventario.values():
		if v["c"] == c and v["item"] != OURO:
			out.append(v)
	out.sort_custom(func(a, b): return a["s"] < b["s"])
	return out

func contar_item(item: int) -> int:
	var n := 0
	for v in inventario.values():
		if v["item"] == item and v["c"] != 0:
			n += v["qtd"]
	return n

func _eid() -> PackedByteArray:
	return Pacote.u32be(eid)

## 06/02 usar: eid, contêiner, casa, item BE32 (+5 zeros)
func usar_item(c: int, sl: int, item: int) -> void:
	var d := _eid()
	d.append(c); d.append(sl)
	d.append_array(Pacote.u32be(item))
	d.append_array(PackedByteArray([0, 0, 0, 0, 0]))
	conexao.enviar(0x06, 0x02, d)

## 06/00 vestir: eid, contêiner, casa, FF, item BE32
func vestir(c: int, sl: int, item: int) -> void:
	var d := _eid()
	d.append(c); d.append(sl); d.append(0xff)
	d.append_array(Pacote.u32be(item))
	d.append(0)
	conexao.enviar(0x06, 0x00, d)

## 06/01 tirar: eid, 0, slot, slot, item BE32
func tirar(slot: int, item: int) -> void:
	var d := _eid()
	d.append(0); d.append(slot); d.append(slot)
	d.append_array(Pacote.u32be(item))
	conexao.enviar(0x06, 0x01, d)

## 06/07 jogar fora: eid, contêiner, casa, item BE32
func jogar_fora(c: int, sl: int, item: int) -> void:
	var d := _eid()
	d.append(c); d.append(sl)
	d.append_array(Pacote.u32be(item))
	conexao.enviar(0x06, 0x07, d)

## 06/48 pagina da sacola de presentes; 06/49 pegar (9 bytes, uid BE32, 0x0175, uid LE32)
func presentes_pagina(pg := 1) -> void:
	conexao.enviar(0x06, 0x48, Pacote.u32be(pg))

func presente_pegar(uid: int) -> void:
	var d := _eid()
	d.append_array(PackedByteArray([0, 0, 0, 0, 0]))
	d.append_array(Pacote.u32be(uid))
	d.append_array(Pacote.u16be(0x0175))
	var le := PackedByteArray()
	le.resize(4)
	le.encode_u32(0, uid)
	d.append_array(le)
	conexao.enviar(0x06, 0x49, d)

## 06/0d comprar: eid, eid do vendedor, item BE32, codigo BE16, qtd BE64
func comprar(vendedor: int, item: int, qtd: int) -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(vendedor))
	d.append_array(Pacote.u32be(item))
	d.append_array(Pacote.u16be(0))
	d.append_array(Pacote.u32be(0))
	d.append_array(Pacote.u32be(qtd))
	conexao.enviar(0x06, 0x0d, d)

## 06/0e vender: eid, contêiner u32, casa u32, item, eid do vendedor, codigo 0x2D, qtd BE64
func vender(c: int, sl: int, item: int, vendedor: int, qtd: int) -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(c))
	d.append_array(Pacote.u32be(sl))
	d.append_array(Pacote.u32be(item))
	d.append_array(Pacote.u32be(vendedor))
	d.append_array(Pacote.u16be(0x2d))
	d.append_array(Pacote.u32be(0))
	d.append_array(Pacote.u32be(qtd))
	conexao.enviar(0x06, 0x0e, d)

## missoes: 09/00 pegar, 09/01 entregar, 09/05 desistir (+0 eid, +4 missao BE); 09/03 falar com NPC
func missao_pegar(q: int) -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(q))
	d.append_array(PackedByteArray([0, 0, 0, 0, 0, 0]))
	conexao.enviar(0x09, 0x00, d)

func missao_entregar(q: int) -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(q))
	d.append_array(PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0, 0, 0]))
	conexao.enviar(0x09, 0x01, d)

func missao_desistir(q: int) -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(q))
	conexao.enviar(0x09, 0x05, d)

func missao_falar(q: int, npc: int) -> void:
	var d := _eid()
	for v in [q, 8, npc, 1]:
		d.append_array(Pacote.u32be(v))
	conexao.enviar(0x09, 0x03, d)

## gacha: 15/02 lista, 15/03 premios, 15/04 girar (moeda: contêiner e casa BE32)
func gacha_lista() -> void:
	conexao.enviar(0x15, 0x02, PackedByteArray([0, 1, 0, 1, 0, 0, 0, 0]))

func gacha_ver(m: int) -> void:
	var d := Pacote.u16be(m)
	d.append_array(Pacote.u16be(1)); d.append_array(Pacote.u16be(1)); d.append_array(Pacote.u16be(0))
	conexao.enviar(0x15, 0x03, d)

func gacha_girar(m: int, c: int, sl: int) -> void:
	var d := Pacote.u16be(m)
	d.append_array(Pacote.u16be(0)); d.append_array(Pacote.u16be(1)); d.append_array(Pacote.u16be(0))
	d.append_array(Pacote.u32be(c)); d.append_array(Pacote.u32be(sl))
	d.append_array(PackedByteArray([0, 0, 0, 0, 0, 0]))
	d.append_array(Pacote.u16be(0x025e))
	conexao.enviar(0x15, 0x04, d)

## moedas da gacha (categoria 69 nos itens): [total, contêiner, casa da primeira pilha]
func moedas() -> Array:
	var tot := 0
	var c := -1
	var sl := -1
	for v in inventario.values():
		if v["c"] != 0 and int(Itens.info(v["item"]).get("cat", 0)) == 69:
			tot += v["qtd"]
			if c < 0:
				c = v["c"]
				sl = v["s"]
	return [tot, c, sl]

## cofre: 06/2e abre (eid, NPC, u16 0), 06/1c lista, 06/1a guardar, 06/1b tirar, 06/1d expandir;
## cofre da conta: 06/2b lista, 06/29 guardar, 06/2a tirar (mesmos formatos)
var armazem_npc := -1
var armazem_modo := 0              # 0 personagem (06/1x), 1 conta (06/29..2b), 2 guilda (0c/0c..0f)
var armazem_tipos := {}              # 06/2e: tipo (1 personagem, 2 guilda) -> nivel (paginas extras abertas)
func armazem_expandir() -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(armazem_npc))
	d.append_array(Pacote.u16be(0))
	conexao.enviar(0x0c if armazem_modo == 2 else 0x06, 0x0f if armazem_modo == 2 else 0x1d, d)

## atalhos: 06/0b poe (eid, casa BE32, [id, sacola, casa] LE), 06/0c tira (eid, casa BE32)
func atalho_por(k: int, id: int, sacola: int, casa: int) -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(k))
	var le := PackedByteArray()
	le.resize(12)
	le.encode_u32(0, id); le.encode_u32(4, sacola); le.encode_u32(8, casa)
	d.append_array(le)
	conexao.enviar(0x06, 0x0b, d)
	while atalhos.size() <= k:
		atalhos.append([0, -1, -1])
	atalhos[k] = [id, sacola, casa]
	atalhos_mudaram.emit()

func atalho_tirar(k: int) -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(k))
	conexao.enviar(0x06, 0x0c, d)
	if k < atalhos.size():
		atalhos[k] = [0, -1, -1]
	atalhos_mudaram.emit()

## 06/51 organizar a sacola (o servidor arruma): eid, u32 n 0, u16 0x022a
func organizar() -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(0))
	d.append_array(Pacote.u16be(0x022a))
	conexao.enviar(0x06, 0x51, d)
func armazem_abrir(npc: int) -> void:
	armazem_npc = npc
	armazem = {}
	var d := _eid()
	d.append_array(Pacote.u32be(npc))
	d.append_array(Pacote.u16be(0))
	conexao.enviar(0x06, 0x2e, d)
	armazem_lista(npc)

## 06/16 artesanato no NPC: eid, eid do NPC, receita BE32, u16 0x6f
func artesanato(npc: int, receita: int) -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(npc))
	d.append_array(Pacote.u32be(receita))
	d.append_array(Pacote.u16be(0x6f))
	conexao.enviar(0x06, 0x16, d)

## ---------------------------------------------------------------- comunidade
func _codigo(a: int, b: int, cod: int, n1: String, n2: String) -> PackedByteArray:
	var d := Pacote.u32be(a)
	d.append_array(Pacote.u32be(b))
	d.append_array(Pacote.u16be(cod))
	d.append_array(n1.to_utf8_buffer())
	d.append(0)
	d.append_array(n2.to_utf8_buffer())
	d.append(0)
	return d

## 03/03 convidar para o esquadrao pelo nome (eid 0 = o servidor procura pelo nome)
func grupo_convidar(alvo: String, alvo_eid := 0) -> void:
	conexao.enviar(0x03, 0x03, _codigo(eid, alvo_eid, 0x31, nome, alvo))

func grupo_responder(dd: Dictionary, sim: bool) -> void:
	conexao.enviar(0x03, 0x03, _codigo(int(dd["a"]), eid, 0x32 if sim else 0x33, String(dd["n1"]), nome))

## 03/05 sair do esquadrao
func grupo_sair() -> void:
	var d := Pacote.u32be(eid)
	d.append_array(Pacote.u16be(0))
	conexao.enviar(0x03, 0x05, d)

## 03/0c pedido de amizade (codigo 0x170)
func amigo_pedir(alvo: String) -> void:
	conexao.enviar(0x03, 0x0c, _codigo(eid, 0, 0x170, nome, alvo))

func amigo_responder(dd: Dictionary, sim: bool) -> void:
	conexao.enviar(0x03, 0x0c, _codigo(int(dd["a"]), eid, 0x171 if sim else 0x172, String(dd["n1"]), nome))

## 03/0d remover amigo: eu, ele, 0x175
func amigo_remover(outro: int) -> void:
	var d := Pacote.u32be(eid)
	d.append_array(Pacote.u32be(outro))
	d.append_array(Pacote.u16be(0x175))
	conexao.enviar(0x03, 0x0d, d)

func _guilda_cab(cod: int) -> PackedByteArray:
	var d := Pacote.u32be(eid)
	d.append_array(Pacote.u32be(int(guilda.get("id", 0))))
	d.append_array(Pacote.u16be(cod))
	return d

## 0c/04 convite: eu, guilda, 0xdb, extra 0, alvo\0, \0, \0
func guilda_convidar(alvo: String) -> void:
	var d := _guilda_cab(0xdb)
	d.append_array(Pacote.u32be(0))
	d.append_array(alvo.to_utf8_buffer())
	d.append_array(PackedByteArray([0, 0, 0]))
	conexao.enviar(0x0c, 0x04, d)

func guilda_responder(sim: bool) -> void:
	var d := Pacote.u32be(eid)
	d.append_array(Pacote.u32be(0))
	d.append_array(Pacote.u16be(0xdd if sim else 0xdc))
	d.append_array(Pacote.u32be(0))
	d.append_array(PackedByteArray([0, 0, 0]))
	conexao.enviar(0x0c, 0x04, d)

## 0c/05 sair (alvo = eu) ou expulsar (alvo = membro): eu, alvo, 0xe7
func guilda_sair(alvo := 0) -> void:
	var d := Pacote.u32be(eid)
	d.append_array(Pacote.u32be(alvo if alvo else eid))
	d.append_array(Pacote.u16be(0xe7))
	conexao.enviar(0x0c, 0x05, d)

## 0c/07 dissolver (o servidor pergunta de novo com 0xe8; mandar de novo confirma)
func guilda_dissolver() -> void:
	conexao.enviar(0x0c, 0x07, _guilda_cab(0xe8))

## 0c/11 cargo de um membro: eu, guilda, 0xee, alvo, cargo (1..5)
func guilda_cargo(alvo: int, cargo: int) -> void:
	var d := _guilda_cab(0xee)
	d.append_array(Pacote.u32be(alvo))
	d.append_array(Pacote.u32be(cargo))
	conexao.enviar(0x0c, 0x11, d)

## 0c/10 aviso e nomes dos cargos: eu, guilda, codigo, 12 u32, aviso\0, 6 cargos\0
func guilda_aviso(aviso: String) -> void:
	var d := _guilda_cab(0xee)
	for i in 12:
		d.append_array(Pacote.u32be(0))
	d.append_array(aviso.to_utf8_buffer())
	d.append(0)
	for c in guilda.get("cargos", ["", "", "", "", "", ""]):
		d.append_array(String(c).to_utf8_buffer())
		d.append(0)
	conexao.enviar(0x0c, 0x10, d)

## 0c/13 subir o nivel da guilda (so o mestre)
func guilda_subir() -> void:
	var d := Pacote.u32be(eid)
	d.append_array(Pacote.u32be(0))
	d.append_array(Pacote.u16be(0xee))
	conexao.enviar(0x0c, 0x13, d)

## 0c/14 doar concentrado de fletta (item 90011): eu, guilda, u64 quantos, 0xee
func guilda_doar(n: int) -> void:
	var d := Pacote.u32be(eid)
	d.append_array(Pacote.u32be(int(guilda.get("id", 0))))
	d.append_array(Pacote.u32be(0))
	d.append_array(Pacote.u32be(n))
	d.append_array(Pacote.u16be(0xee))
	conexao.enviar(0x0c, 0x14, d)

## 0c/03 criar guilda no NPC: eu, u16 letras, u16 0xe2, cada letra em u32 LE, 0 no fim
func guilda_criar(nm: String) -> void:
	var d := Pacote.u32be(eid)
	d.append_array(Pacote.u16be(nm.length()))
	d.append_array(Pacote.u16be(0xe2))
	for i in nm.length():
		var b := PackedByteArray([0, 0, 0, 0])
		b.encode_u32(0, nm.unicode_at(i))
		d.append_array(b)
	d.append_array(PackedByteArray([0, 0, 0, 0]))
	conexao.enviar(0x0c, 0x03, d)

## ---------------------------------------------------------------- funcoes dos NPCs
## correio (na Caixa de correio): 10/02 lista, 10/01 ler, 10/05 pegar os anexos
func correio_lista() -> void:
	conexao.enviar(0x10, 0x02, PackedByteArray([0, 0, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0]))

func correio_ler(c: Dictionary) -> void:
	var d := Pacote.u32be(int(c["id"]))
	d.append_array(Pacote.u16be(1))
	d.append_array(Pacote.u16be(1001))
	d.append_array(Pacote.u16be(int(c.get("tipo", 6))))
	conexao.enviar(0x10, 0x01, d)

func correio_pegar(c: Dictionary) -> void:
	var d := Pacote.u32be(int(c["id"]))
	d.append_array(Pacote.u16be(1))
	d.append_array(Pacote.u16be(1001))
	d.append_array(PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0]))
	d.append_array(Pacote.u16be(int(c.get("tipo", 6))))
	conexao.enviar(0x10, 0x05, d)

## 04/07 teleporte do NPC: u32 1, destino, eid do NPC, u16 0x123
func teleporte(npc_eid: int, destino: int) -> void:
	var d := Pacote.u32be(1)
	d.append_array(Pacote.u32be(destino))
	d.append_array(Pacote.u32be(npc_eid))
	d.append_array(Pacote.u16be(0x123))
	conexao.enviar(0x04, 0x07, d)

## C 04/06 entrou num portal (como o PC ao entrar no retangulo de mapWarpGate): +0 id do portal BE32, +4 u16 0x123.
## O servidor devolve o eco e depois 04/04 (troca de mapa) + 04/02 (posicao nova)
func portal(gid: int) -> void:
	var d := Pacote.u32be(gid)
	d.append_array(Pacote.u16be(0x123))
	conexao.enviar(0x04, 0x06, d)

## portais do mapa (dados/portais.json): [[id, x1, y1, x2, y2, nome, mapa destino], ...] em unidades do jogo
var _portais := {}
func portais(m: int) -> Array:
	if _portais.is_empty() and FileAccess.file_exists("res://dados/portais.json"):
		var j = JSON.parse_string(FileAccess.get_file_as_string("res://dados/portais.json"))
		if j is Dictionary:
			_portais = j
	return _portais.get(str(m), [])

## 06/14 troca aleatoria (tipo 9) / fragmentos de flor (tipo 10, variante): eid, NPC, u8 tipo, u32 variante, u16
func trocar(npc_eid: int, tipo: int, variante := 0) -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(npc_eid))
	d.append(tipo)
	d.append_array(Pacote.u32be(variante))
	d.append_array(Pacote.u16be(0))
	conexao.enviar(0x06, 0x14, d)

## 06/18 O encanto das flores: eid, grau, tipo
func flores(grau: int, tipo: int) -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(grau))
	d.append_array(Pacote.u32be(tipo))
	d.append_array(Pacote.u16be(0))
	conexao.enviar(0x06, 0x18, d)

## 08/03 desenvolver classe: eid, classe pedida, ranque pedido, u16 0x11a
func mudar_classe(nova: int, rq: int) -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(nova))
	d.append_array(Pacote.u32be(rq))
	d.append_array(Pacote.u16be(0x11a))
	conexao.enviar(0x08, 0x03, d)

## 05/06 aprender habilidade: eid, id, u16 0; 05/07 subir: eid, id, nivel atual, u16 0
func habilidade_aprender(sid: int) -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(sid))
	if habilidades.has(sid):
		d.append_array(Pacote.u32be(int(habilidades[sid])))
		d.append_array(Pacote.u16be(0))
		conexao.enviar(0x05, 0x07, d)
	else:
		d.append_array(Pacote.u16be(0))
		conexao.enviar(0x05, 0x06, d)

## janelas de equipamento: v = registros do inventario escolhidos ({c, s, item})
func _cci(v: Dictionary) -> PackedByteArray:
	var d := Pacote.u32be(int(v["c"]))
	d.append_array(Pacote.u32be(int(v["s"])))
	d.append_array(Pacote.u32be(int(v["item"])))
	return d

## 06/4f equipamento composto: eid, (sacola, casa, item) x 2, u16 0x1fd
func composto(a: Dictionary, b: Dictionary) -> void:
	var d := _eid()
	d.append_array(_cci(a))
	d.append_array(_cci(b))
	d.append_array(Pacote.u16be(0x1fd))
	conexao.enviar(0x06, 0x4f, d)

## 06/5e desmontar: eid, sacola, casa, item, u16 (o servidor procura o item que tem a peca PK dentro)
func desmontar(a: Dictionary) -> void:
	var d := _eid()
	d.append_array(_cci(a))
	d.append_array(Pacote.u16be(0))
	conexao.enviar(0x06, 0x5e, d)

## 06/4d pedra da alma na peca de roupa: eid, pedra (sacola, casa, item), roupa (sacola, casa, item), 0, u16 0x1e5
func pedra_alma(pedra: Dictionary, roupa: Dictionary) -> void:
	var d := _eid()
	d.append_array(_cci(pedra))
	d.append_array(_cci(roupa))
	d.append_array(Pacote.u32be(0))
	d.append_array(Pacote.u16be(0x1e5))
	conexao.enviar(0x06, 0x4d, d)

## 06/59 transferencia de caracteristicas (sem eid): origem sacola/casa, destino sacola/casa, n materiais, 0x175, materiais LE
func transferir(orig: Dictionary, dest: Dictionary, mats: Array) -> void:
	var d := Pacote.u32be(int(orig["c"]))
	d.append_array(Pacote.u32be(int(orig["s"])))
	d.append_array(Pacote.u32be(int(dest["c"])))
	d.append_array(Pacote.u32be(int(dest["s"])))
	d.append_array(Pacote.u32be(mats.size()))
	d.append_array(Pacote.u16be(0x175))
	for m in mats:
		var b := PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
		b.encode_u32(0, int(m["c"]))
		b.encode_u32(4, int(m["s"]))
		d.append_array(b)
	conexao.enviar(0x06, 0x59, d)

## 06/55 caracteristicas do encanto: material (sacola, casa), alvo (sacola, casa), u16 0x175
func caracteristicas(mat: Dictionary, alvo: Dictionary) -> void:
	var d := Pacote.u32be(int(mat["c"]))
	d.append_array(Pacote.u32be(int(mat["s"])))
	d.append_array(Pacote.u32be(int(alvo["c"])))
	d.append_array(Pacote.u32be(int(alvo["s"])))
	d.append_array(Pacote.u16be(0x175))
	conexao.enviar(0x06, 0x55, d)

## itens do inventario com este numero e reforco (grau) >= g (0 = qualquer)
func contar_grau(item: int, g: int) -> int:
	var n := 0
	for v in inventario.values():
		if int(v["item"]) == item and (g == 0 or Itens.reforco(v.get("rec", PackedByteArray())) == g):
			n += maxi(1, int(v["qtd"])) if g == 0 else 1
	return n

## 08/09 Assistente Karos liga/desliga (CCharInfoHelpHuntSetting: eid, flags; +4 = 1 ligado). O PC faz a caca no
## proprio cliente; o servidor so conta a barra (08/0a) e responde com o eco.
func bot_ligar(on: bool) -> void:
	var d := _eid()
	for i in 8:
		d.append(1 if on else 0)
	conexao.enviar(0x08, 0x09, d)

const BOT_PADRAO := {"hp_on": true, "hp_pct": 50, "hp_item": 0, "mp_on": true, "mp_pct": 30, "mp_item": 0,
	"todos": true, "nomes": [], "raio": 800, "pegar_ouro": true, "pegar_equip": true, "pegar_mat": true, "pegar_outros": true, "ataque_on": true, "ataque": [0, 0, 0, 0, 0, 0],
	"buff_on": false, "buff": [0, 0, 0], "buff_seg": 60, "cura_on": false, "cura": 0, "cura_pct": 60,
	"parar_morte": true, "grupo_seguir": false, "nao_roubar": true}

func bot_config() -> Dictionary:
	if bot.is_empty():
		bot = BOT_PADRAO.duplicate(true)
		var salvo = _cfg.get_value("bot", nome, {})
		if salvo is Dictionary:
			for k in salvo:
				bot[k] = salvo[k]
	return bot

func bot_salvar() -> void:
	_cfg.set_value("bot", nome if nome != "" else "_", bot)
	_cfg.save(ARQ)

## lista local de bloqueados (como no PC, no maximo 30)
func bloquear(nm: String) -> String:
	nm = nm.strip_edges()
	if nm == "" or bloqueados.has(nm):
		return ""
	if bloqueados.size() >= 30:
		return "Você não pode bloquear mais de 30 contas."
	bloqueados.append(nm)
	_salvar_bloqueados()
	return "Bloqueio completo."

func desbloquear(nm: String) -> void:
	bloqueados.erase(nm)
	_salvar_bloqueados()

func _salvar_bloqueados() -> void:
	_cfg.set_value("bloqueados", nome if nome != "" else "_", bloqueados)
	_cfg.save(ARQ)

func carregar_bloqueados() -> void:
	bloqueados = Array(_cfg.get_value("bloqueados", nome, []))

## so os niveis (06/2e): quantas paginas o cofre do personagem ja tem e se ha cofre da guilda
func armazem_niveis(npc: int) -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(npc))
	d.append_array(Pacote.u16be(0))
	conexao.enviar(0x06, 0x2e, d)

func armazem_lista(npc: int) -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(npc))
	for i in 3:
		d.append_array(Pacote.u32be(0))
	d.append_array(Pacote.u16be(0xc6))
	if armazem_modo == 2:
		conexao.enviar(0x0c, 0x0e, d)
	else:
		conexao.enviar(0x06, 0x2b if armazem_modo == 1 else 0x1c, d)

func armazem_guardar(c: int, sl: int, item: int, qtd: int, casa: int) -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(armazem_npc))
	d.append_array(Pacote.u32be(c)); d.append_array(Pacote.u32be(sl)); d.append_array(Pacote.u32be(item))
	d.append_array(Pacote.u32be(0)); d.append_array(Pacote.u32be(qtd))
	d.append_array(Pacote.u32be(casa))
	d.append_array(Pacote.u16be(0))
	if armazem_modo == 2:
		conexao.enviar(0x0c, 0x0c, d)
	else:
		conexao.enviar(0x06, 0x29 if armazem_modo == 1 else 0x1a, d)

func armazem_tirar(casa: int) -> void:
	var d := _eid()
	d.append_array(Pacote.u32be(armazem_npc))
	d.append_array(Pacote.u32be(casa))
	d.append_array(PackedByteArray([0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff, 0xff]))
	d.append_array(Pacote.u16be(0))
	if armazem_modo == 2:
		conexao.enviar(0x0c, 0x0d, d)
	else:
		conexao.enviar(0x06, 0x2a if armazem_modo == 1 else 0x1b, d)

## tira todas as ligacoes de sinais de uma tela que esta saindo
func desligar(obj: Object) -> void:
	for sg in get_signal_list():
		for c in get_signal_connection_list(sg["name"]):
			var cb: Callable = c["callable"]
			if cb.get_object() == obj:
				disconnect(sg["name"], cb)

func sair() -> void:
	conexao.fechar()
	token = ""
	personagens.clear()
