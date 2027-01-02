extends Node3D
const _JOGO := preload("res://rede/jogo.gd")
@onready var Jogo: _JOGO = get_node("/root/Jogo")   # criado pelo lancador (telas/atualizar.gd)
## Etapa 2: o personagem no mapa de verdade. Joystick anda, arrastar na direita gira a camera.
## O movimento vai ao servidor no mesmo formato do PC (04/01): quem estiver no PC ve o personagem andando.
const ENVIO := 0.4              # a cada quanto tempo manda a posicao enquanto anda (o PC manda ~0.3-0.5 s)
const FRENTE := 200.0           # o "para onde" do 04/01 fica ~200 unidades a frente (igual ao PC)
var terreno
var eu: Node3D
var cam: Camera3D
var joy
var hud                         # telas/hud.gd (painel, mini-mapa, bate-papo, atalhos)
var aviso: Label
var yaw := 0.0
var pitch := 0.45
var dist := 9.0
var _dedo_cam := -1
var _envio := 0.0
var _andando := false
var _dir_env := Vector2.ZERO
var marcas := {}                # id -> Node3D
var _eu_equip := {}
# monstros e NPCs: dados/npcs.json (pacote "npcs") = id do NPC -> modelo, escala (npcInfo +64), nome pt/es
var _npcs := {}
const BARRA := preload("res://barra_vida.gdshader")
const SOME_CORPO := 3.0         # segundos que o corpo fica no chao depois de morrer (o servidor tira com 04/03)

# ---------- combate ----------
# tocar no monstro = alvo (anel vermelho embaixo + painel em cima); botao Atacar = vai ate ele e bate sem parar
# (05/00 inicio do golpe, 05/01 acerto ~0,45 s depois). Dano, drop e experiencia sao do servidor, igual ao PC.
var alvo := -1                  # id (marcas/entidades) do monstro mirado
var _atacando := false
var _prox_golpe := 0            # ms
var _golpe_n := 0
var _anel: MeshInstance3D
var _painel: Control
var _painel_nome: Label
var _painel_barra: ColorRect
var _btn_ataque
var _toque := {}                # dedo -> [posicao, tempo] (para saber se foi toque ou arrasto)
const INTERVALO_GOLPE := 1.15   # s entre golpes (velocidade de ataque base do servidor 0,866/s)
const ACERTO := 0.45            # s depois do inicio: manda o acerto (o PC manda no meio da animacao)
const ALCANCE_PERTO := 26.0     # unidades do jogo (2,6 m) para armas de perto
const ALCANCE_LONGE := 150.0    # arco, cajado, canhao
const PROCURA := 220.0          # Atacar sem alvo: pega o monstro vivo mais perto ate 22 m
# golpe pelo tipo da arma (dados/armas.json = itemBase [7]), igual ao PC (AMo.exe 0x1ddedf): numero da animacao AN<n>
const GOLPE_BASE := {1: 631, 2: 651, 3: 641, 5: 526, 6: 526, 9: 688, 10: 611, 11: 550, 18: 561}
const SEM_ARMA := 521
var _armas := {}
# duas poses, igual ao PC: arma guardada (parado/correr/andar normais) e modo de combate (arma na mao).
# Golpe -> entra no combate (anima de tirar a arma); 15 s sem golpe e parado -> guarda a arma (AMo.exe: tempo de
# 15,0 s no campo +0x7f4 do personagem, 0x1edebd). Poses por tipo de arma (0x1d9a85), tirar/guardar (0x1dde6c).
const COMBATE_TEMPO := 15000    # ms
# modelo de cada classe base (tabela do AMo.exe); 700 nao tem modelo no cliente
const MODELO := {100: "HAM", 200: "HKF", 300: "RWM", 400: "DDF", 500: "HHF", 600: "SMF", 800: "VGM"}
var _modelos := {}

## personagem com o modelo da classe (corpo base, ainda sem as roupas/armas equipadas) e o nome em cima
# roupas: item -> peca convertida (dados/roupas.json); sem a peca do item, usa a peca inicial da classe
var _roupas := {}
const PARTE := {1: "upbody|upper", 2: "downbody|lower", 3: "glove|hand", 4: "shoe|boot|foot"}

func _peca(m: String, slot: int, item: int) -> String:
	if _roupas.is_empty():
		var j = JSON.parse_string(FileAccess.get_file_as_string("res://dados/roupas.json"))
		_roupas = j if j is Dictionary else {"itens": {}, "convertidas": [], "inicial": {}}
	var it = _roupas["itens"].get(str(item))
	if it and it[1] in _roupas["convertidas"] and String(it[1]).begins_with(m):
		return "res://modelos/roupa/%s.glb" % it[1]
	var ini = _roupas["inicial"].get(m, {}).get(str(slot))
	return "res://modelos/roupa/%s.glb" % ini if ini else ""

## veste as pecas de roupa no esqueleto do modelo e esconde a parte do corpo que elas cobrem
func _vestir(modelo: Node3D, m: String, equip: Dictionary):
	var sk: Skeleton3D = modelo.find_child("Skeleton3D", true, false)
	if sk == null:
		return
	for mi in sk.get_children():
		if mi is MeshInstance3D and mi.has_meta("roupa"):
			mi.queue_free()
		elif mi is MeshInstance3D:
			mi.visible = true
	for slot in [1, 2, 3, 4]:
		if not equip.has(slot):
			continue
		var arq := _peca(m, slot, int(equip[slot]))
		if arq == "" or not ResourceLoader.exists(arq):
			continue
		if not _modelos.has(arq):
			_modelos[arq] = load(arq)
		var w: Node3D = _modelos[arq].instantiate()
		var rx := RegEx.create_from_string("(?i)" + PARTE[slot])
		for mi in sk.get_children():
			if mi is MeshInstance3D and not mi.has_meta("roupa") and rx.search(String(mi.name)):
				mi.visible = false
		for mi in w.find_children("*", "MeshInstance3D", true, false):
			mi.get_parent().remove_child(mi)
			mi.set_meta("roupa", true)
			sk.add_child(mi)
			mi.skeleton = NodePath("..")
		w.free()

func _personagem(cls: int, texto: String, cor: Color, equip := {}) -> Node3D:
	var m: String = MODELO.get((cls / 100) * 100, "HAM")
	if not _modelos.has(m):
		_modelos[m] = load("res://modelos/personagem/%s.glb" % m)
	var n := Node3D.new()
	var a: Node3D = _modelos[m].instantiate()
	a.scale = Vector3.ONE * 0.1
	a.name = "modelo"
	n.add_child(a)
	n.set_meta("classe_modelo", m)
	_vestir(a, m, equip)
	var ap: AnimationPlayer = a.find_child("AnimationPlayer", true, false)
	if ap:
		for an in ap.get_animation_list():
			if an in ["parado", "correr", "andar", "pronto"] or (an.begins_with("m_") and int(an.substr(2)) < 700):
				ap.get_animation(an).loop_mode = Animation.LOOP_LINEAR
		ap.play("parado")
	var l := Label3D.new()
	l.text = texto
	l.position.y = 2.3
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 48
	l.outline_size = 10
	l.pixel_size = 0.012
	l.no_depth_test = true
	l.modulate = cor
	l.name = "nome"
	n.add_child(l)
	return n

func _animar(n: Node3D, quer: String):
	var a = n.get_node_or_null("modelo")
	if a == null:
		return
	var ap: AnimationPlayer = a.find_child("AnimationPlayer", true, false)
	if ap and ap.has_animation(quer) and ap.current_animation != quer:
		ap.play(quer, 0.15)

