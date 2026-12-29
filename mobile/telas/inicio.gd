extends Control
const _JOGO := preload("res://rede/jogo.gd")
@onready var Jogo: _JOGO = get_node("/root/Jogo")   # criado pelo lancador (telas/atualizar.gd)
## Etapa 1: telas de entrada do Karos Mobile (login -> canal -> personagens), pensadas para toque.

var p_login: Control
var p_canal: Control
var p_pers: Control
var p_cad: Control
var c_login: LineEdit
var c_senha: LineEdit
var c_senha2: LineEdit
var c_email: LineEdit
var c_aviso: Label
var b_cad: Button
var e_login: LineEdit
var e_senha: LineEdit
var c_lembrar: CheckBox
var e_servidor: LineEdit
var l_aviso: Label
var b_entrar: Button
var l_canal: Label
var lista: VBoxContainer
var l_pers: Label
var b_jogar: Button
var escolhido := -1

func _ready():
	var w := get_window()
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	w.content_scale_size = Vector2i(1280, 720)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	Visual.fundo(self)
	p_login = _tela_login()
	p_canal = _tela_canal()
	p_pers = _tela_personagens()
	p_cad = _tela_cadastro()
	Jogo.cadastro_resposta.connect(_ao_cadastro)
	Jogo.login_resposta.connect(_ao_login)
	Jogo.erro.connect(_ao_erro)
	Jogo.personagens_mudaram.connect(_listar)
	Jogo.entrou_na_lista.connect(func(): l_pers.text = "Escolha o personagem")
	_mostrar(p_login)
	var a := OS.get_cmdline_user_args()
	if "--foto" in a:
		await get_tree().create_timer(1.0).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/login.png")
		_mostrar(p_pers); Jogo.personagens = [{"eid": 1, "nome": "Alfredo", "nivel": 85, "classe": 300}, {"eid": 2, "nome": "Paladina", "nivel": 40, "classe": 220}]
		l_pers.text = "Escolha o personagem"; escolhido = 0; _listar()
		await get_tree().create_timer(0.5).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/pers.png")
		get_tree().quit()
	var ic := a.find("--cadastrar")       # teste: --cadastrar <login> <senha> <email> <servidor>
	if ic >= 0 and a.size() > ic + 4:
		e_servidor.text = a[ic + 4]
		Jogo.host = a[ic + 4]
		_mostrar(p_cad)
		c_login.text = a[ic + 1]; c_senha.text = a[ic + 2]; c_senha2.text = a[ic + 2]; c_email.text = a[ic + 3]
		await get_tree().create_timer(0.5).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/cad.png")
		_cadastrar()
		await get_tree().create_timer(2.0).timeout
		print("APOS CADASTRO: ", l_aviso.text, " | ", c_aviso.text, " | personagens=", Jogo.personagens.size(), " token=", Jogo.token)
		get_tree().quit()
	var i := a.find("--entrar")          # teste automatico: --entrar <login> <senha> <servidor>
	if i >= 0 and a.size() > i + 3:
		e_login.text = a[i + 1]
		e_senha.text = a[i + 2]
		e_servidor.text = a[i + 3]
		_entrar()

func _mostrar(p: Control):
	for t in [p_login, p_canal, p_pers, p_cad]:
		t.visible = t == p

func _painel(titulo: String) -> VBoxContainer:
	var v := Visual.painel(self, 380.0)
	if titulo != "":
		var t := Label.new()
		t.text = titulo
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.add_theme_font_size_override("font_size", 30)
		t.add_theme_color_override("font_color", Visual.DOURADO.lightened(0.2))
		v.add_child(t)
	return v

func _campo(pai: Control, dica: String, segredo := false) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = dica
	e.secret = segredo
	e.custom_minimum_size = Vector2(0, 58)
	e.add_theme_font_size_override("font_size", 24)
	e.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD if segredo else LineEdit.KEYBOARD_TYPE_DEFAULT
	e.custom_minimum_size = Vector2(0, 58)
	e.add_theme_font_size_override("font_size", 24)
	Visual.campo(e)
	pai.add_child(e)
	return e

