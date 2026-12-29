extends Node
## Uma conexao TCP com o servidor do jogo. Separa os quadros que chegam e avisa pelo sinal "pacote".
signal conectado
signal pacote(cat: int, sub: int, dados: PackedByteArray)
signal caiu(motivo: String)

var tcp := StreamPeerTCP.new()
var _buf := PackedByteArray()
var _seq := 1
var _estado := StreamPeerTCP.STATUS_NONE
var _batida := 0.0
var _espera := 0.0
const LIMITE_CONEXAO := 10.0      # segundos para conseguir conectar
const BATIDA := 30.0              # o servidor derruba em 120 s sem nada; o PC manda 0b/00 de tempos em tempos

func conectar(host: String, porta: int) -> void:
	fechar()
	_buf.clear()
	_seq = 1
	_espera = 0.0
	var e := tcp.connect_to_host(host, porta)
	if e != OK:
		caiu.emit("Nao foi possivel conectar (%d)" % e)
		return
	tcp.set_no_delay(true)
	set_process(true)

func enviar(cat: int, sub: int, dados := PackedByteArray()) -> void:
	if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		return
	tcp.put_data(Pacote.quadro(cat, sub, dados, _seq))
	_seq = (_seq + 1) & 0xffff

func fechar() -> void:
	if tcp.get_status() != StreamPeerTCP.STATUS_NONE:
		tcp.disconnect_from_host()
	_estado = StreamPeerTCP.STATUS_NONE
	set_process(false)

func _ready():
	set_process(false)

func _process(d: float) -> void:
	tcp.poll()
	var st := tcp.get_status()
	if st != _estado:
		_estado = st
		if st == StreamPeerTCP.STATUS_CONNECTED:
			_batida = 0.0
			conectado.emit()
		elif st == StreamPeerTCP.STATUS_ERROR:
			set_process(false)
			caiu.emit("Sem resposta do servidor")
			return
		elif st == StreamPeerTCP.STATUS_NONE:
			set_process(false)
			caiu.emit("Conexao encerrada pelo servidor")
			return
	if st == StreamPeerTCP.STATUS_CONNECTING:
		_espera += d
		if _espera > LIMITE_CONEXAO:
			fechar()
			caiu.emit("Servidor nao respondeu")
		return
	if st != StreamPeerTCP.STATUS_CONNECTED:
		return
	_batida += d
	if _batida > BATIDA:
		_batida = 0.0
		enviar(0x0b, 0x00, PackedByteArray([0x00, 0x3d, 0x44, 0xff, 0x9b, 0x75, 0xfe, 0x5f, 0x00]))   # igual ao PC
	var n := tcp.get_available_bytes()
	if n > 0:
		var r := tcp.get_data(n)
		if r[0] == OK:
			_buf.append_array(r[1])
	_separar()

func _separar() -> void:
	while _buf.size() >= 4:
		var n := Pacote.ler_u32be(_buf, 0)
		if n < 2 or n > 0x100000:
			fechar()
			caiu.emit("Pacote invalido do servidor")
			return
		if _buf.size() < 4 + n:
			return
		var q := _buf.slice(4, 4 + n)
		_buf = _buf.slice(4 + n)
		pacote.emit(q[0], q[1], q.slice(6) if q.size() > 6 else PackedByteArray())