func _ready():
	var w := get_window()
	w.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
	w.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	var nat := DisplayServer.screen_get_size() if OS.has_feature("mobile") else w.size
	w.content_scale_size = Vector2i(int(nat.x * 0.75), int(nat.y * 0.75))   # 75%: decidido no teste do Redmi
	_ceu()
	cam = Camera3D.new()
	cam.far = 1600
	add_child(cam)
	eu = _personagem(Jogo.classe, Jogo.nome, Color(0.6, 1.0, 0.6), Jogo.equip)
	_eu_equip = Jogo.equip.duplicate()
	add_child(eu)
	_interface()
	Jogo.mapa_mudou.connect(_mapa)
	Jogo.minha_posicao.connect(_posicionar)
	Jogo.entidade_apareceu.connect(_apareceu)
	Jogo.entidade_moveu.connect(func(id): pass)
	Jogo.entidade_sumiu.connect(_sumiu)
	Jogo.chao_apareceu.connect(_chao_apareceu)
	Jogo.chao_sumiu.connect(_chao_sumiu)
	Jogo.entidade_dano.connect(_levou_dano)
	Jogo.entidade_ataca.connect(_atacou)
	Jogo.entidade_hp.connect(_hp_certo)
	Jogo.golpe.connect(_numero)
	Jogo.meu_hp.connect(_meu_hp)
	Jogo.erro.connect(func(t): aviso.text = "Conexao: " + t)
	if Jogo.mapa_id:
		_mapa(Jogo.mapa_id)
	for id in Jogo.entidades:
		_apareceu(id)
	if "--entrar" in OS.get_cmdline_user_args():
		_teste()

func _teste():
	# teste automatico: anda 2 s para frente, para, tira foto e fecha
	await get_tree().create_timer(2.0).timeout
	dist = 6.0
	pitch = 0.3
	yaw = 0.6
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png("/tmp/mundo0.png")
	if "--longe" in OS.get_cmdline_user_args():
		get_tree().quit()
	Input.action_press("ui_up")
	await get_tree().create_timer(2.0).timeout
	Input.action_release("ui_up")
	await get_tree().create_timer(1.5).timeout
	print("POS FINAL ", Jogo.pos, " entidades ", Jogo.entidades.size())
	get_viewport().get_texture().get_image().save_png("/tmp/mundo.png")
	get_tree().quit()

func _ceu():
	var luz := DirectionalLight3D.new()
	luz.rotation_degrees = Vector3(-55, 35, 0)
	add_child(luz)
	var env := WorldEnvironment.new()
	_env = env
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.76, 0.9)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.7, 0.7, 0.7)
	env.environment.fog_enabled = true
	env.environment.fog_light_color = Color(0.62, 0.76, 0.9)
	env.environment.fog_density = 0.004
	add_child(env)

# neblina de cada mapa igual ao PC (Map\Environ\*.fog do .map: cor, comeco e fim; dados/ambiente.json)
var _env: WorldEnvironment
var _ambiente := {}
func _neblina(nm: String):
	if _ambiente.is_empty() and FileAccess.file_exists("res://dados/ambiente.json"):
		var a = JSON.parse_string(FileAccess.get_file_as_string("res://dados/ambiente.json"))
		if a is Dictionary:
			_ambiente = a
	var e: Environment = _env.environment
	var n = _ambiente.get(nm)
	if not (n is Dictionary):
		return
	var c := Color8(int(n.cor[0]), int(n.cor[1]), int(n.cor[2]))
	e.background_color = c
	e.fog_light_color = c
	e.fog_mode = Environment.FOG_MODE_DEPTH
	e.fog_depth_begin = float(n.inicio) * 0.1
	e.fog_depth_end = float(n.fim) * 0.1
	e.fog_depth_curve = 1.0
	e.fog_density = 1.0

func _interface():
	var tela := CanvasLayer.new()
	add_child(tela)
	joy = preload("res://telas/joystick.gd").new()
	joy.set_anchors_preset(Control.PRESET_FULL_RECT)
	tela.add_child(joy)
	aviso = Label.new()
	aviso.position = Vector2(16, 170)
	_contorno(aviso, 24)
	aviso.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	aviso.text = "Entrando no mundo..."
	tela.add_child(aviso)
	# botao de ataque (canto direito de baixo)
	_btn_ataque = preload("res://telas/botao.gd").new()
	_btn_ataque.nome = "ataque"
	_btn_ataque.texto = "Atacar"
	_btn_ataque.size = Vector2(190, 190)
	_btn_ataque.position = Vector2(-240, -250)
	_btn_ataque.apertou.connect(_apertou_ataque)
	tela.add_child(_btn_ataque)
	# painel do alvo (em cima, no meio)
	_painel = Control.new()
	_painel.position = Vector2(-210, 54)
	_painel.size = Vector2(420, 70)
	_painel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_painel.visible = false
	tela.add_child(_painel)
	var pf := ColorRect.new()
	pf.color = Color(0, 0, 0, 0.55)
	pf.size = Vector2(420, 70)
	pf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_painel.add_child(pf)
	_painel_nome = Label.new()
	_painel_nome.position = Vector2(12, 4)
	_painel_nome.size = Vector2(396, 30)
	_painel_nome.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_contorno(_painel_nome, 22)
	_painel.add_child(_painel_nome)
	var bf := ColorRect.new()
	bf.color = Color(0.12, 0.08, 0.07)
	bf.position = Vector2(12, 40)
	bf.size = Vector2(396, 20)
	bf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_painel.add_child(bf)
	_painel_barra = ColorRect.new()
	_painel_barra.color = Color(0.86, 0.14, 0.1)
	_painel_barra.position = Vector2(12, 40)
	_painel_barra.size = Vector2(396, 20)
	_painel_barra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_painel.add_child(_painel_barra)
	# interface do jogo (por cima do joystick: os botoes dela respondem primeiro)
	hud = preload("res://telas/hud.gd").new()
	hud.Jogo = Jogo
	hud.mundo = self
	add_child(hud)
	hud.sair_pedido.connect(_sair)

func _contorno(l: Label, tam: int):
	l.add_theme_font_size_override("font_size", tam)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)

func _boneco(cor: Color, texto: String) -> Node3D:
	var n := Node3D.new()
	var m := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = 0.35
	c.height = 1.7
	m.mesh = c
	m.position.y = 0.85
	var mat := StandardMaterial3D.new()
	mat.albedo_color = cor
	m.material_override = mat
	n.add_child(m)
	var l := Label3D.new()
	l.text = texto
	l.position.y = 2.2
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 48
	l.outline_size = 10
	l.pixel_size = 0.012
	l.no_depth_test = true
	l.name = "nome"
	n.add_child(l)
	return n

# ---------- mapa e posicao ----------
func _mapa(m: int):
	if terreno:
		terreno.queue_free()
		terreno = null
	for id in marcas.keys():
		_sumiu(id)
	var nm: String = Jogo.MAPAS.get(m, "")
	terreno = preload("res://mapa_terreno.gd").new()
	add_child(terreno)
	hud.mapa.carregar(nm)
	var carregou: bool = nm != "" and terreno.carregar(nm)
	if not carregou:
		aviso.text = "O mapa %d ainda nao foi convertido para o celular.\nPor enquanto: Berneo, Lupinel, Caverna das formigas e Tempteron." % m
	else:
		aviso.text = ""
		_neblina(nm)
	# espera a fisica registrar as colisoes dos objetos (piso do castelo, pontes) antes de por o boneco no chao
	await get_tree().physics_frame
	await get_tree().physics_frame
	_portais = []
	if carregou and terreno:
		_por_portais(m)
	if Jogo.no_mundo:
		_posicionar()
	# cena pronta: o servidor responde com a posicao salva e os monstros por perto (igual ao PC)
	await get_tree().process_frame
	Jogo.cena_pronta()

# ---------- portais (mapWarpGate do PC) ----------
var _portais: Array = []          # [[id, x1, y1, x2, y2, nome, destino]]
var _portal_dentro := 0           # portal em que o boneco esta (manda 04/06 uma vez ao entrar, igual ao PC)
var _portal_hora := 0.0
const PORTAL_RAIO := 120.0        # portal sem retangulo (x2 = y2 = 0): ponto, raio em unidades do jogo

