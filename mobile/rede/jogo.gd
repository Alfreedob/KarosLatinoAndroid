extends Node
## Estado da sessao no celular (autoload "Jogo"): servidor, conta, canal e a conexao do jogo.
## Mesmo caminho do cliente de PC: AUTH2 na porta health -> token -> 02/00 na porta do canal.
signal personagens_mudaram
signal erro(texto: String)
signal entrou_na_lista
signal login_resposta(ok: bool, texto: String)

const HOST_PADRAO := "79.182.27.45"
const PORTA_HEALTH := 10200
const PORTA_CANAL_1 := 10101
const CANAIS := 2

var host := HOST_PADRAO
var login := ""
var papel := ""
var token := ""
var canal := 1
var personagens: Array = []          # [{eid, nome, nivel, classe, ranque}]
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
	elif cat == 0x0b and sub == 0x00:
		pass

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
		"classe": Pacote.ler_u16le(d, 9), "ranque": d[11]})
	personagens_mudaram.emit()

func sair() -> void:
	conexao.fechar()
	token = ""
	personagens.clear()
