extends Control
## Lancador do app (a UNICA tela que mora no APK; o resto do jogo, inclusive o codigo, vem nos pacotes .pck).
## 1) Baixa manifest.json + manifest.sig das fontes (VPS porta 10202, pasta update/mobile; e a release do GitHub)
##    e so aceita manifesto com assinatura valida (chave publica abaixo; a privada fica nos Secrets do GitHub),
##    para ninguem conseguir trocar o codigo do jogo no caminho (o VPS e HTTP).
## 2) Se o manifesto pede um APK mais novo (apk_minimo > VERSAO_APK): baixa o APK e abre o instalador do Android.
## 3) Senao baixa os pacotes que mudaram (confere SHA-256), carrega todos, cria o "Jogo" e vai para o login.
## Sem internet, entra com o que ja esta no celular.
## IMPORTANTE: este arquivo nao pode usar nada que esteja nos pacotes (Visual, Jogo...) - ele roda antes deles.
const FONTES := [
	"http://79.182.27.45:10202/mobile/",
	"https://github.com/Alfreedob/KarosLatinoAndroid/releases/download/mobile-pacotes/",
]
const APK_NAVEGADOR := "https://github.com/Alfreedob/KarosLatinoAndroid/releases/download/mobile-pacotes/KarosMobile.apk"
const PASTA := "user://pacotes/"
const VERSAO_APK := 14      # igual ao version/code do export_presets.cfg (pacotes.py reescreve)
const CHAVE_PUBLICA := """-----BEGIN PUBLIC KEY-----
MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAs4rQTlOzgkWrnaSep1EM
4qZrCw+Km9juu8OwF43QSimGcKp9qxSy99oep9l07fHNjcoqKYYBFos3Bv6mjhor
6R1mdhZ/DGDF60gEsEirqXe2u9Z1j6EZEg7B9tdr30rAPTjtRpddTf2n+rKUEVy2
WXPf9s0ysJOI8VnI3JBRqq77hQOmxlLPztEFkuf3/nCcfZalWrJ2jyWmtzrDEjG7
HXi/kYfmPAh05sMOypMch97T0YKxemGv2kvYziAmjo/Rtwq2CYch6PxnXhajiGnZ
/vo1JkE0RfPfqxifKIkXldXngHAKBQCRYUrWeEN64g+gJbjq3H/Tu0HL3t/6xNjM
dQIDAQAB
-----END PUBLIC KEY-----"""
const DOURADO := Color(0.78, 0.56, 0.25)
const LARANJA := Color(0.77, 0.49, 0.13)

var titulo: Label
var texto: Label
var barra: ProgressBar
var botao: Button
var botao2: Button
var http: HTTPRequest
var _fila := []
var _escolhido := {}
var _fonte := ""
var _atual := {}
var _local := {}
var _acao := ""           # o que o botao faz: "tentar" ou "apk"

func _ready():
	var w := get_window()
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	w.content_scale_size = Vector2i(1280, 720)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_fundo()
	var v := _painel(560.0)
	titulo = _rotulo(v, "Atualizando o jogo", 30)
	titulo.add_theme_color_override("font_color", DOURADO.lightened(0.2))
	texto = _rotulo(v, "Verificando atualizacoes...", 26)
	barra = ProgressBar.new()
	barra.custom_minimum_size = Vector2(0, 34)
	barra.max_value = 1.0
	barra.show_percentage = false
	var sb := StyleBoxFlat.new(); sb.bg_color = Color(1, 1, 1, 0.12); sb.set_corner_radius_all(8)
	var sf := StyleBoxFlat.new(); sf.bg_color = LARANJA; sf.set_corner_radius_all(8)
	barra.add_theme_stylebox_override("background", sb)
	barra.add_theme_stylebox_override("fill", sf)
	v.add_child(barra)
	botao = _botao(v, "Tentar de novo", LARANJA)
	botao.pressed.connect(_apertou)
	botao2 = _botao(v, "Baixar pelo navegador", Color(0.25, 0.25, 0.28))
	botao2.pressed.connect(func(): OS.shell_open(APK_NAVEGADOR))
	http = HTTPRequest.new()
	http.timeout = 30.0
	http.max_redirects = 10
	http.use_threads = true
	add_child(http)
	http.request_completed.connect(_baixou)
	DirAccess.make_dir_recursive_absolute(PASTA)
	_local = _ler_json(PASTA + "instalados.json")
	_comecar()
	if "--foto-lancador" in OS.get_cmdline_user_args():     # teste: foto da tela depois de 5 s
		await get_tree().create_timer(5.0).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/lancador.png")
		get_tree().quit()

