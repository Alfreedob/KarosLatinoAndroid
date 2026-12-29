extends Control
## Primeira tela do app: confere os pacotes do jogo (mapas, personagens...) e baixa o que falta ou mudou.
## Fontes: o VPS (porta 10202, pasta update/mobile, publicado pelo PUBLICAR_MOBILE.bat) e a release do GitHub.
## Usa a que tiver a versao mais nova. Sem internet, entra com os pacotes que ja estao no celular.
const FONTES := [
	"http://79.182.27.45:10202/mobile/",
	"https://github.com/Alfreedob/KarosLatinoAndroid/releases/download/mobile-pacotes/",
]
const PASTA := "user://pacotes/"
var titulo: Label
var texto: Label
var barra: ProgressBar
var botao: Button
var http: HTTPRequest
var _manifestos := []        # [fonte, manifesto]
var _fila := []
var _escolhido := {}
var _fonte := ""
var _atual := {}
var _local := {}

func _ready():
	var w := get_window()
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	w.content_scale_size = Vector2i(1280, 720)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Visual.fundo(self)
	var v := Visual.painel(self, 560.0)
	titulo = _rotulo(v, "Atualizando o jogo", 30)
	titulo.add_theme_color_override("font_color", Visual.DOURADO.lightened(0.2))
	texto = _rotulo(v, "Verificando atualizacoes...", 26)
	barra = ProgressBar.new()
	barra.custom_minimum_size = Vector2(0, 34)
	barra.max_value = 1.0
	barra.show_percentage = false
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(1, 1, 1, 0.12); sb.set_corner_radius_all(8)
	var sf := StyleBoxFlat.new(); sf.bg_color = Visual.LARANJA; sf.set_corner_radius_all(8)
	barra.add_theme_stylebox_override("background", sb)
	barra.add_theme_stylebox_override("fill", sf)
	v.add_child(barra)
	botao = Button.new()
	botao.text = "Tentar de novo"
	botao.custom_minimum_size = Vector2(0, 76)
	botao.add_theme_font_size_override("font_size", 30)
	botao.visible = false
	Visual.botao(botao)
	botao.pressed.connect(func(): botao.visible = false; _comecar())
	v.add_child(botao)
	http = HTTPRequest.new()
	http.timeout = 20.0
	http.max_redirects = 10
	http.use_threads = true
	add_child(http)
	DirAccess.make_dir_recursive_absolute(PASTA)
	_local = _ler_json(PASTA + "instalados.json")
	_comecar()

func _rotulo(pai: Control, t: String, tam: int) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", tam)
	pai.add_child(l)
	return l