func _por_portais(m: int):
	_portais = Jogo.portais(m)
	_portal_dentro = -1               # -1: ainda nao olhou (quem chega ja dentro de um portal nao volta na hora)
	for pt in _portais:
		var c := _portal_centro(pt)
		var h0 = terreno.altura(c.x, c.y)
		var h = terreno.piso(c.x, c.y, float(h0) if h0 != null else 0.0, 300.0)   # em cima da plataforma do portal, se houver
		var pos: Vector3 = terreno.para_godot(c.x, c.y, float(h) if h != null else (float(h0) if h0 != null else 0.0))
		var no := Node3D.new()
		no.name = "portal_%d" % int(pt[0])
		terreno.add_child(no)
		no.position = pos
		var anel := MeshInstance3D.new()
		var cil := CylinderMesh.new()
		var raio := maxf(_portal_meio(pt) * 0.1, 2.0)
		cil.top_radius = raio
		cil.bottom_radius = raio
		cil.height = 0.15
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.45, 0.8, 1.0, 0.35)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.emission_enabled = true
		mat.emission = Color(0.3, 0.7, 1.0)
		cil.material = mat
		anel.mesh = cil
		anel.position.y = 0.1
		no.add_child(anel)
		var l := Label3D.new()
		l.text = String(pt[5])
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.font_size = 48
		l.pixel_size = 0.012
		l.outline_size = 10
		l.modulate = Color(0.75, 0.9, 1.0)
		l.position.y = 4.0
		l.no_depth_test = true
		no.add_child(l)

func _portal_centro(pt: Array) -> Vector2:
	var x1 := float(pt[1]); var y1 := float(pt[2]); var x2 := float(pt[3]); var y2 := float(pt[4])
	if x2 == 0.0 and y2 == 0.0:
		return Vector2(x1, y1)
	return Vector2((x1 + x2) * 0.5, (y1 + y2) * 0.5)

func _portal_meio(pt: Array) -> float:
	var x1 := float(pt[1]); var y1 := float(pt[2]); var x2 := float(pt[3]); var y2 := float(pt[4])
	if x2 == 0.0 and y2 == 0.0:
		return PORTAL_RAIO
	return maxf(absf(x2 - x1), absf(y2 - y1)) * 0.5

func _no_portal(pt: Array, p: Vector3) -> bool:
	var x1 := float(pt[1]); var y1 := float(pt[2]); var x2 := float(pt[3]); var y2 := float(pt[4])
	if x2 == 0.0 and y2 == 0.0:
		return Vector2(p.x, p.y).distance_to(Vector2(x1, y1)) <= PORTAL_RAIO
	return p.x >= minf(x1, x2) and p.x <= maxf(x1, x2) and p.y >= minf(y1, y2) and p.y <= maxf(y1, y2)

func _ver_portais():
	if _portais.is_empty() or _morto():
		return
	var p := Jogo.pos
	var achou := 0
	for pt in _portais:
		if _no_portal(pt, p):
			achou = int(pt[0])
			break
	if _portal_dentro == -1:
		_portal_dentro = achou
		return
	if achou and achou != _portal_dentro and Time.get_ticks_msec() / 1000.0 - _portal_hora > 2.0:
		_portal_hora = Time.get_ticks_msec() / 1000.0
		Jogo.portal(achou)
		aviso.text = "Entrando: " + String(_portais.filter(func(q): return int(q[0]) == achou)[0][5])
	_portal_dentro = achou

func _posicionar():
	if Jogo.equip != _eu_equip:              # o servidor mandou o que esta vestido de verdade
		_eu_equip = Jogo.equip.duplicate()
		_vestir(eu.get_node("modelo"), eu.get_meta("classe_modelo"), Jogo.equip)
	_meu_hp()
	var p := Jogo.pos
	var h = terreno.piso(p.x, p.y, p.z) if terreno else null
	if h != null:
		p.z = h
		Jogo.pos = p
	eu.position = terreno.para_godot(p.x, p.y, p.z) if terreno else Vector3.ZERO
	if aviso.text == "Entrando no mundo...":
		aviso.text = ""

# ---------- outros jogadores e monstros ----------
func _dados_npcs() -> Dictionary:
	if _npcs.is_empty():
		var j = JSON.parse_string(FileAccess.get_file_as_string("res://dados/npcs.json")) if FileAccess.file_exists("res://dados/npcs.json") else null
		_npcs = j if j is Dictionary else {"npc": {}, "modelos": {}, "escala": {}, "nomes": {}}
	return _npcs

func _nome_npc(npc: int) -> String:
	var nomes: Dictionary = _dados_npcs().get("nomes", {})
	var lingua := "es" if OS.get_locale_language() == "es" else "pt"
	return String(nomes.get(lingua, {}).get(str(npc), nomes.get("pt", {}).get(str(npc), "")))

## barra de vida: um quadrado virado para a camera (shader); "vida" de 0 a 1
func _barra(altura: float) -> MeshInstance3D:
	var b := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.5, 0.2)
	b.mesh = q
	var m := ShaderMaterial.new()
	m.shader = BARRA
	m.set_shader_parameter("vida", 1.0)
	b.material_override = m
	b.position.y = altura
	b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	b.name = "barra"
	return b

## monstro ou NPC com o modelo do cliente; sem modelo convertido, a capsula de antes
func _monstro(e: Dictionary) -> Node3D:
	var dn := _dados_npcs()
	var npc := str(e["npc"])
	var arq: String = dn["npc"].get(npc, "")
	var nome := _nome_npc(e["npc"])
	var n: Node3D
	var altura := 1.8
	var info: Dictionary = dn["modelos"].get(arq, {})
	var monstro: bool = "morte" in info.get("anims", ["morte"])   # NPC de cidade so tem "parado"
	var caminho := "res://modelos/npc/%s.glb" % arq
	if arq != "" and ResourceLoader.exists(caminho):
		if not _modelos.has(caminho):
			_modelos[caminho] = load(caminho)
		n = Node3D.new()
		var a: Node3D = _modelos[caminho].instantiate()
		var esc: float = float(dn["escala"].get(npc, 1.0))
		a.scale = Vector3.ONE * 0.1 * esc
		a.name = "modelo"
		n.add_child(a)
		altura = float(info.get("altura", 18.0)) * 0.1 * esc
		var ap: AnimationPlayer = a.find_child("AnimationPlayer", true, false)
		if ap:
			for an in ["parado", "andar", "correr"]:
				if ap.has_animation(an):
					ap.get_animation(an).loop_mode = Animation.LOOP_LINEAR
			ap.play("parado")
			ap.seek(randf() * 1.5, true)       # cada um num ponto da animacao (nao ficam todos iguais)
		n.rotation.y = PI - float(e.get("angulo", 0.0))   # angulo do jogo atan2(dx, dy) -> frente do modelo (+Z)
		var l := Label3D.new()
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.font_size = 44
		l.outline_size = 10
		l.pixel_size = 0.009
		l.no_depth_test = true
		l.name = "nome"
		l.position.y = altura + (0.5 if monstro else 0.3)
		n.add_child(l)
	else:
		n = _boneco(Color(0.9, 0.3, 0.25), "")
		altura = 1.7
		n.get_node("nome").position.y = altura + 0.5
	var lb: Label3D = n.get_node("nome")
	if monstro:
		lb.text = "%s  Nv %d" % [nome, e["nivel"]] if nome != "" else "Nv %d" % e["nivel"]
		lb.modulate = Color(1.0, 0.92, 0.85)
		n.add_child(_barra(altura + 0.22))
		_atualizar_barra(n, e)
	else:
		lb.text = nome
		lb.modulate = Color(0.55, 0.95, 1.0)
	n.set_meta("monstro", monstro)
	n.set_meta("altura", altura)
	n.set_meta("raio", clampf(altura * 0.3, 0.4, 2.5))
	return n

func _atualizar_barra(n: Node3D, e: Dictionary):
	var b = n.get_node_or_null("barra")
	if b:
		b.material_override.set_shader_parameter("vida", clampf(float(e["hp"]) / float(maxi(1, e["hp_max"])), 0.0, 1.0))