# ---------- visual proprio (nao pode usar o Visual, que vem num pacote) ----------
func _fundo():
	var t := TextureRect.new()
	t.texture = load("res://telas/arte/fundo_login.jpg")
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(t)

func _painel(largura: float) -> VBoxContainer:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(c)
	var pn := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.04, 0.04, 0.05, 0.86)
	st.border_color = DOURADO
	st.set_border_width_all(3)
	st.set_corner_radius_all(18)
	st.set_content_margin_all(28)
	pn.add_theme_stylebox_override("panel", st)
	c.add_child(pn)
	var v := VBoxContainer.new()
	v.custom_minimum_size = Vector2(largura, 0)
	v.add_theme_constant_override("separation", 16)
	pn.add_child(v)
	return v

func _rotulo(pai: Control, t: String, tam: int) -> Label:
	var l := Label.new()
	l.text = t
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", tam)
	pai.add_child(l)
	return l

func _botao(pai: Control, t: String, cor: Color) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 76)
	b.add_theme_font_size_override("font_size", 30)
	for nome in ["normal", "hover", "pressed", "focus"]:
		var st := StyleBoxFlat.new()
		st.bg_color = cor.lightened(0.1) if nome == "hover" else (cor.darkened(0.2) if nome == "pressed" else cor)
		st.set_corner_radius_all(12)
		if nome == "focus":
			st.draw_center = false
		b.add_theme_stylebox_override(nome, st)
	b.visible = false
	pai.add_child(b)
	return b

func _ler_json(p: String) -> Dictionary:
	if not FileAccess.file_exists(p):
		return {}
	var j = JSON.parse_string(FileAccess.get_file_as_string(p))
	return j if j is Dictionary else {}