func _botao(pai: Control, texto: String, f: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.custom_minimum_size = Vector2(0, 66)
	b.add_theme_font_size_override("font_size", 28)
	b.pressed.connect(f)
	if texto in ["Voltar", "Trocar de canal"]:
		Visual.botao_secundario(b)
		b.custom_minimum_size = Vector2(0, 64)
		b.add_theme_font_size_override("font_size", 24)
	else:
		Visual.botao(b)
	pai.add_child(b)
	return b

func _rotulo(pai: Control, texto := "", tam := 24) -> Label:
	var l := Label.new()
	l.text = texto
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", tam)
	pai.add_child(l)
	return l

# ---------- tela 1: login ----------
func _tela_login() -> Control:
	var v := _painel("")
	e_login = _campo(v, "Login")
	e_login.text = Jogo.login
	e_senha = _campo(v, "Senha", true)
	e_senha.text_submitted.connect(func(_t): _entrar())
	c_lembrar = CheckBox.new()
	c_lembrar.text = "Lembrar meu login"
	c_lembrar.button_pressed = Jogo.login != ""
	c_lembrar.add_theme_font_size_override("font_size", 20)
	c_lembrar.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	v.add_child(c_lembrar)
	b_entrar = _botao(v, "JOGAR", _entrar)
	var bc := _botao(v, "Criar conta", func(): c_aviso.text = ""; _mostrar(p_cad))
	Visual.botao_secundario(bc)
	bc.custom_minimum_size = Vector2(0, 56)
	bc.add_theme_font_size_override("font_size", 22)
	l_aviso = _rotulo(v)
	l_aviso.add_theme_color_override("font_color", Color(1, 0.5, 0.45))
	var avan := HBoxContainer.new()
	var ls := Label.new()
	ls.text = "Servidor:"
	ls.add_theme_font_size_override("font_size", 20)
	avan.add_child(ls)
	e_servidor = LineEdit.new()
	e_servidor.text = Jogo.host
	e_servidor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	e_servidor.add_theme_font_size_override("font_size", 20)
	avan.add_child(e_servidor)
	v.add_child(avan)
	avan.visible = false                     # campo do servidor: escondido (5 toques na versao mostram)
	var ver := Label.new()
	ver.text = "versao %s" % ProjectSettings.get_setting("application/config/version", "")
	ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ver.add_theme_font_size_override("font_size", 16)
	ver.add_theme_color_override("font_color", Color(1, 1, 1, 0.35))
	ver.mouse_filter = Control.MOUSE_FILTER_STOP
	var toques := [0]
	ver.gui_input.connect(func(ev):
		if ev is InputEventScreenTouch and ev.pressed or ev is InputEventMouseButton and ev.pressed:
			toques[0] += 1
			if toques[0] >= 5: avan.visible = true)
	v.add_child(ver)
	return v.get_parent().get_parent()

func _entrar():
	if e_login.text.strip_edges() == "" or e_senha.text == "":
		l_aviso.text = "Digite login e senha."
		return
	if " " in e_login.text.strip_edges() or " " in e_senha.text:
		l_aviso.text = "Login e senha nao podem ter espaco."
		return
	Jogo.host = e_servidor.text.strip_edges() if e_servidor.text.strip_edges() != "" else Jogo.HOST_PADRAO
	b_entrar.disabled = true
	l_aviso.add_theme_color_override("font_color", Color(0.8, 0.85, 0.95))
	l_aviso.text = "Conectando..."
	Jogo.entrar(e_login.text, e_senha.text)

func _ao_login(ok: bool, texto: String):
	b_entrar.disabled = false
	e_senha.text = ""                       # nao guarda a senha nem na tela
	if ok:
		Jogo.salvar(c_lembrar.button_pressed)
		l_aviso.text = ""
		print("LOGIN OK papel=", texto)
		_mostrar(p_canal)
		if "--entrar" in OS.get_cmdline_user_args():
			_abrir(1)
	else:
		l_aviso.add_theme_color_override("font_color", Color(1, 0.5, 0.45))
		l_aviso.text = texto
		print("LOGIN FALHOU: ", texto)
		_auto_fim()

# ---------- cadastro (login, senha, repetir senha, e-mail) ----------
func _tela_cadastro() -> Control:
	var v := _painel("Criar conta")
	c_login = _campo(v, "Login (2 a 16 letras, numeros ou _)")
	c_senha = _campo(v, "Senha", true)
	c_senha2 = _campo(v, "Repetir senha", true)
	c_email = _campo(v, "E-mail")
	c_email.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_EMAIL_ADDRESS
	c_email.text_submitted.connect(func(_t): _cadastrar())
	b_cad = _botao(v, "CADASTRAR", _cadastrar)
	c_aviso = _rotulo(v, "", 20)
	c_aviso.add_theme_color_override("font_color", Color(1, 0.5, 0.45))
	_botao(v, "Voltar", func(): _mostrar(p_login))
	return v.get_parent().get_parent()

func _cadastrar():
	var l := c_login.text.strip_edges()
	var em := c_email.text.strip_edges()
	c_aviso.add_theme_color_override("font_color", Color(1, 0.5, 0.45))
	var re := RegEx.create_from_string("^[A-Za-z0-9_]{2,16}$")
	if re.search(l) == null:
		c_aviso.text = "Login: 2 a 16 letras, numeros ou _ (sem espaco)."
	elif c_senha.text.length() < 2 or " " in c_senha.text:
		c_aviso.text = "Senha: pelo menos 2 caracteres, sem espaco."
	elif c_senha.text != c_senha2.text:
		c_aviso.text = "As duas senhas nao sao iguais."
	elif not RegEx.create_from_string("^[^@ ]+@[^@ ]+\\.[^@ ]+$").search(em):
		c_aviso.text = "Digite um e-mail valido."
	else:
		b_cad.disabled = true
		c_aviso.add_theme_color_override("font_color", Color(0.8, 0.85, 0.95))
		c_aviso.text = "Criando a conta..."
		Jogo.cadastrar(l, c_senha.text, em)

func _ao_cadastro(ok: bool, texto: String):
	b_cad.disabled = false
	if not ok:
		c_aviso.add_theme_color_override("font_color", Color(1, 0.5, 0.45))
		c_aviso.text = texto
		return
	# conta criada: ja entra com ela
	e_login.text = c_login.text.strip_edges()
	e_senha.text = c_senha.text
	c_senha.text = ""
	c_senha2.text = ""
	_mostrar(p_login)
	l_aviso.add_theme_color_override("font_color", Color(0.6, 1.0, 0.6))
	l_aviso.text = "Conta criada! Entrando..."
	_entrar()

# ---------- tela 2: servidor e canal ----------
func _tela_canal() -> Control:
	var v := _painel("Escolha o canal")
	l_canal = _rotulo(v, "", 4)
	for ch in range(1, Jogo.CANAIS + 1):
		_botao(v, "Canal %02d" % ch, _abrir.bind(ch))
	_botao(v, "Voltar", func(): Jogo.sair(); _mostrar(p_login))
	return v.get_parent().get_parent()

func _abrir(ch: int):
	Jogo.salvar(c_lembrar.button_pressed)
	escolhido = -1
	l_pers.text = "Carregando personagens..."
	_listar()
	_mostrar(p_pers)
	Jogo.abrir_canal(ch)

# ---------- tela 3: personagens ----------
func _tela_personagens() -> Control:
	var v := _painel("Personagens")
	v.custom_minimum_size = Vector2(460, 0)
	l_pers = _rotulo(v, "", 26)
	lista = VBoxContainer.new()
	lista.add_theme_constant_override("separation", 10)
	v.add_child(lista)
	b_jogar = _botao(v, "Entrar no mundo", _jogar)
	_botao(v, "Trocar de canal", func(): Jogo.conexao.fechar(); _mostrar(p_canal))
	return v.get_parent().get_parent()

func _listar():
	for c in lista.get_children():
		c.queue_free()
	if Jogo.personagens.is_empty():
		if l_pers.text == "Escolha o personagem":
			l_pers.text = "Nenhum personagem nesta conta.\nPor enquanto, crie o personagem no PC."
	for i in Jogo.personagens.size():
		var p: Dictionary = Jogo.personagens[i]
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = i == escolhido
		b.custom_minimum_size = Vector2(0, 76)
		b.add_theme_font_size_override("font_size", 26)
		Visual.botao_secundario(b)
		b.text = "%s   -   Nv %d   -   %s" % [p["nome"], p["nivel"], Jogo.nome_classe(p["classe"])]
		b.pressed.connect(func(): escolhido = i; _listar())
		lista.add_child(b)
	b_jogar.disabled = escolhido < 0
	if not Jogo.personagens.is_empty() and "--entrar" in OS.get_cmdline_user_args() and escolhido < 0:
		escolhido = 0
		await get_tree().create_timer(0.3).timeout
		print("PERSONAGENS: ", Jogo.personagens)
		_jogar()

func _jogar():
	# 02/04: entra com o personagem escolhido (o servidor responde com 02/05, 04/02, 04/04 ...)
	var p: Dictionary = Jogo.personagens[escolhido]
	Jogo.entrar_mundo(p["eid"], p["nome"], p["nivel"], p["classe"], p.get("equip", {}))
	get_tree().change_scene_to_file("res://telas/mundo.tscn")

func _ao_erro(t: String):
	l_aviso.text = t
	if p_pers.visible:
		l_pers.text = "Erro: " + t
	print("ERRO: ", t)
	_auto_fim()

func _auto_fim():
	if "--entrar" in OS.get_cmdline_user_args():
		await get_tree().create_timer(0.5).timeout
		get_viewport().get_texture().get_image().save_png("/tmp/tela_login.png")
		get_tree().quit()

func _exit_tree():
	Jogo.desligar(self)