func _apareceu(id: int):
	var e: Dictionary = Jogo.entidades[id]
	if marcas.has(id):
		marcas[id].queue_free()
	var n: Node3D
	if e["tipo"] == 1:
		n = _monstro(e)
	else:
		n = _personagem(e["classe"], "%s  Nv %d" % [e["nome"], e["nivel"]], Color(0.75, 0.85, 1.0), e.get("equip", {}))
	add_child(n)
	marcas[id] = n
	n.position = _chao(e["pos"])
	if e["tipo"] == 1 and int(e["hp"]) <= 0 and n.get_meta("monstro", false):
		_morrer(id, true)

func _levou_dano(id: int, dano: int):
	var n: Node3D = marcas.get(id)
	var e = Jogo.entidades.get(id)
	if n == null or e == null or n.has_meta("morto"):
		return
	_atualizar_barra(n, e)
	if int(e["hp"]) <= 0 and n.get_meta("monstro", false):
		_morrer(id)
	elif dano > 0:
		_tocar_uma_vez(n, e, "dano")

func _atacou(id: int, golpe: int):
	var n: Node3D = marcas.get(id)
	var e = Jogo.entidades.get(id)
	if n and e and not n.has_meta("morto"):
		# outro jogador: o mesmo golpe que o PC dele mandou (AN<n>); monstro: "ataque"
		if e["tipo"] == 0:
			n.set_meta("em_combate", true)
			n.set_meta("combate_ate", Time.get_ticks_msec() + COMBATE_TEMPO)
		_tocar_uma_vez(n, e, ("golpe_%d" % golpe) if e["tipo"] == 0 else "ataque")

## animacao que nao repete (dano, ataque): enquanto toca, o andar/parado nao troca. Devolve a duracao (s).
func _tocar_uma_vez(n: Node3D, e: Dictionary, quer: String) -> float:
	var a = n.get_node_or_null("modelo")
	var ap: AnimationPlayer = a.find_child("AnimationPlayer", true, false) if a else null
	if ap == null or not ap.has_animation(quer):
		return 0.0
	ap.get_animation(quer).loop_mode = Animation.LOOP_NONE
	ap.play(quer, 0.1)
	var ate := Time.get_ticks_msec() + int(ap.get_animation(quer).length * 1000.0)
	e["trava_anim"] = ate
	n.set_meta("trava_anim", ate)
	return ap.get_animation(quer).length

## morreu: animacao de morte (para no ultimo quadro), some a barra e o nome; o corpo fica ate o 04/03
func _morrer(id: int, ja_caido := false):
	var n: Node3D = marcas.get(id)
	if n == null or n.has_meta("morto"):
		return
	n.set_meta("morto", Time.get_ticks_msec())
	if id == alvo:
		_painel_barra.size.x = 0
		get_tree().create_timer(1.2).timeout.connect(func(): if alvo == id: _mirar(-1))
	for k in ["barra", "nome"]:
		var x = n.get_node_or_null(k)
		if x:
			x.visible = false
	var a = n.get_node_or_null("modelo")
	var ap: AnimationPlayer = a.find_child("AnimationPlayer", true, false) if a else null
	if ap and ap.has_animation("morte"):
		ap.get_animation("morte").loop_mode = Animation.LOOP_NONE
		ap.play("morte", 0.1)
		if ja_caido:
			ap.seek(ap.get_animation("morte").length, true)
	elif a == null:
		n.rotation.z = PI / 2                  # capsula: deita

func _sumiu(id: int):
	if not marcas.has(id):
		return
	var n: Node3D = marcas[id]
	marcas.erase(id)
	if id == alvo:
		_mirar(-1)
	if n.has_meta("morto"):                    # deixa o corpo terminar de cair antes de sumir
		var falta := SOME_CORPO - (Time.get_ticks_msec() - int(n.get_meta("morto"))) / 1000.0
		if falta > 0.0:
			get_tree().create_timer(falta).timeout.connect(func(): if is_instance_valid(n): n.queue_free())
			return
	n.queue_free()

## toque num atalho da barra (por enquanto so avisa: usar habilidade/pocao e o proximo passo)
func usar_atalho(k: int):
	var at: Array = Jogo.atalhos
	if k >= at.size() or at[k][1] == -1:
		return
	var tipo := int(at[k][1])
	if tipo >= 1 and tipo <= 4:
		# item: usa a primeira pilha dele (como o PC, que procura o item pelo numero)
		var id := int(at[k][0])
		for v in Jogo.inventario.values():
			if int(v["item"]) == id and int(v["c"]) != 0:
				Jogo.usar_item(int(v["c"]), int(v["s"]), id)
				return
		aviso_rapido("Voce nao tem mais este item.")
		return
	if tipo == 9:
		var sid := int(at[k][0])
		match sid:
			1:                                  # Ataque (acao do PC)
				_apertou_ataque()
			3:                                  # Objetivo: mira o monstro mais perto
				_mirar_perto()
			_:
				usar_habilidade(sid)

# ---------- habilidades (como o PC: 05/03 preparar, 05/00 e 05/01 com modo 1 e o id da habilidade) ----------
const HAB_INIMIGO := [11, 13, 14, 16]   # tipos do skillBase que miram um monstro (golpes, provocacao, auras de dano)
const HAB_TEMPO := 1100                 # ms que o boneco fica na habilidade antes do proximo golpe
var _hab_fila := 0                      # habilidade esperando chegar perto do alvo
var _recarga := {}                      # id -> quando pode usar de novo (ms)

func hab_pronta(sid: int) -> bool:
	return Time.get_ticks_msec() >= int(_recarga.get(sid, 0))

## custo de MP no nivel aprendido (dados do PC, skillLevel)
func hab_mp(sid: int) -> int:
	var h: Array = hud.Missoes.hab(sid) if hud else []
	var lv: int = int(Jogo.habilidades.get(sid, 1))
	if h.size() > 9 and lv >= 1 and lv <= h[9].size():
		return int(h[9][lv - 1])
	return 0

## devolve "" se pode usar agora, ou o motivo
func hab_motivo(sid: int) -> String:
	if _morto():
		return "Voce morreu."
	if not Jogo.habilidades.has(sid):
		return "Voce ainda nao aprendeu esta habilidade."
	var h: Array = hud.Missoes.hab(sid)
	if h.size() > 4 and int(h[4]) == 0:
		return "Habilidade passiva: ja esta valendo."
	if not hab_pronta(sid):
		return "Aguarde a recarga."
	if Jogo.mp < hab_mp(sid):
		return "MP insuficiente."
	return ""

func usar_habilidade(sid: int, silencio := false) -> bool:
	var r := hab_motivo(sid)
	if r != "":
		if not silencio:
			aviso_rapido(r)
		return false
	var h: Array = hud.Missoes.hab(sid)
	if int(h[4]) in HAB_INIMIGO:
		if not _vivo(alvo):
			_mirar_perto()
			if not _vivo(alvo):
				if not silencio:
					aviso_rapido("Nenhum monstro por perto.")
				return false
		_hab_fila = sid                      # _combate solta quando estiver perto
		_atacando = true
		return true
	_soltar_hab(sid, Jogo.eid, Jogo.pos, 0)  # em si mesmo (bufos, cura, auras)
	return true

func _soltar_hab(sid: int, eid_alvo: int, ap: Vector3, alvo_tipo: int):
	var agora := Time.get_ticks_msec()
	_recarga[sid] = agora + 1500
	_prox_golpe = agora + HAB_TEMPO
	Jogo.habilidade_preparar(sid, eid_alvo, ap, alvo_tipo)
	Jogo.golpe_inicio(eid_alvo, ap, sid, 1, alvo_tipo)
	eu.set_meta("em_combate", true)
	eu.set_meta("combate_ate", agora + COMBATE_TEMPO)
	var arma := _arma()
	_tocar_uma_vez(eu, {}, "golpe_%d" % int(arma[0]))
	get_tree().create_timer(ACERTO).timeout.connect(func():
		if Jogo.no_mundo:
			Jogo.golpe_acerto(eid_alvo, ap, sid, 1, alvo_tipo))