func _salvar_local():
	var f := FileAccess.open(PASTA + "instalados.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(_local))
	f.close()

# ---------- assinatura do manifesto (RSA 2048 + SHA-256, feita no GitHub Actions) ----------
func _assinatura_ok(dados: PackedByteArray, sig: PackedByteArray) -> bool:
	if dados.is_empty() or sig.size() != 256:
		return false
	var chave := CryptoKey.new()
	if chave.load_from_string(CHAVE_PUBLICA, true) != OK:
		return false
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(dados)
	return Crypto.new().verify(HashingContext.HASH_SHA256, h.finish(), sig, chave)

# ---------- 1) manifestos de todas as fontes ----------
func _comecar():
	botao.visible = false
	botao2.visible = false
	texto.text = "Verificando atualizacoes..."
	barra.value = 0
	var fontes := FONTES
	var a := OS.get_cmdline_user_args()
	if a.find("--fonte") >= 0 and a.size() > a.find("--fonte") + 1:
		fontes = [a[a.find("--fonte") + 1]]          # teste: outra fonte
	var bons := []
	var sem_assinatura := false
	var minha := int(_local.get("_versao", 0))
	for f in fontes:
		var raw := await _baixar(f + "manifest.json")
		if raw.is_empty():
			continue
		if not _assinatura_ok(raw, await _baixar(f + "manifest.sig")):
			sem_assinatura = true
			continue
		var j = JSON.parse_string(raw.get_string_from_utf8())
		if j is Dictionary and j.has("pacotes") and int(j.get("versao", 0)) >= minha:   # nunca volta versao
			bons.append([f, j])
	if bons.is_empty():
		if _tem_tudo_local():
			texto.text = "Sem conexao com o servidor de atualizacao.\nEntrando com os arquivos deste celular."
			await get_tree().create_timer(1.5).timeout
			_entrar()
		elif sem_assinatura:
			_parar("A atualizacao recebida nao tem a assinatura do Karos Latino e foi recusada.\nTente de novo mais tarde.")
		else:
			_parar("Nao foi possivel baixar os arquivos do jogo.\nConfira a internet e tente de novo.")
		return
	bons.sort_custom(func(x, y): return int(x[1]["versao"]) > int(y[1]["versao"]))
	_fonte = bons[0][0]
	_escolhido = bons[0][1]
	if int(_escolhido.get("apk_minimo", 0)) > VERSAO_APK:
		_pedir_apk()
		return
	_fila = []
	for p in _escolhido["pacotes"]:
		var ja = _local.get(p["nome"], {})
		if ja.get("sha256", "") != p["sha256"] or not FileAccess.file_exists(PASTA + p["arquivo"]):
			_fila.append(p)
	if _fila.is_empty():
		_concluir()
		return
	var total := 0
	for p in _fila:
		total += int(p["tamanho"])
	texto.text = "Baixando %d arquivo(s) do jogo (%.0f MB)..." % [_fila.size(), total / 1048576.0]
	_proximo()

func _baixar(url: String) -> PackedByteArray:
	var h := HTTPRequest.new()
	h.timeout = 8.0
	h.max_redirects = 10
	add_child(h)
	if h.request(url) != OK:
		h.queue_free()
		return PackedByteArray()
	var r = await h.request_completed
	h.queue_free()
	if r[0] != HTTPRequest.RESULT_SUCCESS or r[1] != 200:
		return PackedByteArray()
	return r[3]

# ---------- 2) APK novo: baixa e abre o instalador do Android ----------
func _pedir_apk():
	var info: Dictionary = _escolhido.get("apk", {})
	titulo.text = "Versao nova do aplicativo"
	if info.is_empty():
		_parar("Existe uma versao nova do aplicativo.\nBaixe e instale o APK novo para continuar.")
		botao.visible = false
		botao2.visible = true
		return
	texto.text = "Saiu a versao %s do Karos Latino.\nToque em Atualizar: o app baixa (%.0f MB) e abre a instalacao.\nDepois e so tocar em Instalar." % [info.get("nome", "nova"), int(info["tamanho"]) / 1048576.0]
	_acao = "apk"
	botao.text = "Atualizar"
	botao.visible = true
	botao2.visible = true

func _apertou():
	botao.visible = false
	if _acao == "apk":
		var info: Dictionary = _escolhido["apk"]
		var destino := PASTA + "KarosMobile.apk"
		if FileAccess.file_exists(destino) and FileAccess.get_sha256(destino) == info["sha256"]:
			_instalar(destino)
			return
		_atual = {"arquivo": "KarosMobile.apk", "tamanho": info["tamanho"], "sha256": info["sha256"],
			"titulo": "Aplicativo", "apk": true, "url": info.get("arquivo", "KarosMobile.apk")}
		_baixar_atual()
	else:
		_comecar()

func _instalar(arq: String):
	texto.text = "Abrindo a instalacao...\nSe o Android perguntar, permita instalar apps desta fonte e toque em Instalar."
	botao.text = "Abrir instalacao de novo"
	botao.visible = true
	botao2.visible = true
	OS.shell_open(ProjectSettings.globalize_path(arq))

# ---------- 3) um pacote por vez ----------
func _proximo():
	if _fila.is_empty():
		_concluir()
		return
	_atual = _fila.pop_front()
	_baixar_atual()

func _baixar_atual():
	http.download_file = PASTA + _atual["arquivo"] + ".baixando"
	texto.text = "Baixando: %s (%.1f MB)" % [_atual["titulo"], int(_atual["tamanho"]) / 1048576.0]
	barra.value = 0
	if http.request(_fonte + _atual.get("url", _atual["arquivo"])) != OK:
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
	barra.value = 1.0
	if _atual.get("apk", false):
		_atual = {}
		_instalar(PASTA + "KarosMobile.apk")
		return
	_local[_atual["nome"]] = {"sha256": _atual["sha256"], "arquivo": _atual["arquivo"]}
	_atual = {}
	_proximo()

func _concluir():
	# so os pacotes do manifesto valem (um pacote que saiu da lista nao e mais carregado)
	var novo := {"_versao": _escolhido["versao"]}
	for p in _escolhido["pacotes"]:
		novo[p["nome"]] = _local.get(p["nome"], {"sha256": p["sha256"], "arquivo": p["arquivo"]})
	_local = novo
	_salvar_local()
	_entrar()

func _tem_tudo_local() -> bool:
	for k in _local:
		if k != "_versao" and not FileAccess.file_exists(PASTA + _local[k]["arquivo"]):
			return false
	return _local.has("codigo")

func _parar(t: String):
	texto.text = t
	_acao = "tentar"
	botao.text = "Tentar de novo"
	botao.visible = true
	_atual = {}

# ---------- 4) carrega os pacotes, cria o Jogo e vai para o login ----------
func _entrar():
	for k in _local:
		if k == "_versao":
			continue
		if not ProjectSettings.load_resource_pack(PASTA + _local[k]["arquivo"]):
			_local.erase(k)
			_salvar_local()
			_parar("Arquivo do jogo com problema (%s). Tente de novo." % k)
			return
	if not ResourceLoader.exists("res://rede/jogo.gd") or not ResourceLoader.exists("res://telas/inicio.tscn"):
		_local.erase("codigo")
		_salvar_local()
		_parar("O pacote do jogo esta incompleto. Tente de novo.")
		return
	if get_tree().root.get_node_or_null("Jogo") == null:
		var j: Node = load("res://rede/jogo.gd").new()
		j.name = "Jogo"
		get_tree().root.add_child(j)
	get_tree().change_scene_to_file("res://telas/inicio.tscn")