func _ler_json(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var j = JSON.parse_string(FileAccess.get_file_as_string(p))
	return j if j is Dictionary else {}

const VERSAO_APK := 10      # igual ao version/code do export_presets.cfg

# ---------- 1) manifestos de todas as fontes ----------
func _comecar():
	_manifestos.clear()
	texto.text = "Verificando atualizacoes..."
	barra.value = 0
	var fontes := FONTES
	var a := OS.get_cmdline_user_args()
	if a.find("--fonte") >= 0 and a.size() > a.find("--fonte") + 1:
		fontes = [a[a.find("--fonte") + 1]]          # teste: outra fonte
	for f in fontes:
		var r := await _baixar_texto(f + "manifest.json")
		if r != "":
			var j = JSON.parse_string(r)
			if j is Dictionary and j.has("pacotes"):
				_manifestos.append([f, j])
	var bons := _manifestos.filter(func(x): return int(x[1].get("apk_minimo", 0)) <= VERSAO_APK)
	if bons.is_empty():
		if not _manifestos.is_empty():
			_parar("Existe uma versao nova do aplicativo.\nBaixe e instale o APK novo para continuar.")
			return
		if _tem_tudo_local():
			texto.text = "Sem conexao com o servidor de atualizacao.\nEntrando com os arquivos deste celular."
			await get_tree().create_timer(1.5).timeout
			_entrar()
		else:
			_parar("Nao foi possivel baixar os arquivos do jogo.\nConfira a internet e tente de novo.")
		return
	bons.sort_custom(func(a, b): return int(a[1]["versao"]) > int(b[1]["versao"]))
	_fonte = bons[0][0]
	_escolhido = bons[0][1]
	_fila = []
	for p in _escolhido["pacotes"]:
		var ja = _local.get(p["nome"], {})
		if ja.get("sha256", "") != p["sha256"] or not FileAccess.file_exists(PASTA + p["arquivo"]):
			_fila.append(p)
	if _fila.is_empty():
		_entrar()
		return
	var total := 0
	for p in _fila:
		total += int(p["tamanho"])
	texto.text = "Baixando %d arquivo(s) do jogo (%.0f MB)..." % [_fila.size(), total / 1048576.0]
	_proximo()

func _baixar_texto(url: String) -> String:
	var h := HTTPRequest.new()
	h.timeout = 8.0
	h.max_redirects = 10
	add_child(h)
	if h.request(url) != OK:
		h.queue_free()
		return ""
	var r = await h.request_completed
	h.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		return ""
	return (r[3] as PackedByteArray).get_string_from_utf8()

# ---------- 2) um pacote por vez ----------
func _proximo():
	if _fila.is_empty():
		_local["_versao"] = _escolhido["versao"]
		var f := FileAccess.open(PASTA + "instalados.json", FileAccess.WRITE)
		f.store_string(JSON.stringify(_local))
		f.close()
		_entrar()
		return
	_atual = _fila.pop_front()
	http.download_file = PASTA + _atual["arquivo"] + ".baixando"
	texto.text = "Baixando: %s (%.1f MB)" % [_atual["titulo"], int(_atual["tamanho"]) / 1048576.0]
	if not http.request_completed.is_connected(_baixou):
		http.request_completed.connect(_baixou)
	if http.request(_fonte + _atual["arquivo"]) != OK:
		_parar("Falha ao iniciar o download.")

func _process(_d):
	if _atual and http.get_http_client_status() == HTTPClient.STATUS_BODY:
		barra.value = float(http.get_downloaded_bytes()) / maxf(1.0, float(_atual["tamanho"]))

func _baixou(res: int, codigo: int, _h, _b):
	var tmp: String = PASTA + _atual["arquivo"] + ".baixando"
	if res != HTTPRequest.RESULT_SUCCESS or codigo != 200:
		_parar("O download parou (%d/%d). Confira a internet e tente de novo." % [res, codigo])
		return
	if FileAccess.get_sha256(tmp) != _atual["sha256"]:
		DirAccess.remove_absolute(tmp)
		_parar("O arquivo baixado veio com erro. Tente de novo.")
		return
	DirAccess.remove_absolute(PASTA + _atual["arquivo"])
	DirAccess.rename_absolute(tmp, PASTA + _atual["arquivo"])
	_local[_atual["nome"]] = {"sha256": _atual["sha256"], "arquivo": _atual["arquivo"]}
	barra.value = 1.0
	_atual = {}
	_proximo()

func _tem_tudo_local() -> bool:
	for k in _local:
		if k != "_versao" and not FileAccess.file_exists(PASTA + _local[k]["arquivo"]):
			return false
	return _local.size() > 1

func _parar(t: String):
	texto.text = t
	botao.visible = true
	_atual = {}

# ---------- 3) carrega os pacotes e vai para o login ----------
func _entrar():
	for k in _local:
		if k == "_versao":
			continue
		if not ProjectSettings.load_resource_pack(PASTA + _local[k]["arquivo"]):
			_parar("Arquivo do jogo com problema (%s). Tente de novo." % k)
			_local.erase(k)
			return
	get_tree().change_scene_to_file("res://telas/inicio.tscn")