func _mirar_perto(raio := PROCURA, centro := Vector2.INF, nomes := []) -> bool:
	var perto := -1
	var md := INF
	var c := Vector2(Jogo.pos.x, Jogo.pos.y) if centro == Vector2.INF else centro
	for id in marcas:
		if not _vivo(id):
			continue
		if not nomes.is_empty():
			var n: Node3D = marcas[id]
			var nm: String = n.get_node("nome").text if n.has_node("nome") else ""
			var ok := false
			for x in nomes:
				if nm.begins_with(String(x)):
					ok = true
			if not ok:
				continue
		var e: Dictionary = Jogo.entidades[id]
		var dc := Vector2(e["pos"].x, e["pos"].y).distance_to(c)
		var d := Vector2(e["pos"].x - Jogo.pos.x, e["pos"].y - Jogo.pos.y).length()
		if dc <= raio and d < md:
			md = d
			perto = id
	if perto >= 0:
		_mirar(perto)
		return true
	return false

## aviso curto no canto (some sozinho)
func aviso_rapido(t: String):
	aviso.text = t
	get_tree().create_timer(2.5).timeout.connect(func(): if aviso.text == t: aviso.text = "")

# ---------- combate ----------
func _vivo(id: int) -> bool:
	var e = Jogo.entidades.get(id)
	var n = marcas.get(id)
	return e != null and n != null and e["tipo"] == 1 and int(e["hp"]) > 0 and not n.has_meta("morto") \
		and n.get_meta("monstro", false)

func _mirar(id: int):
	alvo = id
	if _anel == null:
		_anel = MeshInstance3D.new()
		var t := TorusMesh.new()
		t.inner_radius = 0.55
		t.outer_radius = 0.68
		_anel.mesh = t
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(1, 0.2, 0.1, 0.85)
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_anel.material_override = m
		_anel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if _anel.get_parent():
		_anel.get_parent().remove_child(_anel)
	if id < 0 or not marcas.has(id):
		alvo = -1
		_atacando = false
		_painel.visible = false
		return
	var n: Node3D = marcas[id]
	var e: Dictionary = Jogo.entidades[id]
	var tam := float(n.get_meta("raio", 0.6)) / 0.6
	_anel.scale = Vector3(tam, 1, tam)
	_anel.position.y = 0.05
	n.add_child(_anel)
	_painel_nome.text = n.get_node("nome").text if n.has_node("nome") else "Nv %d" % e["nivel"]
	_painel.visible = hud == null
	_painel_alvo()

func _painel_alvo():
	if alvo < 0 or not Jogo.entidades.has(alvo):
		return
	var e: Dictionary = Jogo.entidades[alvo]
	_painel_barra.size.x = 396.0 * clampf(float(e["hp"]) / float(maxi(1, e["hp_max"])), 0.0, 1.0)

func _morto() -> bool:
	return Jogo.no_mundo and Jogo.hp <= 0 and Jogo.hp_max > 1

func _meu_hp():
	if _morto():
		_atacando = false
		var a = eu.get_node_or_null("modelo")
		var ap: AnimationPlayer = a.find_child("AnimationPlayer", true, false) if a else null
		if ap and ap.current_animation != "morte":
			ap.get_animation("morte").loop_mode = Animation.LOOP_NONE
			ap.play("morte", 0.1)
		aviso.text = "Voce morreu."

## tocou na tela (sem arrastar): o monstro mais perto do dedo, olhando pela camera
func _tocou(p: Vector2):
	if hud and hud.aberta():
		return
	var melhor := -1
	var md := 90.0
	for id in marcas:
		if not _vivo(id):
			continue
		var n: Node3D = marcas[id]
		var w := n.global_position + Vector3(0, float(n.get_meta("altura", 1.0)) * 0.5, 0)
		if cam.is_position_behind(w):
			continue
		var d := cam.unproject_position(w).distance_to(p)
		if d < md:
			md = d
			melhor = id
	# item no chao perto do dedo: vai ate ele e pega (como clicar no item no PC)
	var gt := -1
	var mdg := 70.0
	for g in chao_nos:
		var w: Vector3 = chao_nos[g].global_position + Vector3(0, 0.2, 0)
		if cam.is_position_behind(w):
			continue
		var dg := cam.unproject_position(w).distance_to(p)
		if dg < mdg:
			mdg = dg
			gt = g
	if gt >= 0 and (melhor < 0 or mdg < md * 0.8):
		_ir_chao = gt
		_atacando = false
		_ir_npc = -1
		return
	# NPC de cidade (sem combate): vai ate ele e abre a conversa
	var npc_t := -1
	var mdn := 90.0
	for id in marcas:
		var e = Jogo.entidades.get(id)
		var n: Node3D = marcas[id]
		if e == null or e["tipo"] != 1 or n.get_meta("monstro", false) or n.has_meta("morto"):
			continue
		var w := n.global_position + Vector3(0, float(n.get_meta("altura", 1.8)) * 0.5, 0)
		if cam.is_position_behind(w):
			continue
		var dn := cam.unproject_position(w).distance_to(p)
		if dn < mdn:
			mdn = dn
			npc_t = id
	if npc_t >= 0 and (melhor < 0 or mdn < md):
		_ir_npc = npc_t
		_atacando = false
		return
	if melhor >= 0:
		if melhor == alvo:
			_apertou_ataque()             # tocar de novo no mesmo monstro = atacar
		else:
			_mirar(melhor)

func _apertou_ataque():
	if _morto():
		return
	if not _vivo(alvo):
		var perto := -1
		var md := PROCURA
		for id in marcas:
			if _vivo(id):
				var e: Dictionary = Jogo.entidades[id]
				var d := Vector2(e["pos"].x - Jogo.pos.x, e["pos"].y - Jogo.pos.y).length()
				if d < md:
					md = d
					perto = id
		if perto < 0:
			aviso_rapido("Nenhum monstro por perto.")
			return
		_mirar(perto)                 # 1o toque: so mira o mais perto (o 2o ataca)
		return
	_atacando = true

func _alcance() -> float:
	var r: float = ALCANCE_LONGE if (Jogo.classe / 100) in [4, 5, 6, 8] else ALCANCE_PERTO
	var n = marcas.get(alvo)
	return r + (float(n.get_meta("raio", 0.6)) * 10.0 if n else 0.0)

## enquanto ataca: anda ate o alvo, para, vira para ele e bate no ritmo do servidor.
## Devolve a direcao (no jogo) para andar, ou Vector2.ZERO se ja esta perto.
## andando ate o NPC tocado; chegando (60 unidades), abre a conversa
var _ir_npc := -1
func _andar_npc() -> Vector2:
	if _ir_npc < 0:
		return Vector2.ZERO
	var e = Jogo.entidades.get(_ir_npc)
	if e == null or not marcas.has(_ir_npc):
		_ir_npc = -1
		return Vector2.ZERO
	var dif := Vector2(e["pos"].x - Jogo.pos.x, e["pos"].y - Jogo.pos.y)
	if dif.length() > 60.0:
		return dif.normalized()
	eu.rotation.y = atan2(dif.x, -dif.y)
	var id := _ir_npc
	_ir_npc = -1
	if hud:
		hud.abrir_npc(id)
	return Vector2.ZERO

