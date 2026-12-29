extends Node
## Login na porta "health" do servidor (a mesma do launcher do PC):  AUTH2 <login> <senha>  ->  OK <papel> <token>
## A senha so vai para o servidor; nunca e gravada no celular.
signal resposta(ok: bool, texto: String, token: String)
signal resposta_cadastro(ok: bool, texto: String)

var _tcp := StreamPeerTCP.new()
var _linha := ""
var _tempo := 0.0
var _enviado := false
var _pedido := ""
var _cadastro := false

## cadastro: "REG login senha email" -> "OK" ou "NO motivo" (mesmas regras do cadastro do site)
func cadastrar(host: String, porta: int, login: String, senha: String, email: String) -> void:
	_abrir(host, porta, "REG %s %s %s\n" % [login, senha, email], true)

func entrar(host: String, porta: int, login: String, senha: String) -> void:
	_abrir(host, porta, "AUTH2 %s %s\n" % [login, senha], false)

func _abrir(host: String, porta: int, pedido: String, cad: bool) -> void:
	_cadastro = cad
	_tcp = StreamPeerTCP.new()
	_linha = ""
	_tempo = 0.0
	_enviado = false
	_pedido = pedido
	if _tcp.connect_to_host(host, porta) != OK:
		_terminar(false, "Nao foi possivel conectar")
		return
	set_process(true)

func _ready():
	set_process(false)

func _terminar(ok: bool, texto: String, token := "") -> void:
	set_process(false)
	_pedido = ""
	_tcp.disconnect_from_host()
	if _cadastro:
		resposta_cadastro.emit(ok, texto)
	else:
		resposta.emit(ok, texto, token)

func _process(d: float) -> void:
	_tempo += d
	if _tempo > 12.0:
		_terminar(false, "Servidor nao respondeu")
		return
	_tcp.poll()
	var st := _tcp.get_status()
	if st == StreamPeerTCP.STATUS_ERROR:
		_terminar(false, "Sem conexao com o servidor")
		return
	if st != StreamPeerTCP.STATUS_CONNECTED:
		return
	if not _enviado:
		_tcp.put_data(_pedido.to_utf8_buffer())
		_pedido = ""
		_enviado = true
	var n := _tcp.get_available_bytes()
	if n > 0:
		var r := _tcp.get_data(n)
		if r[0] == OK:
			_linha += (r[1] as PackedByteArray).get_string_from_utf8()
	if "\n" in _linha:
		var l := _linha.split("\n")[0].strip_edges()
		var p := l.split(" ", false)
		if _cadastro and p.size() >= 2 and p[0] == "OK" and p[1] == "REG":
			_terminar(true, "Conta criada")
		elif _cadastro and p.size() >= 1 and p[0] == "OK":
			_terminar(false, "O servidor ainda nao aceita cadastro pelo app.")
		elif p.size() >= 1 and p[0] == "OK":
			if p.size() >= 3:
				_terminar(true, p[1], p[2])
			else:
				_terminar(false, "Servidor antigo: atualize o servidor (precisa do AUTH2)")
		elif l.begins_with("NO"):
			_terminar(false, l.substr(2).strip_edges())
		else:
			_terminar(false, "Resposta inesperada do servidor")