func _combate() -> Vector2:
	if _ir_chao >= 0:
		return _andar_chao()
	if _ir_npc >= 0:
		return _andar_npc()
	if not _atacando:
		return Vector2.ZERO
	if not _vivo(alvo):
		_atacando = false
		return Vector2.ZERO
	var e: Dictionary = Jogo.entidades[alvo]
	var n: Node3D = marcas[alvo]
	var ap := Vector3(n.position.x / 0.1, -n.position.z / 0.1, n.position.y / 0.1)   # onde ele aparece na tela
	var dif := Vector2(ap.x - Jogo.pos.x, ap.y - Jogo.pos.y)
	if dif.length() > _alcance():
		return dif.normalized()
	eu.rotation.y = atan2(dif.x, -dif.y)
	var agora := Time.get_ticks_msec()
	if not eu.get_meta("em_combate", false):
		# tira a arma primeiro (o PC faz o mesmo antes do primeiro golpe)
		eu.set_meta("em_combate", true)
		eu.set_meta("combate_ate", agora + COMBATE_TEMPO)
		var t := _tocar_uma_vez(eu, {}, _anim_arma(eu, Jogo.equip))
		_prox_golpe = maxi(_prox_golpe, agora + int(minf(t, 1.0) * 1000.0))
		return Vector2.ZERO
	if _hab_fila != 0 and agora >= _prox_golpe:
		var sid := _hab_fila
		_hab_fila = 0
		if hab_motivo(sid) == "":
			_soltar_hab(sid, e.get("eid", alvo), ap, 1)
			return Vector2.ZERO
	if agora >= _prox_golpe:
		eu.set_meta("combate_ate", agora + COMBATE_TEMPO)
		if agora - _prox_golpe > 1500:
			_golpe_n = 0                              # parou um tempo: a sequencia recomeca do primeiro golpe
		var arma := _arma()
		_prox_golpe = agora + int(arma[1] * 1000.0)
		var eid: int = e.get("eid", alvo)
		var k := alvo
		# sequencia do PC: base, base+1, base+2, base+3 (so as que o corpo tem)
		var base: int = arma[0]
		var mod := eu.get_node("modelo")
		var apl: AnimationPlayer = mod.find_child("AnimationPlayer", true, false)
		var golpe := base + _golpe_n
		if apl == null or not apl.has_animation("golpe_%d" % golpe):
			_golpe_n = 0
			golpe = base
		_golpe_n += 1
		Jogo.golpe_inicio(eid, ap, golpe)
		_tocar_uma_vez(eu, {}, "golpe_%d" % golpe)
		var acerto := ACERTO
		if apl and apl.has_animation("golpe_%d" % golpe):
			acerto = minf(ACERTO, apl.get_animation("golpe_%d" % golpe).length * 0.5)
		get_tree().create_timer(acerto).timeout.connect(func():
			if Jogo.no_mundo and Jogo.entidades.has(k):
				Jogo.golpe_acerto(eid, ap, golpe))
	return Vector2.ZERO

func _dados_arma(equip: Dictionary):
	if _armas.is_empty():
		var j = JSON.parse_string(FileAccess.get_file_as_string("res://dados/armas.json")) if FileAccess.file_exists("res://dados/armas.json") else null
		_armas = j if j is Dictionary else {"_": 0}
	return _armas.get(str(equip.get(7, 0)))

func _tipo_arma(equip: Dictionary) -> int:
	var a = _dados_arma(equip)
	return int(a[0]) if a != null else 0

func _tem(n: Node3D, an: String) -> bool:
	var a = n.get_node_or_null("modelo")
	var ap: AnimationPlayer = a.find_child("AnimationPlayer", true, false) if a else null
	return ap != null and ap.has_animation(an)

func _primeira(n: Node3D, nomes: Array, senao: String) -> String:
	for x in nomes:
		if _tem(n, x):
			return x
	return senao

## tirar/guardar a arma (o PC usa a mesma animacao nos dois sentidos)
func _anim_arma(n: Node3D, equip: Dictionary) -> String:
	var k := _tipo_arma(equip)
	var quer: int = 706 if k in [5, 6] else (713 if k == 10 else 709)
	return _primeira(n, ["m_%d" % quer, "m_709", "m_706", "m_707", "m_713", "m_714"], "")

## parado / correndo / andando, com a arma guardada ou na mao (regras do PC)
func _poses(n: Node3D, equip: Dictionary, anda: bool, corre: bool):
	var agora := Time.get_ticks_msec()
	if agora < int(n.get_meta("trava_anim", 0)):
		return
	var comb: bool = n.get_meta("em_combate", false)
	if comb and agora >= int(n.get_meta("combate_ate", 0)) and not anda:
		# 15 s sem golpe e parado: guarda a arma
		n.set_meta("em_combate", false)
		var g := _anim_arma(n, equip)
		if g != "":
			_tocar_uma_vez(n, {}, g)
			return
		comb = false
	var nome: String
	if not comb:
		nome = ("correr" if corre else "andar") if anda else "parado"
	else:
		var k := _tipo_arma(equip)
		var p: Array      # [parado, correr, andar] no modo de combate
		if k in [1, 2]:
			p = [[12, 13, 14, 16], "correr", "andar"]
		elif k in [3, 5, 6, 11, 18]:
			p = [[12, 13, 14, 16], "m_221", "m_225"]
		elif k == 9:
			p = [[16, 12, 13], "m_321", "m_325"]
		elif k == 10:
			p = [[14, 12, 13], "m_261", "m_265"]
		else:
			p = [[6], "correr", "andar"]
		if anda:
			nome = _primeira(n, [p[1] if corre else p[2]], "correr" if corre else "andar")
		else:
			var lst := []
			for x in p[0]:
				lst.append("m_%d" % x)
			nome = _primeira(n, lst, "pronto" if _tem(n, "pronto") else "parado")
	_animar(n, nome)

## [numero base do golpe, segundos entre golpes] da arma na mao (sem arma: soco)
func _arma() -> Array:
	var a = _dados_arma(Jogo.equip)
	if a == null:
		return [SEM_ARMA, INTERVALO_GOLPE]
	var demora: float = float(a[1]) if float(a[1]) > 0 else 55.0
	# servidor: velocidade = 0,866 * 55 / demora golpes por segundo
	return [GOLPE_BASE.get(int(a[0]), SEM_ARMA), demora / (0.866 * 55.0)]

func _hp_certo(id: int):
	var n: Node3D = marcas.get(id)
	var e = Jogo.entidades.get(id)
	if n == null or e == null:
		return
	_atualizar_barra(n, e)
	if id == alvo:
		_painel_alvo()
	if int(e["hp"]) <= 0 and n.get_meta("monstro", false):
		_morrer(id)

## numero de dano subindo e sumindo em cima de quem levou (amarelo: meu golpe; vermelho: em mim; verde: cura)
func _numero(id: int, dano: int, tipo: int, meu: bool):
	var n: Node3D = eu if id < 0 else marcas.get(id)
	if n == null:
		return
	if id == alvo:
		_painel_alvo()
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.outline_size = 12
	l.font_size = 64
	l.pixel_size = 0.012
	if tipo == 4 or (dano == 0 and tipo != 1):
		l.text = "Errou"
		l.modulate = Color(0.85, 0.85, 0.85)
	elif dano < 0:
		l.text = "+%d" % -dano
		l.modulate = Color(0.4, 1.0, 0.4)
	else:
		l.text = str(dano)
		l.modulate = Color(1.0, 0.3, 0.25) if id < 0 else (Color(1.0, 0.85, 0.2) if meu else Color(1, 1, 1))
	if tipo == 2:
		l.text = "Critico! " + l.text
		l.font_size = 84
		l.modulate = Color(1.0, 0.55, 0.1)
	var alto := float(n.get_meta("altura", 1.8))
	l.position = n.global_position + Vector3(randf_range(-0.3, 0.3), alto + 0.6, 0)
	add_child(l)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y + 1.4, 1.0).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(l, "modulate:a", 0.0, 0.5).set_delay(0.5)
	tw.tween_property(l, "outline_modulate:a", 0.0, 0.5).set_delay(0.5)
	tw.chain().tween_callback(l.queue_free)
	if id < 0 and dano > 0:
		_tocar_uma_vez(eu, {}, "dano")

func _chao(p: Vector3) -> Vector3:
	var h = terreno.piso(p.x, p.y, p.z) if terreno else null
	return preload("res://mapa_terreno.gd").para_godot(p.x, p.y, h if h != null else p.z)

func _mover_outros(d: float):
	for id in marcas:
		var e = Jogo.entidades.get(id)
		if e == null:
			continue
		var n: Node3D = marcas[id]
		if n.has_meta("morto"):
			continue
		var alvo := _chao(e["destino"])
		if e.get("novo", false):
			e["novo"] = false
			var de := _chao(e["pos"])                   # o servidor diz onde ele esta agora: se ficou longe, corrige
			if Vector2(de.x - n.position.x, de.z - n.position.z).length() > 2.5:
				n.position = de
		# velocidade do proprio jogador (04/02 +38 corrida, +42 passo), em m/s no Godot
		var vel: float = (float(e.get("passo", 60.0)) if e["modo"] == 0 else float(e.get("corrida", 150.0))) * 0.1
		var dif := alvo - n.position
		dif.y = 0
		var anda: bool = dif.length() > 0.05 and e["modo"] != 2
		if e["modo"] == 2:
			n.position = alvo
		elif anda:
			n.position += dif.normalized() * minf(vel * d, dif.length())
			n.position.y = _chao(Vector3(n.position.x / 0.1, -n.position.z / 0.1, n.position.y / 0.1)).y
			n.rotation.y = atan2(dif.x, dif.z)
		if e["tipo"] == 1:
			if not n.has_meta("morto") and Time.get_ticks_msec() >= int(e.get("trava_anim", 0)):
				_animar(n, ("andar" if e["modo"] == 0 else "correr") if anda else "parado")
		else:
			_poses(n, e.get("equip", {}), anda, e["modo"] != 0)

# ---------- meu movimento ----------
func _process(d: float):
	_mover_outros(d)
	if Engine.get_process_frames() % 30 == 0:
		_chao_vencidos()
	_assistente()
	if not Jogo.no_mundo or terreno == null:
		_camera()
		return
	_ver_portais()
	var v: Vector2 = joy.vetor
	var k := Vector2(Input.get_axis("ui_left", "ui_right"), Input.get_axis("ui_up", "ui_down"))
	if k.length() > 0.1:
		v = k.limit_length(1.0)
	var p := Jogo.pos
	if _morto():
		v = Vector2.ZERO                              # morto nao anda
	if v.length() > 0.2:
		_atacando = false                             # mexeu no joystick: para de atacar
		_ir_npc = -1
		_ir_chao = -1
	var auto := _combate() if v.length() <= 0.2 and not _morto() else Vector2.ZERO
	if auto == Vector2.ZERO and v.length() <= 0.2 and not _atacando and Jogo.bot_ligado:
		auto = _dir_origem()
	if v.length() > 0.2 or auto != Vector2.ZERO:
		var dir: Vector2
		var g: Vector2
		if auto != Vector2.ZERO:
			dir = auto                                # indo ate o alvo
			g = Vector2(dir.x, -dir.y)
		else:
			# direcao relativa a camera: frente da camera = para onde o boneco vai
			var f := Vector2(-sin(yaw), -cos(yaw))    # frente no Godot (x, z)
			var r := Vector2(cos(yaw), -sin(yaw))
			g = (r * v.x - f * v.y).normalized()      # direcao no Godot (x, z)
			dir = Vector2(g.x, -g.y)                  # no jogo: y = -z do Godot
		var passo := Jogo.corrida * d
		var nx := p.x + dir.x * passo
		var ny := p.y + dir.y * passo
		# paredes: se bater, desliza ao longo dela (tira a parte do passo que entra na parede)
		var nrm = terreno.parede(p, Vector3(nx, ny, p.z))
		if nrm != null:
			var n2: Vector2 = (nrm as Vector2).normalized()
			var mov := Vector2(nx - p.x, ny - p.y)
			mov -= n2 * minf(mov.dot(n2), 0.0)
			nx = p.x + mov.x
			ny = p.y + mov.y
			if terreno.parede(p, Vector3(nx, ny, p.z)) != null:
				nx = p.x
				ny = p.y
		var h = terreno.piso(nx, ny, p.z)
		if h != null:
			p = Vector3(nx, ny, h)
			Jogo.pos = p
			eu.rotation.y = atan2(g.x, g.y)
		_poses(eu, Jogo.equip, true, true)
		_envio -= d
		if not _andando or _envio <= 0.0 or dir.angle_to(_dir_env) > 0.25 or dir.angle_to(_dir_env) < -0.25:
			_andando = true
			_envio = ENVIO
			_dir_env = dir
			Jogo.andar(p, Vector3(p.x + dir.x * FRENTE, p.y + dir.y * FRENTE, p.z), 1)
	elif _andando:
		_andando = false
		Jogo.andar(p, p, 2)
		_poses(eu, Jogo.equip, false, false)
	elif not _morto():
		_poses(eu, Jogo.equip, false, false)
	if _btn_ataque.aceso != _atacando:
		_btn_ataque.aceso = _atacando
		_btn_ataque.queue_redraw()
	eu.position = terreno.para_godot(p.x, p.y, p.z)
	_camera()

func _camera():
	var alvo := eu.position + Vector3(0, 1.5, 0)
	var quer := alvo + Vector3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch)) * dist
	# camera nao atravessa paredes: se tiver casa/muralha entre o boneco e a camera, chega a camera mais perto
	var esp := get_world_3d().direct_space_state
	if esp and terreno:
		var r := esp.intersect_ray(PhysicsRayQueryParameters3D.create(alvo, quer))
		if not r.is_empty():
			quer = alvo + (r["position"] - alvo) * 0.9
	cam.position = quer
	cam.look_at(alvo)

func _input(e):
	# toque rapido sem arrastar = mirar no monstro
	if e is InputEventScreenTouch:
		if e.pressed:
			_toque[e.index] = [e.position, Time.get_ticks_msec()]
		elif _toque.has(e.index):
			var t: Array = _toque[e.index]
			_toque.erase(e.index)
			if e.position.distance_to(t[0]) < 24.0 and Time.get_ticks_msec() - int(t[1]) < 400:
				_tocou(e.position)
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and not DisplayServer.is_touchscreen_available():
		_tocou(e.position)
	# arrastar na metade direita gira a camera
	if e is InputEventScreenTouch:
		if e.pressed and _dedo_cam < 0 and e.position.x > get_viewport().get_visible_rect().size.x * 0.45:
			_dedo_cam = e.index
		elif not e.pressed and e.index == _dedo_cam:
			_dedo_cam = -1
	elif e is InputEventScreenDrag and e.index == _dedo_cam:
		yaw -= e.relative.x * 0.008
		pitch = clampf(pitch + e.relative.y * 0.006, 0.1, 1.3)
	elif e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		yaw -= e.relative.x * 0.008
		pitch = clampf(pitch + e.relative.y * 0.006, 0.1, 1.3)

func _sair():
	if _andando:
		Jogo.andar(Jogo.pos, Jogo.pos, 2)
	Jogo.sair()
	get_tree().change_scene_to_file("res://telas/inicio.tscn")

func _exit_tree():
	Jogo.desligar(self)


# ---------- Assistente Karos (o bot do PC: a caca roda no cliente; o servidor so liga, desliga e conta a barra) ----------
var _bot_t := 0
var _bot_origem := Vector2.INF          # onde o assistente foi ligado (raio de movimento conta daqui)
var _bot_pocao := 0
var _bot_buff := 0
var _bot_rot := 0

func bot_ligar(on: bool):
	if on and Jogo.bot_barra[0] < 1 and Jogo.bot_barra[1] > 1:
		aviso_rapido("Assistente Karos: a barra esta vazia. Use a Pocao do Assistente de jogo.")
	Jogo.bot_ligar(on)
	Jogo.bot_ligado = on
	_bot_origem = Vector2(Jogo.pos.x, Jogo.pos.y) if on else Vector2.INF
	_bot_buff = 0
	if not on:
		_atacando = false
	if hud:
		hud.bot_estado()

func _usar_pocao(item: int) -> bool:
	if item == 0:
		return false
	for v in Jogo.inventario.values():
		if int(v["item"]) == item and int(v["c"]) != 0:
			Jogo.usar_item(int(v["c"]), int(v["s"]), item)
			return true
	return false

func _assistente():
	if not Jogo.bot_ligado or not Jogo.no_mundo or hud == null:
		return
	var agora := Time.get_ticks_msec()
	if agora < _bot_t:
		return
	_bot_t = agora + 300
	var b: Dictionary = Jogo.bot_config()
	if _morto():
		if b.get("parar_morte", true):
			bot_ligar(false)
			aviso_rapido("Assistente Karos parado: voce morreu.")
		return
	if joy.vetor.length() > 0.2:
		return                                     # o jogador esta andando com o joystick: espera
	# 1. itens: pocoes de HP e MP no percentual escolhido (1 por segundo, como o PC)
	if agora >= _bot_pocao:
		var hp_pct := 100.0 * Jogo.hp / maxf(1.0, Jogo.hp_max)
		var mp_pct := 100.0 * Jogo.mp / maxf(1.0, Jogo.mp_max)
		if b.get("hp_on", true) and hp_pct < float(b.get("hp_pct", 50)) and _usar_pocao(int(b.get("hp_item", 0))):
			_bot_pocao = agora + 1000
		elif b.get("mp_on", true) and mp_pct < float(b.get("mp_pct", 30)) and _usar_pocao(int(b.get("mp_item", 0))):
			_bot_pocao = agora + 1000
	# 2. cura por habilidade
	if b.get("cura_on", false) and int(b.get("cura", 0)) != 0:
		if 100.0 * Jogo.hp / maxf(1.0, Jogo.hp_max) < float(b.get("cura_pct", 60)) and agora >= _prox_golpe:
			if usar_habilidade(int(b["cura"]), true):
				return
	# 3. bufos: de novo a cada "Tempo de Aplicacao (segundos)"
	if b.get("buff_on", false) and agora >= _bot_buff and agora >= _prox_golpe:
		for sid in b.get("buff", []):
			if int(sid) != 0 and hab_motivo(int(sid)) == "":
				usar_habilidade(int(sid), true)
				return
		_bot_buff = agora + int(b.get("buff_seg", 60)) * 1000
	# 4. alvo: o mais perto dentro do raio de movimento (todos os monstros ou so os escolhidos)
	var raio := float(b.get("raio", 800))
	_chao_vencidos()
	if _ir_chao >= 0:
		return                                     # indo pegar um item
	if not _vivo(alvo):
		_atacando = false
		var gi := _bot_item(b, raio)
		if gi >= 0:
			_ir_chao = gi
			return
		var nomes: Array = [] if b.get("todos", true) else b.get("nomes", [])
		if not _mirar_perto(raio, _bot_origem, nomes):
			# ninguem por perto: volta para o ponto onde ligou
			if _bot_origem != Vector2.INF and _bot_origem.distance_to(Vector2(Jogo.pos.x, Jogo.pos.y)) > 120:
				_voltar_origem = true
			return
	_voltar_origem = false
	_atacando = true
	# 5. habilidades de ataque em rodizio (as que estiverem prontas e com MP)
	if b.get("ataque_on", true) and _hab_fila == 0 and agora >= _prox_golpe:
		var lst: Array = b.get("ataque", [])
		for i in lst.size():
			var sid := int(lst[(_bot_rot + i) % lst.size()])
			if sid != 0 and hab_motivo(sid) == "":
				_hab_fila = sid
				_bot_rot = (_bot_rot + i + 1) % lst.size()
				break

var _voltar_origem := false
## direcao para voltar ao ponto do assistente (usada pelo _process quando nao ha alvo)
func _dir_origem() -> Vector2:
	if not _voltar_origem or _bot_origem == Vector2.INF:
		return Vector2.ZERO
	var dif := _bot_origem - Vector2(Jogo.pos.x, Jogo.pos.y)
	if dif.length() < 60:
		_voltar_origem = false
		return Vector2.ZERO
	return dif.normalized()


# ---------- itens no chao (06/04 aparece, 06/03 pegar / sumir) ----------
var chao_nos := {}
var _ir_chao := -1
var _pediu_em := 0

func _cor_item(it: int) -> Color:
	if it == 999999:
		return Color(1, 0.85, 0.2)
	var inf: Dictionary = hud.Itens.info(it) if hud else {}
	match int(inf.get("tipo", 0)):
		1:
			return Color(0.45, 0.75, 1)
		3:
			return Color(0.55, 1, 0.55)
	return Color(1, 0.95, 0.85)

func _chao_apareceu(g: int):
	_chao_sumiu(g)
	var c: Dictionary = Jogo.chao[g]
	var n := Node3D.new()
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.45, 0.32, 0.45)
	m.mesh = b
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _cor_item(int(c["item"])).darkened(0.25)
	mat.emission_enabled = true
	mat.emission = _cor_item(int(c["item"])) * 0.35
	m.material_override = mat
	m.position.y = 0.16
	m.rotation.y = randf() * TAU
	n.add_child(m)
	var l := Label3D.new()
	var it := int(c["item"])
	var nm: String = ("%s de ouro" % hud.JanelaInventario._milhar(int(c["qtd"]))) if it == 999999 else String(hud.Itens.info(it)["nome"]) + ((" x%d" % int(c["qtd"])) if int(c["qtd"]) > 1 else "")
	l.text = nm
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.01
	l.font_size = 30
	l.outline_size = 8
	l.modulate = _cor_item(it) if Jogo.chao_meu(g) else Color(0.6, 0.6, 0.6)
	l.position.y = 0.55
	l.no_depth_test = true
	n.add_child(l)
	add_child(n)
	n.position = _chao(c["pos"])
	chao_nos[g] = n

func _chao_sumiu(g: int):
	if chao_nos.has(g):
		chao_nos[g].queue_free()
		chao_nos.erase(g)
	if _ir_chao == g:
		_ir_chao = -1

## andando ate o item tocado; chegando (40 unidades) manda o pedido uma vez e espera a resposta
func _andar_chao() -> Vector2:
	var c = Jogo.chao.get(_ir_chao)
	if c == null:
		_ir_chao = -1
		return Vector2.ZERO
	var dif := Vector2(c["pos"].x - Jogo.pos.x, c["pos"].y - Jogo.pos.y)
	if dif.length() > 40.0:
		return dif.normalized()
	var agora := Time.get_ticks_msec()
	if Jogo.pegando != _ir_chao or agora - _pediu_em > 1500:
		if not Jogo.chao_meu(_ir_chao) and agora < int(c["ate"]) - 30000:
			aviso_rapido("Sem direito de pegar o espólio.")
			_ir_chao = -1
			return Vector2.ZERO
		_pediu_em = agora
		Jogo.pegar_chao(_ir_chao)
		_tocar_uma_vez(eu, {}, _primeira(eu, ["m_17", "pegar"], ""))
	return Vector2.ZERO

## itens que somem sozinhos (o servidor tira com 0x5A; isto so limpa o que ficou para tras)
func _chao_vencidos():
	var agora := Time.get_ticks_msec()
	for g in Jogo.chao.keys():
		if agora > int(Jogo.chao[g]["ate"]) + 3000:
			Jogo._tirar_chao(g)

## o assistente: item do chao que ele deve pegar (opcoes do PC: ouro, armas/equipamentos, materiais, outros)
func _bot_item(b: Dictionary, raio: float) -> int:
	var melhor := -1
	var md := INF
	for g in Jogo.chao:
		if not Jogo.chao_meu(g):
			continue
		var c: Dictionary = Jogo.chao[g]
		var it := int(c["item"])
		var tp := int(hud.Itens.info(it).get("tipo", 0))
		var quer: bool = b.get("pegar_ouro", true) if it == 999999 else (b.get("pegar_equip", true) if tp == 1 else (b.get("pegar_mat", true) if tp == 3 else b.get("pegar_outros", true)))
		if not quer:
			continue
		var p2 := Vector2(c["pos"].x, c["pos"].y)
		if _bot_origem != Vector2.INF and p2.distance_to(_bot_origem) > raio:
			continue
		var d := p2.distance_to(Vector2(Jogo.pos.x, Jogo.pos.y))
		if d < md:
			md = d
			melhor = g
	return melhor
